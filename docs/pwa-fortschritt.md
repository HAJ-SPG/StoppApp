STATUS: IN ARBEIT

LAUF AKTIV SEIT 2026-12-26T03:38Z

# Fortschritt PWA, Redesign, Prüfung

Draft-PR: #13

## Woran gerade gearbeitet wird
Zweite Nachprüfung abgeschlossen, Fixes von einem frischen Prüfer kontrolliert. Nächste Schritte: CI und Pages-Lauf mit Job „live“ grün, README und Screenshots auf `main` angleichen, PR-Beschreibung, dann `STATUS: FERTIG`.

## Phase 1: PWA
- [x] Web-Projekt, native Teile getrennt (`lib/aussen/`, `lib/plattform/`)
- [x] Datenbank im Browser, dauerhafter Speicher, Tab-Sperre (`lib/ui/web_start.dart`)
- [x] Manifest, Icons, iOS-Meta-Tags, Safe-Areas
- [x] Eigener Service Worker, Updates, offline, Unterverzeichnis
- [x] „App installieren“ in den Einstellungen
- [x] Schreibfehler gehen nicht mehr verloren (`StoppDienst.speicherFehler`)
- [x] ADR 0003, SPEC, `docs/pwa.md`, Tests, Abnahme (`tool/abnahme/`) lokal grün
- [x] CI (`web.yml`, `android.yml`, `ios.yml`) am PR grün (`14e0d3c`)
- [x] Tablet und Desktop: Breite, Maus, Tastatur, Fokus (mit dem Redesign zusammen)

## Phase 1b: Veröffentlichen und README
- [x] `.github/workflows/pages.yml`, erste Veröffentlichung (25.12.2026, `d133977`)
- [x] Veröffentlichte Adresse geprüft (Job „live“: lädt, installierbar, Neuladen, offline)
- [x] README.md auf `claude/pwa` 
- [x] README.md und `docs/screenshots/` auf `main`
- [x] README und Screenshots nach dem Redesign auf beiden Branches aktualisiert

## Phase 2: Redesign
- [x] `docs/design.md`
- [x] Umsetzung aller Screens, Icon (`tool/icons/icons.mjs`), Manifest-Farben, Widget-Farben
- [x] Screenshots geprüft und ersetzt

## Phase 3: Prüfung
- [x] Runde 1 (Befunde unten, behoben bis auf d7, i2, i4, i7, i8)
- [x] Runde 2 (Befunde unten)
- [x] Runde 3
- [x] Runde 4
- [x] Schlussprüfung ganz am Ende gegen Endstand und veröffentlichte App (Kommentar der Eigentümerin am PR, 25.12.2026)
- [x] Sicherheit App und Web: Einschleusen über Eingaben, CSP per Meta-Tag, keine fremden Server, Service Worker, gemeinsamer Speicher unter `haj-spg.github.io`, beschädigte Daten
- [x] Sicherheit Repo und Lieferkette: Geheimnisse und persönliche Daten (auch Historie), Abhängigkeiten, Prüfsummen von `sqlite3.wasm` und `drift_worker.js`, Actions (Rechte, feste Commit-SHA), Android- und iOS-Einstellungen
- [x] Fixes der Schlussprüfung von frischem Subagent geprüft
- [x] `docs/pruefbericht.md`, keine offenen Fehler mit hohem oder mittlerem Schweregrad

## Befunde zweite Nachprüfung (Stand `f8986bc`)

### Sicherheit, Repo, README (O-c)
Kein hoher oder mittlerer Befund. Prüfsummen, Nachbau von `drift_worker.js`, Actions, CSP und README in Ordnung. Schwachstellen über pub.dev geprüft: keine betroffen.
- [x] Oc1 niedrig: Beschädigte `index.html` im Cache: keine Meldung, heilt nicht (`web/sw.js`, `antworten`).
- [ ] Oc2 niedrig: PR-Beschreibung überholt.
- [x] Oc3 niedrig: `docs/screenshots/kalender.png` minimal älter als die App.

### Bedienung und Barrierefreiheit (O-b)
- [x] Ob1 mittel: Nach „Speichern“ mit ungültigem Namen ist das Feld nur scheinbar im Fokus, Getipptes geht verloren, vor allem am Handy (`ketten_screen.dart`, `textEingeben`; Folge von Nc1).
- [x] Ob2 niedrig: Gehaltene Eingabetaste auf „Neue Kette“ schickt das leere Formular immer wieder ab.
- [x] Ob3 niedrig: Doppelklick auf „Überspringen“ mit mehr als 300 ms Abstand überspringt zwei Schritte.

### Datenspeicherung und PWA (O-a)
- [x] Oa1 mittel: Browser ohne SharedWorker, allererster Start: Hängt der Worker beim Anlegen der Tabellen und übernimmt ein zweiter Tab, überschreibt der alte Worker später alles ohne Hinweis. Wache schon ab dem Öffnen bis nach `laden()` halten, ladende Verbindung bei Übergabe schließen (`web_start.dart`, `umgebung_web.dart`).
- [x] Oa2 niedrig: Ein verspätetes Öffnen beendet den Worker des nächsten Versuchs (`workerNehmen`).
- [x] Oa3 niedrig: Auch eine beschädigte `pwa.js` im Cache heilt nicht (`index.html` siehe Oc1).

