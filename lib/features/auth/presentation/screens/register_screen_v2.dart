import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:baranguard/core/services/sto_tomas_geofence_service.dart';
import 'package:baranguard/core/utils/app_error_message.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_radii.dart';
import 'package:baranguard/core/theme/app_spacing.dart';
import 'package:baranguard/core/auth/registration_transition.dart';

import '../../services/auth_service.dart';

import '../../widgets/create_account_button.dart';
import '../../widgets/privacy_policy_section.dart';
import '../../widgets/register_account_section.dart';
import '../../widgets/register_personal_section.dart';

class RegisterScreenV2 extends StatefulWidget {
  const RegisterScreenV2({super.key});

  @override
  State<RegisterScreenV2> createState() => _RegisterScreenV2State();
}

class _RegisterScreenV2State extends State<RegisterScreenV2> {
  final formKey = GlobalKey<FormState>();

  // Controllers
  final AuthService authService = AuthService();
  final fullNameController = TextEditingController();
  final addressController = TextEditingController();
  final contactController = TextEditingController();
  final birthDateController = TextEditingController();

  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  bool obscurePassword = true;
  bool obscureConfirmPassword = true;

  bool agree = false;
  bool isRegistering = false;
  bool _locationVerified = false;
  bool _isVerifyingLocation = false;
  String? _locationVerificationError;

  bool get _requiresLocationVerification =>
      StoTomasGeofenceService.enableStoTomasGeofence && !_locationVerified;

  int userAge = 0;

  @override
  void dispose() {
    fullNameController.dispose();
    addressController.dispose();
    contactController.dispose();
    birthDateController.dispose();

    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();

    super.dispose();
  }

  Future<void> selectBirthDate() async {
    DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime(2005, 1, 1),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );

