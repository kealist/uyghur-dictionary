import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  test('the words marked in the proverbs are among those that fit', () {
    final proverbs =
        jsonDecode(File('assets/proverbs.json').readAsStringSync()) as List;
    for (final proverb in proverbs) {
      for (final MapEntry(:key, :value)
          in ((proverb['words'] ?? const {}) as Map).entries) {
        expect(matchesFor(key as String).map((m) => m.lemma), contains(value));
        expect((proverb['text'] as String).split(RegExp('[ ،.؟]+')), contains(key));
      }
    }
  });

  testWidgets('the word meant in a text comes first', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: Readings(word: 'سال', script: 'latin', meant: 'سالماق')))));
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
    expect(matchesFor('كونىسى').first.senses.first.meanings.first, startsWith('old'));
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
    await tester.enterText(find.byType(TextField).first, 'گالىلېينىڭ');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('It may be a name with endings'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^galilëy  /')), findsOneWidget);
  });

  testWidgets('finds a word split by a stray space', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'قالغا ن');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.textContaining('not in the dictionary'), findsNothing);
    expect(find.textContaining(RegExp(r'^qalmaq  /')), findsOneWidget);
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

  testWidgets('waits for a pause before looking for close words', (tester) async {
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
    await tester.enterText(find.byType(TextField).first, 'ئۇ چىقرىپ بەردى');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.textContaining('Did you mean this?'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^chiqarmaq  /')), findsOneWidget);
  });

  testWidgets('reads each word in the alphabet of the whole text', (tester) async {
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'mən heli qong');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining(RegExp(r'^chong  /')), findsOneWidget);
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
    double height() => tester.getSize(find.text('How the word is put together')).height;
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

  testWidgets('the script and text size are kept for next time', (tester) async {
    addTearDown(() {
      textSize.value = 1;
      chosenScript.value = 'arabic';
    });
    SharedPreferences.setMockInitialValues({'script': 'cyrillic', 'textSize': 1.3});
    await rememberChoices();
    expect((chosenScript.value, textSize.value), ('cyrillic', 1.3));
    await tester.pumpWidget(const DemoApp());
    await tester.tap(find.byTooltip('Choose a script'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Latin (ULY)').last);
    await tester.pumpAndSettle();
    textSize.value = 1.5;
    final kept = await SharedPreferences.getInstance();
    expect((kept.getString('script'), kept.getDouble('textSize')), ('latin', 1.5));
  });

  testWidgets('nothing overflows on a phone at the largest size', (tester) async {
    addTearDown(() => textSize.value = 1);
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    textSize.value = 2;
    await tester.pumpWidget(const DemoApp());
    for (final page in ['Look up', 'Forms']) {
      await tester.tap(find.text(page));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: page);
    }
  });

  testWidgets('text can be selected and copied, line by line', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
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
    final to = tester.getBottomRight(find.textContaining('noun  house', findRichText: true).first);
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
    expect(copied, startsWith('ئۆي  öy  /ʔøj/\nnoun  house'));
  });

  testWidgets('a tap on a proverb still explains the word', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const DemoApp());
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    await tester.tapOnText(find.textRange.ofSubstring('بولسا').first);
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^bolmaq  /')), findsOneWidget);
    // The word as it stands in the proverb is at the top.
    final full = find.textContaining(RegExp(r'^bolsa  /'));
    expect(full, findsOneWidget);
    expect(tester.getTopLeft(full).dy,
        lessThan(tester.getTopLeft(find.textContaining(RegExp(r'^bolmaq  /'))).dy));
  });
}
