// Startet die App mit erfundenen Beispieldaten, nur im Arbeitsspeicher. Für
// Screenshots und zum Durchsehen der Gestaltung, nicht Teil der App.
//   node tool/abnahme/bilder.mjs    (baut und fotografiert)
// In der Adresse: ?zustand=bereit|laeuft|fertig|ohneKette|neu
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:stoppapp/domain/domain.dart';
import 'package:stoppapp/plattform/umgebung.dart';
import 'package:stoppapp/state/providers.dart';
import 'package:stoppapp/ui/app.dart';

/// Mittwoch, 11. November 2026.
const _heute = Tag(2026, 11, 11);

const _namen = [
  'Aufstehen', 'Duschen', 'Frühstück', 'Zähneputzen', 'Arbeit fahren', 'Kochen', 'Aufräumen', 'Lesen', 'Spaziergang',
];

/// Übliche Dauer in Sekunden, passend zu [_namen].
const _dauer = [540, 660, 1380, 185, 1980, 2280, 1140, 1860, 2640];

const _arbeitstag = Kette(id: 1, name: 'Arbeitstag', farbe: 0, sortierung: 0, schritte: [1, 2, 3, 4, 5]);
const _wochenende = Kette(id: 2, name: 'Wochenende', farbe: 1, sortierung: 1, schritte: [1, 3, 2, 9, 6]);
const _abend = Kette(id: 3, name: 'Abendrunde', farbe: 4, sortierung: 2, schritte: [6, 7, 4, 8]);

class _LaufendeUhr implements Uhr {
  _LaufendeUhr(this._anfang);
  final DateTime _anfang;
  final _seit = Stopwatch()..start();
  @override
  DateTime jetzt() => _anfang.add(_seit.elapsed);
}

(Datenbestand, DateTime) _beispiel(String zustand) {
  final zufall = math.Random(7);
  final ereignisse = {for (var i = 0; i < _namen.length; i++) i + 1: Ereignis(id: i + 1, name: _namen[i])};
  final ketten = {1: _arbeitstag, 2: _wochenende, 3: _abend};
  final messungen = <int, Messung>{};
  final laeufe = <Tag, Tageslauf>{};
  final ausnahmen = <Tag, int?>{_heute.plusTage(-5): 3, _heute.plusTage(3): 1, _heute.plusTage(9): 3};
  var id = 1;

  DateTime um(Tag t, int stunde, int minute, [int sekunde = 0]) =>
      DateTime(t.jahr, t.monat, t.tagImMonat, stunde, minute, sekunde);

  void tag(Tag t, Kette k, {int bis = 99, Set<int> aus = const {}}) {
    laeufe[t] = Tageslauf(tag: t, ketteId: k.id, ketteName: k.name, schritte: k.schritte, uebersprungen: aus);
    var zeit = k.id == 3 ? um(t, 18, zufall.nextInt(30)) : um(t, t.wochentag > 5 ? 8 : 6, 20 + zufall.nextInt(20));
    for (var p = 0; p < k.schritte.length && p < bis; p++) {
      if (aus.contains(p)) continue;
      final e = k.schritte[p];
      final start = zeit;
      zeit = zeit.add(Duration(seconds: (_dauer[e - 1] * (0.75 + zufall.nextDouble() * 0.6)).round()));
      messungen[id] = Messung(
          id: id++, ereignisId: e, start: start, stopp: zeit, tag: t, ketteName: k.name, schrittPosition: p);
      zeit = zeit.add(Duration(seconds: 20 + zufall.nextInt(p == 2 ? 700 : 150)));
    }
  }

  for (var z = 75; z >= 1; z--) {
    final t = _heute.plusTage(-z);
    if (zufall.nextInt(9) == 0) continue;
    final ausnahme = ausnahmen[t];
    tag(t, ausnahme != null ? ketten[ausnahme]! : (t.wochentag > 5 ? _wochenende : _arbeitstag));
  }

  // Heute: feste Zeiten, damit die Bilder zusammenpassen.
  void heute(int e, int stunde, int minute, int sekunden, {int? position}) {
    final start = um(_heute, stunde, minute);
    messungen[id] = Messung(
        id: id++, ereignisId: e, start: start, stopp: start.add(Duration(seconds: sekunden)),
        tag: _heute, ketteName: 'Arbeitstag', schrittPosition: position);
  }

  heute(1, 6, 24, 588, position: 0);
  heute(2, 6, 35, 702, position: 1);
  var jetzt = um(_heute, 6, 49);
  switch (zustand) {
    case 'laeuft':
      messungen[id] = Messung(
          id: id, ereignisId: 3, start: um(_heute, 6, 49), tag: _heute, ketteName: 'Arbeitstag', schrittPosition: 2);
      jetzt = um(_heute, 7, 1, 38);
    case 'fertig':
      heute(3, 6, 49, 1420, position: 2);
      heute(4, 7, 14, 191, position: 3);
      heute(8, 7, 18, 660);
      heute(5, 7, 40, 1935, position: 4);
      jetzt = um(_heute, 8, 13);
  }
  laeufe[_heute] = Tageslauf(
      tag: _heute, ketteId: 1, ketteName: 'Arbeitstag', schritte: _arbeitstag.schritte);

  final voll = Datenbestand(
    ereignisse: ereignisse,
    ketten: ketten,
    wochenregel: const {1: 1, 2: 1, 3: 1, 4: 1, 5: 1, 6: 2, 7: 2},
    tagesausnahmen: ausnahmen,
    messungen: messungen,
    tageslaeufe: laeufe,
  );
  return switch (zustand) {
    'neu' => (const Datenbestand(), jetzt),
    'ohneKette' => (
        voll.kopie(
          wochenregel: {...voll.wochenregel}..remove(3),
          messungen: {for (final m in messungen.entries) if (m.value.tag != _heute) m.key: m.value},
          tageslaeufe: {...laeufe}..remove(_heute),
        ),
        jetzt,
      ),
    _ => (voll, jetzt),
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'de_AT';
  await initializeDateFormatting('de_AT');
  SemanticsBinding.instance.ensureSemantics();
  final (daten, jetzt) = _beispiel(Uri.base.queryParameters['zustand'] ?? 'bereit');
  final dienst = StoppDienst(daten: daten, uhr: _LaufendeUhr(jetzt), speicher: SpeicherImSpeicher(daten));
  dienst.tagesSicherstellen();
  runApp(ProviderScope(
    overrides: [
      dienstProvider.overrideWithValue(dienst),
      webUmgebungProvider.overrideWithValue(webUmgebungAnlegen()),
    ],
    child: const StoppApp(),
  ));
}
