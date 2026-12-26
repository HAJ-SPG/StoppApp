import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../abgleich/abgleich_dienst.dart';
import '../abgleich/abgleicher.dart';
import '../domain/domain.dart';
import '../state/providers.dart';
import 'einstellungen_screen.dart';
import 'gemeinsam.dart';
import 'hinweise.dart';
import 'theme.dart';

/// „vor …“ in ganzen Minuten, Stunden oder Tagen.
String vorWieLange(Duration d) {
  if (d.inMinutes < 1) return 'gerade eben';
  if (d.inMinutes < 60) return 'vor ${d.inMinutes} Min';
  if (d.inHours < 24) return 'vor ${d.inHours} h';
  return d.inDays == 1 ? 'vor 1 Tag' : 'vor ${d.inDays} Tagen';
}

/// Der Zustand des Abgleichs in Worten.
String abgleichText(AbgleichZustand z, {required bool offen, required DateTime jetzt}) {
  final zuletzt = z.zuletzt;
  final stand = zuletzt == null ? '' : ' Zuletzt abgeglichen: ${vorWieLange(jetzt.difference(zuletzt))}.';
  const wartet = 'Deine Änderungen sind auf diesem Gerät gespeichert und werden später übertragen.';
  final nachtrag = offen ? ' $wartet' : '';
  return switch (z.problem) {
    null when zuletzt == null => 'Wird abgeglichen …',
    null when offen => 'Änderungen werden gleich übertragen.',
    null => 'Abgeglichen: ${vorWieLange(jetzt.difference(zuletzt!))}.',
    AbgleichProblem.offline => 'Offline.$nachtrag$stand',
    AbgleichProblem.anmelden => 'Anmeldung nötig.$nachtrag$stand',
    AbgleichProblem.anderesKonto =>
      'Die Daten auf diesem Gerät gehören zu einem anderen Zugangscode als dem, mit dem du angemeldet bist. '
          'Damit sich nichts vermischt, wird nicht abgeglichen. '
          'War das ein Versehen, melde dieses Gerät unten ab, behalte die Daten und melde dich mit dem richtigen Zugangscode an.',
    AbgleichProblem.spaeter => 'Der Server hat seine Grenze für heute erreicht, es geht von selbst weiter.$nachtrag$stand',
    AbgleichProblem.veraltet => 'Für den Abgleich ist eine neue Version der App nötig. Lade die App neu.$nachtrag',
    AbgleichProblem.speicher => 'Die letzte Änderung ist noch nicht gespeichert, deshalb wartet der Abgleich.',
    AbgleichProblem.abgelehnt || AbgleichProblem.fehler => 'Der Abgleich hat nicht geklappt, er wird wiederholt.$nachtrag$stand',
  };
}

/// Bereich „Abgleich“ in den Einstellungen. Ohne Abgleich unsichtbar.
class AbgleichBereich extends ConsumerWidget {
  const AbgleichBereich({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final abgleich = ref.watch(abgleichProvider);
    final web = ref.watch(webUmgebungProvider);
    if (abgleich == null || web == null) return const SizedBox.shrink();
    final z = ref.watch(abgleichZustandProvider);
    ref.watch(datenProvider);
    ref.watch(minutenProvider);
    final dienst = ref.watch(dienstProvider);
    final f = context.farben;
    final abweichung = z.uhrAbweichung;
    return Abschnitt(
      titel: 'Abgleich',
      text: 'Deine Daten sind auf allen Geräten gleich, auf denen du angemeldet bist.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
          liveRegion: true,
          child: Text(
            z.laeuft && z.zuletzt != null && z.problem == null
                ? 'Wird abgeglichen …'
                : abgleichText(z, offen: abgleich.offeneAenderungen, jetzt: dienst.jetzt),
            style: TextStyle(color: f.ink, fontSize: 16, height: 1.4, fontWeight: FontWeight.w700),
          ),
        ),
        if (z.uhrFalsch && abweichung != null) ...[
          const SizedBox(height: 8),
          Text(
            'Die Uhr dieses Geräts geht ${abweichung.isNegative ? 'nach' : 'vor'} '
            '(etwa ${formatDauer(abweichung.abs())}). Stelle sie richtig, sonst stimmen die Zeiten der Messungen nicht.',
            style: TextStyle(color: f.ink, fontSize: 16, height: 1.4),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(spacing: 12, runSpacing: 12, children: [
          if (z.problem == AbgleichProblem.anmelden)
            WarteKnopf(
              aufgabe: () => anmelden(context, dienst, abgleich, web),
              knopf: (los) => FilledButton(onPressed: los, child: Text(los == null ? 'Moment …' : 'Anmelden')),
            )
          else if (z.problem != AbgleichProblem.anderesKonto)
            OutlinedButton(onPressed: z.laeuft ? null : abgleich.jetzt, child: const Text('Jetzt abgleichen')),
          if (z.problem == AbgleichProblem.anderesKonto || z.problem == AbgleichProblem.anmelden)
            OutlinedButton(
              onPressed: () => _entfernen(context, abgleich, dienst),
              child: const Text('Daten hier entfernen'),
            ),
        ]),
        if (web.geraeteNetz case final netz? when z.problem != AbgleichProblem.anmelden) ...[
          const SizedBox(height: 28),
          _Geraete(netz: netz, abgleich: abgleich, dienst: dienst),
        ],
      ]),
    );
  }

