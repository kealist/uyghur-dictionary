// Port of js/src/engine.js. Keep the two in step; tests/cases.json and
// tools/parity.sh check that they agree.
import 'scripts.dart';

const _vowels = 'aeouöüéi';
// Final b and d are said as p and t, so they harden a suffix too: كىتابقا.
const _hard = 'ptcxsšfqkhbd';
const _vowelSymbols = 'aeouöüéiıAUW';

bool _isVowel(String ch) => _vowels.contains(ch);

int _lastVowel(String s) {
  for (var i = s.length - 1; i >= 0; i--) {
    if (_isVowel(s[i])) return i;
  }
  return -1;
}

String _last(String s) => s.isEmpty ? '' : s[s.length - 1];

/// The part of a surface form that no later suffix can change.
String _stablePart(String s) {
  final i = _lastVowel(s);
  if (i >= 0 && i >= s.length - 2 && (s[i] == 'a' || s[i] == 'e')) {
    return s.substring(0, i);
  }
  return s.endsWith('l') ? s.substring(0, s.length - 1) : s;
}

final _compound = RegExp(r"[aeiuüé]w(al|et|er)$|^'ekel$");
class _Arc {
  _Arc(Map<String, dynamic> json)
      : forms = json['form'] is String
            ? {'c': json['form'] as String, 'v': json['form'] as String}
            : (json['form'] as Map).cast<String, String>(),
        varies = json['form'] is! String,
        tags = [
          ...(json['tags'] as List).cast<String>(),
          ...((json['add'] as List?) ?? const []).cast<String>(),
        ],
        to = json['to'] as String?,
        harmony = json['harmony'] as String?,
        only = json['only'] as String?,
        unless = json['unless'] as String?,
        after = json['after'] as String?,
        drop = json['drop'] as String?,
        keep = json['keep'] == true,
        compound = json['compound'] == true,
        isFinal = json['final'] == true;

  _Arc.plain(String form)
      : forms = {'c': form, 'v': form},
        varies = false,
        tags = const [],
        to = null,
        harmony = null,
        only = null,
        unless = null,
        after = null,
        drop = null,
        keep = false,
        compound = false,
        isFinal = true;

  final Map<String, String> forms;

  /// Whether the suffix differs after a vowel.
  final bool varies;
  final List<String> tags;
  final String? to, harmony, only, unless, after, drop;
  final bool keep, compound, isFinal;
}

class _State {
  _State(this.text, this.harmony,
      {required this.single, required this.fixed, this.short});

  factory _State.stem(_Word verb) {
    final last = verb.code.split(' ').last; // of two words, as in ياردەم بەر
    return _State(
      verb.code,
      verb.harmony,
      fixed: verb.fixed,
      short: verb.short,
      single: last.split('').where(_isVowel).length == 1 ||
          (verb.pos == 'verb' && _compound.hasMatch(last)),
    );
  }

  final String text, harmony;

  /// The stem used before a possessive vowel (ئورۇن → ئورن).
  final String? short;
  final bool single, fixed;

  /// The start that this state shares with every form made from it.
  String get stableStart {
    final stable = _stablePart(text);
    final other = short;
    if (other == null) return stable;
    var i = 0;
    while (i < stable.length && i < other.length && stable[i] == other[i]) {
      i++;
    }
    return stable.substring(0, i);
  }

  String _pick(_Arc arc) {
    final last = _last(text);
    if (!_isVowel(last) || last.isEmpty) return arc.forms['c']!;
    if (single && (last == 'u' || last == 'ü') && arc.forms['v1r'] != null) {
      return arc.forms['v1r']!;
    }
    if (single && arc.forms['v1'] != null) return arc.forms['v1']!;
    return arc.forms['v']!;
  }

