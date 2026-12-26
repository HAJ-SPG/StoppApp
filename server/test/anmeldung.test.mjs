import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { hash, neuerCode } from '../src/zugangscode.js';
import { A, B, geraet, HERKUNFT, mitCookie, sitzungAnlegen, starten, token } from './hilfen.mjs';

let mf, db;
const codeA = neuerCode(), codeB = neuerCode();
const codeSetzen = async (benutzer, code) => db.prepare('INSERT OR REPLACE INTO zugangscodes VALUES (?, ?, ?)')
  .bind(benutzer, await hash('code', code.replaceAll('-', '')), 0).run();
before(async () => { ({ mf, db } = await starten()); });
after(() => mf.dispose());
beforeEach(async () => {
  await db.batch(['zugangscodes', 'sitzungen'].map((t) => db.prepare(`DELETE FROM ${t}`)));
  await codeSetzen(A, codeA);
  await codeSetzen(B, codeB);
  await sitzungAnlegen(db, A, token(A));
  await sitzungAnlegen(db, B, token(B));
});

const FORM = { origin: HERKUNFT, 'sec-fetch-site': 'same-origin', 'content-type': 'application/x-www-form-urlencoded' };
const absenden = (felder, headers = {}, wer = mf) => wer.dispatchFetch(`${HERKUNFT}/anmelden`, {
  method: 'POST', redirect: 'manual', body: new URLSearchParams(felder).toString(), headers: { ...FORM, ...headers },
});
const holen = (pfad, headers = {}, o = {}) => mf.dispatchFetch(HERKUNFT + pfad, { redirect: 'manual', ...o, headers });
const sitzungen = async () => (await db.prepare('SELECT * FROM sitzungen').all()).results;
const cookieAus = (r) => /^__Host-stoppapp=([0-9a-f]{64});/.exec(r.headers.get('set-cookie'))?.[1];

test('ohne Sitzung kommt nur die Anmeldeseite, keine Datei und keine Daten', async () => {
  const pfade = ['/', '/index.html', '/anmelden', '/?a=1', '//', '/%2e/main.dart.js', '/main.dart.js', '/MAIN.dart.js', '/sw.js', '/manifest.json',
    '/icons/icon-192.png', '/robots.txt', '/anmelden/../main.dart.js', '/anmelden/', '/%61nmelden', '/index.html/', '/index%2ehtml',
    '/anmelden%2f..%2fmain.dart.js', '/api', '/api/abgleich?seit=0', '/api/geraete', '/api/../main.dart.js', '/\\main.dart.js', '/.git/config'];
  const cookies = [undefined, '', '__Host-stoppapp=', mitCookie('0'.repeat(64)), mitCookie("' OR 1=1--"), `stoppapp=${token(A)}`,
    `x__Host-stoppapp=${token(A)}`, mitCookie(token(A) + '0'), mitCookie(token(A).toUpperCase() + 'A')];
  for (const pfad of pfade) {
    for (const cookie of cookies) {
      for (const method of ['GET', 'HEAD', 'OPTIONS', 'PUT', 'POST']) {
        const r = await holen(pfad, { 'x-stoppapp': '1', range: 'bytes=0-10', origin: HERKUNFT, ...(cookie === undefined ? {} : { cookie }) }, { method });
        const text = await r.text();
        assert.ok([200, 403].includes(r.status), `${method} ${pfad}: ${r.status}`);
        assert.doesNotMatch(text, /Datei der App/, `${method} ${pfad} ${cookie}`);
        if (r.status === 200) assert.equal(new URL(HERKUNFT + pfad).pathname, '/anmelden');
        assert.equal(r.headers.get('cache-control'), 'no-store');
        assert.equal(r.headers.get('set-cookie'), null);
        assert.equal(r.headers.get('etag'), null);
      }
    }
  }
});