  static Future<void> _entfernen(BuildContext context, AbgleichDienst abgleich, StoppDienst dienst) async {
    final offen = abgleich.offeneAenderungen;
    final ja = await bestaetigen(
      context,
      titel: 'Daten von diesem Gerät entfernen?',
      text: offen
          ? 'Achtung: Auf diesem Gerät gibt es Änderungen, die noch nicht übertragen sind. Sie gehen dabei verloren.'
          : 'Alles ist übertragen. Beim Abgleich bleiben die Daten erhalten.',
      knopf: offen ? 'Trotzdem entfernen' : 'Entfernen',
      gefaehrlich: true,
    );
    if (!ja) return;
    dienst.geraetLeeren();
    await dienst.gespeichert;
    await abgleich.jetzt();
  }
}

/// Angemeldete Geräte, jedes lässt sich abmelden.
class _Geraete extends StatefulWidget {
  const _Geraete({required this.netz, required this.abgleich, required this.dienst});
  final GeraeteNetz netz;
  final AbgleichDienst abgleich;
  final StoppDienst dienst;

  @override
  State<_Geraete> createState() => _GeraeteState();
}

enum _Abmelden { behalten, entfernen }

class _GeraeteState extends State<_Geraete> {
  List<AngemeldetesGeraet>? _liste;
  bool _fehler = false;
  bool _beschaeftigt = false;

  @override
  void initState() {
    super.initState();
    unawaited(_laden());
    widget.abgleich.beobachten(_abgeglichen);
  }

  @override
  void dispose() {
    widget.abgleich.nichtMehrBeobachten(_abgeglichen);
    super.dispose();
  }

  /// Kam die Liste nicht, wird sie nach dem nächsten gelungenen Abgleich geholt.
  void _abgeglichen() {
    final z = widget.abgleich.zustand;
    if (_fehler && !z.laeuft && (z.problem == null || z.problem == AbgleichProblem.anderesKonto)) unawaited(_laden());
  }

  Future<void> _laden() async {
    List<AngemeldetesGeraet>? liste;
    try {
      liste = await widget.netz.geraete();
    } on AbgleichFehler {
      // Die alte Liste bleibt stehen.
    }
    if (!mounted) return;
    // Das eigene zuerst, damit man es nicht verwechselt.
    liste?.sort((a, b) => a.dieses == b.dieses ? b.zuletzt.compareTo(a.zuletzt) : (a.dieses ? -1 : 1));
    setState(() {
      _liste = liste ?? _liste;
      _fehler = liste == null;
    });
  }

  /// Führt eine Abmeldung aus und sagt, wenn sie nicht geklappt hat.
  Future<bool> _versuchen(Future<void> Function() f) async {
    if (_beschaeftigt) return false;
    setState(() => _beschaeftigt = true);
    var ok = true;
    try {
      await f();
    } on AbgleichFehler catch (e) {
      // Schon abgemeldet ist auch abgemeldet.
      ok = e.problem == AbgleichProblem.anmelden;
    }
    if (mounted) {
      setState(() => _beschaeftigt = false);
      if (!ok) fehlerZeigen(context, 'Das Abmelden hat nicht geklappt. Prüfe die Verbindung und versuche es noch einmal.');
    }
    return ok;
  }

