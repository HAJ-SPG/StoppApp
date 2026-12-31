// Misst, wie schnell die App auf einen Klick reagiert: mit zwei Jahren Messungen und sechsfach
// gebremstem Prozessor, ungefähr ein einfaches Handy. Vorher: node tool/pwa_bauen.mjs
//   node tool/abnahme/tempo.mjs
import { createRequire } from 'node:module';
import path from 'node:path';
import { serverStarten } from './server.mjs';

const GRENZE = 200, BREMSE = 6;
const { chromium } = createRequire(import.meta.url)('playwright');
const server = await serverStarten({ ordner: path.resolve('build/web'), basis: '/StoppApp/' });
const b = await chromium.launch(), c = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 3, locale: 'de-AT', timezoneId: 'Europe/Vienna' }), p = await c.newPage();
await p.goto(server.url);
await p.waitForSelector('.knopf');
const n = await p.evaluate(async () => {
  const js = (f) => import(new URL(`js/${f}.js`, document.baseURI).href), { app } = await js('zustand'), z = await js('zeit'), d = app.dienst;
  const e = Array.from({ length: 12 }, (_, i) => d.ereignisAnlegen(`Ereignis ${i + 1}`)[1]), k = d.ketteAnlegen('Alltag', 0)[1];
  for (const x of e) d.schrittHinzufuegen(k, x);
  d.wochenregelSetzen({ 1: k, 2: k, 3: k, 4: k, 5: k, 6: k, 7: k });
  // Direkt in die Datenbank, einzeln nachgetragen dauerte das Anlegen zu lange.
  const m = new Map(d.daten.messungen);
  let id = 1e9;
  for (let i = 1; i <= 730; i++) {
    const tag = z.plusTage(d.heute, -i);
    let t = z.tagesBeginn(tag, d.daten.tageswechsel) + 7200000;
    for (const x of e) { const dauer = 120000 + ((i * 7919 + x) % 1700) * 1000; id++; m.set(id, { id, ereignisId: x, start: t, stopp: t + dauer, tag, ketteName: 'Alltag', schrittPosition: null }); t += dauer + 60000; }
  }
  await d.gespeichert;
  await (await (await js('speicher')).oeffnen()).speichern(d.daten, { ...d.daten, messungen: m });
  return m.size;
});
await p.reload();
await p.waitForSelector('.knopf');
const cdp = await c.newCDPSession(p);
await p.waitForTimeout(500);
await cdp.send('Emulation.setCPUThrottlingRate', { rate: BREMSE });
/** Zeit vom Klick bis zum fertigen nächsten Bild. */
const messen = (wahl) => p.evaluate((w) => new Promise((f) => {
  const el = [...document.querySelectorAll('dialog[open] button, dialog[open] label, button')].find((x) => (x.getAttribute('aria-label') ?? x.textContent).startsWith(w));
  const t = performance.now();
  el.click();
  requestAnimationFrame(() => { const k = new MessageChannel(); k.port1.onmessage = () => f(performance.now() - t); k.port2.postMessage(0); });
}), wahl);
const zeiten = {};
for (let i = 0; i < 5; i++) {
  for (const w of ['Kalender', 'Voriger Monat', 'Nächster Monat', 'Statistik', 'Jahr', 'Mein Tag', 'Ereignisse', 'Ereignis 1', 'Zurück', 'Woche', 'Ketten', 'Ereignisse', 'Ketten', 'Alltag', 'Name und Farbe', 'Schließen', 'Zurück', 'Heute', 'Start', 'Stopp', 'Einschieben', 'Schließen', 'Zeitleiste', 'Fokus', 'Einstellungen', 'Zurück']) {
    if (w === 'Stopp' || w === 'Start') await p.waitForTimeout(520);
    (zeiten[w] ??= []).push(await messen(w));
    await p.waitForTimeout(60);
  }
}
const mitte = (l) => [...l].sort((x, y) => x - y)[l.length >> 1];
let schlecht = 0;
for (const [w, l] of Object.entries(zeiten)) { const m = mitte(l), h = Math.max(...l); if (m > GRENZE) schlecht++; console.log(`${m > GRENZE ? 'ZU LANGSAM' : 'ok'}  ${w}: ${m.toFixed(0)} ms, höchstens ${h.toFixed(0)} ms`); }
const t = Date.now();
await p.reload();
await p.waitForSelector('.knopf');
console.log(`Neu laden bis bedienbar: ${Date.now() - t} ms, ${n} Messungen, Prozessor ${BREMSE}-fach gebremst`);
await b.close();
await server.schliessen();
process.exit(schlecht ? 1 : 0);
