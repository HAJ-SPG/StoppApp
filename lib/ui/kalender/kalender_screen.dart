import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../band.dart';
import '../gemeinsam.dart';
import '../theme.dart';
import 'tagesprotokoll.dart';

enum _Auswahlmodus { tag, auswaehlen, vonBis }

class KalenderScreen extends ConsumerStatefulWidget {
  const KalenderScreen({super.key});
  @override
  ConsumerState<KalenderScreen> createState() => _KalenderScreenState();
}

class _KalenderScreenState extends ConsumerState<KalenderScreen> {
  late DateTime _monat;
  late Tag _gewaehlt;
  _Auswahlmodus _modus = _Auswahlmodus.tag;
  final Set<Tag> _mehrere = {};
  Tag? _vonBisStart;

  @override
  void initState() {
    super.initState();
    final heute = ref.read(dienstProvider).heute;
    _gewaehlt = heute;
    _monat = DateTime(heute.jahr, heute.monat);
  }

  void _antippen(Tag t) {
    setState(() {
      switch (_modus) {
        case _Auswahlmodus.tag:
          _gewaehlt = t;
        case _Auswahlmodus.auswaehlen:
          if (!_mehrere.remove(t)) _mehrere.add(t);
        case _Auswahlmodus.vonBis:
          final start = _vonBisStart;
          if (start == null || _mehrere.length > 1) {
            _vonBisStart = t;
            _mehrere
              ..clear()
              ..add(t);
          } else {
            final (a, b) = start.istVor(t) ? (start, t) : (t, start);
            _mehrere.clear();
            for (var d = a; !d.istNach(b); d = d.plusTage(1)) {
              _mehrere.add(d);
            }
            _vonBisStart = null;
          }
      }
    });
  }

  void _modusSetzen(_Auswahlmodus m) => setState(() {
        _modus = m;
        _mehrere.clear();
        _vonBisStart = null;
      });

  void _leeren() => setState(() {
        _mehrere.clear();
        _vonBisStart = null;
      });

  Future<void> _mehrereZuweisen() async {
    final dienst = ref.read(dienstProvider);
    final tage = _mehrere.toList()..sort();
    final mitAusnahme = tage.any((t) => dienst.daten.tagesausnahmen.containsKey(t));
    final anzahl = '${tage.length} ${tage.length == 1 ? 'Tag' : 'Tage'}';
    final wahl = await kettenSheet(context, dienst.daten,
        titel: '$anzahl · Kette', wochenregelAnbieten: mitAusnahme);
    if (wahl == null || !mounted) return;
    final ok = switch (wahl) {
      KetteGewaehlt(:final ketteId) => aktion(context, dienst, () => dienst.ketteFuerTageSetzen(tage, ketteId),
          meldung: '$anzahl: ${dienst.daten.ketten[ketteId]?.name}'),
      KeineKetteGewaehlt() => aktion(context, dienst, () => dienst.ketteFuerTageSetzen(tage, null),
          meldung: '$anzahl: Keine Kette'),
      NeueKetteGewaehlt() => false,
      WochenregelGewaehlt() => aktion(context, dienst, () => dienst.wochenregelVerwenden(tage),
          meldung: '$anzahl: Wochenregel'),
    };
    if (ok) _leeren();
  }

