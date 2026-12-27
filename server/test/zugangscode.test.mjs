import assert from 'node:assert/strict';
import { test } from 'node:test';
import { codeLesen, neuerCode, ZEICHEN, ZUFAELLIG } from '../src/zugangscode.js';

test('Aufbau: mindestens 128 Bit, keine verwechselbaren Zeichen', () => {
  assert.ok(Math.log2(ZEICHEN.length) * ZUFAELLIG >= 128);
  assert.equal(new Set(ZEICHEN).size, 23);
  assert.doesNotMatch(ZEICHEN, /[0O1IL2Z5S8BUV]/);
  const codes = new Set();
  const anzahl = Object.fromEntries([...ZEICHEN].map((z) => [z, 0]));
  for (let i = 0; i < 5000; i++) {
    const c = neuerCode();
    assert.match(c, /^([34679AC-HJKMNPQRTWXY]{5}-){5}[34679AC-HJKMNPQRTWXY]{5}$/);
    assert.equal(codeLesen(c), c.replaceAll('-', ''));
    codes.add(c);
    for (const z of c.replaceAll('-', '').slice(0, -1)) anzahl[z]++;
  }
  assert.equal(codes.size, 5000);
  const mittel = (5000 * ZUFAELLIG) / 23;
  for (const n of Object.values(anzahl)) assert.ok(Math.abs(n - mittel) < 6 * Math.sqrt(mittel), `${n} statt ${mittel}`);
});

test('Schreibweise ist egal', () => {
  const c = neuerCode(), glatt = c.replaceAll('-', '');
  for (const s of [c.toLowerCase(), ` ${c}\n`, glatt, c.replaceAll('-', ' '), c.replaceAll('-', '–'), c.replaceAll('-', '\u00a0')]) {
    assert.equal(codeLesen(s), glatt);
  }
  for (const s of [undefined, null, 5, '', c.slice(1), c + 'A', 'x'.repeat(1e6), c.replace(/.$/, 'ß')]) assert.equal(codeLesen(s), null);
});

test('jeder einzelne Tippfehler und jeder Dreher fällt auf', () => {
  for (let i = 0; i < 20; i++) {
    const c = neuerCode().replaceAll('-', '');
    for (let s = 0; s < c.length; s++) {
      for (const z of ZEICHEN) if (z !== c[s]) assert.equal(codeLesen(c.slice(0, s) + z + c.slice(s + 1)), null);
      if (s > 0 && c[s] !== c[s - 1]) assert.equal(codeLesen(c.slice(0, s - 1) + c[s] + c[s - 1] + c.slice(s + 1)), null);
    }
  }
});
