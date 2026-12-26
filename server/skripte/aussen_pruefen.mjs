// Prüft von außen, dass ohne Anmeldung nichts herauskommt:
//   node skripte/aussen_pruefen.mjs https://stoppapp.DEIN-NAME.workers.dev
const eingabe = process.argv[2];
if (!eingabe || !URL.canParse(eingabe)) {
  console.error('Aufruf: node skripte/aussen_pruefen.mjs <Adresse der App>');
  process.exit(2);
}
const adresse = new URL(eingabe).origin;
try {
  await fetch(adresse, { redirect: 'manual' });
} catch {
  console.error(`${adresse} ist nicht erreichbar. Stimmt die Adresse? Direkt nach dem Veröffentlichen eine Minute warten.`);
  process.exit(1);
}
let fehler = 0;
const pruefen = (ok, was) => {
  console.log(`${ok ? 'ok    ' : 'FEHLER'}  ${was}`);
  if (!ok) fehler++;
};
const holen = (pfad, o = {}) => fetch(adresse + pfad, { redirect: 'manual', cache: 'no-store', ...o });

for (const [pfad, status] of [['/', 403], ['/index.html', 403], ['/anmelden', 200]]) {
  const r = await holen(pfad);
  const text = await r.text();
  pruefen(r.status === status && text.includes('name="code"') && !/\ssrc=|flutter/i.test(text), `${pfad}: nur die Anmeldeseite`);
  pruefen(/form-action 'self'/.test(r.headers.get('content-security-policy') ?? '') && r.headers.get('cache-control') === 'no-store'
    && r.headers.get('x-robots-tag') === 'noindex', `${pfad}: Sicherheitsheader`);
}
for (const pfad of ['/main.dart.js', '/sw.js', '/manifest.json', '/pwa.js', '/flutter_bootstrap.js', '/sqlite3.wasm', '/icons/icon-192.png',
  '/assets/AssetManifest.bin.json', '/api/abgleich?seit=0', '/api/geraete', '/robots.txt', '/%2e%2e/main.dart.js', '//main.dart.js']) {
  for (const o of [{}, { method: 'HEAD' }, { headers: { range: 'bytes=0-99', cookie: `__Host-stoppapp=${'0'.repeat(64)}`, 'x-stoppapp': '1' } }]) {
    const r = await holen(pfad, o);
    const text = await r.text();
    pruefen(r.status === 403 && (o.method === 'HEAD' || text === '{"fehler":"anmelden"}'), `${o.method ?? (o.headers ? 'GET mit falscher Sitzung' : 'GET')} ${pfad}: gesperrt`);
  }
}
const versuch = await holen('/anmelden', { method: 'POST', headers: { origin: adresse }, body: new URLSearchParams({ code: 'falsch' }) });
pruefen(versuch.status === 403 && !versuch.headers.has('set-cookie'), 'Anmeldung mit falschem Code abgelehnt');
const fremd = await holen('/anmelden', { method: 'POST', headers: { origin: 'https://example.org' }, body: new URLSearchParams({ code: 'falsch' }) });
pruefen(fremd.status === 403 && (await fremd.text()) === '{"fehler":"herkunft"}', 'Anmeldung von fremder Seite abgelehnt');
console.log(fehler === 0 ? '\nAlles gesperrt, wie es sein soll.' : `\n${fehler} Prüfungen fehlgeschlagen. Zurückrollen, siehe docs/cloudflare-einrichtung.md.`);
process.exit(fehler === 0 ? 0 : 1);
