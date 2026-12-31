// Führt die Änderungen zweier Geräte zusammen (Regeln in docs/adr/0004-abgleich-cloudflare.md).
import {
  LEER, MITWACHSEND, ausKennung, ereignisName, filtern, gleich, idsErsetzen, kennung, klein, mit, mitSaetzen, satz, satzWert, sortiert, unterschiede,
} from './modell.js';
import { tageskette } from './tageslauf.js';
import { uhrzeitText } from './zeit.js';

/**
 * Eigene Änderungen seit `basis` mit dem Stand des Servers. Ergebnis: { daten, hinweise }.
 * Nach einem Zurücksetzen ist `server` aus zwei Ständen gemischt und erfüllt die Regeln vielleicht selbst nicht.
 */
export function zusammenfuehren({ basis, eigen, server, gemischt = false }) {
  if (!gemischt && unterschiede(basis, eigen).length === 0) {
    // Schickt ein anderes Gerät viel auf einmal, kann es noch unvollständig sein.
    return bereinigen({ ...server, abgleich: eigen.abgleich }, { ersatz: [eigen], vorrang: server });
  }
  const [b, l] = gleichesVereinen(basis, eigen, server);
  const saetze = [], laeufe = [], hinweise = [];
  const kennungen = new Set([...unterschiede(b, l), ...unterschiede(b, server)].map(kennung));
  for (const kn of kennungen) {
    const [art, k] = ausKennung(kn);
    const vb = satzWert(b, art, k), vl = satzWert(l, art, k), vs = satzWert(server, art, k);
    if (art === 'tageslauf' && vl && vs && !gleich(vl, vs) && !gleich(vl, vb) && !gleich(vs, vb)) laeufe.push(k);
    if (art === 'messung' && vb && ((!vl && vs && nurAngepasst(vb, vs, server)) || (!vs && vl && nurAngepasst(vb, vl, l)))) {
      saetze.push(satz(art, k, null));
      continue;
    }
    const neu = mischen(art, vb, vl, vs);
    saetze.push(satz(art, k, neu));
    if (art === 'messung' && vb && vb.stopp === null && vl && neu) {
      if (vl.stopp !== null && neu.stopp !== null && neu.stopp < vl.stopp && !beginnt(l, vl.stopp, vl.id)) {
        hinweise.push(`„${ereignisName(l, vl.ereignisId)}“ endete auf einem anderen Gerät schon um ${uhrzeitText(neu.stopp)}. `
          + `Der Stopp um ${uhrzeitText(vl.stopp)} auf diesem Gerät gilt deshalb nicht.`);
      }
    }
  }
  let d = { ...mitSaetzen(b, saetze), abgleich: eigen.abgleich };

  // Zwei verschiedene Läufe desselben Tages: Es gilt der, dessen Kette an dem Tag jetzt gilt, sonst der vom Server.
  for (const tag of laeufe) {
    const meiner = l.tageslaeufe.get(tag), seiner = server.tageslaeufe.get(tag);
    if (gleicheKette(meiner, seiner)) continue;
    const soll = tageskette(d, tag).kette?.id ?? null;
    const gilt = soll !== null && meiner.ketteId === soll && seiner.ketteId !== soll ? meiner : seiner;
    d = { ...d, tageslaeufe: mit(d.tageslaeufe, tag, gilt) };
  }
  // Ein Lauf ohne Fortschritt entstand nur durch das Öffnen der App. Der Dienst legt ihn gleich neu an.
  const benutzt = new Set([...d.messungen.values()].map((m) => m.tag));
  const leer = new Set([...l.tageslaeufe.values()].filter((x) => !server.tageslaeufe.has(x.tag) && !b.tageslaeufe.has(x.tag)
    && x.uebersprungen.length === 0 && (x.naechster === null || x.naechster === MITWACHSEND) && !benutzt.has(x.tag)).map((x) => x.tag));
  if (leer.size) d = { ...d, tageslaeufe: filtern(d.tageslaeufe, (_, t) => !leer.has(t)) };

  // Tage mit Messungen, die unter einem anderen Lauf entstanden sind.
  const neuZuordnen = new Set();
  for (const quelle of [l, server]) {
    for (const m of quelle.messungen.values()) {
      const lauf = d.tageslaeufe.get(m.tag), alter = quelle.tageslaeufe.get(m.tag);
      if (lauf && alter && !gleich(alter.schritte, lauf.schritte)) neuZuordnen.add(m.tag);
    }
  }
  const e = bereinigen(d, { ersatz: [l, server, b], vorrang: server, neuZuordnen });
  return { daten: e.daten, hinweise: [...hinweise, ...e.hinweise] };
}

