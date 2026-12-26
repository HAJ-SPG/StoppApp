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
String abgleichText(AbgleichZustand z, {required bool offen, required DateTime jetzt, String? konto}) {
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
      'Die Daten auf diesem Gerät gehören zu ${konto ?? 'einem anderen Konto'}, angemeldet ist jemand anderes. '
          'Damit sich nichts vermischt, wird nicht abgeglichen.',
    AbgleichProblem.spaeter => 'Der Server hat seine Grenze für heute erreicht, es geht von selbst weiter.$nachtrag$stand',
    AbgleichProblem.veraltet => 'Für den Abgleich ist eine neue Version der App nötig. Lade die App neu.$nachtrag',
    AbgleichProblem.speicher => 'Die letzte Änderung ist noch nicht gespeichert, deshalb wartet der Abgleich.',
    AbgleichProblem.fehler => 'Der Abgleich hat nicht geklappt, er wird wiederholt.$nachtrag$stand',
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
    final konto = ref.watch(datenProvider).abgleich?.konto;
    ref.watch(minutenProvider);
    final dienst = ref.watch(dienstProvider);
    final f = context.farben;
    final abweichung = z.uhrAbweichung;
    return Abschnitt(
      titel: 'Abgleich',
      text: 'Deine Daten sind auf allen Geräten gleich, auf denen du angemeldet bist.'
          '${konto == null ? '' : '\nAngemeldet als $konto'}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
          liveRegion: true,
          child: Text(
            z.laeuft && z.zuletzt != null && z.problem == null
                ? 'Wird abgeglichen …'
                : abgleichText(z, offen: abgleich.offeneAenderungen, jetzt: dienst.jetzt, konto: konto),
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
            FilledButton(onPressed: () => anmelden(dienst, web), child: const Text('Anmelden'))
          else
            OutlinedButton(onPressed: z.laeuft ? null : abgleich.jetzt, child: const Text('Jetzt abgleichen')),
          if (z.problem == AbgleichProblem.anderesKonto)
            OutlinedButton(
              onPressed: () => _entfernen(context, abgleich, dienst),
              child: const Text('Daten hier entfernen'),
            ),
        ]),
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
          : 'Alles ist übertragen. Beim bisherigen Konto bleiben die Daten erhalten.',
      knopf: offen ? 'Trotzdem entfernen' : 'Entfernen',
      gefaehrlich: true,
    );
    if (!ja) return;
    dienst.geraetLeeren();
    await dienst.gespeichert;
    await abgleich.jetzt();
  }
}
