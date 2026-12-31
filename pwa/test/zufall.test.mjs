import assert from 'node:assert/strict';
import test from 'node:test';
import { Abgleicher } from '../web/js/abgleich.js';
import { Dienst } from '../web/js/dienst.js';
import { FachFehler, LEER } from '../web/js/modell.js';
import { plusTage } from '../web/js/zeit.js';
import { TestNetz, TestServer, abweichung, beispiel, fuerAbgleich, min, uhr, um, verstoesse } from './hilfen.mjs';

/** Wiederholbarer Zufall (mulberry32). */
function wuerfel(saat) {
  let a = saat;
  const f = () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  f.n = (n) => Math.floor(f() * n);
  return f;
}
const NICHTS = Symbol('nichts zum Auswählen');

function bedienen(g, z) {
  const d = g.dienst;
  const eine = (k) => { if (!k.size) throw NICHTS; return [...k.keys()][z.n(k.size)]; };
  const name = ['Lesen', 'Yoga', 'lesen', 'Kaffee', 'Post', 'Üben', 'üben'][z.n(7)];
  const { ereignisse, ketten, messungen, wochenregel } = d.daten;
  const vor = (n) => d.jetzt - min(n);
  const aktionen = [
    () => d.ueberspringen(), () => d.einschieben(eine(ereignisse)), () => d.einschiebenNeu(name), () => d.naechstesWaehlen(z.n(3)),
    () => d.gestopptVor(min(2)), () => d.begonnenVor(min(2 + z.n(20))), () => d.verwerfen(),
    () => d.ketteFuerTageSetzen([plusTage(d.heute, z.n(3) - 1)], z.n(2) ? eine(ketten) : null),
    () => d.wochenregelSetzen(Object.fromEntries([1, 2, 3, 4, 5, 6, 7].map((w) => [w, z.n(3) ? wochenregel.get(w) : eine(ketten)]))),
    () => d.messungNachtragen({ tag: d.heute, ereignisId: eine(ereignisse), start: vor(40 + z.n(60)), stopp: vor(5 + z.n(30)) }),
    () => d.messungLoeschen(eine(messungen)), () => d.ereignisUmbenennen(eine(ereignisse), name),
    () => d.ereignisEntfernen(eine(ereignisse)), () => d.ketteAnlegen(name, z.n(6))[0], () => d.ketteLoeschen(eine(ketten)),
    () => d.schrittHinzufuegen(eine(ketten), eine(ereignisse)), () => d.schrittEntfernen(eine(ketten), 0),
    () => d.schrittVerschieben(eine(ketten), 0, 1), () => d.ketteDuplizieren(eine(ketten))[0], () => d.wochenregelVerwenden([d.heute]),
  ];
  try { g.letzte = (aktionen[z.n(aktionen.length + 8)] ?? (() => d.knopfDruecken()))(); } catch (e) {
    if (e !== NICHTS && !(e instanceof FachFehler)) throw e;
  }
}

async function lauf(saat) {
  const z = wuerfel(saat), server = new TestServer(), falsch = z.n(3) === 0;
  const geraete = Array.from({ length: 2 + z.n(2) }, (_, i) => {
    const u = uhr(um(7, 0) + (falsch ? min(z.n(400) - 200) : 0));
    const dienst = new Dienst({ daten: fuerAbgleich(z.n(2) ? beispiel() : LEER), uhr: u });
    dienst.tagesSicherstellen();
    const netz = new TestNetz(server, z, 0.25);
    const abgleicher = new Abgleicher({ dienst, netz, saetzeJeSendung: 5 });
    return { name: `G${i}`, u, dienst, netz, letzte: null, abgleichen: () => abgleicher.abgleichen().then(() => true, (e) => { if (!e.problem) throw e; return false; }) };
  });
  const mitReset = saat % 3 === 0;
  let reset = () => server.leeren();
  const gesehen = new Set(), geloescht = new Set();
  const ids = (g) => new Set(g.dienst.daten.messungen.keys());
  const merken = (vorher, g) => {
    const nachher = ids(g);
    for (const x of nachher) gesehen.add(x);
    for (const x of vorher) if (!nachher.has(x)) geloescht.add(x);
  };
  for (let i = 0; i < 60; i++) {
    const g = geraete[z.n(geraete.length)], ms = 1000 * (1 + z.n(1500)) + z.n(1000);
    for (const x of geraete) x.u.vor(ms);
    if (mitReset && z.n(12) === 0) reset = server.sichern();
    if (mitReset && z.n(25) === 0) reset();
    if (z.n(10) === 0) g.netz.offline = !g.netz.offline;
    const v = ids(g);
    if (z.n(8) === 0 && g.letzte !== null) g.dienst.rueckgaengig(g.letzte); else bedienen(g, z);
    merken(v, g);
    if (z.n(3) === 0) {
      const f = g.abgleichen(); // Bedienung mitten im Abgleich
      if (z.n(2)) await null;
      const w = ids(g);
      bedienen(g, z);
      merken(w, g);
      await f;
      assert.deepEqual(verstoesse(g.dienst.daten), [], `Saat ${saat}, Schritt ${i}, ${g.name}`);
    }
    if (g.netz.verspaetet.length && z.n(3) === 0) g.netz.verspaetet.pop()();
  }
  for (const g of geraete) Object.assign(g.netz, { offline: false, verlust: 0 });
  // Der Tageswechsel zwischen den Uhren kann noch einen Tageslauf anlegen, deshalb mehrere Runden.
  for (let r = 0; r < 4; r++) for (const g of geraete) assert.equal(await g.abgleichen(), true, `Saat ${saat}`);
  const erster = geraete[0].dienst.daten;
  assert.deepEqual(verstoesse(erster), [], `Saat ${saat}`);
  for (const g of geraete.slice(1)) assert.deepEqual(abweichung(erster, g.dienst.daten), [], `Saat ${saat}`);
  assert.deepEqual([...gesehen].filter((x) => !erster.messungen.has(x) && !geloescht.has(x)), [], `Saat ${saat}: Messung fehlt`);
  return erster.messungen.size;
}

test('zwei und drei Geräte, unzuverlässiges Netz: am Ende alle gleich, keine Messung fehlt', async () => {
  const n = Number(process.env.LAEUFE ?? 400), ab = Number(process.env.AB ?? 0);
  let messungen = 0;
  for (let saat = ab; saat < ab + n; saat++) messungen += await lauf(saat);
  assert.ok(messungen > n * 3, `Der Test bedient zu wenig: ${messungen} Messungen`);
});
