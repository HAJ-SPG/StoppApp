// „Heute“: der große Knopf (Fokus) und die Zeitleiste.
import { ansagen, h, sheet } from './dom.js';
import { dauer } from './auswertung.js';
import { ereignisName } from './modell.js';
import { tageskette, waehlbar } from './tageslauf.js';
import { MIN, datumKopf, datumSchmal, dauerText, laufzeitText, uhrzeitText } from './zeit.js';
import {
  aktion, bandReihe, bandZeile, einpassen, ereignisSheet, kettenChip, kettenSheet, leer, sheetKopf, symbolKnopf, zeichen, zeile,
} from './teile.js';
import { neueKette } from './ketten.js';
import { app, geheZu, ansichtSetzen } from './zustand.js';

const ohneKetten = (d) => d.ketten.size === 0;
const messungOhneKette = (d) => (d.messungen.size ? 'Nächste Messung' : 'Erste Messung');
/** Der zweite Klick eines Doppelklicks soll nicht gleich wieder umschalten. */
const zuletzt = {};
function doppelt(was) {
  const jetzt = performance.now(), d = jetzt - (zuletzt[was] ?? -1e9) < 500;
  if (!d) zuletzt[was] = jetzt;
  return d;
}

// ---------------------------------------------------------------- Aktionen

function knopf() {
  const { dienst } = app, z = dienst.zustand;
  if (z.modus === 'keineKette') return ohneKetten(dienst.daten) ? einschieben() : ketteWaehlen();
  if (z.modus === 'erledigt') return einschieben();
  if (doppelt('knopf')) return;
  if (!aktion(dienst, () => dienst.knopfDruecken(), null)) return;
  navigator.vibrate?.(15);
  const d = dienst.daten;
  if (!z.laufend) { ansagen(`${ereignisName(d, dienst.zustand.laufend.ereignisId)} läuft`); return; }
  const m = d.messungen.get(z.laufend.id), n = dienst.zustand.naechstesId;
  ansagen(`${ereignisName(d, m.ereignisId)} gestoppt, ${dauerText(dauer(m))}.${n === null ? '' : ` Als Nächstes: ${ereignisName(d, n)}`}`);
}

async function ketteWaehlen() {
  const { dienst } = app, { heute } = dienst;
  const wahl = await kettenSheet(dienst.daten, {
    titel: 'Kette für heute wählen', unter: 'Gilt nur für heute. Die Wochenregel bleibt unverändert.',
    wochenregel: tageskette(dienst.daten, heute).quelle === 'ausnahme', neu: true, aktuell: dienst.daten.tageslaeufe.get(heute)?.ketteId,
  });
  if (wahl === undefined) return;
  // Eine neue nicht gleich für heute setzen: Der Tageslauf wäre ein Schnappschuss ohne Schritte.
  if (wahl === 'neu') { neueKette(); return; }
  if (wahl === 'wochenregel') aktion(dienst, () => dienst.wochenregelVerwenden([heute]), 'Wochenregel für heute');
  else aktion(dienst, () => dienst.ketteFuerTageSetzen([heute], wahl), wahl === null ? 'Heute keine Kette' : `Kette für heute: ${dienst.daten.ketten.get(wahl)?.name}`);
}

function ueberspringen() {
  if (doppelt('ueberspringen')) return;
  const { dienst } = app, id = dienst.zustand.naechstesId;
  aktion(dienst, () => dienst.ueberspringen(), `„${id === null ? '' : ereignisName(dienst.daten, id)}“ übersprungen`);
}

async function einschieben() {
  const { dienst } = app;
  const w = await ereignisSheet(dienst.daten, { titel: ohneKetten(dienst.daten) ? 'Was willst du messen?' : 'Einschieben' });
  if (!w) return;
  if (w.neu) aktion(dienst, () => dienst.einschiebenNeu(w.neu), `„${w.neu}“ läuft`);
  else aktion(dienst, () => dienst.einschieben(w.id), `„${ereignisName(dienst.daten, w.id)}“ läuft`);
}

async function naechstesWaehlen() {
  const { dienst } = app;
  const pos = await sheet((zu) => {
    const z = dienst.zustand;
    return h('div', null, sheetKopf('Nächstes wählen', zu, 'Der große Knopf startet dann diesen Schritt.'), h('div', { class: 'liste' },
      z.schritte.filter(waehlbar).map((s) => zeile(h('i', { class: `nummer${s.position === z.naechster ? ' an' : ''}` }, s.position + 1), ereignisName(dienst.daten, s.ereignisId), () => zu(s.position), {
        key: s.position, klasse: s.status === 'uebersprungen' ? 'gestrichen' : '', unten: s.status === 'uebersprungen' && 'übersprungen',
        rechts: s.position === z.naechster && h('span', { role: 'img', 'aria-label': 'ausgewählt' }, zeichen('haken')),
      }))));
  });
  if (pos !== undefined) aktion(dienst, () => dienst.naechstesWaehlen(pos), null);
}

