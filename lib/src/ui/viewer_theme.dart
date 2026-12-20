import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

/// Viewer uses the aurora band of the LumaLeaf palette, distinct from
/// Reader's graphite-coral identity, while reusing the same Ink tokens.
const InkPalette viewerPalette = InkPalette.aurora;

InkColors viewerColors(bool dark) =>
    InkColors.graphite(isDark: dark, palette: viewerPalette);

Color viewerMarkAccent(bool dark) => viewerPalette.accent(dark);
Color viewerMarkFold(bool dark) => dark
    ? const Color(0xFFA8F5DD)
    : const Color(0xFF55D6B7);

bool _isDark(InkColors c) => c.surface.computeLuminance() < .4;

/// Active controls use aurora bight on dark chrome and the solid, deeper
/// teal on light chrome so both keep sufficient contrast.
Color viewerActiveAccent(InkColors c) => _isDark(c) ? c.accent : c.solid;

Color viewerDangerText(InkColors c) =>
    _isDark(c) ? const Color(0xFFFFB4AB) : const Color(0xFFB42318);
Color viewerDangerSurface(InkColors c) =>
    _isDark(c) ? const Color(0xFF442726) : const Color(0xFFFEF3F2);
Color viewerWarningText(InkColors c) =>
    _isDark(c) ? const Color(0xFFF5C56B) : const Color(0xFF9A5B00);

/// Neutral soft graphite / light grey behind an image that does not fill the
/// viewport. Only the image rectangle receives a checkerboard or matte.
Color viewerCanvasBackdrop(InkColors c) =>
    _isDark(c) ? const Color(0xFF292A2D) : const Color(0xFFDFE1E4);

/// Empty launch uses a quieter full-window canvas so the open action is the
/// only accent.
Color viewerEmptyBackdrop(InkColors c) =>
    _isDark(c) ? const Color(0xFF18191C) : const Color(0xFFF6F6F7);

Color viewerCheckerLow(InkColors c) =>
    _isDark(c) ? const Color(0xFF383A40) : const Color(0xFFDCDEE2);
Color viewerCheckerHigh(InkColors c) =>
    _isDark(c) ? const Color(0xFF494B52) : const Color(0xFFF7F7F8);

/// A small overlay surface for in-canvas notices, independent of the neutral
/// dialog surface.
Color viewerToastSurface(InkColors c) =>
    _isDark(c) ? const Color(0xFF202125) : const Color(0xFFF6F6F7);
Color viewerToastText(InkColors c) =>
    _isDark(c) ? const Color(0xFFF4F4F6) : const Color(0xFF202125);

ThemeData viewerTheme(bool dark, InkColors c) {
  final scheme = ColorScheme.fromSeed(
    seedColor: c.accent,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    fontFamily: 'Segoe UI',
    fontFamilyFallback: const ['Microsoft YaHei UI', 'Microsoft YaHei', 'Deng'],
    scaffoldBackgroundColor: c.surface,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 550),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFFF0F1F3) : const Color(0xFF202125),
        borderRadius: BorderRadius.circular(5),
      ),
      textStyle: T.ui11.copyWith(
        color: dark ? const Color(0xFF202125) : const Color(0xFFF7F7F8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      shadowColor: Colors.black54,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: c.chromeLine),
      ),
      textStyle: T.ui12.copyWith(color: c.text),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(c.scrollbar),
      radius: const Radius.circular(4),
      thickness: const WidgetStatePropertyAll(5),
    ),
    dividerColor: c.chromeLine,
  );
}
