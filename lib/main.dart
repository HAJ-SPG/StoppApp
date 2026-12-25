import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'aussen/aussen.dart';
import 'data/drift_speicher.dart';
import 'data/oeffnen_nativ.dart';
import 'domain/domain.dart';
import 'plattform/umgebung.dart';
import 'state/providers.dart';
import 'ui/app.dart';
import 'ui/theme.dart';
import 'ui/web_start.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'de_AT';
  await initializeDateFormatting('de_AT');

  final web = webUmgebungAnlegen();
  if (web != null) {
    // Ohne eigenen Semantik-Baum wäre die Seite für Screenreader leer.
    SemanticsBinding.instance.ensureSemantics();
    runApp(WebStart(umgebung: web));
    return;
  }

  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await _nativStarten();
}

/// Android und iOS: Datenbank öffnen und die App zeigen.
bool _startet = false;

Future<void> _nativStarten() async {
  // „Erneut versuchen“ mehrmals angetippt: Zwei Dienste würden sich überschreiben.
  if (_startet) return;
  _startet = true;
  try {
    await _nativOeffnen();
  } finally {
    _startet = false;
  }
}

Future<void> _nativOeffnen() async {
  // Vor dem Laden: Ein Tipp im Widget kann gerade im Hintergrund gespeichert werden.
  await Aussen.anmelden();
  final db = nativOeffnen();
  final StoppDienst dienst;
  try {
    final speicher = DriftSpeicher(db);
    dienst = StoppDienst(daten: await speicher.laden(), uhr: const SystemUhr(), speicher: speicher);
  } catch (e) {
    debugPrint('Datenbank: $e');
    Aussen.abmelden();
    try {
      await db.close();
    } catch (_) {}
    runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: stoppTheme(Brightness.light),
      darkTheme: stoppTheme(Brightness.dark),
      home: const StartMeldung(
        titel: 'Daten nicht erreichbar',
        text: 'Die gespeicherten Daten konnten nicht geöffnet werden. Es wurde nichts gelöscht.',
        knopf: 'Erneut versuchen',
        onTap: _nativStarten,
      ),
    ));
    return;
  }
  dienst.tagesSicherstellen();
  unawaited(Aussen.starten(dienst));
  runApp(ProviderScope(
    overrides: [dienstProvider.overrideWithValue(dienst)],
    child: const StoppApp(),
  ));
}
