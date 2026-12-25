import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show ApplyInterceptor, QueryInterceptor, TransactionExecutor, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:stoppapp/data/datenbank.dart';
import 'package:stoppapp/data/drift_speicher.dart';
import 'package:stoppapp/domain/domain.dart';
import 'package:stoppapp/plattform/umgebung.dart';
import 'package:stoppapp/state/providers.dart';
import 'package:stoppapp/ui/app.dart';
import 'package:stoppapp/ui/hinweise.dart';
import 'package:stoppapp/ui/web_start.dart';

import '../domain/hilfen.dart';
import 'hilfen_web.dart';

class _Voll extends QueryInterceptor {
  bool voll = false;
  @override
  Future<void> commitTransaction(TransactionExecutor inner) async {
    if (voll) throw StateError('voll');
    await super.commitTransaction(inner);
  }
}

/// Zweites Öffnen (nach dem Schreibfehler) dauert, bis [bremse] fertig ist.
class _Langsam extends FalscheUmgebung {
  _Langsam(super.oeffnen, {super.gemeinsam});
  final bremse = Completer<void>();
  int n = 0;
  @override
  Future<GeoeffneteDatenbank> datenbankOeffnen() async {
    if (n++ > 0) await bremse.future;
    return super.datenbankOeffnen();
  }
}

void main() {
  testWidgets('nach Verlust der Sperre während der Übergabe schreibt der alte Tab nichts mehr', (tester) async {
    await initializeDateFormatting('de_AT');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ordner = Directory.systemTemp.createTempSync('stoppapp');
    addTearDown(() => ordner.deleteSync(recursive: true));
    final voll = _Voll();
    StoppDatenbank datei([QueryInterceptor? i]) {
      final n = NativeDatabase(File('${ordner.path}/db.sqlite'));
      return StoppDatenbank(i == null ? n : n.interceptWith(i));
    }
    Future<void> ruhe() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    await tester.runAsync(() async {
      final db = datei();
      await DriftSpeicher(db).speichern(const Datenbestand(), beispielDaten());
      await db.close();
    });
    final sperre = GemeinsameSperre();
    final a = _Langsam(() => datei(voll), gemeinsam: sperre);
    final b = FalscheUmgebung(datei, gemeinsam: sperre);
    final uhr = FesteUhr(um(7, 0));
    await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: [
          Expanded(child: WebStart(key: const Key('a'), umgebung: a, uhr: uhr)),
          Expanded(child: WebStart(key: const Key('b'), umgebung: b, uhr: uhr)),
        ])));
    await ruhe();
    StoppDienst dienst(String t) => ProviderScope.containerOf(tester.element(
        find.descendant(of: find.byKey(Key(t)), matching: find.byType(Hauptnavigation)))).read(dienstProvider);

    voll.voll = true;
    dienst('a').ueberspringen();
    await ruhe();
    expect(dienst('a').speicherFehler, isNotNull);
    voll.voll = false;
    // B übernimmt: A versucht noch einmal zu speichern, braucht aber über 3 s.
    b.sperre.gemeinsam.halter!.eingefroren = true; // b nimmt die Sperre ohne A
    unawaited(a.sperre.anfrage());
    await ruhe();
    await tester.tap(find.text('Hier weitermachen').last);
    await ruhe();
    dienst('b').starten();
    uhr.vor(const Duration(minutes: 5));
    dienst('b').stoppen();
    await ruhe();
    a.bremse.complete();
    await ruhe();
    late Datenbestand gespeichert;
    await tester.runAsync(() async {
      final db = datei();
      gespeichert = await DriftSpeicher(db).laden();
      await db.close();
    });
    final erwartet = dienst('b').daten.messungen;
    await tester.pumpWidget(const SizedBox());
    await ruhe();
    expect(gespeichert.messungen, erwartet, reason: 'Messung aus B gelöscht');
  });

  testWidgets('Übergabe bei bleibendem Schreibfehler: Der alte Tab sagt, dass etwas fehlt', (tester) async {
    await initializeDateFormatting('de_AT');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final voll = _Voll();
    final a = FalscheUmgebung(() => StoppDatenbank(NativeDatabase.memory().interceptWith(voll)));
    await tester.pumpWidget(WebStart(umgebung: a, uhr: FesteUhr(um(7, 0))));
    Future<void> ruhe() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await ruhe();
    voll.voll = true;
    ProviderScope.containerOf(tester.element(find.byType(Hauptnavigation)))
        .read(dienstProvider)
        .einschiebenNeu('Lesen');
    await ruhe();
    unawaited(a.sperre.anfrage());
    await ruhe();
    expect(find.textContaining('vielleicht nicht gespeichert'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await ruhe();
  });

  testWidgets('Sperre weg, während noch geschrieben wird: Der alte Tab warnt', (tester) async {
    await initializeDateFormatting('de_AT');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final haengt = _Haengt();
    final a = FalscheUmgebung(() => StoppDatenbank(NativeDatabase.memory().interceptWith(haengt)));
    await tester.pumpWidget(WebStart(umgebung: a, uhr: FesteUhr(um(7, 0))));
    Future<void> ruhe([int n = 12]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await ruhe();
    haengt.an = true;
    ProviderScope.containerOf(tester.element(find.byType(Hauptnavigation)))
        .read(dienstProvider)
        .einschiebenNeu('Lesen');
    await ruhe();
    unawaited(a.sperre.anfrage());
    await ruhe();
    a.sperre.verlust();
    // Nicht gleich wieder bekommen: Die Sperre hält jetzt ein anderer Tab.
    await tester.pump();
    expect(find.textContaining('vielleicht nicht gespeichert'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await ruhe(150);
  });

  testWidgets('startet der Worker nie, kommt eine Meldung statt ewigem Laden', (tester) async {
    final u = _NieOffen();
    await tester.pumpWidget(WebStart(umgebung: u));
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    expect(find.text('Daten nicht erreichbar'), findsOneWidget);
  });

  test('„Neu laden“ lässt die App offen, wenn das Speichern scheitert', () async {
    final s = _Scheitert();
    final d = StoppDienst(daten: const Datenbestand(), uhr: const SystemUhr(), speicher: s);
    final web = FalscheUmgebung.leer();
    d.einschiebenNeu('Lesen');
    await neueVersionLaden(d, web);
    expect(web.geladen, 0);
    s.kaputt = false;
    await neueVersionLaden(d, web);
    expect(web.geladen, 1);
  });
}

class _Haengt extends QueryInterceptor {
  bool an = false;
  @override
  Future<void> commitTransaction(TransactionExecutor inner) =>
      an ? Completer<void>().future : super.commitTransaction(inner);
}

class _NieOffen extends FalscheUmgebung {
  _NieOffen() : super(() => throw StateError('nie'));
  @override
  Future<GeoeffneteDatenbank> datenbankOeffnen() => Completer<GeoeffneteDatenbank>().future;
}

class _Scheitert implements Speicher {
  bool kaputt = true;
  @override
  Future<Datenbestand> laden() async => const Datenbestand();
  @override
  Future<void> speichern(Datenbestand alt, Datenbestand neu) async {
    if (kaputt) throw StateError('voll');
  }
}
