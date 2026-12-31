// Datenbestand, Datensätze und Prüfungen. Ein Datenbestand ist unveränderlich: Jede Änderung
// ergibt einen neuen, unveränderte Teile bleiben dieselben Objekte.
import { STANDARD_TAGESWECHSEL, istTag } from './zeit.js';

/** Ein fachlicher Fehler mit deutscher Meldung für die Oberfläche. */
export class FachFehler extends Error {}

/**
 * ereignisse:     id → { id, name, archiviert }
 * ketten:         id → { id, name, farbe, sortierung, schritte: [ereignisId] }
 * wochenregel:    1–7 → ketteId
 * tagesausnahmen: tag → ketteId oder null („Keine Kette“)
 * tageslaeufe:    tag → { tag, ketteId, ketteName, schritte, naechster, uebersprungen: [position] }
 * messungen:      id → { id, ereignisId, start, stopp, tag, ketteName, schrittPosition }
 */
export const LEER = Object.freeze({
  tageswechsel: STANDARD_TAGESWECHSEL,
  ereignisse: new Map(), ketten: new Map(), wochenregel: new Map(),
  tagesausnahmen: new Map(), tageslaeufe: new Map(), messungen: new Map(),
  abgleich: null,
});

/** In `naechster`: Die Kette war beim Anlegen noch leer, ihre Schritte kommen heute noch dazu. */
export const MITWACHSEND = -1;
export const waechstMit = (lauf) => lauf.naechster === MITWACHSEND || lauf.schritte.length === 0;

/** Vergleicht Werte aus Zahlen, Texten, Listen und einfachen Objekten. */
export function gleich(a, b) {
  if (a === b) return true;
  if (a === null || b === null || typeof a !== 'object' || typeof b !== 'object') return false;
  if (Array.isArray(a)) return Array.isArray(b) && a.length === b.length && a.every((x, i) => gleich(x, b[i]));
  const k = Object.keys(a);
  return k.length === Object.keys(b).length && k.every((n) => gleich(a[n], b[n]));
}

export const mit = (karte, k, wert) => new Map(karte).set(k, wert);
export function ohne(karte, k) {
  const neu = new Map(karte);
  neu.delete(k);
  return neu;
}
export const filtern = (karte, f) => new Map([...karte].filter(([k, v]) => f(v, k)));
export const klein = (s) => s.toLowerCase();

const nachStart = (a, b) => a.start - b.start;
export const messungenAm = (d, tag) => [...d.messungen.values()].filter((m) => m.tag === tag).sort(nachStart);
export function laufende(d) {
  for (const m of d.messungen.values()) if (m.stopp === null) return m;
  return null;
}
const nachName = (a, b) => (klein(a.name) < klein(b.name) ? -1 : klein(a.name) > klein(b.name) ? 1 : 0);
const anzeige = new Intl.Collator('de');
export const nachAnzeige = (a, b) => anzeige.compare(a.name, b.name) || nachName(a, b);
export const aktive = (d) => [...d.ereignisse.values()].filter((e) => !e.archiviert).sort(nachAnzeige);
export const archivierte = (d) => [...d.ereignisse.values()].filter((e) => e.archiviert).sort(nachAnzeige);
export const kettenSortiert = (d) => [...d.ketten.values()].sort((a, b) => a.sortierung - b.sortierung || a.id - b.id);
export const ereignisName = (d, id) => d.ereignisse.get(id)?.name ?? '?';

// ---------------------------------------------------------------- Zufall

/** Zufällige ID zwischen 2^32 und 2^52: exakt darstellbar und auf jedem Gerät verschieden. */
export function zufallsId() {
  const [a, b] = crypto.getRandomValues(new Uint32Array(2));
  return (1 + (a % 0xfffff)) * 0x100000000 + b;
}
export const zufallsKennung = () =>
  Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join('');

// ---------------------------------------------------------------- Datensätze für den Abgleich

/** Arten in der Reihenfolge zum Senden: Worauf ein Datensatz verweist, kommt vor ihm an. */
export const KARTE = {
  ereignis: 'ereignisse', kette: 'ketten', wochenregel: 'wochenregel',
  tagesausnahme: 'tagesausnahmen', tageslauf: 'tageslaeufe', messung: 'messungen',
};
const NACH_TAG = new Set(['tagesausnahme', 'tageslauf']);
const schluesselWert = (art, s) => (NACH_TAG.has(art) ? s : Number(s));

