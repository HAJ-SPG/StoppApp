// „Ketten“: Ketten und Ereignisse verwalten.
import { h, hinweis, sheet, zeichne } from './dom.js';
import { aktive, archivierte, ereignisName, kettenSortiert } from './modell.js';
import { ereignisVerwendung, ketteWirdVerwendet, kettenVerwendung, messungenJeEreignis, schritteText } from './auswertung.js';
import {
  FARBNAMEN, FREI, aktion, ausHex, bandReihe, bandWahl, bestaetigen, einpassen, ereignisSheet, hex, kettenSheet, kf, leer, nameSheet, plusKnopf, punkt,
  seitenTitel, sheetKopf, skala, symbolKnopf, zeichen, zeile,
} from './teile.js';
import { app, geheZu, zurueck } from './zustand.js';

export function ketten() {
  return h('div', { class: 'seite' }, seitenTitel('Ketten'),
    bandWahl([[false, 'Ketten'], [true, 'Ereignisse']], app.ereignisse, (v) => { app.ereignisse = v; zeichne(); }, 'Ansicht'),
    app.ereignisse ? ereignisListe() : kettenListe());
}

// ---------------------------------------------------------------- Ketten

function kettenListe() {
  const d = app.dienst.daten;
  return h('div', { key: 'ketten', class: 'eintraege' },
    d.ketten.size === 0 && leer('Noch keine Kette. Eine Kette ist die Reihe von Ereignissen, die du an einem Tag nacheinander misst.'),
    kettenSortiert(d).map((k) => h('button', { key: k.id, class: 'kette', onclick: () => geheZu(`ketten/${k.id}`) }, h('b', null, k.name),
      h('span', { class: 'leise' }, `${schritteText(k.schritte.length)} · ${kettenVerwendung(d, k.id)}`),
      bandReihe(k.schritte.length ? k.schritte.map(() => 'gemessen') : ['offen'], { class: 'farbig', style: kf(k.farbe) }),
      h('span', { class: 'zweizeilig' }, k.schritte.length ? k.schritte.map((e) => ereignisName(d, e)).join(' – ') : 'Noch keine Schritte'))),
    plusKnopf('Neue Kette', neueKette));
}

/** Name und Farbe. Neben den sechs festen Farben lässt sich jede andere wählen. */
function ketteForm({ titel, name = '', farbe = 0, speichern }) {
  let gewaehlt = farbe, eigene = farbe >= FREI ? farbe : null;
  const mehr = () => h('fieldset', { class: 'farben' }, h('legend', null, 'Farbe'),
    FARBNAMEN.map((n, i) => h('label', { class: 'farbe', style: kf(i), title: n }, h('input', { type: 'radio', name: 'farbe', 'aria-label': n, checked: gewaehlt === i, onchange: () => { gewaehlt = i; zeichne(); } }), gewaehlt === i && zeichen('haken'))),
    h('label', { class: `farbe eigene${gewaehlt >= FREI ? ' an' : ''}`, style: kf(eigene ?? 0), title: 'Eigene Farbe' },
      h('input', {
        type: 'color', 'aria-label': 'Eigene Farbe', value: hex(eigene ?? FREI + 0x7a8f3c),
        onclick: () => { if (eigene !== null) { gewaehlt = eigene; zeichne(); } },
        oninput: (e) => { gewaehlt = eigene = ausHex(e.target.value); zeichne(); },
        onchange: (e) => { gewaehlt = eigene = ausHex(e.target.value); zeichne(); },
      }), h('i', { class: eigene === null ? 'bunt' : '' }, gewaehlt >= FREI ? zeichen('haken') : zeichen('plus')), 'Eigene Farbe'));
  return nameSheet({ titel, name, mehr, speichern: (n) => speichern(n, gewaehlt) });
}

export async function neueKette() {
  const { dienst } = app;
  const r = await ketteForm({ titel: 'Neue Kette', speichern: (name, farbe) => dienst.ketteAnlegen(name, farbe) });
  if (!r) return;
  const [a, id] = r.ergebnis;
  geheZu(`ketten/${id}`);
  hinweis('Kette angelegt', () => dienst.rueckgaengig(a));
}

