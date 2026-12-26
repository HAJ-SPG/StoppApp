// Abnahme des Abgleichs: der echte Worker mit D1 auf diesem Rechner, zwei Geräte
// (getrennte Browserprofile). Vorher bauen:
//   dart run tool/pwa_bauen.dart --dart-define=ABGLEICH=true
//   (cd server && npm ci)
//   node tool/abnahme/abgleich.mjs
import { createRequire } from 'node:module';
import { execFileSync, spawn } from 'node:child_process';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'stoppapp-abgleich-'));
const server = path.resolve('server');
const wrangler = path.join(server, 'node_modules/wrangler/bin/wrangler.js');
const optionen = ['--config', path.join(server, 'abnahme/wrangler.jsonc'), '--persist-to', path.join(tmp, 'd1')];
const env = { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' };
const port = 8791;
const adresse = `http://localhost:${port}/`;

execFileSync('node', [wrangler, 'd1', 'migrations', 'apply', 'stoppapp', '--local', ...optionen], { env, stdio: 'pipe' });
let worker;
async function workerStarten() {
  worker = spawn('node', [wrangler, 'dev', '--local', '--port', `${port}`, '--inspector-port', '0', ...optionen],
    { env, stdio: ['ignore', 'pipe', 'pipe'], detached: true });
  let ausgabe = '';
  worker.stdout.on('data', (d) => { ausgabe += d; });
  worker.stderr.on('data', (d) => { ausgabe += d; });
  for (let i = 0; i < 120; i++) {
    if (await fetch(adresse).then((r) => r.status === 403, () => false)) return;
    await new Promise((f) => setTimeout(f, 250));
  }
  throw new Error('Worker startet nicht:\n' + ausgabe);
}
const workerStoppen = () => new Promise((f) => { worker.once('exit', f); process.kill(-worker.pid, 'SIGTERM'); });

const fehler = [];
async function geraet(name, konto = 'a@example.org') {
  const c = await chromium.launchPersistentContext(path.join(tmp, name), {
    viewport: { width: 390, height: 844 }, locale: 'de-AT', timezoneId: 'Europe/Vienna',
    args: ['--enable-unsafe-swiftshader'],
  });
  await anmelden(c, konto);
  const p = c.pages()[0] ?? await c.newPage();
  p.on('pageerror', (e) => fehler.push(`${name}: ${e.message}`));
  p.on('console', (m) => { if (/Content Security Policy/.test(m.text())) fehler.push(`${name}: ${m.text()}`); });
  return { c, p };
}
const anmelden = (c, konto = 'a@example.org') => c.addCookies([{ name: 'abnahme', value: konto, url: adresse }]);
const knopf = (p, name) => p.getByRole('button', { name });
/// Text oder Beschriftung: Flutter fasst Texte im Semantik-Baum oft zusammen.
const text = (p, t) => p.getByText(t).or(p.locator(`[aria-label*="${t}"]`));
const da = (l) => l.first().waitFor({ state: 'visible', timeout: 30000 });
const weg = (l) => l.first().waitFor({ state: 'detached', timeout: 30000 });
async function klick(l) {
  await da(l);
  await new Promise((f) => setTimeout(f, 400));
  await l.first().click();
}
/// Der andere Tab bemerkt Neues spätestens nach einer Minute oder sobald man ihn ansieht.
const ansehen = (p) => p.evaluate(() => window.dispatchEvent(new Event('online')));
const saetze = async (konto = 'a@example.org') => {
  const alle = [];
  for (let seit = 0; ;) {
    const d = await (await fetch(`${adresse}api/abgleich?seit=${seit}`, { headers: { cookie: `abnahme=${konto}`, 'x-stoppapp': '1' } })).json();
    alle.push(...d.saetze);
    if (!d.mehr) return alle;
    seit = d.nummer;
  }
};
const messungen = async () => (await saetze()).filter((s) => s.art === 'messung' && s.inhalt);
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

let handy, pc, code = 0;
try {
  await workerStarten();
  await schritt('ohne Anmeldung kommt keine Datei', async () => {
    for (const pfad of ['', 'index.html', 'main.dart.js', 'sw.js', 'manifest.json', 'icons/icon-192.png', 'api/abgleich?seit=0']) {
      const r = await fetch(adresse + pfad);
      assert.equal(r.status, 403, pfad);
      assert.ok((await r.text()).length < 100, pfad);
    }
  });
  handy = await geraet('handy');
  await schritt('App startet unter „/“, Manifest und Service Worker gehen', async () => {
    const r = await handy.p.goto(adresse);
    assert.equal(r.status(), 200);
    assert.match(r.headers()['content-security-policy'], /frame-ancestors 'none'/);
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
    await klick(handy.p.getByText('Yoga'));
    await da(knopf(handy.p, /Stopp/));
    assert.equal((await messungen()).length, 2);
    // Der Service Worker darf die Ablehnung nicht als Datei der App ablegen.
    const abgelehnt = await handy.p.evaluate(async () => {
      const treffer = [];
      for (const n of await caches.keys()) {
        const c = await caches.open(n);
        for (const r of await c.keys()) if ((await (await c.match(r)).clone().text()).includes('"fehler":"anmelden"')) treffer.push(r.url);
      }
      return treffer;
    });
    assert.deepEqual(abgelehnt, []);
    await anmelden(handy.c);
    await ansehen(handy.p);
    await weg(knopf(handy.p, 'Anmelden'));
    await warten(async () => (await messungen()).length === 3, 'Messung fehlt nach der Anmeldung');
    await ansehen(pc.p);
    await klick(knopf(pc.p, /Stopp/));
    await warten(async () => (await messungen()).every((m) => m.inhalt.stopp !== null), 'Stopp fehlt');
  });
  await schritt('Server weg und wieder da', async () => {
    await workerStoppen();
    await klick(knopf(pc.p, 'Nächste Messung'));
    await klick(pc.p.getByText('Lesen'));
    await da(knopf(pc.p, /Stopp/));
    await workerStarten();
    await ansehen(pc.p);
    await warten(async () => (await messungen()).length === 4, 'Messung fehlt nach dem Ausfall');
  });
  await schritt('Einstellungen zeigen den Abgleich', async () => {
    await klick(knopf(pc.p, 'Einstellungen'));
    await da(text(pc.p, 'Angemeldet als a@example.org'));
    await klick(knopf(pc.p, 'Jetzt abgleichen'));
    await da(text(pc.p, 'Abgeglichen: gerade eben'));
    if (process.env.BILD) await pc.p.screenshot({ path: process.env.BILD });
  });
  await schritt('anderes Konto: nichts vermischt sich', async () => {
    const vorher = (await saetze()).length;
    await anmelden(pc.c, 'b@example.org');
    await pc.p.reload();
    await klick(knopf(pc.p, 'Einstellungen'));
    await da(text(pc.p, 'angemeldet ist jemand anderes'));
    assert.equal((await saetze('b@example.org')).length, 0);
    assert.equal((await saetze()).length, vorher);
  });
  assert.deepEqual(fehler, []);
} catch (e) {
  console.error(e, fehler);
  for (const [n, g] of Object.entries({ handy, pc })) await g?.p.screenshot({ path: path.join(tmp, `${n}.png`) }).catch(() => {});
  console.error(`Bilder: ${tmp}`);
  code = 1;
} finally {
  await Promise.all([handy?.c.close(), pc?.c.close()]);
  if (worker && worker.exitCode === null) await workerStoppen();
}
if (code === 0) fs.rmSync(tmp, { recursive: true, force: true });
process.exit(code);
