// Was sich das Gerät über den Abgleich merkt (docs/adr/0004-abgleich-cloudflare.md).
import { LEER, ausKennung, gleich, kennung, mitSaetzen, satz, satzWert, unterschiede } from './modell.js';
import { gleichstand } from './zusammenfuehren.js';

/**
 * geraet: zufällige Kennung dieser Datenablage, konto: wem die Daten gehören, epoche/nummer: bekannter Stand des Servers,
 * basis: der Datenbestand dort, fassungen: Kennung → Fassung, fehlt: Kennungen, die dem Server seit einem Zurücksetzen fehlen,
 * geloescht: Kennung → Fassung einer Löschung, die er vergessen hat, unterwegs: Sendung ohne eindeutige Antwort.
 */
export const standNeu = (geraet) => ({
  geraet, konto: null, epoche: null, nummer: 0, basis: LEER, fassungen: new Map(), fehlt: new Set(), geloescht: new Map(), unterwegs: null,
});

const wertVon = (d, k) => satzWert(d, ...ausKennung(k));

/** Was der Server noch bekommen soll, um denselben Stand wie `daten` zu haben. */
export function offeneSaetze(s, daten) {
  const eigene = unterschiede(s.basis, daten), geaendert = new Set(eigene.map(kennung));
  const mitFassung = (x) => {
    const k = kennung(x), f = s.fassungen.get(k) ?? 0;
    return { ...x, fassung: Math.max(1, geaendert.has(k) ? Math.max(f, s.geloescht.get(k) ?? 0) + 1 : f) };
  };
  if (s.fehlt.size === 0) return eigene.map(mitFassung);
  // Vom Stand aus, den der Server wirklich hat: So stimmt auch die Reihenfolge.
  const fehlend = [...s.fehlt].map(ausKennung);
  const liste = unterschiede(mitSaetzen(s.basis, fehlend.filter(([art]) => art !== 'einstellung').map(([a, k]) => satz(a, k, null))), daten);
  const dabei = new Set(liste.map(kennung));
  return [...liste, ...[...s.fehlt].filter((k) => !dabei.has(k)).map((k) => satz(...ausKennung(k), wertVon(daten, k)))].map(mitFassung);
}

/** Der Server hat die Sätze von diesem Gerät angenommen. */
export function angenommen(s, saetze, nummer) {
  const fassungen = new Map(s.fassungen), fehlt = new Set(s.fehlt);
  for (const x of saetze) { fassungen.set(kennung(x), x.fassung); fehlt.delete(kennung(x)); }
  return { ...s, basis: mitSaetzen(s.basis, saetze), fassungen, fehlt, nummer, unterwegs: null };
}

/** Übernimmt Sätze vom Server. Fehlt ihm seit einem Zurücksetzen etwas, gilt je Datensatz die höhere Fassung. */
export function empfangen(s, saetze, daten) {
  if (saetze.length === 0) return s;
  const neu = [], fassungen = new Map(s.fassungen), fehlt = new Set(s.fehlt), geloescht = new Map(s.geloescht);
  for (const x of saetze) {
    const k = kennung(x), hier = fassungen.get(k) ?? 0;
    // Hier gelöscht und neu angelegt, der Server bekam nur das Alte zurück.
    if (x.fassung < hier && wertVon(s.basis, k) === null && wertVon(daten, k) !== null) fehlt.add(k);
    if (fehlt.has(k) && x.fassung <= hier) {
      if (x.fassung < hier) continue;
      // Vor und nach dem Zurücksetzen geändert: beides behalten, soweit es geht.
      const wert = gleichstand(x.art, wertVon(s.basis, k), x.wert);
      if (!gleich(wert, x.wert)) {
        neu.push(satz(x.art, x.schluessel, wert));
        fassungen.set(k, hier + 1);
        continue;
      }
    }
    neu.push(x);
    if (x.fassung < hier) geloescht.set(k, Math.max(hier, geloescht.get(k) ?? 0));
    fassungen.set(k, x.fassung);
    fehlt.delete(k);
  }
  return { ...s, basis: mitSaetzen(s.basis, neu), fassungen, fehlt, geloescht };
}

/**
 * Der Server hat plötzlich einen anderen Stand. Bis er etwas Neueres schickt, gilt alles, was dieses Gerät kannte.
 * Löschungen zählen nur, wo es inzwischen etwas Neues gibt: Um Gelöschtes zurückzuholen, stellt man ja wieder her.
 */
export function zurueckgesetzt(s, daten) {
  const alle = new Set(unterschiede(LEER, s.basis).map(kennung));
  for (const k of s.fassungen.keys()) if (wertVon(daten, k) !== null) alle.add(k);
  return { ...s, fassungen: new Map([...[...alle].map((k) => [k, 0]), ...s.fassungen]), fehlt: alle };
}
