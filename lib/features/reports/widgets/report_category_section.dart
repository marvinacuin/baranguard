import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_spacing.dart';

class ReportCategorySection extends StatelessWidget {
  static const options = <String>[
    "Garbage & Waste",
    "Drainage & Flooding",
    "Road & Infrastructure",
    "Streetlight & Electrical",
    "Trees & Vegetation",
    "Stray Animals",
    "Noise & Public Nuisance",
    "Peace & Order",
    "Other Community Safety/Sanitation Concern",
  ];

  final String? selectedCategory;
  final ValueChanged<String?> onChanged;

  const ReportCategorySection({
    super.key,
    required this.selectedCategory,
    required this.onChanged,
  });

  Future<String?> _showSelector(BuildContext context) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.large),
        ),
      ),
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.standard,
                0,
                AppSpacing.standard,
                AppSpacing.medium,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Select Category",
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final option = options[index];
                  final selected = option == selectedCategory;
                  return Container(
                    color: selected
                        ? AppColors.primaryContainer
                        : Colors.transparent,
                    child: ListTile(
                      minVerticalPadding: AppSpacing.medium,
                      title: Text(
                        option,
                        style: TextStyle(
                          color: selected
                              ? AppColors.primaryDark
                              : AppColors.primaryText,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(
                              Icons.check_circle,
                              color: AppColors.primary,
                            )
                          : null,
                      onTap: () => Navigator.pop(context, option),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selection = options.contains(selectedCategory)
        ? selectedCategory
        : null;
    if (selectedCategory != null && selection == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) onChanged(null);
      });
    }
    return FormField<String>(
      key: ValueKey(selection),
      initialValue: selection,
      validator: (value) =>
          value == null ? "Please select an incident category." : null,
      builder: (field) => InkWell(
        onTap: () async {
          final selection = await _showSelector(context);
          if (selection == null) return;
          field.didChange(selection);
          onChanged(selection);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: "Category",
            errorText: field.errorText,
            prefixIcon: const Icon(Icons.category_outlined),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          child: Text(
            selection ?? "Select Category",
            style: selection == null
                ? TextStyle(color: Theme.of(context).hintColor)
                : null,
          ),
        ),
      ),
    );
  }
}
