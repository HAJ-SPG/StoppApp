import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../abgleich/abgleich_dienst.dart';
import '../data/datenbank.dart';
import '../data/drift_speicher.dart';
import '../domain/domain.dart';
import '../plattform/umgebung.dart';
import '../state/providers.dart';
import 'app.dart';
import 'band.dart';
import 'theme.dart';

enum _Phase { laedt, laeuft, belegt, uebernimmt, fehler }

/// Start im Browser: Nur der Tab mit der Sperre öffnet die Datenbank. Jeder
/// weitere zeigt einen Hinweis und kann übernehmen (ADR 0003).
class WebStart extends StatefulWidget {
  const WebStart({super.key, required this.umgebung, this.uhr = const SystemUhr()});
  final WebUmgebung umgebung;
  final Uhr uhr;

  @override
  State<WebStart> createState() => _WebStartState();
}

class _WebStartState extends State<WebStart> {
  _Phase _phase = _Phase.laedt;
  StoppDienst? _dienst;
  DriftSpeicher? _speicher;
  AbgleichDienst? _abgleich;

  /// Bleiben über die Übergabe an einen anderen Tab hinaus stehen, bis man sie liest.
  final _abgleichHinweise = ValueNotifier<List<String>>(const []);
  bool _dauerhaft = true;

  /// Geöffnet, aber noch nicht fertig geladen.
  StoppDatenbank? _ladend;

  /// Gibt die Daten gerade ab und schreibt vielleicht noch.
  (StoppDienst, DriftSpeicher)? _abgebend;

  /// Bei der letzten Abgabe ließ sich etwas nicht mehr speichern.
  bool _verworfen = false;

  /// Startet der Datenbank-Worker nicht, kommt nie eine Antwort. Großzügig,
  /// weil beim allerersten Mal noch geladen wird.
  static const _hoechstens = Duration(seconds: 60);

  /// Zählt jede Übergabe der Sperre; ein überholtes Öffnen bricht damit ab.
  int _runde = 0;

  TabSperre get _sperre => widget.umgebung.sperre;

  @override
  void initState() {
    super.initState();
    _sperre
      ..beiAnfrage = _abgeben
      ..beiVerlust = _verloren;
    _starten();
  }

  Future<void> _starten() async {
    if (await _sperre.versuchen()) {
      await _oeffnen();
    } else {
      _belegt();
    }
  }

  void _setzen(_Phase p) {
    if (mounted) setState(() => _phase = p);
  }

  void _belegt() {
    _setzen(_Phase.belegt);
    unawaited(_sperre.warten().then((_) => _oeffnen()));
  }

  Future<void> _oeffnen() async {
    final runde = ++_runde;
    _setzen(_Phase.laedt);
    GeoeffneteDatenbank? db;
    try {
      final oeffnen = widget.umgebung.datenbankOeffnen();
      db = await oeffnen.timeout(_hoechstens, onTimeout: () {
        if (runde == _runde) widget.umgebung.oeffnenAbbrechen();
        // Kommt sie doch noch, wird sie nicht mehr gebraucht.
        oeffnen.then((d) => d.db.schliessen(), onError: (Object _) {}).ignore();
        throw TimeoutException('Datenbank öffnen');
      });
      if (runde != _runde) {
        await db.db.schliessen();
        return;
      }
      _ladend = db.db;
      final dauerhaft = db.dauerhaft;
      final speicher = DriftSpeicher(db.db, neuOeffnen: () async {
        // Dem Worker Zeit geben, die alte Verbindung ganz zu schließen.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final neu = await widget.umgebung.datenbankOeffnen();
        if (dauerhaft && !neu.dauerhaft) {
          await neu.db.schliessen();
          throw StateError('Kein dauerhafter Speicher');
        }
        return neu.db;
      });
      final daten = await speicher.laden().timeout(_hoechstens);
      if (runde != _runde) {
        await db.db.schliessen();
        return;
      }
      _ladend = null;
      db.db.schreibt?.call(false);
      final dienst = StoppDienst(daten: daten, uhr: widget.uhr, speicher: speicher);
      _abgleichStarten(dienst);
      dienst.tagesSicherstellen();
      _speicher = speicher;
      _dauerhaft = dauerhaft;
      _dienst = dienst;
      _verworfen = false;
      _speicherSichern(dienst);
      _setzen(_Phase.laeuft);
    } catch (e) {
      debugPrint('Datenbank: $e');
      await db?.db.schliessen();
      if (runde != _runde) return;
      _ladend = null;
      _setzen(_Phase.fehler);
    }
  }

