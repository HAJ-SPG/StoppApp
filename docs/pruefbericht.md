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

# Abgleich über Cloudflare

Vier Prüfrunden vom 26. und 27.12.2026 mit unabhängigen Prüfern in getrennten Kopien: Abgleich, lokale Speicherung und Migration, Anmeldung, Schnittstelle, PWA hinter der Anmeldung, Oberfläche, Repo und Lieferkette, Anleitungen, Rückschritte auf den anderen Plattformen. Alle Einzelbefunde mit Status stehen in [`abgleich-fortschritt.md`](abgleich-fortschritt.md).

## Wie geprüft wurde

- **Abgleich:** Zehntausende Zufallsläufe mit zwei und drei Geräten, offline, mit verlorenen und doppelten Antworten, falschen Uhren, Rückgängig und zurückgesetztem Server. Am Ende waren immer alle Geräte gleich, keine nicht gelöschte Messung fehlte.
- **Zurücksetzen des Servers:** Die dritte Runde zeigte Lücken, die Lösung wurde deshalb ersetzt (Fassung je Datensatz, ADR 0004) und in der vierten eigens geprüft.
- **Anmeldung:** Zweimal rund 2.000 rohe Anfragen ohne Sitzung auf alle Dateien und seltsame Pfade. Nichts kam heraus. Zwei Benutzer sahen und änderten nie Daten des anderen.
- **Migration:** Update von der veröffentlichten Fassung im echten Browser, auch mit zwei Tabs, 60.000 Messungen und 45 harten Abbrüchen. Nichts ging verloren.
- **Bei jedem Push:** Tests der App und des Workers, Abnahme im Browser mit zwei Geräten gegen den lokalen Worker (`tool/abnahme/abgleich.mjs`).

## Die wichtigsten Fehler, alle behoben

| Bereich | Fehler |
|---|---|
| Abgleich | Nach dem Zurücksetzen des Servers konnten alte Werte neuere überschreiben, auch durch ein lange ausgeschaltetes Gerät. |
| Abgleich | Das Ende durch eine neue Messung auf einem anderen Gerät schlug den echten Stopp. |
| Abgleich | Sehr viele Daten oder eine Messung vor 1970 hielten den Abgleich für immer an. |
| Speicherung | Ein Abbruch genau beim allerersten Start sperrte die App dauerhaft. |
| Speicherung | Nach „Daten entfernen“ standen Inhalte noch lesbar in der Datenbankdatei. |
| Anmeldung | Die App aus dem Service Worker ließ sich in fremde Seiten einbetten. |
| Bedienung | Escape schloss Dialoge nur manchmal. |
| Anleitung | Der Ablauf bei Verlust eines Geräts oder des Laptops fehlte oder war unvollständig. |

## Ungetestet

- **Echtes Cloudflare-Konto:** Veröffentlichen, Zurückrollen, Time Travel, die Drossel im Gratis-Tarif, 10 ms Rechenzeit, erschöpftes Tageskontingent.
- **Prüfsumme** des Artefakts aus der CI gegen einen Download: Der Speicher von GitHub ist aus der Prüfumgebung gesperrt.
- Echte Handys, Safari, Firefox, echte Screenreader, PowerShell und Git Bash unter Windows.

## Offen, Schweregrad niedrig

- Wird der Server zweimal hintereinander zurückgesetzt, während Geräte noch nicht Übertragenes haben, kann sehr selten ein älterer Wert einer Einstellung gelten. Messungen gehen dabei nicht verloren.
- Kam ein früheres Ende von einer Messung, die nie übertragen und wieder verworfen wurde, erscheint der Hinweis nur auf einem der Geräte.
- Stoppt ein Gerät offline, während ein anderes „Begonnen vor …“ wählt, läuft die Messung weiter.
- Löscht ein Gerät eine Kette, die ein anderes gerade für einzelne Tage gewählt hat, verschwindet diese Wahl.
- Stoppen zwei Geräte dieselbe Messung und geht eine Uhr falsch, kann das falsche Ende gelten. Die App weist auf falsche Uhren hin.
- Schließt man den Tab sofort nach „Daten entfernen“, ist das Gerät abgemeldet, die Daten sind aber noch da. „Daten hier entfernen“ steht dann in den Einstellungen.
- Übernimmt ein alter Tab die Daten direkt nach einem Update, hilft dort nur Neuladen.
- Nach einem falschen Code zweimal „Zurück“ zeigt der Browser „Formular erneut senden“.
- Hartes Neuladen ohne Anmeldung zeigt die Anmeldeseite. Die Messungen bleiben erhalten.