### Kontrolle der Fixes (O-d)
Kein hoher oder mittlerer Befund, kein Datenverlust, keine hängende Sperre.
- [x] Od1 niedrig: Ohne SharedWorker und mit drei Tabs dauert die Übernahme manchmal 3 s statt 1 s. Bleibt so, nur Wartezeit.

## Befunde Nachprüfung (Stand `ad45f8b`)

### Bedienung und Fachlogik (N-a)
- [x] Na1 mittel: Gehaltene Eingabetaste schaltet den großen Knopf immer weiter (`heute_aktionen.dart`), übergeht auch die Rückfrage beim Löschen (`messung_sheet.dart`).
- [x] Na2 niedrig: Doppelklick auf „Stopp“ nach dem Tageswechsel oder nach zurückgestellter Uhr schaltet doch zweimal (Rest von 4d1).
- [x] Na3 niedrig: Doppelklick auf „Überspringen“ überspringt zwei Schritte.
- [x] Na4 niedrig: Klicks innerhalb von 300 ms nach einem Seitenwechsel gehen verloren (`KlickPause`). Bleibt so, Preis für 4d6.
- [x] Na5 niedrig: Anfangs leere Kette wächst nach einer Nachtragung weiter (Rest von 4a2, `messungNachtragen`).

### Datenspeicherung und PWA (N-b)
Mit gemeinsamem Worker in Ordnung.
- [x] Nb1 hoch: Browser ohne SharedWorker (Chrome auf Android): Hängt der Worker genau beim Schreiben und wird danach neu geöffnet („Erneut speichern“ oder anderer Tab), schreiben zwei Worker auf dieselbe Datei, Gespeichertes fehlt ohne Hinweis (`umgebung_web.dart`, `drift_speicher.dart`).
- [x] Nb2 mittel: Einmal in der CI blieb die App nach der stillen Übernahme einer Fassung beim Symbol stehen (Lauf 51859671508). Ursache unbekannt. Zeitwächter mit Meldung.
- [x] Nb3 niedrig: Fehlt `flutter_bootstrap.js` oder ist `main.dart.js` im Cache beschädigt, keine Meldung, und „Neu laden“ heilt beschädigte Dateien nicht.
- [x] Nb4 niedrig: „Daten nicht erreichbar“ nennt nur vollen Speicher als Ursache.

### Design und Barrierefreiheit (N-c)
- [x] Nc1 mittel: Fehler in den Namensformularen werden nicht angesagt, der Fokus bleibt auf „Speichern“.
- [x] Nc2 mittel: Hinweise mit „Rückgängig“ werden im Browser nicht vorgelesen (`hinweisZeigen`).
- [x] Nc3 mittel: Kettentitel für Screenreader nur Überschrift, kein Knopf (`kette_detail_screen.dart`).
- [x] Nc4 niedrig: 200 %: „Speichern“ im Zeitraum „Frei“ weiter angeschnitten (4e6 wirkte nicht).
- [x] Nc5 niedrig: Kalender: Fokusring läuft durch die Zahl (Folge von 4e2).
- [x] Nc6 niedrig: Textfeld verliert im Fehlerzustand seine Form.
- [x] Nc7 niedrig: Einschieben: Tab-Reihenfolge springt über das Suchfeld.
- [x] Nc8 niedrig: „Mein Tag“ liest jede Zeile doppelt.
- [x] Nc9 niedrig: Kettenliste bei 200 %: Vorschau der Schritte mitten im Wort gekappt.

### README, Repo, native Teile (N-d)
- [x] Nd1 mittel: CI rot. Ursache: Meldet der Browser eine ungültige Sprache (`en-US@posix`, Linux ohne Spracheinstellung), startete die App nie (`web/flutter_bootstrap.js`).
- [x] Nd2 niedrig: Zwischen 840 und 900 px Fensterbreite wieder einspaltig (`heute_screen.dart`, `kalender_screen.dart`: Grenze 760 ohne die seitliche Navigation gerechnet).
- [x] Nd3 niedrig: Zwei Widget-Tipps stapeln zwei Sheets (`app.dart`, `_zielOeffnen`; schon in `build/v1`).
- [x] Nd4 niedrig: `docs/pruefbericht.md` überholt.
- [x] Nd5 niedrig: ADR 0001 (`table_calendar`, Glance) und SPEC Abschnitt 2/3 (Fortschritt unter dem Button, breite Ansicht) stimmen nicht mit dem Code überein.
- [ ] Nd6 niedrig: README auf `main` veraltet (wird am Ende angeglichen).

## Befunde Runde 4 (Schlussprüfung, Stand `2ae4a0c`)

### Runde 4, Sicherheit Repo und Lieferkette (4g)
Kein Befund. Prüfsummen, Nachbau von `drift_worker.js`, Actions, Historie, Screenshots, Android und iOS in Ordnung. Nicht prüfbar aus der Sandbox: Schwachstellen-Datenbanken (OSV, GitHub Advisories), GitHub-Einstellungen.

