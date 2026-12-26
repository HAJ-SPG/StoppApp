import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'gemeinsam.dart' show WortText;
import 'theme.dart';

/// Bausteine des Leitmotivs „Maßband“ (docs/design.md).

/// Länge eines Skalenstrichs: jeder 10. groß, jeder 5. mittel.
double _strich(int i, double h) => i % 10 == 0 ? h : (i % 5 == 0 ? h * 0.7 : h * 0.4);

/// Strichskala, waagrecht (Striche hängen von oben) oder senkrecht.
class Skala extends StatelessWidget {
  const Skala({super.key, this.hoehe = 10, this.abstand = 6, this.farbe, this.senkrecht = false});
  final double hoehe;
  final double abstand;
  final Color? farbe;
  final bool senkrecht;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: senkrecht ? Size(hoehe, double.infinity) : Size(double.infinity, hoehe),
        painter: _SkalaMaler(abstand, farbe ?? context.farben.muted, senkrecht),
      );
}

class _SkalaMaler extends CustomPainter {
  const _SkalaMaler(this.abstand, this.farbe, this.senkrecht);
  final double abstand;
  final Color farbe;
  final bool senkrecht;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = farbe
      ..strokeWidth = 1.5;
    final laenge = senkrecht ? size.height : size.width;
    final h = senkrecht ? size.width : size.height;
    for (var i = 0; i * abstand <= laenge; i++) {
      final a = i * abstand + 0.75;
      final b = _strich(i, h);
      canvas.drawLine(senkrecht ? Offset(h, a) : Offset(a, 0), senkrecht ? Offset(h - b, a) : Offset(a, b), p);
    }
  }

  @override
  bool shouldRepaint(_SkalaMaler alt) => alt.abstand != abstand || alt.farbe != farbe || alt.senkrecht != senkrecht;
}

/// Zustand eines Bandstücks.
enum BandArt { gemessen, laeuft, uebersprungen, naechstes, offen }

/// Zeichnet ein Stück Band: gefüllt mit Strichen, rot, schraffiert oder leer.
void bandstueckMalen(Canvas canvas, Rect r, BandArt art, StoppFarben f,
    {bool senkrecht = false, Color? farbe, double radius = 3}) {
  final form = RRect.fromRectAndRadius(r.deflate(1), Radius.circular(radius));
  final rand = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = art == BandArt.naechstes ? 3 : 2
    ..color = art == BandArt.offen || art == BandArt.uebersprungen ? f.muted : f.ink;
  final fuellung = switch (art) {
    BandArt.gemessen => farbe ?? f.band,
    BandArt.laeuft => f.stop,
    BandArt.naechstes => f.surface,
    _ => null,
  };
  if (fuellung != null) canvas.drawRRect(form, Paint()..color = fuellung);
  canvas.save();
  canvas.clipRRect(form);
  if (art == BandArt.gemessen || art == BandArt.laeuft) {
    final p = Paint()
      ..strokeWidth = 1.5
      ..color = art == BandArt.laeuft ? f.aufStop : (farbe == null ? f.aufBand : f.aufKette);
    final laenge = senkrecht ? r.height : r.width;
    final h = (senkrecht ? r.width : r.height) * 0.55;
    for (var i = 1; i * 6 < laenge - 2; i++) {
      final b = _strich(i, h);
      senkrecht
          ? canvas.drawLine(Offset(r.left, r.top + i * 6), Offset(r.left + b, r.top + i * 6), p)
          : canvas.drawLine(Offset(r.left + i * 6, r.top), Offset(r.left + i * 6, r.top + b), p);
    }
  } else if (art == BandArt.uebersprungen) {
    final p = Paint()
      ..strokeWidth = 1.5
      ..color = f.muted;
    for (var d = -r.height; d < r.width; d += 7) {
      canvas.drawLine(Offset(r.left + d, r.bottom), Offset(r.left + d + r.height, r.top), p);
    }
  }
  canvas.restore();
  canvas.drawRRect(form, rand);
}

class _BandMaler extends CustomPainter {
  const _BandMaler(this.stuecke, this.f, this.farbe);
  final List<(BandArt, double)> stuecke;
  final StoppFarben f;
  final Color? farbe;

