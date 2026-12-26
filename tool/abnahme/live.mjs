// Prüft eine bereits ausgelieferte App in einem frischen Browser:
//   node tool/abnahme/live.mjs https://haj-spg.github.io/StoppApp/ [Fassung]
// Mit [Fassung] (VERSION aus sw.js) wartet die Prüfung, bis genau diese ausgeliefert wird.
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';

const { chromium } = createRequire(import.meta.url)('playwright');
const adresse = process.argv[2];
if (!adresse) throw new Error('Adresse fehlt');
const erwartet = process.argv[3];
if (erwartet) {
  for (let i = 0; ; i++) {
    const t = await (await fetch(new URL(`sw.js?pruefung=${Date.now()}`, adresse))).text();
    if (t.includes(`VERSION = '${erwartet}'`)) break;
    // Hat inzwischen ein neuerer Lauf veröffentlicht, prüft der selbst.
    const lauf = await (await fetch(new URL(`lauf.txt?pruefung=${Date.now()}`, adresse))).text();
    if (Number(lauf) > Number(process.env.GITHUB_RUN_NUMBER)) { console.log('ok  überholt von Lauf', lauf.trim()); process.exit(0); }
    if (i === 20) { console.error('FEHLGESCHLAGEN: Fassung', erwartet, 'wird nicht ausgeliefert'); process.exit(1); }
    await new Promise((f) => setTimeout(f, 15000));
  }
  console.log('ok  Fassung', erwartet);
}
const herkunft = new URL(adresse).origin;
const fehler = [];
const fremd = [];
const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader'] });
const c = await browser.newContext({ viewport: { width: 390, height: 844 }, locale: 'de-AT', timezoneId: 'Europe/Vienna' });
c.on('request', (r) => { if (/^https?:/.test(r.url()) && !r.url().startsWith(herkunft)) fremd.push(r.url()); });
const p = await c.newPage();
p.on('console', (m) => { if (['error', 'warning'].includes(m.type()) && !m.text().includes('GL Driver Message')) fehler.push(`${m.type()}: ${m.text()}`); });
p.on('pageerror', (e) => fehler.push('Ausnahme: ' + e.message));
const knopf = (name) => p.getByRole('button', { name });
const da = (l) => l.first().waitFor({ state: 'visible', timeout: 30000 });
let code = 0;
try {
  const antwort = await p.goto(adresse);
  assert.equal(antwort.status(), 200);
  await da(knopf('Erste Messung'));
  console.log('ok  lädt');
  await p.waitForFunction(async () => (await navigator.serviceWorker.ready).active?.state === 'activated');
  const cdp = await c.newCDPSession(p);
  assert.deepEqual((await cdp.send('Page.getAppManifest')).errors, []);
  const { installabilityErrors } = await cdp.send('Page.getInstallabilityErrors');
  assert.deepEqual(installabilityErrors.filter((e) => e.errorId !== 'in-incognito'), []);
  console.log('ok  installierbar');
  await knopf('Erste Messung').click();
  await da(p.getByRole('textbox'));
  await p.waitForTimeout(400); // KlickPause der App
  await p.getByRole('textbox').click();
  await p.keyboard.type('Lesen');
  await p.getByText('als neues Ereignis anlegen').click();
  await da(knopf(/Stopp/));
  await p.waitForTimeout(500);
  await p.reload();
  await da(knopf(/Stopp/));
  console.log('ok  Messung übersteht Neuladen');
  await c.setOffline(true);
  await p.reload();
  await da(knopf(/Stopp/));
  console.log('ok  offline');
  assert.deepEqual(fremd, [], 'fremde Server');
  assert.deepEqual(fehler, [], 'Konsole');
} catch (e) {
  code = 1;
  console.error('FEHLGESCHLAGEN:', e.message, 'Konsole:', fehler, 'Fremd:', fremd);
} finally {
  await browser.close();
}
process.exit(code);
