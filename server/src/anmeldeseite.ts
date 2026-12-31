// Die einzige Seite ohne Anmeldung, ohne weitere Dateien. Sie geht auch ohne Script,
// das kleine hier zeigt nur auf Wunsch den Code beim Abtippen.
// Farben und Formen aus docs/design.md.

const STIL = `
:root { --paper:#E9ECEE; --surface:#F7F8F9; --ink:#232A31; --muted:#535E68; --stop:#A04A3A; --band:#DDC078; --auf-band:#232A31; color-scheme: light dark; }
@media (prefers-color-scheme: dark) { :root { --paper:#171B1F; --surface:#20262B; --ink:#E3E7E9; --muted:#A3ADB5; --stop:#D98A76; --band:#CDB06A; --auf-band:#1B2025; } }
* { box-sizing: border-box; }
body { margin: 0; min-height: 100vh; min-height: 100dvh; background: var(--paper); color: var(--ink);
  font: 1rem/1.5 system-ui, sans-serif; display: grid; grid-template-columns: minmax(0, 26rem); place-content: center;
  padding: max(24px, env(safe-area-inset-top)) 24px max(24px, env(safe-area-inset-bottom)); }
.band { height: 40px; border: 2px solid var(--ink); border-radius: 20px 20px 4px 20px;
  background: repeating-linear-gradient(90deg, var(--auf-band) 0 2px, transparent 2px 12px) 12px 100% / calc(100% - 24px) 12px no-repeat, var(--band); }
h1 { margin: 20px 0 4px; font-size: min(2.25rem, 14vw); overflow-wrap: anywhere; line-height: 1.1; font-stretch: condensed; font-weight: 800; }
p { margin: 0 0 20px; color: var(--muted); }
.meldung { color: var(--stop); font-weight: 700; }
label { display: block; margin: 0 0 6px; font-weight: 700; }
small { font-weight: 400; color: var(--muted); font-size: 1rem; }
#format { margin: 0 0 8px; }
.leise { display: block; margin: 0 0 20px; background: transparent; color: var(--ink); }
.leise[hidden] { display: none; }
input { width: 100%; min-height: 52px; margin: 0 0 8px; padding: 0 16px; font: inherit; color: var(--ink);
  background: var(--surface); border: 2px solid var(--ink); border-radius: 24px 24px 4px 24px; }
input::placeholder { color: var(--muted); opacity: 1; }
.versteckt { position: absolute; width: 1px; height: 1px; min-height: 0; padding: 0; margin: -1px; overflow: hidden; clip-path: inset(50%); border: 0; }
button { min-height: 52px; padding: 0 28px; font: inherit; font-weight: 700; color: var(--auf-band); background: var(--band);
  border: 2px solid var(--ink); border-radius: 24px 24px 4px 24px; cursor: pointer; }
form > button:not(.leise) { margin-top: 12px; }
a { display: inline-block; padding: 12px 0; margin-left: 20px; color: var(--ink); }
:focus-visible { outline: 3px solid var(--ink); outline-offset: 3px; }
`;

const SKRIPT = `
const feld = document.getElementById('code'), knopf = document.getElementById('zeigen');
const zeigen = (an) => { feld.type = an ? 'text' : 'password'; knopf.textContent = an ? 'Code verbergen' : 'Code anzeigen'; };
knopf.hidden = false;
knopf.onclick = () => { zeigen(feld.type === 'password'); feld.focus(); };
document.forms[0].onsubmit = () => zeigen(false);
`;

const maskiert = (text: string) => text.replace(/[&<>"']/g, (z) => `&#${z.charCodeAt(0)};`);

interface Angaben {
  /** Immer ein fester Text. */
  meldung?: string;
  /** Man kam aus der App und kann ohne Anmeldung zurück. */
  zurueck?: boolean;
  /** Schon eingegebener Name des Geräts. */
  name?: string;
}

export function anmeldeseite(status: number, { meldung, zurueck = false, name = '' }: Angaben = {}): Response {
  const nonce = Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join('');
  const html = `<!DOCTYPE html>
<html lang="de">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex">
<meta name="theme-color" content="#E9ECEE" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#171B1F" media="(prefers-color-scheme: dark)">
<title>${meldung ? 'Fehler: ' : ''}StoppApp – Anmelden</title>
<link rel="icon" href="data:,">
<style nonce="${nonce}">${STIL}</style>
</head>
<body>
<main>
<div class="band" aria-hidden="true"></div>
<h1>StoppApp</h1>
<p>Gib deinen Zugangscode ein. Auf diesem Gerät ist das nur einmal nötig. Messungen, die schon hier gespeichert sind, bleiben erhalten.</p>
<form method="post" action="/anmelden">
${meldung ? `<p class="meldung" id="meldung" role="alert">${meldung}</p>` : ''}
<input class="versteckt" type="text" name="benutzername" value="StoppApp" autocomplete="username" readonly tabindex="-1" aria-hidden="true">
<label for="code">Zugangscode</label>
<input id="code" name="code" type="password" autocomplete="current-password" autocapitalize="characters" autocorrect="off" spellcheck="false" maxlength="200" required autofocus${meldung ? ' aria-invalid="true" aria-describedby="meldung format"' : ' aria-describedby="format"'}>
<p id="format">Sechs Blöcke mit je fünf Zeichen. Groß und klein, Leerzeichen und Striche sind egal.</p>
<button class="leise" type="button" id="zeigen" hidden>Code anzeigen</button>
<label for="geraet">Name dieses Geräts <small>(freiwillig)</small></label>
<input id="geraet" name="geraet" type="text" autocomplete="off" maxlength="40" placeholder="z. B. Handy" value="${maskiert(name)}">
<button>Anmelden</button>${zurueck ? '\n<input type="hidden" name="zurueck" value="1">\n<a href="/">Zurück zur App</a>' : ''}
</form>
</main>
<script nonce="${nonce}">${SKRIPT}</script>
</body>
</html>`;
  return new Response(html, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy':
        `default-src 'none'; style-src 'nonce-${nonce}'; script-src 'nonce-${nonce}'; img-src data:; form-action 'self'; base-uri 'none'; frame-ancestors 'none'`,
      // Mit „no-referrer“ schickte der Browser beim Absenden „Origin: null“, und die Herkunft wäre nicht prüfbar.
      'referrer-policy': 'same-origin',
    },
  });
}
