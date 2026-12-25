import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../data/drift_speicher.dart';
import '../data/oeffnen_nativ.dart';
import '../domain/domain.dart';
import 'absprache.dart';
import 'aussen_ziel.dart';

/// Brücke zu Homescreen-Widget, iOS-Live-Activity und Android-Notification
/// (Spec Abschnitt 11, ADR 0002).
///
/// - Die App schreibt nach jeder Änderung den Widget-Schnappschuss und stößt
///   die nativen Anzeigen an.
/// - Ein Tipp außerhalb der App landet nativ mit Zeitstempel in der
///   Warteschlange und weckt die App im Hintergrund ([aussenHintergrund]).
///   Läuft die App, arbeitet sie die Warteschlange selbst ab, sonst tut es
///   der Hintergrund mit eigener Datenbankverbindung.
class Aussen {
  Aussen._();

  static const appGroup = 'group.com.hajspg.stoppapp';
  static const schnappschussSchluessel = 'schnappschuss';
  static const warteschlangeSchluessel = 'warteschlange';
  static const erledigtSchluessel = 'warteschlange_erledigt';
  static const androidWidget = 'com.hajspg.stoppapp.StoppWidget';
  static const iosWidget = 'StoppWidget';
  static const _kanal = MethodChannel('stoppapp/aussen');