async function nameFarbe(k) {
  const { dienst } = app;
  const r = await ketteForm({ titel: 'Name und Farbe', name: k.name, farbe: k.farbe, speichern: (name, farbe) => dienst.ketteBearbeiten(k.id, { name, farbe }) });
  if (r) hinweis('Gespeichert', () => dienst.rueckgaengig(r.ergebnis));
}

async function ketteLoeschen(k) {
  const { dienst } = app, d = dienst.daten;
  let ersatz = null;
  if (ketteWirdVerwendet(d, k.id)) {
    ersatz = await kettenSheet(d, { titel: `„${k.name}“ löschen`, unter: `Welche Kette bekommen die Tage (${kettenVerwendung(d, k.id)}) stattdessen?`, ausser: k.id });
    if (ersatz === undefined) return;
  } else if (!await bestaetigen({ titel: `„${k.name}“ löschen?`, text: 'Messungen bleiben erhalten.', knopf: 'Löschen', gefahr: true })) return;
  if (aktion(dienst, () => dienst.ketteLoeschen(k.id, ersatz), `„${k.name}“ gelöscht`)) zurueck();
}

async function menue(k, e) {
  const { dienst } = app, r = e.currentTarget.getBoundingClientRect();
  const wahl = await sheet((zu) => h('div', { class: 'liste' }, h('button', { class: 'zeile', autofocus: true, onclick: () => zu('dup') }, 'Duplizieren'), h('button', { class: 'zeile gefahrzeile', onclick: () => zu('del') }, 'Kette löschen')),
    { art: 'menue', stil: { '--oben': `${Math.round(r.bottom + 4)}px`, '--rechts': `${Math.round(document.documentElement.clientWidth - r.right)}px` } });
  if (wahl === 'del') ketteLoeschen(k);
  if (wahl === 'dup') {
    let neu;
    if (aktion(dienst, () => { const [a, id] = dienst.ketteDuplizieren(k.id); neu = id; return a; }, 'Kette dupliziert')) geheZu(`ketten/${neu}`, { ersetzen: true });
  }
}

async function schrittDazu(k) {
  const { dienst } = app;
  const w = await ereignisSheet(dienst.daten, { titel: 'Schritt hinzufügen', wiederherstellen: true });
  if (!w) return;
  if (w.neu) aktion(dienst, () => dienst.schrittHinzufuegenNeu(k.id, w.neu), 'Ereignis angelegt und hinzugefügt');
  else if (w.zurueck) aktion(dienst, () => dienst.schrittWiederherstellenUndEinfuegen(k.id, w.zurueck), 'Wiederhergestellt und hinzugefügt');
  else aktion(dienst, () => dienst.schrittHinzufuegen(k.id, w.id), 'Schritt hinzugefügt');
}

export const unterseitenKopf = (rechts = null) => h('nav', { class: 'oben', 'aria-label': 'Seite' }, symbolKnopf('zurueck', 'Zurück', zurueck), rechts);

export function kette(id) {
  const { dienst } = app, d = dienst.daten, k = d.ketten.get(id);
  if (!k) return h('div', { class: 'seite' }, unterseitenKopf(), leer('Diese Kette gibt es nicht mehr.'));
  const heute = dienst.laeuftHeute(id);
  return h('div', { class: 'seite' }, unterseitenKopf(symbolKnopf('mehr', 'Mehr', (e) => menue(k, e), { 'aria-haspopup': 'dialog' })),
    h('header', { class: 'kettenkopf' }, punkt(k.farbe, 'riesig'), h('h1', { ref: einpassen(40) }, k.name), symbolKnopf('stift', 'Name und Farbe ändern', () => nameFarbe(k))),
    h('p', { class: 'leise' }, `Gilt: ${kettenVerwendung(d, id)}`), skala(),
    heute && h('p', { class: 'merk' }, `Heute läuft diese Kette (${heute.erledigt} von ${heute.gesamt} erledigt). Änderungen gelten ab morgen.`),
    k.schritte.length === 0 && leer('Die Kette ist noch leer. Füge den ersten Schritt hinzu.'),
    h('ol', { class: 'schritte', style: kf(k.farbe) }, k.schritte.map((e, i) => schritt(k, e, i, d))),
    plusKnopf('Schritt hinzufügen', () => schrittDazu(k)));
}

