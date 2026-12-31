import assert from 'node:assert/strict';
import test from 'node:test';
import { nameNormal } from '../web/js/dienst.js';
import { FachFehler, LEER, MITWACHSEND, aktive, ereignisName, kettenSortiert, laufende, messungenAm, unterschiede } from '../web/js/modell.js';
import { kalenderKette, tageskette } from '../web/js/tageslauf.js';
import {
  ereignisSuche, ereignisVerwendung, gefiltert, histogramm, kalenderwoche, kennzahlen, kettenVerwendung, kettennamen, ketteWirdVerwendet, meinTag, nachWochentag,
  tageMit, tagesProtokoll, uebersicht, uhrzeitAus, uhrzeiten, verlauf, wochentageText, zeitraum, zeitraumVerschieben,
} from '../web/js/auswertung.js';
import { dauerText, istTag, laufzeitText, plusTage, tagFuer, tageZwischen, tagesBeginn, tagesEnde, uhrzeitBearbeiten, uhrzeitImTag, wochentag } from '../web/js/zeit.js';
import { FREITAG, beispiel, min, neuerDienst, uhr, um, verstoesse } from './hilfen.mjs';

const { equal, deepEqual, ok, throws } = assert;
const SA = '2026-11-07';
const fehler = (f, muster = /./) => throws(f, (e) => e instanceof FachFehler && muster.test(e.message));
const einer = (k) => { equal(k.size, 1); return [...k.values()][0]; };
const ohneRegel = () => ({ ...beispiel(), wochenregel: new Map() });
const messung = (o) => ({ id: 1, ereignisId: 4, start: um(8, 0), stopp: um(8, 30), tag: FREITAG, ketteName: null, schrittPosition: null, ...o });
const mitM = (...m) => ({ ...beispiel(), messungen: new Map(m.map((x) => [x.id, x])) });
const messen = (d, u, minuten = 1) => { d.starten(); u.vor(min(minuten)); d.stoppen(); };
const mitKette = (d, id, schritte) => ({ ...d, ketten: new Map(d.ketten).set(id, { ...d.ketten.get(id), schritte }) });
const eigene = (d) => [...d.daten.messungen.values()].find((m) => m.id !== 1);

test('Tag: Wochentag, Rechnen, Prüfen', () => {
  equal(wochentag(FREITAG), 5);
  equal(plusTage('2026-12-31', 1), '2027-01-01');
  equal(tageZwischen('2026-12-25', '2027-01-01'), 7);
  deepEqual(['2026-02-30', '2026-2-3', '2028-02-29'].map(istTag), [false, false, true]);
});
test('Tageswechsel und Tagesgrenzen', () => {
  equal(tagFuer(um(3, 59, SA), 240), FREITAG);
  equal(tagFuer(um(4, 0, SA), 240), SA);
  equal(tagFuer(um(0, 10, SA), 0), SA);
  equal(uhrzeitImTag(FREITAG, 1, 30, 240), um(1, 30, SA));
  equal(uhrzeitImTag(FREITAG, 4, 0, 240), um(4, 0));
  equal(tagesBeginn(FREITAG, 240), um(4, 0));
  equal(tagesEnde(FREITAG, 240), um(4, 0, SA));
});
test('Dauer und Laufzeit', () => {
  deepEqual([187, 599, 600, 3599, 3600, 7500].map((s) => dauerText(s * 1000)), ['3:07 Min', '9:59 Min', '10 Min', '59 Min', '1 h 00', '2 h 05']);
  deepEqual([725, 3725].map((s) => laufzeitText(s * 1000)), ['12:05', '1:02:05']);
});
test('Zeitumstellung (aussagekräftig mit TZ=Europe/Vienna)', () => {
  for (const tag of ['2026-03-29', '2026-10-25']) {
    const u = uhrzeiten([messung({ tag, start: um(7, 0, tag), stopp: um(7, 10, tag) })], 0);
    deepEqual([u.punkte[0].minuten, u.mittel], [420, 420]);
  }
  const b = new Date(tagesBeginn('2026-10-24', 240)), e = new Date(tagesEnde('2026-10-24', 240));
  deepEqual([b.getHours(), e.getHours(), e.getDate()], [4, 4, 25]);
  const bisher = Date.UTC(2026, 9, 25, 1, 20); // Wien: 02:20 MEZ
  equal(uhrzeitBearbeiten('2026-10-24', new Date(bisher).getHours(), 25, 240, bisher) - bisher, min(5));
  for (const tw of [0, 60, 135, 150, 165, 240]) {
    let vorher = '';
    for (let i = 0; i < 288; i++) { const t = tagFuer(Date.UTC(2026, 9, 24, 12) + min(5 * i), tw); ok(t >= vorher); vorher = t; }
  }
});
test('Uhrzeit bearbeiten', () => {
  equal(uhrzeitBearbeiten(FREITAG, 1, 30, 240), um(1, 30, SA));
  equal(uhrzeitBearbeiten(FREITAG, 9, 0, 240, um(8, 0)), um(9, 0));
  equal(uhrzeitBearbeiten(FREITAG, 4, 15, 240, um(4, 10, SA)), um(4, 15, SA));
  equal(uhrzeitBearbeiten(FREITAG, 3, 58, 240, um(4, 10, SA)), um(3, 58, SA));
});

