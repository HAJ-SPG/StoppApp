import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../gemeinsam.dart';
import '../ketten/ketten_screen.dart';
import '../theme.dart';

/// Noch keine Kette angelegt: Dann führt der große Button direkt zur Messung.
bool ohneKetten(Datenbestand d) => d.ketten.isEmpty;

/// „Erste Messung“ bzw. „Nächste Messung“, solange es keine Kette gibt.
String messungOhneKette(Datenbestand d) => d.messungen.isEmpty ? 'Erste Messung' : 'Nächste Messung';

/// Wann der große Button zuletzt gestartet oder gestoppt hat.
final _geschaltet = Expando<DateTime>();

/// Wann zuletzt ein Schritt übersprungen wurde.
final _uebersprungen = Expando<DateTime>();

/// Der große Button je nach Zustand.
void grosserKnopf(BuildContext context, WidgetRef ref) {
  final dienst = ref.read(dienstProvider);
  final z = dienst.heuteZustand;
  // Der zweite Klick eines Doppelklicks soll nicht gleich wieder umschalten.
  final zuletzt = _geschaltet[dienst];
  if (zuletzt != null && dienst.jetzt.difference(zuletzt).abs() < const Duration(milliseconds: 500)) return;
  switch (z.modus) {
    case HeuteModus.bereit:
    case HeuteModus.laeuft:
      if (aktion(context, dienst, dienst.knopfDruecken, rueckgaengig: false)) {
        _geschaltet[dienst] = dienst.jetzt;
        ansagen(context, _ansage(z, dienst));
      }
    case HeuteModus.keineKette:
      ohneKetten(dienst.daten) ? einschieben(context, ref) : ketteFuerHeuteWaehlen(context, ref);
    case HeuteModus.erledigt:
      einschieben(context, ref);
  }
}

String _ansage(HeuteZustand vorher, StoppDienst dienst) {
  final d = dienst.daten;
  final gestoppt = vorher.laufend;
  if (gestoppt == null) return '${d.ereignisName(d.laufendeMessung!.ereignisId)} läuft';
  final m = d.messungen[gestoppt.id]!;
  final naechstes = dienst.heuteZustand.naechstesEreignisId;
  return [
    '${d.ereignisName(m.ereignisId)} gestoppt, ${formatDauer(m.stopp!.difference(m.start))}.',
    if (naechstes != null) 'Als Nächstes: ${d.ereignisName(naechstes)}',
  ].join(' ');
}

/// „Kette für heute wählen“: legt eine Tagesausnahme für heute an.
Future<void> ketteFuerHeuteWaehlen(BuildContext context, WidgetRef ref) async {
  final dienst = ref.read(dienstProvider);
  final heute = dienst.heute;
  final info = tageskette(dienst.daten, heute);
  final wahl = await kettenSheet(
    context,
    dienst.daten,
    titel: 'Kette für heute wählen',
    untertitel: 'Gilt nur für heute. Die Wochenregel bleibt unverändert.',
    wochenregelAnbieten: info.hatAusnahme,
    neueKetteAnbieten: true,
    aktuell: dienst.daten.tageslaeufe[heute]?.ketteId,
  );
  if (wahl == null || !context.mounted) return;
  switch (wahl) {
    case KetteGewaehlt(:final ketteId):
      aktion(context, dienst, () => dienst.ketteFuerTageSetzen([heute], ketteId),
          meldung: 'Kette für heute: ${dienst.daten.ketten[ketteId]?.name}');
    case KeineKetteGewaehlt():
      aktion(context, dienst, () => dienst.ketteFuerTageSetzen([heute], null), meldung: 'Heute keine Kette');
    case NeueKetteGewaehlt():
      // Nicht gleich für heute setzen: Der Tageslauf wäre ein Schnappschuss ohne Schritte.
      await neueKetteAnlegen(context, ref);
    case WochenregelGewaehlt():
      aktion(context, dienst, () => dienst.wochenregelVerwenden([heute]), meldung: 'Wochenregel für heute');
  }
}

