import 'dart:convert';

import '../domain/domain.dart';

/// Seite der Änderungen vom Server.
class Abholung {
  const Abholung(
      {required this.konto, required this.epoche, required this.nummer, required this.saetze, required this.mehr, this.serverzeit, this.zurueck});
  final String konto;
  final String epoche;

  /// Bis hierher reicht diese Seite, bei [mehr] geht es danach weiter.
  final int nummer;
  final List<Satz> saetze;
  final bool mehr;
  final DateTime? serverzeit;

  /// Der Server wurde zurückgesetzt. Alles, was bis zu dieser Marke galt, hat er wieder.
  final Marke? zurueck;
}

/// Verbindung zum Server. Wirft einen [AbgleichFehler], wenn etwas nicht klappt.
abstract class AbgleichNetz {
  Future<Abholung> holen({required int seit});

  /// Schickt [sendung], gültig nur ausgehend vom Stand [epoche]/[nummer].
  /// Liefert die neue Nummer oder `null`, wenn der Server schon weiter ist und
  /// nichts übernommen hat. Dieselbe Sendung noch einmal ändert nichts.
  Future<int?> senden({
    required String konto,
    required String geraet,
    required String epoche,
    required int nummer,
    required Sendung sendung,
  });
}

/// Ein angemeldetes Gerät, genauer: eine Anmeldung.
class AngemeldetesGeraet {
  const AngemeldetesGeraet({required this.kennung, required this.name, required this.angelegt, required this.zuletzt, required this.dieses});
  final String kennung;
  final String name;
  final DateTime angelegt;

  /// Zuletzt benutzt, auf etwa eine Stunde genau.
  final DateTime zuletzt;
  final bool dieses;
}

/// Verwaltet die Anmeldungen. Wirft einen [AbgleichFehler], wenn etwas nicht klappt.
abstract class GeraeteNetz {
  Future<List<AngemeldetesGeraet>> geraete();
  Future<void> abmelden(String kennung);
  Future<void> ueberallAbmelden();
}

enum AbgleichProblem {
  /// Kein Netz oder keine Antwort.
  offline,

  /// Die Anmeldung fehlt oder ist abgelaufen.
  anmelden,

  /// Angemeldet ist jemand anderes als der, dem die Daten hier gehören.
  anderesKonto,

  /// Tagesgrenze des Servers erreicht, später geht es weiter.
  spaeter,

  /// Der Server verlangt eine neuere Fassung der App.
  veraltet,

  /// Der Server nimmt die Sendung nie an. Beim nächsten Mal wird sie neu gebildet.
  abgelehnt,

  /// Die eigenen Daten lassen sich gerade nicht speichern.
  speicher,
  fehler,
}

class AbgleichFehler implements Exception {
  const AbgleichFehler(this.problem, [this.einzelheit]);
  final AbgleichProblem problem;
  final String? einzelheit;
  @override
  String toString() => 'Abgleich: ${problem.name}${einzelheit == null ? '' : ' ($einzelheit)'}';
}

/// Gleicht einen [StoppDienst] mit dem Server ab (ADR 0004). Läuft neben der
/// Bedienung: Zwischen zwei Schritten kann sich der Stand jederzeit ändern.
class Abgleicher {
  Abgleicher({required this.dienst, required this.netz, this.beiHinweis, this.saetzeJeSendung = 400, this.bytesJeSendung = 128 * 1024});
  final StoppDienst dienst;
  final AbgleichNetz netz;

  /// Bekommt Sätze über Messungen, die beim Zusammenführen gekürzt wurden.
  final void Function(List<String> hinweise)? beiHinweis;
  final int saetzeJeSendung;
  final int bytesJeSendung;

  /// Abweichung der Geräteuhr von der des Servers, positiv = geht vor.
  Duration? uhrAbweichung;

  AbgleichStand get _stand => dienst.daten.abgleich!;

  /// Ein vollständiger Abgleich. Danach ist alles übertragen, was beim Ende da war.
  Future<void> abgleichen() async {
    var holen = true;
    // Jede verlorene Runde heißt: Ein anderes Gerät war schneller.
    for (var verloren = 0; verloren < 10;) {
      _pruefenObOffen();
      if (_stand.unterwegs case final sendung?) {
        await _sichern();
        final stand = _stand;
        final int? nummer;
        try {
          nummer = await netz.senden(
              konto: stand.konto!, geraet: stand.geraet, epoche: stand.epoche!, nummer: stand.nummer, sendung: sendung);
        } on AbgleichFehler catch (e) {
          if (e.problem == AbgleichProblem.abgelehnt && !dienst.geschlossen && _stand.geraet == stand.geraet) {
            // Sonst käme dieselbe Sendung ewig wieder, auch wenn man den Grund beseitigt.
            dienst.abgleichStandSetzen(_stand.kopie(angekommen: true));
          }
          rethrow;
        }
        _pruefenObGleich(stand);
        if (nummer == null) {
          verloren++;
          holen = true;
          dienst.abgleichStandSetzen(stand.kopie(angekommen: true));
        } else {
          dienst.abgleichStandSetzen(
              stand.kopie(basis: mitSaetzen(stand.basis, sendung.saetze), nummer: nummer,
              angekommen: true, zurueckgekehrt: sendung.zurueck != null));
        }
      }
      if (holen) await _holen();
      holen = false;
      final offen = unterschiede(_stand.basis, dienst.daten);
      final rueckkehr = _stand.rueckkehr;
      if (offen.isEmpty && rueckkehr == null) return _sichern();
      final paket = _paket(offen);
      dienst.abgleichStandSetzen(_stand.kopie(
          unterwegs: Sendung(
              kennung: zufallsKennung(), saetze: paket, zurueck: paket.length == offen.length ? rueckkehr : null)));
    }
    throw const AbgleichFehler(AbgleichProblem.fehler, 'Zu viele gleichzeitige Änderungen');
  }

