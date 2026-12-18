import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/profile_row.dart';

/// Health profile values remain mock data until the profile API is implemented.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.authService});

  final AuthService? authService;

  // --- Mock data — replace with real user data later ---
  static const String name = 'Rediet Girma';
  static const String email = 'rediet@email.com';
  static const String bloodType = 'O+';
  static const String allergies = 'Penicillin';
  static const String emergencyContact = 'Hana · 091...';
  static const String language = 'English';

  @override
  Widget build(BuildContext context) {
    final user = (authService ?? AuthService.instance).currentUser;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          children: [
            const Text(
              'Profile',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 20),
            _buildAvatarHeader(
              user?.fullName ?? name,
              user?.email ?? email,
            ),
            const SizedBox(height: 20),
            _buildInfoCard(),
            const SizedBox(height: 16),
            _buildSettingsCard(),
            const SizedBox(height: 20),
            _buildLogoutButton(context),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarHeader(String displayName, String displayEmail) {
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(
            color: AppColors.accentSoft,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.person, color: AppColors.accent, size: 26),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              displayName,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              displayEmail,
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        border: Border.all(color: AppColors.cardBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: const [
          ProfileRow(label: 'Blood type', value: bloodType),
          Divider(height: 1, color: AppColors.cardBorder),
          ProfileRow(label: 'Allergies', value: allergies),
          Divider(height: 1, color: AppColors.cardBorder),
          ProfileRow(label: 'Emergency contact', value: emergencyContact),
        ],
      ),
    );
  }

  Widget _buildSettingsCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        border: Border.all(color: AppColors.cardBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          const ProfileRow(label: 'Language', value: language),
          const Divider(height: 1, color: AppColors.cardBorder),
          _buildNotificationsRow(),
        ],
      ),
    );
  }

  Widget _buildNotificationsRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Notifications',
              style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
            ),
          ),
          Switch(
            value: true,
            activeColor: AppColors.accent,
            onChanged: (_) {}, // TODO: persist the notification preference
          ),
        ],
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context) {
    return OutlinedButton(
      onPressed: () async {
        try {
          await (authService ?? AuthService.instance).logout();
          if (!context.mounted) return;
          Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
        } on AuthApiException catch (error) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.message)),
          );
        }
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.redAccent,
        side: const BorderSide(color: Color(0xFFE7C9C9)),
        minimumSize: const Size.fromHeight(46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: const Text('Log out'),
    );
  }
}