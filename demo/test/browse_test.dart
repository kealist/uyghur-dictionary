import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
import 'package:uyghur_dictionary_demo/labels.dart';
import 'package:uyghur_dictionary_demo/main.dart';
import 'package:uyghur_dictionary_demo/random.dart';

void main() {
  // Each widget test must load the proverbs afresh.
  setUp(rootBundle.clear);

  testWidgets('browses by kind of word and letter, drawing only what is seen',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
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

  testWidgets('browses only common words when asked', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Common'));
    await tester.pumpAndSettle();
    final common = uyghur.browse(start: 'ي', explained: true, common: 3);
    expect(common.total,
        lessThan(uyghur.browse(start: 'ي', explained: true).total * 2 ~/ 3));
    expect(find.text('${common.total} words'), findsOneWidget);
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