  @override
  void paint(Canvas canvas, Size size) {
    if (stuecke.isEmpty) return;
    final summe = stuecke.fold<double>(0, (s, e) => s + e.$2);
    final luecke = stuecke.length > 30 ? 0.0 : 3.0;
    final platz = size.width - luecke * (stuecke.length - 1);
    var x = 0.0;
    for (final (art, anteil) in stuecke) {
      final b = summe == 0 ? 0.0 : platz * anteil / summe;
      bandstueckMalen(canvas, Rect.fromLTWH(x, 0, b, size.height), art, f, farbe: farbe);
      x += b + luecke;
    }
  }

  @override
  bool shouldRepaint(_BandMaler alt) => true;
}

/// Mehrere Bandstücke nebeneinander, z. B. die Schritte einer Ereigniskette.
class BandReihe extends StatelessWidget {
  BandReihe(List<BandArt> arten, {super.key, this.hoehe = 26, this.farbe})
      : stuecke = [for (final a in arten) (a, 1.0)];

  final List<(BandArt, double)> stuecke;
  final double hoehe;

  /// Farbe gemessener Stücke, sonst Bandgelb.
  final Color? farbe;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: hoehe,
          width: double.infinity,
          child: CustomPaint(painter: _BandMaler(stuecke, context.farben, farbe)),
        ),
      );
}

/// Ein Band, dessen Länge einen Anteil (0–1) der Breite zeigt.
class BandLaenge extends StatelessWidget {
  const BandLaenge(this.anteil, {super.key, this.hoehe = 18});
  final double anteil;
  final double hoehe;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, c) => Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              height: hoehe,
              width: math.max(6.0, c.maxWidth * anteil.clamp(0.0, 1.0).toDouble()),
              child: CustomPaint(painter: _BandMaler([(BandArt.gemessen, 1)], context.farben, null)),
            ),
          ),
        ),
      );
}

/// Eine Zeile an einem senkrechten Band (Zeitleiste und Tagesprotokoll).
/// Je länger die Messung, desto länger das Stück.
class BandZeile extends StatelessWidget {
  const BandZeile({
    super.key,
    required this.art,
    required this.child,
    this.dauer,
    this.onTap,
    this.semantik,
  });

  /// `null` = Lücke im Band.
  final BandArt? art;
  final Duration? dauer;
  final Widget child;
  final VoidCallback? onTap;
  final String? semantik;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final minuten = (dauer?.inSeconds ?? 0) / 60;
    // Wurzel statt linear, damit eine lange Messung nicht den Schirm füllt.
    final hoehe = 56 + math.min<double>(88, 9 * math.sqrt(math.max<double>(0, minuten - 4)));
    return Druckflaeche(
      onTap: onTap,
      semantik: semantik,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: hoehe),
        child: Stack(fit: StackFit.passthrough, children: [
          Positioned(
              left: 0, top: 0, bottom: 0, width: 34, child: CustomPaint(painter: _ZeilenMaler(art, f))),
          Padding(
            padding: const EdgeInsets.only(left: 48),
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
        ]),
      ),
    );
  }
}

/// Name links, Wert rechts; bei großer Schrift untereinander.
class NameUndWert extends StatelessWidget {
  const NameUndWert({super.key, required this.name, this.wert});
  final Widget name;
  final Widget? wert;
  @override
  Widget build(BuildContext context) {
    final w = wert;
    if (w == null) return SizedBox(width: double.infinity, child: name);
    if (context.grosseSchrift) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [name, const SizedBox(height: 4), w]);
    }
    return Row(children: [Expanded(child: name), const SizedBox(width: 10), w]);
  }
}

class _ZeilenMaler extends CustomPainter {
  const _ZeilenMaler(this.art, this.f);
  final BandArt? art;
  final StoppFarben f;

  @override
  void paint(Canvas canvas, Size size) {
    final a = art;
    if (a == null) {
      final p = Paint()
        ..color = f.muted
        ..strokeWidth = 2;
      for (var y = 6.0; y < size.height - 4; y += 8) {
        canvas.drawLine(Offset(size.width / 2, y), Offset(size.width / 2, y + 3), p);
      }
      return;
    }
    bandstueckMalen(canvas, Rect.fromLTWH(0, 1.5, size.width, size.height - 3), a, f, senkrecht: true);
  }

