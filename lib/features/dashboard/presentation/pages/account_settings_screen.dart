import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../auth/presentation/screens/change_password_screen.dart';
import 'update_contact_screen.dart';

class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({
    super.key,
    required this.personalInformation,
    required this.refreshProfile,
    required this.profileError,
  });
  final Map<String, String> Function() personalInformation;
  final Future<void> Function() refreshProfile;
  final Object? Function() profileError;
  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  bool _refreshing = false;

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await widget.refreshProfile();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _updateContact() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const UpdateContactScreen()),
    );
    if (mounted) await _refresh();
  }

  Widget profileItem(IconData icon, String title, String value) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.standard),

      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadii.medium),
            ),
            child: Icon(icon, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: AppSpacing.medium),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  title,

                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.secondaryText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: AppSpacing.xSmall),

                Text(
                  value.isEmpty ? "Not provided" : value,

                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget profileDivider() {
    return Divider(
      height: 1,
      indent: 68,
      endIndent: AppSpacing.standard,
      color: AppColors.border,
    );
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.personalInformation();
    return Scaffold(
      appBar: AppBar(title: const Text('Account Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.standard),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_refreshing)
                  const Center(child: CircularProgressIndicator())
                else if (widget.profileError() != null) ...[
                  const Text(
                    'Unable to load your profile. Please try again.',
                    textAlign: TextAlign.center,
                  ),
                  ElevatedButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ] else ...[
                  Text(
                    'Personal Information',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Card(
                    child: Column(
                      children: [
                        profileItem(
                          Icons.home_outlined,
                          'Address',
                          values['Address'] ?? '',
                        ),
                        profileDivider(),
                        profileItem(
                          Icons.phone_outlined,
                          'Contact Number',
                          values['Contact Number'] ?? '',
                        ),
                        profileDivider(),
                        profileItem(
                          Icons.cake_outlined,
                          'Birth Date',
                          values['Birth Date'] ?? '',
                        ),
                        profileDivider(),
                        profileItem(
                          Icons.numbers_outlined,
                          'Age',
                          values['Age'] ?? '',
                        ),
                        profileDivider(),
                        profileItem(
                          Icons.badge_outlined,
                          'Account Role',
                          values['Account Role'] ?? '',
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.large),
                Text(
                  'Account Management',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.medium),
                ElevatedButton.icon(
                  onPressed: _refreshing ? null : _updateContact,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Update Contact Information'),
                ),
                const SizedBox(height: AppSpacing.medium),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ChangePasswordScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.password_outlined),
                  label: const Text('Change Password'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
