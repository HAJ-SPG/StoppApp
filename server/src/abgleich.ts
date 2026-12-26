import { fehler, json } from './antworten';
import type { Umgebung } from './umgebung';

/** Fassung des Protokolls. Die App schickt ihre mit. */
export const FASSUNG = '1';
const HOECHSTENS_BYTES = 512 * 1024;
const SAETZE_JE_SENDUNG = 400;
const SAETZE_JE_SEITE = 1000;
const INHALT_ZEICHEN = 64 * 1024;

const ID = /^[1-9]\d{0,15}$/;
const TAG = /^\d{4}-\d{2}-\d{2}$/;
const KENNUNG = /^[0-9a-f]{32}$/;
const SCHLUESSEL: Record<string, RegExp> = {
  einstellung: /^tageswechsel$/,
  ereignis: ID,
  kette: ID,
  wochenregel: /^[1-7]$/,
  tagesausnahme: TAG,
  tageslauf: TAG,
  messung: ID,
};

type Pruefung = (x: unknown) => boolean;
const zahl = (von: number, bis: number): Pruefung => (x) =>
  typeof x === 'number' && Number.isSafeInteger(x) && x >= von && x <= bis;
const G = Number.MAX_SAFE_INTEGER;
const id = zahl(1, G);
const zeit = zahl(0, 32503680000000);
const text: Pruefung = (x) => typeof x === 'string' && x.length > 0 && x.length <= 1000;
const oderNull = (p: Pruefung): Pruefung => (x) => x === null || p(x);
const liste = (p: Pruefung): Pruefung => (x) => Array.isArray(x) && x.every(p);

/** Erlaubte Felder je Art, alle müssen da sein. */
const FELDER: Record<string, Record<string, Pruefung>> = {
  einstellung: { wert: zahl(0, 360) },
  ereignis: { name: text, archiviert: (x) => typeof x === 'boolean' },
  kette: { name: text, farbe: zahl(0, 5), sortierung: zahl(-G, G), schritte: liste(id) },
  wochenregel: { wert: id },
  tagesausnahme: { kette: oderNull(id) },
  tageslauf: {
    kette: oderNull(id),
    ketteName: text,
    schritte: liste(id),
    naechster: oderNull(zahl(-1, G)),
    uebersprungen: liste(zahl(0, G)),
  },
  messung: {
    ereignis: id,
    start: zeit,
    stopp: oderNull(zeit),
    tag: (x) => typeof x === 'string' && TAG.test(x),
    ketteName: oderNull(text),
    schritt: oderNull(zahl(0, G)),
  },
};

const objekt = (x: unknown): x is Record<string, unknown> =>
  typeof x === 'object' && x !== null && !Array.isArray(x);

/** Zeile für die Datenbank oder `null`, wenn der Datensatz nicht stimmt. */
function zeile(satz: unknown): [string, string, string | null] | null {
  if (!objekt(satz)) return null;
  const { art, schluessel, inhalt } = satz;
  if (typeof art !== 'string' || typeof schluessel !== 'string') return null;
  if (!Object.hasOwn(SCHLUESSEL, art) || !SCHLUESSEL[art]!.test(schluessel)) return null;
  if (inhalt === null) return art === 'einstellung' ? null : [art, schluessel, null];
  if (!objekt(inhalt)) return null;
  const felder = FELDER[art]!;
  const namen = Object.keys(felder);
  if (Object.keys(inhalt).length !== namen.length) return null;
  if (!namen.every((n) => Object.hasOwn(inhalt, n) && felder[n]!(inhalt[n]))) return null;
  const { start, stopp } = inhalt;
  if (art === 'messung' && typeof stopp === 'number' && stopp <= (start as number)) return null;
  const json = JSON.stringify(inhalt);
  return json.length > INHALT_ZEICHEN ? null : [art, schluessel, json];
}

interface Konto {
  epoche: string;
  nummer: number;
}

/** Änderungen nach `seit`, höchstens eine Seite. */
export async function holen(url: URL, benutzer: string, env: Umgebung): Promise<Response> {
  const roh = url.searchParams.get('seit') ?? '';
  const seit = Number(roh);
  if (!/^\d{1,16}$/.test(roh) || !Number.isSafeInteger(seit)) return fehler(400, 'ungueltig');
  // In einem Paket, damit Nummer und Datensätze zum selben Stand gehören.
  const lesen = () =>
    env.DB.batch([
      env.DB.prepare('SELECT epoche, nummer FROM konten WHERE benutzer = ?1').bind(benutzer),
      env.DB.prepare(
        'SELECT art, schluessel, inhalt, nummer FROM datensaetze WHERE benutzer = ?1 AND nummer > ?2 ORDER BY nummer LIMIT ?3',
      ).bind(benutzer, seit, SAETZE_JE_SEITE + 1),
    ]);
  let [konten, saetze] = await lesen();
  if (konten!.results.length === 0) {
    await env.DB.prepare(
      'INSERT INTO konten (benutzer, epoche) VALUES (?1, lower(hex(randomblob(16)))) ON CONFLICT DO NOTHING',
    ).bind(benutzer).run();
    [konten, saetze] = await lesen();
  }
  const konto = konten!.results[0] as unknown as Konto;
  const zeilen = saetze!.results as { art: string; schluessel: string; inhalt: string | null; nummer: number }[];
  const mehr = zeilen.length > SAETZE_JE_SEITE;
  if (mehr) zeilen.pop();
  // Der Inhalt liegt schon als geprüftes JSON vor. Zusammensetzen spart Rechenzeit.
  const teile = zeilen.map(
    (z) => `{"art":"${z.art}","schluessel":"${z.schluessel}","inhalt":${z.inhalt ?? 'null'}}`,
  );
  const kopf = JSON.stringify({
    konto: benutzer,
    epoche: konto.epoche,
    nummer: mehr ? zeilen[zeilen.length - 1]!.nummer : konto.nummer,
    mehr,
    zeit: Date.now(),
  });
  return new Response(`${kopf.slice(0, -1)},"saetze":[${teile.join(',')}]}`, {
    headers: { 'content-type': 'application/json; charset=utf-8' },
  });
}

