# Abgleich zwischen Geräten über einen Cloudflare Worker mit D1

Die StoppApp gleicht ihre Daten zwischen Geräten ab. App und Schnittstelle liefert ein **Cloudflare Worker** aus, die Daten liegen in **Cloudflare D1**. Angemeldet wird mit einem eigenen, zufälligen **Zugangscode**. Alles läuft im Gratis-Tarif ohne Zahlungsdaten. Vorerst nutzt sie nur die Eigentümerin. Das hebt „kein Sync“ aus der ursprünglichen Spec und ADR 0003 auf. Auf GitHub Pages, Android und iOS bleibt alles wie bisher, ohne Abgleich.

## Architektur

- **Local-first:** Jede Aktion wirkt sofort auf dem Gerät und wird dort gespeichert. Der Abgleich läuft danach im Hintergrund, die Bedienung wartet nie auf ihn.
- **Der Worker sieht jede Anfrage zuerst** (`run_worker_first: true`), auch die nach statischen Dateien. Ohne gültige Sitzung liefert er nur die Anmeldeseite oder `{"fehler":"anmelden"}`. Fehlt der Code oder die Datenbank, bleibt alles gesperrt.
- **Benutzerkennung** ist ein kurzer Name, den das Skript beim Anlegen des Codes vergibt (`haupt` für die Eigentümerin). Jeder Datensatz trägt sie, jede Abfrage filtert nach der Kennung aus der geprüften Sitzung, nie nach Angaben der Anfrage. Weitere Personen brauchen nur einen eigenen Code.
- **Der Server versteht die Fachlogik nicht.** Er speichert Datensätze (`art`, `schluessel`, `inhalt` als JSON) mit fortlaufender Nummer. Zusammengeführt wird in der App, in reinem Dart, mit Tests.

## Anmeldung

- **Code:** 29 zufällige Zeichen aus einem Alphabet von 23 ohne verwechselbare Zeichen, das sind 131 Bit, dazu ein Prüfzeichen gegen Tippfehler. Ihn erzeugt `server/skripte/zugangscode.mjs` auf dem Rechner der Eigentümerin, er erscheint genau einmal. Selbst wählen kann man ihn nicht.
- **In D1 steht nur SHA-256.** Langsames Hashing schützt schwache, selbst gewählte Passwörter. Bei 131 Bit Zufall lässt sich der Code auch aus dem Hash nicht erraten, und die 10 ms Rechenzeit im Gratis-Tarif reichten dafür nicht. Ein geheimer Zusatzschlüssel (HMAC) brächte aus demselben Grund nichts, wäre aber ein Geheimnis mehr. Der Vergleich ist eine Suche nach dem Hash: Laufzeitunterschiede verraten höchstens etwas über den Hash der eigenen Eingabe.
- **Sitzung:** 256 Bit zufälliges Token je Anmeldung, in D1 nur als Hash, im Browser als Cookie `__Host-stoppapp` mit `HttpOnly`, `Secure`, `SameSite=Lax`. Sie gilt ein Jahr ab der letzten Benutzung, verlängert wird höchstens stündlich, um Schreibzugriffe zu sparen. `Lax` statt `Strict`, damit ein Link zur App nicht vor der Anmeldeseite endet. Lesende Anfragen ändern keine Daten.
- **CSRF:** Schreibende Anfragen brauchen den richtigen `Origin`, `Sec-Fetch-Site: same-origin` (wenn vorhanden) und an der Schnittstelle zusätzlich einen eigenen Header und JSON. Das gilt auch für die Anmeldung selbst.
- **Fehlversuche:** Falsch geformte Codes und Cookies erreichen die Datenbank nie. Dazu kommen höchstens zehn Versuche je Anschluss und Minute (Rate-Limiting-Binding, zählt je Cloudflare-Standort und nur ungefähr). Es gibt bewusst keine Sperre für alle: Damit könnten Fremde die Eigentümerin aussperren. Wer denselben Anschluss nutzt (WLAN, Mobilfunk), kann neue Anmeldungen dort kurz verzögern, angemeldete Geräte bleiben davon unberührt. Gegen Erraten schützt die Länge des Codes, nicht die Drossel.
- **Bleibt offen:** Wer die Adresse kennt, kann mit 100.000 Anfragen das Tageskontingent des Workers verbrauchen. Dann ruht der Abgleich bis Mitternacht UTC, die App läuft weiter.
- **Die Anmeldeseite** ist ein einfaches Formular und braucht kein Script. Ein kleines eigenes zeigt auf Wunsch den Code beim Abtippen. Sie liegt unter `/anmelden` und erscheint ohne Sitzung auch unter `/`, dort mit Status 403. Der Service Worker nimmt nur Dateien mit passender Prüfsumme an, die Anmeldeseite landet also nie im Cache.