test('Tageskette: Wochenregel, Ausnahme, „Keine Kette“, nichts', () => {
  const d = beispiel(), mitA = (k) => ({ ...d, tagesausnahmen: new Map([[FREITAG, k]]) });
  deepEqual([tageskette(d, FREITAG).kette.id, tageskette(d, FREITAG).quelle, tageskette(d, SA).kette.id], [1, 'wochenregel', 2]);
  deepEqual([tageskette(mitA(2), FREITAG).kette.id, tageskette(mitA(2), FREITAG).quelle], [2, 'ausnahme']);
  deepEqual(tageskette(mitA(null), FREITAG), { kette: null, quelle: 'ausnahme' });
  equal(tageskette(ohneRegel(), FREITAG).quelle, 'keine');
});

test('Tageslauf entsteht beim Öffnen als Schnappschuss', () => {
  const [d] = neuerDienst();
  d.tagesSicherstellen();
  const z = d.zustand;
  deepEqual([z.lauf.ketteName, z.lauf.schritte, z.modus, z.naechstesId, z.danachId], ['Arbeitstag', [1, 2, 3], 'bereit', 1, 2]);
  const [o] = neuerDienst(ohneRegel());
  o.tagesSicherstellen();
  equal(o.zustand.modus, 'keineKette');
});
test('Starten, Stoppen, höchstens eine Messung, Kette erledigt', () => {
  const [d, u] = neuerDienst();
  d.knopfDruecken();
  let z = d.zustand;
  deepEqual([z.modus, z.laufend.ereignisId, z.laufend.ketteName, z.laufend.schrittPosition, z.danachId], ['laeuft', 1, 'Arbeitstag', 0, 2]);
  fehler(() => d.starten());
  fehler(() => d.einschieben(4));
  u.vor(min(5));
  d.knopfDruecken();
  z = d.zustand;
  deepEqual([z.modus, z.erledigt, z.naechstesId, z.messungen[0].stopp - z.messungen[0].start], ['bereit', 1, 2, min(5)]);
  messen(d, u); messen(d, u);
  deepEqual([d.zustand.modus, d.zustand.erledigt], ['erledigt', 3]);
});
test('Überspringen und Nächstes wählen', () => {
  const [d, u] = neuerDienst();
  d.ueberspringen();
  deepEqual([d.zustand.schritte[0].status, d.zustand.naechstesId], ['uebersprungen', 2]);
  d.naechstesWaehlen(0);
  equal(d.zustand.naechster, 0);
  messen(d, u);
  equal(d.zustand.schritte[0].status, 'erledigt');
  d.naechstesWaehlen(2);
  d.starten();
  equal(d.zustand.laufend.schrittPosition, 2);
  u.vor(min(1));
  d.stoppen();
  equal(d.zustand.naechstesId, 2);
});
test('„Danach“ nennt nach „Nächstes wählen“ den ersten offenen Schritt', () => {
  const [d, u] = neuerDienst(mitKette(beispiel(), 1, [1, 2, 3, 4]));
  d.naechstesWaehlen(2);
  equal(d.zustand.danachId, 1);
  messen(d, u);
  equal(d.zustand.naechstesId, 1);
});
test('Einschieben, auch mit neuem Ereignis', () => {
  const [d, u] = neuerDienst();
  d.naechstesWaehlen(1);
  d.einschieben(4);
  deepEqual([d.zustand.laufend.schrittPosition, d.zustand.laufend.ereignisId], [null, 4]);
  u.vor(min(3));
  d.stoppen();
  equal(d.zustand.naechster, 1);
  d.einschiebenNeu('Zeitung');
  equal(ereignisName(d.daten, d.zustand.laufend.ereignisId), 'Zeitung');
});
test('Zeit korrigieren und verwerfen', () => {
  const [d, u] = neuerDienst();
  d.starten();
  u.vor(min(3));
  fehler(() => d.gestopptVor(min(5)));
  u.vor(min(17));
  equal(d.kannGestopptVor(min(30)), false);
  d.gestopptVor(min(5));
  equal(d.zustand.messungen[0].stopp, um(7, 15));
  d.starten(); // 07:20
  u.vor(min(2));
  d.begonnenVor(min(5));
  equal(d.zustand.laufend.start, um(7, 17));
  d.begonnenVor(min(30));
  equal(d.zustand.laufend.start, um(7, 15));
  d.verwerfen();
  deepEqual([d.zustand.messungen.length, d.zustand.naechster], [1, 1]);
});
test('Tageswechsel: neuer Lauf, Messung zählt zum Starttag', () => {
  const [d, u] = neuerDienst(beispiel(), uhr(um(23, 50)));
  d.starten();
  u.zeit = um(4, 30, SA);
  d.stoppen();
  equal(einer(d.daten.messungen).tag, FREITAG);
  deepEqual([d.zustand.tag, d.zustand.lauf.ketteName, d.zustand.erledigt], [SA, 'Wochenende', 0]);
  const [n] = neuerDienst(beispiel(), uhr(um(1, 0, SA)));
  n.starten();
  equal(n.zustand.laufend.tag, FREITAG);
  n.tageswechselSetzen(60);
  equal(n.heute, SA);
  fehler(() => n.tageswechselSetzen(400));
});
test('Tageswechsel verstellt und zurück: Morgen entsteht am Tag selbst neu', () => {
  for (const art of ['ausnahme', 'schritt', 'gemessen']) {
    const [d, u] = neuerDienst(beispiel(), uhr(um(1, 0, SA)));
    d.tageswechselSetzen(0);
    if (art === 'gemessen') { d.einschieben(3); u.vor(min(5)); d.stoppen(); }
    d.tageswechselSetzen(240);
    if (art === 'schritt') d.schrittHinzufuegen(2, 1); else d.ketteFuerTageSetzen([SA], 1);
    u.zeit = um(8, 0, SA);
    d.tagesSicherstellen();
    if (art === 'schritt') equal(d.zustand.schritte.length, 3); else equal(d.zustand.lauf.ketteName, 'Arbeitstag');
  }
});
test('Kette für heute: Ausnahme, Gemessenes bleibt erledigt, zurück bringt den Fortschritt wieder', () => {
  const [d, u] = neuerDienst();
  messen(d, u);
  d.ketteFuerTageSetzen([FREITAG], 2);
  let z = d.zustand;
  deepEqual([z.lauf.ketteName, z.schritte[0].status, z.naechstesId, z.messungen[0].ketteName], ['Wochenende', 'erledigt', 4, 'Arbeitstag']);
  d.ketteFuerTageSetzen([FREITAG], 1);
  z = d.zustand;
  deepEqual([z.naechstesId, z.erledigt], [2, 1]);
});
test('Kettenwechsel während einer Messung: Nur wirklich Gemessenes gilt', () => {
  const [d, u] = neuerDienst(mitKette(mitKette(beispiel(), 1, [1, 2]), 2, [3, 2, 4]));
  messen(d, u);
  d.starten();
  const a = d.ketteFuerTageSetzen([FREITAG], 2);
  u.vor(min(1));
  equal(d.zustand.laufend.schrittPosition, 1);
  ok(d.rueckgaengig(a));
  equal(d.zustand.erledigt, 1);
  d.ketteFuerTageSetzen([FREITAG], 2);
  d.stoppen();
  deepEqual([d.zustand.erledigt, d.zustand.naechstesId], [1, 3]);
});
test('Änderungen an der Kette gelten erst ab morgen', () => {
  const [d, u] = neuerDienst();
  d.tagesSicherstellen();
  d.schrittEntfernen(1, 0);
  equal(d.zustand.schritte.length, 3);
  deepEqual(d.laeuftHeute(1), { erledigt: 0, gesamt: 3 });
  u.zeit = um(5, 0, '2026-11-09');
  d.tagesSicherstellen();
  equal(d.zustand.schritte.length, 2);
});
test('Wochenregel und Tageswechsel gelten sofort, wenn heute noch keine Kette hat', () => {
  const [d, u] = neuerDienst(ohneRegel());
  const a = d.wochenregelSetzen({ 5: 1 });
  equal(d.zustand.modus, 'bereit');
  ok(d.rueckgaengig(a));
  equal(d.zustand.modus, 'keineKette');
  d.wochenregelSetzen({ 5: 1, 6: 2 });
  u.zeit = um(1, 0, SA);
  d.tageswechselSetzen(0);
  equal(d.zustand.lauf.ketteName, 'Wochenende');
});
test('anfangs leere Kette wächst heute mit, bis etwas gemessen, übersprungen oder nachgetragen ist', () => {
  const neu = () => {
    const [d, u] = neuerDienst(ohneRegel()), [, k] = d.ketteAnlegen('Neu', 0);
    d.ketteFuerTageSetzen([FREITAG], k);
    equal(d.daten.tageslaeufe.get(FREITAG).naechster, MITWACHSEND);
    d.schrittHinzufuegen(k, 1);
    d.schrittHinzufuegenNeu(k, 'Tee');
    equal(d.laeuftHeute(k), null);
    equal(d.zustand.schritte.length, 2);
    return [d, u, k];
  };
  const wege = [
    (d, u) => messen(d, u), (d) => d.ueberspringen(), (d, u) => { d.einschieben(1); u.vor(min(5)); d.stoppen(); },
    (d) => d.messungNachtragen({ tag: FREITAG, ereignisId: 2, start: um(5, 0), stopp: um(5, 10) }),
  ];
  for (const weg of wege) {
    const [d, u, k] = neu();
    weg(d, u);
    d.schrittHinzufuegen(k, 3);
    equal(d.zustand.schritte.length, 2);
  }
});
test('schon Gemessenes zählt, wenn heute danach eine Kette bekommt', () => {
  const gemessen = () => { const [d, u] = neuerDienst(ohneRegel()); d.einschieben(1); u.vor(min(5)); d.stoppen(); return d; };
  let d = gemessen();
  const a = d.wochenregelSetzen({ 5: 1 });
  equal(d.zustand.naechstesId, 2);
  ok(d.rueckgaengig(a));
  equal(einer(d.daten.messungen).schrittPosition, null);
  d = gemessen();
  const [, k] = d.ketteAnlegen('Neu', 0);
  d.ketteFuerTageSetzen([FREITAG], k);
  for (const e of [1, 2]) d.schrittHinzufuegen(k, e);
  equal(d.zustand.naechstesId, 2);
  d.schrittHinzufuegen(k, 3);
  equal(d.zustand.schritte.length, 3);
});
test('zurückgestellte Uhr erzeugt keine Überschneidung', () => {
  let [d, u] = neuerDienst(mitM(messung()), uhr(um(8, 10)));
  messen(d, u, 5);
  ok(eigene(d).start >= um(8, 30) && eigene(d).stopp > eigene(d).start);
  for (const stopp of [(x) => x.stoppen(), (x) => x.gestopptVor(min(5))]) {
    [d, u] = neuerDienst(mitM(messung()), uhr(um(7, 50)));
    d.starten();
    u.zeit = um(8, 10);
    stopp(d);
    equal(eigene(d).stopp, um(8, 0));
  }
  [d, u] = neuerDienst(mitM(messung()), uhr(um(7, 50)));
  d.starten();
  u.zeit = um(8, 10);
  d.begonnenVor(min(5));
  u.zeit = um(8, 40);
  d.stoppen();
  ok(eigene(d).start >= um(8, 30));
});
test('„Begonnen vor“ über den Tageswechsel zählt zum neuen Starttag', () => {
  let [d, u] = neuerDienst({ ...beispiel(), wochenregel: new Map([[5, 1], [6, 1]]) }, uhr(um(3, 50, SA)));
  d.starten();
  u.zeit = um(7, 0, SA);
  d.begonnenVor(min(5));
  const m = d.zustand.laufend;
  deepEqual([m.tag, d.zustand.schritte[m.schrittPosition].status], [SA, 'laeuft']);
  [d, u] = neuerDienst(beispiel(), uhr(um(4, 2, SA)));
  d.einschieben(3);
  u.zeit = um(4, 7, SA);
  const a = d.begonnenVor(min(10));
  equal(laufende(d.daten).tag, FREITAG);
  ok(d.rueckgaengig(a));
  equal(laufende(d.daten).tag, SA);
});
test('Rückgängig nur für die letzte Änderung', () => {
  const [d, u] = neuerDienst();
  let a = d.starten();
  ok(d.rueckgaengig(a));
  equal(d.daten.messungen.size, 0);
  ok(d.daten.tageslaeufe.has(FREITAG));
  a = d.starten();
  u.vor(min(1));
  d.stoppen();
  equal(d.rueckgaengig(a), false);
});

