import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/aussen/absprache.dart';
import 'package:stoppapp/aussen/aussen_nativ.dart';
import 'package:stoppapp/data/drift_speicher.dart';
import 'package:stoppapp/data/oeffnen_nativ.dart';
import 'package:stoppapp/domain/domain.dart';

import '../domain/hilfen.dart';

/// App und Widget-Hintergrund mit echter SQLite-Datei; `home_widget` und
/// `path_provider` sind nachgebildet.
final _prefs = <String, Object?>{};
Future<void> Function(MethodCall)? _haken;

/// Wie die native Seite: erledigte Einträge entfernen, neuen anhängen.
void _tipp(String id, String aktion, int? pos, {DateTime? zeit, String? tag}) {
  final erledigt = jsonDecode((_prefs['warteschlange_erledigt'] as String?) ?? '[]') as List;
  final alt = jsonDecode((_prefs['warteschlange'] as String?) ?? '[]') as List;
  _prefs['warteschlange'] = jsonEncode([
    for (final e in alt)
      if (!erledigt.contains((e as Map)['id'])) e,
    {
      'id': id,
      'aktion': aktion,
      'zeitpunkt': (zeit ?? DateTime.now()).millisecondsSinceEpoch,
      'quelle': 'widget',
      'schritt_position': pos,
      'tag': tag,
    },
  ]);
}

Map<String, Object?> _anzeige() => jsonDecode(_prefs['schnappschuss']! as String) as Map<String, Object?>;

Datenbestand _alleTage() => beispielDaten().kopie(wochenregel: {for (var w = 1; w <= 7; w++) w: 1});

Future<Datenbestand> _gespeichert() async {
  final s = DriftSpeicher(nativOeffnen());
  final d = await s.laden();
  await s.schliessen();
  return d;
}

/// App-Start wie in `main.dart`.
Future<(StoppDienst, DriftSpeicher)> _appStarten() async {
  await Aussen.anmelden();
  final s = DriftSpeicher(nativOeffnen());
  final dienst = StoppDienst(daten: await s.laden(), uhr: const SystemUhr(), speicher: s)..tagesSicherstellen();
  await Aussen.starten(dienst);
  return (dienst, s);
}

void _ohneAbmeldenEnden(SendPort s) {
  final p = ReceivePort();
  IsolateNameServer.registerPortWithName(p.sendPort, Absprache.app);
  s.send(true);
  Isolate.exit();
}