### Runde 4, Fachlogik, Android und iOS (4a)
Kein hoher oder mittlerer Befund, 800 Zufallsläufe ohne Fehler.
- [x] 4a1 niedrig: „Begonnen vor“ über den Tageswechsel hinweg lässt die Messung am falschen Tag (`stopp_dienst.dart`, `begonnenVor`).
- [x] 4a2 niedrig: Anfangs leere Kette wächst auch nach einer eingeschobenen Messung weiter, der Einschub erledigt dann einen Schritt (`_mitSchritten`).

### Runde 4, Sicherheit App und Web (4f)
Einschleusen nicht möglich, keine fremden Server, CSP greift (nicht für Worker, das ginge nur mit HTTP-Headern).
- [x] 4f1 mittel: Beschädigte oder ausgetauschte Datei im Cache wird in jede neue Fassung übernommen, die App startet dann nie wieder (`web/sw.js`, `uebernehmen`).
- [x] 4f2 niedrig: Unlesbare Prüfsummenliste im Cache verhindert Updates (`web/sw.js`, `einrichten`).
- [x] 4f3 niedrig: Hat etwas anderes die Datenbank gelöscht, startet die App leer ohne Hinweis. Bleibt so: Die App kann das nicht sicher vom ersten Start unterscheiden und löscht selbst nichts.
- [x] 4f4 niedrig: `docs/pwa.md`, Abschnitt „Sicherheit“ ungenau.

### Runde 4, PWA (4c)
Kein hoher oder mittlerer Befund. Pages-Lauf und Job „live“ für `2ae4a0c` grün.
- [x] 4c1 niedrig: Bricht das allererste Laden ab, bleibt nur das App-Symbol stehen, ohne Meldung (`web/flutter_bootstrap.js`).

### Runde 4, Design und Barrierefreiheit (4e)
- [x] 4e1 mittel: Fokusring in der rollenden Zeitleiste abgeschnitten, teils unsichtbar (Folge von 3e1; `band.dart`, `heute_screen.dart`).
- [x] 4e2 mittel: Kalender „Auswählen“: Fokus sieht aus wie gewählt (`kalender_screen.dart`).
- [x] 4e3 niedrig: Fokusrahmen schneidet „Ü“ in der unteren Leiste und das Plus an (`heute_screen.dart`, `PlusKnopf`).
- [x] 4e4 niedrig: 200 %: Umbruch mitten im Wort in der Leiste der Zeitleiste, im Titel von `textEingeben` und an der Achse „Uhrzeit“.
- [x] 4e5 niedrig: 200 %: Zahlen in der Uhrzeit-Auswahl überlagern sich.
- [x] 4e6 niedrig: 200 %: „Speichern“ im Zeitraum „Frei“ abgeschnitten.
- [x] 4e7 niedrig: Aufklappmenüs reagieren nicht auf Pfeiltasten (Tab und Eingabe gehen). Standardverhalten von Flutter, bleibt so.

### Runde 4, Datenspeicherung (4b)
- [x] 4b1 hoch: Übernahme von einem hängenden Tab, der gerade schreibt: Durch die Ausweichadresse (Fix 3f1) arbeiten zwei Worker auf derselben Datei, Gespeichertes geht verloren. Lösung: Worker hält eine Web-Sperre mit seiner Adresse, ausgewichen wird nur ohne solche Sperre.
- [x] 4b2 hoch: dasselbe beim Wiederöffnen, während der alte Worker nur hängt.
- [x] 4b3 niedrig: Ist der ganze Prozess des alten Tabs angehalten, scheitert die Übernahme nach 60 s mit Meldung. Bleibt so, kein Datenverlust.

- [x] 4b4 mittel (dieser Lauf): Fehlte beim ersten Laden `canvaskit.wasm`, erschien doch keine Meldung (`web/flutter_bootstrap.js`; Schritt in `pwa.mjs` war in der CI rot).

### Runde 4, Oberfläche und README (4d)
README auf `claude/pwa` stimmt vollständig, auf `main` veraltet (wird am Ende angeglichen).
- [x] 4d1 mittel: Doppelklick auf „Stopp“ startet den nächsten Schritt (`heute_aktionen.dart`).
- [x] 4d2 mittel: Fenster bei offenem Sheet über 760 px vergrößern: Fokus springt auf den großen Knopf dahinter, Eingabetaste startet eine Messung (`heute_screen.dart`, `band.dart`, autofocus).
- [x] 4d3 niedrig: Doppelklick auf × entfernt zwei Schritte.
- [x] 4d4 niedrig: Abgelehnter Ketten- oder Ereignisname schließt das Formular.
- [x] 4d5 niedrig: Tooltip bleibt nach dem Tabwechsel stehen (Folge von 2e7).
- [x] 4d6 niedrig: Doppelklick geht durch Sheets hindurch.

## Befunde Runde 3

### Runde 3, PWA und Lieferkette (3c)
Kein hoher oder mittlerer Befund.
- [x] 3c1 niedrig: Nach einer gescheiterten Installation bleiben alte Caches bis zur nächsten Fassung liegen.
- [x] 3c2 niedrig: Job „live“ wird rot, wenn kurz danach ein neuerer Lauf veröffentlicht.
- [x] 3c3 niedrig: Bei drei fast gleichzeitigen Läufen kann der neueste verdrängt werden. Bleibt so, der abgebrochene Lauf ist sichtbar.

