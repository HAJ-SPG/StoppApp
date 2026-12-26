import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:stoppapp/domain/domain.dart';
import 'package:stoppapp/state/providers.dart';
import 'package:stoppapp/ui/app.dart';
import 'package:stoppapp/ui/band.dart';

import 'domain/hilfen.dart';

/// Abläufe in der Oberfläche, die in den Prüfrunden fehlerhaft waren.
void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'de_AT';
    await initializeDateFormatting('de_AT');
  });
  late FesteUhr uhr;

  Future<StoppDienst> starteApp(WidgetTester t, {Datenbestand? daten}) async {
    t.view.physicalSize = const Size(1500, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final (d, u, _) = dienstMitUhr(daten: daten);
    uhr = u;
    await t.pumpWidget(ProviderScope(overrides: [dienstProvider.overrideWithValue(d)], child: const StoppApp()));
    await t.pump();
    return d;
  }

  Future<void> tippe(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('Statistik „Frei“ beginnt mit dem laufenden Jahr', (t) async {
    await starteApp(t);
    await tippe(t, find.text('Statistik').last);
    await tippe(t, find.text('Frei'));
    await tippe(t, find.byType(CloseButton).last);
    expect(find.text('1. 1. 2026 – 31. 12. 2026'), findsOneWidget);
  });

  testWidgets('ein Hinweis mit „Rückgängig“ verschwindet mit der nächsten Aktion', (t) async {
    await starteApp(t);
    await tippe(t, find.text('Überspringen'));
    expect(find.text('Rückgängig'), findsOneWidget);
    await tippe(t, find.text('Start'));
    expect(find.text('Rückgängig'), findsNothing);
  });

  testWidgets('Kalender und Statistik gehen mit dem Tageswechsel mit', (t) async {
    await starteApp(t);
    await tippe(t, find.text('Statistik').last);
    await tippe(t, find.text('Kalender'));
    expect(find.textContaining('6. November'), findsOneWidget);
    uhr.stellen(um(9, 0, tag: freitag.plusTage(3)));
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    expect(find.textContaining('9. November'), findsOneWidget);
    await tippe(t, find.text('Statistik').last);
    expect(find.textContaining('KW 46'), findsOneWidget);
  });

  testWidgets('ein Kettenfilter ohne Messungen bleibt sichtbar', (t) async {
    Messung m(int id, String k) => Messung(
        id: id, ereignisId: id, start: um(5, id * 10), stopp: um(5, id * 10 + 5), tag: freitag, ketteName: k);
    final d = await starteApp(t, daten: beispielDaten().kopie(messungen: {1: m(1, 'Alt'), 2: m(2, 'Neu')}));
    await tippe(t, find.text('Statistik').last);
    await tippe(t, find.text('Alle Ketten'));
    await tippe(t, find.text('Alt').last);
    d.messungLoeschen(1);
    await t.pumpAndSettle();
    expect(t.widget<DropdownButton<String?>>(find.byType(DropdownButton<String?>)).value, 'Alt');
  });

  testWidgets('Einschieben erklärt ein archiviertes Ereignis', (t) async {
    final b = beispielDaten();
    await starteApp(t,
        daten: b.kopie(ereignisse: {...b.ereignisse, 5: const Ereignis(id: 5, name: 'Yoga', archiviert: true)}));
    await tippe(t, find.text('Einschieben'));
    await t.enterText(find.byType(TextField), 'yoga');
    await t.pumpAndSettle();
    expect(find.textContaining('„Yoga“ ist archiviert'), findsOneWidget);
  });

  testWidgets('neues Ereignis im Messungs-Sheet entsteht erst beim Speichern', (t) async {
    final d = await starteApp(t);
    await tippe(t, find.text('Kalender'));
    for (final knopf in ['Abbrechen', 'Speichern']) {
      await tippe(t, find.text('Messung nachtragen'));
      await tippe(t, find.text('Ereignis wählen'));
      await t.enterText(find.byType(TextField), 'Yoga');
      await t.pumpAndSettle();
      await tippe(t, find.textContaining('als neues Ereignis'));
      expect(find.text('Yoga'), findsOneWidget);
      await tippe(t, find.text(knopf));
      expect(d.daten.ereignisse.length, knopf == 'Speichern' ? 5 : 4);
    }
    await tippe(t, find.text('Rückgängig'));
    expect(d.daten.ereignisse.length, 4);
    expect(d.daten.messungen, isEmpty);
  });

  testWidgets('Von–bis: „Leeren“ vergisst auch den ersten Tag', (t) async {
    await starteApp(t);
    await tippe(t, find.text('Kalender'));
    await tippe(t, find.text('Von–bis'));
    await tippe(t, find.text('10').first);
    await tippe(t, find.text('Leeren'));
    expect(find.text('Tippe den ersten Tag an.'), findsOneWidget);
    await tippe(t, find.text('20').first);
    expect(find.text('1 Tag'), findsOneWidget);
  });

  testWidgets('Hochwischen führt auch auf kleinen Handys zur Zeitleiste', (t) async {
    await starteApp(t);
    for (final g in const [Size(360, 560), Size(412, 900)]) {
      t.view.physicalSize = g * 3;
      await t.pumpAndSettle();
      await t.fling(find.text('Aufstehen'), const Offset(0, -350), 1500);
      await t.pumpAndSettle();
      expect(find.text('Zeitleiste'), findsOneWidget, reason: '$g');
      await tippe(t, find.byTooltip('Fokus'));
    }
  });

  testWidgets('Schritte lassen sich ohne Ziehen verschieben', (t) async {
    final d = await starteApp(t);
    await tippe(t, find.text('Ketten').last);
    await tippe(t, find.text('Arbeitstag'));
    await tippe(t, find.bySemanticsLabel(RegExp('Schritt 2, .*verschieben')));
    await tippe(t, find.text('Nach oben'));
    expect(d.daten.ketten[1]!.schritte, [2, 1, 3]);
  });

  testWidgets('Eingabetaste legt den neuen Namen an, bei mehreren Treffern nicht', (t) async {
    final d = await starteApp(t);
    await tippe(t, find.text('Einschieben'));
    await t.enterText(find.byType(TextField), 'a');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(d.daten.laufendeMessung, isNull);
    await t.enterText(find.byType(TextField), 'Yoga');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(d.daten.ereignisName(d.daten.laufendeMessung!.ereignisId), 'Yoga');
  });

  testWidgets('Sheets und große Namen passen bei 200 % Schrift', (t) async {
    await starteApp(t);
    t.view.physicalSize = const Size(360, 740) * 3;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    await tippe(t, find.text('Kalender'));
    await tippe(t, find.text('Wochenregel').first);
    expect(t.takeException(), isNull);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await tippe(t, find.text('Ketten').last);
    await tippe(t, find.text('Ereignisse'));
    await tippe(t, find.text('Aufstehen'));
    expect(t.takeException(), isNull);
  });

  testWidgets('Diagramme nennen Screenreadern ihre Werte', (t) async {
    final m = Messung(id: 1, ereignisId: 1, start: um(6, 0), stopp: um(6, 20), tag: freitag);
    await starteApp(t, daten: beispielDaten().kopie(messungen: {1: m}));
    await tippe(t, find.text('Statistik').last);
    await tippe(t, find.text('Aufstehen'));
    expect(find.bySemanticsLabel(RegExp('Fr Ø 20 Min')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('frühestens 06:00')), findsOneWidget);
  });

  group('Doppelklick', () {
    testWidgets('auf „Stopp“ startet nicht den nächsten Schritt', (t) async {
      final d = await starteApp(t);
      await tippe(t, find.text('Start'));
      uhr.vor(const Duration(minutes: 5));
      await t.pump();
      await tippe(t, find.text('Stopp'));
      uhr.vor(const Duration(milliseconds: 200));
      await tippe(t, find.text('Start'));
      expect(d.daten.laufendeMessung, isNull);
      uhr.vor(const Duration(milliseconds: 400));
      await tippe(t, find.text('Start'));
      expect(d.daten.laufendeMessung, isNotNull);
    });

    testWidgets('auf „Stopp“ nach dem Tageswechsel startet nichts', (t) async {
      final d = await starteApp(t);
      uhr.stellen(um(3, 55, tag: freitag.plusTage(1)));
      await tippe(t, find.text('Start'));
      uhr.stellen(um(4, 1, tag: freitag.plusTage(1)));
      await t.pump(const Duration(minutes: 1));
      await tippe(t, find.text('Stopp'));
      final ort = t.getCenter(find.byType(Messgeraet));
      uhr.vor(const Duration(milliseconds: 150));
      await t.tapAt(ort);
      await t.pumpAndSettle();
      expect(d.daten.laufendeMessung, isNull);
      expect(d.daten.messungen.length, 1);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('auf „Überspringen“ überspringt nur einen Schritt', (t) async {
      final d = await starteApp(t);
      final ort = t.getCenter(find.text('Überspringen'));
      int uebersprungen() => d.heuteZustand.schritte.where((s) => s.status == SchrittStatus.uebersprungen).length;
      await t.tapAt(ort);
      for (final ms in [150, 250]) {
        uhr.vor(Duration(milliseconds: ms));
        await t.pump(Duration(milliseconds: ms));
        await t.tapAt(ort);
        await t.pump();
        expect(uebersprungen(), 1);
      }
      uhr.vor(const Duration(seconds: 1));
      await t.pumpAndSettle();
      await t.tapAt(ort);
      await t.pumpAndSettle();
      expect(uebersprungen(), 2);
    });

    testWidgets('gehaltene Eingabe- oder Leertaste schaltet nur einmal', (t) async {
      for (final taste in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
        await t.pumpWidget(const SizedBox());
        final d = await starteApp(t);
        await t.pumpAndSettle();
        await t.sendKeyDownEvent(taste);
        for (var i = 0; i < 5; i++) {
          uhr.vor(const Duration(seconds: 1));
          await t.sendKeyRepeatEvent(taste);
          await t.pump(const Duration(milliseconds: 100));
        }
        await t.sendKeyUpEvent(taste);
        expect(d.daten.messungen.length, 1);
        expect(d.daten.laufendeMessung, isNotNull);
      }
    });

    testWidgets('auf × entfernt nur einen Schritt', (t) async {
      final d = await starteApp(t);
      await tippe(t, find.text('Ketten').last);
      final k = d.daten.kettenSortiert.first;
      await tippe(t, find.text(k.name).first);
      final ort = t.getCenter(find.byIcon(Icons.close).first);
      await t.tapAt(ort);
      await t.pump(const Duration(milliseconds: 120));
      await t.tapAt(ort);
      await t.pumpAndSettle();
      expect(d.daten.ketten[k.id]!.schritte.length, k.schritte.length - 1);
      await t.tapAt(ort);
      await t.pumpAndSettle();
      expect(d.daten.ketten[k.id]!.schritte.length, k.schritte.length - 2);
    });

    testWidgets('schließt ein gerade geöffnetes Sheet nicht', (t) async {
      await starteApp(t);
      final ort = t.getCenter(find.text('Einschieben'));
      await t.tapAt(ort);
      await t.pump(const Duration(milliseconds: 120));
      await t.tapAt(const Offset(20, 20));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });
  });

  testWidgets('ein abgelehnter Name lässt das Formular mit der Eingabe offen', (t) async {
    final d = await starteApp(t);
    await tippe(t, find.text('Ketten').last);
    await tippe(t, find.text('Neue Kette'));
    final name = d.daten.kettenSortiert.first.name;
    await t.enterText(find.byType(TextField), name);
    await tippe(t, find.text('Speichern'));
    expect(find.textContaining('gibt es schon'), findsOneWidget);
    expect(find.widgetWithText(TextField, name), findsOneWidget);
    expect(t.takeAnnouncements().map((a) => a.message), contains(contains('gibt es schon')));
    expect(FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<TextField>(), isNotNull);
    await t.enterText(find.byType(TextField), 'Ganz neu');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(d.daten.kettenSortiert.map((k) => k.name), contains('Ganz neu'));
    await tippe(t, find.byTooltip('Zurück'));

    await tippe(t, find.text('Ereignisse'));
    await tippe(t, find.text('Neues Ereignis'));
    await tippe(t, find.text('Anlegen'));
    expect(find.text('Der Name darf nicht leer sein.'), findsOneWidget);
  });

  testWidgets('gehaltene Eingabetaste schickt das leere Formular nicht ab', (t) async {
    await starteApp(t);
    await tippe(t, find.text('Ketten').last);
    await tippe(t, find.text('Neue Kette'));
    await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(find.text('Der Name darf nicht leer sein.'), findsNothing);
    await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(find.text('Der Name darf nicht leer sein.'), findsOneWidget);
  });

  testWidgets('Fenster unter einem Sheet vergrößern: Der Fokus bleibt im Sheet', (t) async {
    final d = await starteApp(t);
    await tippe(t, find.byTooltip('Zeitleiste'));
    await tippe(t, find.text('Einschieben'));
    t.view.physicalSize = const Size(3600, 2700);
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(d.daten.laufendeMessung, isNull);
    expect(FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<TextField>(), isNotNull);
  });

  testWidgets('ein Tooltip bleibt nach dem Tabwechsel nicht stehen', (t) async {
    await starteApp(t);
    final maus = await t.createGesture(kind: PointerDeviceKind.mouse);
    await maus.addPointer(location: Offset.zero);
    addTearDown(maus.removePointer);
    await maus.moveTo(t.getCenter(find.byTooltip('Einstellungen')));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Einstellungen'), findsOneWidget);
    final kalender = t.getCenter(find.text('Kalender'));
    await maus.moveTo(kalender);
    await maus.down(kalender);
    await maus.up();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Einstellungen', skipOffstage: false), findsNothing);
    await t.pumpAndSettle(const Duration(seconds: 2));
  });

  testWidgets('zwei Tipps auf „+“ im Widget stapeln keine Sheets', (t) async {
    late MockStreamHandlerEventSink tipps;
    final boten = t.binding.defaultBinaryMessenger;
    const kanal = EventChannel('home_widget/updates');
    const methoden = MethodChannel('home_widget');
    boten.setMockMethodCallHandler(methoden, (_) async => null);
    boten.setMockStreamHandler(kanal, MockStreamHandler.inline(onListen: (_, s) {
      tipps = s;
    }));
    addTearDown(() {
      boten.setMockMethodCallHandler(methoden, null);
      boten.setMockStreamHandler(kanal, null);
    });
    await starteApp(t);
    await t.pumpAndSettle();
    tipps.success('stoppapp://einschieben');
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    tipps.success('stoppapp://einschieben');
    await t.pumpAndSettle();
    expect(find.byType(TextField, skipOffstage: false), findsOneWidget);
  });

  testWidgets('Kettentitel: Überschrift und Knopf sind für Screenreader getrennt', (t) async {
    final d = await starteApp(t);
    await tippe(t, find.text('Ketten').last);
    final name = d.daten.kettenSortiert.first.name;
    await tippe(t, find.text(name).first);
    expect(t.getSemantics(find.text(name)), isSemantics(label: name, isHeader: true, isButton: false));
    await tippe(t, find.byTooltip('Name und Farbe ändern'));
    expect(find.widgetWithText(TextField, name), findsOneWidget);
  });
}
