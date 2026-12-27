import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/domain.dart' as d;
import 'datenbank.dart';

/// Schreibt Datenbestände in die drift-Datenbank. Gespeichert werden nur
/// die Unterschiede zwischen altem und neuem Datenbestand, in einer Transaktion.
class DriftSpeicher implements d.Speicher {
  DriftSpeicher(this._db, {this.neuOeffnen, this.geduld = const Duration(seconds: 10)});
  StoppDatenbank _db;
  StoppDatenbank get db => _db;

  /// Nur im Browser: öffnet die Datenbank frisch aus dem dauerhaften Speicher.
  /// Dort kann ein Commit in der Kopie des Workers stehen, obwohl das Schreiben
  /// nach IndexedDB gescheitert ist. Auf derselben Verbindung ginge die
  /// Änderung verloren oder die Datei würde beschädigt.
  final Future<StoppDatenbank> Function()? neuOeffnen;

  /// Antwortet der Worker so lange nicht, gilt das Schreiben als gescheitert.
  final Duration geduld;

  /// Nach einem Schreibfehler ist nicht sicher, was wirklich gespeichert ist.
  bool _unsicher = false;
  bool _geschlossen = false;
  bool _offen = true;

  /// Zählt die Versuche. Ein überholter schreibt nichts mehr.
  int _versuch = 0;

  /// Schließt die Datenbank, danach wird nichts mehr geschrieben.
  Future<void> schliessen() async {
    _geschlossen = true;
    await _verbindungSchliessen();
  }

  Future<void> _verbindungSchliessen() async {
    if (!_offen) return;
    _offen = false;
    // Ein toter Worker bestätigt auch das Schließen nicht.
    neuOeffnen == null ? await _db.close().catchError((Object _) {}) : await _db.schliessen();
  }

  @override
  Future<void> speichern(d.Datenbestand alt, d.Datenbestand neu) async {
    if (_geschlossen) throw StateError('Datenbank geschlossen');
    final nr = ++_versuch;
    final versuch = _speichern(alt, neu, () {
      if (_geschlossen || nr != _versuch) throw StateError('Datenbank geschlossen');
    });
    if (neuOeffnen == null) return versuch;
    try {
      await versuch.timeout(geduld);
    } catch (e) {
      _versuch++;
      _unsicher = true;
      // Das Zurückrollen noch durchlassen, sonst scheitert es an der geschlossenen Verbindung.
      if (e is! TimeoutException) await Future<void>.delayed(const Duration(milliseconds: 100));
      // Gleich schließen, nicht erst beim nächsten Versuch: Sonst könnte ein
      // anderer Tab auf der unvollständigen Kopie des Workers weiterarbeiten.
      await _verbindungSchliessen();
      rethrow;
    }
  }

  Future<void> _speichern(d.Datenbestand alt, d.Datenbestand neu, void Function() pruefen) async {
    var stand = alt;
    if (_unsicher) {
      final oeffnen = neuOeffnen;
      if (oeffnen != null) {
        await _verbindungSchliessen();
        final frisch = await oeffnen();
        try {
          pruefen();
        } catch (_) {
          unawaited(frisch.schliessen());
          rethrow;
        }
        _db = frisch;
        _offen = true;
      }
      stand = await laden();
      pruefen();
    }
    _unsicher = true;
    final db = _db;
    db.schreibt?.call(true);
    await _schreiben(stand, neu);
    if (stand.abgleich != null && stand.abgleich?.geraet != neu.abgleich?.geraet) {
      // Das Gerät wurde geleert. SQLite ließe die alten Inhalte in der Datei lesbar liegen.
      try {
        await db.customStatement('PRAGMA secure_delete = ON');
        await db.customStatement('VACUUM');
      } catch (_) {
        // Zum Beispiel kein Platz. Gelöscht ist trotzdem.
      }
    }
    // Nach einem Fehler gibt erst das Schließen frei.
    db.schreibt?.call(false);
    pruefen();
    _unsicher = false;
  }

  static const _tageswechselSchluessel = 'tageswechsel';

