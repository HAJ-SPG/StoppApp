import { anmeldeseite } from './anmeldeseite';
import { fehler, json } from './antworten';
import { koerper, objekt } from './eingabe';
import type { Umgebung } from './umgebung';
import { codeLesen, hash } from './zugangscode.js';

const COOKIE = '__Host-stoppapp';
const TAG = 24 * 60 * 60 * 1000;
/** Ein Jahr ab der letzten Benutzung. */
const LAUFZEIT = 365 * TAG;
/** So oft wird „zuletzt benutzt“ höchstens geschrieben. */
const AUFFRISCHEN = 60 * 60 * 1000;
const NAME_ZEICHEN = 40;

export interface Sitzung {
  benutzer: string;
  kennung: string;
  /** Gesetzt, wenn das Cookie gerade verlängert wurde. */
  cookie?: string;
}

const cookie = (token: string, ms: number) =>
  `${COOKIE}=${token}; Path=/; Max-Age=${ms / 1000}; HttpOnly; Secure; SameSite=Lax`;
export const COOKIE_WEG = cookie('', 0);

function zufall(bytes: number): string {
  const b = crypto.getRandomValues(new Uint8Array(bytes));
  return Array.from(b, (x) => x.toString(16).padStart(2, '0')).join('');
}

/** Token aus dem Cookie. Was keines sein kann, erreicht die Datenbank nie. */
const tokenVon = (anfrage: Request): string | undefined =>
  /(?:^|;\s*)__Host-stoppapp=([0-9a-f]{64})(?:;|$)/.exec(anfrage.headers.get('cookie') ?? '')?.[1];

/** Wer fragt? `null` ohne gültige Sitzung. */
export async function sitzungVon(anfrage: Request, env: Umgebung): Promise<Sitzung | null> {
  const token = tokenVon(anfrage);
  if (!token) return null;
  const h = await hash('sitzung', token);
  const jetzt = Date.now();
  const s = await env.DB.prepare(
    'SELECT benutzer, kennung, zuletzt FROM sitzungen WHERE hash = ?1 AND laeuft_ab > ?2',
  ).bind(h, jetzt).first<{ benutzer: string; kennung: string; zuletzt: number }>();
  if (!s) return null;
  const { benutzer, kennung } = s;
  if (jetzt - s.zuletzt < AUFFRISCHEN) return { benutzer, kennung };
  try {
    await env.DB.prepare('UPDATE sitzungen SET zuletzt = ?2, laeuft_ab = ?3 WHERE hash = ?1')
      .bind(h, jetzt, jetzt + LAUFZEIT).run();
  } catch {
    // Zum Beispiel Schreibgrenze erreicht: Die Sitzung gilt trotzdem, verlängert wird später.
    return { benutzer, kennung };
  }
  return { benutzer, kennung, cookie: cookie(token, LAUFZEIT) };
}

/** Grob erkannter Name, falls man selbst keinen vergibt. */
function geraetename(anfrage: Request): string {
  const ua = anfrage.headers.get('user-agent') ?? '';
  const geraet = [['iPhone', 'iPhone'], ['iPad', 'iPad'], ['Android', 'Android'], ['Windows', 'Windows'],
    ['Macintosh', 'Mac'], ['CrOS', 'Chromebook'], ['Linux', 'Linux']].find(([t]) => ua.includes(t!))?.[1] ?? 'Gerät';
  const browser = [['Edg', 'Edge'], ['Firefox', 'Firefox'], ['FxiOS', 'Firefox'], ['SamsungBrowser', 'Samsung Internet'],
    ['CriOS', 'Chrome'], ['Chrome', 'Chrome'], ['Safari', 'Safari']].find(([t]) => ua.includes(t!))?.[1];
  return browser ? `${geraet}, ${browser}` : geraet;
}

/** Ein Anschluss zählt als einer: Bei IPv6 gehört ihm das ganze /64-Netz. */
export function anschluss(ip: string): string {
  if (!ip.includes(':')) return ip;
  const [vorn = '', hinten] = ip.split('::');
  const a = vorn.split(':').filter(Boolean);
  const b = (hinten ?? '').split(':').filter(Boolean);
  const alle = hinten === undefined ? a : [...a, ...Array(Math.max(0, 8 - a.length - b.length)).fill('0'), ...b];
  return alle.slice(0, 4).map((x) => x.replace(/^0+(?=.)/, '').toLowerCase()).join(':');
}

