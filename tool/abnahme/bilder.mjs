// Fotografiert die App mit Beispieldaten (tool/beispiel). Vorher bauen:
//   flutter build web --release --no-web-resources-cdn --optimization-level 1 \
//     -t tool/beispiel/main.dart -o /tmp/beispiel --base-href /StoppApp/
//   node tool/abnahme/bilder.mjs /tmp/beispiel /tmp/bilder [größen] [hell,dunkel] [szenen] [faktor]
import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';
import { serverStarten } from './server.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const [ordner = '/tmp/beispiel', ziel = '/tmp/bilder', groessen = '390x844', farben = 'hell', auswahl = '', faktor = '1'] = process.argv.slice(2);

const tab = (name) => async (p) => { await p.getByRole('button', { name }).or(p.getByRole('tab', { name })).first().click(); };
const knopf = (name, n = 0) => async (p) => { await p.getByRole('button', { name }).nth(n).click(); };
const text = (t) => async (p) => { await p.getByText(t).first().click(); };
const unten = async (p) => { await p.mouse.move(195, 400); await p.mouse.wheel(0, 3000); };
// Name → [Zustand, Schritte bis zum Bild]
const szenen = {
  neu: ['neu', []],
  ohneKette: ['ohneKette', []],
  bereit: ['bereit', []],
  laeuft: ['laeuft', []],
  fertig: ['fertig', []],
  zeitleiste: ['laeuft', [knopf('Zeitleiste')]],
  korrigieren: ['laeuft', [knopf('Zeit korrigieren')]],
  einschieben: ['bereit', [knopf('Einschieben')]],
  waehlen: ['bereit', [knopf('Nächstes wählen')]],
  ketteWaehlen: ['ohneKette', [knopf('Kette wählen')]],
  kalender: ['fertig', [tab(/Kalender/)]],
  wochenregel: ['fertig', [tab(/Kalender/), knopf(/Wochenregel/)]],
  nachtragen: ['fertig', [tab(/Kalender/), unten, knopf('Messung nachtragen')]],
  statistik: ['fertig', [tab(/Statistik/), text('Monat')]],
  detail: ['fertig', [tab(/Statistik/), text('Monat'), text(/^Frühstück/)]],
  meinTag: ['fertig', [tab(/Statistik/), text('Monat'), tab(/Mein Tag/)]],
  ketten: ['bereit', [tab(/Ketten/)]],
  kette: ['bereit', [tab(/Ketten/), text(/Arbeitstag/)]],
  ereignisse: ['bereit', [tab(/Ketten/), tab(/Ereignisse/)]],
  kettenLeer: ['neu', [tab(/Ketten/)]],
  neueKette: ['neu', [tab(/Ketten/), knopf(/Neue Kette/)]],
  statistikLeer: ['neu', [tab(/Statistik/)]],
  einstellungen: ['bereit', [knopf('Einstellungen')]],
};

fs.mkdirSync(ziel, { recursive: true });
const server = await serverStarten({ ordner: path.resolve(ordner), basis: '/StoppApp/' });
const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader'] });
const namen = auswahl ? auswahl.split(',') : Object.keys(szenen);
const auftraege = groessen.split(',').flatMap((g) => farben.split(',').flatMap((f) => namen.map((n) => [g, f, n])));
let schlecht = 0;
async function arbeiter() {
  for (let a; (a = auftraege.shift());) {
    const [g, farbe, name] = a;
    const [width, height] = g.split('x').map(Number);
    const c = await browser.newContext({
      viewport: { width, height }, deviceScaleFactor: Number(faktor), locale: 'de-AT', timezoneId: 'Europe/Vienna',
      colorScheme: farbe === 'dunkel' ? 'dark' : 'light', serviceWorkers: 'block',
    });
    const p = await c.newPage();
    p.setDefaultTimeout(8000);
    p.on('pageerror', (e) => { schlecht++; console.log(`${name} ${g} ${farbe}: Ausnahme ${e.message}`); });
    p.on('console', (m) => { if (m.type() === 'error') { schlecht++; console.log(`${name} ${g} ${farbe}: ${m.text().slice(0, 300)}`); } });
    const [zustand, schritte] = szenen[name];
    // Auf breiten Fenstern steht die Zeitleiste immer daneben, ohne Umschalter.
    if (name === 'zeitleiste' && Number(g.split('x')[0]) >= 760) { await c.close(); continue; }
    try {
      await p.goto(`${server.url}?zustand=${zustand}`);
      await p.getByRole('tab', { name: /Kalender/ }).or(p.getByRole('button', { name: /Kalender/ })).first().waitFor();
      for (const s of schritte) { await s(p); await p.waitForTimeout(450); }
      await p.mouse.move(0, 0); // sonst stehen Tooltips im Bild
      await p.waitForTimeout(700);
      await p.screenshot({ path: path.join(ziel, `${name}_${g}_${farbe}.png`) });
    } catch (e) {
      schlecht++;
      console.log(`${name} ${g} ${farbe}: ${e.message.split('\n')[0]}`);
      await p.screenshot({ path: path.join(ziel, `FEHLER_${name}_${g}_${farbe}.png`) }).catch(() => {});
    }
    await c.close();
  }
}
await Promise.all(Array.from({ length: 4 }, arbeiter));
await browser.close();
await server.schliessen();
console.log(schlecht ? `${schlecht} Meldungen` : 'alle Bilder ohne Meldungen');
