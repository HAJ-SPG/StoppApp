// Zeichnet das Logo (Gehäuse mit Maßband, docs/design.md) in allen Größen:
//   NODE_PATH=$(npm root -g) node tool/icons/icons.mjs
import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');
const tinte = '#232A31', gelb = '#DDC078', rot = '#A04A3A';

/// Motiv in einem Feld von 1024. [band]: Das Band läuft bis x = band.
function motiv({ band }) {
  const m = 455, r = 285; // Mitte und Radius des Gehäuses
  const u = m + r, o = u - 128;
  let striche = '';
  for (let x = u + 34, i = 1; x < band; x += 34, i++) {
    striche += `<line x1="${x}" y1="${o}" x2="${x}" y2="${o + (i % 3 ? 44 : 76)}" stroke="${tinte}" stroke-width="13"/>`;
  }
  let blatt = '';
  for (let i = 0; i < 24; i++) {
    const w = (i / 24) * 2 * Math.PI, a = r - 44, b = a - (i % 6 ? 36 : 62);
    blatt += `<line x1="${m + Math.cos(w) * a}" y1="${m + Math.sin(w) * a}" x2="${m + Math.cos(w) * b}" y2="${m + Math.sin(w) * b}" stroke="${tinte}" stroke-width="14"/>`;
  }
  return `<rect x="${u - 60}" y="${o}" width="${band - u + 60}" height="104" fill="${gelb}" stroke="${tinte}" stroke-width="16"/>${striche}
    <path d="M${u} ${u} H${m} A${r} ${r} 0 1 1 ${u} ${m} Z" fill="${gelb}" stroke="${tinte}" stroke-width="16" stroke-linejoin="round"/>
    ${blatt}<circle cx="${m}" cy="${m}" r="112" fill="${rot}"/>`;
}
const svg = (inhalt, { grund, skala = 1 } = {}) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="100%" height="100%">
  ${grund ? `<rect width="1024" height="1024" fill="${grund}"/>` : ''}
  <g transform="translate(512 512) scale(${skala}) translate(-512 -512)">${inhalt}</g></svg>`;

const voll = svg(motiv({ band: 1100 }), { grund: tinte });
// Maskierte Icons werden am Rand beschnitten: Motiv kleiner, Band bis zum Rand.
const maskiert = svg(motiv({ band: 1700 }), { grund: tinte, skala: 0.72 });

const auftraege = [];
const bild = (quelle, datei, n) => auftraege.push([quelle, datei, n]);
for (const n of [192, 512]) {
  bild(voll, `pwa/web/icons/icon-${n}.png`, n);
  bild(maskiert, `pwa/web/icons/icon-maskable-${n}.png`, n);
}
bild(voll, 'pwa/web/icons/apple-touch-icon.png', 180);
bild(voll, 'pwa/web/favicon.png', 48);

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
