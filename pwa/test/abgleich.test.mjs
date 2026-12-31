import assert from 'node:assert/strict';
import test, { beforeEach } from 'node:test';
import { Abgleicher, AbgleichFehler } from '../web/js/abgleich.js';
import { Dienst } from '../web/js/dienst.js';
import {
  LEER, aktive, alsJson, ausJson, ereignisName, kettenSortiert, laufende, messungenAm, mitSaetzen, satz, satzWert, unterschiede,
} from '../web/js/modell.js';
import { plusTage, uhrzeitText } from '../web/js/zeit.js';
import { FREITAG, TestNetz, TestServer, abweichung, beispiel, fuerAbgleich, min, uhr, um, verstoesse } from './hilfen.mjs';

const { equal, deepEqual, ok } = assert;
let server, u;
beforeEach(() => { server = new TestServer(); u = uhr(); });

function geraet(daten = LEER, saetzeJeSendung = 400) {
  const d = new Dienst({ daten: fuerAbgleich(daten), uhr: u }), netz = new TestNetz(server), hinweise = [];
  d.tagesSicherstellen();
  d.netz = netz;
  d.hinweise = hinweise;
  d.beiHinweis = (h) => hinweise.push(...h);
  const a = new Abgleicher({ dienst: d, netz, beiHinweis: d.beiHinweis, saetzeJeSendung });
  d.sync = () => a.abgleichen();
  return d;
}
const alle = async (...g) => { for (const x of g) await x.sync(); };
const gescheitert = (p, problem = 'offline') => assert.rejects(p, (e) => e instanceof AbgleichFehler && e.problem === problem);
const gleich = (a, b) => { deepEqual(abweichung(a.daten, b.daten), []); deepEqual(verstoesse(a.daten), []); };
const id = (d, name) => [...d.daten.ereignisse.values()].find((e) => e.name === name).id;
const namen = (d) => [...d.daten.ereignisse.values()].map((e) => e.name);
const eine = (d) => { equal(d.daten.messungen.size, 1); return [...d.daten.messungen.values()][0]; };
const zeiten = (d) => [...d.daten.messungen.values()].sort((a, b) => a.start - b.start)
  .map((m) => `${ereignisName(d.daten, m.ereignisId)} ${uhrzeitText(m.start)}–${m.stopp === null ? '' : uhrzeitText(m.stopp)}`).join(', ');
const stopp = (d, m, minute) => d.messungBearbeiten({ id: m.id, ereignisId: m.ereignisId, start: m.start, stopp: um(7, minute) });
const messen = (d, bis = um(7, 10)) => { d.starten(); u.zeit = bis; d.stoppen(); return [...d.daten.messungen.values()].at(-1); };
const montag = (d, k) => d.wochenregelSetzen({ ...Object.fromEntries(d.daten.wochenregel), 1: k });
/** Zwei Geräte mit demselben Stand. */
async function paar(je) { const a = geraet(beispiel(), je), b = geraet(LEER, je); await alle(a, b); return [a, b]; }

