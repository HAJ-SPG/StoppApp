# StoppApp mit Abgleich bei Cloudflare einrichten

Teil A führt Claude Code am Laptop aus. Teil B ist für dich, die Eigentümerin, ohne Vorkenntnisse.

Alles läuft im Gratis-Tarif. **Verlangt Cloudflare irgendwo Zahlungsdaten, abbrechen**, das ist nicht nötig.

Platzhalter in dieser Anleitung: `DEIN-NAME` steht für den Namen deiner workers.dev-Adresse. Die echte Adresse, Kennungen und Codes gehören nicht ins Repo, nicht in Commits und nicht in Pull Requests.

---

# Teil A: Veröffentlichen (Claude Code am Laptop)

**Regeln für Claude Code:** Den Zugangscode nie selbst erzeugen, anzeigen oder erfragen. Das macht die Eigentümerin in Teil B in ihrem eigenen Terminal. Keine Zahlungsdaten eingeben. Meldet wrangler, dass die Anmeldung fehlt, `npx wrangler login` wiederholen. Nie ein API-Token, `--temporary` oder das Programm `cf` verwenden, auch wenn wrangler es vorschlägt. Schlägt ein Schritt fehl, nicht weitermachen.

Voraussetzungen: Node.js ab Version 22, Git und die GitHub-CLI (`gh auth status` muss angemeldet sein). Flutter ist nicht nötig. Im Konto gibt es schon den Worker `stoppapp` und die leere Datenbank `stoppapp-db`.

Die Befehle sind in PowerShell, Git Bash, Mac und Linux gleich, jeder steht für sich in einer Zeile.

## 1. Code holen

```sh
git clone https://github.com/HAJ-SPG/StoppApp.git
cd StoppApp
git switch claude/abgleich
cd server
npm ci --ignore-scripts
npm test
```

Ist `claude/abgleich` später nach `main` zusammengeführt, in dieser Anleitung überall `main` statt `claude/abgleich` nehmen. Gibt es den Ordner schon, stattdessen `git switch claude/abgleich` und `git pull`. `npm test` muss ohne Fehler enden. Meldet PowerShell bei `npm` oder `npx`, dass Scripts gesperrt sind, `npm.cmd` und `npx.cmd` schreiben.

**Ab hier alle Befehle im Ordner `server`.**

## 2. Fertige App aus der CI holen und prüfen

```sh
git rev-parse HEAD
gh run list --repo HAJ-SPG/StoppApp --workflow web.yml --branch claude/abgleich --status success --limit 3 --json databaseId,headSha,url
```

Die `databaseId` des Laufs nehmen, dessen `headSha` mit der Ausgabe von `git rev-parse HEAD` übereinstimmt. Fehlt er, läuft die CI noch oder ist rot: warten oder abbrechen.

Den Ordner `build/web` im Hauptordner löschen, falls es ihn gibt, dann:

```sh
gh run download LAUF --repo HAJ-SPG/StoppApp --name stoppapp-cloudflare --dir ../build/web
```

Die Seite des Laufs (`url` von oben) im Browser öffnen. Unten in der Zusammenfassung steht „Prüfsumme von stoppapp-cloudflare“. Kann Claude Code die Seite nicht lesen, nennt die Eigentümerin die Prüfsumme (sie ist nicht geheim).

```sh
node skripte/fingerabdruck.mjs ../build/web PRUEFSUMME
```

Nur weitermachen, wenn „Prüfsumme stimmt“ erscheint. Artefakte gibt es 30 Tage lang. Danach braucht es einen neuen Lauf der CI, also einen neuen Commit auf dem Branch.

## 3. Bei Cloudflare anmelden

```sh
npx wrangler login
npx wrangler d1 list
```

Der erste Befehl öffnet den Browser, dort bestätigt die Eigentümerin. Er wartet so lange, deshalb mit langem Zeitlimit oder im Hintergrund starten. Der zweite zeigt die Datenbanken. Die Kennung (`uuid`) von `stoppapp-db` in eine neue Datei `server/datenbank-id.txt` schreiben, nur die Kennung. Git ignoriert diese Datei. Alternativ geht die Umgebungsvariable `STOPPAPP_DATENBANK_ID`.