### Runde 3, Fachlogik, Android und iOS (3a)
- [x] 3a1 mittel: Schon Gemessenes zählt nicht, wenn heute über Wochenregel oder leere Kette Schritte bekommt (Rest von 2d1).
- [x] 3a2 niedrig: „Erneut versuchen“ zweimal angetippt: zwei Dienste (`main.dart`).
- [x] 3a3 niedrig: „Begonnen vor“ nach zurückgestellter Uhr erzeugt eine Überschneidung.
- [x] 3a4 niedrig: Ausnahme für morgen wirkt nicht, wenn morgen schon eine Messung hat.

### Runde 3, Oberfläche und README (3d)
README vollständig nachvollzogen, stimmt.
- [x] 3d1 mittel: Hinweis verdeckt Leisten, die erst nach ihm erscheinen (Tab- oder Ansichtswechsel).
- [x] 3d2 niedrig: Nach der Rückkehr auf „Heute“ steht bis zu 1 s die alte Zeit.
- [x] 3d3 niedrig: Datumsachse „Jahr“: letzte zwei Angaben ohne Abstand.
- [x] 3d4 niedrig: Minutenachse ohne Maßstab, wenn alle Messungen unter 5 s liegen.

### Runde 3, Datenspeicherung (3b)
- [x] 3b1 mittel: Übernahme, während ein Tab noch schreibt: Änderung fehlt ohne Meldung (Rest von 2b5).
- [x] 3b2 niedrig: „Neu laden“ lädt auch bei gescheitertem Speichern neu.
- [x] 3b3 niedrig: Startet der Datenbank-Worker nicht, lädt die App ewig.
- [x] 3b4 niedrig: Tab holt sich die Daten zurück, während er noch abgibt, und wartet auf sich selbst.

### Runde 3, Design und Barrierefreiheit (3e)
- [x] 3f1 hoch: Nach etwa 8 % der Fassungswechsel bleibt der gemeinsame Datenbank-Worker in Chromium stumm, die App zeigte 60 s nur den Ladekreis. Jetzt klopft `umgebung_web.dart` an und nimmt nach 3 s einen frischen Worker (Test in `pwa.mjs`, 48 Wechsel unter Last ohne Hänger).
- [x] 3e1 mittel: Fokusring verdeckt Zahlen und Anfangsbuchstaben (Folge von 2e3).
- [x] 3e2 mittel: Tab-Taste springt zwischen Listenzeilen in die Navigation.
- [x] 3e3 mittel: Hinweisstreifen bei 200 % Schrift: Text zerfällt, Startknopf verschwindet.
- [x] 3e4 niedrig: Tastaturfokus außerhalb des Bildes, wenn man von oben neu durchgeht.
- [x] 3e5 niedrig: Überschriften in Kalender und Sheets für Screenreader nicht als solche erkennbar.
- [x] 3e6 niedrig: Umbruch mitten im Wort in Statistik-Detail, Ereignisliste und Rückfrage.
- [x] 3e7 niedrig: Querformat mit großer Schrift: Name des nächsten Ereignisses unter dem Rand.
- [x] 3e8 niedrig: „Nächstes wählen“: übersprungener Schritt mit Tastaturfokus nur 2,15:1.

## Befunde Runde 2

### Runde 2, Fachlogik (2a)
- [x] 2a1 mittel: „Danach: …“ nennt nach „Nächstes wählen“ den falschen Schritt (`tageslauf_logik.dart`).
- [x] 2a2 mittel: Tageswechsel verstellen und zurückstellen hinterlässt einen Tageslauf für morgen, Änderungen für morgen wirken dann nicht (`stopp_dienst.dart`).
- [x] 2a3 mittel: Ø-Start springt nach geändertem Tageswechsel über Mitternacht (`statistik.dart`, `uhrzeiten`).
- [x] 2a4 niedrig: Uhr zurückgestellt: Stopp läuft in eine spätere Messung hinein.
- [x] 2a5 niedrig: anfangs leere Kette wächst nach „Nächstes wählen“ nicht mehr mit.
- [x] 2a6 niedrig: „Wochenregel verwenden“ setzt heute zurück, obwohl heute keine Ausnahme hat.
- [x] 2a7 niedrig: Duplizieren überschreitet 100 Zeichen.
- [x] 2a8 niedrig: Widget-Start kann vor einer fertigen Messung beginnen (`domain/aussen.dart`).
- [x] 2a9 niedrig: Zeitumstellung mit Tageswechsel 02:15 bis 02:45: Uhrzeiten zwischen 03:00 und 03:45 gibt es dann an zwei Kalendertagen, bleibt so (ein Tag im Jahr, nicht Standard); `messungBearbeiten` prüft jetzt das Ereignis.

