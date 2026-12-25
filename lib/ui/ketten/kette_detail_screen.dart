import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../band.dart';
import '../gemeinsam.dart';
import '../theme.dart';
import 'ketten_screen.dart';

class KetteDetailScreen extends ConsumerWidget {
  const KetteDetailScreen({super.key, required this.ketteId});
  final int ketteId;

  Future<void> _nameFarbe(BuildContext context, WidgetRef ref, Kette k) async {
    final dienst = ref.read(dienstProvider);
    final a = await ketteFormSheet(context,
        titel: 'Name und Farbe',
        name: k.name,
        farbe: k.farbe,
        speichern: (name, farbe) => dienst.ketteBearbeiten(k.id, name: name, farbe: farbe));
    if (a == null || !context.mounted) return;
    hinweisZeigen(context, 'Gespeichert', () => dienst.rueckgaengig(a));
  }

  Future<void> _loeschen(BuildContext context, WidgetRef ref, Kette k) async {
    final dienst = ref.read(dienstProvider);
    int? ersatz;
    if (ketteWirdVerwendet(dienst.daten, k.id)) {
      final wahl = await kettenSheet(
        context,
        dienst.daten,
        titel: '„${k.name}“ löschen',
        untertitel: 'Welche Kette bekommen die Tage (${kettenVerwendung(dienst.daten, k.id)}) stattdessen?',
        ausser: k.id,
      );
      if (wahl == null || !context.mounted) return;
      ersatz = wahl is KetteGewaehlt ? wahl.ketteId : null;
    } else {
      final ok = await bestaetigen(context,
          titel: '„${k.name}“ löschen?', text: 'Messungen bleiben erhalten.', knopf: 'Löschen', gefaehrlich: true);
      if (!ok || !context.mounted) return;
    }
    final navigator = Navigator.of(context);
    final ok = aktion(context, dienst, () => dienst.ketteLoeschen(k.id, ersatz: ersatz), meldung: '„${k.name}“ gelöscht');
    if (ok) navigator.pop();
  }

