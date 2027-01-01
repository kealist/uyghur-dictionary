/// Puts an English meaning into the forms the tables show: "to write" gives
/// "I wrote", and "city" gives "from their cities".
library;

/// Verbs whose past is not made with -ed: the past, then the form after "has"
/// when it differs.
const _irregular = {
  'be': 'was been', 'arise': 'arose arisen', 'awake': 'awoke awoken',
  'bear': 'bore borne', //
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
  if (verb == 'be') return 'is';
  if (verb == 'have') return 'has';
  if (_consonantY.hasMatch(verb)) {
    return '${verb.substring(0, verb.length - 1)}ies';
  }
  return RegExp(r'(s|x|z|ch|sh|o)$').hasMatch(verb) ? '${verb}es' : '${verb}s';
}

/// What a label of the verb table becomes with the verb "to be".
const _be = {
  'I [past]': 'I was',
  'you [past] (polite)': 'you were (polite)',
  'I did not [base]': 'I was not',
  'do you [base]~? (polite)': 'are you~? (polite)',
  'we [past]': 'we were',
  'they [past]': 'they were',
  'I [base], will [base]': 'I am, will be',
  'he or she [present], will [base]': 'he or she is, will be',
  'he or she does not [base]': 'he or she is not',
  'he or she has [perfect]': 'he or she has been',
  'apparently he or she [past]': 'apparently he or she was',
  'if we [base]': 'if we are',
  'I do not [base], will not [base]': 'I am not, will not be',
  'if I [base]': 'if I am',
  'if I do not [base]': 'if I am not',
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
      // "I went", not "I went to"; but "I got used to".
      return plain.replaceFirstMapped(
          RegExp(r'^(to \S+) (to|at)$'), (m) => m[1]!);
    }
  }
  return null;
}

/// What "one's" and "oneself" become after the subject of [label].
(String, String) _reflexive(String label) => label.startsWith('I ')
    ? ('my', 'myself')
    : RegExp(r"^(we|if we|let's) ").hasMatch(label)
        ? ('our', 'ourselves')
        : RegExp('^(please|you|do you) ').hasMatch(label)
            ? ('your', 'yourself')
            : label.startsWith('[')
                ? ("one's", 'oneself')
                : ('their', 'themselves');

/// A label of the verb table, such as "I [past]", with [verb], such as
/// "to lose one's way": "I lost my way". The rest of [verb] goes where the label has
/// a "~", or else at its end; [reflexive] is what "one's" and "oneself" become.
String verbLabel(String label, String verb, {(String, String)? reflexive}) {
  final words = verb.split(' ').skip(1).toList();
  final first = words.removeAt(0);
  var rest = words.isEmpty ? '' : ' ${words.join(' ')}';
  final (own, self) = reflexive ?? _reflexive(label);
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
  final kind = slot.allMatches(label).lastOrNull?[1] ?? 'past';
  rest = rest.replaceFirstMapped(RegExp(r' (and|or) (act|dance|pant|cry)\b'),
      (m) => ' ${m[1]} ${form(kind, m[2]!)}');
  if (filled.contains('~')) return filled.replaceFirst('~', rest);
  // The rest of the phrase follows the verb, before a note: "writing (noun)".
  final note = RegExp(r' \([a-z]+\)$').firstMatch(filled);
  return note == null
      ? '$filled$rest'
      : filled.substring(0, note.start) + rest + note[0]!;
}

const _oddPlurals = {
  'man': 'men', 'woman': 'women', 'child': 'children', 'person': 'people', //
  'foot': 'feet', 'tooth': 'teeth', 'goose': 'geese', 'mouse': 'mice',
  'louse': 'lice', 'ox': 'oxen', 'wife': 'wives', 'knife': 'knives',
  'life': 'lives', 'calf': 'calves', 'half': 'halves', 'wolf': 'wolves',
  'loaf': 'loaves', 'shelf': 'shelves', 'thief': 'thieves',
  'scarf': 'scarves', 'hoof': 'hooves', 'leaf': 'leaves', 'sheep': 'sheep',
  'men': 'men', 'women': 'women', 'children': 'children',
  'teeth': 'teeth', 'deer': 'deer', 'fish': 'fish', 'people': 'people',
  'cattle': 'cattle',
  'species': 'species', 'series': 'series', 'atlas': 'atlases',
  'gas': 'gases', 'lens': 'lenses', 'canvas': 'canvases',
  'potato': 'potatoes', 'tomato': 'tomatoes', 'hero': 'heroes',
  'echo': 'echoes', 'rhinoceros': 'rhinoceroses', 'thermos': 'thermoses',
  'pancreas': 'pancreases', 'crisis': 'crises', 'oasis': 'oases',
  'thesis': 'theses', 'analysis': 'analyses', 'basis': 'bases',
  'diagnosis': 'diagnoses',
};