### Runde 2, Android und iOS (2f)
Kein Rückschritt durch den Web-Umbau, alle Befunde gab es schon in `build/v1`.
- [x] 2f1 mittel: App kurz nach einem Widget-Tipp öffnen: „database is locked“ oder veralteter Stand überschreibt die getippte Messung (`main.dart`, `aussen_nativ.dart`: erst Port anmelden, dann laden; `busy_timeout`).
- [x] 2f2 mittel: Oberfläche beendet, Prozess lebt: Widget-Tipp dauert 10 s (toter Port).
- [x] 2f3 mittel: Widget bleibt nach dem Tageswechsel auf „Start“ stehen, Tipps ohne Wirkung.
- [x] 2f4 mittel: Widget von gestern startet ein anderes Ereignis als angezeigt (`tag` fehlt im Eintrag).
- [x] 2f5 niedrig: Tipp kann beim Leeren der Warteschlange verloren gehen (Fenster von wenigen ms).
- [x] 2f6 niedrig: iOS-Backup-Ausschluss greift erst ab dem zweiten Start; App-Group-Daten nicht ausgenommen. Datei jetzt ab dem ersten Wechsel in den Hintergrund ausgenommen; die App-Group-Daten (nur der aktuelle Schritt) lassen sich nicht ausnehmen, bleibt so.

### Runde 2, PWA und Lieferkette (2c)
Prüfsummen, `drift_worker.js` (bytegleich nachgebaut), Actions, Pakete und Geheimnisse in Ordnung.
- [x] 2c1 mittel: „Neu laden“, während schon die übernächste Fassung lädt, löscht deren Cache: danach startet die App ohne Netz nicht (`web/sw.js`).
- [x] 2c2 niedrig: Nach hartem Neuladen (Strg+Umschalt+R) tut „Neu laden“ nichts (`web/pwa.js`).
- [x] 2c3 niedrig: Ein älterer Pages-Lauf kann nach einem neueren veröffentlichen (`pages.yml`).

### Runde 2, Design und Barrierefreiheit (2e)
- [x] 2e1 mittel: Seitliche Navigation läuft unter 384 px Höhe über, „Ketten“ nicht erreichbar (`band.dart`).
- [x] 2e2 mittel: Sehr hohe Sheets liegen unter der Statusleiste und lassen sich auf dem iPhone nicht abbrechen (`useSafeArea`, Schließen-Knopf).
- [x] 2e3 mittel: Tastaturfokus auf umrandeten Flächen nicht zu sehen (Zeitleisten-Knopf, gewählter Kalendertag, Kettenfarbe).
- [x] 2e4 mittel: Große Schrift: Namen brechen in Zeitleiste, Protokoll und Kettenseite mitten im Wort um, Ketten-Chip unlesbar.
- [x] 2e5 niedrig: Roter Text auf fokussierten Listenzeilen nur 1,9:1 (`theme.dart`).
- [x] 2e6 niedrig: Querformat: Start/Stopp-Knopf fast ganz unter dem Rand (`heute_screen.dart`).
- [x] 2e7 niedrig: Verdeckter Tab „Heute“ zeichnet weiter (`TickerMode`).
- [x] 2e8 niedrig: Doppelter oberer Rand unter dem Hinweisstreifen.
- [x] 2e9 niedrig: Start und Stopp werden Screenreadern nicht angesagt.
- [x] 2e10 niedrig: Ungenaue Namen für Screenreader (zweimal „Zurück“, „Schritt entfernen“, Kettenfilter, Ketten-Chip, Überschrift der Kette).

### Runde 2, Oberfläche und README (2d)
- [x] 2d1 hoch: Kettenwechsel am selben Tag: nie gemessene Schritte gelten als erledigt (`tageslauf_logik.dart`, `_tageslaufErneuern`).
- [x] 2d2 mittel: Hinweis mit „Rückgängig“ steht im Browser 20 s statt 5 s.
- [x] 2d3 mittel: Hinweis verdeckt Aktionsleiste (Kalender) und Startknopf (Zeitleiste); Tipps auf den Hinweistext lösen den verdeckten Knopf aus.
- [x] 2d4 mittel: Datumsachse im Statistik-Detail bei „Woche“ unlesbar.
- [x] 2d5 niedrig: Minutenachsen mit doppelten Zahlen bei kurzen Ereignissen, Klassen der Verteilung anders gerundet als der Tooltip.
- [x] 2d6 niedrig: README nennt „Einschieben“, bevor es das gibt.
- [x] 2d7 niedrig: Doppelklick auf „Löschen“ überspringt am Rechner die Rückfrage (`messung_sheet.dart`).

### Runde 2, Datenspeicherung und Sicherheit der App (2b)
Einschleusen nicht möglich, CSP greift, keine fremden Server.
- [x] 2b1 hoch: Ist der Speicher des Geräts voll, startet die App im Browser leer, obwohl Daten da sind (`web_start.dart`, `_oeffnen`).
- [x] 2b2 mittel: Alter Tab mit hängendem Schreibversuch überschreibt nach der Übergabe die Daten des neuen Tabs (`web_start.dart`, `drift_speicher.dart`).
- [x] 2b3 mittel: Übernahme von einem eingefrorenen Tab mit Schreibfehler: neuer Tab arbeitet auf der unvollständigen Kopie des Workers.
- [x] 2b4 mittel: Stirbt der Datenbank-Worker, gehen Änderungen ohne Hinweis verloren (Zeitgrenze fehlt).
- [x] 2b5 niedrig: Übergabe bei bleibendem Schreibfehler verwirft die Änderung stumm.
- [ ] 2b6 niedrig: Neuladen bis etwa 0,1 s nach dem Tippen kann die Änderung weiterhin verlieren (Runde 1, b3, nur gemildert). Bleibt so, steht im Prüfbericht.
- [x] 2b7 niedrig: Kyrillisch, Griechisch, Arabisch, Chinesisch usw. erscheinen als Kästchen. Kyrillisch und Griechisch sind jetzt dabei, der Rest steht als Grenze im README.
- [x] 2b8 niedrig: Namen nur aus unsichtbaren Zeichen (U+200E, U+00AD, U+200D) möglich.
- [ ] 2b9 niedrig: Überlauf bei extrem langer laufender Messung (nur mit beschädigten Daten). Bleibt so.

