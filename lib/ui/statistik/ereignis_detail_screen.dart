import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../band.dart';
import '../gemeinsam.dart';
import '../theme.dart';
import 'statistik_filter.dart';

class EreignisDetailScreen extends ConsumerWidget {
  const EreignisDetailScreen({super.key, required this.ereignisId});
  final int ereignisId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final a = ref.watch(statistikProvider);
    final messungen = gefilterteMessungen(daten, a.filter).where((m) => m.ereignisId == ereignisId).toList();
    final dauern = [for (final m in messungen) m.stopp!.difference(m.start)];
    final k = kennzahlen(dauern);
    final u = uhrzeiten(messungen, daten.tageswechsel);
    final wochentage = nachWochentag(messungen);
    String zeit(int m) => uhrzeitAusMinuten(m, daten.tageswechsel);
    final starts = [for (final p in u.punkte) p.minutenSeitTageswechsel]..sort();
    final diagramme = messungen.isEmpty
        ? const <Widget>[]
        : <Widget>[
            _Abschnitt(
              titel: verlaufProWoche(a.filter) ? 'Verlauf (Ø pro Woche)' : 'Verlauf (Ø pro Tag)',
              vorlesen: [
                for (final p in verlauf(messungen, a.filter)) '${datumKurz(p.tag)} ${formatDauer(p.durchschnitt)}',
              ].join(', '),
              child: _VerlaufDiagramm(verlauf(messungen, a.filter), k.median, a.filter),
            ),
            _Abschnitt(
              titel: 'Uhrzeit',
              vorlesen: 'Start im Durchschnitt ${zeit(u.durchschnitt ?? starts.first)}, '
                  'frühestens ${zeit(starts.first)}, spätestens ${zeit(starts.last)}',
              child: _UhrzeitDiagramm(u, daten.tageswechsel, a.filter),
            ),
            _Abschnitt(
                titel: 'Verteilung',
                vorlesen: [
                  for (final h in histogramm(dauern))
                    if (h.anzahl > 0) '${formatDauer(h.von)} bis ${formatDauer(h.bis)}: ${h.anzahl} mal',
                ].join(', '),
                child: _Histogramm(histogramm(dauern))),
            _Abschnitt(
                titel: 'Nach Wochentag',
                vorlesen: [
                  for (final (i, d) in wochentage.indexed)
                    if (d != null) '${wochentagKurz[i]} Ø ${formatDauer(d)}',
                ].join(', '),
                child: _Wochentage(wochentage)),
          ];
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: SeitenListe(
          breite: 1040,
          kopf: [
            SeitenTitel(daten.ereignisName(ereignisId)),
            const SizedBox(height: 16),
            const StatistikFilterKopf(),
            const SizedBox(height: 8),
          ],
          inhalt: messungen.isEmpty
              ? const LeerHinweis('Keine Messungen im gewählten Zeitraum.')
              : LayoutBuilder(builder: (context, c) {
                  final spalten = c.maxWidth >= 720 ? 2 : 1;
                  final breite = (c.maxWidth - 32 * (spalten - 1)) / spalten;
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _Kennzahlen(k),
                    Wrap(spacing: 32, children: [for (final d in diagramme) SizedBox(width: breite, child: d)]),
                  ]);
                }),
        ),
      ),
    );
  }
}

/// Kennzahlen: der Durchschnitt groß, das Übrige als Reihe darunter.
class _Kennzahlen extends StatelessWidget {
  const _Kennzahlen(this.k);
  final Kennzahlen k;
  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final werte = [
      ('Median', formatDauer(k.median)),
      ('Anzahl', '${k.anzahl}'),
      ('Min', formatDauer(k.min)),
      ('Max', formatDauer(k.max)),
      ('Summe', formatDauer(k.summe)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        label: 'Durchschnitt ${formatDauer(k.durchschnitt)}',
        excludeSemantics: true,
        child: Text('Ø ${formatDauer(k.durchschnitt)}', style: ueberschrift(56, breite: 75)),
      ),
      const SizedBox(height: 14),
      Wrap(spacing: 24, runSpacing: 12, children: [
        for (final (t, w) in werte)
          MergeSemantics(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: TextStyle(fontSize: 14, color: f.muted)),
              Text(w, style: zahl(17, gewicht: FontWeight.w600)),
            ]),
          ),
      ]),
    ]);
  }
}

