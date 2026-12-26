// Aufbau des Zugangscodes. Diese Datei nutzen der Worker und skripte/zugangscode.mjs.

/**
 * 23 Zeichen ohne Verwechslungsgefahr: Es fehlen 0/O,
 * 1/I/L, 2/Z, 5/S, 8/B und U/V. 23 ist eine Primzahl, deshalb erkennt das
 * Prüfzeichen jeden einzelnen Tippfehler und jeden Dreher benachbarter Zeichen.
 */
export const ZEICHEN = '34679ACDEFGHJKMNPQRTWXY';
/** 29 zufällige Zeichen sind 131 Bit, dazu ein Prüfzeichen. */
export const ZUFAELLIG = 29;

/** @param {string} zeichen */
function pruefzeichen(zeichen) {
  let summe = 0;
  // 5 hat modulo 23 die Ordnung 22: Benachbarte Stellen zählen immer verschieden.
  for (const z of zeichen) summe = (summe * 5 + ZEICHEN.indexOf(z) + 1) % ZEICHEN.length;
  return ZEICHEN[summe];
}

/** Ein neuer Code in sechs Blöcken zu je fünf Zeichen. */
export function neuerCode() {
  let zeichen = '';
  const byte = new Uint8Array(64);
  while (zeichen.length < ZUFAELLIG) {
    crypto.getRandomValues(byte);
    for (const b of byte) {
      // 230 = 10 × 23. Größere Werte verwerfen, sonst kämen manche Zeichen öfter vor.
      if (b < 230 && zeichen.length < ZUFAELLIG) zeichen += ZEICHEN[b % 23];
    }
  }
  zeichen += pruefzeichen(zeichen);
  return /** @type {string[]} */ (zeichen.match(/.{5}/g)).join('-');
}

/**
 * Die Eingabe in der Form, die gehasht wird, oder `null`, wenn sie kein Code sein kann.
 * Groß und klein, Leerzeichen und Striche aller Art sind egal.
 * @param {unknown} eingabe
 */
export function codeLesen(eingabe) {
  if (typeof eingabe !== 'string' || eingabe.length > 200) return null;
  const zeichen = eingabe.replace(/[\s\p{Pd}\u2212_.]/gu, '').toUpperCase();
  if (zeichen.length !== ZUFAELLIG + 1) return null;
  for (const z of zeichen) if (!ZEICHEN.includes(z)) return null;
  return pruefzeichen(zeichen.slice(0, -1)) === zeichen.at(-1) ? zeichen : null;
}

/**
 * SHA-256 als Hex. Der Zweck trennt Codes und Sitzungen voneinander. Langsames
 * Hashing brächte bei mindestens 128 Bit Zufall nichts (ADR 0004).
 * @param {'code' | 'sitzung'} zweck
 * @param {string} geheimnis
 */
export async function hash(zweck, geheimnis) {
  const summe = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`stoppapp-${zweck}:${geheimnis}`));
  return Array.from(new Uint8Array(summe), (b) => b.toString(16).padStart(2, '0')).join('');
}