  @override
  Widget build(BuildContext context) {
    final daten = ref.watch(datenProvider);
    final heute = ref.watch(heuteTagProvider);
    // Bleibt die App über den Tageswechsel offen, wandert die Auswahl „heute“ mit.
    ref.listen(heuteTagProvider, (alt, neu) {
      if (alt == null || _gewaehlt != alt) return;
      setState(() {
        if (_monat.year == alt.jahr && _monat.month == alt.monat) _monat = DateTime(neu.jahr, neu.monat);
        _gewaehlt = neu;
      });
    });
    final f = context.farben;
    final raster = <Widget>[
      SeitenTitel('Kalender',
          rechts: OutlinedButton(
              onPressed: () => wochenregelSheet(context, ref), child: const Text('Wochenregel'))),
      const SizedBox(height: 14),
      BandWahl(
        werte: const [
          (_Auswahlmodus.tag, 'Tag'),
          (_Auswahlmodus.auswaehlen, 'Auswählen'),
          (_Auswahlmodus.vonBis, 'Von–bis'),
        ],
        gewaehlt: _modus,
        onWahl: _modusSetzen,
      ),
      const SizedBox(height: 10),
      _Monatsraster(
        monat: _monat,
        daten: daten,
        heute: heute,
        gewaehlt: _modus == _Auswahlmodus.tag ? {_gewaehlt} : _mehrere,
        onTap: _antippen,
        onMonat: (d) => setState(() => _monat = DateTime(_monat.year, _monat.month + d)),
      ),
      const SizedBox(height: 12),
      _Legende(daten: daten),
    ];
    final unten = _modus == _Auswahlmodus.tag
        ? Tagesprotokoll(tag: _gewaehlt)
        : Text(
            _modus == _Auswahlmodus.auswaehlen
                ? 'Tippe einzelne Tage an.'
                : (_vonBisStart == null ? 'Tippe den ersten Tag an.' : 'Tippe den letzten Tag an.'),
            style: const TextStyle(fontSize: 17),
          );
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Expanded(
            child: FocusTraversalGroup(child: LayoutBuilder(
              builder: (context, c) => zweispaltig(context, c.maxWidth)
                  ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(
                          flex: 6,
                          // Enger, solange sonst sieben Tage nicht je 48 px breit wären.
                          child: ListView(
                              padding: EdgeInsets.fromLTRB(c.maxWidth < 760 ? 20 : 32, 20, c.maxWidth < 760 ? 12 : 24, 24),
                              children: raster)),
                      Expanded(
                          flex: 5,
                          child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(24, 28, 32, 24),
                              child: Align(alignment: Alignment.topLeft, child: unten))),
                    ])
                  : ListView(
                      padding: EdgeInsets.fromLTRB(schmalerRand(c.maxWidth), 8, schmalerRand(c.maxWidth), 24),
                      children: [...raster, const SizedBox(height: 28), unten],
                    ),
            )),
          ),
          if (_modus != _Auswahlmodus.tag)
            HinweisAbstand(
              mindestens: 72,
              child: _mehrere.isEmpty ? const SizedBox(width: double.infinity) : FocusTraversalGroup(child: Container(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
              decoration: BoxDecoration(color: f.surface, border: Border(top: BorderSide(color: f.ink, width: 2))),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 4,
                  children: [
                    Text('${_mehrere.length} ${_mehrere.length == 1 ? 'Tag' : 'Tage'}', style: ueberschrift(24)),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      TextButton(onPressed: _leeren, child: const Text('Leeren')),
                      FilledButton(onPressed: _mehrereZuweisen, child: const Text('Kette …')),
                    ]),
                  ],
                ),
              ),
            )),
            ),
        ],
      ),
    );
  }
}

class _Monatsraster extends StatelessWidget {
  const _Monatsraster({
    required this.monat,
    required this.daten,
    required this.heute,
    required this.gewaehlt,
    required this.onTap,
    required this.onMonat,
  });
  final DateTime monat;
  final Datenbestand daten;
  final Tag heute;
  final Set<Tag> gewaehlt;
  final void Function(Tag) onTap;
  final void Function(int) onMonat;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final erster = Tag(monat.year, monat.month, 1);
    final start = erster.plusTage(1 - erster.wochentag);
    final letzter = Tag.ausDatum(DateTime.utc(monat.year, monat.month + 1, 0));
    final wochen = ((letzter.tageSeit(start) + 1) / 7).ceil();
    final summen = <Tag, Duration>{};
    for (final m in daten.messungen.values) {
      if (m.laeuft) continue;
      summen[m.tag] = (summen[m.tag] ?? Duration.zero) + m.stopp!.difference(m.start);
    }
    // Das längste Band des sichtbaren Monats füllt eine Zelle.
    final laengste = [
      for (final e in summen.entries)
        if (!e.key.istVor(start) && e.key.istVor(start.plusTage(wochen * 7))) e.value.inSeconds,
    ].fold(0, math.max);
    return LayoutBuilder(
      builder: (context, c) => Column(children: [
      Row(children: [
        IconButton(tooltip: 'Voriger Monat', icon: const Icon(Icons.chevron_left), onPressed: () => onMonat(-1)),
        Expanded(
          child: Semantics(
              container: true,
              header: true,
              child: Text(monatJahr(monat), textAlign: TextAlign.center, style: ueberschrift(24))),
        ),
        IconButton(tooltip: 'Nächster Monat', icon: const Icon(Icons.chevron_right), onPressed: () => onMonat(1)),
      ]),
      Row(children: [
        for (final w in wochentagKurz)
          Expanded(
            child: Center(
              child: Text(w, style: zahl(13, farbe: f.muted, gewicht: FontWeight.w600)),
            ),
          ),
      ]),
      const SizedBox(height: 4),
      for (var w = 0; w < wochen; w++)
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: _Zelle(
                tag: start.plusTage(w * 7 + i),
                imMonat: start.plusTage(w * 7 + i).monat == monat.month,
                daten: daten,
                heute: heute,
                summe: summen[start.plusTage(w * 7 + i)],
                laengste: laengste,
                gewaehlt: gewaehlt.contains(start.plusTage(w * 7 + i)),
                rand: math.min(1.5, wochenAbstand(c.maxWidth) / 2),
                onTap: onTap,
              ),
            ),
        ]),
      ]),
    );
  }
}