// Kette „Morgen“: Aufstehen → Duschen → Frühstück → Duschen, täglich.
const morgen = () => ({
  ...LEER,
  ereignisse: new Map(['Aufstehen', 'Duschen', 'Frühstück', 'Einkaufen'].map((name, i) => [i + 1, { id: i + 1, name, archiviert: false }])),
  ketten: new Map([[1, { id: 1, name: 'Morgen', farbe: 0, sortierung: 0, schritte: [1, 2, 3, 2] }]]),
  wochenregel: new Map([1, 2, 3, 4, 5, 6, 7].map((w) => [w, 1])),
});
const nach = (d, ereignisId, von = um(7, 10), bis = um(7, 20), tag = FREITAG) => d.messungNachtragen({ tag, ereignisId, start: von, stopp: bis });
test('Nachtragen erledigt den ersten übersprungenen Schritt, ein offener ist heute gesperrt', () => {
  const [d, u] = neuerDienst(morgen());
  messen(d, u, 5);
  fehler(() => { u.zeit = um(8, 0); nach(d, 2); }, /Erst überspringen/);
  d.ueberspringen();
  nach(d, 2);
  deepEqual([d.zustand.schritte[1].status, d.zustand.schritte[3].status, d.zustand.naechster], ['erledigt', 'offen', 2]);
  nach(d, 4, um(7, 30), um(7, 40));
  const m = messungenAm(d.daten, FREITAG).at(-1);
  deepEqual([m.schrittPosition, m.ketteName], [null, 'Morgen']);
});
test('an vergangenen Tagen zählen offene Schritte wie übersprungene', () => {
  const [d, u] = neuerDienst(morgen());
  d.tagesSicherstellen();
  u.zeit = um(9, 0, SA);
  nach(d, 2);
  equal(messungenAm(d.daten, FREITAG)[0].schrittPosition, 1);
});
test('Nachtragung löschen oder ändern gibt den Schritt wieder frei', () => {
  const [d] = neuerDienst(morgen(), uhr(um(9, 0)));
  d.ueberspringen();
  nach(d, 1);
  const { id } = einer(d.daten.messungen);
  const auf = (ereignisId) => d.messungBearbeiten({ id, ereignisId, start: um(7, 0), stopp: um(7, 5) });
  fehler(() => auf(2));
  fehler(() => auf(99));
  auf(4);
  deepEqual([d.daten.messungen.get(id).schrittPosition, d.zustand.schritte[0].status], [null, 'uebersprungen']);
  auf(1);
  d.messungLoeschen(id);
  equal(d.zustand.schritte[0].status, 'uebersprungen');
});
test('Kalender zeigt an vergangenen Tagen, was gelaufen ist', () => {
  const [d] = neuerDienst();
  d.tagesSicherstellen();
  d.wochenregelSetzen({ 5: 2 });
  const name = (t, heute = SA) => kalenderKette(d.daten, t, heute).kette?.name ?? null;
  deepEqual([name(FREITAG), name(plusTage(FREITAG, 7)), name('2026-11-05')], ['Arbeitstag', 'Wochenende', null]);
  d.ketteFuerTageSetzen(['2026-11-05'], 2);
  deepEqual(kalenderKette(d.daten, '2026-11-05', FREITAG).quelle, 'ausnahme');
  d.ketteLoeschen(1);
  equal(name(FREITAG), null);
});
test('„Wochenregel verwenden“ lässt heute in Ruhe, wenn heute keine Ausnahme hat', () => {
  const [d] = neuerDienst();
  d.ueberspringen();
  d.wochenregelSetzen({ 5: 2 });
  d.ketteFuerTageSetzen([SA], 1);
  d.wochenregelVerwenden([FREITAG, SA]);
  const l = d.daten.tageslaeufe.get(FREITAG);
  deepEqual([l.ketteName, l.uebersprungen, d.daten.tagesausnahmen.size], ['Arbeitstag', [0], 0]);
});

