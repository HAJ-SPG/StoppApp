import 'package:flutter/material.dart';

const schriftUeberschrift = 'Bricolage Grotesque';
const schriftText = 'Atkinson Hyperlegible';
const schriftZahl = 'IBM Plex Mono';

/// Ab dieser Breite stehen Navigation und Zusatzspalte seitlich.
const breitAb = 840.0;

/// Farb-Tokens der Gestaltung „Maßband“ (docs/design.md).
@immutable
class StoppFarben extends ThemeExtension<StoppFarben> {
  const StoppFarben({
    required this.paper,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.band,
    required this.aufBand,
    required this.bandLeise,
    required this.stop,
    required this.aufStop,
    required this.stopLeise,
    required this.aufKette,
    required this.ketten,
    required this.kettenHell,
  });

  /// Grund, Felder und Sheets, Text und Kanten, Nebentext, feine Linien.
  final Color paper, surface, ink, muted, line;

  /// Gelbes Band: bereit, gemessen, Hauptaktion.
  final Color band, aufBand, bandLeise;

  /// Läuft, Stopp, Löschen.
  final Color stop, aufStop, stopLeise;

  /// Schrift auf einer kräftigen Kettenfarbe.
  final Color aufKette;

  /// Kettenfarben Blau, Ocker, Violett, Grün, Beere, Schiefer.
  final List<Color> ketten;

  /// Helle Varianten für „aus der Wochenregel“.
  final List<Color> kettenHell;

  Color kette(int farbe) => ketten[farbe.clamp(0, 5)];
  Color ketteHell(int farbe) => kettenHell[farbe.clamp(0, 5)];

  static const hell = StoppFarben(
    paper: Color(0xFFE4E9ED),
    surface: Color(0xFFF6F8F9),
    ink: Color(0xFF11151C),
    muted: Color(0xFF4E5966),
    line: Color(0xFFB4BEC8),
    band: Color(0xFFFFC71F),
    aufBand: Color(0xFF11151C),
    bandLeise: Color(0xFFFFE9A8),
    stop: Color(0xFFB92816),
    aufStop: Color(0xFFFFFFFF),
    stopLeise: Color(0xFFF7D3CB),
    aufKette: Color(0xFFFFFFFF),
    ketten: [
      Color(0xFF2456A6),
      Color(0xFF935600),
      Color(0xFF74409A),
      Color(0xFF1B6E4C),
      Color(0xFFAE2F56),
      Color(0xFF47616B),
    ],
    kettenHell: [
      Color(0xFFC5D7F2),
      Color(0xFFF1D9AE),
      Color(0xFFE0CCED),
      Color(0xFFB9DFCC),
      Color(0xFFF2C6D3),
      Color(0xFFC6D4DA),
    ],
  );

  static const dunkel = StoppFarben(
    paper: Color(0xFF11151C),
    surface: Color(0xFF1A2029),
    ink: Color(0xFFF0F3F5),
    muted: Color(0xFFA3AEBA),
    line: Color(0xFF3A4552),
    band: Color(0xFFFFC71F),
    aufBand: Color(0xFF11151C),
    bandLeise: Color(0xFF453912),
    stop: Color(0xFFFF6B52),
    aufStop: Color(0xFF11151C),
    stopLeise: Color(0xFF4A211B),
    aufKette: Color(0xFF11151C),
    ketten: [
      Color(0xFF7FAEF0),
      Color(0xFFE5AA4E),
      Color(0xFFC696E2),
      Color(0xFF55C795),
      Color(0xFFF088A4),
      Color(0xFF9CBAC3),
    ],
    kettenHell: [
      Color(0xFF223756),
      Color(0xFF4A3616),
      Color(0xFF3F2B4A),
      Color(0xFF1B4433),
      Color(0xFF502433),
      Color(0xFF2B3B41),
    ],
  );

  @override
  StoppFarben copyWith() => this;

  @override
  StoppFarben lerp(ThemeExtension<StoppFarben>? other, double t) =>
      other is StoppFarben && t >= 0.5 ? other : this;
}

const kettenFarbNamen = ['Blau', 'Ocker', 'Violett', 'Grün', 'Beere', 'Schiefer'];

