import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show SemanticsHitTestBehavior;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../domain/domain.dart';
import 'band.dart';
import 'theme.dart';

const locale = 'de_AT';

String datumKopf(Tag t) => DateFormat('EEE, d. MMM', locale).format(t.datum);
String datumLang(Tag t) => DateFormat('EEEE, d. MMMM', locale).format(t.datum);
String datumMittel(Tag t) => DateFormat('EEE, d. MMM yyyy', locale).format(t.datum);
String datumKurz(Tag t) => DateFormat('d. M.', locale).format(t.datum);
String monatJahr(DateTime d) => DateFormat('MMMM yyyy', locale).format(d);

String schritteText(int n) => n == 1 ? '1 Schritt' : '$n Schritte';

/// Führt eine Änderung aus. Zeigt bei Erfolg einen Hinweis mit „Rückgängig“
/// (ca. 5 s), bei einem fachlichen Fehler dessen Meldung.
bool aktion(
  BuildContext context,
  StoppDienst dienst,
  Aenderung Function() f, {
  String? meldung,
  bool rueckgaengig = true,
}) {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final a = f();
    // Ein älteres „Rückgängig“ gilt nicht mehr.
    messenger.hideCurrentSnackBar();
    if (meldung != null || rueckgaengig) {
      hinweisZeigen(context, meldung ?? 'Gespeichert', rueckgaengig ? () => dienst.rueckgaengig(a) : null);
    }
    return true;
  } on FachFehler catch (e) {
    fehlerZeigen(context, e.meldung);
    return false;
  }
}

/// Hinweis am unteren Rand, mit [rueckgaengig] als Knopf. Mit Screenreader
/// bleibt er länger stehen.
void hinweisZeigen(BuildContext context, String text, VoidCallback? rueckgaengig) {
  final f = context.farben;
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  // Android und iOS lesen den Hinweis von selbst vor, der Browser nicht.
  if (kIsWeb) ansagen(context, text);
  // Im Browser ist der Semantik-Baum immer an, auch ohne Screenreader.
  final vorgelesen = !kIsWeb && MediaQuery.accessibleNavigationOf(context);
  messenger.showSnackBar(SnackBar(
    duration: Duration(seconds: vorgelesen ? 20 : 5),
    margin: _hinweisRand(),
    padding: EdgeInsets.zero,
    content: _Dicht(
      rand: EdgeInsets.fromLTRB(20, 4, rueckgaengig == null ? 20 : 8, 4),
      child: TextUndKnopf(
        text: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis),
        knopf: rueckgaengig == null ? null :
          TextButton(
            style: ButtonStyle(
              foregroundColor: WidgetStatePropertyAll(
                  Theme.of(context).brightness == Brightness.dark ? const Color(0xFF7A3B00) : f.band),
              side: WidgetStateProperty.resolveWith((s) =>
                  s.contains(WidgetState.focused) ? BorderSide(color: f.paper, width: 3) : BorderSide.none),
            ),
            onPressed: () {
              messenger.hideCurrentSnackBar();
              rueckgaengig();
            },
            child: const Text('Rückgängig'),
          ),
      ),
    ),
  ));
}

void fehlerZeigen(BuildContext context, String meldung) {
  if (kIsWeb) ansagen(context, meldung);
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(meldung, style: TextStyle(color: context.farben.aufStop)),
    backgroundColor: context.farben.stop,
    duration: const Duration(seconds: 4),
  ));
}

/// Im Dialog geht kein [WortText]: Er misst seinen Inhalt vorab.
Widget dialogTitel(BuildContext context, String titel) {
  final platz = math.min(560.0, MediaQuery.sizeOf(context).width - 80) - 48;
  return Text(titel, style: ueberschrift(wortGroesse(context, titel, 26, platz, ueberschrift)));
}

/// Schließt den Dialog [c] mit Escape. Im Browser macht Flutter das nicht von selbst.
Widget mitEscape(BuildContext c, Widget dialog) => _Escape(route: c, child: dialog);

class _Escape extends StatefulWidget {
  const _Escape({required this.route, required this.child});
  final BuildContext route;
  final Widget child;
  @override
  State<_Escape> createState() => _EscapeState();
}

/// Hört auf die Tastatur selbst statt auf den Fokus: Der liegt gleich nach dem
/// Öffnen oft noch außerhalb des Dialogs.
class _EscapeState extends State<_Escape> {
  bool _taste(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return false;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    Navigator.maybePop(widget.route);
    return true;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_taste);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_taste);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Sperrt einen Knopf, solange seine Aufgabe läuft. [knopf] bekommt `null`,
