// Abnahme der fertigen App im echten Browser. Vorher bauen:
//   node tool/pwa_bauen.mjs
//   node tool/abnahme/pwa.mjs [webkit|firefox]
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { serverStarten } from './server.mjs';

const art = process.argv[2] ?? 'chromium', chrom = art === 'chromium';
const browser = createRequire(import.meta.url)('playwright')[art];
const server = await serverStarten({ ordner: path.resolve('build/web'), basis: '/StoppApp/' });
const herkunft = new URL(server.url).origin, tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'stoppapp-'));
const fehler = [], fremd = [];
const oeffnen = async (profil) => {
  const c = await browser.launchPersistentContext(path.join(tmp, profil), { viewport: { width: 390, height: 844 }, locale: 'de-AT', timezoneId: 'Europe/Vienna', hasTouch: art !== 'firefox' });
  const beobachten = (p) => {
    p.on('console', (m) => { if (['error', 'warning'].includes(m.type())) fehler.push(`${m.type()}: ${m.text()}`); });
    p.on('pageerror', (e) => fehler.push(`Ausnahme: ${e.message}`));
  };
  c.on('request', (r) => { if (/^https?:/.test(r.url()) && !r.url().startsWith(herkunft)) fremd.push(r.url()); });
  c.on('page', beobachten);
  c.pages().forEach(beobachten);
  return c;
};
const knopf = (p, name) => p.getByRole('button', { name });
const da = (l) => l.first().waitFor({ state: 'visible', timeout: 15000 });
const nav = (p, t) => p.getByRole('navigation', { name: 'Bereiche' }).getByRole('button', { name: t }).click();
const dialog = (p) => p.getByRole('dialog');
/** Der Datenbestand der laufenden App. */
const daten = (p) => p.evaluate(async () => {
  const { app } = await import(new URL('js/zustand.js', document.baseURI).href), d = app.dienst.daten;
  await app.dienst.gespeichert;
  return { ketten: [...d.ketten.values()], ereignisse: [...d.ereignisse.values()], messungen: [...d.messungen.values()], tageswechsel: d.tageswechsel };
});
async function schritt(name, f) {
  const t = Date.now();
  await f();
  console.log(`ok  ${name} (${Date.now() - t} ms)`);
}

