import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { A, B, HERKUNFT, ereignis, geraet, kennung, mitCookie, starten, token } from './hilfen.mjs';

let mf, db;
before(async () => { ({ mf, db } = await starten()); });
after(() => mf.dispose());
beforeEach(async () => {
  await db.batch(['konten', 'datensaetze', 'geraete'].map((t) => db.prepare(`DELETE FROM ${t}`)));
});

test('senden, holen, nur Neues, Löschmarke', async () => {
  const a = geraet(mf, A);
  const { epoche, nummer, konto, saetze } = await a.holen();
  assert.deepEqual([nummer, konto, saetze], [0, A, []]);
  const r = await a.senden({ epoche, nummer: 0, saetze: [ereignis(1, 'Üben "x"'), ereignis(2, 'Lesen')] });
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { nummer: 2 });
  assert.equal(r.headers.get('cache-control'), 'no-store');
  assert.deepEqual((await a.holen()).saetze, [ereignis(1, 'Üben "x"'), ereignis(2, 'Lesen')]);
  assert.deepEqual((await a.holen(1)).saetze, [ereignis(2, 'Lesen')]);
  const weg = { art: 'ereignis', schluessel: '1', inhalt: null, fassung: 2 };
  assert.equal((await a.senden({ epoche, nummer: 2, saetze: [weg] })).status, 200);
  const d = await a.holen(2);
  assert.deepEqual([d.nummer, d.saetze], [3, [weg]]);
  assert.equal((await db.prepare('SELECT count(*) n FROM datensaetze').first()).n, 2);
});

test('veralteter Stand wird ganz abgelehnt', async () => {
  const a = geraet(mf, A), b = geraet(mf, A);
  const { epoche } = await a.holen();
  await a.senden({ epoche, nummer: 0, saetze: [ereignis(1, 'A')] });
  for (const falsch of [{ epoche, nummer: 0 }, { epoche, nummer: 9 }, { epoche: kennung(), nummer: 1 }]) {
    const r = await b.senden({ ...falsch, saetze: [ereignis(1, 'B'), ereignis(2, 'B')] });
    assert.equal(r.status, 409);
    assert.deepEqual(await r.json(), { fehler: 'stand' });
  }
  assert.deepEqual((await a.holen()).saetze, [ereignis(1, 'A')]);
});

test('gleichzeitige Sendungen: genau eine gewinnt', async () => {
  const geraete = Array.from({ length: 8 }, () => geraet(mf, A));
  const { epoche } = await geraete[0].holen();
  const r = await Promise.all(geraete.map((g, i) => g.senden({ epoche, nummer: 0, saetze: [ereignis(i + 1, `E${i}`)] })));
  assert.deepEqual(r.map((x) => x.status).sort(), [200, ...Array(7).fill(409)]);
  assert.equal((await geraete[0].holen()).saetze.length, 1);
});

test('dieselbe Sendung noch einmal ändert nichts, auch nach fremden Änderungen', async () => {
  const a = geraet(mf, A), b = geraet(mf, A);
  const { epoche } = await a.holen();
  const s = { epoche, nummer: 0, kennung: kennung(), saetze: [ereignis(1, 'A')] };
  assert.deepEqual(await (await a.senden(s)).json(), { nummer: 1 });
  assert.deepEqual(await (await a.senden(s)).json(), { nummer: 1 });
  await b.senden({ epoche, nummer: 1, saetze: [ereignis(1, 'B')] });
  assert.deepEqual(await (await a.senden(s)).json(), { nummer: 1 });
  const d = await a.holen();
  assert.deepEqual([d.nummer, d.saetze], [2, [ereignis(1, 'B')]]);
  const t = { epoche, nummer: 2, kennung: kennung(), saetze: [ereignis(1, 'C')] };
  await a.senden(t);
  await a.senden({ ...t, saetze: [ereignis(1, 'anders')] });
  assert.deepEqual((await a.holen()).saetze, [ereignis(1, 'C')]);
});

