import 'package:flutter/material.dart';
import '../../models/prescription_record.dart';
import '../../theme/app_theme.dart';
import 'confirmed_record_screen.dart';
import 'not_a_prescription_screen.dart';

/// "Review and confirm": the person checks every field the app read
/// from the prescription and can edit any of them.
/// Nothing is saved until they tap "Confirm record".
class ReviewConfirmScreen extends StatefulWidget {
  /// A record that is waiting for review (opened from Documents).
  /// When null, the screen shows example values from a fresh photo.
  final PrescriptionRecord? initial;

  const ReviewConfirmScreen({super.key, this.initial});

  @override
  State<ReviewConfirmScreen> createState() => _ReviewConfirmScreenState();
}

class _ReviewConfirmScreenState extends State<ReviewConfirmScreen> {
  late final TextEditingController _name;
  late final TextEditingController _dosage;
  late final TextEditingController _frequency;
  late final TextEditingController _duration;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    // TODO: replace these example values with what the backend reads from the photo
    _name = TextEditingController(text: initial?.medicationName ?? 'Amoxicillin');
    _dosage = TextEditingController(text: initial?.dosage ?? '500mg');
    _frequency =
        TextEditingController(text: initial?.frequency ?? 'Twice a day');
    _duration = TextEditingController(text: initial?.duration ?? '7 days');
  }

  @override
  void dispose() {
    _name.dispose();
    _dosage.dispose();
    _frequency.dispose();
    _duration.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter the medication name.')),
      );
      return;
    }

    // TODO: save with HealthApiService.confirmRecord(recordId, confirmedJson)
    final initial = widget.initial;
    final record = PrescriptionRecord(
      medicationName: _name.text.trim(),
      dosage: _dosage.text.trim(),
      frequency: _frequency.text.trim(),
      duration: _duration.text.trim(),
      doctor: initial?.doctor ?? '',
      facility: initial?.facility ?? '',
      dateLabel: initial?.dateLabel ?? PrescriptionRecord.todayLabel(),
      confirmed: true,
    );

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => ConfirmedRecordScreen(record: record)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Review and confirm')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Note
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Icon(Icons.info_outline,
                        size: 20, color: AppColors.accentDark),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Check every field before confirming. Nothing is saved to your record until you confirm.',
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.4,
                          color: AppColors.accentDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              _buildField('Medication name', _name),
              _buildField('Dosage', _dosage),
              _buildField('Frequency', _frequency),
              _buildField('Duration', _duration),
              const SizedBox(height: 10),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Confirm record',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotAPrescriptionScreen(),
                    ),
                  ),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary),
                  child: const Text(
                    'Not a prescription?',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            style: const TextStyle(fontSize: 16, color: AppColors.textPrimary),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              suffixIcon: const Icon(Icons.edit_outlined,
                  size: 20, color: AppColors.textMuted),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    const BorderSide(color: AppColors.accent, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}