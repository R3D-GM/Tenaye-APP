import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/profile_service.dart';
import '../../theme/app_theme.dart';
import '../main_layout.dart';
import '../../widgets/app_bar_logo.dart';

/// The health profile form. It has two uses:
///  - right after sign in or sign up ("Step 2 of 2"), and
///  - from the Profile tab, to edit the saved details (isEditing: true).
class HealthProfileSetupScreen extends StatefulWidget {
  const HealthProfileSetupScreen({
    super.key,
    this.authService,
    this.profileService,
    this.initial,
    this.isEditing = false,
  });

  final AuthService? authService;
  final ProfileService? profileService;

  /// The details already saved (when editing).
  final HealthProfileData? initial;
  final bool isEditing;

  @override
  State<HealthProfileSetupScreen> createState() =>
      _HealthProfileSetupScreenState();
}

class _HealthProfileSetupScreenState extends State<HealthProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();

  final _dobController = TextEditingController();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _allergiesController = TextEditingController();
  final _conditionsController = TextEditingController();
  final _contactNameController = TextEditingController();
  final _contactPhoneController = TextEditingController();
  final _contactRelationController = TextEditingController();

  String? _bloodType;
  String? _gender;
  DateTime? _dateOfBirth;

  bool _saving = false;
  String? _error;

  late final ProfileService _service =
      widget.profileService ?? ProfileService(authService: widget.authService);

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial == null) return;

    _bloodType = initial.bloodType;
    _gender = initial.gender;
    if (initial.dateOfBirth != null) {
      _dateOfBirth = DateTime.tryParse(initial.dateOfBirth!);
      if (_dateOfBirth != null) {
        _dobController.text = HealthProfileData.formatDate(_dateOfBirth!);
      }
    }
    _heightController.text = _formatNumber(initial.heightCm);
    _weightController.text = _formatNumber(initial.weightKg);
    _allergiesController.text = initial.allergies.join(', ');
    _conditionsController.text = initial.conditions.join(', ');
    _contactNameController.text = initial.emergencyContactName ?? '';
    _contactPhoneController.text = initial.emergencyContactPhone ?? '';
    _contactRelationController.text = initial.emergencyContactRelation ?? '';
  }

  @override
  void dispose() {
    _dobController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _allergiesController.dispose();
    _conditionsController.dispose();
    _contactNameController.dispose();
    _contactPhoneController.dispose();
    _contactRelationController.dispose();
    super.dispose();
  }

  String _formatNumber(double? value) {
    if (value == null) return '';
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
  }

  /// "Penicillin, Peanuts" becomes ["Penicillin", "Peanuts"]
  List<String> _splitList(String text) {
    return text
        .split(RegExp(r'[,;\n፣]'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  double? _parseNumber(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed.replaceAll(',', '.'));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dateOfBirth = picked;
      _dobController.text = HealthProfileData.formatDate(picked);
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;

    final data = HealthProfileData(
      dateOfBirth: _dateOfBirth == null
          ? null
          : HealthProfileData.toIsoDate(_dateOfBirth!),
      gender: _gender,
      heightCm: _parseNumber(_heightController.text),
      weightKg: _parseNumber(_weightController.text),
      bloodType: _bloodType,
      allergies: _splitList(_allergiesController.text),
      conditions: _splitList(_conditionsController.text),
      emergencyContactName: _contactNameController.text,
      emergencyContactPhone: _contactPhoneController.text,
      emergencyContactRelation: _contactRelationController.text,
    );

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.saveProfile(data);
      if (!mounted) return;
      if (widget.isEditing) {
        Navigator.of(context).pop(true);
      } else {
        _openHome();
      }
    } on ProfileApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => MainLayoutWrapper(authService: widget.authService),
      ),
      (_) => false,
    );
  }

  // ---------- Look ----------

  InputDecoration _decoration(String hint, {Widget? suffixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 15),
      filled: true,
      fillColor: Colors.white,
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _field(String label, Widget input) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_label(label), input],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 14),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  String? _numberValidator(String? value, double max, String name) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final number = _parseNumber(text);
    if (number == null || number <= 0 || number > max) {
      return 'Enter a valid $name';
    }
    return null;
  }

  String? _phoneValidator(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    final onlyAllowed = RegExp(r'^[0-9+\-\s()]+$').hasMatch(text);
    if (!onlyAllowed || digits.length < 7) return 'Enter a valid phone number';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.isEditing;

    return Scaffold(
      appBar: editing
          ? AppBar(
              title: const Text('Edit health profile'),
              actions: const [AppBarLogo()])
          : null,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, editing ? 8 : 28, 24, 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!editing) ...[
                  const Text(
                    'STEP 2 OF 2',
                    style: TextStyle(
                      fontSize: 11.5,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your health profile',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                const Text(
                  'Helps us personalize your records. You can change this any time in your Profile.',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),

                // ----- About you -----
                _sectionTitle('About you'),
                _field(
                  'Blood type',
                  DropdownButtonFormField<String>(
                    value: _bloodType,
                    isExpanded: true,
                    hint: const Text('Select blood type'),
                    decoration: _decoration('Select blood type'),
                    items: HealthProfileData.bloodTypes
                        .map((type) =>
                            DropdownMenuItem(value: type, child: Text(type)))
                        .toList(),
                    onChanged: (value) => setState(() => _bloodType = value),
                  ),
                ),
                _field(
                  'Date of birth',
                  TextFormField(
                    controller: _dobController,
                    readOnly: true,
                    onTap: _pickDate,
                    decoration: _decoration(
                      'Select date of birth',
                      suffixIcon: const Icon(Icons.calendar_today_outlined,
                          size: 20, color: AppColors.textMuted),
                    ),
                  ),
                ),
                _field(
                  'Gender',
                  DropdownButtonFormField<String>(
                    value: _gender,
                    isExpanded: true,
                    hint: const Text('Select gender'),
                    decoration: _decoration('Select gender'),
                    items: HealthProfileData.genderLabels.entries
                        .map((entry) => DropdownMenuItem(
                            value: entry.key, child: Text(entry.value)))
                        .toList(),
                    onChanged: (value) => setState(() => _gender = value),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _field(
                        'Height (cm)',
                        TextFormField(
                          controller: _heightController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: _decoration('e.g. 170'),
                          validator: (value) =>
                              _numberValidator(value, 300, 'height'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _field(
                        'Weight (kg)',
                        TextFormField(
                          controller: _weightController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: _decoration('e.g. 65'),
                          validator: (value) =>
                              _numberValidator(value, 500, 'weight'),
                        ),
                      ),
                    ),
                  ],
                ),

                // ----- Medical -----
                _sectionTitle('Medical'),
                _field(
                  'Allergies',
                  TextFormField(
                    controller: _allergiesController,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration('e.g. Penicillin, Peanuts'),
                  ),
                ),
                _field(
                  'Existing conditions',
                  TextFormField(
                    controller: _conditionsController,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration('e.g. Asthma, Diabetes'),
                  ),
                ),

                // ----- Emergency contact -----
                _sectionTitle('Emergency contact'),
                _field(
                  'Name',
                  TextFormField(
                    controller: _contactNameController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration('Full name'),
                  ),
                ),
                _field(
                  'Phone number',
                  TextFormField(
                    controller: _contactPhoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration('e.g. 0911 000 000'),
                    validator: _phoneValidator,
                  ),
                ),
                _field(
                  'Relationship',
                  TextFormField(
                    controller: _contactRelationController,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    decoration: _decoration('e.g. Sister'),
                  ),
                ),

                if (_error != null) ...[
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                  const SizedBox(height: 12),
                ],

                const SizedBox(height: 4),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          editing ? 'Save' : 'Save and continue',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                ),
                if (!editing)
                  TextButton(
                    onPressed: _saving ? null : _openHome,
                    style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSecondary),
                    child: const Text('Skip for now'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
