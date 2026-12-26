import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../band.dart';
import '../gemeinsam.dart';
import '../theme.dart';
import 'ereignis_detail_screen.dart';
import 'statistik_filter.dart';

class StatistikScreen extends StatefulWidget {
  const StatistikScreen({super.key});
  @override
  State<StatistikScreen> createState() => _StatistikScreenState();
}

class _StatistikScreenState extends State<StatistikScreen> {
  bool _meinTag = false;

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: SeitenListe(
          kopf: [
            const SeitenTitel('Statistik'),
            const SizedBox(height: 16),
            const StatistikFilterKopf(),
            const SizedBox(height: 8),
            BandWahl<bool>(
              werte: const [(false, 'Ereignisse'), (true, 'Mein Tag')],
              gewaehlt: _meinTag,
              onWahl: (v) => setState(() => _meinTag = v),
            ),
            const SizedBox(height: 12),
          ],
          inhalt: _meinTag ? const _MeinTag() : const _Ereignisse(),
        ),
      );
}

class _Ereignisse extends ConsumerWidget {
  const _Ereignisse();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final a = ref.watch(statistikProvider);
    final zeilen = ereignisUebersicht(daten, a.filter);
    final f = context.farben;
    // Bei großer Schrift steht der Durchschnitt unter dem Namen.
    final gestapelt = context.grosseSchrift;
    if (zeilen.isEmpty) return const LeerHinweis('Keine Messungen im gewählten Zeitraum.');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, z) in zeilen.indexed) ...[
        if (i > 0) const Divider(),
        Druckflaeche(
          semantik: '${z.name}, Durchschnitt ${formatDauer(z.kennzahlen.durchschnitt)}, '
              '${z.kennzahlen.anzahl} ${z.kennzahlen.anzahl == 1 ? 'Messung' : 'Messungen'}, Summe ${formatDauer(z.kennzahlen.summe)}',
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => EreignisDetailScreen(ereignisId: z.ereignisId))),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  WortText(z.name, stil: ueberschrift(21, breite: 88)),
                  const SizedBox(height: 3),
                  Text('${z.kennzahlen.anzahl}× · ${formatDauer(z.kennzahlen.summe)}',
                      style: zahl(13, farbe: f.muted)),
                  if (gestapelt) Text('Ø ${formatDauer(z.kennzahlen.durchschnitt)}', style: ueberschrift(20)),
                ]),
              ),
              if (!gestapelt) ...[
                const SizedBox(width: 10),
                SizedBox(width: 64, height: 30, child: _Sparkline(z.verlauf)),
                const SizedBox(width: 12),
                Text('Ø ${formatDauer(z.kennzahlen.durchschnitt)}', style: ueberschrift(20)),
              ],
            ]),
          ),
        ),
      ],
    ]);
  }
}

class _Sparkline extends StatelessWidget {
  const _Sparkline(this.punkte);
  final List<VerlaufPunkt> punkte;
  @override
  Widget build(BuildContext context) {
    if (punkte.length < 2) return const SizedBox();
    final f = context.farben;
    return LineChart(LineChartData(
      gridData: const FlGridData(show: false),
      titlesData: const FlTitlesData(show: false),
      borderData: FlBorderData(show: false),
      lineTouchData: const LineTouchData(enabled: false),
      lineBarsData: [
        LineChartBarData(
          spots: [for (var i = 0; i < punkte.length; i++) FlSpot(i.toDouble(), minuten(punkte[i].durchschnitt))],
          color: f.ink,
          barWidth: 2,
          dotData: const FlDotData(show: false),
          isCurved: false,
        ),
      ],
    ));
  }
}

class _MeinTag extends ConsumerWidget {
  const _MeinTag();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final a = ref.watch(statistikProvider);
    final t = meinTag(daten, a.filter);
    final f = context.farben;
    if (t.tage == 0) return const LeerHinweis('Keine Messungen im gewählten Zeitraum.');
    final maxMin = t.zeilen.map((z) => minuten(z.proTag)).fold<double>(0, (a, b) => a > b ? a : b);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 4),
      Text(formatDauer(t.summeProTag), style: ueberschrift(56, breite: 75)),
      const SizedBox(height: 4),
      Text('gemessen pro Tag, Ø aus ${t.tage} ${t.tage == 1 ? 'Tag' : 'Tagen'} mit Messungen',
          style: TextStyle(color: f.muted, fontSize: 15)),
      const SizedBox(height: 20),
      for (final z in t.zeilen)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Tooltip(
            triggerMode: TooltipTriggerMode.tap,
            // Name und Wert stehen schon in der Zeile.
            excludeFromSemantics: true,
            message: '${z.name}: Ø ${formatDauer(z.proTag)} pro Tag',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: WortText(z.name, stil: const TextStyle(fontFamily: schriftText, fontSize: 16, fontWeight: FontWeight.w700))),
                Text(formatDauer(z.proTag), style: zahl(15, gewicht: FontWeight.w600)),
              ]),
              const SizedBox(height: 5),
              BandLaenge(maxMin == 0 ? 0 : minuten(z.proTag) / maxMin, hoehe: 22),
            ]),
          ),
        ),
    ]);
  }
}