const beginnt = (d, zeit, id) => [...d.messungen.values()].some((m) => m.id !== id && m.start === zeit);

/**
 * Hat nur die App selbst die Messung angepasst (Schritt neu zugeordnet, Ende auf den Beginn einer anderen gesetzt)?
 * Das hebt eine absichtliche Löschung auf der anderen Seite nicht auf.
 */
function nurAngepasst(alt, neu, d) {
  if (neu.ereignisId !== alt.ereignisId || neu.start !== alt.start || neu.tag !== alt.tag) return false;
  if (neu.stopp === alt.stopp) return true;
  return neu.stopp !== null && (alt.stopp === null || neu.stopp < alt.stopp) && beginnt(d, neu.stopp, neu.id);
}

const gleicheKette = (a, b) =>
  gleich(a.schritte, b.schritte) && (a.ketteId === b.ketteId || a.ketteId === null || b.ketteId === null);

/** Was auf beiden Seiten unabhängig entstand und dasselbe meint, bekommt die ID des Servers. */
export function gleichesVereinen(b, l, s) {
  const zuordnen = (lokal, fern, schluessel, passt = () => true) => {
    const jeSchluessel = new Map([...fern.values()].filter((x) => !lokal.has(x.id)).map((x) => [schluessel(x), x]));
    const z = new Map();
    for (const x of lokal.values()) {
      const y = fern.has(x.id) ? undefined : jeSchluessel.get(schluessel(x));
      if (y && passt(x, y)) z.set(x.id, y.id);
    }
    return z;
  };
  const ereignisse = zuordnen(l.ereignisse, s.ereignisse, (e) => klein(e.name));
  b = idsErsetzen(b, { ereignisse });
  l = idsErsetzen(l, { ereignisse });
  const ketten = zuordnen(l.ketten, s.ketten, (k) => klein(k.name), (x, y) => gleich(x.schritte, y.schritte));
  const messungen = zuordnen(l.messungen, s.messungen, (m) => `${m.ereignisId}/${m.start}/${m.stopp}`);
  return [idsErsetzen(b, { ketten, messungen }), idsErsetzen(l, { ketten, messungen })];
}

/** Vor und nach dem Zurücksetzen des Servers gleich oft geändert: Es gilt der Server, aber kein Stopp geht verloren. */
export function gleichstand(art, hier, server) {
  if (art === 'messung' && hier && server) {
    const a = hier.stopp, b = server.stopp;
    return a === null || a <= server.start || (b !== null && a >= b) ? server : { ...server, stopp: a };
  }
  return server ?? hier;
}

const feld = (b, l, s) => (gleich(s, b) ? l : s);

