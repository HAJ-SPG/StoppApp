import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../band.dart';
import '../einstellungen_screen.dart';
import '../gemeinsam.dart';
import '../ketten/ketten_screen.dart' show neueKetteAnlegen;
import '../theme.dart';
import 'heute_aktionen.dart';

class HeuteScreen extends ConsumerWidget {
  const HeuteScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final z = ref.watch(heuteProvider);
    final ansicht = ref.watch(heuteAnsichtProvider);
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(builder: (context, c) {
        // Auf breiten Fenstern haben beide Ansichten nebeneinander Platz.
        final beide = zweispaltig(context, c.maxWidth);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(beide ? 32 : 20, beide ? 20 : 8, beide ? 24 : 8, 0),
            child: _Kopf(z: z, ansicht: beide ? null : ansicht),
          ),
          Expanded(
            child: beide
                ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(flex: 6, child: _Fokus(z: z, rand: 32)),
                    Expanded(
                      flex: 5,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 32, 0),
                        child: _Zeitleiste(z: z, mitKnopf: false),
                      ),
                    ),
                  ])
                : ansicht == HeuteAnsicht.fokus
                    ? _Fokus(z: z, rand: 20)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: _Zeitleiste(z: z, mitKnopf: true),
                      ),
          ),
        ]);
      }),
    );
  }
}

class _Kopf extends ConsumerWidget {
  const _Kopf({required this.z, required this.ansicht});
  final HeuteZustand z;

  /// `null`: beide Ansichten sind sichtbar, kein Umschalter.
  final HeuteAnsicht? ansicht;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final lauf = z.tageslauf;
    final farbe = lauf?.ketteId == null ? null : daten.ketten[lauf!.ketteId]?.farbe;
    final fokus = ansicht == HeuteAnsicht.fokus;
    final gross = context.grosseSchrift && !context.flach;
    final chip = KettenChip(
      name: z.ketteName,
      farbe: farbe,
      warnung: z.modus == HeuteModus.keineKette,
      onTap: () => ketteFuerHeuteWaehlen(context, ref),
    );
    final zeile = Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(datumKopf(z.tag), style: ueberschrift(24)),
          ),
        ),
        const SizedBox(width: 8),
        if (!gross) Flexible(flex: 2, child: Align(alignment: Alignment.centerRight, child: chip)),
        if (ansicht != null)
          IconButton(
            tooltip: fokus ? 'Zeitleiste' : 'Fokus',
            icon: Icon(fokus ? Icons.view_timeline_outlined : Icons.radio_button_checked),
            onPressed: () => ref.read(heuteAnsichtProvider.notifier).umschalten(),
          ),
        IconButton(
          tooltip: 'Einstellungen',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EinstellungenScreen())),
        ),
      ],
    );
    if (!gross) return zeile;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [zeile, chip]);
  }
}

/// Live-Zeit einer laufenden Messung.
class LiveZeit extends ConsumerWidget {
  const LiveZeit(this.messung, {super.key, this.stil});
  final Messung messung;
  final TextStyle? stil;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sekundenProvider);
    // Verdeckt steht der Takt. Beim Zurückkehren sofort neu, nicht erst mit dem nächsten.
    TickerMode.valuesOf(context);
    final jetzt = ref.read(dienstProvider).jetzt;
    return Text(formatLaufzeit(messung.dauer(jetzt)), style: stil);
  }
}

// ---------------------------------------------------------------- Fokus

class _Fokus extends ConsumerStatefulWidget {
  const _Fokus({required this.z, required this.rand});
  final HeuteZustand z;
  final double rand;

  @override
  ConsumerState<_Fokus> createState() => _FokusState();
}

class _FokusState extends ConsumerState<_Fokus> {
  /// So weit wurde über das untere Ende hinaus gewischt.
  double _darueber = 0;