  @visibleForTesting
  static bool immerAktiv = false;
  static bool get _plattform => immerAktiv || (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  static Future<void> vorbereiten() async {
    if (Platform.isIOS) await HomeWidget.setAppGroupId(appGroup);
  }

  static Absprache? _absprache;
  static Completer<StoppDienst> _dienst = Completer();

  /// Vor dem Öffnen der Datenbank: Ab jetzt fragt der Hintergrund die App, und
  /// ein schon laufender Hintergrund darf fertig schreiben.
  static Future<void> anmelden() async {
    if (!_plattform) return;
    // Anfragen warten, bis der neue Dienst steht, auch nach einem Fehlversuch.
    _dienst = Completer();
    _anmelden();
    await (await Absprache.fragen(Absprache.hintergrund))?.call();
  }

  static void _anmelden() {
    _absprache?.abmelden();
    _absprache = Absprache.anmelden(Absprache.app, () async {
      final dienst = await _dienst.future;
      await abarbeiten(dienst);
      // Auch ohne Änderung: Das Widget kann noch den Stand von gestern zeigen.
      await anzeigen(dienst, erzwingen: true);
    });
  }

  /// Die Oberfläche endet oder die Datenbank ließ sich nicht öffnen: Der
  /// Hintergrund arbeitet wieder selbst.
  static void abmelden() {
    _absprache?.abmelden();
    _absprache = null;
  }

  /// Einmal beim App-Start, nach [anmelden]: Hintergrund-Rückruf registrieren,
  /// Anzeigen bei jeder Änderung aktualisieren.
  static Future<void> starten(StoppDienst dienst) async {
    if (!_plattform) return;
    if (!_dienst.isCompleted) _dienst.complete(dienst);
    try {
      await vorbereiten();
      await HomeWidget.registerInteractivityCallback(aussenHintergrund);
    } catch (e) {
      debugPrint('Aussen: $e');
    }

    var geplant = false;
    dienst.beobachten(() {
      if (geplant) return;
      geplant = true;
      scheduleMicrotask(() {
        geplant = false;
        anzeigen(dienst);
      });
    });

    await abarbeiten(dienst);
    await anzeigen(dienst, erzwingen: true);
  }

  /// Beim Zurückkehren in die App: Warteschlange als Rückfall abarbeiten und
  /// die Anzeigen neu setzen (z. B. eine weggewischte Notification).
  static Future<void> fortsetzen(StoppDienst dienst) async {
    if (!_plattform) return;
    if (_absprache == null) _anmelden();
    await abarbeiten(dienst);
    await anzeigen(dienst, erzwingen: true);
  }

  /// Hat ein Tipp im Widget die App geöffnet, das passende Ziel.
  static Future<AussenZiel?> startZiel() async => aussenZiel(await HomeWidget.initiallyLaunchedFromHomeWidget());

  /// Tipps im Widget, während die App schon läuft.
  static Stream<AussenZiel?> get ziele => HomeWidget.widgetClicked.map(aussenZiel);

  static final _schlangen = Expando<FernWarteschlange>();
  static String? _zuletzt;

  /// Schreibt den Schnappschuss und aktualisiert Widget, Live Activity und
  /// Notification. Ohne [erzwingen] nur, wenn sich der Schnappschuss geändert hat.
  static Future<void> anzeigen(StoppDienst dienst, {bool erzwingen = false}) async {
    if (!_plattform) return;
    final json = widgetSchnappschussJson(dienst.daten, dienst.jetzt);
    if (!erzwingen && json == _zuletzt) return;
    _zuletzt = json;
    try {
      await HomeWidget.saveWidgetData<String>(schnappschussSchluessel, json);
      await HomeWidget.updateWidget(qualifiedAndroidName: androidWidget, iOSName: iosWidget);
      if (Platform.isIOS) await _kanal.invokeMethod<void>('liveActivity', json);
    } catch (e) {
      debugPrint('Aussen.anzeigen: $e');
    }
  }

  /// Wendet alle wartenden Tipps der Reihe nach an und merkt sich, welche
  /// gespeichert sind. Die Warteschlange selbst schreibt nur die native Seite;
  /// sie entfernt erledigte beim nächsten Tipp. So kann kein Tipp verloren
  /// gehen, der zwischen Lesen und Schreiben ankommt.
  static Future<void> abarbeiten(StoppDienst dienst) async {
    if (!_plattform) return;
    try {
      final alle = warteschlangeLesen(await HomeWidget.getWidgetData<String>(warteschlangeSchluessel));
      if (alle.isEmpty) return;
      final vorher = erledigtLesen(await HomeWidget.getWidgetData<String>(erledigtSchluessel));
      final offen = alle.where((a) => !vorher.contains(a.id)).toList();
      if (offen.isEmpty) return;
      final neu = await (_schlangen[dienst] ??= FernWarteschlange(dienst)).abarbeiten(offen);
      if (neu.isEmpty) return;
      await HomeWidget.saveWidgetData<String>(
          erledigtSchluessel, erledigtJson(alle.map((a) => a.id).where((id) => vorher.contains(id) || neu.contains(id))));
    } catch (e) {
      debugPrint('Aussen.abarbeiten: $e');
    }
  }
}

/// Wird von `home_widget` im Hintergrund aufgerufen, nachdem ein Tipp in die
/// Warteschlange geschrieben wurde. Mehrere Tipps laufen nacheinander.
@pragma('vm:entry-point')
Future<void> aussenHintergrund(Uri? uri) {
  final lauf = _reihe.then((_) => _hintergrund());
  _reihe = lauf.catchError((_) {});
  return lauf;
}

Future<void> _reihe = Future.value();

Future<void> _hintergrund() async {
  WidgetsFlutterBinding.ensureInitialized();
  final ende = Completer<void>();
  final absprache = Absprache.anmelden(Absprache.hintergrund, () => ende.future);
  try {
    final app = await Absprache.fragen(Absprache.app);
    if (app != null) {
      // Die App lebt und arbeitet den Tipp ab. Zuerst freigeben: Startet sie
      // gerade, wartet sie auf den Hintergrund.
      ende.complete();
      await app();
      return;
    }

    await Aussen.vorbereiten();
    final db = nativOeffnen();
    try {
      final speicher = DriftSpeicher(db);
      final dienst = StoppDienst(daten: await speicher.laden(), uhr: const SystemUhr(), speicher: speicher);
      await Aussen.abarbeiten(dienst);
      await dienst.gespeichert;
      // Nicht gespeichert: Der Tipp wartet weiter, die Anzeige bleibt beim alten Stand.
      if (dienst.speicherFehler == null) await Aussen.anzeigen(dienst, erzwingen: true);
    } finally {
      await db.close();
    }
  } finally {
    if (!ende.isCompleted) ende.complete();
    // `fertig` noch zustellen, bevor der Name verschwindet.
    await Future<void>.delayed(Duration.zero);
    absprache.abmelden();
  }
}
