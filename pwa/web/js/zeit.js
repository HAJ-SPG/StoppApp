// Zeiten sind Millisekunden seit 1970 (UTC), Tage Texte „YYYY-MM-DD“ im Sinne des Tageswechsels.

export const MIN = 60000;
export const STANDARD_TAGESWECHSEL = 240;
export const WOCHENTAG_KURZ = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
export const WOCHENTAG_LANG = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];

const zwei = (n) => String(n).padStart(2, '0');
const utc = (tag) => new Date(`${tag}T00:00:00Z`);
const ausUtc = (d) => `${String(d.getUTCFullYear()).padStart(4, '0')}-${zwei(d.getUTCMonth() + 1)}-${zwei(d.getUTCDate())}`;

/** Der Kalendertag eines Zeitpunkts in Ortszeit, ohne Tageswechsel. */
export function datumVon(ms) {
  const d = new Date(ms);
  return `${String(d.getFullYear()).padStart(4, '0')}-${zwei(d.getMonth() + 1)}-${zwei(d.getDate())}`;
}
export const istTag = (s) =>
  typeof s === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s) && !Number.isNaN(utc(s).getTime()) && ausUtc(utc(s)) === s;

export function plusTage(tag, n) {
  const d = utc(tag);
  d.setUTCDate(d.getUTCDate() + n);
  return ausUtc(d);
}
/** 1 = Montag … 7 = Sonntag. */
export const wochentag = (tag) => utc(tag).getUTCDay() || 7;
export const tageZwischen = (von, bis) => Math.round((utc(bis) - utc(von)) / 86400000);
export const teile = (tag) => tag.split('-').map(Number);

/** Ortszeit eines Tages, `minuten` nach Mitternacht. */
function ortszeit(tag, stunde, minute = 0) {
  const [j, m, t] = teile(tag);
  return new Date(j, m - 1, t, stunde, minute).getTime();
}
export const tagesBeginn = (tag, tageswechsel) => ortszeit(tag, 0, tageswechsel);
export const tagesEnde = (tag, tageswechsel) => tagesBeginn(plusTage(tag, 1), tageswechsel);

/** Der Tag, zu dem ein Zeitpunkt gehört. */
export function tagFuer(ms, tageswechsel) {
  const t = datumVon(ms);
  // Vergleich der Zeitpunkte, nicht der Uhrzeit: Am Ende der Sommerzeit gibt es die Stunde ab 02:00 doppelt.
  return ms < tagesBeginn(t, tageswechsel) ? plusTage(t, -1) : t;
}

/** Eine Uhrzeit innerhalb eines Tages. Vor dem Tageswechsel gehört sie zum folgenden Kalendertag. */
export const uhrzeitImTag = (tag, stunde, minute, tageswechsel) =>
  ortszeit(stunde * 60 + minute < tageswechsel ? plusTage(tag, 1) : tag, stunde, minute);

const naechste = (liste, ziel) => liste.reduce((x, y) => (Math.abs(y - ziel) < Math.abs(x - ziel) ? y : x));

/** Am Ende der Sommerzeit gibt es Uhrzeiten doppelt. Es zählt der Zeitpunkt, der näher an `bisher` liegt. */
function naehere(zeit, bisher) {
  const gleich = (a) => {
    const x = new Date(a), y = new Date(zeit);
    return x.getHours() === y.getHours() && x.getMinutes() === y.getMinutes();
  };
  return naechste([zeit, ...[zeit - 60 * MIN, zeit + 60 * MIN].filter(gleich)], bisher);
}

/** Neue Uhrzeit für einen Zeitpunkt einer Messung. Liegt er außerhalb des Tages, zählt das nächstgelegene Datum. */
export function uhrzeitBearbeiten(tag, stunde, minute, tageswechsel, bisher = null) {
  const normal = uhrzeitImTag(tag, stunde, minute, tageswechsel);
  if (bisher === null) return normal;
  if (bisher >= tagesBeginn(tag, tageswechsel) && bisher < tagesEnde(tag, tageswechsel)) return naehere(normal, bisher);
  const datum = datumVon(bisher);
  return naechste([-1, 0, 1].map((d) => naehere(ortszeit(plusTage(datum, d), stunde, minute), bisher)), bisher);
}

// ---------------------------------------------------------------- Anzeige

/** Unter 10 Min `m:ss Min`, unter 60 Min `n Min`, sonst `h h mm`. */
export function dauerText(ms) {
  const s = Math.floor(Math.max(0, ms) / 1000);
  if (s < 600) return `${Math.floor(s / 60)}:${zwei(s % 60)} Min`;
  const m = Math.floor(s / 60);
  return m < 60 ? `${m} Min` : `${Math.floor(m / 60)} h ${zwei(m % 60)}`;
}
/** Live-Zeit, z. B. `12:05` oder `1:02:05`. */
export function laufzeitText(ms) {
  const s = Math.floor(Math.max(0, ms) / 1000);
  const h = Math.floor(s / 3600);
  return `${h > 0 ? `${h}:` : ''}${zwei(Math.floor(s / 60) % 60)}:${zwei(s % 60)}`;
}
export function uhrzeitText(ms) {
  const d = new Date(ms);
  return `${zwei(d.getHours())}:${zwei(d.getMinutes())}`;
}
/** Minuten nach Mitternacht als `HH:MM`. */
export const minutenText = (m) => `${zwei(Math.floor(m / 60))}:${zwei(m % 60)}`;

const format = (o) => {
  const f = new Intl.DateTimeFormat('de-AT', { ...o, timeZone: 'UTC' });
  return (tag) => f.format(utc(tag));
};
export const datumKopf = format({ weekday: 'short', day: 'numeric', month: 'long' });
const MONAT_KURZ = ['Jan.', 'Feb.', 'März', 'April', 'Mai', 'Juni', 'Juli', 'Aug.', 'Sep.', 'Okt.', 'Nov.', 'Dez.'];
/** Für schmale Bildschirme: „Do., 31. Dez.“ */
export const datumSchmal = (tag) => { const [, m, t] = teile(tag); return `${WOCHENTAG_KURZ[wochentag(tag) - 1]}., ${t}. ${MONAT_KURZ[m - 1]}`; };
export const datumLang = format({ weekday: 'long', day: 'numeric', month: 'long' });
export const monatJahr = format({ month: 'long', year: 'numeric' });
export const datumKurz = (tag) => { const [, m, t] = teile(tag); return `${t}. ${m}.`; };
export const datumVoll = (tag) => `${datumKurz(tag)} ${teile(tag)[0]}`;
