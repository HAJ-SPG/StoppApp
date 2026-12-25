import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/domain.dart';
import '../plattform/umgebung.dart';
import '../state/providers.dart';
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
    return ValueListenableBuilder(
      valueListenable: web.neueVersion,
      builder: (context, neu, _) => _aufbau(context, _streifen(context, ref, web, neu)),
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
                child: TextUndKnopf(
                  text: Text(text, style: TextStyle(color: context.farben.ink, fontSize: 14)),
                  knopf: knopf == null ? null : TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor: context.farben.ink, minimumSize: const Size(48, 48)),
                      onPressed: onTap,
                      child: Text(knopf!),
                    ),
                ),
              ),
            ),
          ),
        ),
      );
}
