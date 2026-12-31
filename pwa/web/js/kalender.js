// „Kalender“: Monat, Tagesprotokoll, Kettenzuweisung und Messungen bearbeiten.
import { ansagen, fehlerZeigen, gemerkt, h, hinweis, sheet, zeichne } from './dom.js';
import { FachFehler, ereignisName, kettenSortiert } from './modell.js';
import { dauer, tageText, tagesProtokoll } from './auswertung.js';
import { kalenderKette } from './tageslauf.js';
import {
  MIN, WOCHENTAG_KURZ, WOCHENTAG_LANG, datumKopf, datumLang, datumVon, dauerText, laufzeitText, monatJahr, plusTage, tageZwischen, tagesBeginn, teile, uhrzeitBearbeiten, uhrzeitText, wochentag,
} from './zeit.js';
import { aktion, bandReihe, bandWahl, bandZeile, ereignisSheet, kettenChip, kettenSheet, kf, plusKnopf, punkt, seitenTitel, sheetKopf, symbolKnopf, zeichen, zeile } from './teile.js';
import { app } from './zustand.js';

export function kalender(breite) {
  const { dienst, kalender: k } = app, d = dienst.daten;
  const zwei = breite >= 680;
  return h('div', { class: `kalender${zwei ? ' zwei' : ''}` },
    h('div', { class: 'raster' }, seitenTitel('Kalender', h('button', { class: 'umriss', onclick: wochenregel }, 'Wochenregel')),
      bandWahl([['tag', 'Tag'], ['auswaehlen', 'Auswählen'], ['vonbis', 'Von–bis']], k.modus, (m) => { Object.assign(k, { modus: m, mehrere: new Set(), start: null }); zeichne(); }, 'Auswahl'),
      monat(d), legende(d)),
    k.modus === 'tag' ? protokoll(k.tag) : h('p', { class: 'anleitung' }, k.modus === 'auswaehlen' ? 'Tippe einzelne Tage an.' : k.start ? 'Tippe den letzten Tag an.' : 'Tippe den ersten Tag an.'),
    k.mehrere.size > 0 && h('footer', { class: 'auswahl' }, h('b', { 'aria-live': 'polite' }, tageText(k.mehrere.size)),
      h('button', { class: 'text', onclick: leeren }, 'Leeren'), h('button', { class: 'voll', onclick: zuweisen }, 'Kette …')));
}

function leeren() { Object.assign(app.kalender, { mehrere: new Set(), start: null }); zeichne(); }

function antippen(t) {
  const k = app.kalender;
  if (k.modus === 'tag') k.tag = t;
  else if (k.modus === 'auswaehlen') { const m = new Set(k.mehrere); if (!m.delete(t)) m.add(t); k.mehrere = m; }
  else if (!k.start) { k.start = t; k.mehrere = new Set([t]); }
  else {
    const [a, b] = [k.start, t].sort();
    k.mehrere = new Set(Array.from({ length: tageZwischen(a, b) + 1 }, (_, i) => plusTage(a, i)));
    k.start = null;
  }
  zeichne();
}

async function zuweisen() {
  const { dienst } = app, tage = [...app.kalender.mehrere].sort(), n = tageText(tage.length);
  const w = await kettenSheet(dienst.daten, { titel: `${n}: Kette`, wochenregel: tage.some((t) => dienst.daten.tagesausnahmen.has(t)) });
  if (w === undefined) return;
  const ok = w === 'wochenregel' ? aktion(dienst, () => dienst.wochenregelVerwenden(tage), `${n}: Wochenregel`)
    : aktion(dienst, () => dienst.ketteFuerTageSetzen(tage, w), `${n}: ${w === null ? 'Keine Kette' : dienst.daten.ketten.get(w)?.name}`);
  if (ok) leeren();
}