const protokollTag = () => {
  const [d, u] = neuerDienst(beispiel(), uhr(um(12, 0)));
  for (let i = 0; i < 3; i++) d.ueberspringen();
  nach(d, 1, um(7, 0), um(7, 10)); nach(d, 2, um(7, 12), um(7, 15)); nach(d, 3, um(7, 30), um(8, 0));
  return [d, u];
};
test('Tagesprotokoll: Summen, Lücken ab 5 Min, anderer Kettenname, Zukunft', () => {
  const [d, u] = protokollTag(), p = () => tagesProtokoll(d.daten, FREITAG, u());
  const l = p().eintraege.filter((e) => e.luecke);
  deepEqual([p().summe, p().luecken, l.length, l[0].luecke.von, p().eintraege.length], [min(43), min(17), 1, um(7, 15), 4]);
  deepEqual(messungenAm(d.daten, FREITAG).map((m) => [m.schrittPosition, m.ketteName]), [[0, 'Arbeitstag'], [1, 'Arbeitstag'], [2, 'Arbeitstag']]);
  d.ketteFuerTageSetzen([FREITAG], 2);
  equal(p().eintraege.filter((e) => e.fremd).length, 3);
  deepEqual([p().zukunft, tagesProtokoll(d.daten, SA, u()).zukunft], [false, true]);
});
test('Prüfung beim Speichern', () => {
  const [d, u] = protokollTag();
  fehler(() => nach(d, 1, um(9, 0), um(9, 0)), /nach dem Start/);
  fehler(() => nach(d, 1, um(11, 0), um(12, 1)), /Zukunft/);
  fehler(() => nach(d, 4, um(7, 5), um(7, 11)), /„Aufstehen“/);
  nach(d, 4, um(7, 15), um(7, 30));
  equal(d.daten.messungen.size, 4);
  const m = messungenAm(d.daten, FREITAG)[0];
  d.messungBearbeiten({ id: m.id, ereignisId: 4, start: um(6, 55), stopp: um(7, 11) });
  equal(d.daten.messungen.get(m.id).stopp, um(7, 11));
  d.einschieben(4);
  u.vor(min(30));
  fehler(() => nach(d, 1, um(12, 10), um(12, 20)), /läuft/);
});

