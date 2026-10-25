import 'package:flutter/material.dart';

import '../../widgets/register_personal_section.dart';
import '../../widgets/register_account_section.dart';
import '../../widgets/privacy_policy_section.dart';
import '../../widgets/create_account_button.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {

  // Controllers

  final fullNameController = TextEditingController();
  final addressController = TextEditingController();
  final contactController = TextEditingController();
  final birthDateController = TextEditingController();

  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  final formKey = GlobalKey<FormState>();

  bool obscurePassword = true;
  bool obscureConfirmPassword = true;

  bool agree = false;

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

    // We will move your existing date picker here later.

  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(

      appBar: AppBar(
        title: const Text("Create Account"),
      ),

      body: SafeArea(

        child: SingleChildScrollView(

          padding: const EdgeInsets.all(20),

          child: Form(

            key: formKey,

            child: Column(

              children: [

                RegisterPersonalSection(

                  fullNameController: fullNameController,
                  addressController: addressController,
                  contactController: contactController,
                  birthDateController: birthDateController,

                  onBirthDateTap: selectBirthDate,

                ),

                const SizedBox(height: 30),

                RegisterAccountSection(

                  emailController: emailController,

                  passwordController: passwordController,

                  confirmPasswordController:
                      confirmPasswordController,

                  obscurePassword: obscurePassword,

                  obscureConfirmPassword:
                      obscureConfirmPassword,

                  onTogglePassword: () {

                    setState(() {

                      obscurePassword = !obscurePassword;

                    });

                  },

                  onToggleConfirmPassword: () {

                    setState(() {

                      obscureConfirmPassword =
                          !obscureConfirmPassword;

                    });

                  },

                ),

                const SizedBox(height: 20),

                PrivacyPolicySection(

                  agree: agree,

                  onChanged: (value) {

                    setState(() {

                      agree = value ?? false;

                    });

                  },

                ),

                const SizedBox(height: 25),

                CreateAccountButton(

                  enabled: true,

                  onPressed: () {

                    // Next Phase

                  },

                ),

              ],

            ),

          ),

        ),

      ),

    );

  }

}
