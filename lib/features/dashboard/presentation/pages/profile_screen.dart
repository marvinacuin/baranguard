import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:baranguard/features/auth/presentation/screens/login_screen.dart';
import 'package:baranguard/core/utils/app_error_message.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_radii.dart';
import 'package:baranguard/core/theme/app_spacing.dart';

import '../../../../core/auth/logout_transition.dart';
import '../../../auth/services/auth_service.dart';
import 'account_settings_screen.dart';
import 'help_support_screen.dart';
import 'about_baranguard_screen.dart';

class ProfileScreen extends StatefulWidget {
  final bool showAppBar;

  const ProfileScreen({super.key, this.showAppBar = true});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String fullName = "";
  String email = "";
  String address = "";
  String contactNumber = "";
  String birthDate = "";
  String role = "";
  bool isVerified = false;
  int age = 0;
  bool _isLoggingOut = false;
  bool _isLoadingProfile = true;
  Object? _profileError;

  Future<void> _logout() async {
    if (_isLoggingOut) return;

    LogoutTransition.inProgress = true;
    setState(() {
      _isLoggingOut = true;
    });

    try {
      final logoutTimer = Stopwatch()..start();
      await _authService.logout();

      const minimumLogoutDuration = Duration(milliseconds: 700);
      final remaining = minimumLogoutDuration - logoutTimer.elapsed;
      if (remaining > Duration.zero) {
        await Future<void>.delayed(remaining);
      }

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      debugPrint("Citizen logout error: $e");
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            appErrorMessage(
              e,
              fallback: "Unable to log out. Please try again.",
            ),
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      LogoutTransition.inProgress = false;
      if (mounted) {
        setState(() {
          _isLoggingOut = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    setState(() {
      _isLoadingProfile = true;
      _profileError = null;
    });

    try {
      final user = _auth.currentUser;

      if (user == null) {
        throw Exception("No authenticated user.");
      }

      await user.reload();

      final refreshedUser = _auth.currentUser;

      if (refreshedUser == null) {
        throw Exception("Unable to reload user.");
      }

      final doc = await _firestore
          .collection("users")
          .doc(refreshedUser.uid)
          .get();

      if (!doc.exists) {
        throw Exception("Profile not found.");
      }

      if (!mounted) return;

      setState(() {
        fullName = doc["fullName"];
        email = doc["email"];
        address = doc["address"];
        contactNumber = doc["contactNumber"];
        birthDate = doc["birthDate"];
        age = doc["age"];
        role = doc["role"];

        isVerified = refreshedUser.emailVerified;
      });
    } catch (e) {
      debugPrint("Citizen profile loading error: $e");
      if (mounted) {
        setState(() {
          _profileError = e;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingProfile = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingProfile) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_profileError != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 52, color: Colors.red),
              const SizedBox(height: 12),
              const Text(
                "Unable to load your profile. Please try again.",
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: loadProfile,
                icon: const Icon(Icons.refresh),
                label: const Text("Retry"),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(title: const Text("My Profile"))
          : null,

      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.standard,
          AppSpacing.large,
          AppSpacing.standard,
          AppSpacing.xLarge,
        ),

        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              children: [
                // =========================
                // PROFILE HEADER
                // =========================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.standard),

                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.large),
                    border: Border.all(color: AppColors.border),
                  ),

                  child: Column(
                    children: [
                      const CircleAvatar(
                        radius: 28,
                        backgroundColor: AppColors.primaryContainer,
                        child: Icon(
                          Icons.person_outline,
                          size: 30,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.standard),

                      Text(
                        fullName.isEmpty ? "Loading..." : fullName,

                        textAlign: TextAlign.center,

                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: AppSpacing.xSmall),

                      Text(
                        "Citizen Member",
                        textAlign: TextAlign.center,

                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.secondaryText,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.medium),

                      // Verification Badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.medium,
                          vertical: AppSpacing.small,
                        ),

                        decoration: BoxDecoration(
                          color: isVerified
                              ? AppColors.primaryContainer
                              : AppColors.error.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),

                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isVerified ? Icons.verified : Icons.error_outline,
                              size: 17,
                              color: isVerified
                                  ? AppColors.primary
                                  : AppColors.error,
                            ),

                            const SizedBox(width: 6),

                            Text(
                              isVerified
                                  ? "Email Verified"
                                  : "Email Not Verified",

                              style: TextStyle(
                                color: isVerified
                                    ? AppColors.primaryDark
                                    : AppColors.error,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.large),

                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.manage_accounts_outlined,
                          color: AppColors.primary,
                        ),
                        title: const Text('Account Settings'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AccountSettingsScreen(
                              personalInformation: () => {
                                'Address': address,
                                'Contact Number': contactNumber,
                                'Birth Date': birthDate,
                                'Age': age.toString(),
                                'Account Role': role,
                              },
                              refreshProfile: loadProfile,
                              profileError: () => _profileError,
                            ),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(
                          Icons.help_outline,
                          color: AppColors.primary,
                        ),
                        title: const Text('Help & Support'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const HelpSupportScreen(),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(
                          Icons.info_outline,
                          color: AppColors.primary,
                        ),
                        title: const Text('About BARANGUARD'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AboutBaranguardScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.large),

                // LOGOUT
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isLoggingOut ? null : _logout,

                    icon: _isLoggingOut
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.3),
                          )
                        : const Icon(Icons.logout),

                    label: Text(_isLoggingOut ? "Logging out..." : "Logout"),

                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error),
                    ),
                  ),
                ),

                const SizedBox(height: 25),

                // =========================
                // FOOTER
                // =========================
                Text(
                  "BARANGUARD • Community Safety & Sanitation",
                  textAlign: TextAlign.center,

                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryText,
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
