import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../reports/widgets/report_category_section.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final questions = <String, String>{
      'How do I submit a report?':
          'Choose Submit a Report, add a clear incident photo, select a category, describe the concern, and provide the required location and subdivision information. Review the form and submit. Existing location and reporting eligibility checks apply.',
      'What types of issues can I report?': ReportCategorySection.options.join(
        '\n',
      ),
      'What do Pending, In Progress, and Resolved mean?':
          'Pending: your report is awaiting action. In Progress: the concern is being addressed. Resolved: the report has been marked resolved with resolution proof.',
      'What is the daily report limit?':
          'Each citizen account can successfully submit five new reports per Philippine calendar day. The limit resets at midnight Philippine time (UTC+8). Removing or resolving reports does not restore used slots.',
      'How do I update my contact information?':
          'Open Profile, then Account Settings and Update Contact Information. You can edit your full name, contact number, and address, then save.',
      'How do I change my password?':
          'Open Profile, then Account Settings and Change Password. Enter your current password, a new password, and its confirmation.',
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
                  'How can we help you?',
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
