// Port of js/src/engine.js. Keep the two in step; tests/cases.json and
// tools/parity.sh check that they agree.

const _vowels = 'aeouöüéi';
const _voiceless = 'ptcxsšfqkh';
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
final _invisible =
    RegExp('[\u200b-\u200f\u202a-\u202e\u2066-\u2069\u0640\ufeff]');

class _Arc {
  _Arc(Map<String, dynamic> json)
      : forms = json['form'] is String
            ? {'c': json['form'] as String, 'v': json['form'] as String}
            : (json['form'] as Map).cast<String, String>(),
        tags = [
          ...(json['tags'] as List).cast<String>(),
          ...((json['add'] as List?) ?? const []).cast<String>(),
        ],
        to = json['to'] as String?,
        harmony = json['harmony'] as String?,
        only = json['only'] as String?,
        unless = json['unless'] as String?,
        drop = json['drop'] as String?,
        keep = json['keep'] == true,
        compound = json['compound'] == true,
        isFinal = json['final'] == true;

  _Arc.plain(String form)
      : forms = {'c': form, 'v': form},
        tags = const [],
        to = null,
        harmony = null,
        only = null,
        unless = null,
        drop = null,
        keep = false,
        compound = false,
        isFinal = true;

  final Map<String, String> forms;
  final List<String> tags;
  final String? to, harmony, only, unless, drop;
  final bool keep, compound, isFinal;
}

class _State {
  _State(this.text, this.harmony, {required this.single, required this.fixed});

  factory _State.stem(_Verb verb) => _State(
        verb.code,
        verb.harmony,
        fixed: verb.fixed,
        single: verb.code.split('').where(_isVowel).length == 1 ||
            _compound.hasMatch(verb.code),
      );

  final String text, harmony;
  final bool single, fixed;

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
    final pattern = _pick(arc);
    final back = harmony == 'back';
    var out = arc.drop == null
        ? text
        : text.substring(0, text.length - arc.drop!.length);

    if (pattern.isNotEmpty && arc.drop == null && !fixed) {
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
      final voiceless = prev.isNotEmpty && _voiceless.contains(prev);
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
          out += hard ? (back ? 'q' : 'k') : (back ? 'ğ' : 'g');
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
      single: pattern.isEmpty ? single : arc.compound,
    );
  }
}

class _Verb {
  _Verb(this.code, this.stem, this.harmony, this.json);

  final String code, stem, harmony;
  final Map<String, dynamic> json;

  bool get fixed => json['fixed'] == true;
  bool get harmonyGuessed => json['harmonyGuessed'] == true;
  List<String> strings(String key) =>
      ((json[key] as List?) ?? const []).cast<String>();
}

/// A dictionary entry.
class Entry {
  const Entry({
    required this.lemma,
    required this.latin,
    required this.stem,
    required this.meanings,
    required this.approximateMeanings,
    required this.turkish,
  });

  /// The infinitive, in Arabic script and in Latin letters.
  final String lemma, latin;
  final String stem;
  final List<String> meanings;

  /// Reached through a Turkish translation, so only a hint.
  final List<String> approximateMeanings;
  final String? turkish;
}

/// One way to read a conjugated word.
class Reading {
  const Reading(this.entry, this.tags, this.steps);

  final Entry entry;
  final List<String> tags;

  /// The word as it grows, one suffix at a time, starting from the stem.
  final List<String> steps;
}

class _Hit {
  _Hit(this.text, this.tags, this.steps);
  final String text;
  final List<String> tags, steps;
}

