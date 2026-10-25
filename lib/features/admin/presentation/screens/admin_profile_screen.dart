import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../auth/presentation/screens/login_screen.dart';
import '../../../auth/services/auth_service.dart';
import '../../../../core/utils/app_error_message.dart';
import '../../../../core/auth/logout_transition.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../moderation/screens/admin_user_management_screen.dart';
import '../../moderation/services/citizen_moderation_service.dart';
import '../../../dashboard/presentation/pages/about_baranguard_screen.dart';
import 'admin_help_support_screen.dart';

class AdminProfileScreen extends StatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
  final AuthService _authService = AuthService();
  final CitizenModerationService _moderationService =
      CitizenModerationService();
  bool _isLoggingOut = false;
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  NetworkStatus _networkStatus = NetworkStatus.checking;
  bool _isRetryingNetwork = false;
  bool _isCheckingUserManagement = false;

  static const _offlineMessage =
      'No internet connection. Please connect to the internet and try again.';

  @override
  void initState() {
    super.initState();
    _networkStatus = _connectivityService.status;
    _connectivityService.addListener(_onNetworkChanged);
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_onNetworkChanged);
    super.dispose();
  }

  void _onNetworkChanged() {
    if (!mounted) return;
    final status = _connectivityService.status;
    if (_networkStatus == NetworkStatus.offline &&
        !_isRetryingNetwork &&
        status != NetworkStatus.offline) {
      return;
    }
    setState(() => _networkStatus = status);
  }

  Future<void> _retryNetwork() async {
    if (_isRetryingNetwork) return;
    setState(() {
      _isRetryingNetwork = true;
      _networkStatus = NetworkStatus.checking;
    });
    final status = await _connectivityService.refresh();
    if (!mounted) return;
    setState(() {
      _networkStatus = status;
      _isRetryingNetwork = false;
    });
  }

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
      debugPrint("Admin logout error: $e");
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

  Future<void> _openUserManagement() async {
    if (_isCheckingUserManagement) return;

    if (_connectivityService.status == NetworkStatus.offline) {
      _showUserManagementError(_offlineMessage);
      return;
    }

    setState(() => _isCheckingUserManagement = true);
    try {
      await _moderationService.verifyServerAvailability();
      if (!mounted) return;
      setState(() => _isCheckingUserManagement = false);
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AdminUserManagementScreen()),
      );
    } catch (error) {
      if (!mounted) return;
      _showUserManagementError(
        appErrorMessage(
          error,
          fallback: 'Unable to open User Management. Please try again.',
        ),
      );
    } finally {
      if (mounted && _isCheckingUserManagement) {
        setState(() => _isCheckingUserManagement = false);
      }
    }
  }

  void _showUserManagementError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text("Admin Profile")),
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
              child: Column(
                children: [
                  if (_networkStatus != NetworkStatus.online) ...[
                    Card(
                      color: AppColors.subtleSurface,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.standard),
                        child: Column(
                          children: [
                            const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.wifi_off,
                                  color: AppColors.secondary,
                                ),
                                SizedBox(width: AppSpacing.medium),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "You're offline",
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      SizedBox(height: 3),
                                      Text(
                                        "Some account information may not be refreshed.",
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _isRetryingNetwork
                                    ? null
                                    : _retryNetwork,
                                icon: _isRetryingNetwork
                                    ? const SizedBox(
                                        width: 17,
                                        height: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                        ),
                                      )
                                    : const Icon(Icons.refresh),
                                label: Text(
                                  _isRetryingNetwork ? "Retrying..." : "Retry",
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.medium),
                  ],
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.large),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadii.large),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 36,
                          backgroundColor: AppColors.primaryContainer,
                          child: Icon(
                            Icons.admin_panel_settings_outlined,
                            size: 38,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.standard),
                        Text(
                          "Administrator",
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: AppSpacing.xSmall),
                        Text(
                          user?.email ?? "admin@baranguard.com",
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.secondaryText),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: AppSpacing.large),

                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "Account Information",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.medium),

                  // Role
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.standard),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: BorderRadius.circular(
                                AppRadii.medium,
                              ),
                            ),
                            child: const Icon(
                              Icons.verified_user_outlined,
                              color: AppColors.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.medium),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Account Role",
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.secondaryText,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                                const SizedBox(height: AppSpacing.xSmall),
                                Text(
                                  "Administrator",
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: AppSpacing.large),

                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "Administration",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.medium),

                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.primaryContainer,
                          borderRadius: BorderRadius.circular(AppRadii.medium),
                        ),
                        child: const Icon(
                          Icons.manage_accounts_outlined,
                          color: AppColors.primary,
                        ),
                      ),
                      title: const Text("User Management"),
                      subtitle: const Text(
                        "Review anonymous Citizen report activity",
                      ),
                      trailing: _isCheckingUserManagement
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: _isCheckingUserManagement
                          ? null
                          : _openUserManagement,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.large),

                  const AdminInformationSupportSection(),
                  const SizedBox(height: AppSpacing.large),

                  // Logout button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isLoggingOut ? null : _logout,
                      icon: _isLoggingOut
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.3,
                              ),
                            )
                          : const Icon(Icons.logout),
                      label: Text(_isLoggingOut ? "Logging out..." : "Logout"),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Static support navigation, independent of account and moderation operations.
class AdminInformationSupportSection extends StatelessWidget {
  const AdminInformationSupportSection({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Information & Support',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: AppSpacing.medium),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.help_outline, color: AppColors.primary),
              title: const Text('Help & Support'),
              subtitle: const Text('Administrator guides and FAQs'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AdminHelpSupportScreen(),
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.info_outline, color: AppColors.primary),
              title: const Text('About BARANGUARD'),
              subtitle: const Text('App information and development team'),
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
    ],
  );
}
