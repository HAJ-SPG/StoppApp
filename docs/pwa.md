# StoppApp als PWA bauen und ausliefern

Die App liegt unter <https://haj-spg.github.io/StoppApp/>. Jeder Push auf `claude/pwa` prüft, baut und veröffentlicht sie (`.github/workflows/pages.yml`), außer der Commit beginnt mit `WIP:`.

**Nicht mehr ändern**, weil sonst vorhandene Daten verloren gehen oder die App doppelt installiert wird: die Adresse, der Datenbankname `stoppapp` (`lib/plattform/umgebung_web.dart`) und die `id` im Manifest. Schemaänderungen nur mit getesteter Migration.

## Bauen

```sh
flutter pub get
dart run tool/pwa_bauen.dart --base-href /StoppApp/
```

- `--base-href` ist das Verzeichnis, unter dem die App liegt, mit `/` am Anfang und Ende. Liegt sie direkt auf der Domain, weglassen.
- Das Ergebnis liegt in `build/web`. Nicht `flutter build web` allein verwenden: Dann fehlt dem Service Worker die Dateiliste.
- Fertig gebaut für `/StoppApp/` gibt es sie auch bei GitHub unter „Actions“ → „Web“ → „Artifacts“ → `stoppapp-pwa`.

**Fassung mit Abgleich** (für Cloudflare, liegt unter `/`):

```sh
dart run tool/pwa_bauen.dart --dart-define=ABGLEICH=true
(cd server && npm ci --ignore-scripts && npm test)
node tool/abnahme/abgleich.mjs   # zwei Geräte gegen den Worker auf diesem Rechner
```

Fertig gebaut liegt sie bei GitHub unter „Artifacts“ → `stoppapp-cloudflare`. Veröffentlichen: [`docs/cloudflare-einrichtung.md`](cloudflare-einrichtung.md).

Selbst ausprobieren, im Ordner `server`:

```sh
npx wrangler d1 migrations apply stoppapp-db --local
node skripte/zugangscode.mjs neu --lokal
npx wrangler dev      # dann http://localhost:8787 öffnen
```

## Ausliefern

Jeder statische Webspace genügt. Nötig sind nur:

- **HTTPS** (Ausnahme: `localhost`). Ohne HTTPS keine Installation und kein Offline-Betrieb.
- Alle Dateien aus `build/web` unverändert hochladen, möglichst in einem Rutsch.
- `sw.js` und `index.html` nicht lange zwischenspeichern lassen, falls das einstellbar ist.

Besondere Header (COOP/COEP) braucht die App nicht. **Die Adresse sollte dauerhaft sein:** Der Browser bindet die Daten daran. Auf einer neuen Adresse beginnt die App leer.

**Zurück auf eine ältere Fassung:** den Commit mit `git revert` zurücknehmen und pushen. Das Datenbankschema (seit dem Abgleich Version 2) darf dabei nicht zurückgehen, sonst öffnet die ältere Fassung vorhandene Daten nicht. Einen alten Lauf erneut zu starten genügt nicht, er überschreibt keinen neueren.

## Ausprobieren

```sh
node tool/abnahme/server.mjs build/web /StoppApp/ 8080
```

Danach `http://127.0.0.1:8080/StoppApp/` öffnen.

## Sicherheit

- Beim Bauen setzt `tool/pwa_bauen.dart` eine Content-Security-Policy ein: nur eigene Dateien, keine fremden Server.
- Der Service Worker nimmt in eine neue Fassung nur Dateien auf, deren Prüfsumme passt, egal ob aus dem Netz oder aus der vorigen Fassung. `index.html` und `pwa.js` prüft er bei jedem Aufruf, weil ohne sie auch die Reparatur nicht liefe.
- **Unter `haj-spg.github.io` keine Seiten mit fremdem Code veröffentlichen.** Jede Seite derselben Herkunft kann die Daten der StoppApp lesen, ändern und löschen und ihre zwischengespeicherten Dateien austauschen.
- Der Datenbank-Worker hält eine Sperre `stoppapp-worker:<Adresse>`, solange er lebt. Daran erkennt die App einen, der nur hängt, und startet keinen zweiten daneben.
- Ohne gemeinsamen Worker (Chrome auf Android) hält der Tab beim Öffnen und Schreiben die Sperre `stoppapp-schreibt`. Musste er einen hängenden Worker beenden, gibt er sie erst 2,5 s später frei. Ein anderer Tab öffnet die Datenbank erst danach.
- Den Namen der Tab-Sperre (`stoppapp-tab`) nicht ändern: Ein Tab mit alter und einer mit neuer Fassung würden sonst gleichzeitig schreiben.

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
node tool/abnahme/live.mjs https://haj-spg.github.io/StoppApp/   # veröffentlichte App
```

## Herkunft der mitgelieferten Dateien

| Datei | Herkunft |
|---|---|
| `web/sqlite3.wasm` | [sqlite3.dart](https://github.com/simolus3/sqlite3.dart), Release `sqlite3-3.9.0`, SHA-256 `e7451780e78c56ff864fe9317a0fbcd6aeb2e8de3beba7f5efd963202f7ec3d9` |
| `web/drift_worker.js` | aus `tool/drift_worker.dart` übersetzt, drift 2.35.3 und sqlite3 3.9.0 |
| `web/schriften/` | Noto Color Emoji, Noto Sans Symbols und Noto Sans (Kyrillisch, Griechisch) von Google Fonts (OFL), Pfade wie in Flutter 3.47.9. Arabisch, Hebräisch, Chinesisch, Japanisch, Koreanisch und andere Schriften fehlen und erscheinen als Kästchen. Fehlt nach einem Flutter-Update eine Schrift, erscheinen seltene Zeichen als Kästchen. |
| `web/icons/`, `web/favicon.png` | gezeichnet von `tool/icons/icons.mjs`, dort entstehen auch alle Icons und Startbilder für Android und iOS |

Nach einem Update von drift oder sqlite3: `sh tool/web_datenbank.sh`.

## Ungetestet

Auf echten Geräten wurde noch nichts geprüft, auch nicht in Safari und Firefox.
