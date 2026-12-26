-- Abgleich (docs/adr/0004-abgleich-cloudflare.md). Der Server kennt die
-- Fachlogik nicht: Er nummeriert Datensätze und nimmt Änderungen nur an, wenn
-- das Gerät vom aktuellen Stand ausging.

CREATE TABLE konten (
  benutzer TEXT PRIMARY KEY,
  -- Zufallskennung des Stands. Nach einer Wiederherstellung neu setzen, dann
  -- führen alle Geräte neu zusammen.
  epoche TEXT NOT NULL,
  -- Höchste vergebene Nummer.
  nummer INTEGER NOT NULL DEFAULT 0,
  -- Sendung, mit der die Nummer entstand.
  sendung TEXT
) WITHOUT ROWID;

CREATE TABLE datensaetze (
  benutzer TEXT NOT NULL,
  art TEXT NOT NULL,
  schluessel TEXT NOT NULL,
  -- JSON, NULL = gelöscht. Die Löschmarke bleibt, damit andere Geräte davon erfahren.
  inhalt TEXT,
  nummer INTEGER NOT NULL,
  PRIMARY KEY (benutzer, art, schluessel)
) WITHOUT ROWID;

CREATE INDEX datensaetze_nummer ON datensaetze (benutzer, nummer);

-- Letzte angenommene Sendung je Gerät: Eine Wiederholung ändert nichts.
CREATE TABLE geraete (
  benutzer TEXT NOT NULL,
  geraet TEXT NOT NULL,
  sendung TEXT NOT NULL,
  nummer INTEGER NOT NULL,
  PRIMARY KEY (benutzer, geraet)
) WITHOUT ROWID;
