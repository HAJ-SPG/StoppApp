// Gemeinsame Bausteine: Farben, Zeichen, Maßbänder, Knöpfe und Auswahl-Sheets.
import { ansagen, fehlerZeigen, h, hinweis, hinweisWeg, sheet, zeichne } from './dom.js';
import { FachFehler, aktive, kettenSortiert, klein } from './modell.js';
import { MAX_NAME, nameNormal } from './dienst.js';
import { ereignisSuche, ereignisVerwendung, messungenJeEreignis, schritteText } from './auswertung.js';

// ---------------------------------------------------------------- Farben

export const FARBNAMEN = ['Blau', 'Ocker', 'Violett', 'Grün', 'Beere', 'Schiefer'];
/** Ab hier steht in `farbe` eine frei gewählte Farbe: 0x1000000 + RRGGBB. */
export const FREI = 0x1000000;
export const hex = (farbe) => `#${(farbe - FREI).toString(16).padStart(6, '0')}`;
export const ausHex = (s) => FREI + parseInt(s.slice(1), 16);

function helligkeit(rgb) {
  const [r, g, b] = [16, 8, 0].map((n) => ((rgb >> n) & 255) / 255).map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
/** Kettenfarbe und lesbare Schrift darauf als CSS-Variablen. */
export const kf = (farbe) => (farbe >= FREI
  ? { '--k': hex(farbe), '--auf-k': helligkeit(farbe - FREI) > 0.179 ? '#171b1f' : '#ffffff' }
  : { '--k': `var(--k${farbe})`, '--auf-k': 'var(--auf-kette)' });

// ---------------------------------------------------------------- Zeichen

const PFADE = {
  zurueck: 'M19 12H5m6-6-6 6 6 6', links: 'm15 5-7 7 7 7', rechts: 'm9 5 7 7-7 7', unten: 'm6 9 6 6 6-6', zu: 'M6 6l12 12M18 6 6 18',
  plus: 'M12 5v14M5 12h14', haken: 'm5 12.5 4.5 4.5L19 7.5', stift: 'M4 20l1-4.5L16.5 4l3.5 3.5L8.5 19zM14 6.5l3.5 3.5', suche: 'M16 16l4.5 4.5M10.5 17a6.5 6.5 0 1 0 0-13 6.5 6.5 0 0 0 0 13z',
  mehr: 'M5.5 12h.01M12 12h.01M18.5 12h.01', griff: 'M5 9h14M5 15h14', kein: 'M6 6l12 12M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z', woche: 'M4 6h16v14H4zM4 10.5h16M8 3.5v4M16 3.5v4',
  korb: 'M5 7h14M9.5 7V4h5v3M7 7l1 13h8l1-13', archiv: 'M4 5h16v4H4zM5.5 9v11h13V9M10 13h4', zurueckholen: 'M4 5h16v4H4zM5.5 9v11h13V9M12 18v-5.5M9.5 14.5 12 12l2.5 2.5',
  fokus: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 15.5a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7z', leiste: 'M4 4h16v16H4zM12 8.500h5M9 12h5M7 15.500h5', farbe: 'M12 4c4 5 5.5 7.5 5.5 10.500a5.5 5.5 0 0 1-11 0C6.5 11.5 8 9 12 4z',
  zahnrad: 'M12 15.200a3.2 3.2 0 1 0 0-6.4 3.2 3.2 0 0 0 0 6.400zM10.3 3h3.400l.5 2.6 1.7 1 2.5-.9 1.7 3-2 1.700v2l2 1.7-1.7 3-2.5-.9-1.7 1-.5 2.600h-3.400l-.5-2.6-1.7-1-2.5.9-1.7-3 2-1.700v-2l-2-1.7 1.7-3 2.5.9 1.7-1z',
};
export const zeichen = (name, gross = 24) => h('svg', {
  viewBox: '0 0 24 24', width: gross, height: gross, class: `zeichen${name === 'mehr' ? ' punkte' : ''}`, 'aria-hidden': 'true',
}, h('path', { d: PFADE[name] }));

export const symbolKnopf = (name, titel, onclick, p = {}) => h('button', { class: 'symbol', title: titel, 'aria-label': titel, onclick, ...p }, zeichen(name));
export const punkt = (farbe, klasse = '') => h('i', { class: `punkt ${klasse}`, style: kf(farbe) });

// ---------------------------------------------------------------- Maßband

export const skala = (klasse = '') => h('i', { class: `skala ${klasse}`, 'aria-hidden': 'true' });
/** Ein Stück Band. Art: gemessen, laeuft, uebersprungen, naechstes, offen. */
export const bandstueck = (art, p = {}) => h('i', { ...p, class: `band ${art} ${p.class ?? ''}` });
export const bandReihe = (arten, p = {}) => h('div', { 'aria-hidden': 'true', ...p, class: `bandreihe${arten.length > 30 ? ' eng' : ''} ${p.class ?? ''}` }, arten.map((a) => bandstueck(a)));

/** Zeile einer Zeitleiste, je länger die Dauer, desto höher. */
export function bandZeile(art, { dauer = 0, onclick = null, key }, ...inhalt) {
  const hoehe = 56 + Math.min(88, 9 * Math.sqrt(Math.max(0, dauer / 60000 - 4)));
  return h(onclick ? 'button' : 'div', { key, class: 'bandzeile', onclick, style: { '--h': `${Math.round(hoehe)}px` } },
    art ? bandstueck(art, { class: 'senkrecht' }) : h('i', { class: 'luecke' }), h('div', { class: 'inhalt' }, inhalt));
}

// ---------------------------------------------------------------- Seitenteile

export const seitenTitel = (titel, rechts = null) => h('header', { class: 'seitentitel' }, h('div', null, h('h1', { ref: einpassen(40) }, titel), rechts), skala());
export const leer = (text) => h('div', { class: 'leer' }, bandReihe(['offen']), h('p', null, text));
export const plusKnopf = (text, onclick) => h('button', { class: 'pluszeile', onclick }, h('i', null, zeichen('plus', 18)), text);
export const bandWahl = (werte, gewaehlt, waehlen, name) => h('div', { class: 'bandwahl', role: 'group', 'aria-label': name },
  werte.map(([w, t]) => h('button', { 'aria-pressed': String(w === gewaehlt), onclick: () => waehlen(w) }, t)));
export const kettenChip = ({ name, farbe = null, warnung = false, onclick }) => h('button', {
  class: `chip${warnung ? ' warnung' : ''}`, 'aria-label': `Kette: ${name ?? 'keine'}. Ändern`, onclick,
}, farbe !== null && punkt(farbe), h('span', null, name ?? 'Keine Kette'), zeichen('unten', 18));

/** Macht die Schrift kleiner, bis das längste Wort in die Breite passt. */
export const einpassen = (max) => (el) => {
  const marke = `${el.textContent}|${el.clientWidth}|${max}|${schriftStand}`;
  if (el.passend === marke) return;
  el.style.setProperty('font-size', `${max / 16}rem`);
  for (let i = 0; i < 3 && el.scrollWidth > el.clientWidth + 1; i++) {
    el.style.setProperty('font-size', `${Math.max(22, parseFloat(getComputedStyle(el).fontSize) * (el.clientWidth / el.scrollWidth) * 0.98)}px`);
  }
  el.passend = marke;
};
let schriftStand = 0;
export const schriftGeladen = () => { schriftStand++; };

// ---------------------------------------------------------------- Aktionen

/** Führt eine Änderung aus. Zeigt bei Erfolg einen Hinweis mit „Rückgängig“, bei einem fachlichen Fehler dessen Meldung. */
export function aktion(dienst, f, meldung = 'Gespeichert') {
  try {
    const a = f(), version = Array.isArray(a) ? a[0] : a;
    if (meldung) hinweis(meldung, () => dienst.rueckgaengig(version)); else hinweisWeg();
    return true;
  } catch (e) {
    if (!(e instanceof FachFehler)) throw e;
    fehlerZeigen(e.message);
    return false;
  }
}

// ---------------------------------------------------------------- Sheets

export const sheetKopf = (titel, zu, unter = null) => h('header', { class: 'sheetkopf' }, skala('gross'),
  h('div', null, h('h2', { tabindex: '-1', autofocus: true }, titel), symbolKnopf('zu', 'Schließen', () => zu())), unter && h('p', { class: 'leise' }, unter));
export const zeile = (links, text, onclick, { unten = null, rechts = null, klasse = '', key } = {}) => h('button', { key, class: `zeile ${klasse}`, onclick },
  h('span', { class: 'vorne' }, links), h('span', { class: 'mitte' }, h('b', null, text), unten && h('small', null, unten)), rechts);
const ausgewaehlt = () => h('span', { role: 'img', 'aria-label': 'ausgewählt' }, zeichen('haken'));

export const bestaetigen = ({ titel, text, knopf, gefahr = false }) => sheet((zu) => h('div', { class: 'frage' }, h('h2', { tabindex: '-1', autofocus: true }, titel), h('p', null, text),
  h('div', { class: 'knoepfe' }, h('button', { class: 'text', onclick: () => zu(false) }, 'Abbrechen'),
    h('button', { class: gefahr ? 'voll gefahr' : 'voll', onclick: () => zu(true) }, knopf))), { art: 'mitte' });

/** Auswahl einer Kette: eine ID, null für „Keine Kette“, 'neu' oder 'wochenregel'. */
export const kettenSheet = (d, { titel, unter = null, wochenregel = false, neu = false, aktuell, ausser = null }) => sheet((zu) => h('div', null, sheetKopf(titel, zu, unter),
  h('div', { class: 'liste' },
    kettenSortiert(d).filter((k) => k.id !== ausser).map((k) => zeile(punkt(k.farbe, 'gross'), k.name, () => zu(k.id), { unten: schritteText(k.schritte.length), rechts: aktuell === k.id && ausgewaehlt() })),
    zeile(zeichen('kein'), 'Keine Kette', () => zu(null), { klasse: 'normal' }),
    neu && zeile(zeichen('plus'), 'Neue Kette anlegen', () => zu('neu')),
    wochenregel && zeile(zeichen('woche'), 'Wochenregel verwenden', () => zu('wochenregel'), { klasse: 'normal' }))));

/** Suche: { id }, { neu: Name } oder { zurueck: id } für ein Ereignis aus dem Archiv. */
export function ereignisSheet(d, { titel, wiederherstellen = false }) {
  let eingabe = '';
  const nichts = aktive(d).length === 0, anzahl = messungenJeEreignis(d);
  return sheet((zu) => {
    const s = ereignisSuche(d, eingabe), name = nameNormal(eingabe);
    // Eingabetaste: der einzige Treffer, sonst ein neues Ereignis. Bei mehreren passiert nichts, damit kein halber Name entsteht.
    const fertig = (e) => {
      e.preventDefault();
      if (!name) return;
      const t = s.treffer.find((x) => klein(x.name) === klein(name)) ?? (s.treffer.length === 1 ? s.treffer[0] : null);
      if (t) zu({ id: t.id }); else if (!s.treffer.length && s.neuMoeglich) zu({ neu: name });
    };
    return h('div', { class: 'suche' }, sheetKopf(titel, zu),
      h('form', { class: 'suchfeld', onsubmit: fertig }, zeichen(nichts ? 'stift' : 'suche', 20), h('input', {
        type: 'text', autofocus: true, autocomplete: 'off', autocapitalize: 'sentences', enterkeyhint: 'done', maxlength: MAX_NAME * 2, 'aria-label': nichts ? 'Name des Ereignisses' : 'Ereignis suchen oder neu eingeben',
        placeholder: nichts ? 'z. B. Zähneputzen' : 'Suchen oder neu eingeben',
        oninput: (e) => { eingabe = e.target.value; zeichne(); },
      })),
      h('div', { class: 'liste rollt' },
        wiederherstellen && s.archiviert && zeile(zeichen('zurueckholen'), `„${s.archiviert.name}“ wiederherstellen und einfügen`, () => zu({ zurueck: s.archiviert.id })),
        s.neuMoeglich && zeile(zeichen('plus'), `„${name}“ als neues Ereignis anlegen`, () => zu({ neu: name })),
        !s.neuMoeglich && !s.treffer.length && !(wiederherstellen && s.archiviert) && name && h('p', { class: 'leise rand' }, s.archiviert ? `„${s.archiviert.name}“ ist archiviert. Unter „Ketten“ lässt es sich wiederherstellen.` : 'Nichts gefunden.'),
        s.treffer.map((e) => zeile('', e.name, () => zu({ id: e.id }), { key: e.id, unten: ereignisVerwendung(d, e.id, anzahl), klasse: 'ohnevorne' }))));
  });
}

/** Sheet mit einem Textfeld. `speichern(name)` darf einen FachFehler werfen, er steht dann beim Feld. */
export function nameSheet({ titel, knopf = 'Speichern', name = '', speichern, mehr = null }) {
  let wert = name, fehler = null;
  return sheet((zu) => {
    const fertig = (e) => {
      e.preventDefault();
      try { zu({ ergebnis: speichern(wert) }); } catch (x) {
        if (!(x instanceof FachFehler)) throw x;
        fehler = x.message;
        ansagen(fehler);
        e.target.elements.name.focus();
        zeichne();
      }
    };
    return h('form', { onsubmit: fertig, novalidate: true }, sheetKopf(titel, zu), h('div', { class: 'rand' },
      h('label', { class: 'feld' }, 'Name', h('input', {
        type: 'text', name: 'name', value: name, autofocus: !(mehr && name), autocomplete: 'off', autocapitalize: 'sentences', enterkeyhint: 'done', maxlength: MAX_NAME * 2, 'aria-invalid': fehler ? 'true' : null, 'aria-describedby': 'feldfehler',
        oninput: (e) => { wert = e.target.value; if (fehler) { fehler = null; zeichne(); } },
      })), h('p', { id: 'feldfehler', class: 'fehlertext' }, fehler), mehr?.(), h('button', { class: 'voll breit' }, knopf)));
  });
}
