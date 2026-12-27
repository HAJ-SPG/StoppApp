import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../plattform/umgebung.dart';
import '../state/providers.dart';
import 'abgleich_bereich.dart';
import 'band.dart';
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
      body: SafeArea(
        top: false,
        child: SeitenListe(
          kopf: const [Skala(), SizedBox(height: 20)],
          inhalt: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Abschnitt(
              titel: 'Tageswechsel',
              text: 'Ein Tag läuft vom Tageswechsel bis zum nächsten. '
                  'Eine Änderung gilt ab sofort für neue Messungen; bestehende behalten ihren Tag.',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(border: Border.all(color: f.ink, width: 2), borderRadius: gehaeuse(24)),
                child: DropdownButton<int>(
                  value: daten.tageswechsel,
                  underline: const SizedBox(),
                  itemHeight: null,
                  style: ueberschrift(30, farbe: f.ink),
                  items: [
                    for (var m = 0; m <= 360; m += 15)
                      DropdownMenuItem(
                          value: m,
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(uhrzeitAusMinutenNachMitternacht(m)))),
                  ],
                  onChanged: (m) {
                    if (m == null) return;
                    final dienst = ref.read(dienstProvider);
                    aktion(context, dienst, () => dienst.tageswechselSetzen(m),
                        meldung: 'Tageswechsel ${uhrzeitAusMinutenNachMitternacht(m)}');
                  },
                ),
              ),
            ),
            const AbgleichBereich(),
            if (web != null) AppInstallieren(web: web),
            Abschnitt(titel: 'Info', text: 'StoppApp · Version ${version.value ?? '…'}'),
            if (web != null)
              ValueListenableBuilder(
                valueListenable: web.neueVersion,
                builder: (context, neu, _) => neu
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton(
                          onPressed: () => neueVersionLaden(ref.read(dienstProvider), web),
                          child: const Text('Neue Version laden'),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
          ]),
        ),
      ),
    );
  }
}

class Abschnitt extends StatelessWidget {
  const Abschnitt({super.key, required this.titel, required this.text, this.child});
  final String titel;
  final String text;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AbschnittTitel(titel),
          const SizedBox(height: 6),
          Text(text, style: TextStyle(color: context.farben.muted, fontSize: 16, height: 1.4)),
          if (child != null) ...[const SizedBox(height: 14), child!],
        ]),
      );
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
        InstallWeg.macSafari => 'In der Menüleiste „Ablage“ öffnen und „Zum Dock hinzufügen“ wählen. '
            'Die installierte App hat ihren eigenen Speicher: Am besten zuerst installieren, dann messen.',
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
          return Abschnitt(
            titel: 'App installieren',
            text: text,
            child: weg == InstallWeg.knopf
                ? FilledButton(onPressed: web.installieren, child: const Text('Installieren'))
                : null,
          );
        },
      );
}
