import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/live_markdown_controller.dart';

void main() {
  const base = TextStyle(fontSize: 15, color: Color(0xFF493B44));

  List<InlineSpan> spansOf(LiveMarkdownController c, BuildContext context) =>
      c
          .buildTextSpan(context: context, style: base, withComposing: false)
          .children!;

  Widget harness(WidgetBuilder builder) =>
      MaterialApp(home: Builder(builder: builder));

  testWidgets('bold renders bold and hides its ** markers when cursor is away', (
    tester,
  ) async {
    final controller = LiveMarkdownController(text: 'before **bold** after')
      ..selection = const TextSelection.collapsed(offset: 0);
    await tester.pumpWidget(
      harness((context) {
        final spans = spansOf(controller, context);
        final flat = spans.map((s) => (s as TextSpan).text ?? '').join();
        expect(flat, 'before **bold** after');

        final boldSpan = spans.firstWhere(
          (s) => (s as TextSpan).text == 'bold',
        ) as TextSpan;
        expect(boldSpan.style!.fontWeight, FontWeight.w600);

        final markerSpans = spans
            .whereType<TextSpan>()
            .where((s) => s.text == '**')
            .toList();
        expect(markerSpans, hasLength(2));
        for (final marker in markerSpans) {
          expect(marker.style!.fontSize, lessThan(base.fontSize!));
        }
        return const SizedBox();
      }),
    );
  });

  testWidgets('markers reveal at full size once the cursor sits inside the span', (
    tester,
  ) async {
    final controller = LiveMarkdownController(text: 'before **bold** after');
    // Position the cursor inside "bold" (index of the 'o' in bold).
    final insideIndex = controller.text.indexOf('bold') + 2;
    controller.selection = TextSelection.collapsed(offset: insideIndex);
    await tester.pumpWidget(
      harness((context) {
        final spans = spansOf(controller, context);
        final markerSpans = spans
            .whereType<TextSpan>()
            .where((s) => s.text == '**')
            .toList();
        expect(markerSpans, hasLength(2));
        for (final marker in markerSpans) {
          expect(marker.style!.fontSize, base.fontSize);
        }
        return const SizedBox();
      }),
    );
  });

  testWidgets('links render as styled label with the url/brackets hidden until focused', (
    tester,
  ) async {
    final controller =
        LiveMarkdownController(text: 'Check the [Rust reference](https://example.com) docs.')
          ..selection = const TextSelection.collapsed(offset: 0);
    await tester.pumpWidget(
      harness((context) {
        final spans = spansOf(controller, context);
        final flat = spans.map((s) => (s as TextSpan).text ?? '').join();
        expect(flat, 'Check the [Rust reference](https://example.com) docs.');

        final label = spans.firstWhere(
          (s) => (s as TextSpan).text == 'Rust reference',
        ) as TextSpan;
        expect(label.style!.decoration, TextDecoration.underline);

        final bracket = spans.firstWhere(
          (s) => (s as TextSpan).text == '[',
        ) as TextSpan;
        expect(bracket.style!.fontSize, lessThan(base.fontSize!));
        final urlPart = spans.firstWhere(
          (s) => (s as TextSpan).text == '](https://example.com)',
        ) as TextSpan;
        expect(urlPart.style!.fontSize, lessThan(base.fontSize!));
        return const SizedBox();
      }),
    );
  });

  testWidgets('a heading line renders larger/bold with the # markers hidden', (
    tester,
  ) async {
    final controller = LiveMarkdownController(text: '## Compound values')
      ..selection = const TextSelection.collapsed(offset: 15);
    await tester.pumpWidget(
      harness((context) {
        final spans = spansOf(controller, context);
        final flat = spans.map((s) => (s as TextSpan).text ?? '').join();
        expect(flat, '## Compound values');
        final marker = spans.first as TextSpan;
        expect(marker.text, '## ');
        expect(marker.style!.fontSize, lessThan(base.fontSize!));
        final bodySpan = spans.firstWhere(
          (s) => (s as TextSpan).text!.contains('Compound'),
        ) as TextSpan;
        expect(bodySpan.style!.fontWeight, FontWeight.w600);
        expect(bodySpan.style!.fontSize, 20.0);
        return const SizedBox();
      }),
    );
  });
}
