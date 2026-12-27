STATUS: IN ARBEIT
LAUF AKTIV SEIT 2026-12-26T23:03Z

## Geänderter Auftrag der Eigentümerin (26.12.2026, 17:40), geht vor

Kein Cloudflare Access und kein Zero Trust: Beides verlangt Zahlungsdaten, die sie nicht hinterlegen will. Alles muss im Gratis-Tarif von Workers und D1 laufen.

- Stattdessen eigene Anmeldung im Worker: langer Zugangscode (mindestens 128 Bit Zufall, nie selbst wählbar), einmal je Gerät eingegeben. In D1 nur Hashes von Code und Sitzung, Sitzung als `__Host-`-Cookie mit `HttpOnly` und `Secure`.
- Ohne gültige Sitzung liefert der Worker nur eine kleine Anmeldeseite, sonst nichts.
- Codes gehören zu einer Benutzerkennung, Geräte lassen sich einzeln abmelden. Den Code erzeugt ein lokales Skript, das ihn einmal anzeigt und nur den Hash speichert.
- Kein Veröffentlichen zu Cloudflare aus GitHub Actions und keine Cloudflare-Schlüssel in GitHub. Veröffentlicht wird vom Laptop der Eigentümerin. Die CI stellt den Web-Build für `/` als Artefakt mit Prüfsumme bereit.
- Lokales Speichern, Abgleich, Datenmodell und Prüfungen bleiben wie beauftragt. Bereits zu Access Geschriebenes umstellen. Einzelheiten stehen im Auftrag der Läufe ab 18:37.

Bestätigt: Der Auftrag des Laufs von 18:09 UTC enthält den Zugangscode selbst. Die frühere Rückfrage ist damit erledigt, Abschnitte zu Access werden umgestellt.

# Fortschritt: Abgleich über Cloudflare

Entwurf: `docs/adr/0004-abgleich-cloudflare.md`

## Nächster Schritt
Runden 1 bis 3 sind fertig, alle hohen und mittleren Befunde behoben. Der Umbau zu a14 bis a18 (Fassung je Datensatz) braucht noch Runde 4 (die letzte): ein frischer Prüfer. Danach CI prüfen, Prüfbericht ergänzen, abschließen.

## Checkliste
### Phase 1: Entwurf
- [x] ADR 0004
### Phase 2: Bauen
- [x] Zusammenführen in reinem Dart (`lib/abgleich/`), Zufallstests
- [x] drift-Schema 2 mit Migration, zufällige IDs, Rückgängig nach Abgleich
- [x] `server/`: Datenschnittstelle mit D1 und Tests (Benutzerkennung kommt von außen)
- [x] `server/`: Anmeldung mit Zugangscode, Sitzungen, Geräten
- [x] Abgleich-Dienst in der App (Netz, Wiederholung, Anmeldung abgelaufen, anderes Konto)
- [x] Oberfläche „Abgleich“, Hinweise
- [x] „Abmelden“ mit Rückfrage, ob die Daten bleiben
- [x] PWA hinter der Anmeldung: Manifest, Service Worker, Build unter `/`
- [x] Anmeldeseite `/anmelden`
- [x] Abnahme im Browser gegen den lokalen Worker, zwei Geräte (`tool/abnahme/abgleich.mjs`)
- [x] Worker-Tests und Abnahme in der CI, CI sparsam
- [x] Weg der Veröffentlichung vom Laptop: Artefakt `stoppapp-cloudflare`, `server/skripte/`
### Phase 3: Anleitung
- [x] `docs/cloudflare-einrichtung.md`
- [x] SPEC, GLOSSARY, `docs/pwa.md` (ohne Anmeldung)
- [x] README, Datenschutz
### Phase 4: Prüfung
- [x] Runde 1 (a, c bis h)
- [x] Runde 2 (b, i, Kontrolle der Fixes)
- [x] Runde 3 (Kontrolle der Fixes aus Runde 2)
- [ ] Runde 4 (Kontrolle des Umbaus zum Zurücksetzen)
- [x] `docs/pruefbericht.md`
- [ ] CI am PR grün

