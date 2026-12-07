import 'package:flutter/material.dart';

/// Colors for command and action states. Each state also carries an icon and
/// a word wherever it appears, so color is never the only signal.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.pending,
    required this.pendingBg,
    required this.confirmed,
    required this.confirmedBg,
    required this.failed,
    required this.failedBg,
    required this.unconfirmed,
    required this.unconfirmedBg,
  });

  final Color pending, pendingBg, confirmed, confirmedBg;
  final Color failed, failedBg, unconfirmed, unconfirmedBg;

  static const light = StatusColors(
    pending: Color(0xFF8A5300),
    pendingBg: Color(0xFFFCEBCB),
    confirmed: Color(0xFF1E6B56),
    confirmedBg: Color(0xFFD7EDE2),
    failed: Color(0xFFB3261E),
    failedBg: Color(0xFFF9DEDC),
    unconfirmed: Color(0xFF4D5870),
    unconfirmedBg: Color(0xFFE4E8F0),
  );

  static const dark = StatusColors(
    pending: Color(0xFFF3C46B),
    pendingBg: Color(0xFF3A2C10),
    confirmed: Color(0xFF84D3B5),
    confirmedBg: Color(0xFF173A2F),
    failed: Color(0xFFF2B8B5),
    failedBg: Color(0xFF4A1714),
    unconfirmed: Color(0xFFB7C2D8),
    unconfirmedBg: Color(0xFF262D3B),
  );

  @override
  StatusColors copyWith() => this;

  @override
  StatusColors lerp(StatusColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return StatusColors(
      pending: l(pending, other.pending),
      pendingBg: l(pendingBg, other.pendingBg),
      confirmed: l(confirmed, other.confirmed),
      confirmedBg: l(confirmedBg, other.confirmedBg),
      failed: l(failed, other.failed),
      failedBg: l(failedBg, other.failedBg),
      unconfirmed: l(unconfirmed, other.unconfirmed),
      unconfirmedBg: l(unconfirmedBg, other.unconfirmedBg),
    );
  }
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  StatusColors get status => Theme.of(this).extension<StatusColors>()!;
}

/// Spacing steps. Screens use these instead of ad hoc numbers.
abstract final class Gap {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0;
  static const page = 20.0;
}

const _lightScheme = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF1E6B56),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFCDE8DB),
  onPrimaryContainer: Color(0xFF0B3A2C),
  secondary: Color(0xFF4B6359),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFD7E6DE),
  onSecondaryContainer: Color(0xFF12302A),
  error: Color(0xFFB3261E),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFF9DEDC),
  onErrorContainer: Color(0xFF410E0B),
  surface: Color(0xFFFFFFFF),
  onSurface: Color(0xFF15211C),
  onSurfaceVariant: Color(0xFF4B5B54),
  surfaceDim: Color(0xFFF1F4F0),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF7F9F6),
  surfaceContainer: Color(0xFFEDF1EE),
  surfaceContainerHigh: Color(0xFFE3E9E5),
  surfaceContainerHighest: Color(0xFFDAE2DD),
  outline: Color(0xFF7D8E86),
  outlineVariant: Color(0xFFD5DED8),
  inverseSurface: Color(0xFF233029),
  onInverseSurface: Color(0xFFEDF3EF),
  inversePrimary: Color(0xFF84D3B5),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  surfaceTint: Color(0x00000000),
);

