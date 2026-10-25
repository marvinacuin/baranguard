import 'package:baranguard/core/theme/app_theme.dart';
import 'package:baranguard/features/reports/models/report_model.dart';
import 'package:baranguard/features/reports/widgets/report_category_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Citizen selector excludes sanitation while preserving every other option',
    (tester) async {
      String? selected;
      final form = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => Form(
                key: form,
                child: ReportCategorySection(
                  selectedCategory: selected,
                  onChanged: (value) => update(() => selected = value),
                ),
              ),
            ),
          ),
        ),
      );
      expect(form.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Please select an incident category.'), findsOneWidget);
      await tester.tap(find.text('Select Category'));
      await tester.pumpAndSettle();
      expect(find.text('Environmental Sanitation'), findsNothing);
      for (final option in ReportCategorySection.options) {
        await tester.scrollUntilVisible(
          find.text(option),
          80,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text(option), findsOneWidget);
      }
      expect(find.text('Environmental Sanitation'), findsNothing);
      await tester.tap(find.text('Other Community Safety/Sanitation Concern'));
      await tester.pumpAndSettle();
      expect(selected, 'Other Community Safety/Sanitation Concern');
      expect(form.currentState!.validate(), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('removed selection clears safely and requires a new selection', (
    tester,
  ) async {
    String? selected = 'Environmental Sanitation';
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => Form(
              key: form,
              child: ReportCategorySection(
                selectedCategory: selected,
                onChanged: (value) => update(() => selected = value),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('Select Category'), findsOneWidget);
    expect(form.currentState!.validate(), isFalse);
    expect(tester.takeException(), isNull);
  });

  test(
    'obsolete category is absent from shared options but remains readable in historical models',
    () {
      expect(
        ReportCategorySection.options,
        isNot(contains('Environmental Sanitation')),
      );
      expect(ReportCategorySection.options, const [
        'Garbage & Waste',
        'Drainage & Flooding',
        'Road & Infrastructure',
        'Streetlight & Electrical',
        'Trees & Vegetation',
        'Stray Animals',
        'Noise & Public Nuisance',
        'Peace & Order',
        'Other Community Safety/Sanitation Concern',
      ]);
      final date = DateTime(2026, 10, 21);
      final report = ReportModel(
        reportId: 'historical',
        userId: 'citizen',
        category: 'Environmental Sanitation',
        description: 'Existing report',
        purokSubdivision: 'Purok 1',
        imageUrl: '',
        latitude: 14.3,
        longitude: 121.07,
        status: 'Pending',
        createdAt: date,
        updatedAt: date,
      );
      expect(report.category, 'Environmental Sanitation');
      expect(report.toMap()['category'], 'Environmental Sanitation');
    },
  );
}