  @override
  Future<d.Datenbestand> laden() async {
    final ereignisse = await db.select(db.ereignisse).get();
    final ketten = await db.select(db.ketten).get();
    final schritte = await (db.select(
      db.schritte,
    )..orderBy([(s) => OrderingTerm(expression: s.ketteId), (s) => OrderingTerm(expression: s.position)])).get();
    final regel = await db.select(db.wochenregel).get();
    final ausnahmen = await db.select(db.tagesausnahmen).get();
    final messungen = await db.select(db.messungen).get();
    final laeufe = await db.select(db.tageslaeufe).get();
    final uebersprungen = await db.select(db.uebersprungen).get();
    final einstellungen = await db.select(db.einstellungen).get();
    final abgleich = await db.select(db.abgleich).get();
    final offen = await db.select(db.abgleichOffen).get();
    final fassungen = await db.select(db.abgleichFassungen).get();

    final schritteJeKette = <int, List<int>>{};
    for (final s in schritte) {
      schritteJeKette.putIfAbsent(s.ketteId, () => []).add(s.ereignisId);
    }
    final uebersprungenJeTag = <String, Set<int>>{};
    for (final u in uebersprungen) {
      uebersprungenJeTag.putIfAbsent(u.tag, () => {}).add(u.position);
    }
    final tw = einstellungen.where((e) => e.schluessel == _tageswechselSchluessel).firstOrNull;
    final gespeichert = tw == null ? null : int.tryParse(tw.wert);

    return _mitAbgleich(d.Datenbestand(
      ereignisse: {for (final e in ereignisse) e.id: d.Ereignis(id: e.id, name: e.name, archiviert: e.archiviert)},
      ketten: {
        for (final k in ketten)
          k.id: d.Kette(
            id: k.id,
            name: k.name,
            farbe: k.farbe,
            sortierung: k.sortierung,
            schritte: schritteJeKette[k.id] ?? const [],
          ),
      },
      wochenregel: {
        for (final r in regel)
          if (r.ketteId != null && r.wochentag >= 1 && r.wochentag <= 7) r.wochentag: r.ketteId,
      },
      tagesausnahmen: {for (final a in ausnahmen) d.Tag.parse(a.tag): a.ketteId},
      messungen: {
        for (final m in messungen)
          m.id: d.Messung(
            id: m.id,
            ereignisId: m.ereignisId,
            start: DateTime.fromMillisecondsSinceEpoch(m.start, isUtc: true),
            stopp: m.stopp == null ? null : DateTime.fromMillisecondsSinceEpoch(m.stopp!, isUtc: true),
            tag: d.Tag.parse(m.tag),
            ketteName: m.ketteName,
            schrittPosition: m.schrittPosition,
          ),
      },
      tageslaeufe: {
        for (final l in laeufe)
          d.Tag.parse(l.tag): d.Tageslauf(
            tag: d.Tag.parse(l.tag),
            ketteId: l.ketteId,
            ketteName: l.ketteName,
            schritte: List<int>.from(jsonDecode(l.schritte) as List),
            naechster: l.naechster,
            uebersprungen: uebersprungenJeTag[l.tag] ?? const {},
          ),
      },
      einstellungen: d.Einstellungen(
        tageswechsel: gespeichert != null && gespeichert >= 0 && gespeichert <= 360
            ? gespeichert
            : d.standardTageswechsel,
      ),
    ), {for (final a in abgleich) a.schluessel: a.wert}, offen, fassungen);
  }

  /// Die Basis ist der aktuelle Stand, zurückgerechnet um die offenen Datensätze.
  static d.Datenbestand _mitAbgleich(d.Datenbestand daten, Map<String, String> werte,
      List<AbgleichOffenZeile> offen, List<AbgleichFassungZeile> fassungen) {
    final geraet = werte['geraet'];
    if (geraet == null) return daten;
    final unterwegs = werte['unterwegs'];
    return daten.kopie(
      abgleich: d.AbgleichStand(
        geraet: geraet,
        konto: werte['konto'],
        epoche: werte['epoche'],
        nummer: int.parse(werte['nummer'] ?? '0'),
        basis: d.mitSaetzen(daten, [
          for (final o in offen)
            d.Satz.lesen(d.Art.values.byName(o.art), o.schluessel, o.basis == null ? null : jsonDecode(o.basis!)),
        ]),
        unterwegs: unterwegs == null ? null : _sendung(unterwegs),
        fassungen: {for (final f in fassungen) (d.Art.values.byName(f.art), f.schluessel): f.fassung},
        fehlt: {
          for (final f in fassungen)
            if (f.fehlt) (d.Art.values.byName(f.art), f.schluessel),
        },
        geloescht: {
          for (final f in fassungen) (d.Art.values.byName(f.art), f.schluessel): ?f.geloescht,
        },
      ),
    );
  }