extension StoppKontext on BuildContext {
  StoppFarben get farben => Theme.of(this).extension<StoppFarben>()!;
  /// Stark vergrößerte Schrift: Dann stehen Dinge untereinander statt nebeneinander.
  bool get grosseSchrift => MediaQuery.textScalerOf(this).scale(16) > 22;

  /// Handy im Querformat oder ein flaches Fenster.
  bool get flach => MediaQuery.sizeOf(this).height < 480;
  bool get ruhig => MediaQuery.disableAnimationsOf(this);
}

/// Die Form des Gehäuses: rund, unten rechts eckig.
BorderRadius gehaeuse(double r) => BorderRadius.only(
      topLeft: Radius.circular(r),
      topRight: Radius.circular(r),
      bottomLeft: Radius.circular(r),
      bottomRight: const Radius.circular(2),
    );

/// Schmale, fette Überschrift. [breite] 75 (schmal) bis 100.
TextStyle ueberschrift(double groesse, {FontWeight gewicht = FontWeight.w800, double breite = 82, Color? farbe}) =>
    TextStyle(
      fontFamily: schriftUeberschrift,
      fontSize: groesse,
      fontWeight: gewicht,
      fontVariations: [
        FontVariation('wght', gewicht.value.toDouble()),
        FontVariation('wdth', breite),
        FontVariation('opsz', groesse.clamp(12, 96)),
      ],
      fontFeatures: const [FontFeature.tabularFigures()],
      height: 1.05,
      letterSpacing: groesse >= 32 ? -0.5 : 0,
      color: farbe,
    );

TextStyle zahl(double groesse, {FontWeight gewicht = FontWeight.w500, Color? farbe}) => TextStyle(
      fontFamily: schriftZahl,
      fontSize: groesse,
      fontWeight: gewicht,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: farbe,
    );