/// während sie läuft.
class WarteKnopf extends StatefulWidget {
  const WarteKnopf({super.key, required this.aufgabe, required this.knopf});
  final FutureOr<void> Function() aufgabe;
  final Widget Function(VoidCallback? los) knopf;
  @override
  State<WarteKnopf> createState() => _WarteKnopfState();
}

class _WarteKnopfState extends State<WarteKnopf> {
  bool _laeuft = false;

  Future<void> _los() async {
    setState(() => _laeuft = true);
    try {
      await widget.aufgabe();
    } finally {
      if (mounted) setState(() => _laeuft = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.knopf(_laeuft ? null : _los);
}

Future<bool> bestaetigen(BuildContext context,
    {required String titel, String? text, required String knopf, bool gefaehrlich = false}) async {
  final f = context.farben;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => mitEscape(c, AlertDialog(
      scrollable: true,
      title: dialogTitel(context, titel),
      content: text == null ? null : Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
        FilledButton(
          style: gefaehrlich ? gefahrKnopf(f) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(knopf),
        ),
      ],
    )),
  );
  return ok ?? false;
}

/// Fragt nach einem Namen. Bei einem fachlichen Fehler bleibt der Dialog mit der
/// Eingabe offen.
Future<Aenderung?> textEingeben(BuildContext context,
    {required String titel,
    String anfang = '',
    String knopf = 'Speichern',
    required Aenderung Function(String) speichern}) {
  final ctrl = TextEditingController(text: anfang);
  final fokus = FocusNode();
  String? fehler;
  return showDialog<Aenderung>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setState) {
      bool fertig() {
        try {
          Navigator.pop(c, speichern(ctrl.text));
          return true;
        } on FachFehler catch (e) {
          setState(() => fehler = e.meldung);
          ansagen(c, e.meldung);
          return false;
        }
      }

      return AlertDialog(
        title: dialogTitel(context, titel),
        scrollable: true,
        content: NamensFeld(
          controller: ctrl,
          fokus: fokus,
          decoration: InputDecoration(hintText: 'Name', errorText: fehler, errorMaxLines: 4),
          onChanged: () {
            if (fehler != null) setState(() => fehler = null);
          },
          onFertig: fertig,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Abbrechen')),
          FilledButton(
            onPressed: () {
              if (!fertig()) zurueckInsFeld(fokus);
            },
            child: Text(knopf),
          ),
        ],
      );
    }),
  );
}

/// Setzt den Fokus nach einem Klick auf „Speichern“ zurück ins Textfeld.
Future<void> zurueckInsFeld(FocusNode fokus) async {
  if (kIsWeb) {
    // Der Browser gibt den Fokus erst nach dem Klick an den Knopf. Käme das Feld
    // vorher dran, sähe es nur so aus, als könnte man darin tippen.
    fokus.unfocus();
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  if (fokus.context?.mounted ?? false) fokus.requestFocus();
}

/// Textfeld für einen Namen. Die Eingabetaste ruft [onFertig] auf und lässt den
/// Fokus im Feld, falls der Name nicht geht.
class NamensFeld extends StatefulWidget {
  const NamensFeld({
    super.key,
    required this.controller,
    required this.fokus,
    required this.decoration,
    required this.onChanged,
    required this.onFertig,
  });

  final TextEditingController controller;
  final FocusNode fokus;
  final InputDecoration decoration;
  final VoidCallback onChanged;
  final VoidCallback onFertig;

  @override
  State<NamensFeld> createState() => _NamensFeldState();
}

class _NamensFeldState extends State<NamensFeld> {
  /// Eine gehaltene Eingabetaste, vielleicht noch vom Knopf davor, zählt nicht.
  bool _gehalten = false;

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: (_, e) {
          _gehalten = e is KeyRepeatEvent;
          return KeyEventResult.ignored;
        },
        child: TextField(
          controller: widget.controller,
          focusNode: widget.fokus,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: widget.decoration,
          onChanged: (_) => widget.onChanged(),
          onEditingComplete: () {
            if (!_gehalten) widget.onFertig();
          },
        ),
      );
}

/// Nimmt kurz keine Klicks an, sobald ein Sheet oder eine Seite auf- oder
/// zugeht. Sonst träfe der zweite Klick eines Doppelklicks, was gerade erst
/// unter dem Zeiger erschienen ist.
class KlickPause extends StatefulWidget {
  const KlickPause({super.key, required this.child});
  final Widget child;