## 4. Datenbank vorbereiten

```sh
node skripte/cloudflare.mjs d1 migrations list stoppapp-db --remote
node skripte/cloudflare.mjs d1 migrations apply stoppapp-db --remote
```

Der erste Befehl zeigt, was noch fehlt, der zweite legt die Tabellen an. Bei späteren Aktualisierungen vorher den Stand notieren, um zurück zu können:

```sh
node skripte/cloudflare.mjs d1 time-travel info stoppapp-db
```

## 5. Veröffentlichen

```sh
node skripte/cloudflare.mjs deploy
```

Damit ersetzt die App den Platzhalter. Es gibt noch keinen Zugangscode, deshalb bleibt alles gesperrt. Die Ausgabe nennt die Adresse.

Lehnt Cloudflare `ratelimits` ab: Ob das im Gratis-Tarif erlaubt ist, ließ sich vorab nicht bestätigen. In `server/wrangler.jsonc` den Block `"ratelimits": [ … ],` entfernen und noch einmal veröffentlichen. Die Anmeldung bleibt sicher, weil der Code zu lang zum Erraten ist.

## 6. Von außen prüfen

```sh
node skripte/aussen_pruefen.mjs https://stoppapp.DEIN-NAME.workers.dev
```

Am Ende muss „Alles gesperrt, wie es sein soll.“ stehen. Sonst sofort zurückrollen. Danach der Eigentümerin die Adresse der App nennen und die fertige Zeile `cd "…"` mit dem vollen Pfad zum Ordner `server`, die sie in Teil B braucht.

## Zurückrollen

```sh
node skripte/cloudflare.mjs deployments list
node skripte/cloudflare.mjs rollback
```

`rollback` stellt die vorige Fassung wieder her, beim ersten Mal den gesperrten Platzhalter. Die Datenbank bleibt dabei unverändert. Tabellen nie von Hand löschen.

## Später aktualisieren

Hast du in `wrangler.jsonc` den Block `ratelimits` entfernt, zuerst `git restore wrangler.jsonc` und vor Schritt 5 wieder entfernen. Dann `git pull` und die Schritte 1, 2, 4, 5 und 6. Der Zugangscode und die angemeldeten Geräte bleiben. Offene Apps bieten danach „Neu laden“ an.

---

# Teil B: Für dich

**Bevor du anfängst:** Mit dieser Fassung liegen deine Messungen auch bei Cloudflare. Sie sind dort nicht Ende-zu-Ende-verschlüsselt, Cloudflare könnte sie also lesen. Und wer deinen Zugangscode kennt, sieht alles.

## 1. Zugangscode erzeugen

Der Zugangscode ist der einzige Schlüssel zu deinen Daten. **Erzeuge ihn selbst und kopiere ihn in keinen Chat, auch nicht zu Claude.**

1. Öffne deinen Passwortmanager und lege einen neuen Eintrag „StoppApp“ an, mit der Adresse der App.
2. Öffne ein Terminal. Windows: Startmenü, „PowerShell“ eintippen, Eingabetaste. Mac: Programm „Terminal“.
3. Gehe in den Ordner `server` des Projekts. Claude Code hat dir dafür am Ende von Teil A eine fertige Zeile genannt, die mit `cd` beginnt. Alternativ: Tippe `cd` und ein Leerzeichen, ziehe den Ordner aus dem Explorer oder Finder in das Fenster und drücke die Eingabetaste.
4. Tippe das ein und drücke die Eingabetaste:

   ```sh
   node skripte/zugangscode.mjs neu
   ```

5. Nach einigen Sekunden erscheint der Code: sechs Blöcke mit je fünf Zeichen. Kopiere ihn in den Passwortmanager und **speichere den Eintrag**. Markieren mit der Maus, kopieren in PowerShell mit der rechten Maustaste, am Mac mit ⌘ und C.
6. Drücke im Terminal die Eingabetaste. Der Code verschwindet und lässt sich nie wieder anzeigen.

