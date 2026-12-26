import { FASSUNG, holen, senden } from './abgleich';
import { absichern, fehler } from './antworten';
import type { Umgebung } from './umgebung';

type Anmeldung = (anfrage: Request, env: Umgebung) => Promise<string | null>;

/** Der Worker sieht jede Anfrage zuerst, auch die nach Dateien. Ohne Anmeldung kommt nichts heraus. */
export function workerMit(benutzerVon: Anmeldung): ExportedHandler<Umgebung> {
  return {
    async fetch(anfrage, env) {
      try {
        const benutzer = await benutzerVon(anfrage, env);
        if (!benutzer) return absichern(fehler(403, 'anmelden'), 'no-store');
        const url = new URL(anfrage.url);
        if (url.pathname === '/api' || url.pathname.startsWith('/api/')) {
          return absichern(await schnittstelle(anfrage, url, benutzer, env), 'no-store');
        }
        if (anfrage.method !== 'GET' && anfrage.method !== 'HEAD') return absichern(fehler(405, 'methode'), 'no-store');
        // Nie ungeprüft aus einem Zwischenspeicher, sonst käme sie auch nach dem Abmelden.
        return absichern(await datei(anfrage, url, env), 'private, no-cache');
      } catch (e) {
        // Nur die Art des Fehlers, nie Inhalte.
        const text = e instanceof Error ? e.message : '';
        const grenze = /limit|quota|overloaded/i.test(text);
        console.error(grenze ? 'Grenze erreicht' : 'Fehler');
        return absichern(
          grenze ? fehler(503, 'spaeter', { 'retry-after': '1800' }) : fehler(500, 'fehler'),
          'no-store',
        );
      }
    },
  };
}

/** Die Startseite liegt unter „/“. Umleitungen macht der Worker nie, der Service Worker nähme sie nicht an. */
function datei(anfrage: Request, url: URL, env: Umgebung): Promise<Response> {
  if (url.pathname !== '/') return env.ASSETS.fetch(anfrage);
  return env.ASSETS.fetch(new Request(new URL('/index.html', url), anfrage));
}

async function schnittstelle(anfrage: Request, url: URL, benutzer: string, env: Umgebung): Promise<Response> {
  if (!gleicheHerkunft(anfrage, url)) return fehler(403, 'herkunft');
  if (url.pathname !== '/api/abgleich') return fehler(404, 'unbekannt');
  if (anfrage.headers.get('x-stoppapp') !== FASSUNG) return fehler(426, 'veraltet');
  if (anfrage.method === 'GET') return holen(url, benutzer, env);
  if (anfrage.method !== 'POST') return fehler(405, 'methode');
  if (!/^application\/json\s*(;|$)/i.test(anfrage.headers.get('content-type') ?? '')) return fehler(415, 'art');
  return senden(anfrage, benutzer, env);
}

/**
 * Nur die App selbst. Eine fremde Seite kann weder `x-stoppapp` setzen (das
 * verlangte eine CORS-Freigabe, die es nicht gibt) noch `origin` fälschen.
 */
function gleicheHerkunft(anfrage: Request, url: URL): boolean {
  const seite = anfrage.headers.get('sec-fetch-site');
  if (seite !== null && seite !== 'same-origin') return false;
  const herkunft = anfrage.headers.get('origin');
  if (herkunft !== null) return herkunft === url.origin;
  return anfrage.method === 'GET' || anfrage.method === 'HEAD';
}
