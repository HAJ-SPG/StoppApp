import 'dart:math' as math;

import 'datenbestand.dart';
import 'datensatz.dart';
import 'modelle.dart';
import 'zusammenfuehren.dart';

/// Eine Sendung, deren Antwort noch aussteht. Sie wird gespeichert, bevor sie
/// abgeht, und bis zu einer eindeutigen Antwort unverändert wiederholt.
class Sendung {
  const Sendung({required this.kennung, required this.saetze});
  final String kennung;
  final List<Satz> saetze;

  Map<String, Object?> toJson() => {
        'kennung': kennung,
        'saetze': [for (final s in saetze) s.toJson()],
      };
  factory Sendung.fromJson(Map<String, Object?> j) => Sendung(
      kennung: j['kennung']! as String, saetze: [for (final s in j['saetze']! as List) Satz.fromJson(s)]);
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
    this.fassungen = const {},
    this.fehlt = const {},
    this.geloescht = const {},
    this.unterwegs,
  });

  /// Zufällige Kennung dieses Geräts, genauer: dieser Datenablage.
  final String geraet;

  /// Benutzerkennung, zu der die Daten gehören. `null` = noch nie angemeldet.
  final String? konto;
  final String? epoche;

  /// Der Server ist bis zu dieser Nummer bekannt.
  final int nummer;

  /// Der Stand des Servers bei [nummer], dazu Neueres, das er durch ein
  /// Zurücksetzen verloren hat ([fehlt]).
  final Datenbestand basis;

  /// Fassung je Datensatz in [basis], auch von gelöschten.
  final Map<(Art, String), int> fassungen;

  /// Datensätze, die der Server in dieser Fassung nicht mehr hat. Dieses Gerät
  /// überträgt sie wieder.
  final Set<(Art, String)> fehlt;

  /// Fassung einer Löschung, die der Server durch ein Zurücksetzen vergessen hat.
  /// Die nächste Änderung des zurückgekehrten Datensatzes zählt von dort weiter.
  final Map<(Art, String), int> geloescht;
  final Sendung? unterwegs;

  /// Was der Server noch bekommen soll, um denselben Stand wie [daten] zu haben.
  List<Satz> offen(Datenbestand daten) {
    final geaendert = {for (final s in unterschiede(basis, daten)) s.kennung};
    Satz mit(Satz s) =>
        s.mitFassung(math.max(
            1,
            geaendert.contains(s.kennung)
                ? math.max(fassungen[s.kennung] ?? 0, geloescht[s.kennung] ?? 0) + 1
                : fassungen[s.kennung] ?? 0));
    if (fehlt.isEmpty) return [for (final s in unterschiede(basis, daten)) mit(s)];
    // Vom Stand aus, den der Server wirklich hat: So stimmt auch die Reihenfolge.
    final liste = unterschiede(
        mitSaetzen(basis, [for (final (art, k) in fehlt) if (art != Art.einstellung) Satz(art, k, null)]), daten);
    final dabei = {for (final s in liste) s.kennung};
    return [
      for (final s in liste) mit(s),
      for (final (art, k) in fehlt)
        if (!dabei.contains((art, k))) mit(Satz(art, k, satzWert(daten, art, k))),
    ];
  }

  /// Der Server hat [saetze] von diesem Gerät angenommen.
  AbgleichStand angenommen(List<Satz> saetze, int nummer) => kopie(
        basis: mitSaetzen(basis, saetze),
        fassungen: {...fassungen, for (final s in saetze) s.kennung: s.fassung},
        fehlt: fehlt.isEmpty ? null : fehlt.difference({for (final s in saetze) s.kennung}),
        nummer: nummer,
        angekommen: true,
      );

  /// Übernimmt [saetze] vom Server. Fehlt ihm seit einem Zurücksetzen etwas,
  /// gilt je Datensatz die höhere Fassung. [daten] ist der Bestand des Geräts.
  AbgleichStand empfangen(List<Satz> saetze, Datenbestand daten) {
    if (saetze.isEmpty) return this;
    final neu = <Satz>[];
    final f = Map.of(fassungen);
    final rest = Set.of(fehlt);
    final grab = Map.of(geloescht);
    for (final s in saetze) {
      final k = s.kennung;
      final hier = f[k] ?? 0;
      if (s.fassung < hier &&
          satzWert(basis, s.art, s.schluessel) == null &&
          satzWert(daten, s.art, s.schluessel) != null) {
        // Hier gelöscht und neu angelegt, der Server bekam nur das Alte zurück.
        rest.add(k);
      }
      if (rest.contains(k) && s.fassung <= hier) {
        if (s.fassung < hier) continue;
        // Vor und nach dem Zurücksetzen geändert: beides behalten, soweit es geht.
        final wert = gleichstand(satzWert(basis, s.art, s.schluessel), s.wert);
        if (wert != s.wert) {
          neu.add(Satz(s.art, s.schluessel, wert));
          f[k] = hier + 1;
          continue;
        }
      }
      neu.add(s);
      if (s.fassung < hier) grab[k] = math.max(hier, grab[k] ?? 0);
      f[k] = s.fassung;
      rest.remove(k);
    }
    return kopie(basis: mitSaetzen(basis, neu), fassungen: f, fehlt: rest, geloescht: grab.isEmpty ? null : grab);
  }

  /// Der Server hat plötzlich einen anderen Stand als den bekannten. Bis er
  /// etwas Neueres schickt, gilt alles, was dieses Gerät kannte. Löschungen
  /// zählen nur, wo es in [daten] inzwischen etwas Neues gibt: Um Gelöschtes
  /// zurückzuholen, stellt man ja wieder her.
  AbgleichStand zurueckgesetzt(Datenbestand daten) {
    final alle = {for (final s in unterschiede(const Datenbestand(), basis)) s.kennung};
    for (final (art, k) in fassungen.keys) {
      if (satzWert(daten, art, k) != null) alle.add((art, k));
    }
    return kopie(fassungen: {for (final k in alle) k: 0, ...fassungen}, fehlt: alle);
  }

  AbgleichStand kopie({
    String? konto,
    String? epoche,
    int? nummer,
    Datenbestand? basis,
    Map<(Art, String), int>? fassungen,
    Set<(Art, String)>? fehlt,
    Map<(Art, String), int>? geloescht,
    Sendung? unterwegs,
    bool angekommen = false,
  }) =>
      AbgleichStand(
        geraet: geraet,
        konto: konto ?? this.konto,
        epoche: epoche ?? this.epoche,
        nummer: nummer ?? this.nummer,
        basis: basis ?? this.basis,
        fassungen: fassungen ?? this.fassungen,
        fehlt: fehlt ?? this.fehlt,
        geloescht: geloescht ?? this.geloescht,
        unterwegs: angekommen ? null : (unterwegs ?? this.unterwegs),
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