test('Anmeldeseite: strenge Regeln, nur das eigene Script, nichts Fremdes', async () => {
  const r = await holen('/');
  const text = await r.text();
  assert.equal(r.status, 403);
  assert.match(text, /autocomplete="current-password"/);
  assert.doesNotMatch(text, /https?:|\ssrc=|manifest|\son\w+=/);
  const csp = r.headers.get('content-security-policy');
  assert.match(csp, /default-src 'none'.*form-action 'self'.*frame-ancestors 'none'/);
  assert.doesNotMatch(csp, /unsafe|'self' [^;]*script/);
  const nonce = /script-src 'nonce-([0-9a-f]{32})';/.exec(csp)[1];
  assert.deepEqual(text.match(/<script[^>]*>/g), [`<script nonce="${nonce}">`]);
  assert.equal(r.headers.get('x-robots-tag'), 'noindex');
  assert.equal(r.headers.get('referrer-policy'), 'same-origin');
  assert.notEqual(csp, (await holen('/')).headers.get('content-security-policy'));
});

test('richtiger Code: Sitzung, nur Hashes in der Datenbank', async () => {
  await db.prepare('DELETE FROM sitzungen').run();
  const r = await absenden({ code: codeA.toLowerCase().replaceAll('-', ' '), geraet: '  Mein\n<b>Handy</b> ' });
  assert.equal(r.status, 303);
  assert.equal(r.headers.get('location'), '/');
  assert.match(r.headers.get('set-cookie'), /^__Host-stoppapp=[0-9a-f]{64}; Path=\/; Max-Age=31536000; HttpOnly; Secure; SameSite=Lax$/);
  const t = cookieAus(r);
  const [s, ...rest] = await sitzungen();
  assert.equal(rest.length, 0);
  assert.equal(s.name, 'Mein <b>Handy</b>');
  assert.equal(s.benutzer, A);
  const alles = JSON.stringify([s, (await db.prepare('SELECT * FROM zugangscodes').all()).results]);
  assert.ok(!alles.includes(t) && !alles.includes(codeA) && !alles.includes(codeA.replaceAll('-', '')));
  const seite = await holen('/', { cookie: `anderes=1; ${mitCookie(t)}` });
  assert.equal(seite.status, 200);
  assert.equal(await seite.text(), 'Datei der App');
  const d = await (await holen('/api/abgleich?seit=0', { cookie: mitCookie(t), 'x-stoppapp': '1' })).json();
  assert.equal(d.konto, A);
  const schon = await holen('/anmelden', { cookie: mitCookie(t) });
  assert.deepEqual([schon.status, schon.headers.get('location')], [303, '/']);
});

test('Name wird erkannt, wenn man keinen vergibt', async () => {
  const ua = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
  await absenden({ code: codeA }, { 'user-agent': ua });
  await absenden({ code: codeA, geraet: '😀'.repeat(60) }, { 'user-agent': 'x' });
  const namen = (await sitzungen()).map((s) => s.name);
  assert.ok(namen.includes('iPhone, Safari'));
  assert.ok(namen.includes('😀'.repeat(40)));
});

test('jeder Fehler sieht gleich aus', async () => {
  const c = codeA.replaceAll('-', '');
  const texte = new Set();
  for (const felder of [{ code: neuerCode() }, { code: c.slice(1) }, { code: c.slice(0, -1) + (c.at(-1) === 'A' ? 'C' : 'A') }, { code: '' }, {},
    { code: "' OR 1=1--" }, { code: 'x'.repeat(5000) }, { code: '<script>alert(1)</script>' }]) {
    const r = await absenden(felder);
    assert.equal(r.status, 403);
    assert.equal(r.headers.get('set-cookie'), null);
    texte.add((await r.text()).replace(/nonce="[0-9a-f]+"/g, ''));
  }
  assert.equal((await absenden({ code: codeA }, { 'content-type': 'text/plain' })).status, 403);
  await db.prepare('DELETE FROM zugangscodes').run();
  texte.add((await (await absenden({ code: codeA })).text()).replace(/nonce="[0-9a-f]+"/g, ''));
  assert.equal(texte.size, 1);
  assert.equal((await sitzungen()).length, 2);
});