  static _KlickPauseState? _aktuell;
  static void jetzt() => _aktuell?._pause();
  static NavigatorObserver beobachter() => _RoutenPause();

  @override
  State<KlickPause> createState() => _KlickPauseState();
}

class _KlickPauseState extends State<KlickPause> with SingleTickerProviderStateMixin {
  late final _ablauf = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    // Gilt auch bei reduzierter Bewegung.
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener((_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    KlickPause._aktuell = this;
  }

  void _pause() => _ablauf.forward(from: 0);

  @override
  void dispose() {
    if (KlickPause._aktuell == this) KlickPause._aktuell = null;
    _ablauf.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AbsorbPointer(absorbing: _ablauf.isAnimating, child: widget.child);
}

class _RoutenPause extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) KlickPause.jetzt();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => KlickPause.jetzt();
}

/// Text mit Knopf rechts daneben, bei großer Schrift darunter.
class TextUndKnopf extends StatelessWidget {
  const TextUndKnopf({super.key, required this.text, this.knopf});
  final Widget text;
  final Widget? knopf;
  @override
  Widget build(BuildContext context) {
    final k = knopf;
    if (k == null) return Align(alignment: Alignment.centerLeft, heightFactor: 1, child: text);
    if (!context.grosseSchrift || context.flach) return Row(children: [Expanded(child: text), const SizedBox(width: 8), k]);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      text,
      Align(alignment: Alignment.centerRight, child: k),
    ]);
  }
}

/// Der Hinweis fängt Tipps ab. Sonst träfen sie im Browser den Knopf darunter.
class _Dicht extends StatelessWidget {
  const _Dicht({required this.rand, required this.child});
  final EdgeInsets rand;
  final Widget child;
  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        explicitChildNodes: true,
        hitTestBehavior: SemanticsHitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(padding: rand, child: child),
        ),
      );
}

/// Eine Leiste am unteren Rand, die der Hinweis nicht verdecken darf.
class HinweisAbstand extends StatefulWidget {
  const HinweisAbstand({super.key, this.mindestens = 0, required this.child});
  final Widget child;

  /// Platz, der frei bleibt, auch wenn die Leiste erst später erscheint.
  final double mindestens;

  @override
  State<HinweisAbstand> createState() => _HinweisAbstandState();
}

class _HinweisAbstandState extends State<HinweisAbstand> {
  static final _alle = <_HinweisAbstandState>{};
  bool _sichtbar = true;

  @override
  void initState() {
    super.initState();
    _alle.add(this);
    _freiraeumen();
  }

  /// Erscheint die Leiste erst nach dem Hinweis (anderer Tab, andere Ansicht),
  /// läge er auf ihren Knöpfen.
  void _freiraeumen() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _sichtbar && _hoehe > _gezeigt + 1) ScaffoldMessenger.of(context).removeCurrentSnackBar();
      });

  /// So viel Platz ließ der zuletzt gezeigte Hinweis unten frei.
  static double _gezeigt = 0;

  double get _hoehe => math.max(widget.mindestens, context.size?.height ?? 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Verdeckte Tabs und Seiten zählen nicht.
    final sichtbar = TickerMode.valuesOf(context).enabled;
    if (sichtbar && !_sichtbar) _freiraeumen();
    _sichtbar = sichtbar;
  }

  @override
  void dispose() {
    _alle.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

EdgeInsets _hinweisRand() {
  var hoehe = 0.0;
  for (final a in _HinweisAbstandState._alle.where((a) => a.mounted && a._sichtbar)) {
    hoehe = math.max(hoehe, a._hoehe);
  }
  _HinweisAbstandState._gezeigt = hoehe;
  return EdgeInsets.fromLTRB(15, 5, 15, 10 + hoehe);
}

/// Sagt Screenreadern [text] an, wenn sich etwas nur sichtbar ändert.
void ansagen(BuildContext context, String text) =>
    SemanticsService.sendAnnouncement(View.of(context), text, TextDirection.ltr);

/// Öffnet ein Sheet, das nie unter der Statusleiste liegt und oben Platz zum
/// Schließen lässt.
Future<T?> sheetZeigen<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(context).height * 0.92),
      builder: builder,
    );

