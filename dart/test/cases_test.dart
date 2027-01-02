import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';

void main() {
  final shared = jsonDecode(File('../tests/cases.json').readAsStringSync());

  final all = [
    for (final c in shared['cases']) (uyghur.conjugate, c),
    for (final c in [...shared['nouns'], ...shared['others']])
      (uyghur.decline, c),
  ];
  for (final (inflect, [String verb, String form, List tags]) in all) {
    test('$verb + ${tags.join(' ')} = $form', () {
      expect(inflect(verb, tags.cast<String>()), contains(form));
      expect(
        uyghur.analyze(form).map((r) => '${r.entry.lemma} ${r.tags.join(' ')}'),
        contains('$verb ${tags.join(' ')}'),
      );
    });
  }

  for (final word in [...shared['notVerbs'], ...shared['notWords']]) {
    test(
        '"$word" is not accepted', () => expect(uyghur.analyze(word), isEmpty));
  }

  final String arabic = shared['scripts'][0][1];
  for (final [String script, String text] in shared['scripts']) {
    test('converts to and from $script', () {
      expect(uyghur.convert(arabic, script), text);
      expect(uyghur.convert(text, 'arabic', from: script), arabic);
      // Turkish-style spelling has to be named; the others show in the letters.
      if (script != 'turkish') expect(uyghur.convert(text, 'arabic'), arabic);
    });
  }

  for (final [String word, String lemma, List tags] in shared['spellings']) {
    test('reads $word', () {
      expect(
        uyghur.analyze(word).map((r) => '${r.entry.lemma} ${r.tags.join(' ')}'),
        contains('$lemma ${tags.join(' ')}'),
      );
    });
  }

  for (final [String word, List tags, String form] in shared['built']) {
    test('$word + $tags gives $form first', () {
      final asked = tags.cast<String>();
      final forms = [
        ...uyghur.decline(word, asked),
        ...uyghur.conjugate(word, asked),
      ];
      expect(forms.first, form);
    });
  }
  for (final [String word, String lemma] in shared['first']) {
    test('$word is first read as $lemma',
        () => expect(uyghur.analyze(word).first.entry.lemma, lemma));
  }

  for (final [String word, String lemma, String before, List tags]
      in shared['numbers']) {
    test('reads the number in $word', () {
      final r = uyghur.analyze(word).first;
      expect([r.entry.lemma, r.before, r.tags], [lemma, before, tags]);
    });
  }

  for (final [String text, String ipa] in shared['ipa']) {
    test('says $text', () => expect(uyghur.convert(text, 'ipa'), ipa));
  }
  test('IPA is only written', () {
    expect(() => uyghur.convert('kitɑp', 'arabic', from: 'ipa'),
        throwsArgumentError);
  });

  for (final [String text, List words] in shared['texts']) {
    test('reads the text "$text"', () {
      expect([
        for (final w in uyghur.analyzeText(text))
          [w.text, w.start, w.readings.firstOrNull?.entry.lemma],
      ], words);
    });
  }

  for (final [String text, List words] in shared['firstReadings']) {
    test('reads the right words in "$text"', () {
      expect([
        for (final w in uyghur.analyzeText(text))
          '${w.readings.firstOrNull?.entry.pos}|${w.readings.firstOrNull?.entry.stem}',
      ], words);
    });
  }

  for (final [String text, List meanings] in shared['senses']) {
    test('gives the right sense first in "$text"', () {
      expect([
        for (final w in uyghur.analyzeText(text))
          w.readings.firstOrNull?.entry.meanings.firstOrNull,
      ], meanings);
    });
  }

  for (final [String word, String lemma, List tags] in shared['guess']) {
    test('guesses "$lemma" in "$word"', () {
      final found = uyghur.guess(word);
      expect(found?.entry.lemma ?? '', lemma);
      expect(found?.tags ?? [], tags);
    });
  }

  for (final [String pos, String start, List lemmas] in shared['browse']) {
    test('browses ${pos.isEmpty ? 'all' : pos} words from "$start"', () {
      final page =
          uyghur.browse(pos: pos.isEmpty ? null : pos, start: start, count: 3);
      expect(page.entries.map((entry) => entry.lemma), lemmas);
    });
  }

  for (final [String pos, String start, int common, List lemmas]
      in shared['browseCommon']) {
    test(
        'browses ${pos.isEmpty ? 'all' : pos} words from "$start" at least as common as $common',
        () {
      final page = uyghur.browse(
          pos: pos.isEmpty ? null : pos, start: start, common: common);
      expect(page.entries.map((entry) => entry.lemma), lemmas);
    });
  }

  for (final [String text, String arabic] in shared['convert']) {
    test('works out the script of $text', () {
      expect(uyghur.convert(text, 'arabic'), arabic);
    });
  }

  test('a long text is not guessed at', () {
    for (final text in ['كىتاب ' * 500, 'maq' * 80, 'o' * 300]) {
      expect(uyghur.guess(text), isNull);
    }
  });

  // In a sentence, a word shows the meaning that was asked for first.
  for (final [String english, String lemma, String meaning]
      in shared['gloss']) {
    test('"$lemma" in "$english" is "$meaning"', () {
      final found = uyghur.search(english).where((e) => e.lemma == lemma);
      expect(found.first.meanings.first, meaning);
    });
  }

  for (final [String typed, String full] in shared['inFull']) {
    test('writes "$typed" in full', () {
      expect(uyghur.inFull(typed), full);
    });
  }

  for (final [String typed, String meant] in shared['correctEnglish']) {
    test('puts the slips of "$typed" right',
        () => expect(uyghur.correctEnglish(typed), meant));
  }

  for (final [String typed, String best] in shared['suggestEnglish']) {
    test('suggests "$best" for the English "$typed"', () {
      expect(uyghur.suggestEnglish(typed).firstOrNull ?? '', best);
    });
  }

  for (final [String word, String best] in shared['suggest']) {
    test('suggests "$best" for "$word"', () {
      expect(uyghur.suggest(word), best.isEmpty ? isEmpty : contains(best));
    });
  }

  for (final [String english, List lemmas] in shared['search']) {
    test('finds "$english" by meaning', () {
      final most = lemmas.isEmpty ? 1 : lemmas.length;
      expect(uyghur.search(english).take(most).map((e) => e.lemma), lemmas);
    });
  }

  test('lists a noun that can lose a vowel only once', () {
    expect(uyghur.analyze('كۆڭۈلنى'), hasLength(1));
  });

  test('convert keeps capitals and other text, and rejects unknown scripts',
      () {
    expect(uyghur.convert('Қәшқәр 1,5 km', 'latin'), 'Qeshqer 1,5 km');
    expect(() => uyghur.convert('a', 'greek'), throwsArgumentError);
  });

  test('extra meanings fill gaps and never replace built-in ones', () {
    final added = ['Zamzam water'];
    final dict = withMeanings({
      'ئۆگەيسىن': ['to feel like an outsider'],
      'ئابىزەمزەم': added,
      'كەل': ['wrong'],
    });
    added.add('mutated');
    expect(dict.analyze('ئۆگەيسىندى').first.entry.meanings,
        ['to feel like an outsider']);
    expect(dict.lookup('ئابىزەمزەم').first.meanings, ['Zamzam water']);
    expect(
        dict.lookup('كەل').first.meanings, uyghur.lookup('كەل').first.meanings);
    expect(uyghur.lookup('ئۆگەيسىن').first.meanings, isEmpty);
    expect(uyghur.lookup('ئابىزەمزەم').first.meanings, isEmpty);
    expect(() => uyghur.lookup('كەل').first.meanings.add('mutated'),
        throwsUnsupportedError);
  });

  test('search handles multi-word numerals and unknown nouns safely', () {
    expect(uyghur.search('more than 21').first.lemma, 'يىگىرمە بىردىن ئارتۇق');
    expect(uyghur.search('over 25').first.lemma, 'يىگىرمە بەشتىن ئارتۇق');
    expect(uyghur.search('I know the zzzzz I saw'), isA<List<Entry>>());
  });

  test('convert keeps keyboard-slip lookup beside Turkish capital I', () {
    expect(uyghur.convert('İstanbul bolgan', 'arabic'), 'ئىستانبۇل بولغان');
  });

  test('lookup takes an infinitive or a stem', () {
    expect(uyghur.lookup('كەل').first.lemma, 'كەلمەك');
    expect(uyghur.lookup('كەلمەك').first.meanings, isNotEmpty);
  });

  test('lookup finds the word an irregular form belongs to', () {
    expect(uyghur.lookup('ماڭا').map((e) => e.lemma), ['مەن']);
    expect(uyghur.lookup('مەن').length, 1);
    expect(uyghur.lookup('ئىدى').first.meanings, contains('was'));
  });

  test('the commonest words of books are all read', () {
    final common =
        jsonDecode(File('../tests/common-words.json').readAsStringSync());
    expect([
      for (final [word, lemma] in common)
        if (!uyghur.analyze(word).any((r) => r.entry.lemma == lemma)) word
    ], isEmpty);
  });

  test('built-in data matches data/', () {
    int count(String file, String key) =>
        (jsonDecode(File('../data/$file').readAsStringSync())[key] as List)
            .length;
    expect(
        uyghur.size,
        count('verbs.json', 'verbs') +
            count('nouns.json', 'nouns') +
            count('function-words.json', 'functionWords'));
  });
}
