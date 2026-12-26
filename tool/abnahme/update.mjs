// Prüft, wie eine neue Fassung ankommt. Vorher bauen wie bei pwa.mjs.
//   node tool/abnahme/update.mjs
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { serverStarten } from './server.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const build = path.resolve('build/web');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'stoppapp-'));

/// Kopie des Builds mit geänderter version.json, als wäre neu gebaut worden.
function fassung(name, { kaputt = false, veraltet = false } = {}) {
  const ziel = path.join(tmp, name);
  fs.cpSync(build, ziel, { recursive: true });
  const inhalt = JSON.stringify({ app_name: 'stoppapp', version: name, build_number: '1', package_name: 'stoppapp' });
  fs.writeFileSync(path.join(ziel, 'version.json'), inhalt);
  const summe = crypto.createHash('sha256').update(inhalt).digest('hex').slice(0, 16);
  const sw = path.join(ziel, 'sw.js');
  fs.writeFileSync(sw, fs.readFileSync(sw, 'utf8')
    .replace(/VERSION = '[^']*'/, `VERSION = '${name}'`)
    .replace(/"version\.json":"[^"]*"/, `"version.json":"${summe}"`));
  // Der Zwischenspeicher liefert noch die alte Datei zur neuen Prüfsumme.
  if (veraltet) fs.copyFileSync(path.join(build, 'version.json'), path.join(ziel, 'version.json'));
  if (kaputt) fs.rmSync(path.join(ziel, 'version.json'));
  return ziel;
}

const server = await serverStarten({ ordner: fassung('1.0.1'), basis: '/StoppApp/' });
const c = await chromium.launchPersistentContext(path.join(tmp, 'profil'), {
  viewport: { width: 390, height: 844 }, locale: 'de-AT', timezoneId: 'Europe/Vienna',
  args: ['--enable-unsafe-swiftshader'],
});
const p = c.pages()[0] ?? await c.newPage();
const meldungen = [];
c.on('console', (m) => meldungen.push(`${m.type()}: ${m.text().slice(0, 300)}`));
c.on('weberror', (e) => meldungen.push('Ausnahme: ' + e.error().message));
c.on('requestfailed', (r) => meldungen.push(`Anfrage: ${r.url()} ${r.failure()?.errorText}`));
const da = (l) => l.first().waitFor({ state: 'visible', timeout: 30000 });
const version = (q) => q.evaluate(async () => (await (await fetch('version.json')).json()).version);
const nachsehen = (q) => q.evaluate(async () => { await (await navigator.serviceWorker.getRegistration()).update(); });
const ok = (t) => console.log('ok ', t);
let code = 0;
try {
  await p.goto(server.url);
  await da(p.getByRole('button', { name: 'Erste Messung' }));
  await p.evaluate(() => navigator.serviceWorker.ready);
  await p.getByRole('button', { name: 'Erste Messung' }).click();
  await p.waitForTimeout(400); // KlickPause der App
  await p.getByRole('textbox').click();
  await p.keyboard.type('Lesen');
  await p.getByText('als neues Ereignis anlegen').click();
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await version(p), '1.0.1');

  server.ordner = fassung('1.0.2', { kaputt: true });
  await nachsehen(p).catch(() => {});
  await p.waitForTimeout(1500);
  await p.reload();
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await version(p), '1.0.1');
  ok('unvollständige Fassung wird nicht übernommen');

  server.ordner = fassung('1.0.2b', { veraltet: true });
  await nachsehen(p).catch(() => {});
  await p.waitForTimeout(1500);
  await p.reload();
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await version(p), '1.0.1');
  ok('eine Fassung mit veralteter Datei wird nicht übernommen');

  server.ordner = fassung('1.0.3');
  server.anfragen.length = 0;
  await nachsehen(p);
  await da(p.getByRole('button', { name: 'Neu laden' }));
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await version(p), '1.0.1');
  assert.ok(!server.anfragen.some((a) => a.endsWith('canvaskit.wasm')), 'Unverändertes neu geladen');
  ok('neue Fassung meldet sich, Messung läuft ungestört weiter, nur Geändertes geladen');

  await Promise.all([p.waitForEvent('load'), p.getByRole('button', { name: 'Neu laden' }).click()]);
  await p.waitForFunction(async () => (await (await fetch('version.json')).json()).version === '1.0.3');
  await da(p.getByRole('button', { name: /Stopp/ }));
  await p.waitForFunction(async () => (await caches.keys()).length === 1);
  ok('nach „Neu laden“ neue Fassung, Messung läuft noch, alter Cache weg');

  server.ordner = fassung('1.0.4');
  await nachsehen(p);
  await da(p.getByRole('button', { name: 'Neu laden' }));
  await p.reload();
  await p.waitForFunction(async () => (await (await fetch('version.json')).json()).version === '1.0.4');
  await da(p.getByRole('button', { name: /Stopp/ }));
  await p.waitForTimeout(500);
  // Dauert die Übernahme auf einem langsamen Rechner über 3 s, startet die App
  // noch mit der alten Fassung und bietet „Neu laden“ an. Dann erst beim nächsten Mal.
  if (await p.getByRole('button', { name: 'Neu laden' }).count()) {
    await p.reload();
    await da(p.getByRole('button', { name: /Stopp/ }));
    await p.waitForTimeout(500);
  }
  assert.equal(await p.getByRole('button', { name: 'Neu laden' }).count(), 0);
  ok('beim nächsten Öffnen kommt die neue Fassung von selbst');

  server.ordner = fassung('1.0.5');
  const q = await c.newPage();
  await q.goto(server.url);
  await da(q.getByText('Schon woanders offen'));
  await da(p.getByRole('button', { name: 'Neu laden' }));
  assert.equal(await version(p), '1.0.4');
  await q.reload();
  await da(q.getByText('Schon woanders offen'));
  assert.equal(await version(p), '1.0.4');
  ok('bei zwei offenen Tabs wird keinem die Fassung ausgetauscht');

  const qLaedt = q.waitForEvent('load', { timeout: 20000 });
  await Promise.all([p.waitForEvent('load'), p.getByRole('button', { name: 'Neu laden' }).click()]);
  await p.waitForFunction(async () => (await (await fetch('version.json')).json()).version === '1.0.5');
  await da(p.getByRole('button', { name: /Stopp/ }));
  await qLaedt;
  await da(q.getByText('Schon woanders offen'));
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await p.getByText('Schon woanders offen').count(), 0);
  ok('„Neu laden“ behält die App im selben Tab, der wartende lädt danach neu');
  await q.close();

  server.ordner = fassung('1.0.6');
  await nachsehen(p);
  await da(p.getByRole('button', { name: 'Neu laden' }));
  server.ordner = fassung('1.0.7');
  server.verzoegern = { 'version.json': 4000 };
  p.evaluate(async () => { (await navigator.serviceWorker.getRegistration()).update(); });
  await p.waitForTimeout(1000);
  await Promise.all([p.waitForEvent('load'), p.getByRole('button', { name: 'Neu laden' }).click()]);
  await da(p.getByRole('button', { name: /Stopp/ }));
  await da(p.getByRole('button', { name: 'Neu laden' }));
  server.verzoegern = {};
  await (await c.newCDPSession(p)).send('Network.clearBrowserCache');
  await c.setOffline(true);
  for (let i = 0; i < 2; i++) {
    await p.reload();
    await da(p.getByRole('button', { name: /Stopp/ }));
  }
  assert.equal(await version(p), '1.0.7');
  await c.setOffline(false);
  ok('„Neu laden“, während schon die übernächste Fassung lädt: beide bleiben vollständig, auch offline');

  const cdp = await c.newCDPSession(p);
  await Promise.all([p.waitForEvent('load'), cdp.send('Page.reload', { ignoreCache: true })]);
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await p.evaluate(() => navigator.serviceWorker.controller), null);
  server.ordner = fassung('1.0.8');
  await nachsehen(p);
  await da(p.getByRole('button', { name: 'Neu laden' }));
  await Promise.all([p.waitForEvent('load'), p.getByRole('button', { name: 'Neu laden' }).click()]);
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await version(p), '1.0.8');
  ok('nach hartem Neuladen wirkt „Neu laden“ auch');

  for (const [name, was] of [['1.0.9', 'main.dart.js'], ['1.0.10', '__pruefsummen']]) {
    await p.evaluate(async (datei) => {
      const [cache] = await caches.keys();
      await (await caches.open(cache)).put(new URL(datei, location.href).href, new Response('{kaputt'));
    }, was);
    server.ordner = fassung(name);
    await nachsehen(p);
    await da(p.getByRole('button', { name: 'Neu laden' }));
    await Promise.all([p.waitForEvent('load'), p.getByRole('button', { name: 'Neu laden' }).click()]);
    await da(p.getByRole('button', { name: /Stopp/ }));
    assert.equal(await version(p), name);
  }
  ok('eine beschädigte Datei im Cache wird nicht in die nächste Fassung übernommen');

  await p.evaluate(async () => {
    const [name] = await caches.keys();
    await (await caches.open(name + '-rest')).put('/x', new Response('x'));
    await caches.open('fremd');
  });
  await p.reload();
  await da(p.getByRole('button', { name: /Stopp/ }));
  await p.waitForFunction(async () => (await caches.keys()).length === 2);
  assert.ok(await p.evaluate(() => caches.has('fremd')));
  ok('Reste einer gescheiterten Fassung verschwinden, fremde Caches bleiben');
} catch (e) {
  code = 1;
  console.error('FEHLGESCHLAGEN:', e.message);
  console.error('Konsole:', meldungen);
  console.error('Seite:', await p.evaluate(() => document.body.innerText + ' | ' + [...document.querySelectorAll('[role]')].map((e) => e.getAttribute('aria-label') ?? e.textContent).join(' | ')).catch(String));
  await p.screenshot({ path: '/tmp/update.png' }).catch(() => {});
} finally {
  await c.close();
  await server.schliessen();
  fs.rmSync(tmp, { recursive: true, force: true });
}
process.exit(code);