/// Rote Zeile in einem Sheet. Der Fokus ist ein Rahmen, ein Schleier machte
/// die rote Schrift unlesbar.
class GefahrZeile extends StatelessWidget {
  const GefahrZeile({super.key, required this.icon, required this.text, this.unten, required this.onTap});
  final IconData icon;
  final String text;
  final String? unten;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    return Druckflaeche(
      onTap: onTap,
      ringInnen: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(children: [
            Icon(icon, color: f.stop),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(text, style: TextStyle(color: f.stop, fontSize: 16, fontWeight: FontWeight.w700)),
                if (unten != null) Text(unten!, style: TextStyle(color: f.muted, fontSize: 14)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Text, der nicht mitten im Wort umbricht: Passt das längste Wort nicht in die
/// Breite, wird die Schrift kleiner.
class WortText extends StatelessWidget {
  const WortText(this.text, {super.key, required this.stil, this.zeilen});
  final String text;
  final TextStyle stil;

  /// Höchstens so viele Zeilen, danach „…“.
  final int? zeilen;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Text(text,
            maxLines: zeilen,
            overflow: zeilen == null ? null : TextOverflow.ellipsis,
            style: stil.copyWith(
                fontSize: wortGroesse(context, text, stil.fontSize!, c.maxWidth, (g) => stil.copyWith(fontSize: g)))),
      );
}

/// Die größte Schriftgröße bis [hoechstens], bei der jedes Wort in [breite] passt.
double wortGroesse(
    BuildContext context, String text, double hoechstens, double breite, TextStyle Function(double) stil) {
  final skala = MediaQuery.textScalerOf(context);
  var groesse = hoechstens;
  for (final wort in text.split(RegExp(r'\s+'))) {
    // Die Schrift wird in kleinen Größen verhältnismäßig breiter, deshalb
    // mit jeder neuen Größe nachmessen.
    for (var i = 0; i < 8 && groesse > 14; i++) {
      final m = TextPainter(
        text: TextSpan(text: wort, style: stil(groesse)),
        textScaler: skala,
        textDirection: TextDirection.ltr,
      )..layout();
      final passt = m.width <= breite - 1;
      if (!passt) groesse = groesse * (breite - 1) / m.width * 0.99;
      m.dispose();
      if (passt) break;
    }
  }
  return math.max(math.min(14, hoechstens), groesse);
}

ButtonStyle gefahrKnopf(StoppFarben f) =>
    FilledButton.styleFrom(backgroundColor: f.stop, foregroundColor: f.aufStop).copyWith(
      side: WidgetStateProperty.resolveWith(
          (s) => BorderSide(color: f.ink, width: s.contains(WidgetState.focused) ? 3.5 : 2)),
    );

/// Rückt einen Textknopf so weit nach links, dass sein Inhalt bündig steht und
/// der Fokusrahmen trotzdem Abstand hält.
class LinksBuendig extends StatelessWidget {
  const LinksBuendig({super.key, required this.child});
  static const rand = 6.0;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Transform.translate(offset: const Offset(-rand, 0), child: child);
}

/// Textknopf zum Anlegen: gelbes Plus und Text.
class PlusKnopf extends StatelessWidget {
  const PlusKnopf(this.text, {super.key, required this.onPressed});
  final String text;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    return Align(
      alignment: Alignment.centerLeft,
      child: LinksBuendig(child: TextButton.icon(
        onPressed: onPressed,
        style: const ButtonStyle(
            padding: WidgetStatePropertyAll(EdgeInsets.only(left: LinksBuendig.rand, right: 12))),
        icon: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
              color: f.band, borderRadius: gehaeuse(14), border: Border.all(color: f.ink, width: 2)),
          child: Icon(Icons.add, size: 18, color: f.aufBand),
        ),
        label: Text(text),
      )),
    );
  }
}

/// Kopfzeile eines Sheets mit Skala am oberen Rand.
class SheetTitel extends StatelessWidget {
  const SheetTitel(this.titel, {super.key, this.untertitel});
  final String titel;
  final String? untertitel;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(padding: EdgeInsets.only(left: 38), child: Skala(hoehe: 12, abstand: 8)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 8, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Semantics(container: true, header: true, child: WortText(titel, stil: ueberschrift(28))),
                  ),
                ),
                IconButton(
                  tooltip: 'Schließen',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ]),
              if (untertitel != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(untertitel!, style: TextStyle(color: context.farben.muted)),
                ),
            ]),
          ),
        ],
      );
}