/** Dreiwegevergleich. Geändertes schlägt Gelöschtes, bei Änderungen am selben Feld gilt der Server. */
function mischen(art, b, l, s) {
  if (gleich(l, s) || gleich(l, b)) return s;
  if (gleich(s, b)) return l;
  if (l === null) return s;
  if (s === null) return l;
  switch (art) {
    case 'ereignis': return {
      id: s.id, name: feld(b?.name, l.name, s.name),
      // Unabhängig angelegt: Braucht es eine Seite noch, bleibt es in Gebrauch.
      archiviert: b ? feld(b.archiviert, l.archiviert, s.archiviert) : l.archiviert && s.archiviert,
    };
    case 'kette': return {
      id: s.id, name: feld(b?.name, l.name, s.name), farbe: feld(b?.farbe, l.farbe, s.farbe),
      sortierung: feld(b?.sortierung, l.sortierung, s.sortierung),
      schritte: b && gleich(b.schritte, s.schritte) ? l.schritte : s.schritte,
    };
    case 'messung': {
      // Ereignis, Tag, Kettenname und Schritt gehören zusammen.
      const z = (m) => [m.ereignisId, m.tag, m.ketteName, m.schrittPosition];
      const rest = b && gleich(z(b), z(s)) ? l : s;
      const m = { ...rest, id: s.id, start: feld(b?.start, l.start, s.start), stopp: stoppMischen(b, l, s) };
      // Zwei Änderungen, die einzeln stimmten, passen zusammen vielleicht nicht.
      return m.stopp === null || m.stopp > m.start ? m : s;
    }
    case 'tageslauf': {
      if (!gleicheKette(l, s)) return s;
      const v = b && gleicheKette(b, s) ? b : null;
      const alle = sortiert([...l.uebersprungen, ...s.uebersprungen]);
      return {
        ...s, ketteId: b ? feld(b.ketteId, l.ketteId, s.ketteId) : s.ketteId ?? l.ketteId,
        naechster: v ? feld(v.naechster, l.naechster, s.naechster) : s.naechster,
        uebersprungen: alle.filter((p) => l.uebersprungen.includes(p) === s.uebersprungen.includes(p) || !v?.uebersprungen.includes(p)),
      };
    }
    default: return s; // Tageswechsel, Wochenregel, Tagesausnahme
  }
}

/** Ein Stopp geht nie verloren. Endete die Messung auf beiden Seiten, gilt das frühere Ende. */
function stoppMischen(b, l, s) {
  if (!b) return s.stopp ?? l.stopp;
  if (b.stopp === null && l.stopp !== null && s.stopp !== null) return Math.min(l.stopp, s.stopp);
  return feld(b.stopp, l.stopp, s.stopp);
}

/**
 * Stellt alle Regeln der Fachlogik her. Ein Stand, der sie schon erfüllt, kommt unverändert zurück. Fehlende
 * Ereignisse kommen aus `ersatz`, bei gleichem Namen oder Schritt behält ihn, was in `vorrang` steht.
 */
export function bereinigen(d, { ersatz = [], vorrang = LEER, neuZuordnen = new Set() } = {}) {
  const hinweise = [];
  d = verweise(d, ersatz);
  d = namen(d, vorrang);
  d = schritte(d, vorrang, neuZuordnen);
  d = zeiten(d, hinweise);
  return { daten: d, hinweise };
}

function verweise(d, ersatz) {
  const ereignisse = new Map(d.ereignisse);
  let neu = false;
  const brauchen = (id, aktiv) => {
    const da = ereignisse.get(id);
    if (da && !(aktiv && da.archiviert)) return;
    const e = da ?? ersatz.map((x) => x.ereignisse.get(id)).find(Boolean) ?? { id, name: 'Unbekannt' };
    ereignisse.set(id, { ...e, archiviert: !aktiv });
    neu = true;
  };
  // Zuerst die Ketten: Was dort steht, muss messbar sein.
  for (const k of d.ketten.values()) for (const e of k.schritte) brauchen(e, true);
  for (const m of d.messungen.values()) brauchen(m.ereignisId, false);
  for (const l of d.tageslaeufe.values()) for (const e of l.schritte) brauchen(e, false);
  const fehlt = (id) => id !== null && !d.ketten.has(id);
  const ohneFehlende = (karte) => ([...karte.values()].some(fehlt) ? filtern(karte, (k) => !fehlt(k)) : karte);
  return {
    ...d,
    ereignisse: neu ? ereignisse : d.ereignisse,
    wochenregel: ohneFehlende(d.wochenregel),
    tagesausnahmen: ohneFehlende(d.tagesausnahmen),
    tageslaeufe: [...d.tageslaeufe.values()].some((l) => fehlt(l.ketteId))
      ? new Map([...d.tageslaeufe].map(([t, l]) => [t, fehlt(l.ketteId) ? { ...l, ketteId: null } : l])) : d.tageslaeufe,
  };
}