async function zeitKorrigieren() {
  const { dienst } = app;
  const los = await sheet((zu) => {
    const reihe = (titel, moeglich, tun) => h('section', { class: 'rand' }, h('h3', null, titel), h('div', { class: 'knoepfe links' },
      [2, 5, 10, 15, 30].map((m) => h('button', { class: 'umriss zahl', disabled: !moeglich(m * MIN), onclick: () => zu(() => tun(m)) }, `${m} Min`))));
    return h('div', null, sheetKopf('Zeit korrigieren', zu),
      reihe('Gestoppt vor', (ms) => dienst.kannGestopptVor(ms), (m) => aktion(dienst, () => dienst.gestopptVor(m * MIN), `Gestoppt vor ${m} Min`)),
      reihe('Begonnen vor', () => true, (m) => aktion(dienst, () => dienst.begonnenVor(m * MIN), 'Start korrigiert')),
      h('div', { class: 'liste' }, zeile(zeichen('korb'), 'Messung verwerfen', () => zu(() => aktion(dienst, () => dienst.verwerfen(), 'Messung verworfen')), { klasse: 'gefahrzeile' })));
  });
  los?.();
}

// ---------------------------------------------------------------- Ansicht

export function heute(breite, hoehe) {
  const z = app.dienst.zustand, beide = breite >= 680 && hoehe >= 420, fokus = app.ansicht === 'fokus';
  return h('div', { class: `heute${beide ? ' beide' : ''}` }, kopf(z, beide, breite),
    (beide || fokus) && fokusAnsicht(z, beide ? breite * 6 / 11 : breite, hoehe - 64, beide),
    (beide || !fokus) && zeitleiste(z, !beide));
}

function kopf(z, beide, breite) {
  const d = app.dienst.daten, k = d.ketten.get(z.lauf?.ketteId), fokus = app.ansicht === 'fokus';
  return h('header', { class: 'kopf' }, h('h1', null, breite < 480 ? datumSchmal(z.tag) : datumKopf(z.tag)),
    kettenChip({ name: z.lauf?.ketteName ?? null, farbe: k?.farbe ?? null, warnung: z.modus === 'keineKette' && !ohneKetten(d), onclick: ketteWaehlen }),
    !beide && symbolKnopf(fokus ? 'leiste' : 'fokus', fokus ? 'Zeitleiste' : 'Fokus', () => ansichtSetzen(fokus ? 'zeitleiste' : 'fokus')),
    symbolKnopf('zahnrad', 'Einstellungen', () => geheZu('einstellungen')));
}

const ohneKetteText = (z) => (z.lauf ? `„${z.lauf.ketteName}“ hat noch keine Schritte` : 'Heute ist keine Kette geplant');
/** Zeile darüber und großer Text. */
function titel(z, d) {
  if (z.modus === 'bereit') return ['ALS NÄCHSTES', ereignisName(d, z.naechstesId)];
  if (z.modus === 'laeuft') return ['LÄUFT', ereignisName(d, z.laufend.ereignisId)];
  if (z.modus === 'erledigt') return [null, 'Fertig für heute'];
  if (!ohneKetten(d)) return [null, ohneKetteText(z)];
  if (app.wirdGeholt()) return [null, 'Deine Daten werden geholt …'];
  const m = z.messungen.filter((x) => x.stopp !== null).at(-1);
  return m ? ['GEMESSEN', `${ereignisName(d, m.ereignisId)}: ${dauerText(dauer(m))}`] : [null, 'Miss, wie lange etwas dauert'];
}
const bandArt = (z, s) => {
  if (s.status === 'erledigt') return 'gemessen';
  if (s.status === 'laeuft') return 'laeuft';
  if (s.position === z.naechster && (s.status === 'uebersprungen' || !z.laufend)) return 'naechstes';
  return s.status;
};

function aktionen(z, d) {
  const k = (text, onclick) => h('button', { class: 'umriss', onclick }, text);
  if (z.modus === 'laeuft') return h('div', { class: 'aktionen' }, k('Zeit korrigieren', zeitKorrigieren));
  if (z.modus === 'keineKette' && ohneKetten(d)) {
    return h('div', { class: 'aktionen' }, h('p', { class: 'leise' }, 'Oder lege zuerst fest, was du an einem Tag der Reihe nach machst:'), k('Neue Kette anlegen', neueKette));
  }
  return h('div', { class: 'aktionen' }, z.naechster !== null && k('Überspringen', ueberspringen), k('Einschieben', einschieben), z.schritte.some(waehlbar) && k('Nächstes wählen', naechstesWaehlen));
}

