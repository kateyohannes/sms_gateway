import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/core/responsive/responsive_layout.dart';

void main() {
  group('ResponsiveLayout Tests', () {
    testWidgets('Renders compact builder on compact screen size', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: ResponsiveLayout(
            compact: (_) => const Text('COMPACT_VIEW'),
            medium: (_) => const Text('MEDIUM_VIEW'),
            expanded: (_) => const Text('EXPANDED_VIEW'),
          ),
        ),
      );

      expect(find.text('COMPACT_VIEW'), findsOneWidget);
      expect(find.text('MEDIUM_VIEW'), findsNothing);
    });

    testWidgets('Renders medium builder on tablet/medium screen size', (tester) async {
      tester.view.physicalSize = const Size(700, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: ResponsiveLayout(
            compact: (_) => const Text('COMPACT_VIEW'),
            medium: (_) => const Text('MEDIUM_VIEW'),
            expanded: (_) => const Text('EXPANDED_VIEW'),
          ),
        ),
      );

      expect(find.text('MEDIUM_VIEW'), findsOneWidget);
    });

    testWidgets('Renders expanded builder on large desktop screen size', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: ResponsiveLayout(
            compact: (_) => const Text('COMPACT_VIEW'),
            medium: (_) => const Text('MEDIUM_VIEW'),
            expanded: (_) => const Text('EXPANDED_VIEW'),
          ),
        ),
      );

      expect(find.text('EXPANDED_VIEW'), findsOneWidget);
    });

    testWidgets('ResponsiveCenteredContent applies maxWidth constraint', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: ResponsiveCenteredContent(
            maxWidth: 600,
            child: SizedBox(width: 1000, height: 100, key: Key('child_box')),
          ),
        ),
      );

      final box = tester.renderObject<RenderBox>(find.byKey(const Key('child_box')));
      expect(box.size.width, lessThanOrEqualTo(600));
    });
  });
}
