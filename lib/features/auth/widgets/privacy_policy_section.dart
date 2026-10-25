import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';

class PrivacyPolicySection extends StatefulWidget {
  final bool agree;
  final ValueChanged<bool?> onChanged;

  const PrivacyPolicySection({
    super.key,
    required this.agree,
    required this.onChanged,
  });

  @override
  State<PrivacyPolicySection> createState() => _PrivacyPolicySectionState();

  // =========================
  // TERMS AND CONDITIONS
  // =========================

  void showTermsAndConditions(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.large),
          ),
          title: const Text(
            "Terms and Conditions",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const SingleChildScrollView(
            child: Text(
              "By creating a BARANGUARD account, you agree to use "
              "the application responsibly and provide accurate "
              "information.\n\n"
              "BARANGUARD is intended to allow citizens to submit "
              "environmental sanitation and safety reports within "
              "the designated barangay area.\n\n"
              "Users must not submit false, misleading, abusive, "
              "or inappropriate reports. Reports should contain "
              "accurate information whenever possible.\n\n"
              "The system administrators reserve the right to "
              "review reports and take appropriate action when "
              "necessary.\n\n"
              "By continuing with registration, you acknowledge "
              "and agree to these Terms and Conditions.",
              style: TextStyle(height: 1.5),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text("Close"),
            ),
          ],
        );
      },
    );
  }

  // =========================
  // PRIVACY POLICY
  // =========================

  void showPrivacyPolicy(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.large),
          ),
          title: const Text(
            "Privacy Policy",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const SingleChildScrollView(
            child: Text(
              "BARANGUARD respects the privacy of its users.\n\n"
              "Personal information provided during registration, "
              "including your name, address, contact number, "
              "birth date, email address, and other information "
              "required by the system, will be handled responsibly.\n\n"
              "Report information, including descriptions, "
              "photos, and location data, may be collected to "
              "support the environmental sanitation and safety "
              "reporting functions of BARANGUARD.\n\n"
              "Your information will only be used for purposes "
              "related to the operation, administration, security, "
              "and improvement of the BARANGUARD system.\n\n"
              "By registering an account, you acknowledge that "
              "you have read and understood this Privacy Policy.",
              style: TextStyle(height: 1.5),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text("Close"),
            ),
          ],
        );
      },
    );
  }
}

class _PrivacyPolicySectionState extends State<PrivacyPolicySection> {
  final _termsRecognizer = TapGestureRecognizer();
  final _privacyRecognizer = TapGestureRecognizer();

  @override
  void initState() {
    super.initState();
    _termsRecognizer.onTap = () => widget.showTermsAndConditions(context);
    _privacyRecognizer.onTap = () => widget.showPrivacyPolicy(context);
  }

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: widget.agree,
          onChanged: widget.onChanged,
          activeColor: AppColors.primary,
        ),

        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text.rich(
              TextSpan(
                text: 'I agree to the ',
                children: [
                  TextSpan(
                    text: 'Terms and Conditions',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                    ),
                    recognizer: _termsRecognizer,
                  ),
                  const TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Privacy Policy',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                    ),
                    recognizer: _privacyRecognizer,
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ),
      ],
    );
  }
}
