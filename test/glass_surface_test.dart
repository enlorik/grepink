import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/glass/ambient_background.dart';
import 'package:grepink/widgets/glass/glass_surface.dart';

void main() {
  group('GlassSurface', () {
    testWidgets('blurs its backdrop and uses the given radius/tint', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassSurface(
              blurSigma: 18,
              borderRadius: 20,
              tintColor: Colors.blue,
              padding: EdgeInsets.all(12),
              child: Text('inside the glass'),
            ),
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsOneWidget);
      final filter = tester.widget<BackdropFilter>(
        find.byType(BackdropFilter),
      );
      expect((filter.filter as dynamic).toString(), contains('18.0'));

      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      expect(clip.borderRadius, BorderRadius.circular(20));

      final decorated = tester.widget<DecoratedBox>(
        find.byType(DecoratedBox).first,
      );
      final decoration = decorated.decoration as BoxDecoration;
      expect(decoration.gradient, isNotNull);
      expect(decoration.border, isNotNull);

      expect(find.text('inside the glass'), findsOneWidget);
    });

    testWidgets('skips BackdropFilter entirely when blurSigma is 0', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassSurface(blurSigma: 0, child: Text('flat glass')),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('flat glass'), findsOneWidget);
    });
  });

  group('GlassCard', () {
    testWidgets('fires onTap through its ripple', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlassCard(
              onTap: () => tapped = true,
              child: const Text('tap me'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('tap me'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('renders without an InkWell when there is nothing to tap', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: GlassCard(child: Text('static'))),
        ),
      );
      expect(find.byType(InkWell), findsNothing);
      expect(find.text('static'), findsOneWidget);
    });
  });

  group('AmbientBackground', () {
    testWidgets('renders one blurred blob per color, deterministically placed', (
      tester,
    ) async {
      const colors = [Colors.pink, Colors.orange, Colors.teal];
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AmbientBackground(
              colors: colors,
              baseColor: Colors.white,
              child: Center(child: Text('content')),
            ),
          ),
        ),
      );

      expect(find.byType(ImageFiltered), findsNWidgets(colors.length));
      expect(find.text('content'), findsOneWidget);

      final firstPass = tester
          .widgetList<Positioned>(find.byType(Positioned))
          .map((p) => (p.top, p.left, p.right, p.bottom))
          .toList();

      // Rebuilding with identical inputs must place blobs identically -
      // positions are a pure function of index, not randomized per build.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AmbientBackground(
              colors: colors,
              baseColor: Colors.white,
              child: Center(child: Text('content')),
            ),
          ),
        ),
      );
      final secondPass = tester
          .widgetList<Positioned>(find.byType(Positioned))
          .map((p) => (p.top, p.left, p.right, p.bottom))
          .toList();
      expect(secondPass, firstPass);
    });
  });
}
