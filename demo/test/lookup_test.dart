import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
import 'package:uyghur_dictionary_demo/main.dart';
import 'package:uyghur_dictionary_demo/order.dart';

void main() {
  test('a search with no answer has no sentence, and does not fail', () {
    for (final text in ['xyzzy', 'where is the xyzzy', '', '?']) {
      expect(inUyghurOrder(text, searchFor(text)), isNull);
    }
  });

  test('the ending of a name is written in the chosen script', () {
    expect(inScript('Kevinنى كۆردۈم', 'latin'), 'Kevinni kördüm');
    expect(inScript('Kevinنىڭ ماشىنىسى', 'cyrillic'), 'Kevinниң машиниси');
    expect(inScript('Kevinنى', 'arabic'), 'Kevinنى');
  });

  test('who, what, when, where and with whom make a sentence in any combination',
      () {
    for (final who in ['I', 'my brother', 'the teacher', 'Kevin']) {
      for (final did in [
        'read the book', 'bought bread', 'saw my friend', 'wrote a long letter', //
        'gave the book to my sister', 'told me the truth', 'closed the door',
        'opened the window', 'waited for the bus', 'slept'
      ]) {
        for (final how in [
          'yesterday', 'last week', 'at home', 'in the garden', 'at nine', //
          'in the morning', 'with my friend', 'every day', 'again', 'slowly',
          'at home yesterday', 'in the kitchen in the morning', 'after work'
        ]) {
          final english = '$who $did $how';
          final said = sentenceShown(english, searchFor(english));
          expect(said, isNotNull, reason: english);
          final last = uyghur.analyzeText(said!).last.readings;
          expect(last.any((r) => r.entry.pos == 'verb' && r.tags.isNotEmpty), isTrue,
              reason: '$english: $said');
        }
      }
    }
  });

  test('a sentence ends where the dictionary says it does', () {
    final grammar = jsonDecode(File('../data/grammar.json').readAsStringSync());
    expect([for (final end in sentenceEnds) end.pattern],
        grammar['english']['sentences']['ends']);
  });

  test('a loose spelling shows how the form is usually written', () {
    expect(matchesFor('كىتاپلارنى').first.usual, 'كىتابلارنى');
    expect(matchesFor('دىدى').first.usual, 'دېدى');
    expect(matchesFor('كىتابلارنى').first.usual, isNull);
    // The dictionary word itself is shown anyway.
    expect(matchesFor('جاۋاپ').first.usual, isNull);
  });

  // Each widget test must load the proverbs afresh.
  setUp(rootBundle.clear);

  test('one match per dictionary word, with its senses together', () {
    final child = matchesFor('بالىلىرىمىز').first;
    expect(child.lemma, 'بالا');
    expect(child.senses.map((e) => e.pos), ['noun', 'adjective']);
    expect(matchesFor('كونىسى').first.senses.first.meanings.first,
        startsWith('old'));
    expect(matchesFor('kordum').map((m) => m.lemma), ['كۆرمەك', 'كورد']);
    expect(matchesFor('kordum').first.tags, ['past', '1sg']);
  });

  testWidgets('lists every word that fits, and opens details', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('kordum'));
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
    await tester.ensureVisible(find.text('ئۇ ماڭا ياردەم بەردى'));
    await tester.tap(find.text('ئۇ ماڭا ياردەم بەردى'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^yardem bermek  \[')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^men  \[')), findsOneWidget);
  });

  test('says shortly what a word means', () {
    for (final (word, meaning) in const [
      ('تەييارمەن', 'I am ready'),
      ('ئوقۇتقۇچىمۇسىز', 'are you a teacher?'),
      ('ئېگىزمەن', 'I am tall'),
      ('ياشتىمەن', 'I am years old'),
      ('بېرەلەمسىز', 'can you give?'),
      ('كۆرگەنمۇسىز', 'have you seen?'),
      ('كۆردىڭىزمۇ', 'did you see?'),
      ('ئىدىم', 'I was'),
      ('بارمۇ', 'is there?'),
      ('يىراقمۇ', 'is it far?'),
      ('بۇ يەردە', 'here'),
      ('بېشىم ئاغرىيدۇ', 'I have a headache'),
      ('ئورنىدىن تۇرىدۇ', 'he/she/it stands up'),
      ('كەلمەيدۇ', 'he/she/it does not come'),
      ('كېچىكمەيمەن', 'I am not late'),
      ('ئۇنىڭغا', 'to him/her/it'),
      ('ئاستىدا', 'under it'),
      ('يېنىمدا', 'beside me'),
      ('تەرىپىدىن', 'by'),
      ('سەككىزدە', 'in/at eight'),
      ('كىتابنى', 'the book'),
    ]) {
      expect(matchesFor(word).first.short, meaning, reason: word);
    }
  });

  testWidgets('shows a sentence at a glance, and a tap explains a word',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).first, 'مەن بازاردا نان سېتىۋالدىم');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('At a glance'), findsOneWidget);
    expect(find.text('in/at the bazaar'), findsOneWidget);
    await tester.tap(find.text('I bought'));
    await tester.pumpAndSettle();
    expect(find.byType(WordDetails), findsOneWidget);
    // Two words need no summary.
    Navigator.of(tester.element(find.byType(WordDetails))).pop();
    await tester.enterText(find.byType(TextField).first, 'مەن كەلدىم');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('At a glance'), findsNothing);
  });

  testWidgets('offers close words for a misspelt one', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'بەرەمسىز');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.textContaining('Did you mean'), findsOneWidget);
    expect(find.textContaining('بېرەمسىز'), findsWidgets);
  });

  testWidgets('keeps a long sentence in sight', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField).first;
    final before = tester.getSize(field).height;
    await tester.enterText(
        field, 'he left without eating because the food was not good ' * 2);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(tester.getSize(field).height, greaterThan(before));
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

  testWidgets('the English word meant comes before Uyghur guesses',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'recieve');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final meant = find.textContaining('If you meant “receive”'),
        alike =
            find.textContaining('begin much like this', skipOffstage: false);
    expect(meant, findsOneWidget);
    if (alike.evaluate().isNotEmpty) {
      expect(
          tester.getTopLeft(meant).dy, lessThan(tester.getTopLeft(alike).dy));
    }
  });

  testWidgets('takes apart words that were typed as one', (tester) async {
    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await type('ياردەمقىلدى');
    expect(find.text('Did you mean one of these?'), findsOneWidget);
    expect(find.textContaining('to help'), findsWidgets);
    // No entry has both words, so each is shown by itself.
    for (final text in ['كىتابئوقۇدۇم', 'مەن كىتابئوقۇدۇم']) {
      await type(text);
      expect(find.textContaining('book', skipOffstage: false), findsWidgets);
      expect(find.textContaining('to read', skipOffstage: false), findsWidgets);
    }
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
    await tester.enterText(find.byType(TextField).first, 'بەرەمسىز');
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
    await tester.ensureVisible(find.text('house'));
    await tester.tap(find.text('house'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^öy  \[')), findsOneWidget);
  });

  testWidgets('an English sentence is among the examples', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('I am learning Uyghur'));
    await tester.tap(find.text('I am learning Uyghur'));
    await tester.pumpAndSettle();
    expect(find.text('A rough Uyghur sentence'), findsOneWidget);
    expect(find.textContaining('uyghurche öginiwatimen'), findsOneWidget);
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
    // A slip is put right at once, and the answer says so.
    expect(find.text('If you meant “My friend bought red apples”'),
        findsOneWidget);
    expect(find.textContaining('Nothing for'), findsNothing);
    await type('Where is my broter?');
    expect(find.text('ئاكام قەيەردە'), findsOneWidget);
    await type('My friend loves tiramisu');
    expect(find.textContaining('If you meant'), findsNothing);
    await type('my freind');
    expect(find.textContaining('If you meant “my friend”'), findsOneWidget);
    await type('men bazardin alma aldim');
    expect(find.textContaining('If you meant'), findsNothing);
    expect(find.textContaining('Nothing for'), findsNothing);
  });

  testWidgets('One unknown word does not hide the rest of a sentence',
      (tester) async {
    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    // A name is no slip for another word.
    await type('I waited until Tulsa');
    expect(find.text('The name “Tulsa” is left out'), findsOneWidget);
    await type('help Kelvina');
    expect(find.textContaining('Kelvinaغا', findRichText: true), findsWidgets);
    expect(find.textContaining('kelvin'), findsNothing);
    await type('I love tiramisu');
    expect(find.text('Nothing for “tiramisu”'), findsOneWidget);
    expect(find.textContaining('Not a translation'), findsOneWidget);
    expect(find.textContaining('is not in the dictionary'), findsNothing);
    expect(find.textContaining('I love', findRichText: true), findsWidgets);
    expect(find.textContaining('love you', findRichText: true), findsNothing);
    expect(find.textContaining('car', findRichText: true), findsNothing);
    await type('she is a podiatrist');
    expect(find.text('Nothing for “podiatrist”'), findsOneWidget);
    await type('qwrtz xyzzy');
    expect(find.textContaining('is not in the dictionary'), findsOneWidget);
  });

  testWidgets('An English sentence is answered word by word', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'a cup of hot tea');
    await tester.pumpAndSettle();
    expect(
        find.text('Not a translation: Uyghur for each part'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'post office');
    await tester.pumpAndSettle();
    expect(find.text('Uyghur for “post office”'), findsOneWidget);
  });

  test('an answer of several words is a phrase, and early verbs are noticed',
      () {
    String kinds(String text) => searchFor(text).map(classOf).join(', ');
    expect(kinds('I have nothing to say'), 'phrase');
    expect(kinds('I know that he is ill'), 'verb, phrase');
    expect(
        searchFor('I know that he is ill').last.meanings, ['that he is ill']);
    expect(kinds('are you sure'), 'phrase');
    expect(kinds('to help'), startsWith('verb'));
    expect(kinds('post office'), startsWith('noun'));
    expect(verbComesEarly(searchFor('I want a book')), isTrue);
    expect(verbComesEarly(searchFor('I know that he is ill')), isTrue);
    expect(verbComesEarly(searchFor('where is my book')), isFalse);
  });

  test('the parts of an English sentence are put in Uyghur order', () {
    // What the app shows, so that no sentence passes here and is left out there.
    String? order(String text) => sentenceShown(text, searchFor(text));
    // The parts follow the sentence, each with the meaning that was asked for.
    List<String> partsOf(String text) => [
          for (final part in inOrderOf(order(text)!, searchFor(text)))
            part.lemma
        ];
    expect(
        partsOf('she cried when the dog died'), ['ئىت', 'ئۆلگەندە', 'يىغلىدى']);
    expect(partsOf('the school is between the river and the road'),
        ['مەكتەپ', 'دەريا بىلەن', 'يولنىڭ ئارىسىدا']);
    final you = searchFor('either you or I will go')[1];
    expect(you.meanings, hasLength(greaterThan(1)));
    expect(meantBy('either you or I will go', you).meanings,
        ['you (singular, polite)']);
    for (final (english, uyghur) in [
      ('I lost my passport', 'پاسپورتۇمنى يوقاتتىم'),
      ('my parents live in Kashgar', 'ئاتا-ئانام قەشقەردە تۇرىدۇ'),
      ('the weather is nice today', 'ھاۋا بۈگۈن ئوبدان'),
      ('where can I buy bread', 'نان قەيەردىن سېتىۋالالايمەن'),
      ('the city where I was born is small', 'مەن تۇغۇلغان شەھەر كىچىك'),
      ('he is taller than his brother', 'ئۇ ئاكىسىدىن ئېگىز'),
      ('who is your teacher', 'ئوقۇتقۇچىڭىز كىم'),
      ('when he comes I will tell him', 'ئۇ كەلگەندە، ئۇنىڭغا ئېيتىمەن'),
      ('I will go if you come', 'ئەگەر كەلسىڭىز، بارىمەن'),
      ("he didn't come because he was sick", 'ئۇ كەلمىدى، چۈنكى كېسەل بولدى'),
      ("you speak Uyghur, don't you", 'ئۇيغۇرچە سۆزلەيسىز، شۇنداقمۇ'),
      ('she said she would come', 'ئۇ كېلىدىغانلىقىنى ئېيتتى'),
      ('this is my wife', 'بۇ ئايالىم'),
      (
        'my father and my mother live in Kashgar',
        'دادام ۋە ئانام قەشقەردە تۇرىدۇ'
      ),
      ('he came and sat down', 'ئۇ كېلىپ ئولتۇردى'),
      ('he bought a ring for his wife', 'ئۇ ئايالى ئۈچۈن ئۈزۈك سېتىۋالدى'),
      ('he put the book on the table', 'ئۇ كىتابنى ئۈستەلگە قويدى'),
      ('I forgot what he said', 'ئۇنىڭ نېمە دېگەنلىكىنى ئۇنتۇپ قالدىم'),
      ('tell me where he lives', 'ماڭا ئۇنىڭ قەيەردە ياشايدىغانلىقىنى ئېيتىڭ'),
      ('I was reading when he called me', 'ئۇ مېنى چاقىرغاندا، ئوقۇۋاتاتتىم'),
      ('how old is your son', 'ئوغلىڭىز نەچچە ياش'),
      ('she thinks that I am rich', 'ئۇ مېنى باي دەپ ئويلايدۇ'),
      ('my sister is older than me', 'ئاچام مەندىن چوڭ'),
      ('I almost lost my passport', 'پاسپورتۇمنى يوقاتقىلى تاس قالدىم'),
      ('I almost always eat bread', 'دائىم دېگۈدەك نان يەيمەن'),
      ('the book you gave me is interesting', 'سىز ماڭا بەرگەن كىتاب قىزىق'),
      ('the flowers in the garden are beautiful', 'باغدىكى گۈللەر گۈزەل'),
      (
        'the people who live here are poor',
        'بۇ يەردە ياشايدىغان ئادەملەر نامرات'
      ),
      (
        'the children playing in the street are happy',
        'كوچىدا ئويناۋاتقان بالىلار خۇشال'
      ),
      (
        'I saw the car that my father bought',
        'دادام سېتىۋالغان ماشىنىنى كۆردۈم'
      ),
      ('the man with the white beard is my uncle', 'ئاق ساقاللىق ئادەم تاغام'),
      ('the day we met was cold', 'بىز كۆرۈشكەن كۈن سوغۇق ئىدى'),
      ('the road to the village is bad', 'يېزىغا بارىدىغان يول يامان'),
      (
        'the man standing at the door is my father',
        'ئىشىكتە تۇرغان ئادەم دادام'
      ),
      (
        'my father is a doctor and works here',
        'دادام دوختۇر، بۇ يەردە ئىشلەيدۇ'
      ),
      ('she opened the door and went in', 'ئۇ ئىشىكنى ئېچىپ كىردى'),
      (
        'I got up, washed my face and ate breakfast',
        'ئورنۇمدىن تۇرۇپ، يۈزۈمنى يۇيۇپ، ناشتا يېدىم'
      ),
      ('the red one is mine', 'قىزىلى مېنىڭكى'),
      ('is the museum open today', 'بۈگۈن مۇزېي ئوچۇقمۇ'),
      ('I have been ill for three days', 'ئۈچ كۈندىن بېرى كېسەلمەن'),
      ('can I pay by card', 'كارت بىلەن تۆلىسەم بولامدۇ'),
      (
        'I wake up at seven every morning',
        'ھەر كۈنى ئەتىگەندە سائەت يەتتىدە ئويغىنىمەن'
      ),
      ('my birthday is in May', 'تۇغۇلغان كۈنۈم مايدا'),
      (
        'I have two sisters and one brother',
        'ئىككى ئاچا-سىڭلىم ۋە بىر ئاكام بار'
      ),
      ('he often comes here', 'ئۇ دائىم بۇ يەرگە كېلىدۇ'),
      ('I have never seen the sea', 'دېڭىزنى كۆرۈپ باقمىغانمەن'),
      (
        'if you come tomorrow I will help you',
        'ئەگەر ئەتە كەلسىڭىز، سىزگە ياردەم بېرىمەن'
      ),
      ('I wish I had more time', 'كاشكى تېخىمۇ كۆپ ۋاقتىم بولسا'),
      ('I wish I knew his name', 'كاشكى ئىسمىنى بىلسەم'),
      ('I think it is a good idea', 'ياخشى پىكىر دەپ ئويلايمەن'),
      ('I think this is a good book', 'بۇ ياخشى كىتاب دەپ ئويلايمەن'),
      ('this is a good book', 'بۇ ياخشى كىتاب'),
      ('it is a good idea', 'ياخشى پىكىر'),
      ('he thinks I will come', 'ئۇ مېنى كېلىدۇ دەپ ئويلايدۇ'),
      ('he thinks I am ill', 'ئۇ مېنى كېسەل دەپ ئويلايدۇ'),
      ('he is as tall as his father', 'ئۇ دادىسىدەك ئېگىز'),
      ('what happened yesterday', 'تۈنۈگۈن نېمە بولدى'),
      ('we have been friends for ten years', 'ئون يىلدىن بېرى دوستمىز'),
      ('close the door', 'ئىشىك تاقاڭ'),
      ("I don't feel well today", 'بۈگۈن مىجەزىم يوق'),
      ('turn off the light', 'چىراغنى ئۆچۈرۈڭ'),
      ('the king had three sons', 'پادىشاھنىڭ ئۈچ ئوغلى بار ئىدى'),
      ('that makes me sad', 'ئۇ مېنى غەمكىن قىلىدۇ'),
      ('my back hurts', 'دۈمبەم ئاغرىيدۇ'),
      (
        'while I was sleeping the phone rang',
        'مەن ئۇخلاۋاتقاندا، تېلېفون جىرىڭلىدى'
      ),
      ('when I came the door opened', 'مەن كەلگەندە، ئىشىك ئېچىلدى'),
      (
        "if you don't come the children will cry",
        'ئەگەر كەلمىسىڭىز، بالىلار يىغلايدۇ'
      ),
      ('he sat down and the dog barked', 'ئۇ ئولتۇردى، ئىت قاۋىدى'),
      ('I would like to book a room', 'ئۆي زاكاز قىلغۇم بار'),
      ('she cried when the dog died', 'ئىت ئۆلگەندە، ئۇ يىغلىدى'),
      ('I am happy because my son came', 'خۇشالمەن، چۈنكى ئوغلۇم كەلدى'),
      ('we will go if the weather is good', 'ئەگەر ھاۋا ياخشى بولسا، بارىمىز'),
      (
        'the school is between the river and the road',
        'مەكتەپ دەريا بىلەن يولنىڭ ئارىسىدا'
      ),
      ('both my brother and my sister came', 'ئاكام ۋە ئاچام ئىككىلىسى كەلدى'),
      ('neither my brother nor my sister came', 'نە ئاكام نە ئاچام كەلمىدى'),
      (
        'my father is a doctor and my mother is a teacher',
        'دادام دوختۇر، ئانام ئوقۇتقۇچى'
      ),
      ('tomorrow we will be at home', 'ئەتە ئۆيدە بولىمىز'),
      ('either you or I will go', 'يا سىز ياكى مەن بارىمەن'),
      ('I think I am hungry', 'قورسىقىم ئاچتى دەپ ئويلايمەن'),
      ('this house is ours', 'بۇ ئۆي بىزنىڭكى'),
      ('he is standing at the door', 'ئۇ ئىشىكتە تۇرۇۋاتىدۇ'),
      ('he has never eaten meat', 'ئۇ گۆش يەپ باقمىغان'),
      ('how was the film', 'فىلىم قانداق ئىدى'),
      ('how much is a kilo of apples', 'بىر كىلو ئالما قانچە پۇل'),
      (
        'I like tea and my brother likes coffee',
        'چاينى ياخشى كۆرىمەن، ئاكام قەھۋەنى ياخشى كۆرىدۇ'
      ),
      ('the people I know', 'مەن بىلىدىغان ئادەملەر'),
      ('the first person I met', 'مەن كۆرۈشكەن بىرىنچى ئادەم'),
      ('the food my mother cooks', 'ئانام پىشۇرىدىغان تاماق'),
      ('everything he said is true', 'ئۇ دېگەن ھەممە نەرسە راست'),
      ('the reason he left', 'ئۇنىڭ كەتكەنلىكىنىڭ سەۋەبى'),
      ('try to sleep', 'ئۇخلاشقا ئۇرۇنۇڭ'),
      ('remember to call me', 'ماڭا تېلېفون قىلىشنى ئۇنتۇماڭ'),
      ('I saw the children playing', 'بالىلارنىڭ ئوينىغىنىنى كۆردۈم'),
      ('I helped my mother cook', 'ئانامغا پىشۇرۇشقا ياردەم بەردىم'),
      ('he was tired of his work', 'ئۇ ئىشىدىن ھېرىپ كەتتى'),
      (
        'tell me everything you know',
        'ماڭا سىز بىلىدىغان ھەممە نەرسىنى ئېيتىڭ'
      ),
      ('the train was an hour late', 'پويىز بىر سائەت كېچىكتى'),
      ('we love each other', 'بىر-بىرىمىزنى ياخشى كۆرىمىز'),
      ('it is too expensive for me', 'مەن ئۈچۈن بەك قىممەت'),
      ('the weather will be nice tomorrow', 'ھاۋا ئەتە ئوبدان بولىدۇ'),
      ('I have been sick for three days', 'ئۈچ كۈندىن بېرى كېسەلمەن'),
      (
        'which platform does the train leave from',
        'پويىز قايسى سۇپىدىن كېتىدۇ'
      ),
      (
        'can you tell me the way to the station',
        'ماڭا بېكەتكە بارىدىغان يولنى ئېيتالامسىز'
      ),
      ('how do you say this in Uyghur', 'بۇنى ئۇيغۇرچە قانداق دەيسىز'),
      ('the more I read the more I learn', 'قانچە ئوقۇسام، شۇنچە ئۆگىنىمەن'),
      ('I agreed with him', 'ئۇنىڭغا قوشۇلدۇم'),
      ('it depends on the weather', 'ھاۋاغا باغلىق'),
      ('this is the biggest city in the world', 'بۇ دۇنيادىكى ئەڭ چوڭ شەھەر'),
      ('the tallest building in the city', 'شەھەردىكى ئەڭ ئېگىز بىنا'),
      ('my sister is younger than me', 'سىڭلىم مەندىن كىچىك'),
      (
        'he is not only a teacher but also a writer',
        'ئۇ ئوقۇتقۇچى بولۇپلا قالماستىن، بەلكى يازغۇچى'
      ),
      (
        'what is the difference between a cat and a dog',
        'مۈشۈك بىلەن ئىتنىڭ پەرقى نېمە'
      ),
      ('the difference between these two words', 'بۇ ئىككى سۆزنىڭ پەرقى'),
      ('please correct my mistakes', 'خاتالىرىمنى تۈزىتىڭ'),
      ('there is no water in the glass', 'ئىستاكاندا سۇ يوق'),
      ('the bill please', 'ماڭا ھېساباتنى بېرىڭ'),
      ('one tea please', 'ماڭا بىر چاي بېرىڭ'),
      (
        'let me know if you need help',
        'ئەگەر سىزگە ياردەم كېرەك بولسا، ماڭا خەۋەر قىلىڭ'
      ),
      ('close the window because it is cold', 'دېرىزىنى يېپىڭ، چۈنكى سوغۇق'),
      ('close the door if it is cold', 'ئەگەر سوغۇق بولسا، ئىشىك تاقاڭ'),
      ('how do you spell it', 'ئۇنى قانداق يازىسىز'),
      ('I am used to the cold', 'سوغۇققا كۆندۈم'),
      ('I am not used to the cold', 'سوغۇققا كۆنمىدىم'),
      ('I remember seeing him', 'ئۇنى كۆرگەنلىكىمنى ئەسلەيمەن'),
      ('I feel better today', 'بۈگۈن ياخشىراقمەن'),
      (
        'this knife is used to cut meat',
        'بۇ پىچاق گۆش كېسىش ئۈچۈن ئىشلىتىلىدۇ'
      ),
      ('this room is used for sleeping', 'بۇ ئۆي ئۇخلاش ئۈچۈن ئىشلىتىلىدۇ'),
      ('what is this knife used for', 'بۇ پىچاق نېمىگە ئىشلىتىلىدۇ'),
      ('go home because it is late', 'ئۆيگە قايتىڭ، چۈنكى كەچ بولدى'),
      ('he is the only one who came', 'ئۇ كەلگەن بىردىنبىر ئادەم'),
      ('the last man who left', 'كېتىپ قالغان ئاخىرقى ئادەم'),
      (
        'I know something you do not know',
        'سىز بىلمەيدىغان نەرسىنى بىلىمەن'
      ),
      ('I saw someone you know', 'سىز بىلىدىغان ئادەمنى كۆردۈم'),
      ('I work in order to live', 'ياشاش ئۈچۈن ئىشلەيمەن'),
      ('neither you nor I know', 'نە سىز، نە مەن بىلمەيمىز'),
      ('I have neither money nor time', 'نە پۇلۇم، نە ۋاقتىم يوق'),
      ('he does not eat or drink', 'ئۇ يېمەيدۇ، ئىچمەيدۇ'),
      ('my father and I went to the city', 'دادام بىلەن مەن شەھەرگە باردۇق'),
      ('you and I are friends', 'سىز بىلەن مەن دوستمىز'),
      ('my wife and I live here', 'ئايالىم بىلەن مەن بۇ يەردە ياشايمىز'),
      ('we both know', 'ئىككىمىز بىلىمىز'),
      ('I will come in half an hour', 'يېرىم سائەتتىن كېيىن كېلىمەن'),
      ('he will leave in a week', 'ئۇ بىر ھەپتىدىن كېيىن كېتىدۇ'),
      ('I finished it in half an hour', 'ئۇنى يېرىم سائەت ئىچىدە تۈگەتتىم'),
      ('I read the book in two days', 'ئىككى كۈن ئىچىدە كىتاب ئوقۇدۇم'),
      ('he came after a few days', 'ئۇ بىر نەچچە كۈندىن كېيىن كەلدى'),
      ('he came an hour later', 'ئۇ بىر سائەتتىن كېيىن كەلدى'),
      ('I will finish it by tomorrow', 'ئۇنى ئەتىگە قەدەر تۈگىتىمەن'),
      ('I have lived here since last year', 'بۇ يەردە بۇلتۇردىن بېرى ياشايمەن'),
      ('I have worked here for a year', 'بۇ يەردە بىر يىلدىن بېرى ئىشلەيمەن'),
      ('how long have you known him', 'قاچاندىن بېرى ئۇنى تونۇيسىز'),
      (
        'how long have you been learning Uyghur',
        'قاچاندىن بېرى ئۇيغۇرچە ئۆگىنىۋاتىسىز'
      ),
      ('he was going to buy a car', 'ئۇ ماشىنا سېتىۋالماقچىدى'),
      ('I will have to work tomorrow', 'ئەتە ئىشلىشىم كېرەك'),
      (
        'I have had this car for two years',
        'بۇ ماشىنا ئىككى يىلدىن بېرى مەندە بار'
      ),
      ('I have had a dog for ten years', 'ئون يىلدىن بېرى ئىتىم بار'),
      ('how long have you had this car', 'بۇ ماشىنا قاچاندىن بېرى سىزدە بار'),
      ('how long has he been ill', 'ئۇ قاچاندىن بېرى كېسەل'),
      ('who has my key', 'ئاچقۇچۇم كىمدە بار'),
      ('what do you have in your hand', 'قولىڭىزدا نېمە بار'),
      ('we will have guests tomorrow', 'ئەتە مېھمانلىرىمىز بولىدۇ'),
      ('he has the big book', 'ئۇنىڭدا چوڭ كىتاب بار'),
      ('take two pills after meals', 'ئىككى تابلىت تاماقلاردىن كېيىن ئىچىڭ'),
      ('drink a lot of water', 'كۆپ سۇ ئىچىڭ'),
      ('eat two apples', 'ئىككى ئالما يەڭ'),
      ('how long have you been sick', 'قاچاندىن بېرى كېسەلسىز'),
      ('do you take any medicine', 'دورا ئىچەمسىز'),
      ('he had the flu last week', 'ئۇ ئۆتكەن ھەپتە گىرىپ بولدى'),
      ('take the medicine to him', 'دورىنى ئۇنىڭغا ئاپىرىڭ'),
      ('I took my son to school', 'ئوغلۇمنى مەكتەپكە ئاپاردىم'),
      ('I took him there', 'ئۇنى ئۇ يەرگە ئاپاردىم'),
      ('tell her I am here', 'ئۇنىڭغا مېنىڭ بۇ يەردە ئىكەنلىكىمنى ئېيتىڭ'),
      ('he knows I am here', 'ئۇ مېنىڭ بۇ يەردە ئىكەنلىكىمنى بىلىدۇ'),
      ('he told me the truth', 'ئۇ ماڭا راست ئېيتتى'),
      ('he sent me money', 'ئۇ ماڭا پۇل يوللىدى'),
      ('can I ask you a question', 'سىزدىن سوئال سورىسام بولامدۇ'),
      ('ask me anything', 'مەندىن ھەرقانداق نەرسىنى سوراڭ'),
      ('take a taxi to the airport', 'تاكسىدا ئايرودرومغا بېرىڭ'),
      ('I took the train to Urumqi', 'پويىزدا ئۈرۈمچىگە باردىم'),
      ('which bus should I take', 'قايسى ئاپتوبۇسقا مىنىشىم كېرەك'),
      ('I missed the bus', 'ئاپتوبۇسقا ئۈلگۈرەلمەي قالدىم'),
      (
        'how long does it take to learn Uyghur',
        'ئۇيغۇرچە ئۆگەنگىلى قانچە ئۇزۇن كېتىدۇ'
      ),
      ('two tickets to Kashgar', 'قەشقەرگە ئىككى بېلەت'),
      ('I walk to school', 'مەكتەپكە پىيادە بارىمەن'),
      ('a ticket to Kashgar please', 'ماڭا قەشقەرگە بېلەت بېرىڭ'),
      ('two cups of tea please', 'ماڭا ئىككى پىيالە چاي بېرىڭ'),
      ('can I have a cup of tea', 'ماڭا بىر پىيالە چاي بېرەلەمسىز'),
      ('I will have the soup', 'شورپىنى ئالىمەن'),
      ('a table for two please', 'ماڭا ئىككى كىشىلىك ئۈستەل بېرىڭ'),
      ('it fits me', 'ماڭا ماس كېلىدۇ'),
      ('here is your change', 'مانا ئاشقان پۇلىڭىز'),
      ('is this table free', 'بۇ ئۈستەل بوشمۇ'),
      ('my name is Alim', 'مېنىڭ ئىسمىم ئالىم'),
      ('what time is breakfast', 'ناشتا سائەت قانچىدە'),
      ('can you take a photo of us', 'بىزنى سۈرەتكە تارتالامسىز'),
      ('can I take a photo here', 'بۇ يەردە سۈرەتكە تارتسام بولامدۇ'),
      (
        'how many times a day should I take this',
        'كۈندە قانچە قېتىم بۇنى ئېلىشىم كېرەك'
      ),
      ('I only speak a little', 'پەقەت بىر ئاز سۆزلەيمەن'),
      ('I want a room for three nights', 'ئۈچ كېچىلىك ياتاق خالايمەن'),
      ('the man I work with', 'مەن بىلەن ئىشلەيدىغان ئادەم'),
      ('I met someone I like', 'مەن ياخشى كۆرىدىغان ئادەم بىلەن كۆرۈشتۈم'),
      ('I know the man you know', 'سىز بىلىدىغان ئادەمنى تونۇيمەن'),
      ('give me everything you have', 'ماڭا بار نەرسىڭىزنىڭ ھەممىسىنى بېرىڭ'),
      ('I came as soon as I could', 'ئىمكانقەدەر تېز كەلدىم'),
      ('the woman who lives with me', 'مەن بىلەن تۇرىدىغان ئايال'),
      ('English is spoken here', 'ئىنگلىز تىلى بۇ يەردە سۆزلىنىدۇ'),
      ('I am used to getting up early', 'بالدۇر تۇرۇشقا كۆندۈم'),
      ('I know everyone here', 'بۇ يەردىكى ھەممە ئادەمنى تونۇيمەن'),
      ('everyone here is kind', 'بۇ يەردىكى ھەممە ئادەم مېھرىبان'),
      ('she helped me cook', 'ئۇ ماڭا پىشۇرۇشۇمغا ياردەم بەردى'),
      ('can you help me carry this', 'بۇنى كۆتۈرۈشۈمگە ياردەم قىلالامسىز'),
      ('he is used to working at night', 'ئۇ كېچىدە ئىشلەشكە كۆندى'),
      ('from Monday to Friday', 'دۈشەنبىدىن جۈمەگە قەدەر'),
      ('I will read her book', 'كىتابىنى ئوقۇيمەن'),
      ('he made me wait', 'ئۇ مېنى ساقلاتتى'),
      ('my father let me go', 'دادام مېنىڭ بېرىشىمغا رۇخسەت بەردى'),
      ('he let me drive the car', 'ئۇ مېنىڭ ماشىنا ھەيدىشىمگە رۇخسەت بەردى'),
      ('thank you for helping me', 'ماڭا ياردەم بەرگىنىڭىز ئۈچۈن رەھمەت سىزگە'),
      ('leave the door open', 'ئىشىكنى ئوچۇق قالدۇرۇڭ'),
      ('I heard someone knocking', 'بىرىنىڭ قاققىنىنى ئاڭلىدىم'),
      ('read it slowly', 'ئۇنى ئاستا ئوقۇڭ'),
      ('hold this tight', 'بۇنى چىڭ تۇتۇڭ'),
      ('he got us tickets', 'ئۇ بىزگە بېلەت ئېلىپ بەردى'),
      ('can you say it slowly', 'ئۇنى ئاستا دېيەلەمسىز'),
      ('do it yourself', 'ئۇنى ئۆزىڭىز قىلىڭ'),
      ('I spoke with her yesterday', 'تۈنۈگۈن ئۇنىڭ بىلەن سۆزلىدىم'),
      ('two men came', 'ئىككى ئەر كەلدى'),
      ('are two men coming', 'ئىككى ئەر كېلىۋاتامدۇ'),
      (
        'two children are playing in the garden',
        'ئىككى بالا باغدا ئويناۋاتىدۇ'
      ),
      ('the teachers work here', 'ئوقۇتقۇچىلار بۇ يەردە ئىشلەيدۇ'),
      ('he painted the door white', 'ئۇ ئىشىكنى ئاق رەڭدە بويىدى'),
      ('make it hot', 'ئۇنى ئىسسىق قىلىڭ'),
      ('the boy is standing', 'ئوغۇل تۇرۇۋاتىدۇ'),
      ('the car is moving slowly', 'ماشىنا ئاستا ھەرىكەتلىنىۋاتىدۇ'),
      ('my father fried an egg', 'دادام تۇخۇم قورۇدى'),
      ('the boy is boiling water', 'ئوغۇل سۇ قاينىتىۋاتىدۇ'),
      ('my father paid the bill', 'دادام ھېساباتنى تۆلىدى'),
      ('I shopped yesterday', 'تۈنۈگۈن بازارغا باردىم'),
      ('why are you so excited', 'نېمىشقا بۇنچە ھاياجانلىنىسىز'),
      ('you look bored', 'زېرىككەندەك كۆرۈنىسىز'),
      ('I was very excited yesterday', 'تۈنۈگۈن بەك ھاياجانلاندىم'),
      ('where is my guest', 'مېھمىنىم قەيەردە'),
      ('I am going to a party', 'ئولتۇرۇشقا بېرىۋاتىمەن'),
      ('are you interested in music', 'مۇزىكىغا قىزىقامسىز'),
      (
        'I am so tired that I can not walk',
        'شۇنچىلىك ھارغىنمەنكى، يۈرەلمەيمەن'
      ),
      ('he ran so fast that he fell', 'ئۇ شۇنچىلىك تېز يۈگۈردىكى، يىقىلدى'),
      (
        'the book is so good that I read it again',
        'كىتاب شۇنچىلىك ياخشىكى، ئۇنى يەنە ئوقۇدۇم'
      ),
      ('he saw himself in the mirror', 'ئۇ ئەينەكتە ئۆزىنى كۆردى'),
      ('take me to see him', 'مېنى ئۇنى كۆرگىلى ئاپىرىڭ'),
      ('after the party was over', 'ئولتۇرۇش تۈگىگەندىن كېيىن'),
      ('I told you not to go', 'سىزگە بارماسلىقىڭىزنى ئېيتتىم'),
      ('when it rains, close the window', 'يامغۇر ياغقاندا، دېرىزىنى يېپىڭ'),
      (
        'if you see him, give him the book',
        'ئەگەر ئۇنى كۆرسىڭىز، ئۇنىڭغا كىتابنى بېرىڭ'
      ),
      ('I know that he has a car', 'ماشىنىسى بارلىقىنى بىلىمەن'),
      ('he said that he has a car', 'ئۇ ماشىنىسى بار دەپ دېدى'),
      ('it rained so we stayed at home', 'يامغۇر ياغدى، شۇڭا ئۆيدە تۇردۇق'),
      ('when the bus was late, we walked', 'ئاپتوبۇس كېچىككەندە، يۈردۇق'),
      (
        'if you go to the market, buy bread',
        'ئەگەر بازارغا بارسىڭىز، نان سېتىۋېلىڭ'
      ),
      ('which book did you read', 'قايسى كىتابنى ئوقۇدىڭىز'),
      ('which book did your brother buy', 'ئاكىڭىز قايسى كىتابنى سېتىۋالدى'),
      ('which city do you live in', 'قايسى شەھەردە ياشايسىز'),
      ('who paid the bill', 'ھېساباتنى كىم تۆلىدى'),
      ('where are you living', 'قەيەردە تۇرۇۋاتىسىز'),
      ('who will work', 'كىم ئىشلەيدۇ'),
      ('buy me bread', 'ماڭا نان سېتىۋېلىپ بېرىڭ'),
      ('where was my brother', 'ئاكام قەيەردە ئىدى'),
      ('eat bread', 'نان يېمەك'),
      ('my father says it is cold', 'دادام سوغۇق دەيدۇ'),
      ('is your brother coming tomorrow', 'ئاكىڭىز ئەتە كېلىۋاتامدۇ'),
      (
        'when my father comes I will tell him',
        'دادام كەلگەندە، ئۇنىڭغا ئېيتىمەن'
      ),
      ('what is your brother doing here', 'ئاكىڭىز بۇ يەردە نېمە قىلىۋاتىدۇ'),
      (
        'what are the children reading at home',
        'بالىلار ئۆيدە نېمە ئوقۇۋاتىدۇ'
      ),
      ('two of my friends are at home', 'دوستلىرىمنىڭ ئىككىسى ئۆيدە'),
      ('I like tea more than coffee', 'چاينى قەھۋەدىن بەكرەك ياخشى كۆرىمەن'),
      ('we ran out of milk', 'سۈتىمىز تۈگەپ قالدى'),
      ('he is old and sick', 'ئۇ قېرى ۋە كېسەل'),
      ('I made him read the book', 'ئۇنىڭغا كىتابنى ئوقۇتتۇم'),
      ('hurry up or we will be late', 'تېز بولۇڭ، بولمىسا كېچىكىمىز'),
      ('wait until I come back', 'مەن قايتقۇچە كۈتۈڭ'),
      ('my phone is broken', 'تېلېفونۇم بۇزۇلدى'),
      ('is it going to rain today', 'بۈگۈن يامغۇر ياغامدۇ'),
      ('I do not have time to cook', 'پىشۇرىدىغان ۋاقتىم يوق'),
      ('he has been here for an hour', 'ئۇ بىر سائەتتىن بېرى بۇ يەردە'),
      ('come here and sit down', 'بۇياققا كېلىپ ئولتۇرۇڭ'),
      ('do your homework', 'تاپشۇرۇقىڭىزنى ئىشلەڭ'),
      ('he made me eat the bread', 'ئۇ ماڭا ناننى يېگۈزدى'),
      (
        'it takes two hours to get there',
        'ئۇ يەرگە بېرىشقا ئىككى سائەت كېتىدۇ'
      ),
      ('is it cold outside', 'سىرت سوغۇقمۇ'),
      ('I will be back soon', 'پات ئارىدا قايتىپ كېلىمەن'),
      ('I am still learning Uyghur', 'تېخى ئۇيغۇرچە ئۆگىنىۋاتىمەن'),
      (
        'my brother is still learning English',
        'ئاكام تېخى ئىنگلىزچە ئۆگىنىۋاتىدۇ'
      ),
      ('I love my mother very much', 'ئانامنى بەك ياخشى كۆرىمەن'),
      ('she loves me more than him', 'ئۇ مېنى ئۇنىڭدىن بەكرەك ياخشى كۆرىدۇ'),
      ('close the window, it is cold', 'دېرىزىنى يېپىڭ، سوغۇق'),
      ('be careful, the road is icy', 'ئېھتىيات قىلىڭ، يول مۇزلۇق'),
      ('good night, sleep well', 'خەيرلىك كېچە، ياخشى ئۇخلاڭ'),
      ('wait here, I will come back', 'بۇ يەردە كۈتۈڭ، قايتىمەن'),
      ('where did you find the key', 'ئاچقۇچنى قەيەردىن تاپتىڭىز'),
      ('how much are these apples', 'بۇ ئالمىلار قانچە پۇل'),
      ('he is angry with me', 'ئۇ مەندىن خاپا'),
      ('he said he would come', 'ئۇ كېلىدىغانلىقىنى ئېيتتى'),
      ('I will come in the morning', 'ئەتىگەندە كېلىمەن'),
      ('I would like to have a dog', 'ئىتىم بولسا دەيمەن'),
      ('I walk to school every day', 'ھەر كۈنى مەكتەپكە پىيادە بارىمەن'),
      (
        'the shop is open every day except Sunday',
        'دۇكان يەكشەنبىدىن باشقا ھەر كۈنى ئوچۇق'
      ),
      ('the man on the left is my uncle', 'سول تەرەپتىكى ئادەم تاغام'),
      (
        'the man on the left gave me a book',
        'سول تەرەپتىكى ئادەم ماڭا كىتاب بەردى'
      ),
      ('both my brothers are students', 'ئاكا-ئۇكامنىڭ ئىككىسى ئوقۇغۇچى'),
      (
        'both my sisters live in Kashgar',
        'ئاچا-سىڭلىمنىڭ ئىككىسى قەشقەردە تۇرىدۇ'
      ),
      ('my alarm clock is broken', 'قوڭغۇراقلىق سائىتىم بۇزۇلدى'),
      ('one day he went to the forest', 'بىر كۈنى ئورمانغا باردى'),
      ('I lie on the bed', 'كارىۋاتتا ياتىمەن'),
      (
        'the cat is lying under the table',
        'مۈشۈك ئۈستەلنىڭ ئاستىدا يېتىۋاتىدۇ'
      ),
      ('I get off work at six', 'سائەت ئالتىدە ئىشتىن چۈشىمەن'),
      ('I prefer tea to coffee', 'چاينى قەھۋەدىن ئەۋزەل كۆرىمەن'),
      ('I prefer summer to winter', 'يازنى قىشتىن ئەۋزەل كۆرىمەن'),
      ('she looks tired today', 'ئۇ بۈگۈن ھارغىن كۆرۈنىدۇ'),
      ('I slept badly', 'ياخشى ئۇخلىيالمىدىم'),
      ('how much is a ticket to Urumchi', 'ئۈرۈمچىگە بېلەت قانچە پۇل'),
      ('see you on Friday', 'جۈمە كۈنى كۆرۈشەيلى'),
      ('I am bad at maths', 'ماتېماتىكىدا ئاجىزمەن'),
      ('are you free tomorrow', 'ئەتە ۋاقتىڭىز بارمۇ'),
      ('a ticket to Urumchi please', 'ماڭا ئۈرۈمچىگە بېلەت بېرىڭ'),
      ('I had bread and tea for breakfast', 'ناشتىدا نان ۋە چاي يېدىم'),
      ('go past the hospital', 'دوختۇرخانىدىن ئۆتۈڭ'),
      ('before eating wash your hands', 'يېيىشتىن بۇرۇن، قوللىرىڭىزنى يۇيۇڭ'),
      ('as soon as he comes tell me', 'ئۇ كەلگەن ھامان، ماڭا ئېيتىڭ'),
      ('it takes two hours by car', 'ماشىنىدا ئىككى سائەت كېتىدۇ'),
      ('I saw him the day before yesterday', 'ئۈلۈشكۈن ئۇنى كۆردۈم'),
      ('what do you want to be', 'نېمە بولماقچىسىز'),
      ('I went to the shop to buy bread', 'نان سېتىۋېلىش ئۈچۈن دۇكانغا باردىم'),
      ('I came here to learn Uyghur', 'ئۇيغۇرچە ئۆگىنىش ئۈچۈن بۇ يەرگە كەلدىم'),
      ('the cup is full of water', 'پىيالە سۇغا لىق تولغان'),
      ('my room is on the second floor', 'ئۆيۈم ئىككىنچى قەۋەتتە'),
      ('I know that you are busy', 'سىزنىڭ ئالدىراش ئىكەنلىكىڭىزنى بىلىمەن'),
      ('the weather is getting colder', 'ھاۋا سوۋۇۋاتىدۇ'),
      ('if I were you I would not go', 'ئورنىڭىزدا بولسام، بارمايتتىم'),
      ('I should have called you', 'سىزگە تېلېفون قىلىشىم كېرەك ئىدى'),
      (
        'he fell asleep in front of the television',
        'ئۇ تېلېۋىزورنىڭ ئالدىدا ئۇخلاپ قالدى'
      ),
      ('the soup needs salt', 'شورپىغا تۇز كېرەك'),
      (
        'this is the best food I have ever eaten',
        'بۇ مەن يېگەن ئەڭ ياخشى تاماق'
      ),
      (
        'that was the worst film I have ever seen',
        'ئۇ مەن كۆرگەن ئەڭ يامان فىلىم ئىدى'
      ),
      ('I got up late this morning', 'بۈگۈن ئەتىگەن كەچ ئورنۇمدىن تۇردۇم'),
      ('I feel sorry for him', 'ئۇنىڭغا ئىچىم ئاغرىيدۇ'),
      ('are you allergic to milk', 'سۈتكە ئاللېرگىيىڭىز بارمۇ'),
      (
        'this is the most beautiful city I have ever seen',
        'بۇ مەن كۆرگەن ئەڭ گۈزەل شەھەر'
      ),
      ('my house is not as big as yours', 'ئۆيۈم ئۆيىڭىزدەك چوڭ ئەمەس'),
      ('the letter written by my father', 'دادام يازغان خەت'),
      ('he walked for three days and three nights', 'ئۇ ئۈچ كۈن ئۈچ كېچە يۈردى'),
      ('as soon as he saw me he ran away', 'ئۇ مېنى كۆرگەن ھامان، قاچتى'),
      (
        'although he is old he still works',
        'گەرچە قېرى بولسىمۇ، تېخى ئىشلەيدۇ'
      ),
      (
        'instead of working he sleeps all day',
        'ئىشلەشنىڭ ئورنىغا كۈن بويى ئۇخلايدۇ'
      ),
      (
        'it took me two hours to get here',
        'بۇ يەرگە كېلىشكە ئىككى سائەت كەتتى'
      ),
      (
        'the girl sitting by the window is my sister',
        'دېرىزىنىڭ يېنىدا ئولتۇرۇۋاتقان قىز ئاچام'
      ),
      ('throw the paper away', 'قەغەزنى تاشلىۋېتىڭ'),
      ('give me my book back', 'كىتابىمنى ماڭا قايتۇرۇڭ'),
      ('i will go home, eat and sleep', 'ئۆيگە قايتىپ، يەپ، ئۇخلايمەن'),
      ('he forced me to eat', 'ئۇ مېنى يېيىشكە زورلىدى'),
      ('i like these two books', 'بۇ ئىككى كىتابنى ياخشى كۆرىمەن'),
      (
        'i persuaded my father to buy a car',
        'دادامنى ماشىنا سېتىۋېلىشقا كۆندۈردۈم'
      ),
      ('she told the boy to wait', 'ئۇ ئوغۇلغا كۈتۈشىنى ئېيتتى'),
      ('he warned me not to go', 'ئۇ مېنى بارماسلىققا ئاگاھلاندۇردى'),
      ('i asked my father not to come', 'دادامدىن كەلمەسلىكىنى ئۆتۈندۈم'),
      ('he told my mother to sit', 'ئۇ ئانامغا ئولتۇرۇشىنى ئېيتتى'),
      ('do not smoke here', 'بۇ يەردە تاماكا چەكمەڭ'),
      (
        'i am staying at a hotel near the station',
        'بېكەتنىڭ يېنىدىكى مېھمانخانىدا تۇرۇۋاتىمەن'
      ),
      ('i would like some tea without sugar', 'ئازراق شېكەرسىز چاي خالايمەن'),
      (
        'my house is five minutes from here',
        'ئۆيۈم بۇ يەردىن بەش مىنۇتلۇق يول'
      ),
      ('it is ten kilometers from here', 'بۇ يەردىن ئون كىلومېتىر كېلىدۇ'),
      ('what is this called in uyghur', 'بۇ ئۇيغۇرچە نېمە دەپ ئاتىلىدۇ'),
      ('the shop near my house', 'ئۆيۈمنىڭ يېنىدىكى دۇكان'),
      ('i left my bag on the bus', 'خالتامنى ئاپتوبۇستا ئۇنتۇپ قالدىم'),
      ('he owes me money', 'ئۇ ماڭا پۇل قەرزدار بولىدۇ'),
      ('who knows the answer', 'جاۋابنى كىم بىلىدۇ'),
      ('i missed the last bus', 'ئاخىرقى ئاپتوبۇسقا ئۈلگۈرەلمەي قالدىم'),
      ('the shop near my house is closed', 'ئۆيۈمنىڭ يېنىدىكى دۇكان يېپىق'),
      (
        'as far as i know they live in kashgar',
        'مېنىڭ بىلىشىمچە، قەشقەردە تۇرىدۇ'
      ),
      ('she earns more than her husband', 'ئۇ ئېرىدىن كۆپ پۇل تاپىدۇ'),
      ('he is late for school', 'ئۇ مەكتەپكە كېچىكتى'),
      ('i was late for class', 'دەرسكە كېچىكتىم'),
      ('the fire is smoking', 'ئوتتىن ئىس چىقىۋاتىدۇ'),
      (
        'i prefer reading to watching television',
        'تېلېۋىزور كۆرۈشتىن ئوقۇشنى ئەۋزەل كۆرىمەن'
      ),
      (
        'the woman who lives next door is a doctor',
        'قوشنا ئۆيدە ياشايدىغان ئايال دوختۇر'
      ),
      (
        'the boy who broke the window ran away',
        'دېرىزىنى سۇندۇرغان ئوغۇل قاچتى'
      ),
      (
        'the girl who lives upstairs was happy',
        'ئۈستۈنكى قەۋەتتە ياشايدىغان قىز خۇشال ئىدى'
      ),
      ('everyone who came was happy', 'كەلگەنلەرنىڭ ھەممىسى خۇشال ئىدى'),
      (
        'everyone who works here is happy',
        'بۇ يەردە ئىشلەيدىغانلارنىڭ ھەممىسى خۇشال'
      ),
      ('since he left i have been alone', 'ئۇ كەتكەندىن بېرى يالغۇز'),
      ('he let me use his phone', 'ئۇ تېلېفونىنى ئىشلىتىشىمگە رۇخسەت بەردى'),
      ('i saw a man near the station', 'بېكەتنىڭ يېنىدا بىر ئادەم كۆردۈم'),
      ('who is that man over there', 'ئاۋۇ ئادەم كىم'),
      ('it was the best day i have ever had', 'ھاياتىمنىڭ ئەڭ ياخشى كۈنى ئىدى'),
      ('open your books at page ten', 'كىتابىڭىزنىڭ ئونىنچى بېتىنى ئېچىڭ'),
      ('what is on page ten', 'ئونىنچى بەتتە نېمە'),
      ('read page twenty five', 'يىگىرمە بەشىنچى بەتنى ئوقۇڭ'),
      ('where is room 12', 'ئون ئىككىنچى ئۆي قەيەردە'),
      (
        'bus number five goes to the station',
        'بەشىنچى ئاپتوبۇس بېكەتكە بارىدۇ'
      ),
      ('she lives on floor two', 'ئۇ ئىككىنچى قەۋەتتە ياشايدۇ'),
      ('our team lost the match', 'ئەترىتىمىز ئۇتتۇردى'),
      (
        'the third chapter of this book is interesting',
        'بۇ كىتابنىڭ ئۈچىنچى بابى قىزىق'
      ),
      ('what is the name of this street', 'بۇ كوچىنىڭ ئىسمى نېمە'),
      ('he is the father of that girl', 'ئۇ قىزنىڭ دادىسى'),
      ('the door of the big house is open', 'چوڭ ئۆينىڭ ئىشىكى ئوچۇق'),
      ('the walls of my old house are thick', 'كونا ئۆيۈمنىڭ تاملىرى قېلىن'),
      ('the end of this story is sad', 'بۇ ھېكايىنىڭ ئاخىرى غەمكىن'),
      (
        'i do not like the taste of this soup',
        'بۇ شورپىنىڭ تەمىنى ياخشى كۆرمەيمەن'
      ),
      ('who is the owner of this car', 'بۇ ماشىنىنىڭ ئىگىسى كىم'),
      ('he lives in a very big house', 'ئۇ چوپچوڭ ئۆيدە تۇرىدۇ'),
      ('he spoke to every student', 'ئۇ ھەر ئوقۇغۇچىغا سۆز قاتتى'),
      ('she works in another city', 'ئۇ باشقا شەھەردە ئىشلەيدۇ'),
      ('the door of the biggest house is red', 'ئەڭ چوڭ ئۆينىڭ ئىشىكى قىزىل'),
      ("he lives in my father's new house", 'ئۇ دادامنىڭ يېڭى ئۆيىدە تۇرىدۇ'),
      ('the door of every house is open', 'ھەر ئۆينىڭ ئىشىكى ئوچۇق'),
      ('i went to all the villages', 'ھەممە يېزىلارغا باردىم'),
      ('the man in the car left', 'ماشىنىدىكى ئادەم كەتتى'),
      ('the man in the shop gave me bread', 'دۇكاندىكى ئادەم ماڭا نان بەردى'),
      ('the letter from my brother arrived', 'ئاكامدىن كەلگەن خەت يېتىپ كەلدى'),
      (
        'the people in the city left yesterday',
        'شەھەردىكى ئادەملەر تۈنۈگۈن كەتتى'
      ),
      ('he walked to every house with me', 'ئۇ ھەر ئۆيگە مەن بىلەن پىيادە باردى'),
      ('we walked to the river yesterday', 'تۈنۈگۈن دەرياغا پىيادە باردۇق'),
      ('he walked to the red house', 'ئۇ قىزىل ئۆيگە پىيادە باردى'),
      (
        'the students in this school study hard',
        'بۇ مەكتەپتىكى ئوقۇغۇچىلار تىرىشىپ ئۆگىنىدۇ'
      ),
      ('the man in the shop works here', 'دۇكاندىكى ئادەم بۇ يەردە ئىشلەيدۇ'),
      (
        'the people in the village help us',
        'يېزىدىكى ئادەملەر بىزگە ياردەم بېرىدۇ'
      ),
      ('did the man in the shop laugh', 'دۇكاندىكى ئادەم كۈلدىمۇ'),
      ('where did the man in the shop go', 'دۇكاندىكى ئادەم قەيەرگە باردى'),
      ('the man in the shop has a car', 'دۇكاندىكى ئادەمنىڭ ماشىنىسى بار'),
      (
        'does the girl in the shop love him',
        'دۇكاندىكى قىز ئۇنى ياخشى كۆرەمدۇ'
      ),
      ('do you know the man in the shop', 'دۇكاندىكى ئادەمنى تونۇمسىز'),
      ('I know the man in the shop', 'دۇكاندىكى ئادەمنى تونۇيمەن'),
      ('the girl with the red hat smiled', 'قىزىل بۆكلۈك قىز كۈلۈمسىرىدى'),
      ('she wants a coat with big pockets', 'ئۇ چوڭ يانچۇقلۇق چاپان خالايدۇ'),
      (
        'some of the people in the village left',
        'يېزىدىكى ئادەملەرنىڭ بەزىلىرى كەتتى'
      ),
      (
        'the food in this restaurant is very good',
        'بۇ ئاشخانىدىكى تاماق بەك ياخشى'
      ),
      ('is the water in the river cold', 'دەريادىكى سۇ سوغۇقمۇ'),
      ('who was the girl in the shop', 'دۇكاندىكى قىز كىم ئىدى'),
      (
        'I forgot the name of the man in the shop',
        'دۇكاندىكى ئادەمنىڭ ئىسمىنى ئۇنتۇپ قالدىم'
      ),
      ('the key to the door is lost', 'ئىشىكنىڭ ئاچقۇچى قولدىن كەتتى'),
      (
        'she opened the letter from her brother',
        'ئۇ ئاكىسىدىن كەلگەن خەتنى ئاچتى'
      ),
      ('open the letter', 'خەتنى ئېچىڭ'),
      (
        'there is a letter from my brother on the table',
        'ئۈستەلدە ئاكامدىن كەلگەن خەت بار'
      ),
      ('they fired the engineer', 'ئۇلار ئىنژېنېرنى ئىشتىن بوشاتتى'),
      ('I got a gift from my friend', 'دوستۇمدىن كەلگەن سوۋغا ئالدىم'),
      ('how much does this shirt cost', 'بۇ كۆينەك قانچە پۇل'),
      (
        'please close the window because it is cold',
        'دېرىزىنى يېپىڭ، چۈنكى سوغۇق'
      ),
      ('the baby is sleeping so be quiet', 'بوۋاق ئۇخلاۋاتىدۇ، شۇڭا جىم بولۇڭ'),
      (
        'my parents are coming to visit us next week',
        'ئاتا-ئانام كېلەر ھەپتە بىزنى زىيارەت قىلغىلى كېلىۋاتىدۇ'
      ),
      ('do you have this in a bigger size', 'بۇنىڭ چوڭرىقى بارمۇ'),
      ('I am just looking thank you', 'پەقەت قاراۋاتىمەن، رەھمەت سىزگە'),
      (
        'sorry I do not speak Uyghur well',
        'كەچۈرۈڭ، ئۇيغۇرچە ياخشى سۆزلىمەيمەن'
      ),
      ('the phone in the office is broken', 'ئىشخانىدىكى تېلېفون بۇزۇلدى'),
      ('he always comes home late', 'ئۇ دائىم ئۆيگە كەچ كېلىدۇ'),
      ('thank you for your help', 'ياردىمىڭىز ئۈچۈن رەھمەت سىزگە'),
      ('he fell in love with a poor girl', 'ئۇ نامرات قىزغا مۇھەببەت باغلىدى'),
      (
        'the teacher asked us many questions',
        'ئوقۇتقۇچى بىزدىن كۆپ سوئال سورىدى'
      ),
      ('the sun rises in the east', 'كۈن شەرقتىن چىقىدۇ'),
      ('I would help you if I could', 'قولۇمدىن كەلسە، سىزگە ياردەم بېرەتتىم'),
      ('he hid under the bed', 'ئۇ كارىۋاتنىڭ ئاستىدا يوشۇرۇندى'),
      ('she studied medicine in China', 'ئۇ جۇڭگودا مېدىتسىنا ئۆگەندى'),
      (
        'she spends too much money on clothes',
        'ئۇ كىيىم ئۈچۈن بەك كۆپ پۇل خەجلەيدۇ'
      ),
      ('I wonder where my keys are', 'ئاچقۇچلىرىم قەيەردىكىن'),
      ('the ice melted under the sun', 'مۇز قۇياشنىڭ ئاستىدا ئېرىدى'),
      ('she is the oldest of the three sisters', 'ئۇ ئۈچ ئاچا-سىڭىلنىڭ ئەڭ چوڭى'),
      ('he is the tallest of the boys', 'ئۇ ئوغۇللارنىڭ ئەڭ ئېگىزى'),
      ('the last page of the book', 'كىتابنىڭ ئاخىرقى بېتى'),
      ('he read the last page of the book', 'ئۇ كىتابنىڭ ئاخىرقى بېتىنى ئوقۇدى'),
      ('the first day of the month', 'ئاينىڭ بىرىنچى كۈنى'),
      ('I am not used to getting up early', 'بالدۇر تۇرۇشقا كۆنمىدىم'),
      ('he is always late for school', 'ئۇ دائىم مەكتەپكە كېچىكىدۇ'),
      ('he is often late for work', 'ئۇ دائىم ئىشقا كېچىكىدۇ'),
      ('the dog next door barks', 'قوشنىنىڭ ئىتى قاۋايدۇ'),
      ('the older I get the more I forget', 'قانچە قېرىسام، شۇنچە ئۇنتۇيمەن'),
      ('what is in the box on the table', 'ئۈستەلدىكى قۇتىدا نېمە بار'),
      ('I know the way to the village', 'يېزىغا بارىدىغان يولنى بىلىمەن'),
      ('I bought a car yesterday', 'تۈنۈگۈن ماشىنا سېتىۋالدىم'),
      ('she got a new job last month', 'ئۇ ئۆتكەن ئاي يېڭى خىزمەت ئالدى'),
      ('I sent you an email yesterday', 'تۈنۈگۈن سىزگە ئېلخەت يوللىدىم'),
      ('my father bought a car yesterday', 'دادام تۈنۈگۈن ماشىنا سېتىۋالدى'),
      ('I watched a video about Kashgar', 'قەشقەر ھەققىدە ۋىدېئو كۆردۈم'),
      ('I saw a film about dogs', 'ئىتلار ھەققىدە فىلىم كۆردۈم'),
      ('how much money do you earn', 'قانچە پۇل تاپىسىز'),
      ('we work five days a week', 'ھەپتىدە بەش كۈن ئىشلەيمىز'),
      ('we lost by two goals', 'ئىككى توپ بىلەن ئۇتتۇردۇق'),
      ('my phone battery is dead', 'تېلېفونۇمنىڭ باتارىسى تۈگىدى'),
      ('the internet is very slow today', 'بۈگۈن ئىنتېرنېت بەك ئاستا'),
      ('he is very tired today', 'ئۇ بۈگۈن بەك ھارغىن'),
      (
        'I bought bread at the market yesterday',
        'تۈنۈگۈن بازاردىن نان سېتىۋالدىم'
      ),
      (
        'I met my friend in the city last week',
        'ئۆتكەن ھەپتە شەھەردە دوستۇم بىلەن كۆرۈشتۈم'
      ),
      (
        'my brother will buy a new house in the city next year',
        'ئاكام كېلەر يىلى شەھەردە يېڭى ئۆي سېتىۋالىدۇ'
      ),
      (
        'she wrote a long letter to her mother last night',
        'ئۇ ئاخشام ئانىسىغا ئۇزۇن خەت يازدى'
      ),
      ('he works in a shop in the city', 'ئۇ شەھەردىكى دۇكاندا ئىشلەيدۇ'),
      (
        'I saw a big dog in the street this morning',
        'بۈگۈن ئەتىگەن كوچىدا چوڭ ئىت كۆردۈم'
      ),
      (
        'I went to Kashgar with my family last summer',
        'ئۆتكەن ياز قەشقەرگە ئائىلەم بىلەن باردىم'
      ),
      (
        'he sold his old car to my neighbor last week',
        'ئۇ ئۆتكەن ھەپتە كونا ماشىنىسىنى قوشنامغا ساتتى'
      ),
      (
        "we ate meat at my friend's house yesterday",
        'تۈنۈگۈن دوستۇمنىڭ ئۆيىدە گۆش يېدۇق'
      ),
      (
        'I bought a present for my mother yesterday',
        'تۈنۈگۈن ئانام ئۈچۈن سوۋغا سېتىۋالدىم'
      ),
      (
        'he learned Uyghur in Kashgar two years ago',
        'ئۇ ئىككى يىل بۇرۇن قەشقەردە ئۇيغۇرچە ئۆگەندى'
      ),
      ('he came in winter', 'ئۇ قىشتا كەلدى'),
      ('I went to Kashgar on Monday', 'دۈشەنبە كۈنى قەشقەرگە باردىم'),
      ('I went with him', 'ئۇنىڭ بىلەن باردىم'),
      (
        'they lived in the city during the war',
        'ئۇلار ئۇرۇش جەريانىدا شەھەردە تۇردى'
      ),
      ('I bought a car this year', 'بۇ يىل ماشىنا سېتىۋالدىم'),
      ('I saw this film this week', 'بۇ ھەپتە بۇ فىلىمنى كۆردۈم'),
      ('I saw my friend this week', 'بۇ ھەپتە دوستۇمنى كۆردۈم'),
      ("we saw my brother's book", 'ئاكامنىڭ كىتابىنى كۆردۇق'),
      ("I know the teacher's name", 'ئوقۇتقۇچىنىڭ ئىسمىنى بىلىمەن'),
      ("I know my brother's friend", 'ئاكامنىڭ دوستىنى تونۇيمەن'),
      (
        "I know my brother's book is old",
        'ئاكامنىڭ كىتابى كونا ئىكەنلىكىنى بىلىمەن'
      ),
      ('he came near the river', 'ئۇ دەريانىڭ يېنىغا كەلدى'),
      ('we waited for a long time', 'ئۇزۇنغىچە كۈتتۇق'),
      ('they prevented the war', 'ئۇلار ئۇرۇشنىڭ ئالدىنى ئالدى'),
      ('he interrupted my father', 'ئۇ دادامنىڭ سۆزىنى بۆلدى'),
      ('they fought the enemy', 'ئۇلار دۈشمەن بىلەن ئۇرۇشتى'),
      ('I will contact you tomorrow', 'ئەتە سىز بىلەن ئالاقىلىشىمەن'),
      ('I saw him cross the street', 'ئۇنىڭ كوچىدىن ئۆتكىنىنى كۆردۈم'),
      ('I can\'t stand the cold', 'سوغۇقچىلىققا چىدىيالمايمەن'),
      ('I found a good job', 'ئوبدان خىزمەت تاپتىم'),
      ('she opened the door and walked in', 'ئۇ ئىشىكنى ئېچىپ كىردى'),
      ('he paid a fine', 'ئۇ جەرىمانىنى تۆلىدى'),
      ('he runs a company', 'ئۇ شىركەت ئىدارە قىلىدۇ'),
      ('we won the match', 'مۇسابىقىنى ئۇتتۇق'),
      (
        'the children are playing in the garden of the school',
        'بالىلار مەكتەپنىڭ بېغىدا ئويناۋاتىدۇ'
      ),
      ('I live in the center of the city', 'شەھەرنىڭ مەركىزىدە تۇرىمەن'),
      ('we sat in the shade of the tree', 'دەرەخنىڭ كۆلەڭگىسىگە ئولتۇردۇق'),
      (
        'I saw him at the gate of the school',
        'مەكتەپنىڭ دەرۋازىسىدا ئۇنى كۆردۈم'
      ),
      ('he lives on the bank of the river', 'ئۇ دەريانىڭ قىرغىقىدا ياشايدۇ'),
      (
        "I don't have enough money to buy a car",
        'ماشىنا سېتىۋالىدىغان يېتەرلىك پۇلۇم يوق'
      ),
      (
        'there used to be a tree here',
        'بۇ يەردە دەرەخ بار ئىدى'
      ),
      (
        'how many people are there in your family',
        'ئائىلىڭىزدە قانچە ئادەم بار'
      ),
      (
        'how many people are in the room',
        'ئۆيدە قانچە ئادەم بار'
      ),
      (
        "why don't we eat together",
        'بىللە يېسەك قانداق'
      ),
      (
        'why did he leave early',
        'ئۇ نېمىشقا بالدۇر كەتتى'
      ),
      (
        'most of the people here are farmers',
        'بۇ يەردىكى ئادەملەرنىڭ كۆپچىلىكى دېھقانلار'
      ),
      (
        'the water here is clean',
        'بۇ يەردىكى سۇ تازا'
      ),
      (
        'what kind of fruit is this',
        'بۇ قانداق مېۋە'
      ),
      (
        'what color is your car',
        'ماشىنىڭىز نېمە رەڭ'
      ),
      (
        'how big is your house',
        'ئۆيىڭىز قانچە چوڭ'
      ),
      (
        'how many hours do you work every day',
        'ھەر كۈنى قانچە سائەت ئىشلەيسىز'
      ),
      (
        'it is cold outside',
        'سىرت سوغۇق'
      ),
      (
        'it is windy outside',
        'سىرتتا شاماللىق'
      ),
      (
        'which one is cheaper',
        'قايسىسى ئەرزانراق'
      ),
      (
        'I will take both',
        'ئۇلارنىڭ ئىككىسىنى ئالىمەن'
      ),
      (
        'it is cheaper to buy it here',
        'ئۇنى بۇ يەردە سېتىۋېلىش ئەرزانراق'
      ),
      (
        'put it into the bag',
        'ئۇنى خالتىغا قويۇڭ'
      ),
      (
        'translate this into Uyghur',
        'بۇنى ئۇيغۇرچىگە تەرجىمە قىلىڭ'
      ),
      (
        'she got into the car',
        'ئۇ ماشىنىغا كىردى'
      ),
      (
        'cut the meat into small pieces',
        'گۆشنى كىچىك پارچىلارغا كېسىڭ'
      ),
      (
        'the shop is between the bank and the school',
        'دۇكان بانكا بىلەن مەكتەپنىڭ ئارىسىدا'
      ),
      (
        'he sat between the door and the window',
        'ئۇ ئىشىك بىلەن دېرىزىنىڭ ئارىسىدا ئولتۇردى'
      ),
      (
        'I am against this plan',
        'بۇ پىلانغا قارشى تۇرىمەن'
      ),
      (
        'instead of tea I drank coffee',
        'چاينىڭ ئورنىغا قەھۋە ئىچتىم'
      ),
      (
        'he stayed home because of the rain',
        'ئۇ يامغۇر تۈپەيلى ئۆيدە تۇردى'
      ),
      (
        'I waited an hour',
        'بىر سائەت كۈتتۈم'
      ),
      (
        'we went out despite the rain',
        'يامغۇرغا قارىماستىن چىقتۇق'
      ),
      (
        'the train goes through the tunnel',
        'پويىز تونېلدىن ئۆتىدۇ'
      ),
      (
        'he looked through the window',
        'ئۇ دېرىزىدىن قارىدى'
      ),
      (
        'she turned down the job',
        'ئۇ خىزمەتنى رەت قىلدى'
      ),
      (
        'pick me up at six',
        'مېنى سائەت ئالتىدە ئېلىڭ'
      ),
      (
        'someone broke into the house',
        'بىرى ئۆيگە بۆسۈپ كىردى'
      ),
      (
        'call off the meeting',
        'يىغىننى بىكار قىلىڭ'
      ),
      (
        'hand in your homework',
        'تاپشۇرۇقىڭىزنى تاپشۇرۇڭ'
      ),
      (
        'he dropped me off at school',
        'ئۇ مېنى مەكتەپكە ئاپاردى'
      ),
      (
        'the plane took off',
        'ئايروپىلان ئۇچتى'
      ),
      (
        'I made breakfast',
        'ناشتا تەييارلىدىم'
      ),
      (
        'he makes a lot of money',
        'ئۇ كۆپ پۇل تاپىدۇ'
      ),
      (
        'he gave me a call',
        'ئۇ ماڭا تېلېفون قىلدى'
      ),
      (
        'I caught the bus',
        'ئاپتوبۇسقا ئۈلگۈردۈم'
      ),
      (
        'give him my regards',
        'ئۇنىڭغا سالام ئېيتىڭ'
      ),
      (
        'who made lunch',
        'چۈشلۈك كىم تەييارلىدى'
      ),
      (
        'take the first street on the left',
        'بىرىنچى كوچىدىن سولغا قايرىلىڭ'
      ),
      (
        'the man who came yesterday',
        'تۈنۈگۈن كەلگەن ئادەم'
      ),
      (
        'the people who live in this city',
        'بۇ شەھەردە تۇرىدىغان ئادەملەر'
      ),
      (
        'let me know when you arrive',
        'سىز يېتىپ كەلگەندە، ماڭا خەۋەر قىلىڭ'
      ),
      (
        'make sure the door is locked',
        'ئىشىكنىڭ قۇلۇپلاقلىق ئىكەنلىكىنى جەزملەشتۈرۈڭ'
      ),
      (
        'we agreed that it was good',
        'ئۇنىڭ ياخشى ئىكەنلىكىگە قوشۇلدۇق'
      ),
      (
        'what he said is true',
        'ئۇ دېگەن نەرسە راست'
      ),
      (
        'if you have time come to my house',
        'ئەگەر ۋاقتىڭىز بولسا، ئۆيۈمگە كېلىڭ'
      ),
      (
        'she is two years older than me',
        'ئۇ مەندىن ئىككى ياش چوڭ'
      ),
      (
        'my brother is three years older than me',
        'ئاكام مەندىن ئۈچ ياش چوڭ'
      ),
      (
        'he likes this book',
        'ئۇ بۇ كىتابنى ياخشى كۆرىدۇ'
      ),
      (
        'he likes this book best',
        'ئۇ بۇ كىتابنى ئەڭ بەك ياخشى كۆرىدۇ'
      ),
      (
        'is this the book you wanted',
        'بۇ سىز خالىغان كىتابمۇ'
      ),
      (
        'I saw him on sunday morning',
        'يەكشەنبە كۈنى ئەتىگەندە ئۇنى كۆردۈم'
      ),
      (
        'what he did was wrong',
        'ئۇ قىلغان ئىش خاتا ئىدى'
      ),
      (
        'he is calling the police',
        'ئۇ ساقچىنى چاقىرىۋاتىدۇ'
      ),
      (
        'my son cleans his room',
        'ئوغلۇم ئۆيىنى تازىلايدۇ'
      ),
      (
        'he left this city',
        'ئۇ بۇ شەھەردىن كەتتى'
      ),
      (
        'please help this man',
        'بۇ ئادەمگە ياردەم بېرىڭ'
      ),
      (
        'answer this question',
        'بۇ سوئالغا جاۋاب بېرىڭ'
      ),
      (
        'the man is coming here',
        'ئادەم بۇ يەرگە كېلىۋاتىدۇ'
      ),
      (
        'I found the stolen car',
        'ئوغۇرلانغان ماشىنىنى تاپتىم'
      ),
      (
        "don't wake the sleeping baby",
        'ئۇخلاۋاتقان بوۋاقنى ئويغاتماڭ'
      ),
      (
        'he bought a used car',
        'ئۇ ئىشلىتىلگەن ماشىنا سېتىۋالدى'
      ),
      (
        'I see a burning house',
        'كۆيۈۋاتقان ئۆي كۆرىمەن'
      ),
      (
        'where is the lost child',
        'يوقالغان بالا قەيەردە'
      ),
      (
        'after giving the book he left',
        'كىتابنى بەرگەندىن كېيىن، كەتتى'
      ),
      (
        'after meeting the teacher he left',
        'ئوقۇتقۇچى بىلەن كۆرۈشكەندىن كېيىن، كەتتى'
      ),
      (
        'when she saw the man I slept',
        'ئۇ ئادەمنى كۆرگەندە، ئۇخلىدىم'
      ),
      (
        'using the computer is easy',
        'كومپيۇتېرنى ئىشلىتىش ئاسان'
      ),
      (
        'he came to answer the question',
        'ئۇ سوئالغا جاۋاب بەرگىلى كەلدى'
      ),
      (
        'the computer was used by him',
        'كومپيۇتېر ئۇ تەرىپىدىن ئىشلىتىلدى'
      ),
      (
        'the man who left the city',
        'شەھەردىن كەتكەن ئادەم'
      ),
      (
        'before asking the teacher',
        'ئوقۇتقۇچىدىن سوراشتىن بۇرۇن'
      ),
      (
        'learning this language was difficult',
        'بۇ تىلنى ئۆگىنىش تەس ئىدى'
      ),
      (
        'he came to open the door',
        'ئۇ ئىشىكنى ئاچقىلى كەلدى'
      ),
      (
        'if you go I will go too',
        'ئەگەر بارسىڭىز، مەنمۇ بارىمەن'
      ),
      (
        'I saw him dancing in the street',
        'ئۇنىڭ كوچىدا ئۇسسۇل ئوينىغىنىنى كۆردۈم'
      ),
      (
        'my brother comes to the garden every day',
        'ئاكام ھەر كۈنى باغقا كېلىدۇ'
      ),
      ('these books are mine', 'بۇ كىتابلار مېنىڭكى'),
      ('which book is yours', 'قايسى كىتاب سىزنىڭكى'),
      ('a stolen car', 'ئوغۇرلانغان ماشىنا'),
      ("my friend's car", 'دوستۇمنىڭ ماشىنىسى'),
      ('the closed door', 'يېپىق ئىشىك'),
      (
        'the exam is hard',
        'ئىمتىھان تەس'
      ),
      (
        'this lesson is harder than that lesson',
        'بۇ دەرس شۇ دەرستىن تەس'
      ),
      (
        'learning Uyghur is easy',
        'ئۇيغۇرچە ئۆگىنىش ئاسان'
      ),
      (
        'a short man',
        'پاكار ئادەم'
      ),
      (
        'the shoes are tight',
        'ئاياغلار تار'
      ),
      (
        'he made a serious mistake',
        'ئۇ ئېغىر خاتا قىلدى'
      ),
      (
        'my dog is older than your dog',
        'ئىتىم ئىتىڭىزدىن قېرى'
      ),
      (
        'she raised three children',
        'ئۇ ئۈچ بالا بېقىپ چوڭ قىلدى'
      ),
      (
        'he keeps chickens',
        'ئۇ توخۇ باقىدۇ'
      ),
      (
        'he left his wife',
        'ئۇ ئايالىنى تاشلىۋەتتى'
      ),
      (
        'my father beat me',
        'دادام مېنى ئۇردى'
      ),
      (
        'I spent the summer in Kashgar',
        'يازنى قەشقەردە ئۆتكۈزدۈم'
      ),
      (
        'the foot of the mountain',
        'تاغنىڭ ئېتىكى'
      ),
      (
        'he is the head of the school',
        'ئۇ مەكتەپنىڭ باشلىقى'
      ),
      (
        'dates are sweet',
        'خورما تاتلىق'
      ),
      (
        'an orange shirt',
        'قىزغۇچ سېرىق كۆينەك'
      ),
      (
        'a cup of tea',
        'بىر پىيالە چاي'
      ),
      (
        'two cups of hot tea',
        'ئىككى پىيالە ئىسسىق چاي'
      ),
      (
        'the red door of the house',
        'ئۆينىڭ قىزىل ئىشىكى'
      ),
      (
        'the end of this year',
        'بۇ يىلنىڭ ئاخىرى'
      ),
      ('the middle of the night', 'كېچىنىڭ ئوتتۇرىسى'),
      (
        'a glass of cold water',
        'بىر ئىستاكان سوغۇق سۇ'
      ),
      (
        'call me tomorrow',
        'ئەتە ماڭا تېلېفون قىلىڭ'
      ),
      (
        'it is on the second floor',
        'ئىككىنچى قەۋەتتە'
      ),
      (
        'where is the city center',
        'شەھەرنىڭ مەركىزى قەيەردە'
      ),
      (
        'I will be right back',
        'دەرھال قايتىمەن'
      ),
      ('My name is Adam', 'مېنىڭ ئىسمىم Adam'),
      ('Kevin is my friend', 'كېۋىن دوستۇم'),
      ('Adam will come tomorrow', 'Adam ئەتە كېلىدۇ'),
      ('I saw Kevin yesterday', 'تۈنۈگۈن كېۋىننى كۆردۈم'),
      ('Kevin has a car', 'كېۋىننىڭ ماشىنىسى بار'),
      ('I went with John', 'جون بىلەن باردىم'),
      ('Kevin lives in Kashgar', 'كېۋىن قەشقەردە تۇرىدۇ'),
      ('John and I are friends', 'جون بىلەن مەن دوستمىز'),
      ('He told me that he would come', 'ئۇ ماڭا ئۆزىنىڭ كېلىدىغانلىقىنى ئېيتتى'),
      ('Before I go to bed I read a book', 'مەن يېتىشتىن بۇرۇن، كىتاب ئوقۇيمەن'),
      ('I am looking forward to seeing you', 'سىز بىلەن كۆرۈشۈشكە تەقەززا بولۇۋاتىمەن'),
      ('I learned it by reading books', 'كىتاب ئوقۇش ئارقىلىق ئۇنى ئۆگەندىم'),
      ('I drink tea instead of coffee', 'قەھۋەنىڭ ئورنىغا چاي ئىچىمەن'),
      ('He slept instead of working', 'ئۇ ئىشلەشنىڭ ئورنىغا ئۇخلىدى'),
      ('I have too many books', 'كىتابلىرىم بەك كۆپ'),
      ('It is difficult for me to speak', 'ماڭا سۆزلەش تەس'),
      ('I am used to cold weather', 'سوغۇق ھاۋاغا كۆندۈم'),
      ('I came here to work', 'ئىشلەش ئۈچۈن بۇ يەرگە كەلدىم'),
      ('My grandma is here', 'مومام بۇ يەردە'),
      ('I love my grandpa', 'بوۋامنى ياخشى كۆرىمەن'),
      ('I speak Uighur', 'ئۇيغۇرچە سۆزلەيمەن'),
      ('I have lived here since I was a child', 'بۇ يەردە بالىلىقىمدىن بېرى ياشايمەن'),
      ('He explained why he was late', 'ئۇنىڭ نېمىشقا كېچىككەنلىكىنى چۈشەندۈردى'),
      ('I am sure you will like it', 'سىزنىڭ ئۇنى ياخشى كۆرىدىغىنىڭىز ئېنىق'),
      ('You can sit anywhere', 'خالىغان يەرگە ئولتۇرالايسىز'),
      ('How beautiful she is', 'ئۇ نېمىدېگەن چىرايلىق'),
      ('What a beautiful day', 'نېمانداق گۈزەل كۈن'),
      ('Be careful with the knife', 'پىچاققا دىققەت قىلىڭ'),
      ('We are out of bread', 'نېنىمىز تۈگىدى'),
      ('I worry about my son', 'ئوغلۇمدىن ئەنسىرەيمەن'),
      ('My mother is worried about me', 'ئانام مەندىن ئەنسىرەيدۇ'),
      ('Are you worried about the exam', 'ئىمتىھاندىن ئەنسىرەمسىز'),
      ("Don't worry about me", 'مەندىن ئەنسىرىمەڭ'),
      ('They are not worried about us', 'ئۇلار بىزدىن ئەنسىرىمەيدۇ'),
      ('I hit him', 'ئۇنى ئۇردۇم'),
      ('He thanks me', 'ئۇ ماڭا رەھمەت ئېيتىدۇ'),
      ('Phone my mother', 'ئانامغا تېلېفون قىلىڭ'),
      ('He wears a jumper', 'ئۇ پوپايكا كىيىدۇ'),
      ('I dreamed of you', 'چۈشۈمدە سىزنى كۆردۈم'),
      ('who came', 'كىم كەلدى'),
      ('You can go wherever you like', 'خالىغان يەرگە بارالايسىز'),
      ('Whenever he comes I am happy', 'ھەر قېتىم ئۇ كەلگەندە، خۇشالمەن'),
      ('It consists of three parts', 'ئۈچ قىسىمدىن تەركىب تاپىدۇ'),
      ('I am tired of work', 'ئىشتىن ھېرىپ كەتتىم'),
      ('I am ashamed of him', 'ئۇنىڭدىن نومۇس قىلىمەن'),
      ('She is similar to her mother', 'ئۇ ئانىسىغا ئوخشايدۇ'),
      ('He is sorry for me', 'ئۇ ماڭا ئىچى ئاغرىيدۇ'),
      ('I applied for a job', 'خىزمەت ئۈچۈن ئىلتىماس قىلدىم'),
      ('I took part in the meeting', 'يىغىنغا قاتناشتىم'),
      ('I ran into my teacher', 'ئوقۇتقۇچىمنى ئۇچرىتىپ قالدىم'),
      ('I congratulate you', 'سىزنى تەبرىك قىلىمەن'),
      ('The train leaves at three in the afternoon', 'پويىز چۈشتىن كېيىن سائەت ئۈچتە كېتىدۇ'),
      ('I will come in the afternoon', 'چۈشتىن كېيىن كېلىمەن'),
      ('The plane flew over the mountains', 'ئايروپىلان تاغلارنىڭ ئۈستىدىن ئۇچتى'),
      ('He jumped over the fence', 'ئۇ قاشىدىن سەكرىدى'),
      ('I have a little money', 'ئازراق پۇلۇم بار'),
      ('I have little money', 'پۇلۇم ئاز'),
      ('About twenty people came', 'تەخمىنەن يىگىرمە ئادەم كەلدى'),
      ('It costs ten yuan', 'باھاسى ئون كوي'),
      ('This is my third visit', 'بۇ ئۈچىنچى زىيارىتىم'),
      ('There is somebody at the door', 'ئىشىكتە بىركىم بار'),
      ('During the winter we stay home', 'قىشتا ئۆيدە تۇرىمىز'),
      ('It is twenty degrees today', 'بۈگۈن يىگىرمە دەرىجە'),
      ('What books do you read', 'قايسى كىتابنى ئوقۇيسىز'),
      ('What color do you like', 'قايسى رەڭنى ياخشى كۆرىسىز'),
      ('Where have you been', 'قەيەردە ئىدىڭىز'),
      ('When was this built', 'بۇ قاچان قۇرۇلدى'),
      ('When was the house built', 'ئۆي قاچان قۇرۇلدى'),
      ('Why is the water cold', 'سۇ نېمىشقا سوغۇق'),
      ('Why is the shop closed', 'دۇكان نېمىشقا يېپىق'),
      ('Why is he angry with me', 'ئۇ مەندىن نېمىشقا خاپا'),
      ('Who do you live with', 'كىم بىلەن ياشايسىز'),
      ('How old is this house', 'بۇ ئۆيگە نەچچە يىل بولدى'),
      ('Is this your first time in Kashgar', 'قەشقەرگە بىرىنچى قېتىم كېلىشىڭىزمۇ'),
      ('What plans do you have', 'نېمە پىلانىڭىز بار'),
      ('Leave it there', 'ئۇنى ئۇ يەردە قالدۇرۇڭ'),
      ('Take this with you', 'بۇنى بىللە ئېلىڭ'),
      ('Try this food', 'بۇ تاماقنى تېتىپ بېقىڭ'),
      ('He is much older than me', 'ئۇ مەندىن خېلى چوڭ'),
      ('It is much colder today', 'بۈگۈن خېلى سوغۇقراق'),
      ('I like this more', 'بۇنى كۆپرەك ياخشى كۆرىمەن'),
      ('My room is the same as yours', 'ئۆيۈم سىزنىڭكىگە ئوخشاش'),
      ('This is the biggest city in China', 'بۇ جۇڭگودىكى ئەڭ چوڭ شەھەر'),
      ('Which is the longest river', 'قايسى ئەڭ ئۇزۇن دەريا'),
      ('This is the cheapest one', 'بۇ ئەڭ ئەرزان'),
      ('i didnt see him', 'ئۇنى كۆرمىدىم'),
      ('I cant come today', 'بۈگۈن كېلەلمەيمەن'),
      ('Hello, how are you?', 'سالام، ياخشىمۇسىز؟'),
      ('Hello! Where are you from?', 'سالام! سىز قەيەرلىك؟'),
      ('Hi, my name is Adam.', 'سالام، مېنىڭ ئىسمىم Adam.'),
      ('I am hungry. Where is the restaurant?', 'قورسىقىم ئاچتى. ئاشخانا قەيەردە؟'),
      ('Stop! Do not go there.', 'توختاڭ! ئۇ يەرگە بارماڭ.'),
      ('My friend, come here', 'دوستۇم، بۇياققا كېلىڭ'),
      ('Fine, and you?', 'ياخشى، سىزچۇ؟'),
      ('Hey, wait!', 'ھەي، ساقلاپ تۇرۇڭ!'),
      ('First wash your hands, then eat', 'ئاۋۋال قوللىرىڭىزنى يۇيۇڭ، ئاندىن يەڭ'),
      ('Maybe he is at home', 'بەلكىم ئۆيدە'),
      ('I live in the U.S. now', 'ھازىر ئامېرىكىدا تۇرىمەن'),
      ('I am learning French', 'فرانسۇزچە ئۆگىنىۋاتىمەن'),
      ('My wife is Japanese', 'ئايالىم ياپون'),
      ('My Japanese friend is here', 'ياپون دوستۇم بۇ يەردە'),
      ('I love Japanese food', 'ياپون تاماقنى ياخشى كۆرىمەن'),
      ('I read an English book', 'ئىنگلىزچە كىتاب ئوقۇدۇم'),
      ('He is an English teacher', 'ئۇ ئىنگلىز تىلى ئوقۇتقۇچىسى'),
      ('I am an English teacher', 'مەن ئىنگلىز تىلى ئوقۇتقۇچىسى'),
      ('Mr. Smith is here', 'Smith ئەپەندى بۇ يەردە'),
      ('Mr. Baker has a car', 'Baker ئەپەندىنىڭ ماشىنىسى بار'),
      ('The boy is running fast', 'ئوغۇل تېز يۈگۈرۈۋاتىدۇ'),
      ('The baby is sleeping in the other room', 'بوۋاق باشقا ئۆيدە ئۇخلاۋاتىدۇ'),
      ('Fish live in water', 'بېلىقلار سۇدا ياشايدۇ'),
      ('He opened his eyes slowly', 'ئۇ ئاستا كۆزلىرىنى ئاچتى'),
      ('I want to speak to Kevin', 'كېۋىن بىلەن سۆزلىگۈم بار'),
      ("That is my father's car", 'ئۇ دادامنىڭ ماشىنىسى'),
      ("Is this your brother's house", 'بۇ ئاكىڭىزنىڭ ئۆيىمۇ'),
      ('My friend helped me find a job', 'دوستۇم ماڭا خىزمەت تېپىشىمغا ياردەم بەردى'),
      ('My mother helped me cook', 'ئانام ماڭا پىشۇرۇشۇمغا ياردەم بەردى'),
      (
        'I am from America and I live in Kashgar.',
        'ئامېرىكىدىنمەن، قەشقەردە تۇرىمەن.'
      ),
      (
        'Hi, my name is Adam. I am from America and I live in Kashgar.',
        'سالام، مېنىڭ ئىسمىم Adam. ئامېرىكىدىنمەن، قەشقەردە تۇرىمەن.'
      ),
      ('What plans do you have for tomorrow', 'ئەتە ئۈچۈن نېمە پىلانىڭىز بار'),
      ('I came and he left', 'مەن كەلدىم، ئۇ كەتتى'),
      ('He came and I left', 'ئۇ كەلدى، مەن كەتتىم'),
      ('He is my brother and she is my sister', 'ئۇ ئاكام، ئۇ ئاچام'),
      ('I want to practice speaking', 'سۆزلەشنى مەشق قىلغۇم بار'),
      ('How do you pronounce this word', 'بۇ سۆزنى قانداق تەلەپپۇز قىلىسىز'),
      ('I understand a little', 'بىر ئاز چۈشىنىمەن'),
      ('We have a table for four', 'تۆت كىشىلىك ئۈستىلىمىز بار'),
      ('I would like a room for three people', 'ئۈچ كىشىلىك ياتاق خالايمەن'),
      ('The bus runs every hour', 'ئاپتوبۇس ھەر سائەت قاتنايدۇ'),
      ('What time is the last bus', 'ئاخىرقى ئاپتوبۇس سائەت قانچىدە'),
      ('My daughter is in third grade', 'قىزىم ئۈچىنچى سىنىپتا'),
      ('He is in the fifth grade', 'ئۇ بەشىنچى سىنىپتا'),
      ('I will text you', 'سىزگە ئۇچۇر يوللايمەن'),
      ('Say sorry to your sister', 'ئاچىڭىزدىن كەچۈرۈم سوراڭ'),
      ('Call me when you get home', 'سىز ئۆيگە كەلگەندە ماڭا تېلېفون قىلىڭ'),
      ('Can you help me with the dishes', 'قاچا يۇيۇشۇمغا ياردەم قىلالامسىز'),
      ('Kevin yawned', 'كېۋىن ئەسنىدى'),
      ('Kevin opens the door', 'كېۋىن ئىشىكنى ئاچىدۇ'),
      ('I wrote a long letter in the garden', 'باغدا ئۇزۇن خەت يازدىم'),
      ('I will speak Uyghur tomorrow', 'ئەتە ئۇيغۇرچە سۆزلەيمەن'),
      ('I speak English today', 'بۈگۈن ئىنگلىزچە سۆزلەيمەن'),
      ('I wrote a letter at home', 'ئۆيدە خەت يازدىم'),
      ('Please wait for the bus', 'ئاپتوبۇسنى كۈتۈڭ'),
      ("Let's see my friend tomorrow", 'ئەتە دوستۇمنى كۆرەيلى'),
      ('He is a kind man', 'ئۇ مېھرىبان ئادەم'),
      ('It is a cold house', 'سوغۇق ئۆي'),
      ('This is a useful book', 'بۇ پايدىلىق كىتاب'),
      ('This is ready', 'بۇ تەييار'),
      ('This is free', 'بۇ ھەقسىز'),
      ('My dog is very sick', 'ئىتىم بەك كېسەل'),
      ('He is a sick man', 'ئۇ كېسەل ئادەم'),
      ('Put on your coat if you are cold', 'ئەگەر توڭلىسىڭىز، چاپىنىڭىزنى كىيىڭ'),
      ('Drink water if you are thirsty', 'ئەگەر ئۇسسىسىڭىز، سۇ ئىچىڭ'),
      ('If he is scared he will cry', 'ئەگەر قورقسا، يىغلايدۇ'),
      ('When I am scared I cry', 'مەن قورققاندا، يىغلايمەن'),
      ('You are very early', 'بەك بالدۇر كەلدىڭىز'),
      ('I will be hot', 'ئىسسىق بولىمەن'),
      ('It is getting expensive', 'قىممەت بولۇۋاتىدۇ'),
      ('You must be fast', 'تېز بولۇشىڭىز كېرەك'),
      ('It can be dangerous', 'خەتەرلىك بولالايدۇ'),
      ('The house will be very warm', 'ئۆي بەك ئىللىق بولىدۇ'),
      ('He will be early', 'ئۇ بالدۇر كېلىدۇ'),
      ('I came without my friend', 'دوستۇمسىز كەلدىم'),
      ('I will leave you', 'سىزنى تاشلىۋېتىمەن'),
      ('He cared for me', 'ئۇ مېنى ئاسرىدى'),
      ("She didn't leave me", 'ئۇ مېنى تاشلىۋەتمىدى'),
      (
        "If I work hard don't open the window",
        'ئەگەر جاپالىق ئىشلىسەم، دېرىزىنى ئاچماڭ'
      ),
      (
        'call me when I saw the dog',
        'مەن ئىتنى كۆرگەندە، ماڭا تېلېفون قىلىڭ'
      ),
      (
        'he went home although I was sick',
        'گەرچە كېسەل بولساممۇ، ئۇ ئۆيگە قايتتى'
      ),
      (
        'After you left we will wait',
        'سىز كەتكەندىن كېيىن، كۈتىمىز'
      ),
      (
        'While my father was sleeping she cried',
        'دادام ئۇخلاۋاتقاندا، يىغلىدى'
      ),
      (
        'With whom did you study Uyghur?',
        'كىم بىلەن ئۇيغۇرچە ئۆگەندىڭىز'
      ),
      (
        'With whom did your brother buy the book?',
        'ئاكىڭىز كىم بىلەن كىتابنى سېتىۋالدى'
      ),
      (
        'Which car is yours?',
        'قايسى ماشىنا سىزنىڭكى'
      ),
      (
        'Why did Kevin leave?',
        'كېۋىن نېمىشقا كەتتى'
      ),
      (
        'What did Kevin say?',
        'كېۋىن نېمە دېدى'
      ),
      (
        'What time should Kevin work?',
        'كېۋىن سائەت قانچىدە ئىشلىشى كېرەك'
      ),
      ('Wake him up', 'ئۇنى ئويغىتىڭ'),
      ('She woke me up at six', 'ئۇ سائەت ئالتىدە مېنى ئويغاتتى'),
      ('Put it back', 'ئۇنى جايىغا قويۇڭ'),
      ('Please call me back', 'ماڭا قايتا تېلېفون قىلىڭ'),
      ('He worked it out', 'ئۇ ئۇنى ھەل قىلدى'),
      ('Cheer her up', 'ئۇنى خۇشال قىلىڭ'),
      ('Let me in', 'مېنى كىرگۈزۈڭ'),
      (
        'This is not mine',
        'بۇ مېنىڭكى ئەمەس'
      ),
      (
        'The book is not yours',
        'كىتاب سىزنىڭكى ئەمەس'
      ),
      (
        'The car is not his',
        'ماشىنا ئۇنىڭكى ئەمەس'
      ),
      (
        'This house was not ours',
        'بۇ ئۆي بىزنىڭكى ئەمەس ئىدى'
      ),
      (
        'The book on the table',
        'ئۈستەلدىكى كىتاب'
      ),
      (
        'I know the man who came yesterday',
        'تۈنۈگۈن كەلگەن ئادەمنى تونۇيمەن'
      ),
      (
        'The woman who helped me was my teacher',
        'ماڭا ياردەم بەرگەن ئايال ئوقۇتقۇچىم'
      ),
      (
        'Is the teacher reading a book?',
        'ئوقۇتقۇچى كىتاب ئوقۇۋاتامدۇ'
      ),
      (
        'Are the children playing in the garden?',
        'بالىلار باغدا ئويناۋاتامدۇ'
      ),
      (
        'We are not moving to Kashgar',
        'قەشقەرگە كۆچۈۋاتمايمىز'
      ),
      (
        'Was he late for work?',
        'ئۇ ئىشقا كېچىكتىمۇ'
      ),
      (
        'I am not proud of you',
        'سىزدىن پەخىرلەنمەيمەن'
      ),
      (
        'Is he like my father?',
        'ئۇ دادامغا ئوخشامدۇ'
      ),
      (
        'Is the lesson over?',
        'دەرس تۈگىدىمۇ'
      ),
      (
        'My name is not Joshua',
        'مېنىڭ ئىسمىم Joshua ئەمەس'
      ),
      (
        'It is not used to cut bread',
        'نان كېسىش ئۈچۈن ئىشلىتىلمەيدۇ'
      ),
      (
        'Is the table made of wood?',
        'ئۈستەل ياغاچتىن ياسالدىمۇ'
      ),
      (
        'Were you tired of the noise?',
        'شاۋقۇندىن ھېرىپ كەتتىڭىزمۇ'
      ),
      (
        'The mountain is not covered with snow',
        'تاغ قار بىلەن قاپلانمىغان'
      ),
      (
        'Was the train an hour late?',
        'پويىز بىر سائەت كېچىكتىمۇ'
      ),
      (
        'Are you against this plan?',
        'بۇ پىلانغا قارشى تۇرامسىز'
      ),
      (
        'I am not an English teacher',
        'مەن ئىنگلىز تىلى ئوقۇتقۇچىسى ئەمەسمەن'
      ),
      (
        'We are not out of bread',
        'نېنىمىز تۈگىمىدى'
      ),
      (
        'My car is not like yours',
        'ماشىنام سىزنىڭكىدەك ئەمەس'
      ),
      (
        'Is the boy boiling water?',
        'ئوغۇل سۇ قاينىتىۋاتامدۇ'
      ),
      (
        'Are these books yours?',
        'بۇ كىتابلار سىزنىڭكىمۇ'
      ),
      (
        'The water was not drunk',
        'سۇ ئىچىلمىدى'
      ),
      (
        "He didn't walk into the room",
        'ئۇ ئۆيگە كىرمىدى'
      ),
      (
        'Did she go up the stairs?',
        'ئۇ پەلەمپەيدىن چىقتىمۇ'
      ),
      (
        "I didn't catch the bus",
        'ئاپتوبۇسقا ئۈلگۈرمىدىم'
      ),
      (
        'Did the plane take off?',
        'ئايروپىلان ئۇچتىمۇ'
      ),
      (
        'Did you use to live in Turkey?',
        'تۈركىيەدە تۇراتتىڭىزمۇ'
      ),
      (
        "I didn't use to live in Turkey",
        'بۇرۇن تۈركىيەدە تۇرمىدىم'
      ),
      (
        "He didn't say he will come",
        'ئۇ كېلىدىغانلىقىنى ئېيتمىدى'
      ),
      (
        "I didn't do what you said",
        'سىز دېگەن نەرسىنى قىلمىدىم'
      ),
      (
        'Is my brother still learning English?',
        'ئاكام تېخى ئىنگلىزچە ئۆگىنىۋاتامدۇ'
      ),
      (
        'Is he your best friend?',
        'ئۇ ئەڭ ياخشى دوستىڭىزمۇ'
      ),
      (
        'He will walk into the room',
        'ئۇ ئۆيگە كىرىدۇ'
      ),
      (
        'I want to walk into the room',
        'ئۆيگە كىرگۈم بار'
      ),
      (
        "Don't walk into the room",
        'ئۆيگە كىرمەڭ'
      ),
      (
        'You can catch the bus',
        'ئاپتوبۇسقا ئۈلگۈرەلەيسىز'
      ),
      (
        'The plane is taking off',
        'ئايروپىلان ئۇچۇۋاتىدۇ'
      ),
      (
        'When will the plane take off?',
        'ئايروپىلان قاچان ئۇچىدۇ'
      ),
      (
        'He makes me eat bread',
        'ئۇ ماڭا ناننى يېگۈزىدۇ'
      ),
      (
        'Go up the stairs',
        'پەلەمپەيدىن چىقىڭ'
      ),
      (
        'My brother has my book',
        'ئاكامدا كىتابىم بار'
      ),
      (
        'My father had the key',
        'دادامدا ئاچقۇچ بار ئىدى'
      ),
      (
        'My father got a new job',
        'دادام يېڭى خىزمەت ئالدى'
      ),
      (
        'My son failed the exam',
        'ئوغلۇم ئىمتىھاندىن ئۆتمىدى'
      ),
      (
        'My mother will miss the bus',
        'ئانام ئاپتوبۇسقا ئۈلگۈرەلمەي قالىدۇ'
      ),
      (
        'The girl wants to go up the stairs',
        'قىزنىڭ پەلەمپەيدىن چىققۇسى بار'
      ),
      (
        'My son is late for school',
        'ئوغلۇم مەكتەپكە كېچىكتى'
      ),
      (
        'My brother was given a book',
        'ئاكامغا كىتاب بېرىلدى'
      ),
      (
        'My brother has long black hair',
        'ئاكامنىڭ ئۇزۇن قارا چېچى بار'
      ),
      (
        'You know my brother',
        'ئاكامنى تونۇيسىز'
      ),
      (
        'You know where he is',
        'ئۇنىڭ قەيەردە ئىكەنلىكىنى بىلىسىز'
      ),
      (
        'I know him very well',
        'ئۇنى بەك ياخشى تونۇيمەن'
      ),
      (
        'It is cold, you know',
        'سوغۇق جۇمۇ'
      ),
      (
        'I left a message',
        'ئۇچۇر قالدۇردۇم'
      ),
      (
        'I hit the nail',
        'مىخنى ئۇردۇم'
      ),
      (
        'I am not always late',
        'دائىم كېچىكمەيمەن'
      ),
      (
        'He works and studies',
        'ئۇ ئىشلەپ ئۆگىنىدۇ'
      ),
      (
        'When will it be ready?',
        'قاچان تەييار بولىدۇ'
      ),
      (
        'Where will your brother be tomorrow?',
        'ئاكىڭىز ئەتە قەيەردە بولىدۇ'
      ),
      (
        'Will you be at home tomorrow?',
        'ئەتە ئۆيدە بولامسىز'
      ),
      (
        'My brother must be sleeping',
        'ئاكام ئۇخلاۋاتقان بولسا كېرەك'
      ),
      (
        'I had my car repaired',
        'ماشىنامنى رېمونت قىلدۇردۇم'
      ),
      (
        'Something is wrong with my car',
        'ماشىنامدا چاتاق بار'
      ),
      (
        "I can't make it tomorrow",
        'ئەتە كېلەلمەيمەن'
      ),
      (
        "He didn't say a word",
        'ئۇ بىر سۆزمۇ دېمىدى'
      ),
      (
        "I don't know anyone here",
        'بۇ يەردە ھېچكىمنى تونۇمايمەن'
      ),
      (
        'I need someone to help me',
        'ماڭا ياردەم بېرىدىغان بىرى كېرەك'
      ),
      (
        "I'm sure he will help us",
        'ئۇنىڭ بىزگە ياردەم بېرىدىغىنى ئېنىق'
      ),
      (
        'She put the baby to bed',
        'ئۇ بوۋاقنى ئۇخلاتتى'
      ),
      (
        'We ran all the way home',
        'ئۆيگىچە يۈگۈردۇق'
      ),
      (
        'He stopped working last year',
        'ئۇ ئۆتكەن يىل ئىشلەشتىن توختىدى'
      ),
      (
        'My hair is getting long',
        'چېچىم ئۇزۇن بولۇۋاتىدۇ'
      ),
      (
        'The more I eat, the hungrier I get',
        'قانچە يېسەم، شۇنچە قورسىقىم ئاچىدۇ'
      ),
      (
        'The more you practice, the better you speak',
        'قانچە مەشق قىلسىڭىز، شۇنچە ياخشى سۆزلەيسىز'
      ),
      (
        'I work in a hospital as a nurse',
        'دوختۇرخانىدا سېسترا بولۇپ ئىشلەيمەن'
      ),
      (
        'She earns more money than her husband',
        'ئۇ ئېرىدىن كۆپ پۇل تاپىدۇ'
      ),
      (
        'The dog ran after the cat',
        'ئىت مۈشۈكنى قوغلىدى'
      ),
      (
        'The bird flew away',
        'قۇش ئۇچۇپ كەتتى'
      ),
      (
        'The sun rises in the east',
        'كۈن شەرقتىن چىقىدۇ'
      ),
      (
        'How many people live in this city?',
        'بۇ شەھەردە قانچە ئادەم تۇرىدۇ'
      ),
      (
        'Can you teach me how to dance?',
        'ماڭا ئۇسسۇل ئويناشنى ئۆگىتەلەمسىز'
      ),
      (
        'This is a present for you',
        'بۇ سىزگە سوۋغا'
      ),
      (
        'Do you have any brothers or sisters?',
        'ئاكا-ئۇكىڭىز ياكى ئاچا-سىڭلىڭىز بارمۇ'
      ),
      (
        'My eldest son is a student',
        'چوڭ ئوغلۇم ئوقۇغۇچى'
      ),
      (
        'The water is very cold here',
        'بۇ يەردە سۇ بەك سوغۇق'
      ),
      (
        'Call me if you come tomorrow',
        'ئەگەر ئەتە كەلسىڭىز، ماڭا تېلېفون قىلىڭ'
      ),
      (
        'If you know the answer, raise your hand',
        'ئەگەر جاۋابنى بىلسىڭىز، قولىڭىزنى كۆتۈرۈڭ'
      ),
      (
        'I am thinking of changing my job',
        'خىزمىتىمنى ئۆزگەرتىشنى ئويلاۋاتىمەن'
      ),
      (
        'We are thinking about moving to Urumqi',
        'ئۈرۈمچىگە كۆچۈشنى ئويلاۋاتىمىز'
      ),
      (
        'It was such a beautiful day',
        'شۇنداق گۈزەل كۈن ئىدى'
      ),
      (
        'It is such a nice house',
        'شۇنداق ئوبدان ئۆي'
      ),
      (
        'She sat down and began to cry',
        'ئۇ ئولتۇرۇپ يىغلاشقا باشلىدى'
      ),
      (
        'My sister sat down and began to cry',
        'ئاچام ئولتۇرۇپ يىغلاشقا باشلىدى'
      ),
      (
        'I started learning Uyghur last year',
        'ئۆتكەن يىل ئۇيغۇرچە ئۆگىنىشكە باشلىدىم'
      ),
      (
        "I don't mind waiting",
        'كۈتۈشكە قارشى ئەمەسمەن'
      ),
      (
        'Would you mind opening the window?',
        'دېرىزىنى ئاچالامسىز'
      ),
      (
        'I am interested in learning languages',
        'تىل ئۆگىنىشكە قىزىقىمەن'
      ),
      (
        'I managed to open it',
        'ئۇنى ئاچالىدىم'
      ),
      (
        'This book is easy to read',
        'بۇ كىتابنى ئوقۇش ئاسان'
      ),
      (
        'I need a pen to write with',
        'ماڭا يازىدىغان قەلەم كېرەك'
      ),
      (
        'I look forward to seeing you',
        'سىز بىلەن كۆرۈشۈشكە تەقەززا بولۇۋاتىمەن'
      ),
      (
        'Remember to call your mother',
        'ئانىڭىزغا تېلېفون قىلىشنى ئۇنتۇماڭ'
      ),
      (
        'It was him',
        'ئۇ ئىدى'
      ),
      (
        "It wasn't me",
        'مەن ئەمەس ئىدىم'
      ),
      (
        'May God protect you',
        'خۇدا سىزنى قوغدىسۇن'
      ),
      (
        'May you live long',
        'ئۇزۇن ياشاڭ'
      ),
      (
        'He is not as old as he looks',
        'ئۇ كۆرۈنگىنىدەك قېرى ئەمەس'
      ),
      (
        'It is not as easy as you think',
        'ئويلىغىنىڭىزدەك ئاسان ئەمەس'
      ),
      (
        'Which is better, tea or coffee?',
        'چاي بىلەن قەھۋەنىڭ قايسىسى ياخشىراق'
      ),
      (
        'Who is taller, you or your brother?',
        'سىز بىلەن ئاكىڭىزنىڭ قايسىسى ئېگىزرەك'
      ),
      (
        'It is the most important thing in my life',
        'ھاياتىمدىكى ئەڭ مۇھىم نەرسە'
      ),
      (
        "Don't eat too much",
        'بەك كۆپ يېمەڭ'
      ),
      (
        'He lives by himself',
        'ئۇ يالغۇز تۇرىدۇ'
      ),
      (
        'I lost five kilos',
        'بەش كىلو ئورۇقلىدىم'
      ),
      (
        'There was an earthquake in Hotan last night',
        'ئاخشام خوتەندە يەر تەۋرىدى'
      ),
      (
        'The shop opens at nine and closes at six',
        'دۇكان سائەت توققۇزدا ئېچىلىپ سائەت ئالتىدە يېپىلىدۇ'
      ),
      (
        'Good luck with your exam',
        'ئىمتىھانىڭىزغا ئۇتۇق تىلەيمەن'
      ),
      (
        'Are you following me?',
        'ماڭا ئەگىشىۋاتامسىز'
      ),
      (
        'Is he mocking me?',
        'ئۇ مېنى زاڭلىق قىلىۋاتامدۇ'
      ),
      (
        'Are they robbing the bank?',
        'ئۇلار بانكىنى بۇلاۋاتامدۇ'
      ),
      (
        'My hands are trembling',
        'قوللىرىم تىترەۋاتىدۇ'
      ),
      (
        'The stars are sparkling',
        'يۇلتۇزلار چاقناۋاتىدۇ'
      ),
      (
        'I hit him every day',
        'ھەر كۈنى ئۇنى ئۇرىمەن'
      ),
      (
        'The man who fixed it',
        'ئۇنى ئوڭشىغان ئادەم'
      ),
      (
        'The people who separated us',
        'بىزنى ئايرىغان ئادەملەر'
      ),
      (
        'He made me run',
        'ئۇ مېنى يۈگۈرتتى'
      ),
      (
        'He made the child run',
        'ئۇ بالىنى يۈگۈرتتى'
      ),
      (
        "Don't make me beg",
        'مېنى يالۋۇرتماڭ'
      ),
      (
        'He always thanks his mother',
        'ئۇ دائىم ئانىسىغا رەھمەت ئېيتىدۇ'
      ),
      ('The man who is tired', 'ھارغىن ئادەم'),
      ('Is this your wing?', 'بۇ قانىتىڭىزمۇ'),
      ('The river will be frozen', 'دەريا قاتىدۇ'),
      ('I saw his back', 'دۈمبىسىنى كۆردۈم'),
      ('He talked about his past', 'ئۇ ئۆتمۈشى ھەققىدە سۆزلىدى'),
      ('I forgot the past', 'ئۆتمۈشنى ئۇنتۇپ قالدىم'),
      ('He walked past the house', 'ئۇ ئۆيدىن ئۆتتى'),
      ('Two guards came', 'ئىككى قاراۋۇل كەلدى'),
      ('The past year was good', 'ئۆتكەن يىل ياخشى ئىدى'),
      (
        'I am allergic to milk',
        'سۈتكە ئاللېرگىيەم بار'
      ),
      (
        'Could you take a picture of us?',
        'بىزنى سۈرەتكە تارتالامسىز'
      ),
      (
        'After eating dinner, we watched TV',
        'كەچلىك تاماق يېگەندىن كېيىن، تېلېۋىزور كۆردۇق'
      ),
      (
        'After I ate dinner we watched TV',
        'مەن كەچلىك تاماق يېگەندىن كېيىن، تېلېۋىزور كۆردۇق'
      ),
      (
        'The more I read, the more I understand',
        'قانچە ئوقۇسام، شۇنچە چۈشىنىمەن'
      ),
      (
        'The person I love most',
        'مەن ئەڭ بەك ياخشى كۆرىدىغان ئادەم'
      ),
      (
        'What I like most is tea',
        'مەن ئەڭ بەك ياخشى كۆرىدىغان نەرسە چاي'
      ),
      (
        'I have to wake up early tomorrow',
        'ئەتە بالدۇر ئويغىنىشىم كېرەك'
      ),
      (
        'Evil is everywhere',
        'يامانلىق ھەممە يەردە'
      ),
      (
        'Both of them are right',
        'ئۇلارنىڭ ئىككىسى توغرا'
      ),
      (
        'He does not know who I am',
        'ئۇ مېنىڭ كىم ئىكەنلىكىمنى بىلمەيدۇ'
      ),
      (
        'I need a doctor who speaks English',
        'ماڭا ئىنگلىزچە سۆزلەيدىغان دوختۇر كېرەك'
      ),
      (
        'We need a driver who knows the city',
        'بىزگە شەھەرنى بىلىدىغان شوپۇر كېرەك'
      ),
      (
        'You like tea, right?',
        'چاينى ياخشى كۆرىسىز، شۇنداقمۇ'
      ),
      (
        'Please, close the window',
        'دېرىزىنى يېپىڭ'
      ),
      (
        'And my father works in a bank',
        'دادام بانكىدا ئىشلەيدۇ'
      ),
      (
        'My mom and dad came',
        'ئاتا-ئانام كەلدى'
      ),
      (
        '"She is afraid of dogs"',
        'ئۇ ئىتتىن قورقىدۇ'
      ),
      (
        'It is important not to give up',
        'ۋاز كەچمەسلىك مۇھىم'
      ),
      (
        'It is important not to smoke',
        'تاماكا چەكمەسلىك مۇھىم'
      ),
      (
        'Try not to forget it',
        'ئۇنى ئۇنتۇماسلىققا تىرىشىڭ'
      ),
      (
        'Nobody knows where he lives',
        'ھېچكىم ئۇنىڭ قەيەردە ياشايدىغانلىقىنى بىلمەيدۇ'
      ),
      (
        'Nobody knew where the old man came from',
        'ھېچكىم بوۋاينىڭ قەيەردىن كەلگەنلىكىنى بىلمىدى'
      ),
      (
        'Nobody ever saw him again',
        'ھېچكىم ئۇنى يەنە كۆرمىدى'
      ),
      (
        'Every morning I drink tea and eat bread',
        'ھەر كۈنى ئەتىگەندە چاي ئىچىپ نان يەيمەن'
      ),
      (
        'One day a poor man came to the palace and asked for bread',
        'بىر كۈنى پەقىر ئوردىغا كېلىپ نان سورىدى'
      ),
      (
        'I think that children should learn their mother tongue',
        'بالىلار ئانا تىلىنى ئۆگىنىشى كېرەك دەپ ئويلايمەن'
      ),
      (
        'Sometimes I make mistakes, but nobody laughs at me',
        'بەزى چاغلاردا خاتالىق ئۆتكۈزىمەن، لېكىن ھېچكىم ماڭا كۈلمەيدۇ'
      ),
      (
        'I can read books and talk with my friends',
        'كىتاب ئوقۇيالايمەن ۋە دوستلىرىم بىلەن گەپ قىلالايمەن'
      ),
      (
        'The grapes there are famous',
        'ئۇ يەردىكى ئۈزۈملەر مەشھۇر'
      ),
      (
        'In the evening we sat by the fire and my grandfather told us a story',
        'كەچقۇرۇن ئوتنىڭ يېنىغا ئولتۇردۇق، بوۋام بىزگە ھېكايە ئېيتتى'
      ),
      (
        'My name is Aynur and I am a student at the university',
        'مېنىڭ ئىسمىم ئاينۇر، مەن ئۇنىۋېرسىتېتتا ئوقۇغۇچى'
      ),
      (
        'I live with my parents and my younger brother',
        'ئاتا-ئانام ۋە ئۇكام بىلەن ياشايمەن'
      ),
      (
        'I will show you the old city and the big mosque',
        'سىزگە كونا شەھەرنى ۋە چوڭ مەسچىتنى كۆرسىتىمەن'
      ),
      (
        'After the rain stopped, the children went outside to play',
        'يامغۇر توختىغاندىن كېيىن، بالىلار ئوينىغىلى تالاغا چىقتى'
      ),
      (
        'The king had three daughters, and the youngest was the most beautiful',
        'پادىشاھنىڭ ئۈچ قىزى بار ئىدى، ئەڭ كىچىكى ئەڭ چىرايلىق ئىدى'
      ),
      (
        'The king gave him bread and a place to sleep',
        'پادىشاھ ئۇنىڭغا نان ۋە ئۇخلايدىغان ئورۇن بەردى'
      ),
      (
        'He went outside to smoke',
        'ئۇ تاماكا چەككىلى تالاغا چىقتى'
      ),
      (
        'I love my mother and my father',
        'ئانامنى ۋە دادامنى ياخشى كۆرىمەن'
      ),
      (
        'The older one is already taller than me',
        'چوڭى مەندىن ئاللىقاچان ئېگىز'
      ),
      (
        'The hotel was full, so we had to find another one',
        'مېھمانخانا لىق تولغان ئىدى، شۇڭا باشقا بىرىنى تېپىشىمىز كېرەك ئىدى'
      ),
      (
        'I bought a hat for my father and a scarf for my mother',
        'دادام ئۈچۈن بۆك، ئانام ئۈچۈن شارپا سېتىۋالدىم'
      ),
      (
        'There were so many people that we could not move',
        'شۇنچىلىك كۆپ ئادەم بار ئىدىكى، قوزغىيالمىدۇق'
      ),
      (
        'I finished just before the bell rang',
        'قوڭغۇراق جىرىڭلاشتىن سەل بۇرۇن، تۈگەتتىم'
      ),
      (
        'Please tell him that the meeting has been moved to Friday',
        'ئۇنىڭغا يىغىننىڭ جۈمەگە يۆتكەلگەنلىكىنى ئېيتىڭ'
      ),
      (
        'An old man was playing the dutar and singing',
        'بوۋاي دۇتار چېلىپ ناخشا ئېيتىۋاتاتتى'
      ),
      (
        'I want to go back there someday',
        'كۈنلەرنىڭ بىرىدە ئۇ يەرگە قايتقۇم بار'
      ),
      (
        'The teacher let me in and gave me a pen',
        'ئوقۇتقۇچى مېنى كىرگۈزۈپ ماڭا قەلەم بەردى'
      ),
      (
        'Fortunately, the driver found it and gave it back to me',
        'ھېلىمۇ ياخشى شوپۇر ئۇنى تېپىپ ماڭا قايتۇردى'
      ),
      (
        'She made tea and told me not to worry',
        'ئۇ چاي تەييارلىدى، ماڭا ئەنسىرىمەسلىكىمنى ئېيتتى'
      ),
      (
        'Open your mouth and say "ah"',
        'ئاغزىڭىزنى ئېچىپ «ئاھ» دەڭ'
      ),
      (
        'Did you sleep well last night?',
        'ئاخشام ياخشى ئۇخلىدىڭىزمۇ'
      ),
      (
        'Do not drink anything cold',
        'سوغۇق نەرسە ئىچمەڭ'
      ),
      (
        "If you don't feel better in two days, come back",
        'ئەگەر ئىككى كۈن ئىچىدە ياخشى بولۇپ قالمىسىڭىز، قايتىڭ'
      ),
      (
        'Fry the onions until they are golden',
        'پىيازلارنى سارغايغۇچە قورۇڭ'
      ),
      (
        'Add the meat and a little salt',
        'گۆشنى ۋە ئازراق تۇز قوشۇڭ'
      ),
      (
        'Those who are late will not be allowed to enter',
        'كېچىككەن ئادەم كىرەلمەيدۇ'
      ),
      (
        'You are not allowed to smoke here',
        'سىزنىڭ بۇ يەردە تاماكا چېكىشىڭىزگە رۇخسەت قىلىنمايدۇ'
      ),
      (
        'The fire was put out within an hour',
        'ئوت بىر سائەت ئىچىدە ئۆچۈرۈلدى'
      ),
      (
        'More than a thousand people came to the festival',
        'مىڭدىن ئارتۇق ئادەم بايرامغا كەلدى'
      ),
      (
        'The weather is expected to improve',
        'ھاۋا ياخشىلىنىدۇ دەپ كۈتۈلۈۋاتىدۇ'
      ),
      (
        'The road will be closed until the end of March',
        'يول مارتنىڭ ئاخىرىغا قەدەر يېپىلىدۇ'
      ),
      (
        'Who is responsible for this?',
        'بۇنىڭ ئۈچۈن كىم مەسئۇل'
      ),
      (
        'What would you do if you were me?',
        'ئورنۇمدا بولسىڭىز، نېمە قىلاتتىڭىز'
      ),
      (
        'It is the first time I have seen it',
        'تۇنجى قېتىم ئۇنى كۆردۈم'
      ),
      (
        'My friend is still a soldier',
        'دوستۇم تېخى ئەسكەر'
      ),
      (
        'Twelve is an even number',
        'ئون ئىككى جۈپ سان'
      ),
      (
        'I study at school',
        'مەكتەپتە ئوقۇيمەن'
      ),
      (
        'He left the office',
        'ئۇ ئىشخانىدىن كەتتى'
      ),
      (
        'He will come if you call him',
        'ئەگەر ئۇنىڭغا تېلېفون قىلسىڭىز، ئۇ كېلىدۇ'
      ),
      (
        'They came and she left',
        'ئۇلار كەلدى، ئۇ كەتتى'
      ),
      (
        'He came. She left.',
        'ئۇ كەلدى. ئۇ كەتتى.'
      ),
      (
        'Helen, this is my cousin',
        'ھېلېن، بۇ نەۋرە ئاكام'
      ),
      (
        'Tamika, come here',
        'Tamika، بۇياققا كېلىڭ'
      ),
      (
        'I live in Tulsa',
        'Tulsaدا تۇرىمەن'
      ),
      (
        'I gave Tamika a book',
        'Tamikaغا كىتاب بەردىم'
      ),
      (
        'The train to Tulsa is late',
        'Tulsaغا بارىدىغان پويىز كېچىكتى'
      ),
      (
        'He is stubborn',
        'ئۇ جاھىل'
      ),
      (
        'Is he a doctor?',
        'ئۇ دوختۇرمۇ'
      ),
      (
        'How many children does she have?',
        'ئۇنىڭ قانچە بالىسى بار'
      ),
      (
        'Does he still have a car?',
        'ئۇنىڭ تېخى ماشىنىسى بارمۇ'
      ),
      (
        'I need help badly',
        'ماڭا جىددىي ياردەم كېرەك'
      ),
      (
        "I don't have as many friends as you",
        'سىزدەك كۆپ دوستۇم يوق'
      ),
      (
        'There is only one day left',
        'بىرلا كۈن قالدى'
      ),
      (
        'How long are you staying?',
        'قانچە ئۇزۇن تۇرىسىز'
      ),
      (
        'What would you do if you had a lot of money?',
        'ئەگەر نۇرغۇن پۇلىڭىز بولسا، نېمە قىلاتتىڭىز'
      ),
      (
        'I wonder where he lives',
        'ئۇ قەيەردە ياشايدىكىن'
      ),
      (
        'I do not know what he is doing',
        'ئۇنىڭ نېمە قىلىۋاتقانلىقىنى بىلمەيمەن'
      ),
      (
        'I need a bigger bag',
        'ماڭا چوڭراق خالتا كېرەك'
      ),
      (
        'He did not come to work',
        'ئۇ ئىشقا كەلمىدى'
      ),
      (
        'He called me yesterday',
        'ئۇ تۈنۈگۈن ماڭا تېلېفون قىلدى'
      ),
      (
        'I would rather walk than take the bus',
        'ئاپتوبۇسقا چىقىشتىن كۆرە يۈرسەم ياخشى بولاتتى'
      ),
      (
        'Who is the oldest in your family?',
        'ئائىلىڭىزدە ئەڭ چوڭ كىم'
      ),
      (
        'Who is the best student in your class?',
        'سىنىپىڭىزدا ئەڭ ياخشى ئوقۇغۇچى كىم'
      ),
      (
        'I am bored with this game',
        'بۇ ئويۇندىن ئىچىم پۇشتى'
      ),
      (
        'Can you help me with my homework?',
        'تاپشۇرۇقۇمدا ياردەم قىلالامسىز'
      ),
      (
        'She broke her arm last week',
        'ئۇنىڭ ئۆتكەن ھەپتە قولى سۇندى'
      ),
      (
        'He has a headache',
        'ئۇنىڭ بېشى ئاغرىيدۇ'
      ),
      (
        'How about a cup of tea?',
        'بىر پىيالە چاي قانداق'
      ),
      (
        'How about going to the cinema tonight?',
        'كىنوخانىغا بۈگۈن ئاخشام بارساق قانداق'
      ),
      (
        'He speaks as if he knew everything',
        'ئۇ ھەممىنى بىلىدىغاندەك سۆزلەيدۇ'
      ),
      (
        'He spends money as if he were rich',
        'ئۇ بايدەك پۇل خەجلەيدۇ'
      ),
      (
        'The city is much bigger than I thought',
        'شەھەر ئويلىغىنىمدىن خېلى چوڭ'
      ),
      (
        'It is about five kilometres',
        'تەخمىنەن بەش كىلومېتىر'
      ),
      (
        'As I said, I am busy',
        'دېگىنىمدەك ئالدىراشمەن'
      ),
      (
        'I have never been abroad',
        'چەتئەلگە بېرىپ باقمىغانمەن'
      ),
      (
        'I like tea and coffee',
        'چاي ۋە قەھۋەنى ياخشى كۆرىمەن'
      ),
      (
        'I love Japanese food',
        'ياپون تاماقنى ياخشى كۆرىمەن'
      ),
      (
        'I want to know where she went',
        'ئۇنىڭ قەيەرگە بارغانلىقىنى بىلگۈم بار'
      ),
      (
        'Since it was late, we took a taxi',
        'تاكسىغا مىندۇق، چۈنكى كەچ ئىدى'
      ),
      (
        'She was so happy that she cried',
        'ئۇ شۇنچىلىك خۇشال ئىدىكى، يىغلىدى'
      ),
      (
        'It has been three years since we met',
        'بىز كۆرۈشكىلى ئۈچ يىل بولدى'
      ),
      (
        'Suddenly the lights went out',
        'تۇيۇقسىز چىراغ ئۆچۈپ قالدى'
      ),
      (
        'He worked hard so that his children could go to school',
        'ئۇ بالىلىرى مەكتەپكە بارالىشى ئۈچۈن جاپالىق ئىشلىدى'
      ),
      (
        'By the time we arrived, the film had started',
        'بىز يېتىپ كەلگۈچە، فىلىم باشلاندى'
      ),
      (
        'The letter written by him arrived today',
        'ئۇ يازغان خەت بۈگۈن يېتىپ كەلدى'
      ),
      (
        'The children got presents',
        'بالىلار سوۋغا ئالدى'
      ),
      (
        'I will go alone',
        'يالغۇز بارىمەن'
      ),
      (
        'I must go now',
        'ھازىر كېتىشىم كېرەك'
      ),
      (
        'The train has gone',
        'پويىز كەتتى'
      ),
      (
        'Where has my bag gone?',
        'خالتام قەيەرگە كەتتى'
      ),
      (
        'Time goes quickly',
        'ۋاقىت تېز ئۆتىدۇ'
      ),
      (
        'The car goes fast',
        'ماشىنا تېز يۈرىدۇ'
      ),
      (
        'I went, but he did not',
        'باردىم، لېكىن ئۇ بارمىدى'
      ),
      (
        'He ate the bread, but I did not',
        'ئۇ ناننى يېدى، لېكىن مەن يېمىدىم'
      ),
      (
        'She did not go because her boyfriend did not',
        'ئۇ بارمىدى، چۈنكى ئوغۇل دوستى بارمىدى'
      ),
      (
        'I stayed because he has no money',
        'تۇردۇم، چۈنكى ئۇنىڭ پۇلى يوق'
      ),
      (
        'I have a car but he does not',
        'ماشىنام بار، لېكىن ئۇنىڭ يوق'
      ),
      (
        'I want to eat bread',
        'نان يېگۈم بار'
      ),
      (
        'He wants to buy a car',
        'ئۇنىڭ ماشىنا سېتىۋالغۇسى بار'
      ),
      (
        'They did not want to go',
        'ئۇلارنىڭ بارغۇسى يوق ئىدى'
      ),
      (
        'My son wants to play football',
        'ئوغلۇمنىڭ پۇتبول ئوينىغۇسى بار'
      ),
      (
        'Where do you want to go?',
        'قەيەرگە بارغۇڭىز بار'
      ),
      (
        'Who wants to go?',
        'كىمنىڭ بارغۇسى بار'
      ),
      (
        'She wants to be a teacher',
        'ئۇ ئوقۇتقۇچى بولماقچى'
      ),
      (
        'I want to sleep but he wants to eat',
        'ئۇخلىغۇم بار، لېكىن ئۇنىڭ يېگۈسى بار'
      ),
      (
        'My friend and I want to go',
        'دوستۇم بىلەن مېنىڭ بارغۇمىز بار'
      ),
      (
        'I want to go and he wants to stay',
        'مېنىڭ بارغۇم بار، ئۇنىڭ تۇرغۇسى بار'
      ),
      (
        'She has beautiful eyes',
        'ئۇنىڭ چىرايلىق كۆزى بار'
      ),
      (
        'Kashgar is a beautiful city',
        'قەشقەر گۈزەل شەھەر'
      ),
      (
        'I often go there',
        'دائىم ئۇ يەرگە بارىمەن'
      ),
      (
        'He likes helping others',
        'ئۇ باشقىلارغا ياردەم بېرىشنى ياخشى كۆرىدۇ'
      ),
      (
        'I live in France',
        'فرانسىيەدە تۇرىمەن'
      ),
      (
        'His salary is high',
        'مائاشى يۇقىرى'
      ),
      (
        'Who is that person?',
        'ئۇ ئادەم كىم'
      ),
      (
        'My boyfriend is tall',
        'ئوغۇل دوستۇم ئېگىز'
      ),
      (
        'He is smarter than her',
        'ئۇ ئۇنىڭدىن ئەقىللىق'
      ),
      (
        'My sister is younger than me',
        'سىڭلىم مەندىن كىچىك'
      ),
      (
        'This restaurant has pilaf',
        'بۇ ئاشخانىدا پولۇ بار'
      ),
      (
        'The shop has no bread',
        'دۇكاندا نان يوق'
      ),
      (
        'I bought a sheep at the market',
        'بازاردىن قوي سېتىۋالدىم'
      ),
      (
        'I heard it on the radio',
        'ئۇنى رادىئودىن ئاڭلىدىم'
      ),
      (
        'Father bought me a book',
        'دادام ماڭا كىتاب سېتىۋالدى'
      ),
      (
        'Tom told Mary not to be late',
        'توم مارىيەگە كېچىكمەسلىكىنى ئېيتتى'
      ),
      (
        'He showed Mary his house',
        'ئۇ مارىيەگە ئۆيىنى كۆرسەتتى'
      ),
      (
        'I saw it with my own eyes',
        'ئۇنى ئۆز كۆزۈم بىلەن كۆردۈم'
      ),
      (
        'He talked to me',
        'ئۇ مەن بىلەن گەپ قىلدى'
      ),
      (
        'He never gave money to anybody',
        'ئۇ ھەرگىز ھېچكىمگە پۇل بەرمىدى'
      ),
      (
        'My brother can swim too',
        'ئاكاممۇ ئۈزەلەيدۇ'
      ),
      (
        'I can also swim',
        'مەنمۇ ئۈزەلەيمەن'
      ),
      (
        'You should go too',
        'سىزمۇ بېرىشىڭىز كېرەك'
      ),
      (
        'There is also water in the city',
        'شەھەردە سۇمۇ بار'
      ),
      (
        'My mother also knows him',
        'ئاناممۇ ئۇنى تونۇيدۇ'
      ),
      (
        'This book is also good',
        'بۇ كىتابمۇ ياخشى'
      ),
      (
        'He is a doctor as well',
        'ئۇمۇ دوختۇر'
      ),
      (
        'I am a teacher too',
        'مەنمۇ ئوقۇتقۇچى'
      ),
      (
        'I do not need money now',
        'ھازىر ماڭا پۇل كېرەك ئەمەس'
      ),
      (
        'But now I live in Tokyo',
        'لېكىن ھازىر توكيودا تۇرىمەن'
      ),
      (
        'For example, I am a teacher',
        'مەسىلەن، مەن ئوقۇتقۇچى'
      ),
      (
        "He is Tom's brother",
        'ئۇ تومنىڭ ئاكىسى'
      ),
      (
        'This is a Chinese book',
        'بۇ خەنزۇچە كىتاب'
      ),
      (
        'She is a bus driver',
        'ئۇ ئاپتوبۇس شوپۇرى'
      ),
      (
        'I bought 1,500 books',
        'مىڭ بەش يۈز كىتاب سېتىۋالدىم'
      ),
      (
        'My brother has two thousand books',
        'ئاكامنىڭ ئىككى مىڭ كىتابى بار'
      ),
      (
        'It looks like my brother came',
        'قارىغاندا ئاكام كەلدى'
      ),
      (
        'It seems it will rain tomorrow',
        'قارىغاندا ئەتە يامغۇر ياغىدۇ'
      ),
      (
        'I think Tom is still at home',
        'توم تېخى ئۆيدە دەپ ئويلايمەن'
      ),
      (
        'I like both tea and coffee',
        'چاي ۋە قەھۋەنى ياخشى كۆرىمەن'
      ),
      (
        'There are only books on the shelf',
        'تەكچىدە پەقەت كىتابلار بار'
      ),
      (
        'There is one apple on the desk',
        'ئۈستەلدە بىر ئالما بار'
      ),
      (
        'He chatted with me while drinking his tea',
        'ئۇ چېيىنى ئىچىۋاتقاندا مەن بىلەن پاراڭلاشتى'
      ),
      (
        'In any case, he is your brother',
        'قانداقلا بولمىسۇن، ئۇ ئاكىڭىز'
      ),
      (
        'To be honest, I do not know',
        'راستىنى ئېيتسام، بىلمەيمەن'
      ),
      (
        'After all, he is my father',
        'نېمىلا دېگەنبىلەن، ئۇ دادام'
      ),
      (
        'This letter is for my mother',
        'بۇ خەت ئانام ئۈچۈن'
      ),
      (
        'Is it a cat or a dog?',
        'مۈشۈكمۇ ياكى ئىتمۇ'
      ),
      (
        'Is your child a boy or a girl?',
        'بالىڭىز ئوغۇلمۇ ياكى قىزمۇ'
      ),
      (
        'He speaks Uyghur and English',
        'ئۇ ئۇيغۇرچە ۋە ئىنگلىزچە سۆزلەيدۇ'
      ),
      (
        'I can speak English and Uyghur',
        'ئىنگلىزچە ۋە ئۇيغۇرچە سۆزلىيەلەيمەن'
      ),
      (
        'She is at home resting',
        'ئۇ ئۆيدە ئارام ئېلىۋاتىدۇ'
      ),
      (
        'I bought a red apple and a green apple',
        'قىزىل ۋە يېشىل ئالما سېتىۋالدىم'
      ),
      (
        "I don't know what to do",
        'نېمە قىلىشنى بىلمەيمەن'
      ),
      (
        'I have the right to speak',
        'سۆزلەيدىغان ھوقۇقۇم بار'
      ),
      (
        'I have time to help you',
        'سىزگە ياردەم بېرىدىغان ۋاقتىم بار'
      ),
      (
        'I know why she is angry',
        'ئۇنىڭ نېمىشقا خاپا ئىكەنلىكىنى بىلىمەن'
      ),
      (
        "I don't know how big it is",
        'ئۇنىڭ قانچىلىك چوڭ ئىكەنلىكىنى بىلمەيمەن'
      ),
      (
        'Do you know how old she is?',
        'ئۇنىڭ نەچچە ياشتا ئىكەنلىكىنى بىلەمسىز'
      ),
      (
        'He must be tired',
        'ئۇ ھېرىپ كەتكەن بولسا كېرەك'
      ),
      (
        'My brother may be at home',
        'ئاكام ئۆيدە بولۇشى مۇمكىن'
      ),
      (
        'Tom must be sleeping',
        'توم ئۇخلاۋاتقان بولسا كېرەك'
      ),
      (
        'How beautiful this city is!',
        'بۇ شەھەر نېمىدېگەن گۈزەل'
      ),
      (
        'Learning a language is not easy',
        'تىل ئۆگىنىش ئاسان ئەمەس'
      ),
      (
        'Smoking is bad for your health',
        'تاماكا چېكىش سالامەتلىككە زىيانلىق'
      ),
      (
        'Swimming is fun',
        'سۇ ئۈزۈش قىزىق'
      ),
      (
        'Who did you give it to?',
        'ئۇنى كىمگە بەردىڭىز'
      ),
      (
        'All of us went to the city',
        'ھەممىمىز شەھەرگە باردۇق'
      ),
      (
        'We all went to the city',
        'ھەممىمىز شەھەرگە باردۇق'
      ),
      (
        'None of us came',
        'ھېچقايسىمىز كەلمىدۇق'
      ),
      (
        'None of us knows him',
        'ھېچقايسىمىز ئۇنى تونۇمايمىز'
      ),
      (
        'Some of us went home',
        'بەزىلىرىمىز ئۆيگە قايتتۇق'
      ),
      (
        'Most of us like music',
        'كۆپچىلىكىمىز مۇزىكىنى ياخشى كۆرىمىز'
      ),
      (
        'It snows a lot here.',
        'بۇ يەردە قار كۆپ ياغىدۇ'
      ),
      (
        'I worked a lot yesterday',
        'تۈنۈگۈن كۆپ ئىشلىدىم'
      ),
      (
        'The girl standing near the door is my friend',
        'ئىشىكنىڭ يېنىدا تۇرغان قىز دوستۇم'
      ),
      (
        'He sleeps very little',
        'ئۇ بەك ئاز ئۇخلايدۇ'
      ),
      (
        'I know very little about him',
        'ئۇنىڭ ھەققىدە بەك ئاز بىلىمەن'
      ),
      (
        'He always comes late to school.',
        'ئۇ دائىم مەكتەپكە كەچ كېلىدۇ'
      ),
      (
        'He drives very fast in the city',
        'ئۇ شەھەردە بەك تېز ھەيدەيدۇ'
      ),
      (
        'She sings well at school',
        'ئۇ مەكتەپتە ياخشى ناخشا ئېيتىدۇ'
      ),
      (
        'They live happily in Kashgar',
        'ئۇلار قەشقەردە خۇشال تۇرىدۇ'
      ),
      (
        'Every child needs love',
        'ھەر بالىغا مۇھەببەت كېرەك'
      ),
      (
        'Two of us went',
        'ئىككىمىز باردۇق'
      ),
      (
        'The man standing there is my father',
        'شۇ ئورۇندا تۇرغان ئادەم دادام'
      ),
      (
        'The girl standing there is my friend',
        'شۇ ئورۇندا تۇرغان قىز دوستۇم'
      ),
      (
        'I think he is a teacher',
        'ئۇ ئوقۇتقۇچى دەپ ئويلايمەن'
      ),
      (
        'I hope they come tomorrow',
        'ئۇلار ئەتە كېلىدۇ دەپ ئۈمىد قىلىمەن'
      ),
      (
        'It often rains here',
        'بۇ يەردە دائىم يامغۇر ياغىدۇ'
      ),
      (
        'It never snows here',
        'بۇ يەردە ھەرگىز قار ياغمايدۇ'
      ),
      (
        'Can I use your phone?',
        'تېلېفونىڭىزنى ئىشلەتسەم بولامدۇ'
      ),
      (
        'Can I sit here?',
        'بۇ يەرگە ئولتۇرسام بولامدۇ'
      ),
      (
        'He said that he was ill',
        'ئۇ ئۆزىنىڭ كېسەل ئىكەنلىكىنى ئېيتتى'
      ),
      (
        'I told him I was tired',
        'ئۇنىڭغا ئۆزۈمنىڭ ھېرىپ كەتكەنلىكىمنى ئېيتتىم'
      ),
      (
        'He is as old as me',
        'ئۇ مەن بىلەن تەڭتۇش'
      ),
      (
        'I am as old as your brother',
        'ئاكىڭىز بىلەن تەڭتۇشمەن'
      ),
      (
        'He used the box as a chair',
        'ئۇ قۇتىنى ئورۇندۇق قىلىپ ئىشلەتتى'
      ),
      ('I might not be able to come', 'بەلكىم كېلەلمەيمەن'),
      ('we will be unable to go tomorrow', 'ئەتە بارالمايمىز'),
      ('I might be able to help you', 'بەلكىم سىزگە ياردەم بېرەلەيمەن'),
      ('I went to the grocery store', 'ئوزۇق-تۈلۈك دۇكىنىغا باردىم'),
      ('where is the bookstore', 'كىتاب دۇكىنى قەيەردە'),
      ('I appreciate your help', 'ياردىمىڭىزنى قەدىرلەيمەن'),
      ('the news surprised my mother', 'خەۋەر ئانامنى ھەيران قالدۇردى'),
      ('I ordered tea', 'چاي بۇيرۇتتۇم'),
      ('she comforted her son', 'ئۇ ئوغلىغا تەسەللى بەردى'),
      ('he ignored my advice', 'ئۇ مەسلىھەتىمگە سەل قارىدى'),
      ('who discovered America', 'ئامېرىكىنى كىم كەشپ قىلدى'),
      ("let's hear the story", 'ھېكايىنى ئاڭلايلى'),
      ('he interrupted me', 'ئۇ سۆزۈمنى بۆلدى'),
      ('you interrupted us', 'سۆزىمىزنى بۆلدىڭىز'),
      ('stop interrupting me', 'سۆزۈمنى بۆلمەڭ'),
      ('he is growing rice', 'ئۇ گۈرۈچ تېرىۋاتىدۇ'),
      ('you are hurting me', 'مېنى زەخىملەندۈرۈۋاتىسىز'),
      ('he typed a letter', 'ئۇ خەت باستى'),
      ('the bus is too slow', 'ئاپتوبۇس بەك ئاستا'),
      ('he runs too slowly', 'ئۇ بەك ئاستا يۈگۈرىدۇ'),
      ('she looks very sick', 'ئۇ بەك كېسەل كۆرۈنىدۇ'),
      ('I live in a white house', 'ئاق ئۆيدە تۇرىمەن'),
      ('I know the right answer', 'توغرا جاۋابنى بىلىمەن'),
      ('is your father patient', 'دادىڭىز تاقەتلىكمۇ'),
      ('my father became old', 'دادام قېرىدى'),
      ('the room became quiet', 'ئۆي جىمىدى'),
      ('he sings like a bird', 'ئۇ قۇشتەك ناخشا ئېيتىدۇ'),
      ('I want to sing like my sister', 'ئاچامدەك ناخشا ئېيتقۇم بار'),
      ('he speaks English like my teacher', 'ئۇ ئىنگلىزچە ئوقۇتقۇچىمدەك سۆزلەيدۇ'),
      ('my brother runs like the wind', 'ئاكام شامالدەك يۈگۈرىدۇ'),
      (
        "we can not live without my father's help",
        'دادامنىڭ ياردىمىسىز ياشىيالمايمىز'
      ),
      ('he is passing the salt', 'ئۇ تۇزنى بېرىۋاتىدۇ'),
      ('children like milk', 'بالىلار سۈتنى ياخشى كۆرىدۇ'),
      ('people are good', 'ئادەملەر ياخشى'),
      ('where do birds sleep', 'قۇشلار قەيەردە ئۇخلايدۇ'),
      ('flowers bloom in spring', 'گۈللەر باھاردا ئېچىلىدۇ'),
      ('students must study', 'ئوقۇغۇچىلار ئۆگىنىشى كېرەك'),
      ('wild animals live in the forest', 'ياۋايى ھايۋانلار ئورماندا ياشايدۇ'),
      ('are dogs animals', 'ئىتلار ھايۋانلارمۇ'),
      (
        'wherever you go I will go with you',
        'قەيەرگە بارسىڭىزمۇ، سىز بىلەن بارىمەن'
      ),
      ('whoever comes do not open the door', 'كىم كەلسىمۇ، ئىشىكنى ئاچماڭ'),
      (
        'he studied hard to pass the test',
        'ئۇ سىناقتىن ئۆتۈش ئۈچۈن تىرىشىپ ئۆگەندى'
      ),
      (
        'when my father came home we ate dinner',
        'دادام ئۆيگە كەلگەندە، كەچلىك تاماق يېدۇق'
      ),
      ('since you are sick stay home', 'كېسەلسىز، شۇڭا ئۆيدە تۇرۇڭ'),
      (
        'since it is raining we will stay home',
        'يامغۇر يېغىۋاتىدۇ، شۇڭا ئۆيدە تۇرىمىز'
      ),
      ('I have not seen him since he left', 'ئۇ كەتكەندىن بېرى ئۇنى كۆرمىدىم'),
      ('I am glad that you came', 'سىزنىڭ كەلگىنىڭىزدىن خۇشالمەن'),
      ('I know that he is a doctor', 'ئۇنىڭ دوختۇر ئىكەنلىكىنى بىلىمەن'),
      ('although he is old he is strong', 'گەرچە قېرى بولسىمۇ، كۈچلۈك'),
      (
        'every time he comes he brings bread',
        'ھەر قېتىم ئۇ كەلگەندە، نان ئەكېلىدۇ'
      ),
      (
        'he acts as if he knows everything',
        'ئۇ ھەممىنى بىلىدىغاندەك ھەرىكەت قىلىدۇ'
      ),
      ('I would like to reserve a room', 'ئۆي زاكاز قىلغۇم بار'),
      ('can I leave a message', 'ئۇچۇر قالدۇرسام بولامدۇ'),
      ('leave the bag here', 'خالتىنى بۇ يەردە قالدۇرۇڭ'),
      ('he left the house', 'ئۇ ئۆيدىن كەتتى'),
      ('who is calling please', 'كىم تېلېفون قىلىۋاتىدۇ'),
      ('is there a pharmacy nearby', 'يېقىن ئەتراپتا دورىخانا بارمۇ'),
      ('the mountain is covered with snow', 'تاغ قار بىلەن قاپلانغان'),
      ('she has long black hair', 'ئۇنىڭ ئۇزۇن قارا چېچى بار'),
      ('I had a strange dream last night', 'ئاخشام غەلىتە چۈش كۆردۈم'),
      ('the wind blew all night', 'شامال كېچىلەپ چىقتى'),
      ('my favorite food is noodles', 'ئامراق تامىقىم لەڭمەن'),
      ('she refused to help', 'ئۇ ياردەم بېرىشنى رەت قىلدى'),
      ('she works as a nurse', 'ئۇ سېسترا بولۇپ ئىشلەيدۇ'),
      ('I work as a cook', 'ئاشپەز بولۇپ ئىشلەيمەن'),
      ('there is no milk left', 'سۈت قالمىدى'),
      ('he carried the bag upstairs', 'ئۇ خالتىنى ئۈستۈنكى قەۋەتكە ئاپاردى'),
      ('in my opinion this is wrong', 'مېنىڭچە بۇ خاتا'),
      ('the light is not working', 'چىراغ ئىشلەۋاتمايدۇ'),
      ('how did you get here', 'بۇ يەرگە قانداق كەلدىڭىز'),
      ('he can neither read nor write', 'ئۇ ئوقۇيالمايدۇ، يازالمايدۇ'),
      ('he rarely speaks', 'ئۇ ئاندا-ساندا سۆزلەيدۇ'),
      ('only you can help me', 'پەقەت سىز ماڭا ياردەم بېرەلەيسىز'),
      ('I also want to go', 'مېنىڭمۇ بارغۇم بار'),
      ('we also have a car', 'بىزنىڭمۇ ماشىنىمىز بار'),
      ('the camel is drinking water', 'تۆگە سۇ ئىچىۋاتىدۇ'),
      ('there was an earthquake yesterday', 'تۈنۈگۈن يەر تەۋرىدى'),
      (
        'birds can fly but dogs cannot',
        'قۇشلار ئۇچالايدۇ، لېكىن ئىتلار ئۇچالمايدۇ'
      ),
      ('I can swim but he cannot', 'ئۈزەلەيمەن، لېكىن ئۇ ئۈزەلمەيدۇ'),
      ('the moon goes around the earth', 'ئاي يەرنىڭ ئەتراپىدا ئايلىنىدۇ'),
      ('he came out from under the table', 'ئۇ ئۈستەلنىڭ ئاستىدىن چىقتى'),
      ('men and women came', 'ئەر-ئايال كەلدى'),
      ('the boys and girls are playing', 'ئوغۇل-قىز ئويناۋاتىدۇ'),
      ('he did it without my help', 'ئۇ ياردىمىمسىز قىلدى'),
      ('they were forced to sell the house', 'ئۇلار ئۆينى سېتىشى كېرەك ئىدى'),
      ('he came down the mountain', 'ئۇ تاغدىن چۈشتى'),
      ('she went up the stairs', 'ئۇ پەلەمپەيدىن چىقتى'),
      ('the price of oil is high', 'ياغنىڭ باھاسى قىممەت'),
      ('she looks as if she is sick', 'ئۇ كېسەل كۆرۈنىدۇ'),
      ('the train came on time', 'پويىز ۋاقتىدا كەلدى'),
      ('lock the door', 'ئىشىكنى قۇلۇپلاڭ'),
      (
        'I do not know if he will come',
        'ئۇنىڭ كېلىدىغان-كەلمەيدىغانلىقىنى بىلمەيمەن'
      ),
      (
        'he asked me if I was coming',
        'ئۇ مەندىن مېنىڭ كېلىۋاتقان-كېلىۋاتمىغانلىقىمنى سورىدى'
      ),
      (
        'do you know if he is here',
        'ئۇنىڭ بۇ يەردە ئىكەن-ئەمەسلىكىنى بىلەمسىز'
      ),
      (
        'tell him that I am not here',
        'ئۇنىڭغا مېنىڭ بۇ يەردە ئەمەسلىكىمنى ئېيتىڭ'
      ),
      (
        'ask him what time it is',
        'ئۇنىڭدىن سائەت قانچە بولغانلىقىنى سوراڭ'
      ),
      (
        'open the door and then sit down',
        'ئىشىكنى ئېچىڭ، ئاندىن ئولتۇرۇڭ'
      ),
      ('it seems that he is sick', 'كېسەل كۆرۈنىدۇ'),
      ('my brother seems sick', 'ئاكام كېسەل كۆرۈنىدۇ'),
      ('it seems that he is a doctor', 'قارىغاندا ئۇ دوختۇر'),
      ('he made me go home', 'ئۇ مېنى ئۆيگە قايتىشقا زورلىدى'),
      ('my mother ate and then left', 'ئانام يېدى، ئاندىن كەتتى'),
      ('my brother then went home', 'ئاندىن ئاكام ئۆيگە قايتتى'),
      ('I am sure that she is here', 'ئۇنىڭ بۇ يەردە ئىكەنلىكى ئېنىق'),
      ('I am sure he will come', 'ئۇنىڭ كېلىدىغىنى ئېنىق'),
      ('are you sure that he came', 'ئۇنىڭ كەلگىنى ئېنىقمۇ'),
      ('I am afraid that he is sick', 'ئۇنىڭ كېسەل ئىكەنلىكىدىن قورقىمەن'),
      ('I am afraid he left', 'ئۇنىڭ كەتكىنىدىن قورقىمەن'),
      ('I doubt that he will come', 'ئۇنىڭ كېلىدىغىنىدىن گۇمانلىنىمەن'),
      ('I am glad you came', 'سىزنىڭ كەلگىنىڭىزدىن خۇشالمەن'),
      ('I am glad that she is here', 'ئۇنىڭ بۇ يەردە ئىكەنلىكىدىن خۇشالمەن'),
      (
        'I am glad that my mother is here',
        'ئانامنىڭ بۇ يەردە ئىكەنلىكىدىن خۇشالمەن'
      ),
      (
        'I know that my mother is here',
        'ئانامنىڭ بۇ يەردە ئىكەنلىكىنى بىلىمەن'
      ),
      ('it is important for him to work', 'ئىشلىشى مۇھىم'),
      ('it is good that she is here', 'ئۇنىڭ بۇ يەردە ئىكەنلىكى ياخشى'),
      ('he happened to come', 'ئۇ تاسادىپەن كەلدى'),
      ('I happened to see him', 'تاسادىپەن ئۇنى كۆردۈم'),
      ('I agreed to go', 'بېرىشقا قوشۇلدۇم'),
      ('it is good that he came', 'ئۇنىڭ كەلگىنى ياخشى'),
      ('it is strange that he did not come', 'ئۇنىڭ كەلمىگىنى غەلىتە'),
      ('it is important for you to come', 'كېلىشىڭىز مۇھىم'),
      ('he made me eat bread', 'ئۇ ماڭا ناننى يېگۈزدى'),
      (
        'it is good that my brother bought a car',
        'ئاكامنىڭ ماشىنا سېتىۋالغىنى ياخشى'
      ),
      ('my mother finally ate bread', 'ئانام ئاخىر نان يېدى'),
      ('he suddenly left', 'ئۇ تۇيۇقسىز كەتتى'),
      ('he always came', 'ئۇ دائىم كەلدى'),
      ('he will probably come', 'ئۇ ئېھتىمال كېلىدۇ'),
      ('he ate and then left', 'ئۇ يېدى، ئاندىن كەتتى'),
      ('he slowly opened the door', 'ئۇ ئاستا ئىشىكنى ئاچتى'),
      ('he carefully read the letter', 'ئۇ دىققەت بىلەن خەتنى ئوقۇدى'),
      ('he has finally come', 'ئۇ ئاخىر كەلدى'),
      ('then he left', 'ئاندىن كەتتى'),
      ('he got angry for no reason', 'ئۇ بىكاردىن-بىكار ئاچچىقلىدى'),
      ('no doubt he will come', 'شۈبھىسىز كېلىدۇ'),
      ('he came home with no money', 'ئۇ پۇلسىز ئۆيگە كەلدى'),
      ('he only eats bread', 'ئۇ پەقەت نان يەيدۇ'),
      ('nobody but him came', 'ئۇنىڭدىن باشقا ھېچكىم كەلمىدى'),
      ('everyone except him came', 'ئۇنىڭدىن باشقا ھەممە كەلدى'),
      ('I finished it in no time', 'ئۇنى تېز تۈگەتتىم'),
      ('no matter what happens I will come', 'نېمىلا بولسۇن كېلىمەن'),
      ('it started raining', 'يامغۇر يېغىشقا باشلىدى'),
      (
        'as soon as he arrived it started to rain',
        'ئۇ يېتىپ كەلگەن ھامان، يامغۇر يېغىشقا باشلىدى'
      ),
      ('I saw a boy reading a book', 'كىتاب ئوقۇۋاتقان ئوغۇل كۆردۈم'),
      ('I saw a woman selling bread', 'نان سېتىۋاتقان ئايال كۆردۈم'),
      (
        'I saw a man sitting under a tree',
        'دەرەخنىڭ ئاستىدا ئولتۇرۇۋاتقان ئادەم كۆردۈم'
      ),
      (
        'no matter how hard it is I will do it',
        'قانچە تەس بولسىمۇ ئۇنى قىلىمەن'
      ),
      ('she reminded me of my mother', 'ئۇ ماڭا ئانامنى ئەسكە سالدى'),
      ('this photo reminds me of you', 'بۇ سۈرەت ماڭا سىزنى ئەسكە سالىدۇ'),
      (
        'I will pick you up at the airport',
        'سىزنى ئايرودرومدىن ئالىمەن'
      ),
      ('she is in love with him', 'ئۇ ئۇنى ياخشى كۆرىدۇ'),
      ('the shop is across from the bank', 'دۇكان بانكىنىڭ ئۇدۇلىدا'),
      ("I didn't mean to hurt you", 'سىزنى ئەتەي زەخىملەندۈرمىدىم'),
      ('my wife gave birth to twins', 'ئايالىم قوشكېزەك تۇغدى'),
      ('he runs faster than me', 'ئۇ مەندىن تېز يۈگۈرىدۇ'),
      ('she earns a lot of money', 'ئۇ كۆپ پۇل تاپىدۇ'),
      ('I got up and washed my face', 'ئورنۇمدىن تۇرۇپ يۈزۈمنى يۇدۇم'),
      ('come and sit down', 'كېلىپ ئولتۇرۇڭ'),
      ('we ate bread and cheese', 'نان ۋە پىشلاق يېدۇق'),
      ('the food is hot and good', 'تاماق ئىسسىق ۋە ياخشى'),
      ('there is a cat under the table', 'ئۈستەلنىڭ ئاستىدا مۈشۈك بار'),
    ]) {
      expect(order(english), uyghur, reason: english);
    }
    // One answer says all of it, so that there is nothing to put in order.
    for (final (english, uyghurWords) in [
      ('close your eyes', 'كۆزىڭىزنى يۇمۇڭ'),
      ('take off your shoes', 'ئايىغىڭىزنى سېلىڭ'),
    ]) {
      expect([for (final entry in searchFor(english)) entry.lemma],
          [uyghurWords],
          reason: english);
      expect(order(english), isNull, reason: english);
    }
    // Several clauses, or parts that this order would tear apart.
    for (final english in [
      'he is good at maths and works at home',
      'a cup of hot tea',
      'the man with my father is a doctor',
      'I hope you get well soon',
      'book',
    ]) {
      expect(order(english), isNull, reason: english);
    }
  });

  testWidgets('An English sentence is shown whole, and can be read',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'I lost my passport');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('A rough Uyghur sentence'), findsOneWidget);
    expect(find.text('Uyghur for each part'), findsOneWidget);
    await tester.tap(find.textContaining('put in Uyghur order'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'پاسپورتۇمنى يوقاتتىم');
    expect(find.text('A rough Uyghur sentence'), findsNothing);
  });

  testWidgets('Uyghur in Arabic script is typed from right to left',
      (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    TextDirection? direction() =>
        tester.widget<TextField>(find.byType(TextField).first).textDirection;
    for (final (text, way) in [
      ('كەلدىم', TextDirection.rtl),
      ('“كەلدىم” ', TextDirection.rtl),
      ('keldim', TextDirection.ltr),
      ('кәлдим', TextDirection.ltr),
      ('', TextDirection.ltr),
    ]) {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(direction(), way, reason: text);
    }
  });

  test('a helper verb is told by the words before it', () {
    String? help(String text) {
      final words = uyghur.analyzeText(text);
      return helpFrom(words, words.length - 1);
    }

    expect(help('بۇ سۇنى ئىچكىلى بولمايدۇ'), contains('can be done'));
    expect(help('ئۇلار توي قىلغىلى ئىككى يىل بولدى'), contains('since'));
    expect(help('مەن ئۇنى كۆرمىگىلى ئۇزۇن بولدى'), contains('since'));
    expect(help('مەن تاماق يەپ بولدۇم'), contains('finished'));
    expect(help('ئۇ دوختۇر بولدى'), isNull);
    expect(help('بولدى'), isNull);
    expect(help('بۇ يەردە تاماكا چېكىشكە بولمايدۇ'), contains('allowed'));
    expect(help('مەن بېرىشىم كېرەك'), contains('must'));
    expect(help('بارماسلىقىڭىز كېرەك'), contains('must'));
    expect(help('ئۇ كېلىشى مۇمكىن'), contains('might'));
    expect(help('ئۇ كەلگەندىن كېيىن'), contains('after'));
    expect(help('بېرىشتىن بۇرۇن'), contains('before doing'));
    expect(help('ئۇ كەلگەن بولسا'), contains('if that had'));
    expect(help('ئۇ كەلگەن ئىدى'), contains('had done'));
    expect(help('ئۇ ئۇخلاۋاتقان ئىدى'), contains('was doing'));
    expect(help('مەن بارماقچى بولدۇم'), contains('decide'));
    expect(help('ئۇ بارغانلىقى ئۈچۈن'), contains('because'));
    expect(help('يېزىش ئۈچۈن'), contains('in order'));
    expect(help('ئۇ كىتابنى ئېلىپ قويدى'), contains('left that way'));
    expect(help('ماڭا پۇل كېرەك'), isNull);
    expect(help('سىز ئۈچۈن'), isNull);
    expect(help('ئۇ ياخشى ئىدى'), isNull);
  });

  testWidgets('a phrase tells what each of its words says', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'what is your name');
    await tester.pumpAndSettle();
    expect(find.text('your name'), findsOneWidget);
    expect(find.text('what'), findsOneWidget);
    await tester.tap(find.text('your name'));
    await tester.pumpAndSettle();
    expect(find.text('All its forms'), findsWidgets);
  });

  test('only a phrase of known words is taken apart', () {
    List<String> words(String english) =>
        [for (final word in wordsOf(uyghur.search(english).first)) word.text];
    expect(words('how tall are you'), ['بويىڭىز', 'قانچە']);
    expect(words('book'), isEmpty);
    expect(words('to the city'), isEmpty);
  });

  testWidgets('a verb before its helper is not "and then"', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).first, 'كىتابنى ئوقۇپ چىقتىم');
    await tester.pumpAndSettle();
    expect(find.textContaining('together with the next word'), findsOneWidget);
    expect(find.textContaining('and then'), findsNothing);
  });

  testWidgets('a helper verb says what it adds', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'ئۇ يىغلاپ كەتتى');
    await tester.pumpAndSettle();
    expect(find.textContaining('did suddenly'), findsWidgets);
    expect(find.textContaining('a helper for the verb'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'ئۇ بۆسۈپ چىقتى');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.textContaining('done right through'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'ئۇ ئۆيگە كەتتى');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.textContaining('did suddenly'), findsNothing);
  });

  testWidgets('An answer is copied in the script chosen', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'to the city');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy شەھەرگە'));
    await tester.pump();
    expect(copied, ['شەھەرگە']);
    expect(find.byTooltip('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byTooltip('Copied'), findsNothing);
    // The details of a word give it in every script.
    await tester.enterText(find.byType(TextField).first, 'كەلدۇق');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Copy kelduq').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy kelduq').first);
    await tester.pump();
    expect(copied.last, 'kelduq');
    await tester.pump(const Duration(seconds: 3));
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
}