  Future<void> _anderes(AngemeldetesGeraet g) async {
    final ja = await bestaetigen(context,
        titel: '„${g.name}“ abmelden?',
        text: 'Das Gerät gleicht dann nicht mehr ab. Was dort schon gespeichert ist, bleibt auf dem Gerät.',
        knopf: 'Abmelden');
    if (ja && mounted && await _versuchen(() => widget.netz.abmelden(g.kennung))) await _laden();
  }

  /// Meldet dieses Gerät ab, mit [ueberall] auch alle anderen.
  Future<void> _dieses(Future<void> Function() abmelden, {bool ueberall = false}) async {
    if (_beschaeftigt) return;
    // Nach dem Abmelden verschwindet dieses Widget, es geht aber weiter.
    final _Geraete(:abgleich, :dienst) = widget;
    setState(() => _beschaeftigt = true);
    // Vorher noch übertragen, was geht. Dann stimmt auch die Warnung.
    await abgleich.kurzWarten();
    if (!mounted) return;
    setState(() => _beschaeftigt = false);
    final offen = abgleich.offeneAenderungen;
    final wahl = await showDialog<_Abmelden>(
      context: context,
      // Die Knöpfe rollen mit, sonst bliebe bei großer Schrift kein Platz für die Frage.
      builder: (c) => mitEscape(
        c,
        AlertDialog(
          scrollable: true,
          title: dialogTitel(context, ueberall ? 'Überall abmelden?' : 'Dieses Gerät abmelden?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (ueberall) ...[
              const Text('Auf jedem Gerät brauchst du dann wieder den Zugangscode.'),
              const SizedBox(height: 12),
            ],
            const Text('Sollen die Daten auf diesem Gerät bleiben?'),
            if (offen) ...[
              const SizedBox(height: 12),
              const Text(
                'Achtung: Auf diesem Gerät gibt es Änderungen, die noch nicht übertragen sind. '
                'Wenn du die Daten entfernst, gehen sie verloren.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: () => Navigator.pop(c, _Abmelden.behalten), child: const Text('Daten behalten')),
            const SizedBox(height: 10),
            FilledButton(
                style: gefahrKnopf(context.farben),
                onPressed: () => Navigator.pop(c, _Abmelden.entfernen),
                child: const Text('Daten entfernen')),
            const SizedBox(height: 10),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Abbrechen')),
          ]),
        ),
      ),
    );
    if (wahl == null || !mounted || !await _versuchen(abmelden)) return;
    if (wahl == _Abmelden.entfernen) {
      dienst.geraetLeeren();
      await dienst.gespeichert;
    }
    await abgleich.jetzt();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final liste = _liste;
    final leise = TextStyle(color: f.muted, fontSize: 16, height: 1.4);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        header: true,
        child: Text('Angemeldete Geräte', style: TextStyle(color: f.ink, fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      const SizedBox(height: 6),
      if (liste == null)
        Text(_fehler ? 'Die Liste ist gerade nicht erreichbar.' : 'Wird geladen …', style: leise)
      else ...[
        for (final g in liste)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TextUndKnopf(
              text: Text.rich(TextSpan(children: [
                TextSpan(text: g.name, style: TextStyle(color: f.ink, fontWeight: FontWeight.w700)),
                TextSpan(
                    text: '\n${g.dieses ? 'Dieses Gerät' : 'Zuletzt benutzt: ${_zuletzt(g)}'}, '
                        'angemeldet am ${datumKurz(Tag.ausDatum(g.angelegt.toLocal()))}'),
              ]), style: leise),
              knopf: OutlinedButton(
                onPressed: _beschaeftigt
                    ? null
                    : () => g.dieses ? _dieses(() => widget.netz.abmelden(g.kennung)) : _anderes(g),
                child: Text('Abmelden', semanticsLabel: '${g.name} abmelden'),
              ),
            ),
          ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _beschaeftigt ? null : () => _dieses(widget.netz.ueberallAbmelden, ueberall: true),
          child: const Text('Überall abmelden'),
        ),
      ],
    ]);
  }

  /// Der Server merkt sich die Zeit nur etwa stündlich.
  String _zuletzt(AngemeldetesGeraet g) {
    final d = widget.dienst.jetzt.difference(g.zuletzt);
    return d.inHours < 2 ? 'vor Kurzem' : vorWieLange(d);
  }
}
