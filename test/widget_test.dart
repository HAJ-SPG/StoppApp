import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:stoppapp/domain/domain.dart';
import 'package:stoppapp/state/providers.dart';
import 'package:stoppapp/ui/app.dart';

import 'domain/hilfen.dart';

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'de_AT';
    await initializeDateFormatting('de_AT');
  });

  Future<StoppDienst> starteApp(WidgetTester tester, {Datenbestand? daten}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final (dienst, _, _) = dienstMitUhr(daten: daten);
    await tester.pumpWidget(ProviderScope(
      overrides: [dienstProvider.overrideWithValue(dienst)],
      child: const StoppApp(),
    ));
    await tester.pump();
    return dienst;
  }

  testWidgets('Heute: Fokus zeigt das nächste Ereignis, Start und Stopp', (tester) async {
    final dienst = await starteApp(tester);
    expect(find.text('ALS NÄCHSTES'), findsOneWidget);
    expect(find.text('Aufstehen'), findsOneWidget);
    expect(find.text('0 von 3 erledigt · Danach: Zähneputzen'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('LÄUFT'), findsOneWidget);
    expect(find.text('Zeit korrigieren'), findsOneWidget);
    expect(dienst.daten.laufendeMessung, isNotNull);
    await tester.tap(find.text('Stopp'));
    expect(dienst.daten.laufendeMessung, isNotNull, reason: 'Doppeltipp');
    (dienst.uhr as FesteUhr).vor(const Duration(minutes: 1));
    await tester.tap(find.text('Stopp'));
    await tester.pump();
    expect(find.text('Zähneputzen'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Heute: ohne Kette und Zeitleiste', (tester) async {
    await starteApp(tester, daten: beispielDaten().kopie(wochenregel: {}));
    expect(find.text('Heute ist keine Kette geplant'), findsOneWidget);
    await tester.tap(find.byTooltip('Zeitleiste'));
    await tester.pump();
    expect(find.text('Kette für heute wählen'), findsOneWidget);
  });

  testWidgets('alle Tabs lassen sich öffnen', (tester) async {
    await starteApp(tester);
    await tester.tap(find.text('Kalender'));
    await tester.pumpAndSettle();
    expect(find.text('Wochenregel'), findsWidgets);
    expect(find.text('Messung nachtragen'), findsOneWidget);
    await tester.tap(find.text('Statistik').last);
    await tester.pumpAndSettle();
    expect(find.text('Keine Messungen im gewählten Zeitraum.'), findsOneWidget);
    await tester.tap(find.text('Ketten').last);
    await tester.pumpAndSettle();
    expect(find.text('Arbeitstag'), findsOneWidget);
    await tester.tap(find.text('Arbeitstag'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Heute läuft diese Kette'), findsOneWidget);
  });

  testWidgets('Drehen und Fenstergröße ändern behalten den Zustand der Tabs', (tester) async {
    await starteApp(tester);
    tester.view.physicalSize = const Size(800, 1280) * 3;
    await tester.pump();
    await tester.tap(find.text('Kalender'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nächster Monat'));
    await tester.pumpAndSettle();
    expect(find.text('Dezember 2026'), findsOneWidget);
    tester.view.physicalSize = const Size(1280, 800) * 3;
    await tester.pumpAndSettle();
    expect(find.text('Dezember 2026'), findsOneWidget);
  });

  testWidgets('Einstellungen über das Zahnrad', (tester) async {
    await starteApp(tester);
    await tester.tap(find.byTooltip('Einstellungen'));
    await tester.pumpAndSettle();
    expect(find.text('Tageswechsel'), findsOneWidget);
    expect(find.text('04:00'), findsOneWidget);
  });

  group('Messung bearbeiten', () {
    // Zwei Messungen mit Sekunden, dazwischen eine Lücke von 9:30.
    final a = Messung(
        id: 1, ereignisId: 1, start: DateTime(2026, 11, 6, 6, 0, 10), stopp: DateTime(2026, 11, 6, 6, 0, 50), tag: freitag);
    final b = Messung(
        id: 2, ereignisId: 2, start: DateTime(2026, 11, 6, 6, 10, 20), stopp: DateTime(2026, 11, 6, 6, 12), tag: freitag);
    Datenbestand daten() => beispielDaten().kopie(wochenregel: {}, messungen: {1: a, 2: b});

    Future<StoppDienst> kalender(WidgetTester tester) async {
      final dienst = await starteApp(tester, daten: daten());
      await tester.tap(find.text('Kalender'));
      await tester.pumpAndSettle();
      return dienst;
    }

    testWidgets('nur das Ereignis ändern lässt die Sekunden stehen', (tester) async {
      final dienst = await kalender(tester);
      await tester.dragUntilVisible(find.text('Aufstehen'), find.byType(ListView).first, const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aufstehen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aufstehen').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaffee').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final m = dienst.daten.messungen[1]!;
      expect((m.ereignisId, m.start, m.stopp), (4, a.start.toUtc(), a.stopp!.toUtc()));
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('Lücke nachtragen füllt genau die Lücke', (tester) async {
      final dienst = await kalender(tester);
      await tester.dragUntilVisible(find.text('+ nachtragen'), find.byType(ListView).first, const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ nachtragen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ereignis wählen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaffee').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final m = dienst.daten.messungen[3]!;
      expect((m.start, m.stopp), (a.stopp!.toUtc(), b.start.toUtc()));
      await tester.pump(const Duration(seconds: 6));
    });
  });

  testWidgets('erster Start: der große Knopf führt zur ersten Messung', (tester) async {
    final dienst = await starteApp(tester, daten: const Datenbestand());
    await tester.tap(find.text('Erste\nMessung'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Lesen');
    await tester.pump();
    await tester.tap(find.textContaining('als neues Ereignis anlegen'));
    await tester.pumpAndSettle();
    expect(dienst.daten.ereignisName(dienst.daten.laufendeMessung!.ereignisId), 'Lesen');
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('ohne Ketten: Ergebnis der letzten Messung, der Knopf misst weiter', (tester) async {
    final m = Messung(id: 1, ereignisId: 1, start: um(6, 0), stopp: um(6, 10), tag: freitag);
    await starteApp(tester, daten: beispielDaten().kopie(ketten: {}, wochenregel: {}, messungen: {1: m}));
    expect(find.text('Aufstehen: 10 Min'), findsOneWidget);
    expect(find.text('Nächste\nMessung'), findsOneWidget);
    await tester.tap(find.text('Neue Kette anlegen'));
    await tester.pumpAndSettle();
    expect(find.text('Neue Kette'), findsWidgets);
  });

  for (final (name, groesse, skala) in [
    ('kleines Handy, doppelte Schrift', const Size(360, 740), 2.0),
    ('Tablet', const Size(820, 1180), 1.0),
    ('Rechner, doppelte Schrift', const Size(1440, 900), 2.0),
  ]) {
    testWidgets('kein Überlauf: $name', (tester) async {
      await starteApp(tester);
      tester.view.physicalSize = groesse * 3;
      tester.platformDispatcher.textScaleFactorTestValue = skala;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final tab in ['Kalender', 'Statistik', 'Ketten', 'Heute']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab);
      }
    });
  }
}
