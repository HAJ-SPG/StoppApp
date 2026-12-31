// Tagesprotokoll, Verwendung und Statistik.
import { aktive, ereignisName, kettenSortiert, klein, messungenAm } from './modell.js';
import { MAX_NAME, nameNormal } from './dienst.js';
import { kalenderKette, tageskette } from './tageslauf.js';
import { MIN, WOCHENTAG_KURZ, minutenText, plusTage, tagFuer, tageZwischen, teile, wochentag } from './zeit.js';

export { MAX_NAME };
export const dauer = (m, jetzt) => (m.stopp ?? jetzt) - m.start;
const summe = (l) => l.reduce((a, b) => a + b, 0);

/** Einträge sind { messung, fremd } oder { luecke: { von, bis } }. Lücken erscheinen ab 5 Min, gezählt werden alle. */
export function tagesProtokoll(d, tag, jetzt) {
  const messungen = messungenAm(d, tag);
  const kettenname = d.tageslaeufe.get(tag)?.ketteName ?? tageskette(d, tag).kette?.name ?? null;
  const eintraege = [];
  let luecken = 0;
  messungen.forEach((m, i) => {
    const von = i ? messungen[i - 1].stopp ?? jetzt : m.start;
    if (m.start > von) {
      luecken += m.start - von;
      if (m.start - von >= 5 * MIN) eintraege.push({ luecke: { von, bis: m.start } });
    }
    eintraege.push({ messung: m, fremd: m.ketteName !== null && m.ketteName !== kettenname });
  });
  const heute = tagFuer(jetzt, d.tageswechsel);
  return {
    info: kalenderKette(d, tag, heute), messungen, eintraege, luecken, zukunft: tag > heute,
    summe: summe(messungen.filter((m) => m.stopp !== null).map((m) => dauer(m))),
  };
}

// ---------------------------------------------------------------- Verwendung

/** „Mo–Fr“, „Mo, Mi, Fr“, „Mo–Mi, Sa“. */
export function wochentageText(tage) {
  const gruppen = [];
  for (const t of [...tage].sort((a, b) => a - b)) {
    if (gruppen.length && gruppen.at(-1).at(-1) === t - 1) gruppen.at(-1).push(t); else gruppen.push([t]);
  }
  const n = (t) => WOCHENTAG_KURZ[t - 1];
  return gruppen.flatMap((g) => (g.length > 2 ? [`${n(g[0])}–${n(g.at(-1))}`] : g.map(n))).join(', ');
}
const zaehlen = (n, eins, viele) => `${n} ${n === 1 ? eins : viele}`;
export const schritteText = (n) => zaehlen(n, 'Schritt', 'Schritte');
export const tageText = (n) => zaehlen(n, 'Tag', 'Tage');
export const messungenText = (n) => zaehlen(n, 'Messung', 'Messungen');

export function kettenVerwendung(d, id) {
  const tage = [...d.wochenregel].filter(([, k]) => k === id).map(([w]) => w);
  const n = [...d.tagesausnahmen.values()].filter((k) => k === id).length;
  return [tage.length && wochentageText(tage), n && zaehlen(n, 'Ausnahme', 'Ausnahmen')].filter(Boolean).join(' · ') || 'nicht eingeplant';
}
export const ketteWirdVerwendet = (d, id) => [...d.wochenregel.values(), ...d.tagesausnahmen.values()].includes(id);

/** „Arbeitstag ×2, Homeoffice · 301 Messungen“. `anzahl`: Messungen je Ereignis. */
export function ereignisVerwendung(d, id, anzahl = messungenJeEreignis(d)) {
  const ketten = kettenSortiert(d).map((k) => [k.name, k.schritte.filter((e) => e === id).length]).filter(([, n]) => n)
    .map(([name, n]) => (n > 1 ? `${name} ×${n}` : name));
  return [ketten.join(', '), messungenText(anzahl.get(id) ?? 0)].filter(Boolean).join(' · ');
}
export function messungenJeEreignis(d) {
  const z = new Map();
  for (const m of d.messungen.values()) z.set(m.ereignisId, (z.get(m.ereignisId) ?? 0) + 1);
  return z;
}

export function ereignisSuche(d, eingabe) {
  const q = klein(nameNormal(eingabe));
  const exakt = q ? [...d.ereignisse.values()].filter((e) => klein(e.name) === q) : [];
  return {
    treffer: aktive(d).filter((e) => klein(e.name).includes(q)),
    archiviert: exakt.find((e) => e.archiviert) ?? null,
    neuMoeglich: q !== '' && exakt.length === 0,
  };
}

// ---------------------------------------------------------------- Statistik

/** Der Kalenderzeitraum (woche, monat, jahr) um `tag`: [von, bis]. */
export function zeitraum(art, tag) {
  const [j, m] = teile(tag);
  if (art === 'woche') { const von = plusTage(tag, 1 - wochentag(tag)); return [von, plusTage(von, 6)]; }
  if (art === 'monat') {
    const von = `${tag.slice(0, 7)}-01`;
    const folge = m === 12 ? `${String(j + 1).padStart(4, '0')}-01-01` : `${tag.slice(0, 5)}${String(m + 1).padStart(2, '0')}-01`;
    return [von, plusTage(folge, -1)];
  }
  return [`${tag.slice(0, 4)}-01-01`, `${tag.slice(0, 4)}-12-31`];
}
export const zeitraumVerschieben = (art, [von, bis], richtung) => zeitraum(art, plusTage(richtung < 0 ? von : bis, richtung));
export function kalenderwoche(tag) {
  const do_ = plusTage(tag, 4 - wochentag(tag));
  return Math.floor(tageZwischen(`${do_.slice(0, 4)}-01-01`, do_) / 7) + 1;
}

