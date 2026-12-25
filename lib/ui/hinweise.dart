import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../plattform/umgebung.dart';
import '../state/providers.dart';
import 'theme.dart';

/// Leiste über allen Tabs, wenn etwas Aufmerksamkeit braucht: Speichern
/// fehlgeschlagen, Browser speichert nichts, neue Fassung bereit.
class Hinweisleiste extends ConsumerWidget {
  const Hinweisleiste({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = context.farben;
    final dienst = ref.watch(dienstProvider);
    final web = ref.watch(webUmgebungProvider);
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
    if (web == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: web.neueVersion,
      builder: (context, neu, _) => neu
          ? _Streifen(
              text: 'Eine neue Version ist bereit. Eine laufende Messung läuft weiter.',
              knopf: 'Neu laden',
              onTap: () => neueVersionLaden(dienst.gespeichert, web),
              farbe: f.bandLeise,
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Erst fertig schreiben, dann neu laden.
Future<void> neueVersionLaden(Future<void> gespeichert, WebUmgebung web) async {
  await gespeichert;
  web.neueVersionLaden();
}

class _Streifen extends StatelessWidget {
  const _Streifen({required this.text, required this.farbe, this.knopf, this.onTap});
  final String text;
  final Color farbe;
  final String? knopf;
  final VoidCallback? onTap;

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
                child: Row(children: [
                  Expanded(child: Text(text, style: TextStyle(color: context.farben.ink, fontSize: 14))),
                  if (knopf != null)
                    TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor: context.farben.ink, minimumSize: const Size(48, 48)),
                      onPressed: onTap,
                      child: Text(knopf!),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
}
