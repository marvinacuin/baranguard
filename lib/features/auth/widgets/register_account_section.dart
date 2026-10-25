import 'package:flutter/material.dart';

class RegisterAccountSection extends StatelessWidget {
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;

  final bool obscurePassword;
  final bool obscureConfirmPassword;

  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirmPassword;

  const RegisterAccountSection({
    super.key,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.obscurePassword,
    required this.obscureConfirmPassword,
    required this.onTogglePassword,
    required this.onToggleConfirmPassword,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // =========================
        // EMAIL
        // =========================
        TextFormField(
          controller: emailController,
          keyboardType: TextInputType.emailAddress,
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return "Please enter your email";
            }

            if (!RegExp(
              r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
            ).hasMatch(value.trim())) {
              return "Invalid email address";
            }

            return null;
          },
          decoration: const InputDecoration(
            labelText: "Email",
            prefixIcon: Icon(Icons.email_outlined),
          ),
        ),

        const SizedBox(height: 16),

        // =========================
        // PASSWORD
        // =========================
        TextFormField(
          controller: passwordController,
          obscureText: obscurePassword,
          validator: (value) {
            if (value == null || value.isEmpty) {
              return "Please enter a password";
            }

            if (value.length < 8) {
              return "Password must be at least 8 characters";
            }

            return null;
          },
          decoration: InputDecoration(
            labelText: "Password",
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              tooltip: obscurePassword ? 'Show password' : 'Hide password',
              onPressed: onTogglePassword,
              icon: Icon(
                obscurePassword ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // =========================
        // CONFIRM PASSWORD
        // =========================
        TextFormField(
          controller: confirmPasswordController,
          obscureText: obscureConfirmPassword,
          validator: (value) {
            if (value != passwordController.text) {
              return "Passwords do not match";
            }

            return null;
          },
          decoration: InputDecoration(
            labelText: "Confirm Password",
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              tooltip: obscureConfirmPassword
                  ? 'Show password'
                  : 'Hide password',
              onPressed: onToggleConfirmPassword,
              icon: Icon(
                obscureConfirmPassword
                    ? Icons.visibility_off
                    : Icons.visibility,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
