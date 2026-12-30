import 'package:uyghur_dictionary/uyghur_dictionary.dart';

final _infinitive = RegExp(r'م(اق|ەك|اسلىق|ەسلىك)$');

/// "To read" in "I want to read", ئوقۇشنى, and "seeing" in "glad to see", كۆرۈپ.
final _tied = RegExp(r'ش(نى|قا|كە|تىن)$|[ۇۈ]دەك$|[ىۇۈاە][شپ]$');

/// "When he came" and "if he comes" are clauses of their own.
final _clause = RegExp(r'(غاندا|قاندا|گەندە|كەندە|سا|سە|سام|سەم)$');
final _participle = RegExp(r'(غان|قان|گەن|كەن)$');

/// The meaning of a word that says something of the subject: "is tall", "I am a teacher".
final _says = RegExp(
    r"^(and )?(I am|I'm|I was|(you|we|they) (are|were|have|had)|"
    r"(he|she|it) (is|was|has|had)|I (have|had)|there (is|are|was|were)|"
    r"is|are|was|were|am|do|does|did|can|has|have|isn't|aren't)\b",
    caseSensitive: false);

/// Words that ask stand right before the verb: دۇكان قاچان ئېچىلىدۇ.
final _asks = RegExp(r'^(how|what|where|when|why|who|whom|at what time)$');

/// What ties the parts together in a way that this simple order would break.
final _joins = RegExp(r'^(both|instead|who|that|which|if|while|when)\b.* '
    r'|^(both|instead)\b');

/// The [answers] for the parts of an English sentence in the order of a Uyghur one,
/// whose verb comes last: "I", "read", "a book" as كىتاب ئوقۇيمەن. Nothing for a
/// sentence of several clauses, or one without a sure verb.
List<Entry>? inUyghurOrder(List<Entry> answers) {
  if (answers.length < 2 || answers.length > 8) return null;
  String meaning(Entry entry) => entry.meanings.firstOrNull ?? '';
  final verbs = answers.where((e) => e.pos == 'verb').toList();
  final tied = verbs.where((e) => _tied.hasMatch(e.lemma)).toList();
  if (tied.length > 1 ||
      // "I hope you get well" and "used to getting up" are not finished sentences.
      verbs.any((e) =>
          _infinitive.hasMatch(e.lemma) ||
          _participle.hasMatch(e.lemma) ||
          meaning(e).endsWith(' hope')) ||
      answers.any((e) =>
          const ['conjunction', 'interjection'].contains(e.pos) ||
          _joins.hasMatch(meaning(e)) && !_asks.hasMatch(meaning(e)) ||
          _clause.hasMatch(e.lemma))) {
    return null;
  }
  // "The book I read" stays whole; a clause without its noun is no sure answer.
  bool isRelative(Entry e) =>
      e.pos == 'adjective' &&
      _participle.hasMatch(e.lemma) &&
      e.lemma != e.stem;
  for (final (i, entry) in answers.indexed) {
    if (isRelative(entry) &&
        (i + 1 == answers.length || answers[i + 1].pos != 'noun')) {
      return null;
    }
  }
  final main = verbs.where((e) => !tied.contains(e)).toList();
  final last = main.isNotEmpty
      ? main
      : [
          for (final e in answers)
            if (e.pos != 'verb' && !isRelative(e) && _says.hasMatch(meaning(e)))
              e,
        ];
  if (last.length != 1) return null;
  final rest = [
    for (final e in answers)
      if (!last.contains(e) && !tied.contains(e)) e,
  ];
  if (rest.isNotEmpty && _asks.hasMatch(meaning(rest.first))) {
    rest.add(rest.removeAt(0));
  }
  return [...rest, ...tied, ...last];
}
