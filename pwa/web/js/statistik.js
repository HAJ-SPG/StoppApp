// „Statistik“: Übersicht, „Mein Tag“ und die Seite eines Ereignisses mit Diagrammen.
import { gemerkt, h, sheet, zeichne } from './dom.js';
import { ereignisName } from './modell.js';
import {
  dauer, gefiltert, histogramm, kalenderwoche, kennzahlen, kettennamen, meinTag, messungenText, nachWochentag, proWoche, tageMit, tageText, uebersicht, uhrzeitAus, uhrzeiten, verlauf, zeitraum, zeitraumVerschieben,
} from './auswertung.js';
import { MIN, WOCHENTAG_KURZ, WOCHENTAG_LANG, datumKurz, datumVoll, dauerText, monatJahr, plusTage, tageZwischen, teile } from './zeit.js';
import { bandWahl, bandstueck, leer, seitenTitel, sheetKopf, symbolKnopf } from './teile.js';
import { unterseitenKopf } from './ketten.js';
import { app, geheZu } from './zustand.js';

const auswahl = gemerkt(gefiltert), uebersichtG = gemerkt(uebersicht), meinTagG = gemerkt(meinTag), namenG = gemerkt((m, d) => kettennamen(d));

export function statistik() {
  const s = app.statistik;
  return h('div', { class: 'seite' }, seitenTitel('Statistik'), filterKopf(),
    bandWahl([[false, 'Ereignisse'], [true, 'Mein Tag']], s.meinTag, (v) => { s.meinTag = v; zeichne(); }, 'Ansicht'), s.meinTag ? tagesSchnitt() : liste());
}

// ---------------------------------------------------------------- Filter

const setzen = (o) => { app.statistik.filter = { ...app.statistik.filter, ...o }; zeichne(); };
function text() {
  const { art, filter: { von, bis } } = app.statistik;
  if (art === 'woche') return `KW ${kalenderwoche(von)}, ${datumKurz(von)}–${datumVoll(bis)}`;
  return art === 'monat' ? monatJahr(von) : art === 'jahr' ? String(teile(von)[0]) : `${datumVoll(von)} – ${datumVoll(bis)}`;
}
async function frei() {
  const { heute } = app.dienst;
  let { von, bis } = app.statistik.filter;
  if (bis > heute) bis = heute;
  if (von > bis) von = bis;
  const feld = (name, wert, tun) => h('label', { class: 'wahlzeile' }, name, h('input', { type: 'date', value: wert, max: heute, onchange: (e) => { if (e.target.value) { tun(e.target.value); zeichne(); } } }));
  const ok = await sheet((zu) => h('div', null, sheetKopf('Zeitraum wählen', zu), h('div', { class: 'rand' }, feld('Von', von, (t) => { von = t; }), feld('Bis', bis, (t) => { bis = t; }),
    h('button', { class: 'voll breit', onclick: () => zu(true) }, 'Anzeigen'))));
  if (ok) { app.statistik.art = 'frei'; const [a, b] = [von, bis].sort(); setzen({ von: a, bis: b }); }
}
function filterKopf() {
  const s = app.statistik, f = s.filter, d = app.dienst.daten, { heute } = app.dienst, fest = s.art !== 'frei', namen = new Set([...namenG(d.messungen, d), ...(f.kette === null ? [] : [f.kette])]);
  const art = (a) => { if (a === 'frei') { frei(); return; } s.art = a; const [von, bis] = zeitraum(a, heute); setzen({ von, bis }); };
  const blaettern = (n) => { const [von, bis] = zeitraumVerschieben(s.art, [f.von, f.bis], n); setzen({ von, bis }); };
  return h('div', { class: 'filter' }, bandWahl([['woche', 'Woche'], ['monat', 'Monat'], ['jahr', 'Jahr'], ['frei', 'Frei']], s.art, art, 'Zeitraum'),
    h('div', { class: 'blaettern' }, fest && symbolKnopf('links', 'Voriger Zeitraum', () => blaettern(-1)), fest ? h('h2', { 'aria-live': 'polite' }, text()) : h('button', { class: 'text', onclick: frei }, text()),
      fest && symbolKnopf('rechts', 'Nächster Zeitraum', () => blaettern(1), { disabled: f.bis >= heute })),
    h('label', { class: 'wahlzeile' }, 'Tageskette', h('select', { value: f.kette === null ? '' : `n${f.kette}`, onchange: (e) => setzen({ kette: e.target.value ? e.target.value.slice(1) : null }) }, h('option', { value: '' }, 'Alle Ketten'), [...namen].map((n) => h('option', { value: `n${n}` }, n)))),
    h('div', { class: 'wochentage', role: 'group', 'aria-label': 'Wochentage' }, WOCHENTAG_KURZ.map((n, i) => h('button', {
      'aria-pressed': String(f.wochentage.has(i + 1)), 'aria-label': WOCHENTAG_LANG[i], onclick: () => { const w = new Set(f.wochentage); if (!w.delete(i + 1)) w.add(i + 1); setzen({ wochentage: w }); },
    }, n))),
    h('p', { class: 'leise' }, `${tageText(tageMit(auswahl(d, f)))} mit Messungen`, (f.kette !== null || f.wochentage.size > 0) && h('button', { class: 'klein', onclick: () => setzen({ kette: null, wochentage: new Set() }) }, 'zurücksetzen')));
}