## Annahmen
- Die Konfliktregeln in ADR 0004.
- Benutzerkennung ist ein kurzer Name im Skript, für die Eigentümerin `haupt`. Die App zeigt ihn nicht an.
- Je Benutzer gilt ein Code. Ein neuer ersetzt den alten, angemeldete Geräte bleiben, außer man gibt `--alle-abmelden` an.
- „Zuletzt benutzt“ und die Verlängerung der Sitzung schreibt der Server höchstens stündlich.
- Eine laufende Messung mit späteren fertigen Messungen läuft weiter und endet beim Stoppen am Start der nächsten, wie schon bei zurückgestellter Uhr.
- Ändern zwei Geräte die Schritte derselben Kette, gelten die vom Server.
- Beenden zwei Geräte dieselbe laufende Messung, gilt das frühere Ende.
- Nach einer Wiederherstellung der Datenbank gilt je Datensatz, wer ihn öfter geändert hat, bei Gleichstand der Server.
- Stoppen zwei Geräte dieselbe Messung und geht eine Uhr falsch, kann das falsche Ende das frühere sein. Die App weist auf falsche Uhren hin.
- Eine Zuweisung zu einer inzwischen gelöschten Kette fällt weg.

## Befunde
### Runde 1, Anleitungen (h), Stand c724775
Drei hohe (Tests in Pfad mit Umlaut, Ablauf bei Geräteverlust, Rückfrage beim Wiederherstellen), sieben mittlere und neun niedrige Befunde.
- [x] h1 bis h19 behoben, Kontrolle in Runde 2

### Runde 1, Schnittstelle und Repo (d, g), Stand c724775
Fremde Daten waren auf keinem Weg erreichbar, keine Geheimnisse im Repo.
- [x] d1 mittel: Sendung über 512 KiB blockierte den Abgleich für immer. Sendungen sind jetzt höchstens etwa 128 KiB groß.
- [x] d2 mittel: Messung vor 1970 blockierte Abgleich und Start.
- [x] d3 mittel: `npm test` in Pfaden mit Umlauten (wie h1).
- [x] d4 mittel: Artefakt entstand nach npm-Schritten, jetzt davor.
- [x] d5 bis d9 niedrig: unmögliche Tage und IDs, gleiche Kennung mit anderem Inhalt, iOS-Lauf nicht mehr bei jedem Push, `.gitignore`, Prüfung vor `deploy`. Vom Server abgelehnte Sendungen werden verworfen und neu gebildet.

### Runde 1, Anmeldung (c), Stand c724775
Ohne Sitzung kam keine Datei und kein Datensatz heraus. Kein hoher Befund.
- [x] c1 mittel: Seite aus dem Service Worker ließ sich einbetten.
- [x] c2 mittel: Nach „Daten entfernen“ standen Inhalte noch lesbar in der Datenbankdatei.
- [x] c3 bis c6 niedrig: vertippter Benutzername, Strg+C, Drossel je Anschluss (im ADR), `Cross-Origin-Opener-Policy`.


### Runde 1, PWA und Oberfläche (e, f), Stand c724775
Kein hoher Befund.
- [x] e1 mittel: Fehlte ohne Anmeldung eine Datei der App, gab es keinen Weg zur Anmeldung.
- [x] e2 mittel: Eine einzelne Störung (503, 429) hielt den Abgleich 30 Minuten an.
- [x] e3 mittel: Kein Hinweis, wenn man mit einem anderen Code angemeldet ist.
- [x] e4 mittel: Dialog beim Abmelden bei großer Schrift.
- [x] e5, e6 mittel: Code abtippen (anzeigen, Hinweis aufs Format), Rückweg nach falschem Code.
- [x] e8 bis e12, e14 niedrig: Wartezeit bei hängender Verbindung, Escape, Abstände, Geräteliste, Emojis in Namen, schmale Anmeldeseite.
- [ ] e7 niedrig, bleibt: Nach falschem Code zweimal „Zurück“ zeigt die Seite „Formular erneut senden“.
- [ ] e13 niedrig, bleibt: Hartes Neuladen ohne Anmeldung zeigt die Anmeldeseite. Sie sagt jetzt, dass Messungen erhalten bleiben.

### Runde 1, Abgleich (a), Stand c724775
Rund 15.000 eigene Zufallsläufe, 312 davon gegen den echten Worker: Geräte immer gleich, keine Messung fehlte.
- [x] a1 hoch: Nach dem Zurücksetzen des Servers galten alte Werte (Stopp, Namen, Schritte) statt der neueren vom Gerät.
- [x] a2 hoch: Das Ende durch eine neue Messung auf einem anderen Gerät schlug den echten Stopp.
- [x] a3 mittel: wie d1.
- [x] a4 mittel: „Rückgängig“ nach dem Abgleich kürzte ohne Hinweis.
- [x] a6, a7 und zwei Fälle aus a8 niedrig: Verweis auf ein gelöschtes Ereignis, Archiv in Teilsendungen, Name im Archiv, verschobene laufende Messung ohne Hinweis.
- [ ] a5 niedrig, bleibt: Stoppt ein Gerät offline, während ein anderes „Begonnen vor …“ wählt, läuft die Messung weiter.
- [ ] a8 niedrig, bleibt: Löscht ein Gerät eine Kette, die ein anderes gerade für einzelne Tage gewählt hat, verschwindet diese Wahl.

