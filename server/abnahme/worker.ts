// Nur für die Abnahme auf dem eigenen Rechner (tool/abnahme/abgleich.mjs), nie veröffentlichen:
// Wer angemeldet ist, steht ungeprüft in einem Cookie.
import { workerMit } from '../src/worker';

export default workerMit(async (anfrage) => /(?:^|; )abnahme=([^;]+)/.exec(anfrage.headers.get('cookie') ?? '')?.[1] ?? null);
