import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/auth/login_transition.dart';
import '../../../../core/auth/logout_transition.dart';
import '../../../../core/auth/registration_transition.dart';
import '../../../../core/utils/app_error_message.dart';
import '../../../admin/presentation/screens/admin_main_screen.dart';
import '../../../onboarding/presentation/screens/citizen_onboarding_gate.dart';
import '../../../splash/presentation/splash_screen.dart';
import 'login_screen.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  void _diag(String event) {
    if (kDebugMode) {
      debugPrint(
        '[BG_NAV_DIAG] ${DateTime.now().toIso8601String()} '
        'AuthWrapper#${identityHashCode(this)} $event',
      );
    }
  }

  late final Stream<User?> _authStateChanges;
  late final Timer _minimumSplashTimer;
  bool _showMinimumSplash = true;
  Future<Widget>? _routeFuture;
  String? _routeUserId;
  Widget? _authenticatedRoute;

  @override
  void initState() {
    super.initState();
    _diag('initState');
    _authStateChanges = FirebaseAuth.instance.authStateChanges();
    _minimumSplashTimer = Timer(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      _diag('minimum-splash timer completed');
      setState(() {
        _showMinimumSplash = false;
      });
    });
  }

  @override
  void dispose() {
    _diag('dispose');
    _minimumSplashTimer.cancel();
    super.dispose();
  }

  Future<Widget> _resolveRoute(User user) async {
    _diag('route-future start');
    final userDocument = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    _diag('route-profile read completed exists=${userDocument.exists}');
    if (!userDocument.exists) {
      await FirebaseAuth.instance.signOut();
      return const LoginScreen();
    }

    final userData = userDocument.data();
    final role = userData?['role'];

    if (role == 'Admin') {
      _diag('route-future resolved destination=AdminMainScreen');
      return const AdminMainScreen();
    }

    if (!user.emailVerified) {
      await FirebaseAuth.instance.signOut();
      return const LoginScreen();
    }

    _diag('route-future resolved destination=CitizenOnboardingGate');
    return const CitizenOnboardingGate();
  }

  Future<Widget> _routeFor(User user) {
    if (_routeFuture == null || _routeUserId != user.uid) {
      _diag('route-future create same-account=${_routeUserId == user.uid}');
      _routeUserId = user.uid;
      _routeFuture = _resolveRoute(user);
    }
    return _routeFuture!;
  }

  void _retry(User user) {
    _diag('route retry requested');
    setState(() {
      _routeUserId = user.uid;
      _routeFuture = _resolveRoute(user);
    });
  }

  Widget _buildAuthenticatedRoute(User? user) {
    return FutureBuilder<Widget>(
      future: _routeFuture,
      builder: (context, routeSnapshot) {
        _diag(
          'route-snapshot state=${routeSnapshot.connectionState.name} '
          'hasData=${routeSnapshot.hasData} hasError=${routeSnapshot.hasError}',
        );
        if (routeSnapshot.connectionState == ConnectionState.waiting) {
          _diag('splash branch=route-future-wait');
          return const SplashScreen();
        }

        if (routeSnapshot.hasError) {
          debugPrint('Authentication routing error: ${routeSnapshot.error}');
          return _AuthErrorScreen(
            error: routeSnapshot.error!,
            onRetry: user == null ? null : () => _retry(user),
          );
        }

        final route = routeSnapshot.data ?? _authenticatedRoute;
        if (route != null) {
          _authenticatedRoute = route;
        }
        return route ?? const LoginScreen();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    _diag(
      'build minimumSplash=$_showMinimumSplash routeCached=${_routeFuture != null}',
    );
    final authContent = StreamBuilder<User?>(
      stream: _authStateChanges,
      builder: (context, snapshot) {
        _diag(
          'auth-snapshot state=${snapshot.connectionState.name} '
          'hasUser=${snapshot.data != null} hasError=${snapshot.hasError}',
        );
        if (snapshot.hasError) {
          debugPrint('Authentication state error: ${snapshot.error}');
          return _AuthErrorScreen(error: snapshot.error!);
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          _diag('splash branch=auth-stream-wait');
          return const SplashScreen();
        }

        final user = snapshot.data;
        if (user == null) {
          if (LogoutTransition.inProgress && _routeFuture != null) {
            return _buildAuthenticatedRoute(null);
          }
          _routeFuture = null;
          _routeUserId = null;
          _authenticatedRoute = null;
          return const LoginScreen();
        }

        if (RegistrationTransition.inProgress) {
          debugPrint(
            'AUTH WRAPPER: registration active, skipping route resolution',
          );
          return const LoginScreen();
        }

        if (LoginTransition.inProgress) {
          debugPrint('AUTH WRAPPER: login active, skipping route resolution');
          return const LoginScreen();
        }

        _routeFor(user);
        return _buildAuthenticatedRoute(user);
      },
    );

    if (_showMinimumSplash) _diag('splash branch=startup-overlay');
    return Stack(
      children: [
        authContent,
        if (_showMinimumSplash) const Positioned.fill(child: SplashScreen()),
      ],
    );
  }
}

class _AuthErrorScreen extends StatelessWidget {
  final Object error;
  final VoidCallback? onRetry;

  const _AuthErrorScreen({required this.error, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 52, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  appErrorMessage(
                    error,
                    fallback: 'Unable to load your account. Please try again.',
                  ),
                  textAlign: TextAlign.center,
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