  @override
  bool shouldRepaint(_ZeilenMaler alt) => alt.art != art || alt.f != f;
}

/// Antippbare Fläche mit sichtbarem Tastaturfokus.
class Druckflaeche extends StatefulWidget {
  const Druckflaeche({
    super.key,
    required this.child,
    required this.onTap,
    this.radius = const BorderRadius.all(Radius.circular(4)),
    this.farbe = Colors.transparent,
    this.rahmen = 0,
    this.ringInnen = false,
    this.semantik,
    this.gewaehlt,
    this.an,
  });
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius radius;
  final Color farbe;

  /// Breite des Rahmens, den die Fläche schon hat. Der Fokusring liegt innerhalb,
  /// sonst wäre er von diesem Rahmen nicht zu unterscheiden.
  final double rahmen;

  /// Der Fokusring einer Fläche ohne Rahmen liegt seitlich außen. Innen, wo dort kein
  /// Platz ist oder abgeschnitten wird.
  final bool ringInnen;

  /// Ersetzt die Beschriftung aus dem Inhalt.
  final String? semantik;
  final bool? gewaehlt;

  /// Zustand eines Schalters (an oder aus).
  final bool? an;

  @override
  State<Druckflaeche> createState() => _DruckflaecheState();
}

class _DruckflaecheState extends State<Druckflaeche> {
  bool _fokus = false;

  void _fokusGeaendert(bool an) {
    setState(() => _fokus = an && FocusManager.instance.highlightMode == FocusHighlightMode.traditional);
    if (!_fokus) return;
    // Flutter rollt mit der Tab-Taste nur nach unten mit, nicht nach oben.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_fokus) return;
      Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    return MergeSemantics(
      child: Semantics(
        button: widget.onTap != null,
        selected: widget.gewaehlt,
        toggled: widget.an,
        label: widget.semantik,
        child: CustomPaint(
          foregroundPainter: _fokus ? _FokusMaler(widget.radius, widget.rahmen, widget.ringInnen, f) : null,
          child: Material(
            color: widget.farbe,
            borderRadius: widget.radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              // Den Fokus zeigt der Ring.
              focusColor: Colors.transparent,
              onFocusChange: _fokusGeaendert,
              child: widget.semantik == null ? widget.child : ExcludeSemantics(child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lässt seitlich Platz für den Fokusring, schneidet oben und unten ab.
class FokusRand extends CustomClipper<Rect> {
  const FokusRand();
  @override
  Rect getClip(Size size) => Rect.fromLTRB(-6, 0, size.width + 6, size.height);
  @override
  bool shouldReclip(FokusRand alt) => false;
}

/// Doppelter Ring, hell und dunkel: auf jeder Farbe zu sehen.
class _FokusMaler extends CustomPainter {
  const _FokusMaler(this.radius, this.rahmen, this.innen, this.f);
  final BorderRadius radius;
  final double rahmen;
  final bool innen;
  final StoppFarben f;

  @override
  void paint(Canvas canvas, Size size) {
    final aussen = radius.toRRect(Offset.zero & size);
    void ring(double abstand, double breite, Color farbe) => canvas.drawRRect(
        aussen.deflate(abstand + breite / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = breite
          ..color = farbe);
    if (rahmen > 0) {
      ring(rahmen, 1.5, f.paper);
      ring(rahmen + 1.5, 2, f.ink);
    } else if (innen) {
      ring(0, 3, f.ink);
      ring(3, 1, f.paper);
    } else {
      // Seitlich außerhalb: Zeilen ohne Rahmen haben innen keinen Platz neben dem
      // Text. Oben und unten innen, sonst schnitte der Listenrand den Ring ab.
      canvas.drawRRect(
          radius.toRRect(Rect.fromLTRB(-2.5, 1.5, size.width + 2.5, size.height - 1.5)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = f.ink);
    }
  }

  @override
  bool shouldRepaint(_FokusMaler alt) => alt.radius != radius || alt.rahmen != rahmen || alt.innen != innen || alt.f != f;
}

/// Seitentitel mit Skala darunter.
class SeitenTitel extends StatelessWidget {
  const SeitenTitel(this.titel, {super.key, this.rechts});
  final String titel;
  final Widget? rechts;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Semantics(container: true, header: true, child: WortText(titel, stil: ueberschrift(40, breite: 78))),
            ?rechts,
          ],
        ),
        const SizedBox(height: 10),
        const Skala(),
      ]);
}

/// Seitenrand am Handy. Sehr schmale Geräte brauchen den Platz, damit sieben
/// Wochentage je 48 px breit bleiben.
double schmalerRand(double breite) => breite < 380 ? 12 : 20;

/// Abstand zwischen sieben Feldern nebeneinander, ohne 48 px zu unterschreiten.
double wochenAbstand(double breite) => (breite / 7 - 48).clamp(0, 4);

/// Ob bei dieser Breite des Inhalts zwei Spalten nebeneinander stehen. Muss auch
/// neben der seitlichen Navigation passen, sonst fiele der Aufbau ab [breitAb]
/// zurück. Im Querformat am Handy bekommt der Knopf den Platz.
bool zweispaltig(BuildContext context, double breite) => breite >= (context.flach ? 760 : 680);

/// Rollende Seite mit lesbarer Breite auf großen Fenstern.
class SeitenListe extends StatelessWidget {
  const SeitenListe({super.key, this.kopf = const [], required this.inhalt, this.breite = 760});
  final double breite;
  final List<Widget> kopf;
  final Widget inhalt;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final breit = c.maxWidth >= 760;
        final rand = breit ? 32.0 : schmalerRand(c.maxWidth);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(rand, breit ? 20 : 8, rand, 24),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: breite),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...kopf, inhalt]),
            ),
          ),
        );
      });
}

