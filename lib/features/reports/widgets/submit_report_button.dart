import 'package:flutter/material.dart';

class SubmitReportButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool enabled;

  const SubmitReportButton({
    super.key,
    required this.onPressed,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: enabled ? onPressed : null,
        icon: enabled
            ? const Icon(Icons.send_outlined)
            : const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
        label: Text(enabled ? "Submit Report" : "Submitting..."),
      ),
    );
  }
}
