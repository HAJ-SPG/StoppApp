import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/abgleich/abgleicher.dart';
import 'package:stoppapp/domain/domain.dart';

import '../domain/hilfen.dart';
import 'testserver.dart';

class _Geraet {
  _Geraet(this.name, Datenbestand daten, TestServer server, Random z, DateTime jetzt, this.abweichung)
      : uhr = FesteUhr(jetzt.add(abweichung)),
        netz = TestNetz(server, z, 0.25) {
    dienst = StoppDienst(daten: abgleichEinschalten(daten, z), uhr: uhr);
    dienst.tagesSicherstellen();
  }
  final String name;
  final Duration abweichung;
  final FesteUhr uhr;
  final TestNetz netz;
  late final StoppDienst dienst;
  late final abgleicher = Abgleicher(dienst: dienst, netz: netz, saetzeJeSendung: 5);
  Aenderung? letzte;

  Future<bool> abgleichen() async {
    try {
      await abgleicher.abgleichen();
      return true;
    } on AbgleichFehler {
      return false;
    }
  }
}

/// Eine zufällige Bedienung. Fachliche Fehler sind erlaubt, sie ändern nichts.
void _bedienen(_Geraet g, Random z) {
  final d = g.dienst;
  int? eine(Iterable<int> ids) => ids.isEmpty ? null : ids.elementAt(z.nextInt(ids.length));
  const namen = ['Lesen', 'Yoga', 'lesen', 'Kaffee', 'Post', 'Üben', 'üben'];
  final name = namen[z.nextInt(namen.length)];
  final e = eine(d.daten.ereignisse.keys), k = eine(d.daten.ketten.keys), m = eine(d.daten.messungen.keys);
  final tag = d.heute.plusTage(z.nextInt(3) - 1);
  try {
    final a = switch (z.nextInt(24)) {
      < 7 => d.knopfDruecken(),
      7 => d.ueberspringen(),
      8 => d.einschieben(e!),
      9 => d.einschiebenNeu(name),
      10 => d.naechstesWaehlen(z.nextInt(3)),
      11 => d.gestopptVor(const Duration(minutes: 2)),
      12 => d.begonnenVor(Duration(minutes: 2 + z.nextInt(20))),
      13 => d.verwerfen(),
      14 => d.ketteFuerTageSetzen([tag], z.nextBool() ? k : null),
      15 => d.wochenregelSetzen({for (var w = 1; w <= 7; w++) w: z.nextInt(3) == 0 ? k : d.daten.wochenregel[w]}),
      16 => d.messungNachtragen(
          tag: d.heute,
          ereignisId: e!,
          start: d.jetzt.subtract(Duration(minutes: 40 + z.nextInt(60))),
          stopp: d.jetzt.subtract(Duration(minutes: 5 + z.nextInt(30)))),
      17 => d.messungLoeschen(m!),
      18 => d.ereignisUmbenennen(e!, name),
      19 => d.ereignisEntfernen(e!).$1,
      20 => d.ketteAnlegen(name, z.nextInt(6)).$1,
      21 => d.ketteLoeschen(k!),
      22 => d.schrittHinzufuegen(k!, e!),
      _ => d.schrittEntfernen(k!, 0),
    };
    g.letzte = a;
  } on FachFehler {
    // nicht möglich
  } on TypeError {
    // nichts zum Auswählen
  }
}

Future<void> _lauf(int saat) async {
  final z = Random(saat);
  final server = TestServer();
  var jetzt = um(7, 0);
  final anzahl = 2 + z.nextInt(2);
  final uhrFalsch = z.nextInt(3) == 0;
  final geraete = [
    for (var i = 0; i < anzahl; i++)
      _Geraet('G$i', z.nextBool() ? beispielDaten() : const Datenbestand(), server, z, jetzt,
          uhrFalsch ? Duration(minutes: z.nextInt(400) - 200) : Duration.zero),
  ];
  // In jedem dritten Lauf wird der Server zurückgesetzt, manchmal auf leer.
  final mitZuruecksetzen = saat % 3 == 0;
  var zuruecksetzen = server.leeren;
  final gesehen = <int>{}, geloescht = <int>{};
  for (var i = 0; i < 60; i++) {
    final g = geraete[z.nextInt(anzahl)];
    final vor = Duration(seconds: 1 + z.nextInt(1500), milliseconds: z.nextInt(1000));
    jetzt = jetzt.add(vor);
    for (final x in geraete) {
      x.uhr.vor(vor);
    }
    if (mitZuruecksetzen && z.nextInt(12) == 0) zuruecksetzen = server.sichern();
    if (mitZuruecksetzen && z.nextInt(25) == 0) zuruecksetzen();
    if (z.nextInt(10) == 0) g.netz.offline = !g.netz.offline;
    final vorher = g.dienst.daten.messungen.keys.toSet();
    if (z.nextInt(8) == 0 && g.letzte != null) {
      g.dienst.rueckgaengig(g.letzte!);
    } else {
      _bedienen(g, z);
    }
    final nachher = g.dienst.daten.messungen.keys.toSet();
    gesehen.addAll(nachher);
    geloescht.addAll(vorher.difference(nachher));
    if (z.nextInt(3) == 0) {
      // Bedienung mitten im Abgleich
      final f = g.abgleichen();
      if (z.nextBool()) await Future<void>.value();
      final v = g.dienst.daten.messungen.keys.toSet();
      _bedienen(g, z);
      gesehen.addAll(g.dienst.daten.messungen.keys);
      geloescht.addAll(v.difference(g.dienst.daten.messungen.keys.toSet()));
      await f;
      expect(verstoesse(g.dienst.daten), isEmpty, reason: 'Saat $saat, Schritt $i, ${g.name}');
    }
    if (g.netz.verspaetet.isNotEmpty && z.nextInt(3) == 0) g.netz.verspaetet.removeLast()();
  }
  for (final g in geraete) {
    g.netz
      ..offline = false
      ..verlust = 0;
  }
  // Tageswechsel zwischen den Uhren kann noch einen Tageslauf anlegen, deshalb mehrere Runden.
  for (var r = 0; r < 4; r++) {
    for (final g in geraete) {
      expect(await g.abgleichen(), isTrue, reason: 'Saat $saat');
    }
  }
  final erster = geraete.first.dienst.daten;
  expect(verstoesse(erster), isEmpty, reason: 'Saat $saat');
  for (final g in geraete.skip(1)) {
    expect([for (final s in unterschiede(erster, g.dienst.daten)) s.toJson()], isEmpty, reason: 'Saat $saat');
  }
  final fehlend = gesehen.difference(erster.messungen.keys.toSet()).difference(geloescht);
  expect(fehlend, isEmpty, reason: 'Saat $saat: Messung fehlt');
}

void main() {
  test('zwei und drei Geräte, unzuverlässiges Netz: am Ende alle gleich, keine Messung fehlt', () async {
    const n = int.fromEnvironment('LAEUFE', defaultValue: 400);
    const ab = int.fromEnvironment('AB');
    for (var saat = ab; saat < ab + n; saat++) {
      await _lauf(saat);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
