import 'package:flutter/material.dart';

/// Colori per ruolo di «Il Tabellone»: due temi (luce e notte) con gli stessi
/// ruoli. I valori vengono da tokens.json del pacchetto di design.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceSunken,
    required this.surfaceOverlay,
    required this.onSurface,
    required this.onSurfaceMuted,
    required this.onSurfaceFaint,
    required this.outline,
    required this.outlineVariant,
    required this.primary,
    required this.onPrimary,
    required this.primaryPressed,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.onPrimaryContainerMuted,
    required this.price,
    required this.onPrice,
    required this.priceContainer,
    required this.onPriceContainer,
    required this.success,
    required this.warning,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.info,
    required this.heroSurface,
    required this.onHero,
    required this.onHeroMuted,
    required this.heroOutline,
    required this.heroPrice,
    required this.heroAction,
    required this.heroActionPressed,
    required this.focusRing,
    required this.scrim,
  });

  final Color surface;
  final Color surfaceRaised;
  final Color surfaceSunken;
  final Color surfaceOverlay;
  final Color onSurface;
  final Color onSurfaceMuted;
  final Color onSurfaceFaint;
  final Color outline;
  final Color outlineVariant;
  final Color primary;
  final Color onPrimary;
  final Color primaryPressed;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color onPrimaryContainerMuted;
  final Color price;
  final Color onPrice;
  final Color priceContainer;
  final Color onPriceContainer;
  final Color success;
  final Color warning;
  final Color error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color info;
  final Color heroSurface;
  final Color onHero;
  final Color onHeroMuted;
  final Color heroOutline;
  final Color heroPrice;
  final Color heroAction;
  final Color heroActionPressed;
  final Color focusRing;
  final Color scrim;

  static const light = AppColors(
    surface: Color(0xFFF3F7F6),
    surfaceRaised: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFE6EEED),
    surfaceOverlay: Color(0xFFFFFFFF),
    onSurface: Color(0xFF0B1B2B),
    onSurfaceMuted: Color(0xFF40606F),
    onSurfaceFaint: Color(0xFF506D7C),
    outline: Color(0xFF6C8897),
    outlineVariant: Color(0xFFD3E0DF),
    primary: Color(0xFF0A7A6E),
    onPrimary: Color(0xFFFFFFFF),
    primaryPressed: Color(0xFF075E55),
    primaryContainer: Color(0xFFC4EDE6),
    onPrimaryContainer: Color(0xFF03302B),
    onPrimaryContainerMuted: Color(0xFF285B54),
    price: Color(0xFF8A5300),
    onPrice: Color(0xFFFFFFFF),
    priceContainer: Color(0xFFFBE4BE),
    onPriceContainer: Color(0xFF3A2300),
    success: Color(0xFF196B41),
    warning: Color(0xFF7A5200),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF410E0B),
    info: Color(0xFF1F5FA8),
    heroSurface: Color(0xFF0B1B2B),
    onHero: Color(0xFFF2F7F8),
    onHeroMuted: Color(0xFFA9BFCE),
    heroOutline: Color(0xFF3F5B70),
    heroPrice: Color(0xFFF2B65A),
    heroAction: Color(0xFF63D6C4),
    heroActionPressed: Color(0xFF3FC4B1),
    focusRing: Color(0xFF0A7A6E),
    scrim: Color(0xFF04101A),
  );

  static const dark = AppColors(
    surface: Color(0xFF0B1B2B),
    surfaceRaised: Color(0xFF12293D),
    surfaceSunken: Color(0xFF07131F),
    surfaceOverlay: Color(0xFF16324A),
    onSurface: Color(0xFFF1F6F8),
    onSurfaceMuted: Color(0xFFA9BFCE),
    onSurfaceFaint: Color(0xFF8299AB),
    outline: Color(0xFF5B7C95),
    outlineVariant: Color(0xFF1C3549),
    primary: Color(0xFF2FB8A6),
    onPrimary: Color(0xFF04201D),
    primaryPressed: Color(0xFF27A091),
    primaryContainer: Color(0xFF0F3B39),
    onPrimaryContainer: Color(0xFFB7F2E8),
    onPrimaryContainerMuted: Color(0xFF8FCBC1),
    price: Color(0xFFF2B65A),
    onPrice: Color(0xFF2B1C00),
    priceContainer: Color(0xFF3A2A10),
    onPriceContainer: Color(0xFFFFDDA6),
    success: Color(0xFF7AD3A3),
    warning: Color(0xFFF5C26B),
    error: Color(0xFFFF9D93),
    onError: Color(0xFF3B0906),
    errorContainer: Color(0xFF4A1512),
    onErrorContainer: Color(0xFFFFDAD6),
    info: Color(0xFF9CC4FF),
    heroSurface: Color(0xFF12293D),
    onHero: Color(0xFFF1F6F8),
    onHeroMuted: Color(0xFFA9BFCE),
    heroOutline: Color(0xFF2A4358),
    heroPrice: Color(0xFFF2B65A),
    heroAction: Color(0xFF2FB8A6),
    heroActionPressed: Color(0xFF27A091),
    focusRing: Color(0xFF7FE0CF),
    scrim: Color(0xFF000000),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith({
    Color? surface,
    Color? surfaceRaised,
    Color? surfaceSunken,
    Color? surfaceOverlay,
    Color? onSurface,
    Color? onSurfaceMuted,
    Color? onSurfaceFaint,
    Color? outline,
    Color? outlineVariant,
    Color? primary,
    Color? onPrimary,
    Color? primaryPressed,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? onPrimaryContainerMuted,
    Color? price,
    Color? onPrice,
    Color? priceContainer,
    Color? onPriceContainer,
    Color? success,
    Color? warning,
    Color? error,
    Color? onError,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? info,
    Color? heroSurface,
    Color? onHero,
    Color? onHeroMuted,
    Color? heroOutline,
    Color? heroPrice,
    Color? heroAction,
    Color? heroActionPressed,
    Color? focusRing,
    Color? scrim,
  }) => AppColors(
    surface: surface ?? this.surface,
    surfaceRaised: surfaceRaised ?? this.surfaceRaised,
    surfaceSunken: surfaceSunken ?? this.surfaceSunken,
    surfaceOverlay: surfaceOverlay ?? this.surfaceOverlay,
    onSurface: onSurface ?? this.onSurface,
    onSurfaceMuted: onSurfaceMuted ?? this.onSurfaceMuted,
    onSurfaceFaint: onSurfaceFaint ?? this.onSurfaceFaint,
    outline: outline ?? this.outline,
    outlineVariant: outlineVariant ?? this.outlineVariant,
    primary: primary ?? this.primary,
    onPrimary: onPrimary ?? this.onPrimary,
    primaryPressed: primaryPressed ?? this.primaryPressed,
    primaryContainer: primaryContainer ?? this.primaryContainer,
    onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
    onPrimaryContainerMuted:
        onPrimaryContainerMuted ?? this.onPrimaryContainerMuted,
    price: price ?? this.price,
    onPrice: onPrice ?? this.onPrice,
    priceContainer: priceContainer ?? this.priceContainer,
    onPriceContainer: onPriceContainer ?? this.onPriceContainer,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    onError: onError ?? this.onError,
    errorContainer: errorContainer ?? this.errorContainer,
    onErrorContainer: onErrorContainer ?? this.onErrorContainer,
    info: info ?? this.info,
    heroSurface: heroSurface ?? this.heroSurface,
    onHero: onHero ?? this.onHero,
    onHeroMuted: onHeroMuted ?? this.onHeroMuted,
    heroOutline: heroOutline ?? this.heroOutline,
    heroPrice: heroPrice ?? this.heroPrice,
    heroAction: heroAction ?? this.heroAction,
    heroActionPressed: heroActionPressed ?? this.heroActionPressed,
    focusRing: focusRing ?? this.focusRing,
    scrim: scrim ?? this.scrim,
  );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      surface: mix(surface, other.surface),
      surfaceRaised: mix(surfaceRaised, other.surfaceRaised),
      surfaceSunken: mix(surfaceSunken, other.surfaceSunken),
      surfaceOverlay: mix(surfaceOverlay, other.surfaceOverlay),
      onSurface: mix(onSurface, other.onSurface),
      onSurfaceMuted: mix(onSurfaceMuted, other.onSurfaceMuted),
      onSurfaceFaint: mix(onSurfaceFaint, other.onSurfaceFaint),
      outline: mix(outline, other.outline),
      outlineVariant: mix(outlineVariant, other.outlineVariant),
      primary: mix(primary, other.primary),
      onPrimary: mix(onPrimary, other.onPrimary),
      primaryPressed: mix(primaryPressed, other.primaryPressed),
      primaryContainer: mix(primaryContainer, other.primaryContainer),
      onPrimaryContainer: mix(onPrimaryContainer, other.onPrimaryContainer),
      onPrimaryContainerMuted: mix(
        onPrimaryContainerMuted,
        other.onPrimaryContainerMuted,
      ),
      price: mix(price, other.price),
      onPrice: mix(onPrice, other.onPrice),
      priceContainer: mix(priceContainer, other.priceContainer),
      onPriceContainer: mix(onPriceContainer, other.onPriceContainer),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      error: mix(error, other.error),
      onError: mix(onError, other.onError),
      errorContainer: mix(errorContainer, other.errorContainer),
      onErrorContainer: mix(onErrorContainer, other.onErrorContainer),
      info: mix(info, other.info),
      heroSurface: mix(heroSurface, other.heroSurface),
      onHero: mix(onHero, other.onHero),
      onHeroMuted: mix(onHeroMuted, other.onHeroMuted),
      heroOutline: mix(heroOutline, other.heroOutline),
      heroPrice: mix(heroPrice, other.heroPrice),
      heroAction: mix(heroAction, other.heroAction),
      heroActionPressed: mix(heroActionPressed, other.heroActionPressed),
      focusRing: mix(focusRing, other.focusRing),
      scrim: mix(scrim, other.scrim),
    );
  }
}

