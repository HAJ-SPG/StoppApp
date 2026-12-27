import { FASSUNG, holen, senden } from './abgleich';
import { anmeldeseite } from './anmeldeseite';
import { abmelden, anmelden, geraete, type Sitzung, sitzungVon } from './anmeldung';
import { absichern, fehler } from './antworten';
import type { Umgebung } from './umgebung';

/** Adressen, unter denen man die Anmeldeseite sieht. Alles andere antwortet ohne Anmeldung nur mit einem Fehler. */
const SEITEN = ['/', '/index.html', '/anmelden'];

/** Der Worker sieht jede Anfrage zuerst, auch die nach Dateien. Ohne Anmeldung kommt nichts heraus. */
export default {
  async fetch(anfrage, env) {
    const url = new URL(anfrage.url);
    const lesend = anfrage.method === 'GET' || anfrage.method === 'HEAD';
    const alsSeite = url.pathname === '/anmelden' || (lesend && SEITEN.includes(url.pathname));
    try {
      if (url.pathname === '/anmelden' && anfrage.method === 'POST') {
        if (!gleicheHerkunft(anfrage, url)) return absichern(fehler(403, 'herkunft'), 'no-store');
        return absichern(await anmelden(anfrage, env), 'no-store');
      }
      const sitzung = await sitzungVon(anfrage, env);
      if (!sitzung) {
        return absichern(
          alsSeite && lesend
            // Kein 200 unter der Adresse der App, damit niemand die Seite für die App hält.
            ? anmeldeseite(url.pathname === '/anmelden' ? 200 : 403, { zurueck: url.pathname === '/anmelden' })
            : fehler(403, 'anmelden'),
          'no-store',
        );
      }
      const antwort = await angemeldet(anfrage, url, lesend, sitzung, env);
      if (sitzung.cookie && !antwort.headers.has('set-cookie')) antwort.headers.append('set-cookie', sitzung.cookie);
      return antwort;
    } catch (e) {
      // Nur die Art des Fehlers, nie Inhalte.
      const text = e instanceof Error ? e.message : '';
      const grenze = /limit|quota|overloaded/i.test(text);
      console.error(grenze ? 'Grenze erreicht' : 'Fehler');
      if (alsSeite) {
        return absichern(anmeldeseite(503, { meldung: 'Die Anmeldung geht gerade nicht. Versuche es später noch einmal.', zurueck: true }), 'no-store');
      }
      return absichern(
        grenze ? fehler(503, 'spaeter', { 'retry-after': '1800' }) : fehler(500, 'fehler'),
        'no-store',
      );
    }
  },
} satisfies ExportedHandler<Umgebung>;

async function angemeldet(anfrage: Request, url: URL, lesend: boolean, sitzung: Sitzung, env: Umgebung): Promise<Response> {
  if (url.pathname === '/api' || url.pathname.startsWith('/api/')) {
    return absichern(await schnittstelle(anfrage, url, sitzung, env), 'no-store');
  }
  if (!lesend) return absichern(fehler(405, 'methode'), 'no-store');
  if (url.pathname === '/anmelden') {
    return absichern(new Response(null, { status: 303, headers: { location: '/' } }), 'no-store');
  }
  // Nie ungeprüft aus einem Zwischenspeicher, sonst käme sie auch nach dem Abmelden.
  return absichern(await datei(anfrage, url, env), 'private, no-cache');
}

/** Die Startseite liegt unter „/“. Dateien leitet der Worker nie um, der Service Worker nähme sie nicht an. */
function datei(anfrage: Request, url: URL, env: Umgebung): Promise<Response> {
  if (url.pathname !== '/') return env.ASSETS.fetch(anfrage);
  return env.ASSETS.fetch(new Request(new URL('/index.html', url), anfrage));
}

async function schnittstelle(anfrage: Request, url: URL, sitzung: Sitzung, env: Umgebung): Promise<Response> {
  if (!gleicheHerkunft(anfrage, url)) return fehler(403, 'herkunft');
  if (!['/api/abgleich', '/api/geraete', '/api/abmelden'].includes(url.pathname)) return fehler(404, 'unbekannt');
  if (anfrage.headers.get('x-stoppapp') !== FASSUNG) return fehler(426, 'veraltet');
  if (anfrage.method === 'GET') {
    if (url.pathname === '/api/abgleich') return holen(url, sitzung.benutzer, env);
    if (url.pathname === '/api/geraete') return geraete(sitzung, env);
  }
  if (anfrage.method !== 'POST' || url.pathname === '/api/geraete') return fehler(405, 'methode');
  if (!/^application\/json\s*(;|$)/i.test(anfrage.headers.get('content-type') ?? '')) return fehler(415, 'art');
  return url.pathname === '/api/abmelden' ? abmelden(anfrage, sitzung, env) : senden(anfrage, sitzung.benutzer, env);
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
