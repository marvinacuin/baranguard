import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_theme.dart';
import 'package:baranguard/features/auth/widgets/password_field.dart';
import 'package:baranguard/features/auth/widgets/privacy_policy_section.dart';
import 'package:baranguard/features/auth/widgets/register_account_section.dart';
import 'package:baranguard/features/reports/widgets/report_photo_section.dart';
import 'package:baranguard/features/reports/widgets/report_purok_subdivision_section.dart';
import 'package:baranguard/features/reports/widgets/resolution_proof_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {double scale = 1}) => MaterialApp(
  theme: AppTheme.lightTheme,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(
    body: SingleChildScrollView(
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  ),
);

void main() {
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(393, 852),
    Size(412, 915),
    Size(568, 320),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('report photo fits $size at text scale $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _app(ReportPhotoSection(onImageSelected: (_) {}), scale: scale),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Add a clear incident photo'), findsOneWidget);
        await tester.ensureVisible(find.text('Take Incident Photo'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('subdivision search works above keyboard $size $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        String? selection;
        await tester.pumpWidget(
          _app(
            ReportPurokSubdivisionSection(
              selectedValue: null,
              onChanged: (value) => selection = value,
            ),
            scale: scale,
          ),
        );
        await tester.tap(find.text('Select Purok or Subdivision'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = FakeViewPadding(
          bottom: size.height < 400 ? 160 : 280,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField), 'no such subdivision');
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('No matching location.'),
          50,
          scrollable: find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            ),
          ),
        );
        expect(find.text('No matching location.'), findsOneWidget);
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'Town & Country');
        await tester.pumpAndSettle();
        final option = find.widgetWithText(ListTile, 'Town & Country');
        await tester.scrollUntilVisible(
          option,
          50,
          scrollable: find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(selection, 'Town & Country');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('password visibility label follows toggle state', (tester) async {
    final controller = TextEditingController(text: 'Existing password');
    final semantics = tester.ensureSemantics();
    try {
      var obscure = true;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) => PasswordField(
              controller: controller,
              obscureText: obscure,
              onToggle: () => setState(() => obscure = !obscure),
              validator: (_) => null,
            ),
          ),
        ),
      );
      expect(find.byTooltip('Show password'), findsOneWidget);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        isFalse,
      );
      expect(controller.text, 'Existing password');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });

  testWidgets('registration password controls have state-aware labels', (
    tester,
  ) async {
    final controllers = List.generate(3, (_) => TextEditingController());
    final semantics = tester.ensureSemantics();
    try {
      var obscurePassword = true;
      var obscureConfirm = true;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) => RegisterAccountSection(
              emailController: controllers[0],
              passwordController: controllers[1],
              confirmPasswordController: controllers[2],
              obscurePassword: obscurePassword,
              obscureConfirmPassword: obscureConfirm,
              onTogglePassword: () =>
                  setState(() => obscurePassword = !obscurePassword),
              onToggleConfirmPassword: () =>
                  setState(() => obscureConfirm = !obscureConfirm),
            ),
          ),
        ),
      );
      expect(find.byTooltip('Show password'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Show password').first);
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsOneWidget);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsNWidgets(2));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      for (final controller in controllers) {
        controller.dispose();
      }
    }
  });

  testWidgets('consent links meet Android targets and open their dialogs', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _app(PrivacyPolicySection(agree: false, onChanged: (_) {})),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      for (final title in ['Terms and Conditions', 'Privacy Policy']) {
        final consent = find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              widget.text.toPlainText().startsWith('I agree to the '),
        );
        expect(consent, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(consent);
        final start = paragraph.text.toPlainText().indexOf(title);
        expect(start, greaterThanOrEqualTo(0));
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + title.length),
        );
        expect(boxes, isNotEmpty);
        await tester.tapAt(
          paragraph.localToGlobal(boxes.first.toRect().center),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(title),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      }
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'resolution photo announces its action and still opens zoom view',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _app(
            const ResolutionProofSection(
              reportData: {
                'status': 'Resolved',
                'resolutionImageUrl': 'https://example.test/proof.jpg',
              },
            ),
          ),
        );
        final image = find.bySemanticsLabel(
          'Open resolution proof full screen',
        );
        expect(image, findsOneWidget);
        await tester.tap(image);
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.byTooltip('Back'), findsOneWidget);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  test('status text meets contrast without changing marker colors', () {
    double contrast(Color foreground, Color background) =>
        (background.computeLuminance() + 0.05) /
        (foreground.computeLuminance() + 0.05);
    for (final color in [
      AppColors.pending,
      AppColors.inProgress,
      AppColors.resolved,
    ]) {
      final background = Color.alphaBlend(
        color.withValues(alpha: 0.12),
        Colors.white,
      );
      expect(
        contrast(AppColors.statusText(color), background),
        greaterThanOrEqualTo(4.5),
      );
    }
    expect(AppColors.pending, const Color(0xFFB86B00));
    expect(AppColors.inProgress, const Color(0xFF1E63B5));
    expect(AppColors.resolved, const Color(0xFF2E7D32));
  });
}
