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
};

/// What a word of class [pos] means with the endings named by [tags], or nothing
/// when English has no short way to say it: يازغان is "who wrote" as well as "that
/// was written".
String? glossOf(String pos, List<String> meanings, List<String> tags) {
  final endings = [...tags]..remove('old-spelling');
  if (endings.isEmpty) return null;
  if (pos != 'verb') {
    if (tableWord(pos, meanings) case (final word, final bare)) {
      return _noun(word, endings, bare: bare, owned: pos != 'pronoun');
    }
    return null;
  }
  final verb = tableVerb(meanings);
  return verb == null ? null : _verb(verb, endings);
}

String? _noun(String word, List<String> endings,
    {required bool bare, bool owned = true}) {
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
    if (!owned) return null;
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
    } else if (const {'ability', 'negative', 'progressive'}.contains(next)) {
      has.add(next);
    } else {
      break;
    }
    left.removeAt(0);
  }
  if (left.isEmpty) return null;
  final can = has.contains('ability'), doing = has.contains('progressive');
  final not = has.contains('negative') ? 'not ' : '';
  if (can && doing) return null;

  if (left.first == 'verbal-noun') {
    if (can || doing) return null;
    final name = verbLabel('$not[ing]', verb);
    return left.length == 1 ? name : _noun(name, left.sublist(1), bare: true);
  }
  if (left.first == 'converb' && left.length == 2) {
    if (doing) return null;
    if (can) {
      return left.last == 'and-then' && not.isNotEmpty
          ? verbLabel('without being able to [base]', verb)
          : null;
    }
    final label = switch (left.last) {
      'and-then' => not.isEmpty ? '[ing]~, and then …' : 'without [ing]',
      'in-order-to' => 'in order ${not}to [base]',
      'because' => 'because of $not[ing]',
      'until' => 'until $not[ing]',
      'while' => 'while $not[ing]',
      'enough-to' => 'enough ${not}to [base]',
      _ => null,
    };
    return label == null ? null : verbLabel(label, verb);
  }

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
    'past reported' => 'apparently $name $past',
    'present-future' => '$name ${present()}',
    'present-future reported' => 'apparently $name ${present()}',
    'present-future question' when !can =>
      doing ? '${who.am} $name $not[ing]~?' : 'will $name $not[base]~?',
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
    'future-possible' when plain => '$name may $not[base]',
    'intention' when plain => not.isEmpty
        ? '$name intend${who.third ? 's' : ''} to [base]'
        : '$name ${who.does} not intend to [base]',
    // "Be written!" is said to nobody.
    'imperative' when plain && endings.first != 'passive' => switch (
          left.last) {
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
