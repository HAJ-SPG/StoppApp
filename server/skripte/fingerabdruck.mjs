// Prüfsumme über alle Dateien eines Ordners samt Namen:
//   node skripte/fingerabdruck.mjs ../build/web            zeigt sie
//   node skripte/fingerabdruck.mjs ../build/web <Summe>    vergleicht
// Die CI zeigt ihre in der Zusammenfassung des Laufs.
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import path from 'node:path';

const [ordner, erwartet] = process.argv.slice(2);
if (!ordner) {
  console.error('Aufruf: node skripte/fingerabdruck.mjs <Ordner> [erwartete Prüfsumme]');
  process.exit(2);
}
const sha = (daten) => createHash('sha256').update(daten).digest('hex');
const zeilen = readdirSync(ordner, { recursive: true })
  .map(String)
  .filter((d) => !statSync(path.join(ordner, d)).isDirectory())
  .map((d) => `${sha(readFileSync(path.join(ordner, d)))}  ${d.replaceAll('\\', '/')}\n`)
  .sort();
const summe = sha(zeilen.join(''));
if (erwartet === undefined) {
  console.log(summe);
} else if (zeilen.length > 0 && summe === erwartet.trim().toLowerCase()) {
  console.log(`Prüfsumme stimmt (${zeilen.length} Dateien).`);
} else {
  console.error(`Prüfsumme stimmt NICHT. Diese Dateien nicht veröffentlichen.\nerwartet: ${erwartet}\ngefunden: ${summe}`);
  process.exit(1);
}
