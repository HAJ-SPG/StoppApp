import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../band.dart';
import '../gemeinsam.dart';
import '../heute/heute_screen.dart' show LiveZeit;
import '../theme.dart';
import 'messung_sheet.dart';

class Tagesprotokoll extends ConsumerWidget {
  const Tagesprotokoll({super.key, required this.tag});
  final Tag tag;

  Future<void> _ketteAendern(BuildContext context, WidgetRef ref, TagesProtokoll p) async {
    final dienst = ref.read(dienstProvider);
    final wahl = await kettenSheet(
      context,
      dienst.daten,
      titel: 'Kette für ${datumMittel(tag)}',
      untertitel: 'Bestehende Messungen behalten ihren Kettennamen.',
      wochenregelAnbieten: p.kette.hatAusnahme,
      aktuell: p.kette.kette?.id,
    );
    if (wahl == null || !context.mounted) return;
    switch (wahl) {
      case KetteGewaehlt(:final ketteId):
        aktion(context, dienst, () => dienst.ketteFuerTageSetzen([tag], ketteId),
            meldung: 'Kette: ${dienst.daten.ketten[ketteId]?.name}');
      case KeineKetteGewaehlt():
        aktion(context, dienst, () => dienst.ketteFuerTageSetzen([tag], null), meldung: 'Keine Kette');
      case NeueKetteGewaehlt():
        break;
      case WochenregelGewaehlt():
        aktion(context, dienst, () => dienst.wochenregelVerwenden([tag]), meldung: 'Wochenregel verwendet');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final dienst = ref.read(dienstProvider);
    final jetzt = dienst.jetzt;
    final p = tagesProtokoll(daten, tag, jetzt);
    final f = context.farben;
    final k = p.kette.kette;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Semantics(container: true, header: true, child: Text(datumLang(tag), style: ueberschrift(28))),
          KettenChip(
            name: k?.name ?? (p.kette.hatAusnahme ? 'Keine Kette' : null),
            farbe: k?.farbe,
            onTap: () => _ketteAendern(context, ref, p),
          ),
        ],
      ),
      if (p.kette.hatAusnahme)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Tagesausnahme', style: TextStyle(fontSize: 14, color: f.muted)),
        ),
      const SizedBox(height: 14),
      if (p.istZukunft)
        Text('Zukünftige Tage haben kein Protokoll, nur die Kettenzuweisung.', style: TextStyle(color: f.muted))
      else ...[
        Wrap(spacing: 24, runSpacing: 8, children: [
          _Kennzahl('Messungen', '${p.messungen.length}'),
          _Kennzahl('Gemessen', formatDauer(p.summe)),
          _Kennzahl('Lücken', formatDauer(p.lueckenSumme)),
        ]),
        const SizedBox(height: 16),
        if (p.eintraege.isEmpty) BandReihe(const [BandArt.offen]),
        for (final e in p.eintraege)
          if (e.messung != null)
            _MessungZeile(messung: e.messung!, daten: daten, anderemKettennamen: e.anderemKettennamen, tag: tag)
          else
            _LueckeZeile(luecke: e.luecke!, tag: tag),
        const SizedBox(height: 8),
        PlusKnopf('Messung nachtragen', onPressed: () => messungSheet(context, ref, tag: tag)),
      ],
    ]);
  }
}

class _Kennzahl extends StatelessWidget {
  const _Kennzahl(this.titel, this.wert);
  final String titel;
  final String wert;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titel, style: TextStyle(fontSize: 14, color: context.farben.muted)),
        Text(wert, style: ueberschrift(24)),
      ]);
}

class _MessungZeile extends ConsumerWidget {
  const _MessungZeile({
    required this.messung,
    required this.daten,
    required this.anderemKettennamen,
    required this.tag,
  });
  final Messung messung;
  final Datenbestand daten;
  final bool anderemKettennamen;
  final Tag tag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = context.farben;
    final m = messung;
    final archiviert = daten.ereignisse[m.ereignisId]?.archiviert ?? false;
    return BandZeile(
      art: m.laeuft ? BandArt.laeuft : BandArt.gemessen,
      dauer: m.dauer(ref.read(dienstProvider).jetzt),
      onTap: m.laeuft
          ? () => fehlerZeigen(context, 'Die laufende Messung wird auf dem Haupt-Screen korrigiert.')
          : () => messungSheet(context, ref, tag: tag, messung: m),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: NameUndWert(
          name: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              WortText(daten.ereignisName(m.ereignisId) + (archiviert ? ' (archiviert)' : ''),
                  stil: ueberschrift(20, breite: 88)),
              const SizedBox(height: 3),
              Text(m.laeuft ? '${formatUhrzeit(m.start)}–… läuft' : '${formatUhrzeit(m.start)}–${formatUhrzeit(m.stopp!)}',
                  style: zahl(13, farbe: f.muted)),
              if (anderemKettennamen)
                Text('gemessen unter ${m.ketteName}', style: TextStyle(fontSize: 14, color: f.muted)),
            ]),
          wert: m.laeuft
              ? LiveZeit(m, stil: ueberschrift(22, farbe: f.stop))
              : Text(formatDauer(m.stopp!.difference(m.start)), style: zahl(15, gewicht: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _LueckeZeile extends ConsumerWidget {
  const _LueckeZeile({required this.luecke, required this.tag});
  final Luecke luecke;
  final Tag tag;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = context.farben;
    return Row(children: [
      Expanded(
        child: BandZeile(
          art: null,
          child: NameUndWert(
            name: Text('Lücke ${formatDauer(luecke.dauer)}', style: TextStyle(color: f.muted, fontSize: 15)),
            wert: TextButton(
              style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6))),
              onPressed: () => messungSheet(context, ref, tag: tag, vorbelegtVon: luecke.von, vorbelegtBis: luecke.bis),
              child: const Text('+ nachtragen'),
            ),
          ),
        ),
      ),
    ]);
  }
}