ThemeData stoppTheme(Brightness helligkeit) {
  final f = helligkeit == Brightness.dark ? StoppFarben.dunkel : StoppFarben.hell;
  final schema = ColorScheme.fromSeed(seedColor: f.band, brightness: helligkeit).copyWith(
    primary: f.ink,
    onPrimary: f.paper,
    primaryContainer: f.band,
    onPrimaryContainer: f.aufBand,
    secondary: f.ink,
    onSecondary: f.paper,
    secondaryContainer: f.band,
    onSecondaryContainer: f.aufBand,
    tertiaryContainer: f.band,
    onTertiaryContainer: f.aufBand,
    error: f.stop,
    onError: f.aufStop,
    surface: f.paper,
    onSurface: f.ink,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: f.surface,
    surfaceContainerLow: f.surface,
    surfaceContainer: f.surface,
    surfaceContainerHigh: f.surface,
    surfaceContainerHighest: f.surface,
    outline: f.muted,
    outlineVariant: f.line,
    onSurfaceVariant: f.muted,
  );
  final knopfForm = RoundedRectangleBorder(borderRadius: gehaeuse(24));
  const knopfText = TextStyle(fontFamily: schriftText, fontWeight: FontWeight.w700, fontSize: 16);

  // Sichtbarer Fokus für Tastatur: kräftige Kante in Textfarbe.
  WidgetStateProperty<BorderSide?> kante(BorderSide sonst) => WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.focused) ? BorderSide(color: f.ink, width: 3.5) : sonst);

  final basis = ThemeData(
    colorScheme: schema,
    brightness: helligkeit,
    fontFamily: schriftText,
    scaffoldBackgroundColor: f.paper,
    useMaterial3: true,
    splashFactory: InkRipple.splashFactory,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    focusColor: f.ink.withValues(alpha: helligkeit == Brightness.dark ? 0.35 : 0.47),
    hoverColor: f.ink.withValues(alpha: 0.06),
    extensions: [f],
  );
  return basis.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: f.paper,
      foregroundColor: f.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: ueberschrift(26, farbe: f.ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: f.surface,
      modalBarrierColor: const Color(0x99080B10),
      constraints: const BoxConstraints(maxWidth: 560),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.only(topLeft: Radius.circular(36)),
        side: BorderSide(color: f.ink, width: 2),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: f.surface,
      shape: RoundedRectangleBorder(borderRadius: gehaeuse(28), side: BorderSide(color: f.ink, width: 2)),
      titleTextStyle: ueberschrift(26, farbe: f.ink),
      contentTextStyle: TextStyle(fontFamily: schriftText, fontSize: 16, height: 1.4, color: f.ink),
    ),
    datePickerTheme: DatePickerThemeData(rangeSelectionBackgroundColor: f.bandLeise),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: f.surface,
      shape: RoundedRectangleBorder(borderRadius: gehaeuse(28), side: BorderSide(color: f.ink, width: 2)),
      dialBackgroundColor: f.paper,
      dialHandColor: f.stop,
      dialTextColor: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? f.aufStop : f.ink),
      hourMinuteShape: RoundedRectangleBorder(borderRadius: gehaeuse(16), side: BorderSide(color: f.ink, width: 1.5)),
      hourMinuteColor: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? f.band : f.paper),
      hourMinuteTextColor: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? f.aufBand : f.ink),
    ),
    dividerTheme: DividerThemeData(color: f.line, space: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: f.ink,
      contentTextStyle: TextStyle(fontFamily: schriftText, fontSize: 15, color: f.paper),
      actionTextColor: helligkeit == Brightness.dark ? const Color(0xFF7A3B00) : f.band,
      shape: RoundedRectangleBorder(borderRadius: gehaeuse(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? f.line : f.band),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? f.muted : f.aufBand),
        overlayColor: WidgetStatePropertyAll(f.aufBand.withValues(alpha: 0.1)),
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 22, vertical: 12)),
        shape: WidgetStatePropertyAll(knopfForm),
        side: kante(BorderSide(color: f.ink, width: 2)),
        textStyle: const WidgetStatePropertyAll(knopfText),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? f.muted.withValues(alpha: 0.55) : f.ink),
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
        shape: WidgetStatePropertyAll(knopfForm),
        side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled)
            ? BorderSide(color: f.line, width: 1.5)
            : BorderSide(color: f.ink, width: s.contains(WidgetState.focused) ? 3.5 : 1.5)),
        textStyle: const WidgetStatePropertyAll(knopfText),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? f.muted.withValues(alpha: 0.55) : f.ink),
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
        shape: WidgetStatePropertyAll(knopfForm),
        side: kante(BorderSide.none),
        textStyle: const WidgetStatePropertyAll(knopfText),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? f.line : f.ink),
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        shape: WidgetStatePropertyAll(knopfForm),
        side: kante(BorderSide.none),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: f.paper,
      hintStyle: TextStyle(color: f.muted),
      labelStyle: TextStyle(color: f.muted),
      floatingLabelStyle: TextStyle(color: f.ink),
      enabledBorder: OutlineInputBorder(borderRadius: gehaeuse(20), borderSide: BorderSide(color: f.muted, width: 1.5)),
      focusedBorder: OutlineInputBorder(borderRadius: gehaeuse(20), borderSide: BorderSide(color: f.ink, width: 3)),
      errorStyle: TextStyle(color: f.stop),
      errorBorder: OutlineInputBorder(borderRadius: gehaeuse(20), borderSide: BorderSide(color: f.stop, width: 1.5)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: gehaeuse(20), borderSide: BorderSide(color: f.stop, width: 3)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: f.ink,
      textColor: f.ink,
      minTileHeight: 56,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      subtitleTextStyle: TextStyle(fontFamily: schriftText, fontSize: 14, color: f.muted),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: f.surface,
      shape: RoundedRectangleBorder(borderRadius: gehaeuse(20), side: BorderSide(color: f.ink, width: 2)),
      textStyle: TextStyle(fontFamily: schriftText, fontSize: 16, color: f.ink),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: f.ink, borderRadius: gehaeuse(10)),
      textStyle: TextStyle(fontFamily: schriftText, fontSize: 13, color: f.paper),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: f.ink,
      selectionColor: f.band.withValues(alpha: 0.5),
      selectionHandleColor: f.ink,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: f.ink),
  );
}
