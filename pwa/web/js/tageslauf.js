// Tageskette, Schrittstatus und der Zustand von „Heute“.
import { FachFehler, laufende, messungenAm } from './modell.js';
import { tagFuer, wochentag } from './zeit.js';

/** Tagesausnahme, sonst Wochenregel, sonst keine: { kette, quelle }. */
export function tageskette(d, tag) {
  if (d.tagesausnahmen.has(tag)) return { kette: d.ketten.get(d.tagesausnahmen.get(tag)) ?? null, quelle: 'ausnahme' };
  const kette = d.ketten.get(d.wochenregel.get(wochentag(tag))) ?? null;
  return { kette, quelle: kette ? 'wochenregel' : 'keine' };
}

/** Die Kette im Kalender. Vergangene Tage zeigen, was wirklich gelaufen ist, nicht die heutige Wochenregel. */
export function kalenderKette(d, tag, heute) {
  if (tag >= heute || d.tagesausnahmen.has(tag)) return tageskette(d, tag);
  const kette = d.ketten.get(d.tageslaeufe.get(tag)?.ketteId) ?? null;
  return { kette, quelle: kette ? 'tageslauf' : 'keine' };
}

/** Je Schritt { position, ereignisId, status, messung }, Status: offen, erledigt, laeuft, uebersprungen. */
export function schrittStatus(lauf, messungen) {
  return lauf.schritte.map((ereignisId, position) => {
    const meine = messungen.filter((m) => m.schrittPosition === position && m.ereignisId === ereignisId);
    const laeuft = meine.find((m) => m.stopp === null), fertig = meine.find((m) => m.stopp !== null);
    const status = laeuft ? 'laeuft' : fertig ? 'erledigt' : lauf.uebersprungen.includes(position) ? 'uebersprungen' : 'offen';
    return { position, ereignisId, status, messung: laeuft ?? fertig ?? null };
  });
}
export const waehlbar = (s) => s.status === 'offen' || s.status === 'uebersprungen';

function naechsterSchritt(lauf, schritte) {
  const n = lauf.naechster;
  if (n !== null && schritte[n] && waehlbar(schritte[n])) return n;
  return schritte.find((s) => s.status === 'offen')?.position ?? null;
}

/** Modus: keineKette, bereit, laeuft, erledigt. */
export function heuteZustand(d, jetzt) {
  const tag = tagFuer(jetzt, d.tageswechsel);
  const lauf = d.tageslaeufe.get(tag) ?? null;
  const messungen = messungenAm(d, tag);
  const schritte = lauf ? schrittStatus(lauf, messungen) : [];
  const naechster = lauf ? naechsterSchritt(lauf, schritte) : null;
  const laufend = laufende(d);
  const modus = laufend ? 'laeuft' : !lauf || lauf.schritte.length === 0 ? 'keineKette' : naechster !== null ? 'bereit' : 'erledigt';
  const naechstesId = naechster === null ? null : schritte[naechster].ereignisId;
  // Eine Wahl gilt nur für einen Start, danach kommt der erste offene Schritt.
  const danachId = laufend || naechster === null ? naechstesId
    : schritte.find((s) => s.status === 'offen' && s.position !== naechster)?.ereignisId ?? null;
  return {
    tag, modus, lauf, schritte, naechster, laufend, messungen, naechstesId, danachId,
    erledigt: schritte.filter((s) => s.status === 'erledigt').length,
  };
}

/**
 * Der Schritt, den eine Nachtragung erledigt: der erste übersprungene, an vergangenen Tagen auch ein offener.
 * Wartet heute nur ein offener, ist Nachtragen gesperrt. Sonst null: zählt wie eingeschoben.
 */
export function nachtragungsSchritt(d, tag, ereignisId, heute, ignorieren = null) {
  const lauf = d.tageslaeufe.get(tag);
  if (!lauf) return null;
  const schritte = schrittStatus(lauf, messungenAm(d, tag).filter((m) => m.id !== ignorieren)).filter((s) => s.ereignisId === ereignisId);
  const vergangen = tag < heute;
  const s = schritte.find((x) => x.status === 'uebersprungen' || (vergangen && x.status === 'offen'));
  if (s) return s.position;
  if (!vergangen && schritte.some((x) => x.status === 'offen')) {
    throw new FachFehler('Dieser Schritt ist noch offen. Erst überspringen oder normal messen.');
  }
  return null;
}