// ---------------------------------------------------------------- Übersicht

const NICHTS = 'Keine Messungen im gewählten Zeitraum.';
function liste() {
  const z = uebersichtG(app.dienst.daten, app.statistik.filter);
  if (!z.length) return leer(NICHTS);
  return h('div', { key: 'liste', class: 'eintraege' }, z.map(({ id, name, k, verlauf: v }) => h('button', {
    key: id, class: 'ereignis', 'aria-label': `${name}, Durchschnitt ${dauerText(k.mittel)}, ${messungenText(k.anzahl)}, Summe ${dauerText(k.summe)}`, onclick: () => geheZu(`statistik/${id}`),
  }, h('span', { class: 'eintrag' }, h('b', null, name), h('small', null, `${k.anzahl}× · ${dauerText(k.summe)}`)), kurve(v), h('span', { class: 'schnitt' }, `Ø ${dauerText(k.mittel)}`))));
}
function kurve(v) {
  if (v.length < 2) return h('i', { class: 'kurve' });
  const w = v.map((p) => p.wert), min = Math.min(...w), sp = Math.max(...w) - min || 1;
  return h('svg', { class: 'kurve', viewBox: '0 0 64 30', 'aria-hidden': 'true' }, h('polyline', { points: w.map((x, i) => `${(2 + (i / (w.length - 1)) * 60).toFixed(1)},${(27 - ((x - min) / sp) * 24).toFixed(1)}`).join(' ') }));
}
function tagesSchnitt() {
  const t = meinTagG(app.dienst.daten, app.statistik.filter);
  if (!t.tage) return leer(NICHTS);
  const max = t.zeilen[0].proTag || 1;
  return h('div', { key: 'meintag', class: 'meintag' }, h('p', { class: 'riesig' }, dauerText(t.summe)), h('p', { class: 'leise' }, `gemessen pro Tag, Ø aus ${t.tage} ${t.tage === 1 ? 'Tag' : 'Tagen'} mit Messungen`),
    h('ul', null, t.zeilen.map((z) => h('li', { key: z.id }, h('b', null, z.name), h('span', { class: 'wert' }, dauerText(z.proTag)), bandstueck('gemessen', { class: 'laenge', style: { width: `max(8px, ${(z.proTag / max) * 100}%)` } })))));
}

// ---------------------------------------------------------------- Ein Ereignis

const auswertung = gemerkt((d, f, id) => {
  const m = auswahl(d, f).filter((x) => x.ereignisId === id), dauern = m.map((x) => dauer(x));
  return { m, k: kennzahlen(dauern), v: verlauf(m, f), u: uhrzeiten(m, d.tageswechsel), hi: histogramm(dauern), w: nachWochentag(m) };
});