  bool _gerollt(ScrollNotification n) {
    if (n is ScrollStartNotification) _darueber = 0;
    if (n is OverscrollNotification && n.dragDetails != null && n.overscroll > 0) {
      _darueber += n.overscroll;
      if (_darueber > 60) ref.read(heuteAnsichtProvider.notifier).setzen(HeuteAnsicht.zeitleiste);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final HeuteZustand z = widget.z;
    final double rand = widget.rand;
    final daten = ref.watch(datenProvider);
    final f = context.farben;
    final (vorspann, name) = switch (z.modus) {
      HeuteModus.bereit => ('ALS NÄCHSTES', daten.ereignisName(z.naechstesEreignisId!)),
      HeuteModus.laeuft => ('LÄUFT', daten.ereignisName(z.laufend!.ereignisId)),
      HeuteModus.keineKette => _ohneKetteTitel(z, daten),
      HeuteModus.erledigt => (null, 'Fertig für heute'),
    };
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -300) {
          ref.read(heuteAnsichtProvider.notifier).setzen(HeuteAnsicht.zeitleiste);
        }
      },
      child: LayoutBuilder(
        builder: (context, c) {
          final breite = c.maxWidth - 2 * rand;
          final groesse = math.min(breite * 0.72, c.maxHeight * 0.44).clamp(168.0, 340.0);
          final band = z.schritte.isEmpty
              ? null
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _KettenBand(z: z),
                  const SizedBox(height: 8),
                  Text(_fortschritt(z, daten), style: TextStyle(color: f.muted, fontSize: 15)),
                ]);
          List<Widget> titel(double breite) => [
                if (vorspann != null)
                  Text(vorspann,
                      style: zahl(14,
                          gewicht: FontWeight.w600, farbe: z.modus == HeuteModus.laeuft ? f.stop : f.muted)),
                const SizedBox(height: 4),
                _GrosserName(name, breite: breite),
              ];
          // Querformat am Handy: Der Knopf steht neben dem Namen, nicht darunter.
          if (c.maxHeight < 380 && breite >= 420) {
            final seite = math.min(c.maxHeight - 24, breite * 0.42).clamp(140.0, 300.0);
            final links = breite - seite - 28;
            return Padding(
              padding: EdgeInsets.fromLTRB(rand, 8, rand, 8),
              child: Row(children: [
                SizedBox(
                  width: links,
                  child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      ...titel(links),
                      const SizedBox(height: 10),
                      _Aktionen(z: z),
                      const SizedBox(height: 12),
                      ?band,
                    ]),
                  ),
                ),
                const SizedBox(width: 28),
                Expanded(
                  child: SingleChildScrollView(
                    clipBehavior: Clip.none,
                    child: _GrosserKnopf(z: z, name: name, groesse: seite, rechtsFrei: rand),
                  ),
                ),
              ]),
            );
          }
          return NotificationListener<ScrollNotification>(
            onNotification: _gerollt,
            child: SingleChildScrollView(
            // Rollt nur, wenn der Inhalt nicht passt (kleines Handy, große Schrift).
            // Hochwischen über das Ende hinaus führt auch dann zur Zeitleiste.
            physics: const ClampingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Padding(
                padding: EdgeInsets.fromLTRB(rand, 16, rand, 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    band ?? const SizedBox(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        ...titel(breite),
                        const SizedBox(height: 22),
                        _GrosserKnopf(z: z, name: name, groesse: groesse, rechtsFrei: rand),
                      ]),
                    ),
                    _Aktionen(z: z),
                  ],
                ),
              ),
            ),
            ),
          );
        },
      ),
    );
  }
}

/// Der Name so groß wie möglich: Das längste Wort bestimmt die Schriftgröße.
class _GrosserName extends StatelessWidget {
  const _GrosserName(this.name, {required this.breite});
  final String name;
  final double breite;

  @override
  Widget build(BuildContext context) {
    final hoechstens = name.length > 28 ? 38.0 : (name.length > 16 ? 48.0 : 64.0);
    final groesse = wortGroesse(context, name, hoechstens, breite, (g) => ueberschrift(g, breite: 75));
    return AnimatedSwitcher(
      duration: context.ruhig ? Duration.zero : const Duration(milliseconds: 220),
      layoutBuilder: (kind, alte) => Stack(alignment: Alignment.bottomLeft, children: [...alte, ?kind]),
      child: Semantics(
        key: ValueKey(name),
        header: true,
        child: Text(name,
            maxLines: context.grosseSchrift ? null : 3,
            overflow: context.grosseSchrift ? null : TextOverflow.ellipsis,
            style: ueberschrift(groesse, breite: 75)),
      ),
    );
  }
}

