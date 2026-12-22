import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../theme/app_theme.dart';
import 'review_confirm_screen.dart';
import 'unreadable_document_screen.dart';

/// Change this to true to preview the "We couldn't read this document" screen.
const bool kSimulateReadFailure = false;

/// "Reading your prescription" loading screen.
/// UI only: it waits 3 seconds, then opens the review screen
/// (or the "couldn't read" screen when kSimulateReadFailure is true).
/// TODO: upload [image] and read it with HealthApiService instead of the timer.
class ReadingPrescriptionScreen extends StatefulWidget {
  final XFile image;
  final VoidCallback onRetake;

  const ReadingPrescriptionScreen({
    super.key,
    required this.image,
    required this.onRetake,
  });

  @override
  State<ReadingPrescriptionScreen> createState() =>
      _ReadingPrescriptionScreenState();
}

class _ReadingPrescriptionScreenState extends State<ReadingPrescriptionScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;
      final Widget next = kSimulateReadFailure
          ? UnreadableDocumentScreen(onRetake: widget.onRetake)
          : const ReviewConfirmScreen();
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => next),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: CircularProgressIndicator(
                    strokeWidth: 4,
                    color: AppColors.accent,
                  ),
                ),
                SizedBox(height: 28),
                Text(
                  'Reading your prescription',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'This usually takes a few seconds',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}