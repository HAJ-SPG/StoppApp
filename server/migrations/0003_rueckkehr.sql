-- Nach einem Zurücksetzen (docs/adr/0004-abgleich-cloudflare.md): Alles, was in der
-- alten Epoche bis zu dieser Nummer galt, ist wieder da. Ein Gerät, das nicht weiter
-- war, gleicht deshalb normal ab, statt Neueres mit seinem alten Stand zu überschreiben.
ALTER TABLE konten ADD COLUMN zurueck_epoche TEXT;
ALTER TABLE konten ADD COLUMN zurueck_nummer INTEGER;