const _darkScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF84D3B5),
  onPrimary: Color(0xFF003828),
  primaryContainer: Color(0xFF1D4B3D),
  onPrimaryContainer: Color(0xFFC9EEDD),
  secondary: Color(0xFFB2CCC1),
  onSecondary: Color(0xFF1D352D),
  secondaryContainer: Color(0xFF24423A),
  onSecondaryContainer: Color(0xFFCFE6DC),
  error: Color(0xFFF2B8B5),
  onError: Color(0xFF601410),
  errorContainer: Color(0xFF601410),
  onErrorContainer: Color(0xFFF9DEDC),
  surface: Color(0xFF161E1B),
  onSurface: Color(0xFFE2EAE6),
  onSurfaceVariant: Color(0xFFA6B5AE),
  surfaceDim: Color(0xFF0E1412),
  surfaceContainerLowest: Color(0xFF0B100E),
  surfaceContainerLow: Color(0xFF131A17),
  surfaceContainer: Color(0xFF1B2420),
  surfaceContainerHigh: Color(0xFF222C28),
  surfaceContainerHighest: Color(0xFF2B3631),
  outline: Color(0xFF6F807A),
  outlineVariant: Color(0xFF2E3A35),
  inverseSurface: Color(0xFFE2EAE6),
  onInverseSurface: Color(0xFF1B2420),
  inversePrimary: Color(0xFF1E6B56),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  surfaceTint: Color(0x00000000),
);

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c = dark ? _darkScheme : _lightScheme;

  TextStyle s(double size, double height, FontWeight w, [double spacing = 0]) =>
      TextStyle(
        fontFamily: 'Atkinson',
        fontSize: size,
        height: height / size,
        fontWeight: w,
        letterSpacing: spacing,
        color: c.onSurface,
      );

  final text = TextTheme(
    headlineMedium: s(30, 36, FontWeight.w700, -0.4),
    headlineSmall: s(24, 30, FontWeight.w700, -0.2),
    titleLarge: s(22, 28, FontWeight.w700, -0.2),
    titleMedium: s(17, 24, FontWeight.w700),
    titleSmall: s(15, 20, FontWeight.w600),
    bodyLarge: s(16, 24, FontWeight.w400),
    bodyMedium: s(15, 22, FontWeight.w400),
    bodySmall: s(13, 18, FontWeight.w400).copyWith(color: c.onSurfaceVariant),
    labelLarge: s(15, 20, FontWeight.w700, 0.1),
    labelMedium: s(13, 16, FontWeight.w700, 0.1),
    labelSmall: s(12, 16, FontWeight.w600, 0.2),
  );

  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  // Field edges use outline (3:1 or better in both themes) so inputs stay
  // visible on a washed-out projector. Cards keep the lighter outlineVariant.
  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: c.outline),
  );

  return ThemeData(
    useMaterial3: true,
    // A 24 dp overlay makes the slider 48 dp tall, the Android touch minimum.
    sliderTheme: const SliderThemeData(
      overlayShape: RoundSliderOverlayShape(overlayRadius: 24),
    ),
    colorScheme: c,
    fontFamily: 'Atkinson',
    textTheme: text,
    scaffoldBackgroundColor: c.surfaceDim,
    extensions: [dark ? StatusColors.dark : StatusColors.light],
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    appBarTheme: AppBarTheme(
      backgroundColor: c.surfaceDim,
      foregroundColor: c.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 4,
      titleTextStyle: text.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: shape,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: shape,
        foregroundColor: c.primary,
        side: BorderSide(color: c.primary, width: 1.5),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.primary,
        textStyle: text.labelLarge,
        minimumSize: const Size(48, 48),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: text.bodyLarge!.copyWith(color: c.onSurfaceVariant),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      disabledBorder: fieldBorder.copyWith(
        borderSide: BorderSide(color: c.outlineVariant.withValues(alpha: 0.6)),
      ),
      focusedBorder: fieldBorder.copyWith(
        borderSide: BorderSide(color: c.primary, width: 2),
      ),
      errorBorder: fieldBorder.copyWith(
        borderSide: BorderSide(color: c.error, width: 1.5),
      ),
      focusedErrorBorder: fieldBorder.copyWith(
        borderSide: BorderSide(color: c.error, width: 2),
      ),
      errorStyle: text.bodySmall!.copyWith(color: c.error),
      helperStyle: text.bodySmall,
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: text.bodyLarge,
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.surface),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.secondaryContainer,
      height: 68,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelSmall!.copyWith(
          color: states.contains(WidgetState.selected)
              ? c.onSurface
              : c.onSurfaceVariant,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w600,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? c.onSecondaryContainer
              : c.onSurfaceVariant,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.inverseSurface,
      contentTextStyle: text.bodyMedium!.copyWith(color: c.onInverseSurface),
      actionTextColor: c.inversePrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium!.copyWith(color: c.onSurfaceVariant),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    // A check or cross in the thumb, so ON and OFF never rely on color alone.
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => Icon(
          states.contains(WidgetState.selected) ? Icons.check : Icons.close,
          size: 16,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: c.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.primary,
      selectionColor: c.primary.withValues(alpha: 0.25),
      selectionHandleColor: c.primary,
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.primary : c.outline,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: c.secondaryContainer,
        selectedForegroundColor: c.onSecondaryContainer,
        side: BorderSide(color: c.outline),
        textStyle: text.labelMedium,
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}

/// Monospace style for data: hardware codes, switch channels, request numbers.
TextStyle monoStyle(
  BuildContext context, {
  double size = 13,
  FontWeight weight = FontWeight.w500,
  Color? color,
}) => TextStyle(
  fontFamily: 'AtkinsonMono',
  fontSize: size,
  fontWeight: weight,
  color: color ?? context.colors.onSurfaceVariant,
  fontFeatures: const [FontFeature.tabularFigures()],
);
