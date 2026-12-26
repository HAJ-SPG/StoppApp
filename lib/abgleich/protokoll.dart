import 'dart:convert';

import '../domain/domain.dart';
import 'abgleicher.dart';

/// Antwort des Servers, unabhängig davon, wie sie geholt wurde.
class RohAntwort {
  const RohAntwort(this.status, this.text, {this.umgeleitet = false});
  final int status;
  final String text;

  /// Statt einer Antwort kam eine Umleitung, z. B. zur Anmeldeseite.
  final bool umgeleitet;
}

/// Führt eine Anfrage aus. [inhalt] `null` = GET. Wirft bei fehlendem Netz.
typedef Anfrage = Future<RohAntwort> Function(String pfad, String? inhalt);

/// Fassung des Protokolls, Gegenstück zu `server/src/abgleich.ts`.
const protokollFassung = '1';

/// Übersetzt zwischen [Abgleicher] und der Schnittstelle des Workers.
class ServerNetz implements AbgleichNetz, GeraeteNetz {
  const ServerNetz(this._anfrage);
  final Anfrage _anfrage;

  @override
  Future<Abholung> holen({required int seit}) async {
    final (_, d) = await _fragen('api/abgleich?seit=$seit', null);
    return _lesen(() => Abholung(
          konto: d['konto']! as String,
          epoche: d['epoche']! as String,
          nummer: d['nummer']! as int,
          mehr: d['mehr']! as bool,
          serverzeit: DateTime.fromMillisecondsSinceEpoch(d['zeit']! as int),
          saetze: [for (final s in d['saetze']! as List) Satz.fromJson(s)],
        ));
  }

  @override
  Future<int?> senden({
    required String konto,
    required String geraet,
    required String epoche,
    required int nummer,
    required Sendung sendung,
  }) async {
    final (status, d) = await _fragen(
        'api/abgleich',
        jsonEncode({
          'konto': konto,
          'geraet': geraet,
          'epoche': epoche,
          'nummer': nummer,
          'kennung': sendung.kennung,
          'saetze': [for (final s in sendung.saetze) s.toJson()],
        }));
    return status == 409 ? null : _lesen(() => d['nummer']! as int);
  }

  @override
  Future<List<AngemeldetesGeraet>> geraete() async {
    final (_, d) = await _fragen('api/geraete', null);
    return _lesen(() => [
          for (final g in (d['geraete']! as List).cast<Map<String, Object?>>())
            AngemeldetesGeraet(
              kennung: g['kennung']! as String,
              name: g['name']! as String,
              angelegt: DateTime.fromMillisecondsSinceEpoch(g['angelegt']! as int),
              zuletzt: DateTime.fromMillisecondsSinceEpoch(g['zuletzt']! as int),
              dieses: g['dieses']! as bool,
            ),
        ]);
  }

  @override
  Future<void> abmelden(String kennung) => _fragen('api/abmelden', jsonEncode({'kennung': kennung}));

  @override
  Future<void> ueberallAbmelden() => _fragen('api/abmelden', jsonEncode({'alle': true}));

  Future<(int, Map<String, Object?>)> _fragen(String pfad, String? inhalt) async {
    final RohAntwort a;
    try {
      a = await _anfrage(pfad, inhalt);
    } catch (_) {
      throw const AbgleichFehler(AbgleichProblem.offline);
    }
    if (a.umgeleitet || a.status == 401) throw const AbgleichFehler(AbgleichProblem.anmelden);
    Object? d;
    try {
      d = jsonDecode(a.text);
    } on FormatException {
      d = null;
    }
    final daten = d is Map<String, Object?> ? d : const <String, Object?>{};
    final grund = daten['fehler'];
    final problem = switch ((a.status, grund)) {
      (200, null) when daten.isNotEmpty => null,
      (409, 'stand') => null,
      (409, 'konto') => AbgleichProblem.anderesKonto,
      (403, 'anmelden') => AbgleichProblem.anmelden,
      (400, _) || (413, _) => AbgleichProblem.abgelehnt,
      (426, _) => AbgleichProblem.veraltet,
      // Nur, wenn es der eigene Server sagt. Sonst ist es eine Störung und gleich wieder vorbei.
      (_, 'spaeter') => AbgleichProblem.spaeter,
      _ => AbgleichProblem.fehler,
    };
    if (problem != null) throw AbgleichFehler(problem, 'Status ${a.status}');
    return (a.status, daten);
  }

  static T _lesen<T>(T Function() f) {
    try {
      return f();
    } on FormatException {
      throw const AbgleichFehler(AbgleichProblem.fehler, 'Unlesbare Antwort');
    } on TypeError {
      throw const AbgleichFehler(AbgleichProblem.fehler, 'Unlesbare Antwort');
    }
  }
}
