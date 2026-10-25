import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';

class AdminHelpSupportScreen extends StatelessWidget {
  const AdminHelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const questions = <String, String>{
      'How do I review citizen reports?':
          'Open Report Management to review citizen reports. Use search and status filters, open Details for report information, or choose Map to view a report location.',
      "How do I update a report's status?":
          'Pending reports await action. Use Update to move an eligible report to In Progress while it is being addressed. To mark an In Progress report Resolved, provide the required resolution proof photo and confirm the existing resolution form.',
      'What can I do in User Management?':
          'Open User Management from Admin Profile to review anonymous citizen report activity. Select a citizen to open Citizen Activity and review report history and reporting suspension information. This is not a general citizen-account editing screen.',
      'How do temporary reporting suspensions work?':
          'In Citizen Activity, choose Temporarily Suspend Reporting and complete the existing reason and confirmation controls. Durations are 1 day for the first suspension, 7 days for the second, 30 days for the third, and 60 days for subsequent suspensions. Natural expiration restores reporting access.',
      'How do suspension explanations and manual lifting work?':
          'Predefined suspension reasons allow an optional explanation. Other requires an explanation. Explanations are limited to 500 characters. To manually lift an active suspension, enter the required reason for lifting, also limited to 500 characters, and confirm.',
      'How do I remove a report?':
          'For an eligible report, use the existing Remove Report action, select a removal reason, and confirm. Other requires an explanation. Removed reports remain in Removed Reports history; removal is not permanent deletion.',
      'How does the heatmap work?':
          'The map visualizes report density using green, yellow, and red intensity from lower to higher density. Included Pending, In Progress, and Resolved reports with location coordinates may contribute. Removed reports are excluded. Heatmap intensity indicates density, not report status.',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.standard),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Administrator guides and FAQs',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.standard),
                for (final entry in questions.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.medium),
                    child: Card(
                      child: ExpansionTile(
                        iconColor: AppColors.primary,
                        title: Text(entry.key),
                        childrenPadding: const EdgeInsets.all(
                          AppSpacing.standard,
                        ),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(entry.value),
                          ),
                        ],
                      ),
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