test('nach einem Fehler bleiben Gerätename und Rückweg, maskiert', async () => {
  const text = await (await absenden({ code: 'x', geraet: '"><img src=x onerror=alert(1)>&', zurueck: '1' })).text();
  assert.match(text, /value="&#34;&#62;&#60;img src=x onerror=alert\(1\)&#62;&#38;"/);
  assert.doesNotMatch(text, /<img/);
  assert.match(text, /Zurück zur App/);
  assert.doesNotMatch(await (await absenden({ code: 'x' })).text(), /Zurück zur App/);
  await absenden({ code: codeA, geraet: '👨‍👩‍👧 \u202egnp.exe' });
  assert.ok((await sitzungen()).some((s) => s.name === '👨‍👩‍👧 gnp.exe'));
});

test('Anmelden nur von der eigenen Seite', async () => {
  for (const kopf of [{ origin: 'https://boese.example' }, { origin: 'null' }, { 'sec-fetch-site': 'cross-site' }, { 'sec-fetch-site': 'same-site' }]) {
    assert.equal((await absenden({ code: codeA }, kopf)).status, 403);
  }
  const { origin, ...ohne } = FORM;
  const r = await holen('/anmelden', ohne, { method: 'POST', body: `code=${codeA}` });
  assert.equal(r.status, 403);
  assert.equal((await sitzungen()).length, 2);
});

test('neue Anmeldung: immer neues Token, die alte Sitzung dieses Geräts endet', async () => {
  const eins = cookieAus(await absenden({ code: codeA }, { cookie: mitCookie('f'.repeat(64)) }));
  assert.notEqual(eins, 'f'.repeat(64));
  const zwei = cookieAus(await absenden({ code: codeB }, { cookie: mitCookie(eins) }));
  assert.notEqual(zwei, eins);
  assert.equal((await holen('/', { cookie: mitCookie(eins) })).status, 403);
  assert.equal((await holen('/', { cookie: mitCookie(zwei) })).status, 200);
  assert.equal((await holen('/', { cookie: mitCookie(token(A)) })).status, 200);
});

test('ersetzter Code gilt nicht mehr, angemeldete Geräte bleiben', async () => {
  await codeSetzen(A, neuerCode());
  assert.equal((await absenden({ code: codeA })).status, 403);
  assert.equal((await holen('/', { cookie: mitCookie(token(A)) })).status, 200);
});

test('abgelaufene Sitzung gilt nicht, Benutzung verlängert höchstens stündlich', async () => {
  const jetzt = Date.now(), alt = 'a'.repeat(64), ruht = 'c'.repeat(64);
  await sitzungAnlegen(db, A, alt, { ablauf: jetzt - 1 });
  await sitzungAnlegen(db, A, ruht, { zuletzt: jetzt - 2 * 3600e3, ablauf: jetzt + 1000e3 });
  assert.equal((await holen('/main.dart.js', { cookie: mitCookie(alt) })).status, 403);
  assert.equal((await holen('/', { cookie: mitCookie(token(A)) })).headers.get('set-cookie'), null);
  const r = await holen('/', { cookie: mitCookie(ruht) });
  assert.equal(cookieAus(r), ruht);
  const s = (await sitzungen()).find((x) => x.zuletzt >= jetzt && x.laeuft_ab > jetzt + 360 * 864e5);
  assert.ok(s);
  assert.equal((await holen('/', { cookie: mitCookie(ruht) })).headers.get('set-cookie'), null);
  await absenden({ code: codeA });
  assert.ok((await sitzungen()).every((x) => x.laeuft_ab > jetzt));
});

