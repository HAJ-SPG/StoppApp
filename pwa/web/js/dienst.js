// Die Fachlogik der StoppApp: hält den Datenbestand, führt Aktionen aus, speichert und meldet jede Änderung.
import {
  FachFehler, LEER, MITWACHSEND, filtern, kennung, kettenSortiert, klein, laufende, messungenAm, mit, mitSaetzen, ohne,
  sortiert, unterschiede, waechstMit, zufallsId, zufallsKennung, ereignisName,
} from './modell.js';
import { standNeu } from './stand.js';
import { heuteZustand, nachtragungsSchritt, schrittStatus, tageskette, waehlbar } from './tageslauf.js';
import { tagFuer, uhrzeitText } from './zeit.js';
import { bereinigen, mitZusatz } from './zusammenfuehren.js';

export const MAX_NAME = 100;
const UNSICHTBAR = /[\x00-\x1f\x7f-\x9f\u200b\u2060\ufeff\u202a-\u202e\u2066-\u2069]|[\ud800-\udfff]/gu;
const NUR_VERBINDEND = /[\s\u00ad\u034f\u061c\u115f\u1160\u17b4\u17b5\u180e\u200c-\u200f\u2061-\u2064\u2800\u3164\ufe00-\ufe0f\uffa0]/g;

/** Ein Name ohne Rand-Leerzeichen, Steuerzeichen und halbe Emojis. Ohne sichtbares Zeichen wird er leer. */
export function nameNormal(roh) {
  const name = roh.replace(/[\t\r\n]/g, ' ').replace(UNSICHTBAR, '').trim();
  return name.replace(NUR_VERBINDEND, '') === '' ? '' : name;
}

/** Stopp nach Start, nicht in der Zukunft, keine Überschneidung (die laufende zählt bis jetzt). */
function pruefeMessung(d, { start, stopp, jetzt, ignorieren = null }) {
  if (stopp <= start) throw new FachFehler('Der Stopp muss nach dem Start liegen.');
  if (stopp > jetzt) throw new FachFehler('Der Stopp darf nicht in der Zukunft liegen.');
  for (const m of [...d.messungen.values()].sort((a, b) => a.start - b.start)) {
    if (m.id === ignorieren || start >= (m.stopp ?? jetzt) || m.start >= stopp) continue;
    throw new FachFehler(`Überschneidet sich mit „${ereignisName(d, m.ereignisId)}“ `
      + `(${uhrzeitText(m.start)}–${m.stopp === null ? 'läuft' : uhrzeitText(m.stopp)}).`);
  }
}

export class Dienst {
  #daten; #geschrieben; #vorher = null; #version = 0; #rueckgaengigVersion = null;
  #schreiben = Promise.resolve();
  #beobachter = new Set();
  speicherFehler = null;
  geschlossen = false;
  /** Bekommt Sätze über Messungen, die „Rückgängig“ nach einem Abgleich kürzen musste. */
  beiHinweis = null;

  constructor({ daten = LEER, speicher = null, uhr = Date.now } = {}) {
    this.#daten = this.#geschrieben = daten;
    this.speicher = speicher;
    this.uhr = uhr;
  }

