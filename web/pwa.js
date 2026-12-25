// Service Worker und Installationsangebot. Läuft vor Flutter, weil der Browser
// das Angebot schon beim Laden der Seite meldet.
// Gegenstück in Dart: lib/plattform/umgebung_web.dart
(function () {
  'use strict';
  let angebot = null;
  let registrierung = null;
  let ladeNeu = false;
  let beiAenderung = null;
  const melden = () => { if (beiAenderung) beiAenderung(); };

  window.addEventListener('beforeinstallprompt', (e) => {
    e.preventDefault();
    angebot = e;
    melden();
  });
  window.addEventListener('appinstalled', () => { angebot = null; melden(); });

  window.stoppappPwa = {
    get installBereit() { return angebot !== null; },
    get neueVersion() { return !!(registrierung && registrierung.waiting); },
    set beiAenderung(f) { beiAenderung = f; },
    async installieren() {
      if (!angebot) return;
      const a = angebot;
      angebot = null;
      a.prompt();
      await a.userChoice;
    },
    neueVersionLaden() {
      if (!registrierung || !registrierung.waiting) { location.reload(); return; }
      ladeNeu = true;
      registrierung.waiting.postMessage('aktivieren');
    },
  };

  if (!('serviceWorker' in navigator)) return;
  const sw = navigator.serviceWorker;
  sw.addEventListener('controllerchange', () => { if (ladeNeu) { ladeNeu = false; location.reload(); } });

  const beobachten = (arbeiter) => {
    if (arbeiter) arbeiter.addEventListener('statechange', melden);
  };
  // Auch bei tagelang offener App nach neuen Fassungen sehen, höchstens einmal je Stunde.
  let zuletzt = Date.now();
  const nachsehen = () => {
    if (document.visibilityState !== 'visible' || !registrierung) return;
    if (Date.now() - zuletzt < 3600000) return;
    zuletzt = Date.now();
    registrierung.update().catch(() => {});
  };
  document.addEventListener('visibilitychange', nachsehen);
  setInterval(nachsehen, 600000);

  // Beim Laden wartet Flutter auf dieses Versprechen (flutter_bootstrap.js).
  // Liegt schon eine neue Fassung bereit, wird sie jetzt übernommen: Es ist noch
  // nichts offen, was gestört werden könnte.
  window.stoppappBereit = (async () => {
    const r = await sw.getRegistration();
    if (!r || !r.waiting || !r.active) return;
    // Anderen Tabs nicht die Dateien unter den Füßen wegziehen.
    if (!(await alleine(r.active))) return;
    await new Promise((fertig) => {
      const ende = setTimeout(fertig, 3000);
      sw.addEventListener('controllerchange', () => { clearTimeout(ende); location.reload(); }, { once: true });
      r.waiting.postMessage('aktivieren');
    });
  })().catch(() => {});

  function alleine(aktiver) {
    return new Promise((fertig) => {
      const kanal = new MessageChannel();
      const ende = setTimeout(() => fertig(false), 1000);
      kanal.port1.onmessage = (e) => { clearTimeout(ende); fertig(e.data <= 1); };
      aktiver.postMessage('fenster', [kanal.port2]);
    });
  }

  window.addEventListener('load', async () => {
    try {
      registrierung = await sw.register('sw.js', { updateViaCache: 'none' });
      beobachten(registrierung.installing);
      registrierung.addEventListener('updatefound', () => beobachten(registrierung.installing));
      melden();
    } catch (e) {
      // Ohne Service Worker (z. B. „flutter run“) läuft die App nur online.
      console.info('Kein Service Worker:', e.message);
    }
  });
})();
