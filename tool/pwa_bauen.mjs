// Stellt die PWA nach build/web zusammen. Aufruf im Wurzelverzeichnis:
//   node tool/pwa_bauen.mjs              ohne Abgleich, für GitHub Pages
//   node tool/pwa_bauen.mjs --abgleich   mit Abgleich, für Cloudflare
// Optional: --ziel <Ordner>. Übersetzt wird nichts: Die Dateien bleiben, wie sie sind. Dazu kommen
// die Sicherheitsregeln und die Liste aller Dateien samt Prüfsummen für den Service Worker.
import { createHash } from 'node:crypto';
import { cpSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const WURZEL = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const ziel = path.resolve(args.includes('--ziel') ? args[args.indexOf('--ziel') + 1] : path.join(WURZEL, 'build/web'));

/** Nur eigene Dateien, keine fremden Server, kein eingeschleuster Code. Als Header auch in server/src/antworten.ts. */
const RICHTLINIE = "default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; img-src 'self'; "
  + "connect-src 'self'; worker-src 'self'; manifest-src 'self'; base-uri 'self'; form-action 'none'";

const summe = (daten, n) => createHash('sha256').update(daten).digest('hex').slice(0, n);
function ersetzen(datei, paare) {
  const p = path.join(ziel, datei);
  let s = readFileSync(p, 'utf8');
  for (const [a, b] of paare) {
    if (!(a instanceof RegExp ? a.test(s) : s.includes(a))) throw new Error(`${datei}: Platzhalter ${a} fehlt.`);
    s = s.replace(a, () => b);
  }
  writeFileSync(p, s);
}

rmSync(ziel, { recursive: true, force: true });
cpSync(path.join(WURZEL, 'pwa/web'), ziel, { recursive: true });
const module = readdirSync(path.join(ziel, 'js')).filter((f) => f !== 'app.js').sort();
ersetzen('index.html', [
  ['<!--CSP-->', `<meta http-equiv="Content-Security-Policy" content="${RICHTLINIE}">`],
  ['<!--MODULE-->', module.map((f) => `<link rel="modulepreload" href="js/${f}">`).join('\n  ')],
]);
ersetzen('js/fassung.js', [[/MIT_ABGLEICH = \w+/, `MIT_ABGLEICH = ${args.includes('--abgleich')}`]]);

const kern = {}, zusatz = {};
const alle = readdirSync(ziel, { recursive: true }).map((p) => p.replaceAll('\\', '/')).filter((p) => statSync(path.join(ziel, p)).isFile()).sort();
for (const p of alle) {
  // Der Service Worker selbst und die Lizenztexte gehören nicht in den Cache.
  if (p === 'sw.js' || p.endsWith('.txt')) continue;
  (p.startsWith('schriften/') ? zusatz : kern)[p.split('/').map(encodeURIComponent).join('/')] = summe(readFileSync(path.join(ziel, p)), 16);
}
const liste = JSON.stringify({ kern, zusatz }), version = summe(readFileSync(path.join(ziel, 'sw.js'), 'utf8') + liste, 12);
ersetzen('sw.js', [['__VERSION__', version], [/\/\*DATEIEN\*\/[\s\S]*?\/\*ENDE\*\//, liste]]);
const kb = Math.round(alle.reduce((s, p) => s + statSync(path.join(ziel, p)).size, 0) / 1024);
console.log(`Fassung ${version}: ${Object.keys(kern).length} Dateien, ${Object.keys(zusatz).length} Schriften, ${kb} KB.`);
