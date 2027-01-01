/// Says in English what a form of a word means: "he/she/it is writing" for
/// يېزىۋاتىدۇ, "to our cities" for شەھەرلىرىمىزگە.
library;

import 'english.dart';

/// A person as subject, with the words that go with it.
class _Who {
  const _Who(this.name, this.object, this.own, this.self, this.am, this.was);

  final String name, object, own, self, am, was;

  bool get third => name.startsWith('he');
  String get does => third ? 'does' : 'do';
  String get has => third ? 'has' : 'have';
}

const _you = _Who('you', 'you', 'your', 'yourself', 'are', 'were');
const _persons = {
  '1sg': _Who('I', 'me', 'my', 'myself', 'am', 'was'),
  '1pl': _Who('we', 'us', 'our', 'ourselves', 'are', 'were'),
  '2sg': _you,
  '2sg-polite': _you,
  '2sg-honorific': _you,
  '2pl': _you,
  '3': _Who('he/she/it', 'him/her/it', 'their', 'themselves', 'is', 'was'),
};

const _owners = {
  'my': 'my',
  'your': 'your',
  'your-polite': 'your',
  'your-plural': 'your',
  'his-her-its-their': 'his/her/its',
  'our': 'our',
};

const _cases = {
  'dative': 'to #',
  'locative': 'in/at #',
  'ablative': 'from #',
  'genitive': 'of #',
  'accusative': '# (object)',
  'like': 'like #',
  'up-to': 'until/up to #',
};

/// What a word of class [pos] means with the endings named by [tags], or nothing
/// when English has no short way to say it: يازغان is "who wrote" as well as "that
/// was written".
///
/// The [lemma] helps with the words for places: ئاستىدا is "under it".
String? glossOf(String pos, List<String> meanings, List<String> tags,
    {String lemma = ''}) {
  final endings = [...tags]..remove('old-spelling');
  if (endings.isEmpty) return null;
  if (_place(lemma, endings) case final place?) return place;
  if (pos == 'copula') return _copula(lemma, endings);
  if (pos == 'verb' && _owners.containsKey(endings.first)) {
    // بېشىم ئاغرىيدۇ, "my head aches", is "I have a headache".
    final person = _ownersPerson[endings.first]!;
    return glossOf(pos, meanings, [
      for (final (i, ending) in endings.indexed)
        if (i > 0)
          ending == '3'
              ? person
              : ending == 'his-her-its-their'
                  ? endings.first
                  : ending
    ], lemma: lemma);
  }
  if (pos != 'verb' && endings.contains('is')) {
    return _being(pos, meanings, endings, lemma);
  }
  if (endings.first == 'and-such') {
    final rest = _formOrWord(pos, meanings, endings.sublist(1), lemma: lemma);
    if (rest == null || rest.contains('…')) return null;
    final said = rest.startsWith('the ') && endings.length == 1
        ? rest.substring(4)
        : rest;
    return said.endsWith(' (object)')
        ? '${said.substring(0, said.length - 9)} and such (object)'
        : '$said and such';
  }
  // Endings that add a word of English to the whole.
  final whole = endings.sublist(0, endings.length - 1);
  if (endings.last == 'repeated') {
    final verb = tableVerb(meanings);
    final label = switch (endings) {
      ['converb', 'repeated'] => '[ing]~ on and on',
      ['converb', 'and-then', 'repeated'] => '[ing]~ again and again',
      _ => null,
    };
    return verb == null || label == null ? null : verbLabel(label, verb);
  }
  // كەپتىمىش and كەپتۇدەك: he has come, they say.
  if (pos == 'verb' &&
      endings.length > 2 &&
      endings[endings.length - 2] == 'said-to-be') {
    final rest = glossOf(
        pos,
        meanings,
        [...endings]
          ..remove('said-to-be')
          ..remove('reported'),
        lemma: lemma);
    return rest == null ? null : '$rest, they say';
  }
  if (endings.last == 'or-not') {
    final rest = glossOf(
        pos, meanings, [...whole]..remove('negative'),
        lemma: lemma);
    return rest == null ? null : '$rest or not';
  }
  if (endings.last == 'no-sooner') {
    final verb = tableVerb(meanings);
    return verb == null || endings.first != 'negative'
        ? null
        : verbLabel('had hardly [perfect]', verb);
  }
  if (const {'but': 'but', 'emphasis': 'and'}[endings.last] case final next?
      when pos == 'verb' && whole.isNotEmpty) {
    final rest = glossOf(pos, meanings, whole, lemma: lemma);
    return rest == null || rest.contains('…') ? null : '$rest, $next …';
  }
  if (endings.last == 'only' &&
      (pos != 'verb' || endings.contains('ability'))) {
    final rest = _formOrWord(pos, meanings, whole, lemma: lemma);
    return rest == null ? null : 'only $rest';
  }
  if (endings.join() == 'also-or-question' && pos == 'adjective') {
    final word = tableWord(pos, meanings)?.$1;
    return word == null
        ? null
        : 'is it ${word.replaceFirst(RegExp(r' one$'), '')}?';
  }
  if (endings.last == 'also-or-question') {
    final rest = _formOrWord(pos, meanings, whole, lemma: lemma);
    if (rest == null || rest.contains('…') || rest.contains('?')) return null;
    if (pos != 'verb') return 'also $rest';
    return whole.contains('conditional')
        ? 'even $rest'
        : _asked(meanings, whole);
  }
  if (endings.last == 'attributive' && whole.isNotEmpty && pos != 'verb') {
    final rest = glossOf(pos, meanings, whole, lemma: lemma);
    return rest == null ? null : 'that is $rest';
  }
  if (pos == 'adjective' &&
      endings.length == 1 &&
      endings.single == 'comparative') {
    final word = tableNoun(meanings);
    return word == null ? null : comparative(word);
  }
  if (pos != 'verb') {
    final word = tableWord(pos, meanings);
    if (word == null) return null;
    if (pos != 'pronoun') return _noun(word.$1, endings, bare: word.$2);
    final own = _pronoun(word.$1, endings);
    if (own == null) return null;
    return own.$2.isEmpty ? own.$1 : _noun(own.$1, own.$2, bare: true);
  }
  final verb = tableVerb(meanings);
  // "Be written!" is said to nobody.
  if (verb == null ||
      endings.first == 'passive' && endings.contains('imperative')) {
    return null;
  }
  return _verb(verb, endings);
}