/// Farbpunkt einer Kette.
class KettenPunkt extends StatelessWidget {
  const KettenPunkt(this.farbe, {super.key, this.groesse = 12});
  final int farbe;
  final double groesse;
  @override
  Widget build(BuildContext context) => Container(
        width: groesse,
        height: groesse,
        decoration: BoxDecoration(color: context.farben.kette(farbe), borderRadius: gehaeuse(groesse / 2)),
      );
}

/// Ketten-Chip: Name der Tageskette, antippen öffnet die Auswahl.
class KettenChip extends StatelessWidget {
  const KettenChip({super.key, required this.name, this.farbe, this.onTap, this.warnung = false});
  final String? name;
  final int? farbe;
  final VoidCallback? onTap;
  final bool warnung;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final punkt = farbe;
    return Druckflaeche(
      radius: gehaeuse(22),
      rahmen: 2,
      semantik: 'Kette: ${name ?? 'keine'}. Ändern',
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: warnung ? f.stop : f.ink, width: 2),
          borderRadius: gehaeuse(22),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (punkt != null) ...[KettenPunkt(punkt, groesse: 14), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              name ?? 'Keine Kette',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: warnung ? f.stop : f.ink),
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.expand_more, size: 18, color: warnung ? f.stop : f.ink),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- Ketten-Sheet

sealed class KettenWahl {
  const KettenWahl();
}

class KetteGewaehlt extends KettenWahl {
  const KetteGewaehlt(this.ketteId);
  final int ketteId;
}

class KeineKetteGewaehlt extends KettenWahl {
  const KeineKetteGewaehlt();
}

class NeueKetteGewaehlt extends KettenWahl {
  const NeueKetteGewaehlt();
}

class WochenregelGewaehlt extends KettenWahl {
  const WochenregelGewaehlt();
}