class _Zelle extends StatelessWidget {
  const _Zelle({
    required this.tag,
    required this.imMonat,
    required this.daten,
    required this.heute,
    required this.summe,
    required this.laengste,
    required this.gewaehlt,
    required this.rand,
    required this.onTap,
  });
  final Tag tag;
  final bool imMonat;
  final Datenbestand daten;
  final Tag heute;
  final Duration? summe;
  final int laengste;
  final bool gewaehlt;
  final double rand;
  final void Function(Tag) onTap;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final info = kalenderKette(daten, tag, heute);
    final k = info.kette;
    final ausnahme = info.hatAusnahme && k != null;
    // Tage der Nachbarmonate treten zurück, bleiben aber lesbar.
    final kraeftig = ausnahme && imMonat;
    final Color hintergrund = k == null
        ? Colors.transparent
        : (kraeftig ? f.kette(k.farbe) : f.ketteHell(k.farbe).withValues(alpha: imMonat ? 1 : 0.4));
    final Color schrift = kraeftig ? f.aufKette : (imMonat ? f.ink : f.muted);
    final istHeute = tag == heute;
    final vergangen = tag.istVor(heute) || istHeute;
    final s = vergangen && summe != null && summe! > Duration.zero ? summe : null;
    final form = gehaeuse(14);
    final semantik = [
      datumLang(tag),
      if (istHeute) 'heute',
      k?.name ?? 'keine Kette',
      if (info.hatAusnahme) 'Tagesausnahme',
      if (s != null) '${formatDauer(s)} gemessen',
    ].join(', ');
    return Padding(
        padding: EdgeInsets.all(rand),
        child: Container(
          height: context.grosseSchrift ? 72 : 58,
          foregroundDecoration: BoxDecoration(
            borderRadius: form,
            border: gewaehlt
                ? Border.all(color: f.ink, width: 3)
                : (k == null ? Border.all(color: f.line) : null),
          ),
          child: Druckflaeche(
            farbe: hintergrund,
            radius: form,
            // Auch ohne Auswahl: Am Rand sähe der Fokus aus wie „gewählt“.
            rahmen: 3,
            gewaehlt: gewaehlt,
            semantik: semantik,
            onTap: () => onTap(tag),
            child: Stack(children: [
              // Das Band am unteren Rand zeigt die gemessene Summe als Länge.
              if (s != null && laengste > 0)
                Align(
                  alignment: Alignment.bottomLeft,
                  child: FractionallySizedBox(
                    widthFactor: (s.inSeconds / laengste).clamp(0.12, 1),
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(
                          color: f.band, border: Border(top: BorderSide(color: f.aufBand, width: 1.5))),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 5, 6, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Rückt die Zahl aus der runden Ecke, sonst läuft der Fokusring durch.
                  Padding(padding: const EdgeInsets.only(left: 3, top: 2, right: 2), child: Row(children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        // Heute: die Zahl auf dunklem Feld, auf jeder Kettenfarbe erkennbar.
                        child: Container(
                          padding: istHeute ? const EdgeInsets.symmetric(horizontal: 5, vertical: 2) : null,
                          decoration: istHeute ? BoxDecoration(color: f.ink, borderRadius: gehaeuse(8)) : null,
                          child: Text('${tag.tagImMonat}',
                              style: ueberschrift(17,
                                  gewicht: istHeute ? FontWeight.w800 : FontWeight.w600,
                                  breite: 90,
                                  farbe: istHeute ? f.paper : schrift)),
                        ),
                      ),
                    ),
                    if (ausnahme)
                      Container(
                          width: 7, height: 7, decoration: BoxDecoration(color: schrift, shape: BoxShape.circle)),
                  ])),
                  // Bei großer Schrift wäre die Dauer hier winzig; sie steht im Protokoll.
                  if (s != null && !context.grosseSchrift)
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(_kurzDauer(s), style: zahl(12, farbe: schrift)),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        ),
    );
  }
}

/// Kompakte Summe für die Kalenderzelle.
String _kurzDauer(Duration d) {
  final m = d.inMinutes;
  if (m < 60) return '${m}m';
  return '${m ~/ 60}h${(m % 60).toString().padLeft(2, '0')}';
}

class _Legende extends StatelessWidget {
  const _Legende({required this.daten});
  final Datenbestand daten;
  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    Widget eintrag(Widget symbol, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
          symbol,
          const SizedBox(width: 6),
          Flexible(
              child: Text(text,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: f.muted))),
        ]);
    Widget feld(Color c, {bool punkt = false}) => Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: c,
            borderRadius: gehaeuse(6),
          ),
          alignment: Alignment.center,
          child: punkt
              ? Container(width: 5, height: 5, decoration: BoxDecoration(color: f.aufKette, shape: BoxShape.circle))
              : null,
        );
    return Wrap(spacing: 14, runSpacing: 6, children: [
      eintrag(feld(f.ketteHell(0)), 'Wochenregel'),
      eintrag(feld(f.kette(0), punkt: true), 'Tagesausnahme'),
      eintrag(feld(f.ink), 'Heute'),
      for (final k in daten.kettenSortiert) eintrag(KettenPunkt(k.farbe), k.name),
    ]);
  }
}