export function ereignisSeite(id, breite) {
  const d = app.dienst.daten, f = app.statistik.filter, { m, k, v, u, hi, w } = auswertung(d, f, id), rand = breite >= 760 ? 64 : 40;
  const innen = Math.min(1040, breite - rand), b = Math.floor(innen >= 720 ? (innen - 32) / 2 : innen), zeit = (x) => uhrzeitAus(x, d.tageswechsel);
  const zahl = (t, x) => h('div', null, h('dt', null, t), h('dd', null, x)), starts = u.punkte.map((p) => p.minuten);
  return h('div', { class: 'seite weit' }, unterseitenKopf(), seitenTitel(ereignisName(d, id)), filterKopf(), m.length === 0 ? leer(NICHTS) : [
    h('p', { class: 'riesig' }, `Ø ${dauerText(k.mittel)}`),
    h('dl', { class: 'kennzahlen' }, zahl('Median', dauerText(k.median)), zahl('Anzahl', k.anzahl), zahl('Min', dauerText(k.min)), zahl('Max', dauerText(k.max)), zahl('Summe', dauerText(k.summe))),
    h('div', { class: 'diagramme' },
      abschnitt(proWoche(f) ? 'Verlauf (Ø pro Woche)' : 'Verlauf (Ø pro Tag)', v.map((p) => `${datumKurz(p.tag)} ${dauerText(p.wert)}`).join(', '), verlaufBild(v, k.median, f, b)),
      abschnitt('Uhrzeit', `Start im Durchschnitt ${zeit(u.mittel)}, frühestens ${zeit(Math.min(...starts))}, spätestens ${zeit(Math.max(...starts))}`, uhrzeitBild(u, f, b, zeit), h('span', { class: 'etikett' }, `Ø-Start ${zeit(u.mittel)}`)),
      abschnitt('Verteilung', hi.filter((x) => x.anzahl).map((x) => `${dauerText(x.von)} bis ${dauerText(x.bis)}: ${x.anzahl} mal`).join(', '), balken(b, hi.map((x, i) => ({
        wert: x.anzahl, text: `${dauerText(x.von)}–${dauerText(x.bis)}: ${x.anzahl}×`, unten: i === 0 || i === hi.length - 1 || i === hi.length >> 1 ? dauerText(x.von) : null,
      })), Math.max(1, Math.ceil(Math.max(...hi.map((x) => x.anzahl)) / 4)), String)),
      abschnitt('Nach Wochentag', w.map((x, i) => x !== null && `${WOCHENTAG_KURZ[i]} Ø ${dauerText(x)}`).filter(Boolean).join(', '), balken(b, w.map((x, i) => ({
        wert: x === null ? 0 : x / MIN, text: `${WOCHENTAG_KURZ[i]}: ${x === null ? '–' : `Ø ${dauerText(x)}`}`, unten: WOCHENTAG_KURZ[i],
      })), minutenSchritt(Math.max(...w) / MIN), minutenAchse(minutenSchritt(Math.max(...w) / MIN)))))]);
}
const abschnitt = (titel, vorlesen, bild, rechts = null) => h('section', null, h('header', null, h('h2', null, titel), rechts), h('p', { class: 'nurvorlesen' }, vorlesen), bild);

// ---------------------------------------------------------------- Diagramme

const H = 200, UNTEN = 26, OBEN = 10;
const minutenSchritt = (max) => [1 / 60, 1 / 30, 1 / 12, 1 / 6, 0.25, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 240].find((s) => max / s <= 5) ?? Math.ceil(max / 300) * 60;
const minutenAchse = (schritt) => (m) => { const s = Math.round(m * 60); return schritt < 1 ? `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}` : String(s / 60); };
const ende = (max, schritt) => (Math.floor(max / schritt + 1e-6) + 1) * schritt;

