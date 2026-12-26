# Gestaltung der StoppApp

## Ausgangslage

Die erste Fassung war sauber, aber austauschbar: zartgrüne Fläche, weiße Karten mit Rand, zentrierter Kreis, Standard-Tab-Leiste. Nichts daran erzählte vom Messen.

## Drei Richtungen

1. **Fahrplan.** Der Tag als Linie mit Stationen, Schrift und Farben wie auf einem Bahnhof. Klar und bewährt, aber ein Fahrplan gibt Zeiten vor. Die StoppApp gibt nichts vor, sie misst.
2. **Sonnenstand.** Der Tag als Bogen von Morgen bis Nacht, Farben wandern mit der Uhrzeit. Schön anzusehen, sagt aber wenig über Dauer, und wechselnde Farben kosten Lesbarkeit und Wiedererkennung.
3. **Maßband.** Zeit als Band, das aus einem Gehäuse läuft. Start zieht es heraus, Stopp lässt es zurückschnappen. Jede Messung ist ein Stück Band, eine Ereigniskette sind aneinandergelegte Stücke, ein Tag ist die ganze Länge.

**Gewählt: Maßband.** Es ist das einzige Bild, das genau das tut, was die App tut: messen. Dauer wird zu Länge, das versteht man ohne Erklärung. Und es trägt durch alle Bereiche: Protokoll, Kalender, Statistik und Ketten sind immer Band.

## Leitmotiv

- **Band:** gelber Streifen mit Strichskala. Länge heißt Dauer. Gefüllt heißt gemessen, leerer Umriss heißt offen, schraffiert heißt übersprungen, rot heißt läuft gerade.
- **Gehäuse:** Kreis mit einer eckigen Ecke unten rechts, dort kommt das Band heraus. Die Form steckt im großen Knopf, in Knöpfen, Feldern, Kalendertagen und im App-Icon.
- **Skala:** Striche in den Abständen klein, mittel, groß. Sie gliedert Kopfzeilen, Navigation und Sheets.

## Farben

| Token | Hell | Dunkel | Verwendung |
|---|---|---|---|
| `paper` | `#E4E9ED` | `#11151C` | Grund |
| `surface` | `#F6F8F9` | `#1A2029` | Sheets, Felder |
| `ink` | `#11151C` | `#F0F3F5` | Text, Kanten, Striche |
| `muted` | `#4E5966` | `#A3AEBA` | Nebentext |
| `band` | `#FFC71F` | `#FFC71F` | Band, bereit, Hauptaktion; darauf immer `aufBand` |
| `stop` | `#B92816` | `#FF6B52` | läuft, Stopp, Löschen |

Gelb trägt nie Text auf hellem Grund und grenzt sich dort immer mit einer dunklen Kante ab. Bereit und Läuft unterscheiden sich nicht nur in der Farbe, sondern auch in Beschriftung und Bandlänge. Die sechs Kettenfarben bleiben, etwas kräftiger abgestimmt.

## Typografie

- **Bricolage Grotesque**, schmal und fett, für Namen und Zeiten. Der Name des Ereignisses darf sehr groß sein.
- **Atkinson Hyperlegible** für Text, **IBM Plex Mono** für alles, was auf dem Band oder in Listen gedruckt ist.

## Bewegung

- Start: Das Band fährt aus und rückt jede Sekunde einen Strich weiter, wie ein Uhrwerk. Zwischen den Sekunden steht alles still, das schont den Akku.
- Stopp: Das Band schnappt in 260 ms zurück.
- Bei reduzierter Bewegung springt alles ohne Übergang.

## Aufbau nach Breite

- Schmal: Skala als Navigation unten. Ab 680 px Platz für den Inhalt zwei Spalten: „Heute“ zeigt Knopf und Zeitleiste nebeneinander, der Kalender Raster und Protokoll.
- Unterseiten (Einstellungen, Kette, Ereignis) öffnen sich über der ganzen Breite mit Zurück, ohne Skala.
- Ab 840 px: Skala links.
