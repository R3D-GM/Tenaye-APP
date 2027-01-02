import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  // Brand colors — crisp ocean/slate-teal palette matching the UI mockup
  static const Color accent = Color(0xFF13525B); // Primary deep ocean-teal
  static const Color accentDark =
      Color(0xFF0D3847); // Deep slate-teal for headers & hero gradients
  static const Color accentLight =
      Color(0xFF246B74); // Lifted teal highlight for gradients
  static const Color accentSoft =
      Color(0xFFE4F0F2); // Soft ice-teal tint for stat & quick-access tiles
  static const Color glassTint =
      Color(0xFFB8CDD4); // Soft muted teal-gray border tint

  // Text colors
  static const Color textPrimary =
      Color(0xFF0F2B35); // Deep slate-teal charcoal titles
  static const Color textSecondary =
      Color(0xFF4C6670); // Calm slate-teal body copy
  static const Color textMuted =
      Color(0xFF849BA3); // Soft muted gray-teal captions & inactive icons

  // Backgrounds & Borders
  static const Color background =
      Color(0xFFF2F6F9); // Airy ice-white medical canvas
  static const Color cardBackground = Color(0xFFFFFFFF); // Crisp white cards
  static const Color cardBorder = Color(0xFFDCE7EC); // Whisper-soft hairline
  static const Color iconBubble = Color(0xFFE4F0F2); // Soft rounded icon tiles

  // Status indicator
  static const Color badgeOnline = Color(0xFF1F9D6B);

  // Warning / "needs review" colors
  static const Color warningBackground = Color(0xFFFBF1DC);
  static const Color warningBorder = Color(0xFFEEDBAE);
  static const Color warningText = Color(0xFF5A4A1E);
  static const Color warningIcon = Color(0xFF9A7B2E);

  // Reusable hero/header gradient matching the mockup
  static const LinearGradient brandGradient = LinearGradient(
    colors: [accentDark, accent, accentLight],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppTheme {
  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      primary: AppColors.accent,
      onPrimary: Colors.white,
      secondary: AppColors.accentLight,
      onSecondary: Colors.white,
      surface: AppColors.cardBackground,
      onSurface: AppColors.textPrimary,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      primaryColor: AppColors.accent,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        iconTheme: IconThemeData(color: AppColors.textPrimary),
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cardBackground,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.cardBorder),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.accent,
          side: const BorderSide(color: AppColors.glassTint),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: AppColors.textMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.cardBorder,
        thickness: 1,
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.accent,
        unselectedItemColor: AppColors.textMuted,
        type: BottomNavigationBarType.fixed,
        showUnselectedLabels: true,
      ),
    );
  }
}
