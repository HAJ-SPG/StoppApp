import 'dart:async';

import 'abgleich_stand.dart';
import 'datenbestand.dart';
import 'datensatz.dart';
import 'fehler.dart';
import 'modelle.dart';
import 'protokoll.dart';
import 'tag.dart';
import 'tageskette.dart';
import 'tageslauf_logik.dart';
import 'uhr.dart';
import 'verwendung.dart';
import 'zusammenfuehren.dart';

/// Schreibt Datenbestände dauerhaft. Die Datenschicht implementiert das mit
/// drift; Tests nutzen [SpeicherImSpeicher].
abstract class Speicher {
  Future<Datenbestand> laden();
  Future<void> speichern(Datenbestand alt, Datenbestand neu);
}

class SpeicherImSpeicher implements Speicher {
  SpeicherImSpeicher([this.stand = const Datenbestand()]);
  Datenbestand stand;
  @override
  Future<Datenbestand> laden() async => stand;
  @override
  Future<void> speichern(Datenbestand alt, Datenbestand neu) async => stand = neu;
}

/// Kennzeichnet eine Änderung, die man rückgängig machen kann.
class Aenderung {
  const Aenderung(this.version);
  final int version;
}

enum EntfernenErgebnis { archiviert, geloescht }

/// Die Fachlogik der StoppApp. Hält den aktuellen [Datenbestand], führt
/// Aktionen aus, speichert und meldet nach jeder Änderung „Zustand geändert“.
class StoppDienst {
  // ignore: prefer_initializing_formals
  StoppDienst({required Datenbestand daten, required this.uhr, this.speicher})
      : _daten = daten,
        _geschrieben = daten;

  final Uhr uhr;
  final Speicher? speicher;
  Datenbestand _daten;
  Datenbestand get daten => _daten;

  final List<void Function()> _beobachter = [];
  int _version = 0;
  Datenbestand? _vorher;
  int? _rueckgaengigVersion;
  Future<void> _schreiben = Future.value();

  /// Der Stand, der sicher im Speicher liegt. Nach einem Schreibfehler rechnet
  /// der nächste Versuch die Unterschiede von hier aus, damit nichts fehlt.
  Datenbestand _geschrieben;
  Object? _speicherFehler;
  bool _geschlossen = false;

  /// Der letzte Schreibfehler, solange der aktuelle Stand nicht gespeichert ist.
  Object? get speicherFehler => _speicherFehler;

  /// `false`, solange eine Änderung noch unterwegs ist oder ihr Schreiben scheiterte.
  bool get allesGespeichert =>
      speicher == null || (_speicherFehler == null && identical(_geschrieben, _daten));

  /// Wartet, bis alle Änderungen geschrieben sind.
  Future<void> get gespeichert => _schreiben;

  DateTime get jetzt => uhr.jetzt();
  Tag get heute => tagFuer(jetzt, _daten.tageswechsel);
  HeuteZustand get heuteZustand => heuteZustandVon(_daten, jetzt);

  // ---------------------------------------------------------------- Beobachter

  /// Punkt, an dem nach jeder Änderung „Zustand geändert“ gemeldet wird.
  /// Daran hängt auch der Widget-Schnappschuss (Spec Abschnitt 11).
  void beobachten(void Function() f) => _beobachter.add(f);
  void nichtMehrBeobachten(void Function() f) => _beobachter.remove(f);

  void _setzen(Datenbestand neu, {bool rueckgaengig = true}) {
    final alt = _daten;
    if (_geschlossen || identical(alt, neu)) return;
    _daten = neu;
    if (rueckgaengig) {
      _version++;
      _vorher = alt;
      _rueckgaengigVersion = _version;
    }
    _schreibenPlanen(neu);
    _melden();
  }

  void _melden() {
    for (final f in List.of(_beobachter)) {
      f();
    }
  }

  void _schreibenPlanen(Datenbestand ziel) {
    final s = speicher;
    if (s == null) return;
    _schreiben = _schreiben.then((_) async {
      // Nach einem Fehler zählt auch der alte Stand nicht als gespeichert: Er kann
      // teilweise überschrieben sein (z. B. nach „Rückgängig“).
      if (_geschlossen || (identical(_geschrieben, ziel) && _speicherFehler == null)) return;
      try {
        await s.speichern(_geschrieben, ziel);
        _geschrieben = ziel;
        if (_speicherFehler != null) {
          _speicherFehler = null;
          _melden();
        }
      } catch (e) {
        if (_geschlossen) return;
        _speicherFehler = e;
        _melden();
      }
    });
  }

  /// Versucht nach einem Schreibfehler noch einmal, den aktuellen Stand zu speichern.
  Future<void> erneutSpeichern() {
    _schreibenPlanen(_daten);
    return _schreiben;
  }

