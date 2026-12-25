import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
import 'package:uyghur_dictionary_demo/labels.dart';
import 'package:uyghur_dictionary_demo/main.dart';

void main() {
  // Each widget test must load the proverbs afresh.
  setUp(rootBundle.clear);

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

  test('one match per dictionary word, with its senses together', () {
    final child = matchesFor('بالىلىرىمىز').first;
    expect(child.lemma, 'بالا');
    expect(child.senses.map((e) => e.pos), ['noun', 'adjective']);
    expect(matchesFor('kordum').map((m) => m.lemma), ['كورد', 'كۆرمەك']);
  });

  testWidgets('lists every word that fits, and opens details', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kordum'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^kord  /')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^körmek  /')), findsOneWidget);
    expect(find.text('kördüm'), findsNothing);
    await tester.tap(find.textContaining(RegExp(r'^körmek  /')));
    await tester.pumpAndSettle();
    expect(find.text('kördüm'), findsWidgets);
  });

  testWidgets('reads a sentence word by word', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ئۇ ماڭا ياردەم بەردى'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^yardem bermek  /')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^men  /')), findsOneWidget);
  });

  testWidgets('finds a word by its English meaning', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('house'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^öy  /')), findsOneWidget);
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