/** Rahmen mit waagrechten Linien. Beim Überfahren oder Antippen steht der Wert des nächsten Punkts oben im Bild. */
function rahmen(b, links, [von, bis], schritt, achse, punkte, inhalt, unten) {
  const y = (w) => OBEN + (1 - (w - von) / (bis - von)) * (H - OBEN - UNTEN), linien = [];
  for (let w = von; w <= bis + 1e-9; w += schritt) linien.push(h('line', { class: 'gitter', x1: links, x2: b, y1: y(w), y2: y(w) }), w < bis - 1e-9 && h('text', { x: links - 7, y: y(w) + 4, class: 'ende' }, achse(w)));
  const zeigen = (e) => {
    const feld = e.currentTarget, r = feld.getBoundingClientRect(), x = e.clientX - r.left, py = e.clientY - r.top, o = feld.querySelector('output');
    const p = punkte(y).reduce((a, q) => (Math.hypot(q.x - x, (q.y - py) / 3) < Math.hypot(a.x - x, (a.y - py) / 3) ? q : a));
    o.textContent = p.text;
    o.style.setProperty('left', `${Math.max(0, Math.min(b - o.offsetWidth, p.x - o.offsetWidth / 2))}px`);
    o.style.setProperty('top', `${Math.max(0, p.y - 40)}px`);
    o.classList.add('an');
  };
  return h('div', { class: 'diagramm', 'aria-hidden': 'true', onpointermove: zeigen, onpointerdown: zeigen, onpointerleave: (e) => e.currentTarget.querySelector('output').classList.remove('an') },
    h('svg', { width: b, height: H, viewBox: `0 0 ${b} ${H}` }, linien, inhalt(y), unten), h('output', null));
}
function datumsAchse(f, b, links) {
  const n = Math.max(1, tageZwischen(f.von, f.bis)), x = (t) => links + 8 + (tageZwischen(f.von, t) / n) * (b - links - 16);
  const abstand = Math.max(1, Math.ceil(n / Math.max(1, Math.floor((b - links) / 74)))), marken = [];
  for (let i = 0; i <= n; i += abstand) { const t = plusTage(f.von, i), px = x(t); marken.push(h('text', { x: Math.min(b - 22, Math.max(links + 14, px)), y: H - 6, class: 'mitte' }, datumKurz(t))); }
  return { x, marken };
}
function verlaufBild(v, median, f, b) {
  const max = Math.max(median, ...v.map((p) => p.wert)) / MIN, schritt = minutenSchritt(max), { x, marken } = datumsAchse(f, b, 38);
  const orte = (y) => v.map((p) => ({ x: x(p.tag), y: y(p.wert / MIN), text: `${datumKurz(p.tag)}: Ø ${dauerText(p.wert)}` }));
  return rahmen(b, 38, [0, ende(max, schritt)], schritt, minutenAchse(schritt), orte, (y) => [h('line', { class: 'median', x1: 38, x2: b, y1: y(median / MIN), y2: y(median / MIN) }),
    h('polyline', { class: 'linie', points: orte(y).map((p) => `${p.x.toFixed(1)},${p.y.toFixed(1)}`).join(' ') }), v.length < 40 && orte(y).map((p) => h('circle', { cx: p.x, cy: p.y, r: 5 }))], marken);
}
function uhrzeitBild(u, f, b, zeit) {
  const m = u.punkte.map((p) => p.minuten), von = Math.floor(Math.min(...m) / 60) * 60, bis = Math.max(von + 60, Math.ceil(Math.max(...m) / 60) * 60), schritt = bis - von <= 120 ? 30 : Math.ceil((bis - von) / 240) * 60;
  const { x, marken } = datumsAchse(f, b, 48), orte = (y) => u.punkte.map((p) => ({ x: x(p.tag), y: y(p.minuten), text: `${datumKurz(p.tag)}: ${zeit(p.minuten)}` }));
  return rahmen(b, 48, [von, bis], schritt, zeit, orte, (y) => orte(y).map((p) => h('circle', { cx: p.x, cy: p.y, r: 5 })), marken);
}
function balken(b, werte, schritt, achse) {
  const links = 38, breit = (b - links) / werte.length, mitte = (i) => links + breit * (i + 0.5), orte = (y) => werte.map((w, i) => ({ x: mitte(i), y: y(w.wert), text: w.text }));
  return rahmen(b, links, [0, ende(Math.max(...werte.map((w) => w.wert)), schritt)], schritt, achse, orte, (y) => werte.map((w, i) => w.wert > 0 && h('rect', { x: mitte(i) - 9, width: 18, y: y(w.wert), height: y(0) - y(w.wert), rx: 2 })),
    werte.map((w, i) => w.unten && h('text', { x: Math.min(b - 24, mitte(i)), y: H - 6, class: 'mitte' }, w.unten)));
}
