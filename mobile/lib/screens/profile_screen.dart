import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/app_preferences.dart';
import '../services/auth_service.dart';
import '../services/local_db.dart';
import '../services/notification_service.dart';
import '../services/profile_service.dart';
import '../theme/app_theme.dart';
import '../widgets/green_header.dart';
import '../widgets/profile_row.dart';
import 'auth/health_profile_setup_screen.dart';
import 'emergency_card_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.authService});

  final AuthService? authService;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileService _profileService =
      ProfileService(authService: widget.authService);

  HealthProfileData? _profile;
  String? _error;
  bool _loading = true;
  bool _notificationsEnabled = true;
  String? _avatarPath;

  @override
  void initState() {
    super.initState();
    _load();
    _loadNotificationPref();
    _loadAvatar();
  }

  Future<void> _loadAvatar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedAvatar = prefs.getString('tenaye.profile_avatar_path');
      if (mounted && savedAvatar != null && savedAvatar.isNotEmpty) {
        setState(() => _avatarPath = savedAvatar);
      }
    } catch (_) {}
  }

  Future<void> _pickLanguage() async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Default AI language'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'en'),
            child: const Text('English'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'am'),
            child: const Text('አማርኛ (Amharic)'),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    await AppPreferences.setLanguage(chosen);
    if (mounted) setState(() {});
  }

  Future<void> _editFaydaId() async {
    final controller = TextEditingController(text: AppPreferences.faydaId);
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Fayda ID (reference)'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Fayda ID',
            hintText: 'Optional reference number (stored locally)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || !mounted) return;
    await AppPreferences.setFaydaId(saved);
    if (mounted) setState(() {});
  }

  Future<void> _changePassword() async {
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    String? dialogError;
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Change password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentCtrl,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Current password'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nextCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New password (12+ characters)',
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(
                  dialogError!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      if (currentCtrl.text.isEmpty ||
                          nextCtrl.text.length < 12) {
                        setDialogState(() {
                          dialogError =
                              'Enter your current password and a 12+ character new password.';
                        });
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        dialogError = null;
                      });
                      try {
                        await (widget.authService ?? AuthService.instance)
                            .changePassword(
                          currentPassword: currentCtrl.text,
                          newPassword: nextCtrl.text,
                        );
                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        if (!mounted) return;
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(content: Text('Password updated.')),
                        );
                      } on AuthApiException catch (error) {
                        setDialogState(() {
                          submitting = false;
                          dialogError = error.message;
                        });
                      }
                    },
              child: Text(submitting ? 'Saving…' : 'Update'),
            ),
          ],
        ),
      ),
    );
    currentCtrl.dispose();
    nextCtrl.dispose();
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This permanently deletes your account, health profile, documents, medications, and reminders. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await (widget.authService ?? AuthService.instance).deleteAccount();
      await LocalDb.instance.clearAll();
      await AppPreferences.clear();
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
    } on AuthApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _loadNotificationPref() async {
    final enabled = await NotificationService.instance.isNotificationsEnabled();
    if (mounted) {
      setState(() => _notificationsEnabled = enabled);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _profileService.getProfile();
      await LocalDb.instance.saveProfile(profile.toJson());
      if (!mounted) return;
      setState(() => _profile = profile);
    } on ProfileApiException catch (error) {
      final cached = await LocalDb.instance.getProfile();
      if (!mounted) return;
      if (cached != null) {
        setState(() => _profile = HealthProfileData.fromJson(cached));
      } else {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => HealthProfileSetupScreen(
          authService: widget.authService,
          profileService: _profileService,
          initial: _profile,
          isEditing: true,
        ),
      ),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final user = (widget.authService ?? AuthService.instance).currentUser;

    return Scaffold(
      body: Column(
        children: [
          GreenHeader(
            title: 'Profile',
            subtitle: 'Your details and settings',
            child: _buildAvatarHeader(
              user?.fullName ?? 'Your name',
              user?.email ?? '',
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                  20, 16, 20, 24 + MediaQuery.paddingOf(context).bottom),
              children: [
                // Health information
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Health information',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (_profile != null)
                      TextButton(
                        onPressed: _edit,
                        child: const Text(
                          'Edit',
                          style: TextStyle(
                            color: AppColors.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildHealthCard(),
                const SizedBox(height: 16),
                if (_profile != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ProfileRow(
                      label: 'Emergency Health Card',
                      value: 'View & share PDF',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EmergencyCardScreen(
                              fullName: user?.fullName ?? 'Tenaye User',
                              email: user?.email ?? '',
                              profile: _profile!,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _buildSettingsCard(),
                const SizedBox(height: 20),
                _buildLogoutButton(context),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _deleteAccount,
                  style:
                      TextButton.styleFrom(foregroundColor: Colors.redAccent),
                  child: const Text('Delete account'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAvatar() async {
    if (kIsWeb) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        imageQuality: 85,
      );
      if (picked == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tenaye.profile_avatar_path', picked.path);
      if (mounted) setState(() => _avatarPath = picked.path);
    } catch (_) {}
  }

  Widget _buildAvatarHeader(String displayName, String displayEmail) {
    final hasAvatar =
        !kIsWeb && _avatarPath != null && File(_avatarPath!).existsSync();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: _pickAvatar,
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: AppColors.accentSoft,
                  backgroundImage:
                      hasAvatar ? FileImage(File(_avatarPath!)) : null,
                  child: hasAvatar
                      ? null
                      : const Icon(Icons.person,
                          color: AppColors.accent, size: 22),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.camera_alt,
                        size: 10, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  displayEmail,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration get _cardDecoration => BoxDecoration(
        color: AppColors.cardBackground,
        border: Border.all(color: AppColors.accentSoft, width: 1.5),
        borderRadius: BorderRadius.circular(16),
      );

  Widget _buildHealthCard() {
    if (_loading) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 36),
        decoration: _cardDecoration,
        child: const Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      );
    }

    if (_error != null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: _cardDecoration,
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _load,
              child: const Text('Try again',
                  style: TextStyle(color: AppColors.accent)),
            ),
          ],
        ),
      );
    }

    final profile = _profile ?? const HealthProfileData();
    const notSet = 'Not set';

    String join(List<String> items) =>
        items.isEmpty ? notSet : items.join(', ');

    String number(double? value, String unit) {
      if (value == null) return notSet;
      final text = value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toString();
      return '$text $unit';
    }

    String dateOfBirth() {
      final parsed = profile.dateOfBirth == null
          ? null
          : DateTime.tryParse(profile.dateOfBirth!);
      return parsed == null ? notSet : HealthProfileData.formatDate(parsed);
    }

    String contact() {
      final parts = [
        profile.emergencyContactName,
        profile.emergencyContactPhone
      ]
          .whereType<String>()
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .toList();
      return parts.isEmpty ? notSet : parts.join(' · ');
    }

    final relation = profile.emergencyContactRelation?.trim() ?? '';

    final rows = <Widget>[
      ProfileRow(
          label: 'Blood type',
          value: profile.bloodType ?? notSet,
          onTap: _edit),
      ProfileRow(
          label: 'Allergies', value: join(profile.allergies), onTap: _edit),
      ProfileRow(
          label: 'Existing conditions',
          value: join(profile.conditions),
          onTap: _edit),
      ProfileRow(label: 'Emergency contact', value: contact(), onTap: _edit),
      if (relation.isNotEmpty)
        ProfileRow(label: 'Relationship', value: relation, onTap: _edit),
      ProfileRow(label: 'Date of birth', value: dateOfBirth(), onTap: _edit),
      ProfileRow(
        label: 'Gender',
        value: HealthProfileData.genderLabels[profile.gender] ?? notSet,
        onTap: _edit,
      ),
      ProfileRow(
          label: 'Height', value: number(profile.heightCm, 'cm'), onTap: _edit),
      ProfileRow(
          label: 'Weight', value: number(profile.weightKg, 'kg'), onTap: _edit),
    ];

    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(const Divider(height: 1, color: AppColors.cardBorder));
      }
      children.add(rows[i]);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: _cardDecoration,
      child: Column(children: children),
    );
  }

  Widget _buildSettingsCard() {
    final fayda = AppPreferences.faydaId;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: _cardDecoration,
      child: Column(
        children: [
          ProfileRow(
            label: 'Language',
            value: AppPreferences.languageLabel,
            onTap: _pickLanguage,
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          ProfileRow(
            label: 'Fayda ID',
            value: fayda.isEmpty ? 'Not set' : fayda,
            onTap: _editFaydaId,
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          ProfileRow(
            label: 'Change password',
            value: '',
            onTap: _changePassword,
          ),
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
            value: _notificationsEnabled,
            activeColor: AppColors.accent,
            onChanged: (value) async {
              setState(() => _notificationsEnabled = value);
              await NotificationService.instance.setNotificationsEnabled(value);
              if (value) {
                await NotificationService.instance.requestPermissions();
                final meds = await LocalDb.instance.getMedications();
                final reminders = await LocalDb.instance.getReminders();
                await NotificationService.instance.syncReminders(
                  medications: meds,
                  reminders: reminders,
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context) {
    return OutlinedButton(
      onPressed: () async {
        try {
          await (widget.authService ?? AuthService.instance).logout();
          await LocalDb.instance.clearAll();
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
