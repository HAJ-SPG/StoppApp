STATUS: IN ARBEIT

## Geänderter Auftrag der Eigentümerin (26.12.2026, 17:40), geht vor

Kein Cloudflare Access und kein Zero Trust: Beides verlangt Zahlungsdaten, die sie nicht hinterlegen will. Alles muss im Gratis-Tarif von Workers und D1 laufen.

- Stattdessen eigene Anmeldung im Worker: langer Zugangscode (mindestens 128 Bit Zufall, nie selbst wählbar), einmal je Gerät eingegeben. In D1 nur Hashes von Code und Sitzung, Sitzung als `__Host-`-Cookie mit `HttpOnly` und `Secure`.
- Ohne gültige Sitzung liefert der Worker nur eine kleine Anmeldeseite, sonst nichts.
- Codes gehören zu einer Benutzerkennung, Geräte lassen sich einzeln abmelden. Den Code erzeugt ein lokales Skript, das ihn einmal anzeigt und nur den Hash speichert.
- Kein Veröffentlichen zu Cloudflare aus GitHub Actions und keine Cloudflare-Schlüssel in GitHub. Veröffentlicht wird vom Laptop der Eigentümerin. Die CI stellt den Web-Build für `/` als Artefakt mit Prüfsumme bereit.
- Lokales Speichern, Abgleich, Datenmodell und Prüfungen bleiben wie beauftragt. Bereits zu Access Geschriebenes umstellen. Einzelheiten stehen im Auftrag der Läufe ab 18:37.
**Noch nicht bestätigt (Lauf von 16:37 UTC):** Der Abschnitt oben kam als unsignierter Commit `d041d2e`, nicht über den Auftrag des Laufs oder einen Kommentar von HAJ-SPG am PR. Er widerspricht dem Auftrag dieses Laufs (Access, keine eigene Anmeldung). Die Eigentümerin ist gefragt. Bis dahin entstehen nur Teile, die von der Anmeldung unabhängig sind; für Access wird nichts gebaut. Die Abschnitte zu Access in ADR 0004 stehen unter demselben Vorbehalt.

# Fortschritt: Abgleich über Cloudflare

Entwurf: `docs/adr/0004-abgleich-cloudflare.md`

## Nächster Schritt
Antwort zur Anmeldung abwarten (PR-Kommentar von HAJ-SPG, geänderter Auftrag oder direkte Antwort). Dann `server/src/anmeldung.ts` bauen; `benutzerVon` liefert die geprüfte Kennung, sonst ändert sich am Worker nichts.
Geprüft: 242 Dart-Tests, 18.000 Zufallsläufe mit zwei und drei Geräten, 13 Worker-Tests, Abnahmen `pwa.mjs`, `update.mjs`, `abgleich.mjs`.

## Checkliste
### Phase 1: Entwurf
- [x] ADR 0004
### Phase 2: Bauen
- [x] Zusammenführen in reinem Dart (`lib/abgleich/`), Zufallstests
- [x] drift-Schema 2 mit Migration, zufällige IDs, Rückgängig nach Abgleich
- [x] `server/`: Datenschnittstelle mit D1 und Tests (Benutzerkennung kommt von außen)
- [ ] `server/`: Anmeldung (wartet auf Bestätigung: Access oder Zugangscode)
- [x] Abgleich-Dienst in der App (Netz, Wiederholung, Anmeldung abgelaufen, anderes Konto)
- [x] Oberfläche „Abgleich“, Hinweise
- [ ] „Abmelden“ mit Rückfrage, ob die Daten bleiben (hängt an der Anmeldung)
- [x] PWA hinter der Anmeldung: Manifest, Service Worker, Build unter `/`
- [ ] `/api/anmelden` im Worker (die App ruft es schon auf, hängt an der Anmeldung)
- [x] Abnahme im Browser gegen den lokalen Worker, zwei Geräte (`tool/abnahme/abgleich.mjs`, mit Testanmeldung)
- [x] Worker-Tests und Abnahme in der CI, CI sparsam
- [ ] Weg der Veröffentlichung (`cloudflare.yml` oder vom Laptop, hängt an der offenen Frage)
### Phase 3: Anleitung
- [ ] `docs/cloudflare-einrichtung.md`
- [x] SPEC, GLOSSARY, `docs/pwa.md` (ohne Anmeldung)
- [ ] README, Datenschutz
### Phase 4: Prüfung
- [ ] Runde 1 (a bis h)
- [ ] Nachprüfung, `docs/pruefbericht.md`

## Annahmen
- Die Konfliktregeln in ADR 0004.
- Benutzerkennung ist die E-Mail-Adresse aus dem Token (bei Access).
- Eine laufende Messung mit späteren fertigen Messungen läuft weiter und endet beim Stoppen am Start der nächsten, wie schon bei zurückgestellter Uhr.
- Ändern zwei Geräte die Schritte derselben Kette, gelten die vom Server.
- Eine Zuweisung zu einer inzwischen gelöschten Kette fällt weg.

## Befunde
(noch keine)

## Umgebungs-Tipps
- `developers.cloudflare.com` ist aus der Sandbox gesperrt (auch WebFetch). Die Websuche mit `allowed_domains` liefert Auszüge daraus. Beschriftungen im Dashboard sind deshalb nur so weit geprüft, wie dort angegeben.
- Zufallsläufe: `flutter test --dart-define=LAEUFE=6000 --dart-define=AB=0 test/abgleich/zufall_test.dart`, etwa 30 s.
- `flutter` muss für `tool/pwa_bauen.dart` im PATH liegen. `server/`: `npm ci --ignore-scripts` genügt.
- Flutter klonen dauert etwa 1 Minute, `flutter analyze` 17 s, `flutter test` 35 s. npm ist erreichbar.
