import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:drift/wasm.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../abgleich/abgleicher.dart';
import '../abgleich/protokoll.dart';
import '../data/datenbank.dart';
import 'umgebung.dart';

WebUmgebung? webUmgebungAnlegen() => _Browser();

/// Gegenstück zu `web/pwa.js`: Service Worker und Installationsangebot
/// müssen schon bereitstehen, bevor Flutter geladen ist.
extension type _Pwa(JSObject _) implements JSObject {
  external bool get installBereit;
  external bool get neueVersion;
  external set beiAenderung(JSFunction f);
  external set haeltDaten(JSFunction f);
  external set wartenAbbrechen(JSFunction f);
  external JSPromise<JSAny?> installieren();
  external void neueVersionLaden();
  external JSFunction workerNehmen();
  external JSPromise<JSAny?> reparieren();
}

_Pwa? get _pwa => globalContext.getProperty<JSObject?>('stoppappPwa'.toJS) as _Pwa?;

class _Browser implements WebUmgebung {
  _Browser() {
    _pwa
      ?..beiAenderung = _aktualisieren.toJS
      ..haeltDaten = (() => sperre._gehalten != null).toJS
      ..wartenAbbrechen = sperre._wartenAbbrechen.toJS;
    web.window.matchMedia('(display-mode: standalone)').addEventListener('change', ((JSAny _) => _aktualisieren()).toJS);
    web.window.addEventListener('resize', ((JSAny _) => _raenderLesen()).toJS);
    web.document.addEventListener('visibilitychange', ((JSAny _) => _vielleichtWiederDa()).toJS);
    web.window.addEventListener('online', ((JSAny _) => _vielleichtWiederDa()).toJS);
    // Flutter setzt beim Start ein eigenes viewport-Meta-Tag ohne viewport-fit.
    WidgetsBinding.instance.addPostFrameCallback((_) => _viewportErgaenzen());
    _aktualisieren();
  }

  @override
  final ValueNotifier<InstallWeg> installWeg = ValueNotifier(InstallWeg.rechner);
  @override
  final ValueNotifier<bool> neueVersion = ValueNotifier(false);
  @override
  final ValueNotifier<EdgeInsets> sichereRaender = ValueNotifier(EdgeInsets.zero);
  @override
  final _WebSperre sperre = _WebSperre();
  final _schreibwache = _Schreibwache();

  void _aktualisieren() {
    installWeg.value = _wegErmitteln();
    neueVersion.value = _pwa?.neueVersion ?? false;
  }

  static InstallWeg _wegErmitteln() {
    final nav = web.window.navigator;
    final eigenstaendig = web.window.matchMedia('(display-mode: standalone)').matches ||
        (nav as JSObject).getProperty<JSAny?>('standalone'.toJS).dartify() == true;
    if (eigenstaendig) return InstallWeg.installiert;
    if (_pwa?.installBereit ?? false) return InstallWeg.knopf;
    final ua = nav.userAgent;
    final mac = ua.contains('Macintosh');
    // iPads geben sich als Mac aus, haben aber einen Touchscreen.
    if (ua.contains('iPhone') || ua.contains('iPad') || (mac && nav.maxTouchPoints > 1)) return InstallWeg.iphone;
    if (ua.contains('Android')) return InstallWeg.androidMenue;
    if (mac && ua.contains('Safari') && !ua.contains('Chrome')) return InstallWeg.macSafari;
    return InstallWeg.rechner;
  }

  void _viewportErgaenzen() {
    final meta = web.document.querySelector('meta[name="viewport"]');
    final inhalt = meta?.getAttribute('content');
    if (meta != null && inhalt != null && !inhalt.contains('viewport-fit')) {
      meta.setAttribute('content', '$inhalt, viewport-fit=cover');
    }
    _raenderLesen();
  }

