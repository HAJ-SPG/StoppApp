// Zugangscodes anlegen und Geräte abmelden. Im Ordner server, im eigenen Terminal:
//   node skripte/zugangscode.mjs neu                       erster oder neuer Code, der alte gilt nicht mehr
//   node skripte/zugangscode.mjs neu --alle-abmelden       zusätzlich alle Geräte abmelden
//   node skripte/zugangscode.mjs abmelden                  alle Geräte abmelden, der Code bleibt
//   node skripte/zugangscode.mjs loeschen                  Code löschen und alle Geräte abmelden
//   node skripte/zugangscode.mjs nach-wiederherstellung    nach einer Wiederherstellung der Datenbank
// Mit --benutzer NAME für eine weitere Person, ohne Angabe für die Eigentümerin.
// Mit --lokal gegen die Testdatenbank auf diesem Rechner (--ablage ORDNER, wenn sie woanders liegt).
//
// Der Code entsteht hier und erscheint genau einmal. An wrangler und in die
// Datenbank geht nur sein Hash.
import { createInterface } from 'node:readline/promises';
import { parseArgs } from 'node:util';
import { hash, neuerCode } from '../src/zugangscode.js';
import { Abbruch, ausfuehren, DATENBANK, wrangler } from './wrangler.mjs';

function lesen() {
  try {
    return parseArgs({
      allowPositionals: true,
      options: {
        benutzer: { type: 'string', default: 'haupt' },
        'alle-abmelden': { type: 'boolean', default: false },
        lokal: { type: 'boolean', default: false },
        ablage: { type: 'string' },
      },
    });
  } catch {
    throw new Abbruch('Unbekannte Angabe. Erlaubt sind --benutzer, --alle-abmelden, --lokal und --ablage.');
  }
}

/** Zeigt den Code auf einer eigenen Bildschirmseite, die danach verschwindet. */
async function zeigen(code) {
  process.stdout.write('\x1b[?1049h\x1b[2J\x1b[H');
  const frage = createInterface({ input: process.stdin, output: process.stdout });
  try {
    await frage.question(`Dein Zugangscode:\n\n    ${code}\n\n` +
      'Speichere ihn jetzt im Passwortmanager. Er wird nie wieder angezeigt.\n' +
      'Schicke ihn niemandem und kopiere ihn in keinen Chat.\n\n' +
      'Gespeichert? Dann Eingabetaste drücken, der Code verschwindet. ');
  } catch {
    // Strg+C
    throw new Abbruch('Abgebrochen. Der neue Code gilt schon. Hast du ihn nicht gespeichert, starte den Befehl noch einmal.');
  } finally {
    frage.close();
    process.stdout.write('\x1b[2J\x1b[H\x1b[?1049l');
  }
}