function fokusAnsicht(z, breite, hoehe, beide) {
  const d = app.dienst.daten, [vor, name] = titel(z, d), rand = beide ? 32 : 20, innen = breite - 2 * rand;
  const flach = hoehe < 400 && innen >= 420;
  const g = Math.round(Math.max(flach ? 140 : 168, Math.min(flach ? 300 : 340, flach ? Math.min(hoehe - 150, innen * 0.42) : Math.min(innen * 0.72, hoehe * 0.44))));
  const max = name.length > 28 ? 38 : name.length > 16 ? 48 : 64;
  // Hochwischen führt zur Zeitleiste.
  let y0 = null;
  const wischen = beide ? {} : {
    ontouchstart: (e) => { y0 = e.touches.length === 1 ? e.touches[0].clientY : null; },
    ontouchend: (e) => {
      const m = e.currentTarget.closest('#haupt');
      if (y0 !== null && y0 - e.changedTouches[0].clientY > 70 && m.scrollTop + m.clientHeight >= m.scrollHeight - 2) ansichtSetzen('zeitleiste');
      y0 = null;
    },
  };
  return h('section', { key: 'fokus', class: `fokus${flach ? ' flach' : ''}`, ...wischen, style: { '--g': `${g}px` } },
    z.schritte.length > 0 && h('div', { class: 'fortschritt' }, bandReihe(z.schritte.map((s) => bandArt(z, s))),
      h('p', { class: 'leise' }, `${z.erledigt} von ${z.schritte.length} erledigt${z.danachId === null ? '' : ` · Danach: ${ereignisName(d, z.danachId)}`}`)),
    h('div', { class: 'mitte' },
      h('div', { class: 'name' }, vor && h('p', { class: `vorspann${z.modus === 'laeuft' ? ' rot' : ''}` }, vor), h('h2', { ref: einpassen(flach ? Math.min(max, 44) : max) }, name)),
      geraet(z, d, name, g, breite - rand - g)),
    aktionen(z, d));
}

const STRICHE = Array.from({ length: 60 }, (_, i) => {
  const w = (i / 30 - 0.5) * Math.PI, p = (r) => [50 + Math.cos(w) * r, 50 + Math.sin(w) * r].map((x) => x.toFixed(2)), [x1, y1] = p(46.5), [x2, y2] = p(i % 5 ? 43.75 : 41.5);
  return { x1, y1, x2, y2 };
});
const JE_SEKUNDE = 5;

/** Der große Knopf: ein Maßband. Beim Start fährt das Band aus und rückt jede Sekunde einen Strich weiter. */
function geraet(z, d, name, g, frei) {
  const erster = z.modus === 'keineKette' && ohneKetten(d), laeuft = z.modus === 'laeuft';
  const art = laeuft ? 'laeuft' : z.modus === 'bereit' || erster ? 'bereit' : 'ruht';
  const ms = laeuft ? dauer(z.laufend, app.dienst.jetzt) : 0, sek = Math.max(0, Math.floor(ms / 1000));
  const [text, ansage] = laeuft ? [[h('b', { class: 'zeit' }, laufzeitText(ms)), h('span', { class: 'seit' }, `seit ${uhrzeitText(z.laufend.start)}`), h('b', { class: 'stopp' }, 'Stopp')], `Stopp, ${name} läuft seit ${uhrzeitText(z.laufend.start)}`]
    : z.modus === 'bereit' ? [h('b', { class: 'start' }, 'Start'), `Start, ${name}`]
      : erster ? [h('b', { class: 'zwei' }, messungOhneKette(d)), messungOhneKette(d)]
        : z.modus === 'erledigt' ? [h('b', { class: 'zwei' }, '+ Extra-Ereignis'), 'Extra-Ereignis'] : [h('b', { class: 'zwei' }, 'Kette wählen'), 'Kette wählen'];
  // Die Spitze läuft nur bis knapp hinter den Rand, die Striche rücken weiter.
  const weg = laeuft ? Math.min(frei + 40, sek * JE_SEKUNDE + 14) : 0, zug = laeuft ? sek * JE_SEKUNDE + 14 : 0;
  const bh = g * 0.2, striche = [];
  for (let s = Math.max(0, sek - Math.ceil((frei + 30) / JE_SEKUNDE)); s <= sek + 1; s++) {
    const l = bh * 0.42 * (s % 10 ? (s % 5 ? 0.4 : 0.7) : 1), x = -12 - s * JE_SEKUNDE;
    striche.push(h('line', { key: `s${s}`, x1: x, x2: x, y1: 0, y2: l }));
    if (s && s % 10 === 0) striche.push(h('text', { key: `t${s}`, x, y: bh * 0.8, class: s % 60 ? null : 'minute' }, s % 60 ? s % 60 : `${s / 60}′`));
  }
  return h('div', { class: `geraet ${art}` },
    h('div', { class: 'auszug', 'aria-hidden': 'true' }, art !== 'ruht' && h('div', { class: 'streifen', style: { transform: `translateX(${weg}px)` } }, h('i', { class: 'spitze' })),
      art !== 'ruht' && h('svg', { class: 'striche', key: laeuft ? z.laufend.id : 'zu', style: { 'font-size': `${bh * 0.3}px` } }, h('g', { style: { transform: `translateX(${22 + zug}px)` } }, striche))),
    h('button', { class: 'knopf', 'aria-label': ansage, onclick: knopf },
      h('svg', { viewBox: '0 0 100 100', 'aria-hidden': 'true' }, STRICHE.map((p, i) => h('line', { ...p, class: laeuft && i <= sek % 60 ? 'an' : null })), h('circle', { cx: 50, cy: 50, r: 38 })),
      h('span', { class: 'aufschrift' }, text)));
}

