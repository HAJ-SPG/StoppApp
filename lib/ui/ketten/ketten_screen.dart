import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../band.dart';
import '../gemeinsam.dart';
import '../theme.dart';
import 'kette_detail_screen.dart';

class KettenScreen extends StatefulWidget {
  const KettenScreen({super.key});
  @override
  State<KettenScreen> createState() => _KettenScreenState();
}

class _KettenScreenState extends State<KettenScreen> {
  bool _ereignisse = false;

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: SeitenListe(
          kopf: [
            const SeitenTitel('Ketten'),
            const SizedBox(height: 14),
            BandWahl(
              werte: const [(false, 'Ketten'), (true, 'Ereignisse')],
              gewaehlt: _ereignisse,
              onWahl: (v) => setState(() => _ereignisse = v),
            ),
            const SizedBox(height: 18),
          ],
          inhalt: _ereignisse ? const _EreignisseTab() : const _KettenTab(),
        ),
      );
}

/// Legt eine Kette an und öffnet sie zum Füllen.
Future<void> neueKetteAnlegen(BuildContext context, WidgetRef ref) async {
  final dienst = ref.read(dienstProvider);
  late int id;
  final a = await ketteFormSheet(context, speichern: (name, farbe) {
    final (a, i) = dienst.ketteAnlegen(name, farbe);
    id = i;
    return a;
  });
  if (a == null || !context.mounted) return;
  hinweisZeigen(context, 'Kette angelegt', () => dienst.rueckgaengig(a));
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => KetteDetailScreen(ketteId: id)));
}

/// Sheet für Name und Farbe einer Kette. Bei einem fachlichen Fehler bleibt es
/// mit der Eingabe offen.
Future<Aenderung?> ketteFormSheet(BuildContext context,
    {String titel = 'Neue Kette',
    String name = '',
    int farbe = 0,
    required Aenderung Function(String name, int farbe) speichern}) {
  final ctrl = TextEditingController(text: name);
  var gewaehlt = farbe;
  final fokus = FocusNode();
  String? fehler;
  return sheetZeigen<Aenderung>(
    context,
    (c) => StatefulBuilder(
      builder: (c, setState) {
        final f = c.farben;
        void fertig() {
          try {
            Navigator.pop(c, speichern(ctrl.text, gewaehlt));
          } on FachFehler catch (e) {
            setState(() => fehler = e.meldung);
            ansagen(c, e.meldung);
            fokus.requestFocus();
          }
        }

        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
          child: SafeArea(
            child: ListView(shrinkWrap: true, children: [
              SheetTitel(titel),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: ctrl,
                  focusNode: fokus,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: 'Name', errorText: fehler, errorMaxLines: 4),
                  onChanged: (_) {
                    if (fehler != null) setState(() => fehler = null);
                  },
                  // Behält den Fokus, falls der Name nicht geht.
                  onEditingComplete: fertig,
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(spacing: 12, runSpacing: 12, children: [
                  for (var i = 0; i < 6; i++)
                    Tooltip(
                      message: kettenFarbNamen[i],
                      excludeFromSemantics: true,
                      child: Container(
                        width: 48,
                        height: 48,
                        foregroundDecoration: BoxDecoration(
                          borderRadius: gehaeuse(24),
                          border: gewaehlt == i ? Border.all(color: f.ink, width: 4) : null,
                        ),
                        child: Druckflaeche(
                          farbe: f.kette(i),
                          radius: gehaeuse(24),
                          rahmen: 4,
                          gewaehlt: gewaehlt == i,
                          semantik: kettenFarbNamen[i],
                          onTap: () => setState(() => gewaehlt = i),
                          child: gewaehlt == i ? Icon(Icons.check, color: f.aufKette) : const SizedBox.expand(),
                        ),
                      ),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: fertig,
                  child: const Text('Speichern'),
                ),
              ),
            ]),
          ),
        );
      },
    ),
  );
}

class _KettenTab extends ConsumerWidget {
  const _KettenTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final f = context.farben;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (daten.ketten.isEmpty)
        const LeerHinweis('Noch keine Kette. Eine Kette ist die Reihe von Ereignissen, die du an einem Tag nacheinander misst.'),
      for (final k in daten.kettenSortiert) ...[
        Druckflaeche(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => KetteDetailScreen(ketteId: k.id))),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              WortText(k.name, stil: ueberschrift(30, breite: 78)),
              const SizedBox(height: 4),
              Text('${schritteText(k.schritte.length)} · ${kettenVerwendung(daten, k.id)}',
                  style: TextStyle(color: f.muted, fontSize: 15)),
              const SizedBox(height: 10),
              BandReihe(
                k.schritte.isEmpty ? const [BandArt.offen] : [for (final _ in k.schritte) BandArt.gemessen],
                farbe: f.kette(k.farbe),
                hoehe: 30,
              ),
              const SizedBox(height: 8),
              Text(
                k.schritte.isEmpty ? 'Noch keine Schritte' : k.schritte.map(daten.ereignisName).join(' – '),
                maxLines: context.grosseSchrift ? null : 2,
                overflow: context.grosseSchrift ? null : TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15),
              ),
            ]),
          ),
        ),
        const Divider(height: 9),
      ],
      const SizedBox(height: 8),
      PlusKnopf('Neue Kette', onPressed: () => neueKetteAnlegen(context, ref)),
    ]);
  }
}