/// Who is meant by an owner's ending.
const _ownersPerson = {
  'my': '1sg',
  'our': '1pl',
  'your': '2sg',
  'your-polite': '2sg-polite',
  'your-plural': '2pl',
  'his-her-its-their': '3',
};

/// "Did you see?" for كۆردىڭىزمۇ.
String? _asked(List<String> meanings, List<String> endings) {
  final not = endings.first == 'negative' ? 'not ' : '';
  final left = endings.sublist(not.isEmpty ? 0 : 1);
  final who = _persons[left.last], verb = tableVerb(meanings);
  if (who == null || verb == null || left.length != 2 || left[0] != 'past') {
    return null;
  }
  return verb.startsWith('to be ')
      ? '${who.was} ${who.name} $not${verb.substring(6)}?'
      : verbLabel('did ${who.name} $not[base]~?', verb,
          reflexive: (who.own, who.self));
}

/// "I was" for ئىدىم, "you are not" for ئەمەسسىز and "that it is" for ئىكەنلىكى.
String? _copula(String lemma, List<String> endings) {
  final who = _persons[endings.last];
  final name = who == null || who.third ? '' : '${who.name} ';
  if (who != null && lemma == 'ئىدى' && endings.length == 2) {
    return '$name${who.was}';
  }
  if (who != null && lemma == 'ئەمەس' && endings.length == 1) {
    return '$name${who.am} not';
  }
  if (lemma != 'ئىكەن' || endings.length < 2) return null;
  final whose = _persons[_ownersPerson[endings[1]]];
  return endings.first != 'verbal-noun' ||
          whose == null ||
          endings.length > 3 ||
          endings.length == 3 && endings.last != 'accusative'
      ? null
      : 'that ${whose.third ? 'it' : whose.name} ${whose.am}';
}

/// Where something is, by the noun Uyghur says it with.
const _places = {
  'ئاست': 'under',
  'ئۈست': 'on',
  'ئىچ': 'inside',
  'يان': 'beside',
  'ئالد': 'in front of',
  'ئارقا': 'behind',
  'كەينى': 'behind',
  'ئوتتۇرا': 'in the middle of',
  'سىرت': 'outside',
  'ئۇدۇل': 'opposite',
  'ئەتراپ': 'around',
};

