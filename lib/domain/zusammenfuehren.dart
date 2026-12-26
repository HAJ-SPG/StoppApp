import 'datenbestand.dart';
import 'datensatz.dart';
import 'abgleich_stand.dart';
import 'dauer_format.dart';
import 'modelle.dart';
import 'tag.dart';
import 'tageskette.dart';

/// Ein zusammengeführter Stand und was die App dazu sagen sollte.
class Zusammengefuehrt {
  const Zusammengefuehrt(this.daten, [this.hinweise = const []]);
  final Datenbestand daten;

  /// Sätze für die Oberfläche, z. B. über gekürzte Messungen.
  final List<String> hinweise;
}

/// Führt die eigenen Änderungen seit [basis] mit dem Stand des Servers zusammen
/// (Regeln in ADR 0004). Das Ergebnis erfüllt alle Regeln der Fachlogik.
///
/// Ohne eigene Änderungen ist es [server].
///
/// Nach einem Zurücksetzen ist [server] aus zwei Ständen gemischt ([gemischt])
/// und erfüllt die Regeln vielleicht selbst nicht.
Zusammengefuehrt zusammenfuehren({
  required Datenbestand basis,
  required Datenbestand eigen,
  required Datenbestand server,
  bool gemischt = false,
}) {
  if (!gemischt && unterschiede(basis, eigen).isEmpty) {
    // Schickt ein anderes Gerät viel auf einmal, kann es noch unvollständig sein.
    return bereinigen(server.kopie(abgleich: eigen.abgleich), ersatz: [eigen], vorrang: server);
  }
  final (b, l) = gleichesVereinen(basis, eigen, server);

  final satz = <Satz>[];
  final kennungen = {
    for (final s in unterschiede(b, l)) s.kennung,
    for (final s in unterschiede(b, server)) s.kennung,
  };
  final laeufe = <Tag>[];
  final hinweise = <String>[];
  for (final (art, k) in kennungen) {
    final vb = satzWert(b, art, k), vl = satzWert(l, art, k), vs = satzWert(server, art, k);
    if (art == Art.tageslauf && vl != null && vs != null && vl != vs && vl != vb && vs != vb) {
      laeufe.add(Tag.parse(k));
    }
    if (vb is Messung &&
        ((vl == null && vs is Messung && _nurAngepasst(vb, vs, server)) ||
            (vs == null && vl is Messung && _nurAngepasst(vb, vl, l)))) {
      satz.add(Satz(art, k, null));
      continue;
    }
    final neu = _mischen(vb, vl, vs);
    satz.add(Satz(art, k, neu));
    if (vb is Messung && vb.laeuft && vl is Messung && neu is Messung) {
      final hier = vl.stopp, gilt = neu.stopp;
      if (hier != null && gilt != null && gilt.isBefore(hier) && !_beginnt(l, hier, vl.id)) {
        hinweise.add('„${l.ereignisName(vl.ereignisId)}“ endete auf einem anderen Gerät schon um ${formatUhrzeit(gilt)}. '
            'Der Stopp um ${formatUhrzeit(hier)} auf diesem Gerät gilt deshalb nicht.');
      }
    }
  }
  var d = mitSaetzen(b, satz).kopie(abgleich: eigen.abgleich);

  // Zwei verschiedene Läufe desselben Tages: Es gilt der, dessen Kette an dem
  // Tag jetzt gilt, sonst der vom Server.
  for (final tag in laeufe) {
    final meiner = l.tageslaeufe[tag]!, seiner = server.tageslaeufe[tag]!;
    if (_gleicheKette(meiner, seiner)) continue;
    final soll = tageskette(d, tag).kette?.id;
    final gilt = soll != null && meiner.ketteId == soll && seiner.ketteId != soll ? meiner : seiner;
    d = d.kopie(tageslaeufe: {...d.tageslaeufe, tag: gilt});
  }
  // Ein Lauf ohne Fortschritt entstand nur durch das Öffnen der App, vielleicht
  // aus einer veralteten Kette. Der Dienst legt ihn gleich neu an.
  final leer = {
    for (final x in l.tageslaeufe.values)
      if (!server.tageslaeufe.containsKey(x.tag) &&
          !b.tageslaeufe.containsKey(x.tag) &&
          x.uebersprungen.isEmpty &&
          (x.naechster == null || x.naechster == Tageslauf.mitwachsend) &&
          !d.messungen.values.any((m) => m.tag == x.tag))
        x.tag,
  };
  if (leer.isNotEmpty) d = d.kopie(tageslaeufe: Map.of(d.tageslaeufe)..removeWhere((t, _) => leer.contains(t)));

  // Messungen, die unter einem anderen Lauf ihres Tages entstanden sind.
  final fremderLauf = {
    for (final quelle in [l, server])
      for (final m in quelle.messungen.values)
        if (d.tageslaeufe[m.tag] case final lauf?)
          if (quelle.tageslaeufe[m.tag] case final alter? when !_listeGleich(alter.schritte, lauf.schritte)) m.tag,
  };
  final ergebnis = bereinigen(d, ersatz: [l, server, b], vorrang: server, neuZuordnen: fremderLauf);
  return Zusammengefuehrt(ergebnis.daten, [...hinweise, ...ergebnis.hinweise]);
}