await ausfuehren(async () => {
  const { values: o, positionals } = lesen();
  const befehl = positionals.length === 1 ? positionals[0] : '';
  // Wird unten in SQL eingesetzt, deshalb nur harmlose Zeichen.
  if (!/^[a-z0-9-]{1,32}$/.test(o.benutzer)) {
    throw new Abbruch('Der Name darf nur kleine Buchstaben a bis z, Ziffern und Striche enthalten, höchstens 32 Zeichen.');
  }
  const benutzer = `'${o.benutzer}'`;
  const sql = (text, mehr = []) => wrangler(
    ['d1', 'execute', DATENBANK, o.lokal ? '--local' : '--remote', '--yes', '--command', text, ...mehr],
    { lokal: o.lokal, ablage: o.ablage, still: true });

  // Ein vertippter Name soll nicht nach Erfolg aussehen.
  // Auch Geräte zählen: Scheitert „loeschen“ mittendrin, ist der Code weg und die Wiederholung muss trotzdem gehen.
  const gibtEs = () => {
    const [{ results }] = JSON.parse(sql('SELECT (SELECT count(*) FROM zugangscodes WHERE benutzer = ' + benutzer +
      ') + (SELECT count(*) FROM sitzungen WHERE benutzer = ' + benutzer + ') AS n', ['--json']));
    return results[0].n > 0;
  };
  const unbekannt = () =>
    new Abbruch(`Für „${o.benutzer}“ gibt es weder Zugangscode noch angemeldete Geräte. Es wurde nichts geändert.`);
  const mussEsGeben = () => {
    if (!gibtEs()) throw unbekannt();
  };

  switch (befehl) {
    case 'neu': {
      if (!o.lokal && !(process.stdin.isTTY && process.stdout.isTTY)) {
        throw new Abbruch('Der Code erscheint nur in einem richtigen Terminal, damit er in keinem Protokoll und keinem Chat landet.\n' +
          'Öffne selbst ein Terminal (unter Windows am besten PowerShell) und starte den Befehl dort.');
      }
      const ersetzt = gibtEs();
      if (o['alle-abmelden'] && !ersetzt) throw unbekannt();
      const code = neuerCode();
      const h = await hash('code', code.replaceAll('-', ''));
      sql(`INSERT INTO zugangscodes (benutzer, hash, angelegt) VALUES (${benutzer}, '${h}', ${Date.now()}) ` +
        'ON CONFLICT (benutzer) DO UPDATE SET hash = excluded.hash, angelegt = excluded.angelegt');
      let warnung = '';
      if (o['alle-abmelden']) {
        // Der alte Code gilt schon nicht mehr. Der neue muss trotzdem erscheinen, auch wenn das hier scheitert.
        try {
          sql(`DELETE FROM sitzungen WHERE benutzer = ${benutzer}`);
        } catch (e) {
          if (!(e instanceof Abbruch)) throw e;
          warnung = 'Achtung: Die Geräte sind noch angemeldet. Starte: node skripte/zugangscode.mjs abmelden' +
            (o.benutzer === 'haupt' ? '' : ` --benutzer ${o.benutzer}`);
        }
      }
      if (o.lokal && !process.stdout.isTTY) console.log(code);
      else await zeigen(code);
      if (warnung) throw new Abbruch(warnung);
      if (process.stdout.isTTY) {
        console.log(ersetzt ? `Der neue Zugangscode von „${o.benutzer}“ gilt, der alte nicht mehr.`
          : `Neuer Zugang „${o.benutzer}“ angelegt. Gibt es unter diesem Namen schon Messungen, gehören sie dazu.`);
      }
      return;
    }
    case 'abmelden':
      mussEsGeben();
      sql(`DELETE FROM sitzungen WHERE benutzer = ${benutzer}`);
      console.log(`Alle Geräte von „${o.benutzer}“ sind abgemeldet.`);
      return;
    case 'loeschen':
      mussEsGeben();
      sql(`DELETE FROM zugangscodes WHERE benutzer = ${benutzer}`);
      sql(`DELETE FROM sitzungen WHERE benutzer = ${benutzer}`);
      console.log(`Der Zugangscode von „${o.benutzer}“ ist gelöscht, alle seine Geräte sind abgemeldet. Die Messungen bleiben.`);
      return;
    case 'nach-wiederherstellung':
      // Mit dem alten Stand wären auch alte Codes und Sitzungen wieder gültig.
      try {
        sql('SELECT zurueck_epoche, zurueck_nummer FROM konten LIMIT 1');
      } catch (e) {
        if (!(e instanceof Abbruch)) throw e;
        throw new Abbruch('Die Datenbank ist nicht erreichbar oder älter als diese Fassung. Es wurde nichts geändert.\n' +
          `Starte zuerst: node skripte/cloudflare.mjs d1 migrations apply ${DATENBANK} --remote`);
      }
      sql('DELETE FROM zugangscodes');
      sql('DELETE FROM sitzungen');
      // Alle Geräte führen danach neu zusammen, statt auf dem alten Stand aufzubauen.
      // Ohne Sendung seit dem letzten Aufruf (doppelt gestartet) gilt dessen Marke weiter.
      const doppelt = 'sendung IS NULL AND zurueck_epoche IS NOT NULL';
      sql(`UPDATE konten SET zurueck_epoche = CASE WHEN ${doppelt} THEN zurueck_epoche ELSE epoche END, ` +
        `zurueck_nummer = CASE WHEN ${doppelt} THEN zurueck_nummer ELSE nummer END, ` +
        'sendung = NULL, epoche = lower(hex(randomblob(16)))');
      console.log('Alle Codes und Anmeldungen sind gelöscht. Lege jetzt einen neuen Code an: node skripte/zugangscode.mjs neu');
      return;
    default:
      throw new Abbruch('Aufruf: node skripte/zugangscode.mjs neu | abmelden | loeschen | nach-wiederherstellung');
  }
});
