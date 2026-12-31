// Speichert den Datenbestand in IndexedDB. Geschrieben wird nur, was sich geändert hat, und immer ganz oder gar nicht.
import { LEER, kennung, ausKennung, mitSaetzen, satz, unterschiede } from './modell.js';

const NAME = 'stoppapp-pwa';
const LAGER = ['daten', 'basis', 'fassungen', 'stand'];
const versprechen = (r) => new Promise((ja, nein) => { r.onsuccess = () => ja(r.result); r.onerror = () => nein(r.error); });

export async function oeffnen() {
  const r = indexedDB.open(NAME, 1);
  r.onupgradeneeded = () => { for (const l of LAGER) r.result.createObjectStore(l); };
  const db = await Promise.race([versprechen(r), new Promise((_, nein) => { setTimeout(() => nein(new Error('Datenbank antwortet nicht')), 15000); })]);
  db.onversionchange = () => db.close();
  return new Speicher(db);
}

class Speicher {
  constructor(db) { this.db = db; }

  async laden() {
    const t = this.db.transaction(LAGER);
    const alles = async (l) => {
      const s = t.objectStore(l), [k, w] = await Promise.all([versprechen(s.getAllKeys()), versprechen(s.getAll())]);
      return k.map((x, i) => [x, w[i]]);
    };
    const [daten, basis, fassungen, stand] = await Promise.all(LAGER.map(alles));
    const bestand = (l) => mitSaetzen(LEER, l.map(([k, w]) => satz(...ausKennung(k), w)));
    const s = stand[0]?.[1];
    return { ...bestand(daten), abgleich: s ? { ...s, basis: bestand(basis), fassungen: new Map(fassungen) } : null };
  }

  speichern(alt, neu) {
    return new Promise((ja, nein) => {
      const t = this.db.transaction(LAGER, 'readwrite');
      t.oncomplete = () => ja();
      t.onabort = () => nein(t.error ?? new Error('Speichern abgebrochen'));
      const schreiben = (lager, a, n) => {
        const l = t.objectStore(lager);
        for (const s of unterschiede(a, n)) if (s.wert === null) l.delete(kennung(s)); else l.put(s.wert, kennung(s));
      };
      schreiben('daten', alt, neu);
      const a = alt.abgleich, n = neu.abgleich;
      if (a === n) return;
      schreiben('basis', a?.basis ?? LEER, n?.basis ?? LEER);
      const l = t.objectStore('fassungen'), af = a?.fassungen ?? new Map(), nf = n?.fassungen ?? new Map();
      if (af !== nf) {
        for (const [k, f] of nf) if (af.get(k) !== f) l.put(f, k);
        for (const k of af.keys()) if (!nf.has(k)) l.delete(k);
      }
      if (!n) { t.objectStore('stand').delete('stand'); return; }
      const { basis, fassungen, ...rest } = n;
      t.objectStore('stand').put(rest, 'stand');
    });
  }
}

