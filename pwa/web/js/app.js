// Start der App: Daten holen, Seiten zeichnen, Zeit weiterlaufen lassen.
import { Dienst } from './dienst.js';
import { AbgleichDienst, netz } from './abgleich.js';
import { abgleichen, alleSchliessen, h, zeichne, zeichnerSetzen } from './dom.js';
import { laufende, zufallsKennung } from './modell.js';
import { oeffnen } from './speicher.js';
import { standNeu } from './stand.js';
import { laufzeitText } from './zeit.js';
import { BEREICHE, app, geheZu, seite, tagGewechselt } from './zustand.js';
import { schriftGeladen, skala } from './teile.js';
import { heute } from './heute.js';
import { kalender } from './kalender.js';
import { ereignisSeite, statistik } from './statistik.js';
import { kette, ketten } from './ketten.js';
import { einstellungen, geraeteLaden, nachAbgleich, streifen } from './einstellungen.js';
import { MIT_ABGLEICH } from './fassung.js';

const wurzel = document.getElementById('app'), pwa = window.stoppappPwa;

// ---------------------------------------------------------------- Zeichnen

let breite = 0, hoehe = 0, offen = null, beobachtet = null;
const rollt = new Map();
const beobachter = new ResizeObserver(([e]) => {
  const { inlineSize: b, blockSize: ho } = e.contentBoxSize[0];
  if (Math.round(b) === breite && Math.round(ho) === hoehe) return;
  breite = Math.round(b); hoehe = Math.round(ho);
  zeichnen();
});

function inhalt([a, id]) {
  if (a === 'einstellungen') return einstellungen();
  if (a === 'ketten') return id === undefined ? ketten() : kette(id);
  if (a === 'statistik') return id === undefined ? statistik() : ereignisSeite(id, breite);
  return a === 'kalender' ? kalender(breite) : heute(breite, hoehe);
}

function zeichnen() {
  if (!app.dienst || app.dienst.geschlossen) return;
  const s = seite(), name = s.join('/'), unter = s.length > 1 || s[0] === 'einstellungen', i = BEREICHE.findIndex(([b]) => b === s[0]);
  const alt = document.getElementById('haupt'), wechsel = offen !== name;
  if (wechsel && offen !== null) rollt.set(offen, alt?.scrollTop ?? 0);
  abgleichen(wurzel, h('div', { key: 'oben', class: 'streifenplatz' }, streifen()),
    h('main', { key: 'haupt', id: 'haupt', class: unter ? 'unter' : '', tabindex: '-1' }, h('div', { key: name, class: 'inhalt' }, inhalt(s))),
    !unter && h('nav', { key: 'nav', class: 'navigation', 'aria-label': 'Bereiche' }, h('img', { class: 'logo', src: 'icons/icon-192.png', alt: '', width: 56, height: 56 }), skala('gross'), h('div', { style: { '--i': i } }, h('i', { class: 'marke' }),
      BEREICHE.map(([b, t]) => h('button', { 'aria-current': b === s[0] ? 'page' : null, onclick: () => geheZu(b) }, t)))));
  const haupt = document.getElementById('haupt');
  // Die Seiten richten sich nach dem Platz, den sie bekommen.
  if (haupt.clientWidth !== breite || haupt.clientHeight !== hoehe) { breite = haupt.clientWidth; hoehe = haupt.clientHeight; zeichnen(); return; }
  if (beobachtet !== haupt) { beobachtet = haupt; beobachter.disconnect(); beobachter.observe(haupt); }
  if (!wechsel) return;
  // Auf „Heute“ liegen unten die Knöpfe, dort erscheint der Hinweis oben.
  document.body.classList.toggle('hinweis-oben', s[0] === 'heute');
  // Zurück aus einer Unterseite steht die Liste wieder dort, wo sie war.
  haupt.scrollTop = offen?.startsWith(`${name}/`) || offen === 'einstellungen' ? rollt.get(name) ?? 0 : 0;
  if (offen !== null && (unter || offen.includes('/') || offen === 'einstellungen')) haupt.focus({ preventScroll: true });
  if (name === 'einstellungen') geraeteLaden();
  offen = name;
}

// ---------------------------------------------------------------- Zeit

let takt = null, tag = null;
/** Einmal je Sekunde, solange etwas läuft und die App zu sehen ist, sonst alle 20 Sekunden wegen des Tageswechsels. */
function ticken() {
  clearTimeout(takt);
  if (document.visibilityState !== 'visible' || app.dienst.geschlossen) return;
  const { dienst } = app, neu = dienst.heute;
  if (neu !== tag) { dienst.tagesSicherstellen(); tagGewechselt(tag, neu); tag = neu; zeichne(); }
  const m = laufende(dienst.daten);
  if (m && seite()[0] === 'heute') zeichne();
  else if (m) for (const el of document.querySelectorAll('[data-seit]')) el.textContent = laufzeitText(dienst.jetzt - Number(el.dataset.seit));
  else if (seite()[0] === 'einstellungen') zeichne();
  const rest = m ? 1000 - ((((dienst.jetzt - m.start) % 1000) + 1000) % 1000) : 20000;
  takt = setTimeout(ticken, rest + 5);
}

// ---------------------------------------------------------------- Ein Tab arbeitet

const SPERRE = 'stoppapp-pwa-daten', kanal = 'BroadcastChannel' in window ? new BroadcastChannel(SPERRE) : null;
let freigeben = null;

