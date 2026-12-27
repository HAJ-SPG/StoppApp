import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../abgleich/abgleich_dienst.dart';
import '../abgleich/abgleicher.dart';
import '../domain/domain.dart';
import '../plattform/umgebung.dart';
import '../state/providers.dart';
import 'einstellungen_screen.dart';
import 'gemeinsam.dart';
import 'theme.dart';

/// Leiste über allen Tabs, wenn etwas Aufmerksamkeit braucht: Speichern
/// fehlgeschlagen, Browser speichert nichts, neue Fassung bereit.
class MitHinweisleiste extends ConsumerWidget {
  const MitHinweisleiste({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final web = ref.watch(webUmgebungProvider);
    if (web == null) return _aufbau(context, _streifen(context, ref, web, false));
    return ListenableBuilder(
      listenable: Listenable.merge([web.neueVersion, ref.watch(abgleichHinweiseProvider)]),
      builder: (context, _) => _aufbau(context, _streifen(context, ref, web, web.neueVersion.value)),
    );
  }

  /// Unter dem Streifen ist der obere Rand schon verbraucht.
  Widget _aufbau(BuildContext context, Widget? streifen) => Column(children: [
        streifen ?? const SizedBox.shrink(),
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: streifen != null, child: child)),
      ]);

  Widget? _streifen(BuildContext context, WidgetRef ref, WebUmgebung? web, bool neueVersion) {
    final f = context.farben;
    final dienst = ref.watch(dienstProvider);
    if (ref.watch(speicherFehlerProvider)) {
      return _Streifen(
        text: 'Die letzte Änderung ist noch nicht gespeichert.',
        knopf: 'Erneut speichern',
        onTap: dienst.erneutSpeichern,
        farbe: f.stopLeise,
      );
    }
    if (!ref.watch(datenDauerhaftProvider)) {
      return _Streifen(
        text: 'Dieser Browser speichert nichts dauerhaft (z. B. privates Fenster). '
            'Beim Schließen gehen die Messungen verloren.',
        farbe: f.bandLeise,
      );
    }
    final gekuerzt = ref.watch(abgleichHinweiseProvider);
    if (gekuerzt.value.isNotEmpty) {
      return _Streifen(
        text: gekuerzt.value.length <= 2
            ? gekuerzt.value.join(' ')
            : 'Beim Abgleich wurden ${gekuerzt.value.length} Messungen angepasst, damit sie zusammenpassen. '
                'Zuletzt: ${gekuerzt.value.last}',
        knopf: 'Verstanden',
        onTap: () => gekuerzt.value = const [],
        farbe: f.bandLeise,
      );
    }
    if (web != null && ref.watch(abgleichZustandProvider.select((z) => z.problem == AbgleichProblem.anmelden))) {
      return _Streifen(
        text: 'Zum Abgleichen bitte wieder anmelden. Hier geht alles weiter wie gewohnt.',
        knopf: 'Anmelden',
        onTap: () => anmelden(context, dienst, ref.read(abgleichProvider), web),
        farbe: f.bandLeise,
      );
    }
    // Ohne diesen Hinweis merkte man nicht, dass nie etwas ankommt.
    if (web != null && ref.watch(abgleichZustandProvider.select((z) => z.problem == AbgleichProblem.anderesKonto))) {
      return _Streifen(
        text: 'Kein Abgleich: Die Daten hier gehören zu einem anderen Zugangscode.',
        knopf: 'Ansehen',
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EinstellungenScreen())),
        farbe: f.bandLeise,
      );
    }
    if (web == null || !neueVersion) return null;
    return _Streifen(
      text: 'Eine neue Version ist bereit. Eine laufende Messung läuft weiter.',
      knopf: 'Neu laden',
      onTap: () => neueVersionLaden(dienst, web),
      farbe: f.bandLeise,
    );
  }
}

/// Erst fertig schreiben, dann neu laden. Lässt sich nicht speichern, bleibt
/// die App offen, sonst wäre die Änderung weg.
Future<void> neueVersionLaden(StoppDienst dienst, WebUmgebung web) async {
  await dienst.gespeichert;
  if (!dienst.allesGespeichert) await dienst.erneutSpeichern();
  if (!dienst.allesGespeichert) return;
  web.neueVersionLaden();
}

/// Verlässt die App erst, wenn alles gespeichert und der Server erreichbar ist.
/// Ohne Netz zeigte die installierte App sonst nur eine Fehlerseite ohne Zurück.
Future<void> anmelden(BuildContext context, StoppDienst dienst, AbgleichDienst? abgleich, WebUmgebung web) async {
  await abgleich?.kurzWarten();
  final zustand = abgleich?.zustand;
  if (zustand == null || (!zustand.laeuft && zustand.problem == null)) return;
  if (zustand.laeuft || zustand.problem != AbgleichProblem.anmelden) {
    if (context.mounted) fehlerZeigen(context, 'Die Anmeldung ist gerade nicht erreichbar. Prüfe die Verbindung.');
    return;
  }
  await dienst.gespeichert;
  if (!dienst.allesGespeichert) await dienst.erneutSpeichern();
  if (dienst.allesGespeichert) web.anmelden();
}

class _Streifen extends StatelessWidget {
  const _Streifen({required this.text, required this.farbe, this.knopf, this.onTap});
  final String text;
  final Color farbe;
  final String? knopf;
  final FutureOr<void> Function()? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        liveRegion: true,
        child: Material(
          color: farbe,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: TextUndKnopf(
                  text: Text(text, style: TextStyle(color: context.farben.ink, fontSize: 14)),
                  knopf: knopf == null ? null : WarteKnopf(
                    // Sonst übernähme der nächste Hinweis den Zustand des vorigen.
                    key: ValueKey(knopf),
                    aufgabe: onTap!,
                    knopf: (los) => TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor: context.farben.ink,
                          disabledForegroundColor: context.farben.ink,
                          minimumSize: const Size(48, 48)),
                      onPressed: los,
                      child: Text(los == null ? 'Moment …' : knopf!),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