  void _raenderLesen() {
    final probe = web.document.createElement('div') as web.HTMLElement;
    probe.style.cssText = 'position:fixed;visibility:hidden;pointer-events:none;'
        'padding:env(safe-area-inset-top) env(safe-area-inset-right) '
        'env(safe-area-inset-bottom) env(safe-area-inset-left)';
    web.document.body!.append(probe);
    final s = web.window.getComputedStyle(probe);
    double px(String name) => double.tryParse(s.getPropertyValue(name).replaceAll('px', '')) ?? 0;
    sichereRaender.value =
        EdgeInsets.fromLTRB(px('padding-left'), px('padding-top'), px('padding-right'), px('padding-bottom'));
    probe.remove();
  }

  /// Nur im Build für Cloudflare gesetzt (docs/pwa.md).
  static const _mitAbgleich = bool.fromEnvironment('ABGLEICH');

  @override
  final AbgleichNetz? abgleichNetz = _mitAbgleich ? const ServerNetz(_anfragen) : null;

  void Function()? _wiederDa;
  @override
  set beiWiederDa(void Function()? f) => _wiederDa = f;
  @override
  bool get sichtbar => web.document.visibilityState == 'visible';
  void _vielleichtWiederDa() {
    if (sichtbar) _wiederDa?.call();
  }

  @override
  void anmelden() => web.window.location.href = Uri.parse(web.document.baseURI).resolve('api/anmelden').toString();

  static Future<RohAntwort> _anfragen(String pfad, String? inhalt) async {
    final abbruch = web.AbortController();
    final uhr = Timer(const Duration(seconds: 30), () => abbruch.abort());
    try {
      final antwort = await web.window
          .fetch(
              pfad.toJS,
              web.RequestInit(
                method: inhalt == null ? 'GET' : 'POST',
                body: inhalt?.toJS,
                headers: {
                  'x-stoppapp': protokollFassung,
                  'x-requested-with': 'XMLHttpRequest',
                  if (inhalt != null) 'content-type': 'application/json',
                }.jsify()! as web.HeadersInit,
                cache: 'no-store',
                credentials: 'same-origin',
                // Eine Umleitung führt zur Anmeldeseite, nie zu Daten.
                redirect: 'manual',
                signal: abbruch.signal,
              ))
          .toDart;
      if (antwort.type == 'opaqueredirect') return const RohAntwort(0, '', umgeleitet: true);
      return RohAntwort(antwort.status, (await antwort.text().toDart).toDart);
    } finally {
      uhr.cancel();
    }
  }

  bool _schonGeoeffnet = false;

  @override
  Future<GeoeffneteDatenbank> datenbankOeffnen() async {
    // Beim zweiten Mal ging vorher meist etwas schief, vielleicht wegen einer
    // beschädigten Datei. Das zeigt sich erst beim Lesen, nicht hier.
    if (_schonGeoeffnet) await _pwa?.reparieren().toDart;
    _schonGeoeffnet = true;
    oeffnenAbbrechen();
    final oeffnen = _laufend = _Oeffnen();
    try {
      return await _oeffnen(oeffnen);
    } catch (_) {
      _schreibwache.freigeben(oeffnen);
      rethrow;
    } finally {
      if (identical(_laufend, oeffnen)) _laufend = null;
    }
  }

  _Oeffnen? _laufend;

  @override
  void oeffnenAbbrechen() {
    final alt = _laufend;
    if (alt == null) return;
    _laufend = null;
    alt.abgebrochen = true;
    if (!alt.gestartet) {
      _schreibwache.freigeben(alt);
      return;
    }
    _pwa?.workerNehmen().callAsFunction();
    _spaeterFreigeben(alt);
  }

  /// Ein beendeter Worker kann in Chromium noch bis zu 2 s weiterlaufen.
  void _spaeterFreigeben(_Oeffnen wer) =>
      Timer(const Duration(milliseconds: 2500), () => _schreibwache.freigeben(wer));

