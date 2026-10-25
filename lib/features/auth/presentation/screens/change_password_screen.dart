import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../services/auth_service.dart';
import '../../validation/auth_validator.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final AuthService _authService = AuthService();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isChanging = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (_isChanging || !_formKey.currentState!.validate()) return;

    setState(() => _isChanging = true);
    try {
      await _authService.changePassword(
        currentPassword: _currentPasswordController.text,
        newPassword: _newPasswordController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your password has been changed successfully.'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_authErrorMessage(error.code)),
          backgroundColor: AppColors.error,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to change your password. Please try again.'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isChanging = false);
    }
  }

  String _authErrorMessage(String code) {
    return switch (code) {
      'wrong-password' ||
      'invalid-credential' => 'The current password you entered is incorrect.',
      'weak-password' => 'Please choose a stronger password.',
      'requires-recent-login' =>
        'For security, please sign in again before changing your password.',
      'network-request-failed' =>
        'Unable to change your password. Please check your internet connection.',
      'too-many-requests' => 'Too many attempts. Please try again later.',
      'user-not-found' || 'missing-email' =>
        'Your sign-in session is unavailable. Please sign in again.',
      _ => 'Unable to change your password. Please try again.',
    };
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback toggle,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      enableSuggestions: false,
      autocorrect: false,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: obscure ? 'Show password' : 'Hide password',
          onPressed: toggle,
          icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change Password')),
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
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.large),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: BorderRadius.circular(
                                AppRadii.large,
                              ),
                            ),
                            child: const Icon(
                              Icons.password_outlined,
                              color: AppColors.primary,
                              size: 34,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.large),
                        _passwordField(
                          controller: _currentPasswordController,
                          label: 'Current Password',
                          obscure: _obscureCurrent,
                          toggle: () => setState(
                            () => _obscureCurrent = !_obscureCurrent,
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? 'Please enter your current password.'
                              : null,
                        ),
                        const SizedBox(height: AppSpacing.medium),
                        _passwordField(
                          controller: _newPasswordController,
                          label: 'New Password',
                          obscure: _obscureNew,
                          toggle: () =>
                              setState(() => _obscureNew = !_obscureNew),
                          validator: AuthValidator.validatePassword,
                        ),
                        const SizedBox(height: AppSpacing.medium),
                        _passwordField(
                          controller: _confirmPasswordController,
                          label: 'Confirm New Password',
                          obscure: _obscureConfirm,
                          toggle: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please confirm your new password.';
                            }
                            if (value != _newPasswordController.text) {
                              return 'New passwords do not match.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.large),
                        ElevatedButton.icon(
                          onPressed: _isChanging ? null : _changePassword,
                          icon: _isChanging
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                  ),
                                )
                              : const Icon(Icons.password_outlined),
                          label: Text(
                            _isChanging ? 'Changing...' : 'Change Password',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