class _Abschnitt extends StatelessWidget {
  const _Abschnitt({required this.titel, required this.vorlesen, required this.child});
  final String titel;

  /// Die Werte des Diagramms für Screenreader.
  final String vorlesen;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AbschnittTitel(titel),
          const SizedBox(height: 10),
          Semantics(
            container: true,
            label: vorlesen,
            excludeSemantics: true,
            // Achsen wachsen nur begrenzt mit, sonst überdecken sie sich.
            child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3, child: SizedBox(height: 200, child: child)),
          ),
        ]),
      );
}

FlGridData _raster(BuildContext context, {double? abstand}) => FlGridData(
      horizontalInterval: abstand,
      drawVerticalLine: false,
      getDrawingHorizontalLine: (_) => FlLine(color: context.farben.line.withValues(alpha: 0.6), strokeWidth: 1),
    );

AxisTitles _keine() => const AxisTitles();

/// So viele Tage liegen zwischen zwei Datumsangaben, damit sie in [breite] passen.
double _datumsIntervall(BuildContext context, StatistikFilter f, double breite) {
  final platz = MediaQuery.textScalerOf(context).scale(74);
  final stuecke = math.max(1, ((breite - 48 - platz / 2) / platz).floor());
  return math.max(1, ((f.anzahlTage - 1) / stuecke).ceil()).toDouble();
}

AxisTitles _datumsAchse(BuildContext context, StatistikFilter f, double breite) {
  final abstand = _datumsIntervall(context, f, breite);
  return AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 26,
      interval: abstand,
      // Nur auf Vielfachen des Abstands (sonst überlappt das letzte), und am
      // Rand nach innen gerückt.
      getTitlesWidget: (v, meta) => v.round() % abstand.round() != 0
          ? const SizedBox()
          : SideTitleWidget(
              meta: meta,
              space: 4,
              fitInside: SideTitleFitInsideData.fromTitleMeta(meta, distanceFromEdge: 0),
              child: Text(datumKurz(f.von.plusTage(v.round())), style: achsenStil(context)),
            ),
    ),
  );
}

/// Abstand der Linien an der Minutenachse, bei kurzen Dauern in Sekunden.
double _minutenSchritt(double max) => const [
      1 / 60, 2 / 60, 5 / 60, 10 / 60, 15 / 60, 0.5, 1.0, 2.0, 5.0, 10.0, 15.0, 30.0, 60.0, 120.0, 240.0,
    ].firstWhere((s) => max / s <= 5, orElse: () => (max / 5 / 60).ceil() * 60);

/// Oberes Ende der Achse, über dem höchsten Wert.
double _achsenEnde(double max, double schritt) => ((max / schritt + 1e-6).floor() + 1) * schritt;

AxisTitles _minutenAchse(BuildContext context, double schritt) => AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 38,
        interval: schritt,
        getTitlesWidget: (v, meta) {
          if (v == meta.max) return const SizedBox();
          final s = (v * 60).round();
          return Text(schritt < 1 ? '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}' : '${s ~/ 60}',
              style: achsenStil(context));
        },
      ),
    );

LineTouchTooltipData _linienTooltip(BuildContext context, String Function(LineBarSpot) text) =>
    LineTouchTooltipData(
      getTooltipColor: (_) => context.farben.ink,
      getTooltipItems: (spots) => [
        for (final s in spots)
          s.barIndex == 0 ? LineTooltipItem(text(s), TextStyle(color: context.farben.paper, fontSize: 14)) : null,
      ],
    );