## Befunde (noch zu beheben, erst Test, dann Fix)
- [x] Messung bearbeiten rundet Start und Stopp auf Minuten, auch wenn man nur das Ereignis ändert; Messungen unter 1 Min lassen sich dann gar nicht speichern (`messung_sheet.dart`).
- [x] Lücke nachtragen: vorbelegte Zeiten verlieren die Sekunden und überschneiden sich mit der vorigen Messung.
- [x] Messung über den Tageswechsel hinaus (03:50–04:10): Der Stopp wird beim Bearbeiten auf den falschen Kalendertag gelegt.
- [x] Statistik „Uhrzeit“: Am Tag der Zeitumstellung um 1 h verschoben, wenn der Tageswechsel vor der Umstellung liegt (`uhrzeiten`).

- [x] Erster Start ohne Ketten: „Kette wählen“ öffnet ein Sheet, das nur „Keine Kette“ bietet (Sackgasse). Dort „Neue Kette“ anbieten.

### Runde 1, Sicherheit Repo und Lieferkette (i)
Keine Geheimnisse, Prüfsummen und Actions-SHAs stimmen, keine bekannten Schwachstellen in den Paketen.
- [x] i1 mittel: Android sichert Daten über das System-Backup, SPEC sagt „keine Sicherung“ (`AndroidManifest.xml`: `allowBackup`, `dataExtractionRules`). iOS: Dokumentenordner landet im iCloud-Backup.
- [ ] i2 mittel (Datenschutz): persönliche Angabe in den Autor-Feldern älterer Commits. Historie bleibt; Einstellung kann nur die Eigentümerin ändern.
- [x] i3 niedrig: Android-Release mit Debug-Schlüssel signiert, APKs aus der CI evtl. nicht übereinander installierbar. Hinweis in `docs/build-notes.md`.
- [ ] i4 niedrig: keine Branch-Regeln, Dependabot aus (nur Eigentümerin).
- [x] i5 niedrig: `pages.yml` führt npm-Pakete vor dem Hochladen des Artefakts aus. Zuerst hochladen, dann testen.
- [x] i6 niedrig: `persist-credentials: false` fehlt in `android.yml`, `ios.yml`, `web.yml`.
- [ ] i7 niedrig: `build/v1` hat alte Workflows (dort wird nicht gepusht, erledigt sich mit dem Merge).
- [ ] i8 niedrig: Gradle-Wrapper ohne `distributionSha256Sum`. Prüfsumme aus der Sandbox nicht abrufbar (gradle.org gesperrt), bleibt offen.
- [x] i9 niedrig: Copyright-Zeilen in `web/schriften/OFL.txt` ungenau.

### Runde 1, Android und iOS (f)
- [x] f1 hoch (nur bei Schreibfehler): `Aussen.abarbeiten` leert die Warteschlange vor dem Speichern, ein Tipp im Widget geht verloren.
- [x] f2 mittel: Android, „+“ und „Wählen“ im Widget bei laufender App: Flutter-Deep-Link legt eine zweite Hauptnavigation über das Sheet. `flutter_deeplinking_enabled=false`.
- [x] f3 niedrig: Wechsel über 840 px Breite verwirft den Zustand aller Tabs (`app.dart`, `GlobalKey`).
- [x] f4 niedrig: Android-Widget, Knopfschrift nach Hell/Dunkel-Wechsel unlesbar (`Aussen.kt`).
- [x] f5 niedrig: iOS, weiße Schrift auf hellem Rot im Dunkelmodus.
- [x] f6 niedrig: `ios-einrichtung.md` nennt `build/v1`; ADR 0001 und SPEC 11 nennen andere Bausteine als der Code.