/// Vorspann und großer Text ohne Kette. Wer noch gar keine Kette hat, sieht
/// nach dem Stoppen, was die Messung ergeben hat.
(String?, String) _ohneKetteTitel(HeuteZustand z, Datenbestand d) {
  if (!ohneKetten(d)) return (null, _ohneKette(z));
  final letzte = z.messungen.where((m) => !m.laeuft).lastOrNull;
  if (letzte == null) return (null, 'Miss, wie lange etwas dauert');
  return ('GEMESSEN', '${d.ereignisName(letzte.ereignisId)}: ${formatDauer(letzte.stopp!.difference(letzte.start))}');
}

String _ohneKette(HeuteZustand z) => z.tageslauf == null
    ? 'Heute ist keine Kette geplant'
    : '„${z.ketteName}“ hat noch keine Schritte';

String _fortschritt(HeuteZustand z, Datenbestand d) {
  final teile = ['${z.erledigt} von ${z.anzahlSchritte} erledigt'];
  final danach = z.danachEreignisId;
  if (danach != null) teile.add('Danach: ${d.ereignisName(danach)}');
  return teile.join(' · ');
}

BandArt _bandArt(HeuteZustand z, SchrittAnzeige s) => switch (s.status) {
      SchrittStatus.erledigt => BandArt.gemessen,
      SchrittStatus.laeuft => BandArt.laeuft,
      SchrittStatus.uebersprungen => s.position == z.naechster ? BandArt.naechstes : BandArt.uebersprungen,
      SchrittStatus.offen => s.position == z.naechster && z.laufend == null ? BandArt.naechstes : BandArt.offen,
    };

/// Der Tageslauf als Band: ein Stück je Schritt.
class _KettenBand extends StatelessWidget {
  const _KettenBand({required this.z});
  final HeuteZustand z;
  @override
  Widget build(BuildContext context) => BandReihe([for (final s in z.schritte) _bandArt(z, s)]);
}

class _GrosserKnopf extends ConsumerWidget {
  const _GrosserKnopf({required this.z, required this.name, required this.groesse, required this.rechtsFrei});
  final HeuteZustand z;
  final String name;
  final double groesse;
  final double rechtsFrei;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = context.farben;
    final daten = ref.watch(datenProvider);
    final erster = ohneKetten(daten);
    final art = switch (z.modus) {
      HeuteModus.bereit => GeraetArt.bereit,
      HeuteModus.laeuft => GeraetArt.laeuft,
      HeuteModus.keineKette when erster => GeraetArt.bereit,
      _ => GeraetArt.ruht,
    };
    final (_, schrift) = geraetFarben(art, f);
    var sekunden = 0;
    final Widget inhalt;
    final String semantik;
    switch (z.modus) {
      case HeuteModus.bereit:
        semantik = 'Start, $name';
        inhalt = Text('Start', style: ueberschrift(60, breite: 78, farbe: schrift));
      case HeuteModus.laeuft:
        ref.watch(sekundenProvider);
        TickerMode.valuesOf(context); // wie in [LiveZeit]
        final m = z.laufend!;
        final dauer = m.dauer(ref.read(dienstProvider).jetzt);
        sekunden = math.max(0, dauer.inSeconds);
        semantik = 'Stopp, $name läuft seit ${formatUhrzeit(m.start)}';
        inhalt = Column(mainAxisSize: MainAxisSize.min, children: [
          Text(formatLaufzeit(dauer), style: ueberschrift(58, breite: 75, farbe: schrift)),
          Text('seit ${formatUhrzeit(m.start)}', style: zahl(15, farbe: schrift)),
          const SizedBox(height: 8),
          Text('Stopp', style: ueberschrift(34, breite: 78, farbe: schrift)),
        ]);
      case HeuteModus.keineKette when erster:
        semantik = messungOhneKette(daten);
        inhalt = Text(messungOhneKette(daten).replaceFirst(' ', '\n'),
            textAlign: TextAlign.center, style: ueberschrift(40, breite: 76, farbe: schrift));
      case HeuteModus.keineKette:
        semantik = 'Kette wählen';
        inhalt = Text('Kette\nwählen',
            textAlign: TextAlign.center, style: ueberschrift(46, breite: 78, farbe: schrift));
      case HeuteModus.erledigt:
        semantik = 'Extra-Ereignis';
        inhalt = Text('+ Extra-\nEreignis',
            textAlign: TextAlign.center, style: ueberschrift(40, breite: 78, farbe: schrift));
    }
    return Messgeraet(
      art: art,
      groesse: groesse,
      semantik: semantik,
      sekunden: sekunden,
      rechtsFrei: rechtsFrei,
      // Nicht, wenn er erst unter einem offenen Sheet entsteht (Fenster vergrößert).
      fokussiert: ModalRoute.isCurrentOf(context) ?? true,
      onTap: () {
        if (art != GeraetArt.ruht) HapticFeedback.mediumImpact();
        grosserKnopf(context, ref);
      },
      child: inhalt,
    );
  }
}