/** Nimmt das Formular der Anmeldeseite an. Die Herkunft ist schon geprüft. */
export async function anmelden(anfrage: Request, env: Umgebung): Promise<Response> {
  // Je Anschluss, nie für alle zusammen: Sonst könnten Fremde die Anmeldung für alle sperren.
  const ip = anfrage.headers.get('cf-connecting-ip');
  if (env.DROSSEL && ip && !(await env.DROSSEL.limit({ key: anschluss(ip) })).success) {
    return anmeldeseite(429, { meldung: 'Zu viele Versuche. Warte eine Minute und versuche es dann noch einmal.', zurueck: true });
  }
  let name = '';
  let zurueck = false;
  const falsch = () =>
    anmeldeseite(403, { meldung: 'Der Zugangscode stimmt nicht. Prüfe, ob du dich vertippt hast.', zurueck, name });
  if (!/^application\/x-www-form-urlencoded\s*(;|$)/i.test(anfrage.headers.get('content-type') ?? '')) return falsch();
  const roh = await koerper(anfrage, 4096);
  if (roh === null) return falsch();
  const felder = new URLSearchParams(roh);
  // Ohne Steuerzeichen und ohne Zeichen, die die Schreibrichtung umkehren.
  name = [...(felder.get('geraet') ?? '').replace(/[\p{Cc}\s\u202a-\u202e\u2066-\u2069]+/gu, ' ').trim()].slice(0, NAME_ZEICHEN).join('');
  zurueck = felder.has('zurueck');
  const code = codeLesen(felder.get('code'));
  if (code === null) return falsch();
  const token = zufall(32);
  const jetzt = Date.now();
  // In einer Anweisung, damit ein gerade ersetzter Code keine Sitzung mehr ergibt.
  const { meta } = await env.DB.prepare(
    'INSERT INTO sitzungen (hash, benutzer, kennung, name, angelegt, zuletzt, laeuft_ab) ' +
      'SELECT ?1, benutzer, ?2, ?3, ?4, ?4, ?5 FROM zugangscodes WHERE hash = ?6',
  ).bind(await hash('sitzung', token), zufall(16), name || geraetename(anfrage),
    jetzt, jetzt + LAUFZEIT, await hash('code', code)).run();
  if (meta.changes === 0) return falsch();
  // Aufräumen: die Sitzung, die dieses Gerät vorher hatte, und abgelaufene.
  const vorher = tokenVon(anfrage);
  await env.DB.prepare('DELETE FROM sitzungen WHERE hash = ?1 OR laeuft_ab <= ?2')
    .bind(vorher ? await hash('sitzung', vorher) : '', jetzt).run().catch(() => {});
  return new Response(null, { status: 303, headers: { location: '/', 'set-cookie': cookie(token, LAUFZEIT) } });
}

/** Angemeldete Geräte des Benutzers, zuletzt benutzte zuerst. */
export async function geraete(sitzung: Sitzung, env: Umgebung): Promise<Response> {
  const { results } = await env.DB.prepare(
    'SELECT kennung, name, angelegt, zuletzt FROM sitzungen WHERE benutzer = ?1 AND laeuft_ab > ?2 ORDER BY zuletzt DESC LIMIT 100',
  ).bind(sitzung.benutzer, Date.now()).all<{ kennung: string; name: string; angelegt: number; zuletzt: number }>();
  return json({ geraete: results.map((g) => ({ ...g, dieses: g.kennung === sitzung.kennung })) });
}

/** Beendet eine Sitzung (`{"kennung": …}`) oder alle (`{"alle": true}`) des Benutzers. */
export async function abmelden(anfrage: Request, sitzung: Sitzung, env: Umgebung): Promise<Response> {
  let d: unknown;
  try {
    d = JSON.parse((await koerper(anfrage, 1024)) ?? '');
  } catch {
    return fehler(400, 'ungueltig');
  }
  if (!objekt(d)) return fehler(400, 'ungueltig');
  if (d.alle === true) {
    await env.DB.prepare('DELETE FROM sitzungen WHERE benutzer = ?1').bind(sitzung.benutzer).run();
    return json({ abgemeldet: true }, 200, { 'set-cookie': COOKIE_WEG });
  }
  if (typeof d.kennung !== 'string' || !/^[0-9a-f]{32}$/.test(d.kennung)) return fehler(400, 'ungueltig');
  await env.DB.prepare('DELETE FROM sitzungen WHERE benutzer = ?1 AND kennung = ?2')
    .bind(sitzung.benutzer, d.kennung).run();
  const dieses = d.kennung === sitzung.kennung;
  return json({ abgemeldet: dieses }, 200, dieses ? { 'set-cookie': COOKIE_WEG } : {});
}
