import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
  messenger.showSnackBar(SnackBar(
    duration: Duration(seconds: MediaQuery.accessibleNavigationOf(context) ? 20 : 5),
    padding: EdgeInsets.fromLTRB(20, 4, rueckgaengig == null ? 20 : 8, 4),
    content: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(children: [
        Expanded(child: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis)),
        if (rueckgaengig != null)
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
      ]),
    ),
  ));
}

void fehlerZeigen(BuildContext context, String meldung) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(meldung, style: TextStyle(color: context.farben.aufStop)),
    backgroundColor: context.farben.stop,
    duration: const Duration(seconds: 4),
  ));
}

Future<bool> bestaetigen(BuildContext context,
    {required String titel, String? text, required String knopf, bool gefaehrlich = false}) async {
  final f = context.farben;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titel),
      content: text == null ? null : Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
        FilledButton(
          style: gefaehrlich ? gefahrKnopf(f) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(knopf),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<String?> textEingeben(BuildContext context,
    {required String titel, String anfang = '', String knopf = 'Speichern', String? hinweis}) {
  final ctrl = TextEditingController(text: anfang);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titel),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hinweis ?? 'Name'),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Abbrechen')),
        FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(knopf)),
      ],
    ),
  );
}

ButtonStyle gefahrKnopf(StoppFarben f) =>
    FilledButton.styleFrom(backgroundColor: f.stop, foregroundColor: f.aufStop).copyWith(
      side: WidgetStateProperty.resolveWith(
          (s) => BorderSide(color: f.ink, width: s.contains(WidgetState.focused) ? 3.5 : 2)),
    );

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
      child: TextButton.icon(
        onPressed: onPressed,
        style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.only(right: 12))),
        icon: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
              color: f.band, borderRadius: gehaeuse(14), border: Border.all(color: f.ink, width: 2)),
          child: Icon(Icons.add, size: 18, color: f.aufBand),
        ),
        label: Text(text),
      ),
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
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(titel, style: ueberschrift(28))),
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
  return showModalBottomSheet<KettenWahl>(
    context: context,
    isScrollControlled: true,
    builder: (c) {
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
  return showModalBottomSheet<EreignisWahl>(
    context: context,
    isScrollControlled: true,
    builder: (c) => _EreignisSuche(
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
              Expanded(
                child: ListView(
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
                ),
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
