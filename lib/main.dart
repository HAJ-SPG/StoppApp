import 'dart:async';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'aussen/aussen.dart';
import 'data/datenbank.dart';
import 'data/drift_speicher.dart';
import 'domain/domain.dart';
import 'plattform/umgebung.dart';
import 'state/providers.dart';
import 'ui/app.dart';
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
  final db = StoppDatenbank(driftDatabase(name: 'stoppapp'));
  final speicher = DriftSpeicher(db);
  final dienst = StoppDienst(daten: await speicher.laden(), uhr: const SystemUhr(), speicher: speicher);
  dienst.tagesSicherstellen();
  unawaited(Aussen.starten(dienst));

  runApp(ProviderScope(
    overrides: [dienstProvider.overrideWithValue(dienst)],
    child: const StoppApp(),
  ));
}
