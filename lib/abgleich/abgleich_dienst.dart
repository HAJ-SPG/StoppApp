import 'dart:async';

import '../domain/domain.dart';
import 'abgleicher.dart';

/// Was der Bereich „Abgleich“ anzeigt.
class AbgleichZustand {
  const AbgleichZustand({this.laeuft = false, this.zuletzt, this.problem, this.uhrAbweichung});
  final bool laeuft;

  /// Letzter vollständiger Abgleich seit dem Öffnen der App.
  final DateTime? zuletzt;

  /// Warum der letzte Versuch scheiterte, `null` = alles in Ordnung.
  final AbgleichProblem? problem;
  final Duration? uhrAbweichung;

  /// Ab dieser Abweichung lohnt ein Hinweis auf die Uhr des Geräts.
  static const auffaellig = Duration(minutes: 2);
  bool get uhrFalsch => (uhrAbweichung?.abs() ?? Duration.zero) > auffaellig;
}

/// Stößt den Abgleich im Hintergrund an: beim Öffnen, kurz nach jeder Änderung,
/// jede Minute und wenn die App wieder sichtbar oder online ist. Die Bedienung
/// wartet nie darauf.
class AbgleichDienst {
  AbgleichDienst({required this.dienst, required AbgleichNetz netz, this.sichtbar = _immer, void Function(List<String>)? beiHinweis}) {
    _abgleicher = Abgleicher(dienst: dienst, netz: netz, beiHinweis: beiHinweis);
    dienst.beobachten(_geaendert);
    _takt = Timer.periodic(const Duration(minutes: 1), (_) {
      if (sichtbar()) _anstossen();
    });
    unawaited(jetzt());
  }

  static bool _immer() => true;

  final StoppDienst dienst;
  final bool Function() sichtbar;
  late final Abgleicher _abgleicher;
  late final Timer _takt;
  Timer? _bald;
  Future<void>? _laeuft;
  bool _beendet = false;

  /// Nach Fehlschlägen wartet der Hintergrund immer länger.
  int _fehlschlaege = 0;
  DateTime? _nichtVor;

  AbgleichZustand _zustand = const AbgleichZustand();
  AbgleichZustand get zustand => _zustand;
  final _beobachter = <void Function()>[];
  void beobachten(void Function() f) => _beobachter.add(f);
  void nichtMehrBeobachten(void Function() f) => _beobachter.remove(f);

  void _setzen(AbgleichZustand z) {
    _zustand = z;
    if (_beendet) return;
    for (final f in List.of(_beobachter)) {
      f();
    }
  }

  /// Gibt es Änderungen, die der Server noch nicht hat?
  bool get offeneAenderungen {
    final stand = dienst.daten.abgleich;
    return stand != null && (stand.unterwegs != null || unterschiede(stand.basis, dienst.daten).isNotEmpty);
  }

  void _geaendert() {
    if (_laeuft != null || _beendet || !offeneAenderungen) return;
    // Kurz sammeln: Oft folgen mehrere Änderungen aufeinander.
    _bald?.cancel();
    _bald = Timer(const Duration(seconds: 1), _anstossen);
  }

  void _anstossen() {
    if (_nichtVor?.isAfter(DateTime.now()) ?? false) return;
    unawaited(jetzt());
  }

  /// Die App ist wieder zu sehen oder hat wieder Netz.
  void wiederDa() {
    if (_zustand.problem != AbgleichProblem.spaeter) _nichtVor = null;
    _anstossen();
  }

  /// Gleicht sofort ab. Läuft schon ein Abgleich, wartet es auf ihn.
  Future<void> jetzt() => _laeuft ??= _abgleichen().whenComplete(() {
        _laeuft = null;
        // Was währenddessen geändert wurde, hat niemand angestoßen.
        if (_zustand.problem == null) _geaendert();
      });

  /// Wie [jetzt], hält aber bei schlechtem Netz niemanden lange auf. Der
  /// Abgleich läuft dann im Hintergrund weiter.
  Future<void> kurzWarten() => jetzt().timeout(const Duration(seconds: 6), onTimeout: () {});

  Future<void> _abgleichen() async {
    if (_beendet) return;
    _setzen(AbgleichZustand(
        laeuft: true, zuletzt: _zustand.zuletzt, problem: _zustand.problem, uhrAbweichung: _zustand.uhrAbweichung));
    AbgleichProblem? problem;
    try {
      await _abgleicher.abgleichen();
    } on AbgleichFehler catch (e) {
      problem = e.problem;
    } catch (_) {
      problem = AbgleichProblem.fehler;
    }
    if (problem == null) {
      _fehlschlaege = 0;
      _nichtVor = null;
    } else {
      final warten = problem == AbgleichProblem.spaeter
          ? const Duration(minutes: 30)
          : Duration(seconds: 5 * (1 << _fehlschlaege.clamp(0, 6)));
      _fehlschlaege++;
      _nichtVor = DateTime.now().add(warten);
    }
    _setzen(AbgleichZustand(
        zuletzt: problem == null ? dienst.jetzt : _zustand.zuletzt,
        problem: problem,
        uhrAbweichung: _abgleicher.uhrAbweichung));
  }

  /// Der Tab gibt die Daten ab oder schließt.
  void beenden() {
    _beendet = true;
    _bald?.cancel();
    _takt.cancel();
    dienst.nichtMehrBeobachten(_geaendert);
  }
}