class _EreignisseTab extends ConsumerWidget {
  const _EreignisseTab();

  Future<void> _neu(BuildContext context, WidgetRef ref) async {
    final dienst = ref.read(dienstProvider);
    final a = await textEingeben(context,
        titel: 'Neues Ereignis', knopf: 'Anlegen', speichern: (name) => dienst.ereignisAnlegen(name).$1);
    if (a == null || !context.mounted) return;
    hinweisZeigen(context, 'Ereignis angelegt', () => dienst.rueckgaengig(a));
  }

  Future<void> _bearbeiten(BuildContext context, WidgetRef ref, Ereignis e) async {
    final dienst = ref.read(dienstProvider);
    final archivieren = dienst.wirdArchiviert(e.id);
    final wahl = await sheetZeigen<String>(
      context,
      (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          SheetTitel(e.name, untertitel: ereignisVerwendung(dienst.daten, e.id)),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Umbenennen'),
            onTap: () => Navigator.pop(c, 'umbenennen'),
          ),
          GefahrZeile(
            icon: archivieren ? Icons.archive_outlined : Icons.delete_outline,
            text: archivieren ? 'Archivieren' : 'Löschen',
            unten: (archivieren
                ? '${dienst.hatMessungen(e.id) ? 'Hat Messungen' : 'Steht im Ablauf eines Tages'}: '
                    'wird archiviert und aus allen Ketten entfernt.'
                : 'Keine Messungen: wird gelöscht.'),
            onTap: () => Navigator.pop(c, 'entfernen'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!context.mounted) return;
    if (wahl == 'umbenennen') {
      final a = await textEingeben(context,
          titel: 'Ereignis umbenennen', anfang: e.name, speichern: (name) => dienst.ereignisUmbenennen(e.id, name));
      if (a == null || !context.mounted) return;
      hinweisZeigen(context, 'Umbenannt', () => dienst.rueckgaengig(a));
    } else if (wahl == 'entfernen') {
      if (archivieren) {
        final ok = await bestaetigen(context,
            titel: '„${e.name}“ archivieren?',
            text: 'Das Ereignis wird aus allen Ketten entfernt und erscheint in keiner Auswahl mehr. '
                'In Messungen und Statistik bleibt es sichtbar.',
            knopf: 'Archivieren',
            gefaehrlich: true);
        if (!ok || !context.mounted) return;
      }
      aktion(context, dienst, () => dienst.ereignisEntfernen(e.id).$1,
          meldung: archivieren ? '„${e.name}“ archiviert' : '„${e.name}“ gelöscht');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final f = context.farben;
    final archiviert = daten.archivierteEreignisse;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (daten.aktiveEreignisse.isEmpty)
        const LeerHinweis('Noch keine Ereignisse. Ein Ereignis ist alles, was du messen willst, z. B. „Zähneputzen“.'),
      for (final e in daten.aktiveEreignisse) ...[
        Druckflaeche(
          onTap: () => _bearbeiten(context, ref, e),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  WortText(e.name, stil: ueberschrift(21, breite: 88)),
                  const SizedBox(height: 3),
                  Text(ereignisVerwendung(daten, e.id), style: TextStyle(color: f.muted, fontSize: 14)),
                ]),
              ),
              Icon(Icons.more_horiz, color: f.muted),
            ]),
          ),
        ),
        const Divider(),
      ],
      const SizedBox(height: 8),
      PlusKnopf('Neues Ereignis', onPressed: () => _neu(context, ref)),
      if (archiviert.isNotEmpty) ...[
        const SizedBox(height: 28),
        const AbschnittTitel('Archiviert'),
        const SizedBox(height: 6),
        for (final e in archiviert)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.name, style: ueberschrift(19, breite: 88, gewicht: FontWeight.w600, farbe: f.muted)),
                  Text(ereignisVerwendung(daten, e.id), style: TextStyle(color: f.muted, fontSize: 14)),
                ]),
                OutlinedButton(
                  onPressed: () {
                    final dienst = ref.read(dienstProvider);
                    aktion(context, dienst, () => dienst.ereignisWiederherstellen(e.id),
                        meldung: '„${e.name}“ wiederhergestellt');
                  },
                  child: const Text('Wiederherstellen'),
                ),
              ],
            ),
          ),
      ],
    ]);
  }
}
