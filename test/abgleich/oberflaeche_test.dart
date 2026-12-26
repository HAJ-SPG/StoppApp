import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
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

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'de_AT';
    await initializeDateFormatting('de_AT');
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
    expect(find.textContaining('Angemeldet als person@example.org'), findsOneWidget);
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
    await einstellungen(tester);
    expect(find.textContaining('angemeldet ist jemand anderes'), findsOneWidget);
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
}
