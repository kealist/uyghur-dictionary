import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyghur_dictionary_demo/gloss.dart';
import 'package:uyghur_dictionary_demo/main.dart';
import 'package:uyghur_dictionary_demo/order.dart';
import 'package:uyghur_dictionary_demo/practice.dart';

void main() {
  // Each widget test must load the proverbs afresh.
  setUp(rootBundle.clear);

  testWidgets('shows the look-up and forms pages', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    expect(find.text('+ can + not'), findsOneWidget);
    expect(find.text('+ present or future + I'), findsOneWidget);
    await tester.tap(find.text('Forms'));
    await tester.pumpAndSettle();
    // Once in its tense and once in the list.
    expect(find.text('كەلدىم'), findsNWidgets(2));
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
    await tester.tap(find.text('Random word'));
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
    await tester.ensureVisible(find.text('house'));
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

  testWidgets('words looked up are offered again, until forgotten',
      (tester) async {
    addTearDown(() => recent.value = const []);
    SharedPreferences.setMockInitialValues({
      'recent': ['كىتاب']
    });
    await rememberChoices();
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField).first;
    // Neither a word on the way to another nor an unknown one is kept.
    for (final text in ['hous', 'house', 'xyzable']) {
      await tester.enterText(field, text);
      await tester.pump(Duration(seconds: text == 'hous' ? 1 : 3));
    }
    expect(recent.value, ['house', 'كىتاب']);
    // The words make room for the answers until the field is empty.
    expect(find.text('Recent'), findsNothing);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'كىتاب'));
    await tester.pumpAndSettle();
    expect(find.textContaining('book', findRichText: true), findsWidgets);
    final kept = await SharedPreferences.getInstance();
    expect(kept.getStringList('recent'), ['house', 'كىتاب']);
    await tester.tap(find.byTooltip('Forget these words'));
    await tester.pumpAndSettle();
    expect(find.text('Recent'), findsNothing);
  });

  test('a link names the word to look up', () {
    String? word(String link) => wordInLink(Uri.parse(link));
    expect(word('/word/كىتاب'), 'كىتاب');
    expect(word('/word/%D9%83%D9%89%D8%AA%D8%A7%D8%A8'), 'كىتاب');
    expect(word('/word/to%20go'), 'to go');
    for (final other in ['/', '/word', '/word/', '/other/x', '/word/a/b']) {
      expect(word(other), isNull, reason: other);
    }
  });

  testWidgets('a link opens its word, and a look-up makes a link',
      (tester) async {
    final addresses = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.navigation, (call) async {
      if (call.method == 'routeInformationUpdated') {
        addresses.add((call.arguments as Map)['uri'] as String);
      }
      return null;
    });
    addTearDown(() {
      linkedWord.value = null;
      recent.value = const [];
    });
    linkedWord.value = 'city';
    await tester.pumpWidget(const DemoApp());
    await tester.pumpAndSettle();
    expect(find.text('Uyghur for “city”'), findsOneWidget);
    // Another link, opened while a pop-up is in the way.
    await tester.tap(find.byTooltip('Random word'));
    await tester.pumpAndSettle();
    await LinkObserver().didPushRouteInformation(
        RouteInformation(uri: Uri.parse('/word/to%20go')));
    await tester.pumpAndSettle();
    expect(find.byType(WordDetails), findsNothing);
    expect(find.text('Uyghur for “to go”'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'كىتاب');
    await tester.pump(const Duration(seconds: 3));
    expect(wordInLink(Uri.parse(addresses.last)), 'كىتاب');
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    expect(addresses.last, '/');
  });

  testWidgets('a starred word is kept until its star is taken away',
      (tester) async {
    addTearDown(() => saved.value = const []);
    SharedPreferences.setMockInitialValues({});
    await rememberChoices();
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'كەلدۇق');
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
    await tester.tap(find.byTooltip('Save this word'));
    await tester.pumpAndSettle();
    // The dictionary word is kept, not the form, and its details stay open.
    expect(saved.value, ['كەلمەك']);
    expect(find.text('In each script'), findsOneWidget);
    final kept = await SharedPreferences.getInstance();
    expect(kept.getStringList('saved'), ['كەلمەك']);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    await tester.tap(find.widgetWithText(ActionChip, 'كەلمەك'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove from saved words'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
    // An answer to English is kept as its dictionary word too.
    await tester.enterText(find.byType(TextField).first, 'to the city');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save this word').first);
    await tester.pumpAndSettle();
    expect(saved.value, ['شەھەر']);
  });

  testWidgets('the examples make room for three words of the reader',
      (tester) async {
    addTearDown(() => recent.value = const []);
    recent.value = const ['house', 'city'];
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    expect(find.text('Try'), findsOneWidget);
    rememberLookup('book');
    await tester.pumpAndSettle();
    expect(find.text('Try'), findsNothing);
    expect(find.text('Recent'), findsOneWidget);
  });

  testWidgets('saved words are practised until all are known', (tester) async {
    addTearDown(() => saved.value = const []);
    saved.value = const ['كىتاب', 'يازماق'];
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Practise these words'));
    await tester.pumpAndSettle();
    Future<void> answer(String button) async {
      expect(find.text(button), findsNothing);
      await tester.tap(find.text('Show the meaning'));
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp('^(noun: book|verb: to write)')),
          findsOneWidget);
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
    }

    expect(find.text('0 of 2 known'), findsOneWidget);
    await answer('Ask me again');
    expect(find.text('0 of 2 known'), findsOneWidget);
    await answer('I knew it');
    expect(find.text('1 of 2 known'), findsOneWidget);
    await answer('I knew it');
    expect(find.text('You knew all 2 words.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(Practice), findsNothing);
  });

  testWidgets('a word not found leads to others', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'xyzable');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Browse all words'));
    await tester.pumpAndSettle();
    expect(find.text('All words'), findsOneWidget);
  });

  test('words that begin like an unknown one', () {
    final words = wordsBeginningLike('kitabzzz');
    expect(words, isNotEmpty);
    expect(words.map((word) => word.latin), everyElement(startsWith('kitab')));
    expect(wordsBeginningLike('xyzable'), isEmpty);
  });

  testWidgets('small text stands out from the page', (tester) async {
    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(const DemoApp());
      await tester.pumpAndSettle();
      final colors = Theme.of(tester.element(find.text('Look up'))).colorScheme;
      final light = [
        colors.surface.computeLuminance(),
        colors.tertiary.computeLuminance(),
      ]..sort();
      // The least the accessibility guidelines ask for.
      expect((light.last + .05) / (light.first + .05), greaterThan(4.5),
          reason: '$brightness');
    }
  });

  test('glossOf handles bare participle and keeps lemma for place words', () {
    expect(glossOf('verb', const ['to write'], const ['participle']), isNull);
    expect(
        glossOf('noun', const ['under'],
            const ['his-her-its-their', 'locative', 'attributive'],
            lemma: 'ئاست'),
        'that is under it');
  });

  test('inUyghurOrder handles capitalized and punctuated sentences', () {
    expect(
        inUyghurOrder('As soon as he saw me he ran away',
            searchFor('As soon as he saw me he ran away')),
        inUyghurOrder('as soon as he saw me he ran away',
            searchFor('as soon as he saw me he ran away')));
    expect(
        inUyghurOrder('Instead of working he sleeps',
            searchFor('Instead of working he sleeps')),
        inUyghurOrder('instead of working he sleeps',
            searchFor('instead of working he sleeps')));
    expect(
        inUyghurOrder('Whose car is this?', searchFor('Whose car is this?')),
        inUyghurOrder('whose car is this', searchFor('whose car is this')));
  });

  testWidgets('TappableText updates when its text changes', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: TappableText('مەن كەلدىم', 'arabic'))));
    expect(find.textContaining('كەلدىم', findRichText: true), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: TappableText('كىتاب', 'arabic'))));
    expect(find.textContaining('كىتاب', findRichText: true), findsOneWidget);
  });
}
