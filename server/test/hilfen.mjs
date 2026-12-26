import { build } from 'esbuild';
import { convertV4MiniflareOptions, Miniflare } from 'miniflare';
import { readFileSync, readdirSync } from 'node:fs';

const wurzel = new URL('..', import.meta.url);
export const HERKUNFT = 'https://stoppapp.example';

/** Baut `quelle` und startet sie mit leerer Datenbank. */
export async function starten(quelle) {
  const { outputFiles } = await build({
    stdin: { contents: quelle, resolveDir: new URL('src', wurzel).pathname, loader: 'ts' },
    bundle: true, format: 'esm', write: false,
  });
  const mf = new Miniflare(convertV4MiniflareOptions({
    modules: true, script: outputFiles[0].text, compatibilityDate: '2026-12-01',
    d1Databases: ['DB'],
    serviceBindings: { ASSETS: () => new Response('Datei der App', { headers: { etag: '"x"' } }) },
  }));
  const db = await mf.getD1Database('DB');
  const ordner = new URL('migrations/', wurzel);
  for (const datei of readdirSync(ordner).sort()) {
    const sql = readFileSync(new URL(datei, ordner), 'utf8').replace(/--.*$/gm, '');
    for (const anweisung of sql.split(';').map((s) => s.trim()).filter(Boolean)) await db.prepare(anweisung).run();
  }
  return { mf, db };
}

/** Worker, bei dem der Test im Header `x-test` sagt, wer angemeldet ist. */
export const MIT_TESTANMELDUNG = `
  import { workerMit } from './worker';
  export default workerMit(async (a) => a.headers.get('x-test'));
`;

let zaehler = 0;
export const kennung = () => (++zaehler).toString(16).padStart(32, '0');

export function geraet(mf, benutzer) {
  const kopf = { 'x-test': benutzer, 'x-stoppapp': '1', origin: HERKUNFT, 'sec-fetch-site': 'same-origin' };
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

export const ereignis = (id, name) => ({ art: 'ereignis', schluessel: `${id}`, inhalt: { name, archiviert: false } });
