import 'package:flutter/material.dart';

/// panel.ui.v1 设计令牌的移动端投影；色板与 panel-desktop tokens.slint 同源。
/// 约定：颜色字面量只出现在本文件，其它 UI 文件只引用 KoreTokens。
class KoreTokens {
  static const double touch = 44;
  static const double radiusSmall = 7;
  static const double radiusControl = 10;
  static const double radiusContainer = 14;
  static const double maxContentWidth = 880;

  static const Color darkBg0 = Color(0xFF0B1020);
  static const Color darkBg1 = Color(0xFF131B30);
  static const Color darkBg2 = Color(0xFF1B2540);
  static const Color darkSurface = Color(0xFF11192C);
  static const Color darkField = Color(0xFF0D1424);
  static const Color darkText1 = Color(0xFFF1F5FF);
  static const Color darkText2 = Color(0xFF9EACC8);
  static const Color darkText3 = Color(0xFF6B7B9B);
  static const Color darkBorder1 = Color(0xFF273450);
  static const Color darkBorder2 = Color(0xFF1C2740);
  static const Color darkPrimary = Color(0xFF7BA6FF);
  static const Color darkPrimaryStrong = Color(0xFF5C8BF5);
  static const Color darkAccentSoft = Color(0xFF1F2C4B);
  static const Color darkOnPrimary = Color(0xFF0A1020);
  static const Color darkSuccess = Color(0xFF42D69A);
  static const Color darkWarning = Color(0xFFF5B65C);
  static const Color darkDanger = Color(0xFFFF7080);
  static const Color darkInfo = Color(0xFF6FA8FF);