class _Aktionen extends ConsumerWidget {
  const _Aktionen({required this.z});
  final HeuteZustand z;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (z.modus == HeuteModus.laeuft) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
            onPressed: () => zeitKorrigieren(context, ref), child: const Text('Zeit korrigieren')),
      );
    }
    if (z.modus == HeuteModus.keineKette && ohneKetten(ref.watch(datenProvider))) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Oder lege zuerst fest, was du an einem Tag der Reihe nach machst:',
            style: TextStyle(color: context.farben.muted, fontSize: 15)),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () => neueKetteAnlegen(context, ref), child: const Text('Neue Kette anlegen')),
      ]);
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [
      if (z.naechster != null)
        OutlinedButton(onPressed: () => ueberspringen(context, ref), child: const Text('Überspringen')),
      OutlinedButton(onPressed: () => einschieben(context, ref), child: const Text('Einschieben')),
      if (z.waehlbareSchritte.isNotEmpty)
        OutlinedButton(
            onPressed: () => naechstesWaehlen(context, ref, z), child: const Text('Nächstes wählen')),
    ]);
  }
}

// ---------------------------------------------------------------- Zeitleiste

class _Zeitleiste extends ConsumerWidget {
  const _Zeitleiste({required this.z, required this.mitKnopf});
  final HeuteZustand z;

  /// Unten die Leiste mit dem runden Knopf. Fehlt, wenn der große Knopf
  /// daneben steht.
  final bool mitKnopf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final f = context.farben;
    final jetzt = ref.read(dienstProvider).jetzt;
    final laufend = z.laufend;
    final zeilen = <Widget>[
      for (final m in z.messungen)
        if (!m.laeuft)
          BandZeile(
            art: BandArt.gemessen,
            dauer: m.dauer(jetzt),
            child: _Zeile(
              name: daten.ereignisName(m.ereignisId),
              unten: '${formatUhrzeit(m.start)}–${formatUhrzeit(m.stopp!)}'
                  '${m.schrittPosition == null ? ' · eingeschoben' : ''}',
              rechts: Text(formatDauer(m.dauer(jetzt)), style: zahl(15, gewicht: FontWeight.w600)),
            ),
          ),
      if (laufend != null)
        BandZeile(
          art: BandArt.laeuft,
          dauer: laufend.dauer(jetzt),
          child: _Zeile(
            name: daten.ereignisName(laufend.ereignisId),
            unten: 'seit ${formatUhrzeit(laufend.start)}${laufend.schrittPosition == null ? ' · eingeschoben' : ''}',
            rechts: LiveZeit(laufend, stil: ueberschrift(24, farbe: f.stop)),
          ),
        ),
      for (final s in z.schritte)
        if (s.waehlbar)
          BandZeile(
            art: _bandArt(z, s),
            onTap: s.position == z.naechster
                ? null
                : () => aktion(
                    context, ref.read(dienstProvider), () => ref.read(dienstProvider).naechstesWaehlen(s.position),
                    rueckgaengig: false),
            child: _Zeile(
              name: daten.ereignisName(s.ereignisId),
              unten: s.status == SchrittStatus.uebersprungen ? 'übersprungen' : null,
              durchgestrichen: s.status == SchrittStatus.uebersprungen,
              leise: s.position != z.naechster,
              rechts: s.position == z.naechster ? const _Etikett('NÄCHSTES') : null,
            ),
          ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!context.flach) ...[
          Semantics(header: true, child: Text('Zeitleiste', style: ueberschrift(34, breite: 78))),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: zeilen.isEmpty
              ? SingleChildScrollView(
                  child: LeerHinweis(z.modus == HeuteModus.keineKette && ohneKetten(daten)
                      ? 'Hier erscheint, was du heute misst.'
                      : z.modus == HeuteModus.keineKette
                      ? '${_ohneKette(z)}. Wähle eine Kette oder schiebe ein Ereignis ein.'
                      : 'Noch nichts gemessen.'),
                )
              : FocusTraversalGroup(
                  child: ClipRect(
                    clipper: const FokusRand(),
                    child: ListView(
                        clipBehavior: Clip.none,
                        padding: const EdgeInsets.only(top: 4, bottom: 16),
                        children: zeilen),
                  )),
        ),
        if (mitKnopf) HinweisAbstand(child: FocusTraversalGroup(child: _Leiste(z: z))),
      ],
    );
  }
}

