import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/abgleich/abgleicher.dart';
import 'package:stoppapp/domain/domain.dart';

import '../domain/hilfen.dart';
import 'testserver.dart';

void main() {
  late TestServer server;
  late FesteUhr uhr;
  setUp(() {
    server = TestServer();
    uhr = FesteUhr(um(7, 0));
  });

  (StoppDienst, Abgleicher, TestNetz, List<String>) geraet([Datenbestand daten = const Datenbestand()]) {
    final d = StoppDienst(daten: abgleichEinschalten(daten), uhr: uhr)..tagesSicherstellen();
    final netz = TestNetz(server);
    final hinweise = <String>[];
    return (d, Abgleicher(dienst: d, netz: netz, beiHinweis: hinweise.addAll), netz, hinweise);
  }

  void gleich(StoppDienst a, StoppDienst b) {
    expect([for (final s in unterschiede(a.daten, b.daten)) s.toJson()], isEmpty);
    expect(verstoesse(a.daten), isEmpty);
  }

  test('leeres Gerät holt alles', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    await sa.abgleichen();
    final (b, sb, _, _) = geraet();
    await sb.abgleichen();
    gleich(a, b);
    expect(b.daten.ketten.values.map((k) => k.name), containsAll(['Arbeitstag', 'Wochenende']));
  });

  test('zwei gefüllte Geräte: nichts doppelt, nichts verloren', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    a.starten();
    uhr.vor(const Duration(minutes: 3));
    a.stoppen();
    final (b, sb, _, _) = geraet(beispielDaten());
    uhr.vor(const Duration(minutes: 3));
    b.einschiebenNeu('Yoga');
    uhr.vor(const Duration(minutes: 3));
    b.stoppen();
    await sa.abgleichen();
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    expect(a.daten.ereignisse, hasLength(5));
    expect(a.daten.ketten, hasLength(2));
    expect(a.daten.messungen, hasLength(2));
    expect(a.heuteZustand.erledigt, 1);
  });

  test('gleicher Kettenname, andere Schritte: beide bleiben', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet(beispielDaten());
    b.schrittEntfernen(b.daten.kettenSortiert.first.id, 0);
    await sa.abgleichen();
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    expect(a.daten.ketten.values.map((k) => k.name).toSet(), {'Arbeitstag', 'Arbeitstag (2)', 'Wochenende'});
  });

  test('auf einem Gerät starten, auf dem anderen stoppen', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    a.starten();
    await sa.abgleichen();
    await sb.abgleichen();
    expect(b.daten.laufendeMessung, isNotNull);
    uhr.vor(const Duration(minutes: 5));
    b.stoppen();
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    expect(a.daten.laufendeMessung, isNull);
    expect(a.daten.messungen.values.single.dauer(uhr.jetzt()), const Duration(minutes: 5));
  });

  test('beide stoppen dieselbe Messung: Es gilt der frühere Stopp', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    a.starten();
    await sa.abgleichen();
    await sb.abgleichen();
    uhr.vor(const Duration(minutes: 5));
    b.stoppen();
    await sb.abgleichen();
    uhr.vor(const Duration(minutes: 5));
    a.stoppen();
    await sa.abgleichen();
    gleich(a, b);
    expect(a.daten.messungen.values.single.dauer(uhr.jetzt()), const Duration(minutes: 5));
  });

  test('auf beiden läuft etwas: Die ältere endet beim Start der neueren, mit Hinweis', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, hinweise) = geraet();
    await sa.abgleichen();
    await sb.abgleichen();
    a.starten();
    uhr.vor(const Duration(minutes: 5));
    b.einschiebenNeu('Yoga');
    await sa.abgleichen();
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    expect(a.daten.messungen, hasLength(2));
    expect(a.daten.ereignisName(a.daten.laufendeMessung!.ereignisId), 'Yoga');
    expect(hinweise.single, contains('„Aufstehen“ wurde um 07:05 gestoppt'));
  });

  test('Überschneidung: Die frühere endet, wo die spätere beginnt', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, hinweise) = geraet();
    await sa.abgleichen();
    await sb.abgleichen();
    uhr.stellen(um(10, 0));
    a.messungNachtragen(tag: freitag, ereignisId: a.daten.aktiveEreignisse[2].id, start: um(8, 0), stopp: um(8, 30));
    b.messungNachtragen(tag: freitag, ereignisId: b.daten.aktiveEreignisse[2].id, start: um(8, 10), stopp: um(8, 20));
    await sa.abgleichen();
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    final m = a.daten.messungenAm(freitag);
    expect([for (final x in m) (formatUhrzeit(x.start), formatUhrzeit(x.stopp!))], [('08:00', '08:10'), ('08:10', '08:20')]);
    expect(hinweise, hasLength(1));
  });

  test('Löschen überträgt sich, Ändern schlägt Löschen', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    for (var i = 0; i < 2; i++) {
      a.starten();
      uhr.vor(const Duration(minutes: 5));
      a.stoppen();
    }
    await sa.abgleichen();
    await sb.abgleichen();
    final [m1, m2] = a.daten.messungenAm(freitag);
    a.messungLoeschen(m1.id);
    a.messungLoeschen(m2.id);
    b.messungBearbeiten(id: m2.id, ereignisId: m2.ereignisId, start: m2.start, stopp: m2.stopp!.subtract(const Duration(minutes: 1)));
    await sa.abgleichen();
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    expect(a.daten.messungen.keys, [m2.id]);
  });

  test('Rückgängig nach dem Abgleich nimmt nur die eigene Änderung zurück', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    await sa.abgleichen();
    await sb.abgleichen();
    b.ereignisAnlegen('Yoga');
    await sb.abgleichen();
    final kette = a.daten.kettenSortiert.last.id;
    final loeschen = a.ketteLoeschen(kette);
    await sa.abgleichen();
    await sb.abgleichen();
    expect(b.daten.ketten, hasLength(1));
    expect(a.kannRueckgaengig(loeschen), isTrue);
    expect(a.rueckgaengig(loeschen), isTrue);
    expect(a.daten.ereignisse.values.map((e) => e.name), contains('Yoga'));
    await sa.abgleichen();
    await sb.abgleichen();
    gleich(a, b);
    expect(b.daten.ketten[kette]?.name, 'Wochenende');
    expect(b.daten.wochenregel[6], kette);
  });

  test('Rückgängig verfällt, wenn der Abgleich denselben Datensatz geändert hat', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    a.starten();
    await sa.abgleichen();
    await sb.abgleichen();
    final x = a.begonnenVor(const Duration(minutes: 2));
    uhr.vor(const Duration(minutes: 5));
    b.stoppen();
    await sb.abgleichen();
    await sa.abgleichen();
    expect(a.rueckgaengig(x), isFalse);
    await sb.abgleichen();
    gleich(a, b);
    expect(a.daten.messungen.values.single.dauer(uhr.jetzt()), const Duration(minutes: 7));
  });

  test('gelöschtes Ereignis mit neuer Messung kommt ins Archiv zurück', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    final kaffee = a.daten.ereignisse.values.firstWhere((e) => e.name == 'Kaffee').id;
    await sa.abgleichen();
    await sb.abgleichen();
    a.ereignisEntfernen(kaffee);
    b.einschieben(kaffee);
    await sa.abgleichen();
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    expect(a.daten.ereignisse[kaffee]!.name, 'Kaffee');
    expect(a.daten.laufendeMessung!.ereignisId, kaffee);
  });

  test('Tageslauf desselben Tages: Übersprungenes vereinigt, jeder Schritt höchstens einmal erledigt', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    await sa.abgleichen();
    await sb.abgleichen();
    for (final d in [a, b]) {
      d.starten();
      uhr.vor(const Duration(minutes: 5));
      d.stoppen();
    }
    a.ueberspringen();
    b.naechstesWaehlen(2);
    b.ueberspringen();
    await sa.abgleichen();
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    expect(a.daten.tageslaeufe[freitag]!.uebersprungen, {1, 2});
    expect(a.daten.messungenAm(freitag).map((m) => m.schrittPosition), [0, null]);
  });

  test('veraltete Kette beim Öffnen: Es gilt die vom anderen Gerät geänderte', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    await sa.abgleichen();
    await sb.abgleichen();
    a.schrittEntfernen(a.daten.kettenSortiert.first.id, 0);
    await sa.abgleichen();
    uhr.stellen(um(7, 0, tag: freitag.plusTage(3)));
    b.tagesSicherstellen();
    b.ereignisAnlegen('Yoga');
    await sb.abgleichen();
    expect(b.daten.tageslaeufe[b.heute]!.schritte, hasLength(2));
  });

  test('verlorene Antwort: Wiederholung verdoppelt nichts, spätere Löschung bleibt', () async {
    final (a, sa, netz, _) = geraet(beispielDaten());
    await sa.abgleichen();
    a.starten();
    // Angekommen, aber ohne Antwort.
    final verloren = _VerliertAntwort(netz);
    await expectLater(Abgleicher(dienst: a, netz: verloren).abgleichen(), throwsA(isA<AbgleichFehler>()));
    expect(a.daten.abgleich!.unterwegs, isNotNull);
    a.verwerfen();
    final nummer = server.nummer;
    await sa.abgleichen();
    expect(server.nummer, greaterThan(nummer));
    final (b, sb, _, _) = geraet();
    await sb.abgleichen();
    gleich(a, b);
    expect(b.daten.messungen, isEmpty);
  });

  test('Server auf einen älteren Stand zurückgesetzt: nichts geht verloren', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    await sa.abgleichen();
    final alt = (server.nummer, Map.of(server.saetze));
    a.starten();
    await sa.abgleichen();
    server
      ..nummer = alt.$1
      ..epoche = 'e2'
      ..saetze.clear()
      ..saetze.addAll(alt.$2);
    await sa.abgleichen();
    final (b, sb, _, _) = geraet();
    await sb.abgleichen();
    gleich(a, b);
    expect(b.daten.laufendeMessung, isNotNull);
  });

  test('anderes Konto: nichts wird gemischt', () async {
    final (a, sa, netz, _) = geraet(beispielDaten());
    await sa.abgleichen();
    final nummer = server.nummer;
    a.starten();
    netz.konto = 'andere@example.org';
    await expectLater(sa.abgleichen(),
        throwsA(isA<AbgleichFehler>().having((e) => e.problem, 'problem', AbgleichProblem.anderesKonto)));
    expect(server.nummer, nummer);
  });

  test('Datensätze: Rundreise und Ablehnung ungültiger Werte', () {
    final d = abgleichEinschalten(beispielDaten());
    final saetze = [for (final s in unterschiede(const Datenbestand(), d)) Satz.fromJson(s.mitFassung(3).toJson())];
    expect(unterschiede(mitSaetzen(const Datenbestand(), saetze), d), isEmpty);
    for (final j in <Object?>[
      null,
      {'art': 'fremd', 'schluessel': '1', 'inhalt': null},
      {'art': 'ereignis', 'schluessel': '01', 'inhalt': null},
      {'art': 'ereignis', 'schluessel': '1', 'inhalt': {'name': '', 'archiviert': false}},
      {'art': 'tagesausnahme', 'schluessel': '2026-02-30', 'inhalt': null},
      {'art': 'messung', 'schluessel': '1', 'inhalt': {'ereignis': 1, 'start': 5, 'stopp': 5, 'tag': '2026-01-01'}},
    ]) {
      expect(() => Satz.fromJson(j is Map ? {...j, 'fassung': 1} : j), throwsFormatException, reason: '$j');
    }
    for (final f in [null, 0, '1']) {
      expect(() => Satz.fromJson({...saetze.first.toJson(), 'fassung': f}), throwsFormatException);
    }
  });

  String zeiten(StoppDienst d) => [
        for (final m in d.daten.messungen.values.toList()..sort((a, b) => a.start.compareTo(b.start)))
          '${d.daten.ereignisName(m.ereignisId)} ${formatUhrzeit(m.start)}–${m.stopp == null ? '' : formatUhrzeit(m.stopp!)}',
      ].join(', ');

  test('Server zurückgesetzt: Stopp, Umbenennung und neue Schritte vom Gerät bleiben', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    a.starten();
    await sa.abgleichen();
    final (nummer, saetze) = (server.nummer, Map.of(server.saetze));
    uhr.vor(const Duration(minutes: 10));
    a.stoppen();
    a.ereignisUmbenennen(a.daten.messungen.values.single.ereignisId, 'Neu');
    a.schrittHinzufuegenNeu(a.daten.kettenSortiert.first.id, 'Extra');
    await sa.abgleichen();
    await sb.abgleichen();
    final vorher = a.daten;
    server
      ..nummer = nummer
      ..epoche = 'e2'
      ..saetze.clear()
      ..saetze.addAll(saetze);
    for (final s in [sa, sb, sa]) {
      await s.abgleichen();
    }
    gleich(a, b);
    expect(unterschiede(vorher, a.daten), isEmpty);
  });

  test('ein echter Stopp schlägt das Ende durch eine neue Messung auf dem anderen Gerät', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    await sa.abgleichen();
    await sb.abgleichen();
    a.starten();
    await sa.abgleichen();
    uhr.stellen(um(7, 10));
    a.stoppen();
    uhr.stellen(um(12, 0));
    b.einschiebenNeu('Yoga');
    for (final s in [sb, sa, sb]) {
      await s.abgleichen();
    }
    gleich(a, b);
    expect(zeiten(a), 'Aufstehen 07:00–07:10, Yoga 12:00–');
  });

  test('Rückgängig nach dem Abgleich sagt, wenn es kürzen musste', () async {
    final (a, sa, _, hinweise) = geraet(beispielDaten());
    a.beiHinweis = hinweise.addAll;
    final (b, sb, _, _) = geraet();
    uhr.stellen(um(12, 0));
    await sa.abgleichen();
    await sb.abgleichen();
    final id = a.daten.ereignisse.values.firstWhere((e) => e.name == 'Kaffee').id;
    a.messungNachtragen(tag: freitag, ereignisId: id, start: um(8, 0), stopp: um(10, 0));
    final weg = a.messungLoeschen(a.daten.messungen.keys.single);
    await sa.abgleichen();
    b.messungNachtragen(tag: freitag, ereignisId: id, start: um(8, 30), stopp: um(8, 40));
    await sb.abgleichen();
    await sa.abgleichen();
    expect(a.rueckgaengig(weg), isTrue);
    expect(hinweise.single, contains('überschnitt sich'));
  });

  test('neues Ereignis bleibt aktiv, wenn der Server eines mit dem Namen im Archiv hat', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    await sa.abgleichen();
    await sb.abgleichen();
    final (_, id) = a.ereignisAnlegen('Yoga');
    a.einschieben(id);
    uhr.vor(const Duration(minutes: 5));
    a.stoppen();
    a.ereignisEntfernen(id);
    await sa.abgleichen();
    b.ereignisAnlegen('Yoga');
    await sb.abgleichen();
    await sa.abgleichen();
    gleich(a, b);
    expect(b.daten.ereignisse.values.singleWhere((e) => e.name == 'Yoga').archiviert, isFalse);
  });

  test('Ereignis der heutigen Kette entfernen, bevor der Tag begonnen hat: nichts verweist ins Leere', () {
    final (a, _, _, _) = geraet(beispielDaten());
    uhr.stellen(um(7, 0, tag: freitag.plusTage(1)));
    final id = a.daten.ereignisse.values.firstWhere((e) => e.name == 'Kaffee').id;
    expect(a.ereignisEntfernen(id).$2, EntfernenErgebnis.geloescht);
    expect(verstoesse(a.daten), isEmpty);
  });

  test('Archivierung wird nach den Ketten gesendet', () {
    final (a, _, _, _) = geraet(beispielDaten());
    final vorher = a.daten;
    a.ereignisEntfernen(a.daten.kettenSortiert.first.schritte.first);
    final arten = [for (final s in unterschiede(vorher, a.daten)) s.art];
    expect(arten.indexOf(Art.kette), lessThan(arten.indexOf(Art.ereignis)));
  });

  test('Messungen vor 1970 lassen sich übertragen', () {
    final m = Messung(id: 5, ereignisId: 1, start: DateTime.utc(1969, 12, 30, 8), stopp: DateTime.utc(1969, 12, 30, 9), tag: const Tag(1969, 12, 30));
    expect(Satz.fromJson(Satz(Art.messung, '5', m, fassung: 1).toJson()).wert, m);
  });

  int id(StoppDienst d, String name) => d.daten.ereignisse.values.firstWhere((e) => e.name == name).id;

  group('Server zurückgesetzt, ein Gerät ist veraltet', () {
    test('alter Stand: Das neuere Gerät gilt, egal wer zuerst kommt', () async {
      for (final aZuerst in [true, false]) {
        server = TestServer();
        uhr = FesteUhr(um(7, 0));
        final (a, sa, _, _) = geraet(beispielDaten());
        final (b, sb, _, _) = geraet();
        a.starten();
        uhr.vor(const Duration(minutes: 30));
        a.stoppen();
        await sa.abgleichen();
        final zuruecksetzen = server.sichern();
        await sb.abgleichen();
        final m = a.daten.messungen.values.single;
        a.messungBearbeiten(id: m.id, ereignisId: m.ereignisId, start: m.start, stopp: um(7, 10));
        a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso');
        a.schrittHinzufuegenNeu(a.daten.kettenSortiert.first.id, 'Extra');
        await sa.abgleichen();
        final vorher = a.daten;
        zuruecksetzen();
        for (final s in aZuerst ? [sa, sb, sa] : [sb, sa, sb]) {
          await s.abgleichen();
        }
        gleich(a, b);
        expect(unterschiede(vorher, a.daten), isEmpty, reason: 'aZuerst $aZuerst');
      }
    });

    test('leere Datenbank: Neueres und noch nicht Gesendetes bleibt', () async {
      final (a, sa, _, _) = geraet(beispielDaten());
      final (b, sb, _, _) = geraet();
      await sa.abgleichen();
      await sb.abgleichen();
      a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso');
      await sa.abgleichen();
      b.einschieben(id(b, 'Kaffee'));
      server.leeren();
      for (final s in [sa, sb, sa]) {
        await s.abgleichen();
      }
      gleich(a, b);
      expect(zeiten(a), 'Espresso 07:00–');
    });

    test('der echte Stopp bleibt, auch wenn das veraltete Gerät später stoppt', () async {
      final (a, sa, _, _) = geraet(beispielDaten());
      final (b, sb, _, _) = geraet();
      a.starten();
      await sa.abgleichen();
      await sb.abgleichen();
      final zuruecksetzen = server.sichern();
      uhr.stellen(um(7, 10));
      a.stoppen();
      await sa.abgleichen();
      zuruecksetzen();
      await sa.abgleichen();
      uhr.stellen(um(9, 0));
      b.stoppen();
      await sb.abgleichen();
      await sa.abgleichen();
      gleich(a, b);
      expect(zeiten(a), 'Aufstehen 07:00–07:10');
    });

    test('Netz weg, bevor das neuere Gerät senden konnte', () async {
      final (a, sa, na, _) = geraet(beispielDaten());
      final (b, sb, _, _) = geraet();
      await sa.abgleichen();
      final zuruecksetzen = server.sichern();
      a.ereignisUmbenennen(id(a, 'Kaffee'), 'Mokka');
      await sa.abgleichen();
      await sb.abgleichen();
      a.ereignisUmbenennen(id(a, 'Mokka'), 'Espresso');
      await sa.abgleichen();
      zuruecksetzen();
      na.nurHolen = true;
      await expectLater(sa.abgleichen(), throwsA(isA<AbgleichFehler>()));
      na.nurHolen = false;
      for (final s in [sb, sa, sb]) {
        await s.abgleichen();
      }
      gleich(a, b);
      expect(a.daten.ereignisse.values.map((e) => e.name), contains('Espresso'));
    });

    test('in Teilen gesendet und abgebrochen: Das andere Gerät löscht nichts', () async {
      final (a, _, na, _) = geraet(beispielDaten());
      final (b, sb, _, _) = geraet();
      final sa = Abgleicher(dienst: a, netz: na, saetzeJeSendung: 2);
      await sa.abgleichen();
      await sb.abgleichen();
      final vorher = b.daten;
      server.leeren();
      na.sendungen = 1;
      await expectLater(sa.abgleichen(), throwsA(isA<AbgleichFehler>()));
      await sb.abgleichen();
      expect(unterschiede(vorher, b.daten), isEmpty);
    });

    test('Archivierung bleibt', () async {
      final (a, sa, _, _) = geraet(beispielDaten());
      a.einschieben(id(a, 'Kaffee'));
      uhr.vor(const Duration(minutes: 30));
      a.stoppen();
      for (final k in a.daten.ketten.values.toList()) {
        for (var i = k.schritte.length - 1; i >= 0; i--) {
          if (k.schritte[i] == id(a, 'Kaffee')) a.schrittEntfernen(k.id, i);
        }
      }
      await sa.abgleichen();
      final zuruecksetzen = server.sichern();
      a.ereignisEntfernen(id(a, 'Kaffee'));
      expect(a.daten.ereignisse[id(a, 'Kaffee')]!.archiviert, isTrue);
      await sa.abgleichen();
      zuruecksetzen();
      await sa.abgleichen();
      expect(a.daten.ereignisse[id(a, 'Kaffee')]!.archiviert, isTrue);
    });
  });

  test('Ersetzt ein früheres Ende den eigenen Stopp, sagt die App es', () async {
    final (a, sa, _, ha) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    await sa.abgleichen();
    await sb.abgleichen();
    a.starten();
    await sa.abgleichen();
    uhr.stellen(um(7, 5));
    b.einschieben(id(b, 'Kaffee'));
    await sb.abgleichen();
    b.verwerfen();
    await sb.abgleichen();
    uhr.stellen(um(7, 30));
    a.stoppen();
    await sa.abgleichen();
    expect(zeiten(a), 'Aufstehen 07:00–07:05');
    expect(ha, ['„Aufstehen“ endete auf einem anderen Gerät schon um 07:05. '
        'Der Stopp um 07:30 auf diesem Gerät gilt deshalb nicht.']);
  });

  test('automatische Kürzung oder neue Zuordnung holt Gelöschtes nicht zurück', () async {
    final (a, sa, _, _) = geraet(beispielDaten());
    final (b, sb, _, _) = geraet();
    a.starten();
    uhr.stellen(um(7, 10));
    a.stoppen();
    a.starten();
    uhr.stellen(um(7, 20));
    a.stoppen();
    await sa.abgleichen();
    await sb.abgleichen();
    b.ketteFuerTageSetzen([freitag], b.daten.kettenSortiert.last.id);
    await sb.abgleichen();
    a.messungLoeschen(a.daten.messungenAm(freitag).last.id);
    await sa.abgleichen();
    await sb.abgleichen();
    gleich(a, b);
    expect(zeiten(a), 'Aufstehen 07:00–07:10');

    a.einschieben(id(a, 'Aufstehen'));
    await sa.abgleichen();
    uhr.stellen(um(7, 40));
    b.einschieben(id(b, 'Kaffee'));
    await sb.abgleichen();
    a.verwerfen();
    await sa.abgleichen();
    await sb.abgleichen();
    gleich(a, b);
    expect(zeiten(a), 'Aufstehen 07:00–07:10, Kaffee 07:40–');
  });

  test('Rückgängig nach dem Vereinen gleicher Namen erzeugt kein „Unbekannt“', () async {
    final (_, sa, _, _) = geraet(beispielDaten());
    await sa.abgleichen();
    final (b, sb, _, _) = geraet(beispielDaten());
    b.einschieben(id(b, 'Kaffee'));
    uhr.vor(const Duration(minutes: 5));
    b.stoppen();
    final weg = b.messungLoeschen(b.daten.messungen.keys.single);
    await sb.abgleichen();
    b.rueckgaengig(weg);
    expect(b.daten.ereignisse.values.map((e) => e.name), isNot(contains('Unbekannt')));
  });
}

class _VerliertAntwort implements AbgleichNetz {
  _VerliertAntwort(this.innen);
  final TestNetz innen;
  @override
  Future<Abholung> holen({required int seit}) => innen.holen(seit: seit);
  @override
  Future<int?> senden(
      {required String konto,
      required String geraet,
      required String epoche,
      required int nummer,
      required Sendung sendung}) async {
    await innen.senden(konto: konto, geraet: geraet, epoche: epoche, nummer: nummer, sendung: sendung);
    throw const AbgleichFehler(AbgleichProblem.offline);
  }
}
