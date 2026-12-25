STATUS: IN ARBEIT

LAUF AKTIV SEIT 2026-12-25T02:37Z

# Fortschritt PWA, Redesign, Prüfung

Draft-PR: #13

## Woran gerade gearbeitet wird
Phase 2: Umsetzung der Richtung „Maßband“ (`docs/design.md`): zuerst `theme.dart`, `ui/band.dart`, Navigation, Heute, danach Kalender, Statistik, Ketten, Einstellungen, Icon.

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
