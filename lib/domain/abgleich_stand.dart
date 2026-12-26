import 'dart:math' as math;

import 'datenbestand.dart';
import 'datensatz.dart';
import 'modelle.dart';

/// Ein früherer Stand des Servers: Nummern sind nur innerhalb einer Epoche vergleichbar.
class Marke {
  const Marke(this.epoche, this.nummer);
  final String epoche;
  final int nummer;

  /// Enthält alles, was bis [andere] galt.
  bool umfasst(Marke andere) => epoche == andere.epoche && nummer >= andere.nummer;

  Map<String, Object?> toJson() => {'epoche': epoche, 'nummer': nummer};
  static Marke? fromJson(Object? j) =>
      j is Map<String, Object?> ? Marke(j['epoche']! as String, j['nummer']! as int) : null;
}

/// Eine Sendung, deren Antwort noch aussteht. Sie wird gespeichert, bevor sie
/// abgeht, und bis zu einer eindeutigen Antwort unverändert wiederholt.
class Sendung {
  const Sendung({required this.kennung, required this.saetze, this.zurueck});
  final String kennung;
  final List<Satz> saetze;

  /// Mit dieser Sendung ist alles wieder auf dem Server, was dieses Gerät vor
  /// dessen Zurücksetzen kannte (siehe [AbgleichStand.rueckkehr]).
  final Marke? zurueck;

  Map<String, Object?> toJson() => {
        'kennung': kennung,
        'saetze': [for (final s in saetze) s.toJson()],
        'zurueck': ?zurueck?.toJson(),
      };
  factory Sendung.fromJson(Map<String, Object?> j) => Sendung(
      kennung: j['kennung']! as String, saetze: [for (final s in j['saetze']! as List) Satz.fromJson(s)],
      zurueck: Marke.fromJson(j['zurueck']));
}

/// Was sich das Gerät über den Abgleich merkt (ADR 0004). `null` im
/// Datenbestand heißt: Der Abgleich ist ausgeschaltet.
class AbgleichStand {
  const AbgleichStand({
    required this.geraet,
    this.konto,
    this.epoche,
    this.nummer = 0,
    this.basis = const Datenbestand(),
    this.unterwegs,
    this.rueckkehr,
  });

  /// Zufällige Kennung dieses Geräts, genauer: dieser Datenablage.
  final String geraet;

  /// Benutzerkennung, zu der die Daten gehören. `null` = noch nie angemeldet.
  final String? konto;
  final String? epoche;

  /// Der Server ist bis zu dieser Nummer bekannt.
  final int nummer;

  /// Der Stand des Servers bei [nummer].
  final Datenbestand basis;
  final Sendung? unterwegs;

  /// Der Server wurde zurückgesetzt. Bis hierher kannte ihn das Gerät vorher,
  /// und noch ist nicht alles davon wieder übertragen.
  final Marke? rueckkehr;

  AbgleichStand kopie({
    String? konto,
    String? epoche,
    int? nummer,
    Datenbestand? basis,
    Sendung? unterwegs,
    bool angekommen = false,
    bool zurueckgekehrt = false,
  }) =>
      AbgleichStand(
        geraet: geraet,
        konto: konto ?? this.konto,
        epoche: epoche ?? this.epoche,
        nummer: nummer ?? this.nummer,
        basis: basis ?? this.basis,
        unterwegs: angekommen ? null : (unterwegs ?? this.unterwegs),
        rueckkehr: zurueckgekehrt ? null : rueckkehr,
      );
}

/// Eine zufällige ID zwischen 2^32 und 2^52: im Browser exakt darstellbar und
/// nie gleich einer fortlaufend vergebenen.
int zufallsId([math.Random? zufall]) {
  final z = zufall ?? _sicher;
  return (1 + z.nextInt(0xFFFFF)) * 0x100000000 + z.nextInt(0x100000000);
}

String zufallsKennung([math.Random? zufall]) {
  final z = zufall ?? _sicher;
  return [for (var i = 0; i < 16; i++) z.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}

final _sicher = math.Random.secure();

/// Schaltet den Abgleich ein: Alle Datensätze bekommen einmalig weltweit
/// eindeutige IDs, sonst meinten zwei Geräte mit „Ereignis 1“ Verschiedenes.
Datenbestand abgleichEinschalten(Datenbestand d, [math.Random? zufall]) {
  if (d.abgleich != null) return d;
  Map<int, int> neu(Iterable<int> ids) => {for (final id in ids) id: zufallsId(zufall)};
  final e = neu({
    ...d.ereignisse.keys,
    ...d.messungen.values.map((m) => m.ereignisId),
    ...d.tageslaeufe.values.expand((l) => l.schritte),
    ...d.ketten.values.expand((k) => k.schritte),
  });
  return idsErsetzen(d, ereignisse: e, ketten: neu(d.ketten.keys), messungen: neu(d.messungen.keys))
      .kopie(abgleich: AbgleichStand(geraet: zufallsKennung(zufall)));
}

/// [d] mit ersetzten IDs. Was in den Zuordnungen fehlt, bleibt.
Datenbestand idsErsetzen(
  Datenbestand d, {
  Map<int, int> ereignisse = const {},
  Map<int, int> ketten = const {},
  Map<int, int> messungen = const {},
}) {
  if (ereignisse.isEmpty && ketten.isEmpty && messungen.isEmpty) return d;
  int e(int id) => ereignisse[id] ?? id;
  int k(int id) => ketten[id] ?? id;
  int? kn(int? id) => id == null ? null : k(id);
  int m(int id) => messungen[id] ?? id;
  return d.kopie(
    ereignisse: {
      for (final x in d.ereignisse.values) e(x.id): Ereignis(id: e(x.id), name: x.name, archiviert: x.archiviert),
    },
    ketten: {
      for (final x in d.ketten.values)
        k(x.id): Kette(
            id: k(x.id), name: x.name, farbe: x.farbe, sortierung: x.sortierung, schritte: x.schritte.map(e).toList()),
    },
    wochenregel: d.wochenregel.map((w, x) => MapEntry(w, kn(x))),
    tagesausnahmen: d.tagesausnahmen.map((t, x) => MapEntry(t, kn(x))),
    tageslaeufe: d.tageslaeufe.map((t, l) => MapEntry(
        t,
        Tageslauf(
            tag: t,
            // Verweist der Lauf auf eine Kette, die es nicht mehr gibt, gilt sie als gelöscht.
            ketteId: d.ketten.containsKey(l.ketteId) ? kn(l.ketteId) : null,
            ketteName: l.ketteName,
            schritte: l.schritte.map(e).toList(),
            naechster: l.naechster,
            uebersprungen: l.uebersprungen))),
    messungen: {
      for (final x in d.messungen.values)
        m(x.id): Messung(
            id: m(x.id),
            ereignisId: e(x.ereignisId),
            start: x.start,
            stopp: x.stopp,
            tag: x.tag,
            ketteName: x.ketteName,
            schrittPosition: x.schrittPosition),
    },
  );
}