test('Geräte: nur eigene sehen und abmelden', async () => {
  const a = geraet(mf, A), b = geraet(mf, B);
  await absenden({ code: codeA, geraet: 'Zweites' });
  const liste = (await (await a.anfrage('/api/geraete')).json()).geraete;
  assert.deepEqual(liste.map((g) => [g.name, g.dieses]).sort(), [['Gerät von anna', true], ['Zweites', false]]);
  assert.deepEqual(Object.keys(liste[0]).sort(), ['angelegt', 'dieses', 'kennung', 'name', 'zuletzt']);
  const fremd = (await (await b.anfrage('/api/geraete')).json()).geraete;
  assert.equal(fremd.length, 1);
  const abmelden = (g, d, headers = {}) => g.anfrage('/api/abmelden', { method: 'POST', body: JSON.stringify(d), headers: { 'content-type': 'application/json', ...headers } });
  assert.deepEqual(await (await abmelden(a, { kennung: fremd[0].kennung })).json(), { abgemeldet: false });
  assert.equal((await b.anfrage('/')).status, 200);
  for (const d of [null, [], {}, { alle: 1 }, { kennung: 5 }, { kennung: '%' }, { benutzer: B }]) assert.equal((await abmelden(a, d)).status, 400);
  assert.equal((await abmelden(a, { alle: true }, { origin: 'https://boese.example' })).status, 403);
  assert.equal((await a.anfrage('/api/abmelden')).status, 405);
  await abmelden(a, { kennung: liste.find((g) => !g.dieses).kennung });
  assert.equal((await sitzungen()).length, 2);
  const r = await abmelden(a, { kennung: liste.find((g) => g.dieses).kennung });
  assert.deepEqual(await r.json(), { abgemeldet: true });
  assert.match(r.headers.get('set-cookie'), /^__Host-stoppapp=; Path=\/; Max-Age=0; HttpOnly; Secure; SameSite=Lax$/);
  assert.equal((await a.anfrage('/main.dart.js')).status, 403);
});

test('überall abmelden trifft nur eigene Geräte', async () => {
  await absenden({ code: codeA });
  const r = await geraet(mf, A).anfrage('/api/abmelden', { method: 'POST', body: '{"alle":true}', headers: { 'content-type': 'application/json' } });
  assert.equal(r.status, 200);
  assert.deepEqual((await sitzungen()).map((s) => s.benutzer), [B]);
});

test('Datenbank fehlt oder ist kaputt: alles bleibt gesperrt', async () => {
  await db.prepare('ALTER TABLE sitzungen RENAME TO weg').run();
  try {
    const cookie = mitCookie(token(A));
    for (const [pfad, status] of [['/main.dart.js', 500], ['/api/geraete', 500], ['/', 503]]) {
      const r = await holen(pfad, { cookie, 'x-stoppapp': '1' });
      assert.equal(r.status, status);
      assert.doesNotMatch(await r.text(), /Datei der App|SQL|sitzungen/);
    }
    const r = await absenden({ code: codeA });
    assert.equal(r.status, 503);
    assert.equal(r.headers.get('set-cookie'), null);
  } finally {
    await db.prepare('ALTER TABLE weg RENAME TO sitzungen').run();
  }
});

test('Drossel: je Anschluss, andere bleiben unberührt', async () => {
  const eng = await starten({ drossel: 3 });
  try {
    await eng.db.prepare('INSERT INTO zugangscodes VALUES (?, ?, 0)').bind(A, await hash('code', codeA.replaceAll('-', ''))).run();
    const von = async (ip, code = neuerCode()) => (await absenden({ code }, { 'cf-connecting-ip': ip }, eng.mf)).status;
    for (let i = 0; i < 3; i++) assert.equal(await von(`2001:db8:0:1::${i}`), 403);
    assert.equal(await von('2001:db8:0:1:ffff:1:2:3', codeA), 429);
    const zuViele = await absenden({ code: codeA, geraet: 'Mein Tablet' }, { 'cf-connecting-ip': '2001:db8:0:1::9' }, eng.mf);
    assert.match(await zuViele.text(), /value="Mein Tablet"/);
    assert.equal(await von('2001:db8:0:2::1', codeA), 303);
    assert.equal(await von('192.0.2.1', codeA), 303);
    const r = await eng.mf.dispatchFetch(`${HERKUNFT}/main.dart.js`, { headers: { cookie: mitCookie(token(A)), 'cf-connecting-ip': '2001:db8:0:1::1' } });
    assert.equal(r.status, 200);
  } finally {
    await eng.mf.dispose();
  }
});
