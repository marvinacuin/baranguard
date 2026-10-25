import 'package:flutter/material.dart';

class ReportDescriptionSection extends StatelessWidget {
  final TextEditingController controller;

  const ReportDescriptionSection({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      maxLines: 5,
      minLines: 4,
      decoration: const InputDecoration(
        labelText: "Description",
        hintText: "Describe the incident...",
        prefixIcon: Icon(Icons.notes_outlined),
        alignLabelWithHint: true,
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return "Please enter a description.";
        }

        if (value.trim().length < 10) {
          return "Description must be at least 10 characters.";
        }

        return null;
      },
    );
  }
}
