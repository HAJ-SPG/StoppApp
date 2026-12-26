import 'dart:convert';
import 'dart:math';

import 'package:stoppapp/abgleich/abgleicher.dart';
import 'package:stoppapp/domain/domain.dart';

/// Verhält sich wie server/src: nummerierte Datensätze, Annahme nur vom aktuellen Stand.
class TestServer {
  String epoche = 'e1';
  int nummer = 0;
  final saetze = <(Art, String), (int, String)>{};
  final geraete = <String, (String, int)>{};
  int seite = 7;
  Marke? zurueck;

  /// Merkt sich den Stand. Der Rückgabewert stellt ihn wieder her, wie
  /// Time Travel und danach `zugangscode.mjs nach-wiederherstellung`.
  void Function() sichern() {
    final (n, e, s, g) = (nummer, epoche, Map.of(saetze), Map.of(geraete));
    return () {
      nummer = n;
      zurueck = Marke(e, n);
      epoche = 'e${++_epochen}';
      saetze
        ..clear()
        ..addAll(s);
      geraete
        ..clear()
        ..addAll(g);
    };
  }

  /// Eine neue, leere Datenbank.
  void leeren() {
    nummer = 0;
    zurueck = null;
    epoche = 'e${++_epochen}';
    saetze.clear();
    geraete.clear();
  }

  int _epochen = 1;

  Abholung holen(String konto, int seit) {
    final neu = saetze.entries.where((e) => e.value.$1 > seit).toList()
      ..sort((a, b) => a.value.$1.compareTo(b.value.$1));
    final teil = neu.take(seite).toList();
    final mehr = neu.length > seite;
    return Abholung(
      konto: konto,
      epoche: epoche,
      nummer: mehr ? teil.last.value.$1 : nummer,
      saetze: [for (final e in teil) Satz.fromJson(jsonDecode(e.value.$2))],
      mehr: mehr,
      zurueck: zurueck,
    );
  }

  int? senden(String geraet, String e, int basis, Sendung s) {
    if (geraete[geraet] case (final kennung, final n) when kennung == s.kennung && e == epoche) return n;
    if (e != epoche || basis != nummer) return null;
    for (final x in s.saetze) {
      saetze[x.kennung] = (++nummer, jsonEncode(x.toJson()));
    }
    if (s.zurueck case final z? when !(zurueck?.umfasst(z) ?? false)) zurueck = z;
    geraete[geraet] = (s.kennung, nummer);
    return nummer;
  }
}

/// Netz, das Anfragen und Antworten verliert und Verlorenes später doch zustellt.
class TestNetz implements AbgleichNetz {
  TestNetz(this.server, [this.zufall, this.verlust = 0]);
  final TestServer server;
  final Random? zufall;
  double verlust;
  bool offline = false;
  bool nurHolen = false;

  /// So viele Sendungen gehen noch durch.
  int? sendungen;
  String konto = 'person@example.org';
  final verspaetet = <void Function()>[];

  bool _pech() => zufall != null && zufall!.nextDouble() < verlust;
  void _weg() => throw const AbgleichFehler(AbgleichProblem.offline);

  @override
  Future<Abholung> holen({required int seit}) async {
    await Future<void>.value();
    if (offline || _pech()) _weg();
    return server.holen(konto, seit);
  }

  @override
  Future<int?> senden(
      {required String konto,
      required String geraet,
      required String epoche,
      required int nummer,
      required Sendung sendung}) async {
    await Future<void>.value();
    final kopie = Sendung.fromJson(jsonDecode(jsonEncode(sendung.toJson())) as Map<String, Object?>);
    if (nurHolen || sendungen == 0) _weg();
    if (sendungen case final n?) sendungen = n - 1;
    if (offline || _pech()) {
      if (_pech()) verspaetet.add(() => server.senden(geraet, epoche, nummer, kopie));
      _weg();
    }
    final n = server.senden(geraet, epoche, nummer, kopie);
    if (_pech()) _weg();
    return n;
  }
}

/// Alle Verstöße gegen die Regeln der Fachlogik.
List<String> verstoesse(Datenbestand d) {
  final f = <String>[];
  if (d.messungen.values.where((m) => m.laeuft).length > 1) f.add('mehrere laufen');
  final fertig = d.messungen.values.where((m) => !m.laeuft).toList()..sort((a, b) => a.start.compareTo(b.start));
  for (var i = 0; i < fertig.length; i++) {
    if (!fertig[i].stopp!.isAfter(fertig[i].start)) f.add('leere Messung');
    if (i > 0 && fertig[i - 1].stopp!.isAfter(fertig[i].start)) f.add('Überschneidung');
  }
  void namen(Iterable<String> n) {
    if (n.map((x) => x.toLowerCase()).toSet().length != n.length) f.add('Name doppelt');
  }

  namen(d.ereignisse.values.map((e) => e.name));
  namen(d.ketten.values.map((k) => k.name));
  for (final m in d.messungen.values) {
    if (!d.ereignisse.containsKey(m.ereignisId)) f.add('Messung ohne Ereignis');
  }
  for (final k in d.ketten.values) {
    for (final e in k.schritte) {
      if (d.ereignisse[e]?.archiviert ?? true) f.add('Schritt ohne aktives Ereignis');
    }
  }
  for (final k in [...d.wochenregel.values, ...d.tagesausnahmen.values, ...d.tageslaeufe.values.map((l) => l.ketteId)]) {
    if (k != null && !d.ketten.containsKey(k)) f.add('Verweis auf fehlende Kette');
  }
  for (final l in d.tageslaeufe.values) {
    if (l.schritte.any((e) => !d.ereignisse.containsKey(e))) f.add('Tageslauf ohne Ereignis');
    final p = [for (final m in d.messungenAm(l.tag)) ?m.schrittPosition];
    if (p.toSet().length != p.length) f.add('Schritt doppelt erledigt');
  }
  return f;
}