/** Filter: { von, bis, kette: Name oder null, wochentage: Set, leer = alle }. */
export const gefiltert = (d, f) => [...d.messungen.values()].filter((m) => m.stopp !== null && m.tag >= f.von && m.tag <= f.bis
  && (f.kette === null || m.ketteName === f.kette) && (f.wochentage.size === 0 || f.wochentage.has(wochentag(m.tag))))
  .sort((a, b) => a.start - b.start);
export const kettennamen = (d) => [...new Set([...d.messungen.values()].map((m) => m.ketteName).filter((n) => n !== null))]
  .sort((a, b) => a.localeCompare(b, 'de'));
export const tageMit = (messungen) => new Set(messungen.map((m) => m.tag)).size;

const mittel = (l) => (l.length ? summe(l) / l.length : 0);
export function kennzahlen(dauern) {
  const s = [...dauern].sort((a, b) => a - b), h = s.length >> 1;
  return {
    anzahl: s.length, summe: summe(s), mittel: mittel(s), min: s[0] ?? 0, max: s.at(-1) ?? 0,
    median: s.length === 0 ? 0 : s.length % 2 ? s[h] : (s[h - 1] + s[h]) / 2,
  };
}
function gruppieren(liste, f) {
  const g = new Map();
  for (const x of liste) { const k = f(x); if (g.has(k)) g.get(k).push(x); else g.set(k, [x]); }
  return g;
}
export const proWoche = (f) => tageZwischen(f.von, f.bis) + 1 > 45;
/** Ø pro Tag, bei über 45 Tagen pro Woche: [{ tag, wert }]. */
export function verlauf(messungen, f) {
  const wochen = proWoche(f);
  const g = gruppieren(messungen, (m) => {
    const t = wochen ? plusTage(m.tag, 1 - wochentag(m.tag)) : m.tag;
    return t < f.von ? f.von : t; // Eine angeschnittene erste Woche beginnt mit dem Zeitraum.
  });
  return [...g].map(([tag, l]) => ({ tag, wert: mittel(l.map((m) => dauer(m))) })).sort((a, b) => (a.tag < b.tag ? -1 : 1));
}
export const uebersicht = (d, f) => [...gruppieren(gefiltert(d, f), (m) => m.ereignisId)]
  .map(([id, l]) => ({ id, name: ereignisName(d, id), k: kennzahlen(l.map((m) => dauer(m))), verlauf: verlauf(l, f) }))
  .sort((a, b) => b.k.summe - a.k.summe || a.name.localeCompare(b.name, 'de'));

/** Startzeiten als Minuten seit Tageswechsel, damit der Ø nicht über Mitternacht springt. Nach der Uhr gerechnet. */
export function uhrzeiten(messungen, tageswechsel) {
  const punkte = messungen.map((m) => {
    const t = new Date(m.start);
    return { tag: m.tag, minuten: (t.getHours() * 60 + t.getMinutes() - tageswechsel + 1440) % 1440 };
  });
  return { punkte, mittel: Math.round(mittel(punkte.map((p) => p.minuten))) };
}
export const uhrzeitAus = (minuten, tageswechsel) => minutenText((minuten + tageswechsel) % 1440);

/** 5–12 gleich breite Klassen (Wurzelregel): [{ von, bis, anzahl }]. */
export function histogramm(dauern) {
  if (!dauern.length) return [];
  const n = Math.min(12, Math.max(5, Math.ceil(Math.sqrt(dauern.length))));
  const s = dauern.map((d) => Math.floor(d / 1000)), min = Math.min(...s);
  const breite = Math.ceil((Math.max(...s) - min) / n) || 60;
  const klassen = Array.from({ length: n }, (_, i) => ({ von: (min + i * breite) * 1000, bis: (min + (i + 1) * breite) * 1000, anzahl: 0 }));
  for (const x of s) klassen[Math.min(n - 1, Math.floor((x - min) / breite))].anzahl++;
  return klassen;
}
/** Ø je Wochentag (Index 0 = Mo), null ohne Messungen. */
export function nachWochentag(messungen) {
  const g = gruppieren(messungen, (m) => wochentag(m.tag));
  return [1, 2, 3, 4, 5, 6, 7].map((w) => (g.has(w) ? mittel(g.get(w).map((m) => dauer(m))) : null));
}
/** Ø pro Tag, bezogen auf Tage mit Messungen im Filter. */
export function meinTag(d, f) {
  const messungen = gefiltert(d, f), tage = tageMit(messungen);
  const zeilen = [...gruppieren(messungen, (m) => m.ereignisId)]
    .map(([id, l]) => ({ id, name: ereignisName(d, id), proTag: summe(l.map((m) => dauer(m))) / tage })).sort((a, b) => b.proTag - a.proTag);
  return { zeilen, tage, summe: summe(zeilen.map((z) => z.proTag)) };
}
