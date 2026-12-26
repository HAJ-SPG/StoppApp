// Die einzige Seite ohne Anmeldung: ohne Script, ohne fremde oder eigene Dateien.
// Farben und Formen aus docs/design.md.

const STIL = `
:root { --paper:#E4E9ED; --surface:#F6F8F9; --ink:#11151C; --muted:#4E5966; --stop:#B92816; color-scheme: light dark; }
@media (prefers-color-scheme: dark) { :root { --paper:#11151C; --surface:#1A2029; --ink:#F0F3F5; --muted:#A3AEBA; --stop:#FF6B52; } }
* { box-sizing: border-box; }
body { margin: 0; min-height: 100vh; min-height: 100dvh; background: var(--paper); color: var(--ink);
  font: 1rem/1.5 system-ui, sans-serif; display: grid; place-items: center;
  padding: max(24px, env(safe-area-inset-top)) 24px max(24px, env(safe-area-inset-bottom)); }
main { width: 100%; max-width: 26rem; }
.band { height: 40px; border: 2px solid var(--ink); border-radius: 20px 20px 4px 20px;
  background: repeating-linear-gradient(90deg, #11151C 0 2px, transparent 2px 12px) 12px 100% / calc(100% - 24px) 12px no-repeat, #FFC71F; }
h1 { margin: 20px 0 4px; font-size: 2.25rem; line-height: 1.1; font-stretch: condensed; font-weight: 800; }
p { margin: 0 0 20px; color: var(--muted); }
.meldung { color: var(--stop); font-weight: 700; }
label { display: block; margin: 0 0 6px; font-weight: 700; }
small { font-weight: 400; color: var(--muted); font-size: 1rem; }
input { width: 100%; min-height: 52px; margin: 0 0 20px; padding: 0 16px; font: inherit; color: var(--ink);
  background: var(--surface); border: 2px solid var(--ink); border-radius: 24px 24px 4px 24px; }
input::placeholder { color: var(--muted); opacity: 1; }
.versteckt { position: absolute; width: 1px; height: 1px; min-height: 0; padding: 0; margin: -1px; overflow: hidden; clip-path: inset(50%); border: 0; }
button { min-height: 52px; padding: 0 28px; font: inherit; font-weight: 700; color: #11151C; background: #FFC71F;
  border: 2px solid var(--ink); border-radius: 24px 24px 4px 24px; cursor: pointer; }
a { display: inline-block; padding: 12px 0; margin-left: 20px; color: var(--ink); }
:focus-visible { outline: 3px solid var(--ink); outline-offset: 3px; }
`;

/** [ausDerApp]: Man kam über „Anmelden“ und kann ohne Anmeldung zurück. [meldung] ist immer ein fester Text. */
export function anmeldeseite(status: number, meldung?: string, ausDerApp = false): Response {
  const nonce = Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join('');
  const html = `<!DOCTYPE html>
<html lang="de">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex">
<meta name="theme-color" content="#E4E9ED" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#11151C" media="(prefers-color-scheme: dark)">
<title>${meldung ? 'Fehler: ' : ''}StoppApp – Anmelden</title>
<link rel="icon" href="data:,">
<style nonce="${nonce}">${STIL}</style>
</head>
<body>
<main>
<div class="band" aria-hidden="true"></div>
<h1>StoppApp</h1>
<p>Gib deinen Zugangscode ein. Auf diesem Gerät ist das nur einmal nötig.</p>
<form method="post" action="/anmelden">
${meldung ? `<p class="meldung" id="meldung" role="alert">${meldung}</p>` : ''}
<input class="versteckt" type="text" name="benutzername" value="StoppApp" autocomplete="username" readonly tabindex="-1" aria-hidden="true">
<label for="code">Zugangscode</label>
<input id="code" name="code" type="password" autocomplete="current-password" autocapitalize="characters" autocorrect="off" spellcheck="false" maxlength="200" required autofocus${meldung ? ' aria-invalid="true" aria-describedby="meldung"' : ''}>
<label for="geraet">Name dieses Geräts <small>(freiwillig)</small></label>
<input id="geraet" name="geraet" type="text" autocomplete="off" maxlength="40" placeholder="z. B. Handy">
<button>Anmelden</button>${ausDerApp ? '\n<a href="/">Zurück zur App</a>' : ''}
</form>
</main>
</body>
</html>`;
  return new Response(html, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy':
        `default-src 'none'; style-src 'nonce-${nonce}'; img-src data:; form-action 'self'; base-uri 'none'; frame-ancestors 'none'`,
      // Mit „no-referrer“ schickte der Browser beim Absenden „Origin: null“, und die Herkunft wäre nicht prüfbar.
      'referrer-policy': 'same-origin',
    },
  });
}