void main() {
  final b = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory ordner;

  setUp(() async {
    _prefs.clear();
    _haken = null;
    Aussen.immerAktiv = true;
    ordner = Directory.systemTemp.createTempSync('stoppapp-nativ');
    b.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => ordner.path);
    b.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'), (c) async {
      final Object? ergebnis = c.method == 'getWidgetData' ? _prefs[(c.arguments as Map)['id']] : true;
      if (c.method == 'saveWidgetData') _prefs[(c.arguments as Map)['id'] as String] = (c.arguments as Map)['data'];
      await _haken?.call(c);
      return ergebnis;
    });
    final s = DriftSpeicher(nativOeffnen());
    await s.speichern(const Datenbestand(), _alleTage());
    await s.schliessen();
  });

  tearDown(() {
    Aussen.abmelden();
    IsolateNameServer.removePortNameMapping(Absprache.app);
    Aussen.immerAktiv = false;
    ordner.deleteSync(recursive: true);
  });

  test('App geschlossen: Der Hintergrund misst und merkt sich den Tipp als erledigt', () async {
    _tipp('a', 'start', 0);
    await aussenHintergrund(null);
    expect(_anzeige()['zustand'], 'laeuft');
    await aussenHintergrund(null);
    expect((await _gespeichert()).messungen, hasLength(1));
    _tipp('b', 'stopp', 0, zeit: DateTime.now().add(const Duration(seconds: 2)));
    expect(_prefs['warteschlange'], isNot(contains('"a"')));
    await aussenHintergrund(null);
    expect((await _gespeichert()).messungen.values.single.laeuft, isFalse);
  });

  test('App öffnen kurz vor oder nach einem Tipp: kein Fehler, kein verlorener Tipp', () async {
    for (final ms in [-12, -6, -2, 0, 1, 2, 4, 6, 8, 10, 12, 20]) {
      _prefs.clear();
      Aussen.abmelden();
      final leeren = DriftSpeicher(nativOeffnen());
      await leeren.speichern(await leeren.laden(), _alleTage());
      await leeren.schliessen();

      final zeit = DateTime.now();
      _tipp('a', 'start', 0, zeit: zeit);
      final hintergrund =
          Future<void>.delayed(Duration(milliseconds: ms < 0 ? -ms : 0), () => aussenHintergrund(null));
      await Future<void>.delayed(Duration(milliseconds: ms > 0 ? ms : 0));
      final (app, s) = await _appStarten();
      await hintergrund;
      await app.gespeichert;
      expect(app.daten.laufendeMessung?.start.millisecondsSinceEpoch, zeit.millisecondsSinceEpoch, reason: '$ms ms');
      expect(app.speicherFehler, isNull);
      expect(_anzeige()['zustand'], 'laeuft');
      await s.schliessen();
      expect((await _gespeichert()).messungen, hasLength(1), reason: '$ms ms');
    }
  });

  test('Oberfläche ohne Abmelden beendet: Der Tipp wirkt trotzdem bald', () async {
    final p = ReceivePort(), ende = ReceivePort();
    await Isolate.spawn(_ohneAbmeldenEnden, p.sendPort, onExit: ende.sendPort);
    await p.first;
    await ende.first;
    _tipp('a', 'start', 0);
    final w = Stopwatch()..start();
    await aussenHintergrund(null);
    expect(_anzeige()['zustand'], 'laeuft');
    expect(w.elapsed, lessThan(const Duration(seconds: 4)));
  });

  test('zwei Tipps kurz nacheinander: eine Messung, kein Fehler', () async {
    final zeit = DateTime.now();
    _tipp('a', 'start', 0, zeit: zeit);
    final eins = aussenHintergrund(null);
    _tipp('b', 'start', 0, zeit: zeit.add(const Duration(milliseconds: 200)));
    await Future.wait([eins, aussenHintergrund(null)]);
    expect((await _gespeichert()).messungen.values.single.start.millisecondsSinceEpoch, zeit.millisecondsSinceEpoch);
  });

  test('ein Tipp während des Abarbeitens geht nicht verloren', () async {
    _tipp('a', 'start', 0);
    _haken = (c) async {
      if (c.method != 'saveWidgetData' || (c.arguments as Map)['id'] != 'warteschlange_erledigt') return;
      _haken = null;
      _tipp('b', 'stopp', 0, zeit: DateTime.now().add(const Duration(seconds: 2)));
    };
    await aussenHintergrund(null);
    expect(_prefs['warteschlange'], contains('"b"'));
  });

  test('Tageswechsel bei offener App: Ein Tipp erneuert das Widget und startet nichts Falsches', () async {
    final uhr = FesteUhr(um(20, 0));
    final d = beispielDaten().kopie(wochenregel: {5: 1, 7: 2});
    final app = StoppDienst(daten: d, uhr: uhr, speicher: SpeicherImSpeicher(d))..tagesSicherstellen();
    await Aussen.anmelden();
    await Aussen.starten(app);
    expect(_anzeige()['zustand'], 'bereit');

    uhr.stellen(um(9, 0, tag: const Tag(2026, 11, 7)));
    _tipp('a', 'start', 0, zeit: uhr.jetzt(), tag: '2026-11-06');
    await aussenHintergrund(null);
    expect(_anzeige()['zustand'], 'keine');

    uhr.stellen(um(9, 0, tag: const Tag(2026, 11, 8)));
    _tipp('b', 'start', 0, zeit: uhr.jetzt(), tag: '2026-11-06');
    await aussenHintergrund(null);
    expect(app.daten.messungen, isEmpty);
    expect(_anzeige()['tag'], '2026-11-08');
  });
}
