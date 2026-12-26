STATUS: IN ARBEIT

## Geänderter Auftrag der Eigentümerin (26.12.2026, 17:40), geht vor

Kein Cloudflare Access und kein Zero Trust: Beides verlangt Zahlungsdaten, die sie nicht hinterlegen will. Alles muss im Gratis-Tarif von Workers und D1 laufen.

- Stattdessen eigene Anmeldung im Worker: langer Zugangscode (mindestens 128 Bit Zufall, nie selbst wählbar), einmal je Gerät eingegeben. In D1 nur Hashes von Code und Sitzung, Sitzung als `__Host-`-Cookie mit `HttpOnly` und `Secure`.
- Ohne gültige Sitzung liefert der Worker nur eine kleine Anmeldeseite, sonst nichts.
- Codes gehören zu einer Benutzerkennung, Geräte lassen sich einzeln abmelden. Den Code erzeugt ein lokales Skript, das ihn einmal anzeigt und nur den Hash speichert.
- Kein Veröffentlichen zu Cloudflare aus GitHub Actions und keine Cloudflare-Schlüssel in GitHub. Veröffentlicht wird vom Laptop der Eigentümerin. Die CI stellt den Web-Build für `/` als Artefakt mit Prüfsumme bereit.
- Lokales Speichern, Abgleich, Datenmodell und Prüfungen bleiben wie beauftragt. Bereits zu Access Geschriebenes umstellen. Einzelheiten stehen im Auftrag der Läufe ab 18:37.
LAUF AKTIV SEIT 2026-12-26T16:37Z

# Fortschritt: Abgleich über Cloudflare
