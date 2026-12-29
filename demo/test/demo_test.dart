import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
import 'package:uyghur_dictionary_demo/english.dart';
import 'package:uyghur_dictionary_demo/labels.dart';
import 'package:uyghur_dictionary_demo/main.dart';
import 'package:uyghur_dictionary_demo/random.dart';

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
    expect(matchesFor('كونىسى').first.senses.first.meanings.first,
        startsWith('old'));
    expect(matchesFor('kordum').map((m) => m.lemma), ['كۆرمەك', 'كورد']);
    expect(matchesFor('kordum').first.tags, ['past', '1sg']);
  });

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

  test('the verb table has the meaning of the word in it', () {
    List<String> rows(String verb) =>
        [for (final label in verbTable.keys) verbLabel(label, verb)];
    expect(rows('to come'), [
      'I came',
      'we came',
      'they came',
      'I come, will come',
      'he or she comes, will come',
      'he or she is coming',
      'he or she does not come',
      'I cannot come',
      'he or she used to come',
      'he or she has come',
      'apparently he or she came',
      'if we come',
      'I intend to come',
      "let's come",
      'please come',
      'coming (noun)',
    ]);
    expect(
        rows('to write'),
        containsAll(
            ['I wrote', 'he or she has written', 'he or she is writing']));
    expect(rows('to be late'), [
      'I was late',
      'we were late',
      'they were late',
      'I am, will be late',
      'he or she is, will be late',
      'he or she is being late',
      'he or she is not late',
      'I cannot be late',
      'he or she used to be late',
      'he or she has been late',
      'apparently he or she was late',
      'if we are late',
      'I intend to be late',
      "let's be late",
      'please be late',
      'being late (noun)',
    ]);
    for (final (verb, label, form) in [
      ("to lose one's way", 'I [past]', 'I lost my way'),
      ('to wrap oneself up', 'we [past]', 'we wrapped ourselves up'),
      ("to shake one's head", 'please [base]', 'please shake your head'),
      ("to comb one's hair", 'they [past]', 'they combed their hair'),
      ('to puff and pant', 'I [past]', 'I puffed and panted'),
      ('to carry', 'they [past]', 'they carried'),
      ('to die', '[ing] (noun)', 'dying (noun)'),
      ('to see', '[ing] (noun)', 'seeing (noun)'),
      ('to travel', 'I [past]', 'I travelled'),
      ('to squeeze', '[ing] (noun)', 'squeezing (noun)'),
      ('to open', 'I [past]', 'I opened'),
      ('to equip', 'I [past]', 'I equipped'),
      ('to panic', 'I [past]', 'I panicked'),
      (
        'to watch',
        'he or she [present], will [base]',
        'he or she watches, will watch'
      ),
    ]) {
      expect(verbLabel(label, verb), form);
    }
    expect(tableVerb(['to load (a gun)', 'to aim']), 'to load');
    expect(tableVerb(['to greet each other']), isNull);
    expect(tableVerb(['to almost (do something)', 'to near']), 'to near');
    expect(tableVerb(['to lie', 'to tell lies']), 'to tell lies');
  });

  test('says in English what a form means', () {
    for (final (word, meaning) in [
      ('يازدىم', 'I wrote'),
      ('يېزىۋاتىدۇ', 'he/she/it is writing'),
      ('يازمايمەن', 'I do not, will not write'),
      ('يازالمىدى', 'he/she/it could not write'),
      ('يازسىڭىز', 'if you write'),
      ('يېزىلدى', 'he/she/it was written'),
      ('كەلسۇن', 'let him/her/it come'),
      ('بولدۇڭلار', 'you were'),
      ('بولمىسا', 'if he/she/it is not'),
      ('بارامسەن', 'will you go?'),
      ('شەھەرلىرىمىزگە', 'to our cities'),
      ('ئۇلاردىن', 'from them'),
      ('قەشقەردە', 'in/at Kashgar'),
      // "who wrote" as well as "that was written".
      ('يازغان', 'who/that wrote; written'),
      ('كەلگەن', 'who/that came'),
      ('كەلگەندە', 'when … came'),
      ('كەلگىنىمدە', 'when I came'),
      ('كەلگەنلىكىنى', 'that he/she/it came'),
      ('كەلگەنلەر', 'those who came'),
      ('كەلسىمۇ', 'even if he/she/it comes'),
      ('ئۆزۈم', 'myself'),
      ('ئۆزىنىڭ', 'his/her/its own'),
      ('ھەممىمىز', 'all of us'),
      ('بۇلارنى', 'these (object)'),
      ('مەنمۇ', 'also I'),
      ('شەھەردىكى', 'that is in/at the city'),
      ('چوڭراق', 'larger'),
      ('كەلدى-يۇ', 'he/she/it came, but …'),
      ('كىرە-كىرمەيلا', 'had hardly entered'),
      ('چاي-پاي', 'tea and such'),
      ('گۆش-پۆشلەرنى', 'the meats and such (object)'),
      ('يىغلا-يىغلا', 'crying on and on'),
      ('چوڭ-چوڭ', null),
      ('يازماق', null),
    ]) {
      expect(matchesFor(word).first.gloss, meaning, reason: word);
    }
  });

  test('the noun table has the meaning of the word in it', () {
    for (final (noun, label, form) in [
      ('city', 'from the …', 'from the city'),
      ('city', 'from their … (plural)', 'from their cities'),
      ('city', 'plural', 'cities (plural)'),
      ('teller of legends', 'our … (plural)', 'our tellers of legends'),
      ('husband and wife', 'plural', 'husbands and wives (plural)'),
      ('young man', 'plural', 'young men (plural)'),
      ('German', 'plural', 'Germans (plural)'),
      ('trousers', 'plural', 'trousers (plural)'),
      ('bus', 'plural', 'buses (plural)'),
      ('crisis', 'plural', 'crises (plural)'),
      ('happiness', 'plural', 'plural'),
      ('happiness', 'my …', 'my happiness'),
    ]) {
      expect(nounLabel(label, noun), form);
    }
    expect(nounLabel('to the …', 'Kashgar', name: true), 'to Kashgar');
    expect(
        nounLabel('without any …', 'Kashgar', name: true), 'without Kashgar');
    expect(tableNoun(['an outing (in spring)', 'stroll']), 'outing');
    expect(tableNoun(['on very close terms']), isNull);
  });

  testWidgets('a noun is not shown with the forms of a verb', (tester) async {
    for (final (word, noun, verb) in [
      ('سەيلە', true, false),
      ('ياز', true, false),
      ('يازماق', false, true),
    ]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: WordDetails(word, 'arabic', forms: true))));
      await tester.pumpAndSettle();
      expect(find.text('Noun forms'), noun ? findsOneWidget : findsNothing,
          reason: word);
      expect(find.text('Verb forms'), verb ? findsOneWidget : findsNothing,
          reason: word);
    }
  });

  testWidgets('only words that take noun endings get their table',
      (tester) async {
    for (final (word, label) in [
      ('ئابستراكت', 'from the abstract one'),
      ('مەن', 'from me'),
      ('ئون', 'from the ten'),
      ('ئاخىرى', null),
      ('بىلەن', null),
    ]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: WordDetails(word, 'arabic',
                  key: ValueKey(word), forms: true))));
      await tester.pumpAndSettle();
      expect(find.textContaining('noun endings'),
          label == null ? findsNothing : findsOneWidget,
          reason: word);
      if (label != null) expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('the forms page says when a word has no forms', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: FormsPage(script: 'arabic'))));
    await tester.enterText(find.byType(TextField), 'بىلەن');
    await tester.pumpAndSettle();
    expect(find.textContaining('has no table of forms'), findsOneWidget);
  });

  testWidgets('a common noun comes before a place of the same name',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: WordDetails('قىزىل', 'arabic', forms: true))));
    await tester.pumpAndSettle();
    expect(find.text('from the red'), findsOneWidget);
    expect(find.text('from Kizil'), findsNothing);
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

  testWidgets('lists every word that fits, and opens details', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kordum'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^kord  \[')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^körmek  \[')), findsOneWidget);
    expect(find.text('kördüm'), findsNothing);
    await tester.tap(find.textContaining(RegExp(r'^körmek  \[')));
    await tester.pumpAndSettle();
    expect(find.text('kördüm'), findsWidgets);
  });

  testWidgets('reads a sentence word by word', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ئۇ ماڭا ياردەم بەردى'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^yardem bermek  \[')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^men  \[')), findsOneWidget);
  });

  testWidgets('offers close words for a misspelt one', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'بولىشى');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.textContaining('Did you mean'), findsOneWidget);
    expect(find.textContaining('بولۇش'), findsWidgets);
  });

  testWidgets('guesses the endings of an unknown name', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'كېپلېرنىڭ');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('It may be a name with endings'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^këplër  \[')), findsOneWidget);
  });

  testWidgets('offers the English word meant by a misspelt one',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'freind');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.textContaining('If you meant “friend”'), findsOneWidget);
  });

  testWidgets('finds a word split by a stray space', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'قالغا ن');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.textContaining('not in the dictionary'), findsNothing);
    expect(find.textContaining(RegExp(r'^qalmaq  \[')), findsOneWidget);
  });

  testWidgets('finds a word split at the end of a line', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'قال- غان');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.textContaining('not in the dictionary'), findsNothing);
    expect(find.textContaining(RegExp(r'^qalmaq  \[')), findsOneWidget);
  });

  testWidgets('explains an ending typed on its own', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'maq');
    await tester.pumpAndSettle();
    expect(find.textContaining('“maq” is an ending'), findsOneWidget);
    expect(find.text('to do'), findsOneWidget);
    // It may do several things.
    await tester.enterText(find.byType(TextField).first, 'lar');
    await tester.pumpAndSettle();
    expect(find.textContaining('“lar” is an ending'), findsOneWidget);
  });

  testWidgets('waits for a pause before looking for close words',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'بولىشى');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Did you mean one of these?'), findsNothing);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Did you mean one of these?'), findsOneWidget);
  });

  testWidgets('offers a close word inside a sentence', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'ئۇ چىقېرىپ بەردى');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.textContaining('Did you mean this?'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^chiqarmaq  \[')), findsOneWidget);
  });

  testWidgets('reads each word in the alphabet of the whole text',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'mən heli qong');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining(RegExp(r'^chong  \[')), findsOneWidget);
  });

  testWidgets('finds a word by its English meaning', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('house'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^öy  \[')), findsOneWidget);
  });

  testWidgets('shows the look-up and forms pages', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    expect(find.text('+ can + not'), findsOneWidget);
    expect(find.text('+ present or future + I'), findsOneWidget);
    await tester.tap(find.text('Forms'));
    await tester.pumpAndSettle();
    expect(find.text('كەلدىم'), findsOneWidget);
  });

  testWidgets('text can be made larger and smaller', (tester) async {
    addTearDown(() => textSize.value = 1);
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    double height() =>
        tester.getSize(find.text('How the word is put together')).height;
    final usual = height();
    await tester.tap(find.byTooltip('Text size'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Larger text'));
      await tester.pumpAndSettle();
    }
    await tester.pumpAndSettle();
    expect(find.text('130%'), findsOneWidget);
    expect(height(), greaterThan(usual * 1.2));
  });

  testWidgets('the script and text size are kept for next time',
      (tester) async {
    addTearDown(() {
      textSize.value = 1;
      chosenScript.value = 'arabic';
    });
    SharedPreferences.setMockInitialValues(
        {'script': 'cyrillic', 'textSize': 1.3});
    await rememberChoices();
    expect((chosenScript.value, textSize.value), ('cyrillic', 1.3));
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.byTooltip('Choose a script'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Latin (ULY)').last);
    await tester.pumpAndSettle();
    textSize.value = 1.5;
    final kept = await SharedPreferences.getInstance();
    expect(
        (kept.getString('script'), kept.getDouble('textSize')), ('latin', 1.5));
  });

  testWidgets('nothing overflows on a phone at the largest size',
      (tester) async {
    addTearDown(() => textSize.value = 1);
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    textSize.value = 2;
    await tester.pumpWidget(const DemoApp());
    for (final page in ['Look up', 'Forms', 'Browse']) {
      await tester.tap(find.text(page));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: page);
    }
    await tester.tap(find.byTooltip('Random word'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.text('Another word'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'random word');
    }
  });

  testWidgets('text can be selected and copied, line by line', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('house'));
    await tester.pumpAndSettle();
    final from = tester.getTopRight(find.text('ئۆي').last);
    final to = tester.getBottomRight(
        find.textContaining('noun  house', findRichText: true).first);
    final mouse = await tester.startGesture(from - const Offset(1, -4),
        kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 100));
    await mouse.moveTo(to - const Offset(1, 4));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    expect(copied, startsWith('ئۆي  öy  [ʔøj]\nnoun  house'));
  });

  testWidgets('An English sentence says which words are missing',
      (tester) async {
    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await type('My freind bought red apples');
    expect(find.text('Nothing for “freind”'), findsOneWidget);
    await tester.ensureVisible(find.text('Try “friend”'));
    await tester.tap(find.text('Try “friend”'));
    await tester.pumpAndSettle();
    expect(find.text('My friend bought red apples'), findsOneWidget);
    expect(find.textContaining('Nothing for'), findsNothing);
    await type('my freind');
    expect(find.textContaining('If you meant “my friend”'), findsOneWidget);
    await type('men bazardin alma aldim');
    expect(find.textContaining('If you meant'), findsNothing);
    expect(find.textContaining('Nothing for'), findsNothing);
  });

  testWidgets('An English sentence is answered word by word', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).first, 'where is the hospital');
    await tester.pumpAndSettle();
    expect(
        find.text('Not a translation: Uyghur for each part'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'post office');
    await tester.pumpAndSettle();
    expect(find.text('Uyghur for “post office”'), findsOneWidget);
  });

  testWidgets('An answer with endings names its dictionary word',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'to the city');
    await tester.pumpAndSettle();
    expect(find.textContaining('شەھەرگە'), findsOneWidget);
    expect(find.text('from'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'city');
    await tester.pumpAndSettle();
    expect(find.text('from'), findsNothing);
  });

  test('finds the dictionary word behind an English answer', () {
    String? behind(String english) =>
        wordBehind(uyghur.search(english).first)?.lemma;
    expect(behind('I went to school'), 'مەكتەپكە بارماق');
    expect(behind('my book'), 'كىتاب');
    expect(behind('twenty one'), null);
    expect(behind('house'), null);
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