/// Sheet mit allen Ketten, „Keine Kette“ und optional „Wochenregel verwenden“.
Future<KettenWahl?> kettenSheet(
  BuildContext context,
  Datenbestand daten, {
  required String titel,
  String? untertitel,
  bool wochenregelAnbieten = false,
  bool neueKetteAnbieten = false,
  int? aktuell,
  int? ausser,
}) {
  return sheetZeigen<KettenWahl>(
    context,
    (c) {
      final f = c.farben;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.8),
          child: ListView(
            shrinkWrap: true,
            children: [
              SheetTitel(titel, untertitel: untertitel),
              for (final k in daten.kettenSortiert.where((k) => k.id != ausser))
                ListTile(
                  leading: KettenPunkt(k.farbe, groesse: 24),
                  title: Text(k.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(schritteText(k.schritte.length)),
                  trailing: aktuell == k.id ? Icon(Icons.check, color: f.ink, semanticLabel: 'ausgewählt') : null,
                  onTap: () => Navigator.pop(c, KetteGewaehlt(k.id)),
                ),
              ListTile(
                leading: Icon(Icons.block, color: f.muted),
                title: const Text('Keine Kette'),
                onTap: () => Navigator.pop(c, const KeineKetteGewaehlt()),
              ),
              if (neueKetteAnbieten)
                ListTile(
                  leading: Icon(Icons.add, color: f.ink),
                  title: const Text('Neue Kette anlegen', style: TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => Navigator.pop(c, const NeueKetteGewaehlt()),
                ),
              if (wochenregelAnbieten)
                ListTile(
                  leading: Icon(Icons.event_repeat, color: f.muted),
                  title: const Text('Wochenregel verwenden'),
                  onTap: () => Navigator.pop(c, const WochenregelGewaehlt()),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}

// ---------------------------------------------------------------- Ereignis-Suche

sealed class EreignisWahl {
  const EreignisWahl();
}

class EreignisBestehend extends EreignisWahl {
  const EreignisBestehend(this.id);
  final int id;
}

class EreignisNeu extends EreignisWahl {
  const EreignisNeu(this.name);
  final String name;
}

class EreignisWiederherstellen extends EreignisWahl {
  const EreignisWiederherstellen(this.id);
  final int id;
}

/// Suche über die aktiven Ereignisse mit „+ „xyz“ als neues Ereignis anlegen“
/// und, bei einem archivierten Treffer, „wiederherstellen und einfügen“.
Future<EreignisWahl?> ereignisSucheSheet(
  BuildContext context,
  Datenbestand daten, {
  required String titel,
  bool neuAnbieten = true,
  bool wiederherstellenAnbieten = false,
}) {
  return sheetZeigen<EreignisWahl>(
    context,
    (c) => _EreignisSuche(
      daten: daten,
      titel: titel,
      neuAnbieten: neuAnbieten,
      wiederherstellenAnbieten: wiederherstellenAnbieten,
    ),
  );
}

class _EreignisSuche extends StatefulWidget {
  const _EreignisSuche({
    required this.daten,
    required this.titel,
    required this.neuAnbieten,
    required this.wiederherstellenAnbieten,
  });
  final Datenbestand daten;
  final String titel;
  final bool neuAnbieten;
  final bool wiederherstellenAnbieten;

  @override
  State<_EreignisSuche> createState() => _EreignisSucheState();
}

class _EreignisSucheState extends State<_EreignisSuche> {
  String _eingabe = '';

  /// Eingabetaste: der einzige Treffer, sonst ein neues Ereignis. Bei mehreren
  /// Treffern passiert nichts, damit kein halber Name angelegt wird.
  void _bestaetigen(String eingabe) {
    final suche = ereignisSuche(widget.daten, eingabe);
    final name = nameNormal(eingabe);
    if (name.isEmpty) return;
    final genau = suche.treffer
        .where((id) => widget.daten.ereignisName(id).toLowerCase() == name.toLowerCase())
        .firstOrNull;
    final treffer = genau ?? (suche.treffer.length == 1 ? suche.treffer.single : null);
    if (treffer != null) {
      Navigator.pop(context, EreignisBestehend(treffer));
    } else if (suche.treffer.isEmpty && suche.neuMoeglich && widget.neuAnbieten) {
      Navigator.pop(context, EreignisNeu(name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final suche = ereignisSuche(widget.daten, _eingabe);
    final name = nameNormal(_eingabe);
    final leer = widget.daten.aktiveEreignisse.isEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetTitel(widget.titel),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  autofocus: true,
                  inputFormatters: [LengthLimitingTextInputFormatter(maxNameLaenge)],
                  decoration: InputDecoration(
                      prefixIcon: Icon(leer ? Icons.edit_outlined : Icons.search),
                      hintText: leer ? 'z. B. Zähneputzen' : 'Suchen oder neu eingeben'),
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onSubmitted: _bestaetigen,
                  onChanged: (v) => setState(() => _eingabe = v),
                ),
              ),
              const SizedBox(height: 8),
              // Eigene Gruppe: Weggerollte Zeilen kämen sonst vor das Suchfeld.
              Expanded(
                child: FocusTraversalGroup(child: ListView(
                  children: [
                    if (widget.wiederherstellenAnbieten && suche.archiviertExakt != null)
                      ListTile(
                        leading: Icon(Icons.unarchive_outlined, color: f.ink),
                        title: Text('„${widget.daten.ereignisName(suche.archiviertExakt!)}“ wiederherstellen und einfügen'),
                        onTap: () => Navigator.pop(context, EreignisWiederherstellen(suche.archiviertExakt!)),
                      ),
                    if (widget.neuAnbieten && suche.neuMoeglich)
                      ListTile(
                        leading: Icon(Icons.add, color: f.ink),
                        title: Text('„$name“ als neues Ereignis anlegen',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        onTap: () => Navigator.pop(context, EreignisNeu(name)),
                      ),
                    for (final id in suche.treffer)
                      ListTile(
                        title: Text(widget.daten.ereignisName(id)),
                        onTap: () => Navigator.pop(context, EreignisBestehend(id)),
                      ),
                    if (!widget.wiederherstellenAnbieten && suche.archiviertExakt != null)
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                            '„${widget.daten.ereignisName(suche.archiviertExakt!)}“ ist archiviert. '
                            'Unter „Ketten“ → „Ereignisse“ kannst du es wiederherstellen.',
                            style: TextStyle(color: f.muted)),
                      ),
                    if (suche.treffer.isEmpty && !suche.neuMoeglich && suche.archiviertExakt == null)
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(leer ? 'Gib einen Namen für das ein, was du messen willst.' : 'Keine Ereignisse gefunden.', style: TextStyle(color: f.muted)),
                      ),
                  ],
                )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Leerer Zustand: ein leeres Stück Band und ein Satz, was zu tun ist.
class LeerHinweis extends StatelessWidget {
  const LeerHinweis(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          BandReihe(const [BandArt.offen]),
          const SizedBox(height: 14),
          Text(text, style: const TextStyle(fontSize: 17, height: 1.35)),
        ]),
      );
}