class UyghurDictionary {
  /// Takes the decoded contents of data/grammar.json and data/verbs.json.
  /// [extraMeanings] maps a stem to English meanings, used where the lexicon
  /// has none.
  UyghurDictionary(Map<String, dynamic> grammar, Map<String, dynamic> lexicon,
      {Map<String, List<String>> extraMeanings = const {}})
      : _toCode = (grammar['alphabet'] as Map).cast<String, String>(),
        _normalize = (grammar['normalize'] as Map).cast<String, String>(),
        _latin = (grammar['latin'] as Map).cast<String, String>(),
        _citation = _Arc.plain(grammar['citation'] as String),
        _start = grammar['start'] as String {
    _toArabic = {for (final e in _toCode.entries) e.value: e.key};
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
      final verb = _Verb(_encode(stem)!, stem, json['harmony'] as String, json);
      _verbs.add(verb);
      (_byStart[_stablePart(verb.code)] ??= []).add(verb);
    }
  }

  final Map<String, String> _toCode, _normalize, _latin;
  late final Map<String, String> _toArabic;
  final _Arc _citation;
  final String _start;
  final Map<String, List<_Arc>> _arcs = {};
  final List<_Verb> _verbs = [];
  final Map<String, List<_Verb>> _byStart = {};

  /// Number of verbs in the dictionary.
  int get size => _verbs.length;

  String? _encode(String word) {
    final clean = word
        .replaceAll(_invisible, '')
        .replaceAll('\u064a\u0654', '\u0626')
        .split('')
        .map((ch) => _normalize[ch] ?? ch)
        .join()
        .trim();
    final out = StringBuffer();
    for (final ch in clean.split('')) {
      final code = _toCode[ch];
      if (code == null) return null;
      out.write(code);
    }
    return out.toString();
  }

  String _decode(String code) =>
      code.split('').map((ch) => _toArabic[ch]!).join();

  String _lemma(_Verb verb) => _State.stem(verb).attach(_citation).text;

  Entry _describe(_Verb verb) {
    final code = _lemma(verb);
    return Entry(
      lemma: _decode(code),
      latin: code.split('').map((ch) => _latin[ch] ?? ch).join(),
      stem: verb.stem,
      meanings: verb.strings('meanings'),
      approximateMeanings: verb.strings('approx'),
      turkish: verb.json['turkish'] as String?,
    );
  }

  Iterable<_Hit> _walk(
    _State state,
    String name,
    List<String> tags,
    List<String> steps,
    bool Function(String text, List<String> tags) keep,
  ) sync* {
    for (final arc in _arcs[name]!) {
      if (!state.allows(arc)) continue;
      final next = state.attach(arc);
      final nextTags = [...tags, ...arc.tags];
      if (!keep(next.text, nextTags)) continue;
      final nextSteps =
          arc.forms['c']!.isEmpty ? steps : [...steps, next.text];
      if (arc.isFinal) {
        yield _Hit(next.text, nextTags, nextSteps);
      } else {
        yield* _walk(next, arc.to!, nextTags, nextSteps, keep);
      }
    }
  }

  /// Where harmony is only a guess, try both; a final a/e follows it.
  List<_Verb> _options(_Verb verb) {
    if (!verb.harmonyGuessed) return [verb];
    return [
      for (final harmony in const ['front', 'back'])
        () {
          final code = verb.code.replaceFirst(
              RegExp(r'[ae]$'), harmony == 'back' ? 'a' : 'e');
          return _Verb(code, _decode(code), harmony, verb.json);
        }(),
    ];
  }

  /// Every reading of a conjugated verb, simplest first.
  List<Reading> analyze(String word) {
    final target = _encode(word);
    if (target == null || target.isEmpty) return [];
    final found = <String, Reading>{};
    bool keep(String text, List<String> _) =>
        target.startsWith(_stablePart(text));
    for (var end = 1; end <= target.length; end++) {
      for (final verb in _byStart[target.substring(0, end)] ?? const <_Verb>[]) {
        for (final option in _options(verb)) {
          final hits =
              _walk(_State.stem(option), _start, [], [option.code], keep);
          for (final hit in hits) {
            if (hit.text != target) continue;
            found.putIfAbsent(
              '${option.stem}|${hit.tags.join(' ')}',
              () => Reading(_describe(option), hit.tags,
                  hit.steps.map(_decode).toList()),
            );
          }
        }
      }
    }
    // List.sort is not stable, so the original position breaks ties.
    final indexed = found.values.indexed.toList()
      ..sort((a, b) {
        final bySteps = a.$2.steps.length - b.$2.steps.length;
        if (bySteps != 0) return bySteps;
        final byMeanings =
            b.$2.entry.meanings.length - a.$2.entry.meanings.length;
        return byMeanings != 0 ? byMeanings : a.$1 - b.$1;
      });
    return [for (final (_, reading) in indexed) reading];
  }

  List<_Verb> _find(String word) {
    final code = _encode(word);
    if (code == null) return [];
    return [
      for (final verb in _verbs)
        if (verb.code == code || _lemma(verb) == code) verb,
    ];
  }

  /// Dictionary entries for a stem or an infinitive.
  List<Entry> lookup(String word) => _find(word).map(_describe).toList();

  /// The forms of a verb carrying exactly these tags,
  /// e.g. `conjugate('كەلمەك', ['past', '1sg'])`.
  List<String> conjugate(String word, List<String> tags) {
    int count(List<String> list, String tag) =>
        list.where((t) => t == tag).length;
    // The grammar has loops, so only follow suffixes that were asked for.
    bool asked(String _, List<String> used) =>
        used.every((t) => count(used, t) <= count(tags, t));
    return {
      for (final verb in _find(word))
        for (final hit in _walk(_State.stem(verb), _start, [], [], asked))
          if (hit.tags.length == tags.length) _decode(hit.text),
    }.toList();
  }
}