/** Ein Datensatz: { art, schluessel, wert, fassung }. `wert` null heißt gelöscht. */
export const satz = (art, schluessel, wert, fassung = 0) => ({ art, schluessel: String(schluessel), wert, fassung });
export const kennung = (s) => `${s.art}/${s.schluessel}`;
export const ausKennung = (k) => { const i = k.indexOf('/'); return [k.slice(0, i), k.slice(i + 1)]; };

// Eine Tagesausnahme „Keine Kette“ ist als Wert { ketteId: null }, sonst wäre sie von „gelöscht“ nicht zu unterscheiden.
const alsWert = (art, v) => (art === 'tagesausnahme' ? { ketteId: v } : v);

/** Der Wert zu einer Kennung, null = gibt es nicht. */
export function satzWert(d, art, schluessel) {
  if (art === 'einstellung') return d.tageswechsel;
  const karte = d[KARTE[art]], k = schluesselWert(art, schluessel);
  return karte.has(k) ? alsWert(art, karte.get(k)) : null;
}

function inhalt({ art, wert: w }) {
  if (w === null) return null;
  switch (art) {
    case 'einstellung': case 'wochenregel': return { wert: w };
    case 'ereignis': return { name: w.name, archiviert: w.archiviert };
    case 'kette': return { name: w.name, farbe: w.farbe, sortierung: w.sortierung, schritte: w.schritte };
    case 'tagesausnahme': return { kette: w.ketteId };
    case 'tageslauf': return {
      kette: w.ketteId, ketteName: w.ketteName, schritte: w.schritte, naechster: w.naechster, uebersprungen: w.uebersprungen,
    };
    default: return {
      ereignis: w.ereignisId, start: w.start, stopp: w.stopp, tag: w.tag, ketteName: w.ketteName, schritt: w.schrittPosition,
    };
  }
}
export const alsJson = (s) => ({ art: s.art, schluessel: s.schluessel, inhalt: inhalt(s), fassung: s.fassung });

const G = Number.MAX_SAFE_INTEGER;
function soll(ok, was = 'Datensatz') { if (!ok) throw new SyntaxError(`Ungültig: ${was}`); }
function zahl(x, von, bis) { soll(Number.isSafeInteger(x) && x >= von && x <= bis, 'Zahl'); return x; }
const id = (x) => zahl(x, 1, G);
const zeit = (x) => zahl(x, -62135596800000, 253402300799999);
const text = (x) => { soll(typeof x === 'string' && x.length > 0 && x.length <= 1000, 'Text'); return x; };
const tag = (x) => { soll(istTag(x), 'Tag'); return x; };
const liste = (x, f) => { soll(Array.isArray(x), 'Liste'); return x.map(f); };
const oderNull = (x, f) => (x === null || x === undefined ? null : f(x));

/** Liest einen Datensatz vom Server und prüft jedes Feld. */
export function ausJson(j) {
  soll(j !== null && typeof j === 'object' && typeof j.schluessel === 'string');
  const { art, schluessel: s, inhalt: i } = j;
  let k = s;
  if (art === 'einstellung') soll(s === 'tageswechsel');
  else {
    soll(Object.hasOwn(KARTE, art));
    if (NACH_TAG.has(art)) tag(s);
    else { k = zahl(Number(s), 1, art === 'wochenregel' ? 7 : G); soll(String(k) === s); }
  }
  const fassung = zahl(j.fassung, 1, G);
  if (i === null) { soll(art !== 'einstellung'); return satz(art, s, null, fassung); }
  soll(typeof i === 'object' && i !== undefined);
  return satz(art, s, lesen(art, k, i), fassung);
}
/** 0 bis 5 sind die festen Farben, darüber steht eine eigene als 0x1000000 + RRGGBB. */
const farbe = (x) => (x > 5 ? zahl(x, 0x1000000, 0x1ffffff) : zahl(x, 0, 5));
function lesen(art, k, i) {
  switch (art) {
    case 'einstellung': return zahl(i.wert, 0, 360);
    case 'wochenregel': return id(i.wert);
    case 'ereignis': soll(typeof i.archiviert === 'boolean'); return { id: k, name: text(i.name), archiviert: i.archiviert };
    case 'kette': return {
      id: k, name: text(i.name), farbe: farbe(i.farbe), sortierung: zahl(i.sortierung, -G, G), schritte: liste(i.schritte, id),
    };
    case 'tagesausnahme': return { ketteId: oderNull(i.kette, id) };
    case 'tageslauf': return {
      tag: k, ketteId: oderNull(i.kette, id), ketteName: text(i.ketteName), schritte: liste(i.schritte, id),
      naechster: oderNull(i.naechster, (x) => zahl(x, -1, G)),
      uebersprungen: sortiert(liste(i.uebersprungen, (x) => zahl(x, 0, G))),
    };
    default: {
      const start = zeit(i.start), stopp = oderNull(i.stopp, zeit);
      soll(stopp === null || stopp > start, 'Zeitraum');
      return {
        id: k, ereignisId: id(i.ereignis), start, stopp, tag: tag(i.tag),
        ketteName: oderNull(i.ketteName, text), schrittPosition: oderNull(i.schritt, (x) => zahl(x, 0, G)),
      };
    }
  }
}
export const sortiert = (positionen) => [...new Set(positionen)].sort((a, b) => a - b);