### Runde 2, Anleitungen (h), Stand f1e3ee7
Kein hoher Befund. Skripte in einem Pfad mit Umlaut und Leerzeichen und gegen eine nachgestellte Cloudflare-Schnittstelle ausgeführt.
- [x] h20 mittel: Laptop verloren (dort ist wrangler angemeldet) fehlte.
- [x] h21 mittel: Branch nach dem Zusammenführen und Commit ohne Lauf der CI.
- [x] h22 mittel: Speicher für Artefakte in privaten Repos. APK jetzt nur einen Tag, Hinweis in der Anleitung.
- [x] h23 mittel: Beim Löschen heißt schon die Eingabetaste Ja, ohne Terminal fragt wrangler gar nicht.
- [x] h24 bis h29 niedrig: `rollback` mit Kennung, Wiederherstellung zurücknehmen, Zwischenablage, CI baut genau den Commit des Branches, SPEC 7, Branch in der README. „Speicherort EU“ stammt aus dem Auftrag der Eigentümerin und bleibt.

### Runde 2, Anmeldung, Schnittstelle, Repo (c, d, g), Stand f1e3ee7
Kein hoher oder mittlerer Befund. 1.936 rohe Anfragen ohne Sitzung: keine Datei, kein Datensatz. Fixes aus Runde 1 halten.
- [x] c7 niedrig: Nach halb gescheitertem `loeschen` verweigerte das Skript die Wiederholung.
- [x] c8 niedrig: Der Hinweis nach gescheitertem `--alle-abmelden` nannte den falschen Benutzer.
- [x] c9 niedrig: Vertippter Name bei `neu --alle-abmelden` sah nach Erfolg aus.
- [x] g1 niedrig: npm-Pakete hätten über den Flutter-Cache spätere Builds verändern können.

### Runde 2, Abgleich (a), Stand f1e3ee7
Rund 10.500 eigene Zufallsläufe. Ohne Zurücksetzen des Servers kein Verlust und kein Regelverstoß.
- [x] a9 hoch, selten: Nach dem Zurücksetzen überschreibt ein veraltetes zweites Gerät Neueres (Lücke in a1). Lösung: Der Server merkt sich, bis zu welcher alten Nummer Geräte vollständig zurück sind; nur ein neueres Gerät hat Vorrang.
- [x] a10 mittel: Kam ein früheres Ende nur von einer inzwischen verworfenen Messung, schlägt es den echten Stopp ohne Hinweis. Lösung: Hinweis auf dem Gerät, dessen Stopp ersetzt wird.
- [x] a11 niedrig: Automatische Kürzung oder neue Zuordnung holt eine gelöschte Messung zurück.
- [x] a12 niedrig: „Rückgängig“ nach dem Vereinen gleicher Namen ergibt „Unbekannt“.
- [x] a13 niedrig: Archivierung geht beim Zurücksetzen verloren.

### Runde 2, Speicherung und Rückschritte (b, i), Stand f1e3ee7
Update von der veröffentlichten Fassung ohne Verlust, auch bei 45 harten Abbrüchen. Auf Pages kein Abgleich.
- [x] b1 mittel: Abbruch beim allerersten Anlegen der Datenbank sperrt die App dauerhaft (`IF NOT EXISTS` fehlt bei den Indizes).
- [x] b2 niedrig: „Daten entfernen“ scheitert ab 32.767 Messungen ohne Meldung.
- [ ] b3 niedrig, bleibt („Daten hier entfernen“ steht danach in den Einstellungen): Tab sofort nach „Daten entfernen“ geschlossen: abgemeldet, Daten noch da.
- [ ] b4 niedrig, bleibt (die Meldung rät künftig zum Neuladen): Alter Tab übernimmt nach dem Update, „Erneut versuchen“ hilft nicht, Neuladen schon.
- [x] i1 niedrig: iOS-Prüfung bei Push auf main reagiert nicht auf `lib/aussen`.
- [ ] i2 niedrig, bleibt: Beim Zusammenführen nach `main` den Branch `claude/pwa` aus `pages.yml` nehmen.

### Runde 2, PWA und Oberfläche (e, f), Stand f1e3ee7
Kein hoher Befund. Störungen, Updates mit und ohne Sitzung, Offline-Start und Cache in Ordnung.
- [x] f1 mittel: Escape schloss Dialoge nur in der Hälfte der Fälle.
- [x] f2 bis f6 niedrig: Geräteliste blieb auf „nicht erreichbar“, Rückweg bei falschem Zugangscode, „Anmelden“ ohne Reaktion bei schlechtem Netz, Abstand bei 320 px, Gerätename nach „Zu viele Versuche“.

