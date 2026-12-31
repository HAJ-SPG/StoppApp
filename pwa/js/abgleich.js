// Gleicht den Dienst mit dem Server ab. Läuft neben der Bedienung, die nie darauf wartet.
import { LEER, alsJson, ausJson, mitSaetzen, unterschiede, zufallsKennung } from './modell.js';
import { angenommen, empfangen, offeneSaetze, zurueckgesetzt } from './stand.js';
import { MIN } from './zeit.js';
import { gleichesVereinen, zusammenfuehren } from './zusammenfuehren.js';

/** Problem: offline, anmelden, anderesKonto, spaeter, veraltet, abgelehnt, speicher, fehler. */
export class AbgleichFehler extends Error {
  constructor(problem, text = problem) { super(text); this.problem = problem; }
}

// ---------------------------------------------------------------- Verbindung zum Worker

const FASSUNG = '1'; // wie in server/src/abgleich.ts

async function fragen(pfad, inhalt = null) {
  let antwort, text;
  try {
    antwort = await fetch(pfad, {
      method: inhalt ? 'POST' : 'GET',
      body: inhalt && JSON.stringify(inhalt),
      headers: { 'x-stoppapp': FASSUNG, ...(inhalt && { 'content-type': 'application/json' }) },
      cache: 'no-store', credentials: 'same-origin',
      // Eine Umleitung führt zur Anmeldeseite, nie zu Daten.
      redirect: 'manual', signal: AbortSignal.timeout(30000),
    });
    text = await antwort.text();
  } catch { throw new AbgleichFehler('offline'); }
  if (antwort.type === 'opaqueredirect' || antwort.status === 401) throw new AbgleichFehler('anmelden');
  let d = null;
  try { d = JSON.parse(text); } catch { /* keine Antwort der Schnittstelle */ }
  const s = antwort.status, grund = d?.fehler;
  if (s === 200 && d && !grund) return d;
  if (s === 409 && grund === 'stand') return null;
  throw new AbgleichFehler(s === 409 && grund === 'konto' ? 'anderesKonto' : s === 403 && grund === 'anmelden' ? 'anmelden'
    : s === 400 || s === 413 ? 'abgelehnt' : s === 426 ? 'veraltet' : grund === 'spaeter' ? 'spaeter' : 'fehler', `Status ${s}`);
}

export const netz = {
  async holen(seit) {
    const d = await fragen(`api/abgleich?seit=${seit}`);
    try {
      if (typeof d.konto !== 'string' || typeof d.epoche !== 'string' || !Number.isSafeInteger(d.nummer)) throw new SyntaxError('Kopf');
      return { ...d, saetze: d.saetze.map(ausJson) };
    } catch { throw new AbgleichFehler('fehler', 'Unlesbare Antwort'); }
  },
  /** Die neue Nummer oder null, wenn der Server schon weiter ist und nichts übernommen hat. */
  async senden({ konto, geraet, epoche, nummer, sendung }) {
    const d = await fragen('api/abgleich', { konto, geraet, epoche, nummer, kennung: sendung.kennung, saetze: sendung.saetze.map(alsJson) });
    return d && d.nummer;
  },
  geraete: async () => (await fragen('api/geraete')).geraete,
  abmelden: (kennung) => fragen('api/abmelden', { kennung }),
  ueberallAbmelden: () => fragen('api/abmelden', { alle: true }),
};

// ---------------------------------------------------------------- Ein vollständiger Abgleich

export class Abgleicher {
  /** Abweichung der Geräteuhr von der des Servers in ms, positiv = geht vor. */
  uhrAbweichung = null;
  constructor({ dienst, netz: n, beiHinweis = () => {}, saetzeJeSendung = 400, zeichenJeSendung = 128 * 1024 }) {
    Object.assign(this, { dienst, netz: n, beiHinweis, saetzeJeSendung, zeichenJeSendung });
  }
  get #stand() { return this.dienst.daten.abgleich; }