  Future<GeoeffneteDatenbank> _oeffnen(_Oeffnen oeffnen) async {
    final adresse = await _workerAdresse();
    oeffnen.pruefen();
    // Schon das Anlegen der Tabellen schreibt, deshalb vom Öffnen an halten.
    await _schreibwache.nehmen(oeffnen);
    oeffnen.pruefen();
    if (globalContext.has('SharedWorker')) _schreibwache.freigeben(oeffnen);
    oeffnen.gestartet = true;
    _pwa?.workerNehmen();
    final WasmDatabaseResult ergebnis;
    try {
      ergebnis = await WasmDatabase.open(
        databaseName: 'stoppapp',
        sqlite3Uri: Uri.parse('sqlite3.wasm'),
        driftWorkerUri: adresse,
      );
    } catch (_) {
      // Sonst träfe es die Worker des nächsten Versuchs.
      if (!oeffnen.abgebrochen) _pwa?.workerNehmen().callAsFunction();
      rethrow;
    }
    final db = StoppDatenbank(ergebnis.resolvedExecutor);
    if (oeffnen.abgebrochen) {
      unawaited(db.schliessen());
      oeffnen.pruefen();
    }
    final beenden = _pwa?.workerNehmen();
    db.beenden = (sauber) {
      beenden?.callAsFunction();
      sauber ? _schreibwache.freigeben(oeffnen) : _spaeterFreigeben(oeffnen);
    };
    if (ergebnis.chosenImplementation case WasmStorageImplementation.unsafeIndexedDb || WasmStorageImplementation.opfsLocks) {
      db.schreibt = (an) => an ? _schreibwache.halten(oeffnen) : _schreibwache.freigeben(oeffnen);
      // Frei gibt, wer die Daten geladen hat.
      db.schreibt!(true);
    } else {
      _schreibwache.freigeben(oeffnen);
    }
    final dauerhaft = ergebnis.chosenImplementation != WasmStorageImplementation.inMemory;
    if (dauerhaft) {
      _merken();
    } else if (_hatDaten()) {
      // Zum Beispiel bei vollem Speicher weicht drift still in den Arbeitsspeicher
      // aus. Die App sähe leer aus, obwohl es Daten gibt.
      unawaited(db.schliessen());
      throw StateError('Der dauerhafte Speicher ist gerade nicht erreichbar');
    }
    return GeoeffneteDatenbank(db, dauerhaft: dauerhaft);
  }

  static const _worker = 'drift_worker.js';

  /// Kurz nach einem Fassungswechsel bleibt der gemeinsame Worker von drift in
  /// Chromium manchmal stumm, und drift wartet ohne Ende. Deshalb zuerst
  /// anklopfen. Antwortet er nicht, startet eine andere Adresse einen frischen.
  ///
  /// Hat der stumme Worker aber die Datenbank offen, hängt er nur und schreibt
  /// vielleicht noch. Dann warten: Zwei Worker überschrieben einander.
  static Future<Uri> _workerAdresse() async {
    if (!globalContext.has('SharedWorker')) return Uri.parse(_worker);
    final ende = DateTime.now().add(const Duration(seconds: 55));
    while (true) {
      final belegt = await _belegterWorker();
      final adresse = belegt ?? _worker;
      if (await _anklopfen(adresse)) return Uri.parse(adresse);
      if (belegt == null && await _belegterWorker() == null) {
        return Uri.parse('$_worker?${DateTime.now().millisecondsSinceEpoch}');
      }
      if (DateTime.now().isAfter(ende)) throw TimeoutException('Datenbank-Worker hängt');
    }
  }

  /// Adresse des Workers, der die Datenbank offen hat (tool/drift_worker.dart).
  static Future<String?> _belegterWorker() async {
    const praefix = 'stoppapp-worker:';
    final locks = (web.window.navigator as JSObject).getProperty<web.LockManager?>('locks'.toJS);
    if (locks == null) return null;
    try {
      final stand = await locks.query().toDart;
      for (final l in stand.held.toDart) {
        if (l.name.startsWith(praefix)) return l.name.substring(praefix.length);
      }
    } catch (_) {
      // Nicht abfragbar: wie ohne Sperren.
    }
    return null;
  }

