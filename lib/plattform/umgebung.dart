import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../abgleich/abgleicher.dart';
import '../data/datenbank.dart';

export 'umgebung_nativ.dart' if (dart.library.js_interop) 'umgebung_web.dart' show webUmgebungAnlegen;

/// Wie man die App in diesem Browser installiert.
enum InstallWeg {
  /// Läuft schon als installierte App.
  installiert,

  /// Der Browser bietet die Installation an, ein Knopf genügt.
  knopf,

  /// iPhone und iPad: Teilen → „Zum Home-Bildschirm“.
  iphone,

  /// Safari am Mac: Ablage → „Zum Dock hinzufügen“.
  macSafari,

  /// Android ohne Installationsangebot: Browser-Menü.
  androidMenue,

  /// Rechner ohne Installationsangebot, z. B. Firefox.
  rechner,
}

class GeoeffneteDatenbank {
  const GeoeffneteDatenbank(this.db, {required this.dauerhaft});
  final StoppDatenbank db;

  /// `false`: Der Browser kann nichts speichern, die Daten leben nur im Arbeitsspeicher.
  final bool dauerhaft;
}

/// Alles, was es nur im Browser gibt (ADR 0003). Tests setzen eine eigene
/// Umsetzung ein, Android und iOS haben keine.
abstract class WebUmgebung {
  Future<GeoeffneteDatenbank> datenbankOeffnen();

  /// Bricht ein laufendes [datenbankOeffnen] ab und beendet dessen Worker. Der
  /// könnte sonst später noch schreiben.
  void oeffnenAbbrechen();

  /// Sorgt dafür, dass höchstens ein Tab die Daten hält.
  TabSperre get sperre;

  ValueListenable<InstallWeg> get installWeg;

  /// Öffnet den Installationsdialog des Browsers.
  Future<void> installieren();

  /// Eine neue Fassung der App ist geladen und wartet.
  ValueListenable<bool> get neueVersion;

  /// Wechselt auf die neue Fassung und lädt die Seite neu.
  void neueVersionLaden();

  /// Bittet den Browser, die Daten nicht von sich aus zu löschen.
  Future<void> dauerhaftAnfragen();

  /// Verbindung für den Abgleich. `null`, wo es keinen gibt (GitHub Pages).
  AbgleichNetz? get abgleichNetz;

  /// Verwaltung der angemeldeten Geräte, `null` ohne Abgleich.
  GeraeteNetz? get geraeteNetz;

  /// Meldet, wenn die App wieder sichtbar oder das Netz wieder da ist.
  set beiWiederDa(void Function()? f);
  bool get sichtbar;

  /// Verlässt die App und öffnet die Anmeldung. Danach kommt man zurück.
  void anmelden();

  /// Ränder für Kerbe und Home-Anzeige, die Flutter im Browser nicht kennt.
  ValueListenable<EdgeInsets> get sichereRaender;
}

/// Die App hält den ganzen Datenbestand im Arbeitsspeicher und schreibt nur
/// Unterschiede. Zwei Tabs würden sich gegenseitig überschreiben, deshalb
/// arbeitet immer nur der Tab, der diese Sperre hält.
abstract class TabSperre {
  /// Nimmt die Sperre, wenn sie frei ist.
  Future<bool> versuchen();

  /// Wartet, bis der andere Tab die Sperre abgibt (z. B. weil er geschlossen wurde).
  Future<void> warten();

  /// Bittet den anderen Tab, fertig zu schreiben, und nimmt ihm die Sperre ab.
  Future<void> uebernehmen();

  /// Gibt die Sperre ab.
  void freigeben();

  /// Ein anderer Tab möchte übernehmen: fertig schreiben und schließen.
  /// Danach gibt die Sperre sich selbst frei.
  set beiAnfrage(Future<void> Function() f);

  /// Die Sperre ist ohne Absprache weg, ab sofort nichts mehr schreiben.
  set beiVerlust(void Function() f);
}
