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
    if (!readFileSync(seite, 'utf8').includes('<base href="/">')) {
      throw new Abbruch('In build/web liegt die Fassung für GitHub Pages, nicht die für Cloudflare.');
    }
    // Diese Adresse kommt nur in der Fassung mit Abgleich vor.
    if (!readFileSync(path.join(path.dirname(seite), 'main.dart.js'), 'utf8').includes('api/abmelden')) {
      throw new Abbruch('In build/web liegt eine Fassung ohne Abgleich.');
    }
  }
  wrangler(argumente);
});
