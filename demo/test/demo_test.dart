import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
import 'package:uyghur_dictionary_demo/labels.dart';
import 'package:uyghur_dictionary_demo/main.dart';

void main() {
  test('the dictionary reads every word of the proverbs', () {
    final proverbs =
        jsonDecode(File('assets/proverbs.json').readAsStringSync()) as List;
    expect(proverbs, hasLength(30));
    for (final proverb in proverbs) {
      for (final word in (proverb['text'] as String).split(' ')) {
        expect(uyghur.analyze(word), isNotEmpty, reason: word);
      }
    }
  });

  test('every row of the tables has a form', () {
    for (final tags in verbTable.values) {
      expect(uyghur.conjugate('كەلمەك', tags), isNotEmpty, reason: '$tags');
    }
    for (final tags in nounTable.values) {
      expect(uyghur.decline('بالا', tags), isNotEmpty, reason: '$tags');
    }
  });

  testWidgets('shows the look-up and forms pages', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    expect(find.text('can'), findsWidgets);
    await tester.tap(find.text('Forms'));
    await tester.pumpAndSettle();
    expect(find.text('كەلدىم'), findsOneWidget);
  });
}