const summen = gemerkt((messungen) => {
  const s = new Map();
  for (const m of messungen.values()) if (m.stopp !== null) s.set(m.tag, (s.get(m.tag) ?? 0) + dauer(m));
  return s;
});
const kurz = (ms) => { const m = Math.floor(ms / MIN); return m < 60 ? `${m}m` : `${Math.floor(m / 60)}h${String(m % 60).padStart(2, '0')}`; };

function monat(d) {
  const k = app.kalender, { heute } = app.dienst, erster = `${k.monat}-01`, start = plusTage(erster, 1 - wochentag(erster));
  const blaettern = (n) => { k.monat = plusTage(erster, n < 0 ? -1 : 31).slice(0, 7); zeichne(); };
  const letzter = plusTage(`${plusTage(erster, 31).slice(0, 7)}-01`, -1), n = Math.ceil((tageZwischen(start, letzter) + 1) / 7) * 7;
  const tage = Array.from({ length: n }, (_, i) => plusTage(start, i)), s = summen(d.messungen), laengste = Math.max(1, ...tage.map((t) => s.get(t) ?? 0));
  const gewaehlt = k.modus === 'tag' ? new Set([k.tag]) : k.mehrere;
  return h('div', { class: 'monat' }, h('header', null, symbolKnopf('links', 'Voriger Monat', () => blaettern(-1)), h('h2', { 'aria-live': 'polite' }, monatJahr(erster)), symbolKnopf('rechts', 'Nächster Monat', () => blaettern(1))),
    h('div', { class: 'tage' }, WOCHENTAG_KURZ.map((w) => h('span', { class: 'wt', 'aria-hidden': 'true' }, w)), tage.map((t) => {
      const { kette, quelle } = kalenderKette(d, t, heute), ausnahme = quelle === 'ausnahme', summe = t <= heute ? s.get(t) ?? 0 : 0, an = gewaehlt.has(t);
      const klassen = ['tag', kette ? (ausnahme && t.startsWith(k.monat) ? 'fest' : 'hell') : 'ohne', !t.startsWith(k.monat) && 'fremd', t === heute && 'heute', ausnahme && kette && 'ausnahme'].filter(Boolean).join(' ');
      return h('button', {
        class: klassen, style: kette ? kf(kette.farbe) : null, 'aria-pressed': String(an), onclick: () => antippen(t),
        'aria-label': [datumLang(t), t === heute && 'heute', kette?.name ?? 'keine Kette', ausnahme && 'Tagesausnahme', summe > 0 && `${dauerText(summe)} gemessen`].filter(Boolean).join(', '),
      }, h('b', null, teile(t)[2]), summe > 0 && h('small', null, kurz(summe)), summe > 0 && h('i', { style: { width: `${Math.max(12, (summe / laengste) * 100)}%` } }));
    })));
}

const legende = (d) => h('ul', { class: 'legende' }, h('li', null, h('i', { class: 'feld', style: kf(0) }), 'Wochenregel'), h('li', null, h('i', { class: 'feld fest', style: kf(0) }), 'Tagesausnahme'), h('li', null, h('i', { class: 'feld heute' }), 'Heute'),
  kettenSortiert(d).map((k) => h('li', { key: k.id }, punkt(k.farbe), h('span', null, k.name))));

async function wochenregel() {
  const { dienst } = app, d = dienst.daten, regel = Object.fromEntries([1, 2, 3, 4, 5, 6, 7].map((w) => [w, d.wochenregel.get(w) ?? null]));
  const ok = await sheet((zu) => h('div', null, sheetKopf('Wochenregel', zu, 'Tagesausnahmen bleiben bestehen.'), h('div', { class: 'rand' }, WOCHENTAG_LANG.map((name, i) => h('label', { class: 'wahlzeile' }, name,
    h('span', { class: 'mitpunkt' }, regel[i + 1] ? punkt(d.ketten.get(regel[i + 1])?.farbe ?? 0) : h('i', { class: 'punkt ohne' }), h('select', { value: regel[i + 1] ?? '', onchange: (e) => { regel[i + 1] = Number(e.target.value) || null; zeichne(); } },
      kettenSortiert(d).map((k) => h('option', { value: k.id }, k.name)), h('option', { value: '' }, 'Keine Kette'))))), h('button', { class: 'voll breit', onclick: () => zu(true) }, 'Speichern'))));
  if (!ok) return;
  // Während das Sheet offen war, kann der Abgleich eine Kette gelöscht haben.
  for (const w of Object.keys(regel)) if (!dienst.daten.ketten.has(regel[w])) regel[w] = null;
  aktion(dienst, () => dienst.wochenregelSetzen(regel), 'Wochenregel gespeichert');
}