  bool get geschlossen => _geschlossen;

  /// Bekommt Sätze über Messungen, die „Rückgängig“ nach einem Abgleich kürzen musste.
  void Function(List<String> hinweise)? beiHinweis;

  /// Ab jetzt wird nichts mehr geschrieben (ein anderer Tab hat übernommen).
  void schliessen() => _geschlossen = true;

  Aenderung _aendern(Datenbestand Function(Datenbestand d) f, {bool tagZuerst = true}) {
    if (tagZuerst) tagesSicherstellen();
    _setzen(f(_ohneKuenftigeLaeufe(_daten, heute)));
    // Bekommt heute durch die Änderung eine Kette, gilt sie sofort.
    tagesSicherstellen();
    return Aenderung(_version);
  }

  /// Macht die Änderung [a] rückgängig, wenn seitdem nichts anderes geändert wurde.
  bool rueckgaengig(Aenderung a) {
    final v = _vorher;
    if (v == null || a.version != _rueckgaengigVersion) return false;
    _vorher = null;
    _rueckgaengigVersion = null;
    _version++;
    final stand = _daten.abgleich;
    // Der Abgleich ist inzwischen vielleicht weiter, er wird nicht zurückgenommen.
    if (stand == null) {
      _setzen(v, rueckgaengig: false);
    } else {
      final ergebnis = bereinigen(v.kopie(abgleich: stand), ersatz: [_daten]);
      _setzen(ergebnis.daten, rueckgaengig: false);
      if (ergebnis.hinweise.isNotEmpty) beiHinweis?.call(ergebnis.hinweise);
    }
    tagesSicherstellen();
    return true;
  }

  bool kannRueckgaengig(Aenderung a) => _vorher != null && a.version == _rueckgaengigVersion;

  /// Mit Abgleich zufällig, weil zwei Geräte sonst dieselbe ID vergäben,
  /// ohne Abgleich höchste ID + 1.
  int _neueId(Iterable<int> vorhandene) {
    if (_daten.abgleich == null) return naechsteId(vorhandene);
    final belegt = vorhandene.toSet();
    var id = zufallsId();
    while (belegt.contains(id)) {
      id = zufallsId();
    }
    return id;
  }

  // ---------------------------------------------------------------- Abgleich

  /// Übernimmt einen zusammengeführten Stand. „Rückgängig“ für die letzte
  /// Änderung nimmt danach nur diese zurück, nicht das, was vom Server kam.
  void abgleichUebernehmen(Datenbestand neu) {
    final vorher = _vorher;
    if (vorher != null) {
      final fremd = unterschiede(_daten, neu);
      final eigene = {for (final s in unterschiede(vorher, _daten)) s.kennung};
      final danach = mitSaetzen(vorher, fremd);
      // Beim Vereinen gleicher Namen kann ein Ereignis eine andere ID bekommen haben.
      final verwendet = {
        ...danach.messungen.values.map((m) => m.ereignisId),
        ...danach.ketten.values.expand((k) => k.schritte),
        ...danach.tageslaeufe.values.expand((l) => l.schritte),
      };
      if (fremd.any((s) => eigene.contains(s.kennung)) ||
          verwendet.any((e) => !danach.ereignisse.containsKey(e) && !neu.ereignisse.containsKey(e))) {
        _vorher = null;
        _rueckgaengigVersion = null;
      } else {
        _vorher = danach;
      }
    }
    _setzen(neu, rueckgaengig: false);
  }

  /// Merkt sich nur den Fortschritt des Abgleichs, die Daten bleiben.
  void abgleichStandSetzen(AbgleichStand stand) => _setzen(_daten.kopie(abgleich: stand), rueckgaengig: false);

  /// Entfernt alle Daten von diesem Gerät, der Server behält seine.
  void geraetLeeren() {
    _vorher = null;
    _rueckgaengigVersion = null;
    _version++;
    _setzen(Datenbestand(abgleich: _daten.abgleich == null ? null : AbgleichStand(geraet: zufallsKennung())),
        rueckgaengig: false);
  }

  // ---------------------------------------------------------------- Tageslauf

  /// Legt beim ersten Öffnen oder der ersten Aktion eines Tages den
  /// Tageslauf als Schnappschuss der Tageskette an.
  void tagesSicherstellen() {
    final tag = heute;
    if (_daten.tageslaeufe.containsKey(tag)) return;
    final lauf = _tageslaufAus(_daten, tag);
    if (lauf == null) return;
    _setzen(_mitLauf(_daten, lauf), rueckgaengig: false);
  }

