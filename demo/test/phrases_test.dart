import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uyghur_dictionary_demo/main.dart';
import 'package:uyghur_dictionary_demo/order.dart';
import 'package:uyghur_dictionary_demo/phrases.dart';

void main() {
  // Each widget test must load the proverbs afresh.
  setUp(rootBundle.clear);

  test('the phrases are what the dictionary answers', () {
    for (final MapEntry(key: topic, value: rows) in phrases.entries) {
      for (final (english, said) in rows) {
        final parts = searchFor(english);
        expect(inUyghurOrder(english, parts) ?? parts.firstOrNull?.lemma, said,
            reason: '$topic: $english');
      }
    }
  });

  testWidgets('phrases open by topic, are practised, and looked up by a tap',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phrases for travelling'));
    await tester.pumpAndSettle();
    final (first, said) = phrases.values.first.first;
    expect(find.text(first), findsOneWidget);
    expect(find.text(said), findsOneWidget);

    await tester.tap(find.text('Understanding'));
    await tester.pumpAndSettle();
    expect(find.text(first), findsNothing);

    await tester.tap(find.text('Practise'));
    await tester.pumpAndSettle();
    expect(find.text('0 of ${phrases['Understanding']!.length} known'),
        findsOneWidget);
    await tester.tap(find.text('Show the Uyghur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I knew it'));
    await tester.pumpAndSettle();
    expect(find.text('1 of ${phrases['Understanding']!.length} known'),
        findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.text('I do not understand'));
    await tester.pumpAndSettle();
    expect(find.text('Practise'), findsNothing);
    expect(
        find.widgetWithText(TextField, 'I do not understand'), findsOneWidget);
    // The look-up is remembered after a while.
    await tester.pump(const Duration(seconds: 3));
  });
}