test('Namen: eindeutig, nicht leer, höchstens 100 Zeichen, ohne Unsichtbares', () => {
  const [d] = neuerDienst();
  for (const n of ['kaffee', '   ', '\u200b', 'a'.repeat(101)]) fehler(() => d.ereignisAnlegen(n));
  fehler(() => d.ketteAnlegen('ARBEITSTAG', 0));
  const [, id] = d.ereignisAnlegen(' Duschen ');
  equal(d.daten.ereignisse.get(id).name, 'Duschen');
  d.ereignisAnlegen('a'.repeat(100));
  equal(nameNormal(' a\u0000b\u202e\ud800 '), 'ab');
  equal(nameNormal('Tee\tkochen 👩‍🍳☕'), 'Tee kochen 👩‍🍳☕');
  deepEqual(['\u200e\u00ad\u200d', '👨‍👩‍👧'].map(nameNormal), ['', '👨‍👩‍👧']);
  d.ereignisUmbenennen(4, 'espresso');
  d.ereignisUmbenennen(4, 'Espresso');
  d.starten();
  d.ketteBearbeiten(1, { name: 'Bürotag', farbe: 3 });
  deepEqual([laufende(d.daten).ketteName, d.daten.ketten.get(1).farbe], ['Arbeitstag', 3]);
});
test('Ereignis entfernen: gelöscht, mit Messungen oder im Tageslauf archiviert', () => {
  let [d, u] = neuerDienst();
  equal(d.wirdArchiviert(2), false);
  d.ereignisEntfernen(2);
  equal(d.daten.ereignisse.has(2), false);
  deepEqual(d.daten.ketten.get(1).schritte, [1, 3]);
  deepEqual(verstoesse(d.daten), []);
  [d, u] = neuerDienst();
  d.tagesSicherstellen();
  equal(d.wirdArchiviert(1), true);
  d.ereignisEntfernen(1);
  deepEqual([d.daten.ereignisse.get(1).archiviert, d.daten.ketten.get(1).schritte, d.daten.ketten.get(2).schritte], [true, [2, 3], [4]]);
  d.starten();
  equal(laufende(d.daten).ereignisId, 1);
  d.ereignisWiederherstellen(1);
  equal(d.daten.ereignisse.get(1).archiviert, false);
});
test('gelöschte Kette: Eine neue gilt nicht als die alte', () => {
  const [d] = neuerDienst({ ...beispiel(), wochenregel: new Map([[5, 2]]) });
  d.tagesSicherstellen();
  d.ketteLoeschen(2);
  const [, k] = d.ketteAnlegen('Urlaub', 0);
  d.schrittHinzufuegen(k, 3);
  equal(d.laeuftHeute(k), null);
  d.ketteFuerTageSetzen([FREITAG], k);
  deepEqual([d.zustand.lauf.ketteName, d.zustand.lauf.schritte], ['Urlaub', [3]]);
});
test('Ketten: Schritte, Suche, Wiederherstellen, Duplizieren, Löschen', () => {
  const [d, u] = neuerDienst(), s = (k = 1) => d.daten.ketten.get(k).schritte;
  d.schrittHinzufuegen(1, 2);
  d.schrittVerschieben(1, 3, 0);
  deepEqual(s(), [2, 1, 2, 3]);
  d.schrittEntfernen(1, 2);
  deepEqual(s(), [2, 1, 3]);
  d.schrittHinzufuegenNeu(2, 'Joggen');
  equal(ereignisName(d.daten, s(2).at(-1)), 'Joggen');
  deepEqual(ereignisSuche(d.daten, 'ar').treffer.map((e) => e.id), [3]);
  equal(ereignisSuche(d.daten, 'ar').neuMoeglich, true);
  d.einschieben(4); u.vor(min(1)); d.stoppen(); d.ereignisEntfernen(4);
  const suche = ereignisSuche(d.daten, 'kaffee');
  deepEqual([suche.archiviert.id, suche.neuMoeglich], [4, false]);
  d.schrittWiederherstellenUndEinfuegen(1, 4);
  deepEqual([d.daten.ereignisse.get(4).archiviert, s().at(-1)], [false, 4]);
  d.ketteDuplizieren(1);
  d.ketteDuplizieren(1);
  deepEqual(kettenSortiert(d.daten).map((k) => k.name), ['Arbeitstag', 'Arbeitstag (Kopie 2)', 'Arbeitstag (Kopie)', 'Wochenende']);
  const [, lang] = d.ketteAnlegen('😀'.repeat(100), 0), [, kopie] = d.ketteDuplizieren(lang);
  equal([...d.daten.ketten.get(kopie).name].length, 100);
  ok(d.daten.ketten.get(kopie).name.endsWith('😀 (Kopie)'));
  d.ketteFuerTageSetzen([SA], 1);
  ok(ketteWirdVerwendet(d.daten, 1));
  d.ketteLoeschen(1, 2);
  deepEqual([[...new Set(d.daten.wochenregel.values())], d.daten.tagesausnahmen.get(SA)], [[2], 2]);
  d.ketteLoeschen(2);
  deepEqual([d.daten.wochenregel.size, d.daten.tagesausnahmen.get(SA)], [0, null]);
});
test('Verwendung', () => {
  deepEqual([[1, 2, 3, 4, 5], [1, 3, 5], [6, 7], [1, 2, 3, 6]].map(wochentageText), ['Mo–Fr', 'Mo, Mi, Fr', 'Sa, So', 'Mo–Mi, Sa']);
  const d = { ...mitKette(beispiel(), 1, [1, 2, 1]), tagesausnahmen: new Map([[FREITAG, 1], [SA, 1]]) };
  equal(kettenVerwendung(d, 1), 'Mo–Fr · 2 Ausnahmen');
  equal(kettenVerwendung(ohneRegel(), 1), 'nicht eingeplant');
  equal(ereignisVerwendung(d, 1), 'Arbeitstag ×2, Wochenende · 0 Messungen');
});
test('neues Ereignis und Messung sind eine Änderung', () => {
  const [d] = neuerDienst();
  d.tagesSicherstellen();
  const vorher = d.daten, tun = (stopp) => d.mitNeuemEreignis('Yoga', (id) => nach(d, id, um(6, 0), stopp));
  fehler(() => tun(um(5, 0)));
  equal(d.daten, vorher);
  d.rueckgaengig(tun(um(6, 30)));
  deepEqual([d.daten.ereignisse.size, d.daten.messungen.size], [4, 0]);
});
test('speichert der Reihe nach und meldet Fehler, der nächste Versuch holt alles nach', async () => {
  const [d] = neuerDienst();
  let stand = d.daten, kaputt = false;
  d.speicher = { async speichern(alt, neu) { await null; assert.deepEqual(unterschiede(stand, alt), []); if (kaputt) throw new Error('voll'); stand = neu; } };
  d.starten();
  await d.gespeichert;
  ok(d.allesGespeichert);
  kaputt = true;
  d.verwerfen();
  await d.gespeichert;
  deepEqual([d.allesGespeichert, d.speicherFehler.message, stand.messungen.size], [false, 'voll', 1]);
  kaputt = false;
  await d.erneutSpeichern();
  deepEqual([d.allesGespeichert, stand.messungen.size], [true, 0]);
});