class _WochentagWahl extends StatelessWidget {
  const _WochentagWahl({required this.name, required this.ketten, required this.wert, required this.onWahl});
  final String name;
  final List<Kette> ketten;
  final int? wert;
  final void Function(int?) onWahl;

  @override
  Widget build(BuildContext context) {
    final auswahl = DropdownButton<int?>(
      isExpanded: true,
      value: wert,
      underline: const SizedBox(),
      items: [
        for (final k in ketten)
          DropdownMenuItem(
            value: k.id,
            child: Row(children: [
              KettenPunkt(k.farbe),
              const SizedBox(width: 8),
              Expanded(child: Text(k.name, overflow: TextOverflow.ellipsis)),
            ]),
          ),
        const DropdownMenuItem(value: null, child: Text('Keine Kette', overflow: TextOverflow.ellipsis)),
      ],
      onChanged: onWahl,
    );
    // Bei großer Schrift steht die Auswahl unter dem Wochentag.
    return context.grosseSchrift
        ? ListTile(title: Text(name), subtitle: auswahl)
        : ListTile(
            title: Text(name),
            trailing: SizedBox(width: MediaQuery.sizeOf(context).width.clamp(0, 560) * 0.48, child: auswahl),
          );
  }
}

/// Sheet mit einer Auswahl je Wochentag. Ausnahmen bleiben bestehen.
Future<void> wochenregelSheet(BuildContext context, WidgetRef ref) async {
  final dienst = ref.read(dienstProvider);
  final daten = dienst.daten;
  final regel = <int, int?>{for (var w = 1; w <= 7; w++) w: daten.wochenregel[w]};
  final speichern = await sheetZeigen<bool>(
    context,
    (c) => StatefulBuilder(
      builder: (c, setState) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const SheetTitel('Wochenregel', untertitel: 'Tagesausnahmen bleiben bestehen.'),
          for (var w = 1; w <= 7; w++)
            _WochentagWahl(
              name: const ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'][w - 1],
              ketten: daten.kettenSortiert,
              wert: regel[w],
              onWahl: (v) => setState(() => regel[w] = v),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Speichern')),
          ),
        ]),
      ),
    ),
  );
  if (speichern == true && context.mounted) {
    aktion(context, dienst, () => dienst.wochenregelSetzen(regel), meldung: 'Wochenregel gespeichert');
  }
}
