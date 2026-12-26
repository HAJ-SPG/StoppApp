// Abnahme des Release-Builds im echten Browser. Vorher bauen:
//   dart run tool/pwa_bauen.dart --base-href /StoppApp/
//   node tool/abnahme/pwa.mjs
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { serverStarten } from './server.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const build = path.resolve('build/web');
const basis = '/StoppApp/';
const server = await serverStarten({ ordner: build, basis });
const herkunft = new URL(server.url).origin;
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'stoppapp-'));
const fehler = [];
const fremd = [];

async function browserStarten(profil) {
  const c = await chromium.launchPersistentContext(path.join(tmp, profil), {
    viewport: { width: 390, height: 844 }, locale: 'de-AT', timezoneId: 'Europe/Vienna',
    // Rechner ohne Grafikkarte (CI) zeichnen in Software, sonst warnt Chromium.
    args: ['--enable-unsafe-swiftshader'],
  });
  c.on('request', (r) => { if (/^https?:/.test(r.url()) && !r.url().startsWith(herkunft)) fremd.push(r.url()); });
  c.on('page', beobachten);
  c.pages().forEach(beobachten);
  return c;
}
function beobachten(p) {
  p.on('console', (m) => { if (['error', 'warning'].includes(m.type()) && !m.text().includes('GL Driver Message')) fehler.push(`${m.type()}: ${m.text()}`); });
  p.on('pageerror', (e) => fehler.push('Ausnahme: ' + e.message));
}
const knopf = (p, name) => p.getByRole('button', { name });
const da = (l) => l.first().waitFor({ state: 'visible', timeout: 30000 });
// Kurz nach einem Sheet oder Seitenwechsel nimmt die App keine Klicks an (KlickPause).
async function klick(l) {
  await da(l);
  await new Promise((f) => setTimeout(f, 400));
  await l.click();
}
/// Hält den gemeinsamen Datenbank-Worker an, als rechnete er so lange.
async function workerAnhalten(kontext, ms) {
  const cdp = await kontext.newCDPSession(kontext.pages()[0]);
  const wurzel = await kontext.browser()?.newBrowserCDPSession() ?? cdp;
  const { targetInfos } = await wurzel.send('Target.getTargets');
  const ziele = targetInfos.filter((t) => t.type === 'shared_worker');
  assert.ok(ziele.length > 0, 'kein gemeinsamer Worker');
  for (const t of ziele) {
    const { sessionId } = await wurzel.send('Target.attachToTarget', { targetId: t.targetId, flatten: false });
    await wurzel.send('Target.sendMessageToTarget', {
      sessionId,
      message: JSON.stringify({ id: 1, method: 'Runtime.evaluate',
        params: { expression: `{ const e = Date.now() + ${ms}; while (Date.now() < e); }` } }),
    });
  }
}
async function schritt(name, f) {
  const t = Date.now();
  await f();
  console.log(`ok  ${name} (${Date.now() - t} ms)`);
}