  /// Verstellt man den Tageswechsel oder die Uhr zurück, gibt es schon einen
  /// Tageslauf für morgen. Ohne Fortschritt entsteht er am Tag selbst neu,
  /// sonst kämen Änderungen für morgen nicht an.
  static Datenbestand _ohneKuenftigeLaeufe(Datenbestand d, Tag heute) {
    final weg = {
      for (final l in d.tageslaeufe.values)
        if (l.tag.istNach(heute) &&
            l.uebersprungen.isEmpty &&
            !d.messungen.values.any((m) => m.tag == l.tag))
          l.tag,
    };
    if (weg.isEmpty) return d;
    return d.kopie(tageslaeufe: Map.of(d.tageslaeufe)..removeWhere((t, _) => weg.contains(t)));
  }

  static Tageslauf? _tageslaufAus(Datenbestand d, Tag tag) {
    final k = tageskette(d, tag).kette;
    if (k == null) return null;
    return Tageslauf(tag: tag, ketteId: k.id, ketteName: k.name, schritte: List.of(k.schritte),
        naechster: k.schritte.isEmpty ? Tageslauf.mitwachsend : null);
  }

  /// Legt den Tageslauf von heute neu an, wenn sich die Tageskette geändert hat.
  static Datenbestand _tageslaufErneuern(Datenbestand d, Tag tag) {
    final alt = d.tageslaeufe[tag];
    final k = tageskette(d, tag).kette;
    if (alt != null && k != null && alt.ketteId == k.id) return d;
    if (alt == null && k == null) return d;
    final neu = _tageslaufAus(d, tag);
    if (neu == null) return d.kopie(tageslaeufe: Map.of(d.tageslaeufe)..remove(tag));
    return _mitLauf(d, neu);
  }

  /// Setzt [lauf] und zählt an diesem Tag schon Gemessenes mit.
  static Datenbestand _mitLauf(Datenbestand d, Tageslauf lauf) => d.kopie(
        tageslaeufe: {...d.tageslaeufe, lauf.tag: lauf},
        messungen: {...d.messungen, ..._zugeordnet(d.messungenAm(lauf.tag), lauf)},
      );

  /// Ordnet das schon Gemessene den Schritten der neuen Kette zu. Die alten
  /// Positionen stammen aus einer anderen Kette und meinen andere Ereignisse.
  static Map<int, Messung> _zugeordnet(List<Messung> messungen, Tageslauf lauf) {
    final frei = {for (var p = 0; p < lauf.schritte.length; p++) p};
    final ergebnis = <int, Messung>{};
    for (final m in messungen) {
      final p = frei.where((p) => lauf.schritte[p] == m.ereignisId).firstOrNull;
      frei.remove(p);
      ergebnis[m.id] = m.kopie(schrittPosition: p, schrittPositionLoeschen: p == null);
    }
    return ergebnis;
  }

  // ---------------------------------------------------------------- Heute

  Datenbestand _mitMessung(Datenbestand d, Messung m) =>
      d.kopie(messungen: {...d.messungen, m.id: m});

  /// Startzeit jetzt. Wurde die Uhr zurückgestellt und liegt „jetzt“ in einer
  /// schon gemessenen Zeit, beginnt die neue Messung an deren Ende.
  DateTime _startJetzt() => _nachFertigen(jetzt.toUtc());

  DateTime _nachFertigen(DateTime start) {
    final fertige = _daten.messungen.values.where((m) => !m.laeuft).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    for (final m in fertige) {
      if (!m.start.isAfter(start) && m.stopp!.isAfter(start)) start = m.stopp!;
    }
    return start;
  }

  void _keineLaufende() {
    if (_daten.laufendeMessung != null) throw const FachFehler('Es läuft schon eine Messung.');
  }

  /// Der große Button: stoppt die laufende Messung oder startet den nächsten Schritt.
  Aenderung knopfDruecken() =>
      _daten.laufendeMessung != null ? stoppen() : starten();

  /// Startet den nächsten Schritt der Kette, zum Zeitpunkt [zeit] (sonst jetzt).
  Aenderung starten({DateTime? zeit}) {
    tagesSicherstellen();
    _keineLaufende();
    final z = heuteZustand;
    final n = z.naechster;
    final lauf = z.tageslauf;
    if (n == null || lauf == null) throw const FachFehler('Kein Schritt zum Starten.');
    return _aendern((d) {
      final m = Messung(
        id: _neueId(d.messungen.keys),
        ereignisId: lauf.schritte[n],
        start: zeit?.toUtc() ?? _startJetzt(),
        tag: z.tag,
        ketteName: lauf.ketteName,
        schrittPosition: n,
      );
      return _mitMessung(d, m).kopie(tageslaeufe: {
        ...d.tageslaeufe,
        z.tag: lauf.kopie(naechsterLoeschen: true),
      });
    });
  }

