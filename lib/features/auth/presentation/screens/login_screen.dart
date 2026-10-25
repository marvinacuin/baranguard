import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../validation/auth_validator.dart';
import '../../widgets/email_field.dart';
import '../../widgets/password_field.dart';
import '../../widgets/login_button.dart';
import 'register_screen_v2.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'forgot_password_screen.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:baranguard/features/admin/presentation/screens/admin_main_screen.dart';
import 'package:baranguard/features/onboarding/presentation/screens/citizen_onboarding_gate.dart';
import 'package:baranguard/core/utils/app_error_message.dart';
import 'package:baranguard/core/auth/login_transition.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_radii.dart';
import 'package:baranguard/core/theme/app_spacing.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final AuthService _authService = AuthService();

  bool _obscurePassword = true;
  bool _isLoggingIn = false;

  final emailController = TextEditingController();

  final passwordController = TextEditingController();

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (_isLoggingIn) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoggingIn = true;
    });

    LoginTransition.inProgress = true;
    debugPrint('LOGIN SCREEN: login transition started');

    try {
      // Login using Firebase Authentication
      await _authService.login(
        email: emailController.text.trim(),
        password: passwordController.text,
      );
      debugPrint('LOGIN SCREEN: login service completed');

      // Get currently logged-in user
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        return;
      }

      debugPrint("AUTH UID: ${user.uid}");
      debugPrint("AUTH EMAIL: ${user.email}");
      // Get user's Firestore profile
      final userDocument = await FirebaseFirestore.instance
          .collection("users")
          .doc(user.uid)
          .get();

      // Make sure the profile exists
      if (!userDocument.exists) {
        await _authService.logout();

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("User profile not found."),
            backgroundColor: Colors.red,
          ),
        );

        return;
      }

      // Get user role
      final role = userDocument["role"];

      // Citizens must verify their email.
      // Admins do not need email verification here.
      if (role != "Admin") {
        final verified = await _authService.isEmailVerified();

        if (!mounted) return;

        if (!verified) {
          await _authService.logout();

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Please verify your email before logging in."),
              backgroundColor: Colors.orange,
            ),
          );

          return;
        }
      }

      if (!mounted) return;

      // Navigate according to role
      if (role == "Admin") {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const AdminMainScreen()),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const CitizenOnboardingGate()),
        );
      }
    } catch (e) {
      debugPrint('LOGIN SCREEN: login error');
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            appErrorMessage(e, fallback: "Unable to log in. Please try again."),
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      LoginTransition.inProgress = false;
      debugPrint('LOGIN SCREEN: login transition cleared');
      debugPrint('LOGIN SCREEN: finally reached');

      if (mounted) {
        setState(() {
          _isLoggingIn = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final logoSize = screenWidth < 360 ? 80.0 : 92.0;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.standard,
            AppSpacing.large,
            AppSpacing.standard,
            AppSpacing.xLarge,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  SizedBox(
                    width: logoSize,
                    height: logoSize,
                    child: Image.asset(
                      "assets/images/baranguard_logo.png",
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.small),
                  Text(
                    "BARANGUARD",
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xSmall),
                  Text(
                    "Protecting Barangay Sto. Tomas",
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xLarge),
                  Card(
                    color: AppColors.surface,
                    elevation: 3,
                    shadowColor: AppColors.primaryDark.withValues(alpha: 0.14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.large),
                      side: const BorderSide(color: AppColors.border),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(
                        screenWidth < 360
                            ? AppSpacing.standard
                            : AppSpacing.large,
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              "Welcome back",
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: AppColors.primaryText,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: AppSpacing.xSmall),
                            Text(
                              "Sign in to continue to your\nBARANGUARD account.",
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: AppColors.secondaryText,
                                    height: 1.4,
                                  ),
                            ),
                            const SizedBox(height: AppSpacing.large),
                            EmailField(
                              controller: emailController,
                              validator: AuthValidator.validateEmail,
                            ),
                            const SizedBox(height: AppSpacing.standard),
                            PasswordField(
                              controller: passwordController,
                              obscureText: _obscurePassword,
                              onToggle: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                              validator: AuthValidator.validatePassword,
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const ForgotPasswordScreen(),
                                    ),
                                  );
                                },
                                child: const Text("Forgot Password?"),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.small),
                            LoginButton(
                              onPressed: login,
                              isLoading: _isLoggingIn,
                            ),
                            const SizedBox(height: AppSpacing.large),
                            const Row(
                              children: [
                                Expanded(
                                  child: Divider(color: AppColors.border),
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: AppSpacing.medium,
                                  ),
                                  child: Text(
                                    "OR",
                                    style: TextStyle(
                                      color: AppColors.secondaryText,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(color: AppColors.border),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.small),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text("Don't have an account?"),
                                TextButton(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const RegisterScreenV2(),
                                      ),
                                    );
                                  },
                                  child: const Text("Register"),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  Text(
                    "Together, we keep our barangay\nsafe, clean, and peaceful.",
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.secondaryText,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
