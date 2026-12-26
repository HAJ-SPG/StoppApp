-- Zählt die Änderungen je Datensatz (docs/adr/0004-abgleich-cloudflare.md). Der Server
-- bewahrt die Zahl nur auf. Nach einem Zurücksetzen erkennen die Geräte daran, wer von
-- einem Datensatz den neueren Stand hat.
ALTER TABLE datensaetze ADD COLUMN fassung INTEGER NOT NULL DEFAULT 1;