/// Beginnt in [d] genau um [zeit] eine andere Messung als [id]?
bool _beginnt(Datenbestand d, DateTime zeit, int id) =>
    d.messungen.values.any((m) => m.id != id && m.start.isAtSameMomentAs(zeit));

/// Hat niemand [neu] geändert, sondern nur die App selbst? Sie ordnet Schritte
/// neu zu und lässt eine Messung enden, wo eine andere beginnt. Das hebt eine
/// absichtliche Löschung auf der anderen Seite nicht auf.
bool _nurAngepasst(Messung alt, Messung neu, Datenbestand d) {
  if (neu.ereignisId != alt.ereignisId || neu.start != alt.start || neu.tag != alt.tag) return false;
  final ende = neu.stopp;
  if (ende == alt.stopp) return true;
  return ende != null && (alt.stopp == null || ende.isBefore(alt.stopp!)) && _beginnt(d, ende, neu.id);
}

bool _listeGleich(List<int> a, List<int> b) =>
    a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

bool _gleicheKette(Tageslauf a, Tageslauf b) =>
    _listeGleich(a.schritte, b.schritte) && (a.ketteId == b.ketteId || a.ketteId == null || b.ketteId == null);

/// Was auf beiden Seiten unabhängig entstanden ist und dasselbe meint, bekommt
/// die ID des Servers: Ereignisse mit gleichem Namen, Ketten mit gleichem Namen
/// und gleichen Schritten, Messungen mit gleichem Ereignis, Start und Stopp.
(Datenbestand, Datenbestand) gleichesVereinen(Datenbestand b, Datenbestand l, Datenbestand s) {
  final ereignisJeName = {
    for (final e in s.ereignisse.values)
      if (!l.ereignisse.containsKey(e.id)) e.name.toLowerCase(): e.id,
  };
  final ereignisse = {
    for (final e in l.ereignisse.values)
      if (!s.ereignisse.containsKey(e.id)) e.id: ?ereignisJeName[e.name.toLowerCase()],
  };
  b = idsErsetzen(b, ereignisse: ereignisse);
  l = idsErsetzen(l, ereignisse: ereignisse);

  final ketteJeName = {
    for (final k in s.ketten.values)
      if (!l.ketten.containsKey(k.id)) k.name.toLowerCase(): k,
  };
  final ketten = <int, int>{};
  for (final k in l.ketten.values) {
    final andere = ketteJeName[k.name.toLowerCase()];
    if (!s.ketten.containsKey(k.id) && andere != null && _listeGleich(k.schritte, andere.schritte)) {
      ketten[k.id] = andere.id;
    }
  }
  (int, int, int?) inhalt(Messung m) =>
      (m.ereignisId, m.start.millisecondsSinceEpoch, m.stopp?.millisecondsSinceEpoch);
  final messungJeInhalt = {
    for (final m in s.messungen.values)
      if (!l.messungen.containsKey(m.id)) inhalt(m): m.id,
  };
  final messungen = {
    for (final m in l.messungen.values)
      if (!s.messungen.containsKey(m.id)) m.id: ?messungJeInhalt[inhalt(m)],
  };
  return (
    idsErsetzen(b, ketten: ketten, messungen: messungen),
    idsErsetzen(l, ketten: ketten, messungen: messungen),
  );
}

