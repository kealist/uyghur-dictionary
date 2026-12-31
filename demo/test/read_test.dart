import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
import 'package:uyghur_dictionary_demo/main.dart';

void main() {
  testWidgets(
      'the pop-up of a word in a sentence keeps the sense of the sentence',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Interlinear(
                null, uyghur.analyzeText('ئۈچ ئايدىن كېيىن'), 'arabic'))));
    await tester.tap(find.text('ئايدىن'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('month; moon', findRichText: true), findsOneWidget);
  });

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

  test('a text in any script is read, and other languages are not', () {
    expect(asUyghurText('men mektepke bardim, u kelmidi.'),
        'مەن مەكتەپكە باردىم، ئۇ كەلمىدى.');
    expect(
        asUyghurText('مەن باردىم.\n\nئۇ كەلدى.'), 'مەن باردىم.\n\nئۇ كەلدى.');
    expect(asUyghurText('I went to school yesterday'), isNull);
    expect(asUyghurText(''), isNull);
  });

  testWidgets('shows the meanings under the words, and remembers the choice',
      (tester) async {
    addTearDown(() {
      ownText.value = '';
      meaningsShown.value = false;
    });
    SharedPreferences.setMockInitialValues(
        {'ownText': '«كىتاب» ئالدىم، كەلدىم.'});
    await rememberChoices();
    await tester.pumpWidget(const DemoApp());
    await tester.pumpAndSettle();
    expect(find.text('I took'), findsNothing);
    await tester.tap(find.text('Meanings under each word'));
    await tester.pumpAndSettle();
    expect(find.text('I took'), findsOneWidget);
    // Marks stay with their words.
    expect(find.text('«كىتاب»'), findsOneWidget);
    expect(find.text('ئالدىم،'), findsOneWidget);
    expect(find.text('كەلدىم.'), findsOneWidget);
    final kept = await SharedPreferences.getInstance();
    expect(kept.getBool('meaningsShown'), isTrue);
    await tester.tap(find.text('I took'));
    await tester.pumpAndSettle();
    expect(tester.widget<WordDetails>(find.byType(WordDetails)).word, 'ئالدىم');
  });

  testWidgets('a text of the reader is kept, and its words can be tapped',
      (tester) async {
    addTearDown(() => ownText.value = '');
    SharedPreferences.setMockInitialValues({});
    await rememberChoices();
    await tester.pumpWidget(const DemoApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read a text of your own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'mektepke');
    await tester.pump(const Duration(seconds: 1));
    final shown = find
        .byWidgetPredicate((w) => w is TappableText && w.text == 'مەكتەپكە');
    expect(shown, findsOneWidget);
    await tester.tapAt(tester.getTopRight(shown) + const Offset(-20, 20));
    await tester.pumpAndSettle();
    expect(
        tester.widget<WordDetails>(find.byType(WordDetails)).word, 'مەكتەپكە');
    final kept = await SharedPreferences.getInstance();
    expect(kept.getString('ownText'), 'mektepke');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'hello my friend');
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Is the text in Uyghur?'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove the text'));
    await tester.pumpAndSettle();
    expect(find.text('Read a text of your own'), findsOneWidget);
    expect(kept.getString('ownText'), '');
  });
}
