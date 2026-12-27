import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:stoppapp/data/datenbank.dart';
import 'package:stoppapp/data/drift_speicher.dart';
import 'package:stoppapp/domain/domain.dart';

import '../domain/hilfen.dart';

/// Schema 1, wie es die veröffentlichte Fassung anlegt (Commit 2aa2702).
const _schema1 = '''
CREATE TABLE "ereignisse" ("id" INTEGER NOT NULL, "name" TEXT NOT NULL UNIQUE COLLATE NOCASE, "archiviert" INTEGER NOT NULL DEFAULT 0 CHECK ("archiviert" IN (0, 1)), PRIMARY KEY ("id"));
CREATE TABLE "ketten" ("id" INTEGER NOT NULL, "name" TEXT NOT NULL UNIQUE COLLATE NOCASE, "farbe" INTEGER NOT NULL, "sortierung" INTEGER NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "schritte" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "kette_id" INTEGER NOT NULL REFERENCES ketten (id) ON DELETE CASCADE, "position" INTEGER NOT NULL, "ereignis_id" INTEGER NOT NULL REFERENCES ereignisse (id));
CREATE TABLE "wochenregel" ("wochentag" INTEGER NOT NULL, "kette_id" INTEGER NULL, PRIMARY KEY ("wochentag"));
CREATE TABLE "tagesausnahmen" ("tag" TEXT NOT NULL, "kette_id" INTEGER NULL, PRIMARY KEY ("tag"));
CREATE TABLE "messungen" ("id" INTEGER NOT NULL, "ereignis_id" INTEGER NOT NULL, "start" INTEGER NOT NULL, "stopp" INTEGER NULL, "tag" TEXT NOT NULL, "kette_name" TEXT NULL, "schritt_position" INTEGER NULL, PRIMARY KEY ("id"));
CREATE TABLE "tageslaeufe" ("tag" TEXT NOT NULL, "kette_id" INTEGER NULL, "kette_name" TEXT NOT NULL, "schritte" TEXT NOT NULL, "naechster" INTEGER NULL, PRIMARY KEY ("tag"));
CREATE TABLE "uebersprungen" ("tag" TEXT NOT NULL, "position" INTEGER NOT NULL, PRIMARY KEY ("tag", "position"));
CREATE TABLE "einstellungen" ("schluessel" TEXT NOT NULL, "wert" TEXT NOT NULL, PRIMARY KEY ("schluessel"));
CREATE INDEX messungen_tag ON messungen (tag);
CREATE UNIQUE INDEX messungen_eine_laufende ON messungen ((stopp IS NULL)) WHERE stopp IS NULL;
PRAGMA user_version = 1;
''';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory ordner;
  late File datei;
  setUp(() {
    ordner = Directory.systemTemp.createTempSync('stoppapp');
    datei = File('${ordner.path}/daten.sqlite');
  });
  tearDown(() => ordner.deleteSync(recursive: true));

  test('Schema 1 im Test entspricht dem der veröffentlichten Fassung', () async {
    // Die Tabellen aus Schema 1 sehen in Schema 2 unverändert aus.
    final alt = sqlite3.openInMemory()..execute(_schema1);
    final db = StoppDatenbank(NativeDatabase.memory());
    addTearDown(db.close);
    const frage = "SELECT name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY name";
    String kurz(Object? sql) => '$sql'.replaceAll(RegExp(r'[\s"]+'), ' ').trim();
    final neu = {
      for (final z in await db.customSelect(frage).get()) z.data['name']: kurz(z.data['sql']),
    };
    for (final z in alt.select(frage)) {
      expect(neu[z['name']], kurz(z['sql']), reason: '${z['name']}');
    }
    expect(neu.keys.toSet().difference({for (final z in alt.select(frage)) z['name']}), {'abgleich', 'abgleich_offen', 'abgleich_fassungen'});
    alt.close();
  });

  test('Migration von Schema 1: alle Daten bleiben, Abgleich ist aus', () async {
    sqlite3.open(datei.path)
      ..execute(_schema1)
      ..execute('''
        INSERT INTO ereignisse VALUES (1, 'Aufstehen', 0), (2, 'Üben', 1);
        INSERT INTO ketten VALUES (1, 'Arbeitstag', 2, 0);
        INSERT INTO schritte (kette_id, position, ereignis_id) VALUES (1, 0, 1), (1, 1, 1);
        INSERT INTO wochenregel VALUES (5, 1);
        INSERT INTO tagesausnahmen VALUES ('2026-11-07', NULL);
        INSERT INTO messungen VALUES (1, 1, 1000, 2000, '2026-11-06', 'Arbeitstag', 0), (2, 2, 3000, NULL, '2026-11-06', NULL, NULL);
        INSERT INTO tageslaeufe VALUES ('2026-11-06', 1, 'Arbeitstag', '[1,1]', NULL);
        INSERT INTO uebersprungen VALUES ('2026-11-06', 1);
        INSERT INTO einstellungen VALUES ('tageswechsel', '180');
      ''')
      ..close();
    final db = StoppDatenbank(NativeDatabase(datei));
    final d = await DriftSpeicher(db).laden();
    expect(d.ereignisse[2], const Ereignis(id: 2, name: 'Üben', archiviert: true));
    expect(d.ketten[1]!.schritte, [1, 1]);
    expect(d.wochenregel, {5: 1});
    expect(d.tagesausnahmen, {const Tag(2026, 11, 7): null});
    expect(d.messungen, hasLength(2));
    expect(d.laufendeMessung!.id, 2);
    expect(d.tageslaeufe[freitag]!.uebersprungen, {1});
    expect(d.tageswechsel, 180);
    expect(d.abgleich, isNull);
    await db.close();
    // Ein zweites Öffnen ändert nichts mehr.
    final wieder = StoppDatenbank(NativeDatabase(datei));
    expect((await DriftSpeicher(wieder).laden()).messungen, d.messungen);
    await wieder.close();
  });

  test('beim allerersten Anlegen abgebrochen: Der nächste Start geht', () async {
    sqlite3.open(datei.path)
      ..execute(_schema1)
      ..execute('PRAGMA user_version = 0')
      ..close();
    final db = StoppDatenbank(NativeDatabase(datei));
    addTearDown(db.close);
    expect((await DriftSpeicher(db).laden()).messungen, isEmpty);
  });

  test('sehr viele Messungen lassen sich auf einmal entfernen', () async {
    final db = StoppDatenbank(NativeDatabase.memory());
    addTearDown(db.close);
    final speicher = DriftSpeicher(db);
    final start = DateTime.utc(2026);
    final viele = Datenbestand(ereignisse: const {
      1: Ereignis(id: 1, name: 'Lesen'),
    }, messungen: {
      for (var i = 1; i <= 33000; i++)
        i: Messung(id: i, ereignisId: 1, start: start.add(Duration(minutes: i)), stopp: start.add(Duration(minutes: i, seconds: 1)), tag: freitag),
    });
    await speicher.speichern(const Datenbestand(), viele);
    await speicher.speichern(viele, const Datenbestand());
    expect((await speicher.laden()).messungen, isEmpty);
  });

  test('Einschalten vergibt neue IDs, alles andere bleibt', () {
    final d = beispielDaten();
    final neu = abgleichEinschalten(d, Random(1));
    expect(neu.ereignisse.keys.every((id) => id > 0xFFFFFFFF && id < 4503599627370496), isTrue);
    expect([for (final k in neu.kettenSortiert) [k.name, for (final e in k.schritte) neu.ereignisName(e)]], [
      ['Arbeitstag', 'Aufstehen', 'Zähneputzen', 'Arbeit fahren'],
      ['Wochenende', 'Aufstehen', 'Kaffee'],
    ]);
    expect(neu.ketten[neu.wochenregel[7]]!.name, 'Wochenende');
    expect(abgleichEinschalten(neu), same(neu));
  });

  test('Stand des Abgleichs übersteht Speichern und Laden, auch die offene Sendung', () async {
    final db = StoppDatenbank(NativeDatabase(datei));
    final speicher = DriftSpeicher(db);
    await speicher.speichern(const Datenbestand(), beispielDaten());
    final uhr = FesteUhr(um(7, 0));
    const weg = 77;
    final s = StoppDienst(daten: await speicher.laden(), uhr: uhr, speicher: speicher);
    s.abgleichUebernehmen(abgleichEinschalten(s.daten));
    s.tagesSicherstellen();
    s.abgleichStandSetzen(AbgleichStand(
        geraet: s.daten.abgleich!.geraet, konto: 'person@example.org', epoche: 'e', nummer: 12, basis: s.daten,
        unterwegs: Sendung(
            kennung: 'x', saetze: [for (final x in unterschiede(const Datenbestand(), s.daten)) x.mitFassung(3)]),
        fassungen: {(Art.tagesausnahme, '$freitag'): 4, (Art.ereignis, '$weg'): 2},
        fehlt: {(Art.ereignis, '$weg')},
        geloescht: {(Art.ereignis, '$weg'): 5}));
    final basis = s.daten.abgleich!.basis;
    s.starten();
    uhr.vor(const Duration(minutes: 5));
    s.stoppen();
    s.ereignisUmbenennen(s.daten.aktiveEreignisse.first.id, 'Fahrt');
    s.ketteLoeschen(s.daten.kettenSortiert.last.id);
    s.ketteFuerTageSetzen([freitag.plusTage(1)], null);
    s.tageswechselSetzen(180);
    await s.gespeichert;
    expect(s.speicherFehler, isNull);

    Future<void> pruefen() async {
      final d = await speicher.laden();
      expect(unterschiede(d, s.daten), isEmpty);
      final a = d.abgleich!;
      expect(unterschiede(a.basis, s.daten.abgleich!.basis), isEmpty);
      expect((a.geraet, a.konto, a.epoche, a.nummer), (s.daten.abgleich!.geraet, 'person@example.org', 'e', 12));
      expect(a.unterwegs?.kennung, s.daten.abgleich!.unterwegs?.kennung);
      expect(a.unterwegs?.saetze.map((x) => x.fassung).toSet(), s.daten.abgleich!.unterwegs?.saetze.map((x) => x.fassung).toSet());
      expect(a.fassungen, s.daten.abgleich!.fassungen);
      expect(a.fehlt, s.daten.abgleich!.fehlt);
      expect(a.geloescht, s.daten.abgleich!.geloescht);
    }

    await pruefen();
    expect(unterschiede(basis, s.daten.abgleich!.basis), isEmpty);
    expect(await db.select(db.abgleichOffen).get(), isNotEmpty);

    s.abgleichStandSetzen(s.daten.abgleich!.kopie(
        basis: s.daten, fassungen: {(Art.ereignis, '$weg'): 3}, fehlt: const {}, angekommen: true));
    await s.gespeichert;
    await pruefen();
    expect(await db.select(db.abgleichOffen).get(), isEmpty);

    s.geraetLeeren();
    await s.gespeichert;
    final leer = await speicher.laden();
    expect(unterschiede(const Datenbestand(), leer), isEmpty);
    expect(leer.abgleich!.konto, isNull);
    expect(leer.abgleich!.fassungen, isEmpty);
    await db.close();
  });
}
