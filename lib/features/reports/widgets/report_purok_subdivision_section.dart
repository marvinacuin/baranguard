import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_spacing.dart';

class ReportPurokSubdivisionSection extends StatelessWidget {
  static const options = <String>[
    "Purok 1",
    "Purok 2",
    "Purok 3",
    "Purok 4",
    "Purok 5",
    "Purok 6",
    "Mercedes",
    "Olivarez 7",
    "Villa Catalina",
    "Telegra",
    "Pragmatic",
    "South Plains 1",
    "South City Homes",
    "St Joseph Village2",
    "Susana Homes",
    "Sitio Pagasa1",
    "Sitio Pagasa2",
    "South Plains 2",
    "Althea Residences",
    "Adelina 3",
    "Adelina Extension",
    "Olivarez South",
    "Olivarez Cmpd",
    "Olivarez Bukid",
    "Welmanville",
    "Citation",
    "United Estates",
    "Town & Country",
    "I'm Not Sure of the Area",
  ];

  final String? selectedValue;
  final ValueChanged<String> onChanged;

  const ReportPurokSubdivisionSection({
    super.key,
    required this.selectedValue,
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
      builder: (context) {
        var query = "";

        return StatefulBuilder(
          builder: (context, setModalState) {
            final filteredOptions = options
                .where(
                  (option) =>
                      option.toLowerCase().contains(query.toLowerCase()),
                )
                .toList();

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: FractionallySizedBox(
                heightFactor: 0.8,
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.standard,
                          0,
                          AppSpacing.standard,
                          AppSpacing.medium,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            "Select Purok / Subdivision",
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.standard,
                          0,
                          AppSpacing.standard,
                          AppSpacing.medium,
                        ),
                        child: TextField(
                          autofocus: true,
                          decoration: const InputDecoration(
                            labelText: "Search Purok or Subdivision",
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (value) {
                            setModalState(() => query = value.trim());
                          },
                        ),
                      ),
                    ),
                    if (filteredOptions.isEmpty)
                      const SliverToBoxAdapter(
                        child: Center(child: Text("No matching location.")),
                      )
                    else
                      SliverList.builder(
                        itemCount: filteredOptions.length,
                        itemBuilder: (context, index) {
                          final option = filteredOptions[index];
                          final value = option == "I'm Not Sure of the Area"
                              ? 'Area not specified'
                              : option;
                          final selected = value == selectedValue;
                          return Material(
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
                              onTap: () => Navigator.pop(context, value),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      key: ValueKey(selectedValue),
      initialValue: selectedValue,
      validator: (value) => value == null
          ? "Please select the Purok or Subdivision of the incident."
          : null,
      builder: (field) => InkWell(
        onTap: () async {
          final selection = await _showSelector(context);
          if (selection == null) return;
          field.didChange(selection);
          onChanged(selection);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: "Purok / Subdivision",
            errorText: field.errorText,
            prefixIcon: const Icon(Icons.location_city_outlined),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          child: Text(
            selectedValue == 'Area not specified'
                ? "I'm Not Sure of the Area"
                : selectedValue ?? "Select Purok or Subdivision",
            style: selectedValue == null
                ? TextStyle(color: Theme.of(context).hintColor)
                : null,
          ),
        ),
      ),
    );
  }
}