/** Kürzt einen Namen, damit er samt Zusatz höchstens 100 Zeichen hat. */
export const mitZusatz = (name, zusatz) => [...name].slice(0, 100 - zusatz.length).join('').trimEnd() + zusatz;

function namen(d, vorrang) {
  const eindeutig = (karte, server) => {
    const rang = (x) => (server.get(x.id)?.name === x.name ? 0 : 1);
    const vergeben = new Set(), doppelt = [];
    for (const x of [...karte.values()].sort((a, b) => rang(a) - rang(b) || a.id - b.id)) {
      if (vergeben.has(klein(x.name))) doppelt.push(x); else vergeben.add(klein(x.name));
    }
    if (!doppelt.length) return karte;
    const neu = new Map(karte);
    for (const x of doppelt) {
      let name, i = 2;
      do name = mitZusatz(x.name, ` (${i++})`); while (vergeben.has(klein(name)));
      vergeben.add(klein(name));
      neu.set(x.id, { ...x, name });
    }
    return neu;
  };
  return { ...d, ereignisse: eindeutig(d.ereignisse, vorrang.ereignisse), ketten: eindeutig(d.ketten, vorrang.ketten) };
}

/** Jeder Schritt ist höchstens von einer Messung erledigt, und die misst sein Ereignis. */
function schritte(d, vorrang, neuZuordnen) {
  const laeufe = new Map(), messungen = new Map(), jeTag = new Map();
  for (const l of d.tageslaeufe.values()) {
    const n = l.schritte.length, gueltig = l.uebersprungen.filter((p) => p < n), zuWeit = l.naechster !== null && l.naechster >= n;
    if (zuWeit || gueltig.length !== l.uebersprungen.length) {
      laeufe.set(l.tag, { ...l, naechster: zuWeit ? null : l.naechster, uebersprungen: gueltig });
    }
  }
  for (const m of d.messungen.values()) {
    if (!d.tageslaeufe.has(m.tag)) continue;
    if (!jeTag.has(m.tag)) jeTag.set(m.tag, []);
    jeTag.get(m.tag).push(m);
  }
  for (const [tag, liste] of jeTag) {
    const soll = d.tageslaeufe.get(tag).schritte;
    const rang = (m) => ((vorrang.messungen.get(m.id)?.schrittPosition ?? null) === m.schrittPosition ? 0 : 1);
    liste.sort((a, b) => rang(a) - rang(b) || a.start - b.start || a.id - b.id);
    const belegt = new Set(), offen = [];
    for (const m of liste) {
      const p = m.schrittPosition;
      if (p !== null && soll[p] === m.ereignisId && !belegt.has(p)) { belegt.add(p); continue; }
      if (p !== null || neuZuordnen.has(tag)) offen.push(m);
    }
    for (const m of offen.sort((a, b) => a.start - b.start)) {
      const i = soll.findIndex((e, p) => e === m.ereignisId && !belegt.has(p));
      const frei = i < 0 ? null : i;
      if (frei !== null) belegt.add(frei);
      if (frei !== m.schrittPosition) messungen.set(m.id, { ...m, schrittPosition: frei });
    }
  }
  return {
    ...d,
    tageslaeufe: laeufe.size ? new Map([...d.tageslaeufe, ...laeufe]) : d.tageslaeufe,
    messungen: messungen.size ? new Map([...d.messungen, ...messungen]) : d.messungen,
  };
}