class _VerlaufDiagramm extends StatelessWidget {
  const _VerlaufDiagramm(this.punkte, this.median, this.filter);
  final List<VerlaufPunkt> punkte;
  final Duration median;
  final StatistikFilter filter;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    double x(Tag t) => t.tageSeit(filter.von).toDouble();
    final hoechster = [median, for (final p in punkte) p.durchschnitt].map(minuten).reduce(math.max);
    final schritt = _minutenSchritt(hoechster);
    return LayoutBuilder(builder: (context, c) => LineChart(LineChartData(
      minX: 0,
      maxX: math.max(1, filter.anzahlTage - 1).toDouble(),
      minY: 0,
      maxY: _achsenEnde(hoechster, schritt),
      gridData: _raster(context, abstand: schritt),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: _keine(),
        rightTitles: _keine(),
        leftTitles: _minutenAchse(context, schritt),
        bottomTitles: _datumsAchse(context, filter, c.maxWidth),
      ),
      extraLinesData: ExtraLinesData(horizontalLines: [
        HorizontalLine(y: minuten(median), color: f.muted, strokeWidth: 1, dashArray: const [5, 4]),
      ]),
      lineTouchData: LineTouchData(
        touchTooltipData: _linienTooltip(context, (s) {
          final p = punkte[s.spotIndex];
          return '${datumKurz(p.tag)}: Ø ${formatDauer(p.durchschnitt)}';
        }),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: [for (final p in punkte) FlSpot(x(p.tag), minuten(p.durchschnitt))],
          color: f.ink,
          barWidth: 2.5,
          dotData: FlDotData(
            show: punkte.length < 40,
            getDotPainter: (_, _, _, _) =>
                FlDotCirclePainter(radius: 5, color: f.band, strokeWidth: 2, strokeColor: f.ink),
          ),
        ),
      ],
    )));
  }
}

class _UhrzeitDiagramm extends StatelessWidget {
  const _UhrzeitDiagramm(this.u, this.tageswechsel, this.filter);
  final UhrzeitAuswertung u;
  final int tageswechsel;
  final StatistikFilter filter;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final ys = u.punkte.map((p) => p.minutenSeitTageswechsel.toDouble());
    final minY = (ys.reduce(math.min) / 60).floor() * 60.0;
    final maxY = math.max(minY + 60, (ys.reduce(math.max) / 60).ceil() * 60.0);
    final schrittweite = maxY - minY <= 120 ? 30.0 : ((maxY - minY) / 4 / 60).ceil() * 60.0;
    return LayoutBuilder(builder: (context, c) => ScatterChart(ScatterChartData(
      minX: 0,
      maxX: math.max(1, filter.anzahlTage - 1).toDouble(),
      minY: minY,
      maxY: maxY,
      gridData: _raster(context, abstand: schrittweite),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: _keine(),
        rightTitles: _keine(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: context.grosseSchrift ? 60 : 48,
            interval: schrittweite,
            getTitlesWidget: (v, meta) => v == meta.min || v == meta.max
                ? const SizedBox()
                : Text(uhrzeitAusMinuten(v.round(), tageswechsel), style: achsenStil(context)),
          ),
        ),
        bottomTitles: _datumsAchse(context, filter, c.maxWidth),
      ),
      scatterSpots: [
        for (final p in u.punkte)
          ScatterSpot(
            p.tag.tageSeit(filter.von).toDouble(),
            p.minutenSeitTageswechsel.toDouble(),
            dotPainter: FlDotCirclePainter(radius: 5, color: f.band, strokeWidth: 1.5, strokeColor: f.ink),
          ),
      ],
      scatterTouchData: ScatterTouchData(
        touchTooltipData: ScatterTouchTooltipData(
          getTooltipColor: (_) => f.ink,
          getTooltipItems: (s) => ScatterTooltipItem(
            '${datumKurz(filter.von.plusTage(s.x.round()))}: ${uhrzeitAusMinuten(s.y.round(), tageswechsel)}',
            textStyle: TextStyle(color: f.paper, fontSize: 14),
          ),
        ),
      ),
    ), duration: Duration.zero)
        .withDurchschnitt(context, u.durchschnitt, tageswechsel));
  }
}

