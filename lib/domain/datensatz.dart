import 'datenbestand.dart';
import 'modelle.dart';
import 'tag.dart';

/// Arten von Datensätzen im Abgleich. In dieser Reihenfolge wird gesendet:
/// Worauf ein Datensatz verweist, kommt vor ihm an (ADR 0004).
enum Art { einstellung, ereignis, kette, wochenregel, tagesausnahme, tageslauf, messung }

/// Eine Tagesausnahme als Wert. `null` in [ketteId] heißt „Keine Kette“,
/// ein fehlender Datensatz heißt „keine Ausnahme“.
class Ausnahme {
  const Ausnahme(this.ketteId);
  final int? ketteId;
  @override
  bool operator ==(Object other) => other is Ausnahme && other.ketteId == ketteId;
  @override
  int get hashCode => ketteId.hashCode;
}

/// Ein Datensatz mit seinem Wert, `null` = gelöscht.
class Satz {
  const Satz(this.art, this.schluessel, this.wert, {this.fassung = 0});
  final Art art;
  final String schluessel;

  /// Je nach [art]: `int` (Tageswechsel oder Kette der Wochenregel), [Ereignis],
  /// [Kette], [Ausnahme], [Tageslauf] oder [Messung].
  final Object? wert;

  /// Zählt die Änderungen dieses Datensatzes. Nur für den Fall, dass der Server
  /// zurückgesetzt wird: Dann gilt die höhere (ADR 0004).
  final int fassung;

  Satz mitFassung(int f) => Satz(art, schluessel, wert, fassung: f);

  (Art, String) get kennung => (art, schluessel);

  Map<String, Object?> toJson() => {'art': art.name, 'schluessel': schluessel, 'inhalt': inhalt, 'fassung': fassung};

  Object? get inhalt => switch (wert) {
        null => null,
        final int zahl => {'wert': zahl},
        final Ereignis e => {'name': e.name, 'archiviert': e.archiviert},
        final Kette k => {'name': k.name, 'farbe': k.farbe, 'sortierung': k.sortierung, 'schritte': k.schritte},
        final Ausnahme a => {'kette': a.ketteId},
        final Tageslauf l => {
            'kette': l.ketteId,
            'ketteName': l.ketteName,
            'schritte': l.schritte,
            'naechster': l.naechster,
            'uebersprungen': l.uebersprungen.toList()..sort(),
          },
        final Messung m => {
            'ereignis': m.ereignisId,
            'start': m.start.millisecondsSinceEpoch,
            'stopp': m.stopp?.millisecondsSinceEpoch,
            'tag': '${m.tag}',
            'ketteName': m.ketteName,
            'schritt': m.schrittPosition,
          },
        final x => throw ArgumentError('Unbekannter Wert: ${x.runtimeType}'),
      };