  void _abgleichStarten(StoppDienst dienst) {
    final netz = widget.umgebung.abgleichNetz;
    if (netz == null) return;
    if (dienst.daten.abgleich == null) dienst.abgleichUebernehmen(abgleichEinschalten(dienst.daten));
    void hinweis(List<String> neu) => _abgleichHinweise.value = [..._abgleichHinweise.value, ...neu];
    dienst.beiHinweis = hinweis;
    final abgleich = _abgleich = AbgleichDienst(
      dienst: dienst,
      netz: netz,
      sichtbar: () => widget.umgebung.sichtbar,
      beiHinweis: hinweis,
    );
    widget.umgebung.beiWiederDa = abgleich.wiederDa;
  }

  void _abgleichBeenden() {
    widget.umgebung.beiWiederDa = null;
    _abgleich?.beenden();
    _abgleich = null;
  }

  @override
  void dispose() {
    _abgleichBeenden();
    _abgleichHinweise.dispose();
    super.dispose();
  }

  /// Beendet, was gerade noch öffnet oder lädt. Beim allerersten Start legt der
  /// Worker dabei die Tabellen an und überschriebe später den anderen Tab.
  Future<void> _ladenAbbrechen() async {
    widget.umgebung.oeffnenAbbrechen();
    final db = _ladend;
    _ladend = null;
    await db?.schliessen();
  }

  /// Fragt nach der ersten Änderung um dauerhaften Speicher. Firefox zeigt
  /// dafür eine Rückfrage, die beim bloßen Öffnen unverständlich wäre.
  void _speicherSichern(StoppDienst dienst) {
    late void Function() einmal;
    einmal = () {
      dienst.nichtMehrBeobachten(einmal);
      unawaited(widget.umgebung.dauerhaftAnfragen());
    };
    dienst.beobachten(einmal);
  }

  /// Ein anderer Tab möchte weitermachen: fertig schreiben, dann loslassen.
  Future<void> _abgeben() async {
    final runde = ++_runde;
    final dienst = _dienst;
    final speicher = _speicher;
    _abgleichBeenden();
    _dienst = null;
    _speicher = null;
    _setzen(_Phase.belegt);
    if (dienst == null) await _ladenAbbrechen();
    if (dienst != null && speicher != null) {
      final ich = _abgebend = (dienst, speicher);
      await dienst.gespeichert;
      // Nicht gespeichert: vor der Übergabe noch ein Versuch.
      if (dienst.speicherFehler != null) await dienst.erneutSpeichern();
      // Es dauerte zu lange, der andere Tab hat die Daten schon.
      if (_abgebend != ich) return;
      _abgebend = null;
      if (!dienst.allesGespeichert && mounted) setState(() => _verworfen = true);
      dienst.schliessen();
      await speicher.schliessen();
      // Vielleicht öffnet noch ein gescheiterter Versuch zu speichern.
      widget.umgebung.oeffnenAbbrechen();
    }
    // Erst wieder anstellen, wenn der andere Tab die Sperre hat. Sonst bekäme
    // dieser sie kurz zurück und öffnete die Datenbank noch einmal.
    Timer(const Duration(milliseconds: 500), () {
      if (mounted && runde == _runde && !_uebernimmt) _belegt();
    });
  }

