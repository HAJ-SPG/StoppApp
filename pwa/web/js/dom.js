// Kleine Oberfläche ohne Framework: h() beschreibt Elemente, abgleichen() ändert nur, was anders ist.
// So bleiben Fokus, Rollposition und Übergänge erhalten.

export const h = (tag, p, ...kinder) => ({ tag, p: p ?? {}, kinder: kinder.flat(3).filter((k) => k !== null && k !== undefined && k !== false && k !== '') });

/** Aufrufe, die erst messen können, wenn alles in der Seite steht. */
let nachher = [];

const SVG = 'http://www.w3.org/2000/svg';

function eigenschaft(el, name, neu, alt) {
  if (neu === alt) return;
  if (name === 'style') {
    for (const k of Object.keys(alt ?? {})) if (!(k in (neu ?? {}))) el.style.removeProperty(k);
    for (const [k, v] of Object.entries(neu ?? {})) if (v !== alt?.[k]) el.style.setProperty(k, v);
  } else if (name.startsWith('on')) el[name] = neu ?? null;
  else if (name === 'value') { if (el.value !== String(neu ?? '')) el.value = neu ?? ''; }
  else if (name === 'checked') el.checked = !!neu;
  else if (name === 'ref' || name === 'key') { /* nur für diese Datei */ }
  else if (neu === null || neu === undefined || neu === false) el.removeAttribute(name);
  else el.setAttribute(name, neu === true ? '' : neu);
}

function anpassen(el, v, ns) {
  const alt = el.beschreibung;
  el.beschreibung = v;
  // Erst die Kinder: Ein <select> kann nur einen Wert annehmen, den es schon anbietet.
  kinderAnpassen(el, v.kinder, ns);
  for (const k of Object.keys(alt?.p ?? {})) if (!(k in v.p)) eigenschaft(el, k, null, alt.p[k]);
  for (const k of Object.keys(v.p)) eigenschaft(el, k, v.p[k], alt?.p[k]);
  if (v.p.ref) nachher.push([v.p.ref, el]);
  return el;
}

function anlegen(v, ns) {
  if (typeof v !== 'object') return document.createTextNode(v);
  const n = v.tag === 'svg' ? SVG : ns;
  return anpassen(n ? document.createElementNS(n, v.tag) : document.createElement(v.tag), v, n);
}

function kinderAnpassen(el, kinder, ns) {
  const alte = [...el.childNodes].filter((n) => n.nodeType === 3 || n.beschreibung);
  const mitSchluessel = new Map(), uebrig = [];
  for (const n of alte) { const k = n.beschreibung?.p.key; if (k === undefined) uebrig.push(n); else mitSchluessel.set(k, n); }
  const behalten = new Set();
  let i = 0, vorher = null;
  for (const v of kinder) {
    const text = typeof v !== 'object', k = text ? undefined : v.p.key;
    const n = k === undefined ? uebrig[i++] : mitSchluessel.get(k);
    let neu;
    if (n && !behalten.has(n) && (text ? n.nodeType === 3 : n.beschreibung?.tag === v.tag)) {
      if (!text) neu = anpassen(n, v, v.tag === 'svg' ? SVG : ns);
      else { neu = n; if (n.nodeValue !== String(v)) n.nodeValue = v; }
    } else neu = anlegen(v, ns);
    behalten.add(neu);
    const platz = vorher ? vorher.nextSibling : el.firstChild;
    if (platz !== neu) el.insertBefore(neu, platz);
    vorher = neu;
  }
  for (const n of alte) if (!behalten.has(n)) n.remove();
}

/** Zeichnet die Beschreibungen als einzigen Inhalt von `el`. */
export function abgleichen(el, ...kinder) {
  kinderAnpassen(el, h('', null, kinder).kinder, null);
  const l = nachher;
  nachher = [];
  for (const [f, x] of l) f(x);
}