### Runde 3, Kontrolle ohne Abgleich, Stand 3486bb6
Fixes c7 bis c9, f1 bis f6, b1, b2, h20 bis h29 wirken.
- [x] c10 mittel: Nach einer Wiederherstellung meldete das Skript „noch ohne Messungen“, obwohl sie da sind.
- [x] h30 niedrig: Wiederherstellung auf einen Stand vor einer Migration.
- [x] h31 niedrig: README bei „Daten nicht erreichbar“.

### Runde 3, letzte Fixes, Anleitung, Anmeldung, Stand d5d47bf
Kein hoher oder mittlerer Befund. c10, h30, h31 wirken. 2.219 rohe Anfragen ohne Sitzung: nur die Anmeldeseite.
- [x] c11 niedrig: `nach-wiederherstellung` zweimal hintereinander hob den Schutz vor veralteten Geräten auf.
- [x] h32, h33 niedrig: `npx.cmd` in Teil B, Frage „continue?“ beim Nachholen einer Migration.

### Runde 3, Abgleich (a), Stand d5d47bf
11.940 allgemeine Zufallsläufe ohne Verlust und ohne Regelverstoß, 19.725 zum Zurücksetzen: nie ein Regelverstoß, nie fehlte eine Messung, aber alte Werte konnten gewinnen. a10 bis a13 wirken.
- [x] a14 hoch, selten: Kehrt das neuere Gerät nach dem Zurücksetzen nicht in einem Zug zurück (Abbruch zwischen Teilsendungen), überschreibt ein veraltetes Gerät Neueres.
- [x] a15 hoch, sehr selten: Ein zweites Zurücksetzen vergisst die Marke des ersten.
- [x] a16 mittel: Arbeit nach dem Zurücksetzen verliert ohne Hinweis gegen ein später kommendes Gerät, auch wo dieses nichts geändert hatte.
- [x] a17 niedrig: Tageswechsel 04:00 geht beim Zurücksetzen verloren.
- [x] a18 niedrig: Ein nicht mehr übersprungener Schritt ist nach dem Zurücksetzen wieder übersprungen.
Alle fünf behoben durch die Fassung je Datensatz (ADR 0004, `test/abgleich/zuruecksetzen_test.dart`). Die Zufallsläufe des Prüfers zum Zurücksetzen, vorher mit Abweichungen, laufen 2.100-mal ohne eine.
- [ ] a19 niedrig, bleibt: Kam ein früheres Ende von einer Messung, die nie übertragen und wieder verworfen wurde, erscheint der Hinweis nur auf dem Gerät, das zusammenführt.

### Runde 4, Umbau zum Zurücksetzen (a), Stand a018e7e
4.700 eigene Zufallsläufe, 176 im Gleichschritt mit dem echten Worker: Geräte immer gleich, keine Messung fehlte. 30.000 Messungen gehen ohne Probleme. Kein hoher Befund.
- [x] a20 mittel, selten: Gelöscht und wieder angelegt, nach dem Zurücksetzen gewann der alte Wert. Das Gerät merkt sich die Fassung einer Löschung.
- [x] a21 mittel: Der erste Fix zu a20 ließ Gelöschtes wieder auftauchen, wenn man eine Wiederherstellung zurücknimmt, und konnte bei zwei Zurücksetzungen neuere Arbeit überschreiben. Der zurückgekehrte Datensatz behält jetzt seine echte Fassung, die der Löschung steht getrennt daneben.
- [ ] Kontrolle von a21

## Umgebungs-Tipps
- Die CI war bei 40012ef rot, weil elf Anmeldungen der Abnahme in dieselbe Uhrminute fielen und die Drossel griff. `abgleich.mjs` wartet das jetzt ab.
- `developers.cloudflare.com` ist aus der Sandbox gesperrt (auch WebFetch). Die Websuche mit `allowed_domains` liefert Auszüge daraus. Beschriftungen im Dashboard sind deshalb nur so weit geprüft, wie dort angegeben.
- Zufallsläufe: `flutter test --dart-define=LAEUFE=6000 --dart-define=AB=0 test/abgleich/zufall_test.dart`, etwa 30 s.
- `flutter` muss für `tool/pwa_bauen.dart` im PATH liegen. `server/`: `npm ci --ignore-scripts` genügt.
- Flutter klonen dauert etwa 1 Minute, `flutter analyze` 17 s, `flutter test` 35 s. npm ist erreichbar.
