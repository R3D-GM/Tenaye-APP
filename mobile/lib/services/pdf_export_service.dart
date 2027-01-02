import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/prescription_record.dart';
import 'profile_service.dart';

/// Builds and shares PDF summaries for the Emergency Health Card and
/// confirmed prescription records.
class PdfExportService {
  PdfExportService._();

  static Future<void> shareEmergencyCard({
    required String fullName,
    required String email,
    required HealthProfileData profile,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#0F766E'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'TENAYE EMERGENCY HEALTH CARD',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    fullName,
                    style: const pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 14,
                    ),
                  ),
                  if (email.isNotEmpty)
                    pw.Text(
                      email,
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            _pdfRow('Blood Type', profile.bloodType ?? 'Not set'),
            _pdfRow(
              'Allergies',
              profile.allergies.isEmpty
                  ? 'None listed'
                  : profile.allergies.join(', '),
            ),
            _pdfRow(
              'Conditions',
              profile.conditions.isEmpty
                  ? 'None listed'
                  : profile.conditions.join(', '),
            ),
            _pdfRow('Date of Birth', profile.dateOfBirth ?? 'Not set'),
            _pdfRow(
              'Gender',
              HealthProfileData.genderLabels[profile.gender] ?? 'Not set',
            ),
            _pdfRow(
              'Height / Weight',
              '${profile.heightCm?.toString() ?? '—'} cm / ${profile.weightKg?.toString() ?? '—'} kg',
            ),
            pw.Divider(),
            pw.SizedBox(height: 8),
            pw.Text(
              'Emergency Contact',
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 6),
            _pdfRow('Name', profile.emergencyContactName ?? 'Not set'),
            _pdfRow('Phone', profile.emergencyContactPhone ?? 'Not set'),
            _pdfRow(
              'Relationship',
              profile.emergencyContactRelation ?? 'Not set',
            ),
          ],
        ),
      ),
    );

    final bytes = await doc.save();
    await _sharePdfBytes(
        bytes, 'tenaye_emergency_card.pdf', 'Tenaye Emergency Health Card');
  }

  static Future<void> sharePrescriptionRecord({
    required PrescriptionRecord record,
    String? explanation,
  }) async {
    final doc = pw.Document();
    final isLab = record.isLabReport;
    final meds = record.confirmedJson?['medications'] is List
        ? record.confirmedJson!['medications'] as List
        : const [];
    final tests = record.confirmedJson?['test_results'] is List
        ? record.confirmedJson!['test_results'] as List
        : record.testResults;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              isLab
                  ? 'Tenaye — Confirmed Lab Report'
                  : 'Tenaye — Confirmed Prescription',
              style: pw.TextStyle(
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex('#0F766E'),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Text('Confirmed: ${record.dateLabel}'),
            if (isLab && record.sampleDate.isNotEmpty)
              pw.Text('Sample date: ${record.sampleDate}'),
            if (record.facility.isNotEmpty)
              pw.Text(
                isLab
                    ? 'Laboratory: ${record.facility}'
                    : 'Facility: ${record.facility}',
              ),
            pw.SizedBox(height: 16),
            if (isLab) ...[
              pw.Text(
                'Test Results',
                style:
                    pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 8),
              if (tests.isEmpty)
                pw.Text('No test results recorded.')
              else
                for (final test in tests.whereType<Map>())
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 8),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          '${test['test_name'] ?? 'Test'}: '
                          '${[test['value'], test['unit']].whereType<Object>().map((e) => e.toString().trim()).where((s) => s.isNotEmpty).join(' ')}'
                              .trim(),
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        if ([
                          test['reference_range'],
                          test['status'],
                          test['uncertainty'],
                        ]
                            .whereType<Object>()
                            .map((e) => e.toString().trim())
                            .any((s) => s.isNotEmpty))
                          pw.Text(
                            [
                              if (test['reference_range'] != null &&
                                  test['reference_range']
                                      .toString()
                                      .trim()
                                      .isNotEmpty)
                                'Ref: ${test['reference_range']}',
                              if (test['status'] != null &&
                                  test['status'].toString().trim().isNotEmpty)
                                'Status: ${test['status']}',
                              if (test['uncertainty'] != null &&
                                  test['uncertainty']
                                      .toString()
                                      .trim()
                                      .isNotEmpty)
                                test['uncertainty'].toString().trim(),
                            ].join(' · '),
                          ),
                      ],
                    ),
                  ),
            ] else ...[
              pw.Text(
                'Medications',
                style:
                    pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 8),
              if (meds.isEmpty)
                _pdfRow(record.displayName,
                    '${record.frequency} ${record.duration}'.trim())
              else
                for (final med in meds.whereType<Map>())
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 8),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          '${med['name'] ?? ''} ${med['dosage'] ?? ''}'.trim(),
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.Text(
                          [
                            med['frequency'],
                            med['duration'],
                            med['instructions']
                          ]
                              .whereType<String>()
                              .where((s) => s.trim().isNotEmpty)
                              .join(' · '),
                        ),
                      ],
                    ),
                  ),
            ],
            if (explanation != null && explanation.trim().isNotEmpty) ...[
              pw.Divider(),
              pw.SizedBox(height: 8),
              pw.Text(
                'Plain-language explanation',
                style:
                    pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 6),
              pw.Text(explanation),
              pw.SizedBox(height: 10),
              pw.Text(
                'This is general information, not medical advice. Always follow your doctor\'s instructions.',
                style:
                    const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
              ),
            ],
          ],
        ),
      ),
    );

    final bytes = await doc.save();
    await _sharePdfBytes(
      bytes,
      isLab ? 'tenaye_lab_report.pdf' : 'tenaye_prescription.pdf',
      isLab ? 'Tenaye Confirmed Lab Report' : 'Tenaye Confirmed Prescription',
    );
  }

  static pw.Widget _pdfRow(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 130,
              child: pw.Text(
                label,
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.Expanded(child: pw.Text(value)),
          ],
        ),
      );

  static Future<void> _sharePdfBytes(
    Uint8List bytes,
    String filename,
    String subject,
  ) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'application/pdf',
            name: filename,
          ),
        ],
        subject: subject,
      ),
    );
  }
}
