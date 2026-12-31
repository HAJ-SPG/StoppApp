// Einfacher statischer Server wie bei üblichem Hosting: Unterverzeichnis, keine
// besonderen Header (kein COOP/COEP).
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';

const arten = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2',
};

export function serverStarten({ ordner, basis, port = 0 }) {
  // verzoegern: Dateiname → Millisekunden, für langsame Downloads.
  const zustand = { ordner, anfragen: [], verzoegern: {} };
  const server = http.createServer(async (q, a) => {
    const pfad = decodeURIComponent(new URL(q.url, 'http://x').pathname);
    zustand.anfragen.push(pfad);
    if (!pfad.startsWith(basis)) { a.writeHead(404).end(); return; }
    let datei = path.join(zustand.ordner, pfad.slice(basis.length));
    if (!datei.startsWith(path.resolve(zustand.ordner))) { a.writeHead(403).end(); return; }
    if (fs.existsSync(datei) && fs.statSync(datei).isDirectory()) datei = path.join(datei, 'index.html');
    const warten = zustand.verzoegern[path.basename(datei)];
    if (warten) await new Promise((f) => setTimeout(f, warten));
    if (!fs.existsSync(datei)) { a.writeHead(404).end('nicht gefunden'); return; }
    a.writeHead(200, {
      'content-type': arten[path.extname(datei)] ?? 'application/octet-stream',
      'cache-control': 'max-age=600',
    });
    fs.createReadStream(datei).pipe(a);
  });
  return new Promise((fertig) => server.listen(port, '127.0.0.1', () => {
    zustand.url = `http://127.0.0.1:${server.address().port}${basis}`;
    zustand.schliessen = () => new Promise((f) => { server.closeAllConnections(); server.close(f); });
    fertig(zustand);
  }));
}

if (process.argv[1]?.endsWith('server.mjs')) {
  const [ordner = 'build/web', basis = '/StoppApp/', port = '8080'] = process.argv.slice(2);
  const s = await serverStarten({ ordner: path.resolve(ordner), basis, port: Number(port) });
  console.log(s.url);
}
