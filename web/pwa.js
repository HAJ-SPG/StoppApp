// Service Worker und Installationsangebot. Läuft vor Flutter, weil der Browser
// das Angebot schon beim Laden der Seite meldet.
// Gegenstück in Dart: lib/plattform/umgebung_web.dart
(function () {
  'use strict';
  let angebot = null;
  let registrierung = null;
  let ladeNeu = false;
  let beiAenderung = null;
  // Eine neue Fassung ist aktiv, dieser Tab läuft aber noch mit der alten.
  let veraltet = false;
  // Hält dieser Tab die Sperre, also die Daten? Setzt umgebung_web.dart.
  let haeltDaten = () => false;
  let wartenAbbrechen = () => {};
  const melden = () => { if (beiAenderung) beiAenderung(); };

  window.addEventListener('beforeinstallprompt', (e) => {
    e.preventDefault();
    angebot = e;
    melden();
  });
  window.addEventListener('appinstalled', () => { angebot = null; melden(); });

  // Merkt sich die eigenen Worker. drift gibt sie nicht heraus, die App muss einen
  // hängenden aber beenden können (umgebung_web.dart).
  const EchterWorker = window.Worker;
  let neueWorker = [];
  if (EchterWorker) {
    window.Worker = class extends EchterWorker {
      constructor(...a) { super(...a); neueWorker.push(this); }
    };
  }

  window.stoppappPwa = {
    /// Liefert eine Funktion, die alle seit dem letzten Aufruf gestarteten Worker beendet.
    workerNehmen() {
      const meine = neueWorker;
      neueWorker = [];
      return () => meine.forEach((w) => w.terminate());
    },
    get installBereit() { return angebot !== null; },
    get neueVersion() { return veraltet || !!(registrierung && registrierung.waiting); },
    set beiAenderung(f) { beiAenderung = f; },
    set haeltDaten(f) { haeltDaten = f; },
    set wartenAbbrechen(f) { wartenAbbrechen = f; },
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

  // Bricht das Laden ab, bliebe sonst nur das Symbol stehen. Steht hier und nicht in
  // flutter_bootstrap.js, weil auch diese Datei fehlen kann.
  function gescheitert(text) {
    const huelle = document.getElementById('start');
    if (!huelle || huelle.querySelector('button')) return;
    const absatz = document.createElement('p');
    absatz.textContent = typeof text === 'string' ? text
      : 'Die StoppApp konnte nicht geladen werden. Prüfe die Verbindung und versuche es noch einmal.';
    const knopf = document.createElement('button');
    knopf.textContent = 'Neu laden';
    knopf.onclick = async () => {
      knopf.disabled = true;
      await reparieren();
      location.reload();
    };
    absatz.append(knopf);
    huelle.append(absatz);
    // Hinter der Anmeldung kommt ohne sie auch keine neue Datei. sw.js liegt nie im Cache.
    fetch('sw.js', { cache: 'no-store' }).then((r) => {
      if (r.status !== 403) return;
      const anmelden = document.createElement('button');
      anmelden.textContent = 'Anmelden';
      anmelden.onclick = () => { location.href = new URL('anmelden', document.baseURI).href; };
      absatz.append(anmelden);
    }).catch(() => {});
  }
  window.stoppappPwa.gescheitert = gescheitert;
  window.stoppappPwa.reparieren = reparieren;
  // Fehler beim Laden eines Scripts steigen nicht auf, deshalb schon beim Einfangen.
  // Ein beschädigtes Script meldet sich mit seiner Adresse. Startet die App trotzdem,
  // verschwindet die Meldung mit dem Symbol.
  window.addEventListener('error', (e) => {
    if (e.target instanceof HTMLScriptElement || (e.filename || '').startsWith(document.baseURI)) gescheitert();
  }, true);
  // Fehlt eine Datei der Engine, bleibt initializeEngine ohne Ergebnis hängen.
  window.addEventListener('unhandledrejection', gescheitert);
  // Bleibt der Start ohne Fehler hängen. Beim ersten Mal wird noch geladen.
  setTimeout(() => gescheitert('Das Laden dauert ungewöhnlich lange. Wenn nichts mehr passiert, lade die Seite neu.'),
    navigator.serviceWorker && navigator.serviceWorker.controller ? 20000 : 90000);

  /// Lässt den Service Worker beschädigte Dateien aussortieren. Sie kommen dann neu aus dem Netz.
  function reparieren() {
    return new Promise((fertig) => {
      const aktiver = navigator.serviceWorker && navigator.serviceWorker.controller;
      if (!aktiver) { fertig(); return; }
      const kanal = new MessageChannel();
      kanal.port1.onmessage = fertig;
      setTimeout(fertig, 5000);
      aktiver.postMessage('nachpruefen', [kanal.port2]);
    });
  }

  if (!('serviceWorker' in navigator)) return;
  const sw = navigator.serviceWorker;
  let gesteuert = sw.controller !== null;
  sw.addEventListener('controllerchange', () => {
    // Der allererste Service Worker ersetzt nichts.
    if (!gesteuert && !ladeNeu) { gesteuert = true; return; }
    if (ladeNeu) {
      ladeNeu = false;
      // Kurz warten, damit sich kein anderer Tab die Daten holt (siehe unten).
      setTimeout(() => location.reload(), 500);
      return;
    }
    if (haeltDaten()) { veraltet = true; melden(); return; }
    // Ein wartender Tab stellt sich hinten an und kommt mit der neuen Fassung wieder.
    wartenAbbrechen();
    setTimeout(() => {
      if (haeltDaten()) { veraltet = true; melden(); } else location.reload();
    }, 4000);
  });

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
    // Nach hartem Neuladen steuert kein Service Worker die Seite, es gibt ihn aber.
    if (r && r.active) gesteuert = true;
    if (!r || !r.waiting || !r.active) return;
    // Anderen Tabs nicht die Dateien unter den Füßen wegziehen.
    if (!(await alleine(r.active))) return;
    await new Promise((fertig) => {
      const uebernommen = () => { clearTimeout(ende); location.reload(); };
      const ende = setTimeout(() => {
        // Ab jetzt läuft die App, dann nicht mehr ungefragt neu laden.
        sw.removeEventListener('controllerchange', uebernommen);
        fertig();
      }, 3000);
      sw.addEventListener('controllerchange', uebernommen, { once: true });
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
      // Reste einer gescheiterten Fassung, nur im aktiven Service Worker.
      if (registrierung.active && registrierung.active.state === 'activated') {
        registrierung.active.postMessage('aufraeumen');
      }
    } catch (e) {
      // Ohne Service Worker (z. B. „flutter run“) läuft die App nur online.
      console.info('Kein Service Worker:', e.message);
    }
  });
})();