/** „Beginnt eine Messung, endet die vorige“: höchstens eine läuft, keine überschneiden sich. */
function zeiten(d, hinweise) {
  const neu = new Map();
  const name = (m) => `„${ereignisName(d, m.ereignisId)}“`;
  const ordnung = (a, b) => {
    if (a.start !== b.start) return a.start - b.start;
    if ((a.stopp === null) !== (b.stopp === null)) return a.stopp === null ? 1 : -1;
    return (a.stopp ?? 0) - (b.stopp ?? 0) || a.id - b.id;
  };
  const alle = [...d.messungen.values()];

  // 1. Von mehreren laufenden läuft nur die zuletzt begonnene weiter.
  const laufend = alle.filter((m) => m.stopp === null).sort(ordnung);
  const letzte = laufend.at(-1);
  for (const m of laufend.slice(0, -1)) {
    let ende = letzte.start;
    for (const a of alle) if (a.start > m.start && a.start < ende) ende = a.start;
    // Im selben Moment begonnen: eine Sekunde, damit sie nicht verschwindet.
    if (ende <= m.start) ende = m.start + 1000;
    neu.set(m.id, { ...m, stopp: ende });
    hinweise.push(`${name(m)} wurde um ${uhrzeitText(ende)} gestoppt, weil auf einem anderen Gerät ${name(letzte)} begann.`);
  }

  // 2. Fertige der Reihe nach. Jede Kürzung kann die Reihenfolge ändern.
  const reihe = alle.map((m) => neu.get(m.id) ?? m).filter((m) => m.stopp !== null).sort(ordnung);
  const einsortieren = (ab) => {
    for (let j = ab; j + 1 < reihe.length && ordnung(reihe[j], reihe[j + 1]) > 0; j++) [reihe[j], reihe[j + 1]] = [reihe[j + 1], reihe[j]];
  };
  const kuerzen = (alt, teil, andere) => {
    const kurz = { ...alt, ...teil };
    neu.set(kurz.id, kurz);
    hinweise.push(`${name(alt)} überschnitt sich mit ${name(andere)} und dauert jetzt von ${uhrzeitText(kurz.start)} bis ${uhrzeitText(kurz.stopp)}.`);
    return kurz;
  };
  for (let i = 0; i + 1 < reihe.length;) {
    const a = reihe[i], b = reihe[i + 1];
    if (a.stopp <= b.start) i++;
    else if (a.start < b.start) { reihe[i] = kuerzen(a, { stopp: b.start }, b); i++; }
    else if (b.stopp > a.stopp) { reihe[i + 1] = kuerzen(b, { start: a.stopp }, a); einsortieren(i + 1); }
    else {
      // Gleicher Start, gleicher Stopp, verschiedene Ereignisse: je zur Hälfte.
      const ms = a.stopp - a.start;
      if (ms < 2) reihe[i + 1] = kuerzen(b, { start: a.stopp, stopp: a.stopp + 1 }, a);
      else {
        const mitte = a.start + Math.floor(ms / 2);
        reihe[i] = kuerzen(a, { stopp: mitte }, b);
        reihe[i + 1] = kuerzen(b, { start: mitte }, a);
      }
      einsortieren(i + 1);
    }
  }

  // 3. Die laufende gegen die fertigen. Eine fertige nach ihrem Start bleibt: Beim Stoppen endet sie dort.
  if (letzte) {
    let m = letzte;
    for (const f of reihe) {
      if (f.start < m.start && f.stopp > m.start) kuerzen(f, { stopp: m.start }, m);
      else if (f.start === m.start) {
        m = { ...m, start: f.stopp };
        neu.set(m.id, m);
        hinweise.push(`${name(m)} überschnitt sich mit ${name(f)} und läuft jetzt seit ${uhrzeitText(m.start)}.`);
      }
    }
  }
  return neu.size ? { ...d, messungen: new Map([...d.messungen, ...neu]) } : d;
}