  /// Stoppt die laufende Messung zum Zeitpunkt [zeit] (sonst jetzt).
  Aenderung stoppen({DateTime? zeit}) {
    final m = _daten.laufendeMessung;
    if (m == null) throw const FachFehler('Es läuft keine Messung.');
    var stopp = (zeit ?? jetzt).toUtc();
    if (!stopp.isAfter(m.start)) stopp = m.start.add(const Duration(seconds: 1));
    return _aendern((d) => _mitMessung(d, m.kopie(stopp: _stoppVorNaechster(m, stopp))));
  }

  /// Wurde die Uhr zurückgestellt, kann nach der laufenden Messung [m] schon
  /// eine fertige liegen. Dann endet [m] spätestens an deren Start.
  DateTime _stoppVorNaechster(Messung m, DateTime stopp) {
    var ende = stopp;
    for (final andere in _daten.messungen.values) {
      if (andere.start.isAfter(m.start) && andere.start.isBefore(ende)) ende = andere.start;
    }
    return ende;
  }

  /// Markiert den nächsten Schritt als übersprungen.
  Aenderung ueberspringen() {
    tagesSicherstellen();
    final z = heuteZustand;
    final n = z.naechster;
    final lauf = z.tageslauf;
    if (n == null || lauf == null) throw const FachFehler('Kein Schritt zum Überspringen.');
    return _aendern((d) => d.kopie(tageslaeufe: {
          ...d.tageslaeufe,
          z.tag: lauf.kopie(
            uebersprungen: {...lauf.uebersprungen, n},
            naechsterLoeschen: lauf.naechster == n || lauf.waechstMit,
          ),
        }));
  }

  /// Macht einen offenen oder übersprungenen Schritt zum nächsten.
  Aenderung naechstesWaehlen(int position) {
    tagesSicherstellen();
    final z = heuteZustand;
    final lauf = z.tageslauf;
    if (lauf == null || position < 0 || position >= z.schritte.length || !z.schritte[position].waehlbar) {
      throw const FachFehler('Dieser Schritt kann nicht gewählt werden.');
    }
    return _aendern((d) => d.kopie(tageslaeufe: {
          ...d.tageslaeufe,
          z.tag: lauf.kopie(naechster: position),
        }));
  }

  /// Startet sofort ein beliebiges Ereignis außerhalb der Kette.
  Aenderung einschieben(int ereignisId) {
    tagesSicherstellen();
    _keineLaufende();
    final e = _daten.ereignisse[ereignisId];
    if (e == null || e.archiviert) throw const FachFehler('Unbekanntes Ereignis.');
    return _aendern((d) => _einschiebenIn(d, ereignisId));
  }

  /// Legt ein neues Ereignis an und schiebt es sofort ein.
  Aenderung einschiebenNeu(String name) {
    tagesSicherstellen();
    _keineLaufende();
    return _aendern((d) {
      final (d2, id) = _ereignisAnlegenIn(d, name);
      return _einschiebenIn(d2, id);
    });
  }

  /// Mit der ersten Messung steht der Tageslauf fest (SPEC Abschnitt 9).
  static Datenbestand _tageslaufFest(Datenbestand d, Tag tag) {
    final lauf = d.tageslaeufe[tag];
    if (lauf == null || !lauf.waechstMit || lauf.schritte.isEmpty) return d;
    return d.kopie(tageslaeufe: {...d.tageslaeufe, tag: lauf.kopie(naechsterLoeschen: true)});
  }

  Datenbestand _einschiebenIn(Datenbestand d, int ereignisId) {
    final tag = heute;
    final lauf = d.tageslaeufe[tag];
    return _mitMessung(
      _tageslaufFest(d, tag),
      Messung(
        id: _neueId(d.messungen.keys),
        ereignisId: ereignisId,
        start: _startJetzt(),
        tag: tag,
        ketteName: lauf?.ketteName,
      ),
    );
  }

  Messung _laufende() {
    final m = _daten.laufendeMessung;
    if (m == null) throw const FachFehler('Es läuft keine Messung.');
    return m;
  }

  /// Kann „Gestoppt vor [vor]“ angeboten werden?
  bool kannGestopptVor(Duration vor) {
    final m = _daten.laufendeMessung;
    return m != null && jetzt.subtract(vor).isAfter(m.start);
  }

  /// Stoppt mit Stopp = jetzt − [vor].
  Aenderung gestopptVor(Duration vor) {
    final m = _laufende();
    final stopp = jetzt.subtract(vor).toUtc();
    if (!stopp.isAfter(m.start)) {
      throw const FachFehler('Die Messung läuft noch nicht so lange.');
    }
    return _aendern((d) => _mitMessung(d, m.kopie(stopp: _stoppVorNaechster(m, stopp))));
  }