  /// So viel auf einmal, wie der Server annimmt und schnell verarbeitet.
  List<Satz> _paket(List<Satz> offen) {
    var bytes = 0;
    final paket = <Satz>[];
    for (final s in offen.take(saetzeJeSendung)) {
      bytes += utf8.encode(jsonEncode(s.toJson())).length;
      if (paket.isNotEmpty && bytes > bytesJeSendung) break;
      paket.add(s);
    }
    return paket;
  }

  Future<void> _holen() async {
    final vorher = _stand;
    var stand = vorher;
    var saetze = <Satz>[];
    var seit = stand.nummer;
    String? epoche = stand.epoche;
    var zurueckgesetzt = false;
    Marke? zurueck;
    while (true) {
      final seite = await netz.holen(seit: seit);
      if (seite.serverzeit case final zeit?) uhrAbweichung = dienst.jetzt.difference(zeit);
      if (stand.konto != null && stand.konto != seite.konto) {
        throw AbgleichFehler(AbgleichProblem.anderesKonto, seite.konto);
      }
      if ((epoche != null && epoche != seite.epoche) || seite.nummer < seit) {
        // Der Server hat einen anderen Stand als den, den das Gerät kennt
        // (wiederhergestellt oder neu): alles neu zusammenführen.
        stand = AbgleichStand(
            geraet: stand.geraet,
            konto: seite.konto,
            epoche: seite.epoche,
            rueckkehr: vorher.epoche == null ? null : Marke(vorher.epoche!, vorher.nummer));
        zurueckgesetzt = true;
        saetze = [];
        seit = 0;
        epoche = seite.epoche;
        continue;
      }
      epoche = seite.epoche;
      saetze.addAll(seite.saetze);
      seit = seite.nummer;
      zurueck = seite.zurueck;
      stand = stand.kopie(konto: seite.konto, epoche: seite.epoche, nummer: seite.nummer);
      if (!seite.mehr) break;
    }
    _pruefenObGleich(_stand, geraet: stand.geraet);
    final server = mitSaetzen(stand.basis, saetze);
    if (saetze.isEmpty && _stand.nummer == stand.nummer && _stand.epoche == stand.epoche) return;
    var basis = stand.basis;
    var geraetNeuer = zurueckgesetzt;
    if (stand.rueckkehr case final r?) {
      geraetNeuer = !(zurueck?.umfasst(r) ?? false);
      if (!geraetNeuer) {
        // Der Server hat schon alles wieder, was dieses Gerät kannte, und vielleicht
        // Neueres: ganz normal abgleichen, ausgehend vom alten Stand.
        if (zurueckgesetzt) basis = vorher.basis;
        stand = stand.kopie(zurueckgekehrt: true);
      }
    }
    // Ein Gerät, das neuer ist als der Server, hat den Vorrang, den sonst der Server hat.
    final ergebnis = geraetNeuer
        ? zusammenfuehren(basis: basis, eigen: server, server: dienst.daten, zurueckgesetzt: true)
        : zusammenfuehren(basis: basis, eigen: dienst.daten, server: server);
    dienst.abgleichUebernehmen(ergebnis.daten.kopie(abgleich: stand.kopie(basis: server)));
    dienst.tagesSicherstellen();
    if (ergebnis.hinweise.isNotEmpty) beiHinweis?.call(ergebnis.hinweise);
  }

  /// Wurde das Gerät inzwischen geleert, gehört die Antwort zu nichts mehr.
  void _pruefenObGleich(AbgleichStand vorher, {String? geraet}) {
    _pruefenObOffen();
    if (dienst.daten.abgleich?.geraet != (geraet ?? vorher.geraet)) {
      throw const AbgleichFehler(AbgleichProblem.fehler, 'Daten wurden entfernt');
    }
  }

  /// Hat ein anderer Tab übernommen, gleicht der ab. Eine offene Sendung
  /// wiederholt er, das verdoppelt nichts.
  void _pruefenObOffen() {
    if (dienst.geschlossen) throw const AbgleichFehler(AbgleichProblem.fehler, 'Geschlossen');
  }

  /// Erst muss sicher auf dem Gerät liegen, was der Server gleich bekommt.
  Future<void> _sichern() async {
    await dienst.gespeichert;
    _pruefenObOffen();
    if (dienst.speicherFehler != null) throw const AbgleichFehler(AbgleichProblem.speicher);
  }
}