Ist der Code weg, bevor du ihn gespeichert hast, starte den Befehl einfach noch einmal. Meldet das Terminal einen Fehler bei der Anmeldung (`login`, `CLOUDFLARE_API_TOKEN`), tippe `npx wrangler login`, bestätige im Browser und versuche es erneut.

In der Datenbank steht nur eine Prüfsumme, aus der niemand den Code zurückrechnen kann.

## 2. Geräte anmelden

Öffne auf jedem Gerät die Adresse der App. Es erscheint eine Seite mit dem Feld „Zugangscode“. Lass ihn vom Passwortmanager ausfüllen oder tippe ihn ab. Groß und klein, Leerzeichen und Striche sind egal. Gib dem Gerät einen Namen, etwa „Handy“, dann „Anmelden“.

**iPhone und iPad:** Öffne die Adresse in Safari und melde dich an. Tippe auf „Teilen“ → „Zum Home-Bildschirm“. Öffne die App über das neue Symbol und **melde dich dort noch einmal an**: Die installierte App hat ihren eigenen Speicher. In der Geräteliste steht das iPhone deshalb zweimal.

**Android:** Öffne die Adresse in Chrome und melde dich an. Tippe oben rechts auf das Zahnrad → „App installieren“ → „Installieren“.

**Windows und Mac:** Öffne die Adresse in Edge oder Chrome und melde dich an. Klicke auf das Zahnrad → „App installieren“ → „Installieren“.

Fehlt der Knopf „Installieren“, nimm am Handy das Browser-Menü (drei Punkte) → „App installieren“, am Computer das Installationssymbol rechts in der Adresszeile.

## 3. Abgleich ausprobieren

1. Starte am Handy eine Messung.
2. Öffne die App am Computer. Solange sie zu sehen ist, läuft spätestens nach einer Minute die Messung dort auch.
3. Stoppe sie am Computer. Am Handy ist sie nach spätestens einer Minute gestoppt.
4. Schalte am Handy den Flugmodus ein, miss etwas, schalte ihn wieder aus. Kurz darauf steht die Messung am Computer.

Unter Zahnrad → „Abgleich“ steht, wann zuletzt abgeglichen wurde.

## Was mit den Daten auf der alten Adresse passiert

Messungen unter `haj-spg.github.io` bleiben dort im Browser des jeweiligen Geräts. Sie **wandern nicht mit** auf die neue Adresse, und es gibt keinen Export. Was du behalten willst, trägst du in der neuen App von Hand nach (Kalender → Tag → „Messung nachtragen“). Lösche die alte App erst danach.

## Gerät verloren

Öffne die App auf einem anderen Gerät: Zahnrad → „Angemeldete Geräte“ → beim verlorenen „Abmelden“. Es bekommt dann keine neuen Daten mehr. **Was schon darauf gespeichert ist, bleibt darauf.** Davor schützt die Gerätesperre, am Handy auch Fernlöschen über Apple oder Google.

Hast du kein anderes angemeldetes Gerät, melde vom Terminal aus alle ab:

```sh
node skripte/zugangscode.mjs abmelden
```

War der Code auf dem Gerät gespeichert, etwa im Passwortmanager, nimm **stattdessen** diesen Befehl. Er ersetzt den Code und meldet alle ab:

```sh
node skripte/zugangscode.mjs neu --alle-abmelden
```

## Code verloren oder bekannt geworden

**Verloren:** Angemeldete Geräte laufen weiter. Erzeuge einen neuen Code, der alte gilt dann nicht mehr:

```sh
node skripte/zugangscode.mjs neu
```

**Bekannt geworden:** Ersetze ihn sofort und melde alle Geräte ab:

```sh
node skripte/zugangscode.mjs neu --alle-abmelden
```

Danach meldest du deine Geräte mit dem neuen Code wieder an. Die Messungen bleiben.

## Später: Code für eine andere Person