/** Merkt sich das letzte Ergebnis, solange die Argumente dieselben sind. */
export function gemerkt(f) {
  let a = null, r;
  return (...x) => {
    if (!a || x.some((v, i) => v !== a[i])) { r = f(...x); a = x; }
    return r;
  };
}

// ---------------------------------------------------------------- Zeichnen

let zeichner = () => {}, geplant = false;
export const zeichnerSetzen = (f) => { zeichner = f; };
const offene = new Set();

/** Zeichnet noch vor dem nächsten Bild neu. Mehrere Aufrufe werden zu einem. */
export function zeichne() {
  if (geplant) return;
  geplant = true;
  queueMicrotask(() => { geplant = false; zeichner(); for (const s of offene) s.zeichnen(); });
}

// ---------------------------------------------------------------- Dialoge

/**
 * Öffnet ein Sheet und liefert, womit es geschlossen wurde (undefined = abgebrochen).
 * `bau(zu)` beschreibt den Inhalt, `zu(wert)` schließt.
 */
export function sheet(bau, { art = '', stil = null } = {}) {
  return new Promise((fertig) => {
    const el = document.createElement('dialog');
    el.className = `sheet ${art}`;
    for (const [k, v] of Object.entries(stil ?? {})) el.style.setProperty(k, v);
    // Gleich weitermachen: Das Ereignis „close“ kommt je nach Browser später.
    const zu = (w) => { el.close(); fertig(w); };
    const s = { zeichnen: () => abgleichen(el, bau(zu)) };
    offene.add(s);
    const seit = performance.now();
    // Der zweite Klick eines Doppelklicks trifft schon den Hintergrund.
    el.addEventListener('click', (e) => { if (e.target === el && performance.now() - seit > 350) el.close(); });
    el.addEventListener('close', () => { offene.delete(s); el.remove(); tastatur(); fertig(undefined); });
    s.zeichnen();
    document.body.append(el);
    el.showModal();
    // Sonst bekäme die Überschrift den Fokus.
    el.querySelector('input[autofocus]')?.focus();
  });
}
/** Schließt alles Offene, zum Beispiel wenn die Seite darunter wechselt. */
export const alleSchliessen = () => { for (const d of document.querySelectorAll('dialog[open]')) d.close(); };

// Auf dem iPhone legt sich die Tastatur über die Seite, statt sie zu verkleinern.
function tastatur() {
  const v = window.visualViewport;
  if (v) document.documentElement.style.setProperty('--tastatur', `${Math.max(0, Math.round(window.innerHeight - v.height - v.offsetTop))}px`);
}
window.visualViewport?.addEventListener('resize', tastatur);

// ---------------------------------------------------------------- Hinweise

let uhr = null;
const hinweisEl = () => document.getElementById('hinweis');

/** Kurzer Hinweis, mit `zurueck` samt Knopf „Rückgängig“. */
export function hinweis(text, zurueck = null, fehler = false) {
  const el = hinweisEl(), weg = () => { clearTimeout(uhr); el.hidden = true; };
  const los = (ms) => { clearTimeout(uhr); uhr = setTimeout(weg, ms); };
  el.className = fehler ? 'fehler' : '';
  abgleichen(el, h('span', { onclick: weg }, text), zurueck && h('button', { onclick: () => { weg(); zurueck(); } }, 'Rückgängig'));
  el.hidden = false;
  if (el.showPopover) { if (el.matches(':popover-open')) el.hidePopover(); el.showPopover(); }
  el.onpointerenter = el.onfocusin = () => clearTimeout(uhr);
  el.onpointerleave = el.onfocusout = () => los(3000);
  ansagen(text);
  los(5000);
}
export const hinweisWeg = () => { clearTimeout(uhr); hinweisEl().hidden = true; };
export const fehlerZeigen = (text) => hinweis(text, null, true);

/** Sagt Text für Screenreader an. */
export function ansagen(text) {
  const el = document.getElementById('ansage');
  el.textContent = '';
  setTimeout(() => { el.textContent = text; }, 50);
}