  /// Eine unlesbare Sendung darf den Start nicht verhindern. Ihre Änderungen
  /// stehen auch im Bestand und werden neu gesendet.
  static d.Sendung? _sendung(String text) {
    try {
      return d.Sendung.fromJson(jsonDecode(text) as Map<String, Object?>);
    } on FormatException {
      return null;
    }
  }

  static Map<String, String> _abgleichWerte(d.AbgleichStand? s) => s == null
      ? const {}
      : {
          'geraet': s.geraet,
          'konto': ?s.konto,
          'epoche': ?s.epoche,
          'nummer': '${s.nummer}',
          if (s.unterwegs case final u?) 'unterwegs': jsonEncode(u.toJson()),
        };

  /// Offene Datensätze mit ihrem Inhalt in der Basis.
  static Map<(d.Art, String), String?> _offeneSaetze(d.Datenbestand daten) {
    final basis = daten.abgleich?.basis;
    if (basis == null) return const {};
    return {
      for (final s in d.unterschiede(daten, basis)) s.kennung: s.wert == null ? null : jsonEncode(s.inhalt),
    };
  }

  /// Schlüssel, die in [neu] fehlen oder sich geändert haben.
  static (List<K> weg, List<V> neuOderGeaendert) _diff<K, V>(Map<K, V> alt, Map<K, V> neu) {
    final weg = [
      for (final k in alt.keys)
        if (!neu.containsKey(k)) k,
    ];
    final geaendert = [
      for (final e in neu.entries)
        if (alt[e.key] != e.value || !alt.containsKey(e.key)) e.value,
    ];
    return (weg, geaendert);
  }

  /// SQLite nimmt höchstens 32.766 Werte je Anweisung an.
  static Iterable<List<T>> _bloecke<T>(List<T> liste) sync* {
    for (var i = 0; i < liste.length; i += 1000) {
      yield liste.sublist(i, i + 1000 < liste.length ? i + 1000 : liste.length);
    }
  }