Jede Person bekommt einen eigenen Code und eigene Daten. Niemand sieht in der App die Daten der anderen. Als Kontoinhaberin könntest du sie bei Cloudflare lesen, sag das der Person.

```sh
node skripte/zugangscode.mjs neu --benutzer anna
```

Erlaubt sind kleine Buchstaben ohne Umlaute, Ziffern und Striche. Übergib den Code persönlich oder über einen Passwortmanager. Zugang wieder nehmen (die Messungen bleiben in der Datenbank):

```sh
node skripte/zugangscode.mjs loeschen --benutzer anna
```

## Repo auf privat stellen

1. Trag zuerst in der neuen App nach, was du von der alten Adresse behalten willst.
2. Öffne auf GitHub das Repo → „Settings“ → ganz unten „Danger Zone“ → „Change visibility“ → privat.
3. Danach **geht GitHub Pages offline** (im Gratis-Tarif gibt es das nur für öffentliche Repos). Die alte App startet auf Geräten, die sie schon geladen haben, meist weiter, bekommt aber keine neuen Versionen.
4. Wer das Repo vorher kopiert hat, behält seine Kopie. Der neuen App schadet das nicht: Im Repo stehen weder Codes noch Kennungen.
5. Private Repos haben begrenzte Gratis-Minuten für die automatischen Prüfungen. Ohne hinterlegte Zahlungsdaten kostet das nichts, die Prüfungen pausieren dann bis zum nächsten Monat.

## Sicherung und Wiederherstellung

Cloudflare hebt im Gratis-Tarif jeden Stand der Datenbank **7 Tage** auf („Time Travel“). Außerdem hat jedes angemeldete Gerät eine vollständige Kopie. Eine Sicherung darüber hinaus gibt es nicht.

**Wichtig zu wissen:** Die Geräte führen ihren Stand nach einer Wiederherstellung wieder mit dem Server zusammen. Versehentlich Gelöschtes kommt so zurück. Etwas Unerwünschtes, das noch auf einem Gerät liegt, kommt aber ebenfalls wieder. Willst du wirklich nur den alten Stand, wähle auf jedem Gerät vor der neuen Anmeldung „Daten hier entfernen“.

**Schließe zuerst die App auf allen Geräten** und öffne sie erst wieder, wenn alle Schritte fertig sind. Sonst überträgt ein offenes Gerät seinen Stand sofort wieder.

Schritt 1, im Ordner `server`, mit deiner Uhrzeit (`+01:00` im Winter, `+02:00` im Sommer):

```sh
node skripte/cloudflare.mjs d1 time-travel restore stoppapp-db --timestamp=2027-01-15T08:00:00+01:00
```

Auf die Frage „OK to proceed“ tippe `y` und die Eingabetaste, sonst passiert nichts. Mach erst weiter, wenn da steht, dass die Datenbank wiederhergestellt ist („restored“). Notiere die Kennung nach „previous bookmark“: Damit lässt sich das Wiederherstellen rückgängig machen.

Schritt 2:

```sh
node skripte/zugangscode.mjs nach-wiederherstellung
node skripte/zugangscode.mjs neu
```

`nach-wiederherstellung` ist nötig, weil sonst auch alte, längst ersetzte Codes wieder gälten. Danach meldest du alle Geräte neu an. Haben andere Personen einen Zugang, brauchen auch sie einen neuen Code (`neu --benutzer NAME`).

## Alles wieder löschen

**Das lässt sich nicht rückgängig machen.** Notiere vorher, was du behalten willst.

```sh
node skripte/cloudflare.mjs delete
node skripte/cloudflare.mjs d1 delete stoppapp-db
```

Lösche danach auf jedem Gerät die App und im Browser die Daten dieser Website. Am Laptop meldet `npx wrangler logout` dich bei Cloudflare ab.

## Was noch nicht geprüft ist

Die Befehle für das echte Cloudflare-Konto sind an der Hilfe von wrangler geprüft und auf einem Rechner ohne Konto getestet, aber noch nie gegen ein echtes Konto gelaufen. Echte iPhones, Android-Handys, Safari und Firefox sind ungetestet.
