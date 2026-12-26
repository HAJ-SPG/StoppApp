// Zeichnet App-Icon und Startbild (Gehäuse mit Maßband, docs/design.md) in
// allen Größen für Web, Android und iOS:
//   NODE_PATH=$(npm root -g) node tool/icons/icons.mjs
import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');
const tinte = '#11151C', gelb = '#FFC71F', rot = '#C92D1A';

/// Motiv in einem Feld von 1024. [band]: Das Band läuft bis x = band.
function motiv({ kante, band, haken }) {
  const m = 455, r = 285; // Mitte und Radius des Gehäuses
  const u = m + r, o = u - 128;
  let striche = '';
  for (let x = u + 34, i = 1; x < band - (haken ? 24 : 0); x += 34, i++) {
    striche += `<line x1="${x}" y1="${o}" x2="${x}" y2="${o + (i % 3 ? 44 : 76)}" stroke="${tinte}" stroke-width="13"/>`;
  }
  let blatt = '';
  for (let i = 0; i < 24; i++) {
    const w = (i / 24) * 2 * Math.PI, a = r - 44, b = a - (i % 6 ? 36 : 62);
    blatt += `<line x1="${m + Math.cos(w) * a}" y1="${m + Math.sin(w) * a}" x2="${m + Math.cos(w) * b}" y2="${m + Math.sin(w) * b}" stroke="${tinte}" stroke-width="14"/>`;
  }
  return `<rect x="${u - 60}" y="${o}" width="${band - u + 60}" height="104" fill="${gelb}" stroke="${kante}" stroke-width="16"/>${striche}
    ${haken ? `<rect x="${band - 12}" y="${o - 26}" width="30" height="156" rx="8" fill="${rot}"/>` : ''}
    <path d="M${u} ${u} H${m} A${r} ${r} 0 1 1 ${u} ${m} Z" fill="${gelb}" stroke="${kante}" stroke-width="16" stroke-linejoin="round"/>
    ${blatt}<circle cx="${m}" cy="${m}" r="112" fill="${rot}"/>`;
}
const svg = (inhalt, { grund, skala = 1 } = {}) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="100%" height="100%">
  ${grund ? `<rect width="1024" height="1024" fill="${grund}"/>` : ''}
  <g transform="translate(512 512) scale(${skala}) translate(-512 -512)">${inhalt}</g></svg>`;

const voll = svg(motiv({ kante: tinte, band: 1100 }), { grund: tinte });
// Android und maskierte Web-Icons beschneiden den Rand: Motiv kleiner, Band bis zum Rand.
const maskiert = svg(motiv({ kante: tinte, band: 1700 }), { grund: tinte, skala: 0.72 });
const vorne = svg(motiv({ kante: tinte, band: 1900 }), { skala: 0.6 });
const start = svg(`<g transform="translate(18 57)">${motiv({ kante: tinte, band: 900, haken: true })}</g>`, { skala: 0.62 });

const auftraege = [];
const bild = (quelle, datei, n) => auftraege.push([quelle, datei, n]);
bild(voll, 'assets/icon/icon.png', 1024);
bild(vorne, 'assets/icon/icon_vordergrund.png', 1024);
bild(start, 'assets/icon/splash.png', 1024);
for (const n of [192, 512]) {
  bild(voll, `web/icons/icon-${n}.png`, n);
  bild(maskiert, `web/icons/icon-maskable-${n}.png`, n);
}
bild(voll, 'web/icons/apple-touch-icon.png', 180);
bild(voll, 'web/favicon.png', 48);
const res = 'android/app/src/main/res';
for (const [d, f] of [['mdpi', 1], ['hdpi', 1.5], ['xhdpi', 2], ['xxhdpi', 3], ['xxxhdpi', 4]]) {
  bild(voll, `${res}/mipmap-${d}/ic_launcher.png`, 48 * f);
  bild(vorne, `${res}/mipmap-${d}/ic_launcher_vordergrund.png`, 108 * f);
  bild(start, `${res}/drawable-${d}/splash.png`, 256 * f);
  bild(start, `${res}/drawable-${d}/android12splash.png`, 256 * f);
  bild(start, `${res}/drawable-night-${d}/android12splash.png`, 256 * f);
}
const ios = 'ios/Runner/Assets.xcassets';
for (const d of fs.readdirSync(`${ios}/AppIcon.appiconset`)) {
  const t = d.match(/-([\d.]+)x[\d.]+@(\d)x\.png$/);
  if (t) bild(voll, `${ios}/AppIcon.appiconset/${d}`, Math.round(t[1] * t[2]));
}
['', '@2x', '@3x'].forEach((s, i) => bild(start, `${ios}/LaunchImage.imageset/LaunchImage${s}.png`, 256 * (i + 1)));

const browser = await chromium.launch();
await Promise.all([0, 1, 2, 3].map(async () => {
  const p = await browser.newPage();
  for (let a; (a = auftraege.shift());) {
    const [quelle, datei, n] = a;
    await p.setViewportSize({ width: n, height: n });
    await p.setContent(`<style>*{margin:0}svg{display:block;width:${n}px;height:${n}px}</style>${quelle}`);
    fs.mkdirSync(path.dirname(datei), { recursive: true });
    await p.screenshot({ path: datei, omitBackground: true });
  }
}));
await browser.close();
// iOS lehnt App-Icons mit Alphakanal ab: danach
//   for f in ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png; do convert $f -alpha off PNG24:$f; done