class _Etikett extends StatelessWidget {
  const _Etikett(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: f.band, borderRadius: gehaeuse(12), border: Border.all(color: f.ink, width: 1.5)),
      child: Text(text, style: zahl(12, gewicht: FontWeight.w600, farbe: f.aufBand)),
    );
  }
}

class _Zeile extends StatelessWidget {
  const _Zeile({required this.name, this.unten, this.rechts, this.durchgestrichen = false, this.leise = false});
  final String name;
  final String? unten;
  final Widget? rechts;
  final bool durchgestrichen;
  final bool leise;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: NameUndWert(
        name: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            WortText(name,
                stil: ueberschrift(21, breite: 88, gewicht: leise ? FontWeight.w600 : FontWeight.w800,
                        farbe: leise ? f.muted : f.ink)
                    .copyWith(decoration: durchgestrichen ? TextDecoration.lineThrough : null)),
            if (unten != null)
              Padding(
                  padding: const EdgeInsets.only(top: 3), child: Text(unten!, style: zahl(13, farbe: f.muted))),
          ]),
        wert: rechts,
      ),
    );
  }
}

/// Leiste unter der Zeitleiste: runder Knopf und benannte Aktion.
class _Leiste extends ConsumerWidget {
  const _Leiste({required this.z});
  final HeuteZustand z;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = context.farben;
    final daten = ref.watch(datenProvider);
    final (knopf, art, titel) = switch (z.modus) {
      HeuteModus.bereit => ('Start', GeraetArt.bereit, '${daten.ereignisName(z.naechstesEreignisId!)} starten'),
      HeuteModus.laeuft => ('Stopp', GeraetArt.laeuft, '${daten.ereignisName(z.laufend!.ereignisId)} stoppen'),
      HeuteModus.keineKette when ohneKetten(daten) => ('Los', GeraetArt.bereit, messungOhneKette(daten)),
      HeuteModus.keineKette => ('Wählen', GeraetArt.ruht, 'Kette für heute wählen'),
      HeuteModus.erledigt => ('+', GeraetArt.ruht, 'Extra-Ereignis'),
    };
    final (flaeche, schrift) = geraetFarben(art, f);
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: f.ink, width: 2))),
      child: Row(children: [
        Container(
          width: 88,
          height: 88,
          foregroundDecoration:
              BoxDecoration(borderRadius: gehaeuse(44), border: Border.all(color: f.ink, width: 3)),
          child: Druckflaeche(
            farbe: flaeche,
            radius: gehaeuse(44),
            rahmen: 3,
            semantik: titel,
            onTap: () {
              if (art != GeraetArt.ruht) HapticFeedback.mediumImpact();
              grosserKnopf(context, ref);
            },
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FittedBox(
                    fit: BoxFit.scaleDown, child: Text(knopf, style: ueberschrift(23, farbe: schrift))),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            WortText(titel, zeilen: 2, stil: ueberschrift(20, breite: 86)),
            Wrap(children: [
              if (z.modus == HeuteModus.laeuft)
                _KleinKnopf('Zeit korrigieren', () => zeitKorrigieren(context, ref))
              else ...[
                if (z.naechster != null) _KleinKnopf('Überspringen', () => ueberspringen(context, ref)),
                _KleinKnopf('Einschieben', () => einschieben(context, ref)),
              ],
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _KleinKnopf extends StatelessWidget {
  const _KleinKnopf(this.text, this.onTap);
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => LinksBuendig(child: TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.only(left: LinksBuendig.rand, right: 8),
          alignment: Alignment.centerLeft,
          textStyle: const TextStyle(
              fontFamily: schriftText,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.underline),
        ),
        onPressed: onTap,
        child: Text(text),
      ));
}