/// Derselbe Datensatz wurde vor und nach dem Zurücksetzen des Servers gleich oft
/// geändert. Es gilt der Server, aber kein Stopp und keine Messung geht verloren.
Object? gleichstand(Object? hier, Object? server) {
  if (hier is Messung && server is Messung) {
    final a = hier.stopp, b = server.stopp;
    if (a == null || !a.isAfter(server.start) || (b != null && !a.isBefore(b))) return server;
    return Messung(
        id: server.id,
        ereignisId: server.ereignisId,
        start: server.start,
        stopp: a,
        tag: server.tag,
        ketteName: server.ketteName,
        schrittPosition: server.schrittPosition);
  }
  return server ?? hier;
}

/// Dreiwegevergleich eines Datensatzes. Geändertes schlägt Gelöschtes, bei
/// Änderungen am selben Feld gilt der Server.
Object? _mischen(Object? b, Object? l, Object? s) {
  if (l == s || l == b) return s;
  if (s == b) return l;
  if (l == null) return s;
  if (s == null) return l;
  switch ((l, s)) {
    case (final Ereignis x, final Ereignis y):
      final v = b as Ereignis?;
      return Ereignis(
          id: y.id,
          name: _feld(v?.name, x.name, y.name),
          // Unabhängig angelegt: Braucht es eine Seite noch, bleibt es in Gebrauch.
          archiviert: v == null ? x.archiviert && y.archiviert : _feld(v?.archiviert, x.archiviert, y.archiviert));
    case (final Kette x, final Kette y):
      final v = b as Kette?;
      return Kette(
          id: y.id,
          name: _feld(v?.name, x.name, y.name),
          farbe: _feld(v?.farbe, x.farbe, y.farbe),
          sortierung: _feld(v?.sortierung, x.sortierung, y.sortierung),
          schritte: v != null && _listeGleich(v.schritte, y.schritte) ? x.schritte : y.schritte);
    case (final Messung x, final Messung y):
      final v = b as Messung?;
      // Ereignis, Tag, Kettenname und Schritt gehören zusammen.
      final rest = v != null && _zuordnung(v) == _zuordnung(y) ? x : y;
      final m = Messung(
          id: y.id,
          ereignisId: rest.ereignisId,
          start: _feld(v?.start, x.start, y.start),
          stopp: _stopp(v, x, y),
          tag: rest.tag,
          ketteName: rest.ketteName,
          schrittPosition: rest.schrittPosition);
      // Zwei Änderungen, die einzeln stimmten, passen zusammen vielleicht nicht.
      return m.stopp == null || m.stopp!.isAfter(m.start) ? m : y;
    case (final Tageslauf x, final Tageslauf y):
      final v = b as Tageslauf?;
      if (!_gleicheKette(x, y)) return y;
      final vorher = v != null && _gleicheKette(v, y) ? v : null;
      final uebersprungen = {
        for (final p in {...x.uebersprungen, ...y.uebersprungen})
          if (x.uebersprungen.contains(p) == y.uebersprungen.contains(p) ||
              !(vorher?.uebersprungen.contains(p) ?? false))
            p,
      };
      return Tageslauf(
          tag: y.tag,
          ketteId: v == null ? (y.ketteId ?? x.ketteId) : _feld(v.ketteId, x.ketteId, y.ketteId),
          ketteName: y.ketteName,
          schritte: y.schritte,
          naechster: vorher == null ? y.naechster : _feld(vorher.naechster, x.naechster, y.naechster),
          uebersprungen: uebersprungen);
    default:
      return s; // Tageswechsel, Wochenregel, Tagesausnahme
  }
}

T _feld<T>(T? b, T l, T s) => s == b ? l : s;

