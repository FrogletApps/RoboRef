import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/core/widgets/qr_image_view.dart';
import 'package:roboref/features/home/screens/share_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

void main() {
  testWidgets('ShareScreen renders actual QrImageView linking to https://roboref.app', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ShareScreen(),
      ),
    );

    // Verify Title and Text
    expect(find.text('Share RoboRef'), findsOneWidget);
    expect(find.text('https://roboref.app'), findsNWidgets(2)); // Card and copy bar
    expect(find.byWidgetPredicate((widget) => widget is RichText && widget.text.toPlainText().contains('RoboRef.app')), findsOneWidget);

    // Verify QrImageView is present
    final qrFinder = find.byType(QrImageView);
    expect(qrFinder, findsOneWidget);
    expect(tester.widget<QrImageView>(qrFinder).data, equals('https://roboref.app'));

    final shareScreen = tester.widget<ShareScreen>(find.byType(ShareScreen));
    expect(shareScreen.shareUrl, equals('https://roboref.app'));

    // Verify Copy Link button
    expect(find.text('Copy Link'), findsOneWidget);
  });

  testWidgets('QrImageView honors explicit size and falls back to shortest constraint', (WidgetTester tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: QrImageView(
            data: 'https://roboref.app',
            size: 200,
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(QrImageView)), equals(const Size(200, 200)));

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140, maxHeight: 180),
            child: const QrImageView(
              data: 'https://roboref.app',
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(Container)), equals(const Size(140, 140)));
  });

  testWidgets('QrImageView caches QrImage across identical rebuilds and repaints when data changes', (WidgetTester tester) async {
    CustomPaint findQrPaint() => tester.widget<CustomPaint>(
          find.descendant(
            of: find.byType(QrImageView),
            matching: find.byType(CustomPaint),
          ),
        );

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: QrImageView(
          data: 'https://roboref.app',
          size: 180,
          padding: EdgeInsets.zero,
        ),
      ),
    );
    final initialPainter = findQrPaint().painter!;
    final recorder = ui.PictureRecorder();
    initialPainter.paint(Canvas(recorder), const Size(180, 180));
    recorder.endRecording().dispose();

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: QrImageView(
          data: 'https://roboref.app',
          size: 180,
          padding: EdgeInsets.zero,
        ),
      ),
    );
    final sameDataPainter = findQrPaint().painter!;
    expect(sameDataPainter.shouldRepaint(initialPainter), isFalse);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: QrImageView(
          data: 'https://roboref.app/?joinShare=ABC123',
          size: 180,
          padding: EdgeInsets.zero,
        ),
      ),
    );
    final updatedDataPainter = findQrPaint().painter!;
    expect(updatedDataPainter.shouldRepaint(initialPainter), isTrue);
  });

  testWidgets('QrImageView handles oversized input without throwing', (WidgetTester tester) async {
    final oversizedData = 'A' * 5000;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: QrImageView(
          data: oversizedData,
          size: 160,
        ),
      ),
    );
    expect(find.byType(QrImageView), findsOneWidget);
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(QrImageView),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), const Size(160, 160));
    recorder.endRecording().dispose();
  });

  testWidgets('ShareScreen uses live URL when Emulate Live is enabled in test env', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'debug_emulate_live': true});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
        ],
        child: const MaterialApp(
          home: ShareScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('https://roboref.app'), findsNWidgets(2));
    expect(find.text('https://test.roboref.app'), findsNothing);
    expect(tester.widget<QrImageView>(find.byType(QrImageView)).data, equals('https://roboref.app'));

    // With Emulate Live off in test env, uses test URL
    await prefs.setBool('debug_emulate_live', false);
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('share_screen_emulate_live_off_scope'),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
        ],
        child: const MaterialApp(
          home: ShareScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('https://test.roboref.app'), findsNWidgets(2));
    expect(tester.widget<QrImageView>(find.byType(QrImageView)).data, equals('https://test.roboref.app'));
  });
}
