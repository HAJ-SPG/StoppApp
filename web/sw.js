// Service Worker der StoppApp. tool/pwa_bauen.dart ersetzt nach dem Bauen die
// beiden Platzhalter. Jede Fassung hat einen eigenen Cache: Entweder sind alle
// Dateien einer Fassung da, oder die alte bleibt in Betrieb.
'use strict';

const VERSION = '__VERSION__';
// Pfad → Prüfsumme. „kern“ muss vollständig laden, „zusatz“ sind
// Ersatzschriften (Emojis, Symbole), die nachkommen dürfen.
const DATEIEN = /*DATEIEN*/{ kern: {}, zusatz: {} }/*ENDE*/;

const PRAEFIX = 'stoppapp:' + self.registration.scope + ':';
const CACHE = PRAEFIX + VERSION;
const LISTE = new URL('__dateien', self.registration.scope).href;
const START = new URL('index.html', self.registration.scope).href;
const url = (pfad) => new URL(pfad, self.registration.scope).href;

async function alteCaches() {
  return (await caches.keys()).filter((n) => n.startsWith(PRAEFIX) && n !== CACHE);
}

/// Holt eine Datei: unverändert aus der vorigen Fassung, sonst aus dem Netz.
async function uebernehmen(cache, pfad, summe, alte) {
  for (const { cache: alt, liste } of alte) {
    if (liste[pfad] !== summe) continue;
    const treffer = await alt.match(url(pfad));
    if (treffer) return cache.put(url(pfad), treffer);
  }
  const antwort = await fetch(new Request(url(pfad), { cache: 'no-cache' }));
  if (!antwort.ok) throw new Error(pfad + ': ' + antwort.status);
  // Eine umgeleitete Antwort darf keine Seitenaufrufe beantworten.
  const rein = antwort.redirected
    ? new Response(await antwort.blob(), { headers: antwort.headers })
    : antwort;
  return cache.put(url(pfad), rein);
}

async function einrichten() {
  const alte = [];
  for (const name of await alteCaches()) {
    const cache = await caches.open(name);
    const liste = await cache.match(LISTE);
    if (liste) alte.push({ cache, liste: await liste.json() });
  }
  const cache = await caches.open(CACHE);
  await Promise.all(Object.entries(DATEIEN.kern).map(([p, s]) => uebernehmen(cache, p, s, alte)));
  await Promise.allSettled(Object.entries(DATEIEN.zusatz).map(([p, s]) => uebernehmen(cache, p, s, alte)));
  await cache.put(LISTE, new Response(JSON.stringify({ ...DATEIEN.kern, ...DATEIEN.zusatz })));
}

self.addEventListener('install', (e) => e.waitUntil(einrichten()));

self.addEventListener('activate', (e) => e.waitUntil((async () => {
  for (const name of await alteCaches()) await caches.delete(name);
  await self.clients.claim();
})()));

self.addEventListener('message', (e) => {
  if (e.data === 'aktivieren') self.skipWaiting();
  if (e.data === 'fenster') {
    const port = e.ports[0];
    e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true })
      .then((c) => port.postMessage(c.length)));
  }
});

self.addEventListener('fetch', (e) => {
  const r = e.request;
  if (r.method !== 'GET') return;
  const ziel = new URL(r.url);
  if (!ziel.href.startsWith(self.registration.scope)) return;
  ziel.hash = '';
  ziel.search = '';
  const pfad = ziel.href.slice(self.registration.scope.length);
  if (r.mode === 'navigate') {
    // Nur die App selbst; andere Dateien im selben Verzeichnis bleiben erreichbar.
    if (pfad !== '' && pfad !== 'index.html') return;
    e.respondWith(antworten(START, r));
    return;
  }
  if (!(pfad in DATEIEN.kern) && !(pfad in DATEIEN.zusatz)) return;
  e.respondWith(antworten(ziel.href, r));
});

async function antworten(schluessel, anfrage) {
  const cache = await caches.open(CACHE);
  const treffer = await cache.match(schluessel);
  if (treffer) return treffer;
  const antwort = await fetch(anfrage);
  if (antwort.ok && !antwort.redirected) await cache.put(schluessel, antwort.clone());
  return antwort;
}
