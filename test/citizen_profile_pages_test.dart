import 'package:baranguard/core/theme/app_theme.dart';
import 'package:baranguard/features/dashboard/presentation/pages/account_settings_screen.dart';
import 'package:baranguard/features/dashboard/presentation/pages/help_support_screen.dart';
import 'package:baranguard/features/dashboard/presentation/pages/about_baranguard_screen.dart';
import 'package:baranguard/features/reports/widgets/report_category_section.dart';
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
      for (final page in [
        'Account Settings',
        'Help & Support',
        'About BARANGUARD',
      ]) {
        testWidgets('$page fits $size at $scale and Back returns', (
          tester,
        ) async {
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
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => switch (page) {
                          'Account Settings' => AccountSettingsScreen(
                            personalInformation: () => {
                              'Address': List.filled(
                                12,
                                'Long address',
                              ).join(' '),
                              'Contact Number': '09123456789',
                              'Birth Date': '2000-01-01',
                              'Age': '26',
                              'Account Role': 'Citizen',
                            },
                            refreshProfile: () async {},
                            profileError: () => null,
                          ),
                          'Help & Support' => const HelpSupportScreen(),
                          _ => const AboutBaranguardScreen(),
                        },
                      ),
                    ),
                    child: const Text('Open profile page'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open profile page'));
          await tester.pumpAndSettle();
          expect(find.text(page), findsOneWidget);
          for (var i = 0; i < 8; i++) {
            await tester.drag(
              find.byType(SingleChildScrollView).first,
              const Offset(0, -350),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.text('Open profile page'), findsOneWidget);
        });
      }
    }
  }
  testWidgets(
    'Account Settings retries through the shared loader and reads refreshed values',
    (tester) async {
      Object? error = StateError('offline');
      var calls = 0;
      var address = 'Old address';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AccountSettingsScreen(
            personalInformation: () => {'Address': address},
            refreshProfile: () async {
              calls++;
              address = 'Updated address';
              error = null;
            },
            profileError: () => error,
          ),
        ),
      );
      expect(
        find.text('Unable to load your profile. Please try again.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Updated address'), findsOneWidget);
      expect(find.text('Old address'), findsNothing);
    },
  );
  testWidgets('FAQ uses supported categories and Philippine daily quota', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const HelpSupportScreen()),
    );
    await tester.tap(find.text('What types of issues can I report?'));
    await tester.pumpAndSettle();
    expect(find.text(ReportCategorySection.options.join('\n')), findsOneWidget);
    final quota = find.text('What is the daily report limit?');
    await tester.ensureVisible(quota);
    await tester.tap(quota);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('midnight Philippine time (UTC+8)'),
      findsOneWidget,
    );
  });
}
