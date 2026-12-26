import 'package:material_ui/material_ui.dart';

/// Colours with a meaning that Material's scheme has no role for.
@immutable
class SignalColors extends ThemeExtension<SignalColors> {
  const SignalColors({
    required this.good,
    required this.fair,
    required this.poor,
  });

  /// Cobalt: "traffic goes through the tunnel". The status panel is filled with
  /// it while connected, the same in both themes, with [onLive] on top.
  static const live = Color(0xFF1F45C8);
  static const onLive = Color(0xFFFFFFFF);
  static const onLiveMuted = Color(0xFFCBD6FA);

  /// Delay and usage levels.
  final Color good, fair, poor;

  static SignalColors of(BuildContext context) =>
      Theme.of(context).extension<SignalColors>()!;

  /// Colour of a [delay] in milliseconds; negative means no answer.
  Color forDelay(int delay) => switch (delay) {
    < 0 => poor,
    < 600 => good,
    _ => fair,
  };

  @override
  SignalColors copyWith() => this;

  @override
  SignalColors lerp(SignalColors? other, double t) => other == null
      ? this
      : SignalColors(
          good: Color.lerp(good, other.good, t)!,
          fair: Color.lerp(fair, other.fair, t)!,
          poor: Color.lerp(poor, other.poor, t)!,
        );
}

/// Corner radii: panels 24, fields and rows 14, controls fully round.
abstract final class Corners {
  static const panel = BorderRadius.all(Radius.circular(24));
  static const field = BorderRadius.all(Radius.circular(14));
}

/// Digits of equal width, so that changing numbers do not shake.
const tabularFigures = [FontFeature.tabularFigures()];

/// Monospaced text for configurations and logs.
const monospace = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
  fontSize: 12.5,
  height: 1.5,
);

ThemeData buildTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final scheme = light
      ? const ColorScheme.light(
          primary: SignalColors.live,
          onPrimary: Color(0xFFFFFFFF),
          primaryContainer: Color(0xFFDDE5FD),
          onPrimaryContainer: Color(0xFF10267A),
          secondary: Color(0xFF47525F),
          onSecondary: Color(0xFFFFFFFF),
          secondaryContainer: Color(0xFFDDE5FD),
          onSecondaryContainer: Color(0xFF10267A),
          error: Color(0xFFB3261E),
          onError: Color(0xFFFFFFFF),
          errorContainer: Color(0xFFFBE3E1),
          onErrorContainer: Color(0xFF7A1510),
          surface: Color(0xFFF1F3F6),
          onSurface: Color(0xFF12171D),
          onSurfaceVariant: Color(0xFF505B68),
          surfaceContainerLowest: Color(0xFFFFFFFF),
          surfaceContainerLow: Color(0xFFFFFFFF),
          surfaceContainer: Color(0xFFFFFFFF),
          surfaceContainerHigh: Color(0xFFF7F8FA),
          surfaceContainerHighest: Color(0xFFE6EAEF),
          outline: Color(0xFF7C8896),
          outlineVariant: Color(0xFFD9DFE6),
          inverseSurface: Color(0xFF252C34),
          onInverseSurface: Color(0xFFF1F3F6),
          inversePrimary: Color(0xFF8AB4FF),
        )
      : const ColorScheme.dark(
          primary: Color(0xFF8AB4FF),
          onPrimary: Color(0xFF082257),
          primaryContainer: Color(0xFF1F3F8F),
          onPrimaryContainer: Color(0xFFDDE5FD),
          secondary: Color(0xFFB4BFCB),
          onSecondary: Color(0xFF1C232B),
          secondaryContainer: Color(0xFF1F3F8F),
          onSecondaryContainer: Color(0xFFDDE5FD),
          error: Color(0xFFFF9A92),
          onError: Color(0xFF5C0F0A),
          errorContainer: Color(0xFF5C1A15),
          onErrorContainer: Color(0xFFFFDAD6),
          surface: Color(0xFF0D1115),
          onSurface: Color(0xFFE9EDF2),
          onSurfaceVariant: Color(0xFFA3AEBB),
          surfaceContainerLowest: Color(0xFF090C0F),
          surfaceContainerLow: Color(0xFF161B21),
          surfaceContainer: Color(0xFF161B21),
          surfaceContainerHigh: Color(0xFF1E252D),
          surfaceContainerHighest: Color(0xFF29323C),
          outline: Color(0xFF7F8B99),
          outlineVariant: Color(0xFF2B343E),
          inverseSurface: Color(0xFFE9EDF2),
          onInverseSurface: Color(0xFF161B21),
          inversePrimary: SignalColors.live,
        );

  final base = ThemeData(colorScheme: scheme);
  final text = base.textTheme
      .copyWith(
        // The connection status, the one large text of the app.
        displaySmall: const TextStyle(
          fontSize: 40,
          height: 1.1,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.2,
        ),
        // Page titles.
        headlineSmall: const TextStyle(
          fontSize: 26,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        // Numbers that matter.
        titleLarge: const TextStyle(
          fontSize: 21,
          height: 1.25,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          fontFeatures: tabularFigures,
        ),
        titleMedium: const TextStyle(
          fontSize: 16,
          height: 1.35,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        titleSmall: const TextStyle(
          fontSize: 14,
          height: 1.35,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        bodyLarge: const TextStyle(fontSize: 16, height: 1.4, letterSpacing: 0),
        bodyMedium: const TextStyle(
          fontSize: 14,
          height: 1.45,
          letterSpacing: 0,
        ),
        bodySmall: const TextStyle(fontSize: 13, height: 1.4, letterSpacing: 0),
        labelLarge: const TextStyle(
          fontSize: 15,
          height: 1.3,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        labelMedium: const TextStyle(
          fontSize: 13,
          height: 1.3,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          fontFeatures: tabularFigures,
        ),
      )
      .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

  final field = OutlineInputBorder(
    borderRadius: Corners.field,
    borderSide: BorderSide(color: scheme.outline),
  );
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    extensions: [
      light
          ? const SignalColors(
              good: Color(0xFF14734A),
              fair: Color(0xFF855600),
              poor: Color(0xFFB3261E),
            )
          : const SignalColors(
              good: Color(0xFF62D6A0),
              fair: Color(0xFFEBB955),
              poor: Color(0xFFFF9A92),
            ),
    ],
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge!.copyWith(color: scheme.onSurface),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 22),
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
        textStyle: text.labelLarge,
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        textStyle: text.labelLarge,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(48, 48),
        textStyle: text.labelLarge,
        backgroundColor: scheme.surfaceContainerLow,
        foregroundColor: scheme.onSurfaceVariant,
        selectedBackgroundColor: scheme.secondaryContainer,
        selectedForegroundColor: scheme.onSecondaryContainer,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsetsDirectional.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      width: null,
      shape: const RoundedRectangleBorder(borderRadius: Corners.field),
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: text.bodyMedium!.copyWith(
        color: scheme.onInverseSurface,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(borderRadius: Corners.panel),
      titleTextStyle: text.titleLarge!.copyWith(color: scheme.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      showDragHandle: true,
    ),
    popupMenuTheme: PopupMenuThemeData(
      position: PopupMenuPosition.under,
      color: scheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(borderRadius: Corners.field),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: Corners.field),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: scheme.secondaryContainer,
      height: 72,
    ),
  );
}
