import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'colors.dart';

abstract final class Space {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0;
}

abstract final class Radii {
  static const field = 14.0, card = 22.0, sheet = 32.0;
}

const _figures = [FontFeature.tabularFigures()];

ThemeData buildTheme(Brightness b, {required bool still}) {
  final light = b == Brightness.light, c = light ? AppColors.light : AppColors.dark;
  TextStyle s(double size, double line, [FontWeight w = FontWeight.w400, double track = 0]) =>
      TextStyle(fontFamily: 'Roboto', fontSize: size, height: line / size, fontWeight: w, color: c.text, letterSpacing: track);
  final text = TextTheme(
    displaySmall: s(34, 41, FontWeight.w700, -.6).copyWith(fontFeatures: _figures), // Large titles and hero amounts.
    headlineSmall: s(24, 30, FontWeight.w600, -.3).copyWith(fontFeatures: _figures),
    titleLarge: s(22, 28, FontWeight.w700, -.3),
    titleMedium: s(17, 22, FontWeight.w600, -.2).copyWith(fontFeatures: _figures),
    titleSmall: s(17, 22, FontWeight.w600, -.2),
    bodyLarge: s(17, 22, FontWeight.w400, -.1),
    bodyMedium: s(15, 20),
    bodySmall: s(15, 20).copyWith(color: c.textSoft),
    labelLarge: s(15, 20, FontWeight.w600, -.1),
    labelMedium: s(12, 16, FontWeight.w500),
    labelSmall: s(12, 16, FontWeight.w500),
  );
  RoundedRectangleBorder round(double r) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  const size = Size(64, 52);
  OutlineInputBorder line(Color color, [double width = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.field), borderSide: BorderSide(color: color, width: width));
  final shadow = Colors.black.withValues(alpha: light ? .14 : .5);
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
      onError: light ? Colors.white : c.background,
      surface: c.surface,
      onSurface: c.text,
      onSurfaceVariant: c.textSoft,
      surfaceContainerHighest: c.surfaceSunken,
      outline: c.outline,
      outlineVariant: c.outlineSoft,
      surfaceTint: Colors.transparent,
      shadow: shadow,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: text.titleMedium,
      toolbarHeight: 56,
      systemOverlayStyle: barStyle(light ? Brightness.light : Brightness.dark),
    ),
    // Back and close look as they do on an iPhone.
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
      closeButtonIconBuilder: (_) => const Icon(Icons.close_rounded),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: light ? 6 : 0,
      shadowColor: shadow,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card), side: light ? BorderSide.none : BorderSide(color: c.outlineSoft, width: 1)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: size, shape: const StadiumBorder(), textStyle: text.titleSmall).copyWith(backgroundBuilder: aqua)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: size, shape: const StadiumBorder(), backgroundColor: c.surface, side: BorderSide(color: c.outlineSoft), textStyle: text.titleSmall),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: text.labelLarge)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: c.primary, foregroundColor: c.onPrimary, elevation: 4, highlightElevation: 2, shape: const StadiumBorder(), extendedTextStyle: text.titleSmall),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.l),
      border: line(c.outline),
      enabledBorder: line(c.outline),
      focusedBorder: line(c.primary, 2),
      errorBorder: line(c.error),
      focusedErrorBorder: line(c.error, 2),
      helperMaxLines: 4,
      errorMaxLines: 5,
      helperStyle: text.bodySmall!.copyWith(fontWeight: FontWeight.w500), // Thin strokes wash out between pixels.
      errorStyle: text.bodyMedium!.copyWith(color: c.error),
      labelStyle: text.bodyLarge!.copyWith(color: c.textSoft),
    ),
    // The iPhone switch: a coloured pill with a white thumb.
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? (light ? Colors.white : c.onPrimary) : (light ? Colors.white : c.textSoft)),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : (light ? c.outline : c.surfaceSunken)),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : c.outline),
      thumbIcon: const WidgetStatePropertyAll(Icon(null)), // Keeps the thumb the same size on and off.
    ),
    checkboxTheme: CheckboxThemeData(shape: const CircleBorder(), side: BorderSide(color: c.outline, width: 1.6)),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.background,
      modalBackgroundColor: c.background,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.surface, shape: round(Radii.card)),
    chipTheme: ChipThemeData(backgroundColor: c.surface, selectedColor: c.primarySoft, side: BorderSide(color: c.outlineSoft), shape: const StadiumBorder(), labelStyle: text.labelLarge!),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: Colors.transparent,
      indicatorColor: c.primarySoft,
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => text.labelMedium!.copyWith(color: s.contains(WidgetState.selected) ? c.primary : c.textSoft)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.onPrimarySoft : c.textSoft)),
    ),
    dividerTheme: DividerThemeData(color: c.outlineSoft, space: 1, thickness: .8),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: round(Radii.card), backgroundColor: c.text, contentTextStyle: text.bodyMedium!.copyWith(color: c.background)),
    // Pages slide and can be swiped back, as on an iPhone.
    pageTransitionsTheme: PageTransitionsTheme(builders: {TargetPlatform.android: still ? const _NoMotion() : const CupertinoPageTransitionsBuilder()}),
    splashFactory: NoSplash.splashFactory,
    highlightColor: c.text.withValues(alpha: .06),
  );
}

/// The glossy top half of a filled button.
Widget aqua(BuildContext context, Set<WidgetState> states, Widget? child) => DecoratedBox(
  decoration: states.contains(WidgetState.disabled)
      ? const BoxDecoration()
      : BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: .14), Colors.white.withValues(alpha: .04), Colors.transparent, Colors.black.withValues(alpha: .08)],
            stops: const [0, .48, .5, 1],
          ),
        ),
  child: child,
);

class _NoMotion extends PageTransitionsBuilder {
  const _NoMotion();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> a, Animation<double> b, Widget child) => child;
}

/// Clock and battery icons that show on a clear top bar over the page colour.
SystemUiOverlayStyle barStyle(Brightness page) =>
    (page == Brightness.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light).copyWith(statusBarColor: Colors.transparent);
