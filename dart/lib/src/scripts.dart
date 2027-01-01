// Port of js/src/scripts.js. Keep the two in step; tests/cases.json and
// tools/parity.sh check that they agree.

/// As in رە‘ئىسى.
final _quoteBeforeHamza = RegExp('[\'’ʼ‘`](?=\u0626)');
final _invisible =
    RegExp('[\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069\u00ad\u0640\ufeff]');
final _arabic = RegExp('[\u0600-\u06ff\ufb50-\ufefe]');
final _cyrillic = RegExp('[\u0400-\u052f]');
final _word = RegExp(r"[\p{L}\p{M}]+(?:['’ʼ‘`][\p{L}\p{M}]+)*", unicode: true);

final _plain = RegExp(r"^[a-z'’ʼ‘` ]+$");
final _russian = RegExp(r'^[а-яё ]+$');
final _space = RegExp(r'\s+');
final _turkishSpecial = RegExp('[çşğ]');
final _turkishC = RegExp('c(?!h)');
final _finalDevoice = RegExp(r'[bdg](?= |$)');
final _latinPunct = RegExp(r'[,;?](?!\d)');
final _arabicPunct = RegExp('[،؛؟]');

/// Persian keyboards have one letter for ي and ى: beside a vowel it is ي.
final _persianYeh = RegExp(r'(?<=[اەېىوۇۆۈ])\u06cc|\u06cc(?=[اەېىوۇۆۈ])');

final _edges =
    RegExp(r'^[^\p{L}\p{M}\p{N}]+|[^\p{L}\p{M}\p{N}]+$', unicode: true);

/// Drops quotation marks and other punctuation around a word.
String trimWord(String word) => word.replaceAll(_edges, '');

bool _isVowel(String ch) => ch.isNotEmpty && 'aeouöüéi'.contains(ch);

/// Reads and writes Uyghur in its different scripts. The letter tables are in
/// data/grammar.json; everything goes through the internal code.
class Scripts {
  Scripts(Map<String, dynamic> grammar)
      : _toCode = (grammar['alphabet'] as Map).cast<String, String>(),
        _normalize = (grammar['normalize'] as Map).cast<String, String>(),
        _yengiLetters = grammar['yengiLetters'] as String,
        _loose = _choices(grammar['loose'] as Map),
        _typed = {
          for (final e in (grammar['typed'] as Map).entries)
            e.key as String: _choices(e.value as Map),
        } {
    _toArabic = {for (final e in _toCode.entries) e.value: e.key};
    for (final MapEntry(:key, :value) in (grammar['scripts'] as Map).entries) {
      for (final (name, tables) in [('read', _read), ('write', _write)]) {
        if (value[name] case final Map<dynamic, dynamic> table) {
          tables[key as String] = table.cast<String, String>();
        }
      }
    }
  }

  static Map<String, List<String>> _choices(Map<dynamic, dynamic> table) => {
        for (final e in table.entries)
          e.key as String: (e.value as List).cast<String>(),
      };

  final Map<String, String> _toCode, _normalize;
  final Map<String, List<String>> _loose;
  final Map<String, Map<String, List<String>>> _typed;
  final String _yengiLetters;
  late final Map<String, String> _toArabic;
  final Map<String, Map<String, String>> _read = {}, _write = {};

  /// Arabic script to code, or null if a letter is not Uyghur.
  String? encode(String word) {
    final plain = _encodePlain(word);
    if (plain != null) return plain;
    final clean = word
        .replaceAll(_invisible, '')
        .replaceAll('\u064a\u0654', '\u0626')
        .replaceAll(_quoteBeforeHamza, '')
        .replaceAll(_persianYeh, 'ي')
        .replaceAll('\u06cc', 'ى')
        .split('')
        .map((ch) => _normalize[ch] ?? ch)
        .join()
        .replaceAll(_space, ' ')
        .trim();
    return _encodePlain(clean);
  }

  /// Letter by letter; null if something in the word is not a plain letter or a
  /// single space.
  String? _encodePlain(String word) {
    final out = StringBuffer();
    var afterSpace = true;
    for (var i = 0; i < word.length; i++) {
      final code = _toCode[word[i]];
      if (code == null || (afterSpace && code == ' ')) return null;
      afterSpace = code == ' ';
      out.write(code);
    }
    return afterSpace && word.isNotEmpty ? null : out.toString();
  }

