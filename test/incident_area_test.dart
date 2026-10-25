import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/features/reports/widgets/report_purok_subdivision_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all original areas remain in order with unknown appended', () {
    expect(ReportPurokSubdivisionSection.options, [
      'Purok 1',
      'Purok 2',
      'Purok 3',
      'Purok 4',
      'Purok 5',
      'Purok 6',
      'Mercedes',
      'Olivarez 7',
      'Villa Catalina',
      'Telegra',
      'Pragmatic',
      'South Plains 1',
      'South City Homes',
      'St Joseph Village2',
      'Susana Homes',
      'Sitio Pagasa1',
      'Sitio Pagasa2',
      'South Plains 2',
      'Althea Residences',
      'Adelina 3',
      'Adelina Extension',
      'Olivarez South',
      'Olivarez Cmpd',
      'Olivarez Bukid',
      'Welmanville',
      'Citation',
      'United Estates',
      'Town & Country',
      "I'm Not Sure of the Area",
    ]);
  });
  testWidgets(
    'unknown is searchable, stores canonical value and displays correctly',
    (tester) async {
      String? selected;
      final form = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: form,
              child: StatefulBuilder(
                builder: (context, setState) => ReportPurokSubdivisionSection(
                  selectedValue: selected,
                  onChanged: (value) => setState(() => selected = value),
                ),
              ),
            ),
          ),
        ),
      );
      expect(form.currentState!.validate(), isFalse);
      await tester.pump();
      await tester.tap(find.text('Select Purok or Subdivision'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), "not sure");
      await tester.pumpAndSettle();
      await tester.tap(find.text("I'm Not Sure of the Area"));
      await tester.pumpAndSettle();
      expect(selected, 'Area not specified');
      expect(find.text("I'm Not Sure of the Area"), findsOneWidget);
      expect(form.currentState!.validate(), isTrue);

      Future<void> openAndCheck(String label, String query) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField), query);
        await tester.pumpAndSettle();
        final row = find.widgetWithText(ListTile, label);
        expect(row, findsOneWidget);
        expect(
          find.descendant(of: row, matching: find.byIcon(Icons.check_circle)),
          findsOneWidget,
        );
        final surface = tester.widget<Material>(
          find.ancestor(of: row, matching: find.byType(Material)).first,
        );
        expect(surface.color, AppColors.primaryContainer);
        expect(tester.takeException(), isNull);
      }

      await openAndCheck("I'm Not Sure of the Area", 'not sure');
      await tester.enterText(find.byType(TextField), 'Purok 1');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Purok 1'));
      await tester.pumpAndSettle();
      expect(selected, 'Purok 1');
      expect(form.currentState!.validate(), isTrue);

      await openAndCheck('Purok 1', 'Purok 1');
      await tester.enterText(find.byType(TextField), 'not sure');
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(ListTile, "I'm Not Sure of the Area"),
      );
      await tester.pumpAndSettle();
      expect(selected, 'Area not specified');
      expect(form.currentState!.validate(), isTrue);
      await openAndCheck("I'm Not Sure of the Area", 'not sure');
      await tester.tap(
        find.widgetWithText(ListTile, "I'm Not Sure of the Area"),
      );
      await tester.pumpAndSettle();
      expect(selected, 'Area not specified');
      expect(tester.takeException(), isNull);
    },
  );
}