  async abgleichen() {
    let holen = true;
    // Jede verlorene Runde heißt: Ein anderes Gerät war schneller.
    for (let verloren = 0; verloren < 10;) {
      this.#pruefenObOffen();
      const sendung = this.#stand.unterwegs;
      if (sendung) {
        await this.#sichern();
        const s = this.#stand;
        if (s.unterwegs !== sendung) continue; // inzwischen geleert
        let nummer;
        try {
          nummer = await this.netz.senden({ konto: s.konto, geraet: s.geraet, epoche: s.epoche, nummer: s.nummer, sendung });
        } catch (e) {
          // Sonst käme dieselbe Sendung ewig wieder, auch wenn man den Grund beseitigt.
          if (e.problem === 'abgelehnt' && !this.dienst.geschlossen && this.#stand.geraet === s.geraet) {
            this.dienst.abgleichStandSetzen({ ...this.#stand, unterwegs: null });
          }
          throw e;
        }
        this.#pruefenObGleich(s.geraet);
        if (nummer === null) {
          verloren++;
          holen = true;
          this.dienst.abgleichStandSetzen({ ...s, unterwegs: null });
        } else this.dienst.abgleichStandSetzen(angenommen(s, sendung.saetze, nummer));
      }
      if (holen) await this.#holen();
      holen = false;
      const offen = offeneSaetze(this.#stand, this.dienst.daten);
      if (offen.length === 0) return this.#sichern();
      this.dienst.abgleichStandSetzen({ ...this.#stand, unterwegs: { kennung: zufallsKennung(), saetze: this.#paket(offen) } });
    }
    throw new AbgleichFehler('fehler', 'Zu viele gleichzeitige Änderungen');
  }

  /** So viel auf einmal, wie der Server annimmt und schnell verarbeitet. */
  #paket(offen) {
    const paket = [];
    let zeichen = 0;
    for (const s of offen.slice(0, this.saetzeJeSendung)) {
      zeichen += JSON.stringify(alsJson(s)).length;
      if (paket.length && zeichen > this.zeichenJeSendung) break;
      paket.push(s);
    }
    return paket;
  }

  async #holen() {
    let s = this.#stand, seit = s.nummer, neuerServer = false, saetze = [];
    for (;;) {
      const seite = await this.netz.holen(seit);
      if (seite.zeit) this.uhrAbweichung = this.dienst.jetzt - seite.zeit;
      if (s.konto !== null && s.konto !== seite.konto) throw new AbgleichFehler('anderesKonto');
      if ((s.epoche !== null && s.epoche !== seite.epoche) || seite.nummer < seit) {
        // Wiederhergestellt oder neu: alles neu zusammenführen.
        s = { ...s, epoche: seite.epoche, nummer: 0 };
        neuerServer = true;
        saetze = [];
        seit = 0;
        continue;
      }
      saetze.push(...seite.saetze);
      seit = seite.nummer;
      s = { ...s, konto: seite.konto, epoche: seite.epoche, nummer: seite.nummer };
      if (!seite.mehr) break;
    }
    this.#pruefenObGleich(s.geraet);
    const da = this.#stand;
    if (!saetze.length && !neuerServer && da.nummer === s.nummer && da.epoche === s.epoche) return;
    let eigen = this.dienst.daten;
    if (neuerServer) {
      // Gleichnamiges, das inzwischen neu auf den Server kam, ist dasselbe.
      const [basis, daten] = gleichesVereinen(s.basis, eigen, mitSaetzen(LEER, saetze));
      eigen = daten;
      s = zurueckgesetzt({ ...s, basis }, daten);
    }
    const basis = s.basis;
    s = empfangen(s, saetze, eigen);
    const { daten, hinweise } = zusammenfuehren({ basis, eigen, server: s.basis, gemischt: s.fehlt.size > 0 });
    this.dienst.abgleichUebernehmen({ ...daten, abgleich: s });
    this.dienst.tagesSicherstellen();
    if (hinweise.length) this.beiHinweis(hinweise);
  }

  /** Wurde das Gerät inzwischen geleert, gehört die Antwort zu nichts mehr. */
  #pruefenObGleich(geraet) {
    this.#pruefenObOffen();
    if (this.#stand.geraet !== geraet) throw new AbgleichFehler('fehler', 'Daten wurden entfernt');
  }
  #pruefenObOffen() { if (this.dienst.geschlossen) throw new AbgleichFehler('fehler', 'Geschlossen'); }
  /** Erst muss sicher auf dem Gerät liegen, was der Server gleich bekommt. */
  async #sichern() {
    await this.dienst.gespeichert;
    this.#pruefenObOffen();
    if (this.dienst.speicherFehler) throw new AbgleichFehler('speicher');
  }
}

// ---------------------------------------------------------------- Wann abgeglichen wird

/** Beim Öffnen, kurz nach jeder Änderung, jede Minute und wenn die App wieder sichtbar oder online ist. */
export class AbgleichDienst {
  zustand = { laeuft: false, zuletzt: null, problem: null, uhrAbweichung: null };
  #laeuft = null; #bald = null; #fehlschlaege = 0; #nichtVor = 0; #beendet = false; #beobachter = new Set(); #aufhoeren;

  constructor({ dienst, netz: n, beiHinweis }) {
    this.dienst = dienst;
    this.abgleicher = new Abgleicher({ dienst, netz: n, beiHinweis });
    this.#aufhoeren = dienst.beobachten(() => this.#geaendert());
    this.takt = setInterval(() => { if (document.visibilityState === 'visible') this.#anstossen(); }, MIN);
    this.jetzt();
  }
  beobachten(f) { this.#beobachter.add(f); return () => this.#beobachter.delete(f); }
  #setzen(z) { this.zustand = z; if (!this.#beendet) for (const f of [...this.#beobachter]) f(); }

  get offeneAenderungen() {
    const s = this.dienst.daten.abgleich;
    return s.unterwegs !== null || unterschiede(s.basis, this.dienst.daten).length > 0;
  }
  #geaendert() {
    if (this.#laeuft || this.#beendet) return;
    // Kurz sammeln: Oft folgen mehrere Änderungen aufeinander.
    clearTimeout(this.#bald);
    this.#bald = setTimeout(() => { if (this.offeneAenderungen) this.#anstossen(); }, 1000);
  }
  #anstossen() { if (Date.now() >= this.#nichtVor) this.jetzt(); }
  /** Die App ist wieder zu sehen oder hat wieder Netz. */
  wiederDa() { if (this.zustand.problem !== 'spaeter') this.#nichtVor = 0; this.#anstossen(); }

  jetzt() {
    this.#laeuft ??= this.#abgleichen().finally(() => {
      this.#laeuft = null;
      // Was währenddessen geändert wurde, hat niemand angestoßen.
      if (!this.zustand.problem) this.#geaendert();
    });
    return this.#laeuft;
  }
  /** Hält bei schlechtem Netz niemanden lange auf, der Abgleich läuft dann im Hintergrund weiter. */
  kurzWarten() { return Promise.race([this.jetzt(), new Promise((f) => { setTimeout(f, 6000); })]); }

  async #abgleichen() {
    if (this.#beendet) return;
    this.#setzen({ ...this.zustand, laeuft: true });
    let problem = null;
    try { await this.abgleicher.abgleichen(); } catch (e) { problem = e.problem ?? 'fehler'; }
    if (problem) {
      this.#nichtVor = Date.now() + (problem === 'spaeter' ? 30 * MIN : 5000 * 2 ** Math.min(this.#fehlschlaege, 6));
      this.#fehlschlaege++;
    } else { this.#nichtVor = 0; this.#fehlschlaege = 0; }
    this.#setzen({
      laeuft: false, zuletzt: problem ? this.zustand.zuletzt : this.dienst.jetzt, problem, uhrAbweichung: this.abgleicher.uhrAbweichung,
    });
  }
  beenden() { this.#beendet = true; clearTimeout(this.#bald); clearInterval(this.takt); this.#aufhoeren(); }
}
