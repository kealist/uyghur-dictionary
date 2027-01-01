import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
import 'package:uyghur_dictionary_demo/english.dart';
import 'package:uyghur_dictionary_demo/labels.dart';
import 'package:uyghur_dictionary_demo/main.dart';

void main() {
  // Each widget test must load the proverbs afresh.
  setUp(rootBundle.clear);

  test('every row of the tables has a form', () {
    for (final tags in verbTable.values) {
      expect(uyghur.conjugate('كەلمەك', tags), isNotEmpty, reason: '$tags');
    }
    for (final tags in nounTable.values) {
      expect(uyghur.decline('بالا', tags), isNotEmpty, reason: '$tags');
    }
  });

  test('every whole tense has a form for every person', () {
    for (final (name, says, saysNot, before, after) in wholeTenses) {
      for (final person in persons.keys) {
        for (final tags in [
          [...before, ...after, person],
          [...before, 'negative', ...after, person],
        ]) {
          expect(uyghur.conjugate('كەلمەك', tags), isNotEmpty,
              reason: '$name $tags');
        }
      }
      expect(verbLabel(says, 'to come'), isNot(contains('[')));
      expect(verbLabel(saysNot, 'to be late'), isNot(contains('do not be')));
    }
    expect(verbLabel(wholeTenses[1].$3, 'to be late'),
        'I am not, will not be late');
  });

  testWidgets('the forms on the page can be practised', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: FormsPage(script: 'arabic'))));
    await tester.enterText(find.byType(TextField), 'بالا');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'my'));
    await tester.pumpAndSettle();
    // The usual form and a variant.
    expect(find.text('بالامغا'), findsOneWidget);
    expect(find.text('بالايىمغا'), findsOneWidget);
    await tester.tap(find.text('Practise'));
    await tester.pumpAndSettle();
    for (var i = 0; i < cases.length; i++) {
      expect(find.text('$i of ${cases.length} known'), findsOneWidget);
      await tester.tap(find.text('Show the Uyghur'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I knew it'));
      await tester.pumpAndSettle();
    }
    expect(find.text('You knew all ${cases.length} forms.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Noun forms'), findsOneWidget);
  });

  testWidgets('a noun can be seen in every case for each owner',
      (tester) async {
    for (final owner in owners.keys) {
      for (final tag in cases.keys.skip(1)) {
        expect(uyghur.decline('شەھەر', [if (owner.isNotEmpty) owner, tag]),
            isNotEmpty,
            reason: '$owner $tag');
      }
    }
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: FormsPage(script: 'arabic'))));
    await tester.enterText(find.byType(TextField), 'شەھەر');
    await tester.pumpAndSettle();
    expect(find.text('the city'), findsOneWidget);
    await tester.tap(find.text('our'));
    await tester.pumpAndSettle();
    expect(find.text('from our city'), findsOneWidget);
    expect(find.text('شەھىرىمىزدىن'), findsOneWidget);
    await tester.tap(find.text('more than one'));
    await tester.pumpAndSettle();
    expect(find.text('our cities (object)'), findsOneWidget);
    expect(find.text('شەھەرلىرىمىزنى'), findsOneWidget);
    // A verb has no owner.
    await tester.enterText(find.byType(TextField), 'كەلمەك');
    await tester.pumpAndSettle();
    expect(find.text('Noun forms'), findsNothing);
  });

  testWidgets('a tense can be seen for every person', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: FormsPage(script: 'arabic'))));
    await tester.pumpAndSettle();
    expect(find.text('The first is “I came”.'), findsOneWidget);
    expect(find.text('كەلدىڭلار'), findsOneWidget);
    await tester.tap(find.text('Right now'));
    await tester.tap(find.text('with “not”'));
    await tester.pumpAndSettle();
    expect(find.text('The first is “I am not coming”.'), findsOneWidget);
    expect(find.text('كەلمەيۋاتىمىز'), findsOneWidget);
    // A noun has no tenses.
    await tester.enterText(find.byType(TextField), 'بالا');
    await tester.pumpAndSettle();
    expect(find.text('One tense, every person'), findsNothing);
  });

  test('the verb table has the meaning of the word in it', () {
    List<String> rows(String verb) =>
        [for (final label in verbTable.keys) verbLabel(label, verb)];
    expect(rows('to come'), [
      'I came',
      'you came (polite)',
      'we came',
      'they came',
      'I did not come',
      'I come, will come',
      'he or she comes, will come',
      'do you come? (polite)',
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
      'please do not come',
      'coming (noun)',
    ]);
    expect(
        rows('to write'),
        containsAll(
            ['I wrote', 'he or she has written', 'he or she is writing']));
    expect(rows('to be late'), [
      'I was late',
      'you were late (polite)',
      'we were late',
      'they were late',
      'I was not late',
      'I am, will be late',
      'he or she is, will be late',
      'are you late? (polite)',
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
      'please do not be late',
      'being late (noun)',
    ]);
    for (final (verb, label, form) in [
      ("to lose one's way", 'I [past]', 'I lost my way'),
      (
        "to lose one's way",
        'you [past] (polite)',
        'you lost your way (polite)'
      ),
      (
        "to comb one's hair",
        'do you [base]~? (polite)',
        'do you comb your hair? (polite)'
      ),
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
      ('كەپتۇدەك', 'he/she/it came, they say'),
      ('قەشقەردىنمەن', 'I am from Kashgar'),
      ('مەكتەپتىمىز', 'we are in/at the school'),
      ('كەلگەن-كەلمىگەنلىكىنى', 'that he/she/it came or not'),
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
      ('ئون', 'from ten'),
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

  test('the forms page takes a form or English for a dictionary word', () {
    for (final (text, lemma) in [
      ('كەلمەك', 'كەلمەك'),
      ('كەلدىم', 'كەلمەك'),
      ('keldim', 'كەلمەك'),
      ('to go', 'كەتمەك'),
      ('to the city', 'شەھەر'),
      ('ياز', 'ياز'),
      ('city', 'شەھەر'),
      ('شەھەرلەردىن', 'شەھەر'),
    ]) {
      expect(wordsWithForms(text).first.first.lemma, lemma, reason: text);
    }
    expect(wordsWithForms('بىلەن'), isEmpty);
    expect(wordsWithForms('xyzable'), isEmpty);
  });

  testWidgets('the forms of another word that fits are one tap away',
      (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: FormsPage(script: 'arabic'))));
    await tester.enterText(find.byType(TextField), 'ياز');
    await tester.pumpAndSettle();
    expect(find.text('Noun forms'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'يازماق'));
    await tester.pumpAndSettle();
    expect(find.text('Verb forms'), findsOneWidget);
    expect(find.text('Noun forms'), findsNothing);
  });

  testWidgets('a look-up result leads to all the forms of its word',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'كەلدۇق');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('All its forms'));
    await tester.tap(find.text('All its forms'));
    await tester.pumpAndSettle();
    expect(find.text('Verb forms'), findsOneWidget);
    // The pop-up already shows them, so it has no button of its own.
    expect(
        find.descendant(
            of: find.byType(WordDetails), matching: find.text('All its forms')),
        findsNothing);
  });

  testWidgets('a common noun comes before a place of the same name',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: WordDetails('قىزىل', 'arabic', forms: true))));
    await tester.pumpAndSettle();
    expect(find.text('from the red'), findsOneWidget);
    expect(find.text('from Kizil'), findsNothing);
  });

  testWidgets('a misspelled word gets close ones to choose from',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Forms'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'مەكتەىپ');
    await tester.pumpAndSettle();
    expect(find.text('Did you mean one of these?'), findsOneWidget);
    expect(find.text('مەكتەپ'), findsWidgets);
  });
}