/// Words in -man that are no compounds of "man".
const _notMen = {
  'human', 'german', 'shaman', 'talisman', 'ottoman', 'turkmen', 'naiman', //
  'laghman', 'musamman', 'balaman', 'roman', 'caiman',
};

/// Endings of words that seldom have a plural, or are no nouns: "happiness",
/// "geology", "weaving", "measured", "vilely".
final _noPlural = RegExp(r'(ness|ism|ics|hood|ing|logy|graphy|metry|nomy|istry|'
    r'ity|ly|ed|is|chaos|asbestos|alas|news|rabies|diabetes|cash|chess|'
    r'poetry|bravery|slavery|poverty|far|worn|spread|most|this|given|'
    r'blood|sweat|peace)$|^be$');

/// Words with one of those endings that do have a plural.
const _hasPlural = {
  'being', 'blessing', 'building', 'ceiling', 'drawing', 'dwelling', //
  'engraving', 'evening', 'feeling', 'fledgling', 'gathering', 'greeting',
  'hanging', 'king', 'lining', 'meaning', 'meeting', 'misunderstanding',
  'morning', 'opening', 'outing', 'painting', 'pudding', 'railing', 'ring',
  'sapling', 'saying', 'sibling', 'spring', 'string', 'swelling', 'swing',
  'thing', 'uprising', 'wedding', 'wing', 'biography', 'city', 'university',
  'activity', 'quality', 'ability', 'nationality', 'facility', 'celebrity',
  'possibility', 'calamity', 'commodity', 'disability', 'speciality',
  'dignity', 'family', 'fly', 'butterfly', 'dragonfly', 'gadfly', 'belly',
  'ally', 'rally', 'bully', 'monopoly', 'assembly', 'bed', 'seed', 'weed',
  'reed', 'shed', 'deed', 'need', 'breed', 'car', 'monastery',
};

/// The plural of a word, or nothing for one such as "happiness".
String? _plural(String word) {
  final low = word.toLowerCase();
  final odd = _oddPlurals[low];
  if (odd != null) return word == low ? odd : null;
  if (low.endsWith('man') && !_notMen.contains(low)) {
    return '${word.substring(0, word.length - 2)}en';
  }
  for (final end in ['child', 'wife', 'foot', 'tooth', 'leaf', 'fish']) {
    if (low.endsWith(end)) {
      return word.substring(0, word.length - end.length) + _oddPlurals[end]!;
    }
  }
  if (_noPlural.hasMatch(low) && !_hasPlural.contains(low)) return null;
  // "Germans", but no "Englishes".
  if (word != low && !RegExp(r'(an|ist|er)$').hasMatch(low)) return null;
  // "trousers" is a plural already.
  if (RegExp(r'[^sui]s$').hasMatch(low)) return word;
  if (_consonantY.hasMatch(low)) {
    return '${word.substring(0, word.length - 1)}ies';
  }
  return RegExp(r'(s|x|z|ch|sh)$').hasMatch(low) ? '${word}es' : '${word}s';
}

final _afterNoun = RegExp(
    r' (of|for|in|with|without|from|to|on|at|by|who|that|which|used|made|paid|nearest|before|after|between|under|over|like|as)( |$)');

