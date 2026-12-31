// Was die Oberfläche gemeinsam braucht: der Dienst, der Abgleich und welche Seite offen ist.
import { alleSchliessen, zeichne } from './dom.js';
import { zeitraum } from './auswertung.js';

const merken = {
  lesen(k) { try { return localStorage.getItem(`stoppapp.${k}`); } catch { return null; } },
  schreiben(k, v) { try { localStorage.setItem(`stoppapp.${k}`, v); } catch { /* privates Fenster */ } },
};

export const app = {
  dienst: null,
  /** null in der Fassung ohne Server. */
  abgleich: null,
  netz: null,
  hinweise: [],
  ansicht: merken.lesen('ansicht') === 'zeitleiste' ? 'zeitleiste' : 'fokus',
  kalender: { monat: null, tag: null, modus: 'tag', mehrere: new Set(), start: null },
  statistik: { art: 'woche', filter: null, meinTag: false },
  ereignisse: false,
  /** Beim ersten Öffnen kommen die Daten erst vom Server. */
  wirdGeholt() { const z = this.abgleich?.zustand; return !!z && z.zuletzt === null && z.problem === null && this.dienst.daten.abgleich.nummer === 0; },
};

export function ansichtSetzen(a) { app.ansicht = a; merken.schreiben('ansicht', a); zeichne(); }

/** Setzt die Auswahl auf heute oder nimmt sie beim Tageswechsel mit. */
export function tagGewechselt(alt, neu) {
  const k = app.kalender, s = app.statistik;
  if (k.tag === alt) { if (k.monat === alt?.slice(0, 7) || !alt) k.monat = neu.slice(0, 7); k.tag = neu; }
  if (!alt) { const [von, bis] = zeitraum('woche', neu); s.filter = { von, bis, kette: null, wochentage: new Set() }; }
  else if (s.art !== 'frei' && s.filter.von === zeitraum(s.art, alt)[0]) { const [von, bis] = zeitraum(s.art, neu); s.filter = { ...s.filter, von, bis }; }
}

// ---------------------------------------------------------------- Seiten

export const BEREICHE = [['heute', 'Heute'], ['kalender', 'Kalender'], ['statistik', 'Statistik'], ['ketten', 'Ketten']];
/** Die offene Seite: [Bereich] oder [Bereich, id], dazu „einstellungen“. */
export function seite() {
  const [a, b] = location.hash.replace(/^#\/?/, '').split('/');
  if (a === 'einstellungen') return [a];
  return BEREICHE.some(([x]) => x === a) ? (b && /^\d+$/.test(b) ? [a, Number(b)] : [a]) : ['heute'];
}
/** Bereiche ersetzen einander, Unterseiten legen sich darüber: „Zurück“ führt von dort heraus. */
export function geheZu(ziel, { ersetzen = !ziel.includes('/') && ziel !== 'einstellungen' } = {}) {
  alleSchliessen();
  if (ersetzen) history.replaceState(history.state, '', `#/${ziel}`); else history.pushState({ innen: true }, '', `#/${ziel}`);
  zeichne();
}
export function zurueck() {
  if (history.state?.innen) history.back(); else geheZu(seite()[0] === 'einstellungen' ? 'heute' : seite()[0], { ersetzen: true });
}