  /// In einem Paket: Im Browser wäre jede Anweisung eine eigene Nachricht an
  /// den Worker. Ein Neuladen in den ersten 0,1 s kann die Änderung trotzdem
  /// noch verlieren, weil Beginn, Paket und Abschluss einzeln laufen.
  Future<void> _schreiben(d.Datenbestand alt, d.Datenbestand neu) => db.batch((b) {
    final (ereignisWeg, ereignisNeu) = _diff(alt.ereignisse, neu.ereignisse);
    final (ketteWeg, ketteNeu) = _diff(alt.ketten, neu.ketten);
    final (messungWeg, messungNeu) = _diff(alt.messungen, neu.messungen);
    final (laufWeg, laufNeu) = _diff(alt.tageslaeufe, neu.tageslaeufe);
    final regelWeg = [
      for (final w in alt.wochenregel.keys)
        if (!neu.wochenregel.containsKey(w)) w,
    ];
    final regelNeu = [
      for (final e in neu.wochenregel.entries)
        if (alt.wochenregel[e.key] != e.value || !alt.wochenregel.containsKey(e.key)) e,
    ];
    final ausnahmeWeg = [
      for (final t in alt.tagesausnahmen.keys)
        if (!neu.tagesausnahmen.containsKey(t)) t,
    ];
    final ausnahmeNeu = [
      for (final e in neu.tagesausnahmen.entries)
        if (alt.tagesausnahmen[e.key] != e.value || !alt.tagesausnahmen.containsKey(e.key)) e,
    ];

    // 1. Löschen (Reihenfolge wegen Fremdschlüsseln und eindeutiger Namen)
    for (final ids in _bloecke(messungWeg)) {
      b.deleteWhere(db.messungen, (m) => m.id.isIn(ids));
    }
    for (final ids in _bloecke([...ketteWeg, ...ketteNeu.map((k) => k.id)])) {
      b.deleteWhere(db.schritte, (s) => s.ketteId.isIn(ids));
    }
    for (final tage in _bloecke([for (final t in [...laufWeg, ...laufNeu.map((l) => l.tag)]) '$t'])) {
      b.deleteWhere(db.uebersprungen, (u) => u.tag.isIn(tage));
    }
    for (final tage in _bloecke([for (final t in laufWeg) '$t'])) {
      b.deleteWhere(db.tageslaeufe, (l) => l.tag.isIn(tage));
    }
    if (regelWeg.isNotEmpty) {
      b.deleteWhere(db.wochenregel, (r) => r.wochentag.isIn(regelWeg));
    }
    for (final tage in _bloecke([for (final t in ausnahmeWeg) '$t'])) {
      b.deleteWhere(db.tagesausnahmen, (a) => a.tag.isIn(tage));
    }
    for (final ids in _bloecke(ketteWeg)) {
      b.deleteWhere(db.ketten, (k) => k.id.isIn(ids));
    }
    for (final ids in _bloecke(ereignisWeg)) {
      b.deleteWhere(db.ereignisse, (e) => e.id.isIn(ids));
    }

    // Umbenannte bekommen kurz einen freien Namen, damit zwei Einträge ihre
    // eindeutigen Namen auch in einem Schritt tauschen können.
    for (final e in ereignisNeu) {
      final a = alt.ereignisse[e.id];
      if (a == null || a.name == e.name) continue;
      b.update(db.ereignisse, EreignisseCompanion(name: Value('\u0001${e.id}')), where: (x) => x.id.equals(e.id));
    }
    for (final k in ketteNeu) {
      final a = alt.ketten[k.id];
      if (a == null || a.name == k.name) continue;
      b.update(db.ketten, KettenCompanion(name: Value('\u0001${k.id}')), where: (x) => x.id.equals(k.id));
    }

    // 2. Schreiben
    for (final e in ereignisNeu) {
      b.insertAllOnConflictUpdate(db.ereignisse, [
        EreignisseCompanion.insert(id: Value(e.id), name: e.name, archiviert: Value(e.archiviert)),
      ]);
    }
    for (final k in ketteNeu) {
      b.insertAllOnConflictUpdate(db.ketten, [
        KettenCompanion.insert(id: Value(k.id), name: k.name, farbe: k.farbe, sortierung: k.sortierung),
      ]);
      for (var p = 0; p < k.schritte.length; p++) {
        b.insert(db.schritte, SchritteCompanion.insert(ketteId: k.id, position: p, ereignisId: k.schritte[p]));
      }
    }
    for (final r in regelNeu) {
      b.insertAllOnConflictUpdate(db.wochenregel, [
        WochenregelCompanion.insert(wochentag: Value(r.key), ketteId: Value(r.value)),
      ]);
    }
    for (final a in ausnahmeNeu) {
      b.insertAllOnConflictUpdate(db.tagesausnahmen, [
        TagesausnahmenCompanion.insert(tag: a.key.toString(), ketteId: Value(a.value)),
      ]);
    }
    // gestoppte vor neuen laufenden schreiben (eindeutiger Index)
    messungNeu.sort((a, b) => (a.laeuft ? 1 : 0).compareTo(b.laeuft ? 1 : 0));
    for (final m in messungNeu) {
      b.insertAllOnConflictUpdate(db.messungen, [
        MessungenCompanion.insert(
          id: Value(m.id),
          ereignisId: m.ereignisId,
          start: m.start.toUtc().millisecondsSinceEpoch,
          stopp: Value(m.stopp?.toUtc().millisecondsSinceEpoch),
          tag: m.tag.toString(),
          ketteName: Value(m.ketteName),
          schrittPosition: Value(m.schrittPosition),
        ),
      ]);
    }
    for (final l in laufNeu) {
      b.insertAllOnConflictUpdate(db.tageslaeufe, [
        TageslaeufeCompanion.insert(
          tag: l.tag.toString(),
          ketteId: Value(l.ketteId),
          ketteName: l.ketteName,
          schritte: jsonEncode(l.schritte),
          naechster: Value(l.naechster),
        ),
      ]);
      for (final p in l.uebersprungen) {
        b.insert(db.uebersprungen, UebersprungenCompanion.insert(tag: l.tag.toString(), position: p));
      }
    }
    if (alt.einstellungen != neu.einstellungen) {
      b.insertAllOnConflictUpdate(db.einstellungen, [
        EinstellungenCompanion.insert(
          schluessel: _tageswechselSchluessel,
          wert: neu.einstellungen.tageswechsel.toString(),
        ),
      ]);
    }
    _abgleichSchreiben(b, alt, neu);
  });

