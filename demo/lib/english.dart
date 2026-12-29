/// Puts an English verb into the forms the verb table shows: "to write" gives
/// "I wrote", "he or she is writing".
library;

/// Verbs whose past is not made with -ed: the past, then the form after "has"
/// when it differs.
const _irregular = {
  'arise': 'arose arisen', 'awake': 'awoke awoken', 'bear': 'bore borne', //
  'beat': 'beat beaten', 'become': 'became become', 'begin': 'began begun',
  'bend': 'bent', 'bet': 'bet', 'bind': 'bound', 'bite': 'bit bitten',
  'bleed': 'bled', 'blow': 'blew blown', 'break': 'broke broken',
  'breed': 'bred', 'bring': 'brought', 'build': 'built', 'burst': 'burst',
  'buy': 'bought', 'cast': 'cast', 'catch': 'caught',
  'choose': 'chose chosen', 'cling': 'clung', 'come': 'came come',
  'cost': 'cost', 'creep': 'crept', 'cut': 'cut', 'deal': 'dealt',
  'dig': 'dug', 'do': 'did done', 'draw': 'drew drawn',
  'drink': 'drank drunk', 'drive': 'drove driven', 'eat': 'ate eaten',
  'fall': 'fell fallen', 'feed': 'fed', 'feel': 'felt', 'fight': 'fought',
  'find': 'found', 'flee': 'fled', 'fling': 'flung', 'fly': 'flew flown',
  'forbid': 'forbade forbidden', 'foresee': 'foresaw foreseen',
  'foretell': 'foretold', 'forget': 'forgot forgotten',
  'forgive': 'forgave forgiven', 'freeze': 'froze frozen', 'get': 'got',
  'give': 'gave given', 'go': 'went gone', 'grind': 'ground',
  'grow': 'grew grown', 'hang': 'hung', 'have': 'had', 'hear': 'heard',
  'hide': 'hid hidden', 'hit': 'hit', 'hold': 'held', 'hurt': 'hurt',
  'keep': 'kept', 'kneel': 'knelt', 'know': 'knew known', 'lay': 'laid',
  'lead': 'led', 'leave': 'left', 'lend': 'lent', 'let': 'let',
  'lie': 'lay lain', 'light': 'lit', 'lose': 'lost', 'make': 'made',
  'mean': 'meant', 'meet': 'met', 'misunderstand': 'misunderstood',
  'mow': 'mowed mown', 'overcome': 'overcame overcome',
  'overtake': 'overtook overtaken', 'pay': 'paid', 'put': 'put',
  'read': 'read', 'rebuild': 'rebuilt', 'repay': 'repaid',
  'rid': 'rid', 'ride': 'rode ridden', 'ring': 'rang rung',
  'rise': 'rose risen', 'run': 'ran run', 'say': 'said',
  'see': 'saw seen', 'seek': 'sought', 'sell': 'sold', 'send': 'sent',
  'set': 'set', 'sew': 'sewed sewn', 'shake': 'shook shaken',
  'shear': 'sheared shorn', 'shed': 'shed', 'shine': 'shone',
  'shoe': 'shod', 'shoot': 'shot', 'show': 'showed shown',
  'shrink': 'shrank shrunk', 'shut': 'shut', 'sing': 'sang sung',
  'sink': 'sank sunk', 'sit': 'sat', 'sleep': 'slept', 'slide': 'slid',
  'slit': 'slit', 'speak': 'spoke spoken', 'speed': 'sped',
  'spend': 'spent', 'spin': 'spun', 'spit': 'spat', 'split': 'split',
  'spread': 'spread', 'spring': 'sprang sprung', 'stand': 'stood',
  'steal': 'stole stolen', 'stick': 'stuck', 'sting': 'stung',
  'stink': 'stank stunk', 'stride': 'strode stridden', 'strike': 'struck',
  'strive': 'strove striven', 'swear': 'swore sworn', 'sweep': 'swept',
  'swell': 'swelled swollen', 'swim': 'swam swum', 'swing': 'swung',
  'take': 'took taken', 'teach': 'taught', 'tear': 'tore torn',
  'tell': 'told', 'think': 'thought', 'throw': 'threw thrown',
  'thrust': 'thrust', 'tread': 'trod trodden', 'understand': 'understood',
  'undertake': 'undertook undertaken', 'upset': 'upset',
  'wake': 'woke woken', 'wear': 'wore worn', 'weave': 'wove woven',
  'wed': 'wed', 'weep': 'wept', 'win': 'won', 'wind': 'wound',
  'withdraw': 'withdrew withdrawn', 'withstand': 'withstood',
  'wring': 'wrung', 'write': 'wrote written',
};