TextStyle _ui(
  double size,
  FontWeight weight, {
  double height = 1.35,
  double trackingEm = 0,
  Color? color,
}) => TextStyle(
  fontFamily: 'Inter',
  fontSize: size,
  fontWeight: weight,
  height: height,
  letterSpacing: size * trackingEm,
  color: color,
  fontVariations: const [],
);

TextStyle _display(
  double size,
  FontWeight weight, {
  double height = 1.15,
  double trackingEm = 0,
  Color? color,
}) => TextStyle(
  fontFamily: 'Fraunces',
  fontSize: size,
  fontWeight: weight,
  height: height,
  letterSpacing: size * trackingEm,
  color: color,
  fontVariations: const [
    FontVariation('opsz', 72),
    FontVariation('SOFT', 0),
    FontVariation('WONK', 0),
  ],
);

ThemeData buildAppTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c = dark ? AppColors.dark : AppColors.light;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.primary,
    onPrimary: c.onPrimary,
    primaryContainer: c.primaryContainer,
    onPrimaryContainer: c.onPrimaryContainer,
    secondary: c.primary,
    onSecondary: c.onPrimary,
    secondaryContainer: c.primaryContainer,
    onSecondaryContainer: c.onPrimaryContainer,
    tertiary: c.price,
    onTertiary: c.onPrice,
    tertiaryContainer: c.priceContainer,
    onTertiaryContainer: c.onPriceContainer,
    error: c.error,
    onError: c.onError,
    errorContainer: c.errorContainer,
    onErrorContainer: c.onErrorContainer,
    surface: c.surface,
    onSurface: c.onSurface,
    surfaceDim: c.surfaceSunken,
    surfaceBright: c.surfaceRaised,
    surfaceContainerLowest: c.surfaceSunken,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surfaceRaised,
    surfaceContainerHighest: c.surfaceRaised,
    onSurfaceVariant: c.onSurfaceMuted,
    outline: c.outline,
    outlineVariant: c.outlineVariant,
    inverseSurface: dark ? const Color(0xFFE9F1F0) : const Color(0xFF0B1B2B),
    onInverseSurface: dark ? const Color(0xFF0B1B2B) : const Color(0xFFF2F7F8),
    inversePrimary: c.primary,
    scrim: c.scrim,
    surfaceTint: Colors.transparent,
  );

  final textTheme = TextTheme(
    displayLarge: _ui(
      56,
      FontWeight.w700,
      height: 1.0,
      trackingEm: -0.035,
      color: c.onSurface,
    ),
    displayMedium: _ui(
      48,
      FontWeight.w700,
      height: 1.0,
      trackingEm: -0.035,
      color: c.onSurface,
    ),
    displaySmall: _display(
      36,
      FontWeight.w600,
      height: 1.04,
      trackingEm: -0.014,
      color: c.onSurface,
    ),
    headlineLarge: _display(
      36,
      FontWeight.w600,
      height: 1.04,
      trackingEm: -0.014,
      color: c.onSurface,
    ),
    headlineMedium: _display(
      32,
      FontWeight.w600,
      height: 1.05,
      trackingEm: -0.014,
      color: c.onSurface,
    ),
    headlineSmall: _display(
      29,
      FontWeight.w600,
      height: 1.15,
      trackingEm: -0.012,
      color: c.onSurface,
    ),
    titleLarge: _display(
      29,
      FontWeight.w500,
      height: 1.36,
      trackingEm: -0.008,
      color: c.onSurface,
    ),
    titleMedium: _display(
      22,
      FontWeight.w600,
      height: 1.15,
      trackingEm: -0.008,
      color: c.onSurface,
    ),
    titleSmall: _display(20, FontWeight.w600, height: 1.15, color: c.onSurface),
    bodyLarge: _ui(16, FontWeight.w400, height: 1.5, color: c.onSurface),
    bodyMedium: _ui(15, FontWeight.w500, height: 1.35, color: c.onSurface),
    bodySmall: _ui(13, FontWeight.w400, height: 1.45, color: c.onSurfaceMuted),
    labelLarge: _ui(14, FontWeight.w600, height: 1.2, color: c.onSurface),
    labelMedium: _ui(
      12.5,
      FontWeight.w600,
      height: 1.2,
      trackingEm: 0.01,
      color: c.onSurfaceMuted,
    ),
    labelSmall: _ui(12, FontWeight.w500, height: 1.3, color: c.onSurfaceFaint),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    textTheme: textTheme,
    extensions: [c],
    scaffoldBackgroundColor: c.surface,
    canvasColor: c.surface,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    ),
    dividerTheme: DividerThemeData(
      color: c.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        disabledBackgroundColor: c.surfaceSunken,
        disabledForegroundColor: c.onSurfaceFaint,
        minimumSize: const Size(0, 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: _ui(16, FontWeight.w600, height: 1.2),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.primary,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: _ui(14, FontWeight.w600, height: 1.2),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surfaceRaised,
      hintStyle: _ui(15, FontWeight.w400, color: c.onSurfaceFaint),
      labelStyle: _ui(13, FontWeight.w500, color: c.onSurfaceMuted),
      floatingLabelStyle: _ui(13, FontWeight.w600, color: c.primary),
      errorStyle: _ui(12, FontWeight.w500, color: c.error),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c.error, width: 2),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surfaceOverlay,
      modalBackgroundColor: c.surfaceOverlay,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: c.outline,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: c.primary,
      headerForegroundColor: c.onPrimary,
      todayBorder: BorderSide(color: c.primary),
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? c.onPrimary : c.onSurface,
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? c.primary
            : Colors.transparent,
      ),
      cancelButtonStyle: TextButton.styleFrom(
        foregroundColor: c.onSurfaceMuted,
      ),
      confirmButtonStyle: TextButton.styleFrom(foregroundColor: c.primary),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceOverlay,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? const Color(0xFFE9F1F0) : const Color(0xFF0B1B2B),
      contentTextStyle: _ui(
        14,
        FontWeight.w500,
        color: dark ? const Color(0xFF0B1B2B) : const Color(0xFFF2F7F8),
      ),
      behavior: SnackBarBehavior.floating,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.primary,
      linearTrackColor: c.outlineVariant,
      circularTrackColor: c.primaryContainer,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.primary,
      selectionColor: c.primaryContainer,
      selectionHandleColor: c.primary,
    ),
  );
}
