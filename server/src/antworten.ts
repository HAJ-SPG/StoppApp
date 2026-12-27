/** Antwort der Schnittstelle. Nie zwischenspeichern. */
export function json(daten: unknown, status = 200, kopf: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(daten), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', ...kopf },
  });
}

export const fehler = (status: number, grund: string, kopf?: Record<string, string>): Response =>
  json({ fehler: grund }, status, kopf);

/** Wie in tool/pwa_bauen.dart, als Header gilt sie auch für Worker und Einbettung. */
const RICHTLINIE =
  "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'nonce-stoppapp'; " +
  "img-src 'self'; connect-src 'self'; worker-src 'self'; manifest-src 'self'; base-uri 'self'; " +
  "form-action 'none'; frame-ancestors 'none'";

/** Setzt die Sicherheitsheader auf jede Antwort. */
export function absichern(antwort: Response, cache: string): Response {
  const neu = new Response(antwort.body, antwort);
  const k = neu.headers;
  k.set('cache-control', cache);
  // Die Anmeldeseite bringt ihre eigenen, strengeren Regeln mit.
  if (!k.has('content-security-policy')) k.set('content-security-policy', RICHTLINIE);
  k.set('x-content-type-options', 'nosniff');
  k.set('x-frame-options', 'DENY');
  if (!k.has('referrer-policy')) k.set('referrer-policy', 'no-referrer');
  k.set('cross-origin-opener-policy', 'same-origin');
  k.set('cross-origin-resource-policy', 'same-origin');
  k.set('strict-transport-security', 'max-age=31536000');
  k.set('x-robots-tag', 'noindex');
  return neu;
}
