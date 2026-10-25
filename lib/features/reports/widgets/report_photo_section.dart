import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_spacing.dart';

class ReportPhotoSection extends StatefulWidget {
  final Function(File?) onImageSelected;

  const ReportPhotoSection({super.key, required this.onImageSelected});

  @override
  State<ReportPhotoSection> createState() => _ReportPhotoSectionState();
}

class _ReportPhotoSectionState extends State<ReportPhotoSection> {
  final ImagePicker _picker = ImagePicker();

  File? imageFile;
  bool _isOpeningCamera = false;

  Future<void> _showPermanentlyDeniedDialog() async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Camera Permission Required"),
          content: const Text(
            "Camera access is disabled. Please enable Camera permission in your device settings to take an incident photo.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await openAppSettings();
              },
              child: const Text("Open Settings"),
            ),
          ],
        );
      },
    );
  }

  void _showPermissionDeniedMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          "Camera permission is required to take an incident photo.",
        ),
        backgroundColor: Colors.orange,
      ),
    );
  }

  Future<void> takePhoto() async {
    if (_isOpeningCamera) return;

    setState(() {
      _isOpeningCamera = true;
    });

    try {
      var permissionStatus = await Permission.camera.status;

      if (permissionStatus.isRestricted) {
        _showPermissionDeniedMessage();
        return;
      }

      if (permissionStatus.isPermanentlyDenied) {
        await _showPermanentlyDeniedDialog();
        return;
      }

      if (!permissionStatus.isGranted) {
        permissionStatus = await Permission.camera.request();
      }

      if (permissionStatus.isPermanentlyDenied) {
        await _showPermanentlyDeniedDialog();
        return;
      }

      if (permissionStatus.isRestricted) {
        _showPermissionDeniedMessage();
        return;
      }

      if (!permissionStatus.isGranted) {
        final canRequestAgain =
            await Permission.camera.shouldShowRequestRationale;

        if (!canRequestAgain) {
          await _showPermanentlyDeniedDialog();
          return;
        }

        _showPermissionDeniedMessage();
        return;
      }

      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
      );

      if (image == null) return;

      final file = File(image.path);

      if (!mounted) return;
      setState(() {
        imageFile = file;
      });

      widget.onImageSelected(file);
    } catch (e) {
      debugPrint("Camera error: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Unable to open the camera. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isOpeningCamera = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.standard),

        child: Column(
          children: [
            if (imageFile != null)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.medium),
                  child: Image.file(
                    imageFile!,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) => Container(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxWidth * 9 / 16,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.subtleSurface,
                    borderRadius: BorderRadius.circular(AppRadii.medium),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.camera_alt_outlined,
                        size: 42,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(height: AppSpacing.small),
                      Text(
                        "Add a clear incident photo",
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: AppSpacing.standard),

            SizedBox(
              width: double.infinity,

              child: ElevatedButton.icon(
                onPressed: _isOpeningCamera ? null : takePhoto,

                icon: _isOpeningCamera
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.3),
                      )
                    : const Icon(Icons.camera_alt),

                label: Text(
                  _isOpeningCamera
                      ? "Opening Camera..."
                      : "Take Incident Photo",
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
