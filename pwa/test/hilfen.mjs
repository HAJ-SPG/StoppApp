import { Dienst } from '../web/js/dienst.js';
import { LEER, alsJson, ausJson, idsErsetzen, kennung, klein, messungenAm, unterschiede, zufallsId, zufallsKennung } from '../web/js/modell.js';
import { standNeu } from '../web/js/stand.js';
import { AbgleichFehler } from '../web/js/abgleich.js';
import { MIN } from '../web/js/zeit.js';

export const FREITAG = '2026-11-06';
export const um = (h, m, tag = FREITAG) => new Date(`${tag}T${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}:00`).getTime();
export const min = (n) => n * MIN;

const nachId = (l) => new Map(l.map((x) => [x.id, x]));
/** Kette 1 „Arbeitstag“ (1, 2, 3) Mo–Fr, Kette 2 „Wochenende“ (1, 4) Sa–So. */
export const beispiel = () => ({
  ...LEER,
  ereignisse: nachId(['Aufstehen', 'Zähneputzen', 'Arbeit fahren', 'Kaffee'].map((name, i) => ({ id: i + 1, name, archiviert: false }))),
  ketten: nachId([
    { id: 1, name: 'Arbeitstag', farbe: 0, sortierung: 0, schritte: [1, 2, 3] },
    { id: 2, name: 'Wochenende', farbe: 1, sortierung: 1, schritte: [1, 4] },
  ]),
  wochenregel: new Map([1, 2, 3, 4, 5, 6, 7].map((w) => [w, w < 6 ? 1 : 2])),
});

export function uhr(jetzt = um(7, 0)) {
  const f = () => f.zeit;
  f.zeit = jetzt;
  f.vor = (ms) => { f.zeit += ms; };
  return f;
}
export function neuerDienst(daten = beispiel(), u = uhr()) { return [new Dienst({ daten, uhr: u }), u]; }

/** Wie ein Gerät mit eigenen Daten: IDs weltweit eindeutig, Abgleich eingeschaltet. */
export function fuerAbgleich(d) {
  const neu = (k) => new Map([...k.keys()].map((id) => [id, zufallsId()]));
  return { ...idsErsetzen(d, { ereignisse: neu(d.ereignisse), ketten: neu(d.ketten), messungen: neu(d.messungen) }), abgleich: standNeu(zufallsKennung()) };
}

/** Verhält sich wie server/src: nummerierte Datensätze, Annahme nur vom aktuellen Stand. */
export class TestServer {
  epoche = 'e1'; nummer = 0; saetze = new Map(); geraete = new Map(); seite = 7; #epochen = 1;
  sichern() {
    const { nummer } = this, s = new Map(this.saetze), g = new Map(this.geraete);
    return () => Object.assign(this, { nummer, epoche: `e${++this.#epochen}`, saetze: new Map(s), geraete: new Map(g) });
  }
  leeren() { Object.assign(this, { nummer: 0, epoche: `e${++this.#epochen}`, saetze: new Map(), geraete: new Map() }); }
  holen(konto, seit) {
    const neu = [...this.saetze.values()].filter(([n]) => n > seit).sort((a, b) => a[0] - b[0]);
    const teil = neu.slice(0, this.seite), mehr = neu.length > this.seite;
    return { konto, epoche: this.epoche, nummer: mehr ? teil.at(-1)[0] : this.nummer, mehr, saetze: teil.map(([, s]) => ausJson(JSON.parse(s))) };
  }
  senden(geraet, epoche, basis, { kennung: k, saetze }) {
    const g = this.geraete.get(geraet);
    if (g && g[0] === k && epoche === this.epoche) return g[1];
    if (epoche !== this.epoche || basis !== this.nummer) return null;
    for (const s of saetze) this.saetze.set(kennung(s), [++this.nummer, JSON.stringify(alsJson(s))]);
    this.geraete.set(geraet, [k, this.nummer]);
    return this.nummer;
  }
}
/** Netz, das Anfragen und Antworten verliert und Verlorenes später doch zustellt. */
export class TestNetz {
  offline = false; nurHolen = false; sendungen = null; konto = 'anna'; verspaetet = [];
  constructor(server, zufall = null, verlust = 0) { Object.assign(this, { server, zufall, verlust }); }
  #pech() { return this.zufall !== null && this.zufall() < this.verlust; }
  async holen(seit) {
    await null;
    if (this.offline || this.#pech()) throw new AbgleichFehler('offline');
    return this.server.holen(this.konto, seit);
  }
  async senden({ geraet, epoche, nummer, sendung }) {
    await null;
    const weg = () => { throw new AbgleichFehler('offline'); };
    const jetzt = () => this.server.senden(geraet, epoche, nummer, sendung);
    if (this.nurHolen || this.sendungen === 0) weg();
    if (this.sendungen !== null) this.sendungen--;
    if (this.offline || this.#pech()) { if (this.#pech()) this.verspaetet.push(jetzt); weg(); }
    const n = jetzt();
    if (this.#pech()) weg();
    return n;
  }
}

/** Alle Verstöße gegen die Regeln der Fachlogik. */
export function verstoesse(d) {
  const f = [], m = [...d.messungen.values()];
  const fertig = m.filter((x) => x.stopp !== null).sort((a, b) => a.start - b.start);
  if (m.length - fertig.length > 1) f.push('mehrere laufen');
  fertig.forEach((x, i) => {
    if (x.stopp <= x.start) f.push('leere Messung');
    if (i && fertig[i - 1].stopp > x.start) f.push('Überschneidung');
  });
  for (const k of [d.ereignisse, d.ketten]) {
    const n = [...k.values()].map((x) => klein(x.name));
    if (new Set(n).size !== n.length) f.push('Name doppelt');
  }
  if (m.some((x) => !d.ereignisse.has(x.ereignisId))) f.push('Messung ohne Ereignis');
  for (const k of d.ketten.values()) if (k.schritte.some((e) => d.ereignisse.get(e)?.archiviert ?? true)) f.push('Schritt ohne aktives Ereignis');
  for (const k of [...d.wochenregel.values(), ...d.tagesausnahmen.values(), ...[...d.tageslaeufe.values()].map((l) => l.ketteId)]) {
    if (k !== null && !d.ketten.has(k)) f.push('Verweis auf fehlende Kette');
  }
  for (const l of d.tageslaeufe.values()) {
    if (l.schritte.some((e) => !d.ereignisse.has(e))) f.push('Tageslauf ohne Ereignis');
    const p = messungenAm(d, l.tag).map((x) => x.schrittPosition).filter((x) => x !== null);
    if (new Set(p).size !== p.length) f.push('Schritt doppelt erledigt');
  }
  return f;
}
export const abweichung = (a, b) => unterschiede(a, b).map(alsJson);