// ---------------------------------------------------------------- Zeitleiste

const eintrag = (name, { unten = null, rechts = null, klasse = '' } = {}) => [h('span', { class: `eintrag ${klasse}` }, h('b', null, name), unten && h('small', null, unten)), rechts];
const extra = (m) => (m.schrittPosition === null ? ' · eingeschoben' : '');

function zeitleiste(z, mitKnopf) {
  const { dienst } = app, d = dienst.daten, { jetzt } = dienst;
  const zeilen = [
    ...z.messungen.filter((m) => m.stopp !== null).map((m) => bandZeile('gemessen', { key: m.id, dauer: dauer(m) }, eintrag(ereignisName(d, m.ereignisId), {
      unten: `${uhrzeitText(m.start)}–${uhrzeitText(m.stopp)}${extra(m)}`, rechts: h('span', { class: 'wert' }, dauerText(dauer(m))),
    }))),
    ...(z.laufend ? [z.laufend] : []).map((m) => bandZeile('laeuft', { key: m.id, dauer: dauer(m, jetzt) }, eintrag(ereignisName(d, m.ereignisId), {
      unten: `seit ${uhrzeitText(m.start)}${extra(m)}`, rechts: h('span', { class: 'live', 'data-seit': m.start }, laufzeitText(jetzt - m.start)),
    }))),
    ...z.schritte.filter(waehlbar).map((s) => {
      const dran = s.position === z.naechster, weg = s.status === 'uebersprungen';
      return bandZeile(bandArt(z, s), { key: `s${s.position}`, onclick: dran ? null : () => aktion(dienst, () => dienst.naechstesWaehlen(s.position), null) },
        eintrag(ereignisName(d, s.ereignisId), { unten: weg && 'übersprungen', klasse: `${weg ? 'gestrichen' : ''}${dran ? '' : ' matt'}`, rechts: dran && h('span', { class: 'etikett' }, 'NÄCHSTES') }));
    }),
  ];
  return h('section', { key: 'leiste', class: 'zeitleiste' }, h('h2', null, 'Zeitleiste'),
    h('div', { class: 'zeilen' }, zeilen.length ? zeilen : leer(z.modus !== 'keineKette' ? 'Noch nichts gemessen.' : ohneKetten(d) ? 'Hier erscheint, was du heute misst.'
      : `${ohneKetteText(z)}. Wähle eine Kette oder schiebe ein Ereignis ein.`)),
    mitKnopf && leiste(z, d));
}

function leiste(z, d) {
  const erster = z.modus === 'keineKette' && ohneKetten(d);
  const [text, art, was] = z.modus === 'bereit' ? ['Start', 'bereit', `${ereignisName(d, z.naechstesId)} starten`] : z.modus === 'laeuft' ? ['Stopp', 'laeuft', `${ereignisName(d, z.laufend.ereignisId)} stoppen`]
    : erster ? ['Los', 'bereit', messungOhneKette(d)] : z.modus === 'keineKette' ? ['Wählen', 'ruht', 'Kette für heute wählen'] : ['+', 'ruht', 'Extra-Ereignis'];
  const k = (t, onclick) => h('button', { class: 'klein', onclick }, t);
  return h('footer', { class: 'leiste' }, h('button', { class: `rund ${art}`, 'aria-label': was, onclick: knopf }, text), h('div', null, h('b', null, was),
    h('p', null, z.modus === 'laeuft' ? k('Zeit korrigieren', zeitKorrigieren) : [z.naechster !== null && k('Überspringen', ueberspringen), k('Einschieben', einschieben)])));
}