/// Ein Stopp geht nie verloren. Endete die Messung auf beiden Seiten, gilt das
/// frühere Ende: Das spätere kommt oft nur daher, dass auf dem anderen Gerät
/// etwas Neues begann, während dort der Stopp noch nicht bekannt war.
DateTime? _stopp(Messung? v, Messung x, Messung y) {
  if (v == null) return y.stopp ?? x.stopp;
  final a = x.stopp, b = y.stopp;
  if (v.stopp == null && a != null && b != null) return a.isBefore(b) ? a : b;
  return _feld(v.stopp, a, b);
}

(int, Tag, String?, int?) _zuordnung(Messung m) => (m.ereignisId, m.tag, m.ketteName, m.schrittPosition);

/// Stellt alle Regeln der Fachlogik her. Ein Stand, der sie schon erfüllt,
/// kommt unverändert zurück.
///
/// Fehlende Ereignisse kommen aus [ersatz]. Datensätze aus [vorrang] behalten
/// bei gleichem Namen und gleichem Schritt den ihren.
Zusammengefuehrt bereinigen(
  Datenbestand d, {
  List<Datenbestand> ersatz = const [],
  Datenbestand? vorrang,
  Set<Tag> neuZuordnen = const {},
}) {
  final hinweise = <String>[];
  d = _verweise(d, ersatz);
  d = _namen(d, vorrang);
  d = _laeufe(d, vorrang, neuZuordnen);
  d = _zeiten(d, hinweise);
  return Zusammengefuehrt(d, hinweise);
}

Datenbestand _verweise(Datenbestand d, List<Datenbestand> ersatz) {
  final ereignisse = Map.of(d.ereignisse);
  var neu = false;
  void brauchen(int id, {required bool aktiv}) {
    final da = ereignisse[id];
    if (da != null && !(aktiv && da.archiviert)) return;
    final e = da ??
        ersatz.map((x) => x.ereignisse[id]).nonNulls.firstOrNull ??
        Ereignis(id: id, name: 'Unbekannt');
    ereignisse[id] = e.kopie(archiviert: !aktiv);
    neu = true;
  }

  // Zuerst die Ketten: Was dort steht, muss messbar sein.
  for (final k in d.ketten.values) {
    for (final e in k.schritte) {
      brauchen(e, aktiv: true);
    }
  }
  for (final m in d.messungen.values) {
    brauchen(m.ereignisId, aktiv: false);
  }
  for (final l in d.tageslaeufe.values) {
    for (final e in l.schritte) {
      brauchen(e, aktiv: false);
    }
  }
  bool fehlt(int? id) => id != null && !d.ketten.containsKey(id);
  return d.kopie(
    ereignisse: neu ? ereignisse : null,
    wochenregel: d.wochenregel.values.any(fehlt)
        ? (Map.of(d.wochenregel)..removeWhere((_, k) => fehlt(k)))
        : null,
    tagesausnahmen: d.tagesausnahmen.values.any(fehlt)
        ? (Map.of(d.tagesausnahmen)..removeWhere((_, k) => fehlt(k)))
        : null,
    tageslaeufe: d.tageslaeufe.values.any((l) => fehlt(l.ketteId))
        ? d.tageslaeufe.map((t, l) => MapEntry(t, fehlt(l.ketteId) ? l.ohneKette() : l))
        : null,
  );
}

/// Neue Namen je ID, wo zwei gleich heißen. Wer den Namen schon auf dem Server
/// hat, behält ihn.
Map<int, String> _umbenennen(Map<int, String> namen, Map<int, String> vorrang) {
  final vergeben = <String>{};
  final doppelt = <int>[];
  final reihe = namen.keys.toList()
    ..sort((a, b) {
      int rang(int id) => vorrang[id] == namen[id] ? 0 : 1;
      final r = rang(a).compareTo(rang(b));
      return r != 0 ? r : a.compareTo(b);
    });
  for (final id in reihe) {
    if (!vergeben.add(namen[id]!.toLowerCase())) doppelt.add(id);
  }
  return {
    for (final id in doppelt)
      id: () {
        for (var i = 2;; i++) {
          final zusatz = ' ($i)';
          final kurz = String.fromCharCodes(namen[id]!.runes.take(100 - zusatz.length)).trimRight();
          if (vergeben.add('$kurz$zusatz'.toLowerCase())) return '$kurz$zusatz';
        }
      }(),
  };
}