  bool allows(_Arc arc) {
    final after = arc.after;
    if (after != null) {
      final last = _last(text);
      return after.length == 1
          ? last == after
          : _isVowel(last) == (after == 'vowel');
    }
    if (arc.drop != null) return text.endsWith(arc.drop!);
    if (arc.only == null && arc.unless == null) return true;
    var consonant = '';
    for (var i = text.length - 1; i >= 0 && consonant.isEmpty; i--) {
      if (!_isVowel(text[i])) consonant = text[i];
    }
    return arc.only != null ? consonant == arc.only : consonant != arc.unless;
  }

  /// Join one suffix, applying harmony, assimilation and vowel weakening.
  _State attach(_Arc arc) {
    final other = arc.varies &&
            (arc.forms['c']!.startsWith('i') || arc.forms['c']!.startsWith('U'))
        ? short
        : null;
    final pattern = other != null ? arc.forms['c']! : _pick(arc);
    final base = other ?? text;
    final back = harmony == 'back';
    var out = arc.drop == null
        ? base
        : base.substring(0, base.length - arc.drop!.length);

    if (pattern.isNotEmpty && arc.drop == null && !fixed && other == null) {
      final at = _lastVowel(out);
      final vowel = at < 0 ? '' : out[at];
      final endsInVowel = at == out.length - 1;
      final startsWithVowel = _vowelSymbols.contains(pattern[0]);
      final opens = endsInVowel
          ? !startsWithVowel &&
              pattern.length > 1 &&
              _vowelSymbols.contains(pattern[1])
          : at == out.length - 2 && startsWithVowel;
      if (opens &&
          !(arc.keep && endsInVowel) &&
          (vowel == 'a' || vowel == 'e')) {
        var weak = 'i';
        if (single) {
          final raises =
              vowel == 'e' || pattern[0] == 'i' || pattern[0] == 'U';
          weak = raises ? 'é' : vowel;
        }
        out = out.substring(0, at) + weak + out.substring(at + 1);
      }
    }

    for (final symbol in pattern.split('')) {
      final prev = _last(out);
      final voiceless = prev.isNotEmpty && _hard.contains(prev);
      switch (symbol) {
        case 'A':
          out += back ? 'a' : 'e';
        case 'W':
          out += back ? 'u' : 'ü';
        case 'K':
          out += back ? 'q' : 'k';
        case 'ı':
          out += 'i';
        case 'D':
          out += voiceless ? 't' : 'd';
        case 'G':
          final hard = voiceless || prev == 'ğ' || prev == 'g';
          out += hard
              ? (back || prev == 'q' ? 'q' : 'k')
              : (back ? 'ğ' : 'g');
        case 'U':
          final i = _lastVowel(out);
          final v = i < 0 ? '' : out[i];
          out += v == 'o' || v == 'u'
              ? 'u'
              : v == 'ö' || v == 'ü'
                  ? 'ü'
                  : 'i';
        default:
          out += symbol;
      }
    }

    return _State(
      out,
      arc.harmony ?? harmony,
      fixed: pattern.isEmpty && fixed,
      short: pattern.isEmpty ? short : null,
      single: pattern.isEmpty ? single : arc.compound,
    );
  }
}

class _Word {
  _Word(this.pos, this.code, this.stem, this.harmony, this.json,
      {required this.short, required this.fixed});

  final String pos, code, stem, harmony;
  final Map<String, dynamic> json;
  final String? short;
  final bool fixed;

  /// The word that this irregular form (ماڭا) belongs to (مەن).
  String? get lemma => json['lemma'] as String?;
  /// How common the word is, from 0 to 8.
  int get common => json['common'] as int? ?? 0;
  bool get harmonyGuessed => json['harmonyGuessed'] == true;
  bool get fixedGuessed => json['fixedGuessed'] == true;

  _Word copy({String? short, required bool fixed}) =>
      _Word(pos, code, stem, harmony, json, short: short, fixed: fixed);

