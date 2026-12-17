import 'package:flutter/material.dart';

class AppColors {
  // Brand colors
  static const Color accent = Color(0xFF0F766E); // A professional teal
  static const Color accentSoft = Color(0xFFCCFBF1); // Light teal background
  
  // Text colors
  static const Color textPrimary = Color(0xFF1E293B); // Dark slate
  static const Color textSecondary = Color(0xFF64748B); // Gray
  static const Color textMuted = Color(0xFF94A3B8); // Light gray
  
  // Backgrounds & Borders
  static const Color cardBackground = Colors.white;
  static const Color cardBorder = Color(0xFFE2E8F0);
  static const Color iconBubble = Color(0xFFF1F5F9);
}

class AppTheme {
  static ThemeData get light {
    return ThemeData(
      primaryColor: AppColors.accent,
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      fontFamily: 'Roboto', // Change this later if you have a custom font
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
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