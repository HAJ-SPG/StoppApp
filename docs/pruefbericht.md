# Prüfbericht StoppApp

**Stand: in Arbeit.** Runde 1 ist ausgewertet und behoben, Runde 2 und die Schlussprüfung gegen den Endstand stehen aus. Alle Einzelbefunde mit Status stehen in [`pwa-fortschritt.md`](pwa-fortschritt.md).

## Wie geprüft wurde

Neun unabhängige Prüfer mit getrennten Kopien des Projekts: Fachlogik gegen die Spezifikation, Datenspeicherung und mehrere Tabs, PWA mit Offline und Updates, Oberfläche, Gestaltung und Barrierefreiheit, Android- und iOS-Code, README, Sicherheit von App und Web, Sicherheit von Repo und Lieferkette. Jeder Befund wurde nachgestellt und danach mit Test oder Browser-Abnahme abgesichert, wo das möglich ist.

## Was Runde 1 gefunden hat

| Bereich | Wichtigste Fehler, alle behoben |
|---|---|
| Fachlogik | Ein gelöschtes Ereignis ließ im heutigen Ablauf einen Schritt „?“ zurück, ein neues konnte dessen Platz erben. Ebenso galt eine neue Kette als eine gelöschte. |
| Daten | War der Speicher des Browsers voll, meldete „Erneut speichern“ Erfolg, obwohl die Änderung fehlte. |
| Sicherheit | Emojis luden Schriften von Google-Servern. Jetzt kommt alles von der eigenen Adresse, eine Content-Security-Policy erzwingt das. |
| Updates | Eine veraltete Datei konnte dauerhaft im Cache bleiben. „Neu laden“ gab bei zwei Tabs die App an den alten Tab ab. |
| Android | Ein Tipp im Widget ging verloren, wenn das Speichern fehlschlug. „+“ im Widget öffnete die App an der falschen Stelle. Daten gelangten in das System-Backup. |
| Barrierefreiheit | Diagramme ohne Werte für Screenreader, Umsortieren nur durch Ziehen, abgeschnittene Texte bei großer Schrift. |

## Ungetestet

- Echte Geräte: iPhone, Android, Mac, Windows, echte Screenreader.
- Safari und Firefox. Geprüft wurde nur in Chromium.
- Widget, Notification und Live Activity im Betrieb. Geprüft ist nur, dass der Code baut.

## Offen

- Bei sehr kleinen Handys (360×640) verdeckt der Hinweis mit „Rückgängig“ fünf Sekunden lang die Aktionen unter dem Knopf.
- Wird die Uhr des Geräts zurückgestellt, während eine Messung läuft, sind Überschneidungen mit früheren Messungen möglich.
- Für den Gradle-Wrapper fehlt eine Prüfsumme.
- Nur die Eigentümerin kann entscheiden: Lizenz, Regeln für die Branches, Dependabot, E-Mail-Einstellungen für Commits.