void ueberspringen(BuildContext context, WidgetRef ref) {
  final dienst = ref.read(dienstProvider);
  final zuletzt = _uebersprungen[dienst];
  if (zuletzt != null && dienst.jetzt.difference(zuletzt).abs() < const Duration(milliseconds: 500)) return;
  _uebersprungen[dienst] = dienst.jetzt;
  final z = dienst.heuteZustand;
  final name = z.naechstesEreignisId == null ? '' : dienst.daten.ereignisName(z.naechstesEreignisId!);
  // Der nächste Schritt steht gleich an derselben Stelle.
  KlickPause.jetzt();
  aktion(context, dienst, dienst.ueberspringen, meldung: '„$name“ übersprungen');
}

Future<void> einschieben(BuildContext context, WidgetRef ref) async {
  final dienst = ref.read(dienstProvider);
  final wahl = await ereignisSucheSheet(context, dienst.daten, titel: ohneKetten(dienst.daten) ? 'Was willst du messen?' : 'Einschieben');
  if (wahl == null || !context.mounted) return;
  switch (wahl) {
    case EreignisBestehend(:final id):
      aktion(context, dienst, () => dienst.einschieben(id), meldung: '„${dienst.daten.ereignisName(id)}“ läuft');
    case EreignisNeu(:final name):
      aktion(context, dienst, () => dienst.einschiebenNeu(name), meldung: '„${name.trim()}“ läuft');
    case EreignisWiederherstellen():
      break;
  }
}

Future<void> naechstesWaehlen(BuildContext context, WidgetRef ref, HeuteZustand z) async {
  final dienst = ref.read(dienstProvider);
  final d = dienst.daten;
  final pos = await sheetZeigen<int>(
    context,
    (c) {
      final f = c.farben;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.75),
          child: ListView(
            shrinkWrap: true,
            children: [
              const SheetTitel('Nächstes wählen', untertitel: 'Der große Button macht dann diesen Schritt.'),
              for (final s in z.waehlbareSchritte)
                ListTile(
                  leading: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s.position == z.naechster ? f.band : null,
                      borderRadius: gehaeuse(18),
                      border: Border.all(color: f.ink, width: 2),
                    ),
                    child: Text('${s.position + 1}',
                        textScaler: TextScaler.noScaling,
                        style: zahl(14, gewicht: FontWeight.w600, farbe: s.position == z.naechster ? f.aufBand : f.ink)),
                  ),
                  title: Text(
                    d.ereignisName(s.ereignisId),
                    style: s.status == SchrittStatus.uebersprungen
                        ? const TextStyle(decoration: TextDecoration.lineThrough)
                        : const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: s.status == SchrittStatus.uebersprungen ? const Text('übersprungen') : null,
                  trailing: s.position == z.naechster ? Icon(Icons.check, color: f.ink, semanticLabel: 'ausgewählt') : null,
                  onTap: () => Navigator.pop(c, s.position),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
  if (pos == null || !context.mounted) return;
  aktion(context, dienst, () => dienst.naechstesWaehlen(pos), rueckgaengig: false);
}

const _korrekturMinuten = [2, 5, 10, 15, 30];

Future<void> zeitKorrigieren(BuildContext context, WidgetRef ref) async {
  final dienst = ref.read(dienstProvider);
  await sheetZeigen<void>(
    context,
    (c) {
      Widget reihe(String titel, bool Function(Duration) moeglich, void Function(Duration) los) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titel, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in _korrekturMinuten)
                  OutlinedButton(
                    onPressed: moeglich(Duration(minutes: m))
                        ? () {
                            Navigator.pop(c);
                            los(Duration(minutes: m));
                          }
                        : null,
                    child: Text('$m Min', style: zahl(15, gewicht: FontWeight.w600)),
                  ),
              ]),
            ]),
          );
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const SheetTitel('Zeit korrigieren'),
            reihe('Gestoppt vor', dienst.kannGestopptVor, (d) {
              aktion(context, dienst, () => dienst.gestopptVor(d), meldung: 'Gestoppt vor ${d.inMinutes} Min');
            }),
            reihe('Begonnen vor', (_) => true, (d) {
              aktion(context, dienst, () => dienst.begonnenVor(d), meldung: 'Start korrigiert');
            }),
            GefahrZeile(
              icon: Icons.delete_outline,
              text: 'Messung verwerfen',
              onTap: () {
                Navigator.pop(c);
                aktion(context, dienst, dienst.verwerfen, meldung: 'Messung verworfen');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
