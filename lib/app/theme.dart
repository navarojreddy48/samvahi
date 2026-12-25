import 'package:material_ui/material_ui.dart';

import 'colors.dart';

abstract final class Space {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0;
}

const _figures = [FontFeature.tabularFigures()];

ThemeData buildTheme(Brightness b, {required bool still}) {
  final c = b == Brightness.light ? AppColors.light : AppColors.dark;
  TextStyle s(double size, double line, [FontWeight w = FontWeight.w400]) => TextStyle(fontFamily: 'Roboto', fontSize: size, height: line / size, fontWeight: w, color: c.text, letterSpacing: 0);
  final text = TextTheme(
    displaySmall: s(36, 44, FontWeight.w500).copyWith(fontFeatures: _figures),
    headlineSmall: s(24, 32, FontWeight.w500).copyWith(fontFeatures: _figures),
    titleLarge: s(22, 28, FontWeight.w500),
    titleMedium: s(17, 24, FontWeight.w500).copyWith(fontFeatures: _figures),
    titleSmall: s(16, 24, FontWeight.w500),
    bodyLarge: s(16, 24),
    bodyMedium: s(14, 20),
    bodySmall: s(14, 20).copyWith(color: c.textSoft),
    labelLarge: s(14, 20, FontWeight.w500),
    labelMedium: s(12, 16, FontWeight.w500),
    labelSmall: s(12, 16, FontWeight.w500),
  );
  RoundedRectangleBorder round(double r) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  OutlineInputBorder line(Color x, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: x, width: w));
  const size = Size(64, 48);
  return ThemeData(
    useMaterial3: true,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    brightness: b,
    fontFamily: 'Roboto',
    textTheme: text,
    extensions: [c],
    scaffoldBackgroundColor: c.background,
    colorScheme: ColorScheme(
      brightness: b,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primarySoft,
      onPrimaryContainer: c.onPrimarySoft,
      secondary: c.secondary,
      onSecondary: c.onSecondary,
      secondaryContainer: c.primarySoft,
      onSecondaryContainer: c.onPrimarySoft,
      error: c.error,
      onError: b == Brightness.light ? Colors.white : c.background,
      surface: c.surface,
      onSurface: c.text,
      onSurfaceVariant: c.textSoft,
      surfaceContainerHighest: c.surfaceSunken,
      outline: c.outline,
      outlineVariant: c.outlineSoft,
      surfaceTint: Colors.transparent,
    ),
    appBarTheme: AppBarTheme(backgroundColor: c.background, foregroundColor: c.text, elevation: 0, scrolledUnderElevation: 0, titleTextStyle: text.titleLarge, toolbarHeight: 64),
    cardTheme: CardThemeData(color: c.surface, elevation: 0, margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: c.outlineSoft))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: size, shape: round(24), textStyle: text.titleSmall)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: size, shape: round(24), side: BorderSide(color: c.outline), textStyle: text.titleSmall)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: text.labelLarge)),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.surface,
      border: line(c.outline),
      enabledBorder: line(c.outline),
      focusedBorder: line(c.primary, 2),
      errorBorder: line(c.error),
      focusedErrorBorder: line(c.error, 2),
      helperMaxLines: 4,
      errorMaxLines: 5,
      helperStyle: text.bodySmall,
      errorStyle: text.bodyMedium!.copyWith(color: c.error),
      labelStyle: text.bodyLarge!.copyWith(color: c.textSoft),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface, modalBackgroundColor: c.surface, showDragHandle: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
    chipTheme: ChipThemeData(backgroundColor: c.surface, selectedColor: c.primarySoft, side: BorderSide(color: c.outline), shape: round(8), labelStyle: text.labelLarge!),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: Colors.transparent,
      indicatorColor: c.primarySoft,
      labelTextStyle: WidgetStatePropertyAll(text.labelMedium),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.onPrimarySoft : c.textSoft)),
    ),
    dividerTheme: DividerThemeData(color: c.outlineSoft, space: 1, thickness: 1),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: c.text, contentTextStyle: text.bodyMedium!.copyWith(color: c.background)),
    pageTransitionsTheme: still ? const PageTransitionsTheme(builders: {TargetPlatform.android: _NoMotion()}) : const PageTransitionsTheme(),
    splashFactory: still ? NoSplash.splashFactory : null,
  );
}

class _NoMotion extends PageTransitionsBuilder {
  const _NoMotion();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> a, Animation<double> b, Widget child) => child;
}
