// Baut die PWA nach build/web. Aufruf im Wurzelverzeichnis:
//   dart run tool/pwa_bauen.dart [--base-href /StoppApp/]
// Für Cloudflare, mit Abgleich:
//   dart run tool/pwa_bauen.dart --dart-define=ABGLEICH=true
//
// Nach „flutter build web“ werden ungenutzte Dateien entfernt und die Liste
// aller Dateien samt Prüfsummen in den Service Worker geschrieben.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

Future<void> main(List<String> args) async {
  final flutter = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final p = await Process.start(
    flutter,
    ['build', 'web', '--release', '--no-web-resources-cdn', '--no-wasm-dry-run', ...args],
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await p.exitCode;
  if (code != 0) exit(code);
  richtlinieEinsetzen(File('build/web/index.html'));
  serviceWorkerFertigstellen(Directory('build/web'));
}

/// Nur eigene Dateien, keine fremden Server, kein eingeschleuster Code. Erst
/// hier eingesetzt, weil „flutter run“ im Entwicklungsmodus mehr braucht.
const _richtlinie = "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'nonce-stoppapp'; "
    "img-src 'self'; connect-src 'self'; worker-src 'self'; manifest-src 'self'; base-uri 'self'; form-action 'none'";

void richtlinieEinsetzen(File index) {
  final html = index.readAsStringSync();
  if (!html.contains('<!--CSP-->')) {
    stderr.writeln('index.html: Platzhalter für die Content-Security-Policy fehlt.');
    exit(1);
  }
  index.writeAsStringSync(html.replaceFirst(
      '<!--CSP-->', '<meta http-equiv="Content-Security-Policy" content="$_richtlinie">'));
}

/// Nur die volle CanvasKit-Fassung wird geladen (flutter_bootstrap.js).
bool _ueberfluessig(String pfad) =>
    pfad == 'flutter_service_worker.js' ||
    pfad == '.last_build_id' ||
    pfad.endsWith('.symbols') ||
    pfad.endsWith('.map') ||
    (pfad.startsWith('canvaskit/') && pfad != 'canvaskit/canvaskit.js' && pfad != 'canvaskit/canvaskit.wasm');

/// Lizenztexte und der Service Worker selbst gehören nicht in den Cache.
bool _nichtCachen(String pfad) => pfad == 'sw.js' || pfad.endsWith('OFL.txt');

void serviceWorkerFertigstellen(Directory web) {
  final wurzel = web.absolute.path;
  final kern = <String, String>{};
  final zusatz = <String, String>{};
  final dateien = web.listSync(recursive: true).whereType<File>().toList()..sort((a, b) => a.path.compareTo(b.path));
  for (final f in dateien) {
    final pfad = f.absolute.path.substring(wurzel.length + 1).replaceAll(r'\', '/');
    if (_ueberfluessig(pfad)) {
      f.deleteSync();
      continue;
    }
    if (_nichtCachen(pfad)) continue;
    final summe = sha256.convert(f.readAsBytesSync()).toString().substring(0, 16);
    // Der Browser fragt nach der kodierten Adresse.
    final adresse = pfad.split('/').map(Uri.encodeComponent).join('/');
    (pfad.startsWith('schriften/') ? zusatz : kern)[adresse] = summe;
  }
  final sw = File('${web.path}/sw.js');
  final quelle = sw.readAsStringSync();
  final liste = jsonEncode({'kern': kern, 'zusatz': zusatz});
  final version = sha256.convert(utf8.encode(quelle + liste)).toString().substring(0, 12);
  final platzhalter = RegExp(r'/\*DATEIEN\*/.*?/\*ENDE\*/', dotAll: true);
  if (!quelle.contains('__VERSION__') || !platzhalter.hasMatch(quelle)) {
    stderr.writeln('sw.js: Platzhalter fehlen.');
    exit(1);
  }
  sw.writeAsStringSync(quelle.replaceFirst('__VERSION__', version).replaceFirst(platzhalter, liste));
  stdout.writeln('Service Worker $version: ${kern.length} Dateien, ${zusatz.length} Ersatzschriften.');
}
