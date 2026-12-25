import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';

void main() {
  final shared = jsonDecode(File('../tests/cases.json').readAsStringSync());

  final all = [
    for (final c in shared['cases']) (uyghur.conjugate, c),
    for (final c in shared['nouns']) (uyghur.decline, c),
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
    test('"$word" is not accepted', () => expect(uyghur.analyze(word), isEmpty));
  }

  test('extra meanings fill gaps and never replace built-in ones', () {
    final dict = withMeanings({
      'شورا': ['to absorb'],
      'كەل': ['wrong'],
    });
    expect(dict.analyze('شورىدى').first.entry.meanings, ['to absorb']);
    expect(dict.lookup('كەل').first.meanings, uyghur.lookup('كەل').first.meanings);
    expect(uyghur.lookup('شورا').first.meanings, isEmpty);
  });

  test('lookup takes an infinitive or a stem', () {
    expect(uyghur.lookup('كەل').first.lemma, 'كەلمەك');
    expect(uyghur.lookup('كەلمەك').first.meanings, isNotEmpty);
  });

  test('built-in data matches data/', () {
    final verbs = jsonDecode(File('../data/verbs.json').readAsStringSync());
    final nouns = jsonDecode(File('../data/nouns.json').readAsStringSync());
    expect(uyghur.size,
        (verbs['verbs'] as List).length + (nouns['nouns'] as List).length);
  });
}
