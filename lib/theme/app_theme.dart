import 'package:material_ui/material_ui.dart';

/// Global theme mode notifier (Light by default; toggled from profile menu).
final ValueNotifier<ThemeMode> appThemeMode =
    ValueNotifier<ThemeMode>(ThemeMode.light);

void toggleAppThemeMode() {
  final next = appThemeMode.value == ThemeMode.dark
      ? ThemeMode.light
      : ThemeMode.dark;
  AppColors.isDark = next == ThemeMode.dark;
  appThemeMode.value = next;
}

/// Clean Atlassian Jira + Linear inspired Blue theme with full Light & Dark palettes.
class AppColors {
  AppColors._();

  static bool isDark = false;

  // Base Blue + Neutral Canvas (Airy Light / Crisp Slate Dark)
  static Color get canvasBg =>
      isDark ? const Color(0xFF0F1419) : const Color(0xFFFFFFFF);
  static Color get pageBg =>
      isDark ? const Color(0xFF11161D) : const Color(0xFFF7F9FC);
  static Color get sidebarBg =>
      isDark ? const Color(0xFF161C24) : const Color(0xFFF4F7FC);
  static Color get surface =>
      isDark ? const Color(0xFF1B222C) : const Color(0xFFFFFFFF);
  static Color get surfaceSubtle =>
      isDark ? const Color(0xFF222B37) : const Color(0xFFF8FAFD);
  static Color get rowHover =>
      isDark ? const Color(0xFF253040) : const Color(0xFFF4F8FF);
  static Color get rowSelected =>
      isDark ? const Color(0xFF1D3252) : const Color(0xFFE9F2FF);

  static Color get border =>
      isDark ? const Color(0xFF2D3846) : const Color(0xFFE2E8F0);
  static Color get borderStrong =>
      isDark ? const Color(0xFF3E4C5E) : const Color(0xFFCBD5E1);

  static Color get primary =>
      isDark ? const Color(0xFF4C9AFF) : const Color(0xFF0052CC);
  static Color get primarySoft =>
      isDark ? const Color(0xFF1A2F4E) : const Color(0xFFE9F2FF);
  static Color get primaryHover =>
      isDark ? const Color(0xFF2684FF) : const Color(0xFF0747A6);

  static Color get textPrimary =>
      isDark ? const Color(0xFFE6EDF3) : const Color(0xFF172B4D);
  static Color get textSecondary =>
      isDark ? const Color(0xFF9FB0C3) : const Color(0xFF5E6C84);
  static Color get textMuted =>
      isDark ? const Color(0xFF7B8CA0) : const Color(0xFF7A869A);

  // High-Contrast Standout KPI & Action Accents
  static Color get punchOrange =>
      isDark ? const Color(0xFFFB923C) : const Color(0xFFEA580C);
  static Color get punchOrangeTint =>
      isDark ? const Color(0xFF3A2315) : const Color(0xFFFFF4ED);

  static Color get emerald =>
      isDark ? const Color(0xFF34D399) : const Color(0xFF00875A);
  static Color get emeraldTint =>
      isDark ? const Color(0xFF123228) : const Color(0xFFE3FCEF);

  static Color get alertRed =>
      isDark ? const Color(0xFFF87171) : const Color(0xFFDE350B);
  static Color get alertRedTint =>
      isDark ? const Color(0xFF3B1B1B) : const Color(0xFFFFEBE6);

  static Color get amber =>
      isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
  static Color get amberTint =>
      isDark ? const Color(0xFF362A13) : const Color(0xFFFFFAE6);

  static Color get cyanBlue =>
      isDark ? const Color(0xFF60A5FA) : const Color(0xFF0065FF);
  static Color get cyanBlueTint =>
      isDark ? const Color(0xFF182C47) : const Color(0xFFDEEBFF);
}

class AppTypography {
  AppTypography._();

  static const String fontFamily = 'GoogleSans';

  static const List<FontFeature> tabularFeatures = [
    FontFeature.tabularFigures(),
  ];

  static TextStyle tabular(TextStyle base) =>
      base.copyWith(fontFeatures: tabularFeatures);
}

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(dark: false);
  static ThemeData dark() => _build(dark: true);

  static ThemeData _build({required bool dark}) {
    final prev = AppColors.isDark;
    AppColors.isDark = dark;
    final colorScheme = dark
        ? ColorScheme.dark(
            primary: AppColors.primary,
            onPrimary: Colors.white,
            secondary: AppColors.cyanBlue,
            onSecondary: Colors.white,
            surface: AppColors.surface,
            onSurface: AppColors.textPrimary,
            error: AppColors.alertRed,
            onError: Colors.white,
            outline: AppColors.border,
          )
        : ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
            secondary: AppColors.cyanBlue,
            onSecondary: Colors.white,
            surface: AppColors.surface,
            onSurface: AppColors.textPrimary,
            error: AppColors.alertRed,
            onError: Colors.white,
            outline: AppColors.border,
          );

    final baseText =
        (dark ? ThemeData.dark() : ThemeData.light()).textTheme.apply(
              fontFamily: AppTypography.fontFamily,
              bodyColor: AppColors.textPrimary,
              displayColor: AppColors.textPrimary,
            );

    final theme = ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      fontFamily: AppTypography.fontFamily,
      scaffoldBackgroundColor: AppColors.pageBg,
      textTheme: baseText.copyWith(
        titleLarge: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: AppColors.textPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AppColors.textPrimary,
        ),
        bodySmall: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: AppColors.textSecondary,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        position: PopupMenuPosition.under,
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: BorderSide(color: AppColors.border),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: AppColors.surface,
        hintStyle: TextStyle(
          fontSize: 13.5,
          color: AppColors.textMuted,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.55),
            width: 1.2,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          textStyle: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          backgroundColor: AppColors.surface,
          side: BorderSide(color: AppColors.border),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          textStyle: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
      ),
    );
    AppColors.isDark = prev;
    return theme;
  }
}
