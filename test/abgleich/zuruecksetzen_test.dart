import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/abgleich/abgleicher.dart';
import 'package:stoppapp/domain/domain.dart';
import '../abgleich/testserver.dart';
import '../domain/hilfen.dart';

/// Der Server verliert seinen Stand (Time Travel oder neue Datenbank), und ein
/// Gerät ist veraltet. Es darf nichts Neueres überschreiben (ADR 0004).
void main() {
  late TestServer server;
  late FesteUhr uhr;
  setUp(() {
    server = TestServer();
    uhr = FesteUhr(um(7, 0));
  });
  (StoppDienst, Abgleicher, TestNetz) g([Datenbestand d = const Datenbestand(), int je = 400]) {
    final x = StoppDienst(daten: abgleichEinschalten(d), uhr: uhr)..tagesSicherstellen();
    final n = TestNetz(server);
    return (x, Abgleicher(dienst: x, netz: n, saetzeJeSendung: je), n);
  }

  int id(StoppDienst d, String n) => d.daten.ereignisse.values.firstWhere((e) => e.name == n).id;
  bool hat(StoppDienst d, String n) => d.daten.ereignisse.values.any((e) => e.name == n);
  Future<void> alle(List<Abgleicher> l) async {
    for (final s in l) {
      await s.abgleichen();
    }
  }

  test('leere Datenbank, das neuere Gerät bricht nach zwei Teilsendungen ab', () async {
    final (a, sa, na) = g(beispielDaten(), 3);
    final (b, sb, _) = g();
    await alle([sa, sb]);
    a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso');
    await sa.abgleichen();
    server.leeren();
    na.sendungen = 2;
    await expectLater(sa.abgleichen(), throwsA(isA<AbgleichFehler>()));
    na.sendungen = null;
    await alle([sb, sa, sb]);
    expect([hat(a, 'Espresso'), hat(b, 'Espresso')], [true, true]);
  });

  test('zweimal zurückgesetzt', () async {
    final (a, sa, _) = g(beispielDaten());
    final (b, sb, _) = g();
    await alle([sa, sb]);
    a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso');
    final zurueck = server.sichern();
    await sa.abgleichen();
    b.ereignisUmbenennen(id(b, 'Aufstehen'), 'Aufwachen');
    zurueck();
    await sa.abgleichen();
    server.sichern()();
    await alle([sa, sb, sa]);
    expect([hat(a, 'Espresso'), hat(b, 'Espresso')], [true, true]);
  });

  test('Arbeit nach dem Zurücksetzen bleibt, auch wenn danach ein Gerät mit mehr Stand kommt', () async {
    final (a, sa, _) = g(beispielDaten());
    final (b, sb, _) = g();
    await sa.abgleichen();
    final zurueck = server.sichern();
    a.starten();
    uhr.stellen(um(7, 10));
    a.stoppen();
    await sa.abgleichen();
    await sb.abgleichen();
    a.ereignisAnlegen('Neu');
    await sa.abgleichen(); // A ist eine Nummer weiter
    zurueck();
    await sb.abgleichen();
    uhr.stellen(um(8, 0));
    final m = b.daten.messungen.values.single;
    b.messungBearbeiten(id: m.id, ereignisId: m.ereignisId, start: m.start, stopp: um(7, 5));
    b.ereignisUmbenennen(id(b, 'Kaffee'), 'Latte');
    await sb.abgleichen();
    await alle([sa, sb]);
    expect([hat(b, 'Latte'), b.daten.messungen[m.id]!.stopp!.isAtSameMomentAs(um(7, 5))], [true, true]);
  });

  test('beide übertragen abwechselnd in Teilen', () async {
    final (a, sa, _) = g(beispielDaten(), 3);
    final (b, sb, _) = g(const Datenbestand(), 3);
    await alle([sa, sb]);
    a.ereignisUmbenennen(id(a, 'Kaffee'), 'Espresso');
    await sa.abgleichen();
    server.leeren();
    await Future.wait([sa.abgleichen(), sb.abgleichen()].map((f) => f.catchError((_) {})));
    await alle([sa, sb, sa]);
    expect([hat(a, 'Espresso'), hat(b, 'Espresso')], [true, true]);
  });

  test('der neueste Wert gleicht dem der Sicherung, die Sendung scheitert einmal', () async {
    final (a, sa, na) = g(beispielDaten());
    final (b, sb, _) = g();
    await sa.abgleichen();
    final zurueck = server.sichern();
    a.ereignisUmbenennen(id(a, 'Kaffee'), 'Mokka');
    await alle([sa, sb]);
    a.ereignisUmbenennen(id(a, 'Mokka'), 'Kaffee');
    await sa.abgleichen();
    zurueck();
    na.nurHolen = true;
    await expectLater(sa.abgleichen(), throwsA(isA<AbgleichFehler>()));
    na.nurHolen = false;
    await alle([sb, sa, sb]);
    expect([hat(a, 'Kaffee'), hat(b, 'Kaffee')], [true, true]);
  });

  test('Tageswechsel wieder auf der Vorgabe', () async {
    final (a, sa, _) = g(beispielDaten());
    final (_, sb, _) = g();
    a.tageswechselSetzen(60);
    await sa.abgleichen();
    final zurueck = server.sichern();
    await sb.abgleichen();
    a.tageswechselSetzen(240);
    await sa.abgleichen();
    zurueck();
    await sa.abgleichen();
    expect(a.daten.tageswechsel, 240);
  });

  test('ein nicht mehr übersprungener Schritt bleibt offen', () async {
    final (a, sa, _) = g(beispielDaten());
    final (_, sb, _) = g();
    a.ueberspringen();
    await sa.abgleichen();
    await sb.abgleichen();
    final k = a.daten.tageslaeufe[freitag]!.ketteId!;
    a.ketteFuerTageSetzen([freitag], a.daten.ketten.keys.firstWhere((x) => x != k));
    a.ketteFuerTageSetzen([freitag], k);
    await sa.abgleichen();
    expect(a.daten.tageslaeufe[freitag]!.uebersprungen, isEmpty);
    server.leeren();
    await alle([sb, sa]);
    expect(a.daten.tageslaeufe[freitag]!.uebersprungen, isEmpty);
  });

  test('gleicher Name neu angelegt, während das andere Gerät noch nicht zurück ist: ein Ereignis', () async {
    final (a, sa, _) = g(beispielDaten());
    final (b, sb, _) = g();
    await alle([sa, sb]);
    final zurueck = server.sichern();
    a.einschiebenNeu('Yoga');
    uhr.vor(const Duration(minutes: 5));
    a.stoppen();
    await sa.abgleichen();
    zurueck();
    b.einschiebenNeu('Yoga');
    await alle([sb, sa, sb]);
    expect(unterschiede(a.daten, b.daten), isEmpty);
    expect([for (final e in a.daten.ereignisse.values) if (e.name.startsWith('Yoga')) e.name], ['Yoga']);
    expect(a.daten.messungen, hasLength(2));
  });

  test('beide ändern gleich oft, einer löscht: Die Messung bleibt, der frühere Stopp gilt', () async {
    final (a, sa, _) = g(beispielDaten());
    final (b, sb, _) = g();
    a.starten();
    await alle([sa, sb]);
    final zurueck = server.sichern();
    uhr.stellen(um(7, 10));
    a.stoppen();
    await sa.abgleichen();
    zurueck();
    b.verwerfen();
    await alle([sb, sa, sb]);
    expect(unterschiede(a.daten, b.daten), isEmpty);
    expect(a.daten.messungen.values.single.stopp!.isAtSameMomentAs(um(7, 10)), isTrue);
  });

  void montag(StoppDienst d, int? k) => d.wochenregelSetzen({...d.daten.wochenregel, 1: k});

  test('gelöscht, neu gesetzt, noch nicht gesendet: Das Neue bleibt', () async {
    final (a, sa, _) = g(beispielDaten());
    final [x, y, ...] = a.daten.ketten.keys.toList();
    montag(a, x);
    await sa.abgleichen();
    final zurueck = server.sichern();
    montag(a, null);
    await sa.abgleichen();
    montag(a, y);
    zurueck();
    await sa.abgleichen();
    expect(a.daten.wochenregel[1], y);
  });

  test('gelöscht, danach neu gesetzt: Ein veraltetes Gerät ändert daran nichts', () async {
    final (a, sa, _) = g(beispielDaten());
    final (b, sb, _) = g();
    final [x, y, ...] = a.daten.ketten.keys.toList();
    montag(a, y);
    await sa.abgleichen();
    montag(a, x);
    await sa.abgleichen();
    await sb.abgleichen();
    montag(a, null);
    await sa.abgleichen();
    server.leeren();
    await sa.abgleichen();
    montag(a, y);
    await sa.abgleichen();
    await sb.abgleichen();
    await sa.abgleichen();
    expect([a.daten.wochenregel[1], b.daten.wochenregel[1]], [y, y]);
  });

  test('Messung gelöscht, zurückgeholt und bearbeitet: Der neue Stopp gilt', () async {
    final (a, sa, _) = g(beispielDaten());
    a.starten();
    uhr.stellen(um(7, 10));
    a.stoppen();
    await sa.abgleichen();
    final zurueck = server.sichern();
    final m = a.daten.messungen.values.single;
    final weg = a.messungLoeschen(m.id);
    await sa.abgleichen();
    expect(a.rueckgaengig(weg), isTrue);
    a.messungBearbeiten(id: m.id, ereignisId: m.ereignisId, start: m.start, stopp: um(7, 5));
    zurueck();
    await sa.abgleichen();
    expect(a.daten.messungen[m.id]!.stopp!.isAtSameMomentAs(um(7, 5)), isTrue);
  });

  test('gelöscht und neu gesetzt, während ein veraltetes Gerät das Alte zurückbringt', () async {
    final (a, sa, _) = g(beispielDaten());
    final (_, sb, _) = g();
    final [x, y, ...] = a.daten.ketten.keys.toList();
    montag(a, x);
    await alle([sa, sb]);
    montag(a, null);
    await sa.abgleichen();
    server.leeren();
    await alle([sa, sb]);
    montag(a, y);
    await alle([sa, sb]);
    expect(a.daten.wochenregel[1], y);
  });

  Messung mess(StoppDienst a) {
    a.starten();
    uhr.stellen(um(7, 10));
    a.stoppen();
    return a.daten.messungen.values.single;
  }
  void stopp(StoppDienst d, Messung m, int min) =>
      d.messungBearbeiten(id: m.id, ereignisId: m.ereignisId, start: m.start, stopp: um(7, min));

  for (final b2 in [false, true]) {
    test('Wiederherstellung zurückgenommen: Messung bleibt gelöscht, B ${b2 ? 'auch' : 'nicht'} dazwischen', () async {
      final (a, sa, _) = g(beispielDaten());
      final (b, sb, _) = g();
      final m = mess(a);
      await alle([sa, sb]);
      final alt = server.sichern();
      a.messungLoeschen(m.id);
      await alle([sa, sb]);
      final neu = server.sichern();
      alt();
      await sa.abgleichen();
      if (b2) await sb.abgleichen();
      expect(a.daten.messungen, hasLength(1));
      neu();
      await alle([sa, sb, sa]);
      expect([a.daten.messungen.length, b.daten.messungen.length], [0, 0]);
    });
  }
  test('Wiederherstellung zurückgenommen: Wochenregel, Tagesausnahme, Kette, Ereignis gelöscht bleiben gelöscht', () async {
    final (a, sa, _) = g(beispielDaten());
    final k = a.daten.ketten.keys.first;
    final tag = freitag.plusTage(3);
    montag(a, k);
    a.ketteFuerTageSetzen([tag], k);
    final e = (a..ereignisAnlegen('Weg')).daten.ereignisse.values.firstWhere((e) => e.name == 'Weg').id;
    a.ketteAnlegen('WegK', 1);
    final wk = a.daten.ketten.values.firstWhere((x) => x.name == 'WegK').id;
    await sa.abgleichen();
    final alt = server.sichern();
    montag(a, null);
    a.ereignisEntfernen(e);
    a.ketteLoeschen(wk);
    a.ketteLoeschen(k);
    await sa.abgleichen();
    final soll = a.daten;
    final neu = server.sichern();
    alt();
    await sa.abgleichen();
    neu();
    await sa.abgleichen();
    expect([for (final s in unterschiede(soll, a.daten)) s.toJson()], isEmpty);
  });
  test('Gelöschtes kam zurück und wurde anderswo bearbeitet: Das bleibt auch nach dem zweiten Zurücksetzen', () async {
    final (a, sa, _) = g(beispielDaten());
    final (b, sb, _) = g();
    final m = mess(a);
    await alle([sa, sb]);
    final alt = server.sichern();
    stopp(a, m, 9);
    await sa.abgleichen();
    a.messungLoeschen(m.id);
    await sa.abgleichen();
    alt();
    await alle([sa, sb]);
    stopp(b, m, 5);
    await sb.abgleichen();
    alt();
    await alle([sa, sb, sa]);
    expect([a.daten.messungen[m.id]!.stopp!.minute, b.daten.messungen[m.id]!.stopp!.minute], [5, 5]);
  });
  test('Gelöschte laufende Messung kam zurück und wurde anderswo gestoppt: Der Stopp bleibt', () async {
    final (a, sa, _) = g(beispielDaten());
    final (b, sb, _) = g();
    a.starten();
    await alle([sa, sb]);
    final id = a.daten.messungen.keys.single;
    final alt = server.sichern();
    uhr.stellen(um(7, 10));
    a.stoppen();
    await sa.abgleichen();
    a.messungLoeschen(id);
    await sa.abgleichen();
    alt();
    await alle([sa, sb]);
    uhr.stellen(um(7, 20));
    b.stoppen();
    await sb.abgleichen();
    alt();
    await alle([sa, sb, sa]);
    expect([a.daten.laufendeMessung, b.daten.laufendeMessung], [null, null]);
  });

  test('Zufall: Der neueste Stand kommt vollständig zurück', () async {
    for (var saat = 0; saat < 150; saat++) {
      server = TestServer();
      uhr = FesteUhr(um(7, 0));
      final z = Random(saat);
      final gs = [g(beispielDaten(), 1 + z.nextInt(5)), g(const Datenbestand(), 1 + z.nextInt(5)), g(const Datenbestand(), 1 + z.nextInt(5))];
      await alle([for (final x in gs) x.$2]);
      final sichernBei = z.nextInt(6);
      var zurueck = server.leeren;
      late Datenbestand soll;
      for (var i = 0; i < 10; i++) {
        if (i == sichernBei && z.nextBool()) zurueck = server.sichern();
        final (d, s, _) = gs[z.nextInt(3)];
        uhr.vor(Duration(minutes: 1 + z.nextInt(20)));
        await s.abgleichen();
        final e = d.daten.aktiveEreignisse[z.nextInt(d.daten.aktiveEreignisse.length)].id;
        final k = d.daten.kettenSortiert[z.nextInt(d.daten.ketten.length)].id;
        switch (z.nextInt(6)) {
          case 0 || 1:
            d.daten.laufendeMessung == null ? d.einschieben(e) : d.stoppen();
          case 2:
            d.ereignisUmbenennen(e, 'Name $saat $i');
          case 3:
            d.schrittHinzufuegen(k, e);
          case 4:
            d.wochenregelSetzen({1 + z.nextInt(7): k});
          default:
            d.tageswechselSetzen(60 * z.nextInt(5));
        }
        await s.abgleichen();
        soll = d.daten;
      }
      for (var mal = 0; mal < 1 + z.nextInt(2); mal++) {
        zurueck();
        for (var i = 0; i < 4; i++) {
          final (_, s, n) = gs[z.nextInt(3)];
          n.sendungen = z.nextInt(4);
          await s.abgleichen().catchError((Object _) {}, test: (e) => e is AbgleichFehler);
          n.sendungen = null;
        }
      }
      gs.shuffle(z);
      for (var r = 0; r < 2; r++) {
        await alle([for (final x in gs) x.$2]);
      }
      for (final (d, _, _) in gs) {
        expect([for (final s in unterschiede(soll, d.daten)) if (satzWert(soll, s.art, s.schluessel) != null) s.toJson()],
            isEmpty, reason: 'Saat $saat');
        expect(verstoesse(d.daten), isEmpty, reason: 'Saat $saat');
      }
    }
  });
}