  static const Color lightBg0 = Color(0xFFF6F8FC);
  static const Color lightBg1 = Color(0xFFFFFFFF);
  static const Color lightBg2 = Color(0xFFEAEFF8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightField = Color(0xFFF8FAFE);
  static const Color lightText1 = Color(0xFF121A2C);
  static const Color lightText2 = Color(0xFF55627D);
  static const Color lightText3 = Color(0xFF8692AC);
  static const Color lightBorder1 = Color(0xFFD5DDEC);
  static const Color lightBorder2 = Color(0xFFE6EBF4);
  static const Color lightPrimary = Color(0xFF2D6CF6);
  static const Color lightPrimaryStrong = Color(0xFF1D5BE0);
  static const Color lightAccentSoft = Color(0xFFE8F0FF);
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightSuccess = Color(0xFF0F9D68);
  static const Color lightWarning = Color(0xFFB46A03);
  static const Color lightDanger = Color(0xFFD42B49);
  static const Color lightInfo = Color(0xFF1D6FE0);

  /// 测试 golden 时由 FontLoader 注入 'KoreSans'；生产为 null（跟随系统中文）。
  static String? fontFamily;

  static bool isDark(BuildContext context) =>
      Theme.of(context).colorScheme.brightness == Brightness.dark;

  static Color bg0(BuildContext context) =>
      isDark(context) ? darkBg0 : lightBg0;
  static Color bg1(BuildContext context) =>
      isDark(context) ? darkBg1 : lightBg1;
  static Color bg2(BuildContext context) =>
      isDark(context) ? darkBg2 : lightBg2;
  static Color surface(BuildContext context) =>
      isDark(context) ? darkSurface : lightSurface;
  static Color field(BuildContext context) =>
      isDark(context) ? darkField : lightField;
  static Color text1(BuildContext context) =>
      isDark(context) ? darkText1 : lightText1;
  static Color text2(BuildContext context) =>
      isDark(context) ? darkText2 : lightText2;
  static Color text3(BuildContext context) =>
      isDark(context) ? darkText3 : lightText3;
  static Color border1(BuildContext context) =>
      isDark(context) ? darkBorder1 : lightBorder1;
  static Color border2(BuildContext context) =>
      isDark(context) ? darkBorder2 : lightBorder2;
  static Color primary(BuildContext context) =>
      isDark(context) ? darkPrimary : lightPrimary;
  static Color primaryStrong(BuildContext context) =>
      isDark(context) ? darkPrimaryStrong : lightPrimaryStrong;
  static Color accentSoft(BuildContext context) =>
      isDark(context) ? darkAccentSoft : lightAccentSoft;
  static Color onPrimary(BuildContext context) =>
      isDark(context) ? darkOnPrimary : lightOnPrimary;
  static Color success(BuildContext context) =>
      isDark(context) ? darkSuccess : lightSuccess;
  static Color warning(BuildContext context) =>
      isDark(context) ? darkWarning : lightWarning;
  static Color danger(BuildContext context) =>
      isDark(context) ? darkDanger : lightDanger;
  static Color info(BuildContext context) =>
      isDark(context) ? darkInfo : lightInfo;
}

/// 构建亮 / 暗两套克制、有层次的 Material 3 主题。
ThemeData koreTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  // ThemeData.fontFamily 只作用于 textTheme；所有显式派生 TextStyle 都要显式带上，
  // 否则 golden 加载的 KoreSans 不会进入 AppBar / 按钮 / 导航标签。
  final font = KoreTokens.fontFamily;
  final bg0 = dark ? KoreTokens.darkBg0 : KoreTokens.lightBg0;
  final bg1 = dark ? KoreTokens.darkBg1 : KoreTokens.lightBg1;
  final bg2 = dark ? KoreTokens.darkBg2 : KoreTokens.lightBg2;
  final primary = dark ? KoreTokens.darkPrimary : KoreTokens.lightPrimary;
  final text1 = dark ? KoreTokens.darkText1 : KoreTokens.lightText1;
  final text2 = dark ? KoreTokens.darkText2 : KoreTokens.lightText2;
  final border1 = dark ? KoreTokens.darkBorder1 : KoreTokens.lightBorder1;
  final accentSoft = dark
      ? KoreTokens.darkAccentSoft
      : KoreTokens.lightAccentSoft;
  final danger = dark ? KoreTokens.darkDanger : KoreTokens.lightDanger;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: primary,
    onPrimary: dark ? KoreTokens.darkOnPrimary : KoreTokens.lightOnPrimary,
    secondary: dark ? KoreTokens.darkText2 : KoreTokens.lightText2,
    onSecondary: bg0,
    tertiary: dark ? KoreTokens.darkInfo : KoreTokens.lightInfo,
    onTertiary: bg0,
    error: danger,
    onError: dark ? KoreTokens.darkOnPrimary : KoreTokens.lightOnPrimary,
    surface: bg1,
    onSurface: text1,
    surfaceContainerLowest: dark
        ? KoreTokens.darkField
        : KoreTokens.lightSurface,
    surfaceContainerLow: bg1,
    surfaceContainer: bg2,
    surfaceContainerHigh: dark ? KoreTokens.darkBg2 : KoreTokens.lightBg2,
    surfaceContainerHighest: border1,
    onSurfaceVariant: text2,
    outline: border1,
    outlineVariant: dark ? KoreTokens.darkBorder2 : KoreTokens.lightBorder2,
    inverseSurface: text1,
    onInverseSurface: bg0,
    inversePrimary: primary,
    shadow: dark ? const Color(0x8002050E) : const Color(0x1A162244),
    scrim: dark ? const Color(0xAD050914) : const Color(0x57121A2C),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: KoreTokens.fontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg0,
    splashFactory: InkSparkle.splashFactory,
    textTheme: TextTheme(
      displaySmall: TextStyle(
        fontSize: 32,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: text1,
        fontFamily: font,
      ),
      headlineSmall: TextStyle(
        fontSize: 22,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: text1,
        fontFamily: font,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: text1,
        fontFamily: font,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: text1,
        fontFamily: font,
      ),
      titleSmall: TextStyle(
        fontSize: 13,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: text1,
        fontFamily: font,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        height: 1.5,
        color: text1,
        fontFamily: font,
      ),
      bodyMedium: TextStyle(
        fontSize: 13.5,
        height: 1.5,
        color: text1,
        fontFamily: font,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.45,
        color: text2,
        fontFamily: font,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: text1,
        fontFamily: font,
      ),
      labelMedium: TextStyle(
        fontSize: 12.5,
        height: 1.3,
        color: text2,
        fontFamily: font,
      ),
      labelSmall: TextStyle(
        fontSize: 11.5,
        height: 1.3,
        color: text2,
        fontFamily: font,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg0,
      foregroundColor: text1,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: text1,
        fontFamily: font,
      ),
    ),
    cardTheme: CardThemeData(
      color: bg1,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusContainer),
        side: BorderSide(color: border1, width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? KoreTokens.darkField : KoreTokens.lightField,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: TextStyle(
        color: dark ? KoreTokens.darkText3 : KoreTokens.lightText3,
        fontSize: 13.5,
        fontFamily: font,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        borderSide: BorderSide(color: border1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        borderSide: BorderSide(color: border1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        borderSide: BorderSide(color: primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        borderSide: BorderSide(color: danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        borderSide: BorderSide(color: danger, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: dark
            ? KoreTokens.darkOnPrimary
            : KoreTokens.lightOnPrimary,
        minimumSize: const Size.fromHeight(KoreTokens.touch),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        ),
        textStyle: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          fontFamily: font,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text1,
        minimumSize: const Size.fromHeight(KoreTokens.touch),
        side: BorderSide(color: border1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        ),
        textStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          fontFamily: font,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: primary,
        minimumSize: const Size(48, KoreTokens.touch),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: bg1,
      surfaceTintColor: Colors.transparent,
      indicatorColor: accentSoft,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11.5,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w400,
          color: states.contains(WidgetState.selected) ? primary : text2,
          fontFamily: font,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected) ? primary : text2,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: border1, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
      ),
      titleTextStyle: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        color: text1,
        fontFamily: font,
      ),
      subtitleTextStyle: TextStyle(
        fontSize: 12,
        color: text2,
        fontFamily: font,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: bg2,
      contentTextStyle: TextStyle(fontSize: 13, color: text1, fontFamily: font),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: bg1,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoreTokens.radiusContainer),
      ),
    ),
  );
}