const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader'] });
let c = await browserStarten('a');
let p = c.pages()[0] ?? await c.newPage();
let code = 0;
try {
  await schritt('erster Start ohne Kette', async () => {
    await p.goto(server.url);
    await da(knopf(p, 'Erste Messung'));
  });
  await schritt('Service Worker aktiv, alle Dateien im Cache', async () => {
    await p.waitForFunction(async () => (await navigator.serviceWorker.ready).active?.state === 'activated');
    const n = await p.evaluate(async () => {
      const namen = await caches.keys();
      return [namen.length, (await (await caches.open(namen[0])).keys()).length];
    });
    assert.equal(n[0], 1);
    assert.ok(n[1] > 20, `nur ${n[1]} Dateien`);
  });
  await schritt('Manifest gültig', async () => {
    const m = await p.evaluate(async () => (await fetch(document.querySelector('link[rel=manifest]').href)).json());
    assert.equal(m.lang, 'de');
    assert.equal(m.display, 'standalone');
    assert.equal(new URL(m.start_url, server.url + 'manifest.json').href, server.url);
    assert.equal(new URL(m.scope, server.url + 'manifest.json').href, server.url);
    for (const i of m.icons) assert.ok(fs.existsSync(path.join(build, i.src)), i.src);
    const cdp = await c.newCDPSession(p);
    const { errors } = await cdp.send('Page.getAppManifest');
    assert.deepEqual(errors, []);
    const { installabilityErrors } = await cdp.send('Page.getInstallabilityErrors');
    assert.deepEqual(installabilityErrors.filter((e) => e.errorId !== 'in-incognito'), []);
  });
  await schritt('Messung über Einschieben starten', async () => {
    await klick(knopf(p, 'Erste Messung'));
    await da(p.getByRole('textbox'));
    await klick(p.getByRole('textbox'));
    await p.keyboard.type('Lesen 🥣☕✈');
    await klick(p.getByText('als neues Ereignis anlegen'));
    await da(knopf(p, /Stopp/));
  });
  await schritt('Hinweis fängt Tipps ab und verschwindet nach etwa 5 s', async () => {
    await klick(knopf(p, 'Zeitleiste'));
    await klick(knopf(p, 'Zeit korrigieren'));
    await klick(p.getByRole('button', { name: '5 Min', exact: true }).last());
    const hinweis = p.getByText('Start korrigiert');
    await da(hinweis);
    const seit = Date.now();
    await p.waitForTimeout(600);
    const box = await hinweis.first().boundingBox();
    await p.mouse.click(box.x + box.width / 4, box.y + box.height / 2);
    await p.waitForTimeout(300);
    await da(knopf(p, /stoppen/));
    await hinweis.first().waitFor({ state: 'detached', timeout: 9000 });
    assert.ok(Date.now() - seit < 8000, 'Hinweis bleibt zu lange');
    await klick(knopf(p, 'Fokus'));
  });
  await schritt('neu laden: läuft noch', async () => {
    await p.reload();
    await da(knopf(p, /Stopp/));
    await da(p.getByText('Lesen'));
  });
  await schritt('zweiter Tab wird erkannt und übernimmt', async () => {
    const q = await c.newPage();
    await q.goto(server.url);
    await da(q.getByText('Schon woanders offen'));
    await klick(knopf(q, 'Hier weitermachen'));
    await da(knopf(q, /Stopp/));
    await da(p.getByText('Schon woanders offen'));
    await q.close();
    await da(knopf(p, /Stopp/)); // rückt von selbst nach
  });
  await schritt('stoppen, neu laden, noch da', async () => {
    await klick(knopf(p, /Stopp/));
    await da(p.getByRole('button', { name: 'Nächste Messung' }));
    await p.reload();
    await da(p.getByRole('button', { name: 'Nächste Messung' }));
    await klick(p.getByRole('tab', { name: /Kalender/ }).or(knopf(p, /Kalender/)).first());
    await da(p.getByText(/Lesen/));
  });
  await schritt('Browser-Neustart: Daten noch da', async () => {
    await c.close();
    c = await browserStarten('a');
    p = c.pages()[0] ?? await c.newPage();
    await p.goto(server.url);
    await da(p.getByRole('button', { name: 'Nächste Messung' }));
    await klick(p.getByRole('tab', { name: /Kalender/ }).or(knopf(p, /Kalender/)).first());
    await da(p.getByText(/Lesen/));
  });
  // Eigene Profile, deshalb gleichzeitig.
  await Promise.all([
    schritt('stummer Datenbank-Worker: ein frischer springt ein', async () => {
      const q = await browserStarten('b');
      try {
        const s = q.pages()[0] ?? await q.newPage();
        // Wie manchmal nach einem Fassungswechsel: Der gemeinsame Worker antwortet nie.
        await s.addInitScript(() => {
          const Echt = window.SharedWorker;
          window.SharedWorker = function (url, name) {
            return String(url).includes('?') ? new Echt(url, name) : { port: new MessageChannel().port1 };
          };
        });
        await s.goto(server.url);
        await da(knopf(s, 'Erste Messung'));
      } finally {
        await q.close();
      }
    }),
    schritt('Übernahme von einem Tab, dessen Datenbank-Worker hängt: nichts geht verloren', async () => {
      const q = await browserStarten('c');
      try {
        const eins = q.pages()[0] ?? await q.newPage();
        await eins.goto(server.url);
        await klick(knopf(eins, 'Erste Messung'));
        await da(eins.getByRole('textbox'));
        await klick(eins.getByRole('textbox'));
        await eins.keyboard.type('Lesen');
        await klick(eins.getByText('als neues Ereignis anlegen'));
        await da(knopf(eins, /Stopp/));
        await eins.waitForTimeout(1000);
        await workerAnhalten(q, 10000);
        await klick(knopf(eins, /Stopp/)); // wartet jetzt im Worker
        const zwei = await q.newPage();
        await zwei.goto(server.url);
        await da(zwei.getByText('Schon woanders offen'));
        await klick(knopf(zwei, 'Hier weitermachen'));
        // Der alte Tab sagt, dass seine letzte Änderung vielleicht fehlt. Alles
        // Gespeicherte ist da, und es bleibt bei einem einzigen Worker.
        await da(eins.getByText(/vielleicht nicht gespeichert/));
        await da(knopf(zwei, /Stopp|Nächste Messung/));
        assert.equal(await zwei.evaluate(async () => (await navigator.locks.query()).held
          .filter((l) => l.name.startsWith('stoppapp-worker:')).length), 1, 'Datenbank-Worker');
        if (await knopf(zwei, /Stopp/).count()) await klick(knopf(zwei, /Stopp/).first());
        await da(knopf(zwei, 'Nächste Messung'));
        await zwei.waitForTimeout(500);
        await eins.close();
        await zwei.reload();
        await da(knopf(zwei, 'Nächste Messung'));
        await da(zwei.getByText(/Lesen/));
      } finally {
        await q.close();
      }
    }),
    schritt('ohne gemeinsamen Worker (Android): hängt er beim Schreiben, überschreibt er später nichts', async () => {
      const k = await browser.newContext({ locale: 'de-AT' });
      const s = await k.newPage();
      await s.addInitScript(() => { delete window.SharedWorker; });
      await s.goto(server.url);
      const messen = async (name, start) => {
        await klick(knopf(s, start));
        await da(s.getByRole('textbox'));
        await klick(s.getByRole('textbox'));
        await s.keyboard.type(name);
        await klick(s.getByText('als neues Ereignis anlegen'));
        await da(knopf(s, /Stopp/));
        await s.waitForTimeout(800);
      };
      await messen('Eins', 'Erste Messung');
      // Bleibt beim nächsten Schreiben 20 s stehen und schriebe danach weiter.
      for (const w of s.workers()) {
        await w.evaluate(() => {
          const echt = IDBDatabase.prototype.transaction;
          let schon = false;
          IDBDatabase.prototype.transaction = function (was, modus, ...rest) {
            if (modus === 'readwrite' && !schon) {
              schon = true;
              const ende = Date.now() + 20000;
              while (Date.now() < ende);
            }
            return echt.call(this, was, modus, ...rest);
          };
        });
      }
      const seit = Date.now();
      await klick(knopf(s, /Stopp/));
      await klick(knopf(s, 'Erneut speichern'));
      await knopf(s, 'Erneut speichern').waitFor({ state: 'detached', timeout: 15000 });
      await messen('Zwei', 'Nächste Messung');
      await s.waitForTimeout(Math.max(1000, 22000 - (Date.now() - seit)));
      await s.reload();
      await da(knopf(s, /Stopp, Zwei/));
      await k.close();
    }),
    schritt('ohne gemeinsamen Worker: hängt er beim allerersten Anlegen, überschreibt er den anderen Tab später nicht', async () => {
      const k = await browser.newContext({ locale: 'de-AT', serviceWorkers: 'block' });
      const inhalt = fs.readFileSync(path.join(build, 'drift_worker.js'), 'utf8');
      let erster = true;
      // Der Worker des ersten Tabs bleibt beim dritten Schreiben 22 s stehen.
      await k.route('**/drift_worker.js*', (r) => {
        const vorspann = erster ? `{const echt = IDBDatabase.prototype.transaction; let n = 0;
          IDBDatabase.prototype.transaction = function (was, modus, ...rest) {
            if (modus === 'readwrite' && ++n === 3) { const ende = Date.now() + 22000; while (Date.now() < ende); }
            return echt.call(this, was, modus, ...rest);
          };}` : '';
        erster = false;
        r.fulfill({ contentType: 'text/javascript', body: vorspann + inhalt });
      });
      const oeffnen = async () => {
        const s = await k.newPage();
        await s.addInitScript(() => { delete window.SharedWorker; });
        await s.goto(server.url);
        return s;
      };
      const seit = Date.now();
      const a = await oeffnen();
      await a.waitForTimeout(2500);
      assert.equal(await knopf(a, 'Erste Messung').count(), 0, 'der erste Tab sollte hängen');
      const b = await oeffnen();
      await klick(knopf(b, 'Hier weitermachen'));
      await klick(knopf(b, 'Erste Messung'));
      await klick(b.getByRole('textbox'));
      await b.keyboard.type('Eins');
      await klick(b.getByText('als neues Ereignis anlegen'));
      await da(knopf(b, /Stopp/));
      await b.waitForTimeout(Math.max(1000, 26000 - (Date.now() - seit)));
      await a.close();
      await b.reload();
      await da(knopf(b, /Stopp, Eins/));
      assert.ok(!(await b.evaluate(() => navigator.locks.query())).held.some((l) => l.name === 'stoppapp-schreibt'), 'Schreibwache wieder frei');
      await k.close();
    }),
    schritt('beschädigte Dateien im Cache: Meldung, „Neu laden“ heilt', async () => {
      const k = await browser.newContext({ locale: 'de-AT' });
      const s = await k.newPage();
      await s.goto(server.url);
      await da(knopf(s, 'Erste Messung'));
      await s.waitForFunction(async () => (await navigator.serviceWorker.ready).active?.state === 'activated');
      for (const [datei, wieder] of [['main.dart.js', 'Neu laden'], ['canvaskit/canvaskit.wasm', 'Neu laden'], ['sqlite3.wasm', 'Erneut versuchen']]) {
        await s.evaluate(async (d) => {
          const [name] = await caches.keys();
          await (await caches.open(name)).put(new URL(d, location.href).href, new Response('{kaputt'));
        }, datei);
        await s.reload();
        await klick(knopf(s, wieder));
        await da(knopf(s, 'Erste Messung'));
      }
      // Ohne index.html gäbe es auch keine Meldung, die Seite kommt gleich neu.
      await s.evaluate(async () => {
        const [name] = await caches.keys();
        await (await caches.open(name)).put(new URL('index.html', location.href).href,
          new Response('{kaputt', { headers: { 'content-type': 'text/html' } }));
      });
      await s.reload();
      await da(knopf(s, 'Erste Messung'));
      await s.evaluate(async () => {
        const [name] = await caches.keys();
        await (await caches.open(name)).put(new URL('pwa.js', location.href).href, new Response('{kaputt'));
      });
      await s.reload();
      await da(knopf(s, 'Erste Messung'));
      assert.ok(await s.evaluate(() => !!window.stoppappPwa), 'pwa.js kommt neu');
      await k.close();
    }),
    schritt('ungültiger Name: Das Feld bekommt den Fokus wirklich zurück, gehaltene Eingabetaste schickt nichts ab', async () => {
      const k = await browser.newContext({ serviceWorkers: 'block', locale: 'de-AT', hasTouch: true });
      const s = await k.newPage();
      await s.goto(server.url);
      await klick(knopf(s, /Ketten/));
      const leer = s.getByText('Der Name darf nicht leer sein.');
      const feld = s.getByRole('textbox');
      const oeffnen = [
        [/Neue Kette/, 'Speichern'],
        [/Neues Ereignis/, 'Anlegen'],
      ];
      for (const [neu, speichern] of oeffnen) {
        if (speichern === 'Anlegen') await klick(s.getByRole('tab', { name: /Ereignisse/ }).or(knopf(s, /Ereignisse/)));
        const arten = { finger: (l) => l.tap(), maus: (l) => l.click(), vorleser: (l) => l.evaluate((e) => { e.focus(); e.click(); }) };
        for (const [art, druecken] of Object.entries(arten)) {
          await klick(knopf(s, neu));
          await da(feld);
          await s.waitForTimeout(700);
          await druecken(knopf(s, speichern).first());
          await da(leer);
          await s.waitForTimeout(700);
          await s.keyboard.type('Abc');
          await s.waitForTimeout(200);
          assert.equal(await feld.inputValue(), 'Abc', `${speichern}, ${art}`);
          await s.keyboard.press('Escape');
          await feld.waitFor({ state: 'detached' });
          await s.waitForTimeout(400);
        }
        await knopf(s, neu).first().focus();
        for (let i = 0; i < 12; i++) { await s.keyboard.down('Enter'); await s.waitForTimeout(i ? 40 : 500); }
        await s.keyboard.up('Enter');
        await da(feld);
        assert.equal(await leer.count(), 0, `${speichern}: gehaltene Eingabetaste`);
        await s.keyboard.press('Enter');
        await da(leer);
        await s.keyboard.type('Xyz');
        assert.equal(await feld.inputValue(), 'Xyz');
        await s.keyboard.press('Escape');
        await feld.waitFor({ state: 'detached' });
      }
      await k.close();
    }),
    schritt('unbrauchbare Sprachangabe des Browsers', async () => {
      const k = await browser.newContext({ serviceWorkers: 'block' });
      const s = await k.newPage();
      await s.addInitScript(() => {
        for (const [n, value] of [['language', 'en-US@posix'], ['languages', ['en-US@posix']]]) {
          Object.defineProperty(navigator, n, { value, configurable: true });
        }
      });
      await s.goto(server.url);
      await da(knopf(s, 'Erste Messung'));
      await k.close();
    }),
    ...['flutter_bootstrap.js', 'main.dart.js', 'canvaskit.wasm'].map((datei) =>
      schritt(`abgebrochenes erstes Laden (${datei}): Meldung, „Neu laden“ hilft`, async () => {
        const k = await browser.newContext({ serviceWorkers: 'block', locale: 'de-AT' });
        const s = await k.newPage();
        const verlauf = [];
        s.on('console', (m) => verlauf.push(m.text().slice(0, 200)));
        s.on('pageerror', (e) => verlauf.push('Ausnahme: ' + e.message));
        s.on('response', (r) => verlauf.push(`${r.status()} ${r.url().split('/').pop()}`));
        s.on('requestfailed', (r) => verlauf.push(`gescheitert ${r.url()} ${r.failure()?.errorText}`));
        await s.route('**/' + datei, (r) => r.abort());
        await s.goto(server.url);
        await da(knopf(s, 'Neu laden'));
        await s.unroute('**/' + datei);
        await klick(knopf(s, 'Neu laden'));
        await da(knopf(s, 'Erste Messung')).catch(async (e) => {
          console.error(datei, verlauf, await s.evaluate(async () => [document.body.innerHTML.slice(0, 600),
            JSON.stringify(await navigator.locks.query())]).catch(String));
          throw e;
        });
        await k.close();
      })),
  ]);
  await schritt('offline neu laden', async () => {
    await c.setOffline(true);
    await server.schliessen();
    await p.reload();
    await da(p.getByRole('button', { name: 'Nächste Messung' }));
    await c.setOffline(false);
  });
  assert.deepEqual(fremd, [], 'fremde Server');
  assert.deepEqual(fehler, [], 'Konsole');
  console.log('Abnahme bestanden, keine Konsolenmeldungen, keine fremden Server.');
} catch (e) {
  code = 1;
  console.error('FEHLGESCHLAGEN:', e.message);
  console.error('Konsole:', fehler, 'Fremd:', fremd);
  await p.screenshot({ path: path.join(tmp, 'fehler.png') }).catch(() => {});
  console.error('Bild:', path.join(tmp, 'fehler.png'));
} finally {
  await c.close();
  await browser.close();
  await server.schliessen().catch(() => {});
}
process.exit(code);
