# StoppApp als PWA bauen und ausliefern

Die PWA ist nirgends veröffentlicht. Ob und wo sie liegt, entscheidet die Eigentümerin.

## Bauen

```sh
flutter pub get
dart run tool/pwa_bauen.dart --base-href /StoppApp/
```

- `--base-href` ist das Verzeichnis, unter dem die App liegt, mit `/` am Anfang und Ende. Liegt sie direkt auf der Domain, weglassen.
- Das Ergebnis liegt in `build/web`. Nicht `flutter build web` allein verwenden: Dann fehlt dem Service Worker die Dateiliste.
- Fertig gebaut für `/StoppApp/` gibt es sie auch bei GitHub unter „Actions“ → „Web“ → „Artifacts“ → `stoppapp-pwa`.

## Ausliefern

Jeder statische Webspace genügt. Nötig sind nur:

- **HTTPS** (Ausnahme: `localhost`). Ohne HTTPS keine Installation und kein Offline-Betrieb.
- Alle Dateien aus `build/web` unverändert hochladen, möglichst in einem Rutsch.
- `sw.js` und `index.html` nicht lange zwischenspeichern lassen, falls das einstellbar ist.

Besondere Header (COOP/COEP) braucht die App nicht. **Die Adresse sollte dauerhaft sein:** Der Browser bindet die Daten daran. Auf einer neuen Adresse beginnt die App leer.

### Zum Beispiel GitHub Pages

Das wäre öffentlich erreichbar (die Messungen bleiben trotzdem nur auf dem Gerät):

1. Repository → Settings → Pages → Source „GitHub Actions“.
2. In `web.yml` einen Schritt mit `actions/upload-pages-artifact` und einen Job mit `actions/deploy-pages` ergänzen.
3. Die App liegt dann unter `https://<konto>.github.io/StoppApp/`.

## Ausprobieren

```sh
node tool/abnahme/server.mjs build/web /StoppApp/ 8080
```

Danach `http://127.0.0.1:8080/StoppApp/` öffnen.

## Installieren

| Gerät | So geht es |
|---|---|
| Android (Chrome) | Einstellungen in der App → „Installieren“, oder Browser-Menü → „App installieren“ |
| iPhone, iPad | Safari → Teilen → „Zum Home-Bildschirm“. Zuerst installieren, dann messen: Die installierte App hat ihren eigenen Speicher. |
| Windows, Mac (Chrome, Edge) | Installationssymbol in der Adresszeile oder Einstellungen in der App |
| Mac (Safari) | Ablage → „Zum Dock hinzufügen“ |

## Prüfen

```sh
export NODE_PATH="$(npm root -g)"   # Playwright global installiert
node tool/abnahme/pwa.mjs           # Messung, Neuladen, zwei Tabs, Neustart, offline
node tool/abnahme/update.mjs        # neue und unvollständige Versionen
```

## Herkunft der mitgelieferten Dateien

| Datei | Herkunft |
|---|---|
| `web/sqlite3.wasm` | [sqlite3.dart](https://github.com/simolus3/sqlite3.dart), Release `sqlite3-3.9.0`, SHA-256 `e7451780e78c56ff864fe9317a0fbcd6aeb2e8de3beba7f5efd963202f7ec3d9` |
| `web/drift_worker.js` | aus `tool/drift_worker.dart` übersetzt, drift 2.35.3 und sqlite3 3.9.0 |
| `web/schriften/` | Noto Color Emoji und Noto Sans Symbols von Google Fonts (OFL), Pfade wie in Flutter 3.47.9. Fehlt nach einem Flutter-Update eine Schrift, erscheinen seltene Zeichen als Kästchen. |
| `web/icons/`, `web/favicon.png` | aus `assets/icon/icon.png` mit `sh tool/web_icons.sh` |

Nach einem Update von drift oder sqlite3: `sh tool/web_datenbank.sh`.

## Ungetestet

Auf echten Geräten wurde noch nichts geprüft, auch nicht in Safari und Firefox.