  void _verloren() {
    _runde++;
    _abgleichBeenden();
    unawaited(_ladenAbbrechen());
    // Auch was noch unterwegs ist, kommt vielleicht nicht mehr an.
    if (!(_dienst?.allesGespeichert ?? true)) _verworfen = true;
    _dienst?.schliessen();
    final speicher = _speicher;
    _dienst = null;
    _speicher = null;
    unawaited(speicher?.schliessen());
    if (_abgebend case (final d, final s)) {
      // Schreibt noch: abbrechen, sonst überschriebe es die Daten des neuen Tabs.
      if (!d.allesGespeichert) _verworfen = true;
      _abgebend = null;
      d.schliessen();
      unawaited(s.schliessen());
    }
    _belegt();
  }

  /// Holt sich die Sperre gerade von einem anderen Tab.
  bool _uebernimmt = false;

  Future<void> _uebernehmen() async {
    _setzen(_Phase.uebernimmt);
    // Gibt gerade selbst noch ab: Danach stellt sich der Tab von allein wieder an.
    if (_abgebend != null) return;
    _uebernimmt = true;
    await _sperre.uebernehmen();
    _uebernimmt = false;
    await _oeffnen();
  }

  @override
  Widget build(BuildContext context) {
    final dienst = _dienst;
    if (_phase == _Phase.laeuft && dienst != null) {
      return ProviderScope(
        key: ObjectKey(dienst),
        overrides: [
          dienstProvider.overrideWithValue(dienst),
          webUmgebungProvider.overrideWithValue(widget.umgebung),
          datenDauerhaftProvider.overrideWithValue(_dauerhaft),
          abgleichProvider.overrideWithValue(_abgleich),
          abgleichHinweiseProvider.overrideWithValue(_abgleichHinweise),
        ],
        child: const StoppApp(),
      );
    }
    return MaterialApp(
      title: 'StoppApp',
      debugShowCheckedModeBanner: false,
      theme: stoppTheme(Brightness.light),
      darkTheme: stoppTheme(Brightness.dark),
      home: Builder(builder: _huelle),
    );
  }

  Widget _huelle(BuildContext context) => switch (_phase) {
        _Phase.belegt => StartMeldung(
            titel: 'Schon woanders offen',
            text: 'Die StoppApp läuft in einem anderen Tab oder Fenster. '
                'Damit keine Messung verloren geht, arbeitet immer nur eines davon.'
                '${_verworfen ? '\n\nDie letzte Änderung hier wurde vielleicht nicht gespeichert. Sieh nach, ob sie fehlt.' : ''}',
            knopf: 'Hier weitermachen',
            onTap: _uebernehmen,
          ),
        _Phase.fehler => StartMeldung(
            titel: 'Daten nicht erreichbar',
            text: 'Der Browser konnte die gespeicherten Daten nicht öffnen. '
                'Es wurde nichts gelöscht. Prüfe die Verbindung, schließe andere Tabs der StoppApp und lade die Seite neu. '
                'Hilft das nicht, ist vielleicht der Speicher des Geräts voll.',
            knopf: 'Erneut versuchen',
            onTap: _oeffnen,
          ),
        _ => Scaffold(body: Center(child: Semantics(label: 'Wird geladen', child: const CircularProgressIndicator()))),
      };
}

/// Ganzseitige Meldung, wenn die App nicht starten kann.
class StartMeldung extends StatelessWidget {
  const StartMeldung({super.key, required this.titel, required this.text, required this.knopf, required this.onTap});
  final String titel;
  final String text;
  final String knopf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const StoppZeichen(groesse: 72),
                  const SizedBox(height: 24),
                  Text(titel, style: ueberschrift(40, breite: 78)),
                  const SizedBox(height: 12),
                  Text(text, style: const TextStyle(fontSize: 16, height: 1.4)),
                  const SizedBox(height: 24),
                  FilledButton(
                    autofocus: true,
                    onPressed: onTap,
                    child: Text(knopf),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