  List<String> strings(String key) =>
      ((json[key] as List?) ?? const []).cast<String>();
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
    required this.approximateMeanings,
    required this.turkish,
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

  /// Reached through a Turkish translation, so only a hint.
  final List<String> approximateMeanings;
  final String? turkish;

  /// True when the sources do not settle how this word changes, so forms made
  /// from it may be wrong.
  final bool uncertain;
}

/// One way to read a conjugated or declined word.
class Reading {
  const Reading(this.entry, this.tags, this.steps, {this.before = ''});

  final Entry entry;
  final List<String> tags;

  /// The word as it grows, one suffix at a time, starting from the stem.
  final List<String> steps;

  /// In a hyphenated word such as ئاتا-ئانىسى, the parts before the last (ئاتا).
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

/// A word in running text: with hyphens, apostrophes, and numbers such as 1,5.
final _inText = RegExp(
    r"[\p{L}\p{M}\p{N}\u200b-\u200f]+(?:(?:['’ʼ‘`\-‐‑–]|(?<=\p{N})[.,](?=\p{N}))[\p{L}\p{M}\p{N}\u200b-\u200f]+)*",
    unicode: true);

class _Hit {
  _Hit(this.text, this.tags, this.steps);
  final String text;
  final List<String> tags, steps;
}

class UyghurDictionary {
  /// Takes the decoded contents of data/grammar.json, and the "verbs",
  /// "nouns" and "functionWords" lists. [extraMeanings] maps a verb stem to English meanings, used where the lexicon
  /// has none.
  UyghurDictionary(Map<String, dynamic> grammar, Map<String, dynamic> lexicon,
      {Map<String, List<String>> extraMeanings = const {}})
      : _scripts = Scripts(grammar),
        _startStates = (grammar['start'] as Map).cast<String, String>(),
        _numbers = grammar['numbers'] as Map<String, dynamic>,
        _rare = _ranking(grammar, 'rare'),
        _nounEndings = _ranking(grammar, 'nounEndings'),
        _english = grammar['english'] as Map<String, dynamic>,
        _spellingStages = _stages(grammar['oldSpellings'] as List),
        _citation = _Arc.plain(grammar['citation'] as String) {
    final states = grammar['states'] as Map<String, dynamic>;
    List<_Arc> expand(String name) => _arcs[name] ??= [
          for (final arc in (states[name] as List).cast<Map<String, dynamic>>())
            if (arc['use'] != null) ...expand(arc['use'] as String) else _Arc(arc),
        ];
    states.keys.forEach(expand);

    for (final entry
        in (lexicon['verbs'] as List).cast<Map<String, dynamic>>()) {
      final stem = entry['stem'] as String;
      final extra = extraMeanings[stem];
      final json = extra == null || entry['meanings'] != null
          ? entry
          : {...entry, 'meanings': extra};
      _add('verb', json);
    }
    for (final list in ['nouns', 'functionWords']) {
      for (final json in (lexicon[list] as List).cast<Map<String, dynamic>>()) {
        _add(json['pos'] as String, json);
      }
    }
  }

  final Scripts _scripts;
  final Map<String, String> _startStates;
  final _Arc _citation;
  final Map<String, List<_Arc>> _arcs = {};
  final List<_Word> _words = [];
  final Map<String, List<_Word>> _byStart = {};

  /// Number of words in the dictionary.
  int get size => _words.length;