test('leeres Gerät holt alles', async () => {
  const [a, b] = await paar();
  gleich(a, b);
  equal(b.daten.ketten.size, 2);
});
test('zwei gefüllte Geräte: nichts doppelt, nichts verloren', async () => {
  const a = geraet(beispiel()), b = geraet(beispiel());
  messen(a, um(7, 3));
  u.zeit = um(7, 6); b.einschiebenNeu('Yoga'); u.vor(min(3)); b.stoppen();
  await alle(a, b, a);
  gleich(a, b);
  deepEqual([a.daten.ereignisse.size, a.daten.ketten.size, a.daten.messungen.size, a.zustand.erledigt], [5, 2, 2, 1]);
});
test('gleicher Kettenname, andere Schritte: beide bleiben', async () => {
  const a = geraet(beispiel()), b = geraet(beispiel());
  b.schrittEntfernen(kettenSortiert(b.daten)[0].id, 0);
  await alle(a, b, a);
  gleich(a, b);
  deepEqual(kettenSortiert(a.daten).map((k) => k.name).sort(), ['Arbeitstag', 'Arbeitstag (2)', 'Wochenende']);
});
test('auf einem Gerät starten, auf dem anderen stoppen; bei zwei Stopps gilt der frühere', async () => {
  const [a, b] = await paar();
  a.starten();
  await alle(a, b);
  u.vor(min(5)); b.stoppen(); await b.sync();
  u.vor(min(5)); a.stoppen(); await a.sync();
  gleich(a, b);
  equal(zeiten(a), 'Aufstehen 07:00–07:05');
});
test('auf beiden läuft etwas: Die ältere endet beim Start der neueren, mit Hinweis', async () => {
  const [a, b] = await paar();
  a.starten(); u.vor(min(5)); b.einschiebenNeu('Yoga');
  await alle(a, b, a);
  gleich(a, b);
  equal(zeiten(a), 'Aufstehen 07:00–07:05, Yoga 07:05–');
  equal(b.hinweise.length, 1);
  ok(b.hinweise[0].includes('„Aufstehen“ wurde um 07:05 gestoppt'));
});
test('Überschneidung: Die frühere endet, wo die spätere beginnt', async () => {
  const [a, b] = await paar();
  u.zeit = um(10, 0);
  for (const x of [a, b]) x.ueberspringen(), x.ueberspringen(), x.ueberspringen();
  const e = id(a, 'Kaffee');
  a.messungNachtragen({ tag: FREITAG, ereignisId: e, start: um(8, 0), stopp: um(8, 30) });
  b.messungNachtragen({ tag: FREITAG, ereignisId: e, start: um(8, 10), stopp: um(8, 20) });
  await alle(a, b, a);
  gleich(a, b);
  equal(zeiten(a), 'Kaffee 08:00–08:10, Kaffee 08:10–08:20');
  equal(b.hinweise.length, 1);
});
test('Löschen überträgt sich, Ändern schlägt Löschen', async () => {
  const [a, b] = await paar();
  const m1 = messen(a), m2 = messen(a, um(7, 20));
  await alle(a, b);
  a.messungLoeschen(m1.id); a.messungLoeschen(m2.id); stopp(b, m2, 19);
  await alle(a, b, a);
  gleich(a, b);
  deepEqual([...a.daten.messungen.keys()], [m2.id]);
});
test('Rückgängig nach dem Abgleich nimmt nur die eigene Änderung zurück', async () => {
  const [a, b] = await paar();
  b.ereignisAnlegen('Yoga');
  await b.sync();
  const kette = kettenSortiert(a.daten).at(-1).id, weg = a.ketteLoeschen(kette);
  await alle(a, b);
  equal(b.daten.ketten.size, 1);
  ok(a.kannRueckgaengig(weg) && a.rueckgaengig(weg));
  ok(namen(a).includes('Yoga'));
  await alle(a, b);
  gleich(a, b);
  deepEqual([b.daten.ketten.get(kette)?.name, b.daten.wochenregel.get(6)], ['Wochenende', kette]);
});
test('Rückgängig verfällt, wenn der Abgleich denselben Datensatz geändert hat', async () => {
  const [a, b] = await paar();
  a.starten();
  await alle(a, b);
  const x = a.begonnenVor(min(2));
  u.vor(min(5)); b.stoppen();
  await alle(b, a);
  equal(a.rueckgaengig(x), false);
  await b.sync();
  gleich(a, b);
  equal(zeiten(a), 'Aufstehen 06:58–07:05');
});
test('Rückgängig nach dem Abgleich sagt, wenn es kürzen musste', async () => {
  const [a, b] = await paar();
  u.zeit = um(12, 0);
  const e = id(a, 'Kaffee');
  a.messungNachtragen({ tag: FREITAG, ereignisId: e, start: um(8, 0), stopp: um(10, 0) });
  const weg = a.messungLoeschen(eine(a).id);
  await a.sync();
  b.messungNachtragen({ tag: FREITAG, ereignisId: e, start: um(8, 30), stopp: um(8, 40) });
  await alle(b, a);
  ok(a.rueckgaengig(weg));
  ok(a.hinweise[0].includes('überschnitt sich'));
});
test('gelöschtes Ereignis mit neuer Messung kommt ins Archiv zurück', async () => {
  const [a, b] = await paar(), k = id(a, 'Kaffee');
  a.ereignisEntfernen(k); b.einschieben(k);
  await alle(a, b, a);
  gleich(a, b);
  deepEqual([a.daten.ereignisse.get(k).name, laufende(a.daten).ereignisId], ['Kaffee', k]);
});
test('Tageslauf: Übersprungenes vereinigt, jeder Schritt höchstens einmal erledigt', async () => {
  const [a, b] = await paar();
  messen(a, um(7, 5)); messen(b, um(7, 10));
  a.ueberspringen(); b.naechstesWaehlen(2); b.ueberspringen();
  await alle(a, b, a);
  gleich(a, b);
  deepEqual(a.daten.tageslaeufe.get(FREITAG).uebersprungen, [1, 2]);
  deepEqual(messungenAm(a.daten, FREITAG).map((m) => m.schrittPosition), [0, null]);
});
test('veraltete Kette beim Öffnen: Es gilt die vom anderen Gerät geänderte', async () => {
  const [a, b] = await paar();
  a.schrittEntfernen(kettenSortiert(a.daten)[0].id, 0);
  await a.sync();
  u.zeit = um(7, 0, plusTage(FREITAG, 3));
  b.tagesSicherstellen(); b.ereignisAnlegen('Yoga');
  await b.sync();
  equal(b.daten.tageslaeufe.get(b.heute).schritte.length, 2);
});
test('verlorene Antwort: Wiederholung verdoppelt nichts, spätere Löschung bleibt', async () => {
  const a = geraet(beispiel());
  await a.sync();
  a.starten();
  const verliert = { holen: (n) => a.netz.holen(n), async senden(x) { await a.netz.senden(x); throw new AbgleichFehler('offline'); } };
  await gescheitert(new Abgleicher({ dienst: a, netz: verliert }).abgleichen());
  ok(a.daten.abgleich.unterwegs);
  a.verwerfen();
  const { nummer } = server;
  await a.sync();
  ok(server.nummer > nummer);
  const b = geraet();
  await b.sync();
  gleich(a, b);
  equal(b.daten.messungen.size, 0);
});
test('anderes Konto: nichts wird gemischt', async () => {
  const a = geraet(beispiel());
  await a.sync();
  const { nummer } = server;
  a.starten();
  a.netz.konto = 'bert';
  await gescheitert(a.sync(), 'anderesKonto');
  equal(server.nummer, nummer);
});
test('abgelehnte Sendung wird nicht ewig wiederholt', async () => {
  const a = geraet(beispiel()), { netz } = a, senden = netz.senden.bind(netz);
  netz.senden = async () => { throw new AbgleichFehler('abgelehnt'); };
  await gescheitert(a.sync(), 'abgelehnt');
  equal(a.daten.abgleich.unterwegs, null);
  netz.senden = senden;
  await a.sync();
  ok(server.nummer > 0);
});
test('Gerät geleert, während eine Antwort unterwegs ist: nichts kommt zurück', async () => {
  const a = geraet(beispiel());
  const f = a.sync();
  a.geraetLeeren();
  await gescheitert(f, 'fehler');
  equal(a.daten.ketten.size, 0);
  equal(server.nummer, 0);
});
test('Datensätze: Rundreise und Ablehnung ungültiger Werte', () => {
  const d = { ...fuerAbgleich(beispiel()), tageswechsel: 60, tagesausnahmen: new Map([[FREITAG, null]]) };
  const s = unterschiede(LEER, d).map((x) => ausJson(JSON.parse(JSON.stringify(alsJson({ ...x, fassung: 3 })))));
  deepEqual(unterschiede(mitSaetzen(LEER, s), d), []);
  const alt = { id: 5, ereignisId: 1, start: Date.UTC(1969, 11, 30, 8), stopp: Date.UTC(1969, 11, 30, 9), tag: '1969-12-30', ketteName: null, schrittPosition: null };
  deepEqual(ausJson(alsJson(satz('messung', 5, alt, 1))).wert, alt);
  const falsch = [
    null, { art: 'fremd', schluessel: '1', inhalt: null }, { art: '__proto__', schluessel: '1', inhalt: null }, { art: 'ereignis', schluessel: '01', inhalt: null },
    { art: 'ereignis', schluessel: '1' }, { art: 'ereignis', schluessel: '1', inhalt: { name: '', archiviert: false } },
    { art: 'tagesausnahme', schluessel: '2026-02-30', inhalt: null }, { art: 'einstellung', schluessel: 'tageswechsel', inhalt: null },
    { art: 'messung', schluessel: '1', inhalt: { ereignis: 1, start: 5, stopp: 5, tag: '2026-01-01' } },
  ];
  for (const j of falsch) assert.throws(() => ausJson(j && { ...j, fassung: 1 }), SyntaxError, JSON.stringify(j));
  for (const fassung of [null, 0, '1']) assert.throws(() => ausJson({ ...alsJson(s[0]), fassung }), SyntaxError);
});
test('Archivierung wird nach den Ketten gesendet', () => {
  const a = geraet(beispiel()), vorher = a.daten;
  a.ereignisEntfernen(kettenSortiert(a.daten)[0].schritte[0]);
  const arten = unterschiede(vorher, a.daten).map((s) => s.art);
  ok(arten.indexOf('kette') < arten.indexOf('ereignis'));
});
test('ein echter Stopp schlägt das Ende durch eine neue Messung auf dem anderen Gerät', async () => {
  const [a, b] = await paar();
  a.starten(); await a.sync();
  u.zeit = um(7, 10); a.stoppen();
  u.zeit = um(12, 0); b.einschiebenNeu('Yoga');
  await alle(b, a, b);
  gleich(a, b);
  equal(zeiten(a), 'Aufstehen 07:00–07:10, Yoga 12:00–');
});
test('Ersetzt ein früheres Ende den eigenen Stopp, sagt die App es', async () => {
  const [a, b] = await paar();
  a.starten(); await a.sync();
  u.zeit = um(7, 5); b.einschieben(id(b, 'Kaffee')); await b.sync();
  b.verwerfen(); await b.sync();
  u.zeit = um(7, 30); a.stoppen(); await a.sync();
  equal(zeiten(a), 'Aufstehen 07:00–07:05');
  deepEqual(a.hinweise, ['„Aufstehen“ endete auf einem anderen Gerät schon um 07:05. Der Stopp um 07:30 auf diesem Gerät gilt deshalb nicht.']);
});
test('neues Ereignis bleibt aktiv, wenn der Server eines mit dem Namen im Archiv hat', async () => {
  const [a, b] = await paar();
  a.einschiebenNeu('Yoga'); u.vor(min(5)); a.stoppen(); a.ereignisEntfernen(id(a, 'Yoga')); await a.sync();
  b.ereignisAnlegen('Yoga');
  await alle(b, a);
  gleich(a, b);
  equal(b.daten.ereignisse.get(id(b, 'Yoga')).archiviert, false);
});
test('automatische Kürzung oder neue Zuordnung holt Gelöschtes nicht zurück', async () => {
  const [a, b] = await paar();
  messen(a); messen(a, um(7, 20));
  await alle(a, b);
  b.ketteFuerTageSetzen([FREITAG], kettenSortiert(b.daten).at(-1).id); await b.sync();
  a.messungLoeschen(messungenAm(a.daten, FREITAG).at(-1).id);
  await alle(a, b);
  gleich(a, b);
  equal(zeiten(a), 'Aufstehen 07:00–07:10');
  a.einschieben(id(a, 'Aufstehen')); await a.sync();
  u.zeit = um(7, 40); b.einschieben(id(b, 'Kaffee')); await b.sync();
  a.verwerfen();
  await alle(a, b);
  gleich(a, b);
  equal(zeiten(a), 'Aufstehen 07:00–07:10, Kaffee 07:40–');
});
test('Rückgängig nach dem Vereinen gleicher Namen erzeugt kein „Unbekannt“', async () => {
  await geraet(beispiel()).sync();
  const b = geraet(beispiel());
  b.einschieben(id(b, 'Kaffee')); u.vor(min(5)); b.stoppen();
  const weg = b.messungLoeschen(eine(b).id);
  await b.sync();
  b.rueckgaengig(weg);
  ok(!namen(b).includes('Unbekannt'));
});