  /// In derselben Transaktion wie die Daten: Sonst hielte das Gerät nach einem
  /// Abbruch Fremdes für eigene Änderungen oder umgekehrt.
  void _abgleichSchreiben(Batch b, d.Datenbestand alt, d.Datenbestand neu) {
    if (alt.abgleich == null && neu.abgleich == null) return;
    final werteAlt = _abgleichWerte(alt.abgleich), werteNeu = _abgleichWerte(neu.abgleich);
    for (final k in werteAlt.keys) {
      if (!werteNeu.containsKey(k)) b.deleteWhere(db.abgleich, (a) => a.schluessel.equals(k));
    }
    for (final e in werteNeu.entries) {
      if (werteAlt[e.key] == e.value) continue;
      b.insertAllOnConflictUpdate(db.abgleich, [AbgleichCompanion.insert(schluessel: e.key, wert: e.value)]);
    }
    _fassungenSchreiben(b, alt.abgleich, neu.abgleich);
    final offenAlt = _offeneSaetze(alt), offenNeu = _offeneSaetze(neu);
    if (offenNeu.isEmpty) {
      if (offenAlt.isNotEmpty) b.deleteAll(db.abgleichOffen);
      return;
    }
    for (final (art, k) in offenAlt.keys) {
      if (offenNeu.containsKey((art, k))) continue;
      b.deleteWhere(db.abgleichOffen, (o) => o.art.equals(art.name) & o.schluessel.equals(k));
    }
    final geaendert = [
      for (final e in offenNeu.entries)
        if (!offenAlt.containsKey(e.key) || offenAlt[e.key] != e.value)
          AbgleichOffenCompanion.insert(art: e.key.$1.name, schluessel: e.key.$2, basis: Value(e.value)),
    ];
    if (geaendert.isNotEmpty) b.insertAllOnConflictUpdate(db.abgleichOffen, geaendert);
  }

  void _fassungenSchreiben(Batch b, d.AbgleichStand? alt, d.AbgleichStand? neu) {
    if (identical(alt?.fassungen, neu?.fassungen) && identical(alt?.fehlt, neu?.fehlt) &&
        identical(alt?.geloescht, neu?.geloescht)) {
      return;
    }
    if (neu == null || neu.fassungen.isEmpty) return b.deleteAll(db.abgleichFassungen);
    for (final (art, k) in alt?.fassungen.keys ?? const <(d.Art, String)>[]) {
      if (neu.fassungen.containsKey((art, k))) continue;
      b.deleteWhere(db.abgleichFassungen, (f) => f.art.equals(art.name) & f.schluessel.equals(k));
    }
    final geaendert = [
      for (final MapEntry(:key, :value) in neu.fassungen.entries)
        if (alt?.fassungen[key] != value ||
            alt!.fehlt.contains(key) != neu.fehlt.contains(key) ||
            alt.geloescht[key] != neu.geloescht[key])
          AbgleichFassungenCompanion.insert(
              art: key.$1.name, schluessel: key.$2, fassung: value, fehlt: neu.fehlt.contains(key),
              geloescht: Value(neu.geloescht[key])),
    ];
    if (geaendert.isNotEmpty) b.insertAllOnConflictUpdate(db.abgleichFassungen, geaendert);
  }
}
