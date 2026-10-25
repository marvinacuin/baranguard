import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import 'full_screen_report_image.dart';

class ResolutionProofSection extends StatelessWidget {
  final Map<String, dynamic> reportData;

  const ResolutionProofSection({super.key, required this.reportData});

  @override
  Widget build(BuildContext context) {
    final imageUrl = reportData["resolutionImageUrl"]?.toString() ?? "";
    if (reportData["status"] != "Resolved" || imageUrl.isEmpty) {
      return const SizedBox.shrink();
    }

    final note = reportData["resolutionNote"]?.toString().trim() ?? "";

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 12),
        const Text(
          "Resolution Proof",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.medium),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Semantics(
              button: true,
              label: 'Open resolution proof full screen',
              child: GestureDetector(
                onTap: () => FullScreenReportImage.open(context, imageUrl),
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      color: AppColors.subtleSurface,
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(strokeWidth: 2.5),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: AppColors.subtleSurface,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(16),
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          color: AppColors.secondaryText,
                        ),
                        SizedBox(height: 6),
                        Text("Unable to load resolution proof."),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            "Resolution Note",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 5),
          Text(note),
        ],
      ],
    );
  }
}
