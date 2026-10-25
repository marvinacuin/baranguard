import 'package:flutter/material.dart';

class RegisterPersonalSection extends StatelessWidget {
  final TextEditingController fullNameController;
  final TextEditingController addressController;
  final TextEditingController contactController;
  final TextEditingController birthDateController;

  final VoidCallback onBirthDateTap;

  const RegisterPersonalSection({
    super.key,
    required this.fullNameController,
    required this.addressController,
    required this.contactController,
    required this.birthDateController,
    required this.onBirthDateTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // =========================
        // FULL NAME
        // =========================
        TextFormField(
          controller: fullNameController,
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return "Please enter your full name";
            }

            return null;
          },
          decoration: const InputDecoration(
            labelText: "Full Name",
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),

        const SizedBox(height: 16),

        // =========================
        // ADDRESS
        // =========================
        TextFormField(
          controller: addressController,
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return "Please enter your address";
            }

            return null;
          },
          decoration: const InputDecoration(
            labelText: "Address",
            prefixIcon: Icon(Icons.home_outlined),
          ),
        ),

        const SizedBox(height: 16),

        // =========================
        // CONTACT NUMBER
        // =========================
        TextFormField(
          controller: contactController,
          keyboardType: TextInputType.phone,
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return "Please enter your contact number";
            }

            String contact = value.trim();

            if (!RegExp(r'^[0-9]+$').hasMatch(contact)) {
              return "Contact number must contain numbers only";
            }

            if (contact.length != 11) {
              return "Contact number must be 11 digits";
            }

            if (!contact.startsWith("09")) {
              return "Contact number must start with 09";
            }

            return null;
          },
          decoration: const InputDecoration(
            labelText: "Contact Number",
            prefixIcon: Icon(Icons.phone_outlined),
          ),
        ),

        const SizedBox(height: 16),

        // =========================
        // BIRTH DATE
        // =========================
        TextFormField(
          controller: birthDateController,
          readOnly: true,
          onTap: onBirthDateTap,
          validator: (value) {
            if (value == null || value.isEmpty) {
              return "Please select your birth date";
            }

            return null;
          },
          decoration: const InputDecoration(
            labelText: "Birth Date",
            prefixIcon: Icon(Icons.calendar_today_outlined),
          ),
        ),
      ],
    );
  }
}