## Abgleichverfahren

- **Weltweit eindeutige IDs:** Mit Abgleich vergibt die Fachlogik zufällige Zahlen bis 2^52 statt „höchste ID + 1“. Beim Einschalten bekommen vorhandene Datensätze einmalig neue IDs. Ohne Abgleich bleibt die alte Zählung.
- **Basis:** Das Gerät merkt sich den zuletzt abgeglichenen Stand. Daraus ergeben sich die eigenen Änderungen und Löschungen, ohne Protokoll und ohne Uhr. Gespeichert werden nur die Datensätze, die davon abweichen, in derselben Transaktion wie die Änderung selbst.
- **Holen:** alles mit einer Nummer nach der zuletzt gesehenen, einschließlich Löschmarken.
- **Zusammenführen:** Dreiwegevergleich aus Basis, Gerät und Server, danach Bereinigung (Regeln unten).
- **Senden:** nur die Unterschiede. Der Server nimmt sie in einer Transaktion an, aber **nur, wenn sein Stand noch der ist, von dem das Gerät ausging**. Sonst holt das Gerät erst das Neue und führt noch einmal zusammen. So gibt es eine eindeutige Reihenfolge ohne Geräteuhren.
- **Wiederholung:** Jede Sendung hat eine zufällige Kennung und wird vor dem Abschicken gespeichert. Ging die Antwort verloren, schickt das Gerät genau dieselbe Sendung noch einmal; der Server erkennt sie und verdoppelt nichts.
- **Epoche:** eine Zufallskennung des Serverstands. Ändert sie sich (Wiederherstellung, neue Datenbank) oder geht die Nummer zurück, wurde der Server zurückgesetzt. Dafür zählt jeder Datensatz seine Änderungen (**Fassung**). Das Gerät merkt sich alle bekannten Datensätze als „fehlt dem Server“ und holt dessen Stand neu. Je Datensatz gilt die höhere Fassung: Hat sie der Server, übernimmt das Gerät sie. Hat sie das Gerät, überträgt es den Datensatz mit unveränderter Fassung wieder. So überschreibt ein lange ausgeschaltetes Gerät nichts Neueres, und Arbeit nach dem Zurücksetzen bleibt, egal in welcher Reihenfolge die Geräte kommen, ob sie abbrechen oder der Server noch einmal zurückgesetzt wird. Bei gleicher Fassung gilt der Server, aber Ändern schlägt Löschen und der frühere Stopp gilt. Was nach der Sicherung gelöscht wurde, kommt zurück, denn dafür stellt man wieder her. Hat das Gerät es inzwischen neu angelegt, gilt das Neue.
- **Erstes Mal:** Die Basis ist leer. Ein leeres Gerät übernimmt damit alles, ein gefülltes wird vereinigt.

## Konfliktregeln