// Der Server verliert seinen Stand (Time Travel oder neue Datenbank), ein Gerät ist veraltet.
test('zurückgesetzt: Das neuere Gerät gilt, egal wer zuerst kommt', async () => {
  for (const zuerst of [0, 1]) {
    server = new TestServer(); u = uhr();
    const a = geraet(beispiel()), b = geraet();
    const m = messen(a, um(7, 30));
    await a.sync();
    const zurueck = server.sichern();
    await b.sync();
    stopp(a, m, 10); a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso'); a.schrittHinzufuegenNeu(kettenSortiert(a.daten)[0].id, 'Extra');
    await a.sync();
    const vorher = a.daten;
    zurueck();
    await alle(...(zuerst ? [a, b, a] : [b, a, b]));
    gleich(a, b);
    deepEqual(abweichung(vorher, a.daten), []);
  }
});
test('leere Datenbank: Neueres und noch nicht Gesendetes bleibt', async () => {
  const [a, b] = await paar();
  a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso'); await a.sync();
  b.einschieben(id(b, 'Kaffee'));
  server.leeren();
  await alle(a, b, a);
  gleich(a, b);
  equal(zeiten(a), 'Espresso 07:00–');
});
test('zurückgesetzt: Der echte Stopp bleibt, auch wenn das veraltete Gerät später stoppt', async () => {
  const [a, b] = await paar();
  a.starten(); await alle(a, b);
  const zurueck = server.sichern();
  u.zeit = um(7, 10); a.stoppen(); await a.sync();
  zurueck(); await a.sync();
  u.zeit = um(9, 0); b.stoppen();
  await alle(b, a);
  gleich(a, b);
  equal(zeiten(a), 'Aufstehen 07:00–07:10');
});
test('zurückgesetzt: Netz weg, bevor das neuere Gerät senden konnte', async () => {
  for (const neu of ['Espresso', 'Kaffee']) {
    server = new TestServer();
    const a = geraet(beispiel()), b = geraet();
    await a.sync();
    const zurueck = server.sichern();
    a.ereignisUmbenennen(id(a, 'Kaffee'), 'Mokka'); await alle(a, b);
    a.ereignisUmbenennen(id(a, 'Mokka'), neu); await a.sync();
    zurueck();
    a.netz.nurHolen = true;
    await gescheitert(a.sync());
    a.netz.nurHolen = false;
    await alle(b, a, b);
    gleich(a, b);
    ok(namen(a).includes(neu));
  }
});
test('leere Datenbank, in Teilen gesendet und abgebrochen: Das andere Gerät löscht nichts', async () => {
  const [a, b] = await paar(2);
  a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso'); await alle(a);
  const vorher = b.daten;
  server.leeren();
  a.netz.sendungen = 1;
  await gescheitert(a.sync());
  a.netz.sendungen = null;
  await b.sync();
  deepEqual(abweichung(vorher, b.daten).filter((s) => s.inhalt === null), []);
  await alle(a, b);
  gleich(a, b);
  ok(namen(b).includes('Espresso'));
});
test('beide übertragen gleichzeitig in Teilen', async () => {
  const [a, b] = await paar(3);
  a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso'); await a.sync();
  server.leeren();
  await Promise.allSettled([a.sync(), b.sync()]);
  await alle(a, b, a);
  gleich(a, b);
  ok(namen(b).includes('Espresso'));
});
test('zweimal zurückgesetzt', async () => {
  const [a, b] = await paar();
  a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso');
  const zurueck = server.sichern();
  await a.sync();
  b.ereignisUmbenennen(id(b, 'Aufstehen'), 'Aufwachen');
  zurueck(); await a.sync();
  server.sichern()();
  await alle(a, b, a);
  gleich(a, b);
  ok(namen(b).includes('Espresso') && namen(b).includes('Aufwachen'));
});
test('Arbeit nach dem Zurücksetzen bleibt, auch wenn danach ein Gerät mit mehr Stand kommt', async () => {
  const a = geraet(beispiel()), b = geraet();
  await a.sync();
  const zurueck = server.sichern();
  const m = messen(a);
  await alle(a, b);
  a.ereignisAnlegen('Neu'); await a.sync();
  zurueck(); await b.sync();
  u.zeit = um(8, 0);
  stopp(b, m, 5); b.ereignisUmbenennen(id(b, 'Kaffee'), 'Latte');
  await alle(b, a, b);
  ok(namen(b).includes('Latte'));
  equal(b.daten.messungen.get(m.id).stopp, um(7, 5));
});
test('zurückgesetzt: Tageswechsel, Archiv und nicht mehr Übersprungenes bleiben', async () => {
  const [a, b] = await paar(), kaffee = id(a, 'Kaffee');
  a.tageswechselSetzen(60); a.einschieben(kaffee); u.vor(min(30)); a.stoppen(); a.ueberspringen();
  await alle(a, b);
  const zurueck = server.sichern();
  a.tageswechselSetzen(240); a.ereignisEntfernen(kaffee);
  const k = a.daten.tageslaeufe.get(FREITAG).ketteId;
  a.ketteFuerTageSetzen([FREITAG], [...a.daten.ketten.keys()].find((x) => x !== k));
  a.ketteFuerTageSetzen([FREITAG], k);
  await a.sync();
  zurueck();
  await alle(b, a);
  deepEqual([a.daten.tageswechsel, a.daten.ereignisse.get(kaffee).archiviert, a.daten.tageslaeufe.get(FREITAG).uebersprungen], [240, true, []]);
});
test('gleicher Name neu angelegt, während das andere Gerät noch nicht zurück ist: ein Ereignis', async () => {
  const [a, b] = await paar(), zurueck = server.sichern();
  a.einschiebenNeu('Yoga'); u.vor(min(5)); a.stoppen(); await a.sync();
  zurueck();
  b.einschiebenNeu('Yoga');
  await alle(b, a, b);
  gleich(a, b);
  deepEqual([namen(a).filter((n) => n.startsWith('Yoga')), a.daten.messungen.size], [['Yoga'], 2]);
});
test('beide ändern gleich oft, einer löscht: Die Messung bleibt, der frühere Stopp gilt', async () => {
  const [a, b] = await paar();
  a.starten(); await alle(a, b);
  const zurueck = server.sichern();
  u.zeit = um(7, 10); a.stoppen(); await a.sync();
  zurueck(); b.verwerfen();
  await alle(b, a, b);
  gleich(a, b);
  equal(eine(a).stopp, um(7, 10));
});
test('gelöscht und neu gesetzt: Das Neue bleibt', async () => {
  const [a, b] = await paar(), [x, y] = [...a.daten.ketten.keys()];
  montag(a, x); await alle(a, b);
  const zurueck = server.sichern();
  montag(a, null); await a.sync();
  montag(a, y); zurueck(); await a.sync();
  equal(a.daten.wochenregel.get(1), y);
  montag(a, null); await a.sync();
  server.leeren(); await alle(a, b);
  montag(a, y);
  await alle(a, b, a);
  deepEqual([a.daten.wochenregel.get(1), b.daten.wochenregel.get(1)], [y, y]);
});
test('Messung gelöscht, zurückgeholt und bearbeitet: Der neue Stopp gilt', async () => {
  const a = geraet(beispiel()), m = messen(a);
  await a.sync();
  const zurueck = server.sichern(), weg = a.messungLoeschen(m.id);
  await a.sync();
  ok(a.rueckgaengig(weg));
  stopp(a, m, 5); zurueck(); await a.sync();
  equal(eine(a).stopp, um(7, 5));
});
test('Wiederherstellung zurückgenommen: Gelöschtes bleibt gelöscht', async () => {
  for (const dazwischen of [false, true]) {
    server = new TestServer(); u = uhr();
    const [a, b] = await paar(), m = messen(a), k = [...a.daten.ketten.keys()][0], morgen = plusTage(FREITAG, 3);
    a.ketteFuerTageSetzen([morgen], k);
    const [, weg] = a.ereignisAnlegen('Weg');
    await alle(a, b);
    const alt = server.sichern();
    a.messungLoeschen(m.id); a.ereignisEntfernen(weg); a.ketteLoeschen(k);
    await alle(a, b);
    const soll = a.daten, neu = server.sichern();
    alt(); await a.sync();
    if (dazwischen) await b.sync();
    equal(a.daten.messungen.size, 1);
    neu();
    await alle(a, b, a);
    gleich(a, b);
    deepEqual(abweichung(soll, a.daten), []);
  }
});
test('Gelöschtes kam zurück und wurde anderswo bearbeitet oder gestoppt: Das bleibt', async () => {
  for (const laeuft of [false, true]) {
    server = new TestServer(); u = uhr();
    const [a, b] = await paar();
    if (laeuft) a.starten(); else messen(a);
    await alle(a, b);
    const m = eine(a), alt = server.sichern();
    u.zeit = um(7, 10);
    if (laeuft) a.stoppen(); else stopp(a, m, 9);
    await a.sync();
    a.messungLoeschen(m.id); await a.sync();
    alt(); await alle(a, b);
    u.zeit = um(7, 20);
    if (laeuft) b.stoppen(); else stopp(b, m, 5);
    await b.sync();
    alt();
    await alle(a, b, a);
    if (laeuft) deepEqual([laufende(a.daten), laufende(b.daten)], [null, null]);
    else deepEqual([eine(a).stopp, eine(b).stopp], [um(7, 5), um(7, 5)]);
  }
});
test('Zufall: Der neueste Stand kommt nach dem Zurücksetzen vollständig zurück', async () => {
  let s = 7;
  const n = (k) => { s = (Math.imul(s, 1103515245) + 12345) >>> 0; return (s >>> 8) % k; };
  for (let runde = 0; runde < 300; runde++) {
    server = new TestServer(); u = uhr();
    const gs = [geraet(beispiel(), 1 + n(5)), geraet(LEER, 1 + n(5)), geraet(LEER, 1 + n(5))];
    await alle(...gs);
    const sichernBei = n(6);
    let zurueck = () => server.leeren(), soll;
    for (let i = 0; i < 10; i++) {
      if (i === sichernBei && n(2)) zurueck = server.sichern();
      const d = gs[n(3)];
      u.vor(min(1 + n(20)));
      await d.sync();
      const e = aktive(d.daten)[n(aktive(d.daten).length)].id, k = kettenSortiert(d.daten)[n(d.daten.ketten.size)].id;
      [
        () => (laufende(d.daten) ? d.stoppen() : d.einschieben(e)), () => (laufende(d.daten) ? d.stoppen() : d.einschieben(e)),
        () => d.ereignisUmbenennen(e, `Name ${runde} ${i}`), () => d.schrittHinzufuegen(k, e),
        () => d.wochenregelSetzen({ [1 + n(7)]: k }), () => d.tageswechselSetzen(60 * n(5)),
      ][n(6)]();
      await d.sync();
      soll = d.daten;
    }
    for (let mal = 0; mal < 1 + n(2); mal++) {
      zurueck();
      for (let i = 0; i < 4; i++) {
        const d = gs[n(3)];
        d.netz.sendungen = n(4);
        await d.sync().catch((e) => { if (!(e instanceof AbgleichFehler)) throw e; });
        d.netz.sendungen = null;
      }
    }
    gs.push(gs.shift());
    await alle(...gs, ...gs);
    for (const d of gs) {
      deepEqual(unterschiede(soll, d.daten).filter((x) => satzWert(soll, x.art, x.schluessel) !== null), [], `Runde ${runde}`);
      deepEqual(verstoesse(d.daten), [], `Runde ${runde}`);
    }
  }
});