// ---------------------------------------------------------------- Tagesprotokoll

function protokoll(tag) {
  const { dienst } = app, d = dienst.daten, p = tagesProtokoll(d, tag, dienst.jetzt), { kette, quelle } = p.info, ausnahme = quelle === 'ausnahme';
  const aendern = async () => {
    const w = await kettenSheet(d, { titel: `Kette für ${datumKopf(tag)}`, unter: 'Bestehende Messungen behalten ihren Kettennamen.', wochenregel: ausnahme, aktuell: kette?.id });
    if (w === undefined) return;
    if (w === 'wochenregel') aktion(dienst, () => dienst.wochenregelVerwenden([tag]), 'Wochenregel verwendet');
    else aktion(dienst, () => dienst.ketteFuerTageSetzen([tag], w), w === null ? 'Keine Kette' : `Kette: ${dienst.daten.ketten.get(w)?.name}`);
  };
  const zahl = (t, w) => h('div', null, h('dt', null, t), h('dd', null, w));
  return h('section', { class: 'protokoll' }, h('header', null, h('h2', null, datumLang(tag)), kettenChip({ name: kette?.name ?? null, farbe: kette?.farbe ?? null, onclick: aendern })),
    ausnahme && h('p', { class: 'leise' }, 'Tagesausnahme'),
    p.zukunft ? h('p', { class: 'leise' }, 'Zukünftige Tage haben kein Protokoll, nur die Kettenzuweisung.') : [
      h('dl', { class: 'kennzahlen' }, zahl('Messungen', p.messungen.length), zahl('Gemessen', dauerText(p.summe)), zahl('Lücken', dauerText(p.luecken))),
      p.eintraege.length === 0 && bandReihe(['offen']),
      h('div', { class: 'zeilen' }, p.eintraege.map((e) => (e.messung ? messungZeile(d, e, tag) : lueckeZeile(e.luecke, tag)))),
      plusKnopf('Messung nachtragen', () => messungSheet({ tag })),
    ]);
}

function messungZeile(d, { messung: m, fremd }, tag) {
  const laeuft = m.stopp === null, e = d.ereignisse.get(m.ereignisId), { jetzt } = app.dienst;
  return bandZeile(laeuft ? 'laeuft' : 'gemessen', {
    key: m.id, dauer: dauer(m, jetzt), onclick: () => (laeuft ? fehlerZeigen('Die laufende Messung wird unter „Heute“ korrigiert.') : messungSheet({ tag, messung: m })),
  }, h('span', { class: 'eintrag' }, h('b', null, `${e?.name ?? '?'}${e?.archiviert ? ' (archiviert)' : ''}`), h('small', null, laeuft ? `${uhrzeitText(m.start)}–… läuft` : `${uhrzeitText(m.start)}–${uhrzeitText(m.stopp)}`), fremd && h('small', { class: 'dunkel' }, `gemessen unter ${m.ketteName}`)),
  laeuft ? h('span', { class: 'live', 'data-seit': m.start }, laufzeitText(jetzt - m.start)) : h('span', { class: 'wert' }, dauerText(dauer(m))));
}
const lueckeZeile = ({ von, bis }, tag) => bandZeile(null, { key: `l${von}` }, h('span', { class: 'leise' }, `Lücke ${dauerText(bis - von)}`), h('button', { class: 'klein', 'aria-label': `Lücke von ${uhrzeitText(von)} bis ${uhrzeitText(bis)} nachtragen`, onclick: () => messungSheet({ tag, von, bis }) }, 'nachtragen'));