/// The first of [meanings] that can stand in the noun table, without its article
/// and notes: "outing" for "an outing (in spring)".
String? tableNoun(List<String> meanings) {
  for (final meaning in meanings) {
    final plain = meaning
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .split(RegExp('[,;:]'))
        .first
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceFirst(RegExp('^(the|an?) ', caseSensitive: false), '');
    // "on close terms", "all of them", "one who abstains" would not fit.
    if (RegExp(r"^[A-Za-zÀ-ɏ][A-Za-zÀ-ɏ' -]*$").hasMatch(plain) &&
        !RegExp(r"^(on|in|at|to|of|by|with|without|out|like|as|all|how|and|both|great many|"
                r"most|some|several|many|few|this|that|these|those|my|our|his|"
                r"her|their|who|time|someone|something|everything|nothing|only|"
                r"living|making one's|day before|day after|downstairs|upstairs|"
                r"one (who|or|of|side|go)|one$|little$|good (many|while|luck|"
                r"morning|evening|night))\b|\b(one|someone)'s\b")
            .hasMatch(plain)) {
      return plain;
    }
  }
  return null;
}

/// "better" for "good", "larger" for "large", "more careful" for "careful".
String? comparative(String word) {
  const odd = {
    'good': 'better', 'bad': 'worse', 'many': 'more', 'much': 'more', //
    'little': 'less', 'far': 'farther', 'few': 'fewer',
  };
  if (odd[word] != null) return odd[word];
  if (word.contains(' ')) return null;
  if (RegExp(r'^[^aeiouy]*[aeiou]+[^aeiouy]+(e|y|le)?$').hasMatch(word) &&
      !word.endsWith('ed')) {
    if (_consonantY.hasMatch(word)) {
      return '${word.substring(0, word.length - 1)}ier';
    }
    return word.endsWith('e') ? '${word}r' : '${_doubled(word)}er';
  }
  return 'more $word';
}

const _pronouns = {
  'who': 'whom', 'I': 'me', 'he': 'him, her, it', 'she': 'her', 'we': 'us',
  'they': 'them', //
};

/// What stands for a word of class [pos] in the noun table, and whether it goes
/// without an article: "city", but "red one" for an adjective and "me" for "I".
(String, bool)? tableWord(String pos, List<String> meanings) {
  switch (pos) {
    case 'noun' || 'name' || 'numeral':
      final noun = tableNoun(meanings);
      // Of many names only "a man's name" is known.
      return noun == null || noun.length < 2 || noun.endsWith(' name')
          ? null
          : (noun, pos != 'noun' || noun == 'God');
    case 'adjective':
      for (final meaning in meanings) {
        final plain = tableNoun([meaning]);
        if (plain != null &&
            !_afterNoun.hasMatch(plain) &&
            !RegExp(r'^(be|too|mutually)\b| (one|then|of)$').hasMatch(plain) &&
            plain.split(' ').length < 4) {
          return ('$plain one', false);
        }
      }
    case 'pronoun' when meanings.isNotEmpty:
      final plain = meanings.first.split(RegExp('[,;(]')).first.trim();
      if (!plain.endsWith(' of')) return (_pronouns[plain] ?? plain, true);
  }
  return null;
}

/// A label of the noun table, such as "from the …", with [noun] in it: "from the
/// city". With [name] there is no article: "from Kashgar".
String nounLabel(String label, String noun, {bool name = false}) {
  if (!label.contains('plural')) {
    final filled = label.replaceFirst('…', noun);
    return name ? filled.replaceFirst(RegExp('the |any '), '') : filled;
  }
  if (noun == '…') return label;
  final cut = _afterNoun.firstMatch(noun)?.start ?? noun.length;
  final words = noun.substring(0, cut).split(' ');
  // "person who gives nicknames" would need its verb changed too.
  if (RegExp(r' (who|that|which) | of$').hasMatch(noun) ||
      words.length > 2 && !words.contains('and') && words.last != 'one') {
    return label;
  }
  // "gardens and orchards"
  for (final (i, word) in words.indexed.toList()) {
    if (i < words.length - 1 && words[i + 1] != 'and') continue;
    final plural = _plural(word);
    if (plural == null || name) return label;
    words[i] = plural;
  }
  final plural = words.join(' ') + noun.substring(cut);
  return label == 'plural'
      ? '$plural (plural)'
      : label.replaceFirst('… (plural)', plural);
}
