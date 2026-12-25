import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:stoppapp/domain/domain.dart';
import 'package:stoppapp/state/providers.dart';
import 'package:stoppapp/ui/app.dart';
import 'package:stoppapp/ui/band.dart';

import 'domain/hilfen.dart';

/// Ungewöhnliche Fenster und große Schrift, mit den echten Schriften der App.
void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'de_AT';
    await initializeDateFormatting('de_AT');
    for (final (familie, datei) in const [
      ('Bricolage Grotesque', 'BricolageGrotesque.ttf'),
      ('Atkinson Hyperlegible', 'AtkinsonHyperlegible-Regular.ttf'),
      ('IBM Plex Mono', 'IBMPlexMono-Medium.ttf'),
    ]) {
      final bytes = ByteData.sublistView(File('assets/fonts/$datei').readAsBytesSync());
      await (FontLoader(familie)..addFont(Future.value(bytes))).load();
    }
  });

  Future<StoppDienst> starteApp(WidgetTester t, Size groesse, {double schrift = 1, double kerbe = 0}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    t.view.padding = FakeViewPadding(top: kerbe);
    t.view.viewPadding = FakeViewPadding(top: kerbe);
    t.platformDispatcher.textScaleFactorTestValue = schrift;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final (d, _, _) = dienst();
    await t.pumpWidget(ProviderScope(overrides: [dienstProvider.overrideWithValue(d)], child: const StoppApp()));
    await t.pumpAndSettle();
    return d;
  }

  Future<void> tippe(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  for (final hoehe in [300.0, 330.0, 369.0]) {
    testWidgets('Navigation links bei ${hoehe.round()} px Höhe', (t) async {
      await starteApp(t, Size(915, hoehe));
      expect(find.text('Ketten').hitTestable(), findsOneWidget);
      await tippe(t, find.text('Ketten'));
      expect(find.text('Ketten').hitTestable(), findsAtLeast(2), reason: 'auch der Seitentitel');
    });
  }

  for (final breite in [700.0, 760.0, 839.0, 840.0, 900.0]) {
    testWidgets('Knopf und Zeitleiste nebeneinander bei ${breite.round()} px Breite', (t) async {
      await starteApp(t, Size(breite, 900));
      expect(find.byTooltip('Zeitleiste'), findsNothing);
      expect(find.text('Zeitleiste'), findsOneWidget);
      await tippe(t, find.text('Kalender'));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Querformat: Der Startknopf ist ganz zu sehen', (t) async {
    final d = await starteApp(t, const Size(740, 360));
    expect(t.getRect(find.text('Start')).bottom, lessThan(290));
    await tippe(t, find.text('Start'));
    expect(d.daten.laufendeMessung, isNotNull);
  });

  testWidgets('hohe Sheets lassen Platz unter der Statusleiste und haben einen Schließen-Knopf', (t) async {
    await starteApp(t, const Size(375, 667), schrift: 2, kerbe: 47);
    await tippe(t, find.text('Kalender'));
    await tippe(t, find.text('Wochenregel').first);
    expect(t.getTopLeft(find.byTooltip('Schließen')).dy, greaterThan(47));
    await tippe(t, find.byTooltip('Schließen'));
    expect(find.text('Speichern'), findsNothing);
  });

  testWidgets('große Schrift: Zeitleiste bricht Namen nicht im Wort um', (t) async {
    await starteApp(t, const Size(360, 740), schrift: 2);
    await tippe(t, find.byTooltip('Zeitleiste'));
    final name = t.renderObject<RenderParagraph>(
        find.descendant(of: find.text('Zähneputzen').first, matching: find.byType(RichText)));
    final zeilen = name.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 11));
    expect({for (final b in zeilen) b.top}, hasLength(1));
  });

  testWidgets('Zeitleiste im flachen Fenster mit großer Schrift läuft nicht über', (t) async {
    await starteApp(t, const Size(740, 360), schrift: 2);
    await tippe(t, find.byTooltip('Zeitleiste'));
    expect(t.takeException(), isNull);
  });

  testWidgets('Der Hinweis verdeckt weder Aktionsleiste noch Startknopf', (t) async {
    final d = await starteApp(t, const Size(390, 844));
    await tippe(t, find.byTooltip('Zeitleiste'));
    await tippe(t, find.text('Überspringen'));
    expect(find.text('Rückgängig'), findsOneWidget);
    await tippe(t, find.text('Start'));
    expect(d.daten.laufendeMessung, isNotNull);

    await tippe(t, find.text('Kalender'));
    await tippe(t, find.text('Auswählen'));
    await tippe(t, find.text('12'));
    await tippe(t, find.text('Kette …'));
    await tippe(t, find.text('Wochenende').last);
    expect(find.text('Rückgängig'), findsOneWidget);
    await tippe(t, find.text('13'));
    await tippe(t, find.text('Kette …'));
    expect(find.text('Keine Kette'), findsOneWidget);
  });

  testWidgets('verdeckte Tabs zeichnen nicht weiter', (t) async {
    await starteApp(t, const Size(390, 844));
    await tippe(t, find.text('Start'));
    await tippe(t, find.text('Ketten'));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(milliseconds: 50));
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('ein älterer Hinweis weicht einer Leiste, die erst danach erscheint', (t) async {
    final d = await starteApp(t, const Size(390, 844));
    await tippe(t, find.text('Überspringen'));
    await tippe(t, find.byTooltip('Zeitleiste'));
    await tippe(t, find.text('Start'));
    expect(d.daten.laufendeMessung, isNotNull);
  });

  testWidgets('zurück auf „Heute“ stimmt die Zeit sofort', (t) async {
    final d = await starteApp(t, const Size(390, 844));
    await tippe(t, find.text('Start'));
    await tippe(t, find.text('Statistik'));
    (d.uhr as FesteUhr).vor(const Duration(minutes: 30));
    await t.tap(find.text('Heute'));
    await t.pump();
    expect(find.text('30:00'), findsOneWidget);
    await t.pumpAndSettle();
  });

  testWidgets('Tab geht erst durch den Inhalt, dann in die Navigation, und rollt mit', (t) async {
    await starteApp(t, const Size(390, 600));
    await tippe(t, find.text('Kalender'));
    final navi = <bool>[];
    for (var i = 0; i < 120; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      final fokus = FocusManager.instance.primaryFocus!;
      navi.add(fokus.context!.findAncestorWidgetOfExactType<SkalenNavigation>() != null);
      expect(fokus.rect.center.dy, inInclusiveRange(0, 600), reason: 'Schritt $i');
    }
    final erste = navi.indexOf(true);
    expect(navi.sublist(erste, erste + 4), everyElement(isTrue));
    expect(navi.sublist(erste + 4, erste + 30), everyElement(isFalse));
  });

  testWidgets('Hinweisstreifen lässt bei großer Schrift Platz für den Startknopf', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final d = StoppDienst(daten: beispielDaten(), uhr: FesteUhr(um(7, 0)), speicher: _Scheitert());
    await t.pumpWidget(ProviderScope(overrides: [dienstProvider.overrideWithValue(d)], child: const StoppApp()));
    d.tagesSicherstellen();
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Erneut speichern')).bottom, lessThan(260));
  });
}

class _Scheitert implements Speicher {
  @override
  Future<Datenbestand> laden() async => const Datenbestand();
  @override
  Future<void> speichern(Datenbestand alt, Datenbestand neu) async => throw StateError('voll');
}
