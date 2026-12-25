STATUS: IN ARBEIT

LAUF AKTIV SEIT 2026-12-25T02:37Z

# Fortschritt PWA, Redesign, Prüfung

Draft-PR: #13

## Woran gerade gearbeitet wird
Phase 1b: erste Veröffentlichung läuft über `pages.yml`. Sobald der Job „live“ grün ist: `README.md` und die vier Bilder (`heute`, `laeuft`, `kalender`, `statistik`) auf `main` pushen.
Danach Phase 2: `git merge origin/claude/pwa-redesign` (halbfertiges Redesign „Maßband“, `docs/design.md`). Offen darin: `lib/ui/statistik/` auf neue Farbnamen umstellen, Typfehler in `band.dart` (`math.max` in `BandLaenge`), Widget-Tests an neue Texte anpassen, Icon, Manifest- und `index.html`-Farben, SPEC Abschnitt 8, Bilder ansehen.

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
- [x] README.md auf `claude/pwa` (Bilder noch mit altem Aussehen)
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

- [ ] Erster Start ohne Ketten: „Kette wählen“ öffnet ein Sheet, das nur „Keine Kette“ bietet (Sackgasse). Dort „Neue Kette“ anbieten.

## Annahmen
- Um dauerhaften Speicher bittet die App erst nach der ersten Änderung (Firefox fragt sichtbar nach).
- Bei zwei Tabs gewinnt der, in dem man „Hier weitermachen“ antippt.

## Umgebungs-Tipps
- Flutter wie im Auftrag klonen (etwa 1 Minute). `flutter analyze`, `flutter test` je 10 bis 20 s, Web-Build etwa 50 s.
- `flutter create` ändert `pubspec.lock`, `.metadata` und `analysis_options.yaml`: zurücksetzen.
- Playwright ist global installiert: `export NODE_PATH=$(npm root -g)`.
- GitHub-Release-Dateien lassen sich direkt laden, die Release-Seiten (HTML) sind gesperrt.
- `https://haj-spg.github.io` ist aus der Sandbox gesperrt. Der Job „live“ in `pages.yml` prüft die veröffentlichte Adresse mit einem echten Browser (`tool/abnahme/live.mjs`).
- Bilder mit Beispieldaten: `tool/abnahme/bilder.mjs` (Aufruf steht oben in der Datei), etwa 20 s für alle Szenen.
- CI-Stand: `gh api repos/HAJ-SPG/StoppApp/commits/<sha>/check-runs`.
