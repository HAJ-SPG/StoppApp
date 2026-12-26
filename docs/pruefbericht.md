# Prüfbericht StoppApp

Vier Prüfrunden und zwei Nachprüfungen vom 25. und 26.12.2026. Alle Einzelbefunde mit Status stehen in [`pwa-fortschritt.md`](pwa-fortschritt.md).

## Wie geprüft wurde

- **Runde 1 bis 3:** unabhängige Prüfer mit getrennten Kopien des Projekts für Fachlogik, Datenspeicherung und mehrere Tabs, PWA mit Offline und Updates, Oberfläche, Gestaltung und Barrierefreiheit, Android- und iOS-Code, README und Sicherheit.
- **Runde 4** war die Schlussprüfung des ganzen Standes nach Redesign und README, mit zwei eigenen Prüfungen für Sicherheit (App und Web, Repo und Lieferkette).
- **Nachprüfung:** Vier frische Prüfer haben die Fixes aus Runde 4 und den Stand danach geprüft.
- **Zweite Nachprüfung:** Drei weitere Prüfer haben Speicherung und PWA, Bedienung und Barrierefreiheit sowie Sicherheit, Lieferkette und README am Endstand geprüft. Ihre Befunde (zwei mittel, der Rest niedrig) sind behoben, ein vierter hat die Fixes kontrolliert.
- Jeder Befund wurde nachgestellt und danach mit einem Test oder der Abnahme im Browser (`tool/abnahme/`) abgesichert, wo das möglich ist.
- Die Abnahme läuft bei jedem Push gegen den fertigen Build. Nach jeder Veröffentlichung prüft ein Browser die App unter ihrer echten Adresse.

## Die wichtigsten Fehler, alle behoben

| Bereich | Fehler |
|---|---|
| Daten | War der Speicher des Browsers voll, meldete „Erneut speichern“ Erfolg, obwohl die Änderung fehlte, und die App startete leer. |
| Daten | Hing der Datenbank-Worker, startete ein zweiter daneben. Beide überschrieben einander. |
| Daten | Browser ohne gemeinsamen Worker (Chrome auf Android): Hing der Worker genau beim Schreiben oder beim allerersten Anlegen der Datenbank, konnte er später neuere Daten überschreiben. |
| Fachlogik | Ein gelöschtes Ereignis ließ im heutigen Tageslauf einen Schritt „?“ zurück, ein neues konnte dessen Platz erben. |
| Fachlogik | Nach einem Kettenwechsel am selben Tag galten nie gemessene Schritte als erledigt. |
| Bedienung | Ein Doppelklick auf „Stopp“ oder eine gehaltene Eingabetaste startete gleich die nächste Messung. |
| Start | Nach etwa jedem zwölften Update blieb die App 60 Sekunden lang im Ladekreis. Meldete der Browser eine ungültige Sprache (Linux ohne Spracheinstellung), startete sie nie. |
| Updates | Eine veraltete oder beschädigte Datei konnte dauerhaft im Cache bleiben, die App startete dann ohne Meldung nicht. |
| Sicherheit | Emojis luden Schriften von Google-Servern. Jetzt kommt alles von der eigenen Adresse, eine Content-Security-Policy erzwingt das. |
| Android | Ein Tipp im Widget ging verloren, wenn das Speichern fehlschlug. Daten gelangten in das System-Backup. |
| Bedienung | Nach einem ungültigen Namen sah das Textfeld am Handy aktiv aus, nahm aber keine Eingaben an. |
| Barrierefreiheit | Diagramme ohne Werte für Screenreader, Umsortieren nur durch Ziehen, Tastaturfokus teils unsichtbar, abgeschnittene Texte bei großer Schrift. |

## Sicherheit

- Einschleusen von HTML, Script oder SQL über Namen ist nicht gelungen. Die App stellt keine Anfragen an fremde Server.
- Keine Geheimnisse in Dateien und Historie. Die Datenbank-Dateien entsprechen ihrer dokumentierten Herkunft.
- GitHub Actions sind auf Commits festgelegt. Schreibrechte hat nur der Job, der veröffentlicht.
- Jede andere Seite unter `haj-spg.github.io` könnte die Daten der App lesen. Dort deshalb keinen fremden Code veröffentlichen.

## Ungetestet

- Echte Geräte: iPhone, Android, Mac, Windows, echte Screenreader.
- Safari und Firefox. Geprüft wurde nur in Chromium.
- Widget, Notification und Live Activity im Betrieb. Geprüft ist nur, dass der Code baut.
- Bekannte Schwachstellen: Die Meldungen auf pub.dev betreffen keines der verwendeten Dart-Pakete. OSV und GitHub Advisories waren nicht erreichbar, Gradle-, Swift- und npm-Pakete sind deshalb nicht geprüft.

## Offen, Schweregrad niedrig

- Lädt man die Seite innerhalb von etwa 0,1 s nach einem Tipp neu, kann diese eine Änderung fehlen.
- Etwa 0,3 s lang nach dem Öffnen oder Schließen einer Seite nimmt die App keine Klicks an. Das verhindert Folgen von Doppelklicks.
- Hängt ein anderer Tab ganz, dauert die Übernahme bis zu einer Minute.
- Sind in Chrome auf Android drei oder mehr Tabs der App offen, dauert „Hier weitermachen“ manchmal drei statt einer Sekunde.
- Einmal blieb die App in der CI nach einer neuen Fassung beim Symbol stehen, die Ursache ist unbekannt und ließ sich in 99 Versuchen nicht nachstellen. Seitdem erscheint in so einem Fall nach 20 s eine Meldung mit „Neu laden“.
- Bei sehr kleinen Handys (360×640) verdeckt der Hinweis mit „Rückgängig“ fünf Sekunden lang die Aktionen unter dem Knopf.
- Löscht jemand die Datenbank von außen, startet die App leer, ohne darauf hinzuweisen.
- Für den Gradle-Wrapper fehlt eine Prüfsumme.

## Entscheidet nur die Eigentümerin

Lizenz, Regeln für die Branches, Dependabot, E-Mail-Einstellung für Commits (ältere Commits enthalten eine persönliche Angabe im Autor-Feld).
