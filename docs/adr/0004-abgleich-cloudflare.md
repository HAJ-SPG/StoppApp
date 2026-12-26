# Abgleich zwischen Geräten über einen Cloudflare Worker mit D1

**Offen:** Die Anmeldung (Cloudflare Access oder eigener Zugangscode) ist noch nicht entschieden und nicht gebaut. Alles zu Access unten ist ein Entwurf. Abgleich und Konfliktregeln hängen nicht davon ab. Bis dahin liefert der Worker nichts aus.

Die StoppApp gleicht ihre Daten zwischen Geräten ab. App und Schnittstelle liefert ein **Cloudflare Worker** aus, die Daten liegen in **Cloudflare D1**, davor steht die Anmeldung mit **Cloudflare Access**. Vorerst nutzt sie nur die Eigentümerin. Das hebt „kein Sync“ aus der ursprünglichen Spec und ADR 0003 auf. Auf GitHub Pages, Android und iOS bleibt alles wie bisher, ohne Abgleich.

## Architektur

- **Local-first:** Jede Aktion wirkt sofort auf dem Gerät und wird dort gespeichert. Der Abgleich läuft danach im Hintergrund, die Bedienung wartet nie auf ihn.
- **Der Worker sieht jede Anfrage zuerst** (`run_worker_first: true`), auch die nach statischen Dateien, und prüft das Token von Access selbst: Signatur gegen die Schlüssel des Teams, `alg` RS256, `iss`, `aud`, `exp`, `nbf`. Fehlt die Konfiguration oder stimmt etwas nicht, liefert er nichts aus. Ist Access falsch eingestellt, ist die App also gesperrt, nicht offen.
- **Benutzerkennung** ist die E-Mail-Adresse aus dem geprüften Token, klein geschrieben. Jeder Datensatz trägt sie, jede Abfrage filtert danach. Weitere Personen brauchen deshalb nur eine Regel in Access. (`sub` schied aus: Es ändert sich, wenn man eine Person in Access löscht und neu anlegt.)
- **Der Server versteht die Fachlogik nicht.** Er speichert Datensätze (`art`, `schluessel`, `inhalt` als JSON) mit fortlaufender Nummer. Zusammengeführt wird in der App, in reinem Dart, mit Tests.

## Abgleichverfahren

- **Weltweit eindeutige IDs:** Mit Abgleich vergibt die Fachlogik zufällige Zahlen bis 2^52 statt „höchste ID + 1“. Beim Einschalten bekommen vorhandene Datensätze einmalig neue IDs. Ohne Abgleich bleibt die alte Zählung.
- **Basis:** Das Gerät merkt sich den zuletzt abgeglichenen Stand. Daraus ergeben sich die eigenen Änderungen und Löschungen, ohne Protokoll und ohne Uhr. Gespeichert werden nur die Datensätze, die davon abweichen, in derselben Transaktion wie die Änderung selbst.
- **Holen:** alles mit einer Nummer nach der zuletzt gesehenen, einschließlich Löschmarken.
- **Zusammenführen:** Dreiwegevergleich aus Basis, Gerät und Server, danach Bereinigung (Regeln unten).
- **Senden:** nur die Unterschiede. Der Server nimmt sie in einer Transaktion an, aber **nur, wenn sein Stand noch der ist, von dem das Gerät ausging**. Sonst holt das Gerät erst das Neue und führt noch einmal zusammen. So gibt es eine eindeutige Reihenfolge ohne Geräteuhren.
- **Wiederholung:** Jede Sendung hat eine zufällige Kennung und wird vor dem Abschicken gespeichert. Ging die Antwort verloren, schickt das Gerät genau dieselbe Sendung noch einmal; der Server erkennt sie und verdoppelt nichts.
- **Epoche:** eine Zufallskennung des Serverstands. Ändert sie sich (Wiederherstellung, neue Datenbank) oder geht die Nummer zurück, führt das Gerät alles neu zusammen, wie beim ersten Mal.
- **Erstes Mal:** Die Basis ist leer. Ein leeres Gerät übernimmt damit alles, ein gefülltes wird vereinigt.

## Konfliktregeln

1. Hat nur eine Seite etwas geändert, gilt die Änderung.
2. Haben beide verschiedene Felder geändert, gelten beide Änderungen. Beim selben Feld gilt, was schon auf dem Server liegt.
3. **Ändern schlägt Löschen.**
4. **Beginnt eine Messung, endet die vorige.** Laufen zwei, endet die ältere beim Start der neueren. Überschneiden sich zwei, endet die frühere beim Start der späteren. Beginnen beide im selben Moment, beginnt die längere, wo die kürzere endet. Zwei gleiche (Ereignis, Start, Stopp) sind eine. Sonst fällt nie eine Messung weg, und die App sagt, wenn sie etwas gekürzt hat.
5. **Gleicher Name heißt gleiches Ereignis.** Bei Ketten gilt das nur mit gleichen Schritten, sonst bekommt die eigene den Zusatz „ (2)“.
6. Fehlt ein Ereignis, das noch gebraucht wird, kommt es zurück, für alte Messungen im Archiv.
7. **Tageslauf desselben Tages:** Bei gleicher Kette werden die übersprungenen Schritte vereinigt. Bei verschiedenen gilt der, dessen Kette an dem Tag jetzt gilt, sonst der vom Server, und die Messungen des Tages werden seinen Schritten zugeordnet, wie beim Kettenwechsel.
8. **Rückgängig** nimmt nur die eigene Änderung zurück, nicht das, was inzwischen vom Server kam. Hat der Abgleich genau diese Datensätze verändert, verfällt es.

## Verworfen

- **CRDT-Bibliothek oder Änderungsprotokoll:** Regeln wie „keine Überschneidung“ bräuchten trotzdem eine Bereinigung, dazu viel mehr Daten.
- **„Letzte Änderung gewinnt“ nach Uhrzeit:** hängt an falsch gehenden Uhren und verwirft still.
- **Zusammenführen auf dem Server:** zweite Fachlogik in TypeScript, enge CPU-Grenze im Gratis-Tarif.
- **Zuordnungstabelle zwischen lokalen IDs und UUIDs:** mehr Code ohne Gewinn. Bei 100.000 Datensätzen liegt die Wahrscheinlichkeit einer doppelten Zufallszahl etwa bei eins zu einer Million.
- **Fertige Dienste (Firebase, Supabase):** weiterer Anbieter, eigene Anmeldung in der App.
- **`ctx.access` statt eigener Tokenprüfung:** bequemer, aber Gleichwertigkeit auf der workers.dev-Adresse ließ sich nicht prüfen.

## Folgen

- Mit Abgleich liegen die Messungen auch bei Cloudflare, nicht Ende-zu-Ende-verschlüsselt.
- Löschmarken bleiben dauerhaft auf dem Server, ohne Inhalt.
- Zeiten stammen weiter von den Geräten. Geht eine Uhr falsch, sind deren Messungen falsch, aber nichts geht verloren. Die App weist auf eine Abweichung hin.