Datenbestand _namen(Datenbestand d, Datenbestand? vorrang) {
  final e = _umbenennen({for (final x in d.ereignisse.values) x.id: x.name},
      {for (final x in vorrang?.ereignisse.values ?? const <Ereignis>[]) x.id: x.name});
  final k = _umbenennen({for (final x in d.ketten.values) x.id: x.name},
      {for (final x in vorrang?.ketten.values ?? const <Kette>[]) x.id: x.name});
  return d.kopie(
    ereignisse: e.isEmpty
        ? null
        : {...d.ereignisse, for (final x in e.entries) x.key: d.ereignisse[x.key]!.kopie(name: x.value)},
    ketten: k.isEmpty ? null : {...d.ketten, for (final x in k.entries) x.key: d.ketten[x.key]!.kopie(name: x.value)},
  );
}

/// Schritte der Tagesläufe: Jeder ist höchstens von einer Messung erledigt,
/// und die misst sein Ereignis.
Datenbestand _laeufe(Datenbestand d, Datenbestand? vorrang, Set<Tag> neuZuordnen) {
  final laeufe = <Tag, Tageslauf>{};
  for (final l in d.tageslaeufe.values) {
    final n = l.naechster;
    final gueltig = {...l.uebersprungen}..removeWhere((p) => p >= l.schritte.length);
    if ((n != null && n >= l.schritte.length) || gueltig.length != l.uebersprungen.length) {
      laeufe[l.tag] = l.kopie(naechsterLoeschen: n != null && n >= l.schritte.length, uebersprungen: gueltig);
    }
  }
  final jeTag = <Tag, List<Messung>>{};
  for (final m in d.messungen.values) {
    if (d.tageslaeufe.containsKey(m.tag)) (jeTag[m.tag] ??= []).add(m);
  }
  final messungen = <int, Messung>{};
  jeTag.forEach((tag, liste) {
    final schritte = d.tageslaeufe[tag]!.schritte;
    int rang(Messung m) => vorrang?.messungen[m.id]?.schrittPosition == m.schrittPosition ? 0 : 1;
    liste.sort((a, b) {
      final r = rang(a).compareTo(rang(b));
      if (r != 0) return r;
      final s = a.start.compareTo(b.start);
      return s != 0 ? s : a.id.compareTo(b.id);
    });
    final belegt = <int>{};
    final offen = <Messung>[];
    for (final m in liste) {
      final p = m.schrittPosition;
      final passt = p != null && p < schritte.length && schritte[p] == m.ereignisId;
      if (passt && belegt.add(p)) continue;
      if (p != null || neuZuordnen.contains(tag)) offen.add(m);
    }
    offen.sort((a, b) => a.start.compareTo(b.start));
    for (final m in offen) {
      int? frei;
      for (var p = 0; p < schritte.length && frei == null; p++) {
        if (schritte[p] == m.ereignisId && !belegt.contains(p)) frei = p;
      }
      if (frei != null) belegt.add(frei);
      if (frei != m.schrittPosition) {
        messungen[m.id] = m.kopie(schrittPosition: frei, schrittPositionLoeschen: frei == null);
      }
    }
  });
  return d.kopie(
    tageslaeufe: laeufe.isEmpty ? null : {...d.tageslaeufe, ...laeufe},
    messungen: messungen.isEmpty ? null : {...d.messungen, ...messungen},
  );
}

