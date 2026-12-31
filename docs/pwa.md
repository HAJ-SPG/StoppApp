# StoppApp als PWA bauen und ausliefern

Im Einsatz ist die Fassung mit Abgleich bei Cloudflare. GitHub Pages (`.github/workflows/pages.yml`) wird nur noch von Hand gestartet, siehe [ADR 0005](adr/0005-reine-pwa.md).

**Nicht mehr ändern**, weil sonst vorhandene Daten verloren gehen oder die App doppelt installiert wird: die Adresse, der Datenbankname `stoppapp-pwa` (`pwa/web/js/speicher.js`) und die `id` im Manifest.

## Bauen

```sh
node tool/pwa_bauen.mjs
```

Das Ergebnis liegt in `build/web` und läuft in jedem Verzeichnis.

**Fassung mit Abgleich** (für Cloudflare):

```sh
node tool/pwa_bauen.mjs --abgleich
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

**Zurück auf eine ältere Fassung:** den Commit mit `git revert` zurücknehmen und pushen. Einen alten Lauf erneut zu starten genügt nicht, er überschreibt keinen neueren.

## Ausprobieren

```sh
node tool/abnahme/server.mjs build/web /StoppApp/ 8080
```

Danach `http://127.0.0.1:8080/StoppApp/` öffnen.

## Sicherheit

- Beim Bauen setzt `tool/pwa_bauen.mjs` eine Content-Security-Policy ein: nur eigene Dateien, keine fremden Server.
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
(cd pwa && npm test)
export NODE_PATH="$(npm root -g)"   # Playwright global installiert
node tool/abnahme/pwa.mjs           # alle Bereiche, zwei Tabs, Neustart, offline; auch mit „webkit“
node tool/abnahme/update.mjs        # neue und unvollständige Versionen
node tool/abnahme/tempo.mjs         # Klickzeiten mit zwei Jahren Daten und gebremstem Prozessor
node tool/abnahme/live.mjs https://haj-spg.github.io/StoppApp/   # veröffentlichte App
```

## Herkunft der mitgelieferten Dateien

| Datei | Herkunft |
|---|---|
| `pwa/web/schriften/` | Bricolage Grotesque, Atkinson Hyperlegible und IBM Plex Mono (OFL, Lizenzen daneben), auf lateinische Zeichen verkleinert |
| `pwa/web/icons/`, `pwa/web/favicon.png` | gezeichnet von `tool/icons/icons.mjs` |

## Ungetestet

Auf echten Handys wurde noch nichts geprüft.
