import assert from 'node:assert/strict';
import { test } from 'node:test';
import { HERKUNFT, starten } from './hilfen.mjs';

// Solange es keine Anmeldung gibt, darf die ausgelieferte Fassung nichts herausgeben.
test('src/index.ts ist gesperrt', async () => {
  const { mf } = await starten("export { default } from './index';");
  try {
    for (const pfad of ['/', '/main.dart.js', '/api/abgleich?seit=0']) {
      const r = await mf.dispatchFetch(HERKUNFT + pfad, {
        headers: { 'x-stoppapp': '1', 'x-test': 'a@example.org', 'cf-access-jwt-assertion': 'a.b.c', cookie: 'CF_Authorization=a.b.c' },
      });
      assert.equal(r.status, 403);
      assert.doesNotMatch(await r.text(), /Datei der App/);
    }
  } finally {
    await mf.dispose();
  }
});