/// Kleine Überschrift über einem Abschnitt.
class AbschnittTitel extends StatelessWidget {
  const AbschnittTitel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(container: true, header: true, child: Text(text, style: ueberschrift(22)));
}

/// Auswahl aus wenigen Möglichkeiten, als Bandstücke nebeneinander.
class BandWahl<T> extends StatelessWidget {
  const BandWahl({super.key, required this.werte, required this.gewaehlt, required this.onWahl});
  final List<(T, String)> werte;
  final T gewaehlt;
  final void Function(T) onWahl;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    return Container(
      decoration: BoxDecoration(border: Border.all(color: f.ink, width: 2), borderRadius: gehaeuse(20)),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, (wert, text)) in werte.indexed) ...[
            if (i > 0) VerticalDivider(width: 2, thickness: 2, color: f.ink),
            Expanded(
              child: Druckflaeche(
                farbe: wert == gewaehlt ? f.band : Colors.transparent,
                ringInnen: true,
                gewaehlt: wert == gewaehlt,
                onTap: () => onWahl(wert),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(text,
                            style: TextStyle(
                                fontWeight: wert == gewaehlt ? FontWeight.w700 : FontWeight.w400,
                                color: wert == gewaehlt ? f.aufBand : f.ink)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Navigation als Skala: unten waagrecht, auf breiten Fenstern links.
class SkalenNavigation extends StatelessWidget {
  const SkalenNavigation({
    super.key,
    required this.ziele,
    required this.gewaehlt,
    required this.onWahl,
    required this.seitlich,
  });
  final List<String> ziele;
  final int gewaehlt;
  final void Function(int) onWahl;
  final bool seitlich;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final dauer = context.ruhig ? Duration.zero : const Duration(milliseconds: 220);
    final skala = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15);
    Widget ziel(int i) => Expanded(
          child: Druckflaeche(
            gewaehlt: i == gewaehlt,
            radius: gehaeuse(16),
            rahmen: 2,
            onTap: () => onWahl(i),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedDefaultTextStyle(
                    duration: dauer,
                    style: ueberschrift(19, breite: 88, farbe: i == gewaehlt ? f.aufBand : f.ink),
                    child: Text(ziele[i], textScaler: skala),
                  ),
                ),
              ),
            ),
          ),
        );
    final marke = AnimatedAlign(
      duration: dauer,
      curve: Curves.easeOutCubic,
      alignment: seitlich
          ? Alignment(0, -1 + 2 * gewaehlt / (ziele.length - 1))
          : Alignment(-1 + 2 * gewaehlt / (ziele.length - 1), 0),
      child: FractionallySizedBox(
        widthFactor: seitlich ? 1 : 1 / ziele.length,
        heightFactor: seitlich ? 1 / ziele.length : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: f.band,
            borderRadius: gehaeuse(16),
            border: Border.all(color: f.ink, width: 2),
          ),
        ),
      ),
    );
    final namen = [for (var i = 0; i < ziele.length; i++) ziel(i)];
    if (seitlich) {
      return Material(
        color: f.paper,
        child: SafeArea(
          right: false,
          child: SizedBox(
            width: 148,
            child: Row(children: [
              Expanded(
                child: LayoutBuilder(builder: (context, c) {
                // Flache Fenster: ohne Zeichen und enger, notfalls rollend.
                final flach = c.maxHeight < 384;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(14, flach ? 8 : 24, 6, flach ? 8 : 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (!flach) ...const [
                      Padding(padding: EdgeInsets.only(left: 6), child: StoppZeichen(groesse: 52)),
                      SizedBox(height: 28),
                    ],
                    SizedBox(
                      height: flach ? (c.maxHeight - 16).clamp(4 * 48, 4 * 64) : 4 * 64,
                      child: Stack(children: [
                        Positioned.fill(child: marke),
                        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: namen),
                      ]),
                    ),
                  ]),
                );
                }),
              ),
              const Skala(senkrecht: true, hoehe: 12, abstand: 8),
            ]),
          ),
        ),
      );
    }
    return Material(
      color: f.paper,
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Skala(hoehe: 10, abstand: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
            child: SizedBox(
              height: 52,
              child: Stack(children: [
                Positioned.fill(child: marke),
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: namen),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Das Zeichen der App: Gehäuse mit herausstehendem Band.
class StoppZeichen extends StatelessWidget {
  const StoppZeichen({super.key, required this.groesse});
  final double groesse;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(size: Size(groesse * 1.35, groesse), painter: _ZeichenMaler(context.farben)),
      );
}

class _ZeichenMaler extends CustomPainter {
  const _ZeichenMaler(this.f);
  final StoppFarben f;
  @override
  void paint(Canvas canvas, Size size) {
    final g = size.height;
    final rand = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = f.ink;
    bandstueckMalen(canvas, Rect.fromLTRB(g * 0.8, g * 0.66, size.width, g * 0.96), BandArt.gemessen, f);
    canvas.drawRect(Rect.fromLTRB(size.width - 4, g * 0.6, size.width, g), Paint()..color = f.stop);
    final koerper = gehaeuse(g / 2).toRRect(Rect.fromLTWH(1, 1, g - 2, g - 2));
    canvas.drawRRect(koerper, Paint()..color = f.band);
    canvas.drawRRect(koerper, rand);
    canvas.drawCircle(Offset(g / 2, g / 2), g * 0.17, Paint()..color = f.stop);
  }

  @override
  bool shouldRepaint(_ZeichenMaler alt) => alt.f != f;
}

// ---------------------------------------------------------------- Messgerät

/// Aussehen des großen Knopfs.
enum GeraetArt { bereit, laeuft, ruht }

/// Der große Knopf: ein Gehäuse, aus dem beim Messen das Band läuft.
/// Ein Tipp irgendwo aufs Gehäuse startet oder stoppt.
class Messgeraet extends StatefulWidget {
  const Messgeraet({
    super.key,
    required this.art,
    required this.groesse,
    required this.semantik,
    required this.onTap,
    required this.child,
    this.sekunden = 0,
    this.fokussiert = false,
    this.rechtsFrei = 0,
  });
  final GeraetArt art;
  final double groesse;
  final String semantik;
  final VoidCallback onTap;
  final Widget child;

  /// Sekunden seit dem Start, nur bei [GeraetArt.laeuft].
  final int sekunden;
  final bool fokussiert;

  /// So weit darf das Band rechts über das eigene Feld hinausreichen.
  final double rechtsFrei;

  @override
  State<Messgeraet> createState() => _MessgeraetState();
}

class _MessgeraetState extends State<Messgeraet> with TickerProviderStateMixin {
  /// 0 = Band drin, 1 = Band draußen.
  late final AnimationController _zug =
      AnimationController(vsync: this, value: widget.art == GeraetArt.laeuft ? 1 : 0);

  /// Rückt je Sekunde einen Strich weiter.
  late final AnimationController _ruck = AnimationController(vsync: this, duration: const Duration(milliseconds: 180), value: 1);
  late int _sekunden = widget.sekunden;
  bool _gedrueckt = false;
  bool _fokus = false;

  @override
  void didUpdateWidget(Messgeraet alt) {
    super.didUpdateWidget(alt);
    final ruhig = context.ruhig;
    if (widget.art != alt.art) {
      final ziel = widget.art == GeraetArt.laeuft ? 1.0 : 0.0;
      if (ruhig) {
        _zug.value = ziel;
      } else {
        _zug.animateTo(ziel,
            duration: Duration(milliseconds: ziel == 1 ? 420 : 260),
            curve: ziel == 1 ? Curves.easeOutCubic : Curves.easeInCubic);
      }
    }
    if (widget.art == GeraetArt.laeuft && widget.sekunden != _sekunden) {
      final einer = widget.sekunden - _sekunden == 1;
      _sekunden = widget.sekunden;
      if (einer && !ruhig) {
        _ruck.forward(from: 0);
      } else {
        _ruck.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _zug.dispose();
    _ruck.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final g = widget.groesse;
    final (flaeche, _) = geraetFarben(widget.art, f);
    return SizedBox(
      height: g,
      child: LayoutBuilder(
        builder: (context, c) => Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: g * 0.7,
            right: -widget.rechtsFrei,
            bottom: g * 0.045,
            height: g * 0.2,
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: Listenable.merge([_zug, _ruck]),
                builder: (context, _) => CustomPaint(
                  painter: _AuszugMaler(
                    beginn: g * 0.3,
                    zug: _zug.value,
                    sekunden: _sekunden - 1 + Curves.easeOutBack.transform(_ruck.value),
                    f: f,
                    leer: widget.art == GeraetArt.ruht,
                  ),
                ),
              ),
            ),
          ),
          AnimatedScale(
            scale: _gedrueckt && !context.ruhig ? 0.965 : 1,
            duration: const Duration(milliseconds: 90),
            child: Semantics(
              button: true,
              label: widget.semantik,
              child: SizedBox(
                width: g,
                height: g,
                child: Material(
                  color: flaeche,
                  shape: RoundedRectangleBorder(
                    borderRadius: gehaeuse(g / 2),
                    side: BorderSide(color: f.ink, width: 3),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    // Der Fokusring im Zifferblatt genügt, ein Schleier macht die Farbe matt.
                    focusColor: Colors.transparent,
                    autofocus: widget.fokussiert,
                    onTap: widget.onTap,
                    onHighlightChanged: (an) => setState(() => _gedrueckt = an),
                    onFocusChange: (an) => setState(
                        () => _fokus = an && FocusManager.instance.highlightMode == FocusHighlightMode.traditional),
                    child: ExcludeSemantics(
                      child: CustomPaint(
                        painter: _ZifferblattMaler(widget.art, widget.sekunden, _fokus, f),
                        child: Center(
                          child: SizedBox(
                            width: g * 0.64,
                            height: g * 0.56,
                            child: FittedBox(fit: BoxFit.scaleDown, child: widget.child),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// (Fläche, Schrift) des Gehäuses.
(Color, Color) geraetFarben(GeraetArt art, StoppFarben f) => switch (art) {
      GeraetArt.bereit => (f.band, f.aufBand),
      GeraetArt.laeuft => (f.stop, f.aufStop),
      GeraetArt.ruht => (f.surface, f.ink),
    };

/// 60 Striche rund ums Gehäuse, die laufende Minute hervorgehoben.
class _ZifferblattMaler extends CustomPainter {
  const _ZifferblattMaler(this.art, this.sekunden, this.fokus, this.f);
  final GeraetArt art;
  final int sekunden;
  final bool fokus;
  final StoppFarben f;

  @override
  void paint(Canvas canvas, Size size) {
    final m = size.center(Offset.zero);
    final r = size.width / 2;
    final (_, schrift) = geraetFarben(art, f);
    final an = art == GeraetArt.laeuft ? sekunden % 60 : -1;
    for (var i = 0; i < 60; i++) {
      final w = i / 60 * 2 * math.pi - math.pi / 2;
      final aktiv = i <= an;
      final aussen = r - r * 0.07;
      final innen = aussen - r * (i % 5 == 0 ? 0.1 : 0.055);
      canvas.drawLine(
        m + Offset(math.cos(w), math.sin(w)) * aussen,
        m + Offset(math.cos(w), math.sin(w)) * innen,
        Paint()
          ..strokeCap = StrokeCap.butt
          ..strokeWidth = aktiv ? 4 : 1.8
          ..color = aktiv || an < 0 ? schrift : schrift.withValues(alpha: 0.5),
      );
    }
    if (fokus) {
      canvas.drawCircle(
          m,
          r * 0.76,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = schrift);
    }
  }

  @override
  bool shouldRepaint(_ZifferblattMaler alt) =>
      alt.art != art || alt.sekunden != sekunden || alt.fokus != fokus || alt.f != f;
}

/// Das ausgezogene Band. Es rückt mit der Zeit nach rechts, die Zahlen sind
/// die Sekunden bzw. Minuten seit dem Start.
class _AuszugMaler extends CustomPainter {
  const _AuszugMaler({
    required this.beginn,
    required this.zug,
    required this.sekunden,
    required this.f,
    required this.leer,
  });

  /// Ab hier ist das Band sichtbar, davor steckt es im Gehäuse.
  final double beginn;
  final double zug;
  final double sekunden;
  final StoppFarben f;
  final bool leer;

  static const _jeSekunde = 5.0;
  static const _ruhe = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (leer && zug == 0) return;
    final frei = size.width - beginn;
    final laenge = _ruhe + (math.min(frei + 20, sekunden * _jeSekunde + 14) - 0) * zug;
    final ende = beginn + laenge;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, -8, size.width, size.height + 8));
    final r = Rect.fromLTRB(0, 0, ende, size.height);
    canvas.drawRect(r, Paint()..color = f.band);
    final strich = Paint()
      ..color = f.aufBand
      ..strokeWidth = 1.6;
    // Sekunde s liegt um so weiter rechts, je länger sie her ist.
    final von = math.max(0, (sekunden - frei / _jeSekunde).floor());
    for (var s = von; s <= sekunden.ceil(); s++) {
      final x = beginn + _ruhe * 0.4 + (sekunden - s) * _jeSekunde * zug;
      if (x > ende - 6 || x < beginn) continue;
      canvas.drawLine(Offset(x, 0), Offset(x, _strich(s, size.height * 0.42)), strich);
      if (s > 0 && s % 10 == 0 && zug == 1) {
        final text = TextPainter(
          text: TextSpan(
              text: s % 60 == 0 ? '${s ~/ 60}′' : '${s % 60}',
              style: zahl(size.height * 0.3,
                  gewicht: FontWeight.w600, farbe: s % 60 == 0 ? const Color(0xFFA81F0F) : f.aufBand)),
          textDirection: TextDirection.ltr,
        )..layout();
        if (x + text.width / 2 < ende - 8) {
          text.paint(canvas, Offset(x - text.width / 2, size.height * 0.52));
        }
        text.dispose();
      }
    }
    final kante = Paint()
      ..color = f.ink
      ..strokeWidth = 2.5;
    canvas.drawLine(Offset.zero, Offset(ende, 0), kante);
    canvas.drawLine(Offset(0, size.height), Offset(ende, size.height), kante);
    // Haken am Bandende.
    canvas.drawRRect(
      RRect.fromLTRBR(ende - 5, -7, ende + 3, size.height + 7, const Radius.circular(2)),
      Paint()..color = f.stop,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AuszugMaler alt) =>
      alt.zug != zug || alt.sekunden != sekunden || alt.beginn != beginn || alt.f != f || alt.leer != leer;
}