/// „Beginnt eine Messung, endet die vorige“: höchstens eine läuft, keine
/// überschneiden sich.
Datenbestand _zeiten(Datenbestand d, List<String> hinweise) {
  final neu = <int, Messung>{};
  String name(Messung m) => '„${d.ereignisName(m.ereignisId)}“';
  void setzen(Messung m) => neu[m.id] = m;

  int ordnung(Messung a, Messung b) {
    final s = a.start.compareTo(b.start);
    if (s != 0) return s;
    if (a.laeuft != b.laeuft) return a.laeuft ? 1 : -1;
    final e = a.laeuft ? 0 : a.stopp!.compareTo(b.stopp!);
    return e != 0 ? e : a.id.compareTo(b.id);
  }

  // 1. Von mehreren laufenden läuft nur die zuletzt begonnene weiter.
  final laufende = d.messungen.values.where((m) => m.laeuft).toList()..sort(ordnung);
  for (var i = 0; i + 1 < laufende.length; i++) {
    final m = laufende[i];
    var ende = laufende.last.start;
    for (final a in d.messungen.values) {
      if (a.start.isAfter(m.start) && a.start.isBefore(ende)) ende = a.start;
    }
    // Im selben Moment begonnen: eine Sekunde, damit sie nicht verschwindet.
    if (!ende.isAfter(m.start)) ende = m.start.add(const Duration(seconds: 1));
    setzen(m.kopie(stopp: ende));
    hinweise.add('${name(m)} wurde um ${formatUhrzeit(ende)} gestoppt, '
        'weil auf einem anderen Gerät ${name(laufende.last)} begann.');
  }

  // 2. Fertige der Reihe nach. Jede Kürzung kann die Reihenfolge ändern.
  final reihe = [
    for (final m in d.messungen.values)
      if (neu[m.id] ?? m case final x when !x.laeuft) x,
  ]..sort(ordnung);
  void einsortieren(int ab) {
    for (var j = ab; j + 1 < reihe.length && ordnung(reihe[j], reihe[j + 1]) > 0; j++) {
      final x = reihe[j];
      reihe[j] = reihe[j + 1];
      reihe[j + 1] = x;
    }
  }

  void gekuerzt(Messung alt, Messung kurz, Messung andere) {
    setzen(kurz);
    hinweise.add('${name(alt)} überschnitt sich mit ${name(andere)} und dauert jetzt von '
        '${formatUhrzeit(kurz.start)} bis ${formatUhrzeit(kurz.stopp!)}.');
  }

  for (var i = 0; i + 1 < reihe.length;) {
    final a = reihe[i], b = reihe[i + 1];
    if (!a.stopp!.isAfter(b.start)) {
      i++;
    } else if (a.start.isBefore(b.start)) {
      gekuerzt(a, reihe[i] = a.kopie(stopp: b.start), b);
      i++;
    } else if (b.stopp!.isAfter(a.stopp!)) {
      gekuerzt(b, reihe[i + 1] = b.kopie(start: a.stopp), a);
      einsortieren(i + 1);
    } else {
      // Gleicher Start, gleicher Stopp, verschiedene Ereignisse: je zur Hälfte.
      final ms = a.stopp!.difference(a.start).inMilliseconds;
      if (ms < 2) {
        final start = a.stopp!;
        gekuerzt(b, reihe[i + 1] = b.kopie(start: start, stopp: start.add(const Duration(milliseconds: 1))), a);
      } else {
        final mitte = a.start.add(Duration(milliseconds: ms ~/ 2));
        gekuerzt(a, reihe[i] = a.kopie(stopp: mitte), b);
        gekuerzt(b, reihe[i + 1] = b.kopie(start: mitte), a);
      }
      einsortieren(i + 1);
    }
  }

  // 3. Die laufende gegen die fertigen. Liegt eine fertige nach ihrem Start,
  // bleibt das wie bei einer zurückgestellten Uhr: Beim Stoppen endet sie dort.
  if (laufende.isNotEmpty) {
    var m = laufende.last;
    for (final f in reihe) {
      if (f.start.isBefore(m.start) && f.stopp!.isAfter(m.start)) {
        gekuerzt(f, f.kopie(stopp: m.start), m);
      } else if (f.start.isAtSameMomentAs(m.start)) {
        m = m.kopie(start: f.stopp);
        setzen(m);
        hinweise.add('${name(m)} überschnitt sich mit ${name(f)} und läuft jetzt seit ${formatUhrzeit(m.start)}.');
      }
    }
  }
  if (neu.isEmpty) return d;
  return d.kopie(messungen: {...d.messungen, ...neu});
}
