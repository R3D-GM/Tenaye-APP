import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One label/value row in the Profile screen's info list
/// (Blood type, Allergies, Emergency contact, Language, etc.).
class ProfileRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;

  const ProfileRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap ?? () {}, // TODO: open the edit screen for this field
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style:
                    const TextStyle(fontSize: 14, color: AppColors.textPrimary),
              ),
            ),
            Text(
              value,
              style:
                  const TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right,
                size: 18, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
