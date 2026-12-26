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
const LISTE = new URL('__pruefsummen', self.registration.scope).href;
const url = (pfad) => new URL(pfad, self.registration.scope).href;

async function alteCaches() {
  return (await caches.keys()).filter((n) => n.startsWith(PRAEFIX) && n !== CACHE);
}

async function pruefsumme(daten) {
  const summe = new Uint8Array(await crypto.subtle.digest('SHA-256', daten));
  return Array.from(summe, (b) => b.toString(16).padStart(2, '0')).join('').slice(0, 16);
}

/// Lädt eine Datei und nimmt sie nur an, wenn ihr Inhalt zu dieser Fassung
/// gehört. Kurz nach einer Veröffentlichung kann ein Zwischenspeicher noch
/// die alte Datei liefern.
async function laden(pfad, summe) {
  for (const cache of ['no-cache', 'reload']) {
    // Eine Umleitung führt zu einer Anmeldeseite, nie zu einer Datei der App.
    const antwort = await fetch(new Request(url(pfad), { cache, redirect: 'error' }));
    if (!antwort.ok) throw new Error(pfad + ': ' + antwort.status);
    const daten = await antwort.arrayBuffer();
    if (await pruefsumme(daten) !== summe) continue;
    return new Response(daten, {
      headers: { 'content-type': antwort.headers.get('content-type') || 'application/octet-stream' },
    });
  }
  throw new Error(pfad + ': Inhalt gehört zu einer anderen Fassung');
}

/// Holt eine Datei: unverändert aus der vorigen Fassung, sonst aus dem Netz.
async function uebernehmen(cache, pfad, summe, alte) {
  for (const { cache: alt, liste } of alte) {
    if (liste[pfad] !== summe) continue;
    const treffer = await alt.match(url(pfad));
    // Nachrechnen: Eine beschädigte Datei bliebe sonst für immer.
    if (treffer && await pruefsumme(await treffer.clone().arrayBuffer()) === summe) {
      return cache.put(url(pfad), treffer);
    }
  }
  return cache.put(url(pfad), await laden(pfad, summe));
}

async function einrichten() {
  const alte = [];
  for (const name of await alteCaches()) {
    const cache = await caches.open(name);
    const liste = await cache.match(LISTE);
    // Unlesbar: dann kommt alles aus dem Netz.
    const summen = liste && await liste.json().catch(() => null);
    if (summen) alte.push({ cache, liste: summen });
  }
  const cache = await caches.open(CACHE);
  await Promise.all(Object.entries(DATEIEN.kern).map(([p, s]) => uebernehmen(cache, p, s, alte)));
  await Promise.allSettled(Object.entries(DATEIEN.zusatz).map(([p, s]) => uebernehmen(cache, p, s, alte)));
  await cache.put(LISTE, new Response(JSON.stringify({ ...DATEIEN.kern, ...DATEIEN.zusatz })));
  // Hat inzwischen jemand den Cache gelöscht, wäre die Fassung unvollständig.
  if (!(await (await caches.open(CACHE)).match(LISTE))) throw new Error('Cache unvollständig');
}

self.addEventListener('install', (e) => e.waitUntil(einrichten()));

/// Löscht die Caches anderer Fassungen. Lädt oder wartet schon die nächste,
/// bleibt ihrer stehen; dann räumt sie auf oder der nächste Start der App.
async function aufraeumen(darf) {
  const ruhe = () => !self.registration.installing && !self.registration.waiting && darf();
  for (const name of await alteCaches()) {
    if (!ruhe()) return;
    await caches.delete(name);
  }
}

/// Wirft beschädigte Dateien weg, [antworten] holt sie neu.
async function nachpruefen() {
  const cache = await caches.open(CACHE);
  await Promise.all(Object.entries({ ...DATEIEN.kern, ...DATEIEN.zusatz }).map(async ([pfad, summe]) => {
    const treffer = await cache.match(url(pfad));
    if (treffer && await pruefsumme(await treffer.arrayBuffer()) !== summe) await cache.delete(url(pfad));
  }));
}

self.addEventListener('activate', (e) => e.waitUntil((async () => {
  await aufraeumen(() => true);
  await self.clients.claim();
})()));

self.addEventListener('message', (e) => {
  if (e.data === 'aktivieren') self.skipWaiting();
  // Ein gerade abgelöster Service Worker darf den Cache des neuen nicht löschen.
  if (e.data === 'aufraeumen') {
    e.waitUntil(aufraeumen(() => !!self.serviceWorker && self.serviceWorker.state === 'activated'));
  }
  if (e.data === 'nachpruefen') {
    e.waitUntil(nachpruefen().catch(() => {}).then(() => e.ports[0].postMessage('fertig')));
  }
  if (e.data === 'fenster') {
    const port = e.ports[0];
    // Andere Seiten unter derselben Herkunft zählen nicht.
    e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true })
      .then((c) => port.postMessage(c.filter((f) => f.url.startsWith(self.registration.scope)).length)));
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
    e.respondWith(antworten('index.html', r));
    return;
  }
  if (!(pfad in DATEIEN.kern) && !(pfad in DATEIEN.zusatz)) return;
  e.respondWith(antworten(pfad, r));
});

/// Die Seite aus dem Cache darf sich so wenig in fremde Seiten einbetten lassen
/// wie die vom Server. Im Meta-Tag wirkt „frame-ancestors“ nicht.
function alsSeite(antwort) {
  return new Response(antwort.body, {
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy': "frame-ancestors 'none'",
      'x-frame-options': 'DENY',
      'cross-origin-opener-policy': 'same-origin',
    },
  });
}

async function antworten(pfad, anfrage) {
  const { antwort, ausNetz } = await finden(pfad, anfrage);
  return pfad === 'index.html' && !ausNetz ? alsSeite(antwort) : antwort;
}

async function finden(pfad, anfrage) {
  const cache = await caches.open(CACHE);
  const treffer = await cache.match(url(pfad));
  // Sind die Seite selbst oder pwa.js beschädigt, läuft auch die Reparatur nicht.
  // Beide sind klein, deshalb hier bei jedem Aufruf nachrechnen.
  if (treffer && (!['index.html', 'pwa.js'].includes(pfad)
      || await pruefsumme(await treffer.clone().arrayBuffer()) === DATEIEN.kern[pfad])) return { antwort: treffer };
  try {
    const antwort = await laden(pfad, DATEIEN.kern[pfad] ?? DATEIEN.zusatz[pfad]);
    await cache.put(url(pfad), antwort.clone());
    return { antwort };
  } catch (_) {
    // Zum Beispiel die Anmeldeseite, unverändert.
    return { antwort: await fetch(anfrage), ausNetz: true };
  }
}
