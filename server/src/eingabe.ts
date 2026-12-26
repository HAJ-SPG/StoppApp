export const objekt = (x: unknown): x is Record<string, unknown> =>
  typeof x === 'object' && x !== null && !Array.isArray(x);

/** Liest höchstens [hoechstens] Bytes, egal was `content-length` behauptet. */
export async function koerper(anfrage: Request, hoechstens: number): Promise<string | null> {
  if (Number(anfrage.headers.get('content-length') ?? 0) > hoechstens) return null;
  if (!anfrage.body) return '';
  const leser = anfrage.body.getReader();
  const teile: Uint8Array[] = [];
  let summe = 0;
  for (;;) {
    const { done, value } = await leser.read();
    if (done) break;
    summe += value.byteLength;
    if (summe > hoechstens) {
      await leser.cancel();
      return null;
    }
    teile.push(value);
  }
  const alles = new Uint8Array(summe);
  let i = 0;
  for (const t of teile) {
    alles.set(t, i);
    i += t.byteLength;
  }
  return new TextDecoder().decode(alles);
}
