import 'package:flutter/material.dart';

class CreateAccountButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool enabled;
  final bool isLoading;

  const CreateAccountButton({
    super.key,
    required this.onPressed,
    required this.enabled,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: enabled && !isLoading ? onPressed : null,
        icon: isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            : const Icon(Icons.person_add_alt_1),
        label: Text(isLoading ? "Creating account..." : "Create Account"),
      ),
    );
  }
}
