STATUS: IN ARBEIT

LAUF AKTIV SEIT 

# Fortschritt PWA, Redesign, Prüfung

Draft-PR: #13

## Woran gerade gearbeitet wird
Phase 2 beginnt: Ist-Zustand ansehen, Richtungen in `docs/design.md`.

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

## Phase 2: Redesign
- [ ] `docs/design.md`
- [ ] Umsetzung aller Screens, Icon, Manifest-Farben
- [ ] Screenshots geprüft und ersetzt

## Phase 3: Prüfung
- [ ] Runde 1
- [ ] Runde 2

## Annahmen
- Um dauerhaften Speicher bittet die App erst nach der ersten Änderung (Firefox fragt sichtbar nach).
- Bei zwei Tabs gewinnt der, in dem man „Hier weitermachen“ antippt.

## Umgebungs-Tipps
- Flutter wie im Auftrag klonen (etwa 1 Minute). `flutter analyze`, `flutter test` je 10 bis 20 s, Web-Build etwa 50 s.
- `flutter create` ändert `pubspec.lock`, `.metadata` und `analysis_options.yaml`: zurücksetzen.
- Playwright ist global installiert: `export NODE_PATH=$(npm root -g)`.
- GitHub-Release-Dateien lassen sich direkt laden, die Release-Seiten (HTML) sind gesperrt.
- CI-Stand: `gh api repos/HAJ-SPG/StoppApp/commits/<sha>/check-runs`.
