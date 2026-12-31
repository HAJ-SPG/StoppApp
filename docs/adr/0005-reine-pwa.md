# Reine PWA ohne Flutter

Die StoppApp ist eine reine Web-App aus HTML, CSS und JavaScript (`pwa/`). Das ersetzt [ADR 0001](0001-flutter-stack.md), [ADR 0002](0002-app-besitzt-datenbank.md) und [ADR 0003](0003-web-plattform.md). Server und Abgleich ([ADR 0004](0004-abgleich-cloudflare.md)) bleiben.

## Warum

Die Eigentümerin nutzt die App nur als installierte Web-App und empfand sie als langsam. Flutter zeichnet im Browser alles selbst und lud dafür rund 12 MB. Die neue App lädt unter 0,5 MB und benutzt die Bedienelemente des Browsers.

## Entscheidungen

- **Kein Framework, kein Übersetzen.** Der Browser lädt die Dateien aus `pwa/web/` so, wie sie sind. `tool/pwa_bauen.mjs` kopiert sie und trägt Sicherheitsregeln und Prüfsummen ein. `js/dom.js` ist eine kleine Zeichenschicht, die nur Geändertes anfasst.
- **Erst zeigen, dann speichern.** Der Bestand liegt unveränderlich im Arbeitsspeicher. Eine Aktion zeichnet sofort, das Schreiben in IndexedDB und der Abgleich folgen im Hintergrund. Geschrieben werden nur Unterschiede, jeweils in einer Transaktion.
- **Neue Datenbank `stoppapp-pwa`.** Die Daten kommen beim ersten Öffnen vom Server. Die alte Datenbank `stoppapp` der Flutter-Fassung wird weder gelesen noch gelöscht. Was dort noch nicht abgeglichen war, muss vor dem Umstieg übertragen sein.
- **Ein Tab arbeitet**, wie bisher über eine Web-Locks-Sperre.
- **Eigene Kettenfarben:** `farbe` ist 0 bis 5 für die festen Farben oder `0x1000000 + RRGGBB`. Der Server prüft das und muss vor oder mit der App veröffentlicht werden.
- **Weggefallen:** Android- und iOS-App, Homescreen-Widget, Live Activity und Notification. Der alte Code steht in der Git-Historie bis `d720e5d`.
- **GitHub Pages** wird nicht mehr von selbst veröffentlicht: Dort gibt es keinen Abgleich, vorhandene Messungen wären nach dem Wechsel nicht mehr zu sehen.
