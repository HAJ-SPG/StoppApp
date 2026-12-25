import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../state/providers.dart';
import '../gemeinsam.dart';
import '../theme.dart';

/// Sheet zum Nachtragen ([messung] `null`) oder Bearbeiten einer Messung.
Future<void> messungSheet(
  BuildContext context,
  WidgetRef ref, {
  required Tag tag,
  Messung? messung,
  DateTime? vorbelegtVon,
  DateTime? vorbelegtBis,
}) =>
    sheetZeigen<void>(
      context,
      (c) => _MessungSheet(
        tag: tag,
        messung: messung,
        von: vorbelegtVon,
        bis: vorbelegtBis,
        elternKontext: context,
      ),
    );

class _MessungSheet extends ConsumerStatefulWidget {
  const _MessungSheet({required this.tag, this.messung, this.von, this.bis, required this.elternKontext});
  final Tag tag;
  final Messung? messung;
  final DateTime? von;
  final DateTime? bis;
  final BuildContext elternKontext;

  @override
  ConsumerState<_MessungSheet> createState() => _MessungSheetState();
}

class _MessungSheetState extends ConsumerState<_MessungSheet> {
  int? _ereignisId;

  /// Name eines neuen Ereignisses. Es entsteht erst beim Speichern.
  String? _neuesEreignis;
  late DateTime _start;
  late DateTime _stopp;
  String? _fehler;
  DateTime? _loeschenGefragt;

  @override
  void initState() {
    super.initState();
    final m = widget.messung;
    final dienst = ref.read(dienstProvider);
    _ereignisId = m?.ereignisId;
    final start = (m?.start ?? widget.von)?.toLocal();
    final stopp = (m?.stopp ?? widget.bis)?.toLocal();
    if (start != null && stopp != null) {
      // Mit Sekunden behalten: Wer nur das Ereignis ändert, ändert keine Zeiten.
      _start = start;
      _stopp = stopp;
    } else {
      final jetzt = dienst.jetzt;
      final tw = dienst.daten.tageswechsel;
      final ende = widget.tag == dienst.heute ? jetzt : tagesBeginn(widget.tag, tw).add(const Duration(hours: 8));
      _stopp = DateTime(ende.year, ende.month, ende.day, ende.hour, ende.minute);
      final beginn = tagesBeginn(widget.tag, tw);
      final frueher = _stopp.subtract(const Duration(minutes: 15));
      _start = frueher.isBefore(beginn) ? beginn : frueher;
    }
  }

  Future<void> _ereignisWaehlen() async {
    final dienst = ref.read(dienstProvider);
    final wahl = await ereignisSucheSheet(context, dienst.daten, titel: 'Ereignis', neuAnbieten: true);
    if (wahl == null || !mounted) return;
    switch (wahl) {
      case EreignisBestehend(:final id):
        setState(() {
          _ereignisId = id;
          _neuesEreignis = null;
          _fehler = null;
        });
      case EreignisNeu(:final name):
        setState(() {
          _ereignisId = null;
          _neuesEreignis = name;
          _fehler = null;
        });
      case EreignisWiederherstellen():
        break;
    }
  }

  Future<void> _zeitWaehlen(bool start) async {
    final bisher = start ? _start : _stopp;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(bisher),
      // Bei großer Schrift liegen die Zahlen auf dem Zifferblatt übereinander.
      initialEntryMode: context.grosseSchrift ? TimePickerEntryMode.inputOnly : TimePickerEntryMode.dial,
      helpText: start ? 'Start' : 'Stopp',
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null || !mounted || (t.hour == bisher.hour && t.minute == bisher.minute)) return;
    final neu = uhrzeitBearbeiten(
        widget.tag, t.hour, t.minute, ref.read(dienstProvider).daten.tageswechsel, widget.messung == null && widget.von == null ? null : bisher);
    setState(() {
      if (start) {
        _start = neu;
      } else {
        _stopp = neu;
      }
      _fehler = null;
    });
  }

  void _speichern() {
    final dienst = ref.read(dienstProvider);
    final neu = _neuesEreignis;
    if (_ereignisId == null && neu == null) {
      setState(() => _fehler = 'Bitte ein Ereignis wählen.');
      return;
    }
    try {
      final m = widget.messung;
      Aenderung sichern(int id) => m == null
          ? dienst.messungNachtragen(tag: widget.tag, ereignisId: id, start: _start, stopp: _stopp)
          : dienst.messungBearbeiten(id: m.id, ereignisId: id, start: _start, stopp: _stopp);
      final a = neu == null ? sichern(_ereignisId!) : dienst.mitNeuemEreignis(neu, sichern);
      Navigator.pop(context);
      _hinweis(m == null ? 'Messung nachgetragen' : 'Messung gespeichert', a);
    } on FachFehler catch (e) {
      setState(() => _fehler = e.meldung);
    }
  }

  void _hinweis(String text, Aenderung a) {
    final dienst = ref.read(dienstProvider);
    hinweisZeigen(widget.elternKontext, text, () => dienst.rueckgaengig(a));
  }

  void _loeschen() {
    final gefragt = _loeschenGefragt;
    if (gefragt == null) {
      setState(() => _loeschenGefragt = DateTime.now());
      return;
    }
    // Ein Doppelklick ist keine Bestätigung.
    if (DateTime.now().difference(gefragt).abs() < const Duration(milliseconds: 600)) return;
    final dienst = ref.read(dienstProvider);
    final a = dienst.messungLoeschen(widget.messung!.id);
    Navigator.pop(context);
    _hinweis('Messung gelöscht', a);
  }

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final daten = ref.watch(datenProvider);
    String zeit(DateTime t) => formatUhrzeit(t) + (Tag.ausDatum(t).istNach(widget.tag) ? ' (+1 Tag)' : '');
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: ListView(shrinkWrap: true, children: [
          SheetTitel(widget.messung == null ? 'Messung nachtragen' : 'Messung bearbeiten',
              untertitel: datumLang(widget.tag)),
          ListTile(
            leading: const Icon(Icons.label_outline),
            title: Text(_neuesEreignis ?? (_ereignisId == null ? 'Ereignis wählen' : daten.ereignisName(_ereignisId!)),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _ereignisWaehlen,
          ),
          ListTile(
            leading: const Icon(Icons.play_arrow_outlined),
            title: const Text('Start'),
            trailing: Text(zeit(_start), style: zahl(18, gewicht: FontWeight.w600, farbe: f.ink)),
            onTap: () => _zeitWaehlen(true),
          ),
          ListTile(
            leading: const Icon(Icons.stop_outlined),
            title: const Text('Stopp'),
            trailing: Text(zeit(_stopp), style: zahl(18, gewicht: FontWeight.w600, farbe: f.ink)),
            onTap: () => _zeitWaehlen(false),
          ),
          if (_fehler != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Semantics(
                liveRegion: true,
                child: Text(_fehler!, style: TextStyle(color: f.stop, fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
              if (widget.messung != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: f.stop),
                  onPressed: _loeschen,
                  child: Text(_loeschenGefragt != null ? 'Wirklich löschen?' : 'Löschen'),
                ),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
              FilledButton(onPressed: _speichern, child: const Text('Speichern')),
            ]),
          ),
        ]),
      ),
    );
  }
}