### Runde 1, Fachlogik (a)
- [x] a1 hoch: Ereignis löschen, das im heutigen Tageslauf steht: Schritt „?“, Messung ohne Ereignis, ID wird neu vergeben. Archivieren, wenn es in einem Tageslauf vorkommt.
- [x] a2 mittel: Ketten-ID wird nach dem Löschen neu vergeben, Tagesläufe der alten Kette gelten als die neue.
- [x] a3 mittel: Statistik „Frei“ beginnt nicht mit dem laufenden Jahr.
- [x] a4 mittel: Nach Wochenregel oder Tageswechsel fehlt der Tageslauf bis zu 60 s (`tagesSicherstellen` auch nach der Änderung).
- [x] a5 mittel: Leere Kette wird Tageslauf mit 0 Schritten, „Fertig für heute“, nachträglich hinzugefügte Schritte kommen nicht an.
- [x] a6 niedrig: Uhr springt zurück: Start überschneidet sich mit früherer Messung.
- [x] a7 niedrig: Doppelte Stunde am Ende der Sommerzeit beim Bearbeiten falsch zugeordnet; Tageswechsel 02:15 bis 02:45 springt an diesem Tag zurück.
- [x] a8 niedrig: „Rückgängig“ bleibt nach Start sichtbar, wirkt aber nicht.
- [x] a9 niedrig: Kalender und Statistik bleiben nach dem Tageswechsel stehen, wenn die App offen bleibt.
- [x] a10 niedrig: Vergangener Tag: Chip im Protokoll nennt eine andere Kette als die Zelle.
- [x] a11 niedrig: Verlauf pro Woche: erster Punkt links außerhalb.
- [x] a12 niedrig: Statistikfilter auf verschwundenen Kettennamen zeigt „Alle Ketten“, filtert aber.
- [x] a13 niedrig: Einschieben mit Namen eines archivierten Ereignisses: leere Liste ohne Hinweis.
- [x] a14 niedrig: Neues Ereignis im Messungs-Sheet bleibt nach „Abbrechen“ bestehen.
- [x] a15 niedrig: Lücke unter anderem Tageswechsel: geänderte Zeit landet am falschen Datum.

### Runde 1, PWA (c)
- [x] c1 mittel: Service Worker vergleicht die Prüfsumme nicht mit dem geladenen Inhalt, eine veraltete Datei bliebe dauerhaft im Cache.
- [x] c2 mittel: „Neu laden“ bei zwei Tabs gibt die App an den wartenden Tab mit alter Fassung ab.
- [x] c3 mittel: `pages.yml`: WIP-Läufe können eine wartende Veröffentlichung verdrängen (`concurrency` an den Deploy-Job).
- [x] c4 niedrig: `viewport` fehlt in `index.html`, Startbild auf dem Handy zu klein.
- [x] c5 niedrig: Andere Seiten unter derselben Herkunft verhindern die stille Übernahme einer neuen Fassung.
- [x] c6 niedrig: Job „live“ prüft nicht, ob die neue Fassung ausgeliefert wird.
- [x] c7 niedrig: Spätes Neuladen nach Ablauf der 3 Sekunden (`pwa.js`).

### Runde 1, README (g)
- [x] g1 mittel: „Heute“ nach der Wochenregel bis zu 1 Min ohne Kette (gleich a4).
- [x] g2 mittel: Mac mit Safari: Hinweis „zuerst installieren, dann messen“ fehlt (README und App).
- [x] g3 bis g14 niedrig: ungenaue oder fehlende Stellen im README (Zurück nach dem Anlegen, Navigation links am Computer, Kette am Wochenende, Nachtragen, Statistik, Tageswechsel, Export, `TZ` für Tests).
- [x] g9 niedrig: Statistik-Bild zeigt „Mein Tag“ statt „Ereignisse“, Kalenderbild ohne Protokoll. Mit den nächsten Bildern ersetzen.

### Runde 1, Design und Barrierefreiheit (e)
- [x] e1 mittel: Sheet „Wochenregel“ läuft ab 150 % Schrift über (`isExpanded`).
- [x] e2 mittel: Sheet zu einem Ereignis läuft bei 200 % und im Querformat über.
- [x] e3 mittel: Großer Name bricht ab 130 % Schrift mitten im Wort um.
- [x] e4 mittel: Bei 200 % kaum lesbar: Kalenderzelle, Leiste der Mehrfachauswahl, Statistikliste, Diagrammachsen.
- [x] e5 mittel: Diagramme ohne Werte für Screenreader.
- [x] e6 mittel: Schritte lassen sich nicht mit der Tastatur umsortieren.
- [x] e7 mittel: Zeitraum „Frei“ im Dunkelmodus: Tage unlesbar (hell auf Gelb).
- [x] e8 niedrig: Rot auf hellem Grund 4,43:1. Nachbarmonate zu blass. „Heute“ im Kalender schlecht erkennbar.
- [x] e9 niedrig: Wochentag-Filter: Name und Zustand auf zwei Semantik-Knoten.
- [x] e10 niedrig: Tippflächen im Kalender und Wochentag-Filter unter 48 px breit.
- [x] e11 niedrig: Tastaturfokus in Listen und bei „Rückgängig“ schwach; „Rückgängig“ für Screenreader zu kurz.
- [x] e12 niedrig: Rasterlinien „Uhrzeit“ passen nicht zu den Beschriftungen; Uhrzeit-Auswahl nicht im Design.
- [x] e13 niedrig: PlusKnopf eingerückt, doppeltes Plus, „1 Messungen“, `ansagen()` ungenutzt, `bilder.mjs` Szene Zeitleiste ab 820 px, Unterseiten ohne Skala nicht dokumentiert.
- [x] e14 Erster Start: Suchfeld erklärt nicht, dass man einen Namen eintippt, Enter tut nichts; nach dem ersten Stopp fehlen Ergebnis und nächster Schritt.