/** Holt die Daten für diesen Tab. Ohne Web Locks (sehr alte Browser) gibt es keine Sperre. */
function sperren(o = {}) {
  if (!navigator.locks) return Promise.resolve(true);
  return new Promise((ja) => {
    navigator.locks.request(SPERRE, o, (l) => {
      if (!l) { ja(false); return undefined; }
      ja(true);
      return new Promise((f) => { freigeben = f; });
    }).catch(() => { if (freigeben) abgegeben(); else ja(false); });
  });
}
/** Ein anderer Tab hat übernommen. */
function abgegeben() {
  if (!app.dienst || app.dienst.geschlossen) return;
  const offenGeblieben = !app.dienst.allesGespeichert;
  app.abgleich?.beenden();
  app.dienst.schliessen();
  freigeben = null;
  alleSchliessen();
  andererTab(offenGeblieben);
}
if (kanal) {
  kanal.onmessage = async (e) => {
    if (e.data !== 'abgeben' || !freigeben || !app.dienst) return;
    await app.dienst.gespeichert;
    const f = freigeben;
    abgegeben();
    f?.();
  };
}
function andererTab(verlust = false) {
  meldung('Die StoppApp läuft in einem anderen Tab oder Fenster. Damit keine Messung verloren geht, arbeitet immer nur eines davon.'
    + (verlust ? ' Die letzte Änderung hier wurde vielleicht nicht gespeichert. Sieh nach, ob sie fehlt.' : ''), 'Hier weitermachen', async () => {
    kanal?.postMessage('abgeben');
    const ab = new AbortController(), uhr = setTimeout(() => ab.abort(), 3000);
    const ok = await sperren({ signal: ab.signal });
    clearTimeout(uhr);
    if (ok || await sperren({ steal: true })) starten();
  });
}
function meldung(text, knopf, tun) {
  const start = document.createElement('div');
  start.className = 'meldung';
  abgleichen(start, h('img', { src: 'icons/icon-192.png', alt: '', width: 96, height: 96 }), h('p', null, text), h('button', { class: 'voll', onclick: (e) => { e.currentTarget.disabled = true; tun(); } }, knopf));
  pwa?.gestartet();
  wurzel.replaceChildren(start);
  offen = null;
}

// ---------------------------------------------------------------- Start

async function starten() {
  let speicher = null, daten;
  try {
    speicher = await oeffnen();
    daten = await speicher.laden();
  } catch (e) {
    console.error(e);
    // Nur wenn es nie Daten gab, geht es ohne Speicher weiter. Sonst sähe es aus, als wären sie weg.
    let hatte = true;
    try { hatte = localStorage.getItem('stoppapp.benutzt') !== null; } catch { hatte = false; }
    if (hatte) {
      meldung('Der Browser konnte die gespeicherten Daten nicht öffnen. Es wurde nichts gelöscht. Prüfe die Verbindung, schließe andere Tabs der StoppApp und lade die Seite neu. Hilft das nicht, ist vielleicht der Speicher des Geräts voll.', 'Neu laden', () => location.reload());
      return;
    }
    speicher = null;
  }
  if (speicher) { try { localStorage.setItem('stoppapp.benutzt', 'ja'); } catch { /* geht auch ohne */ } }
  const dienst = new Dienst({ daten, speicher });
  if (MIT_ABGLEICH && !dienst.daten.abgleich) dienst.abgleichStandSetzen(standNeu(zufallsKennung()));
  app.dienst = dienst;
  const beiHinweis = (l) => { app.hinweise = [...app.hinweise, ...l]; zeichne(); };
  dienst.beiHinweis = beiHinweis;
  tag = null;
  Object.assign(app.kalender, { tag: null, monat: null });
  wurzel.replaceChildren();
  breite = 0;
  offen = null;
  ticken();
  zeichnen();
  dienst.beobachten(() => { zeichne(); planen(); });
  if (MIT_ABGLEICH) {
    app.netz = netz;
    app.abgleich = new AbgleichDienst({ dienst, netz, beiHinweis });
    app.abgleich.beobachten(() => { zeichne(); nachAbgleich(); });
    zeichne();
  }
  pwa?.gestartet();
  navigator.storage?.persist?.().catch(() => {});
}
/** Nach Start oder Stopp soll der Takt zur neuen Messung passen. */
let zuletztLief = null;
function planen() {
  const id = laufende(app.dienst.daten)?.id ?? null;
  if (id !== zuletztLief) { zuletztLief = id; queueMicrotask(ticken); }
}

zeichnerSetzen(zeichnen);
if (pwa) { pwa.beiAenderung = zeichne; pwa.haeltDaten = () => freigeben !== null; }
window.addEventListener('popstate', () => { alleSchliessen(); zeichne(); });
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState !== 'visible' || !app.dienst) return;
  ticken();
  app.abgleich?.wiederDa();
});
window.addEventListener('online', () => app.abgleich?.wiederDa());
document.fonts?.ready.then(() => { schriftGeladen(); zeichne(); });

await pwa?.bereit;
// Beim Neuladen gibt die alte Seite die Daten manchmal erst einen Augenblick später frei.
const frei = new AbortController(), geduld = setTimeout(() => frei.abort(), 800), meine = await sperren({ signal: frei.signal });
clearTimeout(geduld);
if (meine) starten(); else andererTab();
