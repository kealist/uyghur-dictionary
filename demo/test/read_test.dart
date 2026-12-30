import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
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

  test('the words marked in the proverbs are among those that fit', () {
    final proverbs =
        jsonDecode(File('assets/proverbs.json').readAsStringSync()) as List;
    for (final proverb in proverbs) {
      for (final MapEntry(:key, :value)
          in ((proverb['words'] ?? const {}) as Map).entries) {
        expect(matchesFor(key as String).map((m) => m.lemma), contains(value));
        expect((proverb['text'] as String).split(RegExp('[ ،.؟]+')),
            contains(key));
      }
    }
  });

  testWidgets('the word meant in a text comes first', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child:
                    Readings(word: 'سال', script: 'latin', meant: 'سالماق')))));
    double top(String lemma) => tester.getTopLeft(find.text(lemma)).dy;
    expect(top('salmaq'), lessThan(top('sal')));
  });

  testWidgets('a tap on a proverb still explains the word', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const DemoApp());
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    await tester.tapOnText(find.textRange.ofSubstring('بولسا').first);
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^bolmaq  \[')), findsOneWidget);
    // The word as it stands in the proverb is at the top.
    final full = find.textContaining(RegExp(r'^bolsa  \['));
    expect(full, findsOneWidget);
    expect(
        tester.getTopLeft(full).dy,
        lessThan(
            tester.getTopLeft(find.textContaining(RegExp(r'^bolmaq  \['))).dy));
  });
}