extension on ScatterChart {
  Widget withDurchschnitt(BuildContext context, int? avg, int tageswechsel) {
    if (avg == null) return this;
    final f = context.farben;
    // Über dem Diagramm, damit es keine Punkte verdeckt.
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
            color: f.band, borderRadius: gehaeuse(12), border: Border.all(color: f.ink, width: 1.5)),
        child: Text('Ø-Start ${uhrzeitAusMinuten(avg, tageswechsel)}',
            style: zahl(13, gewicht: FontWeight.w600, farbe: f.aufBand)),
      ),
      const SizedBox(height: 8),
      Expanded(child: this),
    ]);
  }
}

BarTouchData _balkenTooltip(BuildContext context, String Function(int gruppe, double wert) text) => BarTouchData(
      touchTooltipData: BarTouchTooltipData(
        getTooltipColor: (_) => context.farben.ink,
        getTooltipItem: (g, gi, rod, ri) =>
            BarTooltipItem(text(g.x, rod.toY), TextStyle(color: context.farben.paper, fontSize: 14)),
      ),
    );

class _Histogramm extends StatelessWidget {
  const _Histogramm(this.klassen);
  final List<HistogrammKlasse> klassen;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    String bereich(HistogrammKlasse k) => '${formatDauer(k.von)}–${formatDauer(k.bis)}';
    final meiste = klassen.map((k) => k.anzahl).reduce(math.max);
    final schritt = math.max(1, (meiste / 4).ceil()).toDouble();
    return BarChart(BarChartData(
      maxY: _achsenEnde(meiste.toDouble(), schritt),
      gridData: _raster(context, abstand: schritt),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: _keine(),
        rightTitles: _keine(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: schritt,
            getTitlesWidget: (v, meta) => v == meta.max
                ? const SizedBox()
                : Text(v.round().toString(), style: achsenStil(context)),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 26,
            getTitlesWidget: (v, meta) {
              final i = v.round();
              if (i != 0 && i != klassen.length - 1 && i != klassen.length ~/ 2) return const SizedBox();
              return Text(formatDauer(klassen[i].von), style: achsenStil(context));
            },
          ),
        ),
      ),
      barTouchData: _balkenTooltip(context, (g, w) => '${bereich(klassen[g])}: ${w.round()}×'),
      barGroups: [
        for (var i = 0; i < klassen.length; i++)
          BarChartGroupData(x: i, barRods: [
            BarChartRodData(
              toY: klassen[i].anzahl.toDouble(),
              color: f.band,
              width: 16,
              borderSide: BorderSide(color: f.ink, width: 1.5),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            ),
          ]),
      ],
    ));
  }
}

class _Wochentage extends StatelessWidget {
  const _Wochentage(this.werte);
  final List<Duration?> werte;
  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final hoechster = werte.nonNulls.map(minuten).fold(0.0, math.max);
    final schritt = _minutenSchritt(hoechster);
    return BarChart(BarChartData(
      maxY: _achsenEnde(hoechster, schritt),
      gridData: _raster(context, abstand: schritt),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: _keine(),
        rightTitles: _keine(),
        leftTitles: _minutenAchse(context, schritt),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 26,
            getTitlesWidget: (v, meta) => Text(wochentagKurz[v.round()], style: achsenStil(context)),
          ),
        ),
      ),
      barTouchData: _balkenTooltip(context, (g, w) {
        final d = werte[g];
        return '${wochentagKurz[g]}: ${d == null ? '–' : 'Ø ${formatDauer(d)}'}';
      }),
      barGroups: [
        for (var i = 0; i < 7; i++)
          BarChartGroupData(x: i, barRods: [
            BarChartRodData(
              toY: werte[i] == null ? 0 : minuten(werte[i]!),
              color: f.band,
              width: 18,
              borderSide: BorderSide(color: f.ink, width: 1.5),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            ),
          ]),
      ],
    ));
  }
}