/** Liest höchstens [HOECHSTENS_BYTES], egal was `content-length` behauptet. */
async function koerper(anfrage: Request): Promise<string | null> {
  if (Number(anfrage.headers.get('content-length') ?? 0) > HOECHSTENS_BYTES) return null;
  if (!anfrage.body) return '';
  const leser = anfrage.body.getReader();
  const teile: Uint8Array[] = [];
  let summe = 0;
  for (;;) {
    const { done, value } = await leser.read();
    if (done) break;
    summe += value.byteLength;
    if (summe > HOECHSTENS_BYTES) {
      await leser.cancel();
      return null;
    }
    teile.push(value);
  }
  const alles = new Uint8Array(summe);
  let i = 0;
  for (const t of teile) {
    alles.set(t, i);
    i += t.byteLength;
  }
  return new TextDecoder().decode(alles);
}

/** Nimmt eine Sendung an, wenn das Gerät vom aktuellen Stand ausging. */
export async function senden(anfrage: Request, benutzer: string, env: Umgebung): Promise<Response> {
  const roh = await koerper(anfrage);
  if (roh === null) return fehler(413, 'zu_gross');
  let d: unknown;
  try {
    d = JSON.parse(roh);
  } catch {
    return fehler(400, 'ungueltig');
  }
  if (!objekt(d)) return fehler(400, 'ungueltig');
  const { konto, geraet, epoche, nummer, kennung, saetze } = d;
  // Das Konto kommt aus der Anmeldung. Die Angabe der App ist nur ein Vergleich:
  // Hat sich inzwischen jemand anderes angemeldet, darf nichts vermischt werden.
  if (konto !== benutzer) return fehler(409, 'konto');
  if (
    typeof geraet !== 'string' || !KENNUNG.test(geraet) ||
    typeof kennung !== 'string' || !KENNUNG.test(kennung) ||
    typeof epoche !== 'string' || !KENNUNG.test(epoche) ||
    !zahl(0, G)(nummer) ||
    !Array.isArray(saetze) || saetze.length === 0 || saetze.length > SAETZE_JE_SENDUNG
  ) {
    return fehler(400, 'ungueltig');
  }
  const zeilen: [string, string, string | null][] = [];
  const gesehen = new Set<string>();
  for (const s of saetze) {
    const z = zeile(s);
    if (z === null || gesehen.has(`${z[0]}:${z[1]}`)) return fehler(400, 'ungueltig');
    gesehen.add(`${z[0]}:${z[1]}`);
    zeilen.push(z);
  }
  const basis = nummer as number;
  const neu = basis + zeilen.length;

  // Ein Paket ist eine Transaktion. Nur wenn die erste Anweisung den Stand
  // weiterzählt, schreiben auch die anderen.
  const angenommen =
    'EXISTS (SELECT 1 FROM konten WHERE benutzer = ?1 AND epoche = ?2 AND nummer = ?3 AND sendung = ?4)';
  const ergebnis = await env.DB.batch([
    env.DB.prepare(
      'UPDATE konten SET nummer = ?3, sendung = ?4 WHERE benutzer = ?1 AND epoche = ?2 AND nummer = ?5 ' +
        'AND NOT EXISTS (SELECT 1 FROM geraete WHERE benutzer = ?1 AND geraet = ?6 AND sendung = ?4)',
    ).bind(benutzer, epoche, neu, kennung, basis, geraet),
    env.DB.prepare(
      'INSERT INTO datensaetze (benutzer, art, schluessel, inhalt, nummer) ' +
        "SELECT ?1, value ->> 0, value ->> 1, value ->> 2, ?5 + key + 1 FROM json_each(?6) " +
        `WHERE ${angenommen} ` +
        'ON CONFLICT (benutzer, art, schluessel) DO UPDATE SET inhalt = excluded.inhalt, nummer = excluded.nummer',
    ).bind(benutzer, epoche, neu, kennung, basis, JSON.stringify(zeilen)),
    env.DB.prepare(
      `INSERT INTO geraete (benutzer, geraet, sendung, nummer) SELECT ?1, ?5, ?4, ?3 WHERE ${angenommen} ` +
        'ON CONFLICT (benutzer, geraet) DO UPDATE SET sendung = excluded.sendung, nummer = excluded.nummer',
    ).bind(benutzer, epoche, neu, kennung, geraet),
    env.DB.prepare(
      'SELECT g.nummer FROM geraete g JOIN konten k ON k.benutzer = g.benutzer ' +
        'WHERE g.benutzer = ?1 AND g.geraet = ?2 AND g.sendung = ?3 AND k.epoche = ?4',
    ).bind(benutzer, geraet, kennung, epoche),
  ]);
  const zeileGeraet = ergebnis[3]!.results[0] as { nummer: number } | undefined;
  return zeileGeraet ? json({ nummer: zeileGeraet.nummer }) : fehler(409, 'stand');
}
