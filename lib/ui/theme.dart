import 'package:material_ui/material_ui.dart';

/// 흑백 모노크롬 테마.
ThemeData monochromeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final fg = dark ? Colors.white : Colors.black;
  final bg = dark ? Colors.black : Colors.white;
  final card = dark ? const Color(0xFF111111) : const Color(0xFFF4F4F4);
  final line = dark ? const Color(0xFF2A2A2A) : const Color(0xFFE2E2E2);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: fg,
    onPrimary: bg,
    primaryContainer: fg,
    onPrimaryContainer: bg,
    secondary: fg,
    onSecondary: bg,
    secondaryContainer: line,
    onSecondaryContainer: fg,
    error: fg,
    onError: bg,
    surface: bg,
    onSurface: fg,
    onSurfaceVariant: dark ? const Color(0xFFA0A0A0) : const Color(0xFF606060),
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: card,
    surfaceContainerHighest: line,
    outline: dark ? const Color(0xFF666666) : const Color(0xFF999999),
    outlineVariant: line,
  );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: line),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      showDragHandle: true,
    ),
  );
}
