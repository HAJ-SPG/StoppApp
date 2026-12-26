import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { after, before, test } from 'node:test';
import { DATENBANK, SERVER, wrangler } from '../skripte/wrangler.mjs';

const ablage = mkdtempSync(path.join(os.tmpdir(), 'stoppapp-skript-'));
const sql = (text) => JSON.parse(wrangler(['d1', 'execute', DATENBANK, '--local', '--yes', '--json', '--command', text],
  { lokal: true, ablage, still: true }))[0].results;
const skript = (...argumente) => {
  const e = spawnSync(process.execPath, [path.join(SERVER, 'skripte', 'zugangscode.mjs'), ...argumente, '--lokal', '--ablage', ablage],
    { encoding: 'utf8' });
  return { status: e.status, ausgabe: e.stdout + e.stderr };
};
const sitzung = (benutzer) => sql(`INSERT INTO sitzungen (hash, benutzer, kennung, name, angelegt, zuletzt, laeuft_ab)
  VALUES (hex(randomblob(32)), '${benutzer}', hex(randomblob(16)), 'Test', 1, 1, 1)`);
const sitzungen = () => sql('SELECT benutzer FROM sitzungen ORDER BY benutzer').map((z) => z.benutzer);

before(() => wrangler(['d1', 'migrations', 'apply', DATENBANK, '--local'], { lokal: true, ablage, still: true }));
after(() => rmSync(ablage, { recursive: true, force: true }));

test('scheitert das Abmelden mittendrin, nennt der Hinweis den richtigen Benutzer und die Wiederholung geht', () => {
  assert.equal(skript('neu', '--benutzer', 'anna').status, 0);
  sitzung('anna');
  sitzung('haupt');
  sql("CREATE TRIGGER stoer BEFORE DELETE ON sitzungen BEGIN SELECT RAISE(ABORT, 'x'); END");
  const neu = skript('neu', '--benutzer', 'anna', '--alle-abmelden');
  assert.equal(neu.status, 1);
  assert.match(neu.ausgabe, /zugangscode\.mjs abmelden --benutzer anna/);
  assert.equal(skript('loeschen', '--benutzer', 'anna').status, 1);
  sql('DROP TRIGGER stoer');
  assert.equal(skript('loeschen', '--benutzer', 'anna').status, 0);
  assert.deepEqual(sitzungen(), ['haupt']);
});

test('ein vertippter Name sieht nicht nach Erfolg aus', () => {
  const e = skript('neu', '--benutzer', 'ana', '--alle-abmelden');
  assert.equal(e.status, 1);
  assert.match(e.ausgabe, /„ana“/);
  assert.deepEqual(sql("SELECT benutzer FROM zugangscodes WHERE benutzer = 'ana'"), []);
  assert.match(skript('abmelden', '--benutzer', 'ana').ausgabe, /nichts geändert/);
});

test('auf dem Stand vor einer Migration bricht „nach-wiederherstellung“ ab, bevor es etwas löscht', () => {
  assert.equal(skript('neu').status, 0);
  sql('ALTER TABLE konten RENAME COLUMN zurueck_nummer TO fehlt');
  const e = skript('nach-wiederherstellung');
  sql('ALTER TABLE konten RENAME COLUMN fehlt TO zurueck_nummer');
  assert.equal(e.status, 1);
  assert.match(e.ausgabe, /migrations apply/);
  assert.equal(sql('SELECT benutzer FROM zugangscodes').length, 1);
  sql('DELETE FROM zugangscodes');
});

test('nach einer Wiederherstellung: neue Epoche, die alte bleibt als Marke, kein alter Code gilt', () => {
  sql("INSERT INTO konten (benutzer, epoche, nummer) VALUES ('haupt', 'alt', 7)");
  assert.equal(skript('neu').status, 0);
  assert.equal(skript('nach-wiederherstellung').status, 0);
  const [konto] = sql('SELECT epoche, nummer, zurueck_epoche, zurueck_nummer FROM konten');
  assert.match(konto.epoche, /^[0-9a-f]{32}$/);
  assert.deepEqual([konto.nummer, konto.zurueck_epoche, konto.zurueck_nummer], [7, 'alt', 7]);
  assert.deepEqual(sql('SELECT benutzer FROM zugangscodes'), []);
  assert.deepEqual(sitzungen(), []);
});

test('„nach-wiederherstellung“ noch einmal vergisst die Marke nicht, solange nichts Neues kam', () => {
  const marke = () => sql('SELECT epoche, zurueck_epoche, zurueck_nummer FROM konten')[0];
  sql("UPDATE konten SET epoche = 'eins', nummer = 7, sendung = 'x', zurueck_epoche = NULL, zurueck_nummer = NULL");
  assert.equal(skript('nach-wiederherstellung').status, 0);
  const erste = marke();
  assert.equal(skript('nach-wiederherstellung').status, 0);
  const zweite = marke();
  assert.deepEqual([zweite.zurueck_epoche, zweite.zurueck_nummer], ['eins', 7]);
  assert.notEqual(zweite.epoche, erste.epoche);
  // Hat inzwischen ein Gerät etwas übertragen, zählt dessen Stand.
  sql("UPDATE konten SET nummer = 9, sendung = 'y'");
  assert.equal(skript('nach-wiederherstellung').status, 0);
  assert.deepEqual([marke().zurueck_epoche, marke().zurueck_nummer], [zweite.epoche, 9]);
});