let entferntUm = 0;
function schritt(k, e, i, d) {
  const { dienst } = app, name = ereignisName(d, e), oft = k.schritte.filter((x) => x === e).length;
  const nach = (ziel) => aktion(dienst, () => dienst.schrittVerschieben(k.id, i, ziel), 'Umsortiert');
  const weg = () => {
    // Der nächste Schritt rückt an dieselbe Stelle.
    if (performance.now() - entferntUm < 350) return;
    entferntUm = performance.now();
    aktion(dienst, () => dienst.schrittEntfernen(k.id, i), 'Schritt entfernt');
  };
  return h('li', null, h('button', { class: 'griff', 'aria-label': `Schritt ${i + 1}, ${name}, verschieben`, onpointerdown: (x) => ziehen(x, i, k.schritte.length, nach, () => verschiebenMenue(i, k.schritte.length, name).then((z) => z !== undefined && nach(z))), onclick: (x) => { if (x.detail === 0) verschiebenMenue(i, k.schritte.length, name).then((z) => z !== undefined && nach(z)); } },
    zeichen('griff', 22), i + 1), h('span', { class: 'eintrag' }, h('b', null, name), oft > 1 && h('small', null, `${oft}× in der Kette`)), symbolKnopf('zu', `Schritt ${i + 1}, ${name}, entfernen`, weg));
}

const verschiebenMenue = (i, n, name) => sheet((zu) => h('div', null, sheetKopf(name, zu, `Schritt ${i + 1} von ${n}`), h('div', { class: 'liste' },
  [['Nach oben', i - 1, i > 0], ['Nach unten', i + 1, i < n - 1], ['Ganz nach oben', 0, i > 1], ['Ganz nach unten', n - 1, i < n - 2]]
    .map(([t, z, geht]) => h('button', { class: 'zeile', disabled: !geht, onclick: () => zu(z) }, t)))));

/** Ziehen am Griff. Ohne Bewegung ist es ein Tippen und öffnet das Menü. */
function ziehen(e, i, n, nach, tippen) {
  if (e.button !== 0) return;
  const griff = e.currentTarget, li = griff.closest('li'), alle = [...li.parentElement.children], haupt = griff.closest('#haupt');
  const y0 = e.clientY, rollt0 = haupt.scrollTop, mitten = alle.map((x) => x.offsetTop + x.offsetHeight / 2), hoehe = li.offsetHeight + 3;
  let ziel = i, zieht = false, y = y0, bild = 0;
  griff.setPointerCapture(e.pointerId);
  const legen = () => {
    const weg = y - y0 + haupt.scrollTop - rollt0, mitte = mitten[i] + weg;
    ziel = alle.reduce((z, _, j) => (j < i && mitte < mitten[j] + hoehe / 2 ? Math.min(z, j) : j > i && mitte > mitten[j] - hoehe / 2 ? Math.max(z, j) : z), i);
    alle.forEach((x, j) => x.style.setProperty('transform', j === i ? `translateY(${weg}px)` : `translateY(${j > i && j <= ziel ? -hoehe : j < i && j >= ziel ? hoehe : 0}px)`));
  };
  const rollen = () => {
    const r = haupt.getBoundingClientRect(), v = y < r.top + 60 ? -7 : y > r.bottom - 60 ? 7 : 0;
    if (v) { haupt.scrollTop += v; legen(); }
    bild = requestAnimationFrame(rollen);
  };
  griff.onpointermove = (x) => {
    y = x.clientY;
    if (!zieht && Math.abs(y - y0) < 6) return;
    if (!zieht) { zieht = true; li.classList.add('gezogen'); li.parentElement.classList.add('zieht'); rollen(); }
    legen();
  };
  const ende = (gilt) => () => {
    cancelAnimationFrame(bild);
    griff.onpointermove = griff.onpointerup = griff.onpointercancel = null;
    li.parentElement.classList.remove('zieht');
    li.classList.remove('gezogen');
    for (const x of alle) x.style.removeProperty('transform');
    if (gilt && !zieht) tippen(); else if (gilt && ziel !== i && ziel < n) nach(ziel);
  };
  griff.onpointerup = ende(true);
  griff.onpointercancel = ende(false);
}

