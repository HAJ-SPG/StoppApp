// Ruft das mitgelieferte wrangler auf, unter Windows, Mac und Linux gleich:
// ohne Shell, damit nichts maskiert werden muss.
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const SERVER = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const DATENBANK = 'stoppapp-db';
const PLATZHALTER = '00000000-0000-0000-0000-000000000000';
const VORLAGE = path.join(SERVER, 'wrangler.jsonc');
const FERTIG = path.join(SERVER, 'wrangler.lokal.jsonc');
const KENNUNG = path.join(SERVER, 'datenbank-id.txt');

export class Abbruch extends Error {}

/** Schreibt die Einstellungen mit der echten Kennung der Datenbank. Diese Datei wird nie eingecheckt. */
function einstellungen() {
  const roh = process.env.STOPPAPP_DATENBANK_ID
    // PowerShell 5 schreibt mit „>“ UTF-16 samt Kennzeichen am Anfang.
    ?? (existsSync(KENNUNG) ? readFileSync(KENNUNG).toString('latin1').replace(/[^0-9a-fA-F-]/g, '') : '');
  const id = roh.trim().toLowerCase();
  if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(id) || id === PLATZHALTER) {
    throw new Abbruch('Die Kennung der Datenbank fehlt oder stimmt nicht.\n' +
      'Schreibe sie in die Datei server/datenbank-id.txt oder setze STOPPAPP_DATENBANK_ID.\n' +
      `Du findest sie in der Zeile „${DATENBANK}“ mit: npx wrangler d1 list`);
  }
  writeFileSync(FERTIG, readFileSync(VORLAGE, 'utf8').replace(PLATZHALTER, id));
  return FERTIG;
}

/**
 * @param {string[]} argumente
 * @param {{ lokal?: boolean, ablage?: string, still?: boolean }} o `still`: Ausgabe nur bei Fehlern zeigen.
 */
export function wrangler(argumente, { lokal = false, ablage, still = false } = {}) {
  const programm = path.join(SERVER, 'node_modules', 'wrangler', 'bin', 'wrangler.js');
  if (!existsSync(programm)) throw new Abbruch('Zuerst im Ordner server „npm ci“ ausführen.');
  const alle = [programm, ...argumente, '--config', lokal ? VORLAGE : einstellungen()];
  if (ablage) alle.push('--persist-to', path.resolve(ablage));
  const e = spawnSync(process.execPath, alle, {
    cwd: SERVER,
    stdio: still ? ['inherit', 'pipe', 'pipe'] : 'inherit',
    encoding: 'utf8',
    env: { ...process.env, WRANGLER_SEND_METRICS: 'false' },
  });
  if (e.status !== 0) {
    if (still) process.stderr.write(`${e.stdout ?? ''}${e.stderr ?? ''}\n`);
    throw new Abbruch('wrangler hat einen Fehler gemeldet, siehe oben.');
  }
  return e.stdout ?? '';
}

/** Führt [f] aus und beendet das Programm bei einem erwarteten Fehler mit einer lesbaren Meldung. */
export async function ausfuehren(f) {
  try {
    await f();
  } catch (e) {
    if (!(e instanceof Abbruch)) throw e;
    console.error(e.message);
    process.exitCode = 1;
  }
}