String? _place(String lemma, List<String> endings) {
  if (lemma == 'تەرەپ' && endings.join(' ') == 'his-her-its-their ablative') {
    return 'by';
  }
  // يىگىرمە ياشتا: "twenty years old".
  if (lemma == 'ياش' && endings.join() == 'locative') return 'years old';
  // "Is there?", "here" and "from there".
  if (lemma == 'بار' && endings.join() == 'also-or-question') {
    return 'is there?';
  }
  if (lemma == 'يوق' && endings.join() == 'also-or-question') {
    return 'is there not?';
  }
  if (const {'بۇ يەر': 'here', 'ئۇ يەر': 'there', 'شۇ يەر': 'there'}[lemma]
      case final spot? when endings.length == 1) {
    return switch (endings.single) {
      'locative' || 'dative' => spot,
      'ablative' => 'from $spot',
      _ => null,
    };
  }
  final place = _places[lemma];
  if (place == null || endings.last != 'locative') return null;
  if (endings.length == 1) return lemma == 'كەينى' ? '$place it' : null;
  final whom = const {
    'my': 'me',
    'our': 'us',
    'your': 'you',
    'your-polite': 'you',
    'your-plural': 'you',
    'his-her-its-their': 'it',
  }[endings.first];
  return endings.length > 2 || whom == null ? null : '$place $whom';
}

/// "I am ready" for تەييارمەن, "are you a teacher?" for ئوقۇتقۇچىمۇسىز.
String? _being(
    String pos, List<String> meanings, List<String> endings, String lemma) {
  final at = endings.indexOf('is'), who = _persons[endings.last];
  final isAsked = endings.length == at + 3 && endings[at + 1] == 'question';
  if (who == null || endings.length != at + 2 && !isAsked) return null;
  final before = endings.sublist(0, at);
  String? what;
  if (before.isNotEmpty) {
    what = glossOf(pos, meanings, before, lemma: lemma);
  } else if (tableWord(pos, meanings) case (final word, final bare)?) {
    if (pos == 'adjective') {
      final plain = word.replaceFirst(RegExp(r' one$'), '');
      // Of people ئېگىز is "tall".
      what = plain == 'high' ? 'tall' : plain;
    } else if (pos == 'noun') {
      what = who.name == 'we'
          ? _noun(word, const ['plural'], bare: bare)
          : bare
              ? word
              : '${RegExp('^[aeiou]').hasMatch(word) ? 'an' : 'a'} $word';
    }
  }
  if (what == null || what.contains('…')) return null;
  return isAsked
      ? '${who.am} ${who.name} $what?'
      : '${who.name} ${who.am} $what';
}

/// The word with its endings, or by itself when there are none.
String? _formOrWord(String pos, List<String> meanings, List<String> endings,
    {String lemma = ''}) {
  if (endings.isNotEmpty) return glossOf(pos, meanings, endings, lemma: lemma);
  if (pos == 'pronoun' && meanings.isNotEmpty) {
    return meanings.first.split(RegExp('[,;(]')).first.trim();
  }
  if (!const {'noun', 'name', 'numeral'}.contains(pos)) return null;
  final word = tableWord(pos, meanings);
  return word == null ? null : '${word.$2 ? '' : 'the '}${word.$1}';
}

const _selves = {
  'my': 'myself',
  'your': 'yourself',
  'your-polite': 'yourself',
  'your-plural': 'yourselves',
  'our': 'ourselves',
  'his-her-its-their': 'himself/herself/itself',
};

/// Which ones are meant by "all" or "some" with an owner's ending: "all of us".
const _groups = {
  'our': 'us',
  'your-plural': 'you',
  'his-her-its-their': 'them/it',
};

/// Puts an owner's ending with a pronoun: ئۆزۈم "myself", ھەممىمىز "all of us".
(String, List<String>)? _pronoun(String word, List<String> endings) {
  final many = endings.first == 'plural';
  final left = endings.sublist(many ? 1 : 0);
  if (left.isEmpty || !_owners.containsKey(left.first)) {
    if (!many) return (word, endings);
    final plural =
        const {'this': 'these', 'that': 'those', 'some': 'some'}[word];
    return plural == null ? null : (plural, left);
  }
  final owner = left.first, rest = left.sublist(1);
  if (word == 'self') {
    if (many && owner != 'his-her-its-their') return null;
    if (rest.length == 1 && rest.single == 'genitive') {
      return (many ? 'their own' : '${_owners[owner]} own', const []);
    }
    return (many ? 'themselves' : _selves[owner]!, rest);
  }
  final group = _groups[owner];
  return group == null ||
          !const {'all', 'some', 'which', 'any one', 'one', 'none', 'each'}
              .contains(word)
      ? null
      : ('$word of ${many ? 'them' : group}', rest);
}