let c = await oeffnen('haupt'), p = c.pages()[0] ?? await c.newPage(), code = 0;
try {
  await schritt('erster Start, alle Dateien im Cache', async () => {
    await p.goto(server.url);
    await da(knopf(p, 'Erste Messung'));
    assert.equal(await p.locator('#start').count(), 0);
    if (art === 'webkit') return;
    await p.waitForFunction(async () => (await navigator.serviceWorker.ready).active?.state === 'activated');
    const n = await p.evaluate(async () => (await (await caches.open((await caches.keys())[0])).keys()).length);
    assert.equal(n, fs.readdirSync('build/web', { recursive: true, withFileTypes: true }).filter((f) => f.isFile() && f.name !== 'sw.js' && !f.name.endsWith('.txt')).length + 1);
  });
  if (chrom) {
    await schritt('Manifest gültig, installierbar', async () => {
      const cdp = await c.newCDPSession(p);
      assert.deepEqual((await cdp.send('Page.getAppManifest')).errors, []);
      assert.deepEqual((await cdp.send('Page.getInstallabilityErrors')).installabilityErrors.filter((e) => e.errorId !== 'in-incognito'), []);
    });
  }
  await schritt('erste Messung mit neuem Ereignis, Doppelklick stoppt nicht gleich', async () => {
    await knopf(p, 'Erste Messung').click();
    assert.equal(await p.evaluate(() => document.activeElement.tagName), 'INPUT');
    await p.keyboard.type('Lesen');
    await p.keyboard.press('Enter');
    await da(knopf(p, /^Stopp, Lesen/));
    await daten(p);
    await p.reload();
    await da(knopf(p, /^Stopp, Lesen/));
    await knopf(p, /^Stopp, Lesen/).click();
    await da(p.getByText('GEMESSEN'));
    const { messungen: [m] } = await daten(p);
    assert.ok(m.stopp > m.start);
  });
  await schritt('Kette anlegen: leerer und doppelter Name, eigene Farbe', async () => {
    await nav(p, 'Ketten');
    await knopf(p, 'Neue Kette').click();
    await dialog(p).getByRole('button', { name: 'Speichern' }).click();
    await da(p.locator('#feldfehler:not(:empty)'));
    assert.equal(await p.evaluate(() => document.activeElement.name), 'name');
    await p.keyboard.type('Morgen');
    await p.locator('input[type=color]').fill('#ffe45c');
    await p.keyboard.press('Escape');
    assert.equal((await daten(p)).ketten.length, 0);
    await knopf(p, 'Neue Kette').click();
    await p.keyboard.type('Morgen');
    await p.locator('input[type=color]').fill('#ffe45c');
    await dialog(p).getByRole('button', { name: 'Speichern' }).click();
    await da(p.getByText('Kette angelegt'));
    assert.equal((await daten(p)).ketten[0].farbe, 0x1ffe45c);
    // Helle Farbe, also dunkle Schrift.
    assert.equal(await p.locator('.punkt.riesig').evaluate((e) => getComputedStyle(e).getPropertyValue('--auf-k')), '#171b1f');
  });
  await schritt('Schritte hinzufügen, ziehen, per Menü verschieben, entfernen, rückgängig', async () => {
    const reihe = async () => { const d = await daten(p); return d.ketten[0].schritte.map((i) => d.ereignisse.find((e) => e.id === i).name[0]).join(''); };
    for (const n of ['Aufstehen', 'Brot', 'Kaffee']) {
      await knopf(p, 'Schritt hinzufügen').click();
      await p.keyboard.type(n);
      await p.keyboard.press('Enter');
      await dialog(p).waitFor({ state: 'detached' });
    }
    assert.equal(await reihe(), 'ABK');
    const griff = p.locator('.griff'), a = await griff.nth(0).boundingBox(), z = await griff.nth(2).boundingBox();
    await p.mouse.move(a.x + 30, a.y + 30);
    await p.mouse.down();
    await p.mouse.move(a.x + 30, a.y + 60, { steps: 4 });
    await p.mouse.move(z.x + 30, z.y + 40, { steps: 8 });
    await p.mouse.up();
    assert.equal(await reihe(), 'BKA');
    await griff.nth(2).click();
    await dialog(p).getByRole('button', { name: 'Ganz nach oben' }).click();
    assert.equal(await reihe(), 'ABK');
    await griff.nth(0).focus();
    await p.keyboard.press('Enter');
    await dialog(p).getByRole('button', { name: 'Nach unten', exact: true }).click();
    assert.equal(await reihe(), 'BAK');
    await knopf(p, 'Schritt 1, Brot, entfernen').click();
    assert.equal(await reihe(), 'AK');
    await knopf(p, 'Rückgängig').click();
    assert.equal(await reihe(), 'BAK');
  });
  await schritt('Drei-Punkte-Menü: nur Duplizieren und Löschen, Name und Farbe beim Stift', async () => {
    await knopf(p, 'Mehr').click();
    assert.deepEqual(await dialog(p).getByRole('button').allTextContents(), ['Duplizieren', 'Kette löschen']);
    await dialog(p).getByRole('button', { name: 'Duplizieren' }).click();
    await da(p.getByText('Kette dupliziert'));
    await knopf(p, 'Name und Farbe ändern').click();
    await dialog(p).getByLabel('Name').fill('Abend');
    await dialog(p).getByLabel('Grün').check({ force: true });
    await dialog(p).getByRole('button', { name: 'Speichern' }).click();
    const k = (await daten(p)).ketten.find((x) => x.name === 'Abend');
    assert.equal(k.farbe, 3);
    assert.equal(k.schritte.length, 3);
    await knopf(p, 'Mehr').click();
    await dialog(p).getByRole('button', { name: 'Kette löschen' }).click();
    await dialog(p).getByRole('button', { name: 'Löschen', exact: true }).click();
    await da(p.getByRole('heading', { name: 'Ketten' }));
    assert.equal((await daten(p)).ketten.length, 1);
  });
  await schritt('Wochenregel, Kette für heute, ganzer Tageslauf', async () => {
    await nav(p, 'Kalender');
    await knopf(p, 'Wochenregel').click();
    for (const s of await dialog(p).getByRole('combobox').all()) await s.selectOption({ label: 'Morgen' });
    await dialog(p).getByRole('button', { name: 'Speichern' }).click();
    await dialog(p).waitFor({ state: 'detached' });
    await nav(p, 'Heute');
    await knopf(p, 'Start, Brot').click();
    await da(knopf(p, /^Stopp, Brot/));
    // Doppelklick: Der zweite Klick darf nicht gleich stoppen.
    await knopf(p, /^Stopp, Brot/).click();
    assert.equal((await daten(p)).messungen.filter((m) => m.stopp === null).length, 1);
    await p.waitForTimeout(520);
    await knopf(p, /^Stopp, Brot/).click();
    await da(knopf(p, 'Start, Aufstehen'));
    await knopf(p, 'Überspringen').click();
    await da(knopf(p, 'Start, Kaffee'));
    await knopf(p, 'Nächstes wählen').click();
    await dialog(p).getByRole('button', { name: /Aufstehen/ }).click();
    await da(knopf(p, 'Start, Aufstehen'));
    await p.waitForTimeout(520);
    await knopf(p, 'Start, Aufstehen').click();
    await knopf(p, 'Zeit korrigieren').click();
    await dialog(p).getByRole('button', { name: '15 Min' }).last().click();
    await da(p.getByText('Start korrigiert'));
    const l = (await daten(p)).messungen.find((m) => m.stopp === null);
    assert.ok(Date.now() - l.start > 14 * 60000 || Date.now() - l.start < 60000);
  });
  await schritt('nachtragen, bearbeiten, löschen', async () => {
    await nav(p, 'Kalender');
    // Der erste Tag des Vormonats ist sicher vorbei.
    await knopf(p, 'Voriger Monat').click();
    await p.locator('.tag:not(.fremd)').first().click();
    await knopf(p, 'Messung nachtragen').click();
    await dialog(p).getByRole('button', { name: 'Speichern' }).click();
    await da(p.getByText('Bitte ein Ereignis wählen.'));
    await dialog(p).getByRole('button', { name: 'Ereignis wählen' }).click();
    await p.getByRole('dialog').last().getByText('Lesen').click();
    await p.getByLabel('Start').fill('07:15');
    await p.getByLabel('Stopp').fill('07:55');
    await dialog(p).getByRole('button', { name: 'Speichern' }).click();
    await da(p.getByText('07:15–07:55'));
    await p.getByText('07:15–07:55').click();
    await p.getByLabel('Stopp').fill('07:00');
    await dialog(p).getByRole('button', { name: 'Speichern' }).click();
    await da(p.locator('dialog .fehlertext:not(:empty)'));
    await dialog(p).getByRole('button', { name: 'Löschen' }).click();
    await p.waitForTimeout(620);
    await dialog(p).getByRole('button', { name: 'Wirklich löschen?' }).click();
    await p.getByText('07:15–07:55').waitFor({ state: 'detached' });
    await knopf(p, 'Rückgängig').click();
    await da(p.getByText('07:15–07:55'));
  });
  await schritt('Mehrfachauswahl im Kalender', async () => {
    await knopf(p, 'Nächster Monat').click();
    await knopf(p, 'Nächster Monat').click();
    await knopf(p, 'Von–bis').click();
    await p.locator('.tag:not(.fremd)').nth(2).click();
    await p.locator('.tag:not(.fremd)').nth(6).click();
    await da(p.getByText('5 Tage'));
    await knopf(p, 'Kette …').click();
    await dialog(p).getByText('Keine Kette').click();
    await da(p.getByText('5 Tage: Keine Kette'));
    assert.equal(await p.locator('.tag.ohne:not(.fremd)').count(), 5);
  });
  await schritt('Statistik mit Diagrammen, Zurück-Taste, Rollposition', async () => {
    await nav(p, 'Statistik');
    await knopf(p, 'Jahr').click();
    await p.getByRole('button', { name: /^Lesen, Durchschnitt/ }).click();
    await da(p.getByRole('heading', { name: 'Nach Wochentag' }));
    assert.equal(await p.locator('.diagramm').count(), 4);
    assert.ok(await p.locator('.diagramm').evaluateAll((l) => l.every((d) => d.scrollWidth <= d.clientWidth + 1)));
    await p.goBack();
    await da(p.getByRole('heading', { name: 'Statistik' }));
    await knopf(p, 'Mein Tag').click();
    await da(p.getByText(/gemessen pro Tag/));
  });
  await schritt('Hinweis verschwindet nach etwa 5 s', async () => {
    await knopf(p, 'Heute').first().click();
    await p.getByLabel('Einstellungen').click();
    await p.getByLabel('Tageswechsel').selectOption('300');
    await da(p.getByText('Tageswechsel 05:00'));
    await p.mouse.move(5, 5);
    await p.locator('#hinweis').waitFor({ state: 'hidden', timeout: 7000 });
    assert.equal((await daten(p)).tageswechsel, 300);
    await p.getByLabel('Zurück').click();
    await da(knopf(p, /^Stopp/));
  });
  await schritt('zweiter Tab wird erkannt und übernimmt', async () => {
    const q = await c.newPage();
    await q.goto(server.url);
    await da(q.getByText('in einem anderen Tab'));
    await knopf(q, 'Hier weitermachen').click();
    await da(knopf(q, /^Stopp/));
    await da(p.getByText('in einem anderen Tab'));
    await knopf(q, /^Stopp/).click();
    await da(knopf(q, 'Start, Kaffee'));
    await knopf(p, 'Hier weitermachen').click();
    await da(knopf(p, 'Start, Kaffee'));
    await da(q.getByText('in einem anderen Tab'));
    await q.close();
  });
  await schritt('Browser-Neustart: alles noch da', async () => {
    const vorher = await daten(p);
    await c.close();
    c = await oeffnen('haupt');
    p = c.pages()[0] ?? await c.newPage();
    await p.goto(server.url);
    await da(knopf(p, 'Start, Kaffee'));
    assert.deepEqual(await daten(p), vorher);
  });
  if (art !== 'webkit') {
    await schritt('offline neu laden und messen', async () => {
      await p.evaluate(() => navigator.serviceWorker.ready);
      await server.schliessen();
      await p.reload();
      await knopf(p, 'Start, Kaffee').click();
      await da(knopf(p, /^Stopp, Kaffee/));
      await p.reload();
      await da(knopf(p, /^Stopp, Kaffee/));
      // Auch die Schriften kommen aus dem Cache.
      assert.ok(await p.evaluate(async () => (await Promise.all(['700 16px Atkinson', '700 16px Bricolage'].map((f) => document.fonts.load(f)))).every((l) => l.length > 0)));
    });
  }
  if (chrom) {
    await schritt('beschädigte Datei im Cache: Meldung statt leerer Seite', async () => {
      const vorher = fehler.length;
      await p.evaluate(async () => { const n = (await caches.keys())[0]; await (await caches.open(n)).put(new URL('js/heute.js', document.baseURI).href, new Response('kaputt(', { headers: { 'content-type': 'text/javascript' } })); });
      await p.reload();
      await da(p.getByText('konnte nicht geladen werden'));
      await da(knopf(p, 'Neu laden'));
      fehler.length = vorher;
    });
  }
  assert.deepEqual(fremd, [], 'Anfragen an fremde Server');
  assert.deepEqual(fehler.filter((f) => !/Failed to load resource|ERR_CONNECTION|NetworkError|Service Worker/.test(f)), []);
} catch (e) {
  code = 1;
  console.error('FEHLGESCHLAGEN:', e, fehler);
  await p.screenshot({ path: path.join(os.tmpdir(), `pwa-${art}.png`) }).catch(() => {});
} finally {
  await c.close();
  await server.schliessen().catch(() => {});
  fs.rmSync(tmp, { recursive: true, force: true });
}
process.exit(code);
