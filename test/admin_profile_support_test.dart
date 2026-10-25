import 'package:baranguard/core/theme/app_theme.dart';
import 'package:baranguard/features/admin/presentation/screens/admin_profile_screen.dart';
import 'package:baranguard/features/admin/presentation/screens/admin_help_support_screen.dart';
import 'package:baranguard/features/dashboard/presentation/pages/about_baranguard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [
    const Size(320, 568),
    const Size(360, 640),
    const Size(393, 852),
    const Size(412, 915),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'support navigation and expanded FAQs fit $size scale=$scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                appBar: AppBar(title: const Text('Admin Profile')),
                body: const SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: AdminInformationSupportSection(),
                  ),
                ),
              ),
            ),
          );
          expect(find.text('Information & Support'), findsOneWidget);
          expect(find.text('Help & Support'), findsOneWidget);
          expect(find.text('About BARANGUARD'), findsOneWidget);
          await tester.tap(find.text('Help & Support'));
          await tester.pumpAndSettle();
          expect(find.byType(AdminHelpSupportScreen), findsOneWidget);
          final questions = tester
              .widgetList<ExpansionTile>(find.byType(ExpansionTile))
              .map((tile) => (tile.title as Text).data!)
              .toList();
          expect(questions, hasLength(7));
          for (final question in questions) {
            final tile = find.widgetWithText(ExpansionTile, question);
            await tester.scrollUntilVisible(
              tile,
              180,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(
              find.descendant(of: tile, matching: find.text(question)),
            );
            await tester.pumpAndSettle();
            expect(tester.widget<ExpansionTile>(tile).children, isNotEmpty);
            expect(tester.takeException(), isNull);
            await tester.drag(
              find.byType(SingleChildScrollView).first,
              const Offset(0, -140),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          expect(find.textContaining('60 days for subsequent'), findsOneWidget);
          expect(
            find.textContaining('Removed reports are excluded'),
            findsOneWidget,
          );
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.text('Admin Profile'), findsOneWidget);
          final about = find.text('About BARANGUARD');
          await tester.ensureVisible(about);
          await tester.tap(about);
          await tester.pumpAndSettle();
          expect(find.byType(AboutBaranguardScreen), findsOneWidget);
          expect(find.textContaining('ACUIN, MARVIN T.'), findsOneWidget);
          expect(
            find.textContaining('FAMINIALAGAO, JULIA SOFFIA B.'),
            findsOneWidget,
          );
          expect(find.textContaining('OSIT, MIGUEL RAMSES P.'), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.byType(AdminInformationSupportSection), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