    if (pickedDate != null) {
      final today = DateTime.now();

      int age = today.year - pickedDate.year;

      if (today.month < pickedDate.month ||
          (today.month == pickedDate.month && today.day < pickedDate.day)) {
        age--;
      }

      setState(() {
        userAge = age;

        birthDateController.text =
            "${pickedDate.month}/${pickedDate.day}/${pickedDate.year}";
      });
    }
  }

  Future<void> _verifyLocation() async {
    if (_isVerifyingLocation || !_requiresLocationVerification) return;
    setState(() {
      _isVerifyingLocation = true;
      _locationVerificationError = null;
    });
    try {
      await StoTomasGeofenceService.validateRegistration();
      if (!mounted) return;
      setState(() {
        _locationVerified = true;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Location verified.')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _locationVerificationError = e is StoTomasGeofenceException
            ? e.message
            : 'Unable to verify your location. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isVerifyingLocation = false;
        });
      }
    }
  }

  Future<void> _openLocationSettings({required bool appSettings}) async {
    try {
      final opened = appSettings
          ? await Geolocator.openAppSettings()
          : await Geolocator.openLocationSettings();
      if (!mounted || opened) return;
    } catch (_) {
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Please open your device settings to enable location access.',
        ),
      ),
    );
  }

  Widget _buildLocationVerification(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.standard,
            AppSpacing.large,
            AppSpacing.standard,
            AppSpacing.xLarge,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.standard),
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadii.large),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      color: AppColors.primary,
                      size: 26,
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    Text(
                      'Location Verification',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.xSmall),
                    Text(
                      'BARANGUARD registration is available within Barangay Sto. Tomas. Your location is needed to verify that you are within the service area.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                        height: 1.4,
                      ),
                    ),
                    if (_locationVerificationError != null) ...[
                      const SizedBox(height: AppSpacing.medium),
                      if (_locationVerificationError ==
                          'Account registration is only available within Barangay Sto. Tomas.')
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.medium),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            border: Border.all(color: Colors.red.shade200),
                            borderRadius: BorderRadius.circular(
                              AppRadii.medium,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error,
                                color: Colors.red.shade700,
                                size: 24,
                              ),
                              const SizedBox(width: AppSpacing.small),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Outside Service Area',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: Colors.red.shade700,
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.xSmall),
                                    Text(
                                      'You are currently outside Barangay Sto. Tomas. Account registration is not available at your current location.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: AppColors.primaryText,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Text(
                          _locationVerificationError!,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.error,
                              ),
                        ),
                      Wrap(
                        spacing: AppSpacing.xSmall,
                        children: [
                          TextButton(
                            onPressed: _isVerifyingLocation
                                ? null
                                : () =>
                                      _openLocationSettings(appSettings: false),
                            child: const Text('Location Settings'),
                          ),
                          TextButton(
                            onPressed: _isVerifyingLocation
                                ? null
                                : () =>
                                      _openLocationSettings(appSettings: true),
                            child: const Text('App Settings'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.medium),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isVerifyingLocation
                            ? null
                            : _verifyLocation,
                        icon: _isVerifyingLocation
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                ),
                              )
                            : const Icon(Icons.location_on_outlined),
                        label: Text(
                          _isVerifyingLocation
                              ? 'Verifying location...'
                              : 'Verify Location',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> register() async {
    if (_requiresLocationVerification) return;
    if (isRegistering) return;

    if (!formKey.currentState!.validate()) {
      return;
    }

    if (userAge < 16) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("You must be at least 16 years old and above."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (!agree) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please accept the Privacy Policy."),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      isRegistering = true;
    });

    try {
      await StoTomasGeofenceService.validateRegistration();
      if (!mounted) return;

      RegistrationTransition.inProgress = true;
      debugPrint('REGISTER SCREEN: registration transition started');

      await authService.register(
        fullName: fullNameController.text.trim(),

        address: addressController.text.trim(),

        contactNumber: contactController.text.trim(),

        birthDate: birthDateController.text.trim(),

        age: userAge,

        email: emailController.text.trim(),

        password: passwordController.text,
      );

      debugPrint('REGISTER SCREEN: before explicit signout');
      await authService.logout();
      debugPrint('REGISTER SCREEN: explicit signout completed');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Registration successful!\nPlease verify your email before logging in.\n\nDidn't receive the email? Please check your Spam or Junk folder if you can't find the email in your inbox.",
          ),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 8),
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is StoTomasGeofenceException
                ? e.message
                : appErrorMessage(
                    e,
                    fallback: "Registration failed. Please try again.",
                  ),
          ),
          backgroundColor: Colors.red,
        ),
      );

      debugPrint("Register Error: $e");
    } finally {
      RegistrationTransition.inProgress = false;
      debugPrint('REGISTER SCREEN: registration transition cleared');
      debugPrint('REGISTER SCREEN: finally reached');

      if (mounted) {
        setState(() {
          isRegistering = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_requiresLocationVerification) {
      return _buildLocationVerification(context);
    }
    return Scaffold(
      appBar: AppBar(title: const Text("Create Account")),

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
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                key: formKey,

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    // =========================
                    // HEADER
                    // =========================
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.standard),

                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadii.large),
                        border: Border.all(color: AppColors.border),
                      ),

                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(
                                AppRadii.medium,
                              ),
                            ),
                            child: const Icon(
                              Icons.person_add_alt_1,
                              color: AppColors.primary,
                              size: 26,
                            ),
                          ),

                          const SizedBox(height: AppSpacing.medium),

                          Text(
                            "Join BARANGUARD",
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),

                          const SizedBox(height: AppSpacing.xSmall),

                          Text(
                            "Create your account to report environmental and safety concerns in your community.",
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.secondaryText,
                                  height: 1.4,
                                ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AppSpacing.large),

                    // =========================
                    // PERSONAL INFORMATION
                    // =========================
                    Text(
                      "Personal Information",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),

                    const SizedBox(height: AppSpacing.xSmall),

                    Text(
                      "Tell us a little about yourself.",
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                      ),
                    ),

                    const SizedBox(height: AppSpacing.medium),

                    RegisterPersonalSection(
                      fullNameController: fullNameController,

                      addressController: addressController,

                      contactController: contactController,

                      birthDateController: birthDateController,

                      onBirthDateTap: selectBirthDate,
                    ),

                    const SizedBox(height: AppSpacing.large),

                    // =========================
                    // ACCOUNT INFORMATION
                    // =========================
                    Text(
                      "Account Information",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),

                    const SizedBox(height: AppSpacing.xSmall),

                    Text(
                      "Create your login credentials.",
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                      ),
                    ),

                    const SizedBox(height: AppSpacing.medium),

                    RegisterAccountSection(
                      emailController: emailController,

                      passwordController: passwordController,

                      confirmPasswordController: confirmPasswordController,

                      obscurePassword: obscurePassword,

                      obscureConfirmPassword: obscureConfirmPassword,

                      onTogglePassword: () {
                        setState(() {
                          obscurePassword = !obscurePassword;
                        });
                      },

                      onToggleConfirmPassword: () {
                        setState(() {
                          obscureConfirmPassword = !obscureConfirmPassword;
                        });
                      },
                    ),

                    const SizedBox(height: AppSpacing.large),

                    // =========================
                    // PRIVACY POLICY
                    // =========================
                    PrivacyPolicySection(
                      agree: agree,

                      onChanged: (value) {
                        setState(() {
                          agree = value ?? false;
                        });
                      },
                    ),

                    const SizedBox(height: AppSpacing.large),

                    // =========================
                    // CREATE ACCOUNT
                    // =========================
                    CreateAccountButton(
                      enabled: true,
                      isLoading: isRegistering,

                      onPressed: () {
                        register();
                      },
                    ),

                    const SizedBox(height: AppSpacing.large),

                    // =========================
                    // FOOTER
                    // =========================
                    Center(
                      child: Text(
                        "BARANGUARD • Community Safety & Sanitation",
                        textAlign: TextAlign.center,

                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
