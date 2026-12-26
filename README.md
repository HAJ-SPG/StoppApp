# StoppApp

Die StoppApp misst, wie lange wiederkehrende Tätigkeiten im Alltag wirklich dauern, mit einem einzigen Knopf. Du legst einmal fest, was du an einem Tag der Reihe nach machst, zum Beispiel Aufstehen → Duschen → Frühstück → Arbeit fahren. Danach genügt morgens ein Klick zum Starten und einer zum Stoppen, die App weiß selbst, was als Nächstes kommt. Nach ein paar Wochen siehst du, dass dein Frühstück im Schnitt 24 Minuten dauert und nicht 10.

## [→ StoppApp öffnen](https://haj-spg.github.io/StoppApp/)

Läuft im Browser auf iPhone, Android, Windows und Mac, kostenlos und ohne Konto. Du kannst sie wie eine normale App [installieren](#installieren).

| Bereit | Messung läuft | Kalender | Statistik |
|---|---|---|---|
| ![Heute-Ansicht mit großem Startknopf, als Nächstes kommt Frühstück](docs/screenshots/heute.png) | ![Laufende Messung mit Zeit und Stoppknopf](docs/screenshots/laeuft.png) | ![Monatskalender: jeder Tag in der Farbe seiner Kette, dazu die gemessene Zeit](docs/screenshots/kalender.png) | ![Statistik mit durchschnittlicher Dauer je Ereignis](docs/screenshots/statistik.png) |

*Die Bilder zeigen erfundene Beispieldaten.*

## Installieren

Installiert bekommt die App ein eigenes Symbol und ein eigenes Fenster und funktioniert ohne Internet. Öffne dazu auf dem jeweiligen Gerät **https://haj-spg.github.io/StoppApp/**.

**iPhone und iPad** (Safari)
1. Tippe auf „Teilen“ (Quadrat mit Pfeil nach oben, je nach iOS-Version hinter den drei Punkten).
2. Wähle „Zum Home-Bildschirm“ (eventuell nach unten scrollen) und bestätige.
3. Öffne die App ab jetzt über das neue Symbol. **Installiere zuerst und miss dann:** Die installierte App hat einen eigenen Speicher und übernimmt keine Messungen aus Safari.

**Android** (Chrome)
1. Tippe in der App oben rechts auf das Zahnrad.
2. Tippe unter „App installieren“ auf „Installieren“. Fehlt der Knopf, öffne das Browser-Menü (drei Punkte) und wähle „App installieren“ oder „Zum Startbildschirm hinzufügen“.

**Windows** (Edge oder Chrome)
1. Klicke in der App oben rechts auf das Zahnrad.
2. Klicke unter „App installieren“ auf „Installieren“. Alternativ gibt es ein Installationssymbol rechts in der Adresszeile.

**Mac**
- Chrome oder Edge: wie unter Windows.
- Safari ab macOS Sonoma (14): in der Menüleiste „Ablage“ → „Zum Dock hinzufügen“. Auch hier gilt: **zuerst installieren, dann messen.** Messungen aus Safari werden nicht übernommen.

## Erste Schritte

**Sofort ausprobieren:** Tippe auf „Erste Messung“, gib einen Namen ein, zum Beispiel „Lesen“, und tippe auf „als neues Ereignis anlegen“. Die Messung läuft sofort. Mit „Stopp“ beendest du sie. Weitere startest du mit „Nächste Messung“. Hast du schon eine Kette, heißt der Knopf dafür „Einschieben“.

**Richtig einrichten**, das dauert etwa fünf Minuten:

1. **Kette anlegen:** Öffne unten (am Computer links) „Ketten“ und tippe auf „Neue Kette“. Gib ihr einen Namen, etwa „Arbeitstag“, und eine Farbe. Nach dem Speichern öffnet sich die Kette.
2. **Schritte hinzufügen:** Tippe auf „Schritt hinzufügen“ und gib den Namen ein, etwa „Aufstehen“. Gibt es das Ereignis noch nicht, legst du es hier gleich an. Wiederhole das für jeden Schritt. Am Griff links sortierst du um: ziehen oder antippen.
3. **Wochenregel setzen:** Gehe mit dem Pfeil oben links zurück. Öffne „Kalender“ → „Wochenregel“ und wähle für jeden Wochentag eine Kette, zum Beispiel Montag bis Freitag „Arbeitstag“. Speichern.
4. **Messen:** Unter „Heute“ steht jetzt der erste Schritt. Ein Klick auf den großen Knopf startet, der nächste stoppt, dann ist der nächste Schritt dran. Hat heute keine Kette, etwa am Wochenende, tippe auf „Kette wählen“. Das gilt nur für heute.

**Gut zu wissen**

- Nicht dran heute? „Überspringen“. Etwas dazwischengekommen? „Einschieben“. Andere Reihenfolge? „Nächstes wählen“.
- Zu spät gestoppt? Während der Messung hilft „Zeit korrigieren“, zum Beispiel „Gestoppt vor 5 Min“.
- Ganz vergessen? Im „Kalender“ den Tag antippen und „Messung nachtragen“ wählen. Ist es ein Schritt von heute, der noch offen ist, tippe vorher auf „Überspringen“. Im Kalender lassen sich Messungen auch ändern und löschen.
- Wie lange dauert was? Unter „Statistik“ stehen die Durchschnitte. Tippe auf ein Ereignis für Einzelheiten.
- Fast jede Änderung lässt sich einige Sekunden lang mit „Rückgängig“ zurücknehmen.

## Begriffe

| Begriff | Bedeutung |
|---|---|
| Ereignis | Etwas, dessen Dauer du messen willst, z. B. „Zähneputzen“ |
| Ereigniskette, kurz Kette | Ereignisse in der Reihenfolge, in der du sie an einem Tag machst |
| Schritt | Eine Position in einer Kette |
| Messung | Ein Zeitraum von Start bis Stopp für ein Ereignis |
| Wochenregel | Welche Kette an welchem Wochentag gilt |
| Tagesausnahme | Eine andere Kette für ein bestimmtes Datum, z. B. an einem Urlaubstag. Tippe auf „Heute“ oben auf den Namen der Kette oder wähle im Kalender den Tag. |
| Tagesprotokoll | Alle Messungen eines Tages, im Kalender unter oder neben dem Monat |
| Tageswechsel | Uhrzeit, zu der für die App ein neuer Tag beginnt. Standard ist 04:00, damit ein langer Abend noch zum selben Tag zählt. Änderbar in den Einstellungen (Zahnrad auf „Heute“). |

## Deine Daten

- Messungen bleiben **nur im Browser dieses Geräts**. Es gibt kein Konto, keine Werbung und keine Auswertung durch andere. Beim Laden der Seite sieht der Anbieter GitHub wie bei jeder Website technische Daten wie die IP-Adresse, aber nie deine Messungen.
- Es gibt unter dieser Adresse **keinen Abgleich** zwischen Geräten oder Browsern. Handy und Computer führen getrennte Daten.
- Es gibt **keinen Export und keine Sicherung**. Wer die Websitedaten löscht, die App samt Daten entfernt oder das Gerät verliert, verliert alle Messungen.
- Safari kann Daten von Websites löschen, die man länger als sieben Tage nicht besucht. Deshalb am iPhone und in Safari am Mac die App installieren. In einem privaten Fenster wird nichts dauerhaft gespeichert.

### Fassung mit Abgleich

Aus demselben Code lässt sich eine zweite Fassung bauen, die Geräte untereinander abgleicht. Sie läuft im eigenen Cloudflare-Konto und ist nur mit einem Zugangscode erreichbar. Dort gilt:

- Die Messungen liegen **zusätzlich bei Cloudflare**, in einer Datenbank, für die der Speicherort EU gewählt ist. Sie sind auf dem Weg und auf den Datenträgern verschlüsselt, aber **nicht Ende-zu-Ende**: Cloudflare und wer Zugriff auf das Konto hat, könnten sie lesen.
- Wer den **Zugangscode** kennt, sieht und ändert alles. Er gehört in einen Passwortmanager und in keinen Chat.
- Jedes Gerät behält eine vollständige Kopie und funktioniert auch offline.

Einrichten: [Anleitung für Cloudflare](https://github.com/HAJ-SPG/StoppApp/blob/claude/abgleich/docs/cloudflare-einrichtung.md).

## Häufige Fragen

**Läuft die Messung weiter, wenn ich die App schließe?** Ja. Gespeichert wird der Startzeitpunkt, die Zeit stimmt beim nächsten Öffnen wieder.

**Funktioniert sie ohne Internet?** Ja, nach dem ersten vollständigen Laden.

**Warum steht da „Schon woanders offen“?** Die App ist in einem zweiten Tab oder Fenster offen. Damit nichts durcheinanderkommt, arbeitet immer nur eines. „Hier weitermachen“ holt sie her.

**Wie bekomme ich eine neue Version?** Von selbst. Es erscheint „Neu laden“, sonst kommt sie beim nächsten Öffnen. Deine Daten bleiben.

**Warum ändert sich meine Kette heute nicht?** Änderungen an einer Kette, die heute schon läuft, gelten ab morgen, ebenso eine geänderte Wochenregel. Nur für heute wechselst du die Kette oben auf „Heute“ über ihren Namen.

**Was heißt „Daten nicht erreichbar“?** Der Browser kann den Speicher gerade nicht öffnen. Gelöscht ist nichts. Prüfe die Verbindung, schließe andere Tabs der StoppApp und tippe auf „Erneut versuchen“ oder lade die Seite neu. Hilft das nicht, ist vielleicht auf dem Gerät kein Platz mehr frei.

**Warum sehe ich Kästchen statt Buchstaben?** Die App bringt ihre Schriften selbst mit: lateinische, kyrillische und griechische Buchstaben, Emojis und Symbole. Andere, etwa arabische oder chinesische, fehlen noch. Gespeichert werden sie richtig.

**Erinnert mich die App?** Nein. Die Web-App schickt keine Benachrichtigungen.

**Was ist noch nicht geprüft?** Die Web-App ist automatisch in Chromium getestet, aber noch nicht auf echten Geräten und nicht in Safari oder Firefox.

## Für Entwickler

Flutter-App (Dart) für Web, Android und iOS. Riverpod für den Zustand, SQLite über drift, im Browser als WebAssembly.

**Voraussetzungen:** Flutter 3.47.9. Der App-Code liegt auf dem Branch [`claude/pwa`](https://github.com/HAJ-SPG/StoppApp/tree/claude/pwa), der Abgleich (`lib/abgleich/`, `server/`) bis zum Zusammenführen auf [`claude/abgleich`](https://github.com/HAJ-SPG/StoppApp/tree/claude/abgleich).

```sh
git clone -b claude/pwa https://github.com/HAJ-SPG/StoppApp.git
cd StoppApp
flutter pub get
flutter run -d chrome          # starten
flutter analyze && TZ=Europe/Vienna flutter test   # prüfen
dart run tool/pwa_bauen.dart --base-href /StoppApp/   # Web-Build nach build/web
```

Für Offline-Betrieb und Installation immer `tool/pwa_bauen.dart` verwenden, nicht `flutter build web` allein. Mehr dazu, auch zur Abnahme im Browser, in [`docs/pwa.md`](https://github.com/HAJ-SPG/StoppApp/blob/claude/pwa/docs/pwa.md).

| Ordner | Inhalt |
|---|---|
| `lib/domain/` | Fachlogik in reinem Dart |
| `lib/data/` | Datenbank (drift) |
| `lib/state/` | Riverpod-Provider |
| `lib/ui/` | Oberfläche |
| `lib/abgleich/`, `server/` | Abgleich zwischen Geräten: App-Seite, Cloudflare Worker mit D1 |
| `lib/plattform/`, `web/` | Browser: Speicher, Tab-Sperre, Service Worker, Manifest |
| `lib/aussen/`, `android/`, `ios/` | Widget, Notification und Live Activity |
| `tool/` | Web-Build, Abnahme mit Playwright, Beispieldaten |

Weiterlesen: [Spezifikation](https://github.com/HAJ-SPG/StoppApp/blob/claude/pwa/SPEC.md) · [Glossar](https://github.com/HAJ-SPG/StoppApp/blob/claude/pwa/GLOSSARY.md) · [Gestaltung](https://github.com/HAJ-SPG/StoppApp/blob/claude/pwa/docs/design.md) · [Architekturentscheidungen](https://github.com/HAJ-SPG/StoppApp/tree/claude/pwa/docs/adr) · [alle Dokumente](https://github.com/HAJ-SPG/StoppApp/tree/claude/pwa/docs)
