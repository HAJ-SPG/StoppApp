import type { Umgebung } from './umgebung';

/**
 * Wer fragt? Liefert die Benutzerkennung aus der geprüften Anmeldung.
 *
 * Noch nicht gebaut: Das Verfahren ist offen (docs/abgleich-fortschritt.md).
 * Bis dahin ist niemand angemeldet, und der Worker liefert nichts aus.
 */
export async function benutzerVon(_anfrage: Request, _env: Umgebung): Promise<string | null> {
  return null;
}
