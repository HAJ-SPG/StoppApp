import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../aussen/aussen.dart';
import '../state/providers.dart';
import 'band.dart';
import 'gemeinsam.dart' show KlickPause;
import 'heute/heute_aktionen.dart';
import 'heute/heute_screen.dart';
import 'kalender/kalender_screen.dart';
import 'ketten/ketten_screen.dart';
import 'statistik/statistik_screen.dart';
import 'hinweise.dart';
import 'theme.dart';

class StoppApp extends StatelessWidget {
  const StoppApp({super.key});

  /// Eine gehaltene Eingabe- oder Leertaste drückt einen Knopf nur einmal, sonst
  /// startete und stoppte der große Knopf im Wechsel.
  static final _tasten = {
    for (final MapEntry(:key, :value) in WidgetsApp.defaultShortcuts.entries)
      if (key is SingleActivator &&
          const [LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter, LogicalKeyboardKey.space]
              .contains(key.trigger))
        SingleActivator(key.trigger, includeRepeats: false): value
      else
        key: value,
  };

  @override
  Widget build(BuildContext context) => MaterialApp(
        shortcuts: _tasten,
        title: 'StoppApp',
        debugShowCheckedModeBanner: false,
        theme: stoppTheme(Brightness.light),
        darkTheme: stoppTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        locale: const Locale('de', 'AT'),
        supportedLocales: const [Locale('de', 'AT'), Locale('de')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        navigatorObservers: [KlickPause.beobachter()],
        builder: (context, child) => _SichereRaender(child: KlickPause(child: child!)),
        home: const Hauptnavigation(),
      );
}

/// Reicht im Browser die Ränder für Kerbe und Home-Anzeige an [SafeArea] weiter.
class _SichereRaender extends ConsumerWidget {
  const _SichereRaender({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final web = ref.watch(webUmgebungProvider);
    if (web == null) return child;
    return ValueListenableBuilder(
      valueListenable: web.sichereRaender,
      child: child,
      builder: (context, r, child) {
        final mq = MediaQuery.of(context);
        EdgeInsets max(EdgeInsets a) => EdgeInsets.fromLTRB(math.max(a.left, r.left), math.max(a.top, r.top),
            math.max(a.right, r.right), math.max(a.bottom, r.bottom));
        return MediaQuery(
          data: mq.copyWith(
            viewPadding: max(mq.viewPadding),
            // Bei offener Tastatur liegt die Home-Anzeige darunter.
            padding: max(mq.padding).copyWith(bottom: mq.viewInsets.bottom > 0 ? mq.padding.bottom : null),
          ),
          child: child!,
        );
      },
    );
  }
}

/// Tab-Leiste: Heute, Kalender, Statistik, Ketten.
class Hauptnavigation extends ConsumerStatefulWidget {
  const Hauptnavigation({super.key});
  @override
  ConsumerState<Hauptnavigation> createState() => _HauptnavigationState();
}

class _HauptnavigationState extends ConsumerState<Hauptnavigation> with WidgetsBindingObserver {
  int _tab = 0;

  /// Hält den Zustand der Tabs, wenn sich der Aufbau mit der Fensterbreite ändert.
  final _tabs = GlobalKey();
  StreamSubscription<AussenZiel?>? _widgetTipp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      ref.read(dienstProvider).tagesSicherstellen();
      try {
        _zielOeffnen(await Aussen.startZiel());
        _widgetTipp = Aussen.ziele.listen(_zielOeffnen);
      } catch (_) {
        // Keine Widget-Unterstützung (z. B. in Tests).
      }
    });
  }

  @override
  void dispose() {
    _widgetTipp?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Ein Tipp im Widget öffnet die App an der passenden Stelle.
  Future<void> _zielOeffnen(AussenZiel? ziel) async {
    if (ziel == null || !mounted) return;
    // Vom vorigen Tipp noch offen: ersetzen statt stapeln.
    if (_zielOffen > 0) Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _tab = 0);
    _zielOffen++;
    try {
      await switch (ziel) {
        AussenZiel.ketteWaehlen => ketteFuerHeuteWaehlen(context, ref),
        AussenZiel.einschieben => einschieben(context, ref),
      };
    } finally {
      _zielOffen--;
    }
  }

  /// So viele Abläufe aus dem Widget sind gerade offen.
  int _zielOffen = 0;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) Aussen.abmelden();
    if (state == AppLifecycleState.resumed) {
      final dienst = ref.read(dienstProvider);
      dienst.tagesSicherstellen();
      ref.invalidate(heuteProvider);
      Aussen.fortsetzen(dienst);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Der Tageswechsel gilt auch, wenn „Heute“ gerade verdeckt ist.
    ref.listen(minutenProvider, (_, _) {});
    final seitlich = MediaQuery.sizeOf(context).width >= breitAb;
    // Eigene Gruppen: Sonst springt die Tab-Taste zwischen Zeilen am unteren
    // Rand und der Navigation hin und her.
    final navigation = FocusTraversalGroup(child: SkalenNavigation(
      ziele: const ['Heute', 'Kalender', 'Statistik', 'Ketten'],
      gewaehlt: _tab,
      seitlich: seitlich,
      onWahl: (i) => setState(() => _tab = i),
    ));
    final inhalt = _OhneRand(
      seitlich: seitlich,
      child: IndexedStack(
        key: _tabs,
        index: _tab,
        children: [
          // Verdeckte Tabs zeichnen nicht weiter.
          for (final (i, seite)
              in const [HeuteScreen(), KalenderScreen(), StatistikScreen(), KettenScreen()].indexed)
            TickerMode(
              enabled: i == _tab,
              // Ein offener Tooltip bliebe sonst über dem nächsten Tab stehen.
              child: TooltipVisibility(visible: i == _tab, child: FocusTraversalGroup(child: seite)),
            ),
        ],
      ),
    );
    return Scaffold(
      body: MitHinweisleiste(
        child: seitlich ? Row(children: [navigation, Expanded(child: inhalt)]) : inhalt,
      ),
      bottomNavigationBar: seitlich ? null : navigation,
    );
  }
}

/// Den Rand neben bzw. unter dem Inhalt nimmt schon die Navigation ein.
class _OhneRand extends StatelessWidget {
  const _OhneRand({required this.seitlich, required this.child});
  final bool seitlich;
  final Widget child;
  @override
  Widget build(BuildContext context) => MediaQuery.removePadding(
      context: context, removeLeft: seitlich, removeBottom: !seitlich, child: child);
}