test('jeder sieht und ändert nur Eigenes', async () => {
  const a = geraet(mf, A), b = geraet(mf, B);
  const ea = (await a.holen()).epoche, eb = (await b.holen()).epoche;
  assert.notEqual(ea, eb);
  await a.senden({ epoche: ea, nummer: 0, saetze: [ereignis(1, 'geheim')] });
  assert.deepEqual((await b.holen()).saetze, []);
  const fremd = await b.senden({ konto: A, epoche: ea, nummer: 1, saetze: [ereignis(1, 'B')] });
  assert.equal(fremd.status, 409);
  assert.deepEqual(await fremd.json(), { fehler: 'konto' });
  assert.equal((await b.senden({ epoche: ea, nummer: 1, saetze: [ereignis(1, 'B')] })).status, 409);
  assert.equal((await b.senden({ epoche: eb, nummer: 0, saetze: [ereignis(1, 'B')] })).status, 200);
  assert.deepEqual((await a.holen()).saetze, [ereignis(1, 'geheim')]);
});

test('Dateien mit Sicherheitsheadern', async () => {
  const r = await geraet(mf, A).anfrage('/main.dart.js');
  assert.equal(await r.text(), 'Datei der App');
  assert.match(r.headers.get('content-security-policy'), /default-src 'none'.*frame-ancestors 'none'/);
  assert.equal(r.headers.get('cache-control'), 'private, no-cache');
  assert.equal(r.headers.get('access-control-allow-origin'), null);
});

test('fremde Herkunft und falsche Anfragen', async () => {
  const a = geraet(mf, A);
  const { epoche } = await a.holen();
  const gut = { epoche, nummer: 0, saetze: [ereignis(1, 'A')] };
  const mit = async (headers) => (await a.senden(gut, { headers })).status;
  assert.equal(await mit({ origin: 'https://boese.example' }), 403);
  assert.equal(await mit({ origin: 'null' }), 403);
  assert.equal(await mit({ 'sec-fetch-site': 'cross-site' }), 403);
  assert.equal(await mit({ 'sec-fetch-site': 'same-site' }), 403);
  assert.equal(await mit({ 'content-type': 'text/plain' }), 415);
  assert.equal(await mit({ 'x-stoppapp': '0' }), 426);
  assert.equal((await a.anfrage('/api/abgleich', { method: 'DELETE' })).status, 405);
  assert.equal((await a.anfrage('/api/anderes')).status, 404);
  const ohne = await mf.dispatchFetch(`${HERKUNFT}/api/abgleich`, {
    method: 'POST', body: '{}', headers: { cookie: mitCookie(token(A)), 'x-stoppapp': '1', 'content-type': 'application/json' },
  });
  assert.equal(ohne.status, 403);
  assert.deepEqual((await a.holen()).saetze, []);
});

test('Feldprüfung: nichts Ungültiges kommt in die Datenbank', async () => {
  const a = geraet(mf, A);
  const { epoche } = await a.holen();
  const m = { ereignis: 1, start: 10, stopp: 20, tag: '2026-12-26', ketteName: null, schritt: null };
  const messung = (x) => ({ art: 'messung', schluessel: '1', inhalt: { ...m, ...x }, fassung: 1 });
  const schlecht = [
    null, 'x', [], {},
    { art: 'konten', schluessel: '1', inhalt: null },
    { art: '__proto__', schluessel: '1', inhalt: null },
    { art: 'constructor', schluessel: '1', inhalt: {} },
    { art: 'ereignis', schluessel: "1' OR 1=1", inhalt: null },
    { art: 'ereignis', schluessel: '1"', inhalt: null },
    { art: 'ereignis', schluessel: '1', inhalt: { name: 'x' } },
    { art: 'ereignis', schluessel: '1', inhalt: { name: 'x', archiviert: 1 } },
    { art: 'ereignis', schluessel: '1', inhalt: { name: 'x', archiviert: false, mehr: 1 } },
    { art: 'ereignis', schluessel: '1', inhalt: { name: 'x'.repeat(1001), archiviert: false } },
    { art: 'einstellung', schluessel: 'tageswechsel', inhalt: null },
    { art: 'kette', schluessel: '1', inhalt: { name: 'x', farbe: 0, sortierung: 0, schritte: Array(30000).fill(4503599627370495) } },
    ...[-1, 6, 0xffffff, 0x2000000, 1.5, '0', null].map((farbe) => ({ art: 'kette', schluessel: '1', inhalt: { name: 'x', farbe, sortierung: 0, schritte: [] } })),
    { art: 'tageslauf', schluessel: '2026-02-30', inhalt: null }, { art: 'ereignis', schluessel: '9999999999999999', inhalt: null },
    messung({ tag: '2026-13-01' }), messung({ stopp: 10 }), messung({ start: 1.5 }), messung({ start: '10' }), messung({ tag: '26.12.2026' }),
    ...[undefined, null, 0, 1.5, '1', 2 ** 53].map((fassung) => ({ ...ereignis(1, 'x'), fassung })),
  ];
  for (const s of schlecht) {
    const r = await a.senden({ epoche, nummer: 0, saetze: [ereignis(9, 'gut'), typeof s === 'object' && s ? { fassung: 1, ...s } : s] });
    assert.equal(r.status, 400, JSON.stringify(s)?.slice(0, 100));
  }
  const e1 = ereignis(1, 'A');
  for (const o of [{ saetze: [] }, { saetze: [e1, e1] }, { saetze: Array.from({ length: 401 }, (_, i) => ereignis(i + 1, 'x')) },
    { saetze: [e1], geraet: 'x' }, { saetze: [e1], kennung: '' }, { saetze: [e1], nummer: -1 }, { saetze: [e1], nummer: '0' }]) {
    assert.equal((await a.senden({ epoche, nummer: 0, ...o })).status, 400);
  }
  assert.equal((await a.anfrage('/api/abgleich?seit=-1')).status, 400);
  assert.equal((await a.anfrage('/api/abgleich')).status, 400);
  assert.equal((await a.senden({ epoche, nummer: 0, saetze: [messung({ start: -86400000, stopp: -86000000 })] })).status, 200);
});