// ---------------------------------------------------------------- Ereignisse

function ereignisListe() {
  const d = app.dienst.daten, a = aktive(d), alt = archivierte(d), anzahl = messungenJeEreignis(d);
  return h('div', { key: 'ereignisse', class: 'eintraege' },
    a.length === 0 && leer('Noch keine Ereignisse. Ein Ereignis ist alles, was du messen willst, z. B. „Zähneputzen“.'),
    a.map((e) => h('button', { key: e.id, class: 'ereignis', onclick: () => ereignisBearbeiten(e) }, h('span', { class: 'eintrag' }, h('b', null, e.name), h('small', null, ereignisVerwendung(d, e.id, anzahl))), zeichen('mehr'))),
    plusKnopf('Neues Ereignis', neuesEreignis),
    alt.length > 0 && h('section', { class: 'archiv' }, h('h2', null, 'Archiviert'), alt.map((e) => h('div', { key: e.id, class: 'ereignis' },
      h('span', { class: 'eintrag matt' }, h('b', null, e.name), h('small', null, ereignisVerwendung(d, e.id, anzahl))),
      h('button', { class: 'umriss', 'aria-label': `„${e.name}“ wiederherstellen`, onclick: () => aktion(app.dienst, () => app.dienst.ereignisWiederherstellen(e.id), `„${e.name}“ wiederhergestellt`) }, 'Wiederherstellen')))));
}

async function neuesEreignis() {
  const { dienst } = app, r = await nameSheet({ titel: 'Neues Ereignis', knopf: 'Anlegen', speichern: (n) => dienst.ereignisAnlegen(n)[0] });
  if (r) hinweis('Ereignis angelegt', () => dienst.rueckgaengig(r.ergebnis));
}

async function ereignisBearbeiten(e) {
  const { dienst } = app, archivieren = dienst.wirdArchiviert(e.id);
  const wahl = await sheet((zu) => h('div', null, sheetKopf(e.name, zu, ereignisVerwendung(dienst.daten, e.id)), h('div', { class: 'liste' }, zeile(zeichen('stift'), 'Umbenennen', () => zu('name')),
    zeile(zeichen(archivieren ? 'archiv' : 'korb'), archivieren ? 'Archivieren' : 'Löschen', () => zu('weg'), {
      klasse: 'gefahrzeile', unten: archivieren ? `${dienst.hatMessungen(e.id) ? 'Hat Messungen' : 'Steht im Ablauf eines Tages'}: wird archiviert und aus allen Ketten entfernt.` : 'Keine Messungen: wird gelöscht.',
    }))));
  if (wahl === 'name') {
    const r = await nameSheet({ titel: 'Ereignis umbenennen', name: e.name, speichern: (n) => dienst.ereignisUmbenennen(e.id, n) });
    if (r) hinweis('Umbenannt', () => dienst.rueckgaengig(r.ergebnis));
  } else if (wahl === 'weg') {
    if (archivieren && !await bestaetigen({
      titel: `„${e.name}“ archivieren?`, knopf: 'Archivieren', gefahr: true,
      text: 'Das Ereignis wird aus allen Ketten entfernt und erscheint in keiner Auswahl mehr. In Messungen und Statistik bleibt es sichtbar.',
    })) return;
    aktion(dienst, () => dienst.ereignisEntfernen(e.id), `„${e.name}“ ${archivieren ? 'archiviert' : 'gelöscht'}`);
  }
}
