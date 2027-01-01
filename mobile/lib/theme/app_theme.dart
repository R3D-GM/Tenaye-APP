import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  // Brand colors (Light, airy liquid-glass sky palette)
  static const Color accent = Color(0xFF2B6CB0); // Lighter sky-navy
  static const Color accentDark =
      Color(0xFF1E4E8C); // Soft medium-navy for gradients
  static const Color accentSoft = Color(0xFFEBF4FF); // Very light sky-ice tint
  static const Color glassTint = Color(0xFFAAC0E1); // Periwinkle glass tint

  // Text colors
  static const Color textPrimary = Color(0xFF1A2B49); // Soft slate-navy
  static const Color textSecondary = Color(0xFF5A7194); // Light slate-blue
  static const Color textMuted = Color(0xFF8FA3C0); // Soft muted blue-gray

  // Backgrounds & Borders
  static const Color background =
      Color(0xFFF5FEFF); // Crisp ice-white background
  static const Color cardBackground = Color(0xB8FFFFFF); // Airy frosted glass
  static const Color cardBorder = Color(0x99FFFFFF); // Bright glass edge
  static const Color iconBubble = Color(0xFFEFF6FF);

  // Warning / "needs review" colors
  static const Color warningBackground = Color(0xFFFBF1DC);
  static const Color warningBorder = Color(0xFFEEDBAE);
  static const Color warningText = Color(0xFF5A4A1E);
  static const Color warningIcon = Color(0xFF9A7B2E);
}

class AppTheme {
  static ThemeData get light {
    return ThemeData(
      primaryColor: AppColors.accent,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: 'Roboto', // Change this later if you have a custom font
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        iconTheme: IconThemeData(color: AppColors.textPrimary),
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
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
