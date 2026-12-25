import 'dart:async';

import 'package:drift/drift.dart' show ApplyInterceptor, QueryInterceptor, TransactionExecutor, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/data/datenbank.dart';
import 'package:stoppapp/data/drift_speicher.dart';
import 'package:stoppapp/domain/domain.dart';

import '../domain/hilfen.dart';

/// Wie der Worker im Browser: Der Commit gelingt in seiner Kopie, das Schreiben
/// in den dauerhaften Speicher aber nicht.
class _VollerSpeicher extends QueryInterceptor {
  bool voll = false;
  @override
  Future<void> commitTransaction(TransactionExecutor inner) async {
    await super.commitTransaction(inner);
    if (voll) throw StateError('QuotaExceeded');
  }
}

/// Ein Worker, den der Browser beendet hat: Es kommt nie eine Antwort.
class _ToterWorker extends QueryInterceptor {
  bool tot = false;
  @override
  Future<void> commitTransaction(TransactionExecutor inner) =>
      tot ? Completer<void>().future : super.commitTransaction(inner);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late StoppDatenbank db;
  late DriftSpeicher speicher;

  setUp(() {
    db = StoppDatenbank(NativeDatabase.memory());
    speicher = DriftSpeicher(db);
  });
  tearDown(() => db.close());

  Future<StoppDienst> dienstMitDb(FesteUhr uhr) async {
    await speicher.speichern(const Datenbestand(), beispielDaten());
    return StoppDienst(daten: await speicher.laden(), uhr: uhr, speicher: speicher);
  }

  test('leere Datenbank lädt einen leeren Datenbestand mit Standard-Tageswechsel', () async {
    final d = await speicher.laden();
    expect(d.ereignisse, isEmpty);
    expect(d.tageswechsel, 240);
  });

  test('Rundreise: alles, was die Fachlogik ändert, kommt identisch zurück', () async {
    final uhr = FesteUhr(um(7, 0));
    final s = await dienstMitDb(uhr);
    s.starten();
    uhr.vor(const Duration(minutes: 5));
    s.stoppen();
    s.ueberspringen();
    s.naechstesWaehlen(1);
    s.einschiebenNeu('Zeitung');
    s.ketteFuerTageSetzen([freitag.plusTage(2)], null);
    s.ketteFuerTageSetzen([freitag.plusTage(3)], 2);
    s.schrittHinzufuegen(1, 4);
    s.schrittVerschieben(1, 3, 0);
    s.tageswechselSetzen(180);
    await s.gespeichert;
    final geladen = await speicher.laden();
    expect(geladen.ereignisse, s.daten.ereignisse);
    expect(geladen.ketten, s.daten.ketten);
    expect(geladen.wochenregel, s.daten.wochenregel);
    expect(geladen.tagesausnahmen, s.daten.tagesausnahmen);
    expect(geladen.messungen, s.daten.messungen);
    expect(geladen.tageslaeufe, s.daten.tageslaeufe);
    expect(geladen.einstellungen, s.daten.einstellungen);
  });

  test('Löschen von Ketten und Ereignissen, Rückgängig', () async {
    final uhr = FesteUhr(um(7, 0));
    final s = await dienstMitDb(uhr);
    s.ereignisEntfernen(2);
    final a = s.ketteLoeschen(1, ersatz: 2);
    await s.gespeichert;
    var geladen = await speicher.laden();
    expect(geladen.ketten.keys, [2]);
    expect(geladen.ereignisse.containsKey(2), isFalse);
    expect(geladen.wochenregel.values.toSet(), {2});
    expect(await db.select(db.schritte).get(), hasLength(2));
    s.rueckgaengig(a);
    await s.gespeichert;
    geladen = await speicher.laden();
    expect(geladen.ketten, s.daten.ketten);
    expect(geladen.wochenregel, s.daten.wochenregel);
  });

  test('zwei Ereignisse tauschen ihre Namen in einem Schritt', () async {
    final alt = beispielDaten();
    await speicher.speichern(const Datenbestand(), alt);
    final [a, b, ...] = alt.ereignisse.values.toList();
    final neu = alt.kopie(ereignisse: {
      ...alt.ereignisse,
      a.id: a.kopie(name: b.name),
      b.id: b.kopie(name: a.name),
    });
    await speicher.speichern(alt, neu);
    expect((await speicher.laden()).ereignisse, neu.ereignisse);
  });

  test('Datenbank erlaubt höchstens eine laufende Messung', () async {
    await db.into(db.messungen).insert(
        MessungenCompanion.insert(ereignisId: 1, start: 1, tag: '2026-11-06'));
    expect(
      () => db.into(db.messungen).insert(MessungenCompanion.insert(ereignisId: 1, start: 2, tag: '2026-11-06')),
      throwsA(anything),
    );
  });

  test('antwortet der Worker nicht, gilt das nach der Geduld als Fehler', () async {
    await speicher.speichern(const Datenbestand(), beispielDaten());
    final haengt = _ToterWorker();
    final kopie = StoppDatenbank(NativeDatabase.memory().interceptWith(haengt));
    await DriftSpeicher(kopie).speichern(const Datenbestand(), beispielDaten());
    final s = DriftSpeicher(kopie, neuOeffnen: () async => db, geduld: const Duration(milliseconds: 200));
    final d = StoppDienst(daten: await s.laden(), uhr: FesteUhr(um(7, 0)), speicher: s);
    d.tagesSicherstellen();
    await d.gespeichert;
    haengt.tot = true;
    d.starten();
    await d.gespeichert;
    expect(d.speicherFehler, isNotNull);
    await d.erneutSpeichern();
    expect(d.speicherFehler, isNull);
    expect((await speicher.laden()).messungen, d.daten.messungen);
  });

  group('Schreiben nach IndexedDB gescheitert', () {
    Future<(StoppDienst, _VollerSpeicher)> starten() async {
      await speicher.speichern(const Datenbestand(), beispielDaten()); // db = dauerhafter Stand
      final voll = _VollerSpeicher();
      final kopie = StoppDatenbank(NativeDatabase.memory().interceptWith(voll));
      await DriftSpeicher(kopie).speichern(const Datenbestand(), beispielDaten());
      final s = DriftSpeicher(kopie, neuOeffnen: () async => db);
      return (StoppDienst(daten: await s.laden(), uhr: FesteUhr(um(7, 0)), speicher: s), voll);
    }

    test('„Erneut speichern“ schreibt wirklich in den dauerhaften Stand', () async {
      final (s, voll) = await starten();
      s.tagesSicherstellen();
      await s.gespeichert;
      voll.voll = true;
      s.starten();
      await s.gespeichert;
      expect(s.speicherFehler, isNotNull);
      await s.erneutSpeichern();
      expect(s.speicherFehler, isNull);
      final geladen = await speicher.laden();
      expect(geladen.messungen, s.daten.messungen);
      expect(geladen.tageslaeufe, s.daten.tageslaeufe);
    });

    test('„Rückgängig“ räumt den Fehler auf', () async {
      final (s, voll) = await starten();
      s.tagesSicherstellen();
      await s.gespeichert;
      voll.voll = true;
      final a = s.ueberspringen();
      await s.gespeichert;
      s.rueckgaengig(a);
      await s.gespeichert;
      expect(s.speicherFehler, isNull);
      expect((await speicher.laden()).tageslaeufe, s.daten.tageslaeufe);
    });
  });
}
