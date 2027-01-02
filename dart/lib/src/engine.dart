// Port of js/src/engine.js. Keep the two in step; tests/cases.json and
// tools/parity.sh check that they agree.
import 'dart:math' show max, min;

import 'scripts.dart';

// The sound rules, from js/src/sound.js. That file explains the letters and
// fields used in the endings.
const _vowels = 'aeouöüéi';
const _rounded = 'ouöü';
// b and d are said p and t at the end of a syllable, so they count: كىتابقا.
const _voiceless = 'ptkqcšsxfhbd';
const _losesL = {'kel', 'qal', "'al", 'bol', 'qil', 'wal', 'sal'};

bool _isVowel(String ch) => ch.isNotEmpty && _vowels.contains(ch);

String _last(String s) => s.isEmpty ? '' : s[s.length - 1];

String _beforeLast(String s) => s.length < 2 ? '' : s[s.length - 2];

int _countVowels(String s) {
  var n = 0;
  for (var i = 0; i < s.length; i++) {
    if (_isVowel(s[i])) n++;
  }
  return n;
}

String _lastVowel(String s) {
  for (var i = s.length - 1; i >= 0; i--) {
    if (_isVowel(s[i])) return s[i];
  }
  return '';
}

/// What each symbol can begin with. An a or e may still weaken to i or é.
const _sounds = {
  'A': 'aeié',
  'a': 'aeié',
  'e': 'aeié',
  'U': 'uü',
  'I': 'iuü',
  'Q': 'qk',
  'D': 'dt',
  'H': 'ğq',
  'G': 'ğgqk',
};

String? _firstLetters(String form, {required bool vowel}) {
  var at = 0, first = '';
  if (form.startsWith('(')) {
    final linksVowels = 'AIUi'.contains(form[1]);
    if (linksVowels != vowel) return _sounds[form[1]] ?? form[1];
    if (linksVowels) first = 'y'; // dé-yi-š, su-yu-m
    at = 3;
  }
  if (at >= form.length) return null;
  final ch = form[at];
  if (ch == 'Y') return first + (vowel ? 'y' : 'i');
  if (ch == 'Z') return first + (vowel ? 'y' : _sounds['A']!);
  return first + (_sounds[ch] ?? ch);
}

/// The letters that each place of an ending can hold, after a linking letter if it has one.
List<String> _places(String form, {required bool vowel, required bool root}) {
  var letters = form;
  if (form.startsWith('(')) {
    final linksVowels = 'AIUi'.contains(form[1]);
    letters = (linksVowels != vowel ? form[1] : '') + form.substring(3);
  }
  // The l of -wal- is lost in some forms.
  if (root && letters.endsWith('l')) {
    letters = letters.substring(0, letters.length - 1);
  }
  return [
    for (final ch in letters.split(''))
      _sounds[ch] ?? const {'Y': 'yi', 'Z': 'yaeié'}[ch] ?? ch,
  ];
}

/// One ending in the grammar, and where it leads.
class _Arc {
  _Arc(Map<String, dynamic> json)
      : form = json['form'] as String,
        tags = [
          ...(json['tags'] as List).cast<String>(),
          ...((json['add'] as List?) ?? const []).cast<String>(),
        ],
        to = json['to'] as String?,
        harmony = json['harmony'] as String?,
        after = json['after'] as String?,
        voice = json['voice'] as String?,
        keep = json['keep'] as String?,
        possessive = json['poss'] == true,
        long = json['long'] == true,
        raise = json['raise'] == true,
        root = json['root'] == true,
        drop = json['drop'] == true,
        hold = json['hold'] == true,
        isFinal = json['final'] == true,
        afterConsonant = _firstLetters(json['form'] as String, vowel: false),
        afterVowel = _firstLetters(json['form'] as String, vowel: true),
        linked = RegExp(r'^\([AIUi]').hasMatch(json['form'] as String),
        placesAfterConsonant = _places(json['form'] as String,
            vowel: false, root: json['root'] == true),
        placesAfterVowel = _places(json['form'] as String,
            vowel: true, root: json['root'] == true);

  /// The letters the ending can begin with; null if it may add nothing.
  final String? afterConsonant, afterVowel;

  /// The letters that each place of the ending can hold.
  final List<String> placesAfterConsonant, placesAfterVowel;

  /// Starts with a linking vowel, which becomes y after some vowels.
  final bool linked;

  final String form;
  final List<String> tags;
  final String? to, harmony, after, voice, keep;
  final bool possessive, long, raise, root, drop, hold, isFinal;
}

/// A word so far, and what decides how the next ending joins it.
class _State {
  _State(this.text,
      {required this.front,
      required this.fixed,
      required this.short,
      required this.pos,
      required this.root});

  factory _State.stem(_Word word) => _State(
        word.code,
        front: word.harmony == 'front',
        fixed: word.fixed,
        short: word.short,
        pos: word.pos,
        root: max(word.root, word.code.lastIndexOf(' ') + 1),
      );

  final String text, pos;

  /// The stem used before a possessive vowel (ئورۇن → ئورن).
  final String? short;
  final bool front, fixed;

  /// Where the last word or auxiliary verb starts.
  final int root;

  late final bool _isShort = _countVowels(text.substring(root)) == 1;

  /// de- "say" and ye- "eat".
  late final bool _isSayOrEat =
      pos == 'verb' && (_last(text) == 'e' || _last(text) == 'é') && _isShort;

  /// su "water" becomes süy- before a possessive.
  bool get _isWater => pos == 'noun' && _last(text) == 'u' && _isShort;

  bool get _losesItsL => _losesL.contains(text.substring(root));

  /// The start that this state shares with every form made from it.
  String get stableStart {
    var end = text.length;
    final other = short;
    if (other != null) {
      var same = 0;
      while (same < end && same < other.length && text[same] == other[same]) {
        same++;
      }
      end = same;
    }
    void atMost(int length) {
      if (length < end) end = length;
    }

    if (_isSayOrEat || _isWater) atMost(text.length - 1);
    if (!fixed) {
      final last = _last(text), vowel = _beforeLast(text);
      if (last == 'a' || last == 'e') {
        atMost(text.length - 1);
      } else if (!_isVowel(last) && (vowel == 'a' || vowel == 'e')) {
        atMost(text.length - 2);
      }
    }
    if (pos == 'verb' && _losesItsL) atMost(text.length - 1);
    return text.substring(0, end);
  }

  /// A quick look before joining: can the letters of the ending stand at the start of
  /// one of [rests], what the words being read have next?
  bool mayFit(_Arc arc, List<String> rests) {
    final last = _last(text);
    // These change the length of the stem, so the ending starts somewhere else.
    if (arc.drop || (arc.possessive && (short != null || last == 'u'))) {
      return true;
    }
    final vowel = _isVowel(last);
    final places = vowel ? arc.placesAfterVowel : arc.placesAfterConsonant;
    bool fits(String rest) {
      if (vowel && arc.linked && rest.startsWith('y')) return true; // dé-yi-š
      if (rest.length < places.length) return false;
      for (var i = 0; i < places.length; i++) {
        if (!places[i].contains(rest[i])) return false;
      }
      return true;
    }

    return rests.any(fits);
  }

  bool allows(_Arc arc) {
    if (arc.drop && !_losesItsL) return false;
    if (arc.hold && (fixed || !text.endsWith('iye'))) return false;
    final last = _last(text), afterVowel = _isVowel(last);
    if (arc.after == 'C' && afterVowel) return false;
    if (arc.after == 'V' && !afterVowel) return false;
    final after = arc.after;
    if (after != null && after.length > 1 && !text.endsWith(after))
      return false;
    // -n- after l (él-in, bašla-n), -l- after the rest (yéz-il, oqu-l).
    bool nearL() => last == 'l' || (afterVowel && _beforeLast(text) == 'l');
    bool takesT() =>
        afterVowel ? !_isSayOrEat : !_isShort && (last == 'r' || last == 'y');
    return switch (arc.voice) {
      null => true,
      'n' => nearL(),
      'l' => !nearL(),
      't' => takesT(),
      'dur' => !afterVowel && !takesT(),
      'ur' => _isShort && (last == 'c' || last == 'š'),
      'guz' => _isSayOrEat ||
          (!afterVowel && (_isShort || last == 't' || last == 'r')),
      _ => false,
    };
  }

  /// Joins one ending, applying harmony, assimilation and vowel weakening.
  _State attach(_Arc arc) {
    if (arc.form.isEmpty) {
      return arc.hold
          ? _State(text,
              front: front, fixed: true, short: short, pos: pos, root: root)
          : this;
    }
    var stem = text, isFront = front;
    final other = short;
    if (arc.possessive && other != null) {
      stem = other;
      isFront = isFront || stem.contains('ü') || stem.contains('ö');
    } else if (arc.possessive && _isWater) {
      stem = '${stem.substring(0, stem.length - 1)}üy';
      isFront = true;
    }
    if (arc.drop) stem = stem.substring(0, stem.length - 1);

    final ending = _spell(arc, stem, isFront);
    stem = _weaken(stem, ending, arc);
    return _State(
      stem + ending,
      front: arc.harmony == null ? isFront : arc.harmony == 'front',
      // Only the last a/e of the stem itself is protected, not that of an ending.
      fixed: fixed && _countVowels(ending) == 0,
      short: null,
      pos: pos,
      root: arc.root ? stem.length + ending.indexOf('w') : root,
    );
  }

  /// The ending as it sounds after a stem.
  String _spell(_Arc arc, String stem, bool front) {
    final form = arc.form;
    var out = '', at = 0;
    if (form.startsWith('(')) {
      final link = form[1], afterVowel = _isVowel(_last(stem));
      at = 3;
      if ('AIUi'.contains(link)) {
        final roundPossessive =
            arc.possessive && stem.isNotEmpty && _rounded.contains(_last(stem));
        if (!afterVowel) {
          out = _soundOf(link, stem, front);
        } else if (roundPossessive || (arc.long && _isSayOrEat)) {
          out = 'y${_soundOf(link, stem, front)}';
        }
      } else if (afterVowel) {
        out = link;
      }
    }
    for (; at < form.length; at++) {
      out += _soundOf(form[at], stem + out, front);
    }
    return out;
  }

  /// One letter of a form as it sounds after the text so far.
  static String _soundOf(String ch, String before, bool front) {
    final last = _last(before);
    final voiceless = last.isNotEmpty && _voiceless.contains(last);
    switch (ch) {
      case 'A':
        return front ? 'e' : 'a';
      case 'U':
        return front ? 'ü' : 'u';
      case 'I':
        final vowel = _lastVowel(before);
        if (vowel.isEmpty || !_rounded.contains(vowel)) return 'i';
        return front ? 'ü' : 'u';
      case 'Q':
        return front ? 'k' : 'q';
      case 'D':
        return voiceless ? 't' : 'd';
      case 'H':
        return voiceless ? 'q' : 'ğ';
      case 'G':
        if (voiceless || last == 'ğ' || last == 'g') {
          return front && last != 'q' ? 'k' : 'q';
        }
        return front ? 'g' : 'ğ';
      case 'Y':
        return _isVowel(last) ? 'y' : 'i';
      case 'Z':
        return _isVowel(last)
            ? 'y'
            : front
                ? 'e'
                : 'a';
      default:
        return ch;
    }
  }

  /// a and e weaken when the ending leaves them in an open syllable:
  /// bala → bali-lar, baš → béš-i.
  String _weaken(String stem, String ending, _Arc arc) {
    final last = _last(stem);
    final first = ending.isEmpty ? '' : ending[0];
    final opens = !_isVowel(first) && ending.length > 1 && _isVowel(ending[1]);
    if (_isSayOrEat) {
      return stem.substring(0, stem.length - 1) +
          (opens && arc.keep != 'open' ? 'é' : 'e');
    }
    if (fixed || arc.drop) return stem;

    final isShort =
        _countVowels(root < stem.length ? stem.substring(root) : '') == 1;
    if (last == 'a' || last == 'e') {
      if (isShort || arc.keep == 'open' || !(opens || arc.raise)) return stem;
      return '${stem.substring(0, stem.length - 1)}i';
    }
    final vowel = _beforeLast(stem);
    if (_isVowel(last) ||
        !(vowel == 'a' || vowel == 'e') ||
        !_isVowel(first) ||
        arc.keep == 'closed') {
      return stem;
    }
    final start = stem.substring(0, stem.length - 2);
    if (!isShort) return '${start}i$last';
    // In a short word e always weakens, a only before i, and not in the present: bar-idu.
    if (vowel == 'e' || (first == 'i' && !arc.form.startsWith('Y'))) {
      return '${start}é$last';
    }
    return stem;
  }
}

class _Word {
  _Word(this.pos, this.code, this.stem, this.harmony, this.json,
      {required this.short, required this.fixed, this.root = 0});

  final String pos, code, stem, harmony;
  final Map<String, dynamic> json;
  final String? short;
  final bool fixed;

  /// Where the last part of the word starts, if it changes like a word of its own.
  final int root;

  /// The word that this irregular form (ماڭا) belongs to (مەن).
  String? get lemma => json['lemma'] as String?;

  /// How common the word is, from 0 to 8.
  int get common => json['common'] as int? ?? 0;
  bool get harmonyGuessed => json['harmonyGuessed'] == true;
  bool get fixedGuessed => json['fixedGuessed'] == true;

  _Word copy({String? short, required bool fixed}) =>
      _Word(pos, code, stem, harmony, json,
          short: short, fixed: fixed, root: root);

  List<String> strings(String key) => List<String>.unmodifiable(
      ((json[key] as List?) ?? const []).cast<String>());
}

/// A dictionary entry.
class Entry {
  const Entry({
    required this.pos,
    required this.lemma,
    required this.latin,
    required this.ipa,
    required this.stem,
    required this.meanings,
    required this.uncertain,
  });

  /// verb, noun, name, adjective, pronoun, determiner, numeral, copula,
  /// conjunction, postposition, adverb, interjection or particle.
  final String pos;

  /// The infinitive of a verb or the bare word, in Arabic script and in Latin letters.
  final String lemma, latin;

  /// A broad phonetic transcription (IPA), worked out from the spelling; empty
  /// for a number in digits.
  final String ipa;
  final String stem;
  final List<String> meanings;

  /// True when the sources do not settle how this word changes, so forms made
  /// from it may be wrong.
  final bool uncertain;
}

/// Some words of the dictionary, and how many there are in all.
class WordPage {
  const WordPage(this.total, this.entries);

  final int total;
  final List<Entry> entries;
}

/// One way to read a conjugated or declined word.
class Reading {
  const Reading(this.entry, this.tags, this.steps, this.stepTags,
      {this.before = ''});

  final Entry entry;
  final List<String> tags;

  /// The word as it grows, one suffix at a time, starting from the stem.
  final List<String> steps;

  /// What each step adds: the tags of its ending, with one list for every step.
  final List<List<String>> stepTags;

  /// In a hyphenated word such as قەلەم-دەپتەرلىرى, the parts before the last (قەلەم).
  final String before;
}

/// A word of a text, or two words that are one entry.
class TextWord {
  const TextWord(this.text, this.start, this.readings);

  /// The word as written in the text, and where it starts there.
  final String text;
  final int start;

  /// Likeliest first; empty if the word is not known.
  final List<Reading> readings;
}

final _arabic = RegExp(r'^[\u0620-\u06ff]+$');

// Between the halves of a word: a hyphen at the end of a line, or one with a space after it.
final _lineEnd = RegExp(r'^(?:\u00ad|[-‐‑\u00ad]\s*[\r\n]\s*)$');
final _halved = RegExp(r'^[-‐‑]\s+$');
final _spaced = RegExp(r'^\s+[-‐‑]\s*$');

/// A word in running text: with hyphens, apostrophes, and numbers such as 1,5.
final _inText = RegExp(
    r"(?!\ufeff)[\p{L}\p{M}\p{N}\u200b-\u200f\u00ad\u2060\ufeff]+(?:(?:['’ʼ‘`\-_‐‑–]|(?<=\p{N})[.,](?=\p{N}))[\p{L}\p{M}\p{N}\u200b-\u200f\u00ad\u2060\ufeff]+)*",
    unicode: true);

/// What is left of the words being read after a state: the letters that can come next,
/// each whole rest, and the endings already found to fit.
class _Left {
  final String next;
  final List<String> rests;
  final Map<String, List<_Arc>> lists;
  const _Left(this.next, this.rests, this.lists);
}

class _Hit {
  _Hit(this.text, this.tags, this.parts);
  final String text;
  final List<String> tags;

  /// The word as it grows, with how many tags it has at each step.
  final List<(String text, int tags)> parts;

  List<List<String>> get stepTags => [
        for (final (i, (_, end)) in parts.indexed)
          tags.sublist(i == 0 ? 0 : parts[i - 1].$2, end),
      ];
}

class UyghurDictionary {
  /// Takes the decoded contents of data/grammar.json, and the "verbs",
  /// "nouns" and "functionWords" lists. [extraMeanings] maps a stem to English meanings, used where the lexicon
  /// has none.
  UyghurDictionary(Map<String, dynamic> grammar, Map<String, dynamic> lexicon,
      {Map<String, List<String>> extraMeanings = const {}})
      : _scripts = Scripts(grammar),
        _startStates = (grammar['start'] as Map).cast<String, String>(),
        _numbers = grammar['numbers'] as Map<String, dynamic>,
        _confused = (grammar['confused'] as List).cast<String>(),
        _alphabet = {
          for (final ch in (grammar['alphabet'] as Map).values)
            if (ch != ' ' && ch != "'") ch as String,
        }.toList(),
        _rare = _ranking(grammar, 'rare'),
        _settled = _ranking(grammar, 'settled'),
        _finishes = _ranking(grammar, 'finishes'),
        _respellings = (grammar['respelled'] as Map).cast<String, String>(),
        _afterHyphen = (grammar['afterHyphen'] as Map).cast<String, String>(),
        _linked = grammar['linked'] as Map<String, dynamic>,
        _idioms = grammar['idioms'] as Map<String, dynamic>,
        _beside = grammar['beside'] as Map<String, dynamic>,
        _nounEndings = _ranking(grammar, 'nounEndings'),
        _guess = (grammar['guess'] as List).cast<String>().toSet(),
        _english = grammar['english'] as Map<String, dynamic>,
        _spellingStages = _stages(grammar['oldSpellings'] as List),
        _slipStages = [
          for (final stage in grammar['slips'] as List) _rulesOf(stage as List),
        ],
        _leftOut = RegExp(grammar['leftOut'] as String, unicode: true),
        _putIn = RegExp(grammar['putIn'] as String, unicode: true),
        _citation = _Arc({'form': grammar['citation'], 'tags': const []}) {
    final states = grammar['states'] as Map<String, dynamic>;
    List<_Arc> expand(String name) => _arcs[name] ??= [
          for (final arc in (states[name] as List).cast<Map<String, dynamic>>())
            if (arc['use'] != null)
              ...expand(arc['use'] as String)
            else
              _Arc(arc),
        ];
    states.keys.forEach(expand);

    Map<String, dynamic> withExtra(Map<String, dynamic> entry) {
      final meanings = entry['meanings'] as List?;
      if (meanings != null && meanings.isNotEmpty) return entry;
      final extra = extraMeanings[entry['stem'] as String];
      if (extra == null || extra.isEmpty) return entry;
      return {...entry, 'meanings': List<String>.unmodifiable(extra)};
    }

    for (final entry
        in (lexicon['verbs'] as List).cast<Map<String, dynamic>>()) {
      _add('verb', withExtra(entry));
    }
    for (final list in ['nouns', 'functionWords']) {
      for (final json in (lexicon[list] as List).cast<Map<String, dynamic>>()) {
        _add(json['pos'] as String, withExtra(json));
      }
    }
  }

  final Scripts _scripts;
  final List<String> _confused, _alphabet;

  /// The endings that a word not in the dictionary may carry.
  final Set<String> _guess;
  final Map<String, String> _startStates;
  final _Arc _citation;
  final Map<String, List<_Arc>> _arcs = {};
  final List<_Word> _words = [];
  final Map<String, List<_Word>> _byStart = {};

  /// Number of words in the dictionary.
  int get size => _words.length;

  // Pairs such as ئاتا-ئانا "parents" are matched like two words, and shown with
  // their hyphen.
  static final _hyphens = RegExp('[-_‐‑–—]+');
  String _open(String word) => word.replaceAll(_hyphens, ' ');
  // Each space becomes the space or hyphen the entry has there: ئۈچ-تۆت يۈز "three or four hundred".
  String _show(String stem, String text) {
    if (!stem.contains('-')) return text;
    final gaps = RegExp('[ -]').allMatches(stem).map((m) => m[0]!).iterator;
    return text.replaceAllMapped(
        ' ', (_) => gaps.moveNext() ? gaps.current : '-');
  }

  void _add(String pos, Map<String, dynamic> json) {
    final stem = json['stem'] as String;
    final short = json['short'] as String?;
    final word = _Word(pos, _encode(stem) ?? _encode(_open(stem))!, stem,
        json['harmony'] as String, json,
        short: short == null ? null : _encode(short) ?? _encode(_open(short)),
        fixed: json['fixed'] == true,
        root: json['root'] as int? ?? 0);
    _words.add(word);
    // Where the lexicon only guesses, the vowel may weaken: list the word under
    // the shorter start.
    final unsure = word.fixedGuessed || word.harmonyGuessed;
    final sure = unsure ? word.copy(short: word.short, fixed: false) : word;
    (_byStart[_State.stem(sure).stableStart] ??= []).add(word);
  }

  String? _encode(String word) => _scripts.encode(word);

  String _decode(String code) => _scripts.decode(code);

  String _stateOf(_Word word) =>
      word.json['start'] as String? ?? _startStates[word.pos]!;

  /// Verbs are listed as infinitives, irregular forms (ماڭا) under their word (مەن).
  String _lemma(_Word word) {
    final lemma = word.lemma;
    if (lemma != null) return _encode(lemma)!;
    return word.pos == 'verb'
        ? _State.stem(word).attach(_citation).text
        : word.code;
  }

  /// One search may meet a word of the lexicon a dozen times, so its entry is made once.
  final _entries = Expando<Entry>();
  Entry _entryOf(_Word word) => _entries[word] ??= _describe(word);

  Entry _describe(_Word verb) {
    final code = _lemma(verb);
    return Entry(
      pos: verb.pos,
      lemma: _show(verb.stem, _decode(code)),
      latin: _show(verb.stem, _scripts.write(code, 'latin')),
      ipa: _scripts.write(code, 'ipa'),
      stem: verb.stem,
      meanings: verb.strings('meanings'),
      uncertain: verb.harmonyGuessed || verb.fixedGuessed,
    );
  }

  /// The endings of a state that fit what is left of the words being read, remembered
  /// by its beginning.
  final Map<String, Map<String, List<_Arc>>> _following = {};
  late final int _longestForm = _arcs.values
      .expand((arcs) => arcs)
      .expand((arc) =>
          [arc.placesAfterVowel.length, arc.placesAfterConsonant.length])
      .reduce((a, b) => a > b ? a : b);

  Map<String, List<_Arc>> _rememberedFor(Set<String> rests) {
    final starts = {
      for (final rest in rests)
        rest.length > _longestForm ? rest.substring(0, _longestForm) : rest,
    }.toList()
      ..sort();
    if (_following.length > 10000) _following.clear();
    return _following[starts.map((start) => '$start,').join()] ??= {};
  }

  List<_Arc> _arcsAfter(String name, _State state, _Left? left) {
    if (left == null) return _arcs[name]!;
    final last = _last(state.text), vowel = _isVowel(last);
    bool fits(String? first) =>
        first == null || left.next.split('').any(first.contains);
    final kind = vowel ? (last == 'u' ? 'u' : 'V') : 'C';
    return left.lists['$name$kind${state.short == null ? '' : 's'}'] ??= [
      for (final arc in _arcs[name]!)
        if ((arc.drop ||
                arc.possessive ||
                fits(vowel ? arc.afterVowel : arc.afterConsonant)) &&
            state.mayFit(arc, left.rests))
          arc,
    ];
  }

  /// Hands every complete form to [found].
  void _walk(
    _State state,
    String name,
    List<String> tags,
    List<(String, int)> parts,
    bool Function(_State state, List<String> tags) keep,
    void Function(_Hit hit) found, [
    // What is left of the words being read, if any are being read.
    _Left Function(_State state)? letters,
  ]) {
    final after = letters?.call(state);
    for (final arc in _arcsAfter(name, state, after)) {
      if (!state.allows(arc)) continue;
      final next = state.attach(arc);
      final nextTags = [...tags, ...arc.tags];
      if (!keep(next, nextTags)) continue;
      // An ending that is not written adds its tags to the last step.
      final written = arc.form.isNotEmpty || parts.isEmpty;
      final nextParts = [
        ...written ? parts : parts.take(parts.length - 1),
        (next.text, nextTags.length),
      ];
      if (arc.isFinal) {
        found(_Hit(next.text, nextTags, nextParts));
      } else {
        _walk(next, arc.to!, nextTags, nextParts, keep, found, letters);
      }
    }
  }

  /// Where the lexicon only guesses, try both; a final a/e follows harmony.
  List<_Word> _options(_Word word) {
    var options = [word];
    // ئەكەل "bring" changes like كەل alone (ئەكېلىپ), but is also written as one
    // long word: ئەكىلىپ.
    if (word.root > 0) {
      return [
        word,
        _Word(word.pos, word.code, word.stem, word.harmony, word.json,
            short: word.short, fixed: word.fixed)
      ];
    }
    if (word.harmonyGuessed) {
      options = [
        for (final harmony in const ['front', 'back'])
          () {
            final code = word.code
                .replaceFirst(RegExp(r'[ae]$'), harmony == 'back' ? 'a' : 'e');
            return _Word(word.pos, code, _show(word.stem, _decode(code)),
                harmony, word.json,
                short: word.short, fixed: word.fixed);
          }(),
      ];
    }
    if (word.fixedGuessed) {
      return [
        for (final o in options) ...[
          o,
          o.copy(short: o.short, fixed: !o.fixed)
        ],
      ];
    }
    // Some writers keep the vowel that others drop: تەرىپى beside تەرپى.
    if (word.short != null && !_isVowel(_last(word.code))) {
      return [
        for (final o in options) ...[o, o.copy(fixed: o.fixed)],
      ];
    }
    return options;
  }

  /// How many words the longest entry has that begins with a word.
  late final Map<String, int> _phraseLength = () {
    final lengths = <String, int>{};
    for (final word in _words) {
      final parts = word.code.split(' ');
      if (parts.length > 1) {
        lengths[parts.first] = max(parts.length, lengths[parts.first] ?? 0);
      }
    }
    return lengths;
  }();
  late final int _mostWords = _phraseLength.values.fold(1, max);

  // The first word of an idiom may change. One listed with "his" is said of anyone: كۆزۈم يەتتى "I was
  // convinced" is كۆزى يەتمەك. And مۇ or لا may follow it: گەپمۇ قىلمىدى "did not even speak" is گەپ قىلماق.
  late final _owned = RegExp(_idioms['find'] as String);
  late final _owners = (_idioms['owners'] as Map).cast<String, String>();
  late final _particles = {
    '': '',
    ...(_idioms['particles'] as Map).cast<String, String>(),
  };

  /// The word as an entry of several words begins with it, and the tags of what is changed.
  (String, List<String>)? _asListed(String code) {
    for (final MapEntry(key: particle, value: tag) in _particles.entries) {
      if (!code.endsWith(particle)) continue;
      final word = code.substring(0, code.length - particle.length);
      final own = [if (tag != '') tag];
      final start = tag != '' && word.endsWith('i')
          ? word.substring(0, word.length - 1)
          : null;
      // A last a or e is weakened before these: ئېسىگە, ئېسىگىمۇ.
      for (final listed in [
        word,
        if (start != null) ...['${start}e', '${start}a'],
      ]) {
        if (tag != '' && _phraseLength.containsKey(listed))
          return (listed, own);
        final match = _owned.firstMatch(listed);
        if (match == null || (match[1] == null && match[2] == null)) continue;
        final his = '${listed.substring(0, match.start)}i${match[3] ?? ''}';
        // ئىشىكنىڭ ئاچقۇچى is the key of the door, no "your opening the door".
        if (match[3] == null &&
            _phraseLength.containsKey(his) &&
            _readWord(_decode(his)).firstOrNull?.tags.join(',') ==
                'accusative') {
          continue;
        }
        if (_phraseLength.containsKey(his)) {
          return (
            his,
            [
              if (match[1] != null) 'plural',
              _owners[match[2]] ?? 'his-her-its-their',
              ...own,
            ]
          );
        }
      }
    }
    return null;
  }

  List<Reading> _readChanged(String said) {
    for (final code in _scripts.candidates(said).expand((codes) => codes)) {
      final first = code.split(' ').first;
      final found = first == code ? null : _asListed(first);
      if (found == null) continue;
      final (word, tags) = found;
      final typed = _decode(first), listed = _decode(word);
      final readings = [
        for (final r
            in _readWord(listed + _decode(code.substring(first.length))))
          if (r.entry.pos == 'verb' &&
              r.entry.stem.startsWith('$listed ') &&
              !r.tags.contains('old-spelling'))
            Reading(r.entry, [
              ...tags,
              ...r.tags
            ], [
              for (final s in r.steps) typed + s.substring(listed.length)
            ], [
              [...tags, ...r.stepTags.first],
              ...r.stepTags.skip(1),
            ]),
      ];
      if (readings.isNotEmpty) return readings;
    }
    return [];
  }

  /// The words of a text in order, each with its place and its readings. Words that
  /// are one entry together, such as ياردەم بەردى, come as one. So do the pieces of a word
  /// split at the end of a line, كىتاب-⏎لار, or by a stray space, such as قالغا ن, if one
  /// of them means nothing alone,
  /// and the words of a number, such as مىڭ توققۇز يۈز.
  List<TextWord> analyzeText(String text) {
    final found = _inText.allMatches(text).toList();
    final latin = _scripts.latinOf(text);
    // In the alphabet of the whole text first, then in any other.
    List<Reading> readAnew(String words) {
      if (latin != 'latin' && words.contains(RegExp('[a-zA-Z]'))) {
        final readings =
            _analyzeWord(_scripts.convert(words, 'arabic', from: latin));
        if (readings.isNotEmpty) return readings;
      }
      return _analyzeWord(words);
    }

    final known = <String, List<Reading>>{};
    List<Reading> read(String words) => known[words] ??= readAnew(words);
    // Pieces are only joined into a word in standard spelling.
    final whole = <String, List<Reading>>{};
    List<Reading> joined(String word) =>
        whole[word] ??= _analyzeWord(word, standardOnly: true);

    final values = _numbers['values'] as Map;
    final one = (_numbers['ones'] as List)[1] as String;
    final hundred = (_numbers['zeros'] as Map)['2'] as String;
    bool isNumeral(Reading r) =>
        r.entry.pos == 'numeral' && values.containsKey(r.entry.stem);
    // بىر يۈز is "one face" and ئىككى يۈزى "both sides of it", not 100 and 200.
    bool isFace(Reading r) =>
        r.entry.lemma == '$one $hundred' ||
        (r.entry.lemma.endsWith(hundred) &&
            r.tags.contains('his-her-its-their'));

    /// The longest number in several words that begins with this one.
    (int, TextWord)? numberAt(int i) {
      var last = i;
      while (last + 1 < found.length &&
          text
              .substring(found[last].end, found[last + 1].start)
              .trim()
              .isEmpty &&
          read(found[last][0]!).any((r) => isNumeral(r) && r.tags.isEmpty) &&
          read(found[last + 1][0]!).any(isNumeral)) {
        last++;
      }
      for (; last > i; last--) {
        final said = text.substring(found[i].start, found[last].end);
        final entry = read(said);
        final readings = [
          for (final r in entry.isNotEmpty
              ? entry
              : _readSpokenNumber(latin != 'latin'
                  ? _scripts.convert(said, 'arabic', from: latin)
                  : said))
            if (r.entry.pos == 'numeral' && !isFace(r)) r,
        ];
        if (readings.isNotEmpty) {
          return (last, TextWord(said, found[i].start, readings));
        }
      }
      return null;
    }

    /// The longest entry of several words that begins with this one.
    (int, TextWord)? phraseAt(int i) {
      var most = 1;
      for (final codes in _scripts.candidates(found[i][0]!)) {
        for (final code in codes) {
          most = max(most,
              _phraseLength[code] ?? _phraseLength[_asListed(code)?.$1] ?? 1);
        }
      }
      var last = i;
      while (last + 1 < min(found.length, i + most) &&
          text
              .substring(found[last].end, found[last + 1].start)
              .trim()
              .isEmpty) {
        last++;
      }
      for (; last > i; last--) {
        final said = text.substring(found[i].start, found[last].end);
        final entry = read(said);
        final readings = entry.isNotEmpty
            ? entry
            : _readChanged(latin != 'latin'
                ? _scripts.convert(said, 'arabic', from: latin)
                : said);
        if (readings.isNotEmpty) {
          return (last, TextWord(said, found[i].start, readings));
        }
      }
      return null;
    }

    final out = <TextWord>[];
    // Whether something is given here, not gone to: پۇلنى مەكتەپكە بېرىۋاتىدۇ is no "going to school".
    bool isGiving(int last, TextWord several, int at) {
      final going = _beside['going'] as Map, before = out.lastOrNull;
      return before?.readings.firstOrNull?.tags.lastOrNull == 'accusative' &&
          several.readings.first.tags.lastOrNull != 'and-then' &&
          several.readings.first.entry.stem.endsWith(' ${going['meant']}') &&
          text
              .substring(before!.start + before.text.length, found[at].start)
              .trim()
              .isEmpty &&
          read(found[last][0]!).any((one) =>
              one.entry.stem == going['told'] && one.entry.pos == 'verb');
    }

    for (var i = 0; i < found.length; i++) {
      final word = found[i][0]!, start = found[i].start;
      if (numberAt(i) ?? phraseAt(i) case (final last, final several)?
          when !isGiving(last, several, i)) {
        out.add(several);
        i = last;
        continue;
      }
      if (i + 1 < found.length) {
        final gap = text.substring(found[i].end, found[i + 1].start);
        final rest = found[i + 1][0]!;
        if (_lineEnd.hasMatch(gap) ||
            _halved.hasMatch(gap) ||
            _spaced.hasMatch(gap)) {
          // چوڭ-⏎كىچىك and چوڭ - كىچىك keep the hyphen.
          final pair = read('$word-$rest');
          final readings = pair.isNotEmpty &&
                  (pair.first.before.isEmpty ||
                      pair.first.tags.contains('no-sooner') ||
                      pair.first.tags.contains('repeated') ||
                      pair.first.tags.contains('and-such'))
              ? pair
              : _lineEnd.hasMatch(gap) ||
                      _halved.hasMatch(gap) &&
                          (read(word).isEmpty || read(rest).isEmpty)
                  ? read(word + rest)
                  : const <Reading>[];
          if (readings.isNotEmpty &&
              readings.first.entry.meanings.isNotEmpty &&
              !readings.first.tags.contains('old-spelling')) {
            // ئۈچ - تۆت يۈز is "three or four hundred".
            if (readings.first.entry.pos == 'numeral' &&
                i + 2 < found.length &&
                text
                    .substring(found[i + 1].end, found[i + 2].start)
                    .trim()
                    .isEmpty) {
              final more = [
                for (final r in read('$word-$rest ${found[i + 2][0]!}'))
                  if (r.entry.pos == 'numeral') r,
              ];
              if (more.isNotEmpty) {
                out.add(TextWord(
                    text.substring(start, found[i + 2].end), start, more));
                i += 2;
                continue;
              }
            }
            out.add(TextWord(
                text.substring(start, found[i + 1].end), start, readings));
            i++;
            continue;
          }
        }
      }
      if (i + 1 < found.length &&
          found[i + 1].start == found[i].end + 1 &&
          text[found[i].end].trim().isEmpty &&
          found[i + 1].end - start > 4) {
        final rest = found[i + 1][0]!;
        if (_arabic.hasMatch(word) &&
            _arabic.hasMatch(rest) &&
            (read(word).isEmpty || read(rest).isEmpty)) {
          final readings = joined(word + rest);
          if (readings.isNotEmpty &&
              readings.first.entry.meanings.isNotEmpty &&
              !readings.first.tags.contains('old-spelling')) {
            out.add(TextWord(
                text.substring(start, found[i + 1].end), start, readings));
            i++;
            continue;
          }
        }
      }
      out.add(TextWord(word, start, read(word)));
    }
    return _inSense(text, _besideOthers(text, out));
  }

  /// The words of a text with the reading first that the words around ask for:
  /// ماڭا كىتابنى بېرىپ is about giving, not going.
  List<TextWord> _besideOthers(String text, List<TextWord> out) {
    final withObject = _beside['withObject'] as Map;
    final persons = _beside['persons'] as List;
    final owners = _beside['owners'] as List;
    bool isPlainGap(int i) => text
        .substring(out[i].start + out[i].text.length, out[i + 1].start)
        .trim()
        .isEmpty;
    bool endsIn(Reading? reading, String tag) =>
        reading?.tags.lastOrNull == tag;
    bool isSaid(Reading one) =>
        one.entry.pos == 'verb' && persons.contains(one.tags.lastOrNull);
    for (var i = 1; i < out.length; i++) {
      final TextWord(text: word, :start, :readings) = out[i];
      if (readings.length < 2 || !isPlainGap(i - 1)) continue;
      final top = readings.first, before = out[i - 1].readings.firstOrNull;
      void first(bool Function(Reading) isMeant) {
        final chosen = out[i].readings.where(isMeant).firstOrNull;
        if (chosen == null) return;
        out[i] = TextWord(word, start, [
          chosen,
          for (final one in readings)
            if (!identical(one, chosen)) one,
        ]);
      }

      // "Somebody's front", not "took".
      if (endsIn(before, 'genitive') && isSaid(top)) {
        first(
            (one) => one.entry.pos != 'verb' && one.tags.any(owners.contains));
      }
      // What ends a sentence after its object, or after "washed and", is a verb.
      if ((endsIn(before, 'accusative') ||
              before?.entry.pos == 'verb' && endsIn(before, 'and-then')) &&
          top.entry.pos != 'verb' &&
          _sentenceEnd.hasMatch(text.substring(start + word.length))) {
        final likely = withObject.values;
        first(readings
                .any((one) => isSaid(one) && likely.contains(one.entry.stem))
            ? (one) => isSaid(one) && likely.contains(one.entry.stem)
            : isSaid);
      }
      final ends = _sentenceEnd.hasMatch(text.substring(start + word.length));
      final isOwned = before?.entry.pos == 'noun' &&
          owners.contains(before?.tags.lastOrNull);
      List<dynamic> listed(String name) => _beside[name] as List;
      // "Drink water", not "the inside of water"; "he is sick", not "that
      // illness"; "my name is Alim".
      if (ends &&
          top.entry.pos == 'noun' &&
          before?.entry.pos == 'noun' &&
          before!.tags.isEmpty) {
        first((one) =>
            listed('orders').contains(one.entry.stem) &&
            one.entry.pos == 'verb' &&
            one.tags.join(',') == 'imperative,2sg-polite');
      }
      if (top.entry.pos == 'noun' &&
          listed('states').contains(top.entry.stem) &&
          top.tags.isEmpty &&
          (isOwned ||
              const ['adverb', 'postposition'].contains(before?.entry.pos) ||
              before?.entry.stem == 'ۋە' &&
                  i > 1 &&
                  out[i - 2].readings.firstOrNull?.entry.pos == 'adjective' ||
              before?.entry.pos == 'pronoun' &&
                  listed('whose').contains(before!.entry.stem) &&
                  before.tags.isEmpty) &&
          (ends ||
              i + 1 < out.length &&
                  isPlainGap(i) &&
                  listed('after')
                      .contains(out[i + 1].readings.firstOrNull?.entry.stem))) {
        first((one) =>
            one.entry.pos == 'adjective' && one.entry.stem == top.entry.stem);
      }
      if ((isOwned && before!.entry.stem == _beside['named'] ||
              (before?.entry.stem.endsWith(' ئىسمىم') ?? false)) &&
          top.entry.pos == 'noun') {
        first((one) => one.entry.pos == 'name' && one.tags.isEmpty);
      }
      // بازارغا بېرىۋاتىمەن is "going", though it may as well be "giving".
      final going = _beside['going'] as Map;
      if (top.entry.stem == going['told'] &&
          top.tags.firstOrNull == 'progressive' &&
          endsIn(before, 'dative') &&
          ((going['places'] as List).contains(before!.entry.stem) ||
              before.entry.stem.endsWith(going['building'] as String))) {
        first((one) => one.entry.stem == going['meant']);
      }
      // توپنى ئۇرۇشنى is "to hit", not "the war", and ماشىنىنى يۇغان "who washed", not
      // "big": what has an object is a verb.
      if (endsIn(before, 'accusative') && top.entry.pos != 'verb') {
        if (top.entry.stem.endsWith('ش')) {
          first((one) =>
              one.entry.pos == 'verb' &&
              one.tags.firstOrNull == 'verbal-noun' &&
              one.tags.skip(1).join(',') == top.tags.join(','));
        } else if (top.tags.contains('old-spelling')) {
          first((one) =>
              one.entry.pos == 'verb' &&
              one.tags.join(',') == 'participle,past');
        }
      }
      // ماڭا ئىشىنىڭ is "believe me": "of his work" ends no sentence.
      if (ends && endsIn(before, 'dative') && endsIn(top, 'genitive')) {
        first(isSaid);
      }
      // A ball is thrown, توپنى ئېتىۋاتىدۇ, not done.
      final thrown = _beside['thrown'] as Map;
      if (out[i].readings.first.entry.stem == thrown['told'] &&
          (thrown['things'] as List).contains(before?.entry.stem)) {
        first((one) =>
            one.entry.pos == 'verb' && one.entry.stem == thrown['meant']);
      }
      final now = out[i].readings.first.entry;
      final other = now.pos == 'verb' ? withObject[now.stem] : null;
      if (other == null) continue;
      for (var k = i - 1;
          k >= max(0, i - (_beside['within'] as int)) && isPlainGap(k);
          k--) {
        final earlier = out[k].readings.firstOrNull;
        if (endsIn(earlier, 'accusative')) {
          first((one) => one.entry.pos == 'verb' && one.entry.stem == other);
          break;
        }
        if (earlier?.entry.pos == 'verb') break;
      }
    }
    return out;
  }

  /// The words of a text with the sense first that the words beside them ask
  /// for: "month" in ئۈچ ئاي, not "moon".
  List<TextWord> _inSense(String text, List<TextWord> out) {
    bool isPlainGap(int i) => text
        .substring(out[i].start + out[i].text.length, out[i + 1].start)
        .trim()
        .isEmpty;
    bool isIn(List stems, Reading? one) =>
        one != null &&
        (stems.contains(one.entry.stem) ||
            one.entry.pos == 'numeral' && stems.contains('#'));
    for (var i = 0; i < out.length; i++) {
      final TextWord(text: word, :start, :readings) = out[i];
      for (final rule in (_beside['senses'] as List).cast<Map>()) {
        final chosen = readings
            .where((one) =>
                (rule['word'] == 'name|*'
                    ? one.entry.pos == 'name' &&
                        (rule['over'] == null ||
                            readings.first.entry.pos == rule['over']) &&
                        !((rule['not'] as List?)?.contains(one.entry.stem) ??
                            false)
                    : '${one.entry.pos}|${one.entry.stem}' == rule['word']) &&
                (one.tags.isEmpty ||
                    rule['bare'] != true &&
                        (rule['any'] == true ||
                            identical(one, readings.first))))
            .firstOrNull;
        final meanings = chosen?.entry.meanings ?? const <String>[];
        final at = meanings
            .indexWhere((meaning) => meaning.contains(rule['means'] as String));
        if (chosen == null || at < 0) continue;
        final before = rule['before'] as List?,
            ending = rule['ending'],
            after = rule['after'] as List?;
        final isBefore = after != null &&
            i + 1 < out.length &&
            isPlainGap(i) &&
            isIn(after, out[i + 1].readings.firstOrNull) &&
            // "That girl" is ئۇ قىزنى, but ئۇ قىزىنى is "he … his daughter".
            !(rule['free'] == true &&
                out[i + 1]
                    .readings
                    .first
                    .tags
                    .any((_beside['owners'] as List).contains));
        if (rule['all'] == true && !isBefore ||
            chosen.tags.contains(rule['without']) ||
            rule['has'] != null && !chosen.tags.contains(rule['has'])) continue;
        var fits = rule['own'] == chosen.tags.join(',') ||
            rule['owned'] == true &&
                chosen.tags.any((_beside['owners'] as List).contains) ||
            rule['all'] != true && isBefore;
        for (var k = i - 1;
            !fits &&
                (before != null || ending != null) &&
                k >= max(0, i - (rule['back'] as int? ?? 1)) &&
                isPlainGap(k);
            k--) {
          final one = out[k].readings.firstOrNull;
          // كىتابنى كۇتۇپخانىغا بېرىڭ gives the book to the library.
          if (rule['moved'] != null &&
              k > 0 &&
              isPlainGap(k - 1) &&
              out[k - 1].readings.firstOrNull?.tags.lastOrNull ==
                  rule['moved']) {
            continue;
          }
          fits = one != null &&
              (one.entry.pos != 'verb' ||
                  const ['and-then', 'in-order-to', 'conditional', 'past']
                      .contains(ending)) &&
              !((rule['unless'] as List?)?.contains(one.entry.stem) ?? false) &&
              (before == null || isIn(before, one)) &&
              (ending == null ||
                  one.tags.lastOrNull == ending ||
                  ending == 'conditional' && one.tags.contains(ending));
        }
        if (!fits) continue;
        final sense = _meaning(chosen.entry, [
          meanings[at],
          for (final (k, meaning) in meanings.indexed)
            if (k != at) meaning
        ]);
        out[i] = TextWord(word, start, [
          Reading(sense, chosen.tags, chosen.steps, chosen.stepTags,
              before: chosen.before),
          for (final one in readings)
            if (!identical(one, chosen)) one,
        ]);
        break;
      }
    }
    return out;
  }

  static final _sentenceEnd = RegExp(r'^\s*([.!?؟…\n]|$)');

  /// Every reading of a conjugated or declined word in any script, simplest first.
  /// In a word such as قەلەم-دەپتەرلىرى the last part carries the endings, so that is
  /// the part described; [Reading.before] holds the rest (قاش). A pair that is an entry
  /// of its own, such as ئاتا-ئانا "parents", comes first, as one word.
  List<Reading> analyze(String word) {
    final readings = _analyzeWord(word);
    if (readings.isNotEmpty) return readings;
    final changed = _readChanged(word);
    return changed.isNotEmpty ? changed : _readSpokenNumber(word);
  }

  /// A word said twice: چوڭ-چوڭ "many big ones", قاراپ-قاراپ "looking again and again".
  /// So said, a verb may end in ا or ە: ماڭا-ماڭا, from ماڭماق, is "walking on and on".
  List<Reading> _saidTwice(String word, List<Reading> said) {
    const ending = ['converb', 'repeated'];
    final verbs = [
      if (word.endsWith('ا') || word.endsWith('ە'))
        for (final stem in [word, word.substring(0, word.length - 1)])
          for (final r in _readWord(stem))
            if (r.entry.pos == 'verb' &&
                r.tags.length > 1 &&
                r.tags[r.tags.length - 2] == 'imperative' &&
                r.tags.last == '2sg' &&
                r.steps.last == stem &&
                !r.tags.contains('old-spelling') &&
                !r.tags.contains('negative'))
              Reading(
                  r.entry,
                  [...r.tags.take(r.tags.length - 2), ...ending],
                  [...r.steps, if (stem != word) word],
                  [
                    ...r.stepTags.take(r.stepTags.length - 1),
                    if (stem == word)
                      [
                        ...r.stepTags.last.take(r.stepTags.last.length - 2),
                        ...ending
                      ]
                    else ...[
                      [...r.stepTags.last.take(r.stepTags.last.length - 2)],
                      ending,
                    ],
                  ],
                  before: word),
    ];
    final plain = [
      for (final r in said)
        Reading(
            r.entry,
            [...r.tags, 'repeated'],
            r.steps,
            [
              ...r.stepTags.take(r.stepTags.length - 1),
              [...r.stepTags.last, 'repeated'],
            ],
            before: word),
    ];
    return said.isNotEmpty && said.first.tags.isEmpty
        ? [...plain, ...verbs]
        : [...verbs, ...plain];
  }

  /// A word and its echo in پ or م: چاي-پاي is "tea and such", and ئات-پاتلىرى "his horses and such".
  List<Reading> _echoed(String first, String last) {
    const echoes = {'noun', 'adjective', 'adverb', 'conjunction'};
    if (first.length < 3 ||
        last.length < 2 ||
        !(last[0] == 'پ' || last[0] == 'م') ||
        first[0] == last[0] ||
        last[1] != first[1]) {
      return const [];
    }
    return [
      for (final r in _readWord(first[0] + last.substring(1)))
        if (r.entry.stem == first &&
            echoes.contains(r.entry.pos) &&
            r.entry.meanings.isNotEmpty &&
            !r.tags.contains('old-spelling'))
          Reading(
              r.entry,
              ['and-such', ...r.tags],
              r.steps,
              [
                ['and-such', ...r.stepTags.first],
                ...r.stepTags.skip(1),
              ],
              before: first),
    ];
  }

  /// Two parts that make one form: كەلدى-يۇ is كەلدىيۇ "came, but", and كىرە-كىرمەيلا,
  /// the verb and then its negative, is "had hardly entered".
  List<Reading> _together(List<String> parts) {
    if (parts.length != 2) return [];
    final [
      first,
      last
    ] = [for (final p in parts) _scripts.convert(p, 'arabic')];
    if (_afterHyphen[last] case final tag?) {
      return [
        for (final r in _readWord(first + last))
          if (r.tags.isNotEmpty &&
              r.tags.last == tag &&
              !r.tags.contains('imperative'))
            r,
      ];
    }
    if (first == last) {
      // "Towards" is never said twice, but "looking" is.
      final said = _readWord(parts[1]);
      bool after(Reading r) => r.entry.pos == 'postposition';
      return _saidTwice(
          first, [...said.where((r) => !after(r)), ...said.where(after)]);
    }
    final such = _echoed(first, last);
    if (such.isNotEmpty) return such;
    if (first.isEmpty || !last.startsWith(first.substring(0, first.length - 1)))
      return [];
    bool matches(Reading r) {
      final at = r.stepTags.indexWhere((tags) => tags.contains('negative'));
      return at > 0 &&
          r.tags.contains('converb') &&
          ['', 'ا', 'ە'].any((vowel) => r.steps[at - 1] + vowel == first);
    }

    return [
      for (final r in _readWord(last))
        if (matches(r))
          Reading(
              r.entry,
              [...r.tags, 'no-sooner'],
              r.steps,
              [
                ...r.stepTags.take(r.stepTags.length - 1),
                [...r.stepTags.last, 'no-sooner'],
              ],
              before: first),
    ];
  }

  /// With [standardOnly], no old spellings are tried.
  /// كېلىدىغان-كەلمەيدىغان: a verb and then its negative, coming or not.
  bool _isOrNot(List<String> parts, Reading r) =>
      parts.length == 1 &&
      r.entry.pos == 'verb' &&
      r.tags.contains('negative') &&
      _readWord(parts[0]).any((one) =>
          one.entry.stem == r.entry.stem && !one.tags.contains('negative'));

  List<Reading> _analyzeWord(String word, {bool standardOnly = false}) {
    final parts = trimWord(word).split(_hyphens);
    final pairs = [
      if (parts.length > 1) ..._readWord(parts.join(' ')),
      ..._together(parts),
    ];
    if (pairs.any(
        (r) => r.tags.contains('repeated') || r.tags.contains('and-such'))) {
      return pairs;
    }
    final last = parts.removeLast();
    final number = RegExp(r'^\p{N}+$', unicode: true);
    if (!parts.every((p) => number.hasMatch(p) || _readWord(p).isNotEmpty)) {
      return pairs;
    }
    final before = parts.map((p) => _scripts.convert(p, 'arabic')).join('-');
    final readings = [
      for (final r in last.startsWith(RegExp('[0-9]'))
          ? _readNumber(last)
          : _readWord(last, standardOnly: standardOnly))
        Reading(r.entry, r.tags, r.steps, r.stepTags,
            before: [before, r.before].where((p) => p.isNotEmpty).join('-')),
    ].map((r) => _isOrNot(parts, r)
        ? Reading(
            r.entry,
            [...r.tags, 'or-not'],
            r.steps,
            [
              ...r.stepTags.take(r.stepTags.length - 1),
              [...r.stepTags.last, 'or-not'],
            ],
            before: r.before)
        : r);
    // After a hyphen دە is the particle (چۈشتى-دە), not "say!".
    bool particle(Reading r) => parts.isNotEmpty && r.entry.pos == 'particle';
    return [
      ...pairs,
      ...readings.where(particle),
      ...readings.where((r) => !particle(r)),
    ];
  }

  final List<List<(RegExp, String)>> _spellingStages, _slipStages;
  final RegExp _leftOut, _putIn;
  final Set<String> _rare, _settled, _finishes, _nounEndings;
  final Map<String, String> _respellings, _afterHyphen;
  final Map<String, dynamic> _idioms, _beside;

  /// By code, so that it does not matter which ى or ك a word was typed with.
  late final Map<String?, String> _respelled = {
    for (final MapEntry(:key, :value) in _respellings.entries)
      _scripts.encode(key): value,
  };
  final Map<String, dynamic> _numbers;

  /// The last spoken word of a number: 40 → قىرىق, 1200 → يۈز.
  String? _spokenEnd(String digits) {
    final match = RegExp(r'([1-9]?)(0*)$').firstMatch(digits)!;
    final last = match[1]!, zeros = match[2]!.length;
    if (last.isEmpty || zeros == 0) {
      return (_numbers['ones'] as List)[int.tryParse(last) ?? 0] as String;
    }
    return zeros == 1
        ? (_numbers['tens'] as List)[int.parse(last)] as String
        : (_numbers['zeros'] as Map)['$zeros'] as String?;
  }

  /// What a number in words is worth (two hundred and one: 201), or 0 if the
  /// words are not one number.
  int _worth(List<String> names, Map values) {
    var total = 0, part = 0, scale = 1000000000;
    for (final (i, name) in names.indexed) {
      final value = values[name] as int? ?? 0;
      if (value == 0 || (value >= 100 && part == 0 && i > 0)) return 0;
      if (value >= 1000) {
        if (value >= scale) return 0;
        total += (part == 0 ? 1 : part) * value;
        part = 0;
        scale = value;
      } else if (value == 100) {
        if (part > 9) return 0;
        part = (part == 0 ? 1 : part) * 100;
      } else {
        final last = part % 100;
        if (last > 0 && (value > 9 || last % 10 > 0)) return 0;
        part += value;
      }
    }
    return total + part;
  }

  /// A number as it is said: 1984 is مىڭ توققۇز يۈز سەكسەن تۆت.
  String _spell(int number) {
    final ones = _numbers['ones'] as List, tens = _numbers['tens'] as List;
    final zeros = _numbers['zeros'] as Map;
    List<Object?> below1000(int n) => [
          if (n >= 200) ones[n ~/ 100],
          if (n >= 100) zeros['2'],
          if (n % 100 >= 10) tens[n ~/ 10 % 10],
          if (n % 10 > 0) ones[n % 10],
        ];
    final millions = number ~/ 1000000, thousands = number ~/ 1000 % 1000;
    return [
      ...below1000(millions),
      if (millions > 0) zeros['6'],
      if (thousands > 1) ...below1000(thousands),
      if (thousands > 0) zeros['3'],
      ...below1000(number % 1000),
    ].join(' ');
  }

  /// A number in several words, with endings on the last: يىگىرمە بىرىنچى.
  List<Reading> _readSpokenNumber(String word) {
    final names = trimWord(word).split(RegExp(' +'));
    if (names.length < 2) return [];
    final values = _numbers['values'] as Map;
    Iterable<Reading> numerals(String name) => _readWord(name).where((r) =>
        r.entry.pos == 'numeral' &&
        values.containsKey(r.entry.stem) &&
        !r.tags.contains('old-spelling'));
    final last = numerals(names.removeLast()).toList();
    final before = <String>[];
    for (final name in names) {
      final plain = numerals(name).where((r) => r.tags.isEmpty);
      if (plain.isEmpty) return [];
      before.add(plain.first.entry.stem);
    }
    final start = '${before.join(' ')} ';
    return [
      for (final r in last)
        if (_worth([...before, r.entry.stem], values) case final value
            when value > 0)
          Reading(_inWords(start + r.entry.stem, '$value'), r.tags,
              [for (final step in r.steps) start + step], r.stepTags),
    ];
  }

  /// The same word with other [meanings].
  Entry _meaning(Entry entry, List<String> meanings) => Entry(
      pos: entry.pos,
      lemma: entry.lemma,
      latin: entry.latin,
      ipa: entry.ipa,
      stem: entry.stem,
      meanings: meanings,
      uncertain: entry.uncertain);

  Entry _inWords(String lemma, String meaning,
      [String pos = 'numeral', String? stem]) {
    // A pair such as ئاتا-ئانا is written one part at a time, and the year in
    // 1990-يىلى in digits.
    String written(String script) => lemma
        .split('-')
        .map((part) => switch (_encode(part)) {
              final code? when !_onlyDigits.hasMatch(part) =>
                _scripts.write(code, script),
              _ => part,
            })
        .join('-');
    return Entry(
      pos: pos,
      lemma: lemma,
      latin: written('latin'),
      ipa: written('ipa'),
      stem: stem ?? lemma,
      meanings: [meaning.replaceAll(_markInside, '')],
      uncertain: false,
    );
  }

  static final _onlyDigits = RegExp(r'^[0-9]+$');
  static final _yearDigits = RegExp(r'^(1[0-9]|20)[0-9][0-9]$');

  /// "These two books" is بۇ ئىككى كىتاب.
  Entry _pointed(Entry entry, String? word) {
    final said = (_numbers['pointing'] as Map)[word];
    return said == null || !entry.lemma.contains(' ')
        ? entry
        : _inWords('$said ${entry.lemma}', '$word ${entry.meanings.first}');
  }

  /// Some words with an ending on the last.
  String _endedLast(String said, String tag) {
    final names = said.split(' ');
    names.add(decline(names.removeLast(), [tag]).first);
    return names.join(' ');
  }

  /// "As tall as my father", ئاتامدەك ئېگىز: how many words, and the answers.
  (int, List<Entry>)? _likened(List<String> all, int at) {
    if (at + 3 >= all.length || all[at] != 'as' || all[at + 2] != 'as') {
      return null;
    }
    final rules = _english['likened'] as Map, whom = rules['whom'] as Map;
    final skip = _english['skip'] as List, times = _english['times'] as List;
    final word = all[at + 1], owners = _english['owners'] as Map;
    if (skip.contains(word) || (rules['not'] as List).contains(word)) {
      return null;
    }
    bool stops(int next) =>
        next >= all.length ||
        skip.contains(all[next]) ||
        times.contains(all[next]);
    final quality = _searchPhrase(word, word).firstOrNull;
    if (quality == null ||
        quality.pos != 'adjective' && quality.pos != 'adverb') {
      return null;
    }
    var next = at + 3, pos = 'pronoun';
    String? lemma, stem;
    if (whom.containsKey(all[next]) && stops(next + 1)) {
      lemma = whom[all[next++]] as String;
    } else {
      final owner = owners[all[next]] as String?;
      final from = owner != null || const ['a', 'an', 'the'].contains(all[next])
          ? next + 1
          : next;
      final thing = from < all.length && !skip.contains(all[from])
          ? _nounAt(all, from, false)
          : null;
      if (thing == null) return null;
      next = from + thing.$2;
      if (!stops(next)) return null;
      lemma = decline(thing.$1.stem, [
        if (thing.$3) 'plural',
        if (owner != null) owner,
        'like',
      ]).firstOrNull;
      pos = thing.$1.pos;
      stem = thing.$1.stem;
    }
    if (lemma == null) return null;
    return (
      next - at,
      [_inWords(lemma, _asSaid(all.sublist(at + 2, next)), pos, stem), quality]
    );
  }

  /// When something is, "at nine", "from nine to five", "in 1990" and "in May", and
  /// "how many books are there": how many words, and the answers.
  /// A day of the year: "May 5" is 5-ماي, and "on the fifth of May" 5-ماي كۈنى.
  (int, List<Entry>)? _dated(List<String> all, int at) {
    final timed = _english['timed'] as Map, months = timed['months'] as Map;
    final persons = (_english['told'] as Map)['persons'] as Map;
    final ordinals = _numbers['ordinals'] as Map;
    String word(int at) => at >= 0 && at < all.length ? all[at] : '';
    // The day of the month that begins here, its words, and whether it is said as
    // "fifth".
    (int, int, bool)? dayAt(int from) {
      for (final size in [2, 1]) {
        if (from + size > all.length) continue;
        final last = all[from + size - 1];
        final digits = size == 1
            ? RegExp(r'^([0-9]{1,2})(st|nd|rd|th)?$').firstMatch(last)
            : null;
        final cardinal = ordinals[last] as String? ??
            last
                .replaceFirst(RegExp(r'ieth$'), 'y')
                .replaceFirst(RegExp(r'th$'), '');
        final number = digits != null
            ? int.parse(digits[1]!)
            : cardinal != last
                ? _count(
                    [...all.sublist(from, from + size - 1), cardinal].join(' '))
                : 0;
        if (number > 0 && number < 32) return (number, size, digits == null);
      }
      return null;
    }

    final isOn = all[at] == 'on', from = at + (isOn ? 1 : 0);
    final String month;
    final int number;
    int end;
    if (months.containsKey(word(from))) {
      if (persons.containsKey(word(from - 1))) return null;
      final start = from + (word(from + 1) == 'the' ? 2 : 1);
      final found = dayAt(start);
      if (found == null || found.$3 && start == from + 1) return null;
      (month, number, end) = (all[from], found.$1, start + found.$2);
    } else {
      final start = from + (word(from) == 'the' ? 1 : 0), found = dayAt(start);
      if (found == null) return null;
      final next = start + found.$2, hasOf = word(next) == 'of';
      final place = next + (hasOf ? 1 : 0);
      if (!months.containsKey(word(place)) || found.$3 && !hasOf) return null;
      (month, number, end) = (all[place], found.$1, place + 1);
    }
    final name = months[month] as String, year = timed['year'] as String;
    final entries = [
      _inWords('$number-$name${isOn ? ' ${timed['day']}' : ''}',
          _asSaid(all.sublist(at, end)), 'noun', name),
    ];
    if (RegExp(r'^(1[0-9]|20)[0-9][0-9]$').hasMatch(word(end))) {
      final own = decline(year, ['his-her-its-their']).first;
      entries.insert(0, _inWords('${all[end]}-$own', all[end], 'noun', year));
      end++;
    }
    return (end - at, entries);
  }

  (int, List<Entry>)? _timed(List<String> all, int at) {
    final rules = _english['timed'] as Map, small = all[at];
    final skip = _english['skip'] as List, times = _english['times'] as List;
    final persons = (_english['told'] as Map)['persons'] as Map;
    String word(int at) => at < all.length ? all[at] : '';
    Entry made(String lemma, int end, String pos, [String? stem]) =>
        _inWords(lemma, _asSaid(all.sublist(at, end)), pos, stem);
    bool stops(int next) =>
        next >= all.length ||
        skip.contains(all[next]) ||
        times.contains(all[next]);
    final howMany = (rules['howMany'] as Map)[word(at + 1)] as String?;
    // "How big is your house" asks for a size: قانچە چوڭ.
    if (small == 'how' &&
        howMany == null &&
        (const ['is', 'are', 'was', 'were'].contains(word(at + 2)) ||
            all.length == 2)) {
      final asked = word(at + 1);
      if (asked.isEmpty || skip.contains(asked) || _isKnown('how $asked')) {
        return null;
      }
      final size = _searchPhrase(asked, asked).firstOrNull;
      if (size?.pos != 'adjective') return null;
      return (
        2,
        [
          made('${rules['howSo']} ${size!.lemma}', at + 2, 'adjective',
              size.stem)
        ]
      );
    }
    // "Three times a week" is ھەپتىدە ئۈچ قېتىم.
    final often = rules['often'] as Map;
    final isOnce = small == 'once', isTwice = small == 'twice';
    final counted = isOnce || isTwice
        ? at + 1
        : [at + 2, at + 3]
                .where((end) => word(end - 1) == 'times')
                .firstOrNull ??
            0;
    final span = (often['spans'] as Map)[word(counted + 1)] as String?;
    if (counted > 0 &&
        span != null &&
        (often['per'] as List).contains(word(counted))) {
      final number = isOnce
          ? 1
          : isTwice
              ? 2
              : _count(all.sublist(at, counted - 1).join(' '));
      if (number > 0) {
        final when = decline(span, ['locative']).first;
        return (
          counted + 2 - at,
          [
            made('$when ${_spell(number)} ${often['time']}', counted + 2,
                'adverb', span)
          ]
        );
      }
    }
    if (small == 'how' && howMany != null) {
      final having = _english['having'] as Map;
      final thing = at + 2 < all.length && !skip.contains(all[at + 2])
          ? _nounAt(all, at + 2, false)
          : null;
      if (thing == null) return null;
      final next = at + 2 + thing.$2, asks = word(next), who = word(next + 1);
      final hasOwner = const ['do', 'does', 'did'].contains(asks) &&
          word(next + 2) == 'have' &&
          persons.containsKey(who);
      final end = next + (hasOwner ? 3 : 2);
      if (!hasOwner &&
              !(const ['are', 'is', 'were', 'was'].contains(asks) &&
                  who == 'there') ||
          !stops(end)) {
        return null;
      }
      final lemma = hasOwner
          ? decline(thing.$1.stem, [(having['owners'] as Map)[who] as String])
              .firstOrNull
          : thing.$1.lemma;
      if (lemma == null) return null;
      return (
        end - at,
        [
          made(
              [
                howMany,
                lemma,
                having['yes'],
                if (const ['did', 'were', 'was'].contains(asks)) having['past'],
              ].join(' '),
              end,
              'noun',
              thing.$1.stem)
        ]
      );
    }
    final tag = (rules['ends'] as Map)[small] as String?;
    if (tag == null) return null;
    final follows = (rules['after'] as Map)[small];
    String after(String lemma) => follows == null ? lemma : '$lemma $follows';
    if (word(at + 1) == 'may' &&
        stops(at + 2) &&
        !persons.containsKey(word(at + 2))) {
      final may = rules['may'] as String;
      return (
        2,
        [
          made(after(decline(may, [tag]).first), at + 2, 'noun', may)
        ]
      );
    }
    if (_yearDigits.hasMatch(word(at + 1)) && small != 'at' && stops(at + 2)) {
      final year = rules['year'] as String;
      final own =
          decline(year, ['his-her-its-their', if (small != 'in') tag]).first;
      return (2, [made(after('${all[at + 1]}-$own'), at + 2, 'noun', year)]);
    }
    if (small == 'in') return null;
    // The clock time that begins here: where it ends, what is said, and whether it
    // is only a number.
    (int, String, bool)? clock(int from) {
      for (var size = all.length - from < 4 ? all.length - from : 4;
          size > 0;
          size--) {
        final text = all.sublist(from, from + size).join(' ');
        if (!stops(from + size) ||
            text.contains(' past ') ||
            text.contains(' to ')) {
          continue;
        }
        final said = _searchTime(text)?.lemma;
        if (said != null) return (from + size, said, false);
        final number = size == 1 ? _count(text) : 0;
        if (number > 0 && number < 13) return (from + 1, _spell(number), true);
      }
      return null;
    }

    final time = clock(at + 1);
    if (time == null) return null;
    final (timeEnd, said, isBare) = time;
    final until =
        small == 'from' && (rules['to'] as List).contains(word(timeEnd))
            ? clock(timeEnd + 1)
            : null;
    if (isBare && until == null && !(rules['alone'] as List).contains(small)) {
      return null;
    }
    final hour = (_numbers['amounts'] as Map)['hour'];
    final from = made(
        after(_endedLast(isBare && until == null ? '$hour $said' : said, tag)),
        timeEnd,
        'numeral');
    if (until == null) return (timeEnd - at, [from]);
    return (
      until.$1 - at,
      [
        from,
        _inWords(_endedLast(until.$2, 'up-to'),
            _asSaid(all.sublist(timeEnd, until.$1)))
      ]
    );
  }

  static final _digits = RegExp(
      r'^([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(st|nd|rd|th)?$',
      caseSensitive: false);

  /// The entry for an English number, in digits (21, 21st) or in several words.
  List<Entry> _searchNumber(String english) {
    final int number;
    final bool ordinal;
    if (_digits.firstMatch(english.trim()) case final match?) {
      final plain =
          match[1]!.replaceAll(',', '').replaceFirst(RegExp('^0+'), '');
      number = plain.length > 9 ? 0 : int.tryParse(plain) ?? 0;
      ordinal = match[2] != null;
    } else {
      final all = _bare(english).split(' ');
      final names = [
        for (final (i, name) in all.indexed)
          if (name != 'and' || i == 0 || i == all.length - 1) name,
      ];
      final last = names.removeLast();
      final cardinal = (_numbers['ordinals'] as Map)[last] as String? ??
          last
              .replaceFirst(RegExp(r'ieth$'), 'y')
              .replaceFirst(RegExp(r'th$'), '');
      ordinal = cardinal != last;
      number = names.isNotEmpty || last.endsWith('ieth')
          ? _worth([...names, cardinal], _numbers['english'] as Map)
          : 0;
    }
    if (number == 0) return [];
    final names = _spell(number).split(' ');
    if (ordinal) names.add(decline(names.removeLast(), ['ordinal']).first);
    final said = names.join(' ');
    final known = [
      for (final w in _words)
        if (w.lemma == null &&
            w.stem == said &&
            (w.pos == 'numeral' || w.pos == 'adjective'))
          _describe(w),
    ];
    if (known.isNotEmpty) return known;
    return [
      ordinal
          ? _inWords(said, _nth(number), 'adjective')
          : _inWords(said, '$number')
    ];
  }

  /// 1st, 2nd, 11th.
  String _nth(int number) =>
      '$number${switch (number % 100 > 10 && number % 100 < 14 ? 0 : number % 10) {
        1 => 'st',
        2 => 'nd',
        3 => 'rd',
        _ => 'th',
      }}';

  /// What an English number is worth, in digits or words; 0 if it is none.
  int _count(String said) => RegExp(r'^[0-9]{1,9}$').hasMatch(said)
      ? int.parse(said)
      : _worth([
          for (final name in said.split(' '))
            if (name != 'and') name,
        ], _numbers['english'] as Map);

  /// So many of something: ten minutes, two hours ago, three days later, twenty
  /// years old.
  Entry? _searchCounted(String phrase) {
    final amounts = _numbers['amounts'] as Map;
    final around = _numbers['around'] as Map;
    final all = phrase.split(' ');
    // "In two days" and "after two days" are ئىككى كۈندىن كېيىن, "every two days"
    // ھەر ئىككى كۈندە.
    if (around[all[0]] case [String tag, String before, String after]) {
      final span = all.length > 2 &&
              (_english['spans'] as List).contains(all.last) &&
              !around.containsKey(all[1])
          ? _searchCounted(all.skip(1).join(' '))
          : null;
      if (span == null) return null;
      final said = tag == '' ? span.lemma : _endedLast(span.lemma, tag);
      return _inWords(
          [before, said, after].where((part) => part != '').join(' '),
          '${all[0]} ${span.meanings.first}');
    }
    var size = all.length - 1;
    while (size > 0 &&
        (all[size - 1] == 'and' ||
            _count(all.sublist(0, size).join(' ')) == 0)) {
      size--;
    }
    if (size == 0) return null;
    final number = _count(all.sublist(0, size).join(' '));
    final rest = all.sublist(size).join(' '), meaning = '$number $rest';
    if (RegExp('^(next|last|this|every) ').hasMatch(rest)) return null;
    if (RegExp(r'^years? old$').hasMatch(rest)) {
      return _inWords('${_spell(number)} ${amounts['old']}', meaning);
    }
    final match = RegExp(r'^(.+?)(?: (ago|later))?$').firstMatch(rest)!;
    final thing = match[1]!, when = match[2];
    final counted = _numbers['counted'] as Map, last = thing.split(' ').last;
    if (number > 1 &&
        !counted.containsKey(last) &&
        !last.endsWith('s') &&
        !(_numbers['plurals'] as List).contains(last)) {
      return null;
    }
    // "Cars", then "fast cars" and "big red cars".
    String? lemma;
    final names = <String>[];
    for (var head = thing;;) {
      lemma = counted[head] as String?;
      if (lemma == null && _isKnown(head)) {
        final noun = _searchPhrase('the $head', head).firstOrNull;
        if (noun?.pos == 'noun' && _encode(noun!.lemma) != null) {
          lemma = noun.lemma;
        }
      }
      if (lemma != null) break;
      final space = head.indexOf(' ');
      if (space < 1 || names.length > 1) return null;
      final word = head.substring(0, space);
      final quality =
          _isKnown(word) ? _searchPhrase(word, word).firstOrNull : null;
      if (quality == null || quality.pos != 'adjective') return null;
      names.add(quality.lemma);
      head = head.substring(space + 1);
    }
    final said =
        when == 'later' ? decline(lemma, ['ablative']).firstOrNull : lemma;
    if (said == null) return null;
    return _inWords(
        [_spell(number), ...names, said, if (when != null) amounts[when]]
            .join(' '),
        meaning);
  }

  static final _timeParts = RegExp(r'^(at )?(.+?)(?: (am|a m|pm|p m))?$');
  static final _pastOrTo = RegExp(r'^(.+) (past|to) (.+)$');
  static final _digitalTime = RegExp(r'^([0-9]{1,2}) ([0-5][0-9])$');
  static final _plainTime = RegExp(r'^(.+) (thirty|o clock)$');

  /// An English time: five o'clock, 5:30, half past three, quarter to five, at
  /// ten past six, 5 pm.
  Entry? _searchTime(String text) {
    final amounts = _numbers['amounts'] as Map;
    final parts = _timeParts.firstMatch(text);
    if (parts == null) return null;
    final at = parts[1] ?? '', rest = parts[2]!;
    final half = parts[3]?.replaceFirst(' ', '');
    final day = half == null ? '' : '${amounts[half]} ';
    final tail = half == null ? '' : ' $half';
    final sided = _pastOrTo.firstMatch(rest);
    final before = sided?[1], side = sided?[2];
    final exact = _digitalTime.firstMatch(rest) ?? _plainTime.firstMatch(rest);
    final left = exact?[2];
    final plain = before ?? exact?[1] ?? (half == null ? null : rest);
    if (plain == null) return null;
    final hour = _count(sided?[3] ?? plain), way = side ?? 'past';
    var minutes = 0;
    if (before != null) {
      final spoken = before.replaceFirst(RegExp(r' minutes?$'), '');
      minutes = before == 'half'
          ? 30
          : before == 'quarter' || before == 'a quarter'
              ? 15
              : _count(spoken);
      // "Two to three" is not a time.
      if (minutes == 0 ||
          minutes > (side == 'to' ? 29 : 30) ||
          (spoken == before && minutes % 5 != 0)) {
        return null;
      }
    } else if (left != null && left != 'o clock') {
      minutes = left == 'thirty' ? 30 : int.parse(left);
    }
    final most = half != null || before != null || left == 'thirty' ? 12 : 24;
    if (hour == 0 || hour > most) return null;
    final clock = '$day${amounts['hour']} ';
    final digits = '$minutes'.padLeft(2, '0');
    // "At nine o'clock" is سائەت توققۇزدا.
    Entry whole(String said, String meaning) =>
        _inWords(at == '' ? said : _endedLast(said, 'locative'), '$at$meaning');
    if (minutes == 0) {
      return whole(
          clock + _spell(hour), half != null ? '$hour$tail' : "$hour o'clock");
    }
    if (minutes == 30) {
      return whole('$clock${_spell(hour)} ${amounts['half']}',
          before != null ? 'half past $hour$tail' : '$hour:30$tail');
    }
    final names = _spell(hour).split(' ');
    names.add(decline(names.removeLast(), [way == 'to' ? 'dative' : 'ablative'])
        .first);
    final said = minutes == 15
        ? amounts['quarter']
        : '${_spell(minutes)} ${amounts['minutes']}';
    final meaning = before != null
        ? '${minutes == 15 ? 'quarter' : minutes} $way $hour'
        : '$hour:$digits';
    return _inWords('$clock${names.join(' ')} $said ${amounts['$at$way']}',
        '$at$meaning$tail');
  }

  /// An English time, share or percentage: five o'clock, half past three, two
  /// thirds, 10%.
  List<Entry> _searchAmount(String english) {
    final values = _numbers['english'] as Map;
    final amounts = _numbers['amounts'] as Map;
    final text = _bare(english.replaceFirst(RegExp(r'%\s*$'), ' percent'));
    if (_searchTime(text) case final time?) return [time];
    final share = RegExp(r'^(.+) (percent|per cent)$').firstMatch(text);
    if (share != null) {
      final number = _count(share[1]!);
      return [
        if (number > 0)
          _inWords('${_spell(number)} ${amounts['percent']}', '$number%'),
      ];
    }
    final parts = RegExp(r'^(.+) ([a-z]+)$').firstMatch(text);
    if (parts == null) return [];
    final top = _count(parts[1]!), under = parts[2]!;
    if (top == 0 || (top > 1) != under.endsWith('s')) return [];
    final part = top > 1 ? under.substring(0, under.length - 1) : under;
    final name = part == 'quarter'
        ? 'four'
        : (_numbers['ordinals'] as Map)[part] as String? ??
            part
                .replaceFirst(RegExp(r'ieth$'), 'y')
                .replaceFirst(RegExp(r'th$'), '');
    final bottom = name == part ? 0 : _worth([name], values);
    if (bottom < 3 || top >= bottom) return [];
    final names = _spell(bottom).split(' ');
    names.add(decline(names.removeLast(), ['ablative']).first);
    return [_inWords('${names.join(' ')} ${_spell(top)}', '$top/$bottom')];
  }

  /// A number in digits with an ending (40تىن) or stuck to a word (1934يىلى).
  List<Reading> _readNumber(String word) {
    final match = RegExp(r'^([0-9]+(?:[.,][0-9]+)*)(.*)$', dotAll: true)
        .firstMatch(word)!;
    final number = match[1]!, rest = match[2]!;
    final ending =
        _scripts.convert(rest, 'arabic').replaceFirst(RegExp('^ئ'), '');
    // Endings weaken the last vowel of يەتتە and ئالتە: 7دىن is read يەتتىدىن.
    // Not everyone matches the ending to the number (50قا), so then try the others.
    for (final spoken in [
      _spokenEnd(number.replaceAll(RegExp('[.,]'), '')),
      ...(_numbers['ones'] as List).cast<String>(),
      ...(_numbers['tens'] as List).cast<String>(),
    ].nonNulls) {
      final found = [
        for (final start in {
          spoken,
          spoken.replaceFirst(RegExp(r'[ەا]$'), 'ى')
        })
          for (final r in _readWord(start + ending))
            if (r.entry.pos == 'numeral' &&
                r.entry.stem == spoken &&
                !r.tags.contains('old-spelling'))
              Reading(
                Entry(
                  pos: r.entry.pos,
                  lemma: number,
                  latin: number,
                  ipa: '',
                  stem: number,
                  meanings: [number],
                  uncertain: r.entry.uncertain,
                ),
                r.tags,
                [for (final s in r.steps) number + s.substring(spoken.length)],
                r.stepTags,
              ),
      ];
      if (found.isNotEmpty) return found;
    }
    return [
      for (final r in _readWord(rest))
        Reading(r.entry, r.tags, r.steps, r.stepTags, before: number),
    ];
  }

  /// Older books write باشلىغى and بولۇب for باشلىقى and بولۇپ.
  /// If that does not explain a word, then spellings by ear: بولۇدۇغان, كىلىدۇ, بولمايتى, سورۇدۇم.
  List<Reading> _readOldSpelling(String word) {
    // Several steps often give the same spelling: each is looked up only once.
    final tried = {for (final codes in _scripts.candidates(word)) ...codes};
    for (final rules in _spellingStages) {
      final found = _readSpelling(word, rules, tried);
      if (found != null) return found;
    }
    // Last come single slips, each tried alone and only for words with a meaning:
    // كۈتۈرۈپ for كۆتۈرۈپ, تىتىرەپ for تىترەپ.
    for (final rules in _slipStages) {
      final found = _readSpelling(word, rules, tried, withMeaning: true);
      if (found != null) return found;
    }
    // And an ى too few or too many: كىشلەر for كىشىلەر, دوسىت for دوست.
    for (final codes in _scripts.candidates(word)) {
      final found = [
        for (final r in _readingsOf([
          for (final code in codes)
            if (code.length <= _longest) ...[
              for (final gap in _leftOut.allMatches(code))
                code.replaceRange(gap.start, gap.end, 'i'),
              for (final extra in _putIn.allMatches(code))
                code.replaceRange(extra.start, extra.end, ''),
            ],
        ].where(tried.add).toList()))
          if (r.entry.meanings.isNotEmpty) r,
      ];
      if (found.isNotEmpty) {
        return [for (final r in _simplestFirst(found)) _asOldSpelling(r)];
      }
    }
    return [];
  }

  static List<(RegExp, String)> _rulesOf(List<dynamic> rules) => [
        for (final rule in rules)
          (
            RegExp((rule as List)[0] as String, unicode: true),
            rule[1] as String
          ),
      ];

  /// Each stage adds its rules to those of the stages before it.
  static List<List<(RegExp, String)>> _stages(List<dynamic> stages) {
    final rules = <(RegExp, String)>[];
    return [
      for (final stage in stages)
        [
          ...rules..addAll(_rulesOf(stage as List)),
        ],
    ];
  }

  List<Reading>? _readSpelling(
      String word, List<(RegExp, String)> spellings, Set<String> tried,
      {bool withMeaning = false}) {
    for (final codes in _scripts.candidates(word)) {
      final changed = <String>[];
      for (final code in codes) {
        var modern = code;
        for (final (find, put) in spellings) {
          modern = modern.replaceAll(find, put);
        }
        if (tried.add(modern)) changed.add(modern);
      }
      final found = [
        for (final r in _readingsOf(changed))
          if (!withMeaning || r.entry.meanings.isNotEmpty) r,
      ];
      if (found.isNotEmpty) {
        return [
          for (final r in _simplestFirst(found)) _asOldSpelling(r),
        ];
      }
    }
    return null;
  }

  static Reading _asOldSpelling(Reading r) => r.tags.contains('old-spelling')
      ? r
      : Reading(
          r.entry,
          ['old-spelling', ...r.tags],
          r.steps,
          [
            ['old-spelling', ...r.stepTags.first],
            ...r.stepTags.skip(1),
          ]);

  /// A few old spellings are also a form of another word, but in the books seldom
  /// that: پۇتكەن is پۈتكەن "finished", not "is a foot". Those come first.
  List<Reading> _readWord(String word, {bool standardOnly = false}) {
    final standard = _respelled[_scripts.encode(word)];
    return [
      if (standard != null)
        for (final r in _readSpelt(standard)) _asOldSpelling(r),
      ..._readSpelt(word, standardOnly: standardOnly),
    ];
  }

  static final _spaces = RegExp(r'\s+');

  List<Reading> _readSpelt(String word, {bool standardOnly = false}) {
    // No ending adds a word, so a whole sentence is no entry: do not try all its spellings.
    if (_spaces.allMatches(trimWord(word)).length >= _mostWords) return [];
    for (final codes in _scripts.candidates(word)) {
      final found = _readingsOf(codes);
      if (found.isEmpty) continue;
      // Typed without accents, "kordum" may also be kördüm: list those after.
      final others = _readingsOf([
        if (_scripts.isPlain(word))
          for (final code in _scripts.readLoosely(word))
            if (!codes.contains(code)) code,
      ]);
      final exact = [..._simplestFirst(found), ..._simplestFirst(others)];
      return _scripts.isBare(word) ? _withTyped(word, exact) : exact;
    }
    if (standardOnly) return [];
    for (final codes in _scripts.asTyped(word)) {
      final found = [
        for (final r in _readingsOf(codes))
          if (r.entry.meanings.isNotEmpty) r,
      ];
      if (found.isNotEmpty) return _simplestFirst(found);
    }
    return _readOldSpelling(word);
  }

  /// The readings of each spelling in turn. A word typed without accents has up to
  /// 256 of them, sharing most stems and endings, so all are followed in one walk.
  /// What a word that cannot be read would be if it were a name with endings:
  /// كېپلېرنىڭ is "of كېپلېر". The most endings win. Null for a word that can be
  /// read, and when no ending is found.
  Reading? guess(String word) {
    if (analyze(word).isNotEmpty) return null;
    final codes = [for (final c in _scripts.candidates(trimWord(word))) ...c];
    for (final code in codes) {
      if (code.contains(' ') || code.length > _longest) continue;
      for (var cut = 3; cut < code.length; cut++) {
        final start = code.substring(0, cut);
        if (!start.contains(RegExp('[aeouöüéi]'))) continue;
        // Foreign names take either kind of ending: جېفنى, نيۇيوركتا.
        for (final harmony in ['back', 'front']) {
          final name = _Word('name', start, _decode(start), harmony,
              const {'harmonyGuessed': true},
              short: null, fixed: true);
          Reading? best;
          _walk(
              _State.stem(name),
              _stateOf(name),
              const [],
              [(start, 0)],
              (state, tags) =>
                  code.startsWith(state.stableStart) &&
                  tags.every(_guess.contains), (hit) {
            if (best != null ||
                hit.text != code ||
                hit.tags.every(
                    (tag) => tag == 'also-or-question' || tag == 'only')) {
              return;
            }
            best = Reading(
                _describe(name),
                hit.tags,
                [for (final (text, _) in hit.parts) _decode(text)],
                hit.stepTags);
          });
          if (best != null) return best;
        }
      }
    }
    return null;
  }

  List<Reading> _readingsOf(List<String> targets) {
    targets = [
      for (final target in targets)
        if (target.length <= 80) target,
    ];
    if (targets.isEmpty) return [];
    final found = {for (final target in targets) target: <String, Reading>{}};
    final starts = {''};
    final longest =
        targets.fold(0, (n, target) => target.length > n ? target.length : n);
    for (var end = 1; end <= longest; end++) {
      for (final target in targets) {
        if (end <= target.length) starts.add(target.substring(0, end));
      }
    }
    bool keep(_State state, List<String> _) =>
        starts.contains(state.stableStart);
    // What follows a state in the words that can still be meant.
    final following = <String, _Left>{};
    _Left letters(_State state) {
      final start = state.stableStart, at = state.text.length;
      return following['$at $start'] ??= () {
        final rests = {
          for (final target in targets)
            if (at <= target.length && target.startsWith(start))
              target.substring(at),
        };
        return _Left(
          {
            for (final rest in rests)
              if (rest.isNotEmpty) rest[0]
          }.join(),
          rests.toList(),
          _rememberedFor(rests),
        );
      }();
    }

    for (final start in starts) {
      for (final verb in _byStart[start] ?? const <_Word>[]) {
        for (final option in _options(verb)) {
          final tags = option.strings('tags');
          _walk(_State.stem(option), _stateOf(option), tags,
              [(option.code, tags.length)], keep, (hit) {
            found[hit.text]?.putIfAbsent(
              '${option.pos}|${option.stem}|${option.json['short'] ?? ''}|'
              '${hit.tags.join(' ')}',
              () => Reading(
                  _describe(option),
                  hit.tags,
                  [
                    for (final (text, _) in hit.parts)
                      _show(option.stem, _decode(text)),
                  ],
                  hit.stepTags),
            );
          }, letters);
        }
      }
    }
    return [for (final target in targets) ...found[target]!.values];
  }

  static Set<String> _ranking(Map<String, dynamic> grammar, String name) => {
        ...((grammar['ranking'] as Map<String, dynamic>)[name] as List)
            .cast<String>()
      };

  // A word with no meaning counts as three steps further: such entries are often
  // plain forms of a better one, like a noun قالدى beside قالماق "to remain".
  // A bare command counts as one: ياغ is more often "fat" than "rain!", بارمۇ "is there?".
  // A rare word that looks like a form of a common one counts as two steps further:
  // ئېلىپ is more often "taking" than "alif".
  /// How common each word is, by "pos|stem".
  late final Map<String, int> _commonness = () {
    final out = <String, int>{};
    for (final word in _words) {
      final key = '${word.pos}|${word.stem}';
      if (word.common >= (out[key] ?? 0)) out[key] = word.common;
    }
    return out;
  }();

  /// Every spelling two easily made slips away.
  Map<String, int> _twoSlips(Map<String, int> once) => {
        for (final MapEntry(key: text, value: cost) in once.entries)
          if (cost == 1)
            for (final MapEntry(key: further, value: more)
                in _slips(text).entries)
              if (more == 1 && !once.containsKey(further)) further: 2,
      };

  /// Every spelling one letter away, with 1 for a slip that is easily made and 2
  /// for any other.
  Map<String, int> _slips(String code) {
    final out = <String, int>{};
    void add(String text, bool easy) {
      final cost = easy ? 1 : 2;
      if (text != code && cost < (out[text] ?? 3)) out[text] = cost;
    }

    for (var i = 0; i <= code.length; i++) {
      final start = code.substring(0, i);
      final ch = i < code.length ? code[i] : '';
      final rest = i < code.length ? code.substring(i + 1) : '';
      final before = i > 0 ? code[i - 1] : '';
      for (final letter in _alphabet) {
        if (ch.isNotEmpty) {
          add(
              start + letter + rest,
              _confused.any(
                  (group) => group.contains(ch) && group.contains(letter)));
        }
        add(start + letter + ch + rest,
            letter == before || letter == ch || letter == 'i');
      }
      if (ch.isNotEmpty) add(start + rest, ch == before || ch == 'i');
      if (rest.isNotEmpty) {
        // Two letters swapped.
        add(start + rest[0] + ch + rest.substring(1), true);
      }
    }
    return out;
  }

  /// Up to three common words that a word typed on another keyboard may also be:
  /// kol is كۆل, but may be قول. They come after the rest, or before it when
  /// nothing there has a meaning: qong is چوڭ rather than an unknown قوڭ.
  List<Reading> _withTyped(String word, List<Reading> exact) {
    final listed = {for (final r in exact) r.entry.lemma};
    final more = <Reading>[];
    for (final codes in _scripts.asTyped(word)) {
      for (final r in _simplestFirst(_readingsOf(codes))) {
        if (more.length == 3) break;
        if (r.entry.meanings.isEmpty ||
            listed.contains(r.entry.lemma) ||
            r.tags.contains('old-spelling') ||
            (_commonness['${r.entry.pos}|${r.entry.stem}'] ?? 0) < 6) {
          continue;
        }
        listed.add(r.entry.lemma);
        more.add(r);
      }
    }
    return exact.any((r) => r.entry.meanings.isNotEmpty)
        ? [...exact, ...more]
        : [...more, ...exact];
  }

  /// Letters: anything longer is no word, and would take too long to guess at.
  static const _longest = 40;

  /// What a word may be that has lost its space or hyphen: ياردەم قىلدى for
  /// ياردەمقىلدى, and بىر-بىرىگە for بىربىرىگە.
  (List<String> listed, List<String> pairs) _apart(String code) {
    final listed = <String, int>{}, pairs = <String, int>{};
    bool isPlain(Reading r) =>
        r.entry.meanings.isNotEmpty && !r.tags.contains('old-spelling');
    int weight(Reading r) =>
        _distance(r) - (_commonness['${r.entry.pos}|${r.entry.stem}'] ?? 0);
    for (var i = 2; i <= code.length - 2; i++) {
      final first = _decode(code.substring(0, i));
      final then = _decode(code.substring(i));
      for (final sign in const ['-', ' ']) {
        final text = '$first$sign$then';
        final found = analyze(text)
            .where((r) =>
                isPlain(r) &&
                !_openEnded.hasMatch(r.entry.stem) &&
                (r.entry.stem.contains(sign) || r.tags.contains('repeated')))
            .firstOrNull;
        if (found != null) listed[text] = weight(found);
      }
      if (i < 3 && code.substring(0, i) != 'bu' || i > code.length - 3) {
        continue;
      }
      final one = _readWord(first).where(isPlain).firstOrNull;
      final other = _readWord(then).where(isPlain).firstOrNull;
      if (one != null && other != null) {
        pairs['$first $then'] = weight(one) + weight(other);
      }
    }
    return (_likeliest(listed), _likeliest(pairs));
  }

  static final _openEnded = RegExp(r'^[- ]|[- ]$');

  static List<String> _likeliest(Map<String, int> scores) =>
      scores.keys.toList()
        ..sort((a, b) =>
            scores[a] != scores[b] ? scores[a]! - scores[b]! : a.compareTo(b));

  /// Known words one letter away from a word that cannot be read, likeliest
  /// first, in Arabic script: for كامىر, كامېر; or its parts, if they were typed
  /// as one. Empty for a word that can be read.
  List<String> suggest(String word, {int most = 5}) {
    final code =
        _scripts.candidates(word).expand((codes) => codes).firstOrNull ?? '';
    if (code.length < 3 || code.length > _longest) return [];
    if (analyze(word).isNotEmpty) return [];
    final once = _slips(code), scores = <String, int>{};
    void weigh(Map<String, int> costs) {
      for (final r in _readingsOf(costs.keys.toList())) {
        if (r.entry.meanings.isEmpty || r.tags.contains('old-spelling')) {
          continue;
        }
        final text = r.steps.last;
        final score = 4 * costs[_encode(_open(text))]! +
            2 * _distance(r) -
            (_commonness['${r.entry.pos}|${r.entry.stem}'] ?? 0);
        if (score < (scores[text] ?? score + 1)) scores[text] = score;
      }
    }

    if (most <= 0) return [];
    weigh(once);
    final (listed, pairs) = _apart(code);
    if (scores.isEmpty &&
        listed.isEmpty &&
        code.length >= 6 &&
        code.length <= 20) {
      weigh(_twoSlips(once));
    }
    return {
      ...listed,
      ..._likeliest(scores),
      if (scores.isEmpty && listed.isEmpty) ...pairs,
    }.take(most).toList();
  }

  // A few words whose reading the books settle, against the rules below:
  // قىلدىكى is "did, that", not "on the hair",
  // and بېرىۋات- is "giving", not "going". What is built on such a word is settled with it.
  bool _isSettled(Reading r) => r.steps
      .any((step) => _settled.contains('$step|${r.entry.pos}|${r.entry.stem}'));

  int _distance(Reading r) =>
      (_isSettled(r) ? -9 : 0) +
      r.steps.length +
      (_rare.contains('${r.entry.pos}|${r.entry.stem}') ? 2 : 0) +
      (r.entry.meanings.isEmpty ? 3 : 0) +
      (r.tags.contains('imperative') &&
              !r.tags.contains('negative') &&
              r.tags.length ==
                  r.steps.length + (r.tags.first == 'old-spelling' ? 2 : 1)
          ? 1
          : 0) +
      (_isUnlikely(r) ? 2 : 0);

  // Adverbs seldom take case endings (ئاستىدا is "under", not from "slowly"), and
  // -ki is seldom "that": بويىدىكى is "by the side of", not "painted, that".
  // قوللارغا is "to the hands", seldom "to one who will support".
  // بېرىمىز is "we give", seldom "our existing"; پەسلىدە is "in the season", not "do go down!".
  // بارمىكىن is "I wonder if there is", not "go!, I wonder";
  // بارمىش is "there is, they say", seldom the old "who went".
  // كىرمىدى is "did not enter", seldom "was it dirt?"; ئاچىمەن is "I open", not "I am a sister".
  bool _isUnlikely(Reading r) =>
      _isFinished(r) ||
      r.tags.contains('that') ||
      // سۆزلەش is "speaking", not "talk with!".
      (r.entry.stem.length > 4 &&
          r.entry.stem.endsWith('ش') &&
          r.tags.join(',') == 'imperative,2sg') ||
      (r.tags.contains('imperative') &&
          const ['emphasis', 'wondering', 'certainly-or-some']
              .any(r.tags.contains)) ||
      (r.tags.contains('future-possible') && r.tags.contains('dative')) ||
      (r.tags.contains('participle') && r.tags.contains('old-form')) ||
      (r.tags.contains('is') &&
          const ['question', 'past', '1sg', '1pl', 'reported']
              .contains(r.tags.skip(r.tags.indexOf('is') + 1).firstOrNull)) ||
      (const ['adverb', 'interjection'].contains(r.entry.pos) &&
          r.tags.any((tag) => tag == 'is' || _nounEndings.contains(tag)));

  // قىلىۋېتىش is "doing completely" and ئىچىۋېتىپ "having drunk up", not "is drinking";
  // ئوقۇۋېتىپ is "while reading".
  bool _isFinished(Reading r) {
    final at = r.tags.indexOf('progressive');
    if (at < 0 || at + 1 >= r.tags.length) return false;
    final next = r.tags[at + 1];
    return next == 'verbal-noun' ||
        next == 'imperative' ||
        (_finishes.contains(r.entry.stem) &&
            (next == 'converb' ||
                r.tags.elementAtOrNull(at + 2) == 'reported'));
  }

  // With a noun ending, a word that is both is the noun: بالىلار is "children", not "immature".
  List<Reading> _simplestFirst(List<Reading> all) {
    // شەھىرى is simply "his city" of شەھەر, so its old spelling شەھىر need not be named.
    final usual = {
      for (final r in all)
        if (!r.tags.contains('old-spelling')) (r.entry.pos, r.entry.lemma),
    };
    final found = [
      for (final r in all)
        if (!r.tags.contains('old-spelling') ||
            !usual.contains((r.entry.pos, r.entry.lemma)))
          r,
    ];
    final nouns = {
      for (final r in found)
        if (r.entry.pos == 'noun' && r.entry.meanings.isNotEmpty) r.entry.stem,
    };
    // A name that is also an everyday word comes after it: باھار "spring".
    final others = {
      for (final r in found)
        if (r.entry.pos != 'name' && r.entry.meanings.isNotEmpty) r.entry.stem,
    };
    // ئاتىمىز is "our father" (ئاتا), since "our horse" (ئات) is ئېتىمىز.
    const owned = {'my', 'your', 'your-polite', 'our'};
    int hasFuller(Reading b) => b.entry.pos == 'noun' &&
            b.entry.stem.length == 3 &&
            owned.contains(b.tags.firstOrNull) &&
            found.any((a) =>
                a.entry.pos == 'noun' &&
                a.entry.stem == '${b.entry.stem}ا' &&
                a.tags.join(',') == b.tags.join(','))
        ? 1
        : 0;
    int oddly(Reading r) => (r.entry.pos == 'adjective' &&
                nouns.contains(r.entry.stem) &&
                r.tags.any(_nounEndings.contains)) ||
            (r.entry.pos == 'name' && others.contains(r.entry.stem))
        ? 1
        : 0;
    final weDo = found.any((r) =>
        r.tags.length == 2 &&
        r.tags[0] == 'present-future' &&
        r.tags[1] == '1pl' &&
        !_rare.contains('${r.entry.pos}|${r.entry.stem}'));
    // باسقۇچى is "its stage", seldom "one who presses"; ئېلىنىڭ is "of the country", not "be taken!".
    final its = found.any((r) =>
        r.entry.pos == 'noun' && r.tags.firstOrNull == 'his-her-its-their');
    // تاشلا is "throw!", seldom "only a stone".
    final doIt = found.any((r) =>
        r.entry.meanings.isNotEmpty && r.tags.join(',') == 'imperative,2sg');
    int far(Reading r) =>
        _distance(r) +
        (!_isSettled(r) &&
                ((weDo && r.tags.contains('our')) ||
                    (doIt &&
                        ((r.entry.pos == 'noun' &&
                                r.tags.join(',') == 'only') ||
                            r.tags.join(',') == 'imperative,2sg,only')) ||
                    (its &&
                        (const {
                              'participle,past,his-her-its-their',
                              'participle,past,your'
                            }.contains(r.tags.take(3).join(',')) ||
                            r.tags.contains('agent-noun') ||
                            r.tags.contains('2sg-honorific') ||
                            (r.tags.contains('imperative') &&
                                r.tags.contains('2sg-polite')))))
            ? 2
            : 0);
    // List.sort is not stable, so the original position breaks ties.
    final indexed = found.indexed.toList()
      ..sort((a, b) {
        final bySteps = far(a.$2) - far(b.$2);
        if (bySteps != 0) return bySteps;
        final byUse = oddly(a.$2) - oddly(b.$2);
        if (byUse != 0) return byUse;
        final byFullness = hasFuller(a.$2) - hasFuller(b.$2);
        if (byFullness != 0) return byFullness;
        final byMeanings =
            b.$2.entry.meanings.length - a.$2.entry.meanings.length;
        return byMeanings != 0 ? byMeanings : a.$1 - b.$1;
      });
    return [for (final (_, reading) in indexed) reading];
  }

  /// The places in [_words] of each word, by its letters and those it is listed
  /// under. Made by the first look-up.
  late final Map<String, List<int>> _places = () {
    final out = <String, List<int>>{};
    for (final (at, word) in _words.indexed) {
      for (final key in {word.code, _lemma(word)}) {
        (out[key] ??= []).add(at);
      }
    }
    return out;
  }();

  List<_Word> _find(String word) {
    for (final codes in _scripts.candidates(_open(word))) {
      final found = {for (final code in codes) ...?_places[code]};
      if (found.isNotEmpty) {
        return [for (final at in found.toList()..sort()) _words[at]];
      }
    }
    return [];
  }

  /// Rewrites a text in another script: arabic, latin (ULY), yengi, turkish or
  /// cyrillic. The script it is in is worked out from its letters unless you
  /// name it with [from]; words that do not fit are left alone. Where the letters
  /// fit several Latin alphabets, the one that gives the most known words is
  /// taken: yahxi is ياخشى, not ياھخى.
  ///
  /// A word that is none by its letters, but is one when typed on another
  /// keyboard, is written as that: bolgan is بولغان. Not so in a text that has
  /// special letters of its alphabet, such as ö or қ.
  String convert(String text, String to, {String? from}) {
    if (from != null) return _scripts.convert(text, to, from: from);
    final spelt = <String, String?>{};
    final hasSpecial = _specialLetter.hasMatch(text.toLowerCase());
    String? spell(String word, String script) {
      if (hasSpecial) return null;
      return spelt.putIfAbsent(word, () {
        final byLetters =
            analyze(_scripts.convert(word, 'arabic', from: script)).any((r) =>
                r.entry.meanings.isNotEmpty &&
                !r.tags.contains('old-spelling'));
        if (byLetters) return null;
        return analyze(word)
            .where((r) =>
                r.entry.meanings.isNotEmpty &&
                r.before.isEmpty &&
                !r.tags.contains('old-spelling'))
            .firstOrNull
            ?.steps
            .last;
      });
    }

    if (_scripts.latinOf(text) != 'latin') {
      return _scripts.convert(text, to, spell: spell);
    }
    final words = [
      for (final m in _latinWord.allMatches(text).take(40)) m[0]!,
    ];
    String? best;
    var most = 0;
    for (final script in ['latin', 'yengi', 'turkish']) {
      final known = words.where((word) {
        final arabic = _scripts.convert(word, 'arabic', from: script);
        return arabic != word &&
            analyze(arabic).any((r) =>
                r.entry.meanings.isNotEmpty &&
                !r.tags.contains('old-spelling'));
      }).length;
      if (known > most) (best, most) = (script, known);
    }
    return _scripts.convert(text, to,
        from: best == 'latin' ? null : best, spell: spell);
  }

  /// A letter that English, Russian and Arabic-script keyboards do not have.
  static final _specialLetter =
      RegExp(r'[^\P{L}a-zа-яё\u0600-\u06ff\ufb50-\ufefe]', unicode: true);

  static final _latinWord =
      RegExp("[a-z\u00c0-\u024f\u0259'’ʼ‘`]+", caseSensitive: false);

  /// Dictionary entries for a word, verb stem or infinitive.
  List<Entry> lookup(String word) {
    final all = _find(word);
    final main = all.where((w) => w.lemma == null);
    return (main.isEmpty ? all : main).map(_describe).toList();
  }

  /// Every word with its letters, in the order of the alphabet. Made by the first browse.
  late final List<(_Word, String)> _inOrder = () {
    String keyOf(String code) => String.fromCharCodes([
          for (final ch in code.split(''))
            if (ch != "'") 33 + _alphabet.indexOf(ch),
        ]);
    final all = <(_Word, String code, String key, int at)>[
      for (final word in _words)
        if (word.lemma == null)
          if (_lemma(word) case final code) (word, code, keyOf(code), 0),
    ];
    final sorted = [
      for (final (at, (word, code, key, _)) in all.indexed)
        (word, code, key, at)
    ]..sort((a, b) {
        final byKey = a.$3.compareTo(b.$3);
        return byKey != 0 ? byKey : a.$4 - b.$4;
      });
    return [for (final (word, code, _, _) in sorted) (word, code)];
  }();

  /// The words in the order of the Uyghur alphabet, a page at a time: [count] of
  /// them, after the first [from]. Only one word class with [pos], only words that
  /// begin with [start], only words with a meaning with [explained], and only words at
  /// least as common in books as [common], from 1 to 8 (0 for any word).
  WordPage browse(
      {String? pos,
      String start = '',
      bool explained = false,
      int common = 0,
      int from = 0,
      int count = 100}) {
    final fits = [
      for (final (word, code) in _inOrder)
        if ((pos == null || word.pos == pos) &&
            (!explained || word.strings('meanings').isNotEmpty) &&
            word.common >= common)
          (word, code),
    ];
    var found = fits;
    if (trimWord(start).isNotEmpty) {
      found = [];
      for (final codes in _scripts.candidates(_open(start))) {
        found = fits.where((word) => codes.any(word.$2.startsWith)).toList();
        if (found.isNotEmpty) break;
      }
    }
    final startAt = from < 0 ? 0 : from;
    final take = count < 0 ? 0 : count;
    return WordPage(found.length, [
      for (final (word, _) in found.skip(startAt).take(take)) _describe(word)
    ]);
  }

  /// Entries with an English word or phrase among their meanings. First those that
  /// mean just that, main meanings before later ones; then those that mention it.
  /// A form such as
  /// "went" or "cities" is looked up as "go" or "city" if nothing means just that.
  /// "Brushing my teeth" finds "to brush one's teeth".
  /// A phrase that no entry has is answered part by part, without small words such
  /// as "the", if there is an answer to each: "I am very tired" gives very and tired.
  /// Verbs come first for "to help", nouns for "a help" or "the help".
  List<Entry> search(String english) {
    // Marks that are not seen come along from web pages: a soft hyphen, or one that
    // turns the writing round.
    final seen = english.replaceAll(_unseen, '').replaceAll('\ufeff', ' ');
    final said = inFull(_simplySaid(seen.replaceAll(_spaces, ' ').trim()));
    final asks = _asksSo.firstMatch(said);
    if (asks != null) {
      return [
        ...search(asks[1]!),
        _inWords('شۇنداقمۇ', 'is that so', 'interjection')
      ];
    }
    return _asTongues(
        said,
        _asChoice(
            said,
            _asAlso(
                said,
                _asCompared(
                    said,
                    _asGiven(_asDesire(_asHowSo(said) ??
                        _eachSentence(said) ??
                        _calledOut(said) ??
                        _asBrother(said) ??
                        _keepingName(said) ??
                        [
                          for (final answer in _answersTo(_joinedByAnd(said)))
                            _asNamed(answer)
                        ]))))));
  }

  static final _whySo = RegExp(
      r'^(.+) why ((?:(?:the|this|that|my|your|his|her|our|their) )?[a-z]+) (is|was|are|were|am) ([a-z]+)[.?!]*$',
      caseSensitive: false);
  static final _howSo = RegExp(
      r'^(.*(?:know|knows|knew|see|sees|saw|understand|remember|forgot|(?:tell|told|ask|asked) (?:me|him|her|us|them|you))) how ([a-z]+) ((?:(?:the|this|that|my|your|his|her|our|their) )?[a-z]+) (is|was|are|were|am)[.?!]*$',
      caseSensitive: false);

  /// "I know why she is sad" is نېمىشقا كۆڭلى يېرىم ئىكەنلىكىنى, as "where she is" is
  /// قەيەردە ئىكەنلىكىنى; "how big it is" قانچىلىك چوڭ.
  List<Entry>? _asHowSo(String said) {
    final why = _whySo.firstMatch(said);
    final how = why == null ? _howSo.firstMatch(said) : null;
    if (why == null && how == null) return null;
    final rules = _english['howSo'] as Map, from = rules['from'] as String;
    final teller = (why ?? how)![1]!, so = (why?[4] ?? how?[2])!;
    final who = (why?[2] ?? how?[3])!, isSo = (why?[3] ?? how?[4])!;
    final small = so.toLowerCase();
    if ((rules['not'] as List).contains(small)) return null;
    final own = how == null ? null : (rules['own'] as Map)[small] as String?;
    final first = own != null ? null : _answersTo(small).firstOrNull;
    if (own == null && first?.pos != 'adjective') return null;
    final parts = _answersTo('$teller where $who $isSo');
    if (parts.length < 2 || !parts.last.lemma.contains(from)) return null;
    final asked =
        own ?? '${rules[why != null ? 'why' : 'how']} ${first!.lemma}';
    return [
      ...parts.take(parts.length - 1),
      _inWords(
          parts.last.lemma.replaceFirst(from, '$asked ئىكەن'),
          why != null ? 'why $who $isSo $so' : 'how $so $who $isSo',
          parts.last.pos,
          parts.last.stem)
    ];
  }

  static final _tongueVerb = RegExp(
      r'\b(?:speak|spoke|know|knew|learn|stud[iy]|read|writ|wrote|teach|taught|underst)',
      caseSensitive: false);
  static final _firstWord = RegExp('^[a-z]+', caseSensitive: false);

  /// "He speaks English and Uyghur" says both alike: ئىنگلىزچە ۋە ئۇيغۇرچە.
  List<Entry> _asTongues(String said, List<Entry> parts) {
    final tongues = (_english['opposite'] as Map)['tongues'] as Map;
    if (!_tongueVerb.hasMatch(said) ||
        !parts.any((part) =>
            part.lemma.endsWith('چە') && tongues.containsValue(part.lemma))) {
      return parts;
    }
    return [
      for (final part in parts)
        _asTongue(
            part,
            tongues[_firstWord
                .firstMatch(part.meanings.firstOrNull ?? '')?[0]
                ?.toLowerCase()] as String?)
    ];
  }

  Entry _asTongue(Entry part, String? tongue) {
    if (tongue == null ||
        !const ['noun', 'name', 'adjective'].contains(part.pos)) {
      return part;
    }
    final people = tongue.substring(0, tongue.length - 2);
    if (!['', ' تىلى', ' تىلىنى'].any((end) => part.lemma == '$people$end')) {
      return part;
    }
    final plain = _inWords(tongue, '', 'noun', tongue);
    return Entry(
        pos: 'noun',
        lemma: tongue,
        latin: plain.latin,
        ipa: plain.ipa,
        stem: tongue,
        meanings: part.meanings,
        uncertain: false);
  }

  static final _isIt = RegExp('^(?:is|are|am|was|were) ', caseSensitive: false);
  static final _asksEnd = RegExp(r'مۇ(?:سىز|سىلەر)?$');

  /// "Is it a cat or a dog" asks about both: مۈشۈكمۇ ياكى ئىتمۇ.
  List<Entry> _asChoice(String said, List<Entry> parts) {
    final at = parts.length - 2;
    if (at < 1 || parts[at].lemma != 'ياكى' || !_isIt.hasMatch(said)) {
      return parts;
    }
    final asked = _asksEnd.firstMatch(parts[at - 1].lemma), last = parts.last;
    if (asked == null ||
        !const ['noun', 'adjective', 'name'].contains(last.pos) ||
        _asksEnd.hasMatch(last.lemma)) {
      return parts;
    }
    final plain = _inWords(
        '${last.lemma.replaceFirst(_openEnd, 'ى')}${asked[0]}',
        '',
        last.pos,
        last.stem);
    return [
      ...parts.take(at + 1),
      Entry(
          pos: last.pos,
          lemma: plain.lemma,
          latin: plain.latin,
          ipa: plain.ipa,
          stem: last.stem,
          meanings: last.meanings,
          uncertain: false)
    ];
  }

  /// "He came too", "he also came".
  static final _also = RegExp(
      r"^(?!.*\b(?:and|but|because|if|when|or|only|not also)\b)([^,;]+?)(?:,? (?:too|also|as well)| also ([^,;]+?))[.?!]*$",
      caseSensitive: false);

  static final _asWell = RegExp(r' as well[.?!]*$', caseSensitive: false);
  static final _tooOr = RegExp(r'(too|as well)[.?!]*$', caseSensitive: false);

  /// Whoever it is about.
  static final _alsoWho = RegExp(
      r"^(?:(?:is|are|am|was|were|do|does|did|can|could|will|would|should|has|have) )?(?:(i|you|he|she|it|we|they)|(?:there (?:is|are|was|were) )?((?:(?:the|a|an|some|my|your|his|her|our|their|this|that|these|those) )?[a-z']+))\b",
      caseSensitive: false);

  static final _ofWhom =
      RegExp('^(?:ماڭا|سىزگە|ئۇنىڭ|بىزگە|ئۇلار|مېنىڭ|سىزنىڭ|بىزنىڭ)');

  /// "My brother came too" is ئاكاممۇ كەلدى: whoever it is true of takes مۇ.
  List<Entry> _asAlso(String said, List<Entry> parts) {
    final also = _english['also'] as Map, and = also['and'] as String;
    final so = _asWell.hasMatch(said) || parts.any((part) => part.lemma == and)
        ? _also.firstMatch(said)
        : null;
    if (so == null) return parts;
    final rest = so[2] == null ? so[1]! : '${so[1]} ${so[2]}';
    final of = _alsoWho.firstMatch(rest), known = search(rest);
    if (of == null || known.any((part) => part.lemma == and)) return parts;
    final word = _tooOr.firstMatch(said)?[1]!.toLowerCase() ?? 'also';
    final person = of[1]?.toLowerCase();
    final one = person != null
        ? (also['whoever'] as Map)[person] as String?
        : _answersTo(of[2]!)
            .where((each) => known.any((part) =>
                part.lemma == each.lemma ||
                part.lemma.startsWith('${each.lemma} ')))
            .lastOrNull
            ?.lemma;
    Entry put(String lemma, String pos, String stem, List<String> meanings) {
      final plain = _inWords(lemma, '', pos, stem);
      return Entry(
          pos: pos,
          lemma: plain.lemma,
          latin: plain.latin,
          ipa: plain.ipa,
          stem: stem,
          meanings: ['${meanings.first} $word', ...meanings.skip(1)],
          uncertain: false);
    }

    final at = known.indexWhere((part) =>
        one != null && (part.lemma == one || part.lemma.startsWith('$one ')));
    if (at >= 0) {
      final part = known[at];
      return [
        ...known.take(at),
        put('${one!.replaceFirst(_openEnd, 'ى')}مۇ${part.lemma.substring(one.length)}',
            part.pos, part.stem, part.meanings),
        ...known.skip(at + 1)
      ];
    }
    if (person == null ||
        known.isEmpty ||
        _ofWhom.hasMatch(known.first.lemma)) {
      return parts;
    }
    return [
      put('${one}مۇ', 'pronoun', one!, [person == 'i' ? 'I' : of[1]!]),
      ...known
    ];
  }

  static final _hasEnding = RegExp(r'(?:نى|نىڭ|[غقگك][اە]|[دت][اە]|[دت]ىن)$');
  static final _toEnding = RegExp(r'[غقگك][اە]$');
  static final _ownOne = RegExp(r'^(?:my|your|his|her|our|their) ');

  /// "He told Mary his age" is مارىيەگە يېشىنى: whoever is told or given something,
  /// before what it is.
  List<Entry> _asGiven(List<Entry> parts) {
    final givesTo = (_english['objects'] as Map)['givesTo'] as List;
    return [
      for (final (i, part) in parts.indexed)
        i == 0 || i + 1 >= parts.length
            ? part
            : _givenTo(part, parts[i - 1], parts[i + 1], givesTo) ?? part
    ];
  }

  Entry? _givenTo(Entry part, Entry verb, Entry next, List givesTo) {
    final meaning = part.meanings.firstOrNull ?? '';
    final isOwn = _ownOne.hasMatch(meaning), isName = part.pos == 'name';
    if (verb.pos != 'verb' ||
        !givesTo.contains(verb.stem) ||
        !(part.pos == 'noun' || isName) ||
        _hasEnding.hasMatch(part.lemma) ||
        !(next.lemma.endsWith('نى') ||
            (isOwn || isName) && next.lemma.endsWith(' ھەققىدە'))) {
      return null;
    }
    final to = _answersTo(
            'to ${isOwn || isName ? '' : 'the '}${meaning.split(',').first}')
        .where((one) => one.stem == part.stem && _toEnding.hasMatch(one.lemma))
        .firstOrNull;
    return to == null
        ? null
        : Entry(
            pos: part.pos,
            lemma: to.lemma,
            latin: to.latin,
            ipa: to.ipa,
            stem: to.stem,
            meanings: part.meanings,
            uncertain: to.uncertain);
  }

  static final _than = RegExp(' than ', caseSensitive: false);
  static final _fromEnd = RegExp(r'[دت]ىن$');
  static final _moreSo =
      RegExp(r'^(.+)(?:راق|رەك)(مەن|سىز|سىلەر|مىز|مۇ|مۇسىز|دۇر| .+)?$');

  /// "Taller than you" is سىزدىن ئېگىز: where something is compared with something,
  /// ئېگىزرەك says no more.
  List<Entry> _asCompared(String said, List<Entry> parts) {
    if (!_than.hasMatch(said) ||
        !parts.any((part) => _fromEnd.hasMatch(part.lemma))) {
      return parts;
    }
    return [
      for (final part in parts)
        switch (const ['adjective', 'adverb'].contains(part.pos)
            ? _moreSo.firstMatch(part.lemma)
            : null) {
          final more?
              when part.stem.isNotEmpty &&
                  more[1]!.length >= part.stem.length =>
            _asPlain(part, more[1]!, more[2] ?? ''),
          _ => part,
        }
    ];
  }

  Entry _asPlain(Entry part, String base, String rest) {
    final before = base.substring(0, base.length - part.stem.length);
    final plain = _inWords('$before${part.stem}$rest', '', part.pos, part.stem);
    return Entry(
        pos: part.pos,
        lemma: plain.lemma,
        latin: plain.latin,
        ipa: plain.ipa,
        stem: part.stem,
        meanings: part.meanings,
        uncertain: false);
  }

  late final _desire = _english['desire'] as Map;
  static final _wishedThing = RegExp(r'^(?:not )?to ');
  static final _wishedForm = RegExp(r'(?:ش|لىق|لىك)(?:نى)?$');
  static final _wishWho =
      RegExp(r'\b(?:i|you|he|she|it|we|they)\b', caseSensitive: false);
  static final _toAtEnd = RegExp(r' to$');
  static final _openEnd = RegExp(r'(?<=..)[اە]$');

  /// "I want to go" is بارغۇم بار, and "my son wants to go" ئوغلۇمنىڭ بارغۇسى بار, if each
  /// wish is for one thing.
  List<Entry> _asDesire(List<Entry> parts) {
    final ends = _desire['ends'] as Map, being = _desire['being'] as Map;
    bool isWish(Entry part) =>
        part.stem == _desire['stem'] && ends.containsKey(part.lemma);
    final at = parts.indexWhere(isWish);
    if (at < 0 || at + 1 >= parts.length) return parts;
    bool isDone(Entry part) =>
        part.meanings.isNotEmpty &&
        _wishedThing.hasMatch(part.meanings.first) &&
        _wishedForm.hasMatch(part.lemma);
    final wish = parts[at], next = parts[at + 1];
    if (!isDone(next)) return parts;
    for (final (i, part) in parts.indexed) {
      if (isDone(part) && (i == 0 || !isWish(parts[i - 1]))) return parts;
    }
    final [owner as String, end as String] = ends[wish.lemma] as List;
    final said = '${wish.meanings.first.replaceFirst(_toAtEnd, '')} '
        '${next.meanings.first}';
    final rest = parts.sublist(0, at);
    if (next.lemma.endsWith('بولۇشنى')) {
      final will = being[wish.lemma] as String?;
      if (will == null) return parts;
      final what =
          next.lemma.substring(0, next.lemma.length - 'بولۇشنى'.length);
      return [
        ...rest,
        _inWords(what + will, said, 'verb', next.stem),
        ..._asDesire(parts.sublist(at + 2))
      ];
    }
    if (next.pos != 'verb') return parts;
    final plain =
        conjugate(next.stem, const ['verbal-noun', 'accusative']).firstOrNull;
    final form = conjugate(next.stem, ['desire', owner]).firstOrNull;
    if (plain == null || form == null || !next.lemma.endsWith(plain)) {
      return parts;
    }
    // Whoever wants it owns the wish.
    final whose = _desire['whose'] as Map;
    var who = at - 1;
    while (who > 0 && parts[who].pos == 'adverb') {
      who--;
    }
    if (who >= 0 &&
        (whose.containsKey(parts[who].lemma.split(' ').last) ||
            const ['noun', 'name', 'pronoun'].contains(parts[who].pos) &&
                !_wishWho.hasMatch(wish.meanings.first))) {
      final one = parts[who], words = one.lemma.split(' ');
      final last = words.removeLast();
      final of = whose[last] as String? ??
          '${one.pos == 'noun' ? last.replaceFirst(_openEnd, 'ى') : last}نىڭ';
      final owned = _inWords([...words, of].join(' '), '', one.pos, one.stem);
      rest[who] = Entry(
          pos: one.pos,
          lemma: owned.lemma,
          latin: owned.latin,
          ipa: owned.ipa,
          stem: one.stem,
          meanings: one.meanings,
          uncertain: false);
    }
    final before = next.lemma.substring(0, next.lemma.length - plain.length);
    return [
      ...rest,
      _inWords('$before$form $end', said, 'verb', next.stem),
      ..._asDesire(parts.sublist(at + 2))
    ];
  }

  /// "He is here, right?" and "he is here, isn't he?"
  static final _asksSo = RegExp(
      r'''^([^ ]+ .+?), ?(?:right|correct|is that right|am i right|huh|eh|(?:is|are|was|were|do|does|did|can|could|will|would|should|has|have|had|wo|ca)n['’]?t (?:i|you|he|she|it|we|they))\?*$''',
      caseSensitive: false);

  static final _quoted = RegExp(r'''^["“”«»]([^"“”«»]+)["“”«»]([.?!]*)$''');
  static final _pleaseComma =
      RegExp(r'^please, ?(?=[a-z])', caseSensitive: false);
  static final _andFirst =
      RegExp(r'^and,? (?=[^ ]+ [^ ]+ [^ ])', caseSensitive: false);
  static final _notFirst = RegExp(
      r'(^(?:why )?|, )(is|are|was|were|do|does|did|could|would|should|has|have|had) not (?=(?:i|you|he|she|it|we|they)(?: |\?*$))',
      caseSensitive: false);
  static final _notFirstOf = RegExp(
      r'^((?:why )?)(is|are|was|were|does|did) not (?=(?:my|your|his|her|our|their|the|this|that) )',
      caseSensitive: false);

  /// Without what changes nothing: the marks of a quotation, the comma of "please, sit",
  /// the "and" a sentence begins with, and "is not he" for "isn't he".
  static String _simplySaid(String said) => said
      .replaceFirstMapped(_quoted, (m) => '${m[1]}${m[2]}')
      .replaceFirst(_pleaseComma, 'please ')
      .replaceFirst(_andFirst, '')
      .replaceFirstMapped(_notFirst, (m) => "${m[1]}${m[2]}n't ")
      .replaceFirstMapped(_notFirstOf, (m) => "${m[1]}${m[2]}n't ");

  /// Where a name is said to do something, and where something is done with it.
  static final _namedIn = [
    RegExp(
        r'^(?!(?:whoever|whichever|wherever|whenever|thus|furthermore|guys|gentlemen)\b)([a-z]{3,}) (?:and i|loves|likes|lives|works|wants|knows|studies|'
        r'teaches|speaks|reads|writes|plays|eats|drinks|goes|comes|needs|'
        r'sleeps|sings|cooks|went|came|said|met|saw|bought|ate|drank|gave|'
        r'told|read|wrote)\b',
        caseSensitive: false),
    RegExp(
        r'\b(?:met|meet|help|helped|tell|told|ask|asked|(?:go|going|went|'
        r'come|came|play|played|live|work|worked|talk|talked|talking|speak|'
        r'spoke) with|(?:talk|talked|talking|speak|'
        r'spoke) to) ([a-z]{3,})(?= |\W*$)',
        caseSensitive: false),
    RegExp(
        r'^(?!(?:whoever|whichever|wherever|whenever|thus|furthermore|guys|gentlemen)\b)'
        r'([a-z]{3,}) ([a-z]+)\b',
        caseSensitive: false),
    RegExp(
        r'\b(?:did|does|will|can|could|should|would|is|was|has) '
        r'(?!there\b|this\b|that\b)([a-z]{3,})(?= [a-z])',
        caseSensitive: false),
  ];

  /// Whether "he yawned" is one verb, so that "Kevin yawned" says what Kevin did.
  bool _doesSo(String word) {
    final answers = _answersTo('he $word');
    return answers.length == 1 &&
        answers[0].pos == 'verb' &&
        answers[0].meanings.first == 'he $word';
  }

  static final _brother = RegExp(r'\bbrother\b', caseSensitive: false);

  /// The endings that go by the sounds of a name: as on جون, and then on a name with
  /// back vowels, back and hard (ماكس), front, front and hard (كەيت).
  static const _nameEndings = [
    [('غا', 'gha'), ('غا', 'gha'), ('قا', 'qa'), ('گە', 'ge'), ('كە', 'ke')],
    [
      ('غىچە', 'ghiche'),
      ('غىچە', 'ghiche'),
      ('قىچە', 'qiche'),
      ('گىچە', 'giche'),
      ('كىچە', 'kiche')
    ],
    [
      ('دىكى', 'diki'),
      ('دىكى', 'diki'),
      ('تىكى', 'tiki'),
      ('دىكى', 'diki'),
      ('تىكى', 'tiki')
    ],
    [
      ('دىن', 'din'),
      ('دىن', 'din'),
      ('تىن', 'tin'),
      ('دىن', 'din'),
      ('تىن', 'tin')
    ],
    [
      ('دەك', 'dek'),
      ('دەك', 'dek'),
      ('تەك', 'tek'),
      ('دەك', 'dek'),
      ('تەك', 'tek')
    ],
    [('دا', 'da'), ('دا', 'da'), ('تا', 'ta'), ('دە', 'de'), ('تە', 'te')],
  ];
  static final _onNameAfter = RegExp(r'^(?:مەن|سىز|مىز|مۇ)*$');
  static final _unsaidE = RegExp(r'[aeiouy][^aeiouy]+e$');
  static final _hardEnd = RegExp(r'(?:[ptksfxcq]|[cstp]h)$');
  static final _lastVowels = RegExp(r'[aeou]+[iy]?(?=[^aeou]*$)');
  static final _frontBeforeSilent = RegExp(r'(?:a[iy]?|e[aeiy]?)[^aeiouy]+$');
  static final _frontVowels = RegExp(r'(?:e|[ae][iy]|ea)$');

  /// An ending on a name that no entry has, and that in Latin letters: غا is قا after
  /// Mark and كە after Kate. English spelling tells the sounds of a name only roughly.
  /// Null if it is no ending of a name.
  static (String, String)? _onName(String name, String ending, String latin) {
    if (const ['', 'نى', 'نىڭ', 'مۇ'].contains(ending) ||
        ending.startsWith(' ')) {
      return (ending, latin);
    }
    final found = _nameEndings
        .where((forms) =>
            ending.startsWith(forms[0].$1) &&
            _onNameAfter.hasMatch(ending.substring(forms[0].$1.length)))
        .firstOrNull;
    if (found == null) return null;
    final low = name.toLowerCase(), isSilent = _unsaidE.hasMatch(low);
    final said = isSilent ? low.substring(0, low.length - 1) : low;
    final isHard = _hardEnd.hasMatch(said);
    final last = _lastVowels.firstMatch(said)?[0];
    final isBack = isSilent
        ? !_frontBeforeSilent.hasMatch(said)
        : last != null && !_frontVowels.hasMatch(last);
    final (asSaid, asLatin) = found[0];
    final (put, putLatin) = found[1 + (isBack ? 0 : 2) + (isHard ? 1 : 0)];
    final apart = said.endsWith('n') && putLatin.startsWith('g') ? "'" : '';
    return (
      put + ending.substring(asSaid.length),
      '$apart$putLatin${latin.replaceFirst("'", '').substring(asLatin.length)}'
    );
  }

  static final _called = RegExp(
      r'^([A-Z][a-z]{2,}), (?!(?:and|or|but|who|whose|which|where|the|a|an) |'
      r'[A-Z][a-z]+(?:,| (?:and|or)\b))([^,]+ [^,]+)$');

  /// "Helen, this is my cousin": the name, and then what is said.
  List<Entry>? _calledOut(String said) {
    final found = _called.firstMatch(said);
    if (found == null) return null;
    final name = found[1]!, rest = found[2]!;
    final known = _answersTo(name.toLowerCase()).firstOrNull;
    if (known != null && known.pos != 'name') return null;
    final answers = search(rest), best = _bestOf(rest, answers);
    if (answers.isEmpty) return null;
    return [
      known ??
          Entry(
              pos: 'name',
              lemma: name,
              latin: name,
              ipa: '',
              stem: name,
              meanings: [name],
              uncertain: false),
      ...(best != null ? [best] : answers)
    ];
  }

  /// "John and I are friends", "I went with Kevin" and "Kevin loves music" are said as
  /// of "my brother", ئاكام, and the name is put in its place.
  List<Entry>? _asBrother(String said) {
    if (_brother.hasMatch(said)) return null;
    for (final shape in _namedIn) {
      final found = shape.firstMatch(said);
      if (found == null) continue;
      final typed = found[1]!, low = typed.toLowerCase();
      final known = _answersTo(low).firstOrNull;
      if (known != null
          ? known.pos != 'name'
          : !typed.startsWith(RegExp('[A-Z]'))) {
        continue;
      }
      // "Kevin yawned": whatever verb it is, "he yawned" has an answer.
      if (found.groupCount > 1 && !_doesSo(found[2]!.toLowerCase())) continue;
      final name = typed[0].toUpperCase() + typed.substring(1);
      final stem = known?.stem ?? name;
      final at = found.start + found[0]!.indexOf(typed);
      final parts =
          search(said.replaceRange(at, at + typed.length, 'my brother'));
      // The name as said here, or nothing if it cannot take this ending.
      Entry? put(Entry part) {
        final ending = part.lemma.substring(5);
        final asked = const {'غا': 'to', 'دىن': 'from'}[ending];
        final form = asked == null || known == null
            ? null
            : _answersTo('$asked $low')
                .where((entry) => entry.stem == stem)
                .firstOrNull;
        final on = form != null || (known != null && asked != null)
            ? null
            : _onName(known?.latin ?? name, ending, part.latin.substring(4));
        if (form == null && on == null) return null;
        return Entry(
            pos: part.pos == 'noun' ? 'name' : part.pos,
            lemma: form?.lemma ?? (known?.lemma ?? name) + on!.$1,
            latin: form?.latin ?? (known?.latin ?? name) + on!.$2,
            ipa: '',
            stem: stem,
            meanings: [part.meanings.first.replaceFirst('my brother', name)],
            uncertain: part.uncertain);
      }

      bool isBrother(Entry part) =>
          part.stem == 'ئاكا' && part.lemma.startsWith('ئاكام');
      final all = [for (final part in parts) isBrother(part) ? put(part) : part]
          .nonNulls
          .toList();
      if (parts.any(isBrother) && all.isNotEmpty) return all;
    }
    return null;
  }

  static final _toldName = RegExp(
      r'^(?:my|your|his|her) name is ([a-z]{2,})\W*$',
      caseSensitive: false);
  static final _titled =
      RegExp(r'\b(?:[Mm]rs?|[Mm]s|Miss)\.? (?!John\b)([A-Z][a-z]{2,})\b');
  static final _typedName = RegExp(
      r"(?<=[a-z,] )[A-Z][a-z]{2,}\b|^(?!(?:Who|Which|Where|When)ever\b|Thus\b|Furthermore\b|Guys\b|Gentlemen\b)[A-Z][a-z]{2,}(?=['’]s |,? "
      r"(?:is|was|will|can|has|had|and|does|did|doesn['’]t|didn['’]t|won['’]t|"
      r"can['’]t|isn['’]t|wasn['’]t|loves|likes|lives|works|wants|knows|went|"
      r"came|said) )");

  /// "My name is Adam" and "Kevin is my friend": a name that no entry has stays as it
  /// was typed. John, which has one, stands in for it, and it is put back if no ending
  /// was added.
  List<Entry>? _keepingName(String said) {
    final told = _toldName.firstMatch(said)?[1];
    // "Mr. Smith" is no blacksmith.
    final typed = told ??
        _titled.firstMatch(said)?[1] ??
        _typedName
            .allMatches(said)
            .map((m) => m[0]!)
            .where((word) => _answersTo(word.toLowerCase()).isEmpty)
            .firstOrNull;
    if (typed == null) return null;
    final known =
        told == null ? const <Entry>[] : _answersTo(typed.toLowerCase());
    if (known.firstOrNull?.pos == 'name' ||
        known.isNotEmpty &&
            known.first.pos != 'noun' &&
            !typed.startsWith(RegExp('[A-Z]'))) {
      return null;
    }
    // A second name needs another to stand in for it: "Brenda and Keisha".
    final standIn = const [('John', 'جون'), ('Tom', 'توم')]
        .where((one) => !RegExp('\\b${one.$1}\\b').hasMatch(said))
        .firstOrNull;
    if (standIn == null) return null;
    final (stand, standsAs) = standIn;
    final name = typed[0].toUpperCase() + typed.substring(1);
    final parts = search(said.replaceFirst(RegExp('\\b$typed\\b'), stand));
    // Mark is a sign first, but there is a name too. "I am Adam" is مەن Adam, with no
    // ending on the name.
    final own = known
        .where((entry) =>
            entry.pos == 'name' && entry.meanings.first.startsWith(name))
        .firstOrNull;
    final lemma = own?.lemma ?? name, latin = own?.latin ?? name;
    bool isMe(Entry part) => part.lemma == '${standsAs}مەن';
    (String, String)? tail(Entry part) => !part.lemma.startsWith(standsAs) ||
            !(part.meanings.firstOrNull ?? '').contains(stand)
        ? null
        : isMe(part)
            ? ('', '')
            : _onName(latin, part.lemma.substring(3), part.latin.substring(3));
    if (!parts.any((part) => tail(part) != null)) return null;
    Entry named(Entry part) {
      final on = tail(part);
      if (on == null) return part;
      return Entry(
          pos: part.pos,
          lemma: isMe(part) ? 'مەن $lemma' : lemma + on.$1,
          latin: isMe(part) ? 'men $latin' : latin + on.$2,
          ipa: on.$1 == '' ? own?.ipa ?? '' : '',
          stem: own?.stem ?? name,
          meanings: [part.meanings.first.replaceFirst(stand, name)],
          uncertain: part.uncertain);
    }

    return [for (final part in parts) named(part)];
  }

  static final _unseen =
      RegExp('[\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069\u00ad]');
  static final _listed = RegExp(
      r'^ *(i|you|he|she|we|they|(my|your|his|her|our|their|the) [a-z]+) '
      r'[^?]*, .*\band ',
      caseSensitive: false);
  static final _notListed = RegExp(
      r'\b(am|is|are|was|were|be|been|have|has|had|not|if|when|because|while|'
      r"after|before|although|who|that|which)\b|n't",
      caseSensitive: false);
  static const _measures = {
    'cup', 'glass', 'piece', 'bottle', 'bowl', 'plate', 'slice', //
    'kilo', 'kilogram', 'pair', 'box', 'bag', 'handful',
  };
  static final _forALiving =
      RegExp(r'^ *what do(es)? .* do for a living\W*$', caseSensitive: false);
  static final _afterComma = RegExp(r', ([a-z]+)\b', caseSensitive: false);

  /// "He came home, ate and slept" is "he came home and ate and slept", but "I bought
  /// bread, milk and eggs" stays.
  String _joinedByAnd(String english) => _forALiving.hasMatch(english)
      // "For a living" adds nothing to "what do you do".
      ? english.replaceFirst(
          RegExp(r' for a living\W*$', caseSensitive: false), '')
      : !_listed.hasMatch(english) || _notListed.hasMatch(english)
          ? english
          : english.replaceAllMapped(
              _afterComma,
              (part) => _isPastForm(part[1]!.toLowerCase())
                  ? ' and ${part[1]}'
                  : part[0]!);

  static final _name = RegExp(r'\b[A-Z][a-z]+');

  /// "In kashgar" is "in Kashgar": the capitals of names, as the dictionary word
  /// behind the answer has them.
  Entry _asNamed(Entry answer) {
    // "My Uyghur" is marked as the language on the way.
    if (answer.meanings.firstOrNull?.contains('_tongue') ?? false) {
      answer = Entry(
          pos: answer.pos,
          lemma: answer.lemma,
          latin: answer.latin,
          ipa: answer.ipa,
          stem: answer.stem,
          meanings: [answer.meanings.first.replaceFirst('_tongue', '')],
          uncertain: answer.uncertain);
    }
    if (answer.meanings.length != 1 ||
        answer.meanings[0].isEmpty ||
        RegExp('[A-Z][a-z]').hasMatch(answer.meanings[0])) {
      return answer;
    }
    final names = {
      for (final entry in lookup(answer.stem))
        if (entry.stem == answer.stem)
          for (final meaning in entry.meanings)
            for (final match in _name.allMatches(meaning)) match[0]!,
    };
    if (names.isEmpty) return answer;
    final said =
        answer.meanings[0].replaceAllMapped(RegExp(r'\b[a-z]+'), (match) {
      final word = match[0]!;
      final name = word[0].toUpperCase() + word.substring(1);
      return names.contains(name) ? name : word;
    });
    return said == answer.meanings[0]
        ? answer
        : Entry(
            pos: answer.pos,
            lemma: answer.lemma,
            latin: answer.latin,
            ipa: answer.ipa,
            stem: answer.stem,
            meanings: [said],
            uncertain: answer.uncertain);
  }

  /// "My leg is broken" is پۇتۇم سۇندى, as "I broke my leg" is, and pills are drunk:
  /// "take two pills" is ئىككى تابلىت ئىچىڭ.
  List<Entry>? _unwell(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    final bone = RegExp(r'^(my|your|his|her) ([a-z]+) (?:is|was) broken$')
        .firstMatch(said);
    if (bone != null) {
      final who =
          const {'my': 'i', 'your': 'you', 'his': 'he', 'her': 'she'}[bone[1]];
      final found = _answersTo('$who broke ${bone[1]} ${bone[2]}').firstOrNull;
      return found != null && found.lemma.contains(' سۇن')
          ? [_inWords(found.lemma, said, found.pos, found.stem)]
          : null;
    }
    if (RegExp(r'^how long (have|has) [a-z]+ been sick$').hasMatch(said)) {
      return _answersTo(said.replaceFirst(RegExp(r'sick$'), 'ill'));
    }
    final pills = RegExp(
            r'^(.*\b)?(take|takes|took|taking) ((?:(?:this|that|these|those|my|your|his|her|our|their|the|any|some|more|an?|[a-z]+) ){1,2})(medicines?|pills?|tablets?)(?! (?:to|from|out|back|away)\b)\b')
        .firstMatch(said);
    if (pills == null ||
        RegExp(r' (?!this|that|these|those|my|your|his|her|our|their|the|any|some|more|an?)[a-z]+ $')
                .hasMatch(' ${pills[3]}') &&
            _count(pills[3]!.trim().split(' ').last) <= 0) {
      return null;
    }
    final before = pills[1] ?? '';
    final drinks = const {
      'take': 'drink',
      'takes': 'drinks',
      'took': 'drank',
      'taking': 'drinking'
    }[pills[2]];
    return _answersTo(
        '$before$drinks ${said.substring(before.length + pills[2]!.length + 1)}');
  }

  static const _goes = {
    'take': 'go',
    'takes': 'goes',
    'took': 'went',
    'taken': 'gone',
    'taking': 'going',
    'walk': 'go',
    'walks': 'goes',
    'walked': 'went',
    'walking': 'going'
  };
  static const _gets = {
    'take': 'get',
    'takes': 'gets',
    'took': 'got',
    'taken': 'got',
    'taking': 'getting'
  };

  /// "The chair I sat on" is مەن ئولتۇرغان ئورۇندۇق, "everything you need" سىزگە
  /// كېرەكلىك ھەممە نەرسە, and "as soon as you can" ئىمكانقەدەر تېز.
  List<Entry>? _aboutWhom(String english) {
    final said = english
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'[.?!]+$'), '')
        .replaceAll(RegExp("n['’]t\\b"), ' not');
    final rules = _english['related'] as Map;
    // Two blanks say that this was asked here already.
    if (said.contains('  ')) return null;
    if (RegExp(r'\b(go|goes|went|going|gone) on (?:a )?(?:holiday|vacation)\b')
        .hasMatch(said)) {
      return _answersTo(said.replaceFirst(
          RegExp(r' on (a )?(holiday|vacation)'), ' on  vacation'));
    }
    if (RegExp(r'\bon (?:a )?(?:holiday|vacation)\b').hasMatch(said)) {
      return _answersTo(said.replaceFirst(
          RegExp(r'\bon (?:a )?(?:holiday|vacation)\b'), 'on  vacation'));
    }
    final known = RegExp(
            r'^(i|you|he|she|we|they) (know|knows|knew) (the (?!reason)[a-z]+ (?:i|you|he|she|we|they|who) .+)$')
        .firstMatch(said);
    if (known != null) {
      final knows = _answersTo(
              '${known[1]} ${known[2]} ${known[3]!.split(' ').take(2).join(' ')}')
          .firstOrNull;
      final seen = _answersTo('i saw ${known[3]}');
      return knows != null && seen.length > 1 && seen[0].pos == 'verb'
          ? [knows, ...seen.skip(1)]
          : null;
    }
    final all = RegExp(
            r'^(.*\b)?everything (i|you|he|she|we|they) (have|has|had|need|needs)$')
        .firstMatch(said);
    if (all != null) {
      final before = all[1] ?? '';
      final please = before != '' &&
              !RegExp(r'^(i|you|he|she|we|they|please) ').hasMatch(before)
          ? 'please '
          : '';
      final found = _answersTo('$please${before}everything');
      final parts = before == '' ? found.take(1).toList() : found;
      final at = parts.indexWhere((part) =>
          part.lemma.startsWith('ھەممە') || part.lemma.startsWith('ھەممى'));
      if (at < 0) return null;
      final isGoal = parts[at].lemma.endsWith('نى');
      final lemma = all[3]!.startsWith('ha')
          ? 'بار ${(rules['own'] as Map)[all[2]]} ھەممىسى${isGoal ? 'نى' : ''}'
          : '${(rules['to'] as Map)[all[2]]} كېرەكلىك ھەممە ${isGoal ? 'نەرسىنى' : 'نەرسە'}';
      return [
        ...parts.take(at),
        _inWords(lemma, 'everything ${all[2] == 'i' ? 'I' : all[2]} ${all[3]}',
            'noun', 'نەرسە'),
        ...parts.skip(at + 1)
      ];
    }
    final nothing = RegExp(
            r'^nothing ((?:i|you|he|she|we|they) (?:say|says|said|did|does|do|told me)) (is|was) ([a-z]+)$')
        .firstMatch(said);
    if (nothing != null) {
      final parts = _answersTo(
          'everything ${nothing[1]} ${nothing[2]} not ${nothing[3]}');
      return parts.any((part) => part.lemma == 'ھەممە نەرسە')
          ? [
              for (final part in parts)
                part.lemma == 'ھەممە نەرسە'
                    ? _inWords('ھېچنەرسە', 'nothing', 'noun')
                    : part
            ]
          : null;
    }
    final can = RegExp(
            r'^(.+?) as (much|many|soon|fast|quickly|early|often|slowly|quietly|well|long) as (?:(?:i|you|he|she|we|they) (?:can|could)|possible)$')
        .firstMatch(said);
    if (can != null) {
      final parts = _answersTo(
          '${RegExp(r'^(i|you|he|she|we|they) ').hasMatch(can[1]!) ? '' : 'please '}${can[1]}');
      final how = const {
        'much': 'كۆپ',
        'many': 'كۆپ',
        'soon': 'تېز',
        'fast': 'تېز',
        'quickly': 'تېز',
        'early': 'بالدۇر',
        'often': 'كۆپ',
        'slowly': 'ئاستا',
        'quietly': 'جىم',
        'well': 'ياخشى',
        'long': 'ئۇزۇن'
      }[can[2]];
      return parts.firstOrNull?.pos == 'verb'
          ? [
              ...parts,
              _inWords(
                  'ئىمكانقەدەر $how',
                  said
                      .substring(can[1]!.length + 1)
                      .replaceFirst(RegExp(r'\bi\b'), 'I'),
                  'adverb')
            ]
          : null;
    }
    final used = RegExp(
            r'^(i|he|she|we|they) (am not|is not|are not|am|is|are|got|have got|has got) used to ([a-z]+ing\b.*)$')
        .firstMatch(said);
    if (used != null) {
      final got = _answersTo(
                  '${used[1]} ${used[2]!.endsWith('not') ? 'did not get' : 'got'} used to it')
              .first,
          what = used[3]!;
      final worked =
          _worked(what.replaceFirst(RegExp('^getting up'), 'get up'));
      final doing = worked.firstOrNull;
      final goal = doing == null
          ? null
          : conjugate(doing.stem, ['verbal-noun', 'dative']).firstOrNull;
      if (goal == null) return null;
      final early = RegExp(r'\bearly\b').hasMatch(what) &&
              !doing!.lemma.contains('بالدۇر')
          ? 'بالدۇر '
          : '';
      return [
        got,
        _inWords(
            '$early$goal',
            'to ${worked.length > 1 ? what.split(' ').first : what}',
            'verb',
            doing!.stem),
        ...worked
            .skip(1)
            .where((part) => early == '' || !part.lemma.contains('بالدۇر'))
      ];
    }
    final spoken = RegExp(r'^([a-z]+) is spoken (here|there|in [a-z ]+)$')
        .firstMatch(said);
    if (spoken != null) {
      final parts = _answersTo('${spoken[1]}  is spoken ${spoken[2]}');
      final at = parts.indexWhere((part) => part.lemma == 'ئاغزاكى');
      return at < 0
          ? null
          : [
              _inWords('سۆزلىنىدۇ', 'is spoken', 'verb', 'سۆزلەن'),
              ...parts.take(at),
              ...parts.skip(at + 1)
            ];
    }
    final about = RegExp(
            r'^((?:i|you|he|she|we|they) (?:(?!(?:tell|tells|told|say|says|said|think|thinks|thought|hope|know|knows|knew|ask|asked|am|is|are|was|were|if|when)\b)[a-z]+ ){1,3})?(?:(the|a) (?!(?:day|time|moment|morning|evening|afternoon|night|week|month|year|way|reason|last|next|first|second|other|same|fact|only|more|less|sooner|better)\b)([a-z]+)|someone) (i|you|he|she|we|they) ([a-z]+(?: [a-z]+){0,3})$')
        .firstMatch(said);
    if (about == null) return null;
    final before = about[1] ?? '',
        thing = about[3],
        one = about[4]!,
        clause = about[5]!;
    final what = thing == null ? 'a person' : '${about[2]} $thing',
        who = '${(rules['who'] as Map)[one]} ';
    final usual =
        _answersTo('$before${thing == null ? 'someone' : what}  $one $clause');
    if (usual
        .any((part) => part.pos == 'adjective' && part.lemma.startsWith(who))) {
      return usual.last.pos == 'postposition'
          ? usual.sublist(0, usual.length - 1)
          : usual;
    }
    final found = _answersTo('$before$what'),
        whole = before == '' ? found.take(1).toList() : found;
    final at = whole.lastIndexWhere((part) => part.pos == 'noun');
    if (at < 0) return null;
    final own =
        _answersTo('the ${thing ?? 'person'}  $one $clause').firstOrNull;
    if (own?.pos == 'adjective' && own!.lemma.startsWith(who)) {
      return [...whole.take(at), own, ...whole.skip(at)];
    }
    final split =
        RegExp(r'^(.+?)(?: (in|on|at|to|with|for|from|about|by|under))?$')
            .firstMatch(clause)!;
    final words = split[1]!.split(' ');
    if (words.any(const [
      'to',
      'will',
      'can',
      'could',
      'would',
      'should',
      'must',
      'have',
      'has',
      'had',
      'and',
      'or',
      'but',
      'that',
      'because'
    ].contains)) return null;
    final doing = _answersTo('$one ${split[1]}');
    final isNot = words.length > 1 && words[1] == 'not',
        isNow = const ['am', 'is', 'are', 'was', 'were'].contains(words[0]);
    if (doing.firstOrNull?.pos != 'verb' ||
        doing.length > 2 ||
        doing.skip(1).any((part) =>
            !const ['noun', 'pronoun', 'adverb'].contains(part.pos)) ||
        (isNow && !(words.length > 1 && words[1].endsWith('ing')))) return null;
    final isPast = isNow ||
        words[0] == 'did' ||
        words[0] == 'read' ||
        (!isNot && _isPastForm(words[0]));
    final form = conjugate(doing[0].stem, [
      if (isNow) 'progressive',
      if (isNot) 'negative',
      'participle',
      isPast ? 'past' : 'present-future'
    ]).firstOrNull;
    if (form == null) return null;
    final lemma = [
      (rules[split[2] == 'with' ? 'by' : 'who'] as Map)[one],
      for (final part in doing.skip(1)) part.lemma,
      form
    ].join(' ');
    return [
      ...whole.take(at),
      _inWords(lemma, '${one == 'i' ? 'I' : one} $clause', 'adjective',
          doing[0].stem),
      ...whole.skip(at)
    ];
  }

  /// What "work at night" and "working at night" are, the verb first: a bare "work"
  /// is a noun.
  List<Entry> _worked(String said) {
    final words = said.split(' ');
    for (final base in {words[0], ..._formsOf(words[0])}) {
      final parts = _answersTo(['i will', base, ...words.skip(1)].join(' '));
      if (parts.firstOrNull?.pos == 'verb' && parts.length <= words.length) {
        return parts;
      }
    }
    return const [];
  }

  /// "She helped me cook" is ماڭا پىشۇرۇشۇمغا ياردەم بەردى, "everyone here" بۇ
  /// يەردىكى ھەممە ئادەم, "as much as you want" خالىغانچە, and "it is raining"
  /// يامغۇر يېغىۋاتىدۇ.
  List<Entry>? _helpedTo(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    if (RegExp(r'\bit\b.* rain(?:s|ed|ing)?\b').hasMatch(said)) {
      return [
        for (final part in _answersTo(said.replaceFirst(' rain', '  rain')))
          part.pos == 'verb' && RegExp('^(ياغ|يېغ)').hasMatch(part.lemma)
              ? _inWords('يامغۇر ${part.lemma}', part.meanings[0], part.pos,
                  'يامغۇر ياغ')
              : part
      ];
    }
    final please = RegExp(r'^please (help (?!me\b|us\b|with\b|out\b).+)$')
        .firstMatch(said);
    if (please != null) return _answersTo(please[1]!);
    final point =
        RegExp(r'^(.*\b)?point(s|ed|ing)? (?:at|to) (.+)$').firstMatch(said);
    if (point != null) {
      return _answersTo('${point[1] ?? ''}${const {
            's': 'shows',
            'ed': 'showed',
            'ing': 'showing'
          }[point[2]] ?? 'show'} ${point[3]}');
    }
    final phone = RegExp(
            r'^(.*\b(?:forget|forgot|remember|remembered|(?:tell|told|ask|asked|want|wants|wanted) (?:me|him|her|us|them|you)) to) call (me|him|her|us|them|you)$')
        .firstMatch(said);
    if (phone != null) return _answersTo('${phone[1]} phone ${phone[2]}');
    final want = RegExp(
            r'^(?:please )?(.+?) as (?:much|many|long|often) as (?:i|you|he|she|we|they) (?:want|wants|wanted|like|likes|liked)$')
        .firstMatch(said);
    if (want != null) {
      final does = want[1]!;
      final parts = _answersTo(
          '${RegExp(r'^(i|you|he|she|we|they) ').hasMatch(does) ? '' : 'please '}$does');
      return parts.firstOrNull?.pos == 'verb'
          ? [
              ...parts,
              _inWords(
                  'خالىغانچە',
                  said
                      .substring(said.indexOf(does) + does.length + 1)
                      .replaceFirst(RegExp(r'\bi\b'), 'I'),
                  'adverb')
            ]
          : null;
    }
    final first =
        RegExp(r'^(everyone|everybody|everything) (?:here|there) (.+)$')
            .firstMatch(said);
    final last = first != null
        ? null
        : RegExp(r'^(.+) (?:everyone|everybody|everything) (here|there)$')
            .firstMatch(said);
    if (first != null || last != null) {
      // "My father" stands in for "everyone", and "him" for "everyone" too.
      final isThing = said.contains('everything');
      final parts = _answersTo(
          first != null ? 'my father ${first[2]}' : '${last![1]} him');
      final at = parts.indexWhere(
          (part) => part.lemma == (first != null ? 'دادام' : 'ئۇنى'));
      if (at < 0 || parts.length < 2) return null;
      final where = RegExp(r' there\b').hasMatch(said) ? 'there' : 'here';
      final what = isThing
          ? (first != null ? 'نەرسە' : 'نەرسىنى')
          : (first != null ? 'ئادەم' : 'ئادەمنى');
      final all = _inWords(
          '${where == 'here' ? 'بۇ' : 'ئۇ'} يەردىكى ھەممە $what',
          '${isThing ? 'everything' : 'everyone'} $where',
          'noun',
          isThing ? 'نەرسە' : 'ئادەم');
      return [
        if (first != null) all,
        ...parts.take(at),
        if (first == null) all,
        ...parts.skip(at + 1)
      ];
    }
    final help = RegExp(
            r'^(.*\b)?(help|helps|helped|helping) (me|him|her|us|them|you) (?:to )?(?!(?:with|in|at|on|now|today|yesterday|tomorrow|again|here|there|please|a|an|the|and|out|from|if|when|because|last|next|every|this|that|more|very|so|by|for|up|too|often|always|but|or|not|after|before|until|while)\b)([a-z]+(?: .+)?)$')
        .firstMatch(said);
    if (help == null || ((help[1] ?? '') == '' && help[3] == 'you'))
      return null;
    final before = help[1] ?? '';
    final helped =
        _answersTo('${before == 'please ' ? '' : before}${help[2]} ${help[3]}');
    final doing = _worked(help[4]!);
    if (doing.isEmpty ||
        helped.isEmpty ||
        !helped[0].lemma.startsWith('ياردەم') ||
        helped.length > 3) return null;
    final goal = conjugate(doing[0].stem, [
      'verbal-noun',
      const {'me': 'my', 'us': 'our', 'you': 'your-polite'}[help[3]] ??
          'his-her-its-their',
      'dative'
    ]).firstOrNull;
    if (goal == null) return null;
    return [
      ...(helped[0].pos == 'interjection' ? helped.take(1) : helped),
      _inWords(
          goal,
          doing[0].meanings[0].replaceFirst(RegExp('^I will '), 'to '),
          'verb',
          doing[0].stem),
      ...doing.skip(1)
    ];
  }

  /// "He let me go" is مېنىڭ كېتىشىمگە رۇخسەت بەردى; the "her" of "made her sad" is no
  /// "her sadness", and "someone knocking" goes like "him knocking".
  List<Entry>? _allowedTo(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    final sit =
        RegExp(r'^(.*\bma(?:de|ke|kes) (?:me|him|her|us|them|you) sit) down$')
            .firstMatch(said);
    if (sit != null) return _answersTo(sit[1]!);
    final her = RegExp(
            r'^(.*\b(?:made|make|makes|saw|heard|see|hear) )(her|someone|somebody) ([a-z]+(?: .+)?)$')
        .firstMatch(said);
    if (her != null) {
      final parts = _answersTo('${her[1]}him ${her[3]}');
      final at = parts.indexWhere((part) =>
          (part.lemma == 'ئۇنى' || part.lemma == 'ئۇنىڭ') &&
          part.meanings[0] == 'him');
      if (at < 0 ||
          parts.length < 3 ||
          !(parts[at].lemma == 'ئۇنىڭ' ||
              (RegExp(r'ma(de|ke|kes) $').hasMatch(her[1]!) &&
                  at + 1 < parts.length &&
                  parts[at + 1].pos == 'adjective'))) return null;
      final lemma = her[2] == 'her'
          ? parts[at].lemma
          : parts[at].lemma == 'ئۇنى'
              ? 'بىرىنى'
              : 'بىرىنىڭ';
      return [
        ...parts.take(at),
        _inWords(lemma, her[2]!, 'pronoun'),
        ...parts.skip(at + 1)
      ];
    }
    final allow = RegExp(
            r'^((?:.+ )?)(let|lets|allow|allows|allowed) (me|him|her|us|them|you) (?:to )?(?!(?:in|out|down|off|be|by|on|up|through|pass|know|have|alone)\b)([a-z]+(?: .+)?)$')
        .firstMatch(said);
    if (allow == null ||
        (allow[2]!.startsWith('let') &&
            const ['', 'please '].contains(allow[1]))) return null;
    final before = allow[1]!, verb = allow[2]!, who = allow[3]!;
    final isAfterAux = RegExp(
            r"\b(?:do|does|did|will|would|can|could|should|must|may|not|to) $|n['’]t $")
        .hasMatch(before);
    final form = verb == 'lets'
        ? 'allows'
        : verb != 'let'
            ? verb
            : isAfterAux
                ? 'allow'
                : 'allowed';
    final parts = _answersTo('${before == 'please ' ? '' : before}$form it');
    final doing = _worked(allow[4]!),
        kept = [...parts.where((part) => part.lemma != 'ئۇنىڭغا')];
    if (doing.isEmpty ||
        kept.length == parts.length ||
        !kept.any((part) => part.lemma.startsWith('رۇخسەت '))) return null;
    final goal = conjugate(doing[0].stem, [
      'verbal-noun',
      const {'me': 'my', 'us': 'our', 'you': 'your-polite'}[who] ??
          'his-her-its-their',
      'dative'
    ]).firstOrNull;
    if (goal == null) return null;
    const whose = {
      'me': 'مېنىڭ',
      'him': 'ئۇنىڭ',
      'her': 'ئۇنىڭ',
      'us': 'بىزنىڭ',
      'them': 'ئۇلارنىڭ',
      'you': 'سىزنىڭ'
    };
    return [
      ...kept,
      _inWords(whose[who]!, who, 'pronoun'),
      _inWords(
          goal,
          doing[0].meanings[0].replaceFirst(RegExp('^I will '), 'to '),
          'verb',
          doing[0].stem),
      ...doing.skip(1)
    ];
  }

  /// "Read it slowly" is as much about "it" as "read it" is, and "he got us the
  /// book" is بىزگە كىتابنى ئېلىپ بەردى.
  List<Entry>? _keptObject(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    final self =
        RegExp(r'^(.+) (myself|yourself|himself|herself|ourselves|themselves)$')
            .firstMatch(said);
    if (self != null) {
      final parts = _answersTo('${self[1]}  ${self[2]}');
      final base = parts.any((part) => part.lemma == 'ئۆز')
          ? _answersTo(self[1]!)
          : const <Entry>[];
      return base.firstOrNull?.pos == 'verb'
          ? [
              ...base,
              _inWords(
                  ((_english['owned'] as Map)['selves'] as Map)[self[2]]
                      as String,
                  self[2]!,
                  'pronoun',
                  'ئۆز')
            ]
          : null;
    }
    final got = RegExp(
            r'^(.*\b)?(get|gets|got|getting) (me|you|him|her(?= (?:the|this|that|these|those|my|your|his|our|their) )|us|them) (?!(?:a|an|some|to|in|on|out|off|up|down|back|all|any|no|two|three|four|five|six|ten|[0-9]+|into|from|away|through|there|here|home|ready|wrong|right)\b)([a-z]+(?: [a-z]+){0,3})$')
        .firstMatch(said);
    if (got != null) {
      final parts = _answersTo('${got[1] ?? ''}${got[2]} ${got[3]} a book'),
          what = got[4]!;
      final isThe =
          RegExp(r'^(?:the|this|that|these|those|my|your|his|her|our|their) ')
              .hasMatch(what);
      final thing = _answersTo(isThe ? 'i saw $what' : what);
      final things = [
        ...isThe ? thing.skip(1) : thing.take(what.split(' ').length)
      ];
      return parts.length > 1 &&
              parts[parts.length - 2].pos == 'pronoun' &&
              parts.last.lemma == 'كىتاب' &&
              things.isNotEmpty &&
              things.last.pos == 'noun'
          ? [...parts.take(parts.length - 1), ...things]
          : null;
    }
    final kept = RegExp(
            r'^(?!say (?:it|this|that) again$)(.+) (?<!\b(?:do|does|did|can|could|will|would|shall|should|may|might|must|is|are|was|were|have|has|had|and|or|am|if|when|that|let|than|as) )(it|this|that|these|those|you|me|him|her|them|us) ((?!(?:only|family|early|ugly|lovely|friendly|silly|lonely|fly|july)\b)(?:[a-z]+ly|aloud|loud|fast|well|first|now|today|tomorrow|yesterday|tonight|again|later|together|every|at|in|here|there|once|twice|tight|often|sometimes|outside|inside)\b(?: [a-z]+){0,3}|(?:for|to) (?:me|you|him|her|us|them))$')
        .firstMatch(said);
    if (kept == null) return null;
    final base = _answersTo('${kept[1]} ${kept[2]}');
    final whom = base
        .where((part) =>
            part.pos == 'pronoun' &&
            RegExp('^(?:ئۇ|بۇ|شۇ|مېن|ما|سى|بىز)').hasMatch(part.lemma) &&
            part.meanings[0].endsWith(kept[2]!))
        .firstOrNull;
    if (whom == null ||
        base[0].pos != 'verb' ||
        _answersTo('${kept[1]} ${kept[2]}  ${kept[3]}').any((part) =>
            part.lemma == whom.lemma ||
            (part.pos == 'pronoun' && part.meanings[0].endsWith(kept[2]!))))
      return null;
    final how = _answersTo('he slept ${kept[3]}');
    return how.length > 1 && how[0].pos == 'verb'
        ? [...base, ...how.skip(1)]
        : null;
  }

  /// "Two men came" goes on as "the men came" does; "keep it clean" is پاكىز
  /// تۇتۇڭ, "paint it red" قىزىل رەڭدە بوياڭ, and "leave it clean" پاكىز قالدۇرۇڭ.
  List<Entry>? _countedOnes(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    final counted = RegExp(
            r'^((?:did|do|are|were|will|have) )?((?:the )?(?:two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|twenty|thirty|forty|fifty|hundred|thousand|[0-9]+)) (?!of\b|days?\b|weeks?\b|months?\b|years?\b|times\b)([a-z]+ .+)$')
        .firstMatch(said);
    if (counted != null) {
      final ones = _answersTo('${counted[2]}  ${counted[3]}').firstOrNull;
      if (ones?.pos != 'numeral') return null;
      final rest = _answersTo('${counted[1] ?? ''}the ${counted[3]}'),
          last = ones!.meanings[0].split(' ').last;
      final at = rest
          .indexWhere((part) => part.pos == 'noun' && part.meanings[0] == last);
      return at >= 0 &&
              rest.any((part) =>
                  part.pos == 'verb' && !part.meanings[0].startsWith('to '))
          ? [
              ...rest.take(at).where((part) => part.pos != 'adjective'),
              ones,
              ...rest.skip(at + 1)
            ]
          : null;
    }
    bool isSaid(Entry part) =>
        part.pos == 'verb' && !part.meanings[0].startsWith('to ');
    final many = RegExp(
            r'^((?:(?:the|my|your|his|her|our|their|these|those) (?:[a-z]+ )?)?(?:[a-z]+s|children|people|men|women)) (work|play|love|dance|talk|sleep|fight|cook|drink|walk|study|rest|visit|travel|smoke|shop|swim|hope|farm|cry|laugh|need|run|help|like|live)( .+)?$')
        .firstMatch(said);
    if (many != null) {
      // "Work" is a noun and what teachers do.
      final doing = '${many[2]}${many[3] ?? ''}';
      if (_answersTo('${many[1]}  $doing').any(isSaid)) return null;
      final who = _answersTo('${many[1]} came');
      final does = [
        ..._answersTo('they $doing').where((part) => part.lemma != 'ئۇلار')
      ];
      return who.length > 1 &&
              isSaid(who.last) &&
              who[who.length - 2].pos == 'noun' &&
              does.any(isSaid)
          ? [...who.take(who.length - 1), ...does]
          : null;
    }
    final so = RegExp(
            r'^(.*\b)?(?:(keep|keeps|kept|keeping|paint|paints|painted|painting|leave) ((?:the|my|your|his|her|our|their|this|that|these|those) [a-z]+|it|this|that|these|those|him|her|them|me|you|us)|(make|makes|made|making) (it|this|that|these|those|the room)) ((?:very |too )?(?!open\b|alone\b|still\b|waiting\b|up\b|down\b)[a-z]+)$')
        .firstMatch(said);
    if (so == null) return null;
    final doing = (so[2] ?? so[4])!, asked = so[6]!;
    final how = _answersTo(asked).take(asked.split(' ').length).toList();
    final object = _answersTo('i saw ${so[3] ?? so[5]}').skip(1).toList();
    if (how.lastOrNull?.pos != 'adjective' || object.isEmpty) return null;
    const held = {
      'keep': 'hold',
      'keeps': 'holds',
      'kept': 'held',
      'keeping': 'holding'
    };
    final parts = _answersTo(
        '${so[1] ?? ''}${doing == 'leave' ? 'leave it open' : '${held[doing] ?? doing} it'}');
    final at = parts.indexWhere((part) => part.lemma == 'ئۇنى');
    if (at < 1 || parts[at - 1].pos != 'verb') return null;
    final verb = parts[at - 1], lemma = how.map((part) => part.lemma).join(' ');
    if (doing == 'leave') {
      return verb.lemma.startsWith('ئوچۇق ')
          ? [
              ...parts.take(at - 1),
              _inWords(verb.lemma.replaceFirst('ئوچۇق', lemma), 'leave $asked',
                  'verb', verb.stem.replaceFirst('ئوچۇق', lemma)),
              ...object
            ]
          : null;
    }
    return [
      ...parts.take(at),
      ...object,
      ...parts.skip(at + 1),
      doing.startsWith('paint')
          ? _inWords('$lemma رەڭدە', asked, 'adverb')
          : _inWords(lemma, asked, 'adjective', how.last.stem)
    ];
  }

  /// "The boy is standing" does so as "the boy is sleeping" does: تۇرۇۋاتىدۇ is
  /// no ئۆرە. "I shopped" went shopping, "fried an egg" is no fried egg, and "my
  /// father thought" is no thought.
  List<Entry>? _saidOtherwise(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    List<Entry> reworded(String as, Pattern from, String to) => [
          for (final part in _answersTo(as))
            _meaning(part, [
              for (final meaning in part.meanings)
                meaning.replaceFirst(from, to)
            ])
        ];
    final other = said
        .replaceFirst(RegExp(r'\bshopped\b'), 'went shopping')
        .replaceFirstMapped(
            RegExp(
                r'^((?:if |when )?(?:he|she|(?:the|my|your|his|her|our|their) [a-z]+) )shops\b'),
            (m) => '${m[1]}goes shopping')
        .replaceFirstMapped(
            RegExp(
                r'^(?!.*\b(?:go|goes|went|come|came|gone|way|next) to shop\b)(.*\b(?:i|you|we|they|to|not|t|will|can|must|should|would|may) )shop\b(?! (?:is|was|are|were|in the)\b)'),
            (m) => '${m[1]}go shopping')
        .replaceFirstMapped(
            RegExp(
                r'(\b(?:am|is|are|was|were|likes?|loves?|hates?|enjoys?)(?: not| you| he| she| they)? )shopping\b'),
            (m) => '${m[1]}going shopping')
        .replaceFirstMapped(
            RegExp(r'^(.*\b(?:am|is|are|was|were) )moving( to .+)$'),
            (m) => '${m[1]}migrating${m[2]}');
    if (other != said) return reworded(other, 'migrating', 'moving');
    final doctor = RegExp(
        r'^((?!(?:please |can you |could you |will you )?call\b).*\bcall(?:ed|ing|s)?) the doctor\b');
    if (doctor.hasMatch(said)) {
      return reworded(
          said.replaceFirstMapped(doctor, (m) => '${m[1]} a doctor'),
          RegExp('^a doctor'),
          'the doctor');
    }
    bool isSaid(Entry part) =>
        part.pos == 'verb' && !part.meanings[0].startsWith('to ');
    final doing = RegExp(
            r'^(?!.*\b(?:film|movie|story|song|book|speech|wind|cold)\b)((?:.*[a-z] )?(?:am|is|are|was|were)(?: not| still)? |(?:(?:why|where|when|who|what) )?(?:am|is|are|was|were) (?:(?:the|my|your|his|her|our|their) )?(?!very\b|so\b|too\b|really\b|the\b|an?\b)(?:[a-z]+ ){1,2})(standing|smiling|moving|succeeding|limping|wandering|biting|beginning)((?: (?:in|at|on|by|near|under|behind|here|there|outside|now|again|slowly|fast|quickly|today|yesterday|together|alone)\b.*)?)$')
        .firstMatch(said);
    if (doing != null &&
        !RegExp(r'[a-z] (?:who|that|which) (?:am|is|are|was|were)\b')
            .hasMatch(said)) {
      const stems = {
        'standing': 'تۇر',
        'smiling': 'كۈلۈمسىرە',
        'moving': 'ھەرىكەتلەن',
        'succeeding': 'مۇۋەپپەق بول',
        'limping': 'ئاقسا',
        'wandering': 'تېنە',
        'biting': 'چىشلە',
        'beginning': 'باشلان'
      };
      final stem = stems[doing[2]]!,
          shape = conjugate(stem, ['progressive', 'present-future', '3'])
              .firstOrNull;
      final parts = _answersTo('${doing[1]}sleeping${doing[3]}');
      final at = parts.indexWhere((part) => part.lemma.contains('ئۇخلاۋات'));
      if (shape == null || at < 0) return null;
      return [
        ...parts.take(at),
        _inWords(
            parts[at]
                .lemma
                .replaceFirst('ئۇخلاۋات', shape.substring(0, shape.length - 3)),
            parts[at].meanings[0].replaceFirst('sleeping', doing[2]!),
            'verb',
            stem),
        ...parts.skip(at + 1)
      ];
    }
    final it = RegExp(
            r'^((?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) [a-z]+)(?: (?:am|is|are|was|were|has|have|had))? (?:fried|boiled|boiling)) (?!it\b|in\b|for\b|and\b|over\b|on\b)(.+)$')
        .firstMatch(said);
    if (it != null) {
      final parts = _answersTo('${it[1]} it'),
          what = _answersTo('i saw ${it[2]}').skip(1).toList();
      final at = parts.indexWhere((part) => part.lemma == 'ئۇنى');
      return at > 0 && isSaid(parts[at - 1]) && what.isNotEmpty
          ? [...parts.take(at), ...what, ...parts.skip(at + 1)]
          : null;
    }
    final noun = RegExp(
            r'^((?:the|my|your|his|her|our|their) (?:[a-z]+ ){1,2})((?:thought|paid|loves|loved)\b.*)$')
        .firstMatch(said);
    if (noun == null) return null;
    final who = _answersTo('${noun[1]}came'),
        does = _answersTo('he ${noun[2]}');
    if (who.length < 2 ||
        !isSaid(who.last) ||
        who[who.length - 2].pos != 'noun') return null;
    if (does.isEmpty || !isSaid(does.first)) return null;
    return [
      ...who.take(who.length - 1),
      _meaning(does.first, [
        for (final meaning in does.first.meanings)
          meaning.replaceFirst(RegExp('^he '), '')
      ]),
      ...does.skip(1)
    ];
  }

  /// "I am very afraid" is بەك قورقىمەن, "why are you so excited" بۇنچە, and "you
  /// look bored" زېرىككەندەك كۆرۈنىسىز: what one feels is a verb.
  List<Entry>? _feelsSo(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    final other = said
        .replaceFirstMapped(RegExp(r'\b(to|will|would) have a child\b'),
            (m) => '${m[1]} have a baby')
        .replaceFirstMapped(
            RegExp(r'^(?:are|were|is|was) (you|we|they|he|she) lost\b'),
            (m) => 'did ${m[1]} get lost')
        .replaceFirstMapped(
            RegExp(
                r'^(.*\b(?:you|we|they|he|she)) (?:am|is|are|was|were) lost\b(?! in\b)'),
            (m) => '${m[1]} got lost')
        .replaceFirstMapped(
            RegExp(
                r'^((?:.* )?([a-z]+)) (?:got|became) (afraid|scared|excited|bored|disappointed|confused|interested)\b'),
            (m) => '${m[1]} ${const [
                  'you',
                  'we',
                  'they'
                ].contains(m[2]) ? 'were' : 'was'} ${m[3]}');
    if (other != said) {
      return [
        for (final part in _answersTo(other))
          _meaning(part, [
            for (final meaning in part.meanings)
              meaning.replaceFirst('have a baby', 'have a child')
          ])
      ];
    }
    final dream =
        RegExp(r'^(.*\b(?:i|you|we|they|he|she|not) (?:have|has)) a dream$')
            .firstMatch(said);
    if (dream != null) {
      return [
        for (final part in _answersTo('${dream[1]} a wish'))
          _meaning(part, [
            for (final meaning in part.meanings)
              meaning.replaceFirst('wish', 'dream')
          ])
      ];
    }
    final into =
        RegExp(r'^(?!i am interested in (?!it$))((?:.* )?interested) in (.+)$')
            .firstMatch(said);
    if (into != null) {
      final feels = _answersTo(into[1]!), isIt = into[2] == 'it';
      final what = _answersTo('i am interested in ${isIt ? 'him' : into[2]}')
          .skip(1)
          .toList();
      if (feels.lastOrNull?.pos != 'verb' ||
          feels.last.meanings[0].startsWith('to ') ||
          what.isEmpty) return null;
      return [
        ...feels,
        if (isIt) _meaning(what.first, ['it']) else ...what
      ];
    }
    final where = RegExp(
            r'^(where|when) (?:is|are) ((?:the|my|your|his|her|our|their) (?:guests?|wedding))$')
        .firstMatch(said);
    if (where != null) {
      final came = _answersTo('${where[2]} came');
      return [
        ..._answersTo('${where[1]} is my book').take(1),
        ...came.take(came.length - 1)
      ];
    }
    final look = RegExp(
            r'^(.*\b(?:look|looks|looked)) (afraid|scared|excited|bored|disappointed|confused|interested)$')
        .firstMatch(said);
    if (look != null) {
      final seen = _answersTo('it seems he is ${look[2]}').lastOrNull;
      final parts = _answersTo('${look[1]} happy'),
          at = parts.indexWhere((part) => part.pos == 'adjective');
      if (at < 0 || seen == null || !seen.lemma.startsWith('ئۇ ')) return null;
      return [
        ...parts.take(at),
        _inWords(seen.lemma.substring(3), look[2]!, 'adjective', seen.stem),
        ...parts.skip(at + 1)
      ];
    }
    final degree = RegExp(
            r'^(?!.*\b(?:that|how)\b)(.*\b(?:am|is|are|was|were|m|re|s)\b(?: [a-z]+){0,3}?) (very|so|too|really|extremely) ((?:afraid|scared|excited|bored|disappointed|confused|interested)\b|proud of\b)(.*)$')
        .firstMatch(said);
    if (degree == null) return null;
    final parts = _answersTo('${degree[1]} ${degree[3]}${degree[4]}');
    final at = parts.indexWhere((part) =>
        (part.pos == 'verb' && !part.meanings[0].startsWith('to ')) ||
        part.pos == 'interjection');
    final lemma =
        degree[2] == 'so' && said.startsWith('why ') ? 'بۇنچە' : 'بەك';
    if (at < 0) return null;
    final felt = degree[3]!.split(' ').first;
    return [
      ...parts.take(at),
      _inWords(
          '$lemma ${parts[at].lemma}',
          parts[at].meanings[0].replaceFirst(felt, '${degree[2]} $felt'),
          'verb',
          parts[at].stem),
      ...parts.skip(at + 1)
    ];
  }

  /// "So tired that I can not walk" is شۇنچىلىك ھارغىنمەنكى; "he saw himself" ئۆزىنى;
  /// "stop crying" is "do not cry"; "I told you not to go" كەتمەسلىكىڭىزنى; "I wear
  /// his glasses" keeps whose.
  List<Entry>? _thusSaid(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    bool isSaid(Entry? part) =>
        part?.pos == 'verb' && !part!.meanings[0].startsWith('to ');
    final buy = RegExp(r'^((?:please )?)buy (me|him|her|us|them) (.+)$')
        .firstMatch(said);
    if (buy != null) {
      final gives = _answersTo('give ${buy[2]} ${buy[3]}');
      return gives.length > 2 && gives[0].lemma == 'بېرىڭ'
          ? [
              _inWords('سېتىۋېلىپ بېرىڭ', 'buy', 'verb', 'سېتىۋېلىپ بەر'),
              ...gives.skip(1)
            ]
          : null;
    }
    final so = RegExp(
            r'^(.+) so (?!happy\b|glad\b|sorry\b|proud\b|sure\b|pleased\b)([a-z]+) that (.+)$')
        .firstMatch(said);
    if (so != null) {
      var parts = _answersTo('${so[1]} very ${so[2]}').toList();
      var much = parts.indexWhere(
          (part) => part.lemma == 'بەك' || part.lemma.startsWith('بەك '));
      if (much < 0) {
        parts = _answersTo('${so[1]} ${so[2]}').toList();
        if (parts.isEmpty) return null;
        much = parts.length - 1;
        parts.insert(much, _inWords('بەك', 'very', 'adverb'));
      }
      final rest = _answersTo(so[3]!), says = parts.lastIndexWhere(isSaid);
      final at = says < 0 ? parts.length - 1 : says;
      if (rest.isEmpty ||
          parts.any((part) => part.pos == 'verb' && !isSaid(part))) return null;
      for (final i in {much, at}) {
        final part = parts[i];
        parts[i] = _inWords(
            (i == much
                    ? part.lemma.replaceFirst('بەك', 'شۇنچىلىك')
                    : part.lemma) +
                (i == at ? 'كى' : ''),
            part.meanings[0].replaceFirst('very', 'so') +
                (i == at ? ' that' : ''),
            part.pos,
            part.stem);
      }
      return [...parts, ...rest];
    }
    final other = said
        .replaceFirstMapped(
            RegExp(
                r'^(.*\b(?:the|my|your|his|her|our|their) [a-z]+) (?:is|was) over$'),
            (m) => '${m[1]} finished')
        .replaceFirstMapped(RegExp(r'\bthe (week|month|year) after next\b'),
            (m) => 'in two ${m[1]}s')
        .replaceFirstMapped(RegExp(r'\bthe (week|month|year) before last\b'),
            (m) => 'two ${m[1]}s ago');
    if (other != said) return _answersTo(other);
    final fell = said
        .replaceFirstMapped(
            RegExp(
                r"^((?:(?:when|if|because|did|will|do|don't) )?(?:(?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) (?:[a-z]+ )?(?:boy|girl|child|children|baby|man|men|woman|women|son|daughter|father|mother|friend|brother|sister|teacher|student|grandfather|grandmother|horse|dog|cat))(?: (?:will|did|do|does|have|has|am|is|are|was|were|can|could|not|almost|nearly|just|always|often))*|do not|don't) (?:not )?)(fall|falls|fell|falling|fallen)(?! (?:asleep|in love|down|off|from|into|to|behind|out|ill|sick|apart|for|on (?:me|him|her|us|them)))\b(.*)$"),
            (m) => '${m[1]}${m[2]} down${m[3]}')
        .replaceFirstMapped(
            RegExp(
                r'\b(fall|falls|fell|falling|fallen) into (?=(?:the|a|my|your|his|her|our|their) )'),
            (m) => '${m[1]} to ');
    if (fell != said) {
      return [
        for (final part in _answersTo(fell))
          _meaning(part, [
            for (final meaning in part.meanings)
              meaning.replaceFirst(' down', '')
          ])
      ];
    }
    final hurt = said
        .replaceFirst(
            RegExp(
                r'\bhurts (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)'),
            'injures ')
        .replaceFirstMapped(
            RegExp(
                r"\b((?:not|to|will|can|could|would|did (?:i|you|he|she|we|they)|don't|didn't|won't|can't|never) )hurt (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)"),
            (m) => '${m[1]}injure ')
        .replaceFirstMapped(
            RegExp(
                r'^((?:.* )?(?:i|you|he|she|it|we|they|that|who|(?:the|my|your|his|her|our|their) [a-z]+) )hurt (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)'),
            (m) => '${m[1]}injured ');
    if (hurt != said) {
      return [
        for (final part in _answersTo(hurt))
          _meaning(part, [
            for (final meaning in part.meanings)
              meaning.replaceFirst(RegExp('injured?'), 'hurt')
          ])
      ];
    }
    final self = RegExp(
            r'^(?!.*\b(?:it|this|that|them|him|her|by|for|with|of|to|about) (?:myself|yourself|himself|herself|itself|ourselves|themselves)\b)(.*[a-z]) (myself|yourself|himself|herself|itself|ourselves|themselves)\b(.*)$')
        .firstMatch(said);
    if (self != null) {
      final parts = _answersTo('${self[1]} him${self[3]}').toList();
      final at = parts.indexWhere(
          (part) => part.lemma == 'ئۇنى' || part.lemma == 'ئۇنىڭغا');
      if (at < 1 ||
          !(self[1]!.endsWith(' at') ||
              _objectVerbs.contains(parts[at - 1].stem))) return null;
      const selves = {
        'myself': 'ئۆزۈمنى',
        'yourself': 'ئۆزىڭىزنى',
        'himself': 'ئۆزىنى',
        'herself': 'ئۆزىنى',
        'itself': 'ئۆزىنى',
        'ourselves': 'ئۆزىمىزنى',
        'themselves': 'ئۆزلىرىنى'
      };
      final own = selves[self[2]]!;
      parts[at] = _inWords(
          parts[at].lemma == 'ئۇنى'
              ? own
              : '${own.substring(0, own.length - 2)}گە',
          self[2]!,
          'pronoun',
          'ئۆز');
      return parts;
    }
    final see = RegExp(
            r'^(.*\b(?:take|took|bring|brought) (?:me|you|him|her|us|them)) to see (.+)$')
        .firstMatch(said);
    if (see != null) {
      final take = _answersTo('${see[1]} to him'),
          sees = _answersTo('i came to see ${see[2]}').skip(1);
      return take.lastOrNull?.lemma == 'ئۇنىڭغا' && sees.isNotEmpty
          ? [...take.take(take.length - 1), ...sees]
          : null;
    }
    final stop =
        RegExp(r'^(?:please )?stop (?!working\b|raining\b)([a-z]+ing)( .+)?$')
            .firstMatch(said);
    if (stop != null) {
      final doing = _answersTo('he is ${stop[1]}${stop[2] ?? ''}').toList();
      final at = doing.indexWhere((part) => part.lemma.contains('ۋاتىدۇ'));
      final lemma = at < 0
          ? null
          : conjugate(doing[at].stem, ['negative', 'imperative', '2sg-polite'])
              .firstOrNull;
      if (lemma == null) return null;
      doing[at] = _inWords(lemma, 'stop ${stop[1]}', 'verb', doing[at].stem);
      return doing;
    }
    final not = RegExp(r'^(.*\btold) you not to (.+)$').firstMatch(said);
    if (not != null) {
      final parts = _answersTo('${not[1]} him not to ${not[2]}').toList();
      final at = parts.indexWhere(
          (part) => RegExp(r'ماسلىقىنى$|مەسلىكىنى$').hasMatch(part.lemma));
      final him = parts.indexWhere((part) => part.lemma == 'ئۇنىڭغا');
      if (at < 0 || him < 0) return null;
      final lemma = parts[at].lemma;
      parts[at] = _inWords('${lemma.substring(0, lemma.length - 2)}ڭىزنى',
          parts[at].meanings[0], 'verb', parts[at].stem);
      parts[him] = _inWords('سىزگە', 'you', 'pronoun');
      return parts;
    }
    final wear = RegExp(
            r'^(.*\b(?:wear|wears|wore|wearing)) ((?:my|your|his|her|our|their) (?:[a-z]+ )?glasses)\b(.*)$')
        .firstMatch(said);
    final whose = wear ??
        RegExp(r'^(?!sing\b|please sing\b|.*\b(?:after|before|without) singing\b)(.*\b(?:sing|sings|sang|singing)) (it|(?:a|the|my|your|his|her|our|their|this|that) (?:[a-z]+ )?songs?)\b(.*)$')
            .firstMatch(said);
    if (whose != null) {
      final thing = wear != null ? 'كۆزئەينەك ' : 'ناخشا ';
      final parts =
          _answersTo('${whose[1]}${wear != null ? ' glasses' : ''}${whose[3]}');
      final at = parts.indexWhere(
          (part) => part.pos == 'verb' && part.lemma.startsWith(thing));
      final what = _answersTo('i saw ${whose[2]}').skip(1);
      if (at < 0 || what.isEmpty) return null;
      return [
        ...parts.take(at),
        _inWords(
            parts[at].lemma.substring(thing.length),
            parts[at].meanings[0].replaceFirst(' glasses', ''),
            'verb',
            parts[at].stem.substring(thing.length)),
        ...what,
        ...parts.skip(at + 1)
      ];
    }
    final when = RegExp(
            r'^((?:when|if|because) (?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) [a-z]+) (?:fry|fries|fried|boil|boils|boiled)) (?!it\b)(.+)$')
        .firstMatch(said);
    if (when == null) return null;
    final parts = _answersTo('${when[1]} it'),
        what = _answersTo('i saw ${when[2]}').skip(1);
    final at = parts.indexWhere((part) => part.lemma == 'ئۇنى');
    return at > 0 && what.isNotEmpty
        ? [...parts.take(at), ...what, ...parts.skip(at + 1)]
        : null;
  }

  /// "When it rains, close the window" is one half after the other, and so is "it
  /// rained so we stayed" with its شۇڭا. "I know that he has a car" is بارلىقىنى, and
  /// "he said" so بار دەپ.
  List<Entry>? _inHalves(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ') || said.split(' ').length < 4) return null;
    bool isWhole(List<Entry> parts) =>
        parts.isNotEmpty &&
        !parts.any(
            (part) => part.pos == 'verb' && part.meanings[0].startsWith('to '));
    List<Entry> usual() => _answersTo(said.replaceFirst(' ', '  '));
    // "When the bus was late" is as "when the bus left" is.
    final late = RegExp(
            r'\b(when|if|after|while|since|although|even if|even though) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) ((?:is|are|am|was|were) late)\b')
        .firstMatch(said);
    if (late != null) {
      final parts =
          _answersTo(said.replaceFirst(late[0]!, '${late[1]} ${late[2]} left'))
              .toList();
      final at = parts.indexWhere((part) =>
          part.stem == 'كەت' && RegExp('^(?:.* )?ك[ەې]ت').hasMatch(part.lemma));
      if (at >= 0) {
        parts[at] = _inWords(
            parts[at].lemma.replaceFirst(RegExp('ك[ەې]ت'), 'كېچىك'),
            parts[at].meanings[0].replaceFirst('left', late[3]!),
            'verb',
            'كېچىك');
        return parts;
      }
    }
    final other = said
        .replaceFirstMapped(
            RegExp(
                r'\b(when|if|after|before|while|until|since|although|even if|even though) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (?:was|were) late\b'),
            (m) => '${m[1]} ${m[2]} came late')
        .replaceFirstMapped(
            RegExp(
                r'\b(after|before|until|since) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (?:is|are|am|was|were) sick\b'),
            (m) => '${m[1]} ${m[2]} got sick')
        .replaceFirstMapped(
            RegExp(
                r'\bwhile ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (was|were|is|are|am) (sick|hungry|tired|young|small|angry|happy|alone)\b'),
            (m) => 'when ${m[1]} ${m[2]} ${m[3]}');
    if (other != said) return _answersTo(other);
    final has = RegExp(
            r"^((?:(?:do|did) (?=you know\b|you think\b|you believe\b))?(?:i|you|he|she|we|they|my [a-z]+) (?:do not |don't |did not |didn't )?(?:know|knows|knew|think|thinks|thought|say|says|said|hope|hopes|hoped|believe|believes|believed))(?: that)? ((?:i|you|he|she|we|they|(?:my|your|his|her|our|their|the) [a-z]+) (?:has|have|had|does not have|doesn't have|do not have|don't have|did not have|didn't have) .+)$")
        .firstMatch(said);
    if (has != null) {
      final said = _answersTo('${has[1]} that he came'),
          tells = said.take(said.isEmpty ? 0 : said.length - 1),
          what = _answersTo(has[2]!);
      if (tells.isNotEmpty &&
          what.isNotEmpty &&
          RegExp(r' (?:بار|يوق)(?: ئىدى)?$').hasMatch(what.last.lemma)) {
        final last = what.last;
        return [
          ...tells,
          ...what.take(what.length - 1),
          _inWords(
              RegExp(r'\bkn[eo]w').hasMatch(has[1]!)
                  ? last.lemma
                      .replaceFirst(RegExp(r' ئىدى$'), '')
                      .replaceFirst(RegExp(r'بار$'), 'بارلىقىنى')
                      .replaceFirst(RegExp(r'يوق$'), 'يوقلۇقىنى')
                  : '${last.lemma} دەپ',
              last.meanings[0],
              last.pos,
              last.stem)
        ];
      }
    }
    List<Entry> single(List<Entry> parts) => [
          for (final (i, part) in parts.indexed)
            if (i == 0 || part.pos != 'interjection') part
        ];
    List<Entry>? both(String left, String right,
        [List<Entry> how = const [], bool mayTell = true]) {
      final one = single(_answersTo(left));
      var two = isWhole(one) ? single(_answersTo(right)) : const <Entry>[];
      // "Eat" and "buy bread" tell one to.
      final first = two.firstOrNull;
      if (mayTell &&
          first != null &&
          first.pos == 'verb' &&
          first.meanings[0].startsWith('to ') &&
          RegExp(r"^(?:give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b")
              .hasMatch(right)) {
        final order =
            conjugate(first.stem, ['imperative', '2sg-polite']).firstOrNull;
        if (order != null) {
          two = [
            _inWords(order, first.meanings[0].substring(3), 'verb', first.stem),
            if (two.length > 1 && two[1].pos != 'verb') ...two.skip(1)
          ];
        }
      }
      return isWhole(two) ? [...one, ...how, ...two] : null;
    }

    final comma = RegExp(
            r'^((?:if|when|because|after|before|while|until|since|although|even if|even though) [^,]+), (?:then )?([^,]+)$')
        .firstMatch(said);
    if (comma != null) return both(comma[1]!, comma[2]!);
    if (RegExp(
            r'^(?:if|when|because|after|before|while|until|since|although|even if|even though) ')
        .hasMatch(said)) {
      final words = said.replaceAll(',', '').split(' '),
          start = RegExp(
              r"^(?:(?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)|give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b");
      final starts = [
        for (var i = 3; i < words.length; i++)
          if (start.hasMatch(words.skip(i).join(' ')) &&
              !const ['to', 'not', 'can', 'will', 'do', 'did']
                  .contains(words[i - 1]))
            i
      ];
      if (starts.isEmpty ||
          (!RegExp(r' (?:him|her|me|us|them|it) (?:give|tell|call|take|bring) ')
                  .hasMatch(said) &&
              isWhole(usual()))) {
        return null;
      }
      for (final i in starts) {
        // "Until the children" says nothing yet.
        if (!_answersTo(words.take(i).join(' ')).any((part) =>
            part.pos == 'verb' ||
            part.pos == 'adjective' ||
            RegExp(' (?:بار|يوق)').hasMatch(part.lemma))) {
          continue;
        }
        final found = both(
            words.take(i).join(' ').replaceFirst(RegExp(r' then$'), ''),
            words.skip(i).join(' '));
        if (found != null) return found;
      }
      return null;
    }
    final middle = RegExp(
            r"^(?!(?:if|when|because|after|before|while|until|since|although|even if|even though) )(.+?)(?<! that),? (?:and )?(so|then|because|but|or|and) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the) .+|(?:give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b.*)$")
        .firstMatch(said);
    if (middle != null &&
        (const ['so', 'then', 'because', 'but'].contains(middle[2]) ||
            !isWhole(usual()))) {
      const joins = {
        'so': 'شۇڭا',
        'then': 'ئاندىن',
        'because': 'چۈنكى',
        'but': 'لېكىن',
        'or': 'ياكى'
      };
      final lemma = joins[middle[2]];
      final found = !middle[1]!.contains(' ')
          ? null
          : both(
              middle[1]!,
              middle[3]!,
              [
                if (lemma != null)
                  _inWords(lemma, middle[2]!,
                      middle[2] == 'then' ? 'adverb' : 'conjunction')
              ],
              !const ['and', 'or'].contains(middle[2]) ||
                  RegExp(r'^(?!let\b)(?:please )?(?:give|tell|call|come|go|open|close|take|bring|wait|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|stay)\b')
                      .hasMatch(middle[1]!));
      if (found != null) return found;
    }
    final under = RegExp(
            r'^(?!(?:if|when|because|after|before|while|until|since|although|even if|even though) )(.+?)(?<! that),? ((?:if|when|because|after|before|while|until|since|although|even if|even though) (?:i|you|he|she|it|we|they|my|your|his|her|our|their|the) .+)$')
        .firstMatch(said);
    return under != null && under[1]!.contains(' ') && !isWhole(usual())
        ? both(under[1]!, under[2]!)
        : null;
  }

  /// More everyday sentences: "it is on the left", "he is angry with me", "he
  /// said he would come", "I drink tea in the morning", and "I would like to
  /// have a dog".
  late final _smoother = [
    for (final rule in _english['plainer'] as List) _Plainer(rule as Map)
  ];

  /// What says the same in plainer words, by the table "plainer" of the grammar.
  /// " | " stands between pieces asked one by one; of one after "=" only the
  /// first answer counts; what follows "#" is the Uyghur itself.
  // "#", "=" and "|" are the table's own marks, so any in what was asked are left out.
  String _withoutMarks(String english) => english.contains(RegExp('[#=|]'))
      ? english.replaceAll(RegExp(r'[#=|\s]+'), ' ')
      : english;

  late final _whether = _english['whether'] as Map;
  late final _whetherSaid = RegExp(_whether['pattern'] as String);

  /// "I do not know if he will come": whether he will come is that he will
  /// come or not, كېلىدىغان-كەلمەيدىغانلىقىنى.
  List<Entry>? _comesOrNot(String said) {
    final asked = _whetherSaid.firstMatch(said);
    if (asked == null) return null;
    final lone = (_whether['lone'] as Map)[asked[1]] as List?;
    final first = lone == null
            ? _answersTo(asked[1]!)
            : [
                _inWords(
                    lone[0] as String,
                    lone.length > 2 ? lone[2] as String : asked[1]!,
                    'verb',
                    lone[1] as String)
              ],
        told = _answersTo('${_whether['told']}${asked[2]}')
            .where((part) => part.lemma != _whether['teller'])
            .toList();
    for (var i = told.length - 1; i >= 0 && first.isNotEmpty; i--) {
      final lemma = _orNot(told[i]);
      if (lemma == null) continue;
      told[i] = _inWords(
          lemma,
          told[i].meanings.first.replaceFirst(RegExp('^that '), 'if '),
          told[i].pos,
          told[i].stem);
      return [...first, ...told];
    }
    return null;
  }

  /// كەلگەنلىكىنى, "that he came", as "whether he came":
  /// كەلگەن-كەلمىگەنلىكىنى.
  String? _orNot(Entry entry) {
    final lemma = entry.lemma;
    for (final being in _whether['being'] as List) {
      if (lemma.contains(being[0] as String)) {
        return lemma.replaceFirst(being[0] as String, being[1] as String);
      }
    }
    if (entry.pos != 'verb' || entry.stem.isEmpty) return null;
    final verb = entry.stem.split(' ').last;
    List<String> list(String name) => (_whether[name] as List).cast<String>();
    for (final before in list('before')) {
      for (final tense in list('tenses')) {
        for (final owner in list('owners')) {
          final start = [if (before.isNotEmpty) before];
          final rest = [
            'participle',
            tense,
            _whether['ending'] as String,
            owner,
            'accusative'
          ];
          final it = conjugate(verb, [...start, ...rest]).firstOrNull;
          if (it == null || !(lemma == it || lemma.endsWith(' $it'))) continue;
          final plain =
              conjugate(verb, [...start, 'participle', tense]).firstOrNull;
          final not =
              conjugate(verb, [...start, 'negative', ...rest]).firstOrNull;
          return plain == null || not == null
              ? null
              : '${lemma.substring(0, lemma.length - it.length)}$plain-$not';
        }
      }
    }
    return null;
  }

  late final _tellings = _english['retold'] as Map;
  late final _addedTo = RegExp(_tellings['added'] as String);
  late final _tenseIdioms = [
    for (final idiom in (_tellings['idioms'] as List).cast<Map>())
      (
        idiom,
        RegExp(
            '^(?:(.+) )?(${idiom['now']}|${idiom['does']}|${idiom['doing']}) '
            '(${idiom['tail']})\$')
      )
  ];
  late final _frames = [
    for (final frame in (_tellings['frames'] as List).cast<Map>())
      (frame, RegExp(frame['head'] as String))
  ];

  /// "He will walk into the room" is "he walked into the room" with its verb in
  /// another tense: كىردى is كىرىدۇ.
  List<Entry>? _retold(String english) {
    final said = _withoutMarks(english)
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ') ||
        !_tenseIdioms.any((idiom) => idiom.$2.hasMatch(said))) {
      return null;
    }
    // "When will the plane take off", "I always keep my word": what was added is
    // asked by itself.
    final added = _addedTo.firstMatch(said);
    if (added == null) return _toldAs(said, false);
    final rest = _toldAs(
        said.replaceFirst(added[0]!, added[2] == null ? '' : ' ').trim(),
        added[1] != null);
    return rest == null
        ? null
        : [..._answersTo(added[1] ?? added[2]!).take(1), ...rest];
  }

  /// "Told" is that a question word asks already, so that the verb does not:
  /// "when will he come" is قاچان كېلىدۇ.
  List<Entry>? _toldAs(String said, bool told) {
    for (final (idiom, pattern) in _tenseIdioms) {
      final found = pattern.firstMatch(said);
      if (found == null) continue;
      for (final (frame, headed) in _frames) {
        if (found[2] != idiom[frame['form'] ?? 'now']) continue;
        final head = headed.firstMatch(found[1] ?? '');
        final isOrder = frame['order'] == true;
        if (head == null ||
            isOrder && idiom['noOrder'] == true ||
            idiom['who'] != null &&
                (isOrder ||
                    !RegExp('^(?:${idiom['who']})\$').hasMatch(head[1]!))) {
          continue;
        }
        final who = isOrder ? 'you' : head[1]!, tail = found[3]!;
        final past = '$who ${idiom['was']} $tail';
        // "I hit the nail" is past already.
        if (past == said) continue;
        final parts = _answersTo(past);
        for (var i = 0; i < parts.length; i++) {
          final part = parts[i];
          final lemma = _inTense(
              part.lemma,
              idiom['stem'] as String? ?? (part.pos == 'verb' ? part.stem : ''),
              frame,
              told);
          if (lemma == null) continue;
          final meaning = part.meanings.first;
          final now = (frame['shown'] as String)
              .replaceFirstMapped(
                  RegExp('now|does|doing'), (form) => idiom[form[0]] as String)
              .replaceFirst(
                  RegExp('^is '),
                  who == 'i'
                      ? 'am '
                      : const ['you', 'we', 'they'].contains(who)
                          ? 'are '
                          : 'is ');
          final wished = frame['wish'] as String?;
          final person = isOrder || wished != null
              ? ''
              : RegExp('^(?:I|you|he|she|it|we|they) ').stringMatch(meaning) ??
                  '';
          final first = ' ${tail.split(' ').first}';
          final object = meaning.contains(tail.split(' ').last)
              ? ' $tail'
              : meaning.endsWith(first)
                  ? first
                  : '';
          final wish = [
            if (wished != null)
              for (final one in _answersTo('${found[1]} come'))
                if (one.lemma.startsWith(wished)) one
          ];
          if (wished != null && wish.isEmpty) return null;
          return [
            ...parts.take(i),
            ...wish,
            _inWords(lemma, '$person$now$object', 'verb', part.stem),
            ...parts.skip(i + 1)
          ];
        }
      }
    }
    return null;
  }

  /// كىردى in the tense of a frame, for whom it was said: كىرىدۇ, كىرەلەيدۇ,
  /// كىرىشى كېرەك.
  String? _inTense(String lemma, String stem, Map frame, bool told) {
    final verb = stem.split(' ').last;
    if (verb.isEmpty) return null;
    for (final one in _tellings['before'] as List) {
      final before = (one as List).cast<String>();
      for (final person in _tellings['people'] as List) {
        final who = person[0] as String, whose = person[1] as String;
        final was = conjugate(verb, [...before, 'past', who]).firstOrNull;
        if (was == null || !(lemma == was || lemma.endsWith(' $was'))) continue;
        final now = conjugate(verb, [
          ...before,
          for (final tag in (frame['tense'] as List).cast<String>())
            if (!(told && tag == 'question'))
              tag == 'who'
                  ? who
                  : tag == 'whose'
                      ? whose
                      : tag
        ]).firstOrNull;
        return now == null
            ? null
            : '${lemma.substring(0, lemma.length - was.length)}$now${frame['end'] ?? ''}';
      }
    }
    return null;
  }

  List<Entry>? _smoothed(String english) {
    final said = _withoutMarks(english)
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    final isOrNot = _comesOrNot(said);
    if (isOrNot != null) return isOrNot;
    for (final plainer in _smoother) {
      if (!said.contains(plainer.always)) continue;
      final rule = plainer.rule;
      final match = plainer.pattern.firstMatch(said);
      if (match == null) continue;
      final parts = [
        for (final piece in (rule['as'] as String)
            .replaceAllMapped(
                RegExp(r'\$(\d)'), (m) => match[int.parse(m[1]!)] ?? '')
            .split(' | '))
          piece.startsWith('#')
              ? [
                  _inWords(
                      piece.substring(1).split('=').first,
                      piece.split('=').elementAtOrNull(1) ??
                          english.trim().replaceFirst(RegExp(r'[.?!]+$'), ''),
                      piece.split('=').elementAtOrNull(2) ?? 'interjection')
                ]
              : piece.startsWith('=')
                  ? _answersTo(piece.substring(1)).take(1).toList()
                  : _answersTo(piece.trim())
      ];
      // "Cut" is an ending taken off the part that has it: كەلگىنىدىن is كەلگىنى.
      final cut = rule['cut'] as String?;
      if (parts.any((part) => part.isEmpty) ||
          cut != null &&
              !parts.any((part) => part.any((p) => p.lemma.endsWith(cut)))) {
        continue;
      }
      return [
        for (final part in parts.expand((part) => part))
          if (part.lemma != rule['drop'])
            _saidBack(part, rule['back'] as List? ?? const [], cut,
                rule['put'] as String? ?? '', rule['stem'] as String?)
      ];
    }
    return null;
  }

  Entry _saidBack(Entry part, List back,
      [String? cut, String put = '', String? stem]) {
    var meaning = part.meanings.first;
    for (final pair in back) {
      meaning = meaning.replaceFirst(pair[0] as String, pair[1] as String);
    }
    final lemma = cut != null && part.lemma.endsWith(cut)
        ? part.lemma.substring(0, part.lemma.length - cut.length) + put
        : part.lemma;
    return meaning == part.meanings.first && lemma == part.lemma
        ? part
        : _inWords(lemma, meaning, part.pos,
            lemma == part.lemma ? part.stem : stem ?? part.stem);
  }

  /// "Page ten" and "bus number five" are the tenth page and the fifth bus.
  late final _named = RegExp((_numbers['named'] as Map)['pattern'] as String);
  List<Entry>? _numbered(String english) {
    final found = _named.firstMatch(
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), ''));
    if (found == null) return null;
    final number = _count(found[3]!.replaceAll('-', ' '));
    final name = ((_numbers['named'] as Map)['as'] as Map)[found[2]];
    return number == 0
        ? null
        : _answersTo('${found[1]}the ${_nth(number)} '
            '${name ?? found[2]}${found[4] ?? ''}');
  }

  List<Entry>? _plainer(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    // "I lie on the bed" tells no lies.
    final lying = RegExp(
            r'^(?!to )(.*\b)(lies?|lying|lay) (?:down ?)?((?:in|on|under|there|here|beside|next to|by)\b.*|(?<=down))$')
        .firstMatch(said);
    if (lying != null) {
      final form = const {
        'lie': 'recline',
        'lies': 'reclines',
        'lying': 'reclining',
        'lay': 'reclined'
      }[lying[2]]!;
      return [
        for (final part in _answersTo('${lying[1]}$form ${lying[3]}'))
          part.stem == 'يات'
              ? _inWords(
                  part.lemma,
                  part.meanings.first.replaceFirst(form, lying[2]!),
                  part.pos,
                  part.stem)
              : part
      ];
    }
    final both = RegExp(
            r'^(?!.* and )both (?:of )?((?:my|your|his|her|our|their) [a-z]+) ((are|were) ([a-z]+)s|.+)$')
        .firstMatch(said);
    if (both != null) {
      final parts = both[4] != null
          ? _answersTo(
              'one of ${both[1]} ${both[3] == 'are' ? 'is' : 'was'} a ${both[4]}')
          : _answersTo(
              said.replaceFirst(RegExp(r'^both (?:of )?'), 'both  of '));
      final one = parts.indexWhere((part) => part.lemma == 'بىرى');
      return one < 0
          ? (both[4] != null ? null : parts)
          : [
              ...parts.take(one),
              _inWords('ئىككىسى', 'both', 'pronoun', 'ئىككى'),
              for (final part in parts.skip(one + 1))
                both[4] != null && identical(part, parts.last)
                    ? _inWords(part.lemma, both[2]!, part.pos, part.stem)
                    : part,
            ];
    }
    final which = RegExp(
            r'^(the|my|a|an) ([a-z]+) on the (left|right)((?: (?!side\b).+)?)$')
        .firstMatch(said);
    if (which != null) {
      return [
        _inWords(which[3] == 'left' ? 'سول تەرەپتىكى' : 'ئوڭ تەرەپتىكى',
            'on the ${which[3]}', 'adjective', 'تەرەپ'),
        ..._answersTo('${which[1]} ${which[2]}${which[4]}')
            .take(which[4]!.isEmpty ? 1 : 99)
      ];
    }
    final when = RegExp(
            r'^(in the (?:morning|evening|afternoon)|at night),? ((?:i|you|he|she|it|we|they|(?:the|my|your|his|her|our|their) [a-z]+) .+)$')
        .firstMatch(said);
    if (when != null)
      return [..._answersTo(when[1]!).take(1), ..._answersTo(when[2]!)];
    if (RegExp(r'\bon the (?:left|right)$').hasMatch(said))
      return _answersTo('$said side');
    if (said.endsWith(' to have children')) {
      return _answersTo(said.replaceFirst(RegExp(r'children$'), 'a child'));
    }
    final angry = RegExp(
            r'^(.*\bangry) (?:with|at) (me|you|him|her|us|them|(?:the|my|your|his|her|our|their) [a-z]+)$')
        .firstMatch(said);
    if (angry != null) {
      final parts = _answersTo(angry[1]!),
          whom = _answersTo('from ${angry[2]}');
      return parts.isNotEmpty && whom.length == 1
          ? [
              ...parts,
              _inWords(
                  whom[0].lemma, 'with ${angry[2]}', whom[0].pos, whom[0].stem)
            ]
          : null;
    }
    final told = RegExp(
            r'^((i|you|he|she|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) said (?:that )?(i|you|he|she|it|we|they|(?:the|my|your|his|her|our|their) [a-z]+) (?:would|will) (.+)$')
        .firstMatch(said);
    if (told != null) {
      final parts = _answersTo('he knows that ${told[3]} will ${told[4]}')
          .skip(1)
          .toList();
      final who = _answersTo('${told[1]} told');
      if (!parts.any(
              (part) => RegExp(r'(?:لىق|لىك)[^ ]*نى$').hasMatch(part.lemma)) ||
          who.isEmpty) return null;
      final same = told[1] == told[3] ||
          told[2] == null && const ['he', 'she'].contains(told[3]);
      final first = parts.first;
      return [
        ...who.take(who.length - 1),
        _inWords(
            who.last.lemma,
            told[2] == null ? 'said' : '${told[2] == 'i' ? 'I' : told[2]} said',
            'verb',
            who.last.stem),
        same
            ? _meaning(
                _inWords(
                    first.lemma.replaceFirst(
                        RegExp(r'^(?:مېنىڭ|سىزنىڭ|ئۇنىڭ|بىزنىڭ|ئۇلارنىڭ) '),
                        ''),
                    first.meanings[0],
                    first.pos,
                    first.stem),
                [first.meanings[0]])
            : first,
        ...parts.skip(1)
      ];
    }
    final time =
        RegExp(r"^(?!.*\b(?:early|late|at|o'clock)\b)(?:(.+) )?in the morning$")
            .firstMatch(said);
    if (time != null) {
      return [
        if (time[1] != null) ..._answersTo(time[1]!),
        _inWords('ئەتىگەندە', 'in the morning', 'adverb', 'ئەتىگەن'),
        if (time[1] == null) ..._answersTo(said.replaceFirst(' ', '  '))
      ];
    }
    final come = RegExp(
            r'^(.*\b(?:come|comes|came|coming)) (in the (?:evening|afternoon))$')
        .firstMatch(said);
    if (come != null)
      return [..._answersTo(come[1]!), ..._answersTo(come[2]!).take(1)];
    final own = RegExp(
            r'^(i|we) (?:want|would like) to have (?:an? )?((?:big |small |new |good )?(?:dog|cat|horse|cow|sheep|car|house|garden|bicycle|bike|son|daughter|family|shop))$')
        .firstMatch(said);
    if (own == null) return null;
    final isOne = own[1] == 'i';
    final parts = _answersTo('${isOne ? 'my' : 'our'} ${own[2]} came');
    return parts.length < 2
        ? null
        : [
            ...parts.take(parts.length - 1),
            _inWords(isOne ? 'بولسا دەيمەن' : 'بولسا دەيمىز',
                '${isOne ? 'I' : 'we'} would like to have', 'verb', 'بولسا دە')
          ];
  }

  /// Short everyday sentences: "I am still learning Uyghur", "I will be back
  /// soon", "is it cold outside", "I love you very much", "I love you more than
  /// him", "where can I find a taxi", and "close the window, it is
  /// cold".
  List<Entry>? _everyday(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    List<Entry> usual() => _answersTo(said.replaceFirst(' ', '  '));
    bool isSaid(Entry part) =>
        part.pos != 'noun' && !part.meanings[0].startsWith('to ');
    // The words between "me" and "love" in one answer of several words: سىزنى بەك ياخشى كۆرىمەن.
    final whole = RegExp(r'^(مەن|[^ ]+نى) (.+)$');
    List<Entry>? within(List<Entry> parts, String words) =>
        parts.length == 1 && isSaid(parts[0]) && whole.hasMatch(parts[0].lemma)
            ? [
                _inWords(
                    parts[0].lemma.replaceFirstMapped(
                        whole, (m) => '${m[1]} $words ${m[2]}'),
                    said.replaceAll(RegExp(r'\bi\b'), 'I'),
                    'verb',
                    parts[0].stem)
              ]
            : null;
    final still = RegExp(
            r'^((?:i am|(?:you|we|they) are|(?:he|she|it) is|(?:the|my|your|his|her|our|their) [a-z]+ (?:is|are))) still ([a-z]+ing\b.*)$')
        .firstMatch(said);
    if (still != null) {
      final parts = _answersTo('${still[1]} ${still[2]}');
      bool has(List<Entry> list) =>
          list.any((part) => RegExp('[ىۇۈ]ۋات').hasMatch(part.lemma));
      return has(parts) && !has(usual())
          ? [
              ...parts.takeWhile((part) => part.pos != 'verb'),
              _inWords('تېخى', 'still', 'adverb', 'تېخى'),
              ...parts.skipWhile((part) => part.pos != 'verb')
            ]
          : null;
    }
    final soon = RegExp(r'^(?!see you|.*\bwell\b)(.+) soon$').firstMatch(said);
    if (soon != null) {
      final back = RegExp(r'\bback$').hasMatch(soon[1]!);
      final parts = back
          ? _answersTo(soon[1]!)
          : [
              for (final part in usual())
                if (part.lemma != 'پات') part
            ];
      return parts.any((part) => part.pos == 'verb') &&
              parts.every((part) => !part.meanings[0].startsWith('to ')) &&
              (back || parts.length < usual().length)
          ? [...parts, _inWords('پات ئارىدا', 'soon', 'adverb', 'پات ئارىدا')]
          : null;
    }
    final out = RegExp(
            r"^((?:is|was|will) it(?: be)?|it(?: is|'s| was| will be)) ([a-z ]+) outside$")
        .firstMatch(said);
    if (out != null) {
      final parts = _answersTo('${out[1]} ${out[2]}');
      return parts.length == 1 && parts[0].pos == 'adjective'
          ? [_inWords('سىرت', 'outside', 'noun', 'سىرت'), parts[0]]
          : null;
    }
    final much = RegExp(
            r"^(?!.*(?:n't|\bnot\b))(.*\b(?:love|like|miss)(?:s|d|ed|es)?\b.*) very much$")
        .firstMatch(said);
    if (much != null) {
      final parts = _answersTo(much[1]!);
      return within(parts, 'بەك') ??
          (parts.length > 1 && parts[0].pos == 'verb' && isSaid(parts[0])
              ? [...parts, _inWords('بەك', 'very much', 'adverb', 'بەك')]
              : null);
    }
    final more = RegExp(
            r'^((?:i|you|he|she|we|they) (?:love|like)s? (?:me|you|him|her|us|them)) more than .+$')
        .firstMatch(said);
    if (more != null) {
      final than = usual()
          .where((part) => part.meanings[0].startsWith('than '))
          .firstOrNull;
      final parts = _answersTo(more[1]!);
      if (than == null) return null;
      return within(parts, '${than.lemma} بەكرەك') ??
          (parts.length == 2 && isSaid(parts[0])
              ? [...parts, than, _inWords('بەكرەك', 'more', 'adverb', 'بەكرەك')]
              : null);
    }
    if (RegExp(r'^where (?:can|could|did|do|will|should|may) .*\bfind\b')
        .hasMatch(said)) {
      return [
        for (final part in usual())
          part.lemma == 'قەيەردە'
              ? _inWords('قەيەردىن', 'where', 'pronoun', 'قەيەر')
              : part
      ];
    }
    final after = RegExp(
            r'^((?:please )?(?:be careful|be quiet|good night)|(?:please )?(?:close|open|wait|sit|stop|come|eat|drink|take|turn|put|give|bring|wake|get|go|listen|look|help)\b[^,]*), ((?:i|you|he|she|it|we|they|the|my|your|his|her|our|their)\b[^,]+|sleep well)$')
        .firstMatch(said);
    if (after == null) return null;
    final order = _answersTo(after[1]!);
    if (order.isEmpty) return null;
    final first = order.first;
    final told = RegExp('^(?:please )?be |^good').hasMatch(after[1]!)
        ? [first]
        : isSaid(first)
            ? order
            : first.pos == 'verb'
                ? [
                    _inWords(
                        conjugate(first.stem, ['imperative', '2sg-polite'])[0],
                        first.meanings[0].substring(3).split(', ')[0],
                        'verb',
                        first.stem),
                    ...order.skip(1)
                  ]
                : <Entry>[];
    final then = after[2] == 'sleep well'
        ? [_inWords('ياخشى ئۇخلاڭ', 'sleep well', 'verb', 'ئۇخلا')]
        : _answersTo(after[2]!);
    return told.isNotEmpty && then.isNotEmpty ? [...told, ...then] : null;
  }

  /// What is weighed or joined: "I like tea more than coffee", "the older the
  /// better", "tired and hungry", "hurry up or we will be late", and also "I
  /// know which man came" and "I made him read the book".
  List<Entry>? _weighed(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ')) return null;
    List<Entry> usual() => _answersTo(said.replaceFirst(' ', '  '));
    bool isTo(Entry? part) =>
        part?.pos == 'verb' && part!.meanings[0].startsWith('to ');
    List<Entry> asOrder(List<Entry> parts) => isTo(parts.firstOrNull)
        ? [
            _inWords(conjugate(parts[0].stem, ['imperative', '2sg-polite'])[0],
                parts[0].meanings[0].substring(3), 'verb', parts[0].stem),
            ...parts.skip(1)
          ]
        : parts;
    final the = RegExp(
            r'^the ([a-z]+er|(?:more|less) [a-z]+) the ([a-z]+er|(?:more|less) [a-z]+)$')
        .firstMatch(said);
    if (the != null) {
      final words = [
        for (final word in [the[1]!, the[2]!])
          _answersTo(word)
              .firstOrNull
              ?.lemma
              .replaceFirst(RegExp(r'ر(?:اق|ەك)$'), '')
      ];
      return words.contains(null) || the[1] == 'sooner'
          ? null
          : [
              _inWords('قانچە ${words[0]} بولسا شۇنچە ${words[1]}', said,
                  'adjective', words[1]!)
            ];
    }
    if (RegExp(r'\b(?:like|likes|love|loves)\b .+ more than ').hasMatch(said)) {
      final parts = usual();
      final than =
          parts.indexWhere((part) => part.meanings[0].startsWith('than '));
      final more = parts.indexWhere((part) => part.lemma == 'تېخىمۇ');
      final verb = parts.indexWhere((part) => part.pos == 'verb');
      final thing = verb < 0 ? null : parts.elementAtOrNull(verb + 1);
      if (than < 0 ||
          more < 0 ||
          verb < 0 ||
          thing?.pos != 'noun' ||
          than == verb + 1) return null;
      return [
        ...parts.take(verb + 1),
        thing!.lemma == thing.stem
            ? _meaning(
                _inWords(
                    '${thing.lemma}نى', thing.meanings[0], 'noun', thing.stem),
                thing.meanings)
            : thing,
        parts[than],
        _inWords('بەكرەك', 'more', 'adverb', 'بەكرەك')
      ];
    }
    if (RegExp(r'^(?:please )?[a-z]+ some [a-z]+$').hasMatch(said)) {
      final parts = usual();
      return isTo(parts.firstOrNull) ? asOrder(parts) : null;
    }
    final work = RegExp(r'^(?:please )?(?:do|finish) your (home)?work$')
        .firstMatch(said);
    if (work != null) {
      final what =
          _answersTo(said.replaceFirst(RegExp(r'\b(?:do|finish)\b'), 'see'));
      return [
        work[1] != null
            ? _inWords('ئىشلەڭ', 'do', 'verb', 'ئىشلە')
            : _inWords('قىلىڭ', 'do', 'verb', 'قىل'),
        if (what.isNotEmpty) what.last
      ];
    }
    final out = RegExp(
            r'^(i|you|he|she|we|they) (?:(?:have|has) )?(?:ran|run) out of ([a-z]+)$')
        .firstMatch(said);
    if (out != null) {
      const my = {
        'i': 'my',
        'you': 'your',
        'he': 'his',
        'she': 'her',
        'we': 'our',
        'they': 'their'
      };
      final whose = _answersTo('${my[out[1]]} ${out[2]} came');
      return whose.length == 2
          ? [whose[0], _inWords('تۈگەپ قالدى', 'ran out', 'verb', 'تۈگەپ قال')]
          : null;
    }
    final two = RegExp(
            r'^((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) (?:is|are|am|was|were) )([a-z]+) and ([a-z]+)$')
        .firstMatch(said);
    if (two != null) {
      final one = _answersTo('${two[1]}${two[2]}'),
          other = _answersTo('${two[1]}${two[3]}');
      bool are(List<Entry> parts) =>
          parts.isNotEmpty &&
          (const ['adjective', 'interjection'].contains(parts.last.pos) ||
              parts.last.pos == 'verb' &&
                  RegExp(r'ing and [a-z]+ing$').hasMatch(said) &&
                  usual().lastOrNull?.pos == 'noun') &&
          !isTo(parts.last);
      final at =
          RegExp(r'^(?:i|you|he|she|it|we|they) ').hasMatch(said) ? 0 : 1;
      return are(one) && are(other) && one.length > at && other.length > at
          ? [
              ...one.take(at + 1),
              _inWords('ۋە', 'and', 'conjunction', 'ۋە'),
              other[at]
            ]
          : null;
    }
    final which = RegExp(
            r'^(.*\b(?:know|knows|knew|remember|forgot|tell me|told me|asked me|ask him)) which ([a-z]+) ((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )?((?:[a-z]+ )*[a-z]+)(?<! in| at| to| from| on)$')
        .firstMatch(said);
    if (which != null) {
      final ask = _inWords('قايسى', 'which', 'pronoun', 'قايسى');
      final parts = _answersTo(which[3] != null
          ? '${which[1]} what ${which[3]}${which[4]}'
          : '${which[1]} that the ${which[2]} ${which[4]}');
      final at = parts.indexWhere((part) => which[3] != null
          ? part.lemma == 'نېمە'
          : part.pos == 'noun' && part.lemma.endsWith('نىڭ'));
      final thing = _answersTo(which[2]!).firstOrNull;
      if (at < 0 ||
          !RegExp(r'(?:لىق|لىك)[^ ]*نى$').hasMatch(parts.last.lemma) ||
          thing?.pos != 'noun') return null;
      return which[3] != null
          ? [
              ...parts.take(at),
              ask,
              _inWords('${thing!.lemma}نى', which[2]!, 'noun', thing.stem),
              ...parts.skip(at + 1)
            ]
          : [...parts.take(at), ask, ...parts.skip(at)];
    }
    final or = RegExp(
            r"^((?:please )?(?!(?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )[a-z]+(?: [a-z]+){0,4}),? or ((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) (?:will|won't|will not) .+)$")
        .firstMatch(said);
    if (or != null) {
      final first = or[1] == 'hurry up'
          ? [_inWords('تېز بولۇڭ', 'hurry up', 'interjection', 'تېز بول')]
          : asOrder(
              _answersTo(or[1]!).take(or[1]!.contains(' ') ? 99 : 1).toList());
      final then = _answersTo(or[2]!);
      return first.isNotEmpty &&
              RegExp(r'(?:ڭ|ڭلار)$').hasMatch(first[0].lemma) &&
              then.isNotEmpty
          ? [
              ...first,
              _inWords('بولمىسا', 'or', 'conjunction', 'بولمىسا'),
              ...then
            ]
          : null;
    }
    final wait =
        RegExp(r'^((?:please )?wait) ((?:until|till) .+)$').firstMatch(said);
    if (wait != null)
      return [
        _inWords('كۈتۈڭ', 'wait', 'verb', 'كۈت'),
        ..._answersTo(wait[2]!)
      ];
    final makes = RegExp(
            r'^((?:i|you|he|she|we|they) made) (me|him|her|us|them|(?:the|my|your|his|her|our|their) [a-z]+) ([a-z]+) ((?:the|my|your|his|her|our|their|a|an|some) .+)$')
        .firstMatch(said);
    if (makes == null) return null;
    final does = _answersTo('${makes[1]} ${makes[2]} ${makes[3]}');
    final to = _answersTo('give ${makes[2]} bread').elementAtOrNull(1);
    final what = _answersTo('he saw ${makes[4]}').skip(1).toList();
    return does.length == 2 &&
            does[0].meanings[0].contains('made') &&
            to != null &&
            RegExp(r'[غقكگڭ][اە]$').hasMatch(to.lemma) &&
            what.isNotEmpty
        ? [does[0], to, ...what]
        : null;
  }

  /// "Where is he living" is about staying, not being alive; "which book did your
  /// brother buy" is as "which book did he buy", with who; and "who cooked it" as
  /// "he cooked it".
  List<Entry>? _questioned(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (said.contains('  ') ||
        !RegExp(r'^(?:what|where|when|why|how|who|which|whose) ')
            .hasMatch(said)) return null;
    bool isSaid(Entry part) =>
        part.pos == 'verb' && !part.meanings[0].startsWith('to ');
    bool isBroken(List<Entry> parts) =>
        !parts.any((part) => isSaid(part) || part.pos == 'interjection') ||
        parts.any((part) => part.pos == 'verb' && !isSaid(part));
    List<Entry> reworded(List<Entry> parts, Pattern from, String to) => [
          for (final part in parts)
            _meaning(part, [
              for (final meaning in part.meanings)
                meaning.replaceFirst(from, to)
            ])
        ];
    final doing = RegExp(
            r'^(what (?:is|are|was|were|am) (?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )doing( .+)?$')
        .firstMatch(said);
    if (doing != null && said != 'what are you doing') {
      return [
        for (final part in reworded(
            _answersTo('${doing[1]}sleeping${doing[2] ?? ''}'),
            'sleeping',
            'doing'))
          part.lemma.startsWith('ئۇخلاۋات')
              ? _inWords(part.lemma.replaceFirst('ئۇخلا', 'قىلى'),
                  part.meanings[0], 'verb', 'قىل')
              : part
      ];
    }
    // "Where were you" was some time ago.
    final wasIn = RegExp(
            r'^where (?:was|were) (?:(i|you|he|she|it|we|they)|((?:the|my|your|his|her|our|their) [a-z]+))( (?:yesterday|today|before|last [a-z]+|this [a-z]+|on [a-z]+|then))?$')
        .firstMatch(said);
    if (wasIn != null) {
      const was = {'i': 'ئىدىم', 'you': 'ئىدىڭىز', 'we': 'ئىدۇق'};
      final came =
          wasIn[2] == null ? const <Entry>[] : _answersTo('${wasIn[2]} came');
      return [
        _inWords(
            'قەيەردە ${was[wasIn[1]] ?? 'ئىدى'}',
            said.substring(0, said.length - (wasIn[3] ?? '').length),
            'pronoun',
            'قەيەر'),
        ...came.take(came.isEmpty ? 0 : came.length - 1),
        if (wasIn[3] != null) ..._answersTo('he came${wasIn[3]}').skip(1)
      ];
    }
    final living = RegExp(
            r'^((?:where|when|why|how|who) (?:is|are|was|were|am) (?:i |you |he |she |it |we |they |(?:(?:the|my|your|his|her|our|their) [a-z]+) )?)living( .+)?$')
        .firstMatch(said);
    if (living != null)
      return reworded(_answersTo('${living[1]}staying${living[2] ?? ''}'),
          'staying', 'living');
    if (RegExp(
            r'^how (?=(?:are|is|were|was) (?:you|he|she|we|they|(?:(?:the|my|your|his|her|our|their) [a-z]+)) (?!doing$)[a-z]+ing\b)')
        .hasMatch(said)) {
      return [
        _inWords('قانداق', 'how', 'determiner'),
        ..._answersTo(said.replaceFirst('how ', 'why ')).skip(1)
      ];
    }
    List<Entry> usual() => _answersTo(said.replaceFirst(' ', '  '));
    final sub = RegExp(
            r'^((?:what|where|when|why|how|who|which|whose) (?:[a-z]+ ){0,3}?(?:(?:do|does|did|will|can) |(?:is|are|was|were) (?=[a-z]+ [a-z]+ [a-z]+ing\b)))((?:(?:the|my|your|his|her|our|their) [a-z]+)) (.+)$')
        .firstMatch(said);
    if (sub != null && isBroken(usual())) {
      final parts = _answersTo(
          '${sub[1]!.replaceFirst(RegExp(r'\bdo $'), 'does ').replaceFirst(RegExp(r'\bare $'), 'is ').replaceFirst(RegExp(r'\bwere $'), 'was ')}he ${sub[3]}');
      final at = parts.indexWhere(isSaid), came = _answersTo('${sub[2]} came');
      if (at < 1 || came.length < 2) return null;
      final subject = came.take(came.length - 1);
      return RegExp(r'^(?:which|whose) ').hasMatch(said)
          ? [...subject, ...parts]
          : [...parts.take(at), ...subject, ...parts.skip(at)];
    }
    // What "which book" was read is قايسى كىتابنى, and where one lives قايسى شەھەردە.
    if (RegExp(
            r'^(?:which|whose) (?!.*\b(?:take|taking|catch|ride)\b)[a-z]+ (?:[a-z]+ )?(?:do|does|did|are|is|was|were|will|can|should|have|has) (?:i|you|he|she|we|they)\b')
        .hasMatch(said)) {
      final inIt = RegExp(
              r'^(which [a-z]+ .+ (?:live|living|work|working|stay|staying|sleep|sleeping|study|studying|born)) (?:in|at)$')
          .firstMatch(said);
      final parts = (inIt != null
              ? _answersTo(inIt[1]!.replaceFirst(' ', '  '))
              : usual())
          .toList();
      final at = parts.firstOrNull?.meanings[0] == 'which one' ? 0 : 1;
      final last = parts.lastIndexWhere(isSaid);
      if (last != at + 1) return null;
      final thing = parts[at];
      final isBare = at == 0
          ? thing.lemma == 'قايسىسى'
          : thing.pos == 'noun' &&
              (said.startsWith('whose')
                  ? thing.lemma.endsWith('ى')
                  : thing.lemma == thing.stem);
      if (!isBare ||
          parts.skip(last + 1).any((part) => part.lemma.endsWith('نى'))) {
        return null;
      }
      final lemma = inIt != null
          ? (at == 0 ? null : decline(thing.stem, ['locative']).firstOrNull)
          : _objectVerbs.contains(parts[last].stem)
              ? '${thing.lemma}نى'
              : null;
      if (lemma == null) return null;
      parts[at] = _meaning(
          _inWords(lemma, thing.meanings[0], thing.pos, thing.stem),
          thing.meanings);
      return parts;
    }
    final who =
        RegExp(r'^who ((?:will |can |has |did not |does not )?)([a-z]+)( .+)?$')
            .firstMatch(said);
    if (who == null ||
        said == 'who left' ||
        const [
          'is',
          'are',
          'was',
          'were',
          'am',
          'do',
          'does',
          'did',
          'will',
          'can',
          'has',
          'have',
          'else',
          'would',
          'should'
        ].contains(who[2]) ||
        !isBroken(usual())) {
      return null;
    }
    final does = _answersTo('he ${who[1]}${who[2]}${who[3] ?? ''}');
    return does.any(isSaid)
        ? [
            _inWords('كىم', 'who', 'pronoun'),
            ...reworded(does, RegExp('^he '), '')
          ]
        : null;
  }

  /// "My name is Joshua" has no Uyghur for Joshua, "how many times a day" is كۈندە قانچە
  /// قېتىم, and "a room for three nights" ئۈچ كېچىلىك ياتاق.
  List<Entry>? _visiting(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    if (((_english['wholly'] as Map)['words'] as Map)[said]
        case final String whole) {
      final typed = english.trim().replaceFirst(RegExp(r'[.?!]+$'), '');
      return [_inWords(whole, typed, 'interjection')];
    }
    final name = RegExp(r'^my name is ([a-z]+)$').firstMatch(said)?[1];
    if (name != null) {
      return _searchPhrase(name, name).isNotEmpty
          ? null
          : [_inWords('مېنىڭ ئىسمىم', 'my name is …', 'interjection')];
    }
    final times =
        RegExp(r'^(how many times) (?:a|each|per) (day|week|month|year)( .+)?$')
            .firstMatch(said);
    if (times != null) {
      final whole = _answersTo('${times[1]}${times[3] ?? ''}');
      if (whole.firstOrNull?.lemma != 'قانچە قېتىم') return null;
      final span = const {
        'day': 'كۈندە',
        'week': 'ھەپتىدە',
        'month': 'ئايدا',
        'year': 'يىلدا'
      }[times[2]];
      return [
        _inWords('$span قانچە قېتىم', 'how many times a ${times[2]}', 'adverb'),
        if (times[3] != null) ...whole.skip(1)
      ];
    }
    final room = RegExp(
            r'^(.+ )a room for ([a-z]+|[0-9]+) (people|persons|nights?)( please)?$')
        .firstMatch(said);
    if (room != null &&
        _count(room[2]!) > 0 &&
        !RegExp(r'^(?:please give me )?a room for (?:one|two) nights?(?: please)?$')
            .hasMatch(said)) {
      final parts = _answersTo('${room[1]}a room${room[4] ?? ''}');
      final at =
          parts.indexWhere((part) => RegExp('(^| )ئۆي').hasMatch(part.lemma));
      if (at < 0) return null;
      final many = _answersTo(room[2]!).first.lemma, part = parts[at];
      final kind = room[3]!.startsWith('night') ? 'كېچىلىك' : 'كىشىلىك';
      final lemma = part.lemma
          .replaceFirst('ئۆيىڭىز', 'ياتىقىڭىز')
          .replaceFirst('ئۆي', 'ياتاق')
          .replaceFirst('يات', '$many $kind يات');
      return [
        ...parts.take(at),
        _inWords(
            lemma,
            part.meanings[0]
                .replaceFirst('room', 'room for ${room[2]} ${room[3]}'),
            part.pos,
            part.stem),
        ...parts.skip(at + 1)
      ];
    }
    final photo = RegExp(
            r'^(.*\b)?((?:take|takes|took) (?:a|some) (?:photos?|pictures?)) of (.+)$')
        .firstMatch(said);
    if (photo != null) {
      final taken = _answersTo('${photo[1] ?? ''}${photo[2]}');
      final seen = _answersTo('i saw ${photo[3]}');
      return taken.isNotEmpty && seen.length > 1 && seen[0].pos == 'verb'
          ? [taken[0], ...seen.skip(1)]
          : null;
    }
    if (RegExp(r'(?:photos?|pictures?) (?:here|there)$').hasMatch(said) &&
        !english.contains('  ')) {
      return [
        for (final part in _answersTo(said.replaceFirstMapped(
            RegExp(r' (here|there)$'), (m) => '  ${m[1]}')))
          RegExp(r'^(بۇ|ئۇ) يەرگە$').hasMatch(part.lemma)
              ? _inWords(part.lemma.replaceFirst('گە', 'دە'), part.meanings[0],
                  'noun', part.stem)
              : part
      ];
    }
    final only = RegExp(
            r'^(i|you|we|they|he|she) only (speak|speaks|know|knows|understand|understands|eat|eats|drink|drinks|have|has|want|wants|need|needs) (a little|a few .+)$')
        .firstMatch(said);
    return only == null
        ? null
        : _answersTo('${only[1]} ${only[2]} only ${only[3]}');
  }

  /// "Two cups of tea please" is asking to be given them, "a table for two" ئىككى كىشىلىك,
  /// and "it fits me" ماڭا ماس كېلىدۇ.
  List<Entry>? _ordered(String english) {
    final said = english
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'[.?!]+$'), '')
        .replaceFirst(RegExp(r', please$'), ' please')
        .replaceFirstMapped(RegExp("^(i|we)['’]ll "), (m) => '${m[1]} will ');
    final table =
        RegExp(r'^(.*\b)?a table for ([a-z]+|[0-9]+)(?: people)?( please)?$')
            .firstMatch(said);
    if (table != null) {
      final parts = _answersTo('${table[1] ?? ''}a table${table[3] ?? ''}');
      final at = parts.indexWhere((part) => part.lemma.startsWith('ئۈستەل'));
      if (at < 0 || _count(table[2]!) <= 0) return null;
      final many = _answersTo(table[2]!).first.lemma;
      final whole =
          table[1] != null || table[3] != null ? parts : parts.take(1);
      return [
        for (final (i, part) in whole.indexed)
          i == at
              ? _inWords('$many كىشىلىك ${part.lemma}', 'table for ${table[2]}',
                  'noun', part.stem)
              : part
      ];
    }
    final suits = RegExp(r'^(.+) (fits?|suits?) (me|you|him|her|us|them)$')
        .firstMatch(said);
    if (suits != null) {
      final found =
          _answersTo('${suits[1]} ${suits[2]!.replaceFirst('fit', 'suit')}');
      return found.any((part) => part.lemma.startsWith('ماس '))
          ? [...found, _answersTo('to ${suits[3]}').first]
          : null;
    }
    if (RegExp(
            r'^how much is (?:it|this|that|everything) (?:altogether|in total|in all|all together)$')
        .hasMatch(said)) {
      return [_inWords('جەمئىي قانچە پۇل', said, 'interjection')];
    }
    if (RegExp(r'^how much are (these|those)$').hasMatch(said)) {
      final which = said.endsWith('these') ? 'بۇلار' : 'ئۇلار';
      return [_inWords('$which قانچە پۇل', said, 'interjection')];
    }
    final other = said
        .replaceFirstMapped(
            RegExp(
                r'^((?:(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another|the|without|with) (?!(?:minute|moment|second|hour)s?\b).+)|this one|that one|this|that) please$'),
            (m) => 'please give me ${m[1]}')
        .replaceFirstMapped(
            RegExp(
                r'^(?:can|could|may) (i|we) (?:please )?have ((?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another) .* of .+?)(?: please)?$'),
            (m) => 'can you give ${m[1] == 'i' ? 'me' : 'us'} ${m[2]}')
        .replaceFirstMapped(
            RegExp(
                r"^(i|we) (?:will|[’']ll) have (?=(?:the|this|that|(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another) [a-z]+ of) (?!(?:baby|time|chance|money|results?|opportunity)\b))"),
            (m) => '${m[1]} will take ')
        .replaceFirstMapped(
            RegExp(
                r'^(is|was) ((?:this|that|the) (?:table|room|chair|bed)) free$'),
            (m) => '${m[1]} ${m[2]} empty')
        .replaceFirstMapped(
            RegExp(r'\b(too|very) big (?=for )'), (m) => '${m[1]} large ')
        .replaceFirstMapped(
            RegExp(r'\b(do you have|is there) (a [a-z]+er) size$'),
            (m) => '${m[1]} ${m[2]} one');
    return other == said ? null : _answersTo(other);
  }

  /// "Take a taxi to the airport" is going there by taxi, "walk to school" going on
  /// foot, and "you can eat anything" ھەرقانداق نەرسىنى.
  List<Entry>? _travelled(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    Entry changed(Entry part, {String? lemma, List<String>? meanings}) {
      final now =
          _inWords(lemma ?? part.lemma, part.meanings[0], part.pos, part.stem);
      return Entry(
          pos: part.pos,
          lemma: now.lemma,
          latin: now.latin,
          ipa: now.ipa,
          stem: part.stem,
          uncertain: part.uncertain,
          meanings: meanings ?? part.meanings);
    }

    final missed = RegExp(
            r'^(.* )?(miss|missed|misses) ((?:the|a|an|my|your|his|her|our|their|this|that) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat|flight|class|lesson|meeting))$')
        .firstMatch(said);
    if (missed != null) {
      // The two blanks keep this from being asked again.
      final late =
          _answersTo('${missed[1] ?? ''}${missed[2]} the  bus').firstOrNull;
      final thing = _answersTo('to ${missed[3]}').firstOrNull;
      if (late?.pos != 'verb' || thing == null) return null;
      return [
        changed(late!, meanings: [
          for (final meaning in late.meanings)
            meaning.replaceFirst(RegExp(' the +bus'), '')
        ]),
        thing
      ];
    }
    if (RegExp(
            r"^(?!anything$)(?!(?:do|does|did|is|are|was|were|am|can|could|will|would|have|has|had|if) )(?!.*\b(?:not|never|without|if|hardly|nor|than|nobody|no|there)\b)(?!.*['’]t\b)((?:.* )?)(?<!\b(?:have|has|had) )anything(?! (?:else|but|like|to|about))\b")
        .hasMatch(said)) {
      final parts = _answersTo(said
          .replaceFirst('anything', 'everything')
          .replaceFirstMapped(
              RegExp(r'\bask (me|him|her|us|them) (?=everything\b)'),
              (m) => 'ask from ${m[1]} '));
      final at = parts.indexWhere((part) =>
          RegExp(r'\b(everything|all)\b').hasMatch(part.meanings[0]) &&
          part.lemma.startsWith('ھەم'));
      if (at < 0) return null;
      final whole = parts[at].lemma.endsWith('نى')
          ? 'ھەرقانداق نەرسىنى'
          : 'ھەرقانداق نەرسە';
      return [
        ...parts.take(at),
        _inWords(whole, 'anything', 'noun'),
        ...parts.skip(at + 1)
      ];
    }
    if (RegExp(
            r'^which (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat) (.* )?(?:take|get on)$')
        .hasMatch(said)) {
      final parts = [
        ..._answersTo(said.replaceFirst(RegExp(r'(take|get on)$'), 'get  on'))
      ];
      final at = parts.indexWhere((part) => part.pos == 'noun');
      if (at >= 0) {
        final dative = decline(parts[at].stem, const ['dative']).firstOrNull;
        if (dative != null) {
          final updated = _inWords(
              dative,
              parts[at].meanings.isEmpty ? '' : parts[at].meanings.first,
              parts[at].pos,
              parts[at].stem);
          parts[at] = Entry(
            pos: parts[at].pos,
            lemma: updated.lemma,
            latin: updated.latin,
            ipa: updated.ipa,
            stem: parts[at].stem,
            meanings: parts[at].meanings,
            uncertain: parts[at].uncertain,
          );
        }
      }
      return parts;
    }
    final other = said
        .replaceFirstMapped(
            RegExp(
                r'\b(take|takes|took|taken|taking) (?:the |an? )(taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat) (home|there|to (?:(?:the|a|an|my|your|his|her|our|their|this|that) )?[a-z]+)\b'),
            (m) => '${_goes[m[1]]} ${m[3]} by ${m[2]}')
        .replaceFirstMapped(
            RegExp(
                r'\b(take|takes|took|taken|taking) (?!the bus\b)((?:the|an?|this|that|the next|the last|the first) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat))\b'),
            (m) => '${_gets[m[1]]} on ${m[2]}')
        .replaceFirstMapped(
            RegExp(
                r'\b((?:get|gets|got|getting) off) (?=(?:the|a|an|my|your|his|her|our|their|this|that) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat)\b)'),
            (m) => '${m[1]} from ')
        .replaceFirstMapped(
            RegExp(
                r'\b(get|got|getting) off at (the next|this|that|the last) stop\b'),
            (m) => '${m[1]} off at ${m[2]} station')
        .replaceFirstMapped(
            RegExp(
                r'\b(?<!\b(?:the|a) )(walk|walks|walked|walking) (home|there|to (?:(?:the|a|an|my|your|his|her|our|their|this|that|these|those|every|another|some|both) )?(?:(?:[a-z]+(?:\x27s)? ){0,3}?[a-z]+(?= (?:with|yesterday|today|tomorrow|every|in|on|at|from|and|because|when|alone|together|again)\b|$)|[a-z]+))\b'),
            (m) => '${_goes[m[1]]} ${m[2]} on foot');
    if (other == said) return null;
    final isOrder =
        RegExp('^(take|walk) ').hasMatch(said) && other.startsWith('go ');
    return _answersTo(isOrder ? 'please $other' : other);
  }

  static final _takes = RegExp(
      r'\b(take|takes|took|taken|taking) ((?:me|you|him|her|it|us|them|(?:my|your|his|her|our|their|the|this|that|these|those) (?:([a-z]+) )?([a-z]+))) (home|there|to (?:(?:the|my|your|his|her|our|their|an?|this|that) )?([a-z]+))\b');
  static final _withYou = RegExp(
      r'\b(take|bring) ((?:him|her|it|them|(?:my|your|his|her|our|their|the|this|that|these|those) [a-z]+)) with you$');
  static final _asksWhom = RegExp(
      r'\b(ask|asks|asked|asking) (me|you|him|her|us|them) (?=(?:an?|some|the|my|your|his|her|our|their|this|that|two|three) )');
  static final _sendsWhom = RegExp(
      r'\b(send|sends|sent|sending) (me|you|him|her|us|them) (?!(?:home|to|back|away|out|there|here|for|off|by|in|on|from|with|and|today|tomorrow|yesterday)\b)');
  static final _paysWhom = RegExp(
      r'\b(pay|pays|paid|paying) (me|you|him|her|us|them)\b(?! (?:back|off|a visit|attention))');

  /// "Take me home" is ئاپىرىڭ, "ask him his name" ئۇنىڭدىن سوراڭ, "pay me" ماڭا تۆلەڭ and
  /// "tell her I am here" بۇ يەردە ئىكەنلىكىمنى ئېيتىڭ.
  List<Entry>? _handed(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    final not = (_english['handed'] as Map)['not'] as List;
    final truth = RegExp(
            r'^(.*\b)?(tell|tells|told|telling) (me|you|him|her|us|them) the truth$')
        .firstMatch(said);
    if (truth != null) {
      final found = _answersTo(
              '${truth[1] ?? (truth[2] == 'tell' ? 'please ' : '')}${truth[2]} the truth')
          .firstOrNull;
      final who = _answersTo('to ${truth[3]}').firstOrNull;
      return found != null && who != null && found.lemma.startsWith('راست')
          ? [found, who]
          : null;
    }
    final tell = RegExp(
            r'^((?:.* )?(?:tell|told) (?:me|you|him|her|us|them)) (?:that )?((?:i|you|he|she|we|they|it|the [a-z]+|my [a-z]+) (?:am|is|are) .+)$')
        .firstMatch(said);
    if (tell != null) {
      final first = _answersTo(tell[1]!);
      final then = _answersTo('he knows that ${tell[2]}');
      return first.length == 2 &&
              first[0].pos == 'verb' &&
              then.length == 2 &&
              then[1].lemma.contains(' ئىكەنلىكى')
          ? [...first, then[1]]
          : null;
    }
    final take = _takes.firstMatch(said);
    if (take != null) {
      final to = take[6];
      if (!not.contains(take[3]) &&
          !not.contains(take[4]) &&
          !not.contains(to) &&
          (to == null ||
              const ['me', 'you', 'him', 'her', 'us', 'them'].contains(to) ||
              const ['noun', 'name']
                  .contains(_searchPhrase(to, to).firstOrNull?.pos))) {
        final other = const {
          'take': 'carry',
          'takes': 'carries',
          'took': 'carried',
          'taken': 'carried',
          'taking': 'carrying'
        }[take[1]]!;
        final rest = said
            .substring(take.start + take[1]!.length)
            .replaceFirstMapped(
                RegExp(r'^(.*?) there\b'), (m) => '${m[1]} to there');
        return [
          for (final part
              in _answersTo('${said.substring(0, take.start)}$other$rest'))
            Entry(
                pos: part.pos,
                lemma: part.lemma,
                latin: part.latin,
                ipa: part.ipa,
                stem: part.stem,
                uncertain: part.uncertain,
                meanings: [
                  for (final meaning in part.meanings)
                    meaning
                        .replaceAll(other, take[1]!)
                        .replaceAll('carry', 'take')
                ])
        ];
      }
    }
    final other = said
        .replaceFirstMapped(_withYou, (m) => '${m[1]} ${m[2]} together')
        .replaceFirstMapped(_asksWhom, (m) => '${m[1]} from ${m[2]} ')
        .replaceFirstMapped(_sendsWhom, (m) => '${m[1]} to ${m[2]} ')
        .replaceFirstMapped(_paysWhom, (m) => '${m[1]} to ${m[2]}');
    return other == said ? null : _answersTo(other);
  }

  /// "He has my book" is كىتابىم ئۇنىڭدا بار, "I have had a dog for ten years" ئون يىلدىن
  /// بېرى ئىتىم بار and "what do you have" نېمىڭىز بار.
  List<Entry>? _holding(String english) {
    final said = english
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'[.?!]+$'), '')
        .replaceAll(RegExp(r"n['’]t\b"), ' not')
        .replaceAll(RegExp(r"['’]ve\b"), ' have');
    final held = _english['held'] as Map;
    String has(String who) => who == 'he' || who == 'she' ? 'has' : 'have';
    final long = RegExp(
            r'^(i|you|he|she|we|they) (?:have|has) had (.+?) (?:since (.+)|for (an?|[a-z]+|\d+) ((?:minute|hour|day|week|month|year)s?))$')
        .firstMatch(said);
    if (long != null &&
        (long[3] != null || long[4]!.length < 3 || _count(long[4]!) > 0)) {
      final many = long[4];
      final since =
          long[3] ?? '${many == 'a' || many == 'an' ? 'one' : many} ${long[5]}';
      return _answersTo('${long[1]} ${has(long[1]!)} ${long[2]} since $since');
    }
    final asked =
        RegExp(r'^how long (?:have|has) (i|you|he|she|we|they) had (.+)$')
            .firstMatch(said);
    if (asked != null) {
      final found = _answersTo('${asked[1]} ${has(asked[1]!)} ${asked[2]}');
      if (found.isEmpty) return null;
      return [
        _inWords('قاچاندىن بېرى', 'how long, since when', 'adverb'),
        ...RegExp(r'^(an?|two|three) ').hasMatch(asked[2]!)
            ? found.take(1)
            : found
      ];
    }
    final what = RegExp(
            r'^what (do|does|did) (i|you|he|she|we|they) have(?: ((?:in|on) .+))?$')
        .firstMatch(said);
    if (what != null) {
      final there = what[3] == null ? null : _answersTo(what[3]!).firstOrNull;
      final thing = there == null ? (held['what'] as Map)[what[2]] : 'نېمە';
      return [
        _inWords(
            '$thing بار${what[1] == 'did' ? ' ئىدى' : ''}',
            'what ${what[1]} ${what[2] == 'i' ? 'I' : what[2]} have',
            'pronoun'),
        if (there != null) there
      ];
    }
    final whole = RegExp(
            r'^(?:(do|does|did) )?(i|you|he|she|we|they|who) (?:(do|does|did) not )?(have|has|had) (it|them|(this|that|these|those|my|your|his|her|our|their|the) ([a-z]+ )?([a-z]+))( since .+| now)?$')
        .firstMatch(said);
    if (whole == null) return null;
    final asks = whole[1], who = whole[2]!, denies = whole[3], verb = whole[4]!;
    final described = whole[7]?.trim(), noun = whole[8];
    final not = held['not'] as List;
    if (not.contains(described) ||
        not.contains(noun) ||
        (asks != null && denies != null) ||
        (described != null &&
            _searchPhrase(described, described).firstOrNull?.pos !=
                'adjective')) {
      return null;
    }
    final found = noun == null ? const <Entry>[] : _answersTo(whole[5]!);
    final things =
        const ['determiner', 'adjective'].contains(found.firstOrNull?.pos)
            ? found
            : found.take(1).toList();
    if (noun != null && things.lastOrNull?.pos != 'noun') return null;
    final isPast = asks == 'did' || denies == 'did' || verb == 'had';
    final ending = denies != null
        ? 'يوق'
        : asks == null
            ? 'بار'
            : isPast
                ? 'بارمىدى'
                : 'بارمۇ';
    final time =
        whole[9] == null ? null : _answersTo(whole[9]!.trim()).firstOrNull;
    return [
      _inWords(
          '${(held['with'] as Map)[who]} $ending${isPast && asks == null ? ' ئىدى' : ''}',
          '${asks == null ? '' : '$asks '}${who == 'i' ? 'I' : who} ${denies == null ? '' : '$denies not '}$verb',
          'pronoun'),
      ...things,
      if (time != null) time
    ];
  }

  /// "In an hour", "an hour ago" and "after a few days" as the whole of what is asked.
  List<Entry>? _shortTime(String english) {
    final said =
        english.trim().toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
    final asked = RegExp(
            r'^(in|after|within|for) (an?|one|half an|a few) ((?:minute|hour|day|week|month|year)s?)$')
        .firstMatch(said);
    if (asked != null) {
      final when = asked[1]!, many = asked[2]!, span = asked[3]!;
      if (many == 'a few') {
        final thing = _searchPhrase(span, span).firstOrNull;
        if (thing == null) return null;
        final parts = <Entry?>[
          _inWords('بىر نەچچە', 'a few'),
          _inWords(thing.lemma, span, thing.pos, thing.stem)
        ];
        _inTime(parts, said);
        return parts.length == 1 ? [parts[0]!] : null;
      }
      if (when != 'for' && many != 'half an') {
        return _answersTo('${when == 'within' ? when : 'after'} 1 $span');
      }
      if (when == 'in') return _answersTo('after half an $span');
    }
    if (said == 'since last year') {
      return [_inWords('بۇلتۇردىن بېرى', said, 'adverb', 'بۇلتۇر')];
    }
    final past = RegExp(r'^an? (minute|hour|day|week|month|year) (ago|later)$')
        .firstMatch(said);
    return past == null ? null : _answersTo('1 ${past[1]} ${past[2]}');
  }

  // How many questions wait for the one being answered. Ordinary sentences need four; past
  // eight, two rewritings are undoing each other, so the words are then taken as they stand.
  // So they are at once when the same question comes round again.
  final _waiting = <String>{};
  static final _endMarks = RegExp(r'[.?! ]+$');

  List<Entry>? _rewritten(String english) {
    final question = english.toLowerCase().replaceFirst(_endMarks, '');
    if (_waiting.length > 8 || !_waiting.add(question)) return null;
    try {
      return _retold(english) ??
          _smoothed(english) ??
          _numbered(english) ??
          _everyday(english) ??
          _plainer(english) ??
          _weighed(english) ??
          _questioned(english) ??
          _inHalves(english) ??
          _shortTime(english) ??
          _unwell(english) ??
          _holding(english) ??
          _handed(english) ??
          _travelled(english) ??
          _ordered(english) ??
          _visiting(english) ??
          _aboutWhom(english) ??
          _helpedTo(english) ??
          _allowedTo(english) ??
          _thusSaid(english) ??
          _keptObject(english) ??
          _countedOnes(english) ??
          _saidOtherwise(english) ??
          _feelsSo(english);
    } finally {
      _waiting.remove(question);
    }
  }

  List<Entry> _answersTo(String english) {
    if (_rewritten(english) case final short?) {
      return short;
    }
    final wanted = _bare(english);
    final isUndone = _isUndoing(wanted.split(' ')) ||
        RegExp(r'^it is [a-z]+er$').hasMatch(wanted);
    // "Without leaving" is no "without leave", and "it is later" no "it is late".
    // "Find it" is about finding, though "stop it" has a phrase, and "the man's name"
    // is no name.
    final words = wanted.split(' ');
    final isOrder = words.length == 2 &&
        _isActedOn(words, 0) == 'told' &&
        !_isExact(wanted);
    final isOwned = words.length > 1 &&
        words[words.length - 2] == 's' &&
        RegExp('^ *the ', caseSensitive: false).hasMatch(english);
    // "The clean house" is a house, though "to clean house" is to do so.
    final hasArticle =
        RegExp('^ *(an?|the) ', caseSensitive: false).hasMatch(english);
    final isSaidSo = hasArticle && _isSoAt(words, 0) ||
        words.length == 2 && _isTooSo(words, 0);
    final found = wanted.isEmpty || isOrder
        ? <Entry>[]
        : _searchPhrase(english, wanted)
            .where((entry) =>
                (!isUndone || entry.meanings.contains(wanted)) &&
                !(isOwned && entry.pos == 'name') &&
                !(isSaidSo && entry.pos == 'verb'))
            .toList();
    final skip = _english['skip'] as List;
    final each = {...wanted.split(' ')}.where((word) => !skip.contains(word));
    final parted = _agedOf(_rightOf(_plainly(wanted.split(' '), hasArticle)));
    if (wanted.isNotEmpty &&
        !RegExp('^ *to ', caseSensitive: false).hasMatch(english)) {
      if (_compared(parted, 0) case (final size, final entry)
          when size == parted.length) {
        return [entry, ...found];
      }
    }
    // "To the city" and "to me" have lost their "to", as "to go" does.
    if (RegExp('^ *to ', caseSensitive: false).hasMatch(english) &&
        (found.firstOrNull?.pos == 'name' ||
            (_english['beforeThing'] as List).contains(parted[0]) ||
            (_english['pointers'] as List).contains(parted[0]) ||
            ((_english['split'] as Map)['it'] as List).contains(parted[0]) ||
            parted.length > 1 && _count(parted[0]) > 1)) {
      parted.insert(0, 'to');
    }
    // "Mine" is مېنىڭكى before كان, but "the mine" is a thing.
    final mine = _english['mine'] as Map;
    if (parted.length == 1 &&
        wanted != 'his' &&
        (mine['words'] as Map).containsKey(wanted) &&
        !RegExp('^ *(an?|the|to) ', caseSensitive: false).hasMatch(english)) {
      final lemma = '${(mine['words'] as Map)[wanted]}${mine['ending']}';
      return [
        _inWords(lemma, wanted, 'pronoun'),
        ...found.where((entry) => entry.lemma != lemma),
      ];
    }
    // "Disagree" is قوشۇلماسلىق, not to agree.
    if (((_english['opposite'] as Map)['verbs'] as Map)[parted[0]]
        case final String agree when parted.length == 1) {
      final plain = _searchPhrase('to $agree', agree).first;
      return [
        _inWords(conjugate(plain.stem, ['negative', 'verbal-noun']).first,
            'to ${parted[0]}', 'verb', plain.stem),
        ...found,
      ];
    }
    // "One of them" is ئۇلارنىڭ بىرى before the pronouns that also mean it.
    if (_partAt(parted, 0)?.$1 == parted.length - 1) {
      if (_ended(parted, 0) case (final size, final entries, _, _)
          when size == parted.length) {
        return [
          ...entries.nonNulls,
          ...found.where((entry) => entry.lemma != entries[0]!.lemma),
        ];
      }
    }
    // "At home" is ئۆيدە before the entries that only mention it.
    if (parted.length == 1 ||
        _isExact(wanted) && parted[0] != 'to' && found.isNotEmpty) {
      return found;
    }
    if (_hasThing(parted, 0) ?? _isThing(parted, 0)
        case (final size, final entry) when size == parted.length) {
      return [entry, ...found];
    }
    if (_ended(parted, 0) case (final size, final entries, _, _)
        when size == parted.length &&
            !entries.contains(null) &&
            (found.isEmpty || parted[0] == 'to' || !_isKnown(wanted))) {
      return [...entries.nonNulls, ...found];
    }
    if (found.isNotEmpty) return found;
    final counted = _searchCounted(wanted);
    if (counted != null) {
      final these =
          RegExp('^ *(these|those) ', caseSensitive: false).firstMatch(english);
      return [_pointed(counted, these?[1]!.toLowerCase())];
    }
    // "I know her" is not only "I know".
    final isMore = (_english['notWhole'] as List).cast<String>().any(
        (opening) =>
            wanted.startsWith('$opening ') &&
            _isObjectOnly(parted, opening.split(' ').length));
    // "I have written it" is no "have something written".
    final isHaving = [for (var i = 0; i < parted.length; i++) i]
        .any((i) => _isActedOn(parted, i) == 'had');
    final isOneThing = words.length == 2 &&
        (_english['pointers'] as List).contains(words[0]) &&
        _nounAt(words, 1, true) != null;
    final loosely = isMore || isUndone || isOrder || isSaidSo || isOneThing
        ? const <Entry>[]
        : _searchLoosely(wanted)
            .where((entry) =>
                (!isHaving || !entry.meanings.any(_isHaving)) &&
                !_isVerbTheThing(wanted.split(' '), entry))
            .toList();
    if (loosely.isNotEmpty || each.length > 40) {
      // "She burst into tears" is one verb.
      final told = _english['told'] as Map;
      final verb = [for (var i = 1; i < parted.length; i++) i].firstWhere(
          (i) => !(told['between'] as List).contains(parted[i]),
          orElse: () => -1);
      final saying = loosely.firstOrNull?.pos == 'verb' &&
              (told['persons'] as Map).containsKey(parted[0]) &&
              verb > 0
          ? _told(loosely[0], parted, verb, parted.length - verb, -1, false)
          : null;
      return saying == null ? loosely : [saying.$1, ...loosely];
    }
    final answers = <Entry>[];
    final parts = _partsKnown(_rejoined(_toldToDo(parted, english)),
        article: RegExp('^ *(an?|the|to) ', caseSensitive: false)
            .firstMatch(english)?[1]
            ?.toLowerCase());
    if (parts.length > 1 && _isWish(wanted.split(' '))) {
      final wish = _english['wish'] as Map;
      return [
        _inWords(wish['word'] as String, wish['meaning'] as String, 'adverb'),
        for (final part
            in parts.skip(parts[0]?.lemma == wish['if'] ? 1 : 0).nonNulls)
          Entry(
              pos: part.pos,
              lemma: part.lemma,
              latin: part.latin,
              ipa: part.ipa,
              stem: part.stem,
              meanings: [
                for (final one in part.meanings)
                  one.startsWith('if ') ? one.substring(3) : one
              ],
              uncertain: part.uncertain),
      ];
    }
    _almostDid(parts, wanted.split(' '));
    _neverDid(parts, wanted.split(' '));
    _keepTyped(parts, wanted.split(' '));
    _saidToBe(parts, wanted.split(' '));
    _thoughtOfMe(parts, wanted.split(' '));
    _seenDoing(parts);
    _whatFor(parts);
    _besides(parts, wanted);
    _inTime(parts, wanted);
    // "Give me two of these" is بۇلارنىڭ ئىككىسىنى.
    if (parts.length > 1 &&
        parts.any((part) => part?.stem == 'بەر') &&
        RegExp(r'^(بۇلارنىڭ|ئۇلارنىڭ) .*ى$')
            .hasMatch(parts.last?.lemma ?? '')) {
      final some = parts.last!;
      parts.last =
          _inWords('${some.lemma}نى', some.meanings[0], 'pronoun', some.stem);
    }
    // "How long have you lived here" asks since when.
    if (RegExp(r'^how long (have|has) ').hasMatch(wanted) &&
        parts.firstOrNull?.lemma == 'قانچە ئۇزۇن') {
      parts[0] = _inWords('قاچاندىن بېرى', 'how long, since when', 'adverb');
    }
    _eachOther(parts, wanted.split(' '));
    _whichFrom(parts, wanted.split(' '));
    _notOnly(parts, wanted);
    _differing(parts, wanted);
    // "I remember seeing him" is about what I did: ئۇنى كۆرگەنلىكىمنى.
    if (RegExp(
            r'^(i|he|she|we|they) (remember|remembers|remembered) ([a-z]+ing|that \1) ')
        .hasMatch(wanted)) {
      for (final (i, part) in parts.indexed.toList()) {
        if (part == null || part.pos != 'verb') continue;
        final own = RegExp(r'^(مېنىڭ|ئۇنىڭ|بىزنىڭ|ئۇلارنىڭ) (.*نى)$')
            .firstMatch(part.lemma);
        if (own != null) {
          parts[i] = _inWords(own[2]!, part.meanings[0], 'verb', part.stem);
        }
      }
    }
    _wayTo(parts, wanted.split(' '));
    _inTongue(parts, wanted.split(' '));
    // An unknown word or two is left out, but most of the sentence must be known.
    if (parts.nonNulls.length * 2 <= parts.length) return [];
    for (final answer in parts.nonNulls) {
      if (!answers.any((a) => a.pos == answer.pos && a.lemma == answer.lemma)) {
        answers.add(answer);
      }
    }
    return answers;
  }

  /// Whether some entry means just this English word or phrase, in some form.
  bool _isKnown(String phrase) =>
      _makes.hasMatch(phrase) ||
      _formsOf(phrase).any((form) =>
          (_english['first'] as Map).containsKey(form) ||
          _allParts.contains(form) ||
          _pairParts.contains(form));

  /// Verbs whose "at" is where they go: "she smiled at him".
  static final _smiles = RegExp(r'^(smil(e|es|ed|ing)|bark(s|ed|ing)?)$');

  /// "I almost fell" is چۈشكىلى تاس قالدىم, "almost always" دائىم دېگۈدەك and "I have
  /// almost finished" ئاساسەن تۈگەتتىم.
  void _almostDid(List<Entry?> parts, List<String> words) {
    final at = words.indexWhere(const ['almost', 'nearly'].contains);
    if (at < 0 || at + 1 >= words.length) return;
    for (var i = 0; i + 1 < parts.length; i++) {
      final next = parts[i + 1];
      if (parts[i]?.pos != 'adverb' ||
          parts[i]!.stem != 'تاس' ||
          next == null) {
        continue;
      }
      Entry almost(String stem) => _inWords(stem, words[at], 'adverb', stem);
      if (next.pos != 'verb' && next.pos != 'adjective') {
        // "Almost all of the students": ئوقۇغۇچىلارنىڭ ھەممىسى دېگۈدەك.
        final isOwner = next.lemma.endsWith('نىڭ') &&
            i + 2 < parts.length &&
            parts[i + 2] != null;
        parts.insert(i + (isOwner ? 3 : 2), almost('دېگۈدەك'));
        parts.removeAt(i);
        return;
      }
      final persons = (_english['told'] as Map)['persons'] as Map;
      if (at > 0 &&
          next.pos == 'verb' &&
          _isPastForm(words[at + 1]) &&
          (persons.containsKey(words[at - 1]) ||
              !(_english['skip'] as List).contains(words[at - 1]))) {
        final doing =
            conjugate(next.stem, ['converb', 'in-order-to']).firstOrNull;
        final person = persons[words[at - 1]] as String? ?? '3';
        final failed = conjugate('تاس قال', ['past', person]).firstOrNull;
        if (doing == null || failed == null) return;
        parts.replaceRange(i, i + 2, [
          _inWords('$doing $failed', next.meanings[0], 'verb', next.stem),
        ]);
        return;
      }
      parts[i] = almost('ئاساسەن');
      return;
    }
  }

  /// What was read as another word is said as it was typed: "he is standing", not "he is
  /// staying".
  void _keepTyped(List<Entry?> parts, List<String> words) {
    for (final (typed, read) in const [
      ('standing', 'staying'),
      ('left', 'went away')
    ]) {
      if (!words.contains(typed) || words.contains(read.split(' ')[0])) {
        continue;
      }
      for (final (i, part) in parts.indexed) {
        if (part?.pos != 'verb' ||
            !part!.meanings.any((meaning) => meaning.contains(read))) {
          continue;
        }
        parts[i] = Entry(
            pos: part.pos,
            lemma: part.lemma,
            latin: part.latin,
            ipa: part.ipa,
            stem: part.stem,
            meanings: [
              for (final meaning in part.meanings)
                meaning.replaceFirst(read, typed)
            ],
            uncertain: part.uncertain);
      }
    }
  }

  /// "I have never seen the sea" is كۆرۈپ باقمىغانمەن, and "have you ever eaten it" يەپ
  /// باققانمۇسىز.
  void _neverDid(List<Entry?> parts, List<String> words) {
    final isAsked =
        const ['have', 'has'].contains(words[0]) && words.contains('ever');
    var never = -1;
    for (var i = 2; i < words.length && never < 0; i++) {
      if (words[i] == 'never' &&
              const ['have', 'has', 've'].contains(words[i - 1]) ||
          words[i] == 'ever' &&
              words[i - 1] == 't' &&
              const ['haven', 'hasn'].contains(words[i - 2])) {
        never = i;
      }
    }
    final verbs = [
      for (final (i, part) in parts.indexed)
        if (part?.pos == 'verb') i
    ];
    if (!isAsked && never < 0 || verbs.length != 1) return;
    final verb = parts[verbs.single]!;
    final doing = conjugate(verb.stem, ['converb', 'and-then']).firstOrNull;
    if (doing == null) return;
    final from = isAsked ? 1 : never - (words[never] == 'ever' ? 3 : 2);
    final who = from < 0 || from >= words.length ? '' : words[from];
    final person = const {'i': 'مەن', 'you': 'سىز', 'we': 'مىز'}[who] ?? '';
    parts[verbs.single] = _inWords(
        '$doing ${isAsked ? 'باققانمۇ' : 'باقمىغان'}$person',
        verb.meanings[0],
        'verb',
        verb.stem);
    final adverb = parts.indexWhere((part) => part?.stem == 'ھەرگىز');
    if (adverb >= 0) parts.removeAt(adverb);
  }

  static final _thinks =
      RegExp(r'^(think|thinks|thought|believes?|believed|hopes?|hoped)$');

  /// "Everything he said", "the food my mother cooks" and "the best film I have ever seen"
  /// say of a thing what "that" would open.
  void _describing(List<String> all) {
    bool isWho(String? word) =>
        const ['i', 'you', 'he', 'she', 'we', 'they'].contains(word);
    String? wordAt(int at) => at >= 0 && at < all.length ? all[at] : null;
    final skip = _english['skip'] as List;
    final beforeThing = _english['beforeThing'] as List;
    final being = _english['being'] as List;
    // "Someone you know" is a person that you know, and "what is it used for" asks
    // نېمىگە.
    for (var i = 1; i + 2 < all.length; i++) {
      if (const ['someone', 'somebody'].contains(all[i]) &&
          isWho(all[i + 1]) &&
          !const ['met', 'meet'].contains(all[i - 1])) {
        all.replaceRange(i, i + 1, ['the', 'person']);
      }
    }
    if (all.length > 4 &&
        all.length < 7 &&
        all[0] == 'what' &&
        const ['is', 'are'].contains(all[1]) &&
        all[all.length - 2] == 'used' &&
        all.last == 'for') {
      all.replaceRange(0, all.length, [
        if (all.length == 5 &&
            const ['this', 'that', 'these', 'those'].contains(all[2]))
          all[1] == 'is' ? 'it' : 'they'
        else
          ...all.sublist(2, all.length - 2),
        all[1],
        'used',
        'what_to=',
      ]);
    }
    if (all.length > 2 && all[0] == 'all' && isWho(all[1])) {
      all[0] = 'everything';
    }
    // A "the" that opened the whole has gone by now.
    bool isThe(int at) => at < 0 || all[at] == 'the';
    bool isThing(String? word) =>
        word != null && word.isNotEmpty && !skip.contains(word);
    bool isNoun(String word) =>
        isThing(word) &&
        !(_english['times'] as List).contains(word) &&
        (word.endsWith('=') ||
            _searchPhrase(word, word).firstOrNull?.pos == 'noun');
    for (var i = 0; i + 2 < all.length; i++) {
      // "The only friend" and "the first person" that somebody met.
      final isMet = isWho(all[i + 2]) || all[i + 2] == 'that';
      if (all[i] == 'only' &&
          isThe(i - 1) &&
          all[i + 1] == 'one' &&
          const ['who', 'that'].contains(all[i + 2])) {
        all[i + 1] = 'person';
      }
      if (all[i] == 'only' &&
          isThe(i - 1) &&
          !const ['one', 'ones', 'people'].contains(all[i + 1]) &&
          isThing(all[i + 1]) &&
          (i > 0 || isMet || all[i + 2] == 'who')) {
        all[i] = 'only=';
      }
      if (const ['first', 'last', 'only='].contains(all[i]) &&
          all[i + 1] == 'person' &&
          (isMet || all[i + 2] == 'who')) {
        all[i + 1] = 'person=';
      }
      // "The best film I have ever seen"
      if (all[i + 2] == 'ever' &&
          const ['have', 've', 'has', 'had'].contains(all[i + 1]) &&
          isWho(all[i]) &&
          all
              .take(i)
              .any(RegExp(r'^(best|worst|most|first|only=)$|est$').hasMatch)) {
        all.removeAt(i + 2);
      }
      // "The food my mother cooks"
      final does = wordAt(i + 3);
      if (isThe(i - 1) &&
          isNoun(all[i]) &&
          !const ['a', 'an', 'the'].contains(all[i + 1]) &&
          beforeThing.contains(all[i + 1]) &&
          isThing(wordAt(i + 2)) &&
          isThing(does) &&
          RegExp(r'[a-z]s$').hasMatch(does!) &&
          !being.contains(does) &&
          _searchPhrase('to $does', does).firstOrNull?.pos == 'verb') {
        all.insert(i + 1, 'that');
      }
      final after = all[i + 1] == 'that' ? i + 2 : i + 1;
      if (!isWho(wordAt(after)) || after + 1 >= all.length) continue;
      final next = all[after + 1];
      final isAny =
          const ['everything', 'something', 'anything'].contains(all[i]) &&
              !const ['t', 'not'].contains(wordAt(i - 1)) &&
              !being.contains(next) &&
              !const ['need', 'needs', 'have', 'has', 'had'].contains(next);
      if (isAny) all[i] += '=';
      // "I know" is no phrase in "the people I know".
      final at =
          const ['don', 'doesn', 'didn'].contains(next) ? after + 3 : after + 1;
      final isKnowing = const ['know', 'knows', 'knew'].contains(wordAt(at)) &&
          isNoun(all[i]) &&
          (isAny || isThe(i - 1) || isThe(i - 2) && isThing(wordAt(i - 1)));
      if (isKnowing) all[at] += '=';
      if ((isAny || isKnowing) && after == i + 1) all.insert(i + 1, 'that');
    }
  }

  /// "Try to sleep" tells somebody to: ئۇخلاشقا ئۇرۇنۇڭ. "Remember to come" is "don't
  /// forget to come", كېلىشنى ئۇنتۇماڭ.
  List<String> _toldToDo(List<String> words, String english) {
    if (RegExp('^ *to ', caseSensitive: false).hasMatch(english)) return words;
    final at = words[0] == 'please' ? 1 : 0;
    if (words.length > at + 2 &&
        words[at] == 'remember' &&
        words[at + 1] == 'to') {
      return ['do', 'not', 'forget', ...words.sublist(at + 1)];
    }
    // "Close the door because it is cold"
    final why = words.indexWhere(const ['because', 'if'].contains);
    if (at == 0 &&
        why > 1 &&
        why + 2 < words.length &&
        ((_english['plainly'] as Map)['orders'] as List).contains(words[0])) {
      return ['please', ...words];
    }
    // "Drink a lot of water" and "eat two apples"
    if (at == 0 &&
        words.length > 2 &&
        ((_english['plainly'] as Map)['orders'] as List).contains(words[0]) &&
        (_count(words[1]) > 0 ||
            const ['some', 'more', 'less'].contains(words[1]) ||
            words[1] == 'a' &&
                const ['lot', 'glass', 'cup', 'bottle', 'piece', 'little']
                    .contains(words[2]))) {
      return ['please', ...words];
    }
    if (at > 0 ||
        words.length < 2 ||
        !const ['start', 'stop', 'begin', 'try', 'forget', 'finish']
            .contains(words[0])) {
      return words;
    }
    final isMore = words[1] == 'to' && words.length > 2 ||
        _isDoing.hasMatch(words[1]) &&
            !const ['something', 'anything', 'everything', 'nothing']
                .contains(words[1]);
    return isMore ? ['please', ...words] : words;
  }

  static final _isDoing = RegExp(r'^[a-z]{2,}ing$');

  /// "Afraid of the dark" is قاراڭغۇلۇقتىن, and "I heard him singing" as "I heard him
  /// sing".
  void _sensing(List<String> all) {
    // "I have been ill since Monday" says that I am.
    final now = const {
      'i': 'am',
      'he': 'is',
      'she': 'is',
      'it': 'is',
      'you': 'are',
      'we': 'are',
      'they': 'are'
    }[all.firstOrNull];
    if (now != null &&
        all.length > 5 &&
        const ['have', 'has', 've'].contains(all[1]) &&
        all[2] == 'been' &&
        all[4] == 'since' &&
        all[3] != 'to' &&
        !all[3].endsWith('ing')) {
      all.replaceRange(1, 3, [now]);
    }
    // "It depends on the price" is باھاغا باغلىق.
    for (var i = 1; i + 2 < all.length; i++) {
      if (all[i - 1] == 'i' &&
          const ['agree', 'agreed'].contains(all[i]) &&
          all[i + 1] == 'with') {
        all.replaceRange(
            i, i + 2, [if (all[i] == 'agreed') 'did', 'agree=', 'to']);
      }
      if (const ['depends', 'depended'].contains(all[i]) &&
          all[i + 1] == 'on') {
        all.replaceRange(
            i, i + 2, [all[i] == 'depends' ? 'is' : 'was', 'connected=', 'to']);
      }
    }
    // "My sister is younger than me" is about a younger sister, and "my Uyghur is good"
    // about the language.
    for (var i = 0; i + 1 < all.length; i++) {
      if (all[i] == 'younger' &&
          const ['sister', 'brother', 'sisters', 'brothers']
              .contains(all[i + 1])) {
        all[i] = 'little';
      }
      if (const ['sister', 'brother'].contains(all[i]) &&
          const ['is', 'was', 's'].contains(all[i + 1]) &&
          i + 2 < all.length &&
          all[i + 2] == 'younger' &&
          !(i > 0 &&
              const ['little', 'younger', 'older', 'elder', 'big']
                  .contains(all[i - 1]))) {
        all.insert(i, 'little');
      }
      if (i > 0 &&
          ((_english['split'] as Map)['whose'] as List).contains(all[i - 1]) &&
          const ['uyghur', 'english', 'chinese', 'russian', 'turkish']
              .contains(all[i]) &&
          const ['is', 'was'].contains(all[i + 1])) {
        all[i] += '_tongue=';
      }
    }
    for (var i = 0; i < all.length; i++) {
      // "There is no water in the glass" is about one to drink from.
      if (i > 1 &&
          all[i] == 'glass' &&
          all[i - 1] == 'the' &&
          const ['in', 'into', 'from'].contains(all[i - 2])) {
        all[i] = 'glass=';
      }
      // "The difference between these words" is theirs.
      if (all[i] == 'difference' &&
          i + 1 < all.length &&
          i + 4 == all.length &&
          all[i + 1] == 'between' &&
          const ['these', 'those', 'the'].contains(all[i + 2])) {
        all[i + 1] = 'of';
      }
    }
    final until = [
      ...(_english['days'] as Map)['names'] as List,
      ...const [
        'morning',
        'noon',
        'evening',
        'night',
        'midnight',
        'today',
        'tomorrow'
      ]
    ];
    for (var i = 0; i < all.length; i++) {
      // "An hour late" is "late one hour", and "sick for a week" ill.
      if (all[i] == 'late' &&
          i > 2 &&
          RegExp(r'^(second|minute|hour|day|week|month|year)s?$')
              .hasMatch(all[i - 1]) &&
          const ['am', 'm', 'is', 's', 'are', 're', 'was', 'were', 'be', 'been']
              .contains(all[i - 3])) {
        all.replaceRange(i - 2, i + 1, [
          'late',
          const ['a', 'an'].contains(all[i - 2]) ? 'one' : all[i - 2],
          all[i - 1]
        ]);
      }
      if (all[i] == 'late' &&
          i > 1 &&
          const ['a', 'an'].contains(all[i - 2]) &&
          const ['minute', 'hour', 'day', 'week'].contains(all[i - 1])) {
        all[i - 2] = 'one';
      }
      if (all[i] == 'sick' &&
          i > 0 &&
          const ['been', 'am', 'm', 'are', 're'].contains(all[i - 1]) &&
          i + 1 < all.length &&
          const ['for', 'since'].contains(all[i + 1])) {
        all[i] = 'ill';
      }
      // "From morning to night" is ئەتىگەندىن كەچكىچە.
      if (all[i] == 'from' &&
          i + 3 < all.length &&
          all[i + 2] == 'to' &&
          until.contains(all[i + 1]) &&
          until.contains(all[i + 3])) {
        all[i + 2] = 'until';
        if (all[i + 1] == 'morning' && all[i + 3] == 'night') {
          all[i + 3] = 'evening';
        }
      }
    }
    for (var i = 1; i < all.length; i++) {
      if (all[i] == 'dark' &&
          all[i - 1] == 'the' &&
          i > 1 &&
          (i + 1 == all.length ||
              const ['and', 'or', 'but', 'with', 'when', 'because']
                  .contains(all[i + 1]))) {
        all[i] = 'darkness';
      }
      if (i + 1 >= all.length ||
          !const ['saw', 'see', 'heard', 'hear'].contains(all[i - 1]) ||
          !const ['me', 'you', 'him', 'us', 'them'].contains(all[i]) ||
          !_isDoing.hasMatch(all[i + 1])) {
        continue;
      }
      final plain = _formsOf(all[i + 1])
          .skip(1)
          .where((form) =>
              _searchPhrase('to $form', form).firstOrNull?.pos == 'verb')
          .firstOrNull;
      if (plain != null) all[i + 1] = plain;
    }
  }

  /// "The bill please" is "give me the bill", and "I feel tired" "I am tired".
  void _simplerWords(List<String> all) {
    final lists = _english['plainly'] as Map;
    bool isIn(String list, String word) => (lists[list] as List).contains(word);
    if (all.length > 1 && all.length < 5 && all.last == 'please') {
      final thing = all[all.length - 2];
      final isCounted = all.length > 2 &&
          _count(all[0]) > 0 &&
          !isIn('times', thing) &&
          _searchPhrase(thing, thing).firstOrNull?.pos == 'noun';
      if (isCounted ||
          isIn('served', thing) ||
          thing == 'check' && all.length == 2) {
        all.removeLast();
        if (thing == 'check') all[0] = 'bill';
        final isThe = const ['bill', 'menu'].contains(all[0]);
        all.insertAll(0, ['please', 'give', 'me', if (isThe) 'the']);
      }
    }
    // "How do you spell it" is how it is written.
    if (all.length > 3 && all[0] == 'how') {
      for (var i = 2; i < all.length; i++) {
        if (all[i] == 'spell') all[i] = 'write';
        if (const ['spelled', 'spelt'].contains(all[i])) all[i] = 'written';
      }
    }
    // "Do you have this in red"
    if (all.length == 6 &&
        all[1] == 'you' &&
        all[2] == 'have' &&
        isIn('ones', all[3]) &&
        all[4] == 'in' &&
        isIn('colours', all[5])) {
      all.replaceRange(3, 6, ['a', all[5], 'one']);
    }
    const who = ['i', 'you', 'he', 'she', 'it', 'we', 'they'];
    const being = ['am', 'm', 'is', 's', 'are', 're'];
    const doing = ['do', 'does', 'did'];
    String be(String who, bool isPast) => who == 'i'
        ? (isPast ? 'was' : 'am')
        : const ['he', 'she', 'it'].contains(who)
            ? (isPast ? 'was' : 'is')
            : (isPast ? 'were' : 'are');
    for (var i = 1; i + 1 < all.length; i++) {
      final isPast = all[i] == 'felt' || i > 1 && all[i - 2] == 'did';
      if (const ['feel', 'feels', 'felt'].contains(all[i]) &&
          isIn('states', all[i + 1]) &&
          !(isPast && all[i + 1] == 'better')) {
        if (i == 2 && doing.contains(all[0]) && who.contains(all[1])) {
          all.replaceRange(0, 3, [be(all[1], isPast), all[1]]);
        } else if (i > 2 &&
            all[i - 1] == 'not' &&
            doing.contains(all[i - 2]) &&
            who.contains(all[i - 3]) &&
            all[i + 1] != 'well') {
          all.replaceRange(i - 2, i + 1, [be(all[i - 3], isPast), 'not']);
        } else if (who.contains(all[i - 1])) {
          all[i] = be(all[i - 1], isPast);
        }
      }
      if (i + 1 < all.length &&
          all[i] == 'feeling' &&
          isIn('states', all[i + 1]) &&
          (being.contains(all[i - 1]) || i > 1 && being.contains(all[i - 2]))) {
        all.removeAt(i);
      }
      // "I am used to it" is "I got used to it", but "it is used to cut" is not.
      if (i + 2 < all.length &&
          all[i] == 'used' &&
          all[i + 1] == 'to' &&
          isIn('ones', all[i + 2])) {
        if (i + 3 < all.length &&
            all[i + 2] == 'the' &&
            const ['cold', 'heat'].contains(all[i + 3])) {
          all[i + 3] += '=';
        }
        if (being.contains(all[i - 1])) {
          all[i - 1] = 'got';
        } else if (i > 1 && all[i - 1] == 'not' && being.contains(all[i - 2])) {
          all.replaceRange(i - 2, i, ['did', 'not', 'get']);
        }
      }
      if (i + 1 >= all.length) break;
      // "I remember seeing him" is "I remember that I saw him".
      if (const ['remember', 'remembers', 'remembered'].contains(all[i]) &&
          who.contains(all[i - 1]) &&
          _isDoing.hasMatch(all[i + 1])) {
        final plain = _formsOf(all[i + 1])
            .skip(1)
            .where((form) =>
                _searchPhrase('to $form', form).firstOrNull?.pos == 'verb')
            .firstOrNull;
        if (plain != null) {
          all.replaceRange(i + 1, i + 2, ['that', all[i - 1], 'did', plain]);
        }
      }
      // "It is used to cut bread" and "used for cutting" say what for.
      if (all[i] == 'used' &&
          i + 2 < all.length &&
          const ['is', 'are', 'was', 'were', 's', 'be'].contains(all[i - 1]) &&
          !(i > 1 &&
              const ['i', 'you', 'he', 'she', 'we'].contains(all[i - 2]))) {
        bool isVerb(String form) =>
            _searchPhrase('to $form', form).firstOrNull?.pos == 'verb';
        final doing = all[i + 2];
        final plain = all[i + 1] == 'to'
            ? (!isIn('ones', doing) && isVerb(doing) ? doing : null)
            : all[i + 1] == 'for' && _isDoing.hasMatch(doing)
                ? _formsOf(doing).skip(1).where(isVerb).firstOrNull
                : null;
        if (plain != null) {
          all.replaceRange(i + 1, i + 3, ['in', 'order', 'to', plain]);
        }
      }
      if (all[i] == 'made' &&
          all[i + 1] == 'of' &&
          const ['is', 'are', 'was', 'were', 's'].contains(all[i - 1])) {
        all[i + 1] = 'from';
      }
      // "The man who left" went away.
      if (i + 2 == all.length && all[i + 1] == 'left' && all[i] == 'who') {
        all.replaceRange(i + 1, i + 2, ['went', 'away']);
      }
    }
  }

  /// "I have worked here since May" goes on, "I will have to go" is "I have to go", and
  /// "have you eaten yet" "have you eaten".
  void _stillSo(List<String> all) {
    bool isWho(String word) =>
        const ['i', 'you', 'he', 'she', 'it', 'we', 'they'].contains(word);
    bool isOne(String word) => const ['he', 'she', 'it'].contains(word);
    final still = _english['stillSo'] as Map;
    if (all.length > 2 &&
        const ['have', 'has', 'did', 'is', 'are'].contains(all[0]) &&
        isWho(all[1]) &&
        all.last == 'yet' &&
        !all.contains('not')) {
      all.removeLast();
    }
    for (var i = 1; i + 3 < all.length; i++) {
      if (!isWho(all[i - 1])) continue;
      if (all[i] == 'will' && all[i + 1] == 'have' && all[i + 2] == 'to') {
        all.replaceRange(i, i + 2, [isOne(all[i - 1]) ? 'has' : 'have']);
      }
    }
    if (all.length > 5 &&
        all[0] == 'how' &&
        all[1] == 'long' &&
        const ['have', 'has'].contains(all[2]) &&
        isWho(all[3])) {
      final who = all[3], plain = still[all[4]] as String?;
      if (plain != null) {
        all.replaceRange(2, 5, [isOne(who) ? 'does' : 'do', who, plain]);
      } else if (all[4] == 'been') {
        all.replaceRange(2, 5, [
          who,
          who == 'i'
              ? 'am'
              : isOne(who)
                  ? 'is'
                  : 'are'
        ]);
      }
      return;
    }
    if (all.length < 3 ||
        !isWho(all[0]) ||
        !const ['have', 'has', 've'].contains(all[1]) ||
        !still.containsKey(all[2])) {
      return;
    }
    final long = all.length - 3;
    final isLong =
        all.join(' ').endsWith(' for a long time') || all.indexOf('since') > 2;
    final isSpan = long > 2 &&
        all[long] == 'for' &&
        (const ['a', 'an'].contains(all[long + 1]) ||
            _count(all[long + 1]) > 0) &&
        (_english['spans'] as List).contains(all[long + 2]);
    if (!isLong && !isSpan) return;
    if (isSpan && !isLong) {
      all.replaceRange(long, long + 2,
          ['since', _count(all[long + 1]) > 0 ? all[long + 1] : 'one']);
    }
    final plain = still[all[2]] as String;
    all.replaceRange(1, 3, [isOne(all[0]) ? '${plain}s' : plain]);
  }

  static final _span = RegExp(r'^(minute|hour|day|week|month|year)$');
  static final _spans = RegExp(r'^(minute|hour|day|week|month|year)s$');

  /// "In an hour" is after one, but "I finished it in an hour" within one, and "by
  /// Friday" until then.
  void _timing(List<String> all) {
    bool isOne(String word) => const ['a', 'an', 'one'].contains(word);
    String at(int i) => i < all.length ? all[i] : '';
    final until = [
      ...(_english['days'] as Map)['names'] as List,
      ...const ['noon', 'evening', 'midnight', 'tomorrow', 'then']
    ];
    // "There are seven days in a week" and "twice in a day" say how many.
    final isMany = all.any(const [
      'are',
      'is',
      'there',
      'many',
      'much',
      'once',
      'twice',
      'times'
    ].contains);
    for (var i = 0; i + 1 < all.length; i++) {
      final isPast = !all.contains('will') &&
          all.take(i).any((word) => word == 'read' || _isPastForm(word));
      final after = isPast ? 'within' : 'after';
      if (const ['in', 'within', 'after'].contains(all[i]) &&
          isOne(all[i + 1]) &&
          _span.hasMatch(at(i + 2)) &&
          at(i + 3) != 'of' &&
          !(all[i] == 'in' && isMany)) {
        all[i + 1] = 'one';
        if (all[i] == 'in') all[i] = after;
      } else if (all[i] == 'in' &&
          all[i + 1] == 'half' &&
          isOne(at(i + 2)) &&
          _span.hasMatch(at(i + 3))) {
        all[i] = after;
      } else if (all[i] == 'in' &&
          isPast &&
          _count(all[i + 1]) > 1 &&
          _spans.hasMatch(at(i + 2))) {
        all[i] = 'within';
      } else if (const ['in', 'after', 'within', 'for'].contains(all[i]) &&
          all[i + 1] == 'a' &&
          at(i + 2) == 'few' &&
          _spans.hasMatch(at(i + 3))) {
        all.removeAt(i);
      } else if (isOne(all[i]) &&
          _span.hasMatch(all[i + 1]) &&
          const ['ago', 'later'].contains(at(i + 2))) {
        all[i] = 'one';
      } else if (all[i] == 'by' &&
          i + 2 == all.length &&
          until.contains(all[i + 1])) {
        all[i] = 'until';
      }
    }
  }

  /// "After a few days" is بىر نەچچە كۈندىن كېيىن, and "within half an hour" يېرىم سائەت
  /// ئىچىدە.
  void _inTime(List<Entry?> parts, String wanted) {
    final few = RegExp(
            r'^(.*?)\b(in|after|within|for) a few (?:minute|hour|day|week|month|year)s\b')
        .firstMatch(wanted);
    for (var i = 0; i + 1 < parts.length; i++) {
      final one = parts[i], two = parts[i + 1];
      if (one?.lemma == 'ئاخىرقى' && two?.lemma == 'يىلدىن بېرى') {
        parts.replaceRange(i, i + 2, [
          _inWords('بۇلتۇردىن بېرى', 'since last year', 'adverb', 'بۇلتۇر')
        ]);
        continue;
      }
      if (two?.pos != 'noun') continue;
      if (few != null && one?.lemma == 'بىر نەچچە') {
        final doing = few[2]!;
        final isWithin = doing == 'within' ||
            doing == 'in' &&
                !few[1]!.contains('will ') &&
                few[1]!
                    .split(' ')
                    .any((word) => word == 'read' || _isPastForm(word));
        final lemma = doing == 'for'
            ? two!.stem
            : isWithin
                ? '${two!.stem} ئىچىدە'
                : '${decline(two!.stem, const ['ablative']).firstOrNull} كېيىن';
        parts.replaceRange(i, i + 2, [
          _inWords('بىر نەچچە $lemma', '$doing a few ${two.meanings[0]}',
              'adverb', two.stem)
        ]);
      } else if (one?.lemma == 'ئىچ' &&
          RegExp(r'\b(within|in half) ').hasMatch(wanted)) {
        parts.replaceRange(i, i + 2, [
          _inWords('${two!.lemma} ئىچىدە', 'within ${two.meanings[0]}', 'noun',
              two.stem)
        ]);
      }
    }
  }

  /// "Both you and I" is "you and I", "I do not have money or time" "I have neither", and
  /// "he neither eats nor drinks" "he does not eat and does not drink".
  void _pairing(List<String> all) {
    bool isWho(String word) =>
        const ['i', 'you', 'he', 'she', 'we', 'they'].contains(word);
    bool isVerb(String form) =>
        _searchPhrase('to $form', form).firstOrNull?.pos == 'verb';
    if (all.length > 2 &&
        all[0] == 'both' &&
        isWho(all[1]) &&
        all[2] == 'and') {
      all.removeAt(0);
    }
    if (all.length > 2 && all[0] == 'we' && all[1] == 'both') all.removeAt(1);
    for (var i = 1; i + 1 < all.length; i++) {
      if (all[i - 1] == 'and' && all[i] == 'i' && all[i + 1] == 'know') {
        all[i + 1] = 'know=';
      }
    }
    if (all.isEmpty || !isWho(all[0])) return;
    final isNot = all.length > 2 &&
        const ['do', 'does', 'did'].contains(all[1]) &&
        all[2] == 'not';
    final or = all.lastIndexOf('or');
    if (isNot &&
        all[1] != 'did' &&
        or > 4 &&
        all[3] == 'have' &&
        or + 1 < all.length &&
        all.length < 10) {
      all[or] = 'nor=';
      all.replaceRange(1, 4, [
        const ['he', 'she'].contains(all[0]) ? 'has' : 'have',
        'neither',
      ]);
    } else if (isNot &&
        all.length == 6 &&
        or == 4 &&
        isVerb(all[3]) &&
        isVerb(all[5])) {
      all.replaceRange(4, 5, ['and', all[0], all[1], 'not']);
    } else if (all.length == 5 && all[1] == 'neither' && all[3] == 'nor=') {
      final one = _formsOf(all[2]).where(isVerb).lastOrNull;
      final two = _formsOf(all[4]).where(isVerb).lastOrNull;
      if (one == null || two == null) return;
      final help = one == all[2]
          ? 'do'
          : all[2].endsWith('s')
              ? 'does'
              : 'did';
      all.replaceRange(
          1, 5, [help, 'not', one, 'and', all[0], help, 'not', two]);
    }
  }

  /// "My father and I went" is ئاتام بىلەن مەن, "two and a half hours" ئىككى يېرىم
  /// سائەت, and "I have neither money nor time" نە پۇلۇم نە ۋاقتىم يوق.
  void _besides(List<Entry?> parts, String wanted) {
    final me = RegExp(r'^(?:both )?((?:[a-z]+ )?[a-z]+) and i(?: |$)')
        .firstMatch(wanted)?[1];
    final who =
        const {'you': 'سىز', 'he': 'ئۇ', 'she': 'ئۇ', 'they': 'ئۇلار'}[me];
    final isNoun = who == null &&
        RegExp(r'^(my|your|his|her|our|their|the) ').hasMatch(me ?? '') &&
        parts.firstOrNull?.pos == 'noun';
    final from = isNoun ? 1 : 0;
    final does = me == null
        ? -1
        : parts.indexWhere(
            (part) => RegExp(r'(ۇق|ۈق|مىز)$').hasMatch(part?.lemma ?? ''),
            from);
    if ((who != null || isNoun) && (does >= 0 || parts.length == from)) {
      if (does >= 0) {
        final did = parts[does]!;
        parts[does] = Entry(
            lemma: did.lemma,
            pos: did.pos,
            latin: did.latin,
            ipa: did.ipa,
            stem: did.stem,
            meanings: [
              for (final one in did.meanings)
                one.replaceFirst(RegExp('^I '), 'we ')
            ],
            uncertain: did.uncertain);
      }
      parts.replaceRange(0, from, [
        _inWords(
            '${who ?? parts[0]!.lemma} بىلەن مەن',
            '${who == null ? parts[0]!.meanings[0] : me} and I',
            'pronoun',
            who == null ? parts[0]!.stem : 'مەن')
      ]);
    }
    if (wanted.startsWith('we both ') && parts.isNotEmpty) {
      parts.insert(0, _inWords('ئىككىمىز', 'both of us', 'pronoun'));
    }
    for (var i = 0; i + 1 < parts.length; i++) {
      final many = parts[i];
      if (many?.pos != 'numeral' ||
          many!.lemma.contains(' ') ||
          parts[i + 1]?.lemma != 'بىر يېرىم') {
        continue;
      }
      final next = i + 2 < parts.length ? parts[i + 2] : null;
      final span = next?.pos == 'noun' ? next : null;
      parts.replaceRange(i, i + (span == null ? 2 : 3), [
        _inWords(
            [many.lemma, 'يېرىم', if (span != null) span.lemma].join(' '),
            [many.meanings[0], 'and a half', if (span != null) span.meanings[0]]
                .join(' '),
            'numeral')
      ]);
    }
    final owner = const {
      'i': 'my',
      'you': 'your-polite',
      'he': 'his-her-its-their',
      'she': 'his-her-its-their',
      'they': 'his-her-its-their',
      'we': 'our'
    }[wanted.split(' ').first];
    final said = parts.nonNulls.where((e) => e.lemma != 'نە').toList();
    if (owner == null ||
        said.length != 2 ||
        !RegExp(' (have|has|had) ').hasMatch(wanted) ||
        parts[0]?.lemma != 'نە' ||
        said.any((e) => e.pos != 'noun')) {
      return;
    }
    final first = said[0], last = said[1];
    final one = decline(first.stem, [owner]).firstOrNull;
    final two = decline(last.stem, [owner]).firstOrNull;
    if (one == null || two == null) return;
    final none = wanted.contains(' had ') ? 'يوق ئىدى' : 'يوق';
    parts.replaceRange(0, parts.length, [
      _inWords('نە $one', 'neither ${first.meanings[0]}', 'noun', first.stem),
      _inWords('نە $two $none', 'nor ${last.meanings[0]}', 'noun', last.stem),
    ]);
  }

  /// "In order to learn" is ئۆگىنىش ئۈچۈن, and "I know something you said" سىز دېگەن
  /// نەرسىنى.
  void _whatFor(List<Entry?> parts) {
    for (var i = 0; i + 1 < parts.length; i++) {
      final link = parts[i], does = parts[i + 1];
      if (link?.lemma != 'ئۈچۈن' ||
          link!.meanings.firstOrNull != 'in order to' ||
          does?.pos != 'verb' ||
          !RegExp(r'م[اە][قك]$').hasMatch(does!.lemma)) {
        continue;
      }
      final doing = conjugate(does.stem, const ['verbal-noun']).firstOrNull;
      if (doing == null) continue;
      parts.replaceRange(i, i + 2, [
        _inWords(
            '$doing ئۈچۈن', 'in order ${does.meanings[0]}', 'verb', does.stem)
      ]);
    }
    if (parts.length < 3) return;
    final said = parts[1], thing = parts[2];
    if (parts[0]?.lemma == 'مەن بىلىمەن' &&
        said?.pos == 'adjective' &&
        RegExp(r'[غقگك][اە]ن$').hasMatch(said!.lemma) &&
        thing?.lemma == 'نەرسە') {
      parts[2] = _inWords('نەرسىنى', thing!.meanings[0], 'noun', thing.stem);
    }
  }

  /// "Which door did he come from" is قايسى ئىشىكتىن, and "which city are you from" سىز
  /// قايسى شەھەردىن.
  void _whichFrom(List<Entry?> parts, List<String> words) {
    if (words.length < 5 ||
        !const ['which', 'what'].contains(words[0]) ||
        words.last != 'from') {
      return;
    }
    final thing = _searchPhrase(words[1], words[1]).firstOrNull;
    if (thing?.pos != 'noun') return;
    final from = decline(thing!.stem, const ['ablative']).firstOrNull;
    if (from == null) return;
    final at = parts.indexWhere((part) => part?.lemma == 'قەيەردىن');
    final who = const {
      'you': 'سىز',
      'he': 'ئۇ',
      'she': 'ئۇ',
      'it': 'ئۇ',
      'they': 'ئۇلار'
    }[words[3]];
    if (at >= 0) {
      parts[at] =
          _inWords('قايسى $from', 'which ${words[1]}', 'pronoun', thing.stem);
    } else if (words.length == 5 &&
        const ['is', 'are'].contains(words[2]) &&
        who != null) {
      parts.replaceRange(0, parts.length,
          [_inWords('$who قايسى $from', words.join(' '), 'noun', thing.stem)]);
    }
  }

  /// "He is not only rich but also kind" is باي بولۇپلا قالماستىن، بەلكى مېھرىبان.
  void _notOnly(List<Entry?> parts, String wanted) {
    if (!RegExp(r' not only .* but also ').hasMatch(' $wanted')) return;
    var at = -1;
    for (var i = 0; i + 1 < parts.length && at < 0; i++) {
      if (parts[i]?.lemma == 'ئەمەس' && parts[i + 1]?.lemma == 'پەقەت') at = i;
    }
    final but = parts.indexWhere((part) => part?.lemma == 'لېكىن');
    if (at < 0 || but < at + 3) return;
    final one = parts[but - 1];
    if (one == null || one.pos == 'verb') return;
    final also =
        but + 1 < parts.length && parts[but + 1]?.lemma == 'ھەم' ? 2 : 1;
    parts.replaceRange(but - 1, but + also, [
      _inWords('${one.lemma} بولۇپلا قالماستىن', 'not only ${one.meanings[0]}',
          one.pos, one.stem),
      _inWords('بەلكى', 'but also', 'conjunction', 'بەلكى'),
    ]);
    parts.removeRange(at, at + 2);
  }

  /// "The difference between a cat and a dog" is مۈشۈك بىلەن ئىتنىڭ پەرقى.
  void _differing(List<Entry?> parts, String wanted) {
    final at = parts.indexWhere((part) => part?.lemma == 'پەرق');
    if (at < 0 || !wanted.contains('difference between ')) return;
    final rest = parts.sublist(at + 1).nonNulls.toList();
    if (rest.isEmpty ||
        rest.length != parts.length - at - 1 ||
        rest.any((part) => part.pos == 'verb')) {
      return;
    }
    final last = rest.last;
    final difference =
        _inWords('پەرقى', parts[at]!.meanings[0], 'noun', 'پەرق');
    // "These two words"
    if (last.lemma.endsWith('نىڭ ئارىسىدا')) {
      parts.replaceRange(at, parts.length, [
        ...rest.take(rest.length - 1),
        _inWords(last.lemma.substring(0, last.lemma.length - 9),
            last.meanings[0], last.pos, last.stem),
        difference,
      ]);
    } else if (rest.length == 3 &&
        rest[0].lemma == 'ئارىسىدا' &&
        rest[1].pos == 'noun' &&
        last.pos == 'noun') {
      final whose = _withEnding(last, 'genitive');
      if (whose == null) return;
      parts.replaceRange(at, parts.length, [
        _inWords('${rest[1].lemma} بىلەن', rest[1].meanings[0], 'noun',
            rest[1].stem),
        _inWords(whose, last.meanings[0], 'noun', last.stem),
        difference,
      ]);
    }
  }

  /// "The way to the station" is بېكەتكە بارىدىغان يول.
  void _wayTo(List<Entry?> parts, List<String> words) {
    final way = words.indexOf('way');
    if (way < 0 || way + 1 >= words.length || words[way + 1] != 'to') return;
    for (var i = 0; i + 1 < parts.length; i++) {
      final place = parts[i + 1];
      if (parts[i]?.pos != 'noun' ||
          parts[i]!.stem != 'يول' ||
          place?.pos != 'noun' ||
          !RegExp(r'[غقگك][اە]$').hasMatch(place!.lemma)) {
        continue;
      }
      parts.removeAt(i + 1);
      // "Is this the way to the market" is بۇ بازارغا بارىدىغان يولمۇ.
      final road = parts[i]!;
      final opens = road.lemma.startsWith('بۇ ') ? 'بۇ ' : '';
      if (opens.isNotEmpty) {
        parts[i] = _inWords(
            road.lemma.substring(3), road.meanings[0], road.pos, road.stem);
      }
      parts.insert(
          i,
          _inWords('$opens${place.lemma} بارىدىغان', place.meanings[0],
              'adjective', 'بار'));
      return;
    }
  }

  /// "How do you say this in Uyghur" is بۇنى ئۇيغۇرچە قانداق دەيسىز.
  void _inTongue(List<Entry?> parts, List<String> words) {
    if (words.length < 3 || words[words.length - 2] != 'in') return;
    final said = words[words.length - 3], tongue = parts.lastOrNull;
    final what = const {'this': 'بۇنى', 'that': 'ئۇنى'}[said];
    if (what == null ||
        tongue == null ||
        !parts.any((part) => part?.pos == 'verb') ||
        !RegExp(r'چ(ە|ىنى)$| تىلىدا$').hasMatch(tongue.lemma)) {
      return;
    }
    parts.replaceRange(parts.length - 1, parts.length, [
      _inWords(what, said, 'pronoun', what),
      _inWords(tongue.lemma.replaceFirst(RegExp(r'ىنى$'), 'ە'),
          tongue.meanings[0], tongue.pos, tongue.stem),
    ]);
  }

  /// "We know each other" is بىر-بىرىمىزنى.
  void _eachOther(List<Entry?> parts, List<String> words) {
    final at = parts.indexWhere(
        (part) => const ['بىر-بىرى', 'بىر-بىرىگە'].contains(part?.lemma));
    final verb = parts.where((part) => part?.pos == 'verb').firstOrNull;
    if (at < 0 || verb == null || !words.contains('each')) return;
    final other = parts[at]!, isObject = other.lemma == 'بىر-بىرى';
    if (isObject && !_objectVerbs.contains(verb.stem)) return;
    final own =
        words[0] == 'we' || words.contains('we') && !words.contains('they')
            ? 'مىز'
            : '';
    parts[at] = _inWords('بىر-بىرى$own${isObject ? 'نى' : 'گە'}',
        other.meanings[0], other.pos, other.stem);
  }

  /// "I saw the children playing" is بالىلارنىڭ ئوينىغىنىنى, and "I helped my mother
  /// cook" ئانامغا پىشۇرۇشقا.
  void _seenDoing(List<Entry?> parts) {
    for (var i = 0; i + 2 < parts.length; i++) {
      final does = parts[i], who = parts[i + 1], doing = parts[i + 2];
      if (does?.pos != 'verb' ||
          who?.pos != 'noun' ||
          doing?.pos != 'verb' ||
          !RegExp(r'م[اە][قك]$').hasMatch(doing!.lemma)) {
        continue;
      }
      final isSeen = const ['كۆر', 'ئاڭلا'].contains(does!.stem) &&
          who!.lemma.endsWith('نى');
      final isHelped = const ['ياردەم بەر', 'ياردەم قىل'].contains(does.stem) &&
          RegExp(r'[غقگك][اە]$').hasMatch(who!.lemma);
      if (!isSeen && !isHelped) continue;
      final lemma = conjugate(
              doing.stem,
              isSeen
                  ? const [
                      'participle',
                      'past',
                      'his-her-its-their',
                      'accusative'
                    ]
                  : const ['verbal-noun', 'dative'])
          .firstOrNull;
      if (lemma == null) continue;
      parts[i + 2] = _inWords(lemma, doing.meanings[0], 'verb', doing.stem);
      if (isSeen) {
        parts[i + 1] = _inWords(
            '${who.lemma.substring(0, who.lemma.length - 2)}نىڭ',
            who.meanings[0],
            who.pos,
            who.stem);
      }
    }
  }

  /// "He thinks I will come" is مېنى كېلىدۇ دەپ: with كېلىمەن it would be himself.
  void _thoughtOfMe(List<Entry?> parts, List<String> words) {
    final thinks = words.indexWhere(_thinks.hasMatch);
    final who = words.indexWhere(const ['i', 'we'].contains);
    final thoughts =
        ((_english['told'] as Map)['reported'] as Map)['thoughts'] as List;
    final told = parts.indexWhere((part) => thoughts.contains(part?.stem));
    if (thinks < 1 || who < thinks || told < 0) return;
    final at = parts.indexWhere(
        (part) => part?.pos == 'verb' && part!.lemma.endsWith(' دەپ'),
        told + 1);
    if (at < 0) return;
    final verb = parts[at]!;
    final lemma = verb.lemma
        .replaceFirstMapped(
            RegExp(r'([دت])(ىم|[ۇۈ]ق) دەپ$'), (match) => '${match[1]}ى دەپ')
        .replaceFirstMapped(
            RegExp(r'(ى|ي)(مەن|مىز) دەپ$'), (match) => '${match[1]}دۇ دەپ')
        .replaceFirst(RegExp(r'ان(مەن|مىز) دەپ$'), 'ان دەپ');
    final isMine = lemma.startsWith('قورسىقىم ');
    if (lemma == verb.lemma && !isMine) return;
    parts[at] = _inWords(
        isMine ? lemma.replaceFirst('قورسىقىم ', 'مېنىڭ قورسىقىمنى ') : lemma,
        verb.meanings[0],
        'verb',
        verb.stem);
    if (isMine) return;
    final whom = words[who] == 'i' ? 'me' : 'us';
    final pronoun =
        ((_english['objects'] as Map)['pronouns'] as Map)[whom] as String;
    parts.insert(told + 1, _inWords(pronoun, whom, 'pronoun', pronoun));
  }

  /// "Make laugh" in one word.
  static final _makes = RegExp(r'^(?:to )?make_([a-z]+)$');

  /// "He came and sat down" becomes "he came and he sat down", and "I have a brother
  /// and a sister" "… and I have a sister". After a noun, as in "my father came and sat
  /// down", an "=" stands for it. "Don't come and go" is "don't come and don't go".
  void _carrySubject(List<String> all) {
    if (all.length < 4 || all.indexOf('and', 2) < 0) return;
    final told = _english['told'] as Map, persons = told['persons'] as Map;
    final joinedNot = told['joinedNot'] as List;
    final sameInPast = told['sameInPast'] as List;
    final skip = _english['skip'] as List, helpers = _english['helpers'] as Map;
    final being = _english['being'] as List;
    final irregular = _english['irregular'] as Map;
    final isPerson = persons.containsKey(all[0]);
    final isOrder = [4, 3, 2, 1].any((n) {
      if (n >= all.length || persons.containsKey(all[n])) return false;
      final opening = all.sublist(0, n).join(' ');
      return (_english['commands'] as Map).containsKey(opening) ||
          all[0] == 'let' && helpers.containsKey(opening);
    });
    final isAsked = !isPerson &&
        !isOrder &&
        (told['asking'] as Map).containsKey(all[0]) &&
        !being.contains(all[0]) &&
        persons.containsKey(all[1]);
    final whose =
        ((_english['split'] as Map)['whose'] as List).contains(all[0]) ? 1 : 0;
    final noun = isPerson || isAsked || isOrder || skip.contains(all[whose])
        ? null
        : _nounAt(all, whose, false);
    if (!isPerson && !isAsked && !isOrder && noun == null) return;
    final who = isPerson
        ? [all[0]]
        : isAsked
            ? all.sublist(0, all.length > 2 && all[2] == 'not' ? 3 : 2)
            : isOrder
                ? const <String>[]
                : ['='];
    final start = noun != null ? whose + noun.$2 : who.length;
    if (start >= all.length) return;
    bool isVerb(String word) =>
        _searchPhrase('to $word', word).firstOrNull?.pos == 'verb';
    bool isPast(String word) => irregular.containsKey(word)
        ? irregular[word] != word && isVerb(irregular[word] as String)
        : word.endsWith('ed') && _formsOf(word).skip(1).any(isVerb);
    bool isDone(String word) =>
        _wasDone(word) &&
        _searchPhrase(word, word).firstOrNull?.pos != 'adjective';
    // "It was written and sent" is "… and it was sent", but "he was old and died" "…
    // and he died".
    final isPassive = being.contains(all[start]);
    // "He is a doctor and works here" is "… and he works here".
    final second = all.indexOf('and');
    if (all[start] == 'is' &&
        second > start + 1 &&
        second + 2 < all.length &&
        all.lastIndexOf('and') == second &&
        RegExp(r'[^s]s$').hasMatch(all[second + 1]) &&
        !skip.contains(all[second + 1]) &&
        (skip.contains(all[second + 2]) ||
            ((_english['somewhere'] as Map)['words'] as List)
                .contains(all[second + 2]) ||
            const ['hard', 'well'].contains(all[second + 2])) &&
        _formsOf(all[second + 1]).skip(1).any(isVerb)) {
      all.insert(second + 1, isPerson ? all[0] : 'he');
      return;
    }
    final isJoined = isPassive &&
        start + 3 < all.length &&
        all[start + 2] == 'and' &&
        isDone(all[start + 3]);
    final isOver = isJoined && !isDone(all[start + 1]);
    if (isPassive &&
        (!isJoined ||
            isOver &&
                !((all[start] == 'was' || all[start] == 'were') &&
                    isPast(all[start + 3])))) {
      return;
    }
    final size = isOver
        ? 0
        : isPassive
            ? 1
            : (_english['wishes'] as List).contains(all[start]) &&
                    start + 1 < all.length &&
                    all[start + 1] == 'to'
                ? 2
                : [4, 3, 2, 1].firstWhere(
                    (n) =>
                        start + n < all.length &&
                        helpers.containsKey(
                            all.sublist(start, start + n).join(' ')),
                    orElse: () =>
                        const ['will', 'll', 'would', 'd'].contains(all[start])
                            ? 1
                            : 0);
    final opening = [...who, ...all.sublist(start, start + size)];
    final isHelped = size > 0 || isAsked;
    final verb = all[start];
    final owns = !isHelped && const ['have', 'has', 'had'].contains(verb);
    for (var i = start + size + 1; i + 1 < all.length; i++) {
      final next = all[i + 1];
      if (joinedNot.contains(all[i]) ||
          persons.containsKey(next) && all[i] == 'and') {
        return;
      }
      if (all[i] != 'and') continue;
      final isOwned = owns &&
          _hasThing([...who, ...all.sublist(start, i)], 0)?.$1 ==
              who.length + i - start &&
          _hasThing([...who, verb, ...all.sublist(i + 1)], 0) != null;
      // "He did not eat and went to bed" did go, and "she sat down and read a book" did
      // read.
      final isGone = !isPassive &&
          (opening.contains('did') || opening.contains('didn')) &&
          !skip.contains(next) &&
          isPast(next);
      final after = all.elementAtOrNull(i + 2);
      final isRead = !isPassive &&
          !isHelped &&
          isPast(verb) &&
          sameInPast.contains(next) &&
          !isPast(next) &&
          ((_english['beforeThing'] as List).contains(after) ||
              ((_english['objects'] as Map)['pronouns'] as Map)
                  .containsKey(after));
      if (!isOwned && !isGone && !isRead) {
        if (skip.contains(next)) return;
        // "I will eat and sleep" and "I ate and slept", but "I will eat bread and
        // fish" and "the school bag and book".
        final last = all[i - 1];
        final goesOn = isPassive ||
            (isHelped ||
                    !(isPast(verb) || sameInPast.contains(verb) && isPast(next))
                ? i == start + size + 1 &&
                        isVerb(last) &&
                        isVerb(next) &&
                        (noun == null ||
                            isHelped ||
                            last.endsWith('s') && next.endsWith('s')) ||
                    isHelped &&
                        _searchPhrase(next, next).firstOrNull?.pos == 'verb'
                : isPast(next));
        // "I bought bread and milk and went home"
        if (!goesOn && !isPassive && !isHelped && isPast(verb)) continue;
        if (!goesOn) return;
      }
      final carried = isOwned
          ? [...who, verb]
          : isGone
              ? who
              : isRead
                  ? [...who, 'did']
                  : opening;
      all.insertAll(i + 1, carried);
      i += carried.length;
    }
  }

  /// "Throw it away" as "throw away it", and "turn the light off" as "turn off the
  /// light", if the dictionary has that verb.
  List<String> _rejoined(List<String> words) {
    final split = _english['split'] as Map;
    final it = split['it'] as List, anywhere = split['anywhere'] as List;
    final last = split['last'] as List, skip = _english['skip'] as List;
    final beforeThing = _english['beforeThing'] as List;
    final all = [...words];
    // "Are you going to come" is "will you come", but "are you going to the city" asks
    // where.
    final persons = (_english['told'] as Map)['persons'] as Map;
    for (var i = 0; i < 2 && i + 4 < all.length; i++) {
      if (const ['am', 'is', 'are'].contains(all[i]) &&
          persons.containsKey(all[i + 1]) &&
          all[i + 2] == 'going' &&
          all[i + 3] == 'to') {
        if (!skip.contains(all[i + 4]) &&
            _searchPhrase('to ${all[i + 4]}', all[i + 4]).firstOrNull?.pos ==
                'verb') {
          all.replaceRange(i, i + 4, ['will', all[i + 1]]);
        }
        break;
      }
    }
    _carrySubject(all);
    // "I stay home" is "I stay at home".
    final staying = (_english['told'] as Map)['staying'] as List;
    for (var i = 1; i < all.length; i++) {
      if (all[i] == 'home' && staying.contains(all[i - 1])) {
        all.insert(i, 'at');
        break;
      }
    }
    // "This tastes good" has a verb, but "this bus" is a thing.
    if (all.length > 1 &&
        const ['this', 'that'].contains(all[0]) &&
        all[1].endsWith('s') &&
        !skip.contains(all[1]) &&
        !(_english['being'] as List).contains(all[1]) &&
        !const ['has', 'does'].contains(all[1]) &&
        _formsOf(all[1]).skip(1).any((form) =>
            _searchPhrase('to $form', form).firstOrNull?.pos == 'verb') &&
        !(all.length > 2 && _isPastForm(all[2]))) {
      all.replaceRange(0, 1, ['${all[0]}=', '=']);
    }
    // "She smiled at him" is ئۇنىڭغا.
    for (var i = 0; i + 2 < all.length; i++) {
      if (_smiles.hasMatch(all[i]) && all[i + 1] == 'at') all[i + 1] = 'to';
    }
    // "Turn right at the corner" is بۇلۇڭدىن, "pay by card" كارت بىلەن, "take this
    // medicine" is to drink it, "where can I buy a ticket" قەيەردىن and "I have been ill
    // for three days" ئۈچ كۈندىن بېرى.
    for (var i = 0; i + 2 < all.length; i++) {
      final drinks = const {
        'take': 'drink',
        'takes': 'drinks',
        'took': 'drank',
        'taking': 'drinking'
      }[all[i]];
      if (all[i].startsWith('turn') &&
          const ['left', 'right'].contains(all[i + 1]) &&
          all[i + 2] == 'at' &&
          i + 3 < all.length) {
        all[i + 2] = 'from';
      } else if (RegExp(r'^(pay(s|ing)?|paid)$').hasMatch(all[i]) &&
          all[all.length - 2] == 'by' &&
          const ['card', 'check', 'cheque'].contains(all.last)) {
        all[all.length - 2] = 'with';
      } else if (drinks != null &&
          (const ['this', 'that', 'these', 'those'].contains(all[i + 1]) ||
              (split['whose'] as List).contains(all[i + 1])) &&
          const ['medicine', 'medicines', 'pill', 'pills']
              .contains(all[i + 2]) &&
          (i + 3 >= all.length || all[i + 3] != 'to')) {
        all[i] = drinks;
      }
    }
    _stillSo(all);
    // "I have lived here for two years" goes on: ئىككى يىلدىن بېرى ياشايمەن.
    final long = all.length - 3;
    if (long > 2 &&
        const ['have', 'has', 've'].contains(all[1]) &&
        const ['been', 'lived', 'known'].contains(all[2]) &&
        all[3] != 'to' &&
        all[long] == 'for' &&
        _count(all[long + 1]) > 0 &&
        (_english['spans'] as List).contains(all[long + 2])) {
      all[long] = 'since';
      final plain = const {'lived': 'live', 'known': 'know'}[all[2]];
      if (plain != null) {
        all.replaceRange(1, 3, [all[1] == 'has' ? '${plain}s' : plain]);
      } else if (!all[3].endsWith('ing')) {
        // "We have been friends" is "we are friends", but "I have been waiting"
        // stays.
        all.replaceRange(1, 3, [
          all[0] == 'i'
              ? 'am'
              : all[1] == 'has'
                  ? 'is'
                  : 'are'
        ]);
      }
    }
    // "Better than that one" counts nothing.
    for (var i = 0; i + 2 < all.length; i++) {
      if (all[i] == 'than' &&
          const ['this', 'that'].contains(all[i + 1]) &&
          all[i + 2] == 'one') {
        all.removeAt(i + 2);
      }
    }
    if (all.join(' ') == 'where does it hurt') {
      all.replaceRange(0, 4, ['where_does_it_hurt=']);
    }
    if (all.length > 3 &&
        all[0] == 'where' &&
        const ['can', 'could', 'do', 'did', 'does'].contains(all[1]) &&
        ((_english['told'] as Map)['persons'] as Map).containsKey(all[2]) &&
        all[3] == 'buy' &&
        !all.contains('from')) {
      all.add('from');
    }
    // "Uyghur is difficult" is about the language, "at seven every morning" is "every
    // morning at seven", "he failed the exam" ئىمتىھاندىن ئۆتمىدى.
    if (all.length > 2 &&
        all[0] == 'uyghur' &&
        const ['is', 'was'].contains(all[1])) {
      all[0] = 'uyghur_language=';
    }
    for (var i = 0; i + 2 < all.length; i++) {
      if (i + 3 < all.length &&
          all[i] == 'at' &&
          _count(all[i + 1]) > 0 &&
          all[i + 2] == 'every' &&
          ((_english['spans'] as List).contains(all[i + 3]) ||
              const ['morning', 'evening'].contains(all[i + 3]))) {
        all.replaceRange(i, i + 4, ['every', all[i + 3], 'at', all[i + 1]]);
        continue;
      }
      final helper =
          const {'fail': 'do', 'fails': 'does', 'failed': 'did'}[all[i]];
      if (helper == null || i == 0) continue;
      final isGiven =
          all[i + 1] == 'the' || (split['whose'] as List).contains(all[i + 1]);
      if (const ['exam', 'test'].contains(all[isGiven ? i + 2 : i + 1]) &&
          ((_english['told'] as Map)['persons'] as Map)
              .containsKey(all[i - 1])) {
        all.replaceRange(i, i + 1, [helper, 'not', 'pass']);
      }
    }
    // "I am in a hurry" is ئالدىراۋاتىمەن, and "he is almost ready" "almost he is ready".
    const isNow = ['am', 'is', 'are', 'was', 'were'];
    for (var i = 0; i + 3 < all.length; i++) {
      if (!isNow.contains(all[i])) continue;
      for (var j = i + 1; j < i + 3 && j + 2 < all.length; j++) {
        if (all[j] == 'in' && all[j + 1] == 'a' && all[j + 2] == 'hurry') {
          all.replaceRange(j, j + 3, ['hurrying']);
        }
      }
    }
    if (all.length == 4 &&
        all[0] != 'it' &&
        ((_english['told'] as Map)['persons'] as Map).containsKey(all[0]) &&
        const ['am', 'is', 'are'].contains(all[1]) &&
        const ['almost', 'nearly'].contains(all[2]) &&
        _searchPhrase(all[3], all[3]).firstOrNull?.pos == 'adjective') {
      all.insert(0, all.removeAt(2));
    }
    // "This helps me" has a verb, for it does something to me.
    if (all.length > 2 &&
        const ['this', 'that'].contains(all[0]) &&
        const ['me', 'him', 'her', 'us', 'them', 'you'].contains(all[2]) &&
        !skip.contains(all[1]) &&
        !(_english['being'] as List).contains(all[1]) &&
        (all[1].endsWith('s') || _isPastForm(all[1]))) {
      all.replaceRange(0, 1, ['${all[0]}=', '=']);
    }
    for (var i = 0; i + 2 < all.length; i++) {
      final isWhose = (split['whose'] as List).contains(all[i]);
      // "A cup of tea" is بىر پىيالە چاي, and "my back hurts" is about the body.
      if (const ['a', 'an'].contains(all[i]) &&
          all[i + 2] == 'of' &&
          i + 3 < all.length &&
          _measures.contains(all[i + 1])) {
        all[i] = 'one';
      } else if (isWhose &&
          all[i + 1] == 'back' &&
          const ['hurts', 'aches', 'ached', 'hurt'].contains(all[i + 2])) {
        all[i + 1] = 'back=';
      }
      // "My eyes hurt" is said of now.
      if (i + 3 == all.length &&
          isWhose &&
          all[i + 2] == 'hurt' &&
          (all[i + 1].endsWith('s') ||
              const ['teeth', 'feet'].contains(all[i + 1]))) {
        all[i + 2] = 'hurts';
      }
    }
    for (var i = 0; i + 2 < all.length; i++) {
      // "An hour ago" is بىر سائەت بۇرۇن.
      if (const ['a', 'an'].contains(all[i]) &&
          all[i + 2] == 'ago' &&
          const [
            'second',
            'minute',
            'hour',
            'day',
            'week',
            'month',
            'year',
            'century'
          ].contains(all[i + 1])) {
        all[i] = 'one';
      }
      // "They were singing and dancing" says "were" of both.
      if (i > 0 &&
          const ['was', 'were', 'are', 'is', 'am'].contains(all[i - 1]) &&
          all[i].endsWith('ing') &&
          all[i + 1] == 'and' &&
          all[i + 2].endsWith('ing') &&
          !const ['eating', 'reading'].contains(all[i])) {
        all.insertAll(i + 2, [
          i > 1 && const ['i', 'we', 'you'].contains(all[i - 2])
              ? all[i - 2]
              : 'they',
          all[i - 1]
        ]);
      }
      // "To get there" is to go there, and "to book a room" to order it.
      if (all[i] == 'to' && all[i + 1] == 'get' && all[i + 2] == 'there') {
        all.replaceRange(i + 1, i + 2, const ['go', 'to']);
      }
      if (all[i] == 'to' &&
          all[i + 1] == 'book' &&
          const ['a', 'an', 'the', 'two', 'this', 'my'].contains(all[i + 2])) {
        all[i + 1] = 'book=';
      }
    }
    // "After the guests left" is about leaving, not about a left hand.
    for (var i = 3; i < all.length; i++) {
      final beforeThing = _english['beforeThing'] as List;
      if (all[i] == 'left' &&
          const ['before', 'after', 'until'].contains(all[i - 3]) &&
          beforeThing.contains(all[i - 2]) &&
          (i + 1 == all.length ||
              persons.containsKey(all[i + 1]) ||
              beforeThing.contains(all[i + 1]))) {
        all.replaceRange(i, i + 1, const ['went', 'away']);
      }
    }
    // "What does he look like" asks how he seems.
    if (all.length > 3 &&
        const ['what', 'how'].contains(all[0]) &&
        const ['do', 'does', 'did'].contains(all[1])) {
      final end = all[0] == 'what' ? all.length - 2 : all.length - 1;
      if (end > 2 &&
          all[end] == 'look' &&
          (all[0] == 'how' || all.last == 'like')) {
        all.replaceRange(end, all.length, ['seem']);
        all[0] = 'how';
      }
    }
    for (var i = 1; i + 1 < all.length; i++) {
      // "He is standing at the door" is تۇرۇۋاتىدۇ.
      if (all[i] == 'standing' &&
          !(i > 1 && const ['who', 'that'].contains(all[i - 2])) &&
          const ['am', 'm', 'is', 's', 'are', 're', 'was', 'were']
              .contains(all[i - 1]) &&
          const [
            'at',
            'in',
            'on',
            'by',
            'near',
            'under',
            'behind',
            'next',
            'there',
            'here',
            'outside'
          ].contains(all[i + 1])) {
        all[i] = 'staying';
      }
      // "It will cost a lot" is as "it will be expensive".
      if (all[i] == 'cost' &&
          const ['will', 'll', 'would'].contains(all[i - 1]) &&
          i + 2 < all.length &&
          all[i + 1] == 'a' &&
          all[i + 2] == 'lot') {
        all.replaceRange(i, i + 3, const ['be', 'expensive']);
      }
    }
    if (all.length > 1 && all[0] == 'congratulations' && all[1] == 'on') {
      all[1] = 'to';
    }
    // "Which door did he come from" asks where he came from.
    if (all.length > 4 &&
        const ['which', 'what'].contains(all[0]) &&
        all.last == 'from' &&
        const ['do', 'does', 'did'].contains(all[2])) {
      all.replaceRange(0, 2, const ['where']);
    }
    _timing(all);
    _pairing(all);
    _describing(all);
    _sensing(all);
    _simplerWords(all);
    // "He went in" is كىردى.
    for (var i = 0; i + 1 < all.length; i++) {
      final entered = const {
        'go': 'enter',
        'goes': 'enters',
        'went': 'entered',
        'going': 'entering'
      }[all[i]];
      if (entered != null &&
          all[i + 1] == 'in' &&
          (i + 2 == all.length || all[i + 2] == 'and')) {
        all.replaceRange(i, i + 2, [entered]);
      }
    }
    // "He is asleep" is ئۇخلاۋاتىدۇ.
    for (var i = 1; i < all.length; i++) {
      if (all[i] == 'asleep' &&
          all.take(i).any(const [
                'am', 'is', 'are', 'was', 'were', 'm', 's', 're' //
              ].contains)) {
        all[i] = 'sleeping';
      }
    }
    // "The day we met" is "the day that we met", "the city I was born in" "the city
    // where I was born", "the road to the village" "the road that goes to the village"
    // and "the man standing at the door" ئىشىكتە تۇرغان ئادەم.
    for (var i = -1; i + 2 < all.length; i++) {
      final clause = _english['relative'] as Map;
      final people = (_english['aged'] as Map)['people'] as List;
      final being = _english['being'] as List;
      final persons = (_english['told'] as Map)['persons'] as Map;
      final thing = all[i + 1], next = all[i + 2];
      final after = i + 3 < all.length ? all[i + 3] : null;
      if (i >= 0 && all[i] != 'the' ||
          all.take(max(i, 0)).any((clause['notAfter'] as List).contains)) {
        continue;
      }
      final isWho = next == 'who' &&
          const ['is', 'was', 'are', 'were'].contains(after) &&
          i + 4 < all.length &&
          all[i + 4] == 'standing';
      var last = -1;
      for (var k = i + 4; k < all.length && last < 0; k++) {
        if (const ['in', 'at', 'to'].contains(all[k]) &&
            (k + 1 == all.length || being.contains(all[k + 1]))) {
          last = k;
        }
      }
      final isDay = (clause['days'] as List).contains(thing);
      if (people.contains(thing) && (isWho || next == 'standing')) {
        all.replaceRange(i + 1, i + (isWho ? 5 : 3), ['standing=', thing]);
      } else if (isDay && next == 'when' && after != null) {
        all[i + 2] = 'that';
      } else if (isDay &&
          after != null &&
          (persons.containsKey(next) ||
              (split['whose'] as List).contains(next))) {
        all.insert(i + 2, 'that');
      } else if ((clause['places'] as List).contains(thing) &&
          last > 0 &&
          persons.containsKey(next)) {
        all
          ..removeAt(last)
          ..insert(i + 2, 'where');
      } else if ((clause['roads'] as List).contains(thing) &&
          next == 'to' &&
          i < 1 &&
          after != null &&
          _nounAt(all, after == 'the' ? i + 4 : i + 3, true) != null &&
          _searchPhrase('to $after', after).firstOrNull?.pos != 'verb') {
        // "The train to Urumqi leaves" has no leaves of a tree.
        final leaves = all.indexOf('leaves');
        if (leaves > i + 3) all[leaves] = 'departs';
        all.insertAll(i + 2, ['that', 'goes']);
      } else {
        continue;
      }
      break;
    }
    // "The food my mother cooked" is "the food that my mother cooked", and "the girl
    // sitting there" "the girl who is sitting there".
    final tellers = (_english['relative'] as Map)['notAfter'] as List;
    final objects = _english['objects'] as Map;
    final whose = split['whose'] as List;
    for (var i = -1; i + 2 < all.length; i++) {
      final thing = i < 0 || all[i] == 'the' ? _nounAt(all, i + 1, true) : null;
      if (thing == null || all.take(max(i, 0)).any(tellers.contains)) continue;
      final at = i + 1 + thing.$2;
      if (at + 1 >= all.length) continue;
      if (((_english['aged'] as Map)['people'] as List).contains(all[at - 1]) &&
          all[at].endsWith('ing') &&
          !const ['being', 'having'].contains(all[at]) &&
          _doneVerb(all[at], 1) != null) {
        all.insertAll(at, ['who', 'is']);
        break;
      }
      if (!whose.contains(all[at]) ||
          (_english['spans'] as List).contains(all[at - 1])) {
        continue;
      }
      final who = _nounAt(all, at + 1, true);
      if (who == null || at + 1 + who.$2 >= all.length) continue;
      final did = all[at + 1 + who.$2];
      if (_isPastForm(did) &&
          _formsOf(did).any((form) {
            final verb = _searchPhrase('to $form', form).firstOrNull;
            return verb?.pos == 'verb' &&
                (_objectVerbs.contains(verb!.stem) ||
                    (objects['givers'] as List).contains(verb.stem));
          })) {
        all.insert(at, 'that');
        break;
      }
    }
    // "He died of hunger" is ئاچلىقتىن.
    for (var i = 0; i + 2 < all.length; i++) {
      if (const ['die', 'dies', 'died', 'dying'].contains(all[i]) &&
          all[i + 1] == 'of') {
        all[i + 1] = 'from';
      }
    }
    // "Would you like tea" is "do you want tea".
    for (var i = 0; i + 2 < all.length; i++) {
      if (all[i] == 'would' &&
          persons.containsKey(all[i + 1]) &&
          all[i + 2] == 'like') {
        final who = all[i + 1];
        final asks = const ['he', 'she', 'it'].contains(who) ? 'does' : 'do';
        all.replaceRange(i, i + 3, [asks, who, 'want']);
        break;
      }
    }
    // "Let my son go" is "my son, let him go".
    final lets = all.indexOf('let');
    final isNot = lets > 1 && (all[lets - 1] == 't' || all[lets - 1] == 'not');
    final from = isNot ? lets - 2 : lets;
    if (lets >= 0 &&
        lets + 1 < all.length &&
        all.take(from).every((word) => word == 'please')) {
      final isMarked = (split['whose'] as List).contains(all[lets + 1]);
      final start = lets + (isMarked ? 2 : 1);
      final thing = start < all.length && !skip.contains(all[start])
          ? _nounAt(all, start, false)
          : null;
      final next = start + (thing?.$2 ?? 0);
      if (thing != null &&
          (isMarked || thing.$3 || thing.$1.pos == 'name') &&
          next < all.length &&
          !skip.contains(all[next]) &&
          !anywhere.contains(all[next]) &&
          _searchPhrase('to ${all[next]}', all[next]).firstOrNull?.pos ==
              'verb') {
        all.replaceRange(from, next, [
          ...all.sublist(lets + 1, next),
          ...all.sublist(from, lets + 1),
          thing.$3 ? 'them' : 'him',
        ]);
      }
    }
    for (var i = 0; i + 2 < all.length; i++) {
      if (skip.contains(all[i]) && !(split['verbs'] as List).contains(all[i]))
        continue;
      for (final at in [
        if (it.contains(all[i + 1])) i + 2,
        if ((split['whose'] as List).contains(all[i + 1])) i + 3,
      ]) {
        if (at >= all.length) continue;
        final ends = at + 1 == all.length;
        if (anywhere.contains(all[at]) &&
                (ends || !beforeThing.contains(all[at + 1])) ||
            last.contains(all[at]) && ends) {
          if (_isKnown('${all[i]} ${all[at]}')) {
            all.insert(i + 1, all.removeAt(at));
          }
          break;
        }
      }
    }
    return all;
  }

  /// "Taller" (ئېگىزرەك), "tallest" (ئەڭ ئېگىز) or "more beautiful" (گۈزەلرەك),
  /// unless an entry means just that: how many words it takes, and its entry.
  (int, Entry)? _compared(List<String> all, int at) {
    final word = all[at], rules = _english['compared'] as Map;
    final irregular = rules['irregular'] as Map;
    // "Lower than" compares, though "to lower" does not.
    final next = at + 1 < all.length ? all[at + 1] : null;
    final isSaid = at > 0 &&
        (_english['being'] as List).contains(all[at - 1]) &&
        (next == null ||
            ((_english['howItIs'] as Map)['then'] as List).contains(next));
    final isForced = !(rules['notForced'] as List).contains(word) &&
        (next == 'than' ||
            isSaid &&
                word.endsWith('er') &&
                _searchPhrase(word, word).firstOrNull?.pos != 'adjective');
    final isLong = (word == 'more' || word == 'most') &&
        at + 1 < all.length &&
        !(_english['skip'] as List).contains(all[at + 1]);
    final changed = irregular[word] as String?;
    final size = isLong ? 2 : 1, asked = all.sublist(at, at + size).join(' ');
    if (!isLong &&
        changed == null &&
        (word.length < 5 || !word.endsWith('er') && !word.endsWith('est'))) {
      return null;
    }
    if (changed == null &&
        !isForced &&
        ((_english['first'] as Map).containsKey(asked) ||
            _allParts.contains(asked) ||
            _pairParts.contains(asked))) {
      return null;
    }
    final plain = (isLong
            ? [all[at + 1]]
            : changed != null
                ? [changed]
                : _formsOf(word).skip(1))
        .map((form) {
          final found = _searchPhrase(form, form);
          return (isForced || (_english['asQuality'] as List).contains(form)) &&
                  !const ['adjective', 'adverb']
                      .contains(found.firstOrNull?.pos)
              ? found.where((entry) => entry.pos == 'adjective').firstOrNull
              : found.firstOrNull;
        })
        .nonNulls
        .firstOrNull;
    if (plain?.pos != 'adjective' && plain?.pos != 'adverb') return null;
    final lemma = asked.startsWith('most ') || _unmarked(word).endsWith('st')
        ? '${rules['most']} ${plain!.lemma}'
        : decline(plain!.stem, ['comparative']).firstOrNull;
    return lemma == null
        ? null
        : (size, _inWords(lemma, asked, plain.pos, plain.stem));
  }

  /// Whether this phrase ends in a comparison and is only known without it: "runs
  /// faster" as "run fast".
  bool _hidesCompared(List<String> all, int last, String phrase) =>
      _compared(all, last) != null &&
      !_formsOf(phrase).any((form) =>
          form.endsWith(' ${all[last]}') &&
          ((_english['first'] as Map).containsKey(form) ||
              _allParts.contains(form) ||
              _pairParts.contains(form)));

  /// Whether an entry means just this English word or phrase, as it stands.
  bool _isExact(String phrase) =>
      (_english['first'] as Map).containsKey(phrase) ||
      _allParts.contains(phrase) ||
      _pairParts.contains(phrase);

  /// The noun that begins at this word, of up to three words, how many it takes, and
  /// whether it is a plural. With [isStrict], only words that are nouns first.
  (Entry, int, bool)? _nounAt(List<String> all, int at, bool isStrict) {
    final skip = _english['skip'] as List;
    // "The end of the book" and "the middle of the city" are things, though "to end"
    // and "middle" come first.
    final isOwned = at + 2 < all.length &&
        all[at + 1] == 'of' &&
        ((_english['beforeThing'] as List).contains(all[at + 2]) ||
            (_english['pointers'] as List).contains(all[at + 2]));
    // "Friends" are more than one friend, but "parents" and "news" have entries of
    // their own.
    bool isMany(String asked, Entry entry) =>
        (_english['plurals'] as List).contains(asked) ||
        asked.endsWith('s') &&
            !entry.meanings
                .any((meaning) => ' ${_bare(meaning)} '.contains(' $asked ')) &&
            _formsOf(asked).skip(1).any((form) =>
                _searchPhrase(form, form).firstOrNull?.stem == entry.stem);
    bool isNoun(Entry? entry) => entry?.pos == 'noun' || entry?.pos == 'name';
    for (var size = all.length - at < 3 ? all.length - at : 3;
        size > 0;
        size--) {
      final asked = all.sublist(at, at + size).join(' ');
      // "Something to do" is a thing, though "do" is a small word.
      if (skip.contains(all[at]) ||
          skip.contains(all[at + size - 1]) && !asked.endsWith('thing to do') ||
          size > 1 && !_isKnown(asked)) continue;
      final first = _searchPhrase(asked, asked).firstOrNull;
      if (size == 1 && first?.pos == 'adjective' && !isOwned) return null;
      // "A man's name" is said of many names, but it is no thing.
      if (size == 3 && all[at + 1] == 's' && first?.pos == 'name') continue;
      final entry = isNoun(first) || size > 1 || isStrict && !isOwned
          ? first
          : _searchPhrase('a $asked', asked).firstOrNull;
      if (isNoun(entry)) return (entry!, size, isMany(asked, entry));
    }
    return null;
  }

  /// Whether this names something: a name, or a noun such as غۇلجا "Ghulja (city)".
  static bool _isNameLike(Entry? entry) =>
      entry?.pos == 'name' ||
      RegExp('^[A-Z]').hasMatch(entry?.meanings.firstOrNull ?? '');

  /// The ending of "here" or "where", as in "he lives here", "he went there" and "where
  /// does he come from"; none in "there is".
  String? _somewhereEnding(List<String> all, int at) {
    if (all.length == 1) return null;
    final rules = _english['somewhere'] as Map, words = rules['words'] as List;
    final going = rules['going'] as List, motion = _english['motion'] as List;
    final being = _english['being'] as List;
    bool moves(int from, int to) => all
        .sublist(from, to)
        .any((word) => going.contains(word) || motion.contains(word));
    final word = all[at], next = at + 1 < all.length ? all[at + 1] : null;
    // "He is outside", but "outside the house" and "the outside" are about a thing.
    final places = rules['places'] as Map, times = _english['times'] as List;
    bool isPlace(int i) =>
        i < all.length &&
        places.containsKey(all[i]) &&
        (i + 1 == all.length || times.contains(all[i + 1]));
    if ((_english['withEnding'] as Map)[word] == 'ablative' &&
        (words.contains(next) || isPlace(at + 1))) {
      return 'ablative';
    }
    if (at > 1 &&
        all[at - 1] == 'to' &&
        all[at - 2] == 'been' &&
        words.contains(word)) {
      return 'dative';
    }
    if (word == rules['asked']) {
      return all.last == 'from'
          ? 'ablative'
          : moves(at, all.length)
              ? 'dative'
              : 'locative';
    }
    if (at > 0 &&
        isPlace(at) &&
        !const ['a', 'an', 'the'].contains(all[at - 1]) &&
        !((_english['split'] as Map)['whose'] as List).contains(all[at - 1])) {
      return moves(0, at) ? 'dative' : 'locative';
    }
    if (at == 0 ||
        !words.contains(word) ||
        word == 'there' &&
            (all.take(at).contains('how') && being.contains(all[at - 1]) ||
                being.contains(next) ||
                next == 's' ||
                at == 1 && being.contains(all[0]))) {
      return null;
    }
    return moves(0, at) ? 'dative' : 'locative';
  }

  /// A thing with the endings that English says in small words: "without sugar"
  /// (شېكەرسىز), "my book" (كىتابىم), "to the city" (شەھەرگە), "in my father's house"
  /// (دادامنىڭ ئۆيىدە). How many English words it takes, and its entries.
  /// How many of something: "one of", "most of" and "three of". How many words, the
  /// first of them, the Uyghur for it, and whether that is plural.
  (int, String, String, bool)? _partAt(List<String> all, int at) {
    final parts = _english['parts'] as Map;
    for (var size = 3; size > 0; size--) {
      if (at + size >= all.length || all[at + size] != 'of') continue;
      final said = all.sublist(at, at + size).join(' '), number = _count(said);
      if ((parts['words'] as Map)[said] case final String word) {
        return (size + 1, said, word, (parts['many'] as List).contains(said));
      }
      if (number > 1) return (size + 1, said, _spell(number), false);
    }
    return null;
  }

  /// The words from here that describe a noun, such as "every", "another big",
  /// "a very old" and "three small red", with where the noun begins and the noun.
  (List<Entry>, int, (Entry, int, bool))? _ledUpTo(List<String> all, int at) {
    final whichOnes = _english['whichOnes'] as Map;
    final singular = (_english['amounts'] as Map)['singular'] as Map;
    Entry? first(String word) => _searchPhrase(word, word).firstOrNull;
    final entries = <Entry>[];
    var next = at;
    while (next < all.length && entries.length < 5) {
      final word = all[next];
      if (word == 'o' || word == 'clock') return null;
      final thing = entries.isEmpty ? null : _nounAt(all, next, true);
      if (thing != null) {
        if ((_english['times'] as List).contains(word) ||
            (_english['spans'] as List).contains(word) ||
            (_english['measures'] as List).contains(word)) {
          return null;
        }
        // "Three houses" and "both houses" are ئۈچ ئۆي and ھەر ئىككى ئۆي.
        final isMany = thing.$3 &&
            !entries.any((entry) =>
                entry.pos == 'numeral' || entry.meanings.first == 'both');
        return (entries, next, (thing.$1, thing.$2, isMany));
      }
      final more = _compared(all, next);
      final after = next + 1 < all.length ? all[next + 1] : '';
      if (more != null) {
        entries.add(more.$2);
        next += more.$1;
      } else if (whichOnes[word] case final String one) {
        entries.add(_inWords(one, word, 'determiner'));
        next++;
        if (word == 'all' || word == 'both') {
          if (after == 'the') {
            next++;
          } else if ((_english['pointers'] as List).contains(after)) {
            entries.add(first((singular[after] ?? after) as String)!);
            next++;
          }
        }
      } else if ((_english['degrees'] as List).contains(word) &&
          after != '' &&
          first(after)?.pos == 'adjective') {
        entries.addAll(_isExact('$word $after')
            ? [first('$word $after')!]
            : [first(word)!, first(after)!]);
        next += 2;
      } else {
        // "Five hundred" is one number.
        var size = 3;
        while (size > 0 &&
            (next + size > all.length ||
                _count(all.sublist(next, next + size).join(' ')) < 2)) {
          size--;
        }
        if (size > 0) {
          final said = all.sublist(next, next + size).join(' ');
          entries.add(_inWords(_spell(_count(said)), said));
          next += size;
          continue;
        }
        final entry =
            (_english['skip'] as List).contains(word) ? null : first(word);
        if (entry?.pos != 'adjective') return null;
        entries.add(entry!);
        next++;
      }
    }
    return null;
  }

  (int, List<Entry?>, int, bool)? _ended(List<String> all, int at,
      {Map? doneBy}) {
    final small = all[at], withEnding = _english['withEnding'] as Map;
    final placed = doneBy == null ? _somewhereEnding(all, at) : null;
    if (placed != null) {
      final size = withEnding.containsKey(small) ? 2 : 1;
      final word = all[at + size - 1];
      final place = ((_english['somewhere'] as Map)['places'] as Map)[word];
      final entry =
          place == null ? _searchPhrase(word, word).firstOrNull : null;
      final stem = place as String? ?? entry?.stem;
      final lemma = stem == null ? null : decline(stem, [placed]).firstOrNull;
      if (lemma == null) return null;
      return (
        size,
        [
          _inWords(lemma, all.sublist(at, at + size).join(' '),
              entry?.pos ?? 'noun', stem!)
        ],
        0,
        false
      );
    }
    final owners = _english['owners'] as Map, days = _english['days'] as Map;
    final pointers = _english['pointers'] as List;
    final skip = _english['skip'] as List, times = _english['times'] as List;
    // "Under the table" is ئۈستەلنىڭ ئاستىدا: the small word comes after the noun.
    final relations = _english['relations'] as Map;
    var over = doneBy == null ? 0 : 1;
    var relation = doneBy;
    for (var size = 4; size > 0 && relation == null; size--) {
      if (at + size > all.length) continue;
      relation = relations[all.sublist(at, at + size).join(' ')] as Map?;
      if (relation != null) over = size;
    }
    final crossing = _english['crossing'] as Map;
    if (doneBy == null &&
        over == 1 &&
        at > 0 &&
        (crossing['of'] as List).contains(small) &&
        (crossing['after'] as List).contains(all[at - 1])) {
      relation = crossing;
    }
    var ending =
        (relation == null ? withEnding[small] : relation['ending']) as String?;
    var next = at + (over > 0 ? over : (ending == null ? 0 : 1));
    final isMarked = relation != null || ending != null;
    // "Before he left", "after eating" and "after the war ended" are about what is
    // done.
    final told = _english['told'] as Map, between = told['between'] as List;
    final isClause = (told['clauses'] as Map).containsKey(small);
    bool isVerb(int at) =>
        at < all.length &&
        !skip.contains(all[at]) &&
        _searchPhrase('to ${all[at]}', all[at]).firstOrNull?.pos == 'verb';
    if (isClause &&
        next < all.length &&
        (all[next].endsWith('ing') && isVerb(next) ||
            (told['persons'] as Map).containsKey(all[next]) &&
                next + 1 < all.length &&
                (between.contains(all[next + 1]) || isVerb(next + 1)))) {
      return null;
    }
    if (next == all.length ||
        !isMarked &&
            !owners.containsKey(small) &&
            !all.contains('s') &&
            !all.contains('of')) {
      return null;
    }
    // "He came near the river" goes to its side: يېنىغا.
    final smallWord = _english['smallWord'] as Map;
    final moves = all.take(at).any((_english['motion'] as List).contains) ||
        at > 0 &&
            (smallWord['places'] as List).contains(small) &&
            ((smallWord['goes'] as List).contains(all[at - 1]) ||
                (smallWord['comes'] as List).contains(all[at - 1]));
    // "Leaves fall in autumn" says when.
    if (ending == 'locative' &&
        moves &&
        !(small == 'in' &&
            next < all.length &&
            (_saysWhat['seasons'] as List).contains(all[next]))) {
      ending = 'dative';
    }
    const theirs = 'his-her-its-their';
    String following(String owner) {
      if (relation?['word'] == null && relation?['place'] == null) return '';
      final end = moves ? 'dative' : relation!['placeEnding'] as String?;
      return ' ${relation!['word'] ?? decline(relation['place'] as String, [
                    owner,
                    end!
                  ]).first}'
          .replaceFirst(' +', '');
    }

    final isPlain = small == 'without' || small == 'than';
    Entry? first(String word) => _searchPhrase(word, word).firstOrNull;
    Entry? made(Entry entry, List<String> tags, int from, int to,
        [String after = '', List<String> before = const []]) {
      final lemma =
          tags.isEmpty ? entry.lemma : decline(entry.stem, tags).firstOrNull;
      if (lemma == null) return null;
      final meaning = all
          .sublist(from, to)
          .join(' ')
          .replaceAll(' s ', "'s ")
          .replaceFirst(RegExp(r' s$'), "'s");
      return _inWords([...before, lemma + after].join(' '), meaning,
          small == 'without' ? 'adjective' : entry.pos, entry.stem);
    }

    // "Than yours" is سىزنىڭكىدىن.
    final mine = _english['mine'] as Map;
    if ((mine['words'] as Map)[all[next]] case final String own
        when small == 'than' &&
            over == 0 &&
            (next + 1 == all.length || skip.contains(all[next + 1]))) {
      final stem = own + (mine['ending'] as String);
      return (
        next + 1 - at,
        [
          _inWords(stem + ((mine['endings'] as Map)['ablative'] as String),
              all.sublist(at, next + 1).join(' '), 'pronoun', stem)
        ],
        over,
        false
      );
    }
    if (_partAt(all, next)
        case (final size, final asked, final many, final isMany)) {
      final parts = _english['parts'] as Map, entries = <Entry?>[];
      final start = next + size;
      final said = start < all.length ? all[start] : '';
      final isPointer = pointers.contains(said);
      final whom =
          isPointer && start + 1 < all.length && !skip.contains(all[start + 1])
              ? null
              : (parts['owners'] as Map)[said] as String?;
      var end = start + 1, isMass = const ['it', 'this', 'that'].contains(said);
      if (whom == null) {
        final master = owners[said] as String?;
        if (end >= all.length || skip.contains(all[end])) return null;
        if (master == null && said != 'the' && !isPointer) return null;
        if (isPointer) {
          entries.add(first(((_english['amounts'] as Map)['singular']
                  as Map)[said] as String? ??
              said));
        }
        var thing = _nounAt(all, end, said == 'her'), from = start - 1;
        if (thing == null) {
          final plain = first(all[end]);
          final lead = _compared(all, end) ??
              (plain?.pos == 'adjective' ? (1, plain!) : null);
          if (lead == null) return null;
          thing = _nounAt(all, end + lead.$1, true);
          if (thing == null) return null;
          entries.add(lead.$2);
          from = end += lead.$1;
        }
        isMass = !thing.$3;
        end += thing.$2;
        // "Most of the time" is a word of its own.
        if (end < all.length && const ['s', 'of'].contains(all[end]) ||
            _isKnown(all.sublist(next, end).join(' '))) {
          return null;
        }
        entries.add(made(
            thing.$1,
            [
              if (thing.$3) 'plural',
              if (master != null) master,
              'genitive',
            ],
            from,
            end));
      }
      // "Some of the water" is a part of it, "some of the books" are a few.
      final mass = isMass ? (parts['mass'] as Map)[asked] as String? : null;
      final stem = mass ?? many, names = stem.split(' ');
      final last = decline(names.removeLast(), [
        if (isMany && mass == null) 'plural',
        whom ?? theirs,
        if (ending != null) ending,
      ]).firstOrNull;
      if (last == null) return null;
      final whose = whom == null ? null : (parts['whose'] as Map)[said];
      entries.add(_inWords(
          [if (whose != null) whose, ...names, last].join(' ') +
              following(theirs),
          _asSaid(all.sublist(at, whom != null ? end : start - 1)),
          'pronoun',
          stem));
      return (end - at, entries, end - at, !isMarked);
    }
    bool goesOn(int at) =>
        at < all.length &&
        !skip.contains(all[at]) &&
        _nounAt(all, at, true) != null;
    if (isMarked &&
        (isPlain ||
            ((_english['split'] as Map)['it'] as List).contains(all[next])) &&
        !((owners.containsKey(all[next]) || pointers.contains(all[next])) &&
            goesOn(next + 1))) {
      final itself = first(all[next]);
      final tag = ending ??
          (doneBy == null &&
                  (_english['genitiveFirst'] as List).contains(all[next])
              ? 'genitive'
              : null);
      final whose = (_english['whose'] as Map)[all[next]] as String?;
      final entry = itself?.pos == 'pronoun'
          ? made(itself!, [if (tag != null) tag], at, next + 1,
              following(whose ?? theirs))
          : null;
      if (entry != null) return (next + 1 - at, [entry], over, false);
    }
    // "For a week" is only how long.
    if (small == 'for' &&
        all.skip(next).take(2).any((_english['spans'] as List).contains)) {
      return null;
    }
    final owner = small == 'without' ? null : owners[all[next]] as String?;
    final entries = <Entry?>[];
    final isNamed = owner == null &&
        !(_english['beforeThing'] as List).contains(all[next]) &&
        !pointers.contains(all[next]);
    if (pointers.contains(all[next])) {
      final one = (_english['amounts'] as Map)['singular'] as Map;
      entries.add(first(one[all[next]] as String? ?? all[next]));
    }
    if (!isNamed || all[next] == 'any') next++;
    // In "in the old city" and "in North Africa" the last word has the ending.
    final leading = next < all.length ? _compared(all, next) : null;
    var from = entries.isEmpty ? at : next;
    var thing = leading != null
        ? null
        : _nounAt(
            all,
            next,
            all[next - (next > 0 ? 1 : 0)] == 'her' && next > at ||
                ending == null && owner == null ||
                relation != null && isNamed);
    // "Without seeing" is كۆرمەي, about doing so.
    final gerunds = _english['gerunds'] as Map;
    final isThanks = at > 0 &&
        (gerunds['after'] as Map).containsKey(small) &&
        (gerunds['words'] as List).contains(all[at - 1]);
    if ((isClause || isThanks) &&
        owner == null &&
        isNamed &&
        _isDoingAt(all, next)) {
      return null;
    }
    final isDay = small == 'on' &&
        relation == null &&
        next < all.length &&
        (days['names'] as List).contains(all[next]);
    // "In two houses" is ئىككى ئۆيدە, but "in two days" is about time.
    final isCounted = (isMarked || owner != null) &&
        leading == null &&
        thing == null &&
        !const ['without', 'than', 'about'].contains(all[next - 1]) &&
        next + 1 < all.length &&
        _count(all[next]) > 1 &&
        _count(all[next]) < 1000 &&
        !(_english['spans'] as List).contains(all[next + 1]) &&
        !(_english['measures'] as List).contains(all[next + 1]) &&
        !(_english['notCounted'] as List).contains(all[next + 1]) &&
        first(all[next])?.pos == 'numeral';
    final whichOnes = _english['whichOnes'] as Map;
    final led = next < all.length &&
            (isMarked || owner != null) &&
            small != 'without' &&
            !isDay &&
            !(isCounted && _nounAt(all, next + 1, true) != null) &&
            (thing == null || whichOnes.containsKey(all[next])) &&
            leading == null &&
            (whichOnes.containsKey(all[next]) ||
                !(first(all[next])?.pos == 'adjective' &&
                    next + 1 < all.length &&
                    _nounAt(all, next + 1, true) != null))
        ? _ledUpTo(all, next)
        : null;
    if (led != null) {
      entries.addAll(led.$1);
      from = next = led.$2;
      thing = led.$3;
    } else if (next < all.length &&
        !skip.contains(all[next]) &&
        (thing == null ||
            isMarked &&
                !isDay &&
                thing.$2 == 1 &&
                !(next + 1 < all.length &&
                    (times.contains(all[next + 1]) ||
                        (_english['thenWhen'] as List)
                            .contains(all[next + 1]))) &&
                goesOn(next + 1))) {
      final itself = thing?.$1 ?? first(all[next]);
      final lead = leading ??
          (thing != null || isCounted || itself?.pos == 'adjective'
              ? (1, itself!)
              : null);
      thing = lead == null ? null : _nounAt(all, next + lead.$1, true);
      if (thing == null) return null;
      if (isCounted) thing = (thing.$1, thing.$2, false);
      entries.add(lead!.$2);
      next += lead.$1;
      from = next;
    }
    if (thing == null) {
      return small == 'without' ? (next + 1 - at, [null], over, false) : null;
    }
    // "To school" is a place, "to work" is a verb.
    if (small == 'to' &&
        isNamed &&
        !isCounted &&
        _searchPhrase('to ${all[next]}', all[next]).firstOrNull?.pos ==
            'verb') {
      return null;
    }
    final (entry, size, isPlural) = thing;
    if (isDay) {
      return (
        next + 1 - at,
        [made(entry, [], at, next + 1, ' ${days['after']}')],
        over,
        false
      );
    }
    final tags = [
      if (isPlural && small != 'without') 'plural',
      if (owner != null) owner,
    ];
    final end = next + size;
    if (isClause && small != 'without' && end < all.length) {
      final after = all[end];
      if (between.contains(after)
          ? after != 'to'
          : (after.endsWith('ed') ||
                  after.endsWith('s') ||
                  (_english['irregular'] as Map).containsKey(after)) &&
              isVerb(end)) {
        return null;
      }
    }
    // "Between the house and the river" is about both.
    if (small == 'between' && end < all.length && all[end] == 'and') {
      return null;
    }
    // "The end of the book" is كىتابنىڭ ئاخىرى, but "a cup of tea" has no owner.
    if (end + 1 < all.length &&
        all[end] == 'of' &&
        owner == null &&
        !(_english['measures'] as List).contains(all[end - 1])) {
      final master = owners[all[end + 1]] as String?;
      final isWhich = all[end - 1] != 'one' &&
          (whichOnes.containsKey(all[end + 1]) || _count(all[end + 1]) > 1);
      final isKnownOne = isWhich ||
          master != null ||
          (_english['beforeThing'] as List).contains(all[end + 1]) ||
          pointers.contains(all[end + 1]);
      final start = end + (isKnownOne && !isWhich ? 2 : 1);
      // "Of this village" and "of the old house" say which one.
      final plain = start < all.length ? _nounAt(all, start, true) : null;
      final how =
          isKnownOne && all[end - 1] != 'one' && (plain == null || isWhich)
              ? _ledUpTo(all, start)
              : null;
      final who = how != null
          ? how.$3
          : isWhich
              ? null
              : plain;
      if (who != null) {
        final last = (how?.$2 ?? start) + who.$2;
        final which = [
          if ((_english['pointed'] as Map)[all[end + 1]] case final String one)
            one,
          for (final entry in how?.$1 ?? const <Entry>[]) entry.lemma,
        ];
        if ((isKnownOne || who.$1.pos == 'name') &&
            !(last < all.length && (all[last] == 's' || all[last] == 'of'))) {
          entries
            ..add(made(
                who.$1,
                [if (who.$3) 'plural', if (master != null) master, 'genitive'],
                end,
                last,
                '',
                which))
            ..add(made(entry, [...tags, theirs, if (ending != null) ending],
                from, end, following(theirs)));
          return (last - at, entries, last - at - 1, !isMarked);
        }
      }
    }
    // "It is my father's" is ئاتامنىڭكى.
    if (end + 1 == all.length &&
        all[end] == 's' &&
        !isMarked &&
        at > 0 &&
        (_english['being'] as List).contains(all[at - 1])) {
      final ending = (_english['mine'] as Map)['ending'] as String;
      return (
        end + 1 - at,
        [
          ...entries,
          made(thing.$1, [...tags, 'genitive'], from, end + 1, ending)
        ],
        0,
        false
      );
    }
    final isOwner = end < all.length && all[end] == 's';
    final its = isOwner ? _nounAt(all, end + 1, true) : null;
    final how = isOwner && its == null ? _ledUpTo(all, end + 1) : null;
    final own = how?.$3 ?? its, begins = how?.$2 ?? end + 1;
    if (own != null) {
      final last = begins + own.$2;
      entries
        ..add(made(entry, [...tags, 'genitive'], from, end + 1))
        ..addAll(how?.$1 ?? const [])
        ..add(made(
            own.$1,
            [
              if (own.$3) 'plural',
              'his-her-its-their',
              if (ending != null) ending,
            ],
            begins,
            last,
            following(theirs)));
      return (last - at, entries, over, !isMarked);
    }
    if (!isMarked && owner == null) return null;
    final whole = made(entry, [...tags, if (ending != null) ending], from, end,
        following(theirs));
    return whole == null
        ? null
        : (end - at, entries..add(whole), over, !isMarked);
  }

  static final _mark = RegExp(r'=+$');
  static final _markInside = RegExp('(?<=[a-z])=+');

  /// A word without the "=" that says more of it: "old=" is "old", and "=" alone is
  /// nothing.
  String _unmarked(String word) =>
      word.replaceFirst(_mark, '').replaceAll('_', ' ');

  /// Whether what comes next has nothing of "her" in it: "I saw her there" and "I saw
  /// her last year", but not "her last book".
  bool _saysWhen(List<String> all, int at) =>
      at < all.length &&
      ((_english['times'] as List).contains(all[at]) ||
          const ['there', 'here', 'again', 'often'].contains(all[at]) ||
          const ['every', 'last', 'next'].contains(all[at]) &&
              at + 1 < all.length &&
              (_english['spans'] as List).contains(all[at + 1]));

  /// Whether the rest is only a thing or a person, as after "I know" in "I know him" and
  /// "I know the man", but not in "I know he came".
  bool _isObjectOnly(List<String> all, int at) {
    final pronouns = (_english['objects'] as Map)['pronouns'] as Map;
    final none = _english['none'] as Map, left = all.length - at;
    if (left < 1) return false;
    if (pronouns.containsKey(all[at]) &&
        (left == 1 ||
            !const ['you', 'it', 'her'].contains(all[at]) ||
            _saysWhen(all, at + 1))) {
      return true;
    }
    if (left == 1 &&
        ((none['any'] as Map).containsKey(all[at]) ||
            (none['subjects'] as List).contains(all[at]) ||
            all[at] != 'the' &&
                ((_english['objects'] as Map)['pointers'] as List)
                    .contains(all[at]))) {
      return true;
    }
    if (_partAt(all, at) != null) return _ended(all, at)?.$1 == left;
    final start = at +
        (const ['a', 'an', 'the'].contains(all[at]) ||
                (_english['pointers'] as List).contains(all[at]) ||
                (_english['owners'] as Map).containsKey(all[at])
            ? 1
            : 0);
    // "I know the man in the shop" is about him too.
    bool isOwned(int end) =>
        end > at &&
        end + 1 < all.length &&
        all[end] == 's' &&
        end + 1 + (_nounAt(all, end + 1, true)?.$2 ?? 0) == all.length;
    bool isEnd(int end) =>
        end == all.length ||
        isOwned(end) ||
        end > at &&
            const ['in', 'on', 'at', 'near', 'behind'].contains(all[end]) &&
            _ended(all, end)?.$1 == all.length - end;
    return [start, start + 1].any((from) =>
        from < all.length &&
        isEnd(from + (_nounAt(all, from, true)?.$2 ?? -from)) &&
        (from == start ||
            _searchPhrase(all[start], all[start]).firstOrNull?.pos ==
                'adjective'));
  }

  /// Whether these three words do something to a thing: "opened the letter" is no
  /// "open letter".
  bool _isVerbTheThing(List<String> part, Entry found) =>
      part.length == 3 &&
      const ['the', 'a', 'an'].contains(part[1]) &&
      found.pos == 'noun' &&
      !found.meanings.any((meaning) => meaning.contains(' ${part[1]} ')) &&
      _formsOf(part[0]).any(
          (form) => _searchPhrase('to $form', form).firstOrNull?.pos == 'verb');

  /// Whether the last small word of a verb belongs to what comes next: "he came in
  /// winter", "I went on Monday", "we waited for a long time", "I went with my sister".
  bool _belongsToNext(List<String> all, int at, int size) {
    if (size < 2 || at + size >= all.length) return false;
    final apart = _english['smallWord'] as Map,
        spans = _english['spans'] as List;
    final last = all[at + size - 1], next = all[at + size];
    final then = at + size + 1 < all.length ? all[at + size + 1] : '';
    if ((apart['in'] as List).contains(last)) {
      return (_saysWhat['seasons'] as List).contains(next) ||
          ((_english['days'] as Map)['names'] as List).contains(next) ||
          ((_english['timed'] as Map)['months'] as Map).containsKey(next) ||
          RegExp(r'^[12][0-9]{3}$').hasMatch(next);
    }
    if (last == 'for') {
      return const ['a', 'an'].contains(next) &&
              (spans.contains(then) ||
                  then == 'long' &&
                      at + size + 2 < all.length &&
                      all[at + size + 2] == 'time') ||
          _count(next) > 1 && spans.contains(then);
    }
    if (last == 'after') return (apart['after'] as List).contains(next);
    if (size != 2) return false;
    if (last == 'near') return (apart['comes'] as List).contains(all[at]);
    final people = (_english['aged'] as Map)['people'] as List;
    return last == 'with' &&
        (apart['goes'] as List).contains(all[at]) &&
        (((_english['objects'] as Map)['pronouns'] as Map).containsKey(next) &&
                !const ['it', 'this', 'that'].contains(next) &&
                !people.contains(then) ||
            ((_english['owners'] as Map).containsKey(next) ||
                    const ['the', 'a', 'an'].contains(next)) &&
                (people.contains(then) ||
                    const ['friend', 'friends', 'family'].contains(then)));
  }

  /// Whether this begins as "I wish I could", "I wish you were" and "if only I had" do.
  bool _isWish(List<String> words) {
    final wish = _english['wish'] as Map;
    if (words.length < 4 ||
        !(wish['opens'] as List).contains('${words[0]} ${words[1]}')) {
      return false;
    }
    final from = words[2] == 'that' ? 3 : 2;
    final isPerson =
        ((_english['told'] as Map)['persons'] as Map).containsKey(words[from]);
    return (isPerson ||
            (_english['beforeThing'] as List).contains(words[from]) ||
            ((_english['split'] as Map)['whose'] as List)
                .contains(words[from])) &&
        words.skip(from + 1).take(isPerson ? 1 : 3).any((word) =>
            (wish['past'] as List).contains(word) || _isPastForm(word));
  }

  /// "I disagree" as "I don't agree", and "is unable to" as "is not able to".
  /// "I know that he is ill": what he is said to be gets its ending.
  void _saidToBe(List<Entry?> parts, List<String> words) {
    final rules = _english['saidToBe'] as Map, told = _english['told'] as Map;
    final reported = told['reported'] as Map, whose = reported['whose'] as Map;
    final facts = reported['facts'] as List;
    bool isTelling(Entry? part) =>
        part != null &&
        (facts.contains(part.stem) ||
            (reported['asked'] as List).contains(part.stem));
    // "Tell me what happened" is نېمە بولغانلىقىنى.
    final happened = rules['happened'] as List;
    if (words.last == 'happened' &&
        parts.isNotEmpty &&
        parts.last?.lemma == happened[0] &&
        parts.take(parts.length - 1).any(isTelling)) {
      parts.last = _inWords(
          happened[1] as String, 'what happened', 'pronoun', parts.last!.stem);
      return;
    }
    final openers = rules['openers'] as List;
    final tells = words.indexWhere((word) =>
        openers.contains(word) || (rules['asking'] as List).contains(word));
    if (tells < 0 || tells + 1 >= words.length) return;
    final opener = ((_english['objects'] as Map)['pronouns'] as Map)
            .containsKey(words[tells + 1])
        ? tells + 1
        : tells;
    if (opener + 1 >= words.length) return;
    // "I know where he is" is ئۇنىڭ قەيەردە ئىكەنلىكىنى.
    final asked = words[opener + 1];
    if (const ['where', 'who', 'what'].contains(asked) &&
        opener + 3 < words.length &&
        const ['am', 'is', 'are', 'was', 'were'].contains(words.last)) {
      final who = words[opener + 2], isOne = words.length == opener + 4;
      if (isOne
          ? (told['persons'] as Map).containsKey(who)
          : words.length <= opener + 6 &&
              ((_english['beforeThing'] as List).contains(who) ||
                  ((_english['split'] as Map)['whose'] as List)
                      .contains(who))) {
        final teller = parts.indexWhere(isTelling);
        final where = teller + 1 + opener - tells;
        if (teller < 0 ||
            parts.contains(null) ||
            parts.length < where + (isOne ? 1 : 2) ||
            parts[where]!.pos != 'pronoun') {
          return;
        }
        final endings = rules['facts'] as Map, place = parts[where]!;
        final ending =
            (isOne ? endings[(told['persons'] as Map)[who]] : null) ??
                endings['3'];
        final fact = '${place.lemma} ${rules['fact']}$ending';
        if (isOne) {
          parts.replaceRange(where, parts.length, [
            _inWords([if (whose[who] != null) whose[who], fact].join(' '),
                _asSaid(words.sublist(opener + 1)), 'pronoun', place.stem)
          ]);
          return;
        }
        final last = parts.last!, theirs = _withEnding(last, 'genitive');
        if (theirs == null) return;
        parts.replaceRange(where, parts.length, [
          ...parts.sublist(where + 1, parts.length - 1),
          _inWords(theirs, last.meanings[0], last.pos, last.stem),
          _inWords(fact, '$asked … ${words.last}', 'pronoun', place.stem)
        ]);
        return;
      }
    }
    // "He told me that she is ill" names who heard it first.
    final opens = words.indexWhere(openers.contains);
    if (opens < 1 || opens + 1 >= words.length) return;
    final whom = opens + 2 < words.length &&
            words[opens + 2] == 'that' &&
            ((_english['objects'] as Map)['pronouns'] as Map)
                .containsKey(words[opens + 1])
        ? 1
        : 0;
    final start = opens + whom + (words[opens + whom + 1] == 'that' ? 2 : 1);
    if (start >= words.length) return;
    final subject = words[start];
    if (!((told['persons'] as Map).containsKey(subject) ||
        (_english['beforeThing'] as List).contains(subject) ||
        ((_english['split'] as Map)['whose'] as List).contains(subject) ||
        const ['this', 'that', 'these', 'those'].contains(subject))) {
      return;
    }
    final being = words.indexWhere((rules['is'] as List).contains, start + 1);
    final at = parts.indexWhere((part) =>
        part != null &&
        (facts.contains(part.stem) ||
            (reported['thoughts'] as List).contains(part.stem)));
    if (being < 0 ||
        being > start + 3 ||
        being + 1 == words.length ||
        at < 0 ||
        at + whom + 1 >= parts.length ||
        parts.skip(at + 1).contains(null)) {
      return;
    }
    // "I saw my brother's book" says whose it is, not what he is.
    if (words[being] == 's' &&
        !words.skip(being + 1).any((rules['is'] as List).contains) &&
        parts.any((part) =>
            part != null &&
            part.lemma.endsWith('نىڭ') &&
            (part.meanings.firstOrNull ?? '').endsWith("'s"))) {
      return;
    }
    final was = rules['was'] as String, not = rules['not'] as String;
    // "That he is not ill" has a word of its own for "not".
    final denied =
        parts.indexWhere((part) => part!.lemma == not.trim(), at + whom + 1);
    final isDenied = denied >= 0 && denied + 1 < parts.length;
    if (isDenied) parts.removeAt(denied);
    final last = parts.last!, isFact = facts.contains(parts[at]!.stem);
    final wasSo = last.lemma.endsWith(was),
        isNot = isDenied || last.lemma.endsWith(not);
    if (!(rules['kinds'] as List).contains(last.pos) && !wasSo && !isNot) {
      return;
    }
    // Without its ending بۇ يەردىسىز is بۇ يەردە again.
    String bare(String lemma, String? ending) => ending != null &&
            lemma.endsWith(ending)
        ? lemma
            .substring(0, lemma.length - ending.length)
            .replaceFirstMapped(RegExp(r'([دت])ى$'), (match) => '${match[1]}ە')
        : lemma;
    final ending = (rules['endings'] as Map)[subject] as String?;
    // "He thinks that I am rich" is مېنى باي دەپ: with مەن it would be himself.
    final isOther = !isFact &&
        (subject == 'i' || subject == 'we') &&
        !words.take(opens).any((word) => word == 'i' || word == 'we');
    final plain = isFact
        ? bare(bare(bare(last.lemma, was), ending), not)
        : '${isOther ? bare(last.lemma, ending) : last.lemma}'
            '${isDenied ? not : ''}';
    String fact() {
      final endings = rules['facts'] as Map;
      final ending = endings[(told['persons'] as Map)[subject]] ?? endings['3'];
      return '${isNot ? not.trim() : rules['fact']}$ending';
    }

    void set(int at, String lemma, String meaning) =>
        parts[at] = _inWords(lemma, meaning, parts[at]!.pos, parts[at]!.stem);
    // One answer for all of it means all of it.
    final isWhole = at + whom + 2 == parts.length;
    set(
        parts.length - 1,
        '$plain ${isFact ? fact() : reported['as']}',
        isWhole
            ? _asSaid(['that', ...words.sublist(start)])
            : last.meanings[0]);
    if (isOther) {
      final next = parts[at + whom + 1]!;
      final object = ((_english['objects'] as Map)['pronouns']
          as Map)[subject == 'i' ? 'me' : 'us'];
      set(at + whom + 1, '$object ${next.lemma}', next.meanings[0]);
    }
    if (isFact && whose[subject] != null) {
      final next = parts[at + whom + 1]!;
      set(at + whom + 1, '${whose[subject]} ${next.lemma}', next.meanings[0]);
    }
    // "That my mother is here" is ئانامنىڭ بۇ يەردە ئىكەنلىكى.
    if (isFact &&
        !(told['persons'] as Map).containsKey(subject) &&
        parts.length == at + whom + 3 &&
        parts[at + whom + 1]!.pos == 'noun') {
      final who = parts[at + whom + 1]!, theirs = _withEnding(who, 'genitive');
      if (theirs != null) set(at + whom + 1, theirs, who.meanings[0]);
    }
  }

  /// "More than ten" is ئوندىن ئارتۇق, "more than ten years" ئون يىلدىن ئارتۇق.
  (int, Entry)? _beyondAt(List<String> all, int at) {
    final roughly = _english['roughly'] as Map;
    final size = all[at] == 'over' ? 1 : 2;
    if (at + size >= all.length) return null;
    final word =
        (roughly['beyond'] as Map)[all.sublist(at, at + size).join(' ')];
    final number = all[at + size];
    if (word == null ||
        _count(number) < 2 ||
        size == 1 &&
            at > 0 &&
            !(roughly['after'] as List).contains(all[at - 1])) {
      return null;
    }
    final numeral = _searchPhrase(number, number).firstOrNull;
    if (numeral?.pos != 'numeral') return null;
    final next = at + size + 1;
    final span =
        next < all.length && (_english['spans'] as List).contains(all[next])
            ? _nounAt(all, next, true)
            : null;
    final end = next + (span?.$2 ?? 0);
    final endWord = span != null
        ? decline(
            (_numbers['counted'] as Map)[all[next]] as String? ?? span.$1.stem,
            ['ablative'],
          ).firstOrNull
        : decline(numeral!.stem.split(' ').last, ['ablative']).firstOrNull;
    if (endWord == null) return null;
    final parts = numeral!.lemma.split(' ');
    final lemma = span != null
        ? '${numeral.lemma} $endWord'
        : [...parts.sublist(0, parts.length - 1), endWord].join(' ');
    return (
      end - at,
      _inWords('$lemma $word', all.sublist(at, end).join(' '), 'numeral',
          numeral.stem)
    );
  }

  List<String> _plainly(List<String> words, [bool isThing = false]) {
    final rules = _english['opposite'] as Map, verbs = rules['verbs'] as Map;
    final helpers = rules['helpers'] as List, asked = rules['asked'] as Map;
    final told = _english['told'] as Map, persons = told['persons'] as Map;
    final all = [...words];
    // "Didn't you eat" is "did you not eat".
    final start =
        ((told['reported'] as Map)['asks'] as List).contains(all[0]) ? 1 : 0;
    if (all.length > start + 3 &&
        all[start + 1] == 't' &&
        asked.containsKey(all[start])) {
      final isThis = const ['this', 'that'].contains(all[start + 2]) &&
          _searchPhrase(all[start + 3], all[start + 3]).firstOrNull?.pos !=
              'noun';
      final isWhose = ((_english['split'] as Map)['whose'] as List)
              .contains(all[start + 2]) ||
          const ['this', 'that', 'these', 'those'].contains(all[start + 2]);
      final from = start + 2 + (isWhose ? 1 : 0);
      final end = isThis || persons.containsKey(all[start + 2])
          ? start + 3
          : from < all.length &&
                  !(_english['skip'] as List).contains(all[from]) &&
                  (from > start + 2 ||
                      _searchPhrase('to ${all[from]}', all[from])
                              .firstOrNull
                              ?.pos !=
                          'verb')
              ? from + (_nounAt(all, from, true)?.$2 ?? all.length)
              : all.length;
      if (end < all.length) {
        all.replaceRange(start, end, [
          asked[all[start]] as String,
          ...all.sublist(start + 2, end),
          'not',
        ]);
      }
    }
    final whose = (_english['split'] as Map)['whose'] as List;
    final skip = _english['skip'] as List;
    bool isSubject(String word) =>
        word == 'the' ||
        persons.containsKey(word) ||
        (_english['beforeThing'] as List).contains(word) ||
        whose.contains(word);
    // "I wish I could go" and "if only I could go" are كاشكى كېتەلىسەم, if I could go.
    if (_isWish(all)) all.replaceRange(0, all[2] == 'that' ? 3 : 2, ['if']);
    // "What is the weather like" is "how is the weather".
    if (all.length > 3 &&
        all[0] == 'what' &&
        const ['is', 'was', 'are', 'were'].contains(all[1]) &&
        all.last == 'like') {
      all.replaceRange(
          0, all.length, ['how', ...all.sublist(1, all.length - 1)]);
    }
    final isBeing = _english['being'] as List;
    final metWith = _english['metWith'] as List;
    final metOnly = _english['metOnly'] as List;
    final asksWhom = all.length > 3 &&
        const ['who', 'whom', 'what'].contains(all[0]) &&
        (((_english['whom'] as Map)['asks'] as List).contains(all[1]) ||
            isBeing.contains(all[1]) && all[all.length - 2].endsWith('ing'));
    // "Who did you go with" is about كىم بىلەن, and so is "who did you meet".
    if (asksWhom && all.length > 4) {
      final last = all.last, asked = all[0] == 'whom' ? 'who' : all[0];
      final done = (_english['whomDone'] as Map)[last] as List?;
      final isDone = done != null && done.contains(all[all.length - 2]);
      final said =
          isDone ? (asked == 'who' ? 'whom=' : 'what=') : '${asked}_$last=';
      if ((_english['whomWith'] as Map).containsKey(said)) {
        all[0] = said;
        if (!isDone) all.removeLast();
        if (all.last == 'living') all.last = 'dwelling';
      }
    }
    if (asksWhom &&
        all.length == 4 &&
        const ['who', 'whom'].contains(all[0]) &&
        metWith.contains(all[3]) &&
        !metOnly.contains(all[3])) {
      all[0] = 'who_with=';
    }
    // "The more you read the more you learn" is قانچە ئوقۇسىڭىز شۇنچە ئۆگىنىسىز.
    bool startsAt(int i) =>
        i < all.length &&
        (persons.containsKey(all[i]) ||
            (_english['beforeThing'] as List).contains(all[i]));
    if (isThing && all[0] == 'more' && startsAt(1)) {
      for (var i = 3; i + 1 < all.length; i++) {
        final isBetter = all[i + 1] == 'better' && i + 2 == all.length;
        if (all[i] == 'the' &&
            (isBetter || all[i + 1] == 'more' && startsAt(i + 2))) {
          all.replaceRange(i, i + 2, ['so_much_more=', if (isBetter) 'good']);
          all.replaceRange(0, 1, ['how_much_more=', 'if=']);
          break;
        }
      }
    }
    // "If you read you learn" has two parts.
    if (all.length > 4 &&
        const ['if', 'when', 'whenever'].contains(all[0]) &&
        all[1] == 'you') {
      final next = all.indexOf('you', 3);
      if (next > 0 &&
          next + 1 < all.length &&
          !const ['so', 'then', 'and', 'or', 'but', 'that']
              .contains(all[next - 1])) {
        all.insert(next, 'so');
      }
    }
    // "Go there" is "go to there", ئۇ يەرگە بار.
    for (var i = 0; i + 1 < all.length; i++) {
      if (const ['go', 'goes', 'going', 'went', 'gone'].contains(all[i]) &&
          all[i + 1] == 'there') {
        all.insert(i + 1, 'to');
      }
    }
    // "Keep talking" is گەپ قىلىۋېرىڭ, and "he kept talking" گەپ قىلىۋەردى, one verb.
    final orders = all[0] == 'please' ? 1 : 0;
    if (all.elementAtOrNull(orders) == 'keep') {
      final size = all.elementAtOrNull(orders + 1) == 'on' ? 2 : 1;
      if (all.elementAtOrNull(orders + size)?.endsWith('ing') ?? false) {
        all.replaceRange(orders, orders + size, ['do_keep']);
      }
    }
    for (var i = 1; i + 1 < all.length; i++) {
      if (!const ['keep', 'keeps', 'kept'].contains(all[i])) continue;
      final doing = all[i + 1] == 'on' ? i + 2 : i + 1;
      if (doing < all.length &&
          all[doing].endsWith('ing') &&
          !(told['notDoing'] as List).contains(all[doing])) {
        all.replaceRange(i, doing, ['${all[i]}_doing']);
      }
    }
    // "Who is it for" is about it being for whom.
    if (all.length > 3 &&
        const ['who', 'whom'].contains(all[0]) &&
        const ['is', 'are', 'was', 'were'].contains(all[1]) &&
        all.last == 'for') {
      all.replaceRange(0, all.length,
          [...all.sublist(2, all.length - 1), all[1], 'who_for=']);
    }
    // "I am allergic to nuts" has an allergy.
    for (var i = 1; i < all.length; i++) {
      if (all[i] == 'allergic' &&
          const ['am', 'is', 'are', 'm', 's', 're'].contains(all[i - 1])) {
        final has = const ['is', 's'].contains(all[i - 1]) ? 'has' : 'have';
        all.replaceRange(i - 1, i + 1, [has, 'an', 'allergy']);
      }
    }
    // "Two more books" are يەنە ئىككى كىتاب.
    for (var i = 0; i + 1 < all.length; i++) {
      if (all[i + 1] == 'more' &&
          all.elementAtOrNull(i + 2) != 'than' &&
          ((_numbers['english'] as Map).containsKey(all[i]) ||
              RegExp(r'^[0-9]+$').hasMatch(all[i]))) {
        all.replaceRange(i, i + 2, ['yet_more=', all[i]]);
      }
    }
    // "Would you have come" asks كەلگەن بولاتتىڭىزمۇ, and "what would you have done" has a word that asks.
    final would = all.indexOf('would');
    if (would >= 0 &&
        would < 3 &&
        would + 3 < all.length &&
        persons.containsKey(all[would + 1]) &&
        all[would + 2] == 'have') {
      all.replaceRange(
          would, would + 2, [all[would + 1], would > 0 ? 'would' : 'would_it']);
    }
    // "If he had come" is ئەگەر ئۇ كەلگەن بولسا, and "if he had not come" كەلمىگەن بولسا.
    for (var i = 0; i + 3 < all.length; i++) {
      if (all[i] != 'if' ||
          !persons.containsKey(all[i + 1]) ||
          all[i + 2] != 'had') {
        continue;
      }
      final isNot = all[i + 3] == 'not';
      final done = all.elementAtOrNull(i + (isNot ? 4 : 3));
      if (done != null &&
          done != 'had' &&
          (_isPastForm(done) ||
              (told['sameInPast'] as List).contains(done) ||
              const ['come', 'become', 'run'].contains(done))) {
        all.replaceRange(i, i + 3, ['if_had', all[i + 1], if (isNot) 'did']);
      }
    }
    // "You are tired, aren't you" asks شۇنداقمۇ at its end.
    if (all.length > 4 &&
        all[all.length - 2] == 't' &&
        persons.containsKey(all.last) &&
        asked.containsKey(all[all.length - 3])) {
      all.replaceRange(all.length - 3, all.length, ['is_that_so=']);
    }
    // "Neither he nor I" is نە ئۇ نە مەن.
    if (all.contains('neither')) {
      final persons = (_english['told'] as Map)['persons'] as Map;
      for (var i = 1; i < all.length; i++) {
        if (all[i] != 'nor') continue;
        all[i] = 'nor=';
        // "Neither you nor I know" is what we don't know.
        if (i + 2 >= all.length ||
            const ['or', 'nor'].contains(all[i + 2]) ||
            !persons.containsKey(all[i - 1]) ||
            !persons.containsKey(all[i + 1])) {
          continue;
        }
        final two = {all[i - 1], all[i + 1]};
        all.insert(
            i + 2, two.contains('i') || two.contains('we') ? 'we' : 'he');
      }
    }
    // "On the other side of the street" is across it.
    for (var i = 0; i + 5 < all.length; i++) {
      if (all.sublist(i, i + 5).join(' ') == 'on the other side of') {
        all.replaceRange(i, i + 5, ['across']);
      }
    }
    final homeward = _english['homeward'] as List;
    final lessons = _english['lessons'] as List;
    final people = (_english['aged'] as Map)['people'] as List;
    final whoseWords = (_english['split'] as Map)['whose'] as List;
    final whomWords = (_english['objects'] as Map)['pronouns'] as Map;
    for (var i = 0; i + 1 < all.length; i++) {
      final word = all[i], next = all[i + 1];
      final before = i > 0 ? all[i - 1] : '';
      final whom = next == 'with' ? all.elementAtOrNull(i + 2) ?? '' : next;
      // "I am living here" is about where one lives, not about being alive.
      if (word == 'living' &&
          i > 0 &&
          const ['in', 'with', 'at', 'here', 'there', 'near', 'alone']
              .contains(next)) {
        all[i] = 'dwelling';
      }
      // "Walk home" and "take me home" are about the way there: ئۆيگە.
      if (next == 'home' &&
          (i > 0 &&
                  ((_english['objects'] as Map)['pronouns'] as Map)
                      .containsKey(word) &&
                  !(_english['being'] as List).contains(before) ||
              homeward.contains(word) &&
                  !word.startsWith('go') &&
                  word != 'went')) {
        all.insert(i + 1, 'to');
      } else if (metWith.contains(word) &&
          !(_english['being'] as List).contains(before) &&
          (next == 'with' || !metOnly.contains(word)) &&
          (whomWords.containsKey(whom) || whoseWords.contains(whom))) {
        // "He met my friend" is "he met with my friend", دوستۇم بىلەن.
        all.replaceRange(i + 1, i + (next == 'with' ? 2 : 1), ['with=']);
        if (word == 'talk' && (i == 0 || i == 1 && before == 'to')) {
          all[i] = 'talk=';
        }
      } else if (const ['teach', 'teaches', 'taught', 'teaching']
              .contains(word) &&
          whoseWords.contains(next) &&
          i + 4 == all.length &&
          people.contains(all[i + 2]) &&
          (rules['tongues'] as Map).containsKey(all[i + 3])) {
        // "He taught my son English" is "he taught English to my son".
        all.replaceRange(
            i + 1, i + 4, [all[i + 3], 'to', all[i + 1], all[i + 2]]);
      } else if (const [
            'teach',
            'teaches',
            'taught',
            'teaching',
            'tell',
            'tells',
            'told'
          ].contains(word) &&
          whoseWords.contains(next) &&
          i + 2 < all.length &&
          people.contains(all[i + 2]) &&
          (i + 3 == all.length ||
              all[i + 3] == 'to' ||
              all[i + 3] == 'not' &&
                  i + 4 < all.length &&
                  all[i + 4] == 'to')) {
        // "He taught my son" is "he taught to my son", ئوغلۇمغا.
        all.insert(i + 1, 'to');
      } else if (word == 'class' && lessons.contains(next)) {
        // "Class starts at eight" is about a lesson.
        all[i] = 'lesson';
      } else if (next == 'a' &&
          i + 2 < all.length &&
          RegExp(r'^(hour|minute|day|week|month)s?$').hasMatch(word) &&
          const ['day', 'week', 'month', 'year'].contains(all[i + 2])) {
        // "Eight hours a day" is so many every day.
        all[i + 1] = 'every';
      } else if (word == 'just' &&
          i > 0 &&
          (const ['have', 'has', 'had', 've', 's'].contains(before) ||
              persons.containsKey(before)) &&
          (_isPastForm(next) || next == 'come')) {
        // "He just left" was only now: ئەمدىلا.
        all[i] = 'just=';
      }
    }
    // "I waited for an hour" is about one of them.
    for (var i = 0; i + 2 < all.length; i++) {
      if (all[i] == 'for' &&
          const ['a', 'an'].contains(all[i + 1]) &&
          ((_english['wish'] as Map)['lasting'] as List).contains(all[i + 2])) {
        all[i + 1] = 'one';
      }
    }
    // "About ten people" is roughly so many.
    final roughly = _english['roughly'] as Map;
    for (var i = 0; i + 1 < all.length; i++) {
      if ((roughly['words'] as List).contains(all[i]) &&
          _count(all[i + 1]) > 1 &&
          (i == 0 ||
              (roughly['always'] as List).contains(all[i]) ||
              (roughly['after'] as List).contains(all[i - 1]))) {
        if (i > 0 && all[i - 1] == 'at') {
          all.replaceRange(i - 1, i + 1, [roughly['said'] as String, 'at']);
        } else {
          all[i] = roughly['said'] as String;
        }
      }
    }
    // "Even though" and "though" are "although".
    for (var i = 0; i + 2 < all.length; i++) {
      if (all[i] == 'even' && all[i + 1] == 'though') {
        all.replaceRange(i, i + 2, ['although']);
      } else if (all[i] == 'though' && isSubject(all[i + 1])) {
        all[i] = 'although';
      }
    }
    // "I got a letter" is about taking it.
    for (var i = 1; i + 2 < all.length; i++) {
      final before = all[i - 1], next = all[i + 1];
      final isGot = all[i] == 'got';
      if (!(isGot
          ? persons.containsKey(before)
          : all[i] == 'get' &&
              (before == 't' ||
                  helpers.contains(before) ||
                  i > 1 &&
                      helpers.contains(all[i - 2]) &&
                      persons.containsKey(before)))) {
        continue;
      }
      if (!const ['a', 'an', 'the'].contains(next) &&
              !whose.contains(next) &&
              _count(next) == 0 ||
          (rules['notGot'] as List).contains(all[i + 2])) {
        continue;
      }
      all.replaceRange(i, i + 1, [if (isGot) 'did', 'get=']);
      i++;
    }
    final makes = rules['makes'] as Map, objects = _english['objects'] as Map;
    final whom = objects['pronouns'] as Map;
    // "I speak Uyghur" is about the language: ئۇيغۇرچە.
    for (var i = 1; i < all.length; i++) {
      final by = i > 2 && all[i - 1] == 'little' && all[i - 2] == 'a'
          ? i - 3
          : whom.containsKey(all[i - 1])
              ? i - 2
              : i - 1;
      if ((rules['tongues'] as Map).containsKey(all[i]) &&
          by >= 0 &&
          (rules['tongueVerbs'] as List).contains(all[by]) &&
          (i + 1 == all.length ||
              skip.contains(all[i + 1]) ||
              !['noun', 'name'].contains(
                  _searchPhrase(all[i + 1], all[i + 1]).firstOrNull?.pos))) {
        all[i] += '=';
        if (by == i - 3) all.replaceRange(i - 2, i, ['a_little=']);
      }
    }
    // "I am going to sleep" is ئۇخلايمەن, not "I am falling asleep".
    final goings = rules['goings'] as Map, going = all.indexOf('going');
    // "I am not going to eat" is "I will not eat", but "I am not going to
    // school" is about the way there.
    if (going > 1 &&
        going + 2 < all.length &&
        all[going + 1] == 'to' &&
        (goings['not'] as List)
            .contains(all.sublist(going - 2, going).join(' '))) {
      final next = all[going + 2];
      if ((goings['to'] as List).contains(next)) {
        all.replaceRange(going - 2, going + 1, ['will', 'not', 'go']);
      } else if (next == 'be' ||
          next == 'have' ||
          !skip.contains(next) &&
              !_isKnown('go to $next') &&
              _searchPhrase('to $next', next).firstOrNull?.pos == 'verb') {
        all.replaceRange(going - 2, going + 2, ['will', 'not']);
      }
    } else if (going > 0 &&
        going + 2 < all.length &&
        all[going + 1] == 'to' &&
        (goings['to'] as List).contains(all[going + 2]) &&
        all.take(going).any((goings['is'] as List).contains)) {
      all[going + 2] += '=';
    }
    // "I was going to eat" is about meaning to, but "I was going to school" about
    // the way there.
    if (going >= 0 && going + 2 < all.length && all[going + 1] == 'to') {
      final next = all[going + 2], was = goings['was'] as List;
      if (const ['be', 'have', 'sleep'].contains(next) ||
          (!skip.contains(next) &&
              !_isKnown('go to $next') &&
              _searchPhrase('to $next', next).firstOrNull?.pos == 'verb')) {
        if (going > 2 &&
            (goings['wasNot'] as List)
                .contains(all.sublist(going - 2, going).join(' '))) {
          all.replaceRange(going - 2, going + 1, ['did', 'not', 'intend']);
        } else if (going > 1 && was.contains(all[going - 1])) {
          if (const ['be', 'have'].contains(next)) {
            all.replaceRange(going - 1, going + 1, ['intended']);
          } else {
            all[going] = 'about';
          }
        } else if (going == 2 &&
            was.contains(all[0]) &&
            persons.containsKey(all[1])) {
          all.replaceRange(0, 3, ['did', all[1], 'intend']);
        }
      }
    }
    final gets = rules['gets'] as Map, breaks = rules['breaks'] as Map;
    final named = (rules['named'] as Map)['words'] as List;
    final things = (rules['named'] as Map)['things'] as List;
    String? wordAt(int i) => i < all.length ? all[i] : null;
    final howItIs = _english['howItIs'] as Map;
    bool has(String name, String? word) =>
        word != null && (howItIs[name] as List).contains(word);
    final before = _english['beforeThing'] as List;
    final small = _english['skip'] as List, are = _english['being'] as List;
    bool isWell(int at) => at == 0 ? isThing : has('well', all[at - 1]);
    for (var i = 0; i < all.length; i++) {
      // "A light bag" and "it is very light" are about weight, and "two open doors" about
      // how they are.
      if (has('words', all[i])) {
        final last = i == 0
            ? null
            : all[i - 1] == 't' && i > 1
                ? all[i - 2]
                : all[i - 1];
        final after = wordAt(i + 1);
        final isLast = after == null || has('then', after);
        final isBefore = !isLast &&
            (last == null
                ? isThing || all[i] == 'light'
                : before.contains(last) || _count(last) > 1) &&
            !_isKnown('${all[i]} $after') &&
            _nounAt(all, i + 1, true) != null;
        if (isBefore ||
            isLast &&
                has('after', last) &&
                !all.contains('there') &&
                (last != 'not' || i > 1 && are.contains(all[i - 2]))) {
          all[i] += '=';
        }
      }
      // "This well is deep" is about water, "he works well" is not.
      if (all[i] == 'well' &&
          (i + 1 == all.length ||
              all[i + 1] == 's' ||
              small.contains(all[i + 1]) ||
              are.contains(all[i + 1])) &&
          (isWell(i) ||
              i > 0 &&
                  isWell(i - 1) &&
                  _searchPhrase(all[i - 1], all[i - 1]).firstOrNull?.pos ==
                      'adjective')) {
        all[i] = 'well==';
      }
      // "He got me a book" is ئېلىپ بەردى, got it for me.
      if (gets[all[i]] is String &&
          all[i] != 'about' &&
          wordAt(i + 1) != 'it' &&
          whom.containsKey(wordAt(i + 1)) &&
          const ['a', 'an', 'some'].contains(wordAt(i + 2)) &&
          i + 3 < all.length) {
        final helper = gets[all[i]] as String;
        all.replaceRange(i, i + 1, [if (helper.isNotEmpty) helper, 'get==']);
      }
      // "Somewhere else" is one place, باشقا يەر.
      if (i > 0 && all[i] == 'somewhere' && wordAt(i + 1) == 'else') {
        all.replaceRange(i, i + 2, ['elsewhere=']);
      }
      // Eyes that are closed are يۇمۇق, a door is يېپىق.
      final eyes = (_english['right'] as Map)['eyes'] as List;
      if (const ['closed', 'shut'].contains(all[i]) &&
          all.take(i).any(eyes.contains)) {
        all[i] += '=';
      }
      // "They won" is no "won't", and "she grew flowers" is about growing them.
      final acting = _english['acting'] as Map, acts = acting[all[i]];
      final whoseIs = (_english['split'] as Map)['whose'] as List;
      final thing = i + (whom.containsKey(wordAt(i + 1)) ? 2 : 1);
      final given = thing +
          (const ['the', 'some', 'a', 'these', 'those', 'this', 'that']
                      .contains(wordAt(thing)) ||
                  whoseIs.contains(wordAt(thing))
              ? 1
              : 0);
      if (acts is List &&
          all[i] != 'passing' &&
          (all[i] == 'won'
              ? wordAt(i + 1) != 't'
              : all[i].startsWith('pass')
                  ? (acting['passing'] as List).contains(wordAt(given))
                  : given < all.length &&
                      !skip.contains(all[given]) &&
                      _nounAt(all, given, true) != null)) {
        all.replaceRange(i, i + 1, acts.cast<String>());
      }
      // "Two glasses of water" are not for the eyes.
      if (i > 0 &&
          const ['glass', 'glasses'].contains(all[i]) &&
          wordAt(i + 1) == 'of' &&
          _count(all[i - 1]) > 0) {
        all.insert(i++, 'drinking');
      }
      // "My phone is broken" is بۇزۇلدى, though a window is چېقىلدى.
      if (i > 0 &&
          wordAt(i + 1) == 'broken' &&
          i + 2 == all.length &&
          all[i] != 'about' &&
          breaks[all[i]] is String &&
          (rules['machines'] as List).contains(all[i - 1])) {
        all.replaceRange(
            i, i + 2, [breaks[all[i]] as String, 'broken', 'down']);
      }
      // "A man named Ali" has that name, ئىسىملىك.
      if (i > 0 &&
          i + 1 < all.length &&
          named.contains(all[i]) &&
          (i > 1
              ? const ['a', 'an'].contains(all[i - 2])
              : things.contains(all[0])) &&
          !skip.contains(all[i + 1]) &&
          (all[i] == 'named' ||
              _isNameLike(_searchPhrase(all[i + 1], all[i + 1]).firstOrNull))) {
        all.replaceRange(i, i + 1, ['having', 'the', 'name']);
      }
    }
    // "What is the name of this village" asks for a name, not "what is your name".
    if (all.length > 5 &&
        all[0] == 'what' &&
        const ['is', 's', 'was'].contains(all[1]) &&
        all[2] == 'the' &&
        all[3] == 'name' &&
        all[4] == 'of') {
      all
        ..removeRange(0, 2)
        ..add('what');
    }
    // "Let's go to school" is بارايلى, though "let's go" alone is قېنى ماڭايلى.
    for (var i = 2; i + 1 < all.length; i++) {
      if (all[i] == 'go' &&
          all[i - 2] == 'let' &&
          const ['s', 'us'].contains(all[i - 1]) &&
          (all[i + 1] == 'there' || all[i + 1] == 'to' && all.length > i + 2)) {
        all[i] = 'go=';
      }
    }
    // "He asked me to come" is ئۆتۈندى, but "he asked me" and "he asked the way"
    // سورىدى.
    final asks = rules['asks'] as Map;
    for (var i = 0; i + 3 < all.length; i++) {
      final after = whom.containsKey(all[i + 1]) ? i + 2 : i + 3;
      final to = all[after] == 'not' ? after + 1 : after;
      if (all[i] == 'about' ||
          to >= all.length ||
          asks[all[i]] == null ||
          all[to] != 'to' ||
          to + 1 >= all.length ||
          after == i + 3 && skip.contains(all[i + 2]) ||
          _searchPhrase('to ${all[to + 1]}', all[to + 1]).firstOrNull?.pos !=
              'verb') {
        continue;
      }
      final helper = asks[all[i]] as String;
      all.replaceRange(i, i + 1, [if (helper.isNotEmpty) helper, 'ask=']);
      break;
    }
    // "It takes two hours" is كېتىدۇ, and "he moved here" كۆچتى.
    final takes = rules['takes'] as Map, moves = rules['moves'] as Map;
    final spans = _english['spans'] as List;
    for (var i = 1; i < all.length; i++) {
      final by =
          i + 1 < all.length && whom.containsKey(all[i + 1]) ? i + 2 : i + 1;
      final isOne = by < all.length && const ['a', 'an'].contains(all[by]);
      final isIt = all.take(i).contains('it');
      final isLong = takes.containsKey(all[i]) &&
          (isIt ||
              !(((_english['told'] as Map)['persons'] as Map)
                      .containsKey(all[i - 1]) ||
                  (_english['skip'] as List).contains(all[i - 1]) ||
                  all.contains('off'))) &&
          (all[0] == 'how' && all[1] == 'long' ||
              isIt && by < all.length && all[by] == 'time' ||
              [2, 3].any((size) =>
                  by + size <= all.length &&
                  spans.contains(all[by + size - 1]) &&
                  (isOne ||
                      _count(all.sublist(by, by + size - 1).join(' ')) > 0)));
      if (!isLong &&
          !(moves.containsKey(all[i]) &&
              i + 1 < all.length &&
              (rules['movesTo'] as List).contains(all[i + 1]))) {
        continue;
      }
      if (isLong && isOne) all[by] = 'one';
      final helper = (isLong ? takes : moves)[all[i]] as String;
      all.replaceRange(i, isLong ? by : i + 1, [
        if (helper.isNotEmpty) helper,
        isLong ? 'take=' : 'move=',
      ]);
      break;
    }
    // "He made me laugh" is كۈلدۈردى, a verb of its own.
    for (var i = 0; i + 2 < all.length; i++) {
      final helper = makes[all[i]] as String?;
      if (helper == null) continue;
      final next =
          all[i + 1] == 'the' || whose.contains(all[i + 1]) ? i + 2 : i + 1;
      final end = (objects['pronouns'] as Map).containsKey(all[i + 1])
          ? i + 2
          : skip.contains(all[next])
              ? all.length
              : next + (_nounAt(all, next, true)?.$2 ?? all.length);
      if (end >= all.length || skip.contains(all[end])) continue;
      final verb = all[end];
      final found = _searchPhrase('to $verb', verb).firstOrNull;
      if (found?.pos != 'verb' ||
          (objects['verbs'] as List).contains(found!.stem) &&
              !((objects['pronouns'] as Map).containsKey(all[i + 1]) &&
                  end + 1 == all.length &&
                  const ['eat', 'drink', 'read', 'write', 'wait']
                      .contains(verb)) ||
          found.stem.contains(' ') ||
          end + 1 < all.length && !skip.contains(all[end + 1]) ||
          _searchPhrase(verb, verb).firstOrNull?.pos == 'adjective') {
        continue;
      }
      all.replaceRange(i, end + 1, [
        if (helper != '') helper,
        'make_$verb',
        ...all.sublist(i + 1, end),
      ]);
      break;
    }
    // "As soon as he came" and "every time he comes" begin as "when he came" does.
    for (final opening in (told['clauses'] as Map).keys.cast<String>()) {
      if (!opening.contains('_')) continue;
      final names = opening.split('_');
      final at = [
        for (var i = 0; i + names.length + 1 < all.length; i++)
          if (all.sublist(i, i + names.length).join('_') == opening) i,
      ].firstOrNull;
      if (at == null) continue;
      if (!isSubject(all[at + names.length])) continue;
      all.replaceRange(at, at + names.length, [opening]);
      if (opening == 'so_that' &&
          at + 2 < all.length &&
          const ['can', 'could', 'may', 'might', 'will', 'would']
              .contains(all[at + 2])) {
        all.removeAt(at + 2);
      }
    }
    // "I have never been there" is about going.
    final been = all.indexOf('been');
    if (been > 0 && been + 1 < all.length) {
      final hasGone = all[been + 1] == 'there' &&
          !(been + 2 < all.length &&
              const ['for', 'since'].contains(all[been + 2])) &&
          all.take(been).any(const ['have', 'has', 'had', 've', 's'].contains);
      if (hasGone ||
          const ['there', 'here'].contains(all[been + 1]) &&
              persons.containsKey(all[0]) &&
              all.contains('never')) {
        all.insert(been + 1, 'to');
      }
    }
    final cost = rules['cost'] as List, being = _english['being'] as List;
    // "Have you ever seen it" asks as "have you seen it" does: only "never" is ھەرگىز.
    final ever = all.indexOf('ever');
    if (ever > 1 &&
        ever + 1 < all.length &&
        const ['do', 'does', 'did', 'have', 'has', 'had'].contains(all[0]) &&
        all[ever - 1] != 'hardly') {
      all.removeAt(ever);
    }
    // "Does it matter" is "is it important", and "it costs a lot" is "it is expensive".
    const asksOf = {'does': 'is', 'did': 'was'};
    const says = {
      'matters': 'is',
      'mattered': 'was',
      'costs': 'is',
      'cost': 'was'
    };
    var price = -1;
    for (var i = 1; i < all.length && price < 0; i++) {
      if (all[i] == 'cost' || all[i] == 'costs') price = i;
    }
    final isDear = price > 0 &&
        const ['much', 'a lot', 'a lot of money']
            .contains(all.sublist(price + 1).join(' '));
    if (all.length == 3 &&
        asksOf.containsKey(all[0]) &&
        const ['it', 'this', 'that'].contains(all[1]) &&
        all[2] == 'matter') {
      all
        ..[0] = asksOf[all[0]]!
        ..[2] = 'important';
    } else if (all.length == 2 &&
        const ['it', 'this', 'that'].contains(all[0]) &&
        const ['matters', 'mattered'].contains(all[1])) {
      all.replaceRange(1, 2, [says[all[1]]!, 'important']);
    } else if (isDear && price > 1 && asksOf.containsKey(all[0])) {
      all[0] = asksOf[all[0]]!;
      all.replaceRange(price, all.length, ['expensive']);
    } else if (isDear &&
        all.last != 'much' &&
        !(rules['helpers'] as List).contains(all[0]) &&
        !(rules['helpers'] as List).contains(all[price - 1]) &&
        !const ['not', 't', 'to'].contains(all[price - 1])) {
      all.replaceRange(price, all.length, [says[all[price]]!, 'expensive']);
    }
    // "The bus is full" is لىق تولغان, though a person or the moon is not.
    if (all.length > 2 &&
        all.last == 'full' &&
        (being.contains(all[all.length - 2]) ||
            being.contains(all[0]) && all.length > 3) &&
        !all.any((word) =>
            (rules['notFull'] as List).contains(word) ||
            word != 'it' && persons.containsKey(word))) {
      all.last = 'packed';
    }
    // "Good at chess" is شاھماتقا ماھىر, skilful to it.
    for (var i = 0; i + 2 < all.length; i++) {
      if (all[i] != 'good' || all[i + 1] != 'at') continue;
      if (!(_english['skip'] as List).contains(all[i + 2]) &&
          !(rules['notSkilled'] as List).contains(all[i + 2]) &&
          !_isKnown('good at ${all[i + 2]}')) {
        all.replaceRange(i, i + 2, ['skillful', 'to']);
      }
      break;
    }
    final isHowMuch = all.length > 2 && all[0] == 'how' && all[1] == 'much';
    // "How much does this book cost" is "how much is this book", and "it costs ten
    // dollars" is about its price.
    if (isHowMuch &&
        cost.contains(all.last) &&
        const ['do', 'does', 'did', 'will'].contains(all[2])) {
      all[2] = 'is';
      all.removeLast();
    }
    // "How old is your house" asks how many years it has been for it:
    // ئۆيىڭىزگە نەچچە يىل بولدى.
    if (all.length > 4 &&
        all[0] == 'how' &&
        all[1] == 'old' &&
        const ['is', 'are'].contains(all[2]) &&
        (rules['oldThings'] as List).contains(all.last) &&
        _isObjectOnly(all, 3)) {
      all.replaceRange(0, 3, ['to']);
      all.addAll(const ['how', 'many', 'years', 'has', 'it', 'been']);
    }
    // "How much is this book" asks of the book: بۇ كىتاب قانچە پۇل.
    if (isHowMuch &&
        const ['is', 'are'].contains(all[2]) &&
        all.length > 4 &&
        _isObjectOnly(all, 3)) {
      all.removeRange(0, 3);
      all.addAll(const ['how', 'much', 'is', 'it']);
    }
    // "He no longer works" is "he does not work anymore".
    for (var i = 1; i + 2 < all.length; i++) {
      if (all[i] != 'no' || all[i + 1] != 'longer') continue;
      final verb = all[i + 2];
      if (being.contains(all[i - 1]) || helpers.contains(all[i - 1])) {
        all.replaceRange(i, i + 2, ['not']);
      } else {
        final plain = _formsOf(verb)
            .skip(1)
            .where((form) =>
                _searchPhrase('to $form', form).firstOrNull?.pos == 'verb')
            .firstOrNull;
        all.replaceRange(i, i + 3, [
          plain == null
              ? 'don'
              : verb.endsWith('s')
                  ? 'doesn'
                  : 'didn',
          't',
          plain ?? verb,
        ]);
      }
      all.add('anymore');
      break;
    }
    final costs = all.indexWhere(cost.contains, 1);
    // "It cost me ten dollars" is about its price too.
    if (costs > 0 &&
        costs + 1 < all.length &&
        (!(rules['costNot'] as List).contains(all[costs + 1]) ||
            all[costs + 1] != 'of' &&
                costs + 2 < all.length &&
                _count(all[costs + 2]) > 0)) {
      final owner = all[costs - 1];
      if (owner == 'it') {
        all.replaceRange(costs - 1, costs + 1, ['its', 'price']);
      } else if (!(_english['skip'] as List).contains(owner) &&
          const ['noun', 'name']
              .contains(_searchPhrase('a $owner', owner).firstOrNull?.pos)) {
        all.replaceRange(costs, costs + 1, ['s', 'price']);
      }
    }
    for (var i = 0; i < all.length; i++) {
      if (all[i] == 'unable' &&
          i > 0 &&
          i + 1 < all.length &&
          all[i + 1] == 'to' &&
          being.contains(all[i - 1])) {
        all.replaceRange(i, i + 1, ['not', 'able']);
        i++;
      }
      final word = all[i], before = i > 0 ? all[i - 1] : null;
      final base = [word, ..._formsOf(word).skip(1)]
          .where(verbs.containsKey)
          .firstOrNull;
      if (base == null) continue;
      final verb = verbs[base] as String, isBase = word == base;
      if (isBase &&
          (i == 0 ||
              before == 'to' && i == 1 ||
              i == 2 && all[0] == 'don' && before == 't')) {
        // "Don't disobey" is "obey".
        if (i == 2) all.replaceRange(0, 3, [verb]);
      } else if (isBase && before == 'not') {
        i--;
        all.replaceRange(i, i + 2, [verb]);
      } else if (isBase &&
          before == 't' &&
          i > 1 &&
          const ['don', 'doesn', 'didn'].contains(all[i - 2])) {
        // "He didn't disagree" is "he did agree".
        i -= 2;
        all.replaceRange(
            i, i + 3, [all[i].substring(0, all[i].length - 1), verb]);
      } else if (isBase && before == 'to') {
        all.replaceRange(i - 1, i + 1, ['not', 'to', verb]);
      } else if (isBase &&
          (helpers.contains(before) ||
              helpers.contains(all[0]) &&
                  i == 2 &&
                  persons.containsKey(before))) {
        all.replaceRange(i, i + 1, ['not', verb]);
        i++;
      } else if (word.endsWith('ing') || before == 't') {
        continue;
      } else {
        all.replaceRange(i, i + 1, [
          word.endsWith('s')
              ? 'doesn'
              : isBase
                  ? 'don'
                  : 'didn',
          't',
          verb,
        ]);
        i += 2;
      }
    }
    return all;
  }

  /// "Right" with a mark where it is about what is said or done, and "erred" for a person
  /// who was wrong.
  List<String> _rightOf(List<String> words) {
    final rules = _english['right'] as Map, all = [...words];
    final modes = rules['modes'] as List, after = rules['after'] as List;
    final adverbs = rules['between'] as List;
    final between = (_english['aged'] as Map)['between'] as List;
    final skip = _english['skip'] as List, being = _english['being'] as List;
    final persons = (_english['told'] as Map)['persons'] as Map;
    for (var i = 1; i < all.length; i++) {
      if (!(rules['words'] as List).contains(all[i]) ||
          i + 1 < all.length &&
              (!skip.contains(all[i + 1]) || after.contains(all[i + 1]))) {
        continue;
      }
      var start = i;
      while (start > 0 &&
          (between.contains(all[start - 1]) ||
              modes.contains(all[start - 1]) ||
              adverbs.contains(all[start - 1])) &&
          all[start - 1] != 'the') {
        start--;
      }
      final isAsked = start == i && being.contains(all[0]);
      final has = all.sublist(start, i);
      if (!isAsked &&
          !has.any((word) => being.contains(word) || word == 'be')) {
        continue;
      }
      final who = start > 0 ? all[start - 1] : null;
      final isPerson = who != null &&
          persons.containsKey(who) &&
          !const ['it', 'they', '='].contains(who);
      final isWrong = isPerson && all[i] == 'wrong';
      if (isWrong && !isAsked && has.length == 1 && has[0] != 'been') {
        all.replaceRange(start, start + 2, ['erred']);
      } else if (isWrong &&
          has.length == 2 &&
          modes.contains(has[0]) &&
          has[1] == 'be') {
        all.replaceRange(i - 1, i + 1, ['err']);
      } else {
        all[i] += isPerson && !isWrong ? '==' : '=';
      }
    }
    return all;
  }

  /// "Old" with a mark where it is about a person: "old=" in "he is old" and "old==" in
  /// "as old as me".
  List<String> _agedOf(List<String> words) {
    final rules = _english['aged'] as Map;
    final people = rules['people'] as List, between = rules['between'] as List;
    final persons = (_english['told'] as Map)['persons'] as Map;
    final pronouns = (_english['objects'] as Map)['pronouns'] as Map;
    bool isPerson(String word) =>
        people.contains(word) ||
        persons.containsKey(word) && !const ['it', 'they', '='].contains(word);
    String marked(int i) {
      final word = words[i], isOld = word == 'old';
      if (!isOld && word != 'oldest') return word;
      final next = i + 1 < words.length ? words[i + 1] : null;
      if (isOld && i > 0 && words[i - 1] == 'as' && next == 'as') {
        return words.skip(i + 2).take(2).any((one) =>
                isPerson(one) ||
                one != 'it' && one != 'them' && pronouns.containsKey(one))
            ? 'old=='
            : word;
      }
      final isNamed = people.contains(next) &&
          !_isExact('$word $next') &&
          !(isOld && (rules['former'] as List).contains(next));
      var subject = i - 1;
      while (subject >= 0 && between.contains(words[subject])) {
        subject--;
      }
      final isSaid = subject >= 0 &&
          (subject < i - 1 || (_english['being'] as List).contains(words[0])) &&
          isPerson(words[subject]) &&
          (next == null ||
              (_english['skip'] as List).contains(next) && next != 'as');
      return isNamed || isSaid ? '$word=' : word;
    }

    return [for (var i = 0; i < words.length; i++) marked(i)];
  }

  /// Words as they were typed, with "don t" as "don't" again.
  String _asSaid(List<String> words) {
    final short = (_english['told'] as Map)['short'] as List;
    var text = words.join(' ');
    for (final pair in (_english['opposite'] as Map)['said'] as List) {
      text = ' $text'.replaceFirst(' ${pair[0]}', ' ${pair[1]}').trim();
    }
    return text
        .split(' ')
        .map(_unmarked)
        .where((word) => word.isNotEmpty)
        .map((word) => short.contains(word)
            ? "'$word"
            : word == 'i'
                ? ' I'
                : ' $word')
        .join()
        .trim();
  }

  late final _havingPatterns = [
    for (final pattern in (_english['having'] as Map)['patterns'] as List)
      RegExp(pattern as String),
  ];

  /// What someone has, or what there is: "I have a book" is كىتابىم بار and "is there
  /// water" سۇ بارمۇ. "I have eaten", "I have to go" and "I have a cold" are none of
  /// these.
  /// "I will have a car" is ماشىنام بولىدۇ, "who has a car" كىمنىڭ ماشىنىسى بار and "can I
  /// have a pen" قەلەم بېرەمسىز.
  (int, Entry)? _havingLater(List<String> words, int at) {
    if (at >= words.length) return null;
    final having = _english['having'] as Map, who = words[at];
    final before = at > 0 ? words[at - 1] : '';
    final isAsked = at == 0 && who == 'who';
    final isGiven = at == 0 && const ['can', 'could', 'may'].contains(who);
    if (!isAsked &&
        !isGiven &&
        (who == '=' ||
            !(having['owners'] as Map).containsKey(who) ||
            ((_english['told'] as Map)['notAfter'] as List).contains(before) ||
            before == 't')) {
      return null;
    }
    final from = isGiven ? at : at + 1;
    final table = having[isAsked
        ? 'asker'
        : isGiven
            ? 'giving'
            : 'later'] as Map;
    for (var size = 4; size > 0; size--) {
      if (from + size >= words.length) continue;
      final said = table[words.sublist(from, from + size).join(' ')];
      if (said == null) continue;
      final [opening, become] = (said as String).split('|');
      // "Can I have this" is بۇنى بېرەمسىز.
      final skip = _english['skip'] as List;
      for (var more = 2; isGiven && more > 0; more--) {
        final end = from + size + more;
        if (end > words.length) continue;
        final given =
            (having['given'] as Map)[words.sublist(from + size, end).join(' ')];
        if (given != null &&
            (end == words.length || skip.contains(words[end]))) {
          return (
            end - at,
            _inWords(
                '$given $become', _asSaid(words.sublist(at, end)), 'pronoun')
          );
        }
      }
      final isThe = isGiven && words[from + size] == 'the';
      final skipped = from + size + (isThe ? 1 : 0);
      final found = _hasThing([
        isAsked
            ? 'he'
            : isGiven
                ? 'i'
                : who,
        'have',
        ...words.sublist(skipped)
      ], 0,
          later: become,
          opening: opening,
          giving: isGiven ? (isThe ? 'accusative' : '') : null);
      if (found == null) return null;
      final length = found.$1 - 2 + skipped - at, entry = found.$2;
      return (
        length,
        _inWords(entry.lemma, _asSaid(words.sublist(at, at + length)),
            entry.pos, entry.stem)
      );
    }
    return null;
  }

  (int, Entry)? _hasThing(List<String> words, int at,
      {String? later, String opening = '', String? giving}) {
    if (later == null) {
      if (_havingLater(words, at) case final found?) return found;
    }
    // "There must be a way" is يول بولۇشى كېرەك.
    if (later == null && words.contains('there')) {
      if (_laterBe(words, at) case (final said, final become, final asked)
          when asked[at] == 'there') {
        final found = _hasThing([...asked, ...words.sublist(at + said)], at,
            later: become);
        if (found == null) return null;
        final (length, entry) = found;
        final size = length - 2 + said;
        return (
          size,
          _inWords(entry.lemma, _asSaid(words.sublist(at, at + size)),
              entry.pos, entry.stem)
        );
      }
    }
    final having = _english['having'] as Map, told = _english['told'] as Map;
    final skip = _english['skip'] as List;
    final text = words.sublist(at).join(' ');
    final match = _havingPatterns
        .map((pattern) => pattern.firstMatch(text))
        .nonNulls
        .firstOrNull;
    if (match == null) return null;
    final before = at > 0 ? words[at - 1] : '';
    final ask = match.namedGroup('ask'), who = match.namedGroup('who')!;
    final not = match.namedGroup('not'), have = match.namedGroup('have');
    final how = match.namedGroup('how') ?? '';
    final isYet = (told['yet'] as List).contains(before);
    final isIf = before == 'if' || isYet;
    final isMany = RegExp('lot|m[au]').hasMatch(how);
    final isWhen = before == 'when' &&
        have != null &&
        ask == null &&
        !have.startsWith('need') &&
        who != 'there';
    if (ask == null && have == null ||
        not != null && isMany ||
        !isIf && !isWhen && (told['notAfter'] as List).contains(before) ||
        (told['asking'] as Map).containsKey(before) ||
        before == 't' ||
        who == 'i' && before == 'and' && !words.take(at).contains('i')) {
      return null;
    }
    // "I need a key" is said much as "I have a key" is: ماڭا ئاچقۇچ كېرەك.
    final isNeed = have != null && have.startsWith('need');
    final saying = isNeed ? having['needing'] as Map : having;
    var next = at + match[0]!.trim().split(' ').length;
    // "There is no one" is not "no" with "one".
    final isNoOne = who == 'there' &&
        how == 'no' &&
        next < words.length &&
        words[next] == 'one';
    if (isNoOne) next--;
    // "I have one hour" is no "one watch".
    if (how == 'one' &&
        next < words.length &&
        (_english['spans'] as List).contains(words[next])) {
      return null;
    }
    if (who == 'there' &&
        have != null &&
        not == null &&
        (how.isEmpty || isNoOne)) {
      final there = (_english['none'] as Map)['there'] as Map;
      for (var size = 2; size > 0; size--) {
        if (next + size > words.length) continue;
        final none = there[words.sublist(next, next + size).join(' ')];
        if (none == null) continue;
        if (later != null) return null;
        final end = next + size;
        return (
          end - at,
          _inWords(
              [
                none,
                having[isIf ? 'ifNot' : 'no'],
                if ((have == 'was' || have == 'were') && !isIf) having['past'],
              ].join(' '),
              _asSaid(words.sublist(at, end)),
              'pronoun')
        );
      }
    }
    // "I need you" is ماڭا سىز كېرەك.
    final needed = isNeed &&
            how.isEmpty &&
            next < words.length &&
            (next + 1 == words.length || skip.contains(words[next + 1]))
        ? (saying['who'] as Map)[words[next]] as String?
        : null;
    if (next >= words.length ||
        skip.contains(words[next]) && needed == null ||
        words[next] == 'twice' ||
        (later == null || who != 'there') &&
            (having['notOwned'] as List).contains(words[next]) ||
        later != null &&
            who != 'there' &&
            giving == null &&
            (having['eaten'] as List).contains(words[next])) {
      return null;
    }
    final word = words[next];
    if (who != 'there' && !isNeed) {
      if (how.isEmpty &&
          !(_english['plurals'] as List).contains(word) &&
          (word.endsWith('ed') ||
              word.endsWith('ing') && !word.endsWith('thing') ||
              (told['sameInPast'] as List).contains(word) ||
              (_english['irregular'] as Map).containsKey(word))) {
        return null;
      }
      // "To have a cold" and "to have lunch" are verbs.
      final isEnough = word == 'enough' &&
          next + 1 < words.length &&
          !(_english['skip'] as List).contains(words[next + 1]);
      for (var size = isEnough ? 4 : 1;
          size <= 3 && next + size <= words.length;
          size++) {
        final article = how == 'a' || how == 'an' ? '$how ' : '';
        final phrase =
            'have $article${words.sublist(next, next + size).join(' ')}';
        if (giving == null &&
            _isKnown(phrase) &&
            _searchPhrase('to $phrase', phrase).firstOrNull?.pos == 'verb') {
          return null;
        }
      }
    }
    // "I have nothing" is ھېچنېمەم يوق, and "I don't have anything" as well.
    final had = (_english['none'] as Map)['had'] as Map;
    final whole = how == 'no' && word == 'one'
        ? 'no one'
        : how.isEmpty
            ? word
            : '';
    // "Nothing to eat" is not having "anything to eat".
    final toDo = who != 'there' && whole.endsWith('thing')
        ? _nounAt([...words.take(next), 'anything', ...words.skip(next + 1)],
            next, false)
        : null;
    final isMore = toDo != null && toDo.$2 > 1;
    final own = who == 'there' || isMore || whole == 'about'
        ? null
        : had[whole] as List?;
    final isNone = own?.length == 2 || isMore && whole == 'nothing';
    final from = isNone || not != null ? 0 : 2;
    final glue = own == null ? '' : own[from] as String;
    var thing = needed != null
        ? (_inWords(needed, word, 'pronoun', needed), 1, false)
        : own == null
            ? (isMore ? toDo : _nounAt(words, next, false))
            : (lookup(own[from + 1] as String).first, 1, false);
    var lead = isMany
        ? having['many'] as String
        : how == 'one'
            ? 'بىر'
            : how == 'any more'
                ? (not == null ? 'يەنە' : '')
                : how == 'more'
                    ? 'تېخىمۇ كۆپ'
                    : '';
    // "I have a bigger one" is چوڭرىقى بار.
    var isOne = false;
    if (thing == null &&
        const ['a', 'an'].contains(how) &&
        next + 1 < words.length &&
        words[next + 1] == 'one') {
      final more = _compared(words, next);
      final quality = more == null
          ? _searchPhrase(word, word).firstOrNull
          : more.$1 == 1
              ? more.$2
              : null;
      final lemma = quality?.pos == 'adjective'
          ? _withEnding(quality!, 'his-her-its-their')
          : null;
      if (lemma != null) {
        thing = (
          _inWords(lemma, '$word one', 'adjective', quality!.stem),
          2,
          false
        );
        isOne = true;
      }
    }
    if (thing == null) {
      // "I have more interesting books" is about how interesting they are.
      if (how.endsWith('more')) return null;
      final first = _searchPhrase(word, word).firstOrNull;
      final isMore = word == 'another';
      if (first == null ||
          !isMore && !['adjective', 'numeral'].contains(first.pos)) {
        return null;
      }
      thing = _nounAt(words, next + 1, true);
      if (thing == null) return null;
      final amounts = (_english['amounts'] as Map)['words'] as Map;
      final more = isMore ? (amounts[word] as Map)['any'] : first.lemma;
      lead = '$lead $more'.trim();
      next++;
    }
    final (entry, size, isPlural) = thing;
    final end = next + size;
    // "I have a school bag" is about the bag, and "a cup of tea" about the tea.
    if (end < words.length) {
      final after = words[end];
      if (after == 's' ||
          after == 'of' ||
          after != 'here' &&
              // "There is a cat under the table" is not about a cat under.
              !((_english['relations'] as Map).containsKey(after) &&
                  end + 1 < words.length) &&
              !skip.contains(after) &&
              ['noun', 'name']
                  .contains(_searchPhrase(after, after).firstOrNull?.pos) &&
              !(_english['times'] as List).contains(after)) {
        return null;
      }
    }
    final isNo = not != null || how == 'no' || isNone;
    final isAsked = ask != null && !isIf;
    final owner = giving == ''
        ? null
        : giving ?? (having['owners'] as Map)[who] as String?;
    final tags = [
      if (isPlural && lead.isEmpty && !isNo && !isAsked && !isIf) 'plural',
      if (owner != null && !isNeed && !isOne) owner,
    ];
    final lemma =
        tags.isEmpty ? entry.lemma : decline(entry.stem, tags).firstOrNull;
    if (lemma == null || isAsked && isNo) return null;
    if (later != null && (isNo || isIf)) return null;
    final isPast = RegExp(r'\b(did|had|was|were|needed)')
        .hasMatch('${ask ?? ''} ${not ?? ''} ${have ?? ''}');
    final being = later ??
        saying[isWhen
            ? (isNo ? 'whenNot' : 'when')
            : isIf
                ? (isNo ? 'ifNot' : 'if')
                : isNo
                    ? 'no'
                    : isAsked
                        ? (isPast ? 'askedPast' : 'asked')
                        : 'yes'] as String;
    final uyghur = [
      if (isNeed && who != 'it') (saying['whom'] as Map)[who],
      if (opening.isNotEmpty) opening,
      if (lead.isNotEmpty) lead,
      '$glue$lemma',
      isYet ? being.replaceFirst(RegExp(r'ا$'), 'ىمۇ') : being,
      if (isPast && !isIf && !isWhen && !isAsked) having['past'],
    ].join(' ');
    return (
      end - at,
      _inWords(uyghur, _asSaid(words.sublist(at, end)),
          own == null ? entry.pos : 'pronoun', entry.stem)
    );
  }

  late final _objectVerbs =
      ((_english['objects'] as Map)['verbs'] as List).toSet();
  late final _saysWhat = _english['saysWhat'] as Map;
  late final _saysWhatPattern = RegExp(_saysWhat['pattern'] as String);

  late final _laterPattern = RegExp(_saysWhat['later'] as String);

  /// "It will be hot" is ئىسسىق بولىدۇ, and "it may be true" راست بولۇشى مۇمكىن: how many
  /// words that takes, what stands after the word, and the same with "is".
  (int, String, List<String>)? _laterBe(List<String> words, int at) {
    final match = _laterPattern.firstMatch(words.sublist(at).join(' '));
    if (match == null) return null;
    final asks = match.namedGroup('asks'), who = match.namedGroup('who')!;
    final helper = match.namedGroup('helper');
    if ((asks == null) == (helper == null)) return null;
    final said =
        '${asks ?? (helper == 'could' ? 'might' : helper)}${match.namedGroup('no') == null ? '' : ' not'}';
    final told = _english['told'] as Map, persons = _saysWhat['persons'] as Map;
    final person = persons[who] as String? ?? '3';
    final tags = ((told['plain'] as Map)[said] as List?)?.cast<String>();
    final mode =
        (_english['modes'] as Map)[(_english['helpers'] as Map)[said]] as Map?;
    final verb = _saysWhat['become'] as String;
    String? become;
    if (said == 'used to') {
      // "He used to be a teacher" is what he was, and "there used to be a school"
      // what there was.
      final having = _english['having'] as Map;
      become = who == 'there'
          ? '${having['yes']} ${having['past']}'
          : decline(_saysWhat['past'] as String, ['past', person]).firstOrNull;
    } else if (tags != null) {
      final isNow = tags.last == 'present-future';
      become = conjugate(verb, [
        ...tags,
        if (asks != null && isNow) 'question',
        person,
        if (asks != null && !isNow) 'also-or-question',
      ]).firstOrNull;
    } else if (mode?['after'] != null && asks == null) {
      // "He must have been ill" is بولغان بولسا كېرەك, whoever it is about.
      final modeTags = (mode!['tags'] as List).cast<String>();
      final form = conjugate(verb, [
        ...modeTags,
        if (!modeTags.contains('3'))
          ((told['reported'] as Map)['owners'] as Map)[person] as String,
      ]).firstOrNull;
      become = [
        if (form != null) form,
        mode['after'],
        if (((_english['needs'] as Map)['past'] as List).contains(said))
          _saysWhat['past'],
      ].join(' ');
    }
    if (become == null) return null;
    final be = who == 'i'
        ? 'am'
        : persons.containsKey(who) || who == 'they'
            ? 'are'
            : 'is';
    return (
      match[0]!.trim().split(' ').length,
      become,
      [...words.sublist(0, at), who, be]
    );
  }

  /// What someone is: "I am a student" is ئوقۇغۇچىمەن, "are you ready" تەييارمۇسىز and
  /// "he is not tired" ھارغىن ئەمەس. For "she is beautiful" the adjective is enough.
  (int, Entry)? _isThing(List<String> words, int at,
      {bool afterNoun = false, String? later}) {
    final willBe = later == null ? _laterBe(words, at) : null;
    if (willBe case (final said, final become, final asked)) {
      final found = _isThing([...asked, ...words.sublist(at + said)], at,
          afterNoun: afterNoun, later: become);
      if (found == null) return null;
      final (length, entry) = found;
      final size = length - 2 + said;
      return (
        size,
        _inWords(entry.lemma, _asSaid(words.sublist(at, at + size)), entry.pos,
            entry.stem)
      );
    }
    final match = _saysWhatPattern.firstMatch(words.sublist(at).join(' '));
    if (match == null) return null;
    final told = _english['told'] as Map, skip = _english['skip'] as List;
    final before = at > 0 ? words[at - 1] : '';
    final isYet = ((_english['told'] as Map)['yet'] as List).contains(before);
    final isIf = before == 'if' || isYet;
    final ask = match.namedGroup('ask'), who = match.namedGroup('who')!;
    final be = match.namedGroup('be'), not = match.namedGroup('not');
    final how = match.namedGroup('how'), much = match.namedGroup('much');
    final person =
        who == 'i' && before == 'and' && (be == 'are' || be == 'were')
            ? '1pl'
            : (_saysWhat['persons'] as Map)[who] as String? ?? '3';
    if (ask != null && be != null ||
        ask == null && be == null && !(not?.endsWith(' t') ?? false) ||
        !isIf &&
            before != 'when' &&
            (told['notAfter'] as List).contains(before) ||
        (told['asking'] as Map).containsKey(before) ||
        before == 't') {
      return null;
    }
    final isPast = RegExp('^was|^were').hasMatch(ask ?? be ?? not!);
    final isWhen = before == 'when';
    if (isWhen && (not != null || ask != null)) return null;
    // "Why is he here" has no مۇ.
    final isAsked = ask != null &&
        !(((_english['told'] as Map)['reported'] as Map)['asks'] as List)
            .contains(before);
    if (person == '3' &&
        not == null &&
        !isAsked &&
        !isPast &&
        !isIf &&
        !isWhen &&
        !afterNoun &&
        later == null) {
      return null;
    }
    var next = at + match[0]!.trim().split(' ').length;
    final ifSo = isIf
        ? conjugate(_saysWhat['become'] as String, [
            if (not != null) 'negative',
            'conditional',
            person,
            if (isYet) 'also-or-question',
          ]).firstOrNull
        : null;
    // "I am at home" is ئۆيدىمەن, "he is not at home" ئۆيدە ئەمەس.
    final place = how == null &&
            much == null &&
            !isWhen &&
            next < words.length &&
            words[next] != 'out'
        ? _ended(words, next) ?? _aged(words, next)
        : null;
    if (place case (final size, final entries, _, false)
        when !entries.contains(null) &&
            _somewhere.hasMatch(entries.last!.lemma)) {
      final spot = entries.last!, end = next + size;
      final isShort = not == null && !isPast && !isIf && later == null;
      final stem = isShort && (isAsked || person != '3')
          ? spot.lemma.replaceFirst(RegExp(r'[اە]$'), 'ى')
          : spot.lemma;
      final copula = isShort || later != null
          ? later
          : isIf
              ? ifSo
              : decline(_saysWhat[isPast ? 'past' : 'not'] as String, [
                  if (isPast) 'past',
                  person,
                  if (isAsked) 'also-or-question',
                ]).firstOrNull;
      final pointer = (_saysWhat['pointers'] as Map)[who];
      final personal = (_saysWhat['personal'] as Map)[person] ?? '';
      return (
        end - at,
        _inWords(
            [
              if (pointer != null) pointer,
              for (final entry in entries.take(entries.length - 1))
                entry!.lemma,
              isShort ? '$stem${isAsked ? 'مۇ' : ''}$personal' : stem,
              if (not != null && isPast && !isIf) _saysWhat['not'],
              if (copula != null) copula,
            ].join(' '),
            _asSaid(words.sublist(at, end)),
            spot.pos,
            spot.stem)
      );
    }
    // "I am not late" is كېچىكمىدىم, and "are you cold" توڭلىدىڭىزمۇ.
    final feels = _saysWhat['feels'] as Map;
    if (next < words.length &&
        feels.containsKey(words[next]) &&
        (not != null || ask != null) &&
        !isIf &&
        !isWhen &&
        later == null &&
        how == null &&
        much == null &&
        (afterNoun
            ? words[next] == 'late'
            : !const ['it', 'this', 'that'].contains(who)) &&
        !(next + 1 < words.length &&
            const ['for', 'of'].contains(words[next + 1]))) {
      final stem = feels[words[next]] as String;
      final said = conjugate(stem, [
        if (not != null) 'negative',
        not == 'never' ? 'present-future' : 'past',
        person,
        if (isAsked) 'also-or-question',
      ]).firstOrNull;
      if (said != null) {
        return (
          next + 1 - at,
          _inWords(not == 'never' ? '${_saysWhat['never']} $said' : said,
              _asSaid(words.sublist(at, next + 1)), 'verb', stem)
        );
      }
    }
    if (next >= words.length || skip.contains(words[next])) return null;
    final word = words[next];
    // "When I was six" is ئالتە يېشىمدا.
    if (isWhen && how == null && much == null && not == null) {
      for (final size in const [2, 1]) {
        if (next + size > words.length) continue;
        final number = _count(words.sublist(next, next + size).join(' '));
        if (number <= 0) continue;
        final isOld = next + size + 1 < words.length &&
            words[next + size] == 'years' &&
            words[next + size + 1].startsWith('old');
        final end = next + size + (isOld ? 2 : 0);
        if (end == words.length ||
            skip.contains(words[end]) ||
            (told['persons'] as Map).containsKey(words[end])) {
          final owners = (told['reported'] as Map)['owners'] as Map;
          final age = decline('ياش', [owners[person] as String, 'locative']);
          return (
            end - at,
            _inWords('${_spell(number)} ${age.first}',
                _asSaid(words.sublist(at - 1, end)), 'noun', 'ياش')
          );
        }
        break;
      }
    }
    // "She is covering it" is about doing so.
    if (word.endsWith('ing') &&
        (_isObjectAt(words, next + 1) ||
            (_english['alwaysDoing'] as List).contains(word)) &&
        _doneVerb(word) != null) {
      return null;
    }
    if ((afterNoun || !['it', 'this', 'that'].contains(who)) &&
        (_saysWhat[afterNoun ? 'notAfterNoun' : 'notSo'] as List)
            .contains(word)) {
      return null;
    }
    // "It will be built" is what is done, and "he will be tired" has a verb of its own.
    if (later != null) {
      if (_wasDone(word)) return null;
      if (how == null && !const ['it', 'this', 'that'].contains(who)) {
        final verb = _searchPhrase('to be $word', word).firstOrNull;
        if (verb?.pos == 'verb' &&
            !verb!.stem.endsWith(' ${_saysWhat['become']}')) {
          return null;
        }
      }
    }
    final more = _compared(words, next);
    final alsoSo = _saysWhat['alsoSo'] as Map;
    final isSo = more == null &&
        (not != null || ask != null || isIf || isWhen) &&
        alsoSo.containsKey(word);
    // "Open" is first of all to open, but "is it open" is ئوچۇق.
    final quality = more?.$2 ??
        (isSo ? lookup(alsoSo[word] as String) : _searchPhrase(word, word))
            .firstOrNull;
    final isQuality = more != null ||
        isSo ||
        quality?.pos == 'adjective' &&
            !(_english['irregular'] as Map).containsKey(word);
    final past = next + (more?.$1 ?? 1);
    final lead = [
      if (much != null) (_saysWhat['much'] as Map)[much] as String,
    ];
    var thing = _nounAt(words, isQuality ? past : next, true);
    if (thing case (final entry, _, final isPlural)
        when how == null &&
            !(who == 'it' && (_saysWhat['seasons'] as List).contains(word)) &&
            !isPlural &&
            !RegExp('^[A-Z](?!.*language)')
                .hasMatch(entry.meanings.firstOrNull ?? '')) {
      thing = null;
    }
    if (isQuality && (thing != null || how == null)) {
      next = past;
      if (thing != null) {
        lead.add(quality!.lemma);
      } else {
        thing = (quality!, 0, false);
      }
    } else if (thing == null || much != null || isQuality) {
      return null;
    }
    final (entry, size, isPlural) = thing;
    final end = next + size;
    if (end < words.length) {
      final after = words[end];
      if (after == 's' ||
          after == 'of' ||
          after == 'by' && word.endsWith('ed') ||
          !skip.contains(after) &&
              ['noun', 'name']
                  .contains(_searchPhrase(after, after).firstOrNull?.pos) &&
              !(_english['times'] as List).contains(after)) {
        return null;
      }
    }
    if (!afterNoun &&
        later == null &&
        !isIf &&
        !isWhen &&
        !words.contains('since') &&
        _isKnown(words.sublist(at, end).join(' '))) {
      return null;
    }
    // "Taller" has an ending of its own, ئېگىزرەك, and "tallest" a word, ئەڭ ئېگىز.
    final isMore = identical(entry, more?.$2);
    final isMost = isMore && entry.lemma.contains(' ');
    final stem = isMost ? entry.lemma : entry.stem;
    final owner = (_english['owners'] as Map)[how] as String?;
    final question = isAsked && !isIf;
    final asks = [if (question) 'also-or-question'];
    final tags = [
      if (isMore && !isMost) 'comparative',
      if (isPlural && person == '3') 'plural',
      if (owner != null) owner,
      if (!isIf && !isWhen && not == null && !isPast && later == null)
        if (person == '3')
          ...asks
        else ...['is', if (question) 'question', person],
    ];
    final said = tags.isEmpty ? entry.lemma : decline(stem, tags).firstOrNull;
    // "When I was a child" is بالا چېغىمدا.
    if (isWhen) {
      final owners = (told['reported'] as Map)['owners'] as Map;
      final isAge = (_saysWhat['persons'] as Map).containsKey(who) ||
          how != null ||
          (_saysWhat['ages'] as List).contains(word) ||
          isPast && !afterNoun && who != 'it';
      final when = (isAge
              ? decline(told['time'] as String,
                  [owners[person] as String, 'locative'])
              : conjugate(_saysWhat['become'] as String,
                  ['participle', 'past', 'locative']))
          .firstOrNull;
      return (
        end - at,
        _inWords(
            [...lead, if (said != null) said, if (when != null) when].join(' '),
            _asSaid(words.sublist(at - 1, end)),
            entry.pos,
            entry.stem)
      );
    }
    final notWord = _saysWhat['not'] as String;
    final copula = later != null
        ? later
        : isIf
            ? ifSo
            : isPast
                ? decline(
                        _saysWhat['past'] as String, ['past', person, ...asks])
                    .firstOrNull
                : not != null
                    ? decline(notWord, [person, ...asks]).firstOrNull
                    : '';
    if (said == null || copula == null) return null;
    final pointer = (_saysWhat['pointers'] as Map)[who] as String?;
    final uyghur = [
      if (pointer != null) pointer,
      if (not == 'never') _saysWhat['never'] as String,
      ...lead,
      said,
      if (isPast && not != null && !isIf) notWord,
      if (copula.isNotEmpty) copula,
    ].join(' ');
    return (
      end - at,
      _inWords(uyghur, _asSaid(words.sublist(at, end)), entry.pos, entry.stem)
    );
  }

  /// What a noun before this has or is: "my father has a house" is ئاتامنىڭ ئۆيى بار,
  /// "the water is cold" سۇ سوغۇق and "is the food good" تاماق ياخشىمۇ. The rules are
  /// those for "it". The last value is whether it has something.
  (int, Entry, bool, bool)? _afterNoun(List<String> words, int at) {
    if (at + 1 < words.length &&
        words[at + 1] == 'there' &&
        words.take(at).contains('how')) {
      return null;
    }
    final told = _english['told'] as Map, being = _english['being'] as List;
    final asks = (told['asking'] as Map).containsKey(words[0]) &&
        (being.contains(words[0])
            ? !being.contains(words[at])
            : words[at] == 'have' ||
                words[at] == 'be' &&
                    (words[0] == 'will' || words[0] == 'would'));
    final opening = words
        .sublist(0, at)
        .where((told['notAfter'] as List).contains)
        .lastOrNull;
    final isWhen = opening == 'when' && being.contains(words[at]);
    final isIf =
        opening == 'if' || isWhen || (told['yet'] as List).contains(opening);
    final added = [if (isIf) opening!, if (asks) words[0], 'it'];
    // "Nobody has a car" is as "nobody does not have a car".
    final verb = words[at];
    final isNot = !_isDenied(words, at)
        ? [verb]
        : verb == 'had'
            ? ['did', 'not', 'have']
            : verb == 'has' || verb == 'have' && !asks
                ? ['does', 'not', 'have']
                : [verb, if (being.contains(verb)) 'not'];
    final start = isIf ? 1 : 0;
    final asked = [...added, ...isNot, ...words.sublist(at + 1)];
    final has = _hasThing(asked, start);
    final found = has ?? _isThing(asked, start, afterNoun: true);
    if (found == null) return null;
    final size = found.$1 + start - added.length - isNot.length + 1;
    if (size <= 0) return null;
    return (
      size,
      _inWords(found.$2.lemma, _asSaid(words.sublist(at, at + size)),
          found.$2.pos, found.$2.stem),
      has != null,
      isWhen
    );
  }

  /// Whether "nobody", "nothing" or "never" makes the verb here negative, in the same
  /// part of the sentence. With [isNot], a "not" does too.
  bool _isDenied(List<String> words, int at, {bool isNot = false}) {
    final none = _english['none'] as Map, stops = none['stops'] as List;
    bool denies(int i) =>
        (none['words'] as List).contains(words[i]) ||
        const ['none', 'neither'].contains(words[i]) &&
            (i + 1 < words.length && words[i + 1] == 'of' ||
                words.contains('nor=')) ||
        words[i] == 'no' &&
            i + 1 < words.length &&
            !(_english['skip'] as List).contains(words[i + 1]) ||
        isNot && (none['not'] as List).contains(words[i]);
    for (var i = at; i >= 0 && (i == at || !stops.contains(words[i])); i--) {
      if (denies(i)) return true;
    }
    for (var i = at + 1; i < words.length && !stops.contains(words[i]); i++) {
      if (denies(i)) return true;
    }
    return false;
  }

  static final _infinitive = RegExp(r'م[اە][قك]$');

  /// "Twenty years old" as a place in life, يىگىرمە ياشتا.
  (int, List<Entry?>, int, bool)? _aged(List<String> words, int at) {
    for (var end = at + 2; end < words.length; end++) {
      if (words[end] != 'old' ||
          words[end - 1] != 'year' && words[end - 1] != 'years') {
        continue;
      }
      final number = _count(words.sublist(at, end - 1).join(' '));
      if (number == 0) return null;
      final old = (_numbers['amounts'] as Map)['old'] as String;
      final lemma = '${_spell(number)} ${decline(old, ['locative']).first}';
      return (end + 1 - at, [_inWords(lemma, '', 'noun', old)], 0, false);
    }
    return null;
  }

  /// A verb without the "again" of "reread" or the "wrongly" of "misread".
  String _withoutBefore(String word) {
    final all = ((_english['derived'] as Map)['before'] as Map).values;
    final before = all.where((one) => word.startsWith('$one ')).firstOrNull;
    return before == null
        ? word
        : word.substring((before as String).length + 1);
  }

  /// Whether the "I" here is one of us, as in "my friend and I".
  bool _isUs(List<String> words, int at, int nounEnd) =>
      at > 1 &&
      words[at] == 'i' &&
      words[at - 1] == 'and' &&
      (nounEnd == at - 1 ||
          ((_english['told'] as Map)['persons'] as Map)
              .containsKey(words[at - 2]));

  static final _againOrWrongly = RegExp(r'^(re|mis)(?=[a-z]{3})');
  static final _stateHelper =
      RegExp(r'^(am|is|are|was|were|m|s|re|isn|aren|wasn|weren)( not| t)?$');
  static final _somewhere = RegExp(r'([دت][اە]|[دت]ىن)$');
  static final _builtHelper = RegExp(r'^(is|are|isn|aren)( not| t)?$');
  static final _noOrder = RegExp(r'([aeiouy].*ing|[^s]s|ation)$');

  /// Whether an adjective is a noun too, as "official" is.
  bool _isThingToo(String word) =>
      (_english['alsoThings'] as List).contains(word);

  bool _isPastForm(String verb) =>
      verb == 'was' ||
      verb == 'were' ||
      (_english['irregular'] as Map).containsKey(verb) && !verb.endsWith('s') ||
      verb.endsWith('ed') && !RegExp(r'(?<!agr|fr|guarant)eed$').hasMatch(verb);

  static final _toHave = RegExp(r'\bto have\b');
  static bool _isHaving(String meaning) => _toHave.hasMatch(meaning);

  /// The verb of "closed", "written" and "covering", though there are things that are so.
  Entry? _doneVerb(String word, [int from = 0]) {
    final irregular = (_english['irregular'] as Map)[word] as String?;
    return (irregular != null ? [_spelt(irregular)] : _formsOf(word).skip(from))
        .map((form) => _searchPhrase('to $form', form).firstOrNull)
        .where((entry) => entry?.pos == 'verb')
        .firstOrNull;
  }

  bool _isPronoun(List<String> words, int at) =>
      at < words.length &&
      ((_english['objects'] as Map)['pronouns'] as Map).containsKey(words[at]);

  /// "Too small" and "so kind", though there are verbs that mean to be so.
  bool _isTooSo(List<String> words, int at) =>
      at + 1 < words.length &&
      (_english['degrees'] as List).contains(words[at]) &&
      _searchPhrase(words[at + 1], words[at + 1]).firstOrNull?.pos ==
          'adjective';

  /// Whether a thing is said to be so: "clean house" and "open doors".
  bool _isSoAt(List<String> words, int at) =>
      at + 1 < words.length &&
      _searchPhrase(words[at], words[at])
          .any((entry) => entry.pos == 'adjective') &&
      _nounAt(words, at + 1, true) != null;

  /// "Seeing" in "without seeing" and "building" in "without building it", but no
  /// "warning" in "without warning".
  bool _isDoingAt(List<String> words, int at) =>
      at < words.length &&
      words[at].endsWith('ing') &&
      (!((_english['actedOn'] as Map)['things'] as List).contains(words[at]) ||
          _isPronoun(words, at + 1)) &&
      _doneVerb(words[at], 1) != null;

  bool _isUndoing(List<String> words) =>
      words[0] == 'without' && _isDoingAt(words, 1);

  /// Whether something is done here, and not said of a thing: "I have closed it", "clean
  /// it" and "she is covering it".
  String? _isActedOn(List<String> words, int at) {
    if (at >= words.length) return null;
    final rules = _english['actedOn'] as Map, word = words[at];
    final had = rules['had'] as List, before = at > 0 ? words[at - 1] : '';
    final isPerfect = had.contains(before) ||
        at > 1 &&
            (rules['between'] as List).contains(before) &&
            (had.contains(words[at - 2]) ||
                before == 't' &&
                    const ['haven', 'hasn', 'hadn'].contains(words[at - 2]));
    final isTold = (at == 0 || (rules['opens'] as List).contains(before)) &&
        at + 1 < words.length &&
        (rules['whom'] as List).contains(words[at + 1]) &&
        !(_english['skip'] as List).contains(word);
    if (!(isPerfect ? word != 'been' && _wasDone(word) : isTold) ||
        _doneVerb(word) == null) {
      return null;
    }
    return isPerfect ? 'had' : 'told';
  }

  /// Whether someone or something stands here, as after "covering" in "she is covering it".
  bool _isObjectAt(List<String> words, int at) =>
      _isPronoun(words, at) ||
      at < words.length &&
          (_english['beforeThing'] as List).contains(words[at]);

  /// "Built" and "killed", as in "was built": what may be done to something.
  bool _wasDone(String word) {
    final rules = _english['told'] as Map;
    return ((_english['irregular'] as Map).containsKey(word) &&
                !word.endsWith('s') ||
            word.endsWith('ed') ||
            (rules['sameInPast'] as List).contains(word)) &&
        !(rules['notPassive'] as List).contains(word);
  }

  /// A verb after another, as the first one asks: "began to cry" is يىغلاشقا باشلىدى,
  /// "came to see" كۆرگىلى كەلدى. In "want him to come" [who] is "him"; then also gives
  /// him as the owner, ئۇنىڭ.
  /// What is asked about in "how to swim", "which book to read" and "I know what to do".
  Entry? _askedHow(Entry entry, List<String> words, int at, int size,
      (String, int)? teller) {
    final rules = _english['howTo'] as Map, asks = rules['asks'] as List;
    if (at < 2 || words[at - 1] != 'to') return null;
    var ask = at - 2;
    while (ask > 0 &&
        ask > at - 4 &&
        !asks.contains(words[ask]) &&
        !(_english['skip'] as List).contains(words[ask])) {
      ask--;
    }
    if (!asks.contains(words[ask])) return null;
    final isObject = teller != null &&
        teller.$2 <= ask &&
        (rules['accusative'] as List).contains(teller.$1);
    final stem = (words[ask] == 'where'
            ? (rules['where'] as Map)[entry.stem] as String?
            : null) ??
        entry.stem;
    final lemma = conjugate(stem, ['verbal-noun', if (isObject) 'accusative'])
        .firstOrNull;
    return lemma == null
        ? null
        : _inWords(
            lemma, _asSaid(words.sublist(at - 1, at + size)), 'verb', stem);
  }

  /// What the word before asks of "to do": "easy to learn" is ئۆگىنىش ئاسان. May
  /// change the answers before it.
  /// Whether [word] is a verb in -ing: "eating", but not "sing".
  bool _isVerbInIng(String word) =>
      word.endsWith('ing') &&
      !((_english['told'] as Map)['notDoing'] as List).contains(word);

  Entry? _led(Entry entry, List<String> words, int at, int size,
      List<Entry?> answers, bool isTold, bool isTooMuch) {
    final leads = _english['leads'] as Map, rules = _english['ruled'] as Map;
    final isTo = at > 0 && words[at - 1] == 'to';
    final last = answers.lastOrNull;
    if (!isTo && !_isVerbInIng(words[at])) return null;
    Entry? said(List<String> tags) {
      final lemma = conjugate(entry.stem, tags).firstOrNull;
      return lemma == null
          ? null
          : _inWords(
              lemma,
              _asSaid(words.sublist(isTo ? at - 1 : at, at + size)),
              'verb',
              entry.stem);
    }

    // "Eating is good", "tired of eating" and "thank you for eating".
    if (!isTo &&
        !isTold &&
        at == 0 &&
        at + size < words.length &&
        (_english['being'] as List).contains(words[at + size])) {
      return said(const ['verbal-noun']);
    }
    if (last == null) return null;
    final gerunds = _english['gerunds'] as Map;
    final asks = isTo || at == 0 || last.pos == 'noun'
        ? null
        : (gerunds['after'] as Map)[words[at - 1]] as String?;
    if (asks != null && words[at - 1] == 'for') {
      final found = said(
          at > 1 && (gerunds['thanks'] as List).contains(words[at - 2])
              ? const ['participle', 'past', 'your-polite']
              : const ['verbal-noun']);
      return found == null
          ? null
          : _inWords(
              '${found.lemma} $asks', found.meanings[0], 'verb', entry.stem);
    }
    if (asks != null) return said(['verbal-noun', asks]);
    // "To start working" and "to go to see".
    if (last.pos == 'verb' &&
        _infinitive.hasMatch(last.lemma) &&
        !(at > 1 && (_english['skip'] as List).contains(words[at - 2]))) {
      final tag = ['accusative', 'dative', 'ablative']
          .where((name) => (rules[name] as List).contains(last.stem))
          .firstOrNull;
      return tag != null
          ? said(['verbal-noun', tag])
          : isTo && (rules['purpose'] as List).contains(last.stem)
              ? said(const ['converb', 'in-order-to'])
              : null;
    }
    if (!isTo) return null;
    // "It is time to eat" is one thing: يەيدىغان ۋاقىت بولدى.
    if (at == 4 && (leads['time'] as List).contains(words.take(3).join(' '))) {
      final lemma =
          conjugate(entry.stem, ['participle', 'present-future']).first;
      answers.clear();
      return _inWords('$lemma ${leads['timed']}',
          _asSaid(words.sublist(0, at + size)), 'verb', entry.stem);
    }
    void instead(int place) {
      final old = answers[place]!, word = (leads['instead'] as Map)[old.stem];
      if (word is String) {
        answers[place] = _inWords(old.lemma.replaceFirst(old.stem, word),
            old.meanings[0], old.pos, word);
      }
    }

    final before = answers.length > 1 ? answers[answers.length - 2] : null;
    final enough = leads['enough'];
    final isEnough = last.lemma == enough &&
        at > 1 &&
        words[at - 2] == 'enough' &&
        answers.length > 1;
    final isMuch = before?.lemma == enough &&
        at > 2 &&
        words[at - 3] == 'enough' &&
        last.pos == 'noun';
    if (isEnough || isMuch) {
      final found = said(const ['converb', 'enough-to']);
      if (found != null) {
        answers.removeAt(answers.length - (isEnough ? 1 : 2));
        if (isEnough && answers.last != null) instead(answers.length - 1);
      }
      return found;
    }
    if (last.pos == 'adjective' &&
        isTooMuch &&
        before?.lemma == leads['very']) {
      final found = said(const ['ability', 'negative', 'converb', 'enough-to']);
      if (found != null) {
        answers.removeAt(answers.length - 2);
        instead(answers.length - 1);
      }
      return found;
    }
    // "The first to come" is بىرىنچى بولۇپ كەلگەن.
    final order = at > 1 ? (leads['order'] as Map)[words[at - 2]] : null;
    if (order is String) {
      answers.last = _inWords(order, words[at - 2], 'adverb', last.stem);
      return said([
        'participle',
        words.any(const ['will', 'll'].contains) ? 'present-future' : 'past'
      ]);
    }
    // "It takes two hours to go there" is بېرىشقا.
    if (last.pos == 'numeral' && words[0] == 'it' && words.contains('take=')) {
      return said(const ['verbal-noun', 'dative']);
    }
    if (last.pos == 'noun' && !isTold) {
      return said(const ['participle', 'present-future']);
    }
    if (last.pos != 'adjective') return null;
    if ((leads['dative'] as List).contains(last.stem)) {
      return said(const ['verbal-noun', 'dative']);
    }
    // "Happy to see you" is كۆرۈپ خۇشال, and "happy to help" ياردەم قىلىشتىن خۇشال.
    if ((leads['moved'] as List).contains(last.stem)) {
      return said((rules['seen'] as List).contains(entry.stem)
          ? const ['converb', 'and-then']
          : const ['verbal-noun', 'ablative']);
    }
    if (!last.stem.split(' ').any((leads['plain'] as List).contains)) {
      return null;
    }
    instead(answers.length - 1);
    return said(const ['verbal-noun']);
  }

  (Entry, String?)? _ruled(Entry entry, List<String> words, int at, int size,
      String stem, int end, String? who) {
    final rules = _english['ruled'] as Map;
    final tag = ['accusative', 'dative', 'ablative']
        .where((name) => (rules[name] as List).contains(stem))
        .firstOrNull;
    final isTo = at > 0 && words[at - 1] == 'to';
    var from = at;
    if (isTo && end < from) from--;
    final isDenial = end < from && words[from - 1] == 'not';
    if (isDenial) from--;
    // "I saw him come" is ئۇنىڭ كەلگىنىنى كۆردۈم.
    if (who != null && end == at && (rules['seen'] as List).contains(stem)) {
      final owner = (rules['owners'] as Map)[who] as List;
      final lemma = conjugate(entry.stem,
          ['participle', 'past', owner[0] as String, 'accusative']).firstOrNull;
      return lemma == null
          ? null
          : (
              _inWords(lemma, _asSaid(words.sublist(at, at + size)), 'verb',
                  entry.stem),
              owner[1] as String
            );
    }
    // "He seems to know" is بىلىدىغاندەك كۆرۈنىدۇ.
    if (end == from &&
        who == null &&
        isTo &&
        (rules['seeming'] as List).contains(stem)) {
      final spoken = _asSaid(words.sublist(from, at + size));
      // "He seems to be happy" is خۇشال كۆرۈنىدۇ.
      if (words[at] == 'be' && !isDenial && entry.stem.endsWith(' بول')) {
        final state = entry.stem.substring(0, entry.stem.length - 4);
        return (_inWords(state, spoken, 'adjective', state), null);
      }
      final lemma = conjugate(entry.stem, [
        if (isDenial) 'negative',
        'participle',
        'present-future',
        'like'
      ]).firstOrNull;
      return lemma == null
          ? null
          : (_inWords(lemma, spoken, 'verb', entry.stem), null);
    }
    if (end != from ||
        !(isTo ||
            who == null && words[at].endsWith('ing') ||
            (rules['bare'] as List).contains(stem))) {
      return null;
    }
    final isPurpose = (rules['purpose'] as List)
            .any((one) => stem == one || stem.endsWith(' $one')) &&
        !(at > 1 && words[at - 2] == 'going') &&
        !isDenial &&
        who == null &&
        isTo;
    if (tag == null && !isPurpose) return null;
    final owner = (rules['unowned'] as List).contains(stem)
        ? null
        : (rules['owners'] as Map)[who] as List?;
    final lemma = conjugate(
            entry.stem,
            isPurpose
                ? const ['converb', 'in-order-to']
                : [
                    if (isDenial) 'negative',
                    'verbal-noun',
                    if (owner != null) owner[0] as String,
                    tag!,
                  ])
        .firstOrNull;
    if (lemma == null) return null;
    final start = !isTo ? at : (from < at - 1 ? from : at - 1);
    return (
      _inWords(
          lemma, _asSaid(words.sublist(start, at + size)), 'verb', entry.stem),
      (rules['wishes'] as List).contains(stem) ? (owner?[1] as String?) : null
    );
  }

  /// The verb of a clause about a noun: "the man who came" is كەلگەن ئادەم, "the house
  /// that he built" ئۇ سالغان ئۆي. The clause begins after [link], the place of its "who"
  /// or of the noun itself in "the house he built", which is bare. Also tells whether
  /// the noun itself does it.
  (Entry, bool, int)? _related(Entry entry, List<String> words, int at,
      int size, int nounEnd, int link, bool isBare) {
    final rules = _english['told'] as Map, persons = rules['persons'] as Map;
    final between = rules['between'] as List;
    final adverbs = rules['adverbs'] as List;
    final objects = _english['objects'] as Map;
    final verb = words[at], end = at + size;
    var start = at - 1;
    while (start > link &&
        (between.contains(words[start]) || adverbs.contains(words[start]))) {
      start--;
    }
    final isItself = start == link;
    final isNoun = !isItself && nounEnd == start + 1;
    final helper = words
        .sublist(start + 1, at)
        .where((word) => !adverbs.contains(word))
        .join(' ');
    if (isNoun
        ? between.contains(words[link + 1])
        : !isItself &&
            !(start == link + 1 && persons.containsKey(words[start]))) {
      return null;
    }
    // "The book you gave me" is سىز ماڭا بەرگەن كىتاب.
    final given = !isItself &&
            end < words.length &&
            (objects['givers'] as List).contains(entry.stem)
        ? (objects['goals'] as Map)[words[end]] as String?
        : null;
    if (isBare &&
        given == null &&
        (!_objectVerbs.contains(entry.stem) ||
            end < words.length &&
                ((_english['beforeThing'] as List).contains(words[end]) ||
                    (objects['pronouns'] as Map).containsKey(words[end])))) {
      return null;
    }
    final isDoing = verb.endsWith('ing');
    final isOver = _isPastForm(verb) ||
        (rules['sameInPast'] as List).contains(verb) ||
        const ['am', 'is', 'are', 'be'].contains(verb);
    final said = (_wasDone(verb) ? (rules['passive'] as Map)[helper] : null) ??
        (helper.isNotEmpty
            ? (rules[isDoing ? 'doing' : 'plain'] as Map)[helper]
            : isDoing
                ? null
                : [isOver ? 'past' : 'present-future']) as List?;
    if (said == null) return null;
    final kept = [
      for (final tag in said.cast<String>())
        if (!const ['past', 'present-future', 'past-habitual'].contains(tag))
          tag,
    ];
    final lemma = conjugate(entry.stem, [
      ...kept,
      if (_isDenied(words, at) && !kept.contains('negative')) 'negative',
      'participle',
      said.contains('present-future') && !said.contains('progressive')
          ? 'present-future'
          : 'past',
    ]).firstOrNull;
    if (lemma == null) return null;
    final name = isItself || isNoun
        ? ''
        : '${(rules['pronouns'] as Map)[words[start]] ?? ''} ';
    final from = isNoun ? start + 1 : (isBare ? link + 1 : link);
    return (
      _inWords(
          '$name${given == null ? '' : '$given '}$lemma'.trim(),
          _asSaid(words.sublist(from, given == null ? end : end + 1)),
          'adjective',
          entry.stem),
      isItself,
      given == null ? 0 : 1
    );
  }

  /// The words with those before a new sentence left empty: "the door opened" in "when I
  /// came the door opened".
  List<String>? _anew(List<String> words, int nounFrom, (String, int)? last) {
    final teller = last ?? ('', 0);
    final beforeThing = _english['beforeThing'] as List;
    final told = _english['told'] as Map;
    final from = nounFrom > 0 && beforeThing.contains(words[nounFrom - 1])
        ? nounFrom - 1
        : nounFrom;
    if (teller.$2 > from || !beforeThing.contains(words[from])) {
      return null;
    }
    // "She cried when the dog died" has a clause of its own.
    final isInner = from > 1 &&
        teller.$2 < from &&
        (told['clauses'] as Map).containsKey(words[from - 1]);
    final led = words.sublist(teller.$2, from);
    final isClause =
        words[0] == 'if' || (told['clauses'] as Map).containsKey(words[0]);
    final begins =
        led.isNotEmpty && const ['and', 'but', 'because'].contains(led.last) ||
            isInner ||
            isClause &&
                (led.isNotEmpty ||
                    !((_english['objects'] as Map)['verbs'] as List)
                        .contains(teller.$1) ||
                    words[teller.$2 - 1].endsWith('ing')) &&
                !led.any((word) =>
                    const ['that', 'who', 'which', 'or', 'and', 'to']
                        .contains(word) ||
                    (told['notAfter'] as List).contains(word));
    return begins
        ? [
            for (final (i, word) in words.indexed)
              i < (isInner ? from - 1 : from) ? '' : word
          ]
        : null;
  }

  /// A verb as its subject says it: "I went" is باردىم and "she is sleeping"
  /// ئۇخلاۋاتىدۇ. The verb begins at this word; [nounEnd] is where a noun that may be
  /// its subject ended. Without a sure subject and tense there is no answer. "When he
  /// came" is ئۇ كەلگەندە, and drops its "when".
  (Entry, String?, bool, bool)? _told(Entry entry, List<String> words, int at,
      int size, int nounEnd, bool hadVerb,
      [int clauseEnd = 0, (String, int)? teller, int nounFrom = 0]) {
    final rules = _english['told'] as Map, persons = rules['persons'] as Map;
    final between = rules['between'] as List;
    final adverbs = rules['adverbs'] as List, asking = rules['asking'] as Map;
    final notAfter = rules['notAfter'] as List;
    final clauses = rules['clauses'] as Map;
    final verb = words[at];
    // In "the man who has no car died" he did die.
    var denied = _isDenied(
        [for (final (i, word) in words.indexed) i < clauseEnd ? '' : word], at);
    // The verb of "nobody came" is negative, though "came" is not.
    String spoken(int from) {
      final part = words.sublist(from, at + size);
      return _asSaid(part) +
          (denied && !part.any(const ['never', 'not', 't', 'cannot'].contains)
              ? ' (negative)'
              : '');
    }

    Map? clauseOf(int at) => at >= 0 ? clauses[words[at]] as Map? : null;
    (Entry, String?, bool, bool)? inClause(
        Map clause, int from, List<String> before,
        [String? who, String? subject]) {
      final tags = (clause['tags'] as List).cast<String>();
      final hasPerson = clause['person'] == true;
      final lemma = _conjugateAs(
          entry,
          who ?? '3',
          (one) => [
                for (final tag in [
                  ...before,
                  if (denied &&
                      !before.contains('negative') &&
                      !tags.contains('negative'))
                    'negative',
                ])
                  if (!['present-future', 'past', 'past-habitual']
                          .contains(tag) &&
                      !tags.contains(tag))
                    tag,
                ...tags,
                if (hasPerson)
                  clause['owned'] == true
                      ? ((rules['reported'] as Map)['owners'] as Map)[one]
                          as String
                      : one,
                if (clause['also'] == true) 'also-or-question',
              ]);
      if (lemma == null) return null;
      final name = hasPerson ? null : (rules['pronouns'] as Map)[subject];
      final word = clause['word'] ?? (clause['words'] as Map?)?[who ?? '3'];
      return (
        _inWords(
            [
              if (clause['lead'] case final String lead) lead,
              if (name != null) name,
              lemma,
              if (word != null) word,
            ].join(' '),
            spoken(from),
            'verb',
            entry.stem),
        clause['keeps'] == true ? null : words[from],
        false,
        false
      );
    }

    // "After eating" has no subject.
    final isDoing = _isVerbInIng(verb);
    if (isDoing) {
      final clause = clauseOf(at - 1);
      if (clause != null && clause['person'] != true) {
        return inClause(clause, at - 1, []);
      }
    }
    var start = at - 1;
    var isAsked = false;
    while (start >= 0 &&
        (between.contains(words[start]) || adverbs.contains(words[start]))) {
      start--;
    }
    if (start < 0) return null;
    var helper = words
        .sublist(start + 1, at)
        .where((word) => !adverbs.contains(word))
        .join(' ');
    // "He is about to come".
    if (start > 1 &&
        words[start] == 'about' &&
        helper == 'to' &&
        const ['m', 's', 're', 'am', 'is', 'are', 'was', 'were']
            .contains(words[start - 1])) {
      helper = '${words[start - 1]} about to';
      start -= 2;
    }
    // "Who else came" and "which of them came" are about one person or more.
    if (start > 0 && words[start] == 'else' && words[start - 1] == 'who') {
      start--;
    }
    final isWhich = start == 2 &&
        words[0] == 'which' &&
        words[1] == 'of' &&
        ((_english['objects'] as Map)['pronouns'] as Map).containsKey(words[2]);
    // "Did you not eat" asks as "did you eat" does.
    if (helper == 'not' &&
        words.take(start).any((word) =>
            asking.containsKey(word) ||
            (rules['askingDone'] as List).contains(word))) {
      helper = '';
      denied = true;
    }
    final isNoun = nounEnd == start + 1, subject = words[start];
    final before = start > 0 ? words[start - 1] : '';
    // "I know that he came" and "I think my father came" tell of something else that
    // is done.
    final reported = rules['reported'] as Map;
    String? kind;
    if (teller case (final stem, final end) when end <= start) {
      final led = words.sublist(end, max(end, isNoun ? nounFrom : start));
      // "I know what he did" and "tell me where he lives".
      final asks = reported['asks'] as List, isAbout = led.any(asks.contains);
      final isToSomeone = (reported['toSomeone'] as List).contains(stem);
      final pronouns = (_english['objects'] as Map)['pronouns'] as Map;
      if (led.indexed.every((one) =>
          one.$2 == 'that' ||
          one.$2 == 'the' ||
          (_english['beforeThing'] as List).contains(one.$2) ||
          asks.contains(one.$2) ||
          one.$1 == 0 && isToSomeone && pronouns.containsKey(one.$2))) {
        for (final one in ['facts', 'thoughts', 'words']) {
          if ((reported[one] as List).contains(stem)) kind ??= one;
        }
        if (isAbout) {
          final isAsked = (reported['asked'] as List).contains(stem);
          kind = isAsked || kind == 'facts' || kind == 'words' ? 'facts' : null;
        }
      }
    }
    // "I am happy that he came" is ئۇنىڭ كەلگىنىدىن.
    final whoAt = !isNoun
        ? start
        : nounFrom > 0 &&
                (_english['beforeThing'] as List).contains(words[nounFrom - 1])
            ? nounFrom - 1
            : nounFrom;
    final isFelt = whoAt > 1 &&
        words[whoAt - 1] == 'that' &&
        (rules['feelings'] as List).contains(words[whoAt - 2]);
    if (isFelt) kind = 'felt';
    // "It seems that he came" is كەلگەندەك كۆرۈنىدۇ.
    final seemsAt = whoAt - (whoAt > 0 && words[whoAt - 1] == 'that' ? 2 : 1);
    final isSeen =
        seemsAt >= 0 && (rules['seeming'] as List).contains(words[seemsAt]);
    if (isSeen) kind = 'seen';
    if (hadVerb &&
        kind == null &&
        (isNoun ||
            (subject == 'you' || subject == 'it') &&
                !const ['and', 'so', 'then', 'so_much_more=']
                    .contains(before) &&
                !(start > 1 &&
                    words[start - 2] == 'and' &&
                    before == words[0]) &&
                clauseOf(start - 1) == null)) {
      return null;
    }
    final person = isNoun ||
            isWhich ||
            subject == 'who' ||
            subject == 'what' &&
                start == 0 &&
                (_isPastForm(verb) || verb.endsWith('s'))
        ? '3'
        : !hadVerb && _isUs(words, start, nounEnd)
            ? '1pl'
            : persons[subject] as String?;
    if (person == null || before == 't') return null;
    // "I have a fever" is how I am, not what I do: I caught one.
    final isIll = size == 3 && (rules['ill'] as List).contains(words[at + 2]);
    if ((verb == 'have' || verb == 'has') &&
        at + 1 < words.length &&
        (words[at + 1] == 'a' || words[at + 1] == 'an') &&
        size < 3) {
      return null;
    }
    // "Did you see" and "where does your brother live": the helper stands before
    // the subject.
    final asks = helper.isNotEmpty || isFelt || isSeen
        ? -1
        : isNoun
            ? words
                .take(min(start, _askedWithin(words)))
                .toList()
                .indexWhere(asking.containsKey)
            : asking.containsKey(before)
                ? start - 1
                : -1;
    if (asks >= 0) {
      helper = asking[words[asks]] as String;
      isAsked =
          asks == 0 || words[asks - 1] == 'and' && words[asks] == words[0];
    }
    // "Have you eaten" and "has my father come".
    final isAskedDone = asks < 0 &&
        helper.isEmpty &&
        (rules['askingDone'] as List).contains(words[0]) &&
        (isNoun || start == 1) &&
        (_isPastForm(verb) ||
            (rules['sameInPast'] as List).contains(verb) ||
            (rules['doneAlike'] as List).contains(verb));
    if (isAskedDone) {
      helper = words[0];
      isAsked = true;
    }
    // "The house was built" is what was done to it.
    final toldTo = rules['toldTo'] as Map;
    final list = (toldTo['verbs'] as List).contains(verb)
        ? 'whom'
        : (toldTo['asked'] as List).contains(verb)
            ? 'from'
            : null;
    // "May I go" is كەتسەم بولامدۇ.
    if (helper == '' &&
        start == 1 &&
        !isNoun &&
        (subject == 'i' || subject == 'we') &&
        (rules['mayI'] as List).contains(words[0]) &&
        !denied &&
        !_isPastForm(verb) &&
        !verb.endsWith('ing')) {
      final lemma = _conjugateAs(entry, (rules['persons'] as Map)[subject],
          (one) => ['conditional', one]);
      if (lemma == null) return null;
      return (
        _inWords('$lemma ${rules['allowed']}', spoken(0), 'verb', entry.stem),
        null,
        false,
        false
      );
    }
    final whom = isNoun || size > 1 || list == null
        ? null
        : (toldTo[list] as Map)[subject];
    final given = ((rules['passive'] as Map)[helper] as List?)?.cast<String>();
    if (whom != null &&
        given != null &&
        !(asks < 0 && notAfter.contains(before))) {
      final lemma = conjugate(entry.stem, [
        ...given.take(given.length - 1),
        if (denied && !given.contains('negative')) 'negative',
        given.last,
        '3',
        if (isAsked) 'also-or-question',
      ]).firstOrNull;
      return lemma == null
          ? null
          : (
              _inWords('$whom $lemma', spoken(asks >= 0 ? asks : start), 'verb',
                  entry.stem),
              null,
              true,
              false
            );
    }
    final done = _wasDone(verb) &&
            (isNoun ||
                subject == 'it' ||
                subject == '=' ||
                !(rules['toSomeone'] as List).contains(verb))
        ? ((rules['passive'] as Map)[helper] as List?)?.cast<String>()
        : null;
    if (asks < 0 && !isWhich) {
      // "Which bus goes there" is a question of its own.
      final isOwn = isNoun && const ['which', 'whose'].contains(words[0]);
      final from = isNoun
          ? words.sublist(0, start).lastIndexWhere(notAfter.contains)
          : notAfter.contains(before)
              ? start - 1
              : -1;
      if (kind == null &&
          from >= (isNoun ? clauseEnd : 0) &&
          !(isOwn && from == 0)) {
        final clause = clauseOf(from);
        final had = done ??
            (helper.isNotEmpty
                ? ((rules[isDoing ? 'doing' : 'plain'] as Map)[helper] as List?)
                    ?.cast<String>()
                : isDoing
                    ? null
                    : <String>[]);
        if (clause == null ||
            had == null ||
            ['am', 'is', 'are', 'was', 'were', 'be'].contains(verb) &&
                !(at + 1 < words.length && _wasDone(words[at + 1]))) {
          return null;
        }
        return inClause(clause, from, had, person, isNoun ? null : subject);
      }
    }
    final isPast = _isPastForm(verb);
    List<String>? tags;
    // "He is afraid" is a state, and so is "not afraid".
    final states = rules['states'] as List;
    final isBuilt = done == null &&
        person == '3' &&
        size == 1 &&
        (_wasDone(verb) || states.contains(verb)) &&
        !(at + 1 < words.length && words[at + 1] == 'to') &&
        _builtHelper.hasMatch(helper) &&
        (isNoun || !(rules['toSomeone'] as List).contains(verb)) &&
        _objectVerbs.contains(entry.stem);
    final state = size > 1 && const ['am', 'is', 'are'].contains(verb)
        ? words[at + 1]
        : entry.meanings.any(
                    (meaning) => ' ${_bare(meaning)}'.contains('be $verb')) ||
                states.contains(verb) && !_objectVerbs.contains(entry.stem) ||
                verb == 'gone'
            ? verb
            : null;
    if (state != null && (state != verb || _stateHelper.hasMatch(helper))) {
      final isPast = helper.startsWith('w'), isNot = helper.endsWith('t');
      // "She is happy" is no more than خۇشال.
      if (entry.stem.endsWith(' بول') && !isPast) {
        if (person != '3' || isAsked || isNot || denied) return null;
        final adjective = entry.stem.substring(0, entry.stem.length - 4);
        return (
          _inWords(adjective, spoken(isNoun ? start + 1 : start), 'adjective',
              adjective),
          null,
          false,
          false
        );
      }
      tags = [
        if (isNot) 'negative',
        isPast || !states.contains(state) ? 'past' : 'present-future',
      ];
    } else if (done != null) {
      tags = done;
    } else if (isBuilt) {
      // "The house is built" is قۇرۇلغان, but "tea is sold here" is what happens.
      tags = [
        'passive',
        if (helper.endsWith('t')) 'negative',
        states.contains(verb) ? 'present-future' : 'past-perfect',
      ];
    } else if (isDoing || helper.isNotEmpty) {
      tags = ((rules[isDoing ? 'doing' : 'plain'] as Map)[helper] as List?)
          ?.cast<String>();
    } else if ((rules['sameInPast'] as List)
        .contains(verb.replaceFirst(_againOrWrongly, ''))) {
      // "I put the book there" is over, but "I put on shoes" may be what I do.
      final next = at + 1 < words.length ? words[at + 1] : '';
      final points = const ['a', 'an', 'it'].contains(next) ||
          ((_english['objects'] as Map)['pointers'] as List).contains(next) ||
          (_english['owners'] as Map).containsKey(next);
      tags = person == '3' && subject != 'they' ||
              subject != 'you' &&
                  points &&
                  !words.any(
                      const ['every', 'always', 'usually', 'often'].contains)
          ? ['past']
          : (rules['nowToo'] as List).contains(verb)
              ? ['present-future']
              : null;
    } else if (isNoun &&
        !isPast &&
        !words.sublist(max(0, nounFrom - 2), nounFrom).contains('and') &&
        !verb.endsWith('s') &&
        !words.sublist(nounFrom, start + 1).any((word) =>
            word.endsWith('s') && word != 'this' ||
            (_english['plurals'] as List).contains(word))) {
      // "Traitor, rebel" are two nouns: after one thing, a verb has its -s, but not after
      // "my father and my mother".
      return null;
    } else if (!['am', 'is', 'are', 'be'].contains(verb)) {
      tags = [isPast ? 'past' : 'present-future'];
    }
    if (isIll &&
        tags?.last == 'present-future' &&
        !RegExp('will|ll|going').hasMatch(helper)) {
      tags = [...tags!.take(tags.length - 1), 'past'];
    }
    if (tags == null) return null;
    if (denied && !tags.contains('negative')) {
      tags = [...tags.take(tags.length - 1), 'negative', tags.last];
    }
    if (kind == 'seen') {
      final had = tags;
      final lemma = _conjugateAs(
          entry,
          person,
          (_) => [
                ...had.take(had.length - 1),
                'participle',
                had.last == 'present-future' ? 'present-future' : 'past',
                'like',
              ]);
      final name = isNoun ? null : (rules['pronouns'] as Map)[subject];
      return lemma == null
          ? null
          : (
              _inWords([if (name != null) name, lemma].join(' '),
                  spoken(isNoun ? start + 1 : start), 'verb', entry.stem),
              null,
              done != null,
              false
            );
    }
    if (kind == 'facts' || kind == 'felt') {
      final before = tags.take(tags.length - 1);
      final isNow =
          tags.last == 'present-future' && !before.contains('progressive');
      final lemma = _conjugateAs(
          entry,
          person,
          (person) => [
                ...before,
                'participle',
                isNow ? 'present-future' : 'past',
                if (kind != 'felt') 'having-or-being',
                (reported['owners'] as Map)[person] as String,
                kind == 'felt' ? 'ablative' : 'accusative',
              ]);
      final from = isNoun
          ? start + 1
          : start > 0 && words[start - 1] == 'that'
              ? start - 1
              : start;
      final whose = isNoun ? null : (reported['whose'] as Map)[subject];
      return lemma == null
          ? null
          : (
              _inWords([if (whose != null) whose, lemma].join(' '),
                  spoken(from), 'verb', entry.stem),
              null,
              done != null,
              isNoun
            );
    }
    final isPresent = tags.last == 'present-future';
    final ends = tags;
    final lemma = _conjugateAs(
        entry,
        person,
        (person) => [
              ...ends,
              if (isAsked && isPresent) 'question',
              person,
              if (isAsked && !isPresent) 'also-or-question',
            ]);
    if (lemma == null) return null;
    final from = isNoun
        ? start + 1
        : isAskedDone || isWhich
            ? 0
            : (asks >= 0 ? asks : start);
    final isDone = done != null ||
        isBuilt ||
        size > 1 &&
            (verb == 'was' || verb == 'were') &&
            at + 1 < words.length &&
            _wasDone(words[at + 1]);
    final said = kind == 'thoughts' ? '$lemma ${reported['as']}' : lemma;
    return (
      _inWords(said, spoken(from), 'verb', entry.stem),
      null,
      isDone,
      false
    );
  }

  /// How far into a question its "do" may stand: "what time does the train leave".
  int _askedWithin(List<String> words) =>
      (((_english['told'] as Map)['reported'] as Map)['asks'] as List)
              .contains(words.firstOrNull)
          ? 6
          : 2;

  /// The words up to a verb that is a noun too: "in the shop" of "the man in the shop
  /// works here".
  List<String> _upToVerb(List<String> all, int at, int nounFrom) {
    final skip = _english['skip'] as List,
        nounToo = _english['nounToo'] as List;
    final asking = (_english['told'] as Map)['asking'] as Map;
    final isMany = all.sublist(nounFrom, at).any((word) =>
            word.endsWith('s') ||
            (_english['plurals'] as List).contains(word)) ||
        all.take(nounFrom).any(asking.containsKey);
    for (var i = at + 2; i < all.length; i++) {
      final word = all[i], isS = word.endsWith('s');
      if (nounToo.contains(isS ? word.substring(0, word.length - 1) : word) &&
          (isS || isMany) &&
          !skip.contains(all[i - 1]) &&
          !(i + 1 < all.length &&
              const ['of', 's', 'and'].contains(all[i + 1]))) {
        return all.sublist(0, i);
      }
    }
    return all;
  }

  /// In بېشى ئاغرىماق, to have a headache, the noun agrees with the person: بېشىم
  /// ئاغرىيدۇ.
  String? _conjugateAs(
      Entry entry, String person, List<String> Function(String) tagsFor) {
    if (person == '3' || !_isOwnNoun(entry)) {
      return conjugate(entry.stem, tagsFor(person)).firstOrNull;
    }
    // "To make (someone) angry" is about the anger of another.
    if (entry.meanings.any((meaning) => meaning.contains('someone'))) {
      return null;
    }
    const theirs = 'his-her-its-their';
    final words = entry.stem.split(' ');
    final at = words.indexWhere(
        (word) => analyze(word).firstOrNull?.tags.contains(theirs) ?? false);
    final noun = analyze(words[at]).first;
    final owners =
        ((_english['told'] as Map)['reported'] as Map)['owners'] as Map;
    final own = decline(noun.entry.stem, [
      for (final tag in noun.tags)
        tag == theirs ? owners[person] as String : tag,
    ]).firstOrNull;
    final lemma =
        conjugate(entry.stem, tagsFor(noun.tags.last == theirs ? '3' : person))
            .firstOrNull;
    if (own == null || lemma == null) return null;
    return [
      for (final (i, word) in lemma.split(' ').indexed) i == at ? own : word,
    ].join(' ');
  }

  /// In ئاچچىقى كەلمەك, to get angry, the noun would have to agree with the subject
  /// as well.
  bool _isOwnNoun(Entry entry) {
    final parts = entry.stem.split(' ');
    return parts.take(parts.length - 1).any((word) =>
        analyze(word).firstOrNull?.tags.contains('his-her-its-their') ?? false);
  }

  /// An answer with one more ending: ئاتام, my father, and ئاتامنىڭ.
  String? _withEnding(Entry entry, String tag) {
    if (entry.pos == 'numeral' && entry.lemma.contains(' ')) {
      return _endedLast(entry.lemma, tag);
    }
    // In ئۇلارنىڭ بىرى the last word has it.
    if (entry.pos == 'pronoun' &&
        entry.lemma.contains(' ') &&
        entry.lemma != entry.stem) {
      final names = entry.lemma.split(' '), last = names.removeLast();
      final made = _withEnding(
          _inWords(last, '', 'pronoun', entry.stem.split(' ').last), tag);
      return made == null ? null : [...names, made].join(' ');
    }
    final had = entry.lemma == entry.stem
        ? const <String>[]
        : analyze(entry.lemma)
            .where((reading) => reading.entry.stem == entry.stem)
            .firstOrNull
            ?.tags;
    return had == null ? null : decline(entry.stem, [...had, tag]).firstOrNull;
  }

  /// The first answer to each part of a sentence: the longest expressions that the
  /// dictionary has, then single words.
  List<Entry?> _partsKnown(List<String> words, {String? article}) {
    // "The bill please" is "please give me the bill" by now.
    if (words.firstOrNull == 'please') article = null;
    final objects = _english['objects'] as Map;
    final objectPointers = objects['pointers'] as List;
    // The ending that the verb before this gives its object, whether it can give, and
    // whether a "the" came after it.
    final none = _english['none'] as Map;
    String? takes;
    var gives = false, isPointed = false, takesAny = false;
    final followsThe = article != null && article != 'to';
    final definite = _english['definite'] as List;
    // Whether a passive came before, so that "by" says who did it, and whether a
    // "the" did, perhaps with an adjective between.
    var wasDone = false, isDefinite = article == 'the';
    // "She looks very tired" is how she seems, not what she looks at. And "too" is
    // "also" but for "too salty".
    final others = _english['beforeAdjective'] as Map;
    final degrees = _english['degrees'] as List;
    final beforeDoing = _english['beforeDoing'] as Map;
    String meant(int i) {
      final word = words[i];
      if (beforeDoing.containsKey(word) &&
          i + 1 < words.length &&
          words[i + 1].endsWith('ing') &&
          !_isKnown('$word ${words[i + 1]}'))
        return beforeDoing[word] as String;
      if (!others.containsKey(word) ||
          i + 1 == words.length ||
          _isKnown('$word ${words[i + 1]}')) return word;
      final next = degrees.contains(words[i + 1]) && i + 2 < words.length
          ? words[i + 2]
          : words[i + 1];
      return (_english['alsoHow'] as List).contains(next) ||
              _searchPhrase(next, next).firstOrNull?.pos == 'adjective'
          ? others[word] as String
          : word;
    }

    final all = [for (var i = 0; i < words.length; i++) meant(i)];
    final skip = _english['skip'] as List;
    final helpers = _english['helpers'] as Map;
    final modes = _english['modes'] as Map;
    final first = _english['first'] as Map;
    final being = _english['being'] as List;
    final answers = <Entry?>[], ands = <Entry>[];
    // What a "not", "can" or "must" before this does to the next verb, and where
    // it stood.
    String? mode;
    var place = 0, helpFrom = 0, helpTo = 0;
    // "Going to sleep" is about to do so, but "going to school" and "going to the
    // city" go there.
    bool isGoingToDo(int at) =>
        at < all.length &&
        (all[at] == 'have' ||
            all[at] == 'get' &&
                at + 1 < all.length &&
                _isKnown('get ${all[at + 1]}') ||
            !skip.contains(all[at]) &&
                !_isKnown('go to ${all[at]}') &&
                _searchPhrase('to ${all[at]}', all[at]).firstOrNull?.pos ==
                    'verb');
    final persons = (_english['told'] as Map)['persons'] as Map;
    final asking = (_english['told'] as Map)['asking'] as Map;
    final askingDone = (_english['told'] as Map)['askingDone'] as List;
    // The last verb and where it ended: "know" in "I know that he came".
    (String, int)? teller;
    final clauses = (_english['told'] as Map)['clauses'] as Map;
    // Where a noun that may be a subject ended, and where the answer for a "when" or
    // "after" stands.
    var nounEnd = -1, nounFrom = 0, clausePlace = -1;
    // Whether "have a headache" or "have breakfast" is one verb.
    bool hasDone(int at) => [4, 3, 2].any((size) {
          if (at + size > all.length) return false;
          final part = all.sublist(at, at + size).join(' ');
          return _isKnown(part) &&
              _searchPhrase('to $part', part).firstOrNull?.pos == 'verb';
        });
    // Whether a word that is also a verb is a thing here: "every watch", "this saw", "a big
    // fly" and "I like watches".
    bool isThingHere(int at, String? takes) {
      if (all[at].endsWith('ing')) return false;
      final rules = _english['thingAfter'] as Map, before = all[at - 1];
      final last = answers.lastOrNull;
      final isEnd = at + 1 == all.length ||
          being.contains(all[at + 1]) ||
          skip.contains(all[at + 1]) && !_isPronoun(all, at + 1);
      return (rules['always'] as List).contains(before) ||
          isEnd &&
              mode == null &&
              ((rules['atEnd'] as List).contains(before) ||
                  (rules['unlessPast'] as List).contains(before) &&
                      nounEnd != at - 1 &&
                      !_isPastForm(all[at]) ||
                  last?.pos == 'adjective' &&
                      !(at > 1 && being.contains(all[at - 2]))) ||
          takes == 'accusative' &&
              last?.pos == 'verb' &&
              all[at].endsWith('s') &&
              !all[at].endsWith('ss');
    }

    // "Been there" is about going, which "have been" is not.
    bool isDoneAt(int at) =>
        at < all.length &&
        (_isPastForm(all[at]) ||
            ((_english['told'] as Map)['sameInPast'] as List)
                .contains(all[at]) ||
            const ['come', 'become', 'run'].contains(all[at])) &&
        !(all[at] == 'been' &&
            at + 1 < all.length &&
            const ['there', 'here'].contains(all[at + 1]));
    String? helperAt(int start) => [
          for (final words in [4, 3, 2, 1])
            if (start + words <= all.length)
              all.sublist(start, start + words).join(' '),
        ]
            .where((words) =>
                helpers.containsKey(words) &&
                (!words.endsWith('going to') ||
                    isGoingToDo(start + words.split(' ').length)) &&
                (RegExp('^(will|ll|won|would|would_it|wouldn|d|must|may|might) ')
                        .hasMatch(words) ||
                    !(words.endsWith(' have') &&
                        hasDone(start + words.split(' ').length - 1))) &&
                // "He must have come", but "you must have a ticket".
                (!RegExp(r'^(will|ll|won|would|would_it|wouldn|d|must|may|might)( not| t)? (have|ve)$')
                        .hasMatch(words) ||
                    isDoneAt(start + words.split(' ').length)) &&
                // "In May" and "the might" are things.
                (words != 'may' && words != 'might' ||
                    start + 1 < all.length &&
                        (nounEnd == start ||
                            start > 0 && persons.containsKey(all[start - 1]))))
            .firstOrNull;
    // Whether a helper that begins in this part goes on after it, as "need to"
    // does after "I need".
    bool cutsHelper(int from, int to) => [
          for (var i = from; i < to; i++)
            i + (helperAt(i)?.split(' ').length ?? 0),
        ].any((end) => end > to);
    // Whether a "do" is a verb, as in "he did it" and "what do you do".
    final didIt = (_english['told'] as Map)['didIt'] as Map;
    // Whether a "does it" asks of a verb: "does it hurt".
    bool asksOfIt(int at) =>
        at + 2 < all.length &&
        all[at + 1] == 'it' &&
        const ['do', 'does', 'did'].contains(all[at]) &&
        !(_english['skip'] as List).contains(all[at + 2]) &&
        _searchPhrase('to ${all[at + 2]}', all[at + 2]).firstOrNull?.pos ==
            'verb';
    bool isDone(int at) {
      if (!(didIt['words'] as List).contains(all[at])) return false;
      final next = at + 1 < all.length ? all[at + 1] : null;
      if (at == 0) {
        return next == 'it' && !asksOfIt(at) ||
            all.length == 2 && (next == 'this' || next == 'that');
      }
      if (all[at - 1] == 'who' &&
          at + 2 == all.length &&
          const ['it', 'this', 'that'].contains(next)) {
        return true;
      }
      if (!persons.containsKey(all[at - 1]) &&
          nounEnd != at &&
          mode == null &&
          !(didIt['after'] as List).contains(all[at - 1])) {
        return false;
      }
      final reported = (_english['told'] as Map)['reported'] as Map;
      // "What did you do yesterday" and "who did this".
      if (all[at] == 'do' &&
          all.take(at).any((reported['asks'] as List).contains) &&
          (mode != null ||
              all.take(at).any((word) =>
                  (didIt['words'] as List).contains(word) ||
                  word != 'to' && (didIt['after'] as List).contains(word)))) {
        return true;
      }
      // "What kind of books does your father read" asks about reading.
      if (next != null &&
          next != 'it' &&
          all.take(at).any((reported['asks'] as List).contains)) {
        return false;
      }
      if (next == null) {
        return mode != null || all.any((reported['asks'] as List).contains);
      }
      return (didIt['before'] as List).contains(next) ||
          (_english['owners'] as Map).containsKey(next) ||
          !skip.contains(next) &&
              !persons.containsKey(next) &&
              const ['noun', 'pronoun']
                  .contains(_searchPhrase('to $next', next).firstOrNull?.pos);
    }

    void standsAlone() {
      final alone = (modes[mode] as Map)['alone'] as String?;
      if (alone != null) {
        answers.insert(place,
            alone.isEmpty ? null : _searchPhrase(alone, alone).firstOrNull);
      }
    }

    // "I saw the man" is about him; in "I know the man came", he came.
    // "I bought a car this year" says when.
    bool isThisYear(int at) =>
        at + 1 < all.length &&
        all[at] == 'this' &&
        (_english['spans'] as List).contains(all[at + 1]);
    bool endsHere(int at) =>
        at >= all.length ||
        isThisYear(at) ||
        !(being.contains(all[at]) ||
            all[at] != 'to' &&
                !(all[at] == 'not' &&
                    at + 1 < all.length &&
                    all[at + 1] == 'to') &&
                ((_english['told'] as Map)['between'] as List)
                    .contains(all[at]) ||
            (_english['irregular'] as Map).containsKey(all[at]) ||
            all[at].endsWith('ed') ||
            all[at].endsWith('s'));
    bool isAnd(int at) => at < all.length && all[at] == 'and';
    // "Show me the book" and "I gave my brother a book" name first who gets it.
    // Something more is given in "give the man that book", but not in "the car that my
    // father bought".
    // "Everything" that a clause describes, in "tell me everything he said".
    bool isAnything(int at) =>
        at >= 0 && RegExp(r'^(every|some|any)thing=$').hasMatch(all[at]);
    bool opensClause(int at) =>
        all[at] == 'that' &&
        at + 1 < all.length &&
        (isAnything(at - 1) ||
            !all.take(at).any((word) =>
                word.startsWith('show') ||
                ((_english['relative'] as Map)['notAfter'] as List)
                    .contains(word))) &&
        (((_english['told'] as Map)['persons'] as Map)
                .containsKey(all[at + 1]) ||
            (_english['owners'] as Map).containsKey(all[at + 1]));
    bool isGiven(int at) =>
        at < all.length &&
        !opensClause(at) &&
        !isThisYear(at) &&
        (const [
              'a',
              'an',
              'the',
              'some',
              'everything',
              'everything=',
              'something='
            ].contains(all[at]) ||
            objectPointers.contains(all[at]) ||
            (_english['owners'] as Map).containsKey(all[at]));
    // The same entry, written with an ending.
    Entry spelled(Entry entry, String lemma) {
      final written =
          _inWords(lemma, entry.meanings.first, entry.pos, entry.stem);
      return Entry(
          pos: written.pos,
          lemma: written.lemma,
          latin: written.latin,
          ipa: written.ipa,
          stem: written.stem,
          meanings: entry.meanings,
          uncertain: false);
    }

    Entry asObject(Entry entry, int end) {
      final lemma = _withEnding(
          entry, isGiven(end) && takes != 'ablative' ? 'dative' : takes!);
      return lemma == null ? entry : spelled(entry, lemma);
    }

    // The verb before, where it ended, and who is between, with the place among the
    // answers: "want" in "want to go", with "him" in "want him to go".
    (String, int, String?, int?, Entry?)? ruler;
    // "I want my son to come" is about his coming: ئوغلۇمنىڭ كېلىشىنى.
    Entry? ownerOf(Entry? entry, int from, int end) {
      if (ruler == null ||
          entry == null ||
          ruler.$2 != from &&
              !(ruler.$2 == from - 1 && all[from - 1] == 'the') ||
          end >= all.length ||
          (all[end] == 'not' && end + 1 < all.length
                  ? all[end + 1]
                  : all[end]) !=
              'to' ||
          !['wishes', 'others'].any((kind) =>
              ((_english['ruled'] as Map)[kind] as List).contains(ruler!.$1))) {
        return null;
      }
      final others = (_english['ruled'] as Map)['others'] as List;
      final lemma = others.contains(ruler.$1)
          ? entry.lemma
          : _withEnding(entry, 'genitive');
      return lemma == null ? null : spelled(entry, lemma);
    }

    // Whether a "whose" came before, and the ending of the object before an "and":
    // "sell the house and the car" sells both.
    var isOwned = false;
    String? joined;
    // "Close the window" and "please sit" are orders, but "wash clothes" may only name
    // what is done.
    var wasOrder = false;
    bool pointsAt(int at) =>
        at < all.length &&
        (objectPointers.contains(all[at]) ||
            (_english['owners'] as Map).containsKey(all[at]) ||
            (objects['pronouns'] as Map).containsKey(all[at]));
    bool isOrdered(int at, int size) {
      final next = at + size;
      if (article == 'to' ||
          followsThe ||
          _isPastForm(all[at]) ||
          _noOrder.hasMatch(all[at])) {
        return false;
      }
      if (wasOrder && const ['and', 'or'].contains(all[at - 1])) return true;
      if (!all.take(at).every((word) => word == 'please')) return false;
      // "Sit down and eat", though "to sit and eat" is no command.
      if (next + 1 < all.length &&
          all[next] == 'and' &&
          !skip.contains(all[next + 1]) &&
          _searchPhrase('to ${all[next + 1]}', all[next + 1])
                  .firstOrNull
                  ?.pos ==
              'verb') {
        return true;
      }
      return at > 0 ||
          all.last == 'please' ||
          // "Stop here" and "come tomorrow".
          next < all.length &&
              all[at] != 'out' &&
              (_english['orderedAt'] as List).contains(all[next]) ||
          pointsAt(next) ||
          size > 1 && pointsAt(next - 1) ||
          next < all.length &&
              ((none['words'] as List).contains(all[next]) ||
                  ((_english['withEnding'] as Map).containsKey(all[next]) ||
                          (_english['relations'] as Map)
                              .containsKey(all[next])) &&
                      pointsAt(next + 1));
    }

    // The clause that began last, as in "the man who": where, the place of its noun
    // among the answers and in the words, and whether it has no "who". Then where the
    // last of those ended.
    (int, int, int, bool)? relative;
    var clauseEnd = 0;
    final whom = _english['whom'] as Map;
    // Whether a person comes next, and no clause about one: "him", "my father" and "the
    // man who came", but not "the man came".
    bool isSomeoneAt(int at) {
      bool isLast(int at) =>
          at >= all.length || (whom['after'] as List).contains(all[at]);
      if (at >= all.length) return false;
      if (((_english['objects'] as Map)['pronouns'] as Map)
          .containsKey(all[at])) {
        return all[at] != 'it' && isLast(at + 1);
      }
      // "We know each other"
      if (all[at] == 'each' && at + 1 < all.length && all[at + 1] == 'other') {
        return true;
      }
      final first = at +
          (const ['a', 'an', 'the'].contains(all[at]) ||
                  (_english['pointers'] as List).contains(all[at]) ||
                  (_english['owners'] as Map).containsKey(all[at])
              ? 1
              : 0);
      // "My brother's friend"
      final from =
          first + (first + 1 < all.length && all[first + 1] == 's' ? 2 : 0);
      return from < all.length &&
          isLast(from + 1) &&
          (((_english['aged'] as Map)['people'] as List).contains(all[from]) ||
              !skip.contains(all[from]) &&
                  _searchPhrase(all[from], all[from]).firstOrNull?.pos ==
                      'name');
    }

    // Whether the verb here has a "who" before it as its object: "who did you see" and
    // "I know who to ask".
    bool hasWho(int at) {
      const who = ['who', 'whom'];
      return (at + 1 == all.length ||
              at + 1 < all.length &&
                  (_english['times'] as List).contains(all[at + 1])) &&
          (who.contains(all[0]) &&
                  all.length > 1 &&
                  (whom['asks'] as List).contains(all[1]) ||
              at > 1 && who.contains(all[at - 2]) && all[at - 1] == 'to');
    }

    // "He opened the door" is ئاچتى, but "the door opened" ئېچىلدى: the verb of the two
    // that fits.
    Entry turned(Entry entry, int at) {
      final turns = _english['turns'] as Map, told = _english['told'] as Map;
      final pair = (turns['pairs'] as Map)
          .entries
          .where((pair) => pair.key == entry.stem || pair.value == entry.stem)
          .firstOrNull;
      final next = at + 1 < all.length ? all[at + 1] : null;
      if (pair == null || next == 'to') return entry;
      final objects = _english['objects'] as Map;
      final isObject = next != null &&
          !(turns['noObject'] as List).contains(next) &&
          !(_english['times'] as List).contains(next) &&
          !next.endsWith('ing') &&
          ((_english['beforeThing'] as List).contains(next) ||
              (objects['pronouns'] as Map).containsKey(next) ||
              (objects['pointers'] as List).contains(next) ||
              !skip.contains(next) && _nounAt(all, at + 1, true) != null);
      var start = at - 1;
      while (start >= 0 &&
          ((told['between'] as List).contains(all[start]) ||
              (told['adverbs'] as List).contains(all[start]))) {
        start--;
      }
      final still = turns['being'] as List;
      final isPast = _isPastForm(all[at]) ||
          (told['sameInPast'] as List).contains(all[at]);
      // "The door is open" and "is the door open" are about ئوچۇق.
      final isStill = !isPast &&
          !all[at].endsWith('ing') &&
          (all.sublist(start + 1, at).any(still.contains) ||
              at > 0 &&
                  still.contains(all[0]) &&
                  (nounEnd == at || at == 2 && persons.containsKey(all[1])));
      if (isStill) {
        return _searchPhrase(all[at], all[at])
                .where((other) => other.pos == 'adjective')
                .firstOrNull ??
            entry;
      }
      // "The door was opened", and "the door that he opened".
      final isPassive = at > 0 && being.contains(all[at - 1]) && isPast;
      final link = relative?.$1, isOfIt = link != null && at > link + 1;
      final isItself = !isObject &&
          !isPassive &&
          !isOfIt &&
          start >= 0 &&
          ((turns['oneself'] as List).contains(pair.value) ||
              nounEnd == start + 1 ||
              all[start] == 'it' ||
              all[start] == '=' ||
              link != null);
      final stem = isObject || isPassive || isOfIt
          ? pair.key as String
          : isItself
              ? pair.value as String
              : entry.stem;
      if (stem == entry.stem) return entry;
      return [
        ..._searchPhrase('to ${all[at]}', all[at]),
        ...lookup(conjugate(stem, ['infinitive']).first),
      ].firstWhere((other) => other.stem == stem, orElse: () => entry);
    }

    final links = _english['relative'] as Map;
    for (var at = 0; at < all.length;) {
      Entry? found;
      if (_beyondAt(all, at) case (final words, final entry)) {
        answers.add(entry);
        at += words;
        continue;
      }
      // "Neither he nor I" names both.
      if (at > 0 &&
          (persons.containsKey(all[at]) ||
              (objects['pronouns'] as Map).containsKey(all[at])) &&
          (const ['neither', 'nor=', 'either'].contains(all[at - 1]) ||
              all[at - 1] == 'or' && all.contains('either')) &&
          (at + 1 == all.length ||
              const ['or', 'nor='].contains(all[at + 1]) ||
              all[at - 1] == 'nor=' && persons.containsKey(all[at + 1]))) {
        answers.add(_searchPhrase(all[at], all[at]).firstOrNull);
        at++;
        continue;
      }
      // "I told my father that he came" tells what "I told him that he came" does.
      if (teller case (final stem, final end)
          when !isAnything(at - 1) &&
              (all[at] == 'that' ||
                  (((_english['told'] as Map)['reported'] as Map)['asks']
                          as List)
                      .contains(all[at])) &&
              nounEnd == at &&
              nounFrom >= end &&
              (((_english['told'] as Map)['reported'] as Map)['toSomeone']
                      as List)
                  .contains(stem) &&
              all
                  .sublist(end, nounFrom)
                  .every((_english['beforeThing'] as List).contains)) {
        teller = (stem, at);
      }
      if (const ['noun', 'name', 'pronoun'].contains(answers.lastOrNull?.pos) &&
          (isAnything(at - 1) ||
              !all.take(at).any((links['notAfter'] as List).contains))) {
        final isLink = (links['words'] as List).contains(all[at]) &&
            at + 1 < all.length &&
            !skip.contains(all[at - 1]);
        // "The book I bought", but not "the day he came".
        final isBare = !isLink &&
            nounEnd == at &&
            persons.containsKey(all[at]) &&
            !(_english['spans'] as List).contains(all[at - 1]) &&
            (article == 'the' && nounFrom == 0 ||
                all[nounFrom] == 'the' ||
                nounFrom > 0 && all[nounFrom - 1] == 'the' ||
                answers.length > 1 &&
                    answers[answers.length - 2]?.pos == 'adjective' &&
                    (nounFrom > 1
                        ? all[nounFrom - 2] == 'the'
                        : nounFrom == 1 && article == 'the'));
        if (isLink || isBare) {
          relative =
              (isLink ? at : at - 1, answers.length - 1, nounFrom, isBare);
        }
        if (isLink) {
          at++;
          continue;
        }
      }
      // "The man who has a car" is ماشىنىسى بار ئادەم.
      if (relative case (final link, final place, final from, false)
          when at == link + 1 &&
              const ['have', 'has', 'had'].contains(all[at])) {
        if (_hasThing(['they', 'have', ...all.sublist(at + 1)], 0)
            case (final words, final entry)) {
          final end = at + words - 1;
          answers.insert(
              place,
              _inWords(entry.lemma, _asSaid(all.sublist(at - 1, end)),
                  'adjective', entry.stem));
          nounFrom = from;
          at = nounEnd = clauseEnd = end;
          relative = null;
          takes = null;
          gives = false;
          continue;
        }
      }
      if (_dated(all, at) ?? _timed(all, at) ?? _likened(all, at)
          case (final size, final entries)) {
        answers.addAll(entries);
        at += size;
        nounEnd = clausePlace = -1;
        takes = null;
        gives = false;
        continue;
      }
      if (_manyTimes(all, at) case (final words, final isAs, final entry)) {
        answers.add(entry);
        at += words;
        // "Twice as big as this" is twice bigger than it.
        final as = isAs ? all.indexOf('as', at) : -1;
        if (as >= 0 && as <= at + 2) all[as] = 'than';
        takes = null;
        gives = false;
        continue;
      }
      // "It is mine" is مېنىڭكى and "a friend of mine" دوستۇم, but "the gold mine" is a
      // thing.
      final mine = _english['mine'] as Map, mineWords = mine['words'] as Map;
      final isLast = at + 1 == all.length;
      final isMine = mineWords.containsKey(all[at]) &&
          (at == 0
              ? !isLast && being.contains(all[1]) && article == null
              : !_article.hasMatch(all[at - 1]) &&
                  (skip.contains(all[at - 1]) ||
                      answers.lastOrNull?.pos == 'verb') &&
                  (isLast || all[at] != 'his' && skip.contains(all[at + 1])));
      if (isMine) {
        final last = answers.lastOrNull;
        final owned =
            at > 0 && all[at - 1] == 'of' && last?.pos == 'noun' ? last : null;
        final lemma = owned == null
            ? null
            : decline(owned.stem, [
                if (at > 1 && (_nounAt(all, at - 2, true)?.$3 ?? false))
                  'plural',
                (mine['owners'] as Map)[all[at]] as String,
              ]).firstOrNull;
        final word = '${mineWords[all[at]]}${mine['ending']}';
        if (lemma != null) {
          answers.last = _inWords(
              lemma, '${all[at - 2]} of ${all[at]}', 'noun', owned!.stem);
        } else {
          final ending = (mine['endings'] as Map)[takes] ??
              (isLast && being.contains(all[0]) ? mine['asks'] : '');
          answers.add(_inWords('$word$ending', all[at], 'pronoun', word));
        }
        nounFrom = at;
        at++;
        nounEnd = at;
        takes = null;
        gives = false;
        continue;
      }
      if (mode == null) {
        final after = nounEnd == at
            ? _afterNoun(_anew(words, nounFrom, teller) ?? words, at)
            : null;
        final owner = answers.lastOrNull;
        if (after != null && after.$3 && owner != null) {
          // "My father needs a car" is ئاتامغا ماشىنا كېرەك.
          final isNeed = words
              .sublist(at, at + after.$1)
              .any((word) => word.startsWith('need'));
          final whose = _withEnding(owner, isNeed ? 'dative' : 'genitive');
          if (whose != null) {
            final named = _asSaid(words.sublist(nounFrom, at));
            answers.last = _inWords(
                whose,
                isNeed ? named : "$named's".replaceFirst(RegExp(r"s's$"), "s'"),
                owner.pos,
                owner.stem);
          }
        }
        if (after != null) {
          if (after.$4 && clausePlace >= 0) answers.removeAt(clausePlace);
          answers.add(after.$2);
          at += after.$1;
          nounEnd = clausePlace = -1;
          continue;
        }
        if (_hasThing(words, at) ?? _isThing(words, at)
            case (final size, final entry)) {
          if (at > 0 &&
              const ['when', 'even_if'].contains(all[at - 1]) &&
              clausePlace >= 0) {
            answers.removeAt(clausePlace);
          }
          answers.add(entry);
          at += size;
          nounEnd = clausePlace = -1;
          continue;
        }
      }
      if (at > 0 &&
          at + 2 < all.length &&
          all[at] == 'about' &&
          all[at + 1] == 'to' &&
          being.contains(all[at - 1]) &&
          !skip.contains(all[at + 2])) {
        at += 2;
        continue;
      }
      // "He works", "is cooking" and "can work" ask for a verb.
      final before = at > 0 ? all[at - 1] : '';
      // A verb in -ed right after its subject, as in "I cooked".
      final hasCooked = all[at].endsWith('ed') &&
          (persons.containsKey(before) || relative != null && nounEnd == at) &&
          !(_english['irregular'] as Map).containsKey(all[at]);
      final isDoing = all[at].endsWith('ing') &&
          (mode == 'be'
              ? !_article.hasMatch(before)
              : being.contains(before) ||
                  beforeDoing.containsKey(before) ||
                  at > 1 &&
                      ((_english['gerunds'] as Map)['after'] as Map)
                          .containsKey(before) &&
                      ((_english['gerunds'] as Map)['words'] as List)
                          .contains(all[at - 2]) ||
                  before == 's' && at > 1 && persons.containsKey(all[at - 2]) ||
                  clauses.containsKey(before) &&
                      (clauses[before] as Map)['person'] != true);
      // "Does your father work" asks for a verb after the noun.
      final isAsked = nounEnd == at &&
          (askingDone.contains(all[0]) ||
              all.take(_askedWithin(all)).any(
                  (word) => asking.containsKey(word) && !being.contains(word)));
      // "It will work" is about working, not about work.
      final saidAdverbs = (_english['told'] as Map)['adverbs'] as List;
      var will = at - 1;
      while (will > 0 && saidAdverbs.contains(all[will])) {
        will--;
      }
      final isToCome = will >= 0 &&
          const ['will', 'would', 'll'].contains(all[will]) &&
          (will > 0 && persons.containsKey(all[will - 1]) ||
              nounEnd == will ||
              nounEnd == at);
      // Where "to" or "not to" begins.
      final denied = at > 1 && all[at - 2] == 'not' ? at - 2 : at - 1;
      final isWished = before == 'to' &&
          at > 1 &&
          ((_english['wishes'] as List).contains(all[at - 2]) ||
              denied > 1 &&
                  ((_english['objects'] as Map)['pronouns'] as Map)
                      .containsKey(all[denied - 1]) &&
                  ((_english['opposite'] as Map)['asksTo'] as List)
                      .contains(all[denied - 2]) ||
              ruler?.$2 == denied && ruler?.$5 != null);
      // "The woman left" and "she had already left" are no "left hand".
      final timed = _english['timed'] as Map;
      final isGone = all[at] == timed['gone'] &&
          (nounEnd == at || (timed['goneAfter'] as List).contains(before));
      final isActed = _isActedOn(all, at);
      // "Too hot to drink" and "ready to work" are about doing so.
      final leads = _english['leads'] as Map, led = answers.lastOrNull;
      final isLed = at > 0 &&
          all[at - 1] == 'to' &&
          led?.pos == 'adjective' &&
          (words.contains('too') &&
                  answers.length > 1 &&
                  answers[answers.length - 2]?.lemma == leads['very'] ||
              words.contains('enough') ||
              (leads['plain'] as List).contains(led!.stem) ||
              (leads['dative'] as List).contains(led.stem) ||
              (leads['moved'] as List).contains(led.stem));
      final asksVerb = isLed ||
          isActed != null ||
          isDoing ||
          isWished ||
          isAsked ||
          isGone ||
          isToCome ||
          at > 2 &&
              before == 'not' &&
              persons.containsKey(all[at - 2]) &&
              asking.containsKey(all[at - 3]) &&
              !being.contains(all[at - 3]) ||
          (mode == null
              ? (_english['subjects'] as List).contains(before) &&
                      !(saidAdverbs.contains(all[at]) && at + 1 < all.length) ||
                  at > 1 &&
                      (_english['subjects'] as List).contains(all[at - 2]) &&
                      saidAdverbs.contains(before)
              : mode != 'be' && mode != 'have');
      final asked = asksVerb ? 'to ' : '';
      var size = all.length - at < 6 ? all.length - at : 6;
      for (; size > 1; size--) {
        final part = all.sublist(at, at + size), phrase = part.join(' ');
        if (part.every(skip.contains) &&
                !_formsOf(phrase).any(first.containsKey) ||
            helpers.containsKey(phrase) ||
            phrase == 'got to' && isGoingToDo(at + 2) ||
            cutsHelper(at + 1, at + size) ||
            _hidesCompared(all, at + size - 1, phrase)) continue;
        // "You speak very well" is no "very well, I will".
        if (answers.lastOrNull?.pos == 'verb' &&
            (_english['apart'] as List).contains(phrase)) {
          continue;
        }
        // "I know him" is about knowing him, though "I know" is a phrase.
        if ((_english['notWhole'] as List).cast<String>().any((opening) =>
            '$phrase '.startsWith('$opening ') &&
            _isObjectOnly(all, at + opening.split(' ').length))) {
          continue;
        }
        // "He came here" and "I look at you" are no orders: "come here!"
        final opposite = _english['opposite'] as Map;
        if (at > 0 &&
            (persons.containsKey(before) ||
                at > 1 &&
                    persons.containsKey(all[at - 2]) &&
                    ((_english['told'] as Map)['adverbs'] as List)
                        .contains(before) ||
                nounEnd == at ||
                const ['to', 't', 'not'].contains(before) ||
                (opposite['helpers'] as List).contains(before)) &&
            !(before == 'you' &&
                at > 1 &&
                (opposite['requests'] as List).contains(all[at - 2])) &&
            _searchPhrase(phrase, phrase).firstOrNull?.pos == 'interjection' &&
            (_searchPhrase('to ${all[at]}', all[at]).firstOrNull?.pos ==
                    'verb' ||
                _isPastForm(all[at]))) {
          continue;
        }
        // "Write it" is no "write it down for me", and "I have stopped it" no "stop it!"
        if (((_english['actedOn'] as Map)['whom'] as List)
                .contains(all[at + 1]) &&
            (size == 2 &&
                    !_isExact(phrase) &&
                    !skip.contains(all[at]) &&
                    _searchPhrase('to ${all[at]}', all[at]).firstOrNull?.pos ==
                        'verb' ||
                isActed != null && at > 0)) {
          continue;
        }
        // "After drinking water" is about doing so.
        if (size == 2 &&
            ((_english['told'] as Map)['clauses'] as Map).containsKey(before) &&
            part[0].endsWith('ing') &&
            _searchPhrase(phrase, phrase).firstOrNull?.pos == 'noun' &&
            _doneVerb(part[0], 1) != null) {
          continue;
        }
        // "Without eating" is no "without eating or drinking".
        if (size == 2 &&
            _isUndoing(part) &&
            !(_searchPhrase(phrase, phrase)
                    .firstOrNull
                    ?.meanings
                    .contains(phrase) ??
                false)) {
          continue;
        }
        // "Does it hurt" is about hurting, though "he did it" is about doing.
        if (size == 2 && asksOfIt(at)) continue;
        // "Who is that man" asks of the man.
        if (at + size < all.length &&
            (timed['whole'] as List).contains(phrase) &&
            !(_english['skip'] as List).contains(all[at + size]) &&
            !(_english['times'] as List).contains(all[at + size])) {
          continue;
        }
        // "Come in two days" is no "come in".
        if (part.last == 'in' &&
            at + size + 1 < all.length &&
            _count(all[at + size]) > 0 &&
            (_english['spans'] as List).contains(all[at + size + 1])) {
          continue;
        }
        // "Where to buy bread" is about a place, not about where it goes.
        if (phrase == 'where to' && at + size < all.length) continue;
        // "I know nobody" is no "I know".
        if (persons.containsKey(all[at]) &&
            _isDenied(all, at) &&
            !_isExact(all.join(' ')) &&
            !part.any((none['words'] as List).contains)) {
          continue;
        }
        // Nor is "is being built" about being.
        if (part[1] == 'being' && being.contains(part[0])) continue;
        // "Who lives here is" is no "here is".
        if ((at > 0 && part[0] == 'here' ||
                part[0] == 'where' && size < all.length) &&
            being.contains(part[1])) {
          continue;
        }
        // "He was given" is about him, not about giving.
        if (size == 2 && (part[0] == 'was' || part[0] == 'were')) {
          final toldTo = (_english['told'] as Map)['toldTo'] as Map;
          if ((toldTo['whom'] as Map).containsKey(before) &&
              (toldTo['verbs'] as List).contains(part[1])) {
            continue;
          }
        }
        // "The king's son" is not about "king's".
        if (part.last == 's' && at + size < all.length && !_isExact(phrase)) {
          continue;
        }
        // "Was reading" is no form of "to be read", nor is there "you see" in "did
        // you see".
        if (being.contains(part[0]) &&
                part[1].endsWith('ing') &&
                !_isExact(phrase) ||
            (asking.containsKey(before) ||
                    at == 1 && askingDone.contains(all[0])) &&
                persons.containsKey(all[at])) {
          continue;
        }
        // "The man's name" is no name, though "a man's name" is said of many.
        if (size == 3 &&
            part[1] == 's' &&
            (at == 0 ? article == 'the' : before == 'the') &&
            _searchPhrase(phrase, phrase).firstOrNull?.pos == 'name') {
          continue;
        }
        // "Talk about it" is about "it".
        if (part.last == 'about' &&
            at + size < all.length &&
            (objects['pronouns'] as Map).containsKey(all[at + size])) {
          continue;
        }
        // "He is about to come" is said in one word.
        if (part.last == 'to' &&
            part[size - 2] == 'about' &&
            at + size < all.length &&
            !skip.contains(all[at + size])) {
          continue;
        }
        // "If you see it" is no "you see".
        if (size == 2 &&
            persons.containsKey(all[at]) &&
            ((_english['told'] as Map)['clauses'] as Map).containsKey(before) &&
            !const ['verb', null]
                .contains(_searchPhrase(phrase, phrase).firstOrNull?.pos)) {
          continue;
        }
        // "I have been ill for three days" is no "I fell ill": ئاغرىپ قالدىم.
        if (all[at] == 'i' &&
            size > 1 &&
            all[at + 1] == 'am' &&
            all.contains('since') &&
            _searchPhrase(phrase, phrase).firstOrNull?.pos == 'interjection') {
          continue;
        }
        // "He thinks I am ill" is not what I say either.
        if (at > 0 &&
            all[at] == 'i' &&
            size > 1 &&
            all[at + 1] == 'am' &&
            const ['think', 'thinks', 'thought', 'believe', 'believes']
                .contains(before == 'that' && at > 1 ? all[at - 2] : before) &&
            !all.take(at).contains('i') &&
            _searchPhrase(phrase, phrase).firstOrNull?.pos == 'interjection') {
          continue;
        }
        // "She cooked rice" is not about cooked rice.
        if (hasCooked &&
            _searchPhrase(phrase, phrase).firstOrNull?.pos == 'noun') {
          continue;
        }
        // "He likes this song" and "I really like this song" are about liking it.
        if (part.length > 1 &&
            (_english['pointers'] as List).contains(part[1]) &&
            ((_english['likings'] as List).contains(part[0]) ||
                part[0] == 'like' &&
                    at > 1 &&
                    (_english['beforeLike'] as List).contains(before) &&
                    persons.containsKey(all[at - 2]))) {
          continue;
        }
        // "I like this song" is not about songs like this.
        if (part[0] == 'like' &&
            (persons.containsKey(before) ||
                nounEnd == at ||
                at > 1 &&
                    (before == 'not' || before == 't') &&
                    asking.containsKey(
                        all[at - 2].replaceFirst(RegExp(r'n$'), '')) &&
                    !being.contains(all[at - 2])) &&
            (_english['pointers'] as List).contains(part[1]) &&
            (at + 2 == all.length || !skip.contains(all[at + 2]))) {
          continue;
        }
        found = _isKnown(phrase)
            ? _searchPhrase(asked + phrase, phrase).firstOrNull
            : _searchNumber(phrase).firstOrNull ??
                (at > 0 && all[at - 1] == 'from'
                    ? null
                    : _searchAmount(phrase).firstOrNull) ??
                _searchCounted(phrase);
        // "It will rain" is about raining.
        if (found == null &&
            !part.indexed.any((one) =>
                (one.$2 == 'will' || one.$2 == 'would') &&
                at + one.$1 > 0 &&
                persons.containsKey(all[at + one.$1 - 1])) &&
            !_between.contains(part.first) &&
            !_between.contains(part.last)) {
          found = _searchLoosely(phrase).firstOrNull;
        }
        // "He is calling the police" is no "call the police!"
        if (at > 0 &&
            size > 1 &&
            found?.pos == 'interjection' &&
            (part[0].endsWith('ing') ||
                !skip.contains(part[0]) &&
                    (RegExp(r'(ed|[^s]s)$').hasMatch(part[0]) ||
                        _isPastForm(part[0]))) &&
            !found!.meanings.any(
                (meaning) => meaning.toLowerCase().startsWith('${part[0]} '))) {
          found = null;
        }
        // "I want a clean house" is not about cleaning it.
        if (size == 2 && found?.pos == 'verb' && _isTooSo(all, at))
          found = null;
        if (size == 2 &&
            found?.pos == 'verb' &&
            (at == 0
                ? followsThe
                : (_english['beforeThing'] as List).contains(before) ||
                    _count(before) > 1) &&
            _isSoAt(all, at)) {
          found = null;
        }
        // "Whose name is this" is no "my name is".
        if (size == 2 &&
            found?.pos == 'interjection' &&
            being.contains(part[1]) &&
            !_isExact(phrase) &&
            _nounAt(all, at, true)?.$2 == 1) {
          found = null;
        }
        // "I have filled it" is no "have one's fill".
        if (found != null &&
            found.meanings.any(_isHaving) &&
            _isActedOn(all, at + 1) == 'had') {
          found = null;
        }
        // "She opened the letter" is about opening it, no "open letter".
        if (found != null && _isVerbTheThing(part, found)) found = null;
        if (found?.pos == 'verb' && _belongsToNext(all, at, size)) found = null;
        if (found != null) break;
      }
      // "In my house" is one answer, but "in the morning" and "at last" have their
      // own.
      // "Go to the city" leaves its "to" to the city: شەھەرگە.
      if (found?.pos == 'verb' &&
          size > 1 &&
          (all[at + size - 1] == 'to' || all[at + size - 1] == 'from') &&
          at + size < all.length &&
          _ended(all, at + size - 1) != null) {
        size--;
      }
      final after = at + 1 < all.length ? all[at + 1] : null;
      if (!(found != null && size > 1)) {
        if ((none['any'] as Map)[all[at]] case final List any) {
          final isDenied = _isDenied(all, at, isNot: true);
          final isQuestion = asking.containsKey(all[0]) && !isDenied;
          if (isQuestion || isDenied) {
            found =
                _inWords(any[isQuestion ? 1 : 0] as String, all[at], 'pronoun');
            size = 1;
          }
        }
        if (all[at] == 'no' &&
            after != null &&
            _nounAt(all, at + 1, false) != null) {
          answers.add(_inWords(none['no'] as String, 'no', 'determiner'));
          at++;
          continue;
        }
      }
      // "I saw her there" and "I saw her yesterday" have no word of hers.
      final isAlone = _saysWhen(all, at + 1);
      if ((takes != null || gives) &&
          !(found != null && size > 1) &&
          (objects['pronouns'] as Map).containsKey(all[at]) &&
          (all[at] != 'her' ||
              after == null ||
              isAlone ||
              _nounAt(all, at + 1, true) == null) &&
          (!const ['you', 'it', 'her'].contains(all[at]) ||
              after == null ||
              after == 'and' ||
              isGiven(at + 1) ||
              (_english['withEnding'] as Map).containsKey(after) ||
              (_english['relations'] as Map).containsKey(after) ||
              clauses.containsKey(after) ||
              isAlone ||
              teller != null &&
                  (((_english['told'] as Map)['reported'] as Map)['asks']
                          as List)
                      .contains(after))) {
        // "Show me what you bought" shows it to me.
        final reported = (_english['told'] as Map)['reported'] as Map;
        final isShown = teller != null &&
                (reported['toSomeone'] as List).contains(teller.$1) &&
                after != null &&
                (reported['asks'] as List).contains(after) ||
            teller != null && teller.$1 == 'كۆرسەت' && after != 'to';
        final isGoal = takes == 'dative' ||
            (gives || isShown || isGiven(at + 1)) && all[at] != 'it';
        final lemma = (objects[takes == 'ablative'
            ? 'sources'
            : isGoal
                ? 'goals'
                : 'pronouns'] as Map)[all[at]] as String;
        answers.add(_inWords(lemma, all[at], 'pronoun',
            analyze(lemma).firstOrNull?.entry.stem ?? lemma));
        joined = isAnd(at + 1) ? takes : null;
        ruler = ruler?.$2 == at
            ? (ruler!.$1, at + 1, all[at], answers.length - 1, null)
            : null;
        takes = isGiven(at + 1) ? 'accusative' : null;
        gives = false;
        nounEnd = -1;
        at++;
        continue;
      }
      // "I saw this" is بۇنى كۆردۈم.
      if ((teller?.$2 == at &&
                  answers.lastOrNull?.pos == 'verb' &&
                  !(at > 1 && being.contains(all[at - 2])) ||
              takes != null &&
                  at > 0 &&
                  (objects['pronouns'] as Map).containsKey(all[at - 1])) &&
          objectPointers.contains(all[at]) &&
          all[at] != 'the' &&
          (after == null ||
              const ['and', 'or', 'but', 'because'].contains(after))) {
        answers.add(_inWords(
            (whom[all[at]] as Map)[takes ?? 'accusative'] as String,
            all[at],
            'pronoun'));
        takes = null;
        gives = false;
        nounEnd = -1;
        at++;
        continue;
      }
      // "I want to drink tea" is about drinking, not about a thing one goes to.
      final isToDo = all[at] == 'to' &&
          ruler?.$2 == at &&
          at + 1 < all.length &&
          const ['accusative', 'dative'].any((name) =>
              ((_english['ruled'] as Map)[name] as List).contains(ruler!.$1)) &&
          _searchPhrase('to ${all[at + 1]}', all[at + 1]).firstOrNull?.pos ==
              'verb';
      final isOfNoun = at > 0 &&
          nounEnd == at &&
          nounFrom <= _askedWithin(all) &&
          !answers.any((answer) => answer?.pos == 'verb');
      if (_ended(isOfNoun ? _upToVerb(all, at, nounFrom) : all, at,
              doneBy: all[at] != 'by'
                  ? null
                  : at + 1 < all.length &&
                          (_english['means'] as List).contains(all[at + 1])
                      ? const {'ending': 'locative'}
                      : wasDone
                          ? _english['doneBy'] as Map
                          : null)
          case (final words, final entries, final over, final isPlain)
          when !isToDo &&
              (found == null ||
                  words >= size &&
                      (size <= over ||
                          !_isKnown(all.sublist(at, at + size).join(' '))))) {
        final given = isGiven(at + words);
        final whoever = isPlain || all[at] == 'to'
            ? ownerOf(entries.lastOrNull, at, at + words)
            : null;
        if (whoever != null) {
          final place = answers.length + entries.length - 1;
          ruler = (ruler!.$1, at + words, 'him', place, whoever);
        }
        joined = isPlain && isAnd(at + words) ? takes : null;
        final last = entries.lastOrNull;
        if ((takes != null || gives && given) &&
            isPlain &&
            last != null &&
            endsHere(at + words)) {
          entries.last = asObject(last, at + words);
        }
        takes = (takes != null || gives) && given ? 'accusative' : null;
        gives = false;
        answers.addAll(entries);
        // "The man who works in the city knows": the man does.
        if (!isPlain && at > 0 && clauseEnd == at) {
          at += words;
          nounEnd = clauseEnd = at;
          continue;
        }
        // "The man in the car laughed": the man did.
        if (!isPlain && isOfNoun) {
          at += words;
          nounEnd = at;
          continue;
        }
        nounFrom = at;
        at += words;
        nounEnd = isPlain ? at : -1;
        continue;
      }
      // "Next Monday" is كېلەر دۈشەنبە.
      final days = _english['days'] as Map, which = days['which'] as Map;
      if (which.containsKey(all[at]) &&
          at + 1 < all.length &&
          (days['names'] as List).contains(all[at + 1])) {
        final day = _searchPhrase(all[at + 1], all[at + 1]).first.lemma;
        answers.add(_inWords(
            '${which[all[at]]} $day', '${all[at]} ${all[at + 1]}', 'noun'));
        at += 2;
        nounEnd = -1;
        takes = null;
        gives = false;
        continue;
      }
      if (_amountAt(all, at, at == 0 && article == 'a')
          case (final words, final entry, final isMany, final isOwner)
          when (found == null || size <= words) &&
              !(all[at] == 'more' &&
                  (answers.lastOrNull?.pos == 'numeral' ||
                      at > 0 && const ['no', 'any'].contains(all[at - 1])))) {
        if (definite.contains(all[at]) || isMany) isDefinite = true;
        isOwned = isOwner;
        if (objectPointers.contains(all[at])) isPointed = true;
        answers.add(entry);
        at += words;
        continue;
      }
      // "The biggest city" is more than a big city, which is one word.
      if (_compared(all, at) case (final words, final entry)
          when found == null ||
              size <= words ||
              RegExp(r'(est|er)$').hasMatch(all[at]) &&
                  !found.meanings.any((e) => e.contains(all[at]))) {
        size = words;
        found = entry;
      }
      // "The red one" is قىزىلى.
      final quality = answers.lastOrNull;
      if (at > 0 &&
          size == 1 &&
          (all[at] == 'one' || all[at] == 'ones') &&
          !(at + 1 < all.length && all[at + 1] == 'of') &&
          quality?.pos == 'adjective' &&
          !skip.contains(all[at - 1])) {
        String? lemma = quality!.lemma;
        for (final tag in [
          if (all[at] == 'ones') 'plural',
          'his-her-its-their',
          if (takes != null) takes,
        ]) {
          if (lemma != null) {
            lemma = _withEnding(
                _inWords(lemma, '', quality.pos, quality.stem), tag);
          }
        }
        if (lemma != null) {
          answers.last = _inWords(
              lemma, '${all[at - 1]} ${all[at]}', 'adjective', quality.stem);
          at++;
          nounEnd = at;
          takes = null;
          gives = false;
          continue;
        }
      }
      // "He wants to be a doctor" is دوختۇر بولۇشنى, "please be strong" كۈچلۈك بولۇڭ and "be
      // strong" كۈچلۈك بولماق.
      if (all[at] == 'be' && found?.pos != 'verb' && at + 1 < all.length) {
        final become = _saysWhat['become'] as String;
        final wished = ruler == null
            ? null
            : _ruled(_inWords(become, '', 'verb', become), all, at, 1, ruler.$1,
                ruler.$2, ruler.$3);
        final isOrder = const ["don't", "let's", "let's not"].contains(mode);
        final opens =
            mode == null && all.take(at).every((word) => word == 'please');
        final tags = isOrder || opens && at > 0
            ? ((modes[mode ?? 'please'] as Map)['tags'] as List).cast<String>()
            : opens
                ? ['infinitive']
                : null;
        final form = wished?.$1.lemma ??
            (tags == null ? null : conjugate(become, tags).firstOrNull);
        final what = form == null
            ? null
            : _isThing([...all.take(at), 'it', 'is', ...all.skip(at + 1)], at,
                later: form);
        if (what != null) {
          final end = at + what.$1 - 1, place = ruler?.$4;
          if (wished?.$2 case final String owner when place != null) {
            answers[place] = ruler!.$5 ??
                _inWords(owner, ruler.$3!, answers[place]!.pos,
                    answers[place]!.stem);
          }
          final from = wished != null
              ? at - 1
              : mode != null
                  ? helpFrom
                  : at;
          answers.add(_inWords(what.$2.lemma, _asSaid(all.sublist(from, end)),
              what.$2.pos, what.$2.stem));
          mode = null;
          ruler = null;
          nounEnd = clausePlace = -1;
          takes = null;
          gives = false;
          at = end;
          continue;
        }
      }
      if (found == null && isDone(at)) {
        found = _searchPhrase(didIt['verb'] as String, 'do').firstOrNull;
      }
      if (found == null) {
        // "A can" is no helper.
        final helper =
            at > 0 && _article.hasMatch(all[at - 1]) ? null : helperAt(at);
        if (helper != null) {
          if (mode != null) standsAlone();
          place = answers.length;
          final next = at + helper.split(' ').length;
          final isOrder = (all.take(at).every((word) => word == 'please') ||
                  before == 'and' && all[at] == all[0]) &&
              (next == all.length ||
                  !(_english['notBefore'] as List).contains(all[next]));
          mode = (isOrder ? (_english['commands'] as Map)[helper] : null) ??
              helpers[helper] as String;
          helpFrom = at;
          helpTo = next;
          at = next;
          continue;
        }
        final isBeing = all[at] == 'being' &&
            at > 0 &&
            being.contains(all[at - 1]) &&
            at + 1 < all.length;
        if (definite.contains(all[at])) isDefinite = true;
        if (objectPointers.contains(all[at])) {
          isPointed = true;
        } else if (skip.contains(all[at]) &&
            !const ['a', 'an', 'the'].contains(all[at]) &&
            !(takes == 'ablative' && all[at] == 'of')) {
          takes = all[at] == 'and' ? joined : null;
          gives = false;
        }
        if (ruler?.$2 == at &&
            ((_english['ruled'] as Map)['owners'] as Map)
                .containsKey(all[at]) &&
            at + 1 < all.length &&
            (all[at + 1] == 'to' ||
                ((_english['ruled'] as Map)['seen'] as List)
                        .contains(ruler!.$1) &&
                    !skip.contains(all[at + 1]))) {
          ruler = (ruler!.$1, at + 1, all[at], null, null);
        }
        if (all[at] == 'and' &&
            !persons.containsKey(all.elementAtOrNull(at + 1))) {
          if (answers.lastOrNull case final before?) ands.add(before);
        }
        if (skip.contains(all[at]) || isBeing) {
          at += size;
          continue;
        }
        found = _searchPhrase(asked + all[at],
                all[at].endsWith('=') ? all[at] : _bare(all[at]))
            .firstOrNull;
        // In "the train leaves" and "the men help me", the first verb after a noun is
        // no noun.
        final isMany = nounEnd == at &&
            _isObjectAt(all, at + 1) &&
            all.sublist(nounFrom, at).any((word) =>
                word.endsWith('s') && word != 'this' ||
                (_english['plurals'] as List).contains(word));
        final isAfterNoun = found?.pos == 'noun' &&
            (answers.lastOrNull?.pos == 'noun' ||
                nounEnd == at && answers.lastOrNull?.pos == 'pronoun') &&
            !answers.any((answer) => answer?.pos == 'verb') &&
            !skip.contains(before) &&
            (isMany ||
                !first.containsKey(all[at]) && _formsOf(all[at]).length > 1) &&
            !(at + 1 < all.length && being.contains(all[at + 1]));
        // "Feed the cat" and "to book a room" begin with a verb; "the lift" and
        // "my walk" are things.
        final isAction = (at == 0 && !followsThe ||
                    before == 'to' ||
                    before == 'please') &&
                at + 1 < all.length &&
                (_english['afterAction'] as List).contains(all[at + 1]) ||
            wasOrder && before == 'and' && answers.lastOrNull?.pos == 'verb';
        if (found?.pos == 'verb' &&
            !asksVerb &&
            (at == 0
                ? followsThe
                : (_english['beforeThing'] as List).contains(before) ||
                    isThingHere(at, takes))) {
          final thing = _searchPhrase('the ${all[at]}', all[at]).firstOrNull;
          if (thing?.pos == 'noun') found = thing;
        }
        // "The official said" and "I saw the general" are about people, "the
        // official letter" is not.
        if (found?.pos == 'adjective' &&
            !asksVerb &&
            _isThingToo(all[at]) &&
            (at == 0
                ? followsThe
                : (_english['beforeThing'] as List).contains(before)) &&
            (at + 1 == all.length ||
                skip.contains(all[at + 1]) ||
                being.contains(all[at + 1]) ||
                _isPastForm(all[at + 1]))) {
          found = _searchPhrase('the ${all[at]}', all[at]).firstOrNull ?? found;
        }
        // "The shop closed" is no closed shop.
        final hasClosed = found?.pos == 'adjective' &&
            nounEnd == at &&
            all[at].endsWith('ed') &&
            (relative != null ||
                !answers.any((answer) => answer?.pos == 'verb')) &&
            !((_english['told'] as Map)['states'] as List).contains(all[at]);
        if ((asksVerb || isAfterNoun || isAction) && found?.pos == 'noun' ||
            asksVerb &&
                (mode != null || isGone || persons.containsKey(before)) &&
                found?.pos == 'adjective' &&
                (hasCooked ||
                    (_english['irregular'] as Map).containsKey(all[at])) ||
            hasClosed) {
          found = (found?.pos == 'adjective' && !hasCooked && !hasClosed
                      ? [
                          _spelt(
                              (_english['irregular'] as Map)[all[at]] as String)
                        ]
                      : _formsOf(all[at])
                          .skip(asksVerb || isAction || isMany ? 0 : 1))
                  .map((form) => _searchPhrase('to $form', form).firstOrNull)
                  .where((entry) => entry?.pos == 'verb')
                  .firstOrNull ??
              found;
        }
      }
      // "I have written it" is about writing, and "she is covering it" and "are you following me"
      // about doing so.
      final isAskedDoing = at > 0 &&
          at < all.length &&
          all[at].endsWith('ing') &&
          (being.contains(all[0]) || being.contains(all[1])) &&
          !_article.hasMatch(all[at - 1]) &&
          (persons.containsKey(all[at - 1]) || nounEnd == at);
      if (size == 1 &&
          (isActed == 'had' ||
              found?.pos != 'verb' &&
                  (isActed != null ||
                      relative != null &&
                          !relative.$4 &&
                          at == relative.$1 + 1 &&
                          all[at].endsWith('ed') &&
                          _isObjectAt(all, at + 1) ||
                      (isDoing || isAskedDoing) &&
                          (_isObjectAt(all, at + 1) ||
                              (_english['alwaysDoing'] as List)
                                  .contains(all[at]))))) {
        found = _doneVerb(all[at]) ?? found;
      }
      // "Dry your hands" is what to do with them.
      if ((at == 0
              ? article == null
              : wasOrder && before == 'and' || before == 'please') &&
          size == 1 &&
          at + 1 < all.length &&
          found?.pos == 'adjective' &&
          (_english['afterAction'] as List).contains(all[at + 1])) {
        found = _searchPhrase('to ${all[at]}', all[at])
                .where((entry) =>
                    entry.pos == 'verb' && _objectVerbs.contains(entry.stem))
                .firstOrNull ??
            found;
      }
      // "Very patient" and "so light" tell how something is.
      if (size == 1 &&
          found?.pos == 'noun' &&
          at > 0 &&
          (_english['asQuality'] as List).contains(all[at]) &&
          degrees.contains(all[at - 1])) {
        found = _searchPhrase(all[at], all[at])
                .where((entry) => entry.pos == 'adjective')
                .firstOrNull ??
            found;
      }
      // "Please dance" asks for it to be done, and "he is worrying" is no worrying thing.
      if (size == 1 &&
          at + 1 == all.length &&
          const ['noun', 'adjective'].contains(found?.pos) &&
          (at == 1 && all[0] == 'please' ||
              at > 1 &&
                  (_english['justDoing'] as List).contains(all[at]) &&
                  (all[at - 1] == 's' || being.contains(all[at - 1])) &&
                  const ['i', 'you', 'he', 'she', 'we', 'they']
                      .contains(all[at - 2]))) {
        found = _doneVerb(all[at]) ?? found;
      }
      if (size == 1 && found?.pos == 'verb') found = turned(found!, at);
      // "I know him" is about being acquainted.
      if ((whom['know'] as Map)[found?.stem] case final String known
          when size == 1 &&
              found?.pos == 'verb' &&
              (isSomeoneAt(at + 1) || hasWho(at))) {
        found = lookup(conjugate(known, ['infinitive']).first)
            .firstWhere((other) => other.pos == 'verb');
      }
      final need = mode != null && found != null
          ? _needed(found, all, at, size, mode, helpFrom, helpTo, nounEnd,
              answers.any((answer) => answer?.pos == 'verb'))
          : null;
      final clause = need == null && relative != null && found?.pos == 'verb'
          ? _related(found!, words, at, size, nounEnd, relative.$1, relative.$4)
          : null;
      if (relative case (final link, final before, final from, _)
          when clause != null ||
              found?.pos == 'adjective' &&
                  at > link + 1 &&
                  all.sublist(link + 1, at).every(being.contains)) {
        // The clause goes before its noun, with all that is in it.
        final within = answers.sublist(before + 1);
        answers.removeRange(before + 1, answers.length);
        answers.insertAll(before, [...within, clause?.$1 ?? found]);
        takes = clause == null || !clause.$2
            ? null
            : _objectVerbs.contains(found!.stem)
                ? 'accusative'
                : (objects['goalVerbs'] as List).contains(found.stem)
                    ? 'dative'
                    : null;
        mode = null;
        relative = null;
        gives = isDefinite = isPointed = false;
        nounFrom = from;
        at += size + (clause?.$3 ?? 0);
        nounEnd = clauseEnd = at;
        continue;
      }
      final hadVerb = answers.any((answer) => answer?.pos == 'verb');
      final fresh = nounEnd > nounFrom ? _anew(words, nounFrom, teller) : null;
      final saying = need == null && found?.pos == 'verb'
          ? _told(found!, words, at, size, nounEnd, hadVerb, clauseEnd, teller,
                  nounFrom) ??
              (fresh == null
                  ? null
                  : _told(found, fresh, at, size, nounEnd, false, 0, null,
                      nounFrom))
          : null;
      final isOrder = need == null &&
          saying == null &&
          mode == null &&
          found?.pos == 'verb' &&
          isOrdered(at, size);
      if (need != null) {
        found = need;
        mode = null;
      } else if (saying != null) {
        found = saying.$1;
        wasDone = saying.$3;
        mode = null;
        if (saying.$2 != null && clausePlace >= 0) {
          answers.removeAt(clausePlace);
        }
        clausePlace = -1;
        // "I know my father came" is about his coming: ئاتامنىڭ كەلگەنلىكىنى.
        final owner = saying.$4 ? answers.lastOrNull : null;
        final whose = owner == null ? null : _withEnding(owner, 'genitive');
        if (whose != null) {
          final said = _inWords(whose, '', owner!.pos, owner.stem);
          answers.last = Entry(
              pos: said.pos,
              lemma: said.lemma,
              latin: said.latin,
              ipa: said.ipa,
              stem: said.stem,
              meanings: owner.meanings,
              uncertain: said.uncertain);
        }
      } else if ((mode != null ||
              isOrder ||
              found?.pos == 'verb' &&
                  (at == 0 || all[at - 1] != 'to') &&
                  _isDenied(all, at)) &&
          found?.pos != 'adverb') {
        // "Never forget" is ئۇنتۇماڭ.
        mode ??= !_isDenied(all, at)
            ? 'please'
            : isOrder || at == 1 && all[0] == 'never'
                ? "don't"
                : 'do';
        if (isOrder) wasOrder = true;
        final verb = found == null
            ? null
            : _helped(found, modes[mode] as Map,
                all.sublist(at, at + size).join(' '));
        if (verb == null) standsAlone();
        found = verb ?? found;
        mode = null;
      }
      final next = ruler == null ||
              need != null ||
              saying != null ||
              isOrder ||
              found?.pos != 'verb'
          ? null
          : _ruled(found!, all, at, size, ruler.$1, ruler.$2, ruler.$3);
      if (next != null) {
        found = next.$1;
        mode = null;
        final place = ruler?.$4;
        if (next.$2 case final String owner when place != null) {
          answers[place] = ruler!.$5 ??
              _inWords(
                  owner, ruler.$3!, answers[place]!.pos, answers[place]!.stem);
        }
      }
      // "What to do" is نېمە قىلىش, and "I know what to do" نېمە قىلىشنى بىلىمەن.
      if (next == null &&
          need == null &&
          saying == null &&
          !isOrder &&
          found?.pos == 'verb') {
        found = _askedHow(found!, all, at, size, teller) ??
            _led(found, all, at, size, answers,
                teller != null || article == 'to', words.contains('too')) ??
            found;
      }
      // "The children" are بالىلار, but "apples", any apples, just ئالما.
      if (definite.contains(all[at])) isDefinite = true;
      if (isDefinite && found?.pos == 'noun') {
        final start = definite.contains(all[at]) ? at + 1 : at;
        if (start < all.length) {
          if (_nounAt(all, start, true) case (final entry, final length, true)
              when start + length == at + size && entry.stem == found!.stem) {
            final lemma = decline(found.stem, ['plural']).firstOrNull;
            if (lemma != null) {
              found = _inWords(lemma, _asSaid(all.sublist(at, at + size)),
                  'noun', found.stem);
            }
          }
        }
      }
      if (isOwned && found?.pos == 'noun') {
        final lemma = decline(found!.stem, ['his-her-its-their']).firstOrNull;
        if (lemma != null) {
          found = _inWords(
              lemma, _asSaid(all.sublist(at, at + size)), 'noun', found.stem);
        }
        isOwned = false;
      }
      final isWhen =
          isThisYear(at) && answers.isNotEmpty && answers.last?.pos != 'verb';
      if (objectPointers.contains(all[at]) && !isWhen) isPointed = true;
      final whoever = found?.pos == 'name' ||
              found?.pos == 'noun' && at > 0 && all[at - 1] == 'the'
          ? ownerOf(found, at, at + size)
          : null;
      ruler = whoever != null
          ? (ruler!.$1, at + size, 'him', answers.length, whoever)
          : (found?.pos == 'verb' || found?.pos == 'interjection') &&
                  !_infinitive.hasMatch(found!.lemma)
              ? (found.stem, at + size, null, null, null)
              : null;
      if (found != null && (found.pos == 'verb' || ruler != null)) {
        teller = (found.stem, at + size);
      }
      if (found != null) {
        found = _askedFirst(found, all.sublist(at, at + size).join(' '));
      }
      final had = takes;
      var isObject = false;
      if (found != null && found.pos == 'numeral' && at > 0) {
        found = _pointed(found, all[at - 1]);
      }
      final given = isGiven(at + size);
      final whole = all.sublist(at, at + size).join(' ');
      // "I like tea and coffee" is چاي ۋە قەھۋەنى: the ending waits for the last of
      // them, as it does in "Japanese food".
      final isAnyThing = takesAny &&
          takes == 'accusative' &&
          !isPointed &&
          (found?.pos == 'noun' || found?.pos == 'name');
      final waits = !isAnyThing
          ? null
          : isAnd(at + size)
              ? (_nounAt(all, at + size + 1, true) != null ? 'and' : null)
              : at + size < all.length && _nounAt(all, at + size, true) != null
                  ? 'thing'
                  : null;
      if (found != null &&
          waits == null &&
          (takes != null || gives && given) &&
          ((isPointed ||
                      takes != null &&
                          (takes != 'accusative' ||
                              takesAny && whole != 'each other')) &&
                  found.pos == 'noun' ||
              // "Compare the two books" is ئىككى كىتابنى.
              found.pos == 'numeral' &&
                  found.lemma.contains(' ') &&
                  (at > 0 &&
                          (objects['pointers'] as List).contains(all[at - 1]) ||
                      takes != null && takes != 'accusative') ||
              found.pos == 'name' ||
              const ['everything', 'everything=', 'something=']
                  .contains(whole) ||
              (none['people'] as List).contains(whole)) &&
          endsHere(at + size)) {
        found = asObject(found, at + size);
        isObject = true;
      }
      // "He spoke to every student": the ending is for what comes next.
      final isWhich = size == 1 &&
          (_english['whichOnes'] as Map).containsKey(all[at]) &&
          (takes != null || gives) &&
          !isObject &&
          at + 1 < all.length;
      if (isWhich) {
        isPointed =
            isPointed || (_english['wholeOnes'] as List).contains(all[at]);
      }
      if (found != null && found.pos != 'adjective' && !isWhich) {
        // "Killed the" may have been found as one.
        final last = size > 1 ? all[at + size - 1] : '';
        isDefinite = definite.contains(last);
        isPointed = objectPointers.contains(last);
        // "She was afraid of the dog" is ئىتتىن قورقتى.
        final isOf = at + size < all.length && all[at + size] == 'of';
        final isTired =
            isOf && (objects['tiredOf'] as List).contains(found.stem);
        final isMoved = isTired ||
            isOf && (objects['sourceVerbs'] as List).contains(found.stem);
        final acts = (found.pos == 'verb' ||
                found.pos == 'interjection' &&
                    _objectVerbs.contains(found.stem)) &&
            (!(saying?.$3 ?? false) || isMoved);
        takes = !acts
            ? ((takes != null || gives) && given ? 'accusative' : null)
            : _objectVerbs.contains(_withoutBefore(found.stem))
                ? 'accusative'
                : (objects['goalVerbs'] as List).contains(found.stem)
                    ? 'dative'
                    : (objects['sourceVerbs'] as List).contains(found.stem)
                        ? 'ablative'
                        // "They prevented the war" is ئۇرۇشنىڭ ئالدىنى ئالدى.
                        : (objects['ownerVerbs'] as List)
                                    .contains(found.stem) &&
                                !(at + size < all.length &&
                                    const ['me', 'you', 'us']
                                        .contains(all[at + size]))
                            ? 'genitive'
                            : null;
        if (acts && isTired) takes = 'ablative';
        // "He made me beg" is done to me.
        if (acts && takes == null && all[at].startsWith('make_')) {
          takes = 'accusative';
        }
        gives = acts && (objects['givers'] as List).contains(found.stem);
        // "I like cats" is مۈشۈكنى ياخشى كۆرىمەن, any cats at all.
        takesAny = waits != null ||
            acts && (objects['anyObject'] as List).contains(found.stem);
        if (waits == 'thing') takes = 'accusative';
        if (acts && (whom['ask'] as List).contains(found.stem)) {
          takes =
              isSomeoneAt(at + size) || hasWho(at) ? 'ablative' : 'accusative';
        }
        if (acts && hasWho(at) && (takes != null || gives)) {
          final cases = whom['who'] as Map;
          final who = answers
              .lastIndexWhere((answer) => answer?.lemma == cases['nominative']);
          if (who >= 0) {
            answers[who] = _inWords(
                cases[takes ?? 'dative'] as String,
                const ['who', 'whom'].contains(all[0]) ? all[0] : all[at - 2],
                'pronoun',
                answers[who]!.stem);
          }
        }
        // "He left the room" and "he came out of the room" are ئۆيدىن.
        final word = all[at + size - 1], rest = all.skip(at + size);
        final target = rest
            .where((word) => !(_english['beforeThing'] as List).contains(word))
            .firstOrNull;
        if (acts &&
            ((timed['leaving'] as List).contains(word) &&
                    (timed['places'] as List).contains(target) ||
                word == 'out' && rest.firstOrNull == 'of')) {
          takes = 'ablative';
        }
      }
      joined = isObject && isAnd(at + size) || waits == 'and' ? had : null;
      if (size == 1 && clauses.containsKey(all[at])) {
        clausePlace = answers.length;
      }
      answers.add(found);
      at += size;
      if (found?.pos == 'noun' ||
          found?.pos == 'name' ||
          (none['subjects'] as List).contains(whole)) {
        nounFrom = at - size;
        nounEnd = at;
      }
    }
    if (mode != null) standsAlone();
    // "Bread and cheese" are نان ۋە پىشلاق. "I read a book and my father slept" joins no
    // things.
    String? kind(Entry? entry) =>
        entry == null || _notJoined.hasMatch(entry.lemma)
            ? null
            : const ['noun', 'name', 'pronoun'].contains(entry.pos)
                ? 'thing'
                : entry.pos == 'adjective'
                    ? 'adjective'
                    : null;
    bool isVerb(Entry? entry) => entry?.pos == 'verb';
    for (final before in ands) {
      final place = answers.indexOf(before);
      final after = answers.elementAtOrNull(place + 1);
      if (place < 0 ||
          all.contains('between') ||
          kind(before) == null ||
          before.lemma == after?.lemma ||
          kind(before) != kind(after) ||
          answers.take(place).any(isVerb) &&
              answers.skip(place + 2).any(isVerb)) {
        continue;
      }
      answers.insert(place + 1, _inWords('ۋە', 'and', 'conjunction', 'ۋە'));
    }
    return answers;
  }

  static final _notJoined =
      RegExp(r'(^| )(بار|يوق|بارمۇ|يوقمۇ|ئىدى|كېرەك|بىلەن|ئۈچۈن)$');
  static final _toDo = RegExp(r'(?:^|[,;] )to ([^,;(]*[^,;( ])');

  /// "This", "some" or "a little" before a noun: بۇ كىتاب, بەزى ئادەملەر, ئازراق سۇ.
  /// An "a" may stand before the words. Also tells whether the noun gets its plural.
  /// And whether it gets the ending of what is owned: كىمنىڭ كىتابى, "whose book".
  (int, Entry, bool, bool)? _amountAt(List<String> all, int at, bool followsA) {
    final rules = _english['amounts'] as Map, words = rules['words'] as Map;
    final mass = rules['mass'] as List, being = _english['being'] as List;
    final start = followsA ? 'a ' : '';
    for (var size = 4; size > 0; size--) {
      if (at + size > all.length) continue;
      final said = start + all.sublist(at, at + size).join(' ');
      final amount = words[said] as Map?;
      if (amount == null) continue;
      final next = at + size, isLast = next == all.length;
      final isQuality = !isLast &&
          _searchPhrase(all[next], all[next]).firstOrNull?.pos == 'adjective';
      final noun = isLast
          ? null
          : _nounAt(all, next, false) ??
              (isQuality && amount['isBare'] != true && next + 1 < all.length
                  ? _nounAt(all, next + 1, true)
                  : null);
      final isIt = amount['itself'] != null &&
          (at == 0
              ? !isLast && being.contains(all[next])
              : being.contains(all[at - 1]) && noun == null);
      final word = isIt
          ? amount['itself']
          : isLast
              ? (at > 0 ? amount['alone'] : null)
              : amount['mass'] != null && mass.contains(all[next])
                  ? amount['mass']
                  : noun == null
                      ? (isQuality ? amount['quality'] : null)
                      : amount[noun.$3 ? 'many' : 'one'] ?? amount['any'];
      if (word == null) return null;
      return (
        size,
        _inWords(word as String, said, 'determiner'),
        amount['isMany'] == true && word == amount['many'],
        amount['isOwner'] == true && noun != null
      );
    }
    return null;
  }

  /// "I have to go" is كېتىشىم كېرەك, my going is needed. The helper stands from one
  /// place to another in the words, before the verb; its subject stands before it, or
  /// after it in "should I go".
  Entry? _needed(Entry entry, List<String> words, int at, int size, String mode,
      int from, int to, int nounEnd, bool hadVerb) {
    final needs = _english['needs'] as Map, told = _english['told'] as Map;
    final said = needs['said'] as Map, owners = needs['owners'] as Map;
    final persons = told['persons'] as Map, asking = told['asking'] as Map;
    bool isSmall(String word) => (told['adverbs'] as List).contains(word);
    // "He must have come" is كەلگەن بولسا كېرەك, and "you had better go" كەتسىڭىز
    // ياخشى بولاتتى.
    final guess =
        RegExp(r'^(will|would|would_it|must|may)( not)? have$|^had better|^rather')
                .hasMatch(mode)
            ? (_english['guesses'] as Map)[mode.split(' ')[0]] as Map
            : null;
    if (entry.pos != 'verb' || guess == null && !said.containsKey(mode)) {
      return null;
    }
    final isTurned =
        to - from == 1 && to < at && persons.containsKey(words[to]);
    if (!words.sublist(isTurned ? to + 1 : to, at).every(isSmall)) return null;
    var start = isTurned ? to : from - 1;
    while (!isTurned && start >= 0 && isSmall(words[start])) {
      start--;
    }
    final isNoun = !isTurned && start >= 0 && nounEnd == start + 1;
    final person = isNoun
        ? '3'
        : !hadVerb && _isUs(words, start, nounEnd)
            ? '1pl'
            : start >= 0
                ? persons[words[start]] as String?
                : null;
    if (person == null) return null;
    if (guess != null) {
      final lemma = _conjugateAs(
          entry,
          person,
          (one) => [
                if (mode.contains(' not')) 'negative',
                if (mode.startsWith('had') || mode.startsWith('rather')) ...[
                  'conditional',
                  one
                ] else ...const [
                  'past-perfect',
                  '3'
                ],
              ]);
      if (lemma == null) return null;
      return _inWords(
          '$lemma ${guess[person]}',
          _asSaid(words.sublist(isNoun ? from : start, at + size)),
          'verb',
          entry.stem);
    }
    // "Do I have to go" and "does my father have to work".
    final asks = isTurned
        ? from
        : isNoun
            ? words
                .take(min(start, _askedWithin(words)))
                .toList()
                .indexWhere(asking.containsKey)
            : start > 0 && asking.containsKey(words[start - 1])
                ? start - 1
                : -1;
    final helper = words.sublist(from, to).join(' ');
    final isPast = (needs['past'] as List).contains(helper) ||
        asks >= 0 && words[asks] == 'did';
    // Nobody has to: there is no need. Nobody should: it is needed not to.
    var kind = mode;
    if (mode == 'may' && _isDenied(words, at)) kind = 'may not';
    if (mode == 'must' && _isDenied(words, at)) {
      kind =
          (needs['forced'] as List).contains(helper) ? 'need not' : 'must not';
    }
    final lemma = _conjugateAs(
        entry,
        person,
        (person) => [
              if (kind == 'must not' || kind == 'may not') 'negative',
              'verbal-noun',
              owners[person] as String,
              if (kind == 'need not') 'genitive',
            ]);
    if (lemma == null) return null;
    final after = (said[kind] as List)[
        asks < 0 && start > 0 && words[isNoun ? 0 : start - 1] == 'if'
            ? 4
            : (isPast ? 1 : 0) + (asks == 0 ? 2 : 0)];
    final first = isNoun
        ? from
        : asks >= 0
            ? asks
            : start;
    return _inWords('$lemma $after', _asSaid(words.sublist(first, at + size)),
        'verb', entry.stem);
  }

  /// A verb as an English helper makes it: كەلمەسلىك, not to come; كېلەلىمەك, to be
  /// able to come; كېلىش كېرەك, to have to come.
  Entry? _helped(Entry entry, Map mode, String asked) {
    final tags = mode['tags'] as List?, after = mode['after'] as String?;
    if (entry.pos != 'verb' || tags == null) return null;
    final lemma = conjugate(entry.stem, tags.cast<String>()).firstOrNull;
    final forms = _formsOf(asked);
    // The meaning asked for, or else the first.
    final meanings = [
      for (final meaning in entry.meanings)
        for (final match in _toDo.allMatches(meaning)) match[1]!,
    ];
    final meaning =
        meanings.where(forms.contains).firstOrNull ?? meanings.firstOrNull;
    if (lemma == null || meaning == null) return null;
    final name = mode['english'] == 'keep'
        ? asked.replaceFirst(RegExp(r'^to '), '')
        : meaning;
    return _inWords(after == null ? lemma : '$lemma $after',
        '${mode['english']} $name'.trim(), 'verb', entry.stem);
  }

  late final _endings = [
    for (final [find as String, put as String] in _english['endings'] as List)
      (RegExp(find, unicode: true), put),
  ];

  /// "Twice as" before "big" and "three times" before "bigger": ئىككى ھەسسە. "Three
  /// times more" is ئۈچ ھەسسە كۆپ. How many words, and whether an "as" is among them.
  (int, bool, Entry)? _manyTimes(List<String> all, int at) {
    final fold = _english['fold'] as Map;
    String? wordAt(int i) => i < all.length ? all[i] : null;
    String? posAt(int i) =>
        i < all.length ? _searchPhrase(all[i], all[i]).firstOrNull?.pos : null;
    int number(int size) => _count(all.sublist(at, at + size - 1).join(' '));
    final size = all[at] == 'twice'
        ? 1
        : const [5, 4, 3, 2].firstWhere(
            (size) => wordAt(at + size - 1) == 'times' && number(size) > 1,
            orElse: () => 0);
    if (size == 0) return null;
    final isAs = wordAt(at + size) == 'as', next = at + size + (isAs ? 1 : 0);
    final isMore = isAs
        ? (fold['much'] as List).contains(wordAt(next)) &&
            wordAt(next) != 'more'
        : wordAt(next) == 'more' && posAt(next + 1) != 'adjective';
    if (!isMore &&
        !(isAs
            ? posAt(next) == 'adjective'
            : next < all.length && _compared(all, next) != null)) {
      return null;
    }
    final end = next + (isMore ? 1 : 0);
    final said = [
      _spell(size == 1 ? 2 : number(size)),
      fold['word'],
      if (isMore) fold['more'],
    ].join(' ');
    return (
      end - at,
      isAs,
      _inWords(said, _asSaid(all.sublist(at, end)), 'adverb')
    );
  }

  /// An entry with the meaning that was asked for first: ئوچۇق is "clear" and "open",
  /// but in "the door is open" it is open.
  Entry _askedFirst(Entry entry, String phrase) {
    final meanings = entry.meanings;
    if (meanings.length < 2) return entry;
    final said = [
      for (final meaning in meanings)
        [
          for (final part
              in meaning.replaceAll(_notes, '').split(_betweenMeanings))
            part.trim().replaceFirst(_toStart, ''),
        ],
    ];
    for (final form in _formsOf(phrase)) {
      final at = said.indexWhere((parts) => parts.contains(form));
      if (at == 0) return entry;
      if (at < 0) continue;
      return Entry(
        pos: entry.pos,
        lemma: entry.lemma,
        latin: entry.latin,
        ipa: entry.ipa,
        stem: entry.stem,
        meanings: [
          meanings[at],
          for (final (i, meaning) in meanings.indexed)
            if (i != at) meaning,
        ],
        uncertain: entry.uncertain,
      );
    }
    return entry;
  }

  static final _notes = RegExp(r'\([^)]*\)');
  static final _betweenMeanings = RegExp('[,;]');
  static final _toStart = RegExp('^to ');

  /// What a word may be a form of, itself first: "cities" of "city", "went" of "go".
  /// In a phrase the first word may change as well: "made mistakes" is "make mistake".
  List<String> _formsOf(String wanted) {
    List<String> simpler(String text) => [
          if ((_english['irregular'] as Map)[text] case final String irregular)
            _spelt(irregular),
          for (final (find, put) in _endings)
            if (_spelt(text.replaceFirst(find, put)) case final term
                when term.length > 1)
              term,
        ];
    final forms = {wanted, ...simpler(wanted)};
    final space = wanted.indexOf(' ');
    if (space > 0) {
      for (final start in {...simpler(wanted.substring(0, space))}) {
        final phrase = start + wanted.substring(space);
        forms.addAll([phrase, ...simpler(phrase)]);
      }
    }
    return [...forms];
  }

  late final _between = {...(_english['between'] as List).cast<String>()};

  /// A phrase without the small words inside it: "wash the dishes" is "wash dishes".
  String _loosened(String phrase) =>
      phrase.split(' ').where((word) => !_between.contains(word)).join(' ');

  /// The entries that have each loosened phrase.
  late final Map<String, List<int>> _loosePlaces = () {
    final places = <String, List<int>>{};
    for (final (at, (_, parts)) in _meaningParts.indexed) {
      for (final key in {
        ...parts.where((part) => part.contains(' ')).map(_loosened)
      }) {
        if (key.contains(' ')) (places[key] ??= []).add(at);
      }
    }
    return places;
  }();

  /// Entries that mean a phrase but for its small words and the form of its first word.
  List<Entry> _searchLoosely(String wanted) {
    final places = _formsOf(_loosened(wanted))
        .map((form) => _loosePlaces[form])
        .nonNulls
        .firstOrNull;
    final found = [
      for (final at in places ?? const <int>[]) (at, _meaningParts[at].$1)
    ]..sort((a, b) =>
        a.$2.common != b.$2.common ? b.$2.common - a.$2.common : a.$1 - b.$1);
    final byLemma = <String, Entry>{};
    for (final (_, word) in found) {
      final entry = _entryOf(word);
      byLemma.putIfAbsent(entry.lemma, () => entry);
    }
    // "Read her book" is no "read a book".
    final verbs =
        RegExp(r'\b(my|your|his|her|our|their) [a-z]+$').hasMatch(wanted)
            ? (_english['owned'] as Map)['verbs'] as List
            : const [];
    return [...byLemma.values.where((entry) => !verbs.contains(entry.stem))];
  }

  static final _article = RegExp(r'^(an?|the)$');
  static final _asksFor = RegExp(r'^ *(to|an?|the) ', caseSensitive: false);

  // One sentence asks for the same words many times over. Forgotten when there are many.
  final _phrases = <(String, String), List<Entry>>{};
  List<Entry> _searchPhrase(String english, String wanted) {
    final asked = (english, wanted);
    if (_phrases[asked] case final known?) return [...known];
    final found = _phraseAnew(english, wanted);
    if (_phrases.length > 5000) _phrases.clear();
    _phrases[asked] = found;
    return [...found];
  }

  List<Entry> _phraseAnew(String english, String wanted) {
    // "Make laugh" is كۈلدۈر, built on كۈل.
    if (_makes.firstMatch(english)?[1] case final String made) {
      final plain = _searchPhrase('to $made', made)
          .where((one) => one.pos == 'verb')
          .firstOrNull;
      final own = ((_english['owned'] as Map)['made'] as Map)[made] as String?;
      final lemma = own != null
          ? conjugate(own, ['infinitive']).firstOrNull
          : plain == null
              ? null
              : conjugate(plain.stem, ['causative', 'infinitive']).firstOrNull;
      if (lemma == null) return [];
      return [
        _inWords(lemma, 'to make $made', 'verb',
            lemma.replaceFirst(RegExp(r'(مەك|ماق)$'), '')),
      ];
    }
    if ((_english['whomWith'] as Map)[wanted] case final String whom) {
      final [lemma, ...pos] = whom.split('|').reversed.toList();
      return [
        _inWords(lemma, _unmarked(wanted), pos.firstOrNull ?? 'pronoun', lemma)
      ];
    }
    if (wanted.endsWith('=') &&
        ((_english['opposite'] as Map)['tongues'] as Map)
            .containsKey(wanted.substring(0, wanted.length - 1))) {
      final tongue = ((_english['opposite'] as Map)['tongues']
          as Map)[wanted.substring(0, wanted.length - 1)] as String;
      return [
        for (final one in lookup(tongue))
          if (one.pos == (wanted == 'just=' ? 'adverb' : 'noun')) one
      ];
    }
    if (((_english['opposite'] as Map)['says'] as Map)[wanted]
        case final String stem) {
      return [
        for (final one in lookup(conjugate(stem, ['infinitive']).first))
          if (one.pos == 'verb')
            Entry(
              pos: one.pos,
              lemma: one.lemma,
              latin: one.latin,
              ipa: one.ipa,
              stem: one.stem,
              meanings: ['to ${_unmarked(wanted)}', ...one.meanings],
              uncertain: one.uncertain,
            ),
      ];
    }
    final marked = wanted.endsWith('=')
        ? (((_english['aged'] as Map)['says'] as Map)[wanted] ??
            ((_english['right'] as Map)['says'] as Map)[wanted]) as String?
        : null;
    if (marked != null) {
      final known = lookup(marked);
      final entry = known.firstWhere((one) => one.pos == 'adjective',
          orElse: () => known.first);
      return [
        Entry(
          pos: 'adjective',
          lemma: entry.lemma,
          latin: entry.latin,
          ipa: entry.ipa,
          stem: entry.stem,
          meanings: [_unmarked(wanted), ...entry.meanings],
          uncertain: entry.uncertain,
        ),
      ];
    }
    final irregular = (_english['irregular'] as Map)[wanted] as String?;
    final terms = _formsOf(wanted);
    final first = _english['first'] as Map;
    bool isWhole(String term) =>
        first.containsKey(term) || _allParts.contains(term);
    // "Flowers" is first of all "flower"; the pair that means just "flowers" comes after.
    final known = terms
        .where((term) => isWhole(term) || _pairParts.contains(term))
        .toList();
    final term = known.firstWhere(
        (term) => !term.endsWith('s') || isWhole(term),
        orElse: () => known.firstOrNull ?? wanted);
    // Words that mean it, then words that mention it. Within each, common words
    // first; a word's later meanings count less.
    // Before both, the answers chosen by hand for common English words.
    // A word that is also a form of another, as felt is of feel, gets the answers
    // to that one too, before the words that only mention it.
    final base = term == wanted && irregular != null
        ? _spelt(irregular)
        : _pairParts.contains(wanted)
            ? wanted
            : term;
    // "Hated" and "to hate" ask for a verb, "a hope" and "the hope" for a noun: those come first.
    // "A lot" is an expression, not a kind of lot.
    final before = first.containsKey(wanted) && wanted.startsWith('a ')
        ? null
        : _asksFor.firstMatch(english)?[1]?.toLowerCase();
    final form =
        term != wanted && (wanted.endsWith('ed') || wanted.endsWith('ing'));
    // "Officials" are people.
    final areThings =
        term != wanted && wanted.endsWith('s') && _isThingToo(term);
    final asked = before == 'to' || before == null && form
        ? 'verb'
        : before == null && !areThings
            ? null
            : 'noun';
    // Groups: the kind asked for, chosen or not; then chosen, mean it, chosen for the base, mean the base, mention it.
    final found = <(int group, int score, int order, _Word word)>[];
    for (final sought in {term, base}) {
      final own = sought == term;
      final best = (first[sought] ?? const []) as List;
      final entries = {
        for (final key in [sought.split(' ').first, ...best])
          ...?_meaningPlaces[key],
      };
      for (final order in entries) {
        final (word, parts) = _meaningParts[order];
        final at = parts.indexOf(sought);
        final place = best.indexOf('${word.pos}|${word.stem}');
        final from = word.pos == asked ? 0 : 2;
        if (place >= 0) {
          found.add((own ? from : 4, -place, order, word));
        } else if (at >= 0) {
          found.add((
            own ? from + 1 : 5,
            word.common - 2 * at - (_isPaired(word) ? 3 : 0),
            order,
            word
          ));
        } else if (own &&
            parts.any((part) =>
                part.contains(sought) && ' $part '.contains(' $sought '))) {
          found.add((6, word.common, order, word));
        }
      }
    }
    found.sort((a, b) => [
          a.$1 - b.$1,
          b.$2 - a.$2,
          b.$4.common - a.$4.common,
          a.$3 - b.$3,
        ].firstWhere((difference) => difference != 0, orElse: () => 0));
    var numbers = _searchNumber(english);
    if (numbers.isEmpty) numbers = _searchAmount(english);
    // A word that is both adjective and noun, as white is, is listed once.
    final byLemma = {for (final entry in numbers) entry.lemma: entry};
    for (final (_, _, _, word) in found) {
      final entry = _entryOf(word);
      byLemma.putIfAbsent(entry.lemma, () => entry);
    }
    if (byLemma.isEmpty) {
      if (_derived(wanted) case final entry?) return [entry];
    }
    return [...byLemma.values];
  }

  static final _built = RegExp(
      r'^(?:(un)?([a-z]{2,})[ai]ble|([a-z]{3,})less|(un|re|mis)([a-z]{3,}))$');
  static final _inflected = RegExp(r'(ed|ing|s)$');

  /// A word that no entry means, made of one that an entry does: "drinkable", "unpaid",
  /// "treeless", "reread".
  Entry? _derived(String wanted) {
    final rules = _english['derived'] as Map;
    final folds = wanted.endsWith('fold')
        ? _count(wanted.substring(0, wanted.length - 4))
        : 0;
    if (folds > 1) {
      final fold = (_english['fold'] as Map)['word'];
      return _inWords('${_spell(folds)} $fold', wanted, 'adverb');
    }
    final match = _built.firstMatch(wanted);
    if (match == null || (rules['never'] as List).contains(wanted)) return null;
    final irregular = _english['irregular'] as Map;
    final able = match[2], less = match[3], again = match[5];
    Entry? verbOf(String form) {
      final isWord = _isExact(form) ||
          again != null &&
              (_inflected.hasMatch(form) && _isKnown(form) ||
                  irregular.containsKey(form));
      if (!isWord) return null;
      final found = _searchPhrase('to $form', form)
          .take(again != null && match[4] != 'un' ? 1 : 3)
          .where((entry) => entry.pos == 'verb');
      return (again != null && match[4] != 'un'
              ? null
              : found
                  .where((entry) => _objectVerbs.contains(entry.stem))
                  .firstOrNull) ??
          found.firstOrNull;
    }

    if (able != null) {
      final last = able[able.length - 1];
      final verb = [
        able,
        '${able}e',
        if (last == able[able.length - 2]) able.substring(0, able.length - 1),
        if (last == 'i') '${able.substring(0, able.length - 1)}y',
      ]
          .map(verbOf)
          .where((entry) => entry != null && _objectVerbs.contains(entry.stem))
          .firstOrNull;
      if (verb == null) return null;
      final lemma =
          conjugate(verb.stem, ['converb', 'in-order-to']).firstOrNull;
      if (lemma == null) return null;
      return _inWords('$lemma ${rules[match[1] == null ? 'able' : 'unable']}',
          wanted, 'adjective');
    }
    if (less != null) {
      final thing =
          _isExact(less) ? _searchPhrase('the $less', less).firstOrNull : null;
      if (thing?.pos != 'noun') return null;
      final lemma = decline(thing!.stem, ['without']).firstOrNull;
      return lemma == null ? null : _inWords(lemma, wanted, 'adjective');
    }
    final verb = verbOf(again!);
    if (match[4] != 'un') {
      final before = (rules['before'] as Map)[match[4]];
      return verb == null
          ? null
          : _inWords(
              '$before ${verb.lemma}',
              'to ${match[4]}${_formsOf(again).where(_isExact).firstOrNull ?? again}',
              'verb',
              '$before ${verb.stem}');
    }
    if (verb != null && _wasDone(again) && _objectVerbs.contains(verb.stem)) {
      final lemma =
          conjugate(verb.stem, ['passive', 'negative', 'past-perfect', '3'])
              .firstOrNull;
      return lemma == null ? null : _inWords(lemma, wanted, 'adjective');
    }
    final quality =
        _isExact(again) ? _searchPhrase(again, again).firstOrNull : null;
    return quality?.pos == 'adjective'
        ? _inWords('${quality!.lemma} ${rules['not']}', wanted, 'adjective')
        : null;
  }

  /// What it costs to turn one English word into another: 2 for a letter too many,
  /// too few or wrong, but 1 for the usual slips: a doubled letter, a vowel for
  /// another, two letters in the wrong order. Stops once it must be over [limit].
  static int _misspelling(String typed, String known, int limit) {
    bool isVowel(String ch) => 'aeiouy'.contains(ch);
    final rows = [
      [for (var j = 0; j <= known.length; j++) j]
    ];
    for (var i = 1; i <= typed.length; i++) {
      final a = typed[i - 1], before = i > 1 ? typed[i - 2] : '';
      final row = [2 * i];
      for (var j = 1; j <= known.length; j++) {
        final b = known[j - 1], last = j > 1 ? known[j - 2] : '';
        row.add([
          rows[i - 1][j] + (a == before ? 1 : 2),
          row[j - 1] + 1,
          rows[i - 1][j - 1] +
              (a == b
                  ? 0
                  : isVowel(a) && isVowel(b)
                      ? 1
                      : 2),
          if (a == last && before == b) rows[i - 2][j - 2] + 1,
        ].reduce((x, y) => x < y ? x : y));
      }
      if (row.every((cost) => cost > limit) &&
          rows.last.every((cost) => cost > limit)) {
        return limit + 1;
      }
      rows.add(row);
    }
    return rows.last.last;
  }

  /// The English words of all meanings, with how many meanings have them.
  late final Map<String, int> _vocabulary = _countEnglish();

  /// Those of them that are the whole meaning of a common Uyghur word.
  final _usedDaily = <String>{};

  Map<String, int> _countEnglish() {
    final counts = <String, int>{};
    for (final (entry, parts) in _meaningParts) {
      for (final part in parts) {
        for (final word in part.split(' ')) {
          if (!_englishWord.hasMatch(word)) continue;
          counts[word] = (counts[word] ?? 0) + 1;
          if (part == word && entry.common > 0) _usedDaily.add(word);
        }
      }
    }
    for (final MapEntry(key: form, value: word)
        in (_english['irregular'] as Map).entries) {
      if (counts.containsKey(word)) {
        counts.putIfAbsent(form as String, () => 1);
        if (_usedDaily.contains(word)) _usedDaily.add(form);
      }
    }
    // Those with an answer chosen by hand are the everyday ones.
    for (final word in [
      ...(_english['first'] as Map).keys,
      ..._english['skip'] as List
    ]) {
      if (counts[word] case final count?) {
        counts[word as String] = count + 20;
        _usedDaily.add(word);
      }
    }
    return counts;
  }

  static final _englishWord = RegExp(r'^[a-z]{3,}$');

  late final _sentenceEnds = [
    for (final end in (_english['sentences'] as Map)['ends'] as List)
      RegExp(end as String, caseSensitive: false)
  ];
  static final _noLetter = RegExp("[^a-z' ]");
  static String _inLetters(String text) =>
      text.toLowerCase().replaceAll(_noLetter, '').trim();

  static final _meaningEnd = RegExp('[,;(]');

  /// The one answer for the whole of a sentence, or null if each answer is for a part
  /// of it. "Wait!" is a command.
  Entry? _bestOf(String sentence, List<Entry> answers) {
    final whole = _inLetters(sentence), isWord = !whole.contains(' ');
    final first = answers.firstOrNull;
    final same = answers
        .where((entry) => entry.meanings.any((meaning) =>
            meaning.split(_meaningEnd).any((one) => _inLetters(one) == whole)))
        .firstOrNull;
    if (first == null || !isWord && same == null) return null;
    if (first.pos != 'verb' || !first.meanings.first.startsWith('to ')) {
      return first;
    }
    return (isWord ? search('please $whole').firstOrNull : same) ?? first;
  }

  /// "Hello! Where are you from?" is two sentences, each with its own answers; of
  /// several for the whole of one, the best.
  List<Entry>? _eachSentence(String said) {
    for (final end in _sentenceEnds) {
      final sentences = said.split(end);
      if (sentences.length < 2) continue;
      return [
        for (final sentence in sentences)
          if (search(sentence) case final answers)
            if (_bestOf(sentence, answers) case final best?)
              best
            else
              ...answers
      ];
    }
    return null;
  }

  late final _casual = _english['casual'] as Map;
  late final _casualPhrases = [
    for (final pair in _casual['phrases'] as List)
      (RegExp(pair[0] as String, caseSensitive: false), pair[1] as String)
  ];
  static final _severalWords = RegExp(r'\S\s+\S');
  static final _typedWord = RegExp('[a-z]+', caseSensitive: false);
  static final _smallLetter = RegExp('[a-z]');
  static final _wholeWord =
      RegExp("(?<![a-z'’])[a-z]+(?![a-z'’])", caseSensitive: false);

  /// An English text as it is typed in a hurry, written in full: "im hungry" is
  /// "i am hungry", and "how r u" is "how are you". Any other text is returned as it
  /// is. [search] does this by itself.
  static final _inNumber =
      RegExp(r'(?<=\b[0-9]{1,3}(?:,[0-9]{3})*),(?=[0-9]{3}\b)');

  String inFull(String english) {
    String own(String list, String word) =>
        (_casual[list] as Map)[word.toLowerCase()] as String? ?? word;
    if (!_severalWords.hasMatch(english)) {
      return english.replaceFirstMapped(
          _typedWord, (word) => own('alone', word[0]!));
    }
    // "WHERE ARE YOU" is not shouted here.
    final calm =
        english.contains(_smallLetter) ? english : english.toLowerCase();
    final said =
        // "1,500 books" is one number.
        calm
            .replaceAll(_inNumber, '')
            .replaceAllMapped(_wholeWord, (word) => own('words', word[0]!));
    return _casualPhrases.fold(
        said, (text, pair) => text.replaceAll(pair.$1, pair.$2));
  }

  /// Known English words for a misspelt one, likeliest first: receive for recieve.
  /// Empty for a word that can be found, or for several words.
  List<String> suggestEnglish(String english, {int most = 5}) {
    if (most <= 0) return [];
    final typed = _bare(english);
    if (!_englishWord.hasMatch(typed) || typed.length > _longest) return [];
    if (search(english).isNotEmpty) return [];
    final limit = typed.length < 4
        ? 1
        : typed.length < 7
            ? 2
            : 4;
    final found = <(String word, int count, int cost)>[
      for (final MapEntry(key: word, value: count) in _vocabulary.entries)
        if ((word.length - typed.length).abs() <= limit)
          if (_misspelling(typed, word, limit) case final cost
              when cost <= limit)
            (word, count, 2 * cost + (word[0] == typed[0] ? 0 : 1)),
    ];
    // "Arrrived" is "arrived", though only "arrive" is listed.
    if (_endedWord.firstMatch(typed) case final match?) {
      final ending = match[2]!,
          isMany = ending == 's',
          isY = ending[0] == 'i' && ending != 'ing';
      final stem = isY ? '${match[1]}y' : match[1]!;
      for (final word in _vocabulary.keys) {
        final base = isMany ? word : word.replaceFirst(_silentE, '');
        if ((isMany ? word.endsWith('s') : word.length < 4) ||
            (base.length - stem.length).abs() > 1) {
          continue;
        }
        final cost = _misspelling(stem, base, 2);
        final form =
            (isY ? base.replaceFirst(RegExp(r'y$'), '') : base) + ending;
        if (cost <= (limit < 2 ? limit : 2) &&
            !_vocabulary.containsKey(form) &&
            form != typed &&
            (isMany
                ? search(word).firstOrNull?.pos != 'adjective' &&
                    !word.endsWith('ed')
                : search('to $word').firstOrNull?.pos == 'verb') &&
            search(form).isNotEmpty) {
          found.add((form, 1, 2 * cost + (word[0] == typed[0] ? 0 : 1)));
        }
      }
    }
    found.sort((a, b) => a.$3 != b.$3
        ? a.$3 - b.$3
        : a.$2 != b.$2
            ? b.$2 - a.$2
            : a.$1.compareTo(b.$1));
    return {for (final (word, _, _) in found) word}.take(most).toList();
  }

  static final _endedWord = RegExp(r'^(.{3,}?)(ied|ies|ing|ed|s)$');
  static final _silentE = RegExp(r'(?<!e)e$');
  static final _typedEnglish =
      RegExp("(?<![a-z'’])[a-z]{4,40}(?![a-z'’])", caseSensitive: false);
  static final _shortNot = RegExp(
      r'^(ca|do|does|did|is|are|was|were|wo|would|could|should|have|has|had)nt$');
  static final _capital = RegExp('[A-Z]');
  static final _insideSentence =
      RegExp(r'[a-z0-9,;:] *$', caseSensitive: false);

  /// An English sentence with its slips put right: "where is my broter" is
  /// "where is my brother". Only a word that nothing is found for is changed, and only
  /// for an everyday one that is a letter or two away and begins alike. What is written
  /// with a capital inside a sentence is a name, and stays.
  String correctEnglish(String english) =>
      english.replaceAllMapped(_typedEnglish, (match) {
        final word = match[0]!, isCapital = word.startsWith(_capital);
        if (word.substring(1).contains(_capital) ||
            isCapital &&
                _insideSentence.hasMatch(english.substring(0, match.start))) {
          return word;
        }
        final typed = word.toLowerCase();
        if (const ['cannot', 'borne'].contains(typed) ||
            _shortNot.hasMatch(typed)) {
          return word;
        }
        // "Wanna" is understood as it is.
        if (!inFull('i $typed go').contains(typed)) return word;
        final likely = suggestEnglish(typed, most: 1).firstOrNull;
        if (likely == null ||
            likely[0] != typed[0] ||
            _formsOf(typed).any(_vocabulary.containsKey) ||
            _misspelling(typed, likely, 2) > 2) {
          return word;
        }
        // A rare word is no better than what was typed: "kevin" is no "kelvin".
        if (!_formsOf(likely).any(_usedDaily.contains)) return word;
        return isCapital
            ? likely[0].toUpperCase() + likely.substring(1)
            : likely;
      });

  final Map<String, dynamic> _linked;
  final Map<String, dynamic> _english;

  /// Each word with its meanings, made by the first search.
  late final List<(_Word, List<String>)> _meaningParts = [
    for (final word in _words)
      if (word.lemma == null)
        if (_partsOf(word) case final parts when parts.isNotEmpty)
          (word, parts),
  ];

  /// Which of those have an English word in a meaning, or are a "pos|stem".
  late final Map<String, List<int>> _meaningPlaces = () {
    final places = <String, List<int>>{};
    for (final (at, (word, parts)) in _meaningParts.indexed) {
      void add(String key) {
        final list = places[key] ??= [];
        if (list.isEmpty || list.last != at) list.add(at);
      }

      add('${word.pos}|${word.stem}');
      for (final part in parts) {
        part.split(' ').forEach(add);
      }
    }
    return places;
  }();

  late final Set<String> _allParts = {
    for (final (word, parts) in _meaningParts)
      if (!_isPaired(word)) ...parts,
  };
  late final Set<String> _pairParts = {
    for (final (word, parts) in _meaningParts)
      if (_isPaired(word)) ...parts,
  };

  /// A pair such as گۈل-چېچەك "flowers", which comes after the plain word گۈل.
  static bool _isPaired(_Word word) => word.stem.contains('-');

  List<String> _partsOf(_Word word) => [
        for (final meaning in word.strings('meanings'))
          ...meaning.replaceAll(_brackets, ' ').split(_separators).map(_bare),
      ];

  static final _brackets = RegExp(r'\([^)]*\)');
  static final _separators = RegExp('[,;/]');
  static final _notLetters = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  static final _leading = RegExp('^(to|a|an|the) ');

  /// "Colour" is looked up as "color", in searches and in meanings alike.
  String _spelt(String english) => english
      .split(' ')
      .map((word) => _spellings[word] as String? ?? word)
      .join(' ');

  late final _spellings = _english['spellings'] as Map;

  /// "To go" and "a house" are found as "go" and "house".
  String _bare(String english) {
    var text = english.trim();
    if (!_isPlain(text)) {
      text = text
          .replaceAll('İ', 'i')
          .toLowerCase()
          .replaceAll(_notLetters, ' ')
          .trim();
    }
    // "A lot" has an answer of its own.
    if ((_english['first'] as Map).containsKey(text)) return text;
    return _spelt(text.replaceFirst(_leading, ''));
  }

  /// Only the letters a to z and single spaces, as most meanings are.
  static bool _isPlain(String text) {
    var before = 0x20;
    for (var i = 0; i < text.length; i++) {
      final ch = text.codeUnitAt(i);
      if ((ch < 0x61 || ch > 0x7a) && (ch != 0x20 || before == 0x20)) {
        return false;
      }
      before = ch;
    }
    return true;
  }

  /// What يالۋۇرت is built on: يالۋۇر.
  String? _causativeOf(String word) {
    for (final end in const ['ماق', 'مەك']) {
      for (final one in analyze(word + end)) {
        if (one.entry.pos == 'verb' &&
            one.tags.join(',') == 'causative,infinitive' &&
            one.entry.stem != word) {
          return one.entry.stem;
        }
      }
    }
    return null;
  }

  /// The forms of a verb carrying exactly these tags,
  /// e.g. `conjugate('كەلمەك', ['past', '1sg'])`.
  List<String> conjugate(String word, List<String> tags) {
    final verbs = _mainOf(word).where((w) => w.pos == 'verb');
    // "Reread" is no verb of the dictionary, but its forms are those of "read".
    final bareVerb = _withoutBefore(word);
    if (bareVerb != word && verbs.isEmpty) {
      final before = word.substring(0, word.length - bareVerb.length);
      return [for (final form in conjugate(bareVerb, tags)) before + form];
    }
    // "Make beg", يالۋۇرت, is no word of the dictionary, but is built on يالۋۇر.
    if (verbs.isEmpty) {
      final on = _causativeOf(word);
      if (on == null) return const [];
      final start = word.substring(0, word.length - 1);
      return conjugate(on, ['causative', ...tags])
          .where((form) => form.startsWith(start))
          .take(1)
          .toList();
    }
    final forms = _inflect(verbs, tags);
    final whole = verbs.firstOrNull?.stem ?? '';
    final stem = _linked['stem'] as String;
    if (whole != stem && !whole.endsWith(' $stem')) return forms;
    final before = _linked['beforeVowel'] as String;
    final vowels = _linked['vowels'] as String;
    final start = whole.substring(0, whole.length - stem.length);
    return {
      for (final form
          in _inflect(_mainOf(before).where((w) => w.pos == 'verb'), tags))
        if (form.length > before.length && vowels.contains(form[before.length]))
          start + form,
      ...forms,
    }.toList();
  }

  /// The same for everything that is not a verb,
  /// e.g. `decline('بالا', ['plural', 'dative'])`.
  List<String> decline(String word, List<String> tags) =>
      _inflect(_mainOf(word).where((w) => w.pos != 'verb'), tags);

  /// What to build forms of: for ماڭا or the spelling شۇئار,
  /// the words مەن and شوئار.
  Iterable<_Word> _mainOf(String word) {
    final found = _find(word);
    return found.isNotEmpty && found.every((w) => w.lemma != null)
        ? _find(found.first.lemma!)
        : found;
  }

  /// An irregular form listed under its word, not just another spelling. ئۈچىسى is rarer than the regular ئۈچى.
  static bool _isException(_Word word) =>
      word.lemma != null &&
      word.pos != 'numeral' &&
      !word
          .strings('tags')
          .any(const {'old-spelling', 'spoken', 'old-form'}.contains);

  List<String> _inflect(Iterable<_Word> entries, List<String> tags) {
    int count(List<String> list, String tag) =>
        list.where((t) => t == tag).length;
    // The grammar has loops, so only follow suffixes that were asked for.
    bool asked(_State _, List<String> used) =>
        used.every((t) => count(used, t) <= count(tags, t));
    // Listed exceptions (سىڭلىسى) first, then common words; then endings in the order asked for, so that
    // his + in + being gives قولىدىكى before قولدىكىسى.
    int rank(_Word word) => word.common + (_isException(word) ? 100 : 0);
    final byCommon = entries.indexed.toList()
      ..sort((a, b) =>
          rank(a.$2) != rank(b.$2) ? rank(b.$2) - rank(a.$2) : a.$1 - b.$1);
    final forms = <String>{}, others = <String>{};
    for (final (_, entry) in byCommon) {
      _walk(
          _State.stem(entry), _stateOf(entry), entry.strings('tags'), [], asked,
          (hit) {
        if (hit.tags.length != tags.length) return;
        final inOrder = hit.tags.join(' ') == tags.join(' ');
        (inOrder ? forms : others).add(_show(entry.stem, _decode(hit.text)));
      });
    }
    return {...forms, ...others}.toList();
  }
}

/// A rule of the table "plainer". Its pattern is only made when it is first needed.
class _Plainer {
  _Plainer(this.rule) : always = _plainTextOf(rule['said'] as String);

  final Map rule;
  final String always;
  late final pattern = RegExp(rule['said'] as String);

  static final _plain = RegExp("[a-z ']");

  /// The longest plain text that whatever fits a pattern must contain: " managed to "
  /// for "^(.+) managed to (.+)\$". Without it there is no need to make or try the
  /// pattern.
  static String _plainTextOf(String pattern) {
    var depth = 0, run = '', longest = '';
    void end() {
      if (run.length > longest.length) longest = run;
      run = '';
    }

    for (var i = 0; i < pattern.length; i++) {
      final c = pattern[i];
      if (c == r'\') {
        i++;
      } else if (c == '[') {
        while (pattern[i] != ']') {
          i += pattern[i] == r'\' ? 2 : 1;
        }
      } else if (c == '(') {
        depth++;
      } else if (c == ')') {
        depth--;
        continue;
      } else if (depth > 0) {
        continue;
      } else if (c == '|') {
        return '';
      } else if (c == '?' || c == '*' || c == '{') {
        // May be left out.
        if (run.isNotEmpty) run = run.substring(0, run.length - 1);
      } else if (_plain.hasMatch(c)) {
        run += c;
        continue;
      }
      if (depth == 0 || c == '(') end();
    }
    end();
    return longest;
  }
}