  String decode(String code) =>
      code.split('').map((ch) => _toArabic[ch]!).join();

  /// Replaces the longest listed run at each point; null if something is not listed.
  static String? _translate(String text, Map<String, String> table) {
    final out = StringBuffer();
    for (var at = 0; at < text.length;) {
      var size = text.length - at < 3 ? text.length - at : 3;
      while (size > 0 && !table.containsKey(text.substring(at, at + size))) {
        size--;
      }
      if (size == 0) return null;
      out.write(table[text.substring(at, at + size)]);
      at += size;
    }
    return out.toString();
  }

  static String _lower(String word) => word
      .replaceAll(_invisible, '')
      .replaceAll('İ', 'i')
      .toLowerCase()
      .replaceAll(_space, ' ')
      .trim();

  /// What a Latin or Cyrillic spelling can stand for, likeliest first.
  List<String> _readAs(String word, String script) {
    final raw = _translate(word, _read[script]!);
    if (raw == null || raw.isEmpty) return [];
    // Arabic script writes ئ before a vowel that starts a word; elsewhere the
    // apostrophe only counts before a vowel (sa'et), not when it splits n'g.
    final kept = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (raw[i] != "'" || (i + 1 < raw.length && _isVowel(raw[i + 1]))) {
        kept.write(raw[i]);
      }
    }
    var code = kept.toString();
    if (code.isNotEmpty && _isVowel(code[0])) code = "'$code";
    final split = StringBuffer();
    for (var i = 0; i < code.length; i++) {
      if (i > 0 &&
          _isVowel(code[i]) &&
          (code[i - 1] == ' ' || _isVowel(code[i - 1]))) {
        split.write("'");
      }
      split.write(code[i]);
    }
    return split.length == code.length ? [code] : [split.toString(), code];
  }

  /// The same with some letters also standing for others; nothing if that makes
  /// more than [most] spellings.
  List<String> _readWith(
      String word, String script, Map<String, List<String>> others, int most) {
    final out = <String>[];
    for (final code in _readAs(word, script)) {
      var all = [''];
      for (final ch in code.split('')) {
        all = [
          for (final start in all)
            for (final choice in others[ch] ?? [ch]) start + choice,
        ];
        if (all.length > most) {
          all = [];
          break;
        }
      }
      out.addAll(all);
    }
    return out;
  }

  /// With o, u and e also standing for ö, ü and é, as typed without accents.
  List<String> readLoosely(String word) =>
      _readWith(_lower(trimWord(word)), 'latin', _loose, 256);

  /// Groups of codes for a word typed on a keyboard that lacks some letters of
  /// its alphabet: bolgan for bolghan, kandak for ⱪandaⱪ, кандак for қандақ.
  Iterable<List<String>> asTyped(String given) sync* {
    final word = _lower(trimWord(given));
    if (_arabic.hasMatch(word)) return;
    final cyrillic = _cyrillic.hasMatch(word);
    for (final MapEntry(key: script, value: others) in _typed.entries) {
      if ((script == 'cyrillic') == cyrillic) {
        yield _readWith(word, script, others, 1024);
      }
    }
  }

  bool _isYengi(String text) => text.split('').any(_yengiLetters.contains);

  /// Which Latin alphabet a text is in. One ə settles it for every word, also
  /// those that would mean something else alone: qong is چوڭ beside mən. So does
  /// a c that is not ch in a text with ş, ç or ğ: there can is جان.
  String latinOf(String text) {
    final small = text.toLowerCase();
    if (_isYengi(small)) return 'yengi';
    return _turkishSpecial.hasMatch(small) && _turkishC.hasMatch(small)
        ? 'turkish'
        : 'latin';
  }

  /// Spellings that leave out the apostrophe of mes'ul or düshmen'ge.
  List<String> _withApostrophe(List<String> codes) {
    final out = <String>[];
    for (final code in codes) {
      for (var i = 0; i < code.length; i++) {
        final ch = code[i], next = i + 1 < code.length ? code[i + 1] : '';
        if (ch == 'ñ' && _isVowel(next)) {
          out.add('${code.substring(0, i)}ng${code.substring(i + 1)}');
        } else if (i > 0 &&
            _isVowel(ch) &&
            !_isVowel(code[i - 1]) &&
            !"' ".contains(code[i - 1])) {
          out.add("${code.substring(0, i)}'${code.substring(i)}");
        }
      }
    }
    return out;
  }

  /// Whether a word is Latin without any accent, so o, u and e may be ö, ü and é.
  bool isPlain(String word) => _plain.hasMatch(_lower(trimWord(word)));

  /// The same, or Cyrillic with only the letters of a Russian keyboard.
  bool isBare(String word) =>
      isPlain(word) || _russian.hasMatch(_lower(trimWord(word)));

  /// Groups of possible codes for a word in any script; try each group in turn.
  Iterable<List<String>> candidates(String given) sync* {
    final word = trimWord(given);
    if (_arabic.hasMatch(word)) {
      final code = encode(word);
      if (code != null && code.isNotEmpty) yield [code];
      return;
    }
    final text = _lower(word);
    if (_cyrillic.hasMatch(text)) {
      yield _readAs(text, 'cyrillic');
      yield _withApostrophe(_readAs(text, 'cyrillic'));
      return;
    }
    final yengi = _isYengi(text);
    if (yengi) yield _readAs(text, 'yengi');
    yield _readAs(text, 'latin');
    yield _readAs(text, 'turkish');
    yield _readAs(text, 'common');
    if (!yengi) yield _readAs(text, 'yengi');
    yield readLoosely(text);
    yield _withApostrophe(_readAs(text, 'latin'));
  }

  /// A b, d or g that ends a word is said p, t or k: كىتاب is /kitɑp/.
  static String _spoken(String code) => code.replaceAllMapped(
      _finalDevoice,
      (m) => const {'b': 'p', 'd': 't', 'g': 'k'}[m[0]]!);

  /// Code to a script: arabic, latin, yengi, turkish, cyrillic or ipa. Only ipa
  /// shows a hamza that starts a word.
  String write(String code, String script) => script == 'arabic'
      ? decode(code)
      : _translate(
          script == 'ipa'
              ? _spoken(code)
              : (code.startsWith("'") ? code.substring(1) : code)
                  .replaceAll(" '", ' '),
          _write[script]!)!;

  /// Rewrites a text in another script. The script it is in is worked out from
  /// its letters unless you name it; words that do not fit are left alone.
  /// [spell] may give the Arabic spelling of a word, or null to go by its letters.
  String convert(String text, String to,
      {String? from, String? Function(String word, String script)? spell}) {
    if (to != 'arabic' && !_write.containsKey(to)) {
      throw ArgumentError.value(to, 'to', 'unknown script');
    }
    if (from != null && from != 'arabic' && !_read.containsKey(from)) {
      throw ArgumentError.value(from, 'from', 'unknown script');
    }
    final latin = latinOf(text);
    final out = text.replaceAllMapped(_word, (match) {
      final word = match[0]!;
      final script = from ??
          (_arabic.hasMatch(word)
              ? 'arabic'
              : _cyrillic.hasMatch(word)
                  ? 'cyrillic'
                  : latin);
      final spelt = script == 'arabic' ? null : spell?.call(word, script);
      final code = script == 'arabic' || spelt != null
          ? encode(spelt ?? word)
          : _readAs(_lower(word), script).firstOrNull;
      if (code == null || code.isEmpty) return word;
      final written = write(code, to);
      if (written.isEmpty) return word;
      return to == 'ipa' || word[0] == word[0].toLowerCase()
          ? written
          : written[0].toUpperCase() + written.substring(1);
    });
    return to == 'arabic'
        ? out.replaceAllMapped(_latinPunct,
            (m) => const {',': '،', ';': '؛', '?': '؟'}[m[0]]!)
        : out.replaceAllMapped(_arabicPunct,
            (m) => const {'،': ',', '؛': ';', '؟': '?'}[m[0]]!);
  }
}