// Statistik
const MO = '2026-11-02';
const sm = (id, ereignisId, tage, ab, dauer, ketteName = 'Arbeitstag') => {
  const tag = plusTage(MO, tage), start = um(6, 0, tag) + min(ab);
  return messung({ id, ereignisId, tag, start, stopp: start + min(dauer), ketteName });
};
const sd = mitM(sm(1, 1, 0, 0, 10), sm(2, 2, 0, 15, 4), sm(3, 1, 1, 30, 20), sm(4, 1, 5, 60, 30, 'Wochenende'), sm(5, 3, 7, 0, 45), messung({ id: 6, tag: '2026-11-03', stopp: null }));
const f = (o) => ({ von: MO, bis: plusTage(MO, 6), kette: null, wochentage: new Set(), ...o });
test('Zeiträume', () => {
  deepEqual(zeitraum('woche', FREITAG), [MO, '2026-11-08']);
  deepEqual(zeitraum('monat', '2026-02-10'), ['2026-02-01', '2026-02-28']);
  deepEqual(zeitraum('monat', '2026-12-10'), ['2026-12-01', '2026-12-31']);
  deepEqual(zeitraumVerschieben('monat', ['2026-01-01', '2026-01-31'], -1), ['2025-12-01', '2025-12-31']);
  deepEqual(zeitraumVerschieben('woche', zeitraum('woche', MO), 1)[0], '2026-11-09');
  deepEqual(['2026-01-01', '2026-12-31', '2027-01-03', '2027-01-04'].map(kalenderwoche), [1, 53, 53, 1]);
});
test('Filter und Übersicht', () => {
  const ids = (o) => gefiltert(sd, f(o)).map((m) => m.id);
  deepEqual([ids(), ids({ kette: 'Wochenende' }), ids({ wochentage: new Set([2]) })], [[1, 2, 3, 4], [4], [3]]);
  equal(tageMit(gefiltert(sd, f())), 3);
  deepEqual(kettennamen(sd), ['Arbeitstag', 'Wochenende']);
  const z = uebersicht(sd, f());
  deepEqual([z.map((x) => x.name), z[0].k.summe, z[0].k.anzahl, z[0].k.mittel], [['Aufstehen', 'Zähneputzen'], min(60), 3, min(20)]);
});
test('Kennzahlen, Histogramm, Wochentage, Mein Tag', () => {
  const k = kennzahlen([4, 1, 10, 3].map(min));
  deepEqual([k.median, k.min, k.max, k.summe], [min(3.5), min(1), min(10), min(18)]);
  const h = histogramm(Array.from({ length: 10 }, (_, i) => min(i + 1)));
  deepEqual([h.length, h.reduce((s, x) => s + x.anzahl, 0)], [5, 10]);
  equal(histogramm(Array.from({ length: 400 }, (_, i) => min(i))).length, 12);
  equal(histogramm([min(3), min(3)])[0].anzahl, 2);
  const auf = gefiltert(sd, f()).filter((m) => m.ereignisId === 1);
  deepEqual(nachWochentag(auf), [min(10), min(20), null, null, null, min(30), null]);
  const t = meinTag(sd, f());
  deepEqual([t.tage, t.zeilen[0].name, t.zeilen[0].proTag, Math.round(t.summe)], [3, 'Aufstehen', min(20), Math.round(min(64) / 3)]);
});
test('Verlauf und Uhrzeit', () => {
  const auf = (o) => gefiltert(sd, f(o)).filter((m) => m.ereignisId === 1);
  equal(verlauf(auf(), f()).length, 3);
  const lang = f({ bis: plusTage(MO, 60) });
  deepEqual(verlauf(auf(lang), lang), [{ tag: MO, wert: min(20) }]);
  const jahr = f({ von: '2027-01-01', bis: '2027-12-31' }), tag = '2027-01-02';
  equal(verlauf([messung({ tag, start: um(8, 0, tag), stopp: um(8, 5, tag) })], jahr)[0].tag, '2027-01-01');
  const u = uhrzeiten(auf(), 240);
  deepEqual([u.punkte.map((p) => p.minuten), u.mittel, uhrzeitAus(150, 240)], [[120, 150, 180], 150, '06:30']);
  const nacht = [messung({ start: um(1, 0), tag: FREITAG }), messung({ start: um(1, 0, '2026-11-08'), tag: SA })];
  equal(uhrzeitAus(uhrzeiten(nacht, 240).mittel, 240), '01:00');
  equal(aktive(sd).length, 4);
});