  /// Setzt Start = jetzt − [vor], höchstens bis zum Stopp der vorigen Messung.
  Aenderung begonnenVor(Duration vor) {
    final m = _laufende();
    var start = jetzt.subtract(vor).toUtc();
    for (final andere in _daten.messungen.values) {
      if (andere.id == m.id || andere.laeuft) continue;
      // vorige Messung = begann vor der laufenden
      final stopp = andere.stopp!;
      if (!andere.start.isAfter(m.start) && stopp.isAfter(start)) start = stopp;
    }
    // Nach einer zurückgestellten Uhr kann dort auch eine spätere liegen.
    start = _nachFertigen(start);
    return _aendern((d) => _mitMessung(d, _begonnenAm(d, m, start)));
  }

  /// [m] mit neuem Start. Liegt er jenseits des Tageswechsels, zählt die
  /// Messung zum anderen Tag und misst dort dessen offenen Schritt, falls es ihn gibt.
  static Messung _begonnenAm(Datenbestand d, Messung m, DateTime start) {
    final tag = tagFuer(start, d.tageswechsel);
    if (tag == tagFuer(m.start, d.tageswechsel) || tag == m.tag) return m.kopie(start: start);
    final lauf = d.tageslaeufe[tag];
    final schritt = lauf == null || m.schrittPosition == null
        ? null
        : schrittStatus(lauf, d.messungenAm(tag))
            .where((s) => s.waehlbar && s.ereignisId == m.ereignisId)
            .firstOrNull;
    return Messung(
      id: m.id,
      ereignisId: m.ereignisId,
      start: start,
      tag: tag,
      ketteName: lauf?.ketteName ?? tageskette(d, tag).kette?.name,
      schrittPosition: schritt?.position,
    );
  }

  /// Löscht die laufende Messung; ihr Schritt ist wieder offen.
  Aenderung verwerfen() {
    final m = _laufende();
    return _aendern((d) => d.kopie(messungen: Map.of(d.messungen)..remove(m.id)));
  }

  // ---------------------------------------------------------------- Kalender

  /// Setzt für [tage] eine Tagesausnahme ([ketteId] `null` = „Keine Kette“).
  Aenderung ketteFuerTageSetzen(Iterable<Tag> tage, int? ketteId) {
    if (ketteId != null && !_daten.ketten.containsKey(ketteId)) {
      throw const FachFehler('Unbekannte Kette.');
    }
    final liste = tage.toList();
    return _aendern((d) {
      var neu = d.kopie(tagesausnahmen: {...d.tagesausnahmen, for (final t in liste) t: ketteId});
      // Nach einem verstellten Tageswechsel kann auch morgen schon einen Lauf haben.
      for (final t in liste.where((t) => !t.istVor(heute) && (t == heute || d.tageslaeufe.containsKey(t)))) {
        neu = _tageslaufErneuern(neu, t);
      }
      return neu;
    });
  }

  /// Entfernt die Tagesausnahmen von [tage] („Wochenregel verwenden“).
  Aenderung wochenregelVerwenden(Iterable<Tag> tage) {
    final liste = tage.toList();
    return _aendern((d) {
      var neu = d.kopie(tagesausnahmen: Map.of(d.tagesausnahmen)..removeWhere((t, _) => liste.contains(t)));
      for (final t in liste.where((t) => !t.istVor(heute) && d.tagesausnahmen.containsKey(t))) {
        if (t == heute || d.tageslaeufe.containsKey(t)) neu = _tageslaufErneuern(neu, t);
      }
      return neu;
    });
  }

  /// Setzt die Wochenregel (Wochentag 1–7 → Kette oder `null`).
  Aenderung wochenregelSetzen(Map<int, int?> regel) => _aendern((d) => d.kopie(wochenregel: {
        for (var w = 1; w <= 7; w++)
          if (regel[w] != null) w: regel[w],
      }));

  Aenderung messungNachtragen({
    required Tag tag,
    required int ereignisId,
    required DateTime start,
    required DateTime stopp,
  }) {
    pruefeMessung(_daten, start: start, stopp: stopp, jetzt: jetzt);
    final e = _daten.ereignisse[ereignisId];
    if (e == null) throw const FachFehler('Unbekanntes Ereignis.');
    tagesSicherstellen();
    final position = nachtragungsSchritt(_daten, tag, ereignisId, heute: heute);
    return _aendern((d) => _mitMessung(
          _tageslaufFest(d, tag),
          Messung(
            id: _neueId(d.messungen.keys),
            ereignisId: ereignisId,
            start: start.toUtc(),
            stopp: stopp.toUtc(),
            tag: tag,
            ketteName: d.tageslaeufe[tag]?.ketteName ?? tageskette(d, tag).kette?.name,
            schrittPosition: position,
          ),
        ));
  }