  void _add(String pos, Map<String, dynamic> json) {
    final stem = json['stem'] as String;
    final short = json['short'] as String?;
    final word = _Word(
        pos, _encode(stem)!, stem, json['harmony'] as String, json,
        short: short == null ? null : _encode(short),
        fixed: json['fixed'] == true);
    _words.add(word);
    (_byStart[_State.stem(word).stableStart] ??= []).add(word);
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

  Entry _describe(_Word verb) {
    final code = _lemma(verb);
    return Entry(
      pos: verb.pos,
      lemma: _decode(code),
      latin: _scripts.write(code, 'latin'),
      ipa: _scripts.write(code, 'ipa'),
      stem: verb.stem,
      meanings: verb.strings('meanings'),
      approximateMeanings: verb.strings('approx'),
      turkish: verb.json['turkish'] as String?,
      uncertain: verb.harmonyGuessed || verb.fixedGuessed,
    );
  }

  Iterable<_Hit> _walk(
    _State state,
    String name,
    List<String> tags,
    List<String> steps,
    bool Function(_State state, List<String> tags) keep,
  ) sync* {
    for (final arc in _arcs[name]!) {
      if (!state.allows(arc)) continue;
      final next = state.attach(arc);
      final nextTags = [...tags, ...arc.tags];
      if (!keep(next, nextTags)) continue;
      final nextSteps =
          arc.forms['c']!.isEmpty ? steps : [...steps, next.text];
      if (arc.isFinal) {
        yield _Hit(next.text, nextTags, nextSteps);
      } else {
        yield* _walk(next, arc.to!, nextTags, nextSteps, keep);
      }
    }
  }

  /// Where the lexicon only guesses, try both; a final a/e follows harmony.
  List<_Word> _options(_Word word) {
    var options = [word];
    if (word.harmonyGuessed) {
      options = [
        for (final harmony in const ['front', 'back'])
          () {
            final code = word.code
                .replaceFirst(RegExp(r'[ae]$'), harmony == 'back' ? 'a' : 'e');
            return _Word(word.pos, code, _decode(code), harmony, word.json,
                short: word.short, fixed: word.fixed);
          }(),
      ];
    }
    if (word.fixedGuessed) {
      return [
        for (final o in options) ...[o, o.copy(short: o.short, fixed: true)],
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

  late final Set<String> _firstOfTwo = {
    for (final word in _words)
      if (word.code.contains(' ')) word.code.split(' ').first,
  };

  /// The words of a text in order, each with its place and its readings. Two words
  /// that are one entry, such as ياردەم بەردى, come as one.
  List<TextWord> analyzeText(String text) {
    final found = _inText.allMatches(text).toList();
    final out = <TextWord>[];
    for (var i = 0; i < found.length; i++) {
      final word = found[i][0]!, start = found[i].start;
      if (i + 1 < found.length &&
          text.substring(found[i].end, found[i + 1].start).trim().isEmpty &&
          _scripts.candidates(word).any((codes) => codes.any(_firstOfTwo.contains))) {
        final both = text.substring(start, found[i + 1].end);
        final readings = analyze(both);
        if (readings.isNotEmpty) {
          out.add(TextWord(both, start, readings));
          i++;
          continue;
        }
      }
      out.add(TextWord(word, start, analyze(word)));
    }
    return out;
  }

  /// Every reading of a conjugated or declined word in any script, simplest first.
  /// In a word such as ئاتا-ئانىسى the last part carries the endings, so that is
  /// the part described; [Reading.before] holds the rest (ئاتا).
  List<Reading> analyze(String word) {
    final parts = trimWord(word).split(RegExp('[-‐‑–—]+'));
    final last = parts.removeLast();
    final number = RegExp(r'^\p{N}+$', unicode: true);
    if (!parts.every((p) => number.hasMatch(p) || _readWord(p).isNotEmpty)) {
      return [];
    }
    final before = parts.map((p) => convert(p, 'arabic')).join('-');
    final readings = [
      for (final r in last.startsWith(RegExp('[0-9]'))
          ? _readNumber(last)
          : _readWord(last))
        Reading(r.entry, r.tags, r.steps,
            before: [before, r.before].where((p) => p.isNotEmpty).join('-')),
    ];
    // After a hyphen دە is the particle (چۈشتى-دە), not "say!".
    bool particle(Reading r) => parts.isNotEmpty && r.entry.pos == 'particle';
    return [
      ...readings.where(particle),
      ...readings.where((r) => !particle(r)),
    ];
  }

  final List<List<(RegExp, String)>> _spellingStages;
  final Set<String> _rare, _nounEndings;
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

  /// A number in digits with an ending (40تىن) or stuck to a word (1934يىلى).
  List<Reading> _readNumber(String word) {
    final match = RegExp(r'^([0-9]+(?:[.,][0-9]+)*)(.*)$', dotAll: true)
        .firstMatch(word)!;
    final number = match[1]!, rest = match[2]!;
    final ending = convert(rest, 'arabic').replaceFirst(RegExp('^ئ'), '');
    // Endings weaken the last vowel of يەتتە and ئالتە: 7دىن is read يەتتىدىن.
    // Not everyone matches the ending to the number (50قا), so then try the others.
    for (final spoken in [
      _spokenEnd(number.replaceAll(RegExp('[.,]'), '')),
      ...(_numbers['ones'] as List).cast<String>(),
      ...(_numbers['tens'] as List).cast<String>(),
    ].nonNulls) {
      final found = [
        for (final start in {spoken, spoken.replaceFirst(RegExp(r'[ەا]$'), 'ى')})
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
                  approximateMeanings: r.entry.approximateMeanings,
                  turkish: r.entry.turkish,
                  uncertain: r.entry.uncertain,
                ),
                r.tags,
                [for (final s in r.steps) number + s.substring(spoken.length)],
              ),
      ];
      if (found.isNotEmpty) return found;
    }
    return [
      for (final r in _readWord(rest))
        Reading(r.entry, r.tags, r.steps, before: number),
    ];
  }

  /// Older books write باشلىغى and بولۇب for باشلىقى and بولۇپ.
  /// If that does not explain a word, then spellings by ear: بولۇدۇغان, كىلىدۇ, بولمايتى, سورۇدۇم.
  List<Reading> _readOldSpelling(String word) {
    for (final rules in _spellingStages) {
      final found = _readSpelling(word, rules);
      if (found != null) return found;
    }
    return [];
  }

  /// Each stage adds its rules to those of the stages before it.
  static List<List<(RegExp, String)>> _stages(List<dynamic> stages) {
    final rules = <(RegExp, String)>[];
    return [
      for (final stage in stages)
        [
          ...rules
            ..addAll([
              for (final rule in stage as List)
                (RegExp(rule[0] as String, unicode: true), rule[1] as String),
            ]),
        ],
    ];
  }

  List<Reading>? _readSpelling(String word, List<(RegExp, String)> spellings) {
    for (final codes in _scripts.candidates(word)) {
      final changed = <String>[];
      for (final code in codes) {
        var modern = code;
        for (final (find, put) in spellings) {
          modern = modern.replaceAll(find, put);
        }
        if (modern != code) changed.add(modern);
      }
      final found = _readingsOf(changed);
      if (found.isNotEmpty) {
        return [
          for (final r in _simplestFirst(found))
            Reading(r.entry, ['old-spelling', ...r.tags], r.steps),
        ];
      }
    }
    return null;
  }

  List<Reading> _readWord(String word) {
    for (final codes in _scripts.candidates(word)) {
      final found = _readingsOf(codes);
      if (found.isEmpty) continue;
      // Typed without accents, "kordum" may also be kördüm: list those after.
      final others = _readingsOf([
        if (_scripts.isPlain(word))
          for (final code in _scripts.readLoosely(word))
            if (!codes.contains(code)) code,
      ]);
      return [..._simplestFirst(found), ..._simplestFirst(others)];
    }
    return _readOldSpelling(word);
  }

  /// The readings of each spelling in turn. A word typed without accents has up to
  /// 256 of them, sharing most stems and endings, so all are followed in one walk.
  List<Reading> _readingsOf(List<String> targets) {
    final found = {for (final target in targets) target: <String, Reading>{}};
    final starts = {''};
    final longest = targets.fold(0, (n, target) => target.length > n ? target.length : n);
    for (var end = 1; end <= longest; end++) {
      for (final target in targets) {
        if (end <= target.length) starts.add(target.substring(0, end));
      }
    }
    bool keep(_State state, List<String> _) => starts.contains(state.stableStart);
    for (final start in starts) {
      for (final verb in _byStart[start] ?? const <_Word>[]) {
        for (final option in _options(verb)) {
          final hits = _walk(_State.stem(option), _stateOf(option), option.strings('tags'),
              [option.code], keep);
          for (final hit in hits) {
            found[hit.text]?.putIfAbsent(
              '${option.pos}|${option.stem}|${option.json['short'] ?? ''}|'
              '${hit.tags.join(' ')}',
              () => Reading(_describe(option), hit.tags,
                  hit.steps.map(_decode).toList()),
            );
          }
        }
      }
    }
    return [for (final target in targets) ...found[target]!.values];
  }

  static Set<String> _ranking(Map<String, dynamic> grammar, String name) =>
      {...((grammar['ranking'] as Map<String, dynamic>)[name] as List).cast<String>()};

  // A word with no meaning counts as one step further: such entries are often
  // plain forms of a better one, like a noun قالدى beside قالماق "to remain".
  // So does a bare command: ياغ is more often "fat" than "rain!".
  // A rare word that looks like a form of a common one counts as two steps further:
  // ئېلىپ is more often "taking" than "alif".
  int _distance(Reading r) =>
      r.steps.length +
      (_rare.contains('${r.entry.pos}|${r.entry.stem}') ? 2 : 0) +
      (r.entry.meanings.isEmpty && r.entry.approximateMeanings.isEmpty ? 1 : 0) +
      (r.steps.length == 1 && r.tags.firstOrNull == 'imperative' ? 1 : 0);

  // With a noun ending, a word that is both is the noun: بالىلار is "children", not "immature".
  List<Reading> _simplestFirst(List<Reading> found) {
    final nouns = {
      for (final r in found)
        if (r.entry.pos == 'noun' && r.entry.meanings.isNotEmpty) r.entry.stem,
    };
    int oddly(Reading r) => r.entry.pos == 'adjective' &&
            nouns.contains(r.entry.stem) &&
            r.tags.any(_nounEndings.contains)
        ? 1
        : 0;
    // List.sort is not stable, so the original position breaks ties.
    final indexed = found.indexed.toList()
      ..sort((a, b) {
        final bySteps = _distance(a.$2) - _distance(b.$2);
        if (bySteps != 0) return bySteps;
        final byUse = oddly(a.$2) - oddly(b.$2);
        if (byUse != 0) return byUse;
        final byMeanings =
            b.$2.entry.meanings.length - a.$2.entry.meanings.length;
        return byMeanings != 0 ? byMeanings : a.$1 - b.$1;
      });
    return [for (final (_, reading) in indexed) reading];
  }

  List<_Word> _find(String word) {
    for (final codes in _scripts.candidates(word)) {
      final found = [
        for (final entry in _words)
          if (codes.contains(entry.code) || codes.contains(_lemma(entry))) entry,
      ];
      if (found.isNotEmpty) return found;
    }
    return [];
  }

  /// Rewrites a text in another script: arabic, latin (ULY), yengi, turkish or
  /// cyrillic. The script it is in is worked out from its letters unless you
  /// name it with [from]; words that do not fit are left alone.
  String convert(String text, String to, {String? from}) =>
      _scripts.convert(text, to, from: from);

  /// Dictionary entries for a word, verb stem or infinitive.
  List<Entry> lookup(String word) {
    final all = _find(word);
    final main = all.where((w) => w.lemma == null);
    return (main.isEmpty ? all : main).map(_describe).toList();
  }

  /// Entries with an English word or phrase among their meanings. First those that
  /// mean just that, main meanings before later ones; then those that mention it,
  /// and last those that only have it as an approximate meaning. A form such as
  /// "went" or "cities" is looked up as "go" or "city" if nothing means just that.
  List<Entry> search(String english) {
    final wanted = _bare(english);
    if (wanted.isEmpty) return [];
    final irregular = (_english['irregular'] as Map)[wanted] as String?;
    final terms = [
      wanted,
      if (irregular != null) irregular,
      for (final [find as String, put as String] in _english['endings'] as List)
        wanted.replaceFirst(RegExp(find, unicode: true), put),
    ].where((term) => term == wanted || term.length > 1);
    final term = terms.firstWhere(
        (term) => _meaningParts.any((m) => m.$2.contains(term)),
        orElse: () => wanted);
    // Words that mean it, then words that mention it, then words with only a
    // hint. Within each, common words first; a word's later meanings count less.
    final found = <(int group, int score, int order, _Word word)>[];
    for (final (order, (word, parts, hints)) in _meaningParts.indexed) {
      final at = parts.indexOf(term);
      if (at >= 0) {
        found.add((0, word.common - 2 * at, order, word));
      } else if (parts.any((part) => ' $part '.contains(' $term '))) {
        found.add((1, word.common, order, word));
      } else if (hints.contains(term)) {
        found.add((2, word.common, order, word));
      }
    }
    found.sort((a, b) => [
          a.$1 - b.$1,
          b.$2 - a.$2,
          b.$4.common - a.$4.common,
          a.$3 - b.$3,
        ].firstWhere((difference) => difference != 0, orElse: () => 0));
    return [for (final (_, _, _, word) in found) _describe(word)];
  }

  final Map<String, dynamic> _english;

  /// Each word with its meanings and approximate meanings, made by the first search.
  late final List<(_Word, List<String>, List<String>)> _meaningParts = [
    for (final word in _words)
      if (word.lemma == null)
        if ((_partsOf(word, 'meanings'), _partsOf(word, 'approx'))
            case (final parts, final hints)
            when parts.isNotEmpty || hints.isNotEmpty)
          (word, parts, hints),
  ];

  static List<String> _partsOf(_Word word, String key) => [
        for (final meaning in word.strings(key))
          ...meaning.replaceAll(_brackets, ' ').split(_separators).map(_bare),
      ];

  static final _brackets = RegExp(r'\([^)]*\)');
  static final _separators = RegExp('[,;/]');
  static final _notLetters = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  static final _leading = RegExp('^(to|a|an|the) ');

  /// "To go" and "a house" are found as "go" and "house".
  static String _bare(String english) => english
      .replaceAll('İ', 'i')
      .toLowerCase()
      .replaceAll(_notLetters, ' ')
      .trim()
      .replaceFirst(_leading, '');

  /// The forms of a verb carrying exactly these tags,
  /// e.g. `conjugate('كەلمەك', ['past', '1sg'])`.
  List<String> conjugate(String word, List<String> tags) =>
      _inflect(_find(word).where((w) => w.pos == 'verb'), tags);

  /// The same for everything that is not a verb,
  /// e.g. `decline('بالا', ['plural', 'dative'])`.
  List<String> decline(String word, List<String> tags) =>
      _inflect(_find(word).where((w) => w.pos != 'verb'), tags);

  List<String> _inflect(Iterable<_Word> entries, List<String> tags) {
    int count(List<String> list, String tag) =>
        list.where((t) => t == tag).length;
    // The grammar has loops, so only follow suffixes that were asked for.
    bool asked(_State _, List<String> used) =>
        used.every((t) => count(used, t) <= count(tags, t));
    return {
      for (final entry in entries)
        for (final hit in _walk(
            _State.stem(entry), _stateOf(entry), entry.strings('tags'), [], asked))
          if (hit.tags.length == tags.length) _decode(hit.text),
    }.toList();
  }
}