### Runde 1, Oberfläche (d)
Schon oben erfasst: gelöschtes Ereignis (a1), „Frei“ (a3), archivierter Name (a13), totes „Rückgängig“ (a8), Kalender nach Tageswechsel (a9), Kettenfilter (a12), Wochenregel-Sheet (e1), Rasterlinien (e12).
- [x] d1 mittel: Emojis und Symbole kamen von fonts.gstatic.com statt aus `schriften/` (`flutter_bootstrap.js`, Konfiguration fehlte bei `initializeEngine`), offline Kästchen.
- [x] d2 mittel: Hochwischen zur Zeitleiste geht auf kleinen Handys nicht.
- [x] d3 mittel: Von–bis: „Leeren“ vergisst den ersten Tag nicht.
- [x] d4 niedrig: „Ø-Start“ verdeckt Punkte im Diagramm.
- [x] d5 niedrig: Doppeltippen auf Start legt eine Messung mit 0:00 an.
- [x] d6 niedrig: Eingabetaste in „Neue Kette“ ohne Wirkung; Legende läuft bei langen Namen über; „1 Tage“.
- [ ] d7 niedrig: Bei 360×640 verdeckt der Hinweis mit „Rückgängig“ 5 s lang die Aktionen unter dem Knopf.

### Runde 1, Sicherheit App und Web (h)
Kein Einschleusen von HTML, Script oder SQL möglich. Schriften (d1) und Prüfsummen (c1) siehe oben.
- [x] h1 mittel: Steuerzeichen und halbe Emojis im Namen: für SQLite gleiche Namen blockieren jedes weitere Speichern.
- [x] h2 mittel: Android und iOS hängen bei unlesbarer Datenbank ohne Meldung am Startbild.
- [x] h3 niedrig: beschädigte Zeilen (`schritte`-JSON, Wochentag) erst in der Oberfläche bemerkt.
- [x] h4 niedrig: kein Längenlimit für Namen, unsichtbare Namen möglich.
- [x] h5 niedrig: gemeinsame Herkunft `haj-spg.github.io` nicht dokumentiert. Sperrnamen nicht ändern (`docs/pwa.md`).
- [x] h6 Content-Security-Policy als Meta-Tag, beim Bauen eingesetzt (`tool/pwa_bauen.dart`).

### Runde 1, Datenspeicherung (b)
Doppelte IDs siehe a1 und a2. Diff-Schreiben, Tabwechsel und Schema sind in Ordnung (Zufallsläufe).
- [x] b1 hoch: Nach einem Schreibfehler im Browser (Speicher voll) meldet „Erneut speichern“ Erfolg, die Änderung fehlt aber nach dem Neuladen, die Datei kann beschädigt werden. Nach einem Fehler Datenbank neu öffnen und gegen den echten Stand schreiben (`drift_speicher.dart`).
- [x] b2 mittel: Fehlerstreifen bleibt nach „Rückgängig“ hängen (`stopp_dienst.dart`).
- [x] b3 niedrig: Antippen und innerhalb von etwa 0,1 s neu laden verliert die Änderung. Transaktion als ein `batch`.
- [x] b4 niedrig: unsinniger Tageswechsel wird übernommen. Unlesbare Zeilen sperren die App absichtlich mit Meldung (nichts wird überschrieben).
- [x] b5 niedrig: Übergabe an einen anderen Tab bei offenem Schreibfehler versucht nicht noch einmal zu speichern.

## Annahmen
- Wählt man bei einer anfangs leeren Kette schon einen nächsten Schritt, zählen weitere Schritte erst ab morgen (SPEC Abschnitt 9 ergänzt).
- Um dauerhaften Speicher bittet die App erst nach der ersten Änderung (Firefox fragt sichtbar nach).
- Kettenwechsel am selben Tag: Schon Gemessenes (auch Eingeschobenes) wird nach dem Ereignis den Schritten der neuen Kette zugeordnet (SPEC Abschnitt 9 ergänzt).
- Bei zwei Tabs gewinnt der, in dem man „Hier weitermachen“ antippt.

- Erster Start ohne Daten: Der große Knopf führt als „Erste Messung“ direkt zum Einschieben (SPEC Abschnitt 3 ergänzt).

## Umgebungs-Tipps
- Playwright-Klicks: Die App nimmt 300 ms nach jedem Seiten- oder Sheetwechsel keine Klicks an (`KlickPause`), vorher kurz warten.
- Flutter wie im Auftrag klonen (etwa 1 Minute). `flutter analyze`, `flutter test` je 10 bis 20 s, Web-Build etwa 50 s.
- `flutter create` ändert `pubspec.lock`, `.metadata` und `analysis_options.yaml`: zurücksetzen.
- Playwright ist global installiert: `export NODE_PATH=$(npm root -g)`.
- GitHub-Release-Dateien lassen sich direkt laden, die Release-Seiten (HTML) sind gesperrt.
- `https://haj-spg.github.io` ist aus der Sandbox gesperrt. Der Job „live“ in `pages.yml` prüft die veröffentlichte Adresse mit einem echten Browser (`tool/abnahme/live.mjs`).
- Bilder mit Beispieldaten: `tool/abnahme/bilder.mjs` (Aufruf steht oben in der Datei), etwa 20 s für alle Szenen.
- CI-Stand: `gh api repos/HAJ-SPG/StoppApp/commits/<sha>/check-runs`.