  Aenderung messungBearbeiten({
    required int id,
    required int ereignisId,
    required DateTime start,
    required DateTime stopp,
  }) {
    final m = _daten.messungen[id];
    if (m == null) throw const FachFehler('Unbekannte Messung.');
    if (m.laeuft) throw const FachFehler('Die laufende Messung wird auf dem Haupt-Screen korrigiert.');
    if (!_daten.ereignisse.containsKey(ereignisId)) throw const FachFehler('Unbekanntes Ereignis.');
    pruefeMessung(_daten, start: start, stopp: stopp, jetzt: jetzt, ignorieren: id);
    if (ereignisId == m.ereignisId) {
      return _aendern(
          (d) => _mitMessung(d, m.kopie(start: start.toUtc(), stopp: stopp.toUtc())));
    }
    // Neues Ereignis: Der alte Schritt wird frei, der neue folgt der Nachtragungs-Regel.
    tagesSicherstellen();
    final position = nachtragungsSchritt(_daten, m.tag, ereignisId, heute: heute, ignorieren: id);
    return _aendern((d) => _mitMessung(
        d,
        m.kopie(
          ereignisId: ereignisId,
          start: start.toUtc(),
          stopp: stopp.toUtc(),
          schrittPosition: position,
          schrittPositionLoeschen: position == null,
        )));
  }

  Aenderung messungLoeschen(int id) {
    final m = _daten.messungen[id];
    if (m == null) throw const FachFehler('Unbekannte Messung.');
    return _aendern((d) => d.kopie(messungen: Map.of(d.messungen)..remove(id)));
  }

  // ---------------------------------------------------------------- Editor: Ereignisse

  static void _namePruefen(String name, Iterable<String> vorhandene, String art, {String? bisher}) {
    if (name.isEmpty) throw const FachFehler('Der Name darf nicht leer sein.');
    if (name != bisher && name.runes.length > maxNameLaenge) {
      throw const FachFehler('Der Name darf höchstens $maxNameLaenge Zeichen haben.');
    }
    final klein = name.toLowerCase();
    if (vorhandene.any((n) => n.toLowerCase() == klein)) {
      throw FachFehler('$art „$name“ gibt es schon.');
    }
  }

  (Datenbestand, int) _ereignisAnlegenIn(Datenbestand d, String roh) {
    final name = nameNormal(roh);
    _namePruefen(name, d.ereignisse.values.map((e) => e.name), 'Ein Ereignis');
    // Verweist noch etwas auf eine frühere ID, bekommt sie kein anderes Ereignis.
    final id = _neueId([
      ...d.ereignisse.keys,
      ...d.messungen.values.map((m) => m.ereignisId),
      ...d.tageslaeufe.values.expand((l) => l.schritte),
    ]);
    return (d.kopie(ereignisse: {...d.ereignisse, id: Ereignis(id: id, name: name)}), id);
  }

  /// Legt ein Ereignis an und führt damit [f] aus, als eine einzige Änderung.
  /// Scheitert [f], gibt es auch das Ereignis nicht.
  Aenderung mitNeuemEreignis(String name, Aenderung Function(int id) f) {
    tagesSicherstellen();
    final vorher = _daten;
    final (_, id) = ereignisAnlegen(name);
    try {
      final a = f(id);
      _vorher = vorher;
      return a;
    } catch (_) {
      _vorher = null;
      _rueckgaengigVersion = null;
      _setzen(vorher, rueckgaengig: false);
      rethrow;
    }
  }

  (Aenderung, int) ereignisAnlegen(String name) {
    late int id;
    final a = _aendern((d) {
      final (neu, i) = _ereignisAnlegenIn(d, name);
      id = i;
      return neu;
    });
    return (a, id);
  }

  Aenderung ereignisUmbenennen(int id, String roh) {
    final e = _daten.ereignisse[id];
    if (e == null) throw const FachFehler('Unbekanntes Ereignis.');
    final name = nameNormal(roh);
    _namePruefen(name, _daten.ereignisse.values.where((x) => x.id != id).map((x) => x.name), 'Ein Ereignis');
    return _aendern((d) => d.kopie(ereignisse: {...d.ereignisse, id: e.kopie(name: name)}));
  }

  bool hatMessungen(int ereignisId) => _daten.messungen.values.any((m) => m.ereignisId == ereignisId);

  /// Wird [ereignisId] beim Entfernen archiviert statt gelöscht? Das gilt mit
  /// Messungen und solange ein Tageslauf darauf verweist (heute noch messbar,
  /// an vergangenen Tagen nachtragbar).
  bool wirdArchiviert(int ereignisId) =>
      hatMessungen(ereignisId) || _daten.tageslaeufe.values.any((l) => l.schritte.contains(ereignisId));

