import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../../splash/presentation/splash_screen.dart';
import 'onboarding_screen.dart';

class CitizenOnboardingGate extends StatefulWidget {
  const CitizenOnboardingGate({super.key});

  @override
  State<CitizenOnboardingGate> createState() => _CitizenOnboardingGateState();
}

class _CitizenOnboardingGateState extends State<CitizenOnboardingGate> {
  void _diag(String event) {
    if (kDebugMode) {
      debugPrint(
        '[BG_NAV_DIAG] ${DateTime.now().toIso8601String()} '
        'CitizenOnboardingGate#${identityHashCode(this)} $event',
      );
    }
  }

  late Future<bool> _completionFuture;

  @override
  void initState() {
    super.initState();
    _diag('initState');
    _diag('onboarding-future initialize');
    _completionFuture = _loadCompletionState();
  }

  Future<bool> _loadCompletionState() async {
    _diag('onboarding-future start');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('No authenticated user.');
    }

    final profile = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    _diag('onboarding-profile read completed exists=${profile.exists}');
    if (!profile.exists) {
      throw StateError('User profile not found.');
    }

    return profile.data()?['hasSeenOnboarding'] == true;
  }

  @override
  void dispose() {
    _diag('dispose');
    super.dispose();
  }

  void _retry() {
    _diag('onboarding retry requested');
    setState(() {
      _completionFuture = _loadCompletionState();
    });
  }

  @override
  Widget build(BuildContext context) {
    _diag('build');
    return FutureBuilder<bool>(
      future: _completionFuture,
      builder: (context, snapshot) {
        _diag(
          'onboarding-snapshot state=${snapshot.connectionState.name} '
          'hasData=${snapshot.hasData} hasError=${snapshot.hasError}',
        );
        if (snapshot.connectionState == ConnectionState.waiting) {
          _diag('splash branch=onboarding-wait');
          return const SplashScreen();
        }

        if (snapshot.hasError) {
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 52,
                        color: AppColors.error,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Unable to load your account setup. Please try again.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: _retry,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        _diag(
          'onboarding resolved destination=${snapshot.data == true ? 'Dashboard' : 'Onboarding'}',
        );
        return snapshot.data == true
            ? const DashboardScreen()
            : const OnboardingScreen();
      },
    );
  }
}
