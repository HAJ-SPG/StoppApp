// Einstellungen, Abgleich, Geräte und die Leisten am oberen Rand.
import { fehlerZeigen, h, sheet, zeichne } from './dom.js';
import { aktion, bestaetigen, skala } from './teile.js';
import { unterseitenKopf } from './ketten.js';
import { MIN, datumVon, datumVoll, dauerText, minutenText } from './zeit.js';
import { app, geheZu } from './zustand.js';
import { VERSION } from './fassung.js';

const pwa = () => window.stoppappPwa;
const abschnitt = (titel, text, ...kinder) => h('section', { class: 'abschnitt' }, h('h2', null, titel), text && h('p', { class: 'leise' }, text), kinder);

export function einstellungen() {
  const { dienst } = app, weg = installWeg();
  return h('div', { class: 'seite' }, unterseitenKopf(), h('header', { class: 'seitentitel' }, h('div', null, h('h1', null, 'Einstellungen')), skala()),
    abschnitt('Tageswechsel', 'Ein Tag läuft vom Tageswechsel bis zum nächsten. Eine Änderung gilt ab sofort für neue Messungen; bestehende behalten ihren Tag.',
      h('select', { class: 'uhrzeit', 'aria-label': 'Tageswechsel', value: dienst.daten.tageswechsel, onchange: (e) => { const m = Number(e.target.value); aktion(dienst, () => dienst.tageswechselSetzen(m), `Tageswechsel ${minutenText(m)}`); } },
        Array.from({ length: 25 }, (_, i) => h('option', { value: i * 15 }, minutenText(i * 15))))),
    app.abgleich && abgleichBereich(),
    weg && abschnitt('App installieren', WEGE[weg], weg === 'knopf' && h('button', { class: 'voll', onclick: () => pwa().installieren() }, 'Installieren')),
    abschnitt('Info', `StoppApp, Version ${VERSION}`, pwa()?.neueVersion && h('button', { class: 'voll', onclick: neueVersionLaden }, 'Neue Version laden')));
}

// ---------------------------------------------------------------- Installieren

const EIGEN = 'Die installierte App hat ihren eigenen Speicher und holt deine Daten beim ersten Öffnen vom Server.';
const WEGE = {
  knopf: 'Eigenes Symbol, eigenes Fenster, funktioniert ohne Internet.',
  iphone: `In Safari auf „Teilen“ tippen, dann „Zum Home-Bildschirm“ wählen. ${EIGEN}`,
  macSafari: `In der Menüleiste „Ablage“ öffnen und „Zum Dock hinzufügen“ wählen. ${EIGEN}`,
  android: 'Das Menü des Browsers öffnen und „App installieren“ oder „Zum Startbildschirm hinzufügen“ wählen.',
  rechner: 'Diese Seite in Chrome oder Edge öffnen und in der Adresszeile auf das Installationssymbol klicken.',
};
function installWeg() {
  if (matchMedia('(display-mode: standalone)').matches || navigator.standalone === true) return null;
  if (pwa()?.installBereit) return 'knopf';
  const ua = navigator.userAgent, mac = ua.includes('Macintosh');
  if (/iPhone|iPad/.test(ua) || (mac && navigator.maxTouchPoints > 1)) return 'iphone';
  if (ua.includes('Android')) return 'android';
  return mac && ua.includes('Safari') && !ua.includes('Chrome') ? 'macSafari' : 'rechner';
}

// ---------------------------------------------------------------- Abgleich

function vor(ms) {
  const min = Math.floor(ms / MIN), std = Math.floor(min / 60), tage = Math.floor(std / 24);
  if (min < 1) return 'gerade eben';
  return min < 60 ? `vor ${min} Min` : std < 24 ? `vor ${std} h` : tage === 1 ? 'vor 1 Tag' : `vor ${tage} Tagen`;
}
function abgleichText(z, offen, jetzt) {
  if (z.laeuft && !z.problem) return 'Wird abgeglichen …';
  const stand = z.zuletzt === null ? '' : ` Zuletzt abgeglichen: ${vor(jetzt - z.zuletzt)}.`, mehr = (offen ? ' Deine Änderungen sind auf diesem Gerät gespeichert und werden später übertragen.' : '') + stand;
  switch (z.problem) {
    case null: return z.zuletzt === null ? 'Wird abgeglichen …' : offen ? 'Änderungen werden gleich übertragen.' : `Abgeglichen: ${vor(jetzt - z.zuletzt)}.`;
    case 'offline': return `Offline.${mehr}`;
    case 'anmelden': return `Anmeldung nötig.${mehr}`;
    case 'anderesKonto': return 'Die Daten auf diesem Gerät gehören zu einem anderen Zugangscode als dem, mit dem du angemeldet bist. Damit sich nichts vermischt, wird nicht abgeglichen. War das ein Versehen, melde dieses Gerät unten ab, behalte die Daten und melde dich mit dem richtigen Zugangscode an.';
    case 'spaeter': return `Der Server hat seine Grenze für heute erreicht, es geht von selbst weiter.${mehr}`;
    case 'veraltet': return `Für den Abgleich ist eine neue Version der App nötig. Lade die App neu.${mehr}`;
    case 'speicher': return 'Die letzte Änderung ist noch nicht gespeichert, deshalb wartet der Abgleich.';
    default: return `Der Abgleich hat nicht geklappt, er wird wiederholt.${mehr}`;
  }
}

