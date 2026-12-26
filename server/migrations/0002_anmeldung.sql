-- Anmeldung (docs/adr/0004-abgleich-cloudflare.md). Hier stehen nur Hashes:
-- Aus der Datenbank lassen sich weder Code noch Sitzung gewinnen.

-- Ein Code je Benutzer. Ersetzen überschreibt, der alte gilt sofort nicht mehr.
CREATE TABLE zugangscodes (
  benutzer TEXT PRIMARY KEY,
  hash TEXT NOT NULL UNIQUE,
  angelegt INTEGER NOT NULL
) WITHOUT ROWID;

-- Angemeldete Geräte. Zeiten in Millisekunden seit 1970.
CREATE TABLE sitzungen (
  hash TEXT PRIMARY KEY,
  benutzer TEXT NOT NULL,
  -- Zum Abmelden aus der Geräteliste. Damit kann man sich nicht anmelden.
  kennung TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  angelegt INTEGER NOT NULL,
  zuletzt INTEGER NOT NULL,
  laeuft_ab INTEGER NOT NULL
) WITHOUT ROWID;

CREATE INDEX sitzungen_benutzer ON sitzungen (benutzer);
