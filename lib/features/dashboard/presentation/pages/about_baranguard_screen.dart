import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';

class AboutBaranguardScreen extends StatelessWidget {
  const AboutBaranguardScreen({super.key});

  Widget _section(
    BuildContext context,
    String title,
    String text, {
    Widget? content,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.standard),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.standard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: AppColors.primary),
            ),
            const SizedBox(height: AppSpacing.small),
            content ?? Text(text),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('About BARANGUARD')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.standard),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'BARANGUARD',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.small),
              const Text(
                'Real-Time Heatmap Monitoring and Environmental Sanitation and Safety Reporting System',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.large),
              _section(
                context,
                'Our Purpose',
                'BARANGUARD helps citizens report environmental sanitation and safety concerns in Barangay Sto. Tomas, Bi\u00f1an, Laguna, and supports barangay response and report monitoring.',
              ),
              _section(
                context,
                'Key Features',
                'Submit and track reports\nReal-time heatmap monitoring\nVerified citizen reporting\nReport status notifications',
              ),
              _section(
                context,
                'Developed For',
                'Barangay Sto. Tomas, Bi\u00f1an City, Laguna',
              ),
              _section(
                context,
                'Development Team',
                '',
                content: const Text.rich(
                  TextSpan(
                    style: TextStyle(fontWeight: FontWeight.normal),
                    children: [
                      TextSpan(
                        text: 'ACUIN, MARVIN T.',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextSpan(text: '\nLead Developer\n\n'),
                      TextSpan(
                        text: 'FAMINIALAGAO, JULIA SOFFIA B.',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextSpan(text: '\nDocumentation Specialist\n\n'),
                      TextSpan(
                        text: 'OSIT, MIGUEL RAMSES P.',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextSpan(text: '\nQuality Assurance & Testing'),
                    ],
                  ),
                ),
              ),
              _section(
                context,
                'Capstone Project',
                'BS Information Technology\nSan Pedro College of Business Administration\nCapstone Project',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