function abgleichBereich() {
  const { abgleich, dienst } = app, z = abgleich.zustand, uhr = z.uhrAbweichung;
  return abschnitt('Abgleich', 'Deine Daten sind auf allen Geräten gleich, auf denen du angemeldet bist.',
    h('p', { class: 'stand', role: 'status' }, abgleichText(z, abgleich.offeneAenderungen, dienst.jetzt)),
    uhr !== null && Math.abs(uhr) > 2 * MIN && h('p', null, `Die Uhr dieses Geräts geht ${uhr < 0 ? 'nach' : 'vor'} (etwa ${dauerText(Math.abs(uhr))}). Stelle sie richtig, sonst stimmen die Zeiten der Messungen nicht.`),
    h('div', { class: 'knoepfe links' }, z.problem === 'anmelden' ? h('button', { class: 'voll', disabled: beschaeftigt, onclick: anmelden }, beschaeftigt ? 'Moment …' : 'Anmelden')
      : z.problem !== 'anderesKonto' && h('button', { class: 'umriss', disabled: z.laeuft, onclick: () => abgleich.jetzt() }, 'Jetzt abgleichen'),
    ['anderesKonto', 'anmelden'].includes(z.problem) && h('button', { class: 'umriss', onclick: entfernen }, 'Daten hier entfernen')),
    z.problem !== 'anmelden' && geraete());
}

async function entfernen() {
  const { abgleich, dienst } = app, offen = abgleich.offeneAenderungen;
  if (!await bestaetigen({
    titel: 'Daten von diesem Gerät entfernen?', knopf: offen ? 'Trotzdem entfernen' : 'Entfernen', gefahr: true,
    text: offen ? 'Achtung: Auf diesem Gerät gibt es Änderungen, die noch nicht übertragen sind. Sie gehen dabei verloren.' : 'Alles ist übertragen. Beim Abgleich bleiben die Daten erhalten.',
  })) return;
  dienst.geraetLeeren();
  await dienst.gespeichert;
  abgleich.jetzt();
}

/** Speichert zuerst alles, was noch offen ist. */
async function gesichert() {
  const { dienst } = app;
  await dienst.gespeichert;
  if (!dienst.allesGespeichert) await dienst.erneutSpeichern();
  return dienst.allesGespeichert;
}
let beschaeftigt = false;
async function mitWarten(f) {
  if (beschaeftigt) return undefined;
  beschaeftigt = true;
  zeichne();
  try { return await f(); } finally { beschaeftigt = false; zeichne(); }
}
/** Nur bei Verbindung: Ohne Netz käme statt der Anmeldeseite eine Fehlerseite des Browsers. */
const anmelden = () => mitWarten(async () => {
  await app.abgleich.kurzWarten();
  const z = app.abgleich.zustand;
  if (!z.laeuft && !z.problem) return;
  if (z.laeuft || z.problem !== 'anmelden') fehlerZeigen('Die Anmeldung ist gerade nicht erreichbar. Prüfe die Verbindung.');
  else if (await gesichert()) location.href = 'anmelden';
});
async function neueVersionLaden() { if (await gesichert()) pwa().neueVersionLaden(); }

// ---------------------------------------------------------------- Geräte

let liste = null, listeFehler = false;
export async function geraeteLaden() {
  if (!app.abgleich) return;
  try {
    liste = (await app.netz.geraete()).sort((a, b) => b.dieses - a.dieses || b.zuletzt - a.zuletzt);
    listeFehler = false;
  } catch { listeFehler = true; }
  zeichne();
}
export function nachAbgleich() { if (listeFehler && !app.abgleich.zustand.problem) geraeteLaden(); }

