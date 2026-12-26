import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show Intl;
import 'package:stoppapp/abgleich/abgleicher.dart';
import 'package:stoppapp/data/datenbank.dart';
import 'package:stoppapp/domain/domain.dart';
import 'package:stoppapp/state/providers.dart';
import 'package:stoppapp/ui/app.dart';
import 'package:stoppapp/ui/web_start.dart';

import '../domain/hilfen.dart';
import '../plattform/hilfen_web.dart';
import 'testserver.dart';

class _Abgelaufen extends TestNetz {
  _Abgelaufen(super.server);
  bool abgelaufen = false;
  @override
  Future<Abholung> holen({required int seit}) async =>
      abgelaufen ? throw const AbgleichFehler(AbgleichProblem.anmelden) : await super.holen(seit: seit);
}

/// Anmeldungen auf dem Server. Meldet sich dieses Gerät ab, gilt auch [netz] als abgemeldet.
class _Geraete implements GeraeteNetz {
  _Geraete(this.netz);
  final _Abgelaufen netz;
  bool offline = false;
  final namen = {'k1': 'Handy', 'k2': 'Altes Tablet'};

  void _pruefen() {
    if (offline) throw const AbgleichFehler(AbgleichProblem.offline);
    if (netz.abgelaufen) throw const AbgleichFehler(AbgleichProblem.anmelden);
  }

  @override
  Future<List<AngemeldetesGeraet>> geraete() async {
    _pruefen();
    return [
      for (final e in namen.entries)
        AngemeldetesGeraet(
            kennung: e.key, name: e.value, angelegt: um(6, 0), zuletzt: um(7, 0).subtract(const Duration(days: 3)), dieses: e.key == 'k1'),
    ];
  }

  @override
  Future<void> abmelden(String kennung) async {
    _pruefen();
    namen.remove(kennung);
    if (kennung == 'k1') netz.abgelaufen = true;
  }