  static Future<bool> _anklopfen(String adresse) async {
    web.MessagePort? port;
    try {
      // Name und Anfrage wie in drift (wasm_setup.dart), damit es derselbe Worker ist.
      port = web.SharedWorker(adresse.toJS, 'drift worker'.toJS).port;
      final antwort = Completer<void>();
      port.onmessage = ((JSAny _) {
        if (!antwort.isCompleted) antwort.complete();
      }).toJS;
      port.postMessage({'type': 'RequestCompatibilityCheck', 'payload': 'stoppapp'}.jsify());
      await antwort.future.timeout(const Duration(seconds: 3));
      return true;
    } on TimeoutException {
      return false;
    } catch (_) {
      // Keine Worker erlaubt: Damit kommt drift selbst zurecht.
      return true;
    } finally {
      port?.close();
    }
  }

  static const _merkmal = 'stoppapp-daten';

  /// Merkt sich, dass es hier schon eine dauerhafte Datenbank gibt.
  static void _merken() {
    try {
      web.window.localStorage.setItem(_merkmal, '1');
    } catch (_) {
      // Kein Platz oder gesperrt: beim nächsten Öffnen wieder.
    }
  }

  static bool _hatDaten() {
    try {
      return web.window.localStorage.getItem(_merkmal) != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> installieren() async {
    await _pwa?.installieren().toDart;
    _aktualisieren();
  }

  @override
  void neueVersionLaden() => _pwa?.neueVersionLaden();

  @override
  Future<void> dauerhaftAnfragen() async {
    try {
      final speicher = (web.window.navigator as JSObject).getProperty<web.StorageManager?>('storage'.toJS);
      if (speicher == null || (await speicher.persisted().toDart).toDart) return;
      await speicher.persist().toDart;
    } catch (_) {
      // Kein Anspruch darauf: Der Browser entscheidet selbst.
    }
  }
}

/// Ein Versuch, die Datenbank zu öffnen.
class _Oeffnen {
  /// Der Worker läuft vielleicht schon.
  bool gestartet = false;
  bool abgebrochen = false;

  void pruefen() {
    if (abgebrochen) throw StateError('Öffnen abgebrochen');
  }
}

/// Ohne gemeinsamen Worker (Chrome auf Android) hat jeder Tab seinen eigenen.
/// Hängt der beim Schreiben, darf kein zweiter dieselbe Datei öffnen, er würde
/// sonst überschrieben. Die Sperre gilt beim Öffnen, bis die Daten geladen sind,
/// und beim Schreiben, bis der Worker fertig oder beendet ist. Schließt man den
/// Tab, ist beides weg.
class _Schreibwache {
  static const _name = 'stoppapp-schreibt';
  final _offen = <_Oeffnen, Completer<void>>{};

  web.LockManager? get _locks => (web.window.navigator as JSObject).getProperty<web.LockManager?>('locks'.toJS);

  void halten(_Oeffnen wer) {
    if (_offen.containsKey(wer)) return;
    final ende = _offen[wer] = Completer<void>();
    JSPromise<JSAny?> warten(web.Lock? _) => ende.future.then<JSAny?>((_) => null).toJS;
    _locks?.request(_name, warten.toJS as JSObject).toDart.ignore();
  }

  void freigeben(_Oeffnen wer) => _offen.remove(wer)?.complete();

  /// Wartet, bis niemand mehr schreibt, und hält die Sperre dann selbst.
  Future<void> nehmen(_Oeffnen wer) async {
    final locks = _locks;
    if (locks == null) return;
    final ende = _offen[wer] = Completer<void>();
    final erhalten = Completer<void>();
    final abbruch = web.AbortController();
    final uhr = Timer(const Duration(seconds: 50), () => abbruch.abort());
    JSPromise<JSAny?> gewaehrt(web.Lock? _) {
      erhalten.complete();
      return ende.future.then<JSAny?>((_) => null).toJS;
    }

    locks.request(_name, web.LockOptions(signal: abbruch.signal), gewaehrt.toJS).toDart.then((_) {}, onError: (Object e) {
      if (!erhalten.isCompleted) erhalten.completeError(e);
    });
    try {
      await erhalten.future;
    } finally {
      uhr.cancel();
    }
  }
}

/// Sperre über die Web Locks API. Der Browser gibt sie von selbst frei, wenn
/// der Tab geschlossen wird oder abstürzt.
class _WebSperre implements TabSperre {
  _WebSperre() {
    _kanal?.onmessage = ((web.MessageEvent e) {
      unawaited(_nachricht(e));
    }).toJS;
  }

  static const _name = 'stoppapp-tab';
  final web.BroadcastChannel? _kanal =
      globalContext.has('BroadcastChannel') ? web.BroadcastChannel('stoppapp-tab') : null;

  web.LockManager? get _locks => (web.window.navigator as JSObject).getProperty<web.LockManager?>('locks'.toJS);

  Completer<void>? _gehalten;
  Completer<void>? _abgegeben;
  web.AbortController? _wartend;
  Future<void> Function() _beiAnfrage = () async {};
  void Function() _beiVerlust = () {};

  @override
  set beiAnfrage(Future<void> Function() f) => _beiAnfrage = f;
  @override
  set beiVerlust(void Function() f) => _beiVerlust = f;

  Future<void> _nachricht(web.MessageEvent e) async {
    switch (e.data.dartify()) {
      case 'uebernehmen' when _gehalten != null:
        final gehalten = _gehalten;
        await _beiAnfrage();
        // Dauerte es zu lange, ist die Sperre schon weg oder inzwischen neu geholt.
        if (!identical(_gehalten, gehalten)) return;
        freigeben();
        _kanal?.postMessage('frei'.toJS);
      case 'frei':
        final a = _abgegeben;
        if (a != null && !a.isCompleted) a.complete();
    }
  }

  /// Fordert die Sperre an. Liefert `true`, sobald sie gehalten wird.
  Future<bool> _anfordern(web.LockOptions optionen) {
    final locks = _locks;
    // Sehr alte Browser und unsichere Verbindungen kennen keine Sperren.
    if (locks == null) return Future.value(true);
    final erhalten = Completer<bool>();
    final halten = Completer<void>();
    JSPromise<JSAny?> gewaehrt(web.Lock? lock) {
      if (lock == null) {
        erhalten.complete(false);
        return Future<JSAny?>.value().toJS;
      }
      _gehalten = halten;
      erhalten.complete(true);
      return halten.future.then<JSAny?>((_) => null).toJS;
    }

    locks.request(_name, optionen, gewaehrt.toJS).toDart.then((_) {}, onError: (Object _) {
      if (!erhalten.isCompleted) {
        erhalten.complete(false);
      } else if (identical(_gehalten, halten)) {
        // Ein anderer Tab hat die Sperre an sich gezogen.
        _gehalten = null;
        _beiVerlust();
      }
    });
    return erhalten.future;
  }

  @override
  Future<bool> versuchen() => _anfordern(web.LockOptions(ifAvailable: true));

  @override
  Future<void> warten() async {
    _wartend?.abort();
    final abbruch = _wartend = web.AbortController();
    final ok = await _anfordern(web.LockOptions(signal: abbruch.signal));
    if (!ok) await Completer<void>().future; // abgebrochen: nie fertig
    if (identical(_wartend, abbruch)) _wartend = null;
  }

  void _wartenAbbrechen() {
    _wartend?.abort();
    _wartend = null;
  }

  @override
  Future<void> uebernehmen() async {
    _wartenAbbrechen();
    final abgegeben = _abgegeben = Completer<void>();
    _kanal?.postMessage('uebernehmen'.toJS);
    // Ein eingefrorener Tab antwortet nicht, dann wird ohne ihn übernommen.
    await abgegeben.future.timeout(const Duration(seconds: 3), onTimeout: () {});
    _abgegeben = null;
    await _anfordern(web.LockOptions(steal: true));
  }

  @override
  void freigeben() {
    final g = _gehalten;
    _gehalten = null;
    if (g != null && !g.isCompleted) g.complete();
  }
}
