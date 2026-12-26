import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show Intl;
import 'package:stoppapp/data/datenbank.dart';
import 'package:stoppapp/data/drift_speicher.dart';
import 'package:stoppapp/domain/domain.dart';
import 'package:stoppapp/plattform/umgebung.dart';
import 'package:stoppapp/state/providers.dart';
import 'package:stoppapp/ui/app.dart';
import 'package:stoppapp/ui/einstellungen_screen.dart';
import 'package:stoppapp/ui/theme.dart';
import 'package:stoppapp/ui/web_start.dart';

import '../domain/hilfen.dart';
import 'hilfen_web.dart';

void main() {
  late Directory ordner;
  setUpAll(() async {
    Intl.defaultLocale = 'de_AT';
    await initializeDateFormatting('de_AT');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  setUp(() => ordner = Directory.systemTemp.createTempSync('stoppapp'));
  tearDown(() => ordner.deleteSync(recursive: true));

  StoppDatenbank datei() => StoppDatenbank(NativeDatabase(File('${ordner.path}/db.sqlite')));

  /// Lässt echte Datenbankarbeit und Neuzeichnen abwechselnd laufen.
  Future<void> ruhe(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> vorbereiten(WidgetTester tester) => tester.runAsync(() async {
        final db = datei();
        await DriftSpeicher(db).speichern(const Datenbestand(), beispielDaten());
        await db.close();
      });

  Widget zweiTabs(FalscheUmgebung a, FalscheUmgebung b, Uhr uhr) => Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: [
          Expanded(child: WebStart(key: const Key('a'), umgebung: a, uhr: uhr)),
          Expanded(child: WebStart(key: const Key('b'), umgebung: b, uhr: uhr)),
        ]),
      );
  Finder inTab(String t, Finder f) => find.descendant(of: find.byKey(Key(t)), matching: f);
  StoppDienst dienstVon(WidgetTester tester, String t) =>
      ProviderScope.containerOf(tester.element(inTab(t, find.byType(Hauptnavigation)))).read(dienstProvider);

  testWidgets('zweiter Tab ist gesperrt und übernimmt mit allen Daten', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await vorbereiten(tester);
    final sperre = GemeinsameSperre();
    final a = FalscheUmgebung(datei, gemeinsam: sperre);
    final b = FalscheUmgebung(datei, gemeinsam: sperre);
    await tester.pumpWidget(zweiTabs(a, b, FesteUhr(um(7, 0))));
    await ruhe(tester);
    expect(inTab('a', find.byType(Hauptnavigation)), findsOneWidget);
    expect(inTab('b', find.text('Schon woanders offen')), findsOneWidget);

    dienstVon(tester, 'a').starten();
    await tester.tap(find.text('Hier weitermachen'));
    await ruhe(tester);
    expect(inTab('b', find.byType(Hauptnavigation)), findsOneWidget);
    expect(inTab('a', find.text('Schon woanders offen')), findsOneWidget);
    expect(dienstVon(tester, 'b').daten.laufendeMessung, isNotNull);
    expect(a.dauerhaftGefragt, 1);
    await tester.pumpWidget(const SizedBox());
    await ruhe(tester);
  });

  testWidgets('ein eingefrorener Tab schreibt nach dem Verlust nichts mehr', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await vorbereiten(tester);
    final sperre = GemeinsameSperre();
    final a = FalscheUmgebung(datei, gemeinsam: sperre);
    final b = FalscheUmgebung(datei, gemeinsam: sperre);
    await tester.pumpWidget(zweiTabs(a, b, FesteUhr(um(7, 0))));
    await ruhe(tester);
    final alt = dienstVon(tester, 'a');
    a.sperre.eingefroren = true;
    await tester.tap(find.text('Hier weitermachen'));
    await ruhe(tester);
    final vorher = alt.daten;
    alt.starten();
    expect(alt.daten, same(vorher));
    expect(dienstVon(tester, 'b').daten.laufendeMessung, isNull);
    await tester.pumpWidget(const SizedBox());
    await ruhe(tester);
  });

  testWidgets('wird der andere Tab geschlossen, geht es von selbst weiter', (tester) async {
    await vorbereiten(tester);
    final sperre = GemeinsameSperre();
    final fremd = FalscheSperre(sperre);
    await fremd.versuchen();
    await tester.pumpWidget(WebStart(umgebung: FalscheUmgebung(datei, gemeinsam: sperre), uhr: FesteUhr(um(7, 0))));
    await ruhe(tester);
    expect(find.text('Schon woanders offen'), findsOneWidget);
    fremd.freigeben();
    await ruhe(tester);
    expect(find.byType(Hauptnavigation), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await ruhe(tester);
  });

  testWidgets('Datenbankfehler: Meldung und erneuter Versuch', (tester) async {
    var versuche = 0;
    final u = FalscheUmgebung(() {
      if (versuche++ == 0) throw StateError('kaputt');
      return datei();
    });
    await tester.pumpWidget(WebStart(umgebung: u, uhr: FesteUhr(um(7, 0))));
    await ruhe(tester);
    expect(find.text('Daten nicht erreichbar'), findsOneWidget);
    await tester.tap(find.text('Erneut versuchen'));
    await ruhe(tester);
    expect(find.byType(Hauptnavigation), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await ruhe(tester);
  });

  testWidgets('Hinweise: nicht dauerhaft, neue Version', (tester) async {
    final (dienst, _, _) = dienstMitUhr();
    final u = FalscheUmgebung.leer();
    Future<void> zeigen(bool dauerhaft) => tester.pumpWidget(ProviderScope(
          key: ValueKey(dauerhaft),
          overrides: [
            dienstProvider.overrideWithValue(dienst),
            webUmgebungProvider.overrideWithValue(u),
            datenDauerhaftProvider.overrideWithValue(dauerhaft),
          ],
          child: const StoppApp(),
        ));
    await zeigen(false);
    expect(find.textContaining('speichert nichts dauerhaft'), findsOneWidget);
    await zeigen(true);
    expect(find.text('Neu laden'), findsNothing);
    u.neueVersion.value = true;
    await tester.pump();
    await tester.tap(find.text('Neu laden'));
    await tester.pump();
    expect(u.geladen, 1);
  });

  testWidgets('App installieren: Knopf, Anleitung, installiert', (tester) async {
    final u = FalscheUmgebung.leer();
    await tester.pumpWidget(MaterialApp(
      theme: stoppTheme(Brightness.light),
      home: Scaffold(body: AppInstallieren(web: u)),
    ));
    expect(find.textContaining('Chrome oder Edge'), findsOneWidget);
    u.installWeg.value = InstallWeg.iphone;
    await tester.pump();
    expect(find.textContaining('Zum Home-Bildschirm'), findsOneWidget);
    u.installWeg.value = InstallWeg.knopf;
    await tester.pump();
    await tester.tap(find.text('Installieren'));
    expect(u.installiert, 1);
    u.installWeg.value = InstallWeg.installiert;
    await tester.pump();
    expect(find.text('App installieren'), findsNothing);
  });
}
