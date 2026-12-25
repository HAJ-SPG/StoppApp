import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../band.dart';
import '../gemeinsam.dart';
import '../theme.dart';

const _tagNamen = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];

int isoKalenderwoche(Tag t) {
  final donnerstag = t.plusTage(4 - t.wochentag);
  final jan1 = Tag(donnerstag.jahr, 1, 1);
  return donnerstag.tageSeit(jan1) ~/ 7 + 1;
}

String zeitraumText(StatistikAuswahl a) {
  switch (a.zeitraum) {
    case Zeitraum.woche:
      return 'KW ${isoKalenderwoche(a.von)} · ${datumKurz(a.von)}–${datumKurz(a.bis)} ${a.bis.jahr}';
    case Zeitraum.monat:
      return monatJahr(a.von.datum);
    case Zeitraum.jahr:
      return '${a.von.jahr}';
    case Zeitraum.frei:
      final fmt = DateFormat('d. M. yyyy', locale);
      return '${fmt.format(a.von.datum)} – ${fmt.format(a.bis.datum)}';
  }
}

/// Filter oben: Zeitraum, Tageskette, Wochentage, Zusammenfassung.
class StatistikFilterKopf extends ConsumerWidget {
  const StatistikFilterKopf({super.key});

  Future<void> _freiWaehlen(BuildContext context, WidgetRef ref, StatistikAuswahl a) async {
    final heute = ref.read(dienstProvider).heute;
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: heute.datum,
      initialDateRange: DateTimeRange(
        start: a.von.datum,
        end: a.bis.istNach(heute) ? heute.datum : a.bis.datum,
      ),
      locale: const Locale('de', 'AT'),
      // Die Kopfzeile hat eine feste Höhe und schnitte „Speichern“ ab.
      builder: (c, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child!),
    );
    if (r == null) return;
    ref.read(statistikProvider.notifier).freiSetzen(Tag.ausDatum(r.start), Tag.ausDatum(r.end));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(statistikProvider);
    final notifier = ref.read(statistikProvider.notifier);
    final daten = ref.watch(datenProvider);
    final f = context.farben;
    final namen = kettennamenInMessungen(daten);
    final tage = tageMitMessungen(gefilterteMessungen(daten, a.filter));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BandWahl<Zeitraum>(
        werte: const [
          (Zeitraum.woche, 'Woche'),
          (Zeitraum.monat, 'Monat'),
          (Zeitraum.jahr, 'Jahr'),
          (Zeitraum.frei, 'Frei'),
        ],
        gewaehlt: a.zeitraum,
        onWahl: (z) {
          notifier.zeitraumWaehlen(z);
          if (z == Zeitraum.frei) _freiWaehlen(context, ref, ref.read(statistikProvider));
        },
      ),
      const SizedBox(height: 4),
      Row(children: [
        if (a.zeitraum != Zeitraum.frei)
          IconButton(
              tooltip: 'Voriger Zeitraum', icon: const Icon(Icons.chevron_left), onPressed: () => notifier.blaettern(-1)),
        Expanded(
          child: a.zeitraum == Zeitraum.frei
              ? TextButton(onPressed: () => _freiWaehlen(context, ref, a), child: Text(zeitraumText(a)))
              : Text(zeitraumText(a), textAlign: TextAlign.center, style: ueberschrift(21)),
        ),
        if (a.zeitraum != Zeitraum.frei)
          IconButton(
            tooltip: 'Nächster Zeitraum',
            icon: const Icon(Icons.chevron_right),
            onPressed: notifier.kannVor ? () => notifier.blaettern(1) : null,
          ),
      ]),
      Row(children: [
        ExcludeSemantics(child: Text('Tageskette', style: TextStyle(color: f.muted))),
        const SizedBox(width: 12),
        Expanded(
          child: MergeSemantics(
            child: Semantics(
              label: 'Tageskette',
              child: DropdownButton<String?>(
            isExpanded: true,
            value: a.ketteName,
            underline: const SizedBox(),
            items: [
              const DropdownMenuItem(value: null, child: Text('Alle Ketten')),
              // Ein Filter bleibt sichtbar, auch wenn seine letzte Messung gelöscht wurde.
              for (final n in {...namen, ?a.ketteName}) DropdownMenuItem(value: n, child: Text(n)),
            ],
            onChanged: notifier.ketteSetzen,
              ),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 4),
      LayoutBuilder(
        builder: (context, c) => Row(children: [
        for (var w = 1; w <= 7; w++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: w < 7 ? wochenAbstand(c.maxWidth) : 0),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: gehaeuse(16),
                    border: Border.all(
                        color: a.wochentage.contains(w) ? f.ink : f.muted, width: a.wochentage.contains(w) ? 2 : 1),
                  ),
                  child: Druckflaeche(
                    farbe: a.wochentage.contains(w) ? f.band : Colors.transparent,
                    radius: gehaeuse(16),
                    rahmen: 2,
                    semantik: _tagNamen[w - 1],
                    an: a.wochentage.contains(w),
                    onTap: () => notifier.wochentagUmschalten(w),
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(wochentagKurz[w - 1],
                              style: TextStyle(
                                  fontWeight: a.wochentage.contains(w) ? FontWeight.w700 : FontWeight.w400,
                                  color: a.wochentage.contains(w) ? f.aufBand : f.ink)),
                        ),
                      ),
                    ),
                  ),
                ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('$tage ${tage == 1 ? 'Tag' : 'Tage'} mit Messungen', style: TextStyle(color: f.muted)),
            ),
          ),
        ),
        if (a.filterAktiv)
          TextButton(onPressed: notifier.zuruecksetzen, child: const Text('zurücksetzen')),
      ]),
    ]);
  }
}

/// Minuten als Zahl für Diagramme.
double minuten(Duration d) => d.inSeconds / 60;

TextStyle achsenStil(BuildContext context) => zahl(12, farbe: context.farben.muted);