  /// Entfernt ein Ereignis aus allen Ketten und archiviert oder löscht es,
  /// siehe [wirdArchiviert].
  (Aenderung, EntfernenErgebnis) ereignisEntfernen(int id) {
    final e = _daten.ereignisse[id];
    if (e == null) throw const FachFehler('Unbekanntes Ereignis.');
    final archivieren = wirdArchiviert(id);
    final a = _aendern((d) {
      final ketten = {
        for (final k in d.ketten.values)
          k.id: k.schritte.contains(id) ? k.kopie(schritte: k.schritte.where((x) => x != id).toList()) : k,
      };
      final ereignisse = Map.of(d.ereignisse);
      if (archivieren) {
        ereignisse[id] = e.kopie(archiviert: true);
      } else {
        ereignisse.remove(id);
      }
      return d.kopie(ereignisse: ereignisse, ketten: ketten);
      // Sonst verwiese ein gerade erst angelegter Tageslauf auf das gelöschte Ereignis.
    }, tagZuerst: archivieren);
    return (a, archivieren ? EntfernenErgebnis.archiviert : EntfernenErgebnis.geloescht);
  }

  Aenderung ereignisWiederherstellen(int id) {
    final e = _daten.ereignisse[id];
    if (e == null) throw const FachFehler('Unbekanntes Ereignis.');
    return _aendern((d) => d.kopie(ereignisse: {...d.ereignisse, id: e.kopie(archiviert: false)}));
  }

  // ---------------------------------------------------------------- Editor: Ketten

  static void _farbePruefen(int farbe) {
    if (farbe < 0 || farbe > 5) throw const FachFehler('Ungültige Farbe.');
  }

  (Aenderung, int) ketteAnlegen(String roh, int farbe) {
    final name = nameNormal(roh);
    _namePruefen(name, _daten.ketten.values.map((k) => k.name), 'Eine Kette');
    _farbePruefen(farbe);
    final id = _naechsteKettenId();
    final sort = naechsteId(_daten.ketten.values.map((k) => k.sortierung));
    final a = _aendern((d) => d.kopie(
        ketten: {...d.ketten, id: Kette(id: id, name: name, farbe: farbe, sortierung: sort)}));
    return (a, id);
  }

  /// Auch IDs, die nur noch in Tagesläufen stehen, werden nicht neu vergeben.
  int _naechsteKettenId() =>
      _neueId([..._daten.ketten.keys, ..._daten.tageslaeufe.values.map((l) => l.ketteId).nonNulls]);

  Kette _kette(int id) {
    final k = _daten.ketten[id];
    if (k == null) throw const FachFehler('Unbekannte Kette.');
    return k;
  }

  Aenderung ketteBearbeiten(int id, {required String name, required int farbe}) {
    final k = _kette(id);
    final n = nameNormal(name);
    _namePruefen(n, _daten.ketten.values.where((x) => x.id != id).map((x) => x.name), 'Eine Kette', bisher: k.name);
    _farbePruefen(farbe);
    return _aendern((d) => d.kopie(ketten: {...d.ketten, id: k.kopie(name: n, farbe: farbe)}));
  }

  (Aenderung, int) ketteDuplizieren(int id) {
    final k = _kette(id);
    final namen = _daten.ketten.values.map((x) => x.name.toLowerCase()).toSet();
    String mit(String zusatz) =>
        '${String.fromCharCodes(k.name.runes.take(maxNameLaenge - zusatz.length)).trimRight()}$zusatz';
    var name = mit(' (Kopie)');
    for (var i = 2; namen.contains(name.toLowerCase()); i++) {
      name = mit(' (Kopie $i)');
    }
    final neuId = _naechsteKettenId();
    final a = _aendern((d) {
      final sortiert = d.kettenSortiert;
      final ketten = <int, Kette>{};
      var s = 0;
      for (final x in sortiert) {
        ketten[x.id] = x.kopie(sortierung: s++);
        if (x.id == id) {
          ketten[neuId] = Kette(
              id: neuId, name: name, farbe: k.farbe, sortierung: s++, schritte: List.of(k.schritte));
        }
      }
      return d.kopie(ketten: ketten);
    });
    return (a, neuId);
  }