test('feste und eigene Kettenfarben', async () => {
  const a = geraet(mf, B);
  const { epoche, nummer } = await a.holen();
  const saetze = [0, 5, 0x1000000, 0x1ffffff].map((farbe, i) => ({ art: 'kette', schluessel: `${i + 1}`, inhalt: { name: 'x', farbe, sortierung: 0, schritte: [] }, fassung: 1 }));
  assert.equal((await a.senden({ epoche, nummer, saetze })).status, 200);
});

test('zu große Anfragen, auch ohne Längenangabe', async () => {
  const a = geraet(mf, A);
  await a.holen();
  const gross = ' '.repeat(600 * 1024);
  const kopf = { 'content-type': 'application/json' };
  assert.equal((await a.anfrage('/api/abgleich', { method: 'POST', body: gross, headers: kopf })).status, 413);
  const strom = new Blob([gross]).stream();
  assert.equal((await a.anfrage('/api/abgleich', { method: 'POST', body: strom, duplex: 'half', headers: kopf })).status, 413);
});

test('viele Datensätze kommen in Seiten', async () => {
  const a = geraet(mf, A);
  const { epoche } = await a.holen();
  for (let i = 0; i < 6; i++) {
    const saetze = Array.from({ length: 400 }, (_, j) => ereignis(i * 400 + j + 1, `E${i}-${j}`));
    assert.equal((await a.senden({ epoche, nummer: i * 400, saetze })).status, 200);
  }
  const alle = [];
  let seit = 0, seiten = 0;
  for (;;) {
    const d = await a.holen(seit);
    alle.push(...d.saetze);
    seit = d.nummer;
    seiten++;
    if (!d.mehr) break;
  }
  assert.deepEqual([alle.length, new Set(alle.map((s) => s.schluessel)).size, seit, seiten], [2400, 2400, 2400, 3]);
});

test('ein Datenbankfehler verrät nichts', async () => {
  const a = geraet(mf, A);
  await db.prepare('ALTER TABLE konten RENAME TO konten_weg').run();
  try {
    const r = await a.anfrage('/api/abgleich?seit=0');
    assert.equal(r.status, 500);
    assert.equal(await r.text(), '{"fehler":"fehler"}');
  } finally {
    await db.prepare('ALTER TABLE konten_weg RENAME TO konten').run();
  }
});

test('die Fassung kommt an, wie sie geschickt wurde', async () => {
  const a = geraet(mf, A);
  const { epoche } = await a.holen();
  const schicken = (nummer, satz) => a.senden({ epoche, nummer, saetze: [satz] });
  assert.equal((await schicken(0, { ...ereignis(1, 'A'), fassung: 7 })).status, 200);
  assert.deepEqual((await a.holen()).saetze, [{ ...ereignis(1, 'A'), fassung: 7 }]);
  assert.equal((await schicken(1, { ...ereignis(1, 'A'), inhalt: null, fassung: 8 })).status, 200);
  assert.deepEqual((await a.holen()).saetze, [{ art: 'ereignis', schluessel: '1', inhalt: null, fassung: 8 }]);
});
