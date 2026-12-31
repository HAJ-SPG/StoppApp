# Web als dritte Plattform: installierbare PWA mit SQLite im Browser

**Ersetzt durch [ADR 0005](0005-reine-pwa.md).**

Die StoppApp läuft zusätzlich als **installierbare Web-App (PWA)**, gebaut aus demselben Flutter-Code. So lässt sie sich ohne Store und ohne Mac auf Android, iPhone, Windows und Mac installieren. Das hebt den Ausschluss von Web in der ursprünglichen Spec auf.

## Entscheidungen

- **Datenbank:** drift mit SQLite als WebAssembly, dasselbe Schema wie nativ. drift wählt die Ablage nach den Fähigkeiten des Browsers (OPFS oder IndexedDB) und bleibt bei einer vorhandenen Ablage. Ohne COOP/COEP-Header ist das in Chrome und Safari IndexedDB. Die App verlangt diese Header nicht, weil einfaches Hosting sie oft nicht setzen kann.
- **Genau ein Tab arbeitet:** Die App hält den ganzen Bestand im Arbeitsspeicher und schreibt nur Unterschiede. Zwei Tabs würden sich gegenseitig überschreiben. Deshalb hält ein Tab eine Sperre (Web Locks API). Ein zweiter zeigt einen Hinweis und kann übernehmen; der erste schreibt vorher fertig und schließt die Datenbank. Antwortet er nicht (eingefroren), wird ihm die Sperre nach 3 Sekunden entzogen, und er schreibt nichts mehr.
- **Native Teile getrennt:** `lib/aussen/aussen.dart` liefert per bedingtem Export `home_widget` und Co. nur auf Plattformen mit `dart:io`. Umgekehrt steckt alles Browser-Eigene hinter `WebUmgebung` (`lib/plattform/`). Android und iOS starten wie bisher.
- **Eigener Service Worker** (`web/sw.js`): Flutter erzeugt keinen brauchbaren mehr. `tool/pwa_bauen.dart` trägt nach dem Bauen alle Dateien mit Prüfsumme ein. Jede Version hat ihren eigenen Cache und wird erst gültig, wenn alles geladen ist. Unverändertes übernimmt sie aus der alten Version.
- **Updates stören nicht:** Eine neue Version wartet, bis man „Neu laden“ antippt oder die App neu öffnet. Sind mehrere Tabs offen, wird nichts von selbst ausgetauscht.
- **Nichts von fremden Servern:** CanvasKit, Schriften, SQLite und sogar die Ersatzschriften für Emojis und Symbole liegen bei der App.

## Considered Options

- **localStorage oder IndexedDB ohne SQLite:** eine zweite Datenschicht mit eigenen Fehlern und Migrationen.
- **Mehrere Tabs abgleichen:** viel Aufwand für einen seltenen Fall bei nur einer Nutzerin.
- **Flutter mit WebAssembly statt JavaScript (`--wasm`):** bringt ohne COOP/COEP wenig und verlangt neuere Browser.

## Consequences

- Browserdaten kann man in den Browser-Einstellungen löschen. Safari löscht Daten nicht installierter Seiten nach 7 Tagen ohne Besuch, deshalb rät die App am iPhone, zuerst zu installieren. Die installierte App hat dort einen eigenen Speicher.
- Ändert sich drift oder sqlite3 in `pubspec.lock`, muss `sh tool/web_datenbank.sh` laufen, sonst passen `sqlite3.wasm` und `drift_worker.js` nicht zusammen.
- Android, iPhone und Web haben je ihren eigenen Datenbestand, es gibt keinen Abgleich (geändert durch ADR 0004, nur für die Fassung bei Cloudflare).