  /// Liest einen Datensatz und prüft jedes Feld. Wirft eine [FormatException],
  /// wenn etwas nicht stimmt.
  factory Satz.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Datensatz');
    final art = Art.values.asNameMap()[json['art']];
    final schluessel = json['schluessel'];
    if (art == null || schluessel is! String) throw const FormatException('Datensatz');
    return Satz.lesen(art, schluessel, json['inhalt']).mitFassung(_zahl(json['fassung'], 1, _groesste));
  }

  factory Satz.lesen(Art art, String schluessel, Object? inhalt) {
    int? id;
    Tag? tag;
    switch (art) {
      case Art.einstellung:
        _soll(schluessel == 'tageswechsel');
      case Art.wochenregel:
        id = _zahl(int.tryParse(schluessel), 1, 7);
      case Art.ereignis || Art.kette || Art.messung:
        id = _id(int.tryParse(schluessel));
      case Art.tagesausnahme || Art.tageslauf:
        tag = _tag(schluessel);
    }
    _soll(id == null || '$id' == schluessel);
    if (inhalt == null) {
      _soll(art != Art.einstellung);
      return Satz(art, schluessel, null);
    }
    if (inhalt is! Map) throw const FormatException('Inhalt');
    final i = inhalt;
    return Satz(
        art,
        schluessel,
        switch (art) {
          Art.einstellung => _zahl(i['wert'], 0, 360),
          Art.wochenregel => _id(i['wert']),
          Art.ereignis => Ereignis(id: id!, name: _text(i['name']), archiviert: _bool(i['archiviert'])),
          Art.kette => Kette(
              id: id!,
              name: _text(i['name']),
              farbe: _zahl(i['farbe'], 0, 5),
              sortierung: _zahl(i['sortierung'], -_groesste, _groesste),
              schritte: _ids(i['schritte'])),
          Art.tagesausnahme => Ausnahme(_oderNull(i['kette'], _id)),
          Art.tageslauf => Tageslauf(
              tag: tag!,
              ketteId: _oderNull(i['kette'], _id),
              ketteName: _text(i['ketteName']),
              schritte: _ids(i['schritte']),
              naechster: _oderNull(i['naechster'], (x) => _zahl(x, -1, _groesste)),
              uebersprungen: {for (final p in _liste(i['uebersprungen'])) _zahl(p, 0, _groesste)}),
          Art.messung => _messung(id!, i),
        });
  }

  static Messung _messung(int id, Map<Object?, Object?> i) {
    final start = _zeit(i['start']);
    final stopp = _oderNull(i['stopp'], _zeit);
    _soll(stopp == null || stopp.isAfter(start));
    return Messung(
        id: id,
        ereignisId: _id(i['ereignis']),
        start: start,
        stopp: stopp,
        tag: _tag(i['tag']),
        ketteName: _oderNull(i['ketteName'], _text),
        schrittPosition: _oderNull(i['schritt'], (x) => _zahl(x, 0, _groesste)));
  }

  static const _groesste = 9007199254740991;

  static void _soll(bool ok) {
    if (!ok) throw const FormatException('Ungültiger Datensatz');
  }

  static int _zahl(Object? x, int von, int bis) {
    if (x is! int || x < von || x > bis) throw const FormatException('Zahl');
    return x;
  }

  static int _id(Object? x) => _zahl(x, 1, _groesste);
  static DateTime _zeit(Object? x) => 
      DateTime.fromMillisecondsSinceEpoch(_zahl(x, -62135596800000, 253402300799999), isUtc: true);
  static bool _bool(Object? x) => x is bool ? x : throw const FormatException('Wahrheitswert');
  static List<Object?> _liste(Object? x) => x is List ? x : throw const FormatException('Liste');
  static List<int> _ids(Object? x) => [for (final e in _liste(x)) _id(e)];
  static String _text(Object? x) =>
      x is String && x.isNotEmpty && x.length <= 1000 ? x : throw const FormatException('Text');
  static T? _oderNull<T>(Object? x, T Function(Object?) f) => x == null ? null : f(x);
  static Tag _tag(Object? x) {
    if (x is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(x)) throw const FormatException('Tag');
    final t = Tag.parse(x);
    _soll('${t.plusTage(0)}' == x);
    return t;
  }
}