/** Was sich von `alt` nach `neu` geändert hat, in der Reihenfolge zum Senden. */
export function unterschiede(alt, neu) {
  const gesetzt = [], weg = [];
  if (alt.tageswechsel !== neu.tageswechsel) gesetzt.push(satz('einstellung', 'tageswechsel', neu.tageswechsel));
  for (const [art, name] of Object.entries(KARTE)) {
    const a = alt[name], n = neu[name];
    if (a === n) continue;
    for (const [k, v] of n) if (!a.has(k) || !gleich(a.get(k), v)) gesetzt.push(satz(art, k, alsWert(art, v)));
    for (const k of a.keys()) if (!n.has(k)) weg.push(satz(art, k, null));
  }
  // Ein anderes Gerät sieht auch die Zwischenstände. Deshalb endet eine Messung, bevor die nächste läuft, gelöscht
  // wird zuerst, was auf anderes verweist, und ins Archiv kommt ein Ereignis erst, wenn keine Kette es mehr hat.
  const rang = (s) => {
    if (s.art === 'messung' && s.wert.stopp === null) return 2;
    return s.art === 'ereignis' && s.wert.archiviert && alt.ereignisse.has(s.wert.id) ? 1 : 0;
  };
  const von = (r) => gesetzt.filter((s) => rang(s) === r);
  return [...von(0), ...von(1), ...weg.reverse(), ...von(2)];
}

/** `d` mit den Datensätzen, spätere überschreiben frühere. */
export function mitSaetzen(d, saetze) {
  if (saetze.length === 0) return d;
  const neu = { ...d };
  for (const s of saetze) {
    if (s.art === 'einstellung') { neu.tageswechsel = s.wert ?? STANDARD_TAGESWECHSEL; continue; }
    const name = KARTE[s.art], k = schluesselWert(s.art, s.schluessel);
    if (neu[name] === d[name]) neu[name] = new Map(d[name]);
    if (s.wert === null) neu[name].delete(k);
    else neu[name].set(k, s.art === 'tagesausnahme' ? s.wert.ketteId : s.wert);
  }
  return neu;
}

/** `d` mit ersetzten IDs. Was in den Zuordnungen fehlt, bleibt. */
export function idsErsetzen(d, { ereignisse = new Map(), ketten = new Map(), messungen = new Map() }) {
  if (!ereignisse.size && !ketten.size && !messungen.size) return d;
  const e = (x) => ereignisse.get(x) ?? x, k = (x) => ketten.get(x) ?? x, m = (x) => messungen.get(x) ?? x;
  const kn = (x) => (x === null ? null : k(x));
  const neu = (karte, f) => new Map([...karte].map(([a, b]) => f(a, b)));
  return {
    ...d,
    ereignisse: neu(d.ereignisse, (i, x) => [e(i), { ...x, id: e(i) }]),
    ketten: neu(d.ketten, (i, x) => [k(i), { ...x, id: k(i), schritte: x.schritte.map(e) }]),
    wochenregel: neu(d.wochenregel, (w, x) => [w, k(x)]),
    tagesausnahmen: neu(d.tagesausnahmen, (t, x) => [t, kn(x)]),
    // Verweist der Lauf auf eine Kette, die es nicht mehr gibt, gilt sie als gelöscht.
    tageslaeufe: neu(d.tageslaeufe, (t, l) => [t, { ...l, ketteId: d.ketten.has(l.ketteId) ? kn(l.ketteId) : null, schritte: l.schritte.map(e) }]),
    messungen: neu(d.messungen, (i, x) => [m(i), { ...x, id: m(i), ereignisId: e(x.ereignisId) }]),
  };
}