1. Hat nur eine Seite etwas geändert, gilt die Änderung.
2. Haben beide verschiedene Felder geändert, gelten beide Änderungen. Beim selben Feld gilt, was schon auf dem Server liegt. Ausnahme: Haben beide dieselbe laufende Messung beendet, gilt das frühere Ende, und die App sagt es, wenn dadurch der eigene Stopp wegfällt.
3. **Ändern schlägt Löschen**, aber nur, wenn jemand geändert hat. Kürzt die App eine Messung selbst oder ordnet sie einem anderen Schritt zu, bleibt sie gelöscht.
4. **Beginnt eine Messung, endet die vorige.** Laufen zwei, endet die ältere beim Start der neueren. Überschneiden sich zwei, endet die frühere beim Start der späteren. Beginnen beide im selben Moment, beginnt die längere, wo die kürzere endet. Zwei gleiche (Ereignis, Start, Stopp) sind eine. Sonst fällt nie eine Messung weg, und die App sagt, wenn sie etwas gekürzt hat.
5. **Gleicher Name heißt gleiches Ereignis.** Bei Ketten gilt das nur mit gleichen Schritten, sonst bekommt die eigene den Zusatz „ (2)“.
6. Fehlt ein Ereignis, das noch gebraucht wird, kommt es zurück, für alte Messungen im Archiv.
7. **Tageslauf desselben Tages:** Bei gleicher Kette werden die übersprungenen Schritte vereinigt. Bei verschiedenen gilt der, dessen Kette an dem Tag jetzt gilt, sonst der vom Server, und die Messungen des Tages werden seinen Schritten zugeordnet, wie beim Kettenwechsel.
8. **Rückgängig** nimmt nur die eigene Änderung zurück, nicht das, was inzwischen vom Server kam. Hat der Abgleich genau diese Datensätze verändert oder ein benötigtes Ereignis mit einem gleichnamigen vereint, verfällt es.

## Verworfen

- **CRDT-Bibliothek oder Änderungsprotokoll:** Regeln wie „keine Überschneidung“ bräuchten trotzdem eine Bereinigung, dazu viel mehr Daten.
- **„Letzte Änderung gewinnt“ nach Uhrzeit:** hängt an falsch gehenden Uhren und verwirft still.
- **Nach dem Zurücksetzen ein Gerät als das neueste bestimmen** (frühere Lösung mit einer Marke je Epoche): Bricht dessen Rückkehr ab, gewinnt ein veraltetes, und neuere Arbeit anderer Geräte geht unter.
- **Zusammenführen auf dem Server:** zweite Fachlogik in TypeScript, enge CPU-Grenze im Gratis-Tarif.
- **Zuordnungstabelle zwischen lokalen IDs und UUIDs:** mehr Code ohne Gewinn. Bei 100.000 Datensätzen liegt die Wahrscheinlichkeit einer doppelten Zufallszahl etwa bei eins zu einer Million.
- **Fertige Dienste (Firebase, Supabase):** weiterer Anbieter, eigene Anmeldung in der App.
- **Cloudflare Access:** verlangt Zahlungsdaten.
- **Selbst gewähltes Passwort:** bräuchte langsames Hashing und strenge Sperren, beides passt nicht zum Gratis-Tarif.
- **Anmeldung per E-Mail-Link oder Passkey:** bräuchte einen Maildienst oder deutlich mehr Code.
- **Token im Speicher von JavaScript:** wäre für eingeschleusten Code lesbar.

## Folgen

- Mit Abgleich liegen die Messungen auch bei Cloudflare, nicht Ende-zu-Ende-verschlüsselt. Wer den Code kennt, kommt an alles.
- Einen verlorenen Code kann niemand wiederherstellen, nur ersetzen.
- Nach einer Wiederherstellung der Datenbank gälten auch alte Codes und Sitzungen wieder. `zugangscode.mjs nach-wiederherstellung` löscht sie und setzt die Epoche neu.
- Veröffentlicht wird vom Rechner der Eigentümerin. In GitHub liegen keine Schlüssel für Cloudflare.
- Löschmarken bleiben dauerhaft auf dem Server, ohne Inhalt.
- Zeiten stammen weiter von den Geräten. Geht eine Uhr falsch, sind deren Messungen falsch, aber nichts geht verloren. Die App weist auf eine Abweichung hin.