function geraete() {
  const { jetzt } = app.dienst;
  return h('div', { class: 'geraete' }, h('h3', null, 'Angemeldete Geräte'), liste === null ? h('p', { class: 'leise' }, listeFehler ? 'Die Liste ist gerade nicht erreichbar.' : 'Wird geladen …') : [
    h('ul', null, liste.map((g) => h('li', { key: g.kennung }, h('span', { class: 'eintrag klein' }, h('b', null, g.name),
      h('small', { class: 'dunkel' }, `${g.dieses ? 'Dieses Gerät' : `Zuletzt benutzt: ${jetzt - g.zuletzt < 120 * MIN ? 'vor Kurzem' : vor(jetzt - g.zuletzt)}`}, angemeldet am ${datumVoll(datumVon(g.angelegt))}`)),
    h('button', { class: 'umriss', disabled: beschaeftigt, 'aria-label': `${g.name} abmelden`, onclick: () => (g.dieses ? diesesAbmelden(() => app.netz.abmelden(g.kennung)) : anderesAbmelden(g)) }, 'Abmelden')))),
    h('button', { class: 'text', disabled: beschaeftigt, onclick: () => diesesAbmelden(() => app.netz.ueberallAbmelden(), true) }, 'Überall abmelden')]);
}
/** Eine schon beendete Anmeldung zählt als Erfolg. */
const versuchen = (f) => mitWarten(async () => {
  try { await f(); return true; } catch (e) {
    if (e.problem === 'anmelden') return true;
    fehlerZeigen('Das Abmelden hat nicht geklappt. Prüfe die Verbindung und versuche es noch einmal.');
    return false;
  }
});
async function anderesAbmelden(g) {
  if (await bestaetigen({ titel: `„${g.name}“ abmelden?`, text: 'Das Gerät gleicht dann nicht mehr ab. Was dort schon gespeichert ist, bleibt auf dem Gerät.', knopf: 'Abmelden' }) && await versuchen(() => app.netz.abmelden(g.kennung))) geraeteLaden();
}
async function diesesAbmelden(abmelden, ueberall = false) {
  const { abgleich, dienst } = app;
  await mitWarten(() => abgleich.kurzWarten());
  const wahl = await sheet((zu) => h('div', { class: 'frage' }, h('h2', { tabindex: '-1', autofocus: true }, ueberall ? 'Überall abmelden?' : 'Dieses Gerät abmelden?'),
    ueberall && h('p', null, 'Auf jedem Gerät brauchst du dann wieder den Zugangscode.'), h('p', null, 'Sollen die Daten auf diesem Gerät bleiben?'),
    abgleich.offeneAenderungen && h('p', null, h('b', null, 'Achtung: Auf diesem Gerät gibt es Änderungen, die noch nicht übertragen sind. Wenn du die Daten entfernst, gehen sie verloren.')),
    h('div', { class: 'stapel' }, h('button', { class: 'voll', onclick: () => zu('behalten') }, 'Daten behalten'), h('button', { class: 'voll gefahr', onclick: () => zu('entfernen') }, 'Daten entfernen'), h('button', { class: 'text', onclick: () => zu() }, 'Abbrechen'))), { art: 'mitte' });
  if (!wahl || !await versuchen(abmelden)) return;
  if (wahl === 'entfernen') { dienst.geraetLeeren(); await dienst.gespeichert; }
  liste = null;
  abgleich.jetzt();
}

// ---------------------------------------------------------------- Leiste oben

export function streifen() {
  const { dienst, abgleich, hinweise } = app, problem = abgleich?.zustand.problem;
  const s = (text, knopf = null, onclick = null, art = '') => h('aside', { class: `streifen-oben ${art}`, role: 'status' }, h('span', null, text), knopf && h('button', { class: 'text', disabled: beschaeftigt, onclick }, beschaeftigt ? 'Moment …' : knopf));
  if (dienst.speicherFehler) return s('Die letzte Änderung ist noch nicht gespeichert.', 'Erneut speichern', () => dienst.erneutSpeichern(), 'schlimm');
  if (!dienst.speicher) return s('Dieser Browser speichert nichts dauerhaft (z. B. privates Fenster). Beim Schließen gehen die Messungen verloren.');
  if (hinweise.length) return s(hinweise.length <= 2 ? hinweise.join(' ') : `Beim Abgleich wurden ${hinweise.length} Messungen angepasst, damit sie zusammenpassen. Zuletzt: ${hinweise.at(-1)}`, 'Verstanden', () => { app.hinweise = []; zeichne(); });
  if (problem === 'anmelden') return s('Zum Abgleichen bitte wieder anmelden. Hier geht alles weiter wie gewohnt.', 'Anmelden', anmelden);
  if (problem === 'anderesKonto') return s('Kein Abgleich: Die Daten hier gehören zu einem anderen Zugangscode.', 'Ansehen', () => geheZu('einstellungen'));
  if (pwa()?.neueVersion) return s('Eine neue Version ist bereit. Eine laufende Messung läuft weiter.', 'Neu laden', neueVersionLaden);
  return null;
}
