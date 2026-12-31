import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
import 'package:uyghur_dictionary_demo/labels.dart';
import 'package:uyghur_dictionary_demo/main.dart';
import 'package:uyghur_dictionary_demo/random.dart';

void main() {
  test('the verb found for a question with "what" is a statement', () {
    String said(String text) => [
          for (final entry in searchFor(text))
            asStatement(entry, entry.meanings.first)
        ].join(', ');
    expect(said('what is he doing'), contains('he is doing'));
    expect(said('is he sleeping'), contains('is he sleeping'));
  });

  test(
      'the most used words have both of two spelt alike, and no characters of novels',
      () {
    final used =
        uyghur.browse(explained: true, common: mostUsed, count: 3000).entries;
    bool has(String lemma, String pos) =>
        used.any((e) => e.lemma == lemma && e.pos == pos);
    expect(has('يۈز', 'noun') && has('يۈز', 'numeral'), isTrue);
    expect(has('كېسەل', 'noun') && has('كېسەل', 'adjective'), isTrue);
    expect(
        has('رەھمەت', 'interjection') && has('بۇرۇن', 'postposition'), isTrue);
    expect(used.where((e) => e.meanings.first == 'a personal name'), isEmpty);
  });

  testWidgets(
      'Browse opens on the most used words, and shows all of them when asked',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    final used = uyghur.browse(explained: true, common: mostUsed);
    expect(used.total, inInclusiveRange(800, 2000));
    expect(find.text(used.entries.first.lemma), findsOneWidget);
    await tester.tap(find.textContaining('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('ئابابەكرى'), findsOneWidget);
    expect(find.textContaining('Show all'), findsNothing);
  });

  // Each widget test must load the proverbs afresh.
  setUp(rootBundle.clear);

  testWidgets('browses by kind of word and letter, drawing only what is seen',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most used'));
    await tester.pumpAndSettle();
    final total = uyghur.browse(explained: true, count: 0).total;
    expect(total, greaterThan(10000));
    expect(find.text('ئابابەكرى'), findsOneWidget);
    expect(find.byType(FittedBox).evaluate().length, lessThan(40));

    await tester.tap(find.text('All words'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verbs').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ي'));
    await tester.pumpAndSettle();
    final verbs = uyghur.browse(pos: 'verb', start: 'ي', explained: true);
    expect(find.text('${verbs.total} words'), findsOneWidget);
    expect(find.text(verbs.entries.first.lemma), findsOneWidget);

    await tester.tap(find.text(verbs.entries.first.lemma));
    await tester.pumpAndSettle();
    expect(find.textContaining('Verb forms'), findsOneWidget);
  });

  testWidgets('browses words that begin with what is typed, in any script',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most used'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ي'));
    await tester.pumpAndSettle();
    final found = uyghur.browse(start: 'مەكت', explained: true);
    expect(found.total, inInclusiveRange(3, 100));
    for (final typed in ['mekt', 'مەكت', 'мәкт']) {
      await tester.enterText(find.byType(TextField), typed);
      await tester.pumpAndSettle();
      expect(find.text('${found.total} words'), findsOneWidget);
      expect(find.text(found.entries.first.lemma), findsOneWidget);
    }
    // A letter tapped takes the place of what was typed.
    await tester.tap(find.text('ي'));
    await tester.pumpAndSettle();
    expect(find.text('мәкт'), findsNothing);
    expect(find.text(found.entries.first.lemma), findsNothing);
  });

  testWidgets('a word opened from the list is written once', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most used'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ئابابەكرى'));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(WordDetails), matching: find.text('ئابابەكرى')),
        findsOneWidget);
  });

  testWidgets('browses only common words when asked', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most used'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ي'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Show all'), findsNothing);
    await tester.tap(find.text('Most used'));
    await tester.pumpAndSettle();
    final common = uyghur.browse(start: 'ي', explained: true, common: mostUsed);
    expect(common.total,
        lessThan(uyghur.browse(start: 'ي', explained: true).total * 2 ~/ 3));
    expect(find.text('${common.total} most used words'), findsOneWidget);
    expect(find.text(common.entries.first.lemma), findsOneWidget);
  });

  testWidgets('shows one random word after another, and goes back',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.byTooltip('Random word'));
    await tester.pumpAndSettle();
    String shown() => tester.widget<WordDetails>(find.byType(WordDetails)).word;
    final first = shown();
    expect(uyghur.lookup(first).any((e) => e.meanings.isNotEmpty), isTrue);
    expect(find.text('No English meaning yet.'), findsNothing);

    await tester.tap(find.text('Another word'));
    await tester.pumpAndSettle();
    final second = shown();
    expect(second, isNot(first));
    await tester.tap(find.byTooltip('Previous word'));
    await tester.pumpAndSettle();
    expect(shown(), first);
    await tester.tap(find.text('Another word'));
    await tester.pumpAndSettle();
    expect(shown(), second);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page about a word leaves out what else it may be a form of',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: WordDetails('كاساپەتچىلىك', 'arabic', forms: true))));
    await tester.pumpAndSettle();
    expect(find.textContaining('words fit'), findsNothing);
    expect(find.textContaining('calamity'), findsWidgets);
  });

  testWidgets('a random word in Browse is one of those listed', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most used'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All words'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verbs').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Random word'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      final word = tester.widget<WordDetails>(find.byType(WordDetails)).word;
      expect(uyghur.lookup(word).map((e) => e.pos), contains('verb'));
      await tester.tap(find.text('Another word'));
      await tester.pumpAndSettle();
    }
  });

  test('a random word is explained and is not a name', () {
    for (var i = 0; i < 30; i++) {
      final word = anyWord();
      expect(word.meanings, isNotEmpty);
      expect(word.pos, isNot('name'));
    }
  });

  testWidgets('jumps to the end of the whole list', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most used'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('With a meaning'));
    await tester.pumpAndSettle();
    final list = tester.widget<CustomScrollView>(find.byType(CustomScrollView));
    list.controller!.jumpTo(list.controller!.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final total = uyghur.browse(count: 0).total;
    final last = uyghur.browse(from: total - 1).entries.single;
    expect(find.text(last.lemma), findsWidgets);
  });

  test('every kind of word and first letter has words, and none is left out',
      () {
    final total = uyghur.browse(count: 0).total;
    int count({String? pos, String start = ''}) =>
        uyghur.browse(pos: pos, start: start, count: 0).total;
    for (final kind in wordKinds.keys.skip(1)) {
      expect(count(pos: kind), isPositive, reason: kind);
    }
    final byLetter = [for (final letter in firstLetters) count(start: letter)];
    expect(byLetter, everyElement(isPositive));
    expect(byLetter.reduce((a, b) => a + b), total);
  });
}