String? _noun(String word, List<String> endings, {required bool bare}) {
  final left = [...endings];
  final many = left.first == 'plural';
  if (many) {
    left.removeAt(0);
    final plural = nounLabel('… (plural)', word, name: bare);
    if (plural.contains('…')) return null;
    word = plural;
  }
  final owner = left.isEmpty ? null : _owners[left.first];
  if (owner != null) {
    left.removeAt(0);
  }
  if (left.isEmpty) return owner == null ? word : '$owner $word';
  if (left.length > 1) return null;
  if (left.first == 'without' && !many && owner == null) {
    return bare ? 'without $word' : 'without any $word';
  }
  final whole = owner != null
      ? '$owner $word'
      : bare
          ? word
          : 'the $word';
  return _cases[left.first]?.replaceFirst('#', whole);
}

String? _verb(String verb, List<String> endings) {
  final left = [...endings];
  final has = <String>{};
  var note = '';
  while (left.isNotEmpty) {
    final next = left.first;
    if (next == 'passive' || next == 'causative') {
      // "to be written", "to make … write"; no longer phrase can be turned so.
      if (has.isNotEmpty ||
          verb.startsWith('to be') ||
          verb.split(' ').length > 2) {
        return null;
      }
      verb = next == 'passive'
          ? verbLabel('to be [perfect]', verb)
          : verb.replaceFirst('to ', 'to make … ');
    } else if (_notes[next] case final added? when note.isEmpty) {
      note = added;
    } else if (const {'ability', 'negative', 'progressive'}.contains(next)) {
      has.add(next);
    } else {
      break;
    }
    left.removeAt(0);
  }
  if (left.isEmpty) return null;
  final said = _said(verb, left, has);
  return said == null ? null : '$said$note';
}

/// What some verbs built on others add to them.
const _notes = {
  'for-oneself': ' (for oneself)',
  'completive': ' (completely)',
  'reciprocal': ' (together)',
};

String? _said(String verb, List<String> left, Set<String> has) {
  final can = has.contains('ability'), doing = has.contains('progressive');
  final not = has.contains('negative') ? 'not ' : '';
  if (can && doing) return null;

  if (left.first == 'verbal-noun') {
    if (can || doing) return null;
    final name = verbLabel('$not[ing]', verb);
    return left.length == 1 ? name : _noun(name, left.sublist(1), bare: true);
  }
  if (left.first == 'converb' && left.length == 2) {
    if (doing) {
      return left.last == 'and-then' && not.isEmpty
          ? verbLabel('while [ing]', verb)
          : null;
    }
    if (can) {
      return left.last == 'and-then' && not.isNotEmpty
          ? verbLabel('without being able to [base]', verb)
          : null;
    }
    final label = switch (left.last) {
      'and-then' => not.isEmpty ? '[ing]~, and then …' : 'without [ing]',
      // كۆرمىگىلى ئۇزۇن بولدى: it has been long since seeing.
      'in-order-to' => not.isEmpty ? 'in order to [base]' : 'since not [ing]',
      'because' => 'because of $not[ing]',
      'until' => 'until $not[ing]',
      'while' => 'while $not[ing]',
      'enough-to' => 'enough ${not}to [base]',
      _ => null,
    };
    return label == null ? null : verbLabel(label, verb);
  }

  if (left.first == 'agent-noun') {
    return left.length == 1 && has.isEmpty
        ? verbLabel('one who [present]', verb)
        : null;
  }
  // باققانمۇسىز: "have you looked?"
  if (left.length == 5 &&
      left.sublist(0, 4).join(' ') == 'participle past is question' &&
      !can &&
      !doing) {
    final who = _persons[left.last];
    return who == null
        ? null
        : verbLabel('${who.has} ${who.name} $not[perfect]~?', verb,
            reflexive: (who.own, who.self));
  }
  // يېگەندىن كېيىن: "after having eaten".
  if (left.join(' ') == 'participle past ablative' && !can && !doing) {
    return verbLabel('${not}having [perfect]', verb);
  }
  if (left.first == 'participle') return _participle(verb, left, has);
  final who = _persons[left.last];
  if (who == null) return null;
  final name = who.name, be = '$verb '.startsWith('to be ');
  final now = be
      ? who.am
      : who.third
          ? '[present]'
          : '[base]';
  final past = can
      ? 'could $not[base]'
      : doing
          ? '${who.was} $not[ing]'
          : be
              ? '${who.was} $not'.trim()
              : not.isEmpty
                  ? '[past]'
                  : 'did not [base]';
  String present({bool future = true}) => can
      ? (not.isEmpty ? 'can [base]' : 'cannot [base]')
      : doing
          ? '${who.am} $not[ing]'
          : [
              not.isEmpty
                  ? now
                  : be
                      ? '${who.am} not'
                      : '${who.does} not${future ? '' : ' [base]'}',
              if (future) 'will $not[base]',
            ].join(', ');
  final plain = !can && !doing;
  final label = switch (left.sublist(0, left.length - 1).join(' ')) {
    'past' => '$name $past',
    'past when' => 'when $name $past',
    'be-doing' when !can => '$name ${who.am} $not[ing]',
    'optative' when plain => 'may $name $not[base]',
    'past reported' => 'apparently $name $past',
    'present-future' => '$name ${present()}',
    'present-future reported' => 'apparently $name ${present()}',
    'present-future question' when !can =>
      doing ? '${who.am} $name $not[ing]~?' : 'will $name $not[base]~?',
    'present-future question' => 'can $name $not[base]~?',
    'past-habitual' => can || doing
        ? '$name $past'
        : not.isEmpty
            ? '$name used to [base]'
            : '$name did not use to [base]',
    'past-perfect' when !can =>
      '$name ${who.has} $not${doing ? 'been [ing]' : '[perfect]'}',
    'pluperfect' when !can =>
      '$name had $not${doing ? 'been [ing]' : '[perfect]'}',
    'conditional' => 'if $name ${present(future: false)}',
    'future-possible' ||
    'future-possible old-form' when plain =>
      '$name may $not[base]',
    'intention' when plain => not.isEmpty
        ? '$name intend${who.third ? 's' : ''} to [base]'
        : '$name ${who.does} not intend to [base]',
    'imperative' when plain => switch (left.last) {
        '2sg' || '2pl' => not.isEmpty ? '[base]~!' : 'do not [base]~!',
        '2sg-polite' ||
        '2sg-honorific' =>
          not.isEmpty ? 'please [base]' : 'please do not [base]',
        _ => 'let ${who.object} $not[base]',
      },
    _ => null,
  };
  return label == null
      ? null
      : verbLabel(label, verb, reflexive: (who.own, who.self));
}

