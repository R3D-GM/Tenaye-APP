import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'review_confirm_screen.dart';

/// "Reading your prescription" loading screen.
/// UI only: it waits 3 seconds, then opens the review screen.
/// TODO: replace the timer with the real call to the backend that reads the photo.
class ReadingPrescriptionScreen extends StatefulWidget {
  const ReadingPrescriptionScreen({super.key});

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
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const ReviewConfirmScreen()),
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