/// Longer verbs that double their last letter, as short ones do: "admitted".
const _doubling = {
  'admit', 'omit', 'permit', 'commit', 'submit', 'prefer', 'refer', 'infer', //
  'confer', 'occur', 'regret', 'forget', 'forbid', 'begin', 'kidnap', 'upset',
  'worship', 'equip',
};

String _doubled(String verb) {
  if (RegExp(r'[aeiou]c$').hasMatch(verb)) return '${verb}k';
  final plain = verb.replaceAll('qu', 'q');
  final short = RegExp(r'^[^aeiou]*[aeiouy][^aeiouywx]$').hasMatch(plain);
  final long = RegExp(r'[^aeiou][aeiou]l$').hasMatch(plain);
  return short || long || _doubling.contains(verb)
      ? verb + verb[verb.length - 1]
      : verb;
}

final _consonantY = RegExp(r'[^aeiou]y$');

String _past(String verb, {bool perfect = false}) {
  final own = _irregular[verb]?.split(' ');
  if (own != null) return perfect ? own.last : own.first;
  if (verb.endsWith('e')) return '${verb}d';
  if (_consonantY.hasMatch(verb)) {
    return '${verb.substring(0, verb.length - 1)}ied';
  }
  return '${_doubled(verb)}ed';
}

String _ing(String verb) {
  if (verb.endsWith('ie')) return '${verb.substring(0, verb.length - 2)}ying';
  if (RegExp(r'[^eoy]e$').hasMatch(verb) && verb != 'be') {
    return '${verb.substring(0, verb.length - 1)}ing';
  }
  return '${_doubled(verb)}ing';
}

String _present(String verb) {
  if (verb == 'have') return 'has';
  if (_consonantY.hasMatch(verb)) {
    return '${verb.substring(0, verb.length - 1)}ies';
  }
  return RegExp(r'(s|x|z|ch|sh|o)$').hasMatch(verb) ? '${verb}es' : '${verb}s';
}

/// What a label of the verb table becomes with the verb "to be".
const _be = {
  'I [past]': 'I was',
  'we [past]': 'we were',
  'they [past]': 'they were',
  'I [base], will [base]': 'I am, will be',
  'he or she [present], will [base]': 'he or she is, will be',
  'he or she does not [base]': 'he or she is not',
  'he or she has [perfect]': 'he or she has been',
  'apparently he or she [past]': 'apparently he or she was',
  'if we [base]': 'if we are',
};

/// The first of [meanings] that can be put through the forms, without its notes:
/// "to load" for "to load (a gun)". "I greeted each other" is no English.
String? tableVerb(List<String> meanings) {
  // "I lied", not "I lay".
  if (meanings.contains('to tell lies')) return 'to tell lies';
  for (final meaning in meanings) {
    final plain = meaning
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .split(RegExp('[,;]'))
        .first
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (RegExp(r'^to [a-z]').hasMatch(plain) &&
        !RegExp(r'^to (almost|not)\b|each other|one another').hasMatch(plain)) {
      return plain;
    }
  }
  return null;
}

/// A label of the verb table, such as "I [past]", with [verb], such as
/// "to lose one's way": "I lost my way".
String verbLabel(String label, String verb) {
  final words = verb.split(' ').skip(1).toList();
  final first = words.removeAt(0);
  var rest = words.isEmpty ? '' : ' ${words.join(' ')}';
  final (own, self) = label.startsWith('I ')
      ? ('my', 'myself')
      : RegExp(r"^(we|if we|let's) ").hasMatch(label)
          ? ('our', 'ourselves')
          : label.startsWith('please')
              ? ('your', 'yourself')
              : label.startsWith('[')
                  ? ("one's", 'oneself')
                  : ('their', 'themselves');
  rest = rest
      .replaceAll(RegExp(r"\bone's\b"), own)
      .replaceAll(RegExp(r'\boneself\b'), self);
  String form(String kind, String verb) => switch (kind) {
        'past' => _past(verb),
        'perfect' => _past(verb, perfect: true),
        'present' => _present(verb),
        'ing' => _ing(verb),
        _ => verb,
      };
  final slot = RegExp(r'\[([a-z]+)\]');
  final template = first == 'be' ? _be[label] ?? label : label;
  final filled = template.replaceAllMapped(slot, (m) => form(m[1]!, first));
  // "to puff and pant": both verbs change.
  final kind = slot.allMatches(label).last[1]!;
  rest = rest.replaceFirstMapped(RegExp(r' (and|or) (act|dance|pant|cry)\b'),
      (m) => ' ${m[1]} ${form(kind, m[2]!)}');
  // The rest of the phrase follows the verb, before a note: "writing (noun)".
  final note = RegExp(r' \([a-z]+\)$').firstMatch(filled);
  return note == null
      ? '$filled$rest'
      : filled.substring(0, note.start) + rest + note[0]!;
}