/// كەلگەندە "when … came", كەلگەنلىكىنى "that he/she/it came". A bare participle can
/// be "who wrote" or "that was written", so both are given.
String? _participle(String verb, List<String> left, Set<String> has) {
  if (left.length < 2) return null;
  final future = left[1] != 'past';
  if (future && left[1] != 'present-future') return null;
  String? clause(String person) =>
      _said(verb, [future ? 'present-future' : 'past', person], has);
  final rest = left.sublist(2);
  final ofFact = rest.isNotEmpty && rest.first == 'having-or-being';
  if (ofFact) rest.removeAt(0);
  final person = rest.isEmpty
      ? null
      : const {
          'my': '1sg',
          'our': '1pl',
          'your': '2sg',
          'your-polite': '2sg',
          'your-plural': '2pl',
          'his-her-its-their': '3',
        }[rest.first];
  if (person != null) rest.removeAt(0);
  final end = rest.join(' ');
  final said = clause(person ?? '3');
  if (said == null) return null;
  if (person != null) {
    return switch (end) {
      '' || 'accusative' => ofFact ? 'that $said' : 'what/that $said',
      'locative' when !ofFact => 'when $said',
      'ablative' when ofFact => 'because $said',
      _ => null,
    };
  }
  if (ofFact) return null;
  final open = said.replaceFirst('he/she/it', '…');
  if (end == 'locative' && !future) return 'when $open';
  if (end == 'like') return 'as if $open';
  if (end == 'plural') {
    final many = _said(verb, [left[1], '1pl'], has);
    return many == null ? null : 'those who ${many.replaceFirst('we ', '')}';
  }
  if (end.isNotEmpty) return null;
  final active = said.replaceFirst('he/she/it', 'who/that');
  // "come", "stand up" and "be late" are done to nothing.
  final alone = verb.split(' ').length > 2 ||
      const {
        'to be', 'to go', 'to come', 'to remain', 'to stand', 'to sit', //
        'to lie', 'to die', 'to fall', 'to enter', 'to live', 'to sleep',
        'to walk', 'to run', 'to arrive', 'to become', 'to cry', 'to laugh',
        'to stay', 'to look', 'to work', 'to stop', 'to happen', 'to appear',
        'to return', 'to wait', 'to shine', 'to swim', 'to burn', 'to rise',
        'to flow', 'to shake', 'to tremble', 'to freeze', 'to rot',
      }.contains(verb);
  if (alone || has.isNotEmpty) return active;
  return '$active; ${verbLabel(future ? 'to be [perfect]' : '[perfect]', verb)}';
}
