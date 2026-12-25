import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../plattform/umgebung.dart';
import '../state/providers.dart';
import 'gemeinsam.dart';
import 'hinweise.dart';
import 'theme.dart';

final _versionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return '${info.version} (${info.buildNumber})';
});

String uhrzeitAusMinutenNachMitternacht(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

class EinstellungenScreen extends ConsumerWidget {
  const EinstellungenScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daten = ref.watch(datenProvider);
    final version = ref.watch(_versionProvider);
    final web = ref.watch(webUmgebungProvider);
    final f = context.farben;
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(children: [
              ListTile(
                title: const Text('Tageswechsel', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Ein Tag läuft vom Tageswechsel bis zum nächsten. '
                    'Eine Änderung gilt ab sofort für neue Messungen; bestehende behalten ihren Tag.'),
                trailing: DropdownButton<int>(
                  value: daten.tageswechsel,
                  underline: const SizedBox(),
                  style: zahl(16, farbe: f.ink),
                  items: [
                    for (var m = 0; m <= 360; m += 15)
                      DropdownMenuItem(value: m, child: Text(uhrzeitAusMinutenNachMitternacht(m))),
                  ],
                  onChanged: (m) {
                    if (m == null) return;
                    final dienst = ref.read(dienstProvider);
                    aktion(context, dienst, () => dienst.tageswechselSetzen(m),
                        meldung: 'Tageswechsel ${uhrzeitAusMinutenNachMitternacht(m)}');
                  },
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          if (web != null) AppInstallieren(web: web),
          Card(
            child: ListTile(
              title: const Text('Info', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('StoppApp · Version ${version.value ?? '…'}'),
            ),
          ),
          if (web != null)
            ValueListenableBuilder(
              valueListenable: web.neueVersion,
              builder: (context, neu, _) => neu
                  ? Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: FilledButton(
                        onPressed: () => neueVersionLaden(ref.read(dienstProvider).gespeichert, web),
                        child: const Text('Neue Version laden'),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}

/// Bereich „App installieren“: Knopf, wo der Browser ihn anbietet, sonst eine
/// kurze Anleitung. In der installierten App unsichtbar.
class AppInstallieren extends StatelessWidget {
  const AppInstallieren({super.key, required this.web});
  final WebUmgebung web;

  static String? anleitung(InstallWeg weg) => switch (weg) {
        InstallWeg.installiert => null,
        InstallWeg.knopf => 'Eigenes Symbol, eigenes Fenster, funktioniert ohne Internet.',
        InstallWeg.iphone => 'In Safari auf „Teilen“ tippen, dann „Zum Home-Bildschirm“ wählen. '
            'Die installierte App hat ihren eigenen Speicher: Am besten zuerst installieren, dann messen.',
        InstallWeg.macSafari => 'In der Menüleiste „Ablage“ öffnen und „Zum Dock hinzufügen“ wählen.',
        InstallWeg.androidMenue => 'Das Menü des Browsers öffnen und „App installieren“ oder '
            '„Zum Startbildschirm hinzufügen“ wählen.',
        InstallWeg.rechner => 'Diese Seite in Chrome oder Edge öffnen und in der Adresszeile auf '
            'das Installationssymbol klicken.',
      };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: web.installWeg,
        builder: (context, weg, _) {
          final text = anleitung(weg);
          if (text == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('App installieren', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(text, style: TextStyle(color: context.farben.muted)),
                  if (weg == InstallWeg.knopf) ...[
                    const SizedBox(height: 12),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: web.installieren,
                      child: const Text('Installieren'),
                    ),
                  ],
                ]),
              ),
            ),
          );
        },
      );
}
