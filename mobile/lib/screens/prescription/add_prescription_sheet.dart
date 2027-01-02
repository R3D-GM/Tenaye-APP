import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import '../../services/health_api_service.dart';
import '../../theme/app_theme.dart';
import 'prescription_preview_screen.dart';

final ImagePicker _picker = ImagePicker();

/// Opens the "Add a prescription" bottom sheet.
/// "Take a photo" opens the phone's camera and "Choose from gallery" opens
/// the photo library. The phone asks for permission the first time.
Future<void> showAddPrescriptionSheet(
  BuildContext context, {
  HealthApiService? api,
  VoidCallback? onComplete,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Add a document',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Prescription or lab result',
                style: TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              _SheetOption(
                icon: Icons.photo_camera_outlined,
                label: 'Take a photo',
                onTap: () => _pickPhoto(
                  context,
                  sheetContext,
                  ImageSource.camera,
                  api,
                  onComplete,
                ),
              ),
              const SizedBox(height: 10),
              _SheetOption(
                icon: Icons.photo_library_outlined,
                label: 'Choose from gallery',
                onTap: () => _pickPhoto(
                  context,
                  sheetContext,
                  ImageSource.gallery,
                  api,
                  onComplete,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Opens the camera or the gallery, then shows the preview screen.
Future<void> _pickPhoto(
  BuildContext context,
  BuildContext sheetContext,
  ImageSource source,
  HealthApiService? api,
  VoidCallback? onComplete,
) async {
  final messenger = ScaffoldMessenger.of(context);

  try {
    final XFile? photo = await _picker.pickImage(
      source: source,
      maxWidth: kIsWeb ? null : 2400,
      imageQuality: kIsWeb ? null : 85,
    );

    if (sheetContext.mounted) {
      Navigator.pop(sheetContext);
    }

    // The person closed the camera or the gallery without choosing
    if (photo == null) return;
    if (!context.mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrescriptionPreviewScreen(
          image: photo,
          api: api,
          onComplete: onComplete,
          // "Retake" goes back and opens the sheet again
          onRetake: () => showAddPrescriptionSheet(
            context,
            api: api,
            onComplete: onComplete,
          ),
        ),
      ),
    );
  } on PlatformException catch (error) {
    if (sheetContext.mounted) {
      Navigator.pop(sheetContext);
    }
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(_errorMessage(source, error)),
      ),
    );
  } catch (error) {
    if (sheetContext.mounted) {
      Navigator.pop(sheetContext);
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text('Could not open the photo: $error'),
      ),
    );
  }
}

String _errorMessage(ImageSource source, PlatformException error) {
  final code = error.code.toLowerCase();
  final denied = code.contains('denied') || code.contains('restricted');

  if (denied) {
    return source == ImageSource.camera
        ? 'Tenaye needs camera access to take a photo. Please allow it in your phone\'s Settings.'
        : 'Tenaye needs access to your photos. Please allow it in your phone\'s Settings.';
  }
  return 'Could not open the photo. Please try again.';
}

class _SheetOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SheetOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.cardBorder),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 22, color: AppColors.accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