  /// Löscht eine Kette. Tage in Wochenregel und Tagesausnahmen bekommen
  /// [ersatz] (oder keine Kette). Messungen und der Tageslauf von heute bleiben.
  Aenderung ketteLoeschen(int id, {int? ersatz}) {
    _kette(id);
    if (ersatz == id) throw const FachFehler('Die Ersatzkette muss eine andere sein.');
    if (ersatz != null) _kette(ersatz);
    return _aendern((d) {
      final regel = <int, int?>{};
      d.wochenregel.forEach((w, k) {
        final neu = k == id ? ersatz : k;
        if (neu != null) regel[w] = neu;
      });
      final ausnahmen = {
        for (final e in d.tagesausnahmen.entries) e.key: e.value == id ? ersatz : e.value,
      };
      return d.kopie(
        ketten: Map.of(d.ketten)..remove(id),
        wochenregel: regel,
        tagesausnahmen: ausnahmen,
        tageslaeufe: {
          for (final e in d.tageslaeufe.entries) e.key: e.value.ketteId == id ? e.value.ohneKette() : e.value,
        },
      );
    });
  }

  Aenderung _schritteAendern(int ketteId, List<int> Function(List<int>) f) {
    final k = _kette(ketteId);
    return _aendern((d) => _mitSchritten(d, k, f(List.of(k.schritte))));
  }

  /// Setzt die Schritte einer Kette. War sie leer, als sie heute zugewiesen
  /// wurde, bekommt auch der Tageslauf sie, solange er keinen Fortschritt hat.
  Datenbestand _mitSchritten(Datenbestand d, Kette k, List<int> schritte) {
    final neu = d.kopie(ketten: {...d.ketten, k.id: k.kopie(schritte: schritte)});
    final tag = heute;
    final lauf = d.tageslaeufe[tag];
    if (lauf == null || lauf.ketteId != k.id || !lauf.waechstMit) return neu;
    return _mitLauf(
        neu,
        Tageslauf(
            tag: tag, ketteId: k.id, ketteName: k.name, schritte: schritte, naechster: Tageslauf.mitwachsend));
  }

  Aenderung schrittHinzufuegen(int ketteId, int ereignisId) {
    final e = _daten.ereignisse[ereignisId];
    if (e == null || e.archiviert) throw const FachFehler('Unbekanntes Ereignis.');
    return _schritteAendern(ketteId, (s) => s..add(ereignisId));
  }

  /// „+ „xyz“ als neues Ereignis anlegen“ und als Schritt einfügen.
  Aenderung schrittHinzufuegenNeu(int ketteId, String name) {
    final k = _kette(ketteId);
    return _aendern((d) {
      final (d2, id) = _ereignisAnlegenIn(d, name);
      return _mitSchritten(d2, k, [...k.schritte, id]);
    });
  }

  /// „wiederherstellen und einfügen“ für ein archiviertes Ereignis.
  Aenderung schrittWiederherstellenUndEinfuegen(int ketteId, int ereignisId) {
    final k = _kette(ketteId);
    final e = _daten.ereignisse[ereignisId];
    if (e == null) throw const FachFehler('Unbekanntes Ereignis.');
    return _aendern((d) => _mitSchritten(
        d.kopie(ereignisse: {...d.ereignisse, ereignisId: e.kopie(archiviert: false)}),
        k,
        [...k.schritte, ereignisId]));
  }

  Aenderung schrittEntfernen(int ketteId, int position) => _schritteAendern(ketteId, (s) {
        if (position < 0 || position >= s.length) throw const FachFehler('Unbekannter Schritt.');
        return s..removeAt(position);
      });

  /// Verschiebt den Schritt an [von] so, dass er danach an [nach] steht.
  Aenderung schrittVerschieben(int ketteId, int von, int nach) => _schritteAendern(ketteId, (s) {
        if (von < 0 || von >= s.length || nach < 0 || nach >= s.length) {
          throw const FachFehler('Unbekannter Schritt.');
        }
        final e = s.removeAt(von);
        return s..insert(nach, e);
      });

  /// Hinweis im Editor, wenn die Kette heute läuft: (erledigt, gesamt) oder `null`.
  (int, int)? laeuftHeute(int ketteId) {
    final z = heuteZustandVon(_daten, jetzt);
    final lauf = z.tageslauf;
    if (lauf == null || lauf.ketteId != ketteId || lauf.waechstMit) return null;
    return (z.erledigt, z.anzahlSchritte);
  }

  // ---------------------------------------------------------------- Einstellungen

  Aenderung tageswechselSetzen(int minuten) {
    if (minuten < 0 || minuten > 360 || minuten % 15 != 0) {
      throw const FachFehler('Der Tageswechsel muss zwischen 00:00 und 06:00 liegen.');
    }
    return _aendern((d) => d.kopie(einstellungen: Einstellungen(tageswechsel: minuten)));
  }
}

/// Alias, damit [StoppDienst.heuteZustand] die freie Funktion nutzen kann.
HeuteZustand heuteZustandVon(Datenbestand d, DateTime jetzt) => heuteZustand(d, jetzt);