/** Nachtragen oder Bearbeiten. */
async function messungSheet({ tag, messung = null, von = null, bis = null }) {
  const { dienst } = app, tw = dienst.daten.tageswechsel;
  let ereignis = messung?.ereignisId ?? null, neu = null, start = messung?.start ?? von, stopp = messung?.stopp ?? bis, fehler = null, gefragt = 0;
  // Bestehende Zeiten bleiben nahe an ihrem Datum, vorgeschlagene richten sich nach dem Tag.
  const fest = start !== null;
  if (!fest) {
    const beginn = tagesBeginn(tag, tw), ende = tag === dienst.heute ? dienst.jetzt : beginn + 480 * MIN;
    stopp = Math.floor(ende / MIN) * MIN;
    start = Math.max(beginn, stopp - 15 * MIN);
  }
  const waehlen = async () => {
    const w = await ereignisSheet(dienst.daten, { titel: 'Ereignis' });
    if (!w) return;
    [ereignis, neu, fehler] = [w.id ?? null, w.neu ?? null, null];
    zeichne();
  };
  const zeitfeld = (name, wert, setzen) => h('label', { class: 'wahlzeile' }, name, h('span', { class: 'zeitwahl' }, datumVon(wert) > tag && h('small', null, '+1 Tag'), h('input', {
    type: 'time', value: uhrzeitText(wert), required: true, onchange: (e) => {
      const [s, m] = e.target.value.split(':').map(Number);
      if (!Number.isInteger(m) || e.target.value === uhrzeitText(wert)) return;
      setzen(uhrzeitBearbeiten(tag, s, m, tw, fest ? wert : null));
      fehler = null;
      zeichne();
    },
  })));
  const speichern = () => {
    if (ereignis === null && !neu) fehler = 'Bitte ein Ereignis wählen.';
    else {
      try {
        const sichern = (id) => (messung ? dienst.messungBearbeiten({ id: messung.id, ereignisId: id, start, stopp }) : dienst.messungNachtragen({ tag, ereignisId: id, start, stopp }));
        return neu ? dienst.mitNeuemEreignis(neu, sichern) : sichern(ereignis);
      } catch (e) {
        if (!(e instanceof FachFehler)) throw e;
        fehler = e.message;
      }
    }
    ansagen(fehler);
    zeichne();
    return null;
  };
  const r = await sheet((zu) => h('div', null, sheetKopf(messung ? 'Messung bearbeiten' : 'Messung nachtragen', zu, datumLang(tag)),
    h('div', { class: 'liste' }, zeile(zeichen('stift'), neu ?? (ereignis === null ? 'Ereignis wählen' : ereignisName(dienst.daten, ereignis)), waehlen, { rechts: zeichen('rechts') })),
    h('div', { class: 'rand' }, zeitfeld('Start', start, (t) => { start = t; }), zeitfeld('Stopp', stopp, (t) => { stopp = t; }), h('p', { class: 'fehlertext' }, fehler),
      h('div', { class: 'knoepfe' }, messung && h('button', { class: 'text rot', onclick: () => {
        if (!gefragt) { gefragt = performance.now(); zeichne(); return; }
        if (performance.now() - gefragt < 600) return;
        try { zu([dienst.messungLoeschen(messung.id), 'Messung gelöscht']); } catch (e) { if (!(e instanceof FachFehler)) throw e; zu(); }
      } }, gefragt ? 'Wirklich löschen?' : 'Löschen'), h('button', { class: 'text', onclick: () => zu() }, 'Abbrechen'),
      h('button', { class: 'voll', onclick: () => { const a = speichern(); if (a !== null) zu([a, messung ? 'Messung gespeichert' : 'Messung nachgetragen']); } }, 'Speichern')))));
  if (r) hinweis(r[1], () => dienst.rueckgaengig(r[0]));
}