  get daten() { return this.#daten; }
  get jetzt() { return this.uhr(); }
  get heute() { return tagFuer(this.jetzt, this.#daten.tageswechsel); }
  get zustand() { return heuteZustand(this.#daten, this.jetzt); }
  /** Wartet, bis alle Änderungen geschrieben sind. */
  get gespeichert() { return this.#schreiben; }
  get allesGespeichert() { return !this.speicher || (!this.speicherFehler && this.#geschrieben === this.#daten); }

  beobachten(f) { this.#beobachter.add(f); return () => this.#beobachter.delete(f); }
  #melden() { for (const f of [...this.#beobachter]) f(); }

  #setzen(neu, rueckgaengig = true) {
    const alt = this.#daten;
    if (this.geschlossen || alt === neu) return;
    this.#daten = neu;
    if (rueckgaengig) {
      this.#vorher = alt;
      this.#rueckgaengigVersion = ++this.#version;
    }
    this.#schreibenPlanen(neu);
    this.#melden();
  }

  #schreibenPlanen(ziel) {
    if (!this.speicher) return;
    this.#schreiben = this.#schreiben.then(async () => {
      if (this.geschlossen || (this.#geschrieben === ziel && !this.speicherFehler)) return;
      try {
        // Nach einem Fehler von dort aus, was sicher geschrieben ist.
        await this.speicher.speichern(this.#geschrieben, ziel);
        this.#geschrieben = ziel;
        if (this.speicherFehler) { this.speicherFehler = null; this.#melden(); }
      } catch (e) {
        if (this.geschlossen) return;
        this.speicherFehler = e;
        this.#melden();
      }
    });
  }
  erneutSpeichern() { this.#schreibenPlanen(this.#daten); return this.#schreiben; }
  /** Ab jetzt wird nichts mehr geschrieben (ein anderer Tab hat übernommen). */
  schliessen() { this.geschlossen = true; }

  /** Führt eine Änderung aus. Das Ergebnis taugt für `rueckgaengig`. */
  #aendern(f, tagZuerst = true) {
    if (tagZuerst) this.tagesSicherstellen();
    this.#setzen(f(this.#ohneKuenftigeLaeufe(this.#daten)));
    // Bekommt heute durch die Änderung eine Kette, gilt sie sofort.
    this.tagesSicherstellen();
    return this.#version;
  }

  kannRueckgaengig(version) { return this.#vorher !== null && version === this.#rueckgaengigVersion; }
  rueckgaengig(version) {
    if (!this.kannRueckgaengig(version)) return false;
    const v = this.#vorher, stand = this.#daten.abgleich;
    this.#rueckgaengigVergessen();
    // Der Abgleich ist inzwischen vielleicht weiter, er wird nicht zurückgenommen.
    const { daten, hinweise } = stand ? bereinigen({ ...v, abgleich: stand }, { ersatz: [this.#daten] }) : { daten: v, hinweise: [] };
    this.#setzen(daten, false);
    if (hinweise.length) this.beiHinweis?.(hinweise);
    this.tagesSicherstellen();
    return true;
  }
  #rueckgaengigVergessen() { this.#vorher = null; this.#rueckgaengigVersion = null; this.#version++; }

  #neueId(...belegt) {
    const alle = new Set(belegt.flatMap((x) => [...x]));
    let id;
    do id = zufallsId(); while (alle.has(id));
    return id;
  }

  // ---------------------------------------------------------------- Abgleich

  /** Übernimmt einen zusammengeführten Stand. „Rückgängig“ nimmt danach nur die eigene letzte Änderung zurück. */
  abgleichUebernehmen(neu) {
    if (this.#vorher) {
      const fremd = unterschiede(this.#daten, neu);
      const eigene = new Set(unterschiede(this.#vorher, this.#daten).map(kennung));
      const danach = mitSaetzen(this.#vorher, fremd);
      // Beim Vereinen gleicher Namen kann ein Ereignis eine andere ID bekommen haben.
      const verwendet = [
        ...[...danach.messungen.values()].map((m) => m.ereignisId),
        ...[...danach.ketten.values(), ...danach.tageslaeufe.values()].flatMap((x) => x.schritte),
      ];
      if (fremd.some((s) => eigene.has(kennung(s))) || verwendet.some((e) => !danach.ereignisse.has(e) && !neu.ereignisse.has(e))) {
        this.#vorher = null;
        this.#rueckgaengigVersion = null;
      } else this.#vorher = danach;
    }
    this.#setzen(neu, false);
  }
  abgleichStandSetzen(abgleich) { this.#setzen({ ...this.#daten, abgleich }, false); }
  /** Entfernt alle Daten von diesem Gerät, der Server behält seine. */
  geraetLeeren() {
    this.#rueckgaengigVergessen();
    this.#setzen({ ...LEER, abgleich: this.#daten.abgleich ? standNeu(zufallsKennung()) : null }, false);
  }

  // ---------------------------------------------------------------- Tageslauf

  /** Legt beim ersten Öffnen oder der ersten Aktion eines Tages den Tageslauf als Schnappschuss der Tageskette an. */
  tagesSicherstellen() {
    const tag = this.heute;
    if (this.#daten.tageslaeufe.has(tag)) return;
    const lauf = laufAus(this.#daten, tag);
    if (lauf) this.#setzen(mitLauf(this.#daten, lauf), false);
  }
  /** Nach einem verstellten Tageswechsel gibt es schon einen Lauf für morgen. Ohne Fortschritt entsteht er am Tag selbst neu. */
  #ohneKuenftigeLaeufe(d) {
    const heute = this.heute;
    const weg = [...d.tageslaeufe.values()].filter((l) => l.tag > heute && !l.uebersprungen.length && !messungenAm(d, l.tag).length);
    return weg.length ? { ...d, tageslaeufe: filtern(d.tageslaeufe, (l) => !weg.includes(l)) } : d;
  }

  // ---------------------------------------------------------------- Heute

  /** Wurde die Uhr zurückgestellt und liegt der Start in einer gemessenen Zeit, beginnt die Messung an deren Ende. */
  #nachFertigen(start) {
    for (const m of [...this.#daten.messungen.values()].filter((x) => x.stopp !== null).sort((a, b) => a.start - b.start)) {
      if (m.start <= start && m.stopp > start) start = m.stopp;
    }
    return start;
  }
  #keineLaufende() { if (laufende(this.#daten)) throw new FachFehler('Es läuft schon eine Messung.'); }
  #laufende() {
    const m = laufende(this.#daten);
    if (!m) throw new FachFehler('Es läuft keine Messung.');
    return m;
  }

  /** Der große Knopf: stoppt die laufende Messung oder startet den nächsten Schritt. */
  knopfDruecken() { return laufende(this.#daten) ? this.stoppen() : this.starten(); }

  starten() {
    this.tagesSicherstellen();
    this.#keineLaufende();
    const { naechster: n, lauf, tag } = this.zustand;
    if (n === null || !lauf) throw new FachFehler('Kein Schritt zum Starten.');
    return this.#aendern((d) => mitLaufWert(mitMessung(d, {
      id: this.#neueId(d.messungen.keys()), ereignisId: lauf.schritte[n], start: this.#nachFertigen(this.jetzt), stopp: null,
      tag, ketteName: lauf.ketteName, schrittPosition: n,
    }), { ...lauf, naechster: null }));
  }
  stoppen() {
    const m = this.#laufende();
    const stopp = Math.max(this.jetzt, m.start + 1);
    // Unter einer Millisekunde oder bei zurückgestellter Uhr zählt eine Sekunde.
    return this.#stoppenUm(m, this.jetzt > m.start ? stopp : m.start + 1000);
  }
  #stoppenUm(m, stopp) {
    // Nach einer zurückgestellten Uhr kann nach der laufenden schon eine fertige liegen: Dann endet sie spätestens dort.
    for (const a of this.#daten.messungen.values()) if (a.start > m.start && a.start < stopp) stopp = a.start;
    return this.#aendern((d) => mitMessung(d, { ...m, stopp }));
  }
  ueberspringen() {
    this.tagesSicherstellen();
    const { naechster: n, lauf } = this.zustand;
    if (n === null || !lauf) throw new FachFehler('Kein Schritt zum Überspringen.');
    return this.#aendern((d) => mitLaufWert(d, {
      ...lauf, uebersprungen: sortiert([...lauf.uebersprungen, n]), naechster: lauf.naechster === n || waechstMit(lauf) ? null : lauf.naechster,
    }));
  }
  naechstesWaehlen(position) {
    this.tagesSicherstellen();
    const { lauf, schritte } = this.zustand;
    if (!lauf || !schritte[position] || !waehlbar(schritte[position])) throw new FachFehler('Dieser Schritt kann nicht gewählt werden.');
    return this.#aendern((d) => mitLaufWert(d, { ...lauf, naechster: position }));
  }
  /** Startet sofort ein beliebiges Ereignis außerhalb der Kette. */
  einschieben(ereignisId) {
    this.tagesSicherstellen();
    this.#keineLaufende();
    const e = this.#daten.ereignisse.get(ereignisId);
    if (!e || e.archiviert) throw new FachFehler('Unbekanntes Ereignis.');
    return this.#aendern((d) => this.#eingeschoben(d, ereignisId));
  }
  einschiebenNeu(name) {
    this.tagesSicherstellen();
    this.#keineLaufende();
    return this.#aendern((d) => { const [d2, id] = this.#mitEreignis(d, name); return this.#eingeschoben(d2, id); });
  }
  #eingeschoben(d, ereignisId) {
    const tag = this.heute;
    return mitMessung(laufFest(d, tag), {
      id: this.#neueId(d.messungen.keys()), ereignisId, start: this.#nachFertigen(this.jetzt), stopp: null, tag,
      ketteName: d.tageslaeufe.get(tag)?.ketteName ?? null, schrittPosition: null,
    });
  }

  kannGestopptVor(ms) { const m = laufende(this.#daten); return m !== null && this.jetzt - ms > m.start; }
  gestopptVor(ms) {
    const m = this.#laufende();
    if (!this.kannGestopptVor(ms)) throw new FachFehler('Die Messung läuft noch nicht so lange.');
    return this.#stoppenUm(m, this.jetzt - ms);
  }
  /** Setzt den Start, höchstens bis zum Stopp der vorigen Messung. */
  begonnenVor(ms) {
    const m = this.#laufende();
    let start = this.jetzt - ms;
    for (const a of this.#daten.messungen.values()) if (a.stopp !== null && a.start <= m.start && a.stopp > start) start = a.stopp;
    start = this.#nachFertigen(start);
    return this.#aendern((d) => mitMessung(d, begonnenAm(d, m, start)));
  }
  verwerfen() { const m = this.#laufende(); return this.#aendern((d) => ({ ...d, messungen: ohne(d.messungen, m.id) })); }

  // ---------------------------------------------------------------- Kalender

  /** Setzt für `tage` eine Tagesausnahme, null = „Keine Kette“. */
  ketteFuerTageSetzen(tage, ketteId) {
    if (ketteId !== null) this.#kette(ketteId);
    return this.#aendern((d) => this.#laeufeErneuern(
      { ...d, tagesausnahmen: new Map([...d.tagesausnahmen, ...tage.map((t) => [t, ketteId])]) }, tage));
  }
  wochenregelVerwenden(tage) {
    return this.#aendern((d) => this.#laeufeErneuern(
      { ...d, tagesausnahmen: filtern(d.tagesausnahmen, (_, t) => !tage.includes(t)) }, tage.filter((t) => d.tagesausnahmen.has(t))));
  }
  #laeufeErneuern(d, tage) {
    const heute = this.heute;
    for (const t of tage) if (t === heute || (t > heute && d.tageslaeufe.has(t))) d = laufErneuern(d, t);
    return d;
  }
  /** Wochentag 1–7 → Kette oder null. */
  wochenregelSetzen(regel) {
    return this.#aendern((d) => ({ ...d, wochenregel: new Map([1, 2, 3, 4, 5, 6, 7].filter((w) => regel[w]).map((w) => [w, regel[w]])) }));
  }
  messungNachtragen({ tag, ereignisId, start, stopp }) {
    pruefeMessung(this.#daten, { start, stopp, jetzt: this.jetzt });
    if (!this.#daten.ereignisse.has(ereignisId)) throw new FachFehler('Unbekanntes Ereignis.');
    this.tagesSicherstellen();
    const schrittPosition = nachtragungsSchritt(this.#daten, tag, ereignisId, this.heute);
    return this.#aendern((d) => mitMessung(laufFest(d, tag), {
      id: this.#neueId(d.messungen.keys()), ereignisId, start, stopp, tag,
      ketteName: d.tageslaeufe.get(tag)?.ketteName ?? tageskette(d, tag).kette?.name ?? null, schrittPosition,
    }));
  }
  messungBearbeiten({ id, ereignisId, start, stopp }) {
    const m = this.#daten.messungen.get(id);
    if (!m) throw new FachFehler('Unbekannte Messung.');
    if (m.stopp === null) throw new FachFehler('Die laufende Messung wird unter „Heute“ korrigiert.');
    if (!this.#daten.ereignisse.has(ereignisId)) throw new FachFehler('Unbekanntes Ereignis.');
    pruefeMessung(this.#daten, { start, stopp, jetzt: this.jetzt, ignorieren: id });
    if (ereignisId === m.ereignisId) return this.#aendern((d) => mitMessung(d, { ...m, start, stopp }));
    // Neues Ereignis: Der alte Schritt wird frei, der neue folgt der Nachtragungs-Regel.
    this.tagesSicherstellen();
    const schrittPosition = nachtragungsSchritt(this.#daten, m.tag, ereignisId, this.heute, id);
    return this.#aendern((d) => mitMessung(d, { ...m, ereignisId, start, stopp, schrittPosition }));
  }
  messungLoeschen(id) {
    if (!this.#daten.messungen.has(id)) throw new FachFehler('Unbekannte Messung.');
    return this.#aendern((d) => ({ ...d, messungen: ohne(d.messungen, id) }));
  }

  // ---------------------------------------------------------------- Ereignisse

  #mitEreignis(d, roh) {
    const name = nameNormal(roh);
    namePruefen(name, d.ereignisse.values(), 'Ein Ereignis');
    const id = this.#neueId(d.ereignisse.keys(), [...d.messungen.values()].map((m) => m.ereignisId), [...d.tageslaeufe.values()].flatMap((l) => l.schritte));
    return [{ ...d, ereignisse: mit(d.ereignisse, id, { id, name, archiviert: false }) }, id];
  }
  /** Legt ein Ereignis an und führt damit `f` aus, als eine einzige Änderung. Scheitert `f`, gibt es auch das Ereignis nicht. */
  mitNeuemEreignis(name, f) {
    this.tagesSicherstellen();
    const vorher = this.#daten;
    const [, id] = this.ereignisAnlegen(name);
    try {
      const a = f(id);
      this.#vorher = vorher;
      return a;
    } catch (e) {
      this.#rueckgaengigVergessen();
      this.#setzen(vorher, false);
      throw e;
    }
  }
  ereignisAnlegen(name) {
    let id;
    const a = this.#aendern((d) => { const [neu, i] = this.#mitEreignis(d, name); id = i; return neu; });
    return [a, id];
  }
  #ereignis(id) {
    const e = this.#daten.ereignisse.get(id);
    if (!e) throw new FachFehler('Unbekanntes Ereignis.');
    return e;
  }
  ereignisUmbenennen(id, roh) {
    const e = this.#ereignis(id), name = nameNormal(roh);
    namePruefen(name, [...this.#daten.ereignisse.values()].filter((x) => x.id !== id), 'Ein Ereignis', e.name);
    return this.#aendern((d) => ({ ...d, ereignisse: mit(d.ereignisse, id, { ...e, name }) }));
  }
  hatMessungen(id) { return [...this.#daten.messungen.values()].some((m) => m.ereignisId === id); }
  /** Mit Messungen oder solange ein Tageslauf darauf verweist, wird ein Ereignis archiviert statt gelöscht. */
  wirdArchiviert(id) { return this.hatMessungen(id) || [...this.#daten.tageslaeufe.values()].some((l) => l.schritte.includes(id)); }
  ereignisEntfernen(id) {
    const e = this.#ereignis(id), archivieren = this.wirdArchiviert(id);
    // Sonst verwiese ein gerade erst angelegter Tageslauf auf das gelöschte Ereignis.
    return this.#aendern((d) => ({
      ...d,
      ketten: new Map([...d.ketten].map(([k, x]) => [k, x.schritte.includes(id) ? { ...x, schritte: x.schritte.filter((s) => s !== id) } : x])),
      ereignisse: archivieren ? mit(d.ereignisse, id, { ...e, archiviert: true }) : ohne(d.ereignisse, id),
    }), archivieren);
  }
  ereignisWiederherstellen(id) {
    const e = this.#ereignis(id);
    return this.#aendern((d) => ({ ...d, ereignisse: mit(d.ereignisse, id, { ...e, archiviert: false }) }));
  }

  // ---------------------------------------------------------------- Ketten

  #kette(id) {
    const k = this.#daten.ketten.get(id);
    if (!k) throw new FachFehler('Unbekannte Kette.');
    return k;
  }
  #neueKettenId() { return this.#neueId(this.#daten.ketten.keys(), [...this.#daten.tageslaeufe.values()].map((l) => l.ketteId)); }

  ketteAnlegen(roh, farbe) {
    const name = nameNormal(roh);
    namePruefen(name, this.#daten.ketten.values(), 'Eine Kette');
    const id = this.#neueKettenId();
    const sortierung = Math.max(0, ...[...this.#daten.ketten.values()].map((k) => k.sortierung)) + 1;
    return [this.#aendern((d) => ({ ...d, ketten: mit(d.ketten, id, { id, name, farbe, sortierung, schritte: [] }) })), id];
  }
  ketteBearbeiten(id, { name: roh, farbe }) {
    const k = this.#kette(id), name = nameNormal(roh);
    namePruefen(name, [...this.#daten.ketten.values()].filter((x) => x.id !== id), 'Eine Kette', k.name);
    return this.#aendern((d) => ({ ...d, ketten: mit(d.ketten, id, { ...k, name, farbe }) }));
  }
  ketteDuplizieren(id) {
    const k = this.#kette(id), namen = new Set([...this.#daten.ketten.values()].map((x) => klein(x.name)));
    let name = mitZusatz(k.name, ' (Kopie)');
    for (let i = 2; namen.has(klein(name)); i++) name = mitZusatz(k.name, ` (Kopie ${i})`);
    const neu = this.#neueKettenId();
    return [this.#aendern((d) => {
      const reihe = kettenSortiert(d).flatMap((x) => (x.id === id ? [x, { ...k, id: neu, name }] : [x]));
      return { ...d, ketten: new Map(reihe.map((x, sortierung) => [x.id, { ...x, sortierung }])) };
    }), neu];
  }
  /** Tage in Wochenregel und Tagesausnahmen bekommen `ersatz` oder keine Kette. Messungen und Tagesläufe bleiben. */
  ketteLoeschen(id, ersatz = null) {
    this.#kette(id);
    if (ersatz !== null) this.#kette(ersatz);
    if (ersatz === id) throw new FachFehler('Die Ersatzkette muss eine andere sein.');
    const neu = (k) => (k === id ? ersatz : k);
    return this.#aendern((d) => ({
      ...d,
      ketten: ohne(d.ketten, id),
      wochenregel: new Map([...d.wochenregel].map(([w, k]) => [w, neu(k)]).filter(([, k]) => k !== null)),
      tagesausnahmen: new Map([...d.tagesausnahmen].map(([t, k]) => [t, neu(k)])),
      tageslaeufe: new Map([...d.tageslaeufe].map(([t, l]) => [t, l.ketteId === id ? { ...l, ketteId: null } : l])),
    }));
  }

  /** War die Kette leer, als sie heute zugewiesen wurde, bekommt auch der Tageslauf die Schritte, solange er keinen Fortschritt hat. */
  #mitSchritten(d, k, schritte) {
    const neu = { ...d, ketten: mit(d.ketten, k.id, { ...k, schritte }) };
    const lauf = d.tageslaeufe.get(this.heute);
    if (!lauf || lauf.ketteId !== k.id || !waechstMit(lauf)) return neu;
    return mitLauf(neu, { ...lauf, ketteName: k.name, schritte, naechster: MITWACHSEND, uebersprungen: [] });
  }
  #schritteAendern(id, f) {
    const k = this.#kette(id), schritte = f([...k.schritte]);
    return this.#aendern((d) => this.#mitSchritten(d, k, schritte));
  }
  schrittHinzufuegen(ketteId, ereignisId) {
    const e = this.#daten.ereignisse.get(ereignisId);
    if (!e || e.archiviert) throw new FachFehler('Unbekanntes Ereignis.');
    return this.#schritteAendern(ketteId, (s) => [...s, ereignisId]);
  }
  schrittHinzufuegenNeu(ketteId, name) {
    const k = this.#kette(ketteId);
    return this.#aendern((d) => { const [d2, id] = this.#mitEreignis(d, name); return this.#mitSchritten(d2, k, [...k.schritte, id]); });
  }
  schrittWiederherstellenUndEinfuegen(ketteId, ereignisId) {
    const k = this.#kette(ketteId), e = this.#ereignis(ereignisId);
    return this.#aendern((d) => this.#mitSchritten(
      { ...d, ereignisse: mit(d.ereignisse, ereignisId, { ...e, archiviert: false }) }, k, [...k.schritte, ereignisId]));
  }
  schrittEntfernen(ketteId, position) {
    return this.#schritteAendern(ketteId, (s) => {
      if (!(position in s)) throw new FachFehler('Unbekannter Schritt.');
      return s.toSpliced(position, 1);
    });
  }
  /** Verschiebt den Schritt an `von` so, dass er danach an `nach` steht. */
  schrittVerschieben(ketteId, von, nach) {
    return this.#schritteAendern(ketteId, (s) => {
      if (!(von in s) || !(nach in s)) throw new FachFehler('Unbekannter Schritt.');
      const [e] = s.splice(von, 1);
      s.splice(nach, 0, e);
      return s;
    });
  }
  /** Läuft die Kette heute, { erledigt, gesamt }, sonst null. */
  laeuftHeute(ketteId) {
    const z = this.zustand;
    if (!z.lauf || z.lauf.ketteId !== ketteId || waechstMit(z.lauf)) return null;
    return { erledigt: z.erledigt, gesamt: z.schritte.length };
  }

  tageswechselSetzen(minuten) {
    if (!(minuten >= 0 && minuten <= 360 && minuten % 15 === 0)) throw new FachFehler('Der Tageswechsel muss zwischen 00:00 und 06:00 liegen.');
    return this.#aendern((d) => ({ ...d, tageswechsel: minuten }));
  }
}

function namePruefen(name, vorhandene, art, bisher = null) {
  if (name === '') throw new FachFehler('Der Name darf nicht leer sein.');
  if (name !== bisher && [...name].length > MAX_NAME) throw new FachFehler(`Der Name darf höchstens ${MAX_NAME} Zeichen haben.`);
  for (const x of vorhandene) if (klein(x.name) === klein(name)) throw new FachFehler(`${art} „${name}“ gibt es schon.`);
}

const mitMessung = (d, m) => ({ ...d, messungen: mit(d.messungen, m.id, m) });
const mitLaufWert = (d, lauf) => ({ ...d, tageslaeufe: mit(d.tageslaeufe, lauf.tag, lauf) });

function laufAus(d, tag) {
  const k = tageskette(d, tag).kette;
  return k && {
    tag, ketteId: k.id, ketteName: k.name, schritte: k.schritte, naechster: k.schritte.length ? null : MITWACHSEND, uebersprungen: [],
  };
}
/** Setzt den Lauf und ordnet an diesem Tag schon Gemessenes nach dem Ereignis seinen Schritten zu. */
function mitLauf(d, lauf) {
  const frei = new Set(lauf.schritte.keys()), messungen = new Map(d.messungen);
  for (const m of messungenAm(d, lauf.tag)) {
    const p = [...frei].find((i) => lauf.schritte[i] === m.ereignisId) ?? null;
    frei.delete(p);
    if (p !== m.schrittPosition) messungen.set(m.id, { ...m, schrittPosition: p });
  }
  return { ...mitLaufWert(d, lauf), messungen };
}
/** Legt den Lauf neu an, wenn sich die Tageskette geändert hat. */
function laufErneuern(d, tag) {
  const alt = d.tageslaeufe.get(tag), k = tageskette(d, tag).kette;
  if ((alt && k && alt.ketteId === k.id) || (!alt && !k)) return d;
  const neu = laufAus(d, tag);
  return neu ? mitLauf(d, neu) : { ...d, tageslaeufe: ohne(d.tageslaeufe, tag) };
}
/** Mit der ersten Messung steht der Tageslauf fest. */
function laufFest(d, tag) {
  const lauf = d.tageslaeufe.get(tag);
  return !lauf || !waechstMit(lauf) || !lauf.schritte.length ? d : mitLaufWert(d, { ...lauf, naechster: null });
}
/** Liegt der neue Start jenseits des Tageswechsels, zählt die Messung zum anderen Tag und misst dort dessen offenen Schritt. */
function begonnenAm(d, m, start) {
  const tag = tagFuer(start, d.tageswechsel);
  if (tag === tagFuer(m.start, d.tageswechsel) || tag === m.tag) return { ...m, start };
  const lauf = d.tageslaeufe.get(tag);
  const schritt = lauf && m.schrittPosition !== null
    ? schrittStatus(lauf, messungenAm(d, tag)).find((s) => waehlbar(s) && s.ereignisId === m.ereignisId) : null;
  return { ...m, start, tag, ketteName: lauf?.ketteName ?? tageskette(d, tag).kette?.name ?? null, schrittPosition: schritt?.position ?? null };
}
