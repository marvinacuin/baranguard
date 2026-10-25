import 'package:flutter/material.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:baranguard/core/utils/app_error_message.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_spacing.dart';

class UpdateContactScreen extends StatefulWidget {
  const UpdateContactScreen({super.key});

  @override
  State<UpdateContactScreen> createState() => _UpdateContactScreenState();
}

class _UpdateContactScreenState extends State<UpdateContactScreen> {
  final _formKey = GlobalKey<FormState>();

  final contactController = TextEditingController();
  final addressController = TextEditingController();
  final fullNameController = TextEditingController();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isLoading = true;
  bool _isSaving = false;
  Object? _loadError;

  Future<void> loadUserInformation() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final user = _auth.currentUser;

      if (user == null) throw Exception("No authenticated user.");

      final doc = await _firestore.collection("users").doc(user.uid).get();

      if (!doc.exists) throw Exception("Profile not found.");

      if (!mounted) return;

      setState(() {
        fullNameController.text = doc["fullName"] ?? "";
        contactController.text = doc["contactNumber"] ?? "";
        addressController.text = doc["address"] ?? "";
      });
    } catch (e) {
      debugPrint("Contact information loading error: $e");
      if (mounted) {
        setState(() {
          _loadError = e;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> saveUserInformation() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    final user = _auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please log in again."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      await _firestore.collection("users").doc(user.uid).update({
        "fullName": fullNameController.text.trim(),
        "contactNumber": contactController.text.trim(),
        "address": addressController.text.trim(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Information updated successfully."),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      debugPrint("Contact information save error: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            appErrorMessage(
              e,
              fallback: "Unable to save your information. Please try again.",
            ),
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  void dispose() {
    fullNameController.dispose();
    contactController.dispose();
    addressController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    loadUserInformation();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Update Contact Information")),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "Unable to load your information. Please try again.",
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: loadUserInformation,
                      icon: const Icon(Icons.refresh),
                      label: const Text("Retry"),
                    ),
                  ],
                ),
              ),
            )
          : SafeArea(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.standard,
                        AppSpacing.large,
                        AppSpacing.standard,
                        AppSpacing.xLarge,
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Contact Information",
                              style: Theme.of(context).textTheme.displaySmall,
                            ),

                            const SizedBox(height: AppSpacing.xSmall),

                            Text(
                              "Keep your contact details accurate so the barangay can reach you about your reports.",
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: AppColors.secondaryText),
                            ),

                            const SizedBox(height: AppSpacing.large),

                            TextFormField(
                              controller: fullNameController,
                              decoration: const InputDecoration(
                                labelText: "Full Name",
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return "Please enter your full name.";
                                }
                                return null;
                              },
                            ),

                            const SizedBox(height: AppSpacing.standard),

                            TextFormField(
                              controller: contactController,
                              decoration: const InputDecoration(
                                labelText: "Contact Number",
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return "Please enter your contact number.";
                                }
                                return null;
                              },
                            ),

                            const SizedBox(height: AppSpacing.standard),

                            TextFormField(
                              controller: addressController,
                              decoration: const InputDecoration(
                                labelText: "Address",
                                prefixIcon: Icon(Icons.home_outlined),
                                alignLabelWithHint: true,
                              ),
                              maxLines: 2,
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return "Please enter your address.";
                                }
                                return null;
                              },
                            ),

                            const SizedBox(height: AppSpacing.large),

                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: _isSaving
                                    ? null
                                    : saveUserInformation,
                                icon: _isSaving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                        ),
                                      )
                                    : const Icon(Icons.save_outlined),
                                label: Text(
                                  _isSaving ? "Saving..." : "Save Changes",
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
            ),
    );
  }
}
