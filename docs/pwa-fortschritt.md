STATUS: IN ARBEIT

LAUF AKTIV SEIT 2026-12-25T02:37Z

# Fortschritt PWA, Redesign, Prüfung

Draft-PR: #13

## Woran gerade gearbeitet wird
Phase 2: Umsetzung der Richtung „Maßband“ (`docs/design.md`): zuerst `theme.dart`, `ui/band.dart`, Navigation, Heute, danach Kalender, Statistik, Ketten, Einstellungen, Icon.

## Übergabe vom Lauf 02:20 UTC (beendet um 02:40 UTC)
Der Lauf von 02:20 hatte seine Sperrzeile versehentlich geleert, deshalb liefen kurz zwei Läufe. Er hat aufgehört, der Lauf ab 02:37 arbeitet allein weiter.
- **Redesign nicht neu anfangen:** Es liegt halbfertig auf `claude/pwa-redesign` (abgezweigt von `056bc5d`). Nach Phase 1b mit `git merge origin/claude/pwa-redesign` übernehmen.
  - Umgestellt, aber noch nie angesehen und ohne Testlauf: `theme.dart`, `ui/band.dart`, Navigation, Heute, Kalender, Protokoll, Messungs-Sheet, Ketten, Einstellungen.
  - **Baut noch nicht:** `lib/ui/statistik/` nutzt alte Farbnamen (`go`, `goSoft`, 10 Fehler), dazu ein Typfehler in `band.dart` (`math.max` in `BandLaenge`).
  - Danach offen: Widget-Tests an neue Texte anpassen, `StatistikScreen` umbauen, Icon, Manifest- und `index.html`-Farben, SPEC Abschnitt 8, Screenshots prüfen.
  - Für die vier Befunde unten steht dort schon Code (`uhrzeitBearbeiten`, `uhrzeiten`, `messung_sheet.dart`), die Tests dazu fehlen.
- **CI „Web“ ist rot:** `playwright@1.56.1` kennt ubuntu-26.04 nicht („does not support chromium on ubuntu26.04-x64“). Neuere Playwright-Version oder `runs-on: ubuntu-24.04`. Die Abnahme lief in der CI also noch nie, nur lokal (grün). Android und iOS sind auf `e062fac` grün.
- `docs/pwa.md`, ADR 0003 und `web.yml` sagen noch, dass nichts veröffentlicht wird. Das ist durch Phase 1b überholt.

## Phase 1: PWA
- [x] Web-Projekt, native Teile getrennt (`lib/aussen/`, `lib/plattform/`)
- [x] Datenbank im Browser, dauerhafter Speicher, Tab-Sperre (`lib/ui/web_start.dart`)
- [x] Manifest, Icons, iOS-Meta-Tags, Safe-Areas
- [x] Eigener Service Worker, Updates, offline, Unterverzeichnis
- [x] „App installieren“ in den Einstellungen
- [x] Schreibfehler gehen nicht mehr verloren (`StoppDienst.speicherFehler`)
- [x] ADR 0003, SPEC, `docs/pwa.md`, Tests, Abnahme (`tool/abnahme/`) lokal grün
- [ ] CI (`web.yml`, `android.yml`, `ios.yml`) am PR grün
- [ ] Tablet und Desktop: Breite, Maus, Tastatur, Fokus (mit dem Redesign zusammen)

## Phase 1b: Veröffentlichen und README
- [ ] `.github/workflows/pages.yml`, erste Veröffentlichung
- [ ] Veröffentlichte Adresse geprüft
- [ ] README.md auf `claude/pwa`
- [ ] README.md und `docs/screenshots/` auf `main`
- [ ] README und Screenshots nach dem Redesign auf beiden Branches aktualisiert

## Phase 2: Redesign
- [x] `docs/design.md`
- [ ] Umsetzung aller Screens, Icon, Manifest-Farben
- [ ] Screenshots geprüft und ersetzt

## Phase 3: Prüfung
- [ ] Runde 1
- [ ] Runde 2
- [ ] Schlussprüfung ganz am Ende gegen Endstand und veröffentlichte App (Kommentar der Eigentümerin am PR, 25.12.2026)
- [ ] Sicherheit App und Web: Einschleusen über Eingaben, CSP per Meta-Tag, keine fremden Server, Service Worker, gemeinsamer Speicher unter `haj-spg.github.io`, beschädigte Daten
- [ ] Sicherheit Repo und Lieferkette: Geheimnisse und persönliche Daten (auch Historie), Abhängigkeiten, Prüfsummen von `sqlite3.wasm` und `drift_worker.js`, Actions (Rechte, feste Commit-SHA), Android- und iOS-Einstellungen
- [ ] Fixes der Schlussprüfung von frischem Subagent geprüft
- [ ] `docs/pruefbericht.md`, keine offenen Fehler mit hohem oder mittlerem Schweregrad

## Befunde (noch zu beheben, erst Test, dann Fix)
- [ ] Messung bearbeiten rundet Start und Stopp auf Minuten, auch wenn man nur das Ereignis ändert; Messungen unter 1 Min lassen sich dann gar nicht speichern (`messung_sheet.dart`).
- [ ] Lücke nachtragen: vorbelegte Zeiten verlieren die Sekunden und überschneiden sich mit der vorigen Messung.
- [ ] Messung über den Tageswechsel hinaus (03:50–04:10): Der Stopp wird beim Bearbeiten auf den falschen Kalendertag gelegt.
- [ ] Statistik „Uhrzeit“: Am Tag der Zeitumstellung um 1 h verschoben, wenn der Tageswechsel vor der Umstellung liegt (`uhrzeiten`).

## Annahmen
- Um dauerhaften Speicher bittet die App erst nach der ersten Änderung (Firefox fragt sichtbar nach).
- Bei zwei Tabs gewinnt der, in dem man „Hier weitermachen“ antippt.

## Umgebungs-Tipps
- Flutter wie im Auftrag klonen (etwa 1 Minute). `flutter analyze`, `flutter test` je 10 bis 20 s, Web-Build etwa 50 s.
- `flutter create` ändert `pubspec.lock`, `.metadata` und `analysis_options.yaml`: zurücksetzen.
- Playwright ist global installiert: `export NODE_PATH=$(npm root -g)`.
- GitHub-Release-Dateien lassen sich direkt laden, die Release-Seiten (HTML) sind gesperrt.
- CI-Stand: `gh api repos/HAJ-SPG/StoppApp/commits/<sha>/check-runs`.
