// Abnahme des Abgleichs: der echte Worker mit D1 auf diesem Rechner, zwei Geräte
// (getrennte Browserprofile), Anmeldung mit echtem Zugangscode. Vorher bauen:
//   node tool/pwa_bauen.mjs --abgleich
//   (cd server && npm ci)
//   node tool/abnahme/abgleich.mjs
import { createRequire } from 'node:module';
import { execFileSync, spawn } from 'node:child_process';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'stoppapp-abgleich-'));
const server = path.resolve('server');
const wrangler = path.join(server, 'node_modules/wrangler/bin/wrangler.js');
const ablage = path.join(tmp, 'd1');
const optionen = ['--config', path.join(server, 'wrangler.jsonc'), '--persist-to', ablage];
const env = { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' };
const port = 8791;
const adresse = `http://localhost:${port}/`;

execFileSync('node', [wrangler, 'd1', 'migrations', 'apply', 'stoppapp-db', '--local', ...optionen], { env, stdio: 'pipe' });
/// Legt über das echte Skript einen Code an, wie später die Eigentümerin.
const code = (benutzer, ...mehr) => execFileSync('node', [path.join(server, 'skripte/zugangscode.mjs'), 'neu', '--lokal',
  '--ablage', ablage, '--benutzer', benutzer, ...mehr], { env, encoding: 'utf8' }).trim();
const codes = { haupt: code('haupt'), andere: code('andere') };
let worker;
async function workerStarten() {
  worker = spawn('node', [wrangler, 'dev', '--local', '--port', `${port}`, '--inspector-port', '0', ...optionen],
    { env, stdio: ['ignore', 'pipe', 'pipe'], detached: process.platform !== 'win32' });
  let ausgabe = '';
  worker.stdout.on('data', (d) => { ausgabe += d; });
  worker.stderr.on('data', (d) => { ausgabe += d; });
  for (let i = 0; i < 120; i++) {
    if (await fetch(adresse).then((r) => r.status === 403, () => false)) return;
    await new Promise((f) => setTimeout(f, 250));
  }
  throw new Error('Worker startet nicht:\n' + ausgabe);
}
const workerStoppen = () => new Promise((f) => { worker.once('exit', f); 
  if (process.platform === 'win32') execFileSync('taskkill', ['/T', '/F', '/PID', `${worker.pid}`], { stdio: 'ignore' }); else process.kill(-worker.pid, 'SIGTERM');
});

const fehler = [];
async function geraet(name) {
  const c = await chromium.launchPersistentContext(path.join(tmp, name), {
    viewport: { width: 390, height: 844 }, locale: 'de-AT', timezoneId: 'Europe/Vienna',
  });
  const p = c.pages()[0] ?? await c.newPage();
  p.on('pageerror', (e) => fehler.push(`${name}: ${e.message}`));
  p.on('console', (m) => { if (/Content Security Policy/.test(m.text())) fehler.push(`${name}: ${m.text()}`); });
  return { c, p };
}
/// Füllt die Anmeldeseite aus, auf der [p] gerade steht.
async function anmelden(p, eingabe = codes.haupt, name = '') {
  await p.getByLabel('Zugangscode').fill(eingabe);
  await p.getByLabel('Name dieses Geräts').fill(name);
  await p.getByRole('button', { name: 'Anmelden' }).click();
}
const knopf = (p, name) => p.getByRole('button', { name });
const text = (p, t) => p.getByText(t);
const auswahl = (p, t) => p.getByRole('dialog').getByText(t, { exact: true });
const da = (l) => l.first().waitFor({ state: 'visible', timeout: 30000 });
const weg = (l) => l.first().waitFor({ state: 'detached', timeout: 30000 });
const klick = (l) => l.first().click();
/// Der andere Tab bemerkt Neues spätestens nach einer Minute oder sobald man ihn ansieht.
const ansehen = (p) => p.evaluate(() => window.dispatchEvent(new Event('online')));
const beobachter = {};
/// Eine eigene Anmeldung ohne Browser, um in die Datenbank zu sehen.
async function sitzung(konto) {
  while (!beobachter[konto]) {
    const r = await fetch(`${adresse}anmelden`, {
      method: 'POST', redirect: 'manual', headers: { origin: adresse.slice(0, -1) }, body: new URLSearchParams({ code: codes[konto], geraet: 'Abnahme' }),
    });
    if (r.status === 429) {
      // Der ganze Lauf meldet sich elfmal an. Fällt das in eine Uhrminute, greift die Drossel zu Recht.
      await new Promise((f) => setTimeout(f, 60500 - (Date.now() % 60000)));
      continue;
    }
    assert.equal(r.status, 303);
    beobachter[konto] = r.headers.get('set-cookie').split(';')[0];
  }
  return beobachter[konto];
}
const saetze = async (konto = 'haupt') => {
  const alle = [];
  for (let seit = 0; ;) {
    const d = await (await fetch(`${adresse}api/abgleich?seit=${seit}`, { headers: { cookie: await sitzung(konto), 'x-stoppapp': '1' } })).json();
    alle.push(...d.saetze);
    if (!d.mehr) return alle;
    seit = d.nummer;
  }
};
const messungen = async () => (await saetze()).filter((s) => s.art === 'messung' && s.inhalt);
/// Namen von Ereignissen, die roh im Speicher des Browsers stehen.
const reste = (p) => p.evaluate(async () => {
  const gefunden = new Set();
  for (const { name, version } of await indexedDB.databases()) {
    const db = await new Promise((ok, nein) => { const r = indexedDB.open(name, version); r.onsuccess = () => ok(r.result); r.onerror = nein; });
    for (const ablage of db.objectStoreNames) {
      const alles = await new Promise((ok, nein) => { const r = db.transaction(ablage).objectStore(ablage).getAll(); r.onsuccess = () => ok(r.result); r.onerror = nein; });
      for (const wert of alles) {
        const text = JSON.stringify(wert);
        for (const wort of ['Lesen', 'Yoga']) if (text.includes(wort)) gefunden.add(wort);
      }
    }
    db.close();
  }
  return [...gefunden];
});
async function warten(f, was) {
  for (let i = 0; i < 60; i++) {
    if (await f()) return;
    await new Promise((x) => setTimeout(x, 250));
  }
  assert.fail(was);
}
async function schritt(name, f) {
  const t = Date.now();
  await f();
  console.log(`ok  ${name} (${Date.now() - t} ms)`);
}

let handy, pc, ergebnis = 0;
try {
  await workerStarten();
  await schritt('ohne Anmeldung kommt keine Datei', async () => {
    for (const pfad of ['js/app.js', 'stil.css', 'sw.js', 'manifest.json', 'icons/icon-192.png', 'api/abgleich?seit=0']) {
      const r = await fetch(adresse + pfad);
      assert.equal(r.status, 403, pfad);
      assert.equal(await r.text(), '{"fehler":"anmelden"}', pfad);
    }
    const seite = await (await fetch(adresse)).text();
    assert.match(seite, /Zugangscode/);
    assert.doesNotMatch(seite, /\ssrc=/);
  });
  handy = await geraet('handy');
  await schritt('Anmeldung: falscher Code, dann der richtige klein und ohne Striche', async () => {
    await handy.p.goto(adresse);
    if (process.env.BILDER) {
      await handy.p.screenshot({ path: path.join(process.env.BILDER, 'anmeldung-hell.png') });
      await handy.p.emulateMedia({ colorScheme: 'dark' });
      await handy.p.screenshot({ path: path.join(process.env.BILDER, 'anmeldung-dunkel.png') });
      await handy.p.emulateMedia({ colorScheme: 'light' });
    }
    await anmelden(handy.p, codes.haupt.slice(0, -1) + (codes.haupt.endsWith('A') ? 'C' : 'A'));
    await da(handy.p.getByText('Der Zugangscode stimmt nicht'));
    if (process.env.BILDER) await handy.p.screenshot({ path: path.join(process.env.BILDER, 'anmeldung-falsch.png') });
    await anmelden(handy.p, codes.haupt.toLowerCase().replaceAll('-', ''), 'Mein Handy');
    await da(knopf(handy.p, 'Erste Messung'));
    assert.equal(handy.p.url(), adresse);
    const [c, ...mehr] = await handy.c.cookies();
    assert.equal(mehr.length, 0);
    assert.deepEqual([c.name, c.httpOnly, c.secure, c.sameSite, c.path], ['__Host-stoppapp', true, true, 'Lax', '/']);
    assert.ok(c.expires - Date.now() / 1000 > 360 * 86400);
    assert.equal(await handy.p.evaluate(() => document.cookie), '');
  });
  await schritt('App startet unter „/“, Manifest und Service Worker gehen', async () => {
    const r = await fetch(adresse, { headers: { cookie: await sitzung('haupt') } });
    assert.equal(r.status, 200);
    assert.match(r.headers.get('content-security-policy'), /script-src 'self'.*frame-ancestors 'none'/);
    await handy.p.reload();
    await da(knopf(handy.p, 'Erste Messung'));
    await handy.p.waitForFunction(async () => (await navigator.serviceWorker.ready).active?.state === 'activated');
    const cdp = await handy.c.newCDPSession(handy.p);
    assert.deepEqual((await cdp.send('Page.getAppManifest')).errors, []);
    const { installabilityErrors } = await cdp.send('Page.getInstallabilityErrors');
    assert.deepEqual(installabilityErrors.filter((e) => e.errorId !== 'in-incognito'), []);
  });
  await schritt('am Handy starten', async () => {
    await klick(knopf(handy.p, 'Erste Messung'));
    await klick(handy.p.getByRole('textbox'));
    await handy.p.keyboard.type('Lesen');
    await klick(handy.p.getByText('als neues Ereignis anlegen'));
    await da(knopf(handy.p, /Stopp/));
    await warten(async () => (await messungen()).length === 1, 'Messung kommt nicht an');
  });
  pc = await geraet('pc');
  await schritt('am PC läuft sie und wird gestoppt', async () => {
    await pc.p.goto(adresse);
    await anmelden(pc.p);
    await klick(knopf(pc.p, /Stopp/));
    await warten(async () => (await messungen())[0].inhalt.stopp !== null, 'Stopp kommt nicht an');
    await ansehen(handy.p);
    await da(knopf(handy.p, 'Nächste Messung'));
  });
  await schritt('offline messen, danach abgleichen', async () => {
    await handy.c.setOffline(true);
    await klick(knopf(handy.p, 'Nächste Messung'));
    await klick(handy.p.getByRole('textbox'));
    await handy.p.keyboard.type('Yoga');
    await klick(handy.p.getByText('als neues Ereignis anlegen'));
    await klick(knopf(handy.p, /Stopp/));
    await handy.p.waitForTimeout(1500);
    assert.equal((await messungen()).length, 1);
    await handy.p.reload();
    await da(knopf(handy.p, 'Nächste Messung'));
    await handy.c.setOffline(false);
    await ansehen(handy.p);
    await warten(async () => (await messungen()).length === 2, 'offline Gemessenes fehlt');
  });
  await schritt('Anmeldung abgelaufen: App läuft weiter und holt alles nach', async () => {
    await handy.c.clearCookies();
    await handy.p.reload();
    await da(knopf(handy.p, 'Anmelden'));
    await klick(knopf(handy.p, 'Nächste Messung'));
    await klick(auswahl(handy.p, 'Yoga'));
    await da(knopf(handy.p, /Stopp/));
    assert.equal((await messungen()).length, 2);
    // Der Service Worker darf die Ablehnung nicht als Datei der App ablegen.
    const abgelehnt = await handy.p.evaluate(async () => {
      const treffer = [];
      for (const n of await caches.keys()) {
        const c = await caches.open(n);
        for (const r of await c.keys()) if (/"fehler":"anmelden"|name="code"/.test(await (await c.match(r)).clone().text())) treffer.push(r.url);
      }
      return treffer;
    });
    assert.deepEqual(abgelehnt, []);
    await handy.c.setOffline(true);
    await klick(knopf(handy.p, 'Anmelden'));
    await da(text(handy.p, 'gerade nicht erreichbar'));
    await handy.c.setOffline(false);
    await ansehen(handy.p);
    await klick(knopf(handy.p, 'Anmelden'));
    await klick(handy.p.getByRole('link', { name: 'Zurück zur App' }));
    await da(knopf(handy.p, /Stopp/));
    await klick(knopf(handy.p, 'Anmelden'));
    await handy.p.waitForURL(`${adresse}anmelden`);
    await anmelden(handy.p, codes.haupt, 'Handy neu');
    await da(knopf(handy.p, /Stopp/));
    await warten(async () => (await messungen()).length === 3, 'Messung fehlt nach der Anmeldung');
    await ansehen(pc.p);
    await klick(knopf(pc.p, /Stopp/));
    await warten(async () => (await messungen()).every((m) => m.inhalt.stopp !== null), 'Stopp fehlt');
  });
  await schritt('eigene Kettenfarbe kommt am anderen Gerät an', async () => {
    const nav = (p, t) => klick(p.getByRole('navigation', { name: 'Bereiche' }).getByRole('button', { name: t }));
    await nav(pc.p, 'Ketten');
    await klick(knopf(pc.p, 'Neue Kette'));
    await pc.p.getByLabel('Name').fill('Bunt');
    await pc.p.getByLabel('Eigene Farbe').first().fill('#3f7f86');
    await klick(knopf(pc.p, 'Speichern'));
    await warten(async () => (await saetze()).some((s) => s.art === 'kette' && s.inhalt?.farbe === 0x13f7f86), 'Farbe kommt nicht an');
    await ansehen(handy.p);
    await nav(handy.p, 'Ketten');
    await da(knopf(handy.p, /^Bunt/));
    assert.equal(await handy.p.locator('.kette .bandreihe').first().evaluate((e) => getComputedStyle(e).getPropertyValue('--k')), '#3f7f86');
    await klick(knopf(pc.p, 'Mehr'));
    await klick(knopf(pc.p, 'Kette löschen'));
    await klick(pc.p.getByRole('dialog').getByRole('button', { name: 'Löschen', exact: true }));
    await warten(async () => !(await saetze()).some((x) => x.art === 'kette' && x.inhalt), 'Löschen kommt nicht an');
    await nav(handy.p, 'Heute');
    await nav(pc.p, 'Heute');
    await ansehen(handy.p);
    await da(knopf(handy.p, 'Nächste Messung'));
  });
  await schritt('Server weg und wieder da', async () => {
    await workerStoppen();
    await klick(knopf(pc.p, 'Nächste Messung'));
    await klick(auswahl(pc.p, 'Lesen'));
    await da(knopf(pc.p, /Stopp/));
    await workerStarten();
    await ansehen(pc.p);
    await warten(async () => (await messungen()).length === 4, 'Messung fehlt nach dem Ausfall');
  });
  await schritt('Einstellungen zeigen den Abgleich', async () => {
    await klick(knopf(pc.p, 'Einstellungen'));
    await da(text(pc.p, 'Mein Handy'));
    await klick(knopf(pc.p, 'Jetzt abgleichen'));
    await da(text(pc.p, 'Abgeglichen: gerade eben'));
    if (process.env.BILDER) {
      await pc.p.mouse.move(195, 500);
      await pc.p.mouse.wheel(0, 400);
      await pc.p.waitForTimeout(500);
      await pc.p.screenshot({ path: path.join(process.env.BILDER, 'einstellungen.png') });
    }
  });
  await schritt('Escape schließt jeden Dialog, auch direkt nach dem Öffnen', async () => {
    for (let i = 0; i < 8; i++) {
      await klick(knopf(pc.p, 'Überall abmelden'));
      await da(knopf(pc.p, 'Daten entfernen'));
      await pc.p.waitForTimeout(100 + 100 * i);
      await pc.p.keyboard.press('Escape');
      await knopf(pc.p, 'Daten entfernen').waitFor({ state: 'detached', timeout: 3000 });
    }
  });
  await schritt('Handy vom PC aus abmelden: Daten bleiben dort, Abgleich endet', async () => {
    await klick(pc.p.getByRole('button', { name: 'Handy neu abmelden' }));
    await klick(pc.p.getByRole('button', { name: 'Abmelden', exact: true }));
    await weg(text(pc.p, 'Handy neu'));
    await ansehen(handy.p);
    await da(knopf(handy.p, 'Anmelden'));
  });
  await schritt('Datei der App fehlt und keine Anmeldung: Es gibt einen Weg zur Anmeldung', async () => {
    await handy.p.evaluate(async () => {
      for (const n of await caches.keys()) await (await caches.open(n)).delete(new URL('js/app.js', document.baseURI).href);
    });
    await handy.p.reload();
    await klick(knopf(handy.p, 'Anmelden'));
    await handy.p.waitForURL(`${adresse}anmelden`);
    await handy.p.getByRole('button', { name: 'Code anzeigen' }).click();
    await anmelden(handy.p);
    await klick(knopf(handy.p, 'Einstellungen'));
    await da(text(handy.p, 'Abgeglichen: gerade eben'));
    await handy.p.reload();
  });
  await schritt('neuer Code: der alte gilt nicht mehr, alle sind abgemeldet', async () => {
    const alt = codes.haupt;
    codes.haupt = code('haupt', '--alle-abmelden');
    delete beobachter.haupt;
    await handy.p.reload();
    await klick(knopf(handy.p, 'Anmelden'));
    await handy.p.waitForURL(`${adresse}anmelden`);
    await anmelden(handy.p, alt);
    await da(handy.p.getByText('Der Zugangscode stimmt nicht'));
    await anmelden(handy.p);
    await klick(knopf(handy.p, 'Einstellungen'));
    await da(text(handy.p, 'Abgeglichen: gerade eben'));
  });
  await schritt('andere Person am PC: nichts vermischt sich', async () => {
    const vorher = (await saetze()).length;
    await pc.p.reload();
    await klick(knopf(pc.p, 'Anmelden'));
    await pc.p.waitForURL(`${adresse}anmelden`);
    await anmelden(pc.p, codes.andere);
    await da(text(pc.p, 'Kein Abgleich'));
    await klick(knopf(pc.p, 'Einstellungen'));
    await da(text(pc.p, 'gehören zu einem anderen Zugangscode'));
    assert.equal((await saetze('andere')).length, 0);
    assert.equal((await saetze()).length, vorher);
    await klick(knopf(pc.p, 'Daten hier entfernen'));
    await klick(pc.p.getByRole('button', { name: 'Entfernen', exact: true }));
    await da(text(pc.p, 'Abgeglichen: gerade eben'));
    assert.equal((await saetze()).length, vorher);
  });
  await schritt('Einbetten geht nicht, auch nicht aus dem Service Worker', async () => {
    // Gleiche Site, andere Herkunft: Der Service Worker ist hier derselbe.
    const fremd = http.createServer((_, r) => { r.setHeader('content-type', 'text/html'); r.end(`<iframe src="${adresse}"></iframe>`); });
    await new Promise((f) => fremd.listen(0, 'localhost', f));
    const p = await handy.c.newPage();
    await p.goto(`http://localhost:${fremd.address().port}/`);
    await p.waitForTimeout(1500);
    assert.ok(!p.frames().some((f) => f.url().startsWith(adresse)), 'App ist eingebettet');
    await p.close();
    fremd.close();
  });
  await schritt('dieses Gerät abmelden und Daten entfernen', async () => {
    const vorher = (await saetze()).length;
    assert.notDeepEqual(await reste(handy.p), []);
    await klick(handy.p.getByRole('button', { name: /abmelden$/ }).filter({ hasNotText: 'Überall' }));
    await klick(knopf(handy.p, 'Daten entfernen'));
    await da(text(handy.p, 'Anmeldung nötig'));
    await handy.p.reload();
    await klick(knopf(handy.p, 'Zurück'));
    await da(knopf(handy.p, 'Erste Messung'));
    assert.equal((await handy.c.cookies()).length, 0);
    assert.deepEqual(await reste(handy.p), [], 'Entferntes ist noch lesbar');
    assert.equal((await saetze()).length, vorher);
  });
  assert.deepEqual(fehler, []);
} catch (e) {
  console.error(e, fehler);
  for (const [n, g] of Object.entries({ handy, pc })) await g?.p.screenshot({ path: path.join(tmp, `${n}.png`) }).catch(() => {});
  console.error(`Bilder: ${tmp}`);
  ergebnis = 1;
} finally {
  await Promise.all([handy?.c.close(), pc?.c.close()]);
  if (worker && worker.exitCode === null) await workerStoppen();
}
if (ergebnis === 0) fs.rmSync(tmp, { recursive: true, force: true });
process.exit(ergebnis);
