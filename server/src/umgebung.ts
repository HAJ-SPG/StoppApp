export interface Umgebung {
  DB: D1Database;
  ASSETS: Fetcher;
  /** Drossel für Anmeldeversuche. Fehlt sie, bleibt die Anmeldung trotzdem sicher (ADR 0004). */
  DROSSEL?: RateLimit;
}