  Future<void> _schrittHinzufuegen(BuildContext context, WidgetRef ref, Kette k) async {
    final dienst = ref.read(dienstProvider);
    final wahl = await ereignisSucheSheet(context, dienst.daten,
        titel: 'Schritt hinzufügen', wiederherstellenAnbieten: true);
    if (wahl == null || !context.mounted) return;
    switch (wahl) {
      case EreignisBestehend(:final id):
        aktion(context, dienst, () => dienst.schrittHinzufuegen(k.id, id), meldung: 'Schritt hinzugefügt');
      case EreignisNeu(:final name):
        aktion(context, dienst, () => dienst.schrittHinzufuegenNeu(k.id, name), meldung: 'Ereignis angelegt und hinzugefügt');
      case EreignisWiederherstellen(:final id):
        aktion(context, dienst, () => dienst.schrittWiederherstellenUndEinfuegen(k.id, id),
            meldung: 'Wiederhergestellt und hinzugefügt');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final dienst = ref.read(dienstProvider);
    final k = daten.ketten[ketteId];
    final f = context.farben;
    if (k == null) {
      return Scaffold(appBar: AppBar(), body: const Padding(padding: EdgeInsets.all(20), child: LeerHinweis('Diese Kette gibt es nicht mehr.')));
    }
    final heute = dienst.laeuftHeute(k.id);
    final haeufigkeit = <int, int>{};
    for (final e in k.schritte) {
      haeufigkeit[e] = (haeufigkeit[e] ?? 0) + 1;
    }
    return Scaffold(
      appBar: AppBar(
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Mehr',
            icon: const Icon(Icons.more_horiz),
            onSelected: (v) {
              switch (v) {
                case 'name':
                  _nameFarbe(context, ref, k);
                case 'dup':
                  late int neu;
                  final ok = aktion(context, dienst, () {
                    final (a, id) = dienst.ketteDuplizieren(k.id);
                    neu = id;
                    return a;
                  }, meldung: 'Kette dupliziert');
                  if (ok) {
                    Navigator.of(context)
                        .pushReplacement(MaterialPageRoute<void>(builder: (_) => KetteDetailScreen(ketteId: neu)));
                  }
                case 'del':
                  _loeschen(context, ref, k);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'name', child: Text('Name und Farbe')),
              PopupMenuItem(value: 'dup', child: Text('Duplizieren')),
              PopupMenuItem(value: 'del', child: Text('Kette löschen')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SeitenListe(
          inhalt: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Überschrift und Knopf getrennt: Zusammen wären sie für Screenreader kein Knopf.
            Row(children: [
              Expanded(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => _nameFarbe(context, ref, k),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        KettenPunkt(k.farbe, groesse: 34),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Semantics(
                              container: true,
                              header: true,
                              child: WortText(k.name, stil: ueberschrift(40, breite: 76))),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Name und Farbe ändern',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _nameFarbe(context, ref, k),
              ),
            ]),
            Text('Gilt: ${kettenVerwendung(daten, k.id)}', style: TextStyle(color: f.muted, fontSize: 15)),
            const SizedBox(height: 12),
            const Skala(),
            if (heute != null)
              Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: f.bandLeise, borderRadius: gehaeuse(18), border: Border.all(color: f.ink, width: 1.5)),
                child: Text(
                  'Heute läuft diese Kette (${heute.$1} von ${heute.$2} erledigt). Änderungen gelten ab morgen.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            const SizedBox(height: 16),
            if (k.schritte.isEmpty)
              const LeerHinweis('Die Kette ist noch leer. Füge den ersten Schritt hinzu.'),
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              proxyDecorator: (child, _, _) => Material(color: f.bandLeise, child: child),
              onReorderItem: (von, ziel) {
                if (ziel == von) return;
                aktion(context, dienst, () => dienst.schrittVerschieben(k.id, von, ziel), meldung: 'Umsortiert');
              },
              children: [
                for (var i = 0; i < k.schritte.length; i++)
                  _Schritt(
                    key: ValueKey('schritt-$i-${k.schritte[i]}'),
                    index: i,
                    farbe: f.kette(k.farbe),
                    name: daten.ereignisName(k.schritte[i]),
                    haeufigkeit: haeufigkeit[k.schritte[i]] ?? 1,
                    anzahl: k.schritte.length,
                    onVerschieben: (nach) => aktion(
                        context, dienst, () => dienst.schrittVerschieben(k.id, i, nach), meldung: 'Umsortiert'),
                    onEntfernen: () {
                      // Der nächste Schritt rückt unter den Zeiger nach.
                      KlickPause.jetzt();
                      aktion(context, dienst, () => dienst.schrittEntfernen(k.id, i), meldung: 'Schritt entfernt');
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            PlusKnopf('Schritt hinzufügen', onPressed: () => _schrittHinzufuegen(context, ref, k)),
          ]),
        ),
      ),
    );
  }
}

/// Ein Schritt als Stück Band in Kettenfarbe. Die Nummer ist der Ziehgriff;
/// antippen oder Eingabetaste bietet das Verschieben als Menü an.
class _Schritt extends StatelessWidget {
  const _Schritt({
    super.key,
    required this.index,
    required this.farbe,
    required this.name,
    required this.haeufigkeit,
    required this.anzahl,
    required this.onVerschieben,
    required this.onEntfernen,
  });
  final int index;
  final Color farbe;
  final String name;
  final int haeufigkeit;
  final int anzahl;
  final void Function(int nach) onVerschieben;
  final VoidCallback onEntfernen;

  Future<void> _menue(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final flaeche = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final ecke = box.localToGlobal(Offset(0, box.size.height), ancestor: flaeche);
    final nach = await showMenu<int>(
      context: context,
      position: RelativeRect.fromLTRB(ecke.dx, ecke.dy, flaeche.size.width - ecke.dx, 0),
      items: [
        PopupMenuItem(value: index - 1, enabled: index > 0, child: const Text('Nach oben')),
        PopupMenuItem(value: index + 1, enabled: index < anzahl - 1, child: const Text('Nach unten')),
        PopupMenuItem(value: 0, enabled: index > 1, child: const Text('Ganz nach oben')),
        PopupMenuItem(value: anzahl - 1, enabled: index < anzahl - 2, child: const Text('Ganz nach unten')),
      ],
    );
    if (nach != null) onVerschieben(nach);
  }

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: LayoutBuilder(builder: (context, c) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ReorderableDragStartListener(
              index: index,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: SizedBox(
                  width: 64,
                  child: Druckflaeche(
                    farbe: farbe,
                    radius: BorderRadius.circular(3),
                    rahmen: 2,
                    semantik: 'Schritt ${index + 1}, $name, verschieben',
                    onTap: () => _menue(context),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: f.ink, width: 2),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.drag_handle, color: f.aufKette, size: 22),
                        const SizedBox(width: 4),
                        Text('${index + 1}',
                            textScaler: TextScaler.noScaling, style: ueberschrift(20, farbe: f.aufKette)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: ueberschrift(
                          wortGroesse(context, name, 21, c.maxWidth - 64 - 14 - 48, (g) => ueberschrift(g, breite: 88)),
                          breite: 88)),
                  if (haeufigkeit > 1)
                    Text('$haeufigkeit× in der Kette', style: TextStyle(color: f.muted, fontSize: 14)),
                ],
              ),
            ),
            Center(
              child: IconButton(
                tooltip: 'Schritt ${index + 1}, $name, entfernen',
                icon: const Icon(Icons.close),
                onPressed: onEntfernen,
              ),
            ),
          ]),
        ),
      )),
    );
  }
}
