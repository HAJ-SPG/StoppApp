// Ruft wrangler mit der echten Kennung der Datenbank auf (docs/cloudflare-einrichtung.md):
//   node skripte/cloudflare.mjs d1 migrations apply stoppapp-db --remote
//   node skripte/cloudflare.mjs deploy
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { Abbruch, ausfuehren, SERVER, wrangler } from './wrangler.mjs';

const argumente = process.argv.slice(2);
await ausfuehren(() => {
  if (argumente.length === 0) throw new Abbruch('Aufruf: node skripte/cloudflare.mjs <Befehl für wrangler>');
  if (argumente[0] === 'deploy') {
    const seite = path.join(SERVER, '..', 'build', 'web', 'index.html');
    if (!existsSync(seite)) throw new Abbruch('In build/web liegt keine fertige App.');
    const fassung = path.join(path.dirname(seite), 'js', 'fassung.js');
    if (!existsSync(fassung) || !readFileSync(fassung, 'utf8').includes('MIT_ABGLEICH = true')) {
      throw new Abbruch('In build/web liegt eine Fassung ohne Abgleich. Vorher: node tool/pwa_bauen.mjs --abgleich');
    }
  }
  wrangler(argumente);
});
