import 'package:flutter/material.dart';
import '../../models/prescription_record.dart';
import '../../theme/app_theme.dart';
import '../../widgets/document_card.dart';

/// A confirmed prescription: its details plus a plain-language
/// "What this means" box that can switch between English and Amharic.
class ConfirmedRecordScreen extends StatefulWidget {
  final PrescriptionRecord record;

  const ConfirmedRecordScreen({super.key, required this.record});

  @override
  State<ConfirmedRecordScreen> createState() => _ConfirmedRecordScreenState();
}

class _ConfirmedRecordScreenState extends State<ConfirmedRecordScreen> {
  String _language = 'en'; // 'en' or 'am'

  // TODO: get these from HealthApiService.getExplanation(recordId, language)
  static const String _amoxicillinEn =
      'This is an antibiotic used to treat bacterial infections. Take it with food, and finish the full course even if you feel better.';
  static const String _amoxicillinAm =
      'ይህ ባክቴሪያ የሚያስከትላቸውን ኢንፌክሽኖች ለማከም የሚያገለግል አንቲባዮቲክ ነው። ከምግብ ጋር ይውሰዱት፣ ጥሩ ስሜት ቢሰማዎትም እንኳ ሙሉውን ኮርስ ይጨርሱ።';
  static const String _genericEn =
      'Your doctor prescribed this medicine. Take it exactly as written on the prescription, and ask your pharmacist if you have any questions.';
  static const String _genericAm =
      'ዶክተርዎ ይህንን መድኃኒት አዝዘዋል። በመድኃኒት ማዘዣው ላይ እንደተጻፈው በትክክል ይውሰዱት፣ ጥያቄ ካለዎት ፋርማሲስትዎን ይጠይቁ።';

  String get _explanation {
    final isAmoxicillin =
        widget.record.medicationName.toLowerCase().contains('amoxicillin');
    if (_language == 'am') return isAmoxicillin ? _amoxicillinAm : _genericAm;
    return isAmoxicillin ? _amoxicillinEn : _genericEn;
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final who = record.doctor.isEmpty ? '' : ' · ${record.doctor}';

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            // Title + status
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    record.displayName,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: RecordStatusChip(confirmed: true),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Confirmed on ${record.dateLabel}$who',
              style: const TextStyle(
                  fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),

            // Details card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                children: [
                  _detailRow('Frequency', Text(record.frequency, style: _valueStyle)),
                  const Divider(height: 1, color: AppColors.cardBorder),
                  _detailRow(
                    'Duration',
                    Text(record.duration.isEmpty ? '—' : record.duration,
                        style: _valueStyle),
                  ),
                  const Divider(height: 1, color: AppColors.cardBorder),
                  _detailRow(
                    'Source',
                    InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const _SourceDocumentScreen(),
                        ),
                      ),
                      child: const Text(
                        'View document',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // "What this means" + EN / AM switch
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'WHAT THIS MEANS',
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                _languageButton('en', 'EN'),
                _languageButton('am', 'AM'),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5F3),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _explanation,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'This is general information. Always follow your doctor\'s instructions.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  static const TextStyle _valueStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  Widget _detailRow(String label, Widget value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                  fontSize: 14, color: AppColors.textSecondary),
            ),
          ),
          Expanded(child: Align(alignment: Alignment.centerLeft, child: value)),
        ],
      ),
    );
  }

  Widget _languageButton(String code, String label) {
    final selected = _language == code;
    return InkWell(
      onTap: () => setState(() => _language = code),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}

/// The original photo of the prescription (placeholder for now).
class _SourceDocumentScreen extends StatelessWidget {
  const _SourceDocumentScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Original document')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.iconBubble,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.description_outlined,
                    size: 56, color: AppColors.textMuted),
                SizedBox(height: 10),
                Text(
                  'Prescription photo',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  '(placeholder, UI only)',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}