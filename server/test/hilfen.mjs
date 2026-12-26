import { build } from 'esbuild';
import { convertV4MiniflareOptions, Miniflare } from 'miniflare';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { hash } from '../src/zugangscode.js';

const wurzel = new URL('..', import.meta.url);
export const HERKUNFT = 'https://stoppapp.example';

/** Startet den Worker mit leerer Datenbank. Angemeldet sind A und B, siehe [geraet]. */
export async function starten({ drossel = 1000 } = {}) {
  const { outputFiles } = await build({
    entryPoints: [fileURLToPath(new URL('src/index.ts', wurzel))], bundle: true, format: 'esm', write: false,
  });
  const mf = new Miniflare(convertV4MiniflareOptions({
    modules: true, script: outputFiles[0].text, compatibilityDate: '2026-12-01',
    d1Databases: ['DB'],
    ratelimits: { DROSSEL: { namespace_id: '1001', simple: { limit: drossel, period: 60 } } },
    serviceBindings: { ASSETS: () => new Response('Datei der App', { headers: { etag: '"x"' } }) },
  }));
  const db = await mf.getD1Database('DB');
  const ordner = new URL('migrations/', wurzel);
  for (const datei of readdirSync(ordner).sort()) {
    const sql = readFileSync(new URL(datei, ordner), 'utf8').replace(/--.*$/gm, '');
    for (const anweisung of sql.split(';').map((s) => s.trim()).filter(Boolean)) await db.prepare(anweisung).run();
  }
  for (const benutzer of [A, B]) await sitzungAnlegen(db, benutzer, token(benutzer));
  return { mf, db };
}

export const A = 'anna', B = 'bert';
export const token = (benutzer) => Buffer.from(benutzer).toString('hex').padEnd(64, '0');
export const mitCookie = (t) => `__Host-stoppapp=${t}`;
export async function sitzungAnlegen(db, benutzer, t, { zuletzt = Date.now(), ablauf = Date.now() + 1e9 } = {}) {
  await db.prepare('INSERT INTO sitzungen VALUES (?, ?, ?, ?, ?, ?, ?)')
    .bind(await hash('sitzung', t), benutzer, kennung(), `Gerät von ${benutzer}`, zuletzt, zuletzt, ablauf).run();
}

let zaehler = 0;
export const kennung = () => (++zaehler).toString(16).padStart(32, '0');

export function geraet(mf, benutzer) {
  const kopf = { cookie: mitCookie(token(benutzer)), 'x-stoppapp': '1', origin: HERKUNFT, 'sec-fetch-site': 'same-origin' };
  const ich = kennung();
  return {
    ich,
    anfrage: (pfad, o = {}) => mf.dispatchFetch(HERKUNFT + pfad, { ...o, headers: { ...kopf, ...o.headers } }),
    async holen(seit = 0) {
      return (await this.anfrage(`/api/abgleich?seit=${seit}`)).json();
    },
    senden(inhalt, o = {}) {
      const text = JSON.stringify({ konto: benutzer, geraet: ich, kennung: kennung(), ...inhalt });
      return this.anfrage('/api/abgleich', {
        method: 'POST', body: text, ...o, headers: { 'content-type': 'application/json', ...o.headers },
      });
    },
  };
}

export const ereignis = (id, name) => ({ art: 'ereignis', schluessel: `${id}`, inhalt: { name, archiviert: false }, fassung: 1 });