  @override
  Future<void> ueberallAbmelden() async {
    _pruefen();
    namen.clear();
    netz.abgelaufen = true;
  }
}

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'de_AT';
    await initializeDateFormatting('de_AT');
    // Die echten Schriften, sonst stimmen die Breiten nicht.
    for (final (familie, datei) in const [
      ('Bricolage Grotesque', 'BricolageGrotesque.ttf'),
      ('Atkinson Hyperlegible', 'AtkinsonHyperlegible-Regular.ttf'),
      ('IBM Plex Mono', 'IBMPlexMono-Medium.ttf'),
    ]) {
      final bytes = ByteData.sublistView(File('assets/fonts/$datei').readAsBytesSync());
      await (FontLoader(familie)..addFont(Future.value(bytes))).load();
    }
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Future<void> ruhe(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  StoppDienst dienstVon(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Hauptnavigation))).read(dienstProvider);

  FalscheUmgebung umgebung(AbgleichNetz? netz) =>
      FalscheUmgebung(() => StoppDatenbank(NativeDatabase.memory()))..abgleichNetz = netz;

  Future<void> einstellungen(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Einstellungen'));
    await tester.pumpAndSettle();
  }

  Future<void> ende(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await ruhe(tester);
  }

  testWidgets('ohne Abgleich gibt es den Bereich nicht, IDs bleiben fortlaufend', (tester) async {
    await tester.pumpWidget(WebStart(umgebung: umgebung(null), uhr: FesteUhr(um(7, 0))));
    await ruhe(tester);
    final d = dienstVon(tester)..ereignisAnlegen('Lesen');
    expect(d.daten.abgleich, isNull);
    expect(d.daten.ereignisse.keys, [1]);
    await einstellungen(tester);
    expect(find.text('Abgleich'), findsNothing);
    await ende(tester);
  });

  testWidgets('leeres Gerät holt beim Öffnen alles, abgelaufene Anmeldung stört nicht', (tester) async {
    final server = TestServer();
    // In echter Zeit angelegt, sonst wartet runAsync ewig auf die Testzeit.
    final a = (await tester.runAsync(() async {
      final a = StoppDienst(daten: abgleichEinschalten(beispielDaten()), uhr: FesteUhr(um(7, 0)))..tagesSicherstellen();
      await Abgleicher(dienst: a, netz: TestNetz(server)).abgleichen();
      return a;
    }))!;

    final netz = _Abgelaufen(server);
    final u = umgebung(netz);
    await tester.pumpWidget(WebStart(umgebung: u, uhr: FesteUhr(um(7, 0))));
    await ruhe(tester);
    final d = dienstVon(tester);
    expect(unterschiede(d.daten, a.daten), isEmpty);
    expect(find.text('Aufstehen'), findsWidgets);

    netz.abgelaufen = true;
    u.wiederDa!();
    await ruhe(tester);
    expect(find.textContaining('wieder anmelden'), findsOneWidget);
    d.starten();
    await ruhe(tester);
    expect(d.daten.laufendeMessung, isNotNull);
    await tester.tap(find.text('Anmelden'));
    await ruhe(tester);
    expect(u.angemeldet, 1);

    netz.abgelaufen = false;
    u.wiederDa!();
    await ruhe(tester);
    expect(find.textContaining('wieder anmelden'), findsNothing);
    await tester.runAsync(Abgleicher(dienst: a, netz: TestNetz(server)).abgleichen);
    expect(a.daten.laufendeMessung, isNotNull);

    await einstellungen(tester);
    expect(find.text('Abgleich'), findsOneWidget);
    expect(find.textContaining('Abgeglichen: gerade eben'), findsOneWidget);
    expect(find.text('Jetzt abgleichen'), findsOneWidget);
    await ende(tester);
  });

  testWidgets('anderes Konto: nichts vermischt, Entfernen fragt nach', (tester) async {
    final server = TestServer();
    final netz = TestNetz(server);
    final u = umgebung(netz);
    await tester.pumpWidget(WebStart(umgebung: u, uhr: FesteUhr(um(7, 0))));
    await ruhe(tester);
    final d = dienstVon(tester);
    netz.konto = 'andere@example.org';
    d.ereignisAnlegen('Geheim');
    final nummer = server.nummer;
    u.wiederDa!();
    await ruhe(tester);
    expect(server.nummer, nummer);
    expect(find.textContaining('Kein Abgleich'), findsOneWidget);
    await tester.tap(find.text('Ansehen'));
    await tester.pumpAndSettle();
    expect(find.textContaining('gehören zu einem anderen Zugangscode'), findsOneWidget);
    await tester.tap(find.text('Daten hier entfernen'));
    await tester.pumpAndSettle();
    expect(find.textContaining('noch nicht übertragen'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(d.daten.ereignisse, hasLength(1));
    await tester.tap(find.text('Daten hier entfernen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trotzdem entfernen'));
    await ruhe(tester);
    expect(d.daten.ereignisse, isEmpty);
    expect(d.daten.abgleich!.konto, 'andere@example.org');
    expect(server.saetze, isEmpty);
    await ende(tester);
  });

  Future<(StoppDienst, _Geraete, _Abgelaufen, TestServer)> mitGeraeten(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.resetPhysicalSize);
    final server = TestServer();
    final netz = _Abgelaufen(server);
    final geraete = _Geraete(netz);
    await tester.pumpWidget(WebStart(umgebung: umgebung(netz)..geraeteNetz = geraete, uhr: FesteUhr(um(7, 0))));
    await ruhe(tester);
    final d = dienstVon(tester)..ereignisAnlegen('Lesen');
    await tester.pump(const Duration(seconds: 2));
    await ruhe(tester);
    expect(server.saetze, hasLength(1));
    await einstellungen(tester);
    await ruhe(tester);
    return (d, geraete, netz, server);
  }

  testWidgets('Geräteliste: anderes Gerät abmelden', (tester) async {
    final (_, g, _, _) = await mitGeraeten(tester);
    expect(find.textContaining('Dieses Gerät'), findsOneWidget);
    expect(find.textContaining('Zuletzt benutzt: vor 3 Tagen'), findsOneWidget);
    await tester.tap(find.text('Abmelden').last);
    await tester.pumpAndSettle();
    expect(find.text('„Altes Tablet“ abmelden?'), findsOneWidget);
    await tester.tap(find.text('Abmelden').last);
    await ruhe(tester);
    expect(g.namen.keys, ['k1']);
    expect(find.textContaining('Altes Tablet'), findsNothing);
    await ende(tester);
  });

  testWidgets('dieses Gerät abmelden, Daten behalten', (tester) async {
    final (d, g, _, _) = await mitGeraeten(tester);
    await tester.tap(find.text('Abmelden').first);
    await ruhe(tester);
    expect(find.textContaining('noch nicht übertragen'), findsNothing);
    await tester.tap(find.text('Daten behalten'));
    await ruhe(tester);
    expect(g.namen.keys, ['k2']);
    expect(d.daten.ereignisse, hasLength(1));
    expect(find.textContaining('Anmeldung nötig'), findsOneWidget);
    expect(find.text('Angemeldete Geräte'), findsNothing);
    await ende(tester);
  });

  testWidgets('Abmelden bei kleinem Bildschirm und doppelter Schrift: Frage und Knöpfe erreichbar, Escape schließt', (tester) async {
    final (d, g, netz, _) = await mitGeraeten(tester);
    netz.offline = true;
    d.ereignisAnlegen('Yoga');
    await tester.tap(find.text('Überall abmelden'));
    tester.view.physicalSize = const Size(960, 1704);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await ruhe(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Überall abmelden?')).top, greaterThan(0));
    for (final t in ['Sollen die Daten auf diesem Gerät bleiben?', 'Daten behalten', 'Daten entfernen', 'Abbrechen']) {
      await tester.ensureVisible(find.text(t));
      await tester.pumpAndSettle();
      final r = tester.getRect(find.text(t));
      expect(r.left >= 0 && r.right <= 320 && r.top >= 0 && r.bottom <= 568, isTrue, reason: '$t: $r');
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Daten behalten'), findsNothing);
    expect(g.namen, hasLength(2));
    await ende(tester);
  });

  testWidgets('Geräteliste: War sie nicht erreichbar, kommt sie nach dem nächsten Abgleich', (tester) async {
    final (_, g, _, _) = await mitGeraeten(tester);
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    g.offline = true;
    await tester.tap(find.byTooltip('Einstellungen'));
    await ruhe(tester);
    expect(find.text('Die Liste ist gerade nicht erreichbar.'), findsOneWidget);
    g.offline = false;
    await tester.tap(find.text('Jetzt abgleichen'));
    await ruhe(tester);
    expect(find.text('Die Liste ist gerade nicht erreichbar.'), findsNothing);
    expect(find.text('Überall abmelden'), findsOneWidget);
    await ende(tester);
  });

  testWidgets('überall abmelden und Daten entfernen: Server behält alles, nach der Anmeldung ist es wieder da', (tester) async {
    final (d, g, netz, server) = await mitGeraeten(tester);
    await tester.tap(find.text('Überall abmelden'));
    await ruhe(tester);
    await tester.tap(find.text('Daten entfernen'));
    await ruhe(tester);
    expect(g.namen, isEmpty);
    expect(d.daten.ereignisse, isEmpty);
    expect(server.saetze, hasLength(1));
    netz.abgelaufen = false;
    await tester.tap(find.text('Anmelden').first);
    await ruhe(tester);
    expect(d.daten.ereignisse.values.single.name, 'Lesen');
    await ende(tester);
  });

  testWidgets('Abmelden ohne Netz: Warnung, nichts geht verloren', (tester) async {
    final (d, g, netz, _) = await mitGeraeten(tester);
    netz.offline = true;
    g.offline = true;
    d.ereignisAnlegen('Yoga');
    await tester.tap(find.text('Abmelden').first);
    await ruhe(tester);
    expect(find.textContaining('noch nicht übertragen'), findsWidgets);
    await tester.tap(find.text('Daten entfernen'));
    await ruhe(tester);
    expect(find.textContaining('Das Abmelden hat nicht geklappt'), findsOneWidget);
    expect(d.daten.ereignisse, hasLength(2));
    expect(g.namen, hasLength(2));
    await tester.pump(const Duration(seconds: 5));
    await ende(tester);
  });
}
