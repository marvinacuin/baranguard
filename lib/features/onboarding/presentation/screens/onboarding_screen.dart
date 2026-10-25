import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isSaving = false;

  static const int _pageCount = 4;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw StateError('No authenticated user.');
      }

      await FirebaseFirestore.instance.collection('users').doc(user.uid).update(
        {'hasSeenOnboarding': true},
      );

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const DashboardScreen()),
      );
    } catch (error) {
      debugPrint('Onboarding completion error: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Unable to save your progress. Please check your connection and try again.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _nextPage() {
    _pageController.nextPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );
  }

  void _previousPage() {
    _pageController.previousPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLastPage = _currentPage == _pageCount - 1;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (page) => setState(() => _currentPage = page),
                  children: const [
                    _OnboardingPage(
                      icon: Icons.shield_outlined,
                      title: 'Welcome to BARANGUARD',
                      description:
                          'Report community sanitation and safety concerns quickly and easily.',
                    ),
                    _ReportIssuePage(),
                    _TrackReportPage(),
                    _OnboardingPage(
                      icon: Icons.notifications_active_outlined,
                      title: 'Stay Updated',
                      description:
                          'Receive notifications when the status of your report changes.',
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.standard,
                  AppSpacing.small,
                  AppSpacing.standard,
                  AppSpacing.standard,
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _pageCount,
                        (index) => AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: index == _currentPage ? 24 : 8,
                          height: 8,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: index == _currentPage
                                ? AppColors.primary
                                : AppColors.border,
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.standard),
                    Row(
                      children: [
                        Expanded(
                          child: _currentPage == 0
                              ? TextButton(
                                  onPressed: _isSaving
                                      ? null
                                      : _completeOnboarding,
                                  child: const Text('Skip'),
                                )
                              : OutlinedButton(
                                  onPressed: _isSaving ? null : _previousPage,
                                  child: const Text('Back'),
                                ),
                        ),
                        const SizedBox(width: AppSpacing.medium),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _isSaving
                                ? null
                                : isLastPage
                                ? _completeOnboarding
                                : _nextPage,
                            child: _isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                    ),
                                  )
                                : Text(isLastPage ? 'Get Started' : 'Next'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({
    required this.icon,
    required this.title,
    required this.description,
    this.content,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? content;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.large),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - AppSpacing.large * 2)
                  .clamp(0.0, double.infinity)
                  .toDouble(),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadii.large),
                      ),
                      child: Icon(icon, size: 58, color: AppColors.primary),
                    ),
                    const SizedBox(height: AppSpacing.xLarge),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: AppColors.primaryText,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    Text(
                      description,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.secondaryText,
                        height: 1.5,
                      ),
                    ),
                    if (content != null) ...[
                      const SizedBox(height: AppSpacing.large),
                      content!,
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReportIssuePage extends StatelessWidget {
  const _ReportIssuePage();

  @override
  Widget build(BuildContext context) {
    return const _OnboardingPage(
      icon: Icons.add_a_photo_outlined,
      title: 'Report Community Concerns',
      description:
          'Use BARANGUARD to report environmental sanitation and community safety concerns within Barangay Sto. Tomas.',
      content: _StepFlow(
        steps: [
          _FlowStep(Icons.photo_camera_outlined, 'Photo', AppColors.primary),
          _FlowStep(Icons.category_outlined, 'Category', AppColors.secondary),
          _FlowStep(Icons.notes_outlined, 'Description', AppColors.primary),
          _FlowStep(
            Icons.location_on_outlined,
            'Location',
            AppColors.secondary,
          ),
          _FlowStep(Icons.send_outlined, 'Submit', AppColors.primary),
        ],
      ),
    );
  }
}

class _TrackReportPage extends StatelessWidget {
  const _TrackReportPage();

  @override
  Widget build(BuildContext context) {
    return const _OnboardingPage(
      icon: Icons.track_changes_outlined,
      title: 'Track Your Report',
      description:
          'Follow the progress of your submitted reports from Pending to In Progress and Resolved.',
      content: _StepFlow(
        steps: [
          _FlowStep(Icons.schedule, 'Pending', AppColors.pending),
          _FlowStep(Icons.sync, 'In Progress', AppColors.inProgress),
          _FlowStep(Icons.check_circle_outline, 'Resolved', AppColors.resolved),
        ],
      ),
    );
  }
}

class _FlowStep {
  const _FlowStep(this.icon, this.label, this.color);

  final IconData icon;
  final String label;
  final Color color;
}

class _StepFlow extends StatelessWidget {
  const _StepFlow({required this.steps});

  final List<_FlowStep> steps;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var index = 0; index < steps.length; index++) ...[
            _StepChip(step: steps[index]),
            if (index < steps.length - 1)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.xSmall),
                child: Icon(
                  Icons.arrow_forward,
                  size: 18,
                  color: AppColors.secondaryText,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _StepChip extends StatelessWidget {
  const _StepChip({required this.step});

  final _FlowStep step;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.medium,
        vertical: AppSpacing.small,
      ),
      decoration: BoxDecoration(
        color: step.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: step.color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(step.icon, size: 18, color: step.color),
          const SizedBox(width: AppSpacing.xSmall),
          Text(
            step.label,
            style: TextStyle(
              color: step.color == AppColors.secondary
                  ? AppColors.primary
                  : AppColors.statusText(step.color),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
