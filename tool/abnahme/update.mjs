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

/// Kopie des Builds mit geänderter js/fassung.js, als wäre neu gebaut worden.
function fassung(name, { kaputt = false, veraltet = false } = {}) {
  const ziel = path.join(tmp, name);
  fs.cpSync(build, ziel, { recursive: true });
  const datei = path.join(ziel, 'js/fassung.js');
  const inhalt = fs.readFileSync(datei, 'utf8').replace(/VERSION = '[^']*'/, `VERSION = '${name}'`);
  fs.writeFileSync(datei, inhalt);
  const summe = crypto.createHash('sha256').update(inhalt).digest('hex').slice(0, 16);
  const sw = path.join(ziel, 'sw.js');
  fs.writeFileSync(sw, fs.readFileSync(sw, 'utf8')
    .replace(/VERSION = '[^']*'/, `VERSION = '${name}'`)
    .replace(/"js\/fassung\.js":"[^"]*"/, `"js/fassung.js":"${summe}"`));
  // Der Zwischenspeicher liefert noch die alte Datei zur neuen Prüfsumme.
  if (veraltet) fs.copyFileSync(path.join(build, 'js/fassung.js'), datei);
  if (kaputt) fs.rmSync(datei);
  return ziel;
}

const server = await serverStarten({ ordner: fassung('1.0.1'), basis: '/StoppApp/' });
const c = await chromium.launchPersistentContext(path.join(tmp, 'profil'), {
  viewport: { width: 390, height: 844 }, locale: 'de-AT', timezoneId: 'Europe/Vienna',
});
const p = c.pages()[0] ?? await c.newPage();
const meldungen = [];
c.on('console', (m) => meldungen.push(`${m.type()}: ${m.text().slice(0, 300)}`));
c.on('weberror', (e) => meldungen.push('Ausnahme: ' + e.error().message));
c.on('requestfailed', (r) => meldungen.push(`Anfrage: ${r.url()} ${r.failure()?.errorText}`));
const da = (l) => l.first().waitFor({ state: 'visible', timeout: 30000 });
const version = (q) => q.evaluate(async () => (await (await fetch('js/fassung.js')).text()).match(/VERSION = '([^']*)'/)[1]);
const nachsehen = (q) => q.evaluate(async () => { 
  const r = await navigator.serviceWorker.getRegistration();
  await r.update();
  while (r.installing) await new Promise((f) => setTimeout(f, 50));
});
const ok = (t) => console.log('ok ', t);
let code = 0;
try {
  await p.goto(server.url);
  await da(p.getByRole('button', { name: 'Erste Messung' }));
  await p.evaluate(() => navigator.serviceWorker.ready);
  await p.getByRole('button', { name: 'Erste Messung' }).click();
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
  assert.ok(!server.anfragen.some((a) => a.endsWith('app.js')), 'Unverändertes neu geladen');
  ok('neue Fassung meldet sich, Messung läuft ungestört weiter, nur Geändertes geladen');

  await Promise.all([p.waitForEvent('load'), p.getByRole('button', { name: 'Neu laden' }).click()]);
  await p.waitForFunction(async () => (await (await fetch('js/fassung.js')).text()).match(/VERSION = '([^']*)'/)[1] === '1.0.3');
  await da(p.getByRole('button', { name: /Stopp/ }));
  await p.waitForFunction(async () => (await caches.keys()).length === 1);
  ok('nach „Neu laden“ neue Fassung, Messung läuft noch, alter Cache weg');

  server.ordner = fassung('1.0.4');
  await nachsehen(p);
  await da(p.getByRole('button', { name: 'Neu laden' }));
  // Neu laden allein wechselt nicht und dauert auch nicht länger.
  const t = Date.now();
  await p.reload();
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.ok(Date.now() - t < 2500, `Neu laden dauerte ${Date.now() - t} ms`);
  assert.equal(await version(p), '1.0.3');
  // Schließen und wieder öffnen.
  await p.goto('about:blank');
  await p.waitForTimeout(1500);
  await p.goto(server.url);
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await version(p), '1.0.4');
  assert.equal(await p.getByRole('button', { name: 'Neu laden' }).count(), 0);
  ok('beim nächsten Öffnen kommt die neue Fassung von selbst');

  server.ordner = fassung('1.0.5');
  const q = await c.newPage();
  await q.goto(server.url);
  await da(q.getByText('in einem anderen Tab'));
  await da(p.getByRole('button', { name: 'Neu laden' }));
  assert.equal(await version(p), '1.0.4');
  await q.reload();
  await da(q.getByText('in einem anderen Tab'));
  assert.equal(await version(p), '1.0.4');
  ok('bei zwei offenen Tabs wird keinem die Fassung ausgetauscht');

  const qLaedt = q.waitForEvent('load', { timeout: 20000 });
  await Promise.all([p.waitForEvent('load'), p.getByRole('button', { name: 'Neu laden' }).click()]);
  await p.waitForFunction(async () => (await (await fetch('js/fassung.js')).text()).match(/VERSION = '([^']*)'/)[1] === '1.0.5');
  await da(p.getByRole('button', { name: /Stopp/ }));
  await qLaedt;
  await da(q.getByText('in einem anderen Tab'));
  await da(p.getByRole('button', { name: /Stopp/ }));
  assert.equal(await p.getByText('in einem anderen Tab').count(), 0);
  ok('„Neu laden“ behält die App im selben Tab, der wartende lädt danach neu');
  await q.close();

  server.ordner = fassung('1.0.6');
  await nachsehen(p);
  await da(p.getByRole('button', { name: 'Neu laden' }));
  server.ordner = fassung('1.0.7');
  server.verzoegern = { 'fassung.js': 4000 };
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
  assert.equal(await version(p), '1.0.6');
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

  for (const [name, was] of [['1.0.9', 'js/app.js'], ['1.0.10', '__pruefsummen']]) {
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
  await p.screenshot({ path: path.join(os.tmpdir(), 'update.png') }).catch(() => {});
} finally {
  await c.close();
  await server.schliessen();
  fs.rmSync(tmp, { recursive: true, force: true });
}
process.exit(code);