/// Was sich von [alt] nach [neu] geändert hat, in der Reihenfolge zum Senden.
List<Satz> unterschiede(Datenbestand alt, Datenbestand neu) {
  final gesetzt = <Satz>[];
  final weg = <Satz>[];
  void vergleichen<K, V>(Art art, Map<K, V> a, Map<K, V> n, [Object? Function(V)? wert]) {
    if (identical(a, n)) return;
    Object? w(V v) => wert == null ? v : wert(v);
    n.forEach((k, v) {
      final x = w(v);
      if (x == null) return;
      final bisher = a.containsKey(k) ? w(a[k] as V) : null;
      if (!identical(bisher, x) && bisher != x) gesetzt.add(Satz(art, '$k', x));
    });
    for (final k in a.keys) {
      if (w(a[k] as V) != null && (!n.containsKey(k) || w(n[k] as V) == null)) weg.add(Satz(art, '$k', null));
    }
  }

  if (alt.einstellungen != neu.einstellungen) {
    gesetzt.add(Satz(Art.einstellung, 'tageswechsel', neu.tageswechsel));
  }
  vergleichen(Art.ereignis, alt.ereignisse, neu.ereignisse);
  vergleichen(Art.kette, alt.ketten, neu.ketten);
  vergleichen(Art.wochenregel, alt.wochenregel, neu.wochenregel);
  vergleichen(Art.tagesausnahme, alt.tagesausnahmen, neu.tagesausnahmen, Ausnahme.new);
  vergleichen(Art.tageslauf, alt.tageslaeufe, neu.tageslaeufe);
  vergleichen(Art.messung, alt.messungen, neu.messungen);
  // Bei mehreren Sendungen sieht ein anderes Gerät auch die Zwischenstände.
  // Deshalb endet eine Messung, bevor die nächste läuft, und gelöscht wird
  // zuerst, was auf anderes verweist.
  // Ins Archiv kommt ein bekanntes Ereignis erst, wenn keine Kette es mehr hat.
  int rang(Satz s) => switch (s.wert) {
        final Messung m when m.laeuft => 2,
        final Ereignis e when e.archiviert && alt.ereignisse.containsKey(e.id) => 1,
        _ => 0,
      };
  Iterable<Satz> mit(int r) => gesetzt.where((s) => rang(s) == r);
  return [...mit(0), ...mit(1), ...weg.reversed, ...mit(2)];
}

/// [d] mit den Datensätzen [saetze], spätere überschreiben frühere.
Datenbestand mitSaetzen(Datenbestand d, Iterable<Satz> saetze) {
  if (saetze.isEmpty) return d;
  var einstellungen = d.einstellungen;
  final ereignisse = Map.of(d.ereignisse);
  final ketten = Map.of(d.ketten);
  final wochenregel = Map.of(d.wochenregel);
  final ausnahmen = Map.of(d.tagesausnahmen);
  final laeufe = Map.of(d.tageslaeufe);
  final messungen = Map.of(d.messungen);
  for (final s in saetze) {
    final w = s.wert;
    void setzen<K, V>(Map<K, V> m, K k, V Function() v) => w == null ? m.remove(k) : m[k] = v();
    switch (s.art) {
      case Art.einstellung:
        einstellungen = Einstellungen(tageswechsel: w == null ? standardTageswechsel : w as int);
      case Art.ereignis:
        setzen(ereignisse, int.parse(s.schluessel), () => w as Ereignis);
      case Art.kette:
        setzen(ketten, int.parse(s.schluessel), () => w as Kette);
      case Art.wochenregel:
        setzen<int, int?>(wochenregel, int.parse(s.schluessel), () => w as int);
      case Art.tagesausnahme:
        setzen(ausnahmen, Tag.parse(s.schluessel), () => (w as Ausnahme).ketteId);
      case Art.tageslauf:
        setzen(laeufe, Tag.parse(s.schluessel), () => w as Tageslauf);
      case Art.messung:
        setzen(messungen, int.parse(s.schluessel), () => w as Messung);
    }
  }
  return d.kopie(
      einstellungen: einstellungen,
      ereignisse: ereignisse,
      ketten: ketten,
      wochenregel: wochenregel,
      tagesausnahmen: ausnahmen,
      tageslaeufe: laeufe,
      messungen: messungen);
}

/// Der Wert zu einer Kennung in [d], `null` = gibt es nicht.
Object? satzWert(Datenbestand d, Art art, String schluessel) => switch (art) {
      Art.einstellung => d.tageswechsel,
      Art.ereignis => d.ereignisse[int.parse(schluessel)],
      Art.kette => d.ketten[int.parse(schluessel)],
      Art.wochenregel => d.wochenregel[int.parse(schluessel)],
      Art.tagesausnahme => switch (Tag.parse(schluessel)) {
          final t when d.tagesausnahmen.containsKey(t) => Ausnahme(d.tagesausnahmen[t]),
          _ => null,
        },
      Art.tageslauf => d.tageslaeufe[Tag.parse(schluessel)],
      Art.messung => d.messungen[int.parse(schluessel)],
    };
