import 'package:uyghur_dictionary/uyghur_dictionary.dart';

final _infinitive = RegExp(r'م(اق|ەك|اسلىق|ەسلىك)$');

/// "To read" in "I want to read", ئوقۇشنى, "seeing" in "glad to see", كۆرۈپ, and
/// "that he is ill", ending in دەپ.
final _tied = RegExp(
    r'ش(نى|قا|كە|تىن)$|م[اە]سلى(ققا|ككە)$|[قكغگ]ىن[ىۇ](م|ڭىز|مىز)?نى$|ش[ىۇۈ](م|ڭىز|مىز)?نى$|لى[قك]ى(م|ڭىز|مىز)?نى$|'
    r'[ۇۈ]دەك$|[ىۇۈاە][شپ]$|(^| )دەپ$');

const _whose = '(my|your|his|her|our|their|the)';

final _participle = RegExp(r'(غان|قان|گەن|كەن)$');

const _person = '(I|you|he|she|it|we|they)';

/// The meaning of a word that says something of the subject: "is tall", "I am a teacher".
final _says = RegExp(
    r"^(and )?(I am|I'm|I was|(you|we|they) (are|were|have|had)|"
    r"((I|you|he|she|it|we|they) )?will be|"
    r"(he|she|it) (is|was|has|had)|I (have|had)|there (is|are|was|were)|"
    r"is|are|was|were|am|do|does|did|can|has|have|isn't|aren't)\b",
    caseSensitive: false);

/// A verb with its own subject: "I lived". It starts a part of the sentence.
final _starts = RegExp('^$_person ');

/// A clause that comes before what happens then: "when he came".
final _clause =
    RegExp('^(when|while|before|after|until|as soon as|even if|if) $_person |'
        r'^(without|after|before) [a-z]+ing\b');

/// Words that ask stand right before the verb: دۇكان قاچان ئېچىلىدۇ.
final _asks = RegExp(
    r'^(how|what|where|which [a-z]+|when|why|who|whom|at what time.*|how (old|far|long|often))$');

/// The subject of a part that has its own: ئۇنىڭ in ئۇنىڭ دېگەنلىكىنى, "that he said".
final _owner =
    RegExp(r'^(مېنىڭ|سىزنىڭ|ئۇنىڭ|بىزنىڭ|ئۇلارنىڭ|مەن|سىز|ئۇ|بىز|ئۇلار) ');

/// [words] put after the subject of [part], or before the part if it names none.
String _within(String part, String words) {
  final owner = _owner.firstMatch(part)?[0] ?? '';
  return '$owner$words ${part.substring(owner.length)}';
}

final _unsure = RegExp(r'^i know the |\bremember [a-z]+ing\b|'
    // "The man with a beard" is ساقاللىق, but "with my father" and "work with" are not.
    r'^(the|my|your|his|her|our|their) [a-z]+ with (my|your|his|her|our|their) |'
    r'^(the|my|your|his|her|our|their) '
    r'(?!(man|woman|men|women|girl|boy|person|people|child|house|room|building|shirt|dress) )'
    r'[a-z]+ with .* (is|are|was|were) |'
    r'^the (time|reason|way) (why )?(i|you|he|she|it|we|they) |'
    // "The man I work with", "every time I see him"
    r'^the [a-z]+ (i|you|he|she|it|we|they) .*\b(with|to|for|from|about)$|'
    r'^every time (i|you|he|she|it|we|they) [^,]*$|'
    r'^(some|every|no|any)thing (i|you|he|she|it|we|they) |'
    r'^(the|a) .* standing (here|there)\b|^the old (man|woman) standing\b');

/// Parts that say where, when or for whom.
final _placed = RegExp(r'^(for|in|at|on|under|from|to|with|by|about) ');

/// What ties the parts together in a way that this simple order would break.
final _joins =
    RegExp(r'^(who|that|which|if|while|when)\b.* |^(both|instead)\b');

/// Words that stand between two sentences: "but" and "because".
/// "Comes home late" is ئۆيگە كەچ كېلىدۇ.
String _lately(String verb) => RegExp(r'^[^ ]+[گغقك][اە] [^ ]+$').hasMatch(verb)
    ? verb.replaceFirst(' ', ' كەچ ')
    : 'كەچ $verb';

const _between = {
  'لېكىن',
  'بىراق',
  'چۈنكى',
  'لېكىن مەن',
  'لېكىن سىز',
  'لېكىن ئۇ',
  'لېكىن بىز',
  'لېكىن ئۇلار'
};

/// "And" and "or" between two things, which stay together.
const _joined = {'ۋە', 'ياكى'};

String _meaning(Entry entry) => entry.meanings.firstOrNull ?? '';
String _lemmas(List<Entry> answers) => answers.map((e) => e.lemma).join(' ');

/// The [answers] for the parts of the English [text] as a Uyghur sentence, whose verb
/// comes last: "I", "read", "a book" is كىتاب ئوقۇيمەن. Nothing for a mere phrase,
/// or where the parts would not stand in a sure order.
String? _half(String text, List<Entry> parts) =>
    parts.length == 1 ? parts[0].lemma : inUyghurOrder(text, parts);

/// A verb and one other word, if nothing else has put them in order: the verb is last,
/// after who does it or after a thing with an ending.
String? _verbLast(List<Entry> parts) {
  if (parts.length != 2) return null;
  bool isDone(Entry part) =>
      part.pos == 'verb' && !RegExp(r'(ماق|مەك|لىق|لىك)$').hasMatch(part.lemma);
  final [one, other] = parts;
  if (isDone(one) &&
      other.pos != 'verb' &&
      _takesEnding.hasMatch(other.lemma)) {
    return _lemmas([other, one]);
  }
  return isDone(other) && const ['noun', 'name'].contains(one.pos)
      ? _lemmas(parts)
      : null;
}

const _joining =
    '(?:even if|even though|as soon as|if|when|whenever|while|before|'
    'after|because|although|since|until)';
final _clauseFirst = RegExp('^$_joining ');

/// Two clauses that are ordered one by one, the one with "when" or "if" first: "call me
/// when you come", "while my father was sleeping she cried".
String? _asClauses(String asked, List<Entry> parts) {
  String? inOrder(String text, List<Entry> some) => some.length == 1
      ? some[0].lemma
      : some.isEmpty
          ? null
          : inUyghurOrder(
              text.trim().replaceAll(RegExp(r'^,|,$'), '').trim(), some);
  String? joined(String? first, String? then) =>
      first == null || then == null ? null : '$first، $then';
  if (parts.length < 2) return null;
  // "Call me" is one answer, wherever it stands.
  const calling = 'ماڭا تېلېفون قىلىڭ';
  final call = parts.indexWhere((e) => e.lemma == calling);
  if (call >= 0 && RegExp(r'^call me | call me$').hasMatch(asked)) {
    final clause = asked.replaceFirst(RegExp(r'^call me |,? call me$'), '');
    if (_clauseFirst.hasMatch(clause)) {
      return joined(inOrder(clause, [...parts]..removeAt(call)), calling);
    }
  }
  // "He went home although I was sick"
  final though = parts.indexWhere((e) => e.lemma == 'گەرچە');
  final at = asked.indexOf(' although ');
  if (though > 0 && at > 0) {
    final clause = inOrder(asked.substring(at + 10), parts.sublist(though + 1));
    return joined(clause == null ? null : 'گەرچە $clause',
        inOrder(asked.substring(0, at), parts.sublist(0, though)));
  }
  // "He will come if you call him"
  final given = parts.indexWhere((e) => e.lemma == 'ئەگەر');
  final whenGiven = asked.indexOf(' if ');
  if (given > 0 &&
      given < parts.length - 1 &&
      whenGiven > 0 &&
      // "I wonder if he is here" is a question.
      !RegExp(r'\b(wonder|know|ask|asked|see|tell me|sure) if ')
          .hasMatch(asked) &&
      !asked.contains(',')) {
    final clause = parts.sublist(given + 1);
    final verbs = clause.where((e) => e.pos == 'verb').length;
    final said = inOrder(asked.substring(whenGiven + 4), clause) ??
        // "You call him": whom, and then the verb.
        (verbs == 1 && clause.first.pos == 'verb' && clause.length == 2
            ? _lemmas([clause[1], clause[0]])
            : null);
    return joined(said == null ? null : 'ئەگەر $said',
        inOrder(asked.substring(0, whenGiven), parts.sublist(0, given)));
  }
  for (final (i, part) in parts.indexed) {
    final said =
        part.meanings.first.toLowerCase().replaceFirst(RegExp('^just '), '');
    if (!_clauseFirst.hasMatch(said)) continue;
    // "My father" stands before "while my father was sleeping".
    final from = i > 0 &&
            parts[i - 1].pos == 'noun' &&
            said.contains(parts[i - 1].meanings.first.toLowerCase())
        ? i - 1
        : i;
    final clause =
        [for (final e in parts.sublist(from, i + 1)) e.lemma].join(' ');
    if (from == 0 && asked.startsWith(said)) {
      return joined(
          clause, inOrder(asked.substring(said.length), parts.sublist(i + 1)));
    }
    if (i == parts.length - 1 && asked.endsWith(said)) {
      return joined(
          clause,
          inOrder(asked.substring(0, asked.length - said.length),
              parts.sublist(0, from)));
    }
    // "After I finished the work I will help you": the work belongs to the clause.
    if (i == 0 && asked.startsWith(said) && parts.length > 2) return null;
  }
  return null;
}

/// "My friend helped me find a job" goes as "he helped me find a job", after my friend.
String? _asOfHim(String asked, List<Entry> parts) {
  final who = RegExp(r'^(?:my|your|his|her|our|their|the) [a-z]+ (?=[a-z]+ )')
      .firstMatch(asked);
  if (who == null ||
      parts.length < 3 ||
      parts[0].pos != 'noun' ||
      parts[1].pos != 'verb' ||
      _takesEnding.hasMatch(parts[0].lemma)) {
    return null;
  }
  final rest =
      inUyghurOrder('he ${asked.substring(who.end)}', parts.sublist(1));
  return rest == null ? null : '${parts[0].lemma} $rest';
}

/// What changes nothing in the order: quotation marks, the comma of "please, sit" and the
/// "and" a sentence begins with.
String _plainly(String text) => text
    .trim()
    .replaceAll(RegExp('["“”«»]'), '')
    .replaceFirst(RegExp('^please, ?', caseSensitive: false), 'please ')
    .replaceFirst(
        RegExp('^and,? (?=[^ ]+ [^ ]+ [^ ])', caseSensitive: false), '')
    .replaceFirst(RegExp(r'(?<=^.+ )just (?=(before|after) )'), '');

String? inUyghurOrder(String text, List<Entry> parts) {
  if (parts.isEmpty) return null;
  // "I would rather walk than take the bus": what is not wanted opens the sentence.
  final over = parts.indexWhere((e) => e.lemma.endsWith('تىن كۆرە'));
  if (over > 0) {
    final rest = [...parts]..removeAt(over);
    final said =
        rest.length == 1 ? rest.first.lemma : inUyghurOrder(text, rest);
    return said == null ? null : '${parts[over].lemma} $said';
  }
  // "It is about five kilometres", "how about a cup of tea", "he acts as if he were a child"
  final asHe = parts.indexWhere((e) => e.lemma.endsWith('دەك'));
  if (parts.length == 2 &&
      (parts.first.lemma == 'تەخمىنەن' &&
              RegExp(r'^\W*it(.s| is| was) ', caseSensitive: false)
                  .hasMatch(text) ||
          parts.last.lemma == 'قانداق' ||
          asHe == 0 &&
              RegExp(r'^\W*as ', caseSensitive: false).hasMatch(text))) {
    return _lemmas(parts);
  }
  if (parts.length == 2 &&
      asHe == 1 &&
      RegExp(' as (if|though) ', caseSensitive: false).hasMatch(text)) {
    return _lemmas([parts[1], parts[0]]);
  }
  if (parts.length == 3 &&
      parts.last.lemma == 'قانداق' &&
      RegExp(r'^\W*(how|what) about ', caseSensitive: false).hasMatch(text)) {
    return _lemmas(parts);
  }
  // "The film was better than I expected"
  if (parts.length > 2 &&
      parts.length < 5 &&
      parts[1].pos == 'noun' &&
      const {'ئويلىغىنىمدىن', 'كۈتكىنىمدىن'}.contains(parts[0].lemma) &&
      RegExp(r'^\W*(the|my|your|his|her|our|their) [a-z]+ (is|was|are|were) ',
              caseSensitive: false)
          .hasMatch(text)) {
    return _lemmas([parts[1], parts[0], ...parts.skip(2)]);
  }
  // "Since it was late, we took a taxi" gives the reason, as "because" does.
  final why = RegExp(r'^\W*since ([^,]+), (.+)$', caseSensitive: false)
      .firstMatch(text);
  if (why != null && parts.any((e) => e.lemma == 'چۈنكى')) {
    return inUyghurOrder('${why[2]} because ${why[1]}', parts);
  }
  // "The children got presents": سوۋغا only looks as if it had the ending غا.
  if (parts.length == 3 &&
      parts[1].pos == 'verb' &&
      parts[0].pos == 'noun' &&
      parts[2].lemma == 'سوۋغا') {
    return _lemmas([parts[0], parts[2], parts[1]]);
  }
  // "My friend and I want to go" is دوستۇم بىلەن مېنىڭ بارغۇمىز بار.
  final both = RegExp(r'^(?:my|your|his|her|our|the) [a-z]+ and i (.+)$',
          caseSensitive: false)
      .firstMatch(text.trim());
  if (both != null &&
      parts.length > 1 &&
      parts.first.lemma.endsWith(' مېنىڭ')) {
    final rest = parts.sublist(1);
    final said = rest.length == 1
        ? rest.first.lemma
        : inUyghurOrder('we ${both[1]}', rest);
    if (said != null) return '${parts.first.lemma} $said';
  }
  // "It has been three years since we met"
  if (parts.length > 2 &&
      parts.length < 5 &&
      parts.last.lemma == 'بولدى' &&
      RegExp('[گكغق]ىلى\$').hasMatch(parts.first.lemma)) {
    return _lemmas(
        parts.length == 3 ? parts : [parts[1], parts[0], parts[2], parts[3]]);
  }
  // "Suddenly the lights went out"
  if (parts.length == 2 && parts.first.lemma == 'تۇيۇقسىز') {
    return _lemmas(parts);
  }
  // "He worked hard so that his children could go to school"
  if (parts.length > 2 &&
      parts.last.lemma.endsWith('ى ئۈچۈن') &&
      parts.first.pos == 'verb' &&
      text.contains(' so that ')) {
    return parts.length == 3 ? _lemmas([parts[1], parts[2], parts[0]]) : null;
  }
  // "By the time we arrived, the film had started"
  if (parts.length == 3 &&
      parts.first.lemma.endsWith('چە') &&
      parts.last.pos == 'verb' &&
      RegExp(r'^\W*by the time ', caseSensitive: false).hasMatch(text)) {
    return '${parts[0].lemma}، ${parts[1].lemma} ${parts[2].lemma}';
  }
  // "The reason why he left is unknown"
  if (parts.length == 3 &&
      parts[1].lemma == 'سەۋەب' &&
      parts.last.pos == 'adjective' &&
      RegExp(r'^\W*the reason (why|that) ', caseSensitive: false)
          .hasMatch(text)) {
    return _lemmas(parts);
  }
  // "Who is the oldest in your family"
  if (parts.length == 3 &&
      parts[0].lemma == 'كىم' &&
      RegExp('^(ئەڭ |كەنجى)').hasMatch(parts[1].lemma) &&
      parts[2].lemma.endsWith('دە') | parts[2].lemma.endsWith('دا') &&
      RegExp(r'^\W*who is the [a-z]+ (in|at|on|among) ', caseSensitive: false)
          .hasMatch(text)) {
    return _lemmas([parts[2], parts[1], parts[0]]);
  }
  // "I am bored with this game", "can you help me with this": one piece is the whole deed.
  final deed = parts.first.lemma;
  if (parts.length > 1 &&
      parts.length < 4 &&
      (deed == 'ئىچىم پۇشتى' || deed.startsWith('ياردەم قىل')) &&
      RegExp(r'\b(bored|help me) (with|of|in) ', caseSensitive: false)
          .hasMatch(text) &&
      RegExp('(دىن|تىن|دا|دە|تا|تە)\$').hasMatch(parts.last.lemma)) {
    return _lemmas([...parts.skip(1), parts.first]);
  }
  // "Who is the best student in your class"
  if (parts.length == 4 &&
      parts[0].lemma == 'كىم' &&
      parts[1].lemma.startsWith('ئەڭ ') &&
      RegExp('[دت][اە]\$').hasMatch(parts[3].lemma) &&
      RegExp(r'^\W*who is the [a-z]+ [a-z]+ (in|at|on) ', caseSensitive: false)
          .hasMatch(text)) {
    return _lemmas([parts[3], parts[1], parts[2], parts[0]]);
  }
  final said = _plainly(text);
  // "He is here, right?" and "you are tired, aren't you?"
  final asks = said.lastIndexOf(',');
  if (asks > 0 && parts.length > 1 && parts.last.lemma == 'شۇنداقمۇ') {
    final before = parts.sublist(0, parts.length - 1);
    final first = before.length == 1
        ? before.first.lemma
        : inUyghurOrder(said.substring(0, asks), before);
    if (first != null) return '$first، شۇنداقمۇ';
  }
  final whole = said.toLowerCase();
  if (parts.length > 1) {
    final last = parts.last.lemma, before = parts.sublist(0, parts.length - 1);
    final how = parts.first.lemma;
    // "I need help badly": ماڭا جىددىي ياردەم كېرەك.
    if (parts.length == 2 && how == 'جىددىي' && last.endsWith('كېرەك')) {
      final at = last.indexOf(' ');
      return '${last.substring(0, at)} $how${last.substring(at)}';
    }
    // "I don't have as many friends as you", "are they both teachers"
    if (parts.length == 2 &&
        (how.endsWith('دەك كۆپ') || how == 'ھەر ئىككىسى')) {
      return '$how $last';
    }
    // "How long are you staying"
    if (parts.length == 2 && how == 'قانچە ئۇزۇن') return '$how $last';
    // "What would you do if you had a lot of money": here the clause comes first.
    if (parts.length == 3 && how == 'ئەگەر' && whole.contains(' if ')) {
      return '$how ${parts[1].lemma}، $last';
    }
    // "The weather is expected to improve"
    if (last.startsWith('دەپ كۈتۈل')) {
      final first = _half(
          whole.replaceFirst(RegExp(' (is|are) expected to '), ' will '),
          before);
      if (first != null) return '$first $last';
    }
    // "You are not allowed to smoke here": whose doing, where, and what is allowed.
    if (last.startsWith('رۇخسەت قىلىن')) {
      final doing = before.indexWhere(
          (part) => RegExp(r'ىش(ى|ىم|ىڭىز|ىمىز)(غا|گە)$').hasMatch(part.lemma));
      if (doing > 0) {
        final others = [...before]..removeAt(doing);
        return _lemmas([...others, before[doing], parts.last]);
      }
    }
    // "Fry the onions until they are golden"
    if (last.endsWith('غۇچە') && parts[0].pos == 'verb') {
      return _lemmas([...before.sublist(1), parts.last, parts[0]]);
    }
    if (parts.length == 2) {
      // "Who is responsible for this", "wait until it is ready", "if you were me"
      if (parts[0].lemma == 'كىم مەسئۇل') {
        return _lemmas([parts[1], parts[0]]);
      }
      if (parts[0].lemma.endsWith('غۇچە') && last == 'كۈتۈڭ') {
        return _lemmas(parts);
      }
      if (parts[0].lemma == 'ئورنۇمدا بولسىڭىز') {
        return '${parts[0].lemma}، $last';
      }
    }
    // "It is the first time I have seen it"
    if (parts[0].lemma == 'تۇنجى قېتىم' && whole.contains('the first time ')) {
      final what = whole
          .split('the first time ')
          .last
          .replaceFirst(RegExp(' (have|has) (ever )?'), ' had ');
      final rest = _half(what, parts.sublist(1));
      if (rest != null) return '${parts[0].lemma} $rest';
    }
    // "If you don't feel better in two days, come back"
    final comma = whole.indexOf(', ');
    if (whole.startsWith('if ') &&
        comma > 0 &&
        parts.length > 2 &&
        parts.last.pos == 'verb' &&
        RegExp(r'^[a-z]+( [a-z]+)?$').hasMatch(whole.substring(comma + 2))) {
      final first = inUyghurOrder(whole.substring(0, comma), before) ??
          (parts.length == 3 ? _lemmas(before) : null);
      if (first != null) return '$first، $last';
    }
    // "Did you sleep well last night": when, and then how.
    if (parts.length == 3 &&
        parts[0].pos == 'verb' &&
        parts[1].lemma == 'ياخشى' &&
        RegExp(r'^(did|do) (you|he|she|they|we|i) [a-z]+ well (last night|yesterday|today|at night)$')
            .hasMatch(whole)) {
      return _lemmas([parts[2], parts[1], parts[0]]);
    }
  }
  // "The older one is taller than me"
  final one =
      parts.indexWhere((part) => const ['چوڭى', 'كىچىكى'].contains(part.lemma));
  if (one >= 0 &&
      RegExp('^the (older|younger|bigger|smaller) one is ')
          .hasMatch(said.toLowerCase())) {
    final others = [...parts]..removeAt(one);
    final rest = inUyghurOrder(
        said.replaceFirst(
            RegExp('^the [a-z]+ one', caseSensitive: false), 'he'),
        others);
    if (rest != null) return '${parts[one].lemma} $rest';
  }
  return _inUyghurOrder(said, parts) ?? _asHalves(said.toLowerCase(), parts);
}

/// "I make mistakes, but nobody laughs": each half in its own order, with the word between.
String? _asHalves(String asked, List<Entry> parts) {
  for (final (word, joined) in const [('but', 'لېكىن'), ('because', 'چۈنكى')]) {
    final halves = asked.split(RegExp(',? $word '));
    final at = parts.indexWhere((part) => part.lemma == joined);
    if (halves.length != 2 ||
        at < 1 ||
        at == parts.length - 1 ||
        parts.where((part) => part.lemma == joined).length != 1) {
      continue;
    }
    String? half(String text, List<Entry> parts) =>
        parts.length == 1 ? parts.first.lemma : inUyghurOrder(text, parts);
    final first = half(halves[0], parts.sublist(0, at));
    final then = half(halves[1], parts.sublist(at + 1));
    if (first != null && then != null) return '$first، $joined $then';
  }
  return null;
}

String? _inUyghurOrder(String text, List<Entry> parts) => (_ordered(
            text, parts) ??
        _asItStands(text.trim().toLowerCase(), parts) ??
        _asOfHim(text.trim().toLowerCase(), parts) ??
        _asClauses(text.trim().toLowerCase(), parts) ??
        _verbLast(parts))
    // "Early tomorrow" is ئەتە بالدۇر.
    ?.replaceFirstMapped(RegExp('(^| )بالدۇر (ئەتە|بۈگۈن|تۈنۈگۈن) '),
        (m) => '${m[1]}${m[2]} بالدۇر ')
    // "Mr. Smith" is Smith ئەپەندى.
    .replaceFirstMapped(
        RegExp(r'(^| )(ئەپەندى|خانىم) ([^ ]+?)(نىڭ|نى|مۇ)?(?= |$)'),
        (m) => RegExp(r'\b(mr|mrs|ms|miss)\b', caseSensitive: false)
                    .hasMatch(text) &&
                !_takesEnding.hasMatch(m[3]!)
            ? '${m[1]}${m[3]} ${m[2]}${m[4] ?? ''}'
            : m[0]!)
    // "Much older than me" is مەندىن خېلى چوڭ.
    .replaceFirstMapped(RegExp('(^| )خېلى ([^ ]+(دىن|تىن)|بۈگۈن|ھازىر) '),
        (m) => '${m[1]}${m[2]} خېلى ')
    // "Why did he leave early" and "how many hours do you work every day"
    .replaceFirstMapped(
        RegExp('(^| )(بىللە|بالدۇر|كەچ|دائىم|تېز|ئۇنداق) نېمىشقا '),
        (m) => '${m[1]}نېمىشقا ${m[2]} ')
    .replaceFirstMapped(
        RegExp('(^| )(قانچە سائەت) (ھەر كۈنى|ھەر ھەپتە|كۈندە) '),
        (m) => '${m[1]}${m[3]} ${m[2]} ')
    // "I bought bread at the market yesterday" is تۈنۈگۈن بازاردىن نان سېتىۋالدىم.
    .replaceFirstMapped(
        RegExp(r'^(تۈنۈگۈن|بۈگۈن|ئەتە) (\S+) (\S+[دت]ىن) (سېتىۋال\S*)$'),
        (m) => '${m[1]} ${m[3]} ${m[2]} ${m[4]}')
    // "He earns ten dollars an hour" and "he stayed home because of the rain"
    .replaceFirstMapped(
        RegExp(r'^(\S+ \S+) سائىتىگە '), (m) => 'سائىتىگە ${m[1]} ')
    .replaceFirstMapped(
        RegExp(r'^(ئۆيدە) (\S+ تۈپەيلى) '), (m) => '${m[2]} ${m[1]} ')
    // "I spent the summer in Kashgar": the time goes before the place.
    .replaceFirstMapped(
        RegExp(r'(^| )(\S+[دت][ەا]) ((?:\S+ )?\S+نى) (ئۆتكۈز\S*)'),
        (m) => '${m[1]}${m[3]} ${m[2]} ${m[4]}');

final _takesEnding = RegExp(r'(نى|غا|قا|گە|كە|دىن|تىن|دا|تا|دە|تە| بىلەن)$');

/// "The leg of the table", "a cup of tea" and "the red door of the house":
/// whose it is, or how much, comes first. Null for anything else.
String? _partOf(String asked, List<Entry> parts) {
  final found = RegExp(
          r'^(?:(?:at|in|on|to|from) )?(?:the|a|an|one|two|three|four|five|six|seven|eight|nine|ten|\d+) ((?:[a-z]+ ){1,2})of ((?:[a-z]+ ?){1,3})$')
      .firstMatch(asked);
  if (found == null || parts.last.pos != 'noun') return null;
  if (RegExp(
          ' (is|are|was|were|has|have|and|or|in|on|at|to|with|for|from|that|who) ')
      .hasMatch(asked.substring(3))) {
    return null;
  }
  final isPlain = parts.take(parts.length - 1).every((part) =>
      const [
        'adjective', 'determiner', 'pronoun', 'number', 'numeral' //
      ].contains(part.pos) ||
      part.lemma.endsWith('نىڭ'));
  // "Two cups of hot tea"
  if (parts.first.pos == 'numeral' && parts.first.lemma.contains(' ')) {
    return isPlain ? _lemmas(parts) : null;
  }
  final whose = parts.indexWhere((part) => part.lemma.endsWith('نىڭ'));
  if (whose < 0 || !isPlain) return null;
  // "Red" is the door's in "the red door of the house", so it goes after it.
  final ahead = parts.sublist(0, whose);
  if (found[1]!.trim().contains(' ')) {
    final ofWhom = found[2]!
        .replaceFirst(RegExp('^(the|a|an|my|your|his|her|our|their) '), '');
    return ofWhom.contains(' ')
        ? null
        : _lemmas([parts[whose], ...ahead, ...parts.skip(whose + 1)]);
  }
  return _lemmas(parts);
}

/// "A stolen car", "my friend's car" and "these books are mine", whose parts
/// are in Uyghur order as they stand. Null for anything else.
String? _asItStands(String asked, List<Entry> parts) {
  if (parts.length < 2 || parts.length > 5) return null;
  final whole = _partOf(asked, parts);
  if (whole != null) return whole;
  const before = ['adjective', 'determiner', 'number', 'numeral'];
  final opens = RegExp(
          r"^(a|an|the|my|your|his|her|our|their|this|that|these|those|which) ")
      .hasMatch(asked);
  if (!opens) return null;
  // No more parts than words, or some are two answers for one word.
  final words = asked
      .split(' ')
      .where((word) => !const [
            'a', 'an', 'the', 'my', 'your', 'his', 'her', 'our', 'their',
            'is', //
            'are'
          ].contains(word))
      .length;
  if (parts.length > words) return null;
  final isOwned =
      RegExp(r' (is|are) (mine|yours|his|hers|ours|theirs)$').hasMatch(asked);
  final said = isOwned ? parts.sublist(0, parts.length - 1) : parts;
  if (!isOwned &&
      RegExp(r" (is|are|was|were|has|have|had|of|and|or|in|on|at|to|with|for|from|than|not) ")
          .hasMatch(asked)) {
    return null;
  }
  if (said.last.pos != 'noun' ||
      !said.take(said.length - 1).every((part) =>
          before.contains(part.pos) ||
          part.lemma == 'قايسى' ||
          part.lemma.endsWith('نىڭ'))) {
    return null;
  }
  return _lemmas(parts);
}

String? _ordered(String text, List<Entry> parts) {
  final asked = text.trim().toLowerCase();
  // "Call me later": when comes before the call.
  if (parts.length == 2 &&
      parts[0].lemma == 'ماڭا تېلېفون قىلىڭ' &&
      (parts[1].pos != 'verb' ||
          RegExp(r'(غان|قان|گەن|كەن)د[اە]$').hasMatch(parts[1].lemma))) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "Where will your brother be tomorrow" is ئاكىڭىز ئەتە قەيەردە بولىدۇ.
  if (parts.length > 2 &&
      asked.startsWith('where will ') &&
      parts.first.lemma == 'قەيەردە' &&
      parts.last.lemma.startsWith('بولى')) {
    return _lemmas(
        [...parts.sublist(1, parts.length - 1), parts.first, parts.last]);
  }
  // "Call me if you come", "if I eat a lot": ئەگەر opens its part, and that part the sentence.
  final given = parts.indexWhere((e) => e.lemma == 'ئەگەر');
  if (given >= 0 &&
      given + 1 < parts.length &&
      parts.where((e) => e.lemma == 'ئەگەر').length == 1 &&
      RegExp(r'^if | if ').allMatches(asked).length == 1) {
    // "If you know the answer, raise your hand"
    final then = given == 0 &&
            asked.contains(', ') &&
            _meaning(parts.last) == asked.split(', ').last
        ? parts.last
        : null;
    final own = parts.sublist(given + 1, parts.length - (then == null ? 0 : 1));
    final isGiven = own.where((e) => e.pos == 'verb').length == 1 &&
        RegExp(r'(سا|سە)(م|ڭ|ق|ك|ڭلار)?$|سىڭىز$')
            .hasMatch(own.firstWhere((e) => e.pos == 'verb').lemma) &&
        own.every((e) => !_between.contains(e.lemma));
    if (isGiven && (given == 0 ? asked.startsWith('if ') : given == 1)) {
      final clause = _lemmas([
        ...own.where((e) => e.pos != 'verb'),
        ...own.where((e) => e.pos == 'verb')
      ]);
      if (given == 0) {
        return 'ئەگەر $clause${then == null ? '' : '، ${then.lemma}'}';
      }
      if (RegExp(r'ڭ$').hasMatch(parts[0].lemma)) {
        return 'ئەگەر $clause، ${parts[0].lemma}';
      }
    }
  }
  // "How many people live in this city" is بۇ شەھەردە قانچە ئادەم ياشايدۇ.
  if (parts.length > 2 &&
      parts[0].lemma == 'قانچە ئادەم' &&
      parts[1].pos == 'verb') {
    final rest = parts.sublist(2);
    return RegExp(r'(دا|دە|تا|تە)$').hasMatch(rest.last.lemma)
        ? _lemmas([...rest, parts[0], parts[1]])
        : _lemmas([parts[0], ...rest, parts[1]]);
  }
  // "The river is deep here": where comes first.
  if (parts.length > 2 &&
      const ['بۇ يەردە', 'ئۇ يەردە'].contains(parts.last.lemma) &&
      RegExp(r'^the [a-z]+ (is|was|are|were) ((very|so|too) )?[a-z]+ (here|there)$')
          .hasMatch(asked)) {
    return _lemmas([parts.last, ...parts.sublist(0, parts.length - 1)]);
  }
  // "This is a present for you", "do you have any brothers or sisters", "the sun rises in the east"
  if (parts.length == 3 &&
      (parts[2].lemma == 'سوۋغا' ||
          parts[0].lemma == 'ئاكا-ئۇكىڭىز' ||
          parts[1].lemma == 'شەرقتىن' && parts[2].lemma == 'چىقىدۇ')) {
    return _lemmas(parts);
  }
  // "She sat down and began to cry" is ئولتۇرۇپ يىغلاشقا باشلىدى.
  final began = parts.length - 2;
  if (began > 0 &&
      RegExp(' and (then )?(began|started) ').hasMatch(asked) &&
      parts[began].lemma.startsWith('باشلى') &&
      parts[began - 1].pos == 'verb') {
    final first = parts[began - 1];
    final converb =
        uyghur.conjugate(first.stem, const ['converb', 'and-then']).firstOrNull;
    if (converb != null) {
      return [
        ...parts.sublist(0, began - 1).map((e) => e.lemma),
        // "I got up" is ئورنۇمدىن تۇردۇم, though the dictionary has ئورنىدىن تۇرماق.
        ...first.lemma.split(' ')..removeLast(),
        converb.split(' ').last,
        parts.last.lemma,
        parts[began].lemma
      ].join(' ');
    }
  }
  // "I started learning Uyghur last year": when comes before what.
  if (parts.length == 4) {
    final start = parts.indexWhere((e) => e.lemma.startsWith('باشلىد'));
    if (start >= 0 &&
        start < 2 &&
        RegExp(r'(شكە|شقا)$').hasMatch(parts[start + 1].lemma)) {
      final time = start == 0 ? parts[3] : parts[0];
      final what = start == 0 ? parts[2] : parts[3];
      if (time.lemma == 'قاچان' ||
          RegExp(r' (last|this) (year|month|week)$|(yesterday|today)$')
              .hasMatch(asked)) {
        return _lemmas([time, what, parts[start + 1], parts[start]]);
      }
    }
  }
  // "It is such a big city", "she is such a kind woman"
  if (parts.length > 1 &&
      parts.length < 4 &&
      parts.first.lemma == 'شۇنداق' &&
      RegExp('^(he|she|it|they|this|that) (is|was|are|were) such ')
          .hasMatch(asked)) {
    return _lemmas(parts);
  }
  // "I need a pen to write with" is ماڭا يازىدىغان قەلەم كېرەك.
  if (parts.length == 2 &&
      parts[0].lemma.endsWith(' كېرەك') &&
      parts[0].lemma.split(' ').length == 3 &&
      RegExp(r'(ى|ي|ىي)دىغان$').hasMatch(parts[1].lemma)) {
    final [whom, what, need] = parts[0].lemma.split(' ');
    return '$whom ${parts[1].lemma} $what $need';
  }
  // "Which is better, tea or coffee" is چاي بىلەن قەھۋەنىڭ قايسىسى ياخشىراق.
  if (parts.length > 4 &&
      parts.any((e) => e.lemma == 'قايسىسى') &&
      RegExp('^(which|who) is .+ or ').hasMatch(asked)) {
    return _lemmas(parts);
  }
  // "She is the most beautiful girl in the village" is يېزىدىكى ئەڭ گۈزەل قىز.
  if (parts.length == 3 &&
      parts[0].lemma.startsWith('ئەڭ ') &&
      parts[1].pos == 'noun' &&
      RegExp(r'[دت][اە]$').hasMatch(parts[2].lemma) &&
      RegExp('^(he|she|it) is the .+ in ').hasMatch(asked)) {
    final where = parts[2].lemma;
    return '${where.substring(0, where.length - 1)}ىكى '
        '${_lemmas([parts[0], parts[1]])}';
  }
  // "Don't eat too much" is بەك كۆپ يېمەڭ.
  if (parts.length == 2 &&
      parts[0].pos == 'verb' &&
      parts[1].lemma == 'بەك كۆپ') {
    return _lemmas([parts[1], parts[0]]);
  }
  // "In my opinion he is wrong", "there was a fire last night"
  if (parts.length == 2) {
    if (parts[0].lemma == 'مېنىڭچە') return _lemmas(parts);
    if (parts[1].lemma == 'ئاخشام' && asked.startsWith('there ')) {
      return _lemmas([parts[1], parts[0]]);
    }
  }
  // "The man who is tired" is ھارغىن ئادەم.
  if (parts.length == 2 &&
      parts[0].pos == 'adjective' &&
      parts[1].pos == 'noun' &&
      RegExp(r'^(the|a|an) [a-z]+ (who|that|which) (is|are) [a-z]+$')
          .hasMatch(asked)) {
    return _lemmas(parts);
  }
  // "After eating dinner we watched TV": the dinner belongs to the eating.
  final meal = RegExp(
          r'^(after|before|when|while) (?:(?:i|you|he|she|we|they) )?[a-z]+ (?:my |your |his |her |our |their )?(breakfast|lunch|dinner|supper),? (.+)$')
      .firstMatch(asked);
  if (meal != null &&
      parts.length > 2 &&
      parts[0].pos == 'verb' &&
      _meaning(parts[0]).startsWith(meal[1]!) &&
      parts[1].pos == 'noun' &&
      parts[1].meanings.any((m) => m.contains(meal[2]!))) {
    final rest = parts.length == 3
        ? parts[2].lemma
        : inUyghurOrder(meal[3]!, parts.sublist(2));
    final who =
        RegExp('^(مەن|سىز|ئۇ|بىز|ئۇلار) (.+)').firstMatch(parts[0].lemma);
    if (rest != null) {
      return who == null
          ? '${parts[1].lemma} ${parts[0].lemma}، $rest'
          : '${who[1]} ${parts[1].lemma} ${who[2]}، $rest';
    }
  }
  // "Both of them are right"
  if (parts.length == 2 &&
      parts[1].pos != 'verb' &&
      RegExp('^both of (them|us|you) (are|were) ').hasMatch(asked)) {
    return _lemmas(parts);
  }
  // "I don't know who he is"
  if (parts.length == 2 &&
      parts[1].lemma.endsWith('نى') &&
      RegExp(r"^(i|we|they|he|she|you) (?:(?:do|does|did)(?: not|n't|n t) |don t )?(know|knows|knew) who .+ (is|are|am|was|were)$")
          .hasMatch(asked)) {
    return _lemmas(parts.reversed.toList());
  }
  // "What I like most is tea"
  if (parts.length == 3 &&
      parts[1].pos == 'noun' &&
      RegExp('^what (i|you|he|she|we|they) [a-z]+ (the )?most is ')
          .hasMatch(asked)) {
    return _lemmas(parts);
  }
  // "I need a doctor who speaks English"
  if (parts.length > 2 &&
      parts.last.lemma.endsWith(' كېرەك') &&
      RegExp('^(i|you|we|they) need an? [a-z]+ (who|that) ').hasMatch(asked)) {
    final who = inUyghurOrder(
        asked.replaceFirst(RegExp('^[a-z]+ need an? '), 'the '),
        parts.sublist(0, parts.length - 1));
    final needs = parts.last.lemma.split(' ');
    if (who != null && needs.length == 2) {
      return '${needs[0]} $who ${needs[1]}';
    }
  }
  // "It is important not to be late": what is important comes first.
  final better = parts.indexWhere(
      (part) => part.lemma.endsWith('ماسلىق') || part.lemma.endsWith('مەسلىك'));
  if (better == 1 &&
      parts[0].pos == 'adjective' &&
      parts.length < 4 &&
      RegExp("^(it( is| was|'s| s|’s) |the )([a-z]+ ){1,4}(is |was )?not to ")
          .hasMatch(asked)) {
    return _lemmas([...parts.sublist(2), parts[1], parts[0]]);
  }
  // "Try not to forget it"
  if (parts.length > 1 &&
      parts.length < 4 &&
      parts.last.lemma == 'تىرىشىڭ' &&
      asked.contains('try not to ')) {
    return _lemmas([
      ...parts.sublist(1, parts.length - 1),
      parts[0],
      parts.last,
    ]);
  }
  // "I think children should sleep" is بالىلار ئۇخلىشى كېرەك دەپ ئويلايمەن.
  if (parts.length > 1 && parts.last.lemma.startsWith('دەپ ئويلاي')) {
    final what =
        asked.replaceFirst(RegExp('^(i|we|they|he|she) thinks? (that )?'), '');
    final first = parts.length == 2
        ? parts[0].lemma
        : inUyghurOrder(what, parts.sublist(0, parts.length - 1));
    if (first != null) return '$first ${parts.last.lemma}';
  }
  // "I can read books and talk with my friends"
  final able = RegExp(
          r'^((i|you|he|she|we|they) (can|will|must|should) .+) and ((?!i |you |he |she |we |they )[a-z]+( .+)?)$')
      .firstMatch(asked);
  if (able != null && parts.length > 1) {
    final next = parts.lastIndexWhere((part) => part.pos == 'verb');
    final verbs = parts.where((part) => part.pos == 'verb').length;
    if (verbs == 2 && next > 0) {
      final first = next == 1
          ? parts[0].lemma
          : inUyghurOrder(able[1]!, parts.sublist(0, next));
      final then = next == parts.length - 1
          ? parts.last.lemma
          : inUyghurOrder(
              '${able[2]} ${able[3]} ${able[4]}', parts.sublist(next));
      if (first != null && then != null) return '$first ۋە $then';
    }
  }
  // "Nobody knew who he was"
  if (parts.length == 3 &&
      parts[1].pos == 'verb' &&
      parts[2].lemma.endsWith('نى') &&
      RegExp(r'^(nobody|no one) (knew|knows) who ').hasMatch(asked)) {
    return _lemmas([parts[0], parts[2], parts[1]]);
  }
  // "I am a student at the university"
  if (parts.length == 2 &&
      parts[0].lemma.startsWith('مەن ') &&
      RegExp('^i am an? [a-z]+ (at|in) ').hasMatch(asked)) {
    return 'مەن ${parts[1].lemma} ${parts[0].lemma.substring(4)}';
  }
  // "He went out to smoke"
  if (parts.length == 2 &&
      parts[0].pos == 'verb' &&
      parts[1].lemma.endsWith('چەككىلى')) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "The youngest was the most beautiful"
  if (parts.length == 2 &&
      const ['ئەڭ كىچىكى', 'ئەڭ چوڭى'].contains(parts[0].lemma)) {
    final was = asked.contains(' was ') && !parts[1].lemma.endsWith('ئىدى');
    return '${_lemmas(parts)}${was ? ' ئىدى' : ''}';
  }
  // "The king gave him a place to sleep"
  if (parts.length > 2 &&
      parts.last.lemma.endsWith('دىغان ئورۇن') &&
      RegExp(r' (gave|gives?) (me|you|him|her|us|them) ').hasMatch(asked)) {
    final gave = parts.indexWhere((part) => part.pos == 'verb');
    if (gave == 0 || gave == 1) {
      return _lemmas([
        ...[...parts]..removeAt(gave),
        parts[gave]
      ]);
    }
  }
  // "Fortunately, the driver found it": how it was, and then the sentence.
  final how = RegExp(
          '^(fortunately|luckily|unfortunately|afterwards|someday|some day|the next morning),? ')
      .firstMatch(asked);
  if (how != null && parts.length > 2 && parts[0].pos == 'adverb') {
    final rest = inUyghurOrder(asked.substring(how.end), parts.sublist(1));
    if (rest != null) return '${parts[0].lemma} $rest';
  }
  // "There were so many people that we could not move"
  final soMany = parts.indexWhere((part) => part.lemma == 'بار ئىدىكى');
  if (soMany > 0 && soMany < parts.length - 1 && asked.contains(' that ')) {
    final after = parts.sublist(soMany + 1);
    final then = after.length == 1
        ? after[0].lemma
        : inUyghurOrder(asked.substring(asked.indexOf(' that ') + 6), after);
    if (then != null) {
      return '${_lemmas(parts.sublist(0, soMany + 1))}، $then';
    }
  }
  // "I bought a hat for my father and a scarf for my mother"
  if (parts.length == 5 &&
      parts[0].pos == 'verb' &&
      parts[2].lemma.endsWith(' ئۈچۈن') &&
      parts[4].lemma.endsWith(' ئۈچۈن') &&
      asked.contains(' and ')) {
    return '${_lemmas([parts[2], parts[1]])}، '
        '${_lemmas([parts[4], parts[3], parts[0]])}';
  }
  // "The children went outside to play"
  if (parts.length == 3 &&
      parts[1].pos == 'verb' &&
      RegExp('[قكغگ]ىلى\$').hasMatch(parts[2].lemma) &&
      RegExp('^(the|my|your|his|her|our|their) [a-z]+ (went|came|go|come) ')
          .hasMatch(asked)) {
    return _lemmas([parts[0], parts[2], parts[1]]);
  }
  // "I live with my mother and my sister", "I saw the old city and the big mosque": all
  // that is named goes before the verb.
  if (parts.length > 3 && !asked.contains(',')) {
    final does = parts.indexWhere((part) => part.pos == 'verb');
    final others = [...parts]..removeAt(does < 0 ? 0 : does);
    if (does >= 0 && does < 2 && others.every((part) => part.pos != 'verb')) {
      if (RegExp('(with|met) $_whose [a-z]+ and $_whose [a-z ]+\$')
          .hasMatch(asked)) {
        return _lemmas([...others, parts[does]]);
      }
      final two = RegExp(
              '^(i|you|he|she|we|they|$_whose [a-z]+) [a-z]+ ([a-z]+ )?((me|you|him|her|us|them) )?'
              '(the|an?) [a-z]+ [a-z]+ and (the|an?) [a-z]+ [a-z]+\$')
          .hasMatch(asked);
      final at = others.length - 2;
      if (two &&
          at > 1 &&
          others[at].pos == 'adjective' &&
          others[at - 2].pos == 'adjective') {
        return '${_lemmas(others.sublist(0, at))} ۋە '
            '${_lemmas(others.sublist(at))} ${parts[does].lemma}';
      }
      if (RegExp(
              '(gave|give|gives) (me|you|him|her|us|them) [a-z]+ and a place to ')
          .hasMatch(asked)) {
        return _lemmas([...others, parts[does]]);
      }
    }
  }
  // "In the city center"
  if (parts.length == 2 &&
      parts[0].lemma.endsWith('نىڭ') &&
      RegExp(r'^(in|at|to|from|near) the [a-z]+ [a-z]+$').hasMatch(asked)) {
    return _lemmas(parts);
  }
  // "It is on the second floor"
  if (parts.length == 2 &&
      parts[0].lemma.endsWith('ىنچى') &&
      parts[1].lemma.startsWith('قەۋەت')) {
    return _lemmas(parts);
  }
  // "I learned it by reading books" is كىتاب ئوقۇش ئارقىلىق ئۇنى ئۆگەندىم.
  final byDoing = RegExp(r'^(.+?) by [a-z]+ing( .+)?$').firstMatch(asked);
  final way = parts.indexWhere((e) => e.lemma.endsWith('ش ئارقىلىق'));
  if (byDoing != null && way > 0) {
    final told = parts.sublist(0, way);
    final rest = way == 1 ? told[0].lemma : inUyghurOrder(byDoing[1]!, told);
    if (rest != null) {
      return [...parts.skip(way + 1), parts[way]]
              .map((e) => e.lemma)
              .join(' ') +
          ' $rest';
    }
  }
  // "I drink tea instead of coffee"
  final instead = RegExp(r'^(.+) instead of (.+)$').firstMatch(asked);
  if (instead != null && parts[0].lemma.endsWith('ئورنىغا')) {
    return parts.length == 2
        ? _lemmas(parts)
        : inUyghurOrder('instead of ${instead[2]} ${instead[1]}', parts);
  }
  // "I have too many books" is كىتابلىرىم بەك كۆپ.
  if (parts.length == 2 && parts[1].lemma == 'بەك كۆپ') return _lemmas(parts);
  // "I am sure you will like it" is سىزنىڭ ئۇنى ياقتۇرىدىغىنىڭىز ئېنىق.
  if (parts.length == 3 &&
      parts[2].lemma == 'ئېنىق' &&
      parts[0].lemma.contains('نىڭ ') &&
      parts[1].lemma.endsWith('نى')) {
    final whose = parts[0].lemma.indexOf(' ');
    return '${parts[0].lemma.substring(0, whose)} ${parts[1].lemma}'
        '${parts[0].lemma.substring(whose)} ئېنىق';
  }
  // "My mother is worried about me" is ئانام مەندىن ئەنسىرەيدۇ.
  if ((parts.length == 2 || parts.length == 3) &&
      RegExp(r"\b(worried|worrying|worry) about ").hasMatch(asked) &&
      parts[parts.length - 2].lemma.startsWith('ئەنسىر') &&
      _takesEnding.hasMatch(parts.last.lemma)) {
    return _lemmas(
        [...parts.take(parts.length - 2), parts.last, parts[parts.length - 2]]);
  }
  // "He feels sorry for me" is ماڭا ئىچى ئاغرىيدۇ.
  if (parts.length == 2 &&
      parts[0].lemma == 'ئىچى ئاغرىيدۇ' &&
      (parts[1].lemma == 'ماڭا' || _takesEnding.hasMatch(parts[1].lemma))) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "It costs ten yuan", "this is my third visit" and "at least three people" are
  // said in this order.
  if (parts.length > 1 &&
      (RegExp(r'^(it|(the|this|that|my|your|his|her) [a-z]+) (costs|cost) ')
                  .hasMatch(asked) &&
              parts.any((e) => e.lemma == 'باھاسى') ||
          RegExp(r'^(this|it) is my [a-z]+(st|nd|rd|th) [a-z]+$')
                  .hasMatch(asked) &&
              parts.any((e) => e.lemma.endsWith('ىنچى')) ||
          RegExp(r'^at least [a-z0-9]+ [a-z]+$').hasMatch(asked) &&
              parts[0].lemma == 'ئاز دېگەندە' ||
          parts.length == 2 &&
              (parts[0].lemma == 'ئازراق' && asked.contains(' a little ') ||
                  parts[1].lemma == 'ئاز' && asked.contains(' little ')))) {
    return _lemmas(parts);
  }
  // "About twenty people came"
  if (parts.length > 2 &&
      parts[0].lemma == 'تەخمىنەن' &&
      asked.startsWith('about ')) {
    final rest = inUyghurOrder(asked.substring(6), parts.sublist(1));
    if (rest != null) return 'تەخمىنەن $rest';
  }
  // "There is someone at the door" is ئىشىكتە بىركىم بار.
  if (parts.length == 2 &&
      asked.startsWith('there ') &&
      RegExp(r' (بار|يوق|بار ئىدى|يوق ئىدى)$').hasMatch(parts[0].lemma) &&
      RegExp(r'(دا|تا|دە|تە)$').hasMatch(parts[1].lemma)) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "It is twenty degrees today"
  if (parts.length == 2 &&
      parts[0].lemma.endsWith(' دەرىجە') &&
      (parts[1].pos == 'adverb' || parts[1].lemma == 'بۈگۈن')) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "This is the biggest city in China" is بۇ جۇڭگودىكى ئەڭ چوڭ شەھەر.
  if (parts.length > 2 &&
      RegExp(r'^(this|that|it|he|she) (is|was) the (.+est|best|worst) .* in ')
          .hasMatch(asked) &&
      parts[parts.length - 3].lemma.startsWith('ئەڭ ') &&
      RegExp(r'(دا|تا|دە|تە)$').hasMatch(parts.last.lemma)) {
    final where = parts.last.lemma;
    return [
      for (final part in parts.take(parts.length - 3)) part.lemma,
      '${where.substring(0, where.length - 1)}ىكى',
      parts[parts.length - 3].lemma,
      parts[parts.length - 2].lemma,
    ].join(' ');
  }
  // "What plans do you have for tomorrow"
  if (parts.length == 3 &&
      asked.startsWith('what ') &&
      parts[1].lemma == 'نېمە' &&
      parts[2].lemma.endsWith(' بار')) {
    return _lemmas(parts);
  }
  // "My room is the same as yours" and "what plans do you have"
  if (parts.length > 1 &&
      (parts.last.lemma == 'ئوخشاش' && asked.contains(' as ') ||
          parts.length == 2 &&
              asked.startsWith('what ') &&
              parts[0].lemma == 'نېمە' &&
              parts[1].lemma.endsWith(' بار'))) {
    return _lemmas(parts);
  }
  // "Which is the longest river"
  if (parts.length == 3 &&
      parts[0].lemma == 'قايسى' &&
      parts[1].lemma.startsWith('ئەڭ ')) {
    return _lemmas(parts);
  }
  // "I am an English teacher" is مەن ئىنگلىز تىلى ئوقۇتقۇچىسى.
  if (parts.length == 3 &&
      parts[1].lemma.endsWith(' تىلى') &&
      parts[2].lemma == 'ئوقۇتقۇچىسى') {
    return _lemmas(parts);
  }
  final tongue = parts.indexWhere((e) => e.lemma.endsWith(' تىلى'));
  if (parts.length == 2 &&
      tongue >= 0 &&
      asked.endsWith(' teacher') &&
      parts[1 - tongue].lemma.startsWith('ئوقۇتقۇچى')) {
    return '${parts[tongue].lemma} ئوقۇتقۇچىسى'
        '${parts[1 - tongue].lemma.replaceFirst('ئوقۇتقۇچىسى', '').replaceFirst('ئوقۇتقۇچى', '')}';
  }
  // "My Japanese friend is here"
  if (parts.length > 2 &&
      parts[0].pos == 'noun' &&
      RegExp(r'^(my|your|his|her|our|their) [a-z]+ [a-z]+ (is|are|was|were) ')
          .hasMatch(asked) &&
      RegExp(r'^(a|an)? ?[a-z ]*[a-z]+(an|ish|ese|ch|ean|ab|ani|ai)\b',
              caseSensitive: false)
          .hasMatch(parts[0].meanings.first)) {
    final rest = inUyghurOrder(
        asked.replaceFirst(RegExp(r' [a-z]+'), ''), parts.sublist(1));
    if (rest != null) return '${parts[0].lemma} $rest';
  }
  // "This is my sister's book", and "is this your brother's house" with the ending
  // that asks.
  if (parts.length == 3 &&
      parts[1].lemma.endsWith('نىڭ') &&
      parts[0].lemma == (asked.contains('that') ? 'ئۇ' : 'بۇ') &&
      RegExp(r"^(this is|that is|is this|is that|it is) .*['’]s [a-z]+$")
          .hasMatch(asked)) {
    return '${_lemmas(parts)}${asked.startsWith('is ') ? 'مۇ' : ''}';
  }
  // "He helped me find a job" is ماڭا خىزمەت تېپىشىمغا ياردەم بەردى.
  if (parts.length > 2 &&
      asked.contains(' helped ') &&
      parts[0].lemma.startsWith('ياردەم بە') &&
      RegExp(r'ش[ىۇ].*(غا|گە)$').hasMatch(parts[2].lemma) &&
      parts.skip(3).every(
          (e) => const ['noun', 'adjective', 'determiner'].contains(e.pos))) {
    return _lemmas([parts[1], ...parts.skip(3), parts[2], parts[0]]);
  }
  // "Is it good or bad"
  if (parts.length == 2 &&
      asked.contains(' or ') &&
      parts.every((e) => e.lemma.endsWith('مۇ'))) {
    return _lemmas(parts);
  }
  // "Maybe he is at home"
  if (parts.length > 1 &&
      parts[0].lemma == 'بەلكىم' &&
      asked.startsWith('maybe ')) {
    final rest = parts.length == 2
        ? parts[1].lemma
        : inUyghurOrder(asked.substring(6), parts.sublist(1));
    if (rest != null) return 'بەلكىم $rest';
  }
  // "What books do you read" is said as which books.
  if (asked.startsWith('what ') && parts.any((e) => e.lemma == 'قايسى')) {
    return inUyghurOrder('which ${asked.substring(5)}', parts);
  }
  // "Why is he sick" and "why is he angry with me"
  if (asked.startsWith('why ') && parts[0].lemma == 'نېمىشقا') {
    if (parts.length == 2 &&
        const ['noun', 'adjective'].contains(parts[1].pos)) {
      return _lemmas(parts);
    }
    if (parts.length == 3 &&
        parts[1].pos == 'adjective' &&
        _takesEnding.hasMatch(parts[2].lemma)) {
      return _lemmas([parts[2], parts[0], parts[1]]);
    }
  }
  // "Why is the water cold" is سۇ نېمىشقا سوغۇق, "when was the house built" ئۆي
  // قاچان قۇرۇلدى.
  if (parts.length > 1 &&
      parts.length < 5 &&
      const ['نېمىشقا', 'قاچان'].contains(parts[0].lemma) &&
      RegExp(r'^(why|when) (is|are|was|were) ').hasMatch(asked) &&
      const ['adjective', 'verb'].contains(parts.last.pos) &&
      parts.sublist(1, parts.length - 1).every((e) =>
          !_takesEnding.hasMatch(e.lemma) &&
          const ['noun', 'determiner', 'pronoun', 'name', 'adjective']
              .contains(e.pos))) {
    return _lemmas(
        [...parts.sublist(1, parts.length - 1), parts[0], parts.last]);
  }
  // "Who do you live with" and "how old is this house"
  if (parts.length == 2 &&
          parts[0].lemma == 'كىم بىلەن' &&
          parts[1].pos == 'verb' ||
      parts.length > 1 &&
          asked.startsWith('how old ') &&
          parts.last.lemma == 'نەچچە يىل بولدى') {
    return _lemmas(parts);
  }
  // "Is this your first time in Kashgar"
  if (parts.length == 2 && parts[1].lemma == 'بىرىنچى قېتىم كېلىشىڭىزمۇ') {
    return _lemmas(parts);
  }
  // "We have a table for four" is تۆت كىشىلىك ئۈستىلىمىز بار.
  if (parts.length > 1 && parts[0].lemma.endsWith(' كىشىلىك')) {
    final rest = parts.length == 2
        ? parts[1].lemma
        : inUyghurOrder(
            asked.replaceFirst(
                RegExp(r' for [a-z]+( people| persons)?,?( please)?$'), ''),
            parts.sublist(1));
    if (rest != null) return '${parts[0].lemma} $rest';
  }
  // "What time is the last bus" is ئاخىرقى ئاپتوبۇس سائەت قانچىدە.
  if (parts.length > 1 &&
      asked.startsWith('what time is ') &&
      parts[0].lemma == 'سائەت قانچىدە') {
    return _lemmas([...parts.skip(1), parts[0]]);
  }
  // "He is a sick man"
  if (parts.length == 2 &&
      parts[0].lemma == 'كېسەل' &&
      asked.contains(' a sick ')) {
    return _lemmas(parts);
  }
  // "My dog is very sick": sick is a noun too.
  if ((parts.length == 2 || parts.length == 3) &&
      RegExp(r' (is|are) very (sick|ill)$').hasMatch(asked) &&
      parts.last.lemma == 'كېسەل' &&
      parts[parts.length - 2].lemma == 'بەك') {
    return _lemmas(parts);
  }
  // "The water will be warm" and "it is getting expensive": the verb is at the end.
  if (parts.length > 1 &&
      parts.length < 5 &&
      RegExp(r' (be|getting|becoming) ').hasMatch(asked) &&
      parts.last.lemma.startsWith('بول') &&
      parts.take(parts.length - 1).every((e) => e.pos != 'verb')) {
    return _lemmas(parts);
  }
  // "With whom did your brother buy the book" is ئاكىڭىز كىم بىلەن كىتابنى سېتىۋالدى.
  if (parts.length > 2 &&
      parts[0].lemma == 'كىم بىلەن' &&
      RegExp(r'^(with who|who .* with$)').hasMatch(asked)) {
    final did = parts.indexWhere((e) => e.pos == 'verb');
    if (did > 0 && parts.where((e) => e.pos == 'verb').length == 1) {
      return _lemmas([
        ...parts.sublist(1, did),
        parts[0],
        ...parts.skip(did + 1),
        parts[did]
      ]);
    }
  }
  // "The food on the table is not mine" goes as "… is mine".
  final notMine =
      RegExp(r" (is|are|was|were)( not|n't) (mine|yours|his|hers|ours|theirs)$")
          .firstMatch(asked);
  if (notMine != null &&
      parts.length > 1 &&
      parts.last.lemma.contains('نىڭكى ئەمەس')) {
    return inUyghurOrder(
            '${asked.substring(0, notMine.start)} is ${notMine[3]}', parts) ??
        (parts.length == 2 ? _lemmas(parts) : null);
  }
  // "The book on the table" is ئۈستەلدىكى كىتاب.
  if (parts.length == 2 &&
      RegExp(r'^the [a-z]+ ((that|which|who) (is|are) )?(on|in|at|under|near|behind) (the|my|your|his|her|our|their) [a-z]+$')
          .hasMatch(asked) &&
      parts[0].pos == 'noun' &&
      RegExp(r'(دا|تا|دە|تە)$').hasMatch(parts[1].lemma)) {
    final where = parts[1].lemma;
    return '${where.substring(0, where.length - 1)}ىكى ${parts[0].lemma}';
  }
  // "I know the man who came yesterday": what belongs to "who came" goes before it.
  final does = RegExp(r'(غان|قان|گەن|كەن|دىغان| بار)$');
  if (parts.length == 4 &&
      RegExp(r'^i [a-z]+ the [a-z]+ (who|that|which) ').hasMatch(asked) &&
      does.hasMatch(parts[1].lemma) &&
      parts[2].lemma.endsWith('نى')) {
    return _lemmas([parts[3], parts[1], parts[2], parts[0]]);
  }
  if (parts.length > 2 &&
      RegExp(r'^the [a-z]+ (who|that|which) ').hasMatch(asked) &&
      does.hasMatch(parts[0].lemma) &&
      parts[1].pos == 'noun' &&
      !_takesEnding.hasMatch(parts[1].lemma)) {
    if (parts.length == 3 &&
            const ['adjective', 'verb'].contains(parts[2].pos) ||
        parts[0].lemma.endsWith(' بار')) {
      return _lemmas(parts);
    }
    if (parts.length == 4 && _takesEnding.hasMatch(parts[2].lemma) ||
        parts.length == 4 && parts[2].lemma == 'ماڭا') {
      return _lemmas([parts[2], parts[0], parts[1], parts[3]]);
    }
  }
  // What is already in order: "my name is not Joshua", "is she the last to leave", "my
  // car is not like yours", "I am not an English teacher".
  if (parts.length > 1 &&
      (RegExp(r'^(my|your|his|her|our|their) name is not [a-z]+$')
                  .hasMatch(asked) &&
              parts.last.lemma == 'ئەمەس' ||
          RegExp(r'^(is|are|was|were) (he|she|they) the (first|last) to [a-z]+$')
              .hasMatch(asked) ||
          RegExp(r"(not|n't) like (mine|yours|his|hers|ours|theirs)$")
              .hasMatch(asked) ||
          parts.last.lemma.endsWith('ئوقۇتقۇچىسى ئەمەسمەن'))) {
    return _lemmas(parts);
  }
  // "The mountain is not covered with snow", "the train was not an hour late".
  if (parts.length == 3 &&
      (parts[1].lemma.startsWith('قاپلان') ||
          parts[1].lemma.startsWith('كېچىك') && asked.contains(' hour'))) {
    return _lemmas([parts[0], parts[2], parts[1]]);
  }
  // "I need someone to help me" is ماڭا ياردەم بېرىدىغان بىرى كېرەك.
  if (parts.length > 1 &&
      parts[0].lemma.endsWith(' بىركىم كېرەك') &&
      parts[1].lemma.endsWith('دىغان')) {
    final whom = parts[0].lemma.split(' ').first;
    return [
      whom,
      for (final part in parts.skip(2))
        if (part.lemma != whom) part.lemma,
      parts[1].lemma,
      'بىرى كېرەك'
    ].join(' ');
  }
  // "I am sure he will help us" is ئۇنىڭ بىزگە ياردەم بېرىدىغىنى ئېنىق.
  if (parts.length == 3 &&
      parts[0].lemma.startsWith('ئۇنىڭ ') &&
      parts[0].lemma.endsWith('دىغىنى') &&
      _takesEnding.hasMatch(parts[1].lemma) &&
      parts[2].lemma == 'ئېنىق') {
    return 'ئۇنىڭ ${parts[1].lemma} ${parts[0].lemma.substring(6)} ئېنىق';
  }
  // "Most people speak Uyghur here", "I don't know anyone here": where comes first.
  if (parts.length > 2 &&
      const ['بۇ يەردە', 'ئۇ يەردە'].contains(parts.last.lemma) &&
      (asked.startsWith('most people ') || asked.contains(' know any'))) {
    final rest = parts.sublist(0, parts.length - 1);
    final said =
        inUyghurOrder(asked.replaceFirst(RegExp(r' (here|there)$'), ''), rest);
    if (said != null) return '${parts.last.lemma} $said';
  }
  // "Will you be at home tomorrow" is ئەتە ئۆيدە بولامسىز.
  if (parts.length == 2 &&
      RegExp(r'^(will|are|is|were|was) .+ (tomorrow|tonight|today|now|yesterday)$')
          .hasMatch(asked) &&
      const ['ئەتە', 'بۈگۈن', 'بۈگۈن ئاخشام', 'ھازىر', 'تۈنۈگۈن']
          .contains(parts[1].lemma)) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "It is cold, you know": that is said last.
  if (parts.length > 1 &&
      parts.last.lemma == 'جۇمۇ' &&
      asked.endsWith(' you know')) {
    final said = parts.sublist(0, parts.length - 1);
    final first = said.length < 2
        ? _lemmas(said)
        : inUyghurOrder(asked.replaceFirst(RegExp(r',? you know$'), ''), said);
    if (first != null) return '$first جۇمۇ';
  }
  // "Was he late for work" is ئىشقا كېچىكتىمۇ.
  final lateAt = parts.indexWhere((e) => e.lemma.startsWith('كېچىك'));
  if (lateAt >= 0 &&
      lateAt == parts.length - 2 &&
      asked.contains(' late for ') &&
      (_takesEnding.hasMatch(parts.last.lemma) ||
          parts.last.lemma.endsWith(' ئۈچۈن'))) {
    return _lemmas([...parts.take(lateAt), parts.last, parts[lateAt]]);
  }
  // "We are out of bread" is نېنىمىز تۈگىدى.
  if (parts.length == 2 &&
      asked.contains(' out of ') &&
      parts[1].lemma == 'تۈگىدى') {
    return _lemmas(parts);
  }
  // "I have lived here since my childhood"
  if (parts.length == 3 &&
      asked.contains(' since ') &&
      parts[0].pos == 'verb' &&
      parts[1].lemma == 'بۇ يەردە' &&
      parts[2].lemma.endsWith('دىن بېرى')) {
    return _lemmas([parts[1], parts[2], parts[0]]);
  }
  // "What a beautiful day" and "how beautiful she is"
  if (parts.length > 1 &&
      const ['نېمانداق', 'قانداق'].contains(parts[0].lemma) &&
      RegExp(r'^(what an? |how [a-z]+ [a-z]+ (is|are|was|were)$)')
          .hasMatch(asked)) {
    return _lemmas(parts);
  }
  // "I am looking forward to seeing you" is سىز بىلەن كۆرۈشۈشكە تەقەززا بولۇۋاتىمەن.
  if (parts.length == 3 &&
      parts[1].lemma == 'كۆرۈشۈشكە' &&
      parts[2].lemma.endsWith(' بىلەن')) {
    return _lemmas([parts[2], parts[1], parts[0]]);
  }
  // "I came here to work"
  if (parts.length == 3 &&
      parts[0].pos == 'verb' &&
      parts[1].lemma == 'بۇ يەرگە' &&
      parts[2].lemma.endsWith(' ئۈچۈن')) {
    return _lemmas([parts[2], parts[1], parts[0]]);
  }
  // "The people here are kind" and "most of the people here are farmers"
  final here = parts.indexWhere((part) => part.lemma == 'بۇ يەردە');
  final thingHere = RegExp(
          '^((?:(?:most|all|some|many|half) of )?the [a-z]+) here (?=is |are |was |were )')
      .firstMatch(asked);
  if (here > 0 && thingHere != null) {
    final without = [...parts]..removeAt(here);
    final said = asked.replaceFirst(' here ', ' ');
    return 'بۇ يەردىكى ${inUyghurOrder(said, without) ?? _lemmas(without)}';
  }
  // "We agreed that it was good" and "I know who he is"
  if (parts.length > 1 &&
      RegExp(r'^((i|we|he|she|they) agreed that .+|i know who (he|she|it) is)$')
          .hasMatch(asked)) {
    return _lemmas([...parts.skip(1), parts[0]]);
  }
  // "Let me know when you arrive"
  if (parts.length == 2 && asked.startsWith('let me know when ')) {
    return '${parts[1].lemma}، ${parts[0].lemma}';
  }
  // "The man who came yesterday", with nothing said of him
  if (parts.length > 2 &&
      RegExp(r'^(the|a|an) [a-z]+ who ').hasMatch(asked) &&
      _meaning(parts[0]).startsWith('who ') &&
      parts[1].pos == 'noun' &&
      parts.skip(2).every((part) =>
          part.pos != 'verb' &&
          !RegExp('^(is|are|was|were) ').hasMatch(_meaning(part))) &&
      !RegExp(' (is|are|was|were) ').hasMatch(asked)) {
    return _lemmas([...parts.skip(2), parts[0], parts[1]]);
  }
  // "She is two years older than me"
  if (parts.length > 2 &&
      parts.length < 5 &&
      RegExp(r' (is|was|are|am|were) [a-z0-9]+ [a-z]+ [a-z]+er than [a-z ]+$')
          .hasMatch(asked) &&
      _meaning(parts.last).startsWith('than ')) {
    return _lemmas([
      ...parts.take(parts.length - 3),
      parts.last,
      parts[parts.length - 3],
      parts[parts.length - 2],
    ]);
  }
  // "After reading the letter he left", "when she saw the man I slept"
  final opening = RegExp(r'^(after|before|without) [a-z]+ing |'
          r'^(after|before|when) (i|you|he|she|we|they) ')
      .firstMatch(asked);
  if (opening != null &&
      parts.length > 1 &&
      parts[0].pos == 'verb' &&
      _meaning(parts[0]).startsWith(asked.split(' ').first)) {
    final main = parts.indexWhere((part) => part.pos == 'verb', 1);
    final things = parts.sublist(1, main < 0 ? parts.length : main);
    if (things.isNotEmpty &&
        things.length < 4 &&
        (main < 0 || main == parts.length - 1) &&
        _takesEnding.hasMatch(things.last.lemma)) {
      // Who did it comes before what it was done to: ئۇ ئادەمنى كۆرگەندە.
      final who =
          RegExp('^(مەن|سىز|ئۇ|بىز|ئۇلار) (.+)').firstMatch(parts[0].lemma);
      final first = who == null
          ? _lemmas([...things, parts[0]])
          : '${who[1]} ${_lemmas(things)} ${who[2]}';
      return main < 0 ? first : '$first، ${parts.last.lemma}';
    }
  }
  // "He came to read the book" and "using the computer is easy"
  if (parts.length == 3 &&
      parts[0].pos == 'verb' &&
      parts[1].pos == 'verb' &&
      RegExp('^(i|you|he|she|we|they) came to ').hasMatch(asked) &&
      _takesEnding.hasMatch(parts[2].lemma)) {
    return _lemmas([parts[2], parts[1], parts[0]]);
  }
  if (parts.length == 2 &&
      parts[0].pos == 'verb' &&
      RegExp(r'^(i|you|he|she|we|they) came to (open|close|build|drive|ride|send|read|write|watch|draw) ')
          .hasMatch(asked)) {
    return _lemmas([parts[1], parts[0]]);
  }
  if (parts.length > 2 &&
      parts.length < 5 &&
      parts[0].lemma.endsWith('ش') &&
      _takesEnding.hasMatch(parts[parts.length - 2].lemma) &&
      RegExp(r'^[a-z]+ing (the|a|an|my|your|his|her|our|their|this|that) [a-z]+ (is|was) ')
          .hasMatch(asked)) {
    return _lemmas(
        [...parts.sublist(1, parts.length - 1), parts[0], parts.last]);
  }
  // "How many people are there in your family", "there used to be a tree here"
  if (parts.length > 1 &&
      RegExp('^(how (many|much) [a-z]+ (is|are|was|were)|there used to be) ')
          .hasMatch(asked) &&
      RegExp(r'^(how (many|much) .* (is|are|was|were)( there)?|there used to be .*)$')
          .hasMatch(_meaning(parts[0]).toLowerCase())) {
    return _lemmas([...parts.skip(1), parts[0]]);
  }
  // "I don't have enough money to buy a car"
  if (parts.length > 1 &&
      parts.length < 5 &&
      RegExp(' (have|has|had) ').hasMatch(' ${_meaning(parts[0])} ') &&
      RegExp('(بار|يوق)').hasMatch(parts[0].lemma) &&
      RegExp(r'[دت]ىغان$').hasMatch(parts[1].lemma) &&
      _meaning(parts[1]).startsWith('to ') &&
      parts.skip(2).every((part) => part.pos != 'verb')) {
    return _lemmas([...parts.skip(2), parts[1], parts[0]]);
  }
  // "What kind of fruit is this" and "what color is your car"
  if (parts.length > 2 &&
      RegExp(r'^what (kind of [a-z]+|colou?r|size) (is|are) (this|that|these|those|the [a-z]+|(my|your|his|her|our|their) [a-z]+)$')
          .hasMatch(asked) &&
      RegExp(r'^(what|what kind of)$').hasMatch(_meaning(parts[0])) &&
      parts.skip(1).every((part) => part.pos != 'verb')) {
    return _lemmas([...parts.skip(2), parts[0], parts[1]]);
  }
  // "It is cold outside" and "which one is cheaper" are in order already.
  if (parts.length == 2 &&
      (parts[0].lemma == 'سىرت' &&
              RegExp(r'^(is it|it is|it was) .*outside$').hasMatch(asked) ||
          RegExp('^which one (is|was) ').hasMatch(asked) &&
              parts[0].lemma == 'قايسىسى')) {
    return _lemmas(parts);
  }
  // "I will take both"
  if (parts.length == 2 &&
      parts[0].pos == 'verb' &&
      RegExp(r' both( of them)?$').hasMatch(asked) &&
      parts[1].lemma.endsWith('ئىككىسىنى')) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "The shop is between the bank and the school"
  for (var i = 0; i + 1 < parts.length; i++) {
    if (_meaning(parts[i]).startsWith('between ') &&
        parts[i].lemma.endsWith(' بىلەن') &&
        parts[i + 1].lemma.endsWith(' ئارىسىدا')) {
      final place = '${parts[i].lemma} ${parts[i + 1].lemma}';
      final rest = [...parts.take(i), ...parts.skip(i + 2)];
      if (rest.length == 1) {
        return rest[0].pos == 'verb'
            ? '$place ${rest[0].lemma}'
            : '${rest[0].lemma} $place';
      }
    }
  }
  // "I am against this plan"
  if (parts.length > 1 &&
      asked.contains(' against ') &&
      parts[0].lemma.startsWith('قارشى تۇر')) {
    return _lemmas([...parts.skip(1), parts[0]]);
  }
  // "Instead of tea I drank coffee"
  if (parts.length == 3 &&
      asked.startsWith('instead of ') &&
      parts[0].lemma.endsWith('نىڭ ئورنىغا') &&
      parts[1].pos == 'verb' &&
      parts[2].pos == 'noun') {
    return _lemmas([parts[0], parts[2], parts[1]]);
  }
  // "How big is your house"
  if (parts.length == 2 &&
      parts[0].lemma.startsWith('قانچە ') &&
      RegExp('^how [a-z]+ (is|are|was|were) ').hasMatch(asked) &&
      RegExp(r'^how [a-z]+$').hasMatch(_meaning(parts[0]))) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "I do not know if he will come" asks nothing of his coming: it goes like "that he will come".
  final orNot = RegExp(' (?:if|whether) ', caseSensitive: false);
  if (orNot.hasMatch(text) &&
      parts.any(
          (part) => RegExp('-.*(لىق|لىك|لۇق).*نى\$').hasMatch(part.lemma))) {
    final said = inUyghurOrder(text.replaceFirst(orNot, ' that '), [
      for (final part in parts)
        _meaning(part).startsWith('if ')
            ? _as(part, part.lemma,
                _meaning(part).replaceFirst(RegExp('^if '), 'that '))
            : part
    ]);
    // "Do you know if he is here": what is asked about, and then the verb.
    return said ??
        (parts[0].pos == 'verb' && parts.last.lemma.endsWith('نى')
            ? _lemmas([...parts.skip(1), parts[0]])
            : null);
  }
  // "Tell him that I am not here" and "ask him what time it is": whom, what, and then the verb.
  if (parts.length == 3 &&
      parts[0].pos == 'verb' &&
      RegExp('^(please )?(tell|ask) ', caseSensitive: false).hasMatch(text) &&
      RegExp('(ئەمەس|بولغان)لى[قك].*نى\$').hasMatch(parts[2].lemma)) {
    return _lemmas([parts[1], parts[2], parts[0]]);
  }
  // "I am glad you came" is "I am glad that you came".
  if (parts.length > 1 && _meaning(parts[1]).startsWith('that ')) {
    final felt = RegExp(
            '^(.* (?:glad|happy|sad|surprised|pleased|sorry|afraid|proud|angry|doubt)) ((?:i|you|he|she|it|we|they) .+)\$',
            caseSensitive: false)
        .firstMatch(text);
    if (felt != null) return inUyghurOrder('${felt[1]} that ${felt[2]}', parts);
  }
  final plain = text.toLowerCase();
  // "The internet is very slow": ئاستا says what it is like, not how something is done.
  final slow =
      RegExp(r' (is|are|was|were) ((very|too|so|really) )?(slow|fast)\b')
          .hasMatch(plain);
  final said = _inOrder(text, [
    for (final part in parts)
      slow &&
              part.pos == 'adverb' &&
              RegExp('^(slow|fast)').hasMatch(_meaning(part))
          ? _as(part, part.lemma)
          : part
  ]);
  if (said != null)
    return _timeAndPlace(plain, _besideVerb(said, parts), parts);
  // "The internet is very slow today": the day goes first, and the rest is as without it.
  final day = parts.isEmpty ? '' : _meaning(parts.last);
  if (slow &&
      parts.length > 2 &&
      _times.hasMatch(day) &&
      plain.endsWith(' $day')) {
    final rest = inUyghurOrder(text.substring(0, text.length - day.length - 1),
        parts.sublist(0, parts.length - 1));
    return rest == null ? null : '${parts.last.lemma} $rest';
  }
  return null;
}

final _times = RegExp(
    r'^(during .+|on [a-z]+day( (morning|evening|afternoon|night))?|in [12][0-9]{3}|'
    r'in (january|february|march|april|may|june|july|august|september|october|november|december|'
    r'spring|summer|autumn|winter)|yesterday|today|tomorrow|tonight|now|[a-z0-9 ]+ ago|in the (morning|evening|afternoon)|at night|every day|(last|next|this|every) (night|week|month|year|'
    r'morning|evening|summer|winter|spring|autumn|[a-z]+day))$',
    caseSensitive: false);

final _joinsOrAsks = RegExp(
    r"^(who|whom|whose|what|where|when|why|how|which|do|does|did|is|are|am|was|were|can|"
    r"could|will|would|shall|should|has|have|had|may|must|don't|if|while|after|before)\b|"
    r'[,;]| (and|or|but|because|if|when|while|that|who|which|until|before|after|so|than) ');

/// [said] with when and where before the rest: "I saw a dog in the street yesterday" is
/// تۈنۈگۈن كوچىدا ئىت كۆردۈم, and "a shop in the city" شەھەردىكى دۇكان.
String _timeAndPlace(String plain, String said, List<Entry> parts) {
  final verb = parts.indexWhere((part) => part.pos == 'verb');
  if (_joinsOrAsks.hasMatch(plain) ||
      verb < 0 ||
      verb != parts.lastIndexWhere((part) => part.pos == 'verb') ||
      !said.endsWith(' ${parts[verb].lemma}')) {
    return said;
  }
  final left = parts.sublist(verb + 1);
  var front = said.substring(0, said.length - parts[verb].lemma.length - 1);
  // The words after the subject, from the last one, each thing with what describes it.
  final groups = <List<Entry>>[];
  while (front.isNotEmpty) {
    final next = left
        .where(
            (part) => front == part.lemma || front.endsWith(' ${part.lemma}'))
        .firstOrNull;
    if (next == null) break;
    left.remove(next);
    front = front.substring(0, front.length - next.lemma.length).trimRight();
    final describes = next.lemma.endsWith('نىڭ') ||
        const {'adjective', 'determiner', 'numeral'}.contains(next.pos) ||
        const {'بۇ', 'شۇ', 'ئۇ'}.contains(next.lemma);
    if (describes && groups.isNotEmpty && !_times.hasMatch(_meaning(next))) {
      groups.last.insert(0, next);
    } else {
      groups.add([next]);
    }
  }
  // "Almost" and "on foot" have their own places.
  if (left.isNotEmpty || RegExp(' (دېگۈدەك|پىيادە) ').hasMatch(said))
    return said;
  final order = groups.reversed.toList();
  bool isTime(List<Entry> group) => _times.hasMatch(_meaning(group.last));
  bool isPlace(List<Entry> group) =>
      !isTime(group) &&
      const {'noun', 'name'}.contains(group.last.pos) &&
      RegExp('^(in|at|on|under|near|behind|by) ').hasMatch(_meaning(
          group.last.pos == 'noun' &&
                  group.first.lemma.endsWith('نىڭ') &&
                  !_placed.hasMatch(_meaning(group.last))
              ? group.first
              : group.last)) &&
      RegExp(r'[دت][اە]$').hasMatch(group.last.lemma);
  final times = order.where(isTime).toList();
  final places = order.where(isPlace).toList();
  bool isBare(List<Entry> group) =>
      group.last.pos == 'noun' && group.last.lemma == group.last.stem;
  final others = order.where((group) => !isTime(group) && !isPlace(group));
  // "A letter to her mother" is ئانىسىغا خەت: whom it is for goes first.
  final isGiven = others.length == 2 &&
      isBare(others.first) &&
      RegExp(r'([غقكگ][اە]| ئۈچۈن)$').hasMatch(others.last.last.lemma) &&
      !isBare(others.last);
  if (times.isEmpty && places.isEmpty && !isGiven) return said;
  final rest = isGiven ? others.toList().reversed : others;
  var where = [for (final place in places) _lemmas(place)];
  if (where.length == 2 &&
      RegExp(r' (in|at) (a|an|the|my|his|her|our|their|your) [a-z]+ (in|at|on|near) (the |my |our )?[a-z]+')
          .hasMatch(plain) &&
      parts.indexOf(places[0].last) < parts.indexOf(places[1].last)) {
    where = ['${where[1].substring(0, where[1].length - 1)}ىكى', where[0]];
  }
  // "Always" and "often" stay where they are, in front.
  final often = rest
      .takeWhile((group) => group.length == 1 && group.single.pos == 'adverb')
      .toList();
  return [
    if (front.isNotEmpty) front,
    for (final group in often) _lemmas(group),
    for (final group in times) _lemmas(group),
    ...where,
    for (final group in rest.skip(often.length)) _lemmas(group),
    parts[verb].lemma
  ].join(' ');
}

/// [said] with a thing that is not a certain one right before its verb: "I bought a car
/// yesterday" is تۈنۈگۈن ماشىنا سېتىۋالدىم, and "a film about dogs" ئىتلار ھەققىدە فىلىم.
String _besideVerb(String said, List<Entry> parts) {
  final verb = parts.indexWhere((part) => part.pos == 'verb');
  // "He is very tired today" is بۈگۈن بەك ھارغىن.
  if (verb < 0) {
    final last = parts.last;
    return _times.hasMatch(_meaning(last)) &&
            // "My birthday is in May" says just that.
            !RegExp('^(in|on|during) ').hasMatch(_meaning(last)) &&
            said.endsWith(' ${last.lemma}')
        ? '${last.lemma} ${said.substring(0, said.length - last.lemma.length - 1)}'
        : said;
  }
  if (!said.endsWith(' ${parts[verb].lemma}')) return said;
  final after = parts.sublist(verb + 1);
  final moved = after
      .where((part) =>
          _times.hasMatch(_meaning(part)) || part.lemma.endsWith(' ھەققىدە'))
      .where((part) => said.endsWith(' ${part.lemma} ${parts[verb].lemma}'))
      .firstOrNull;
  if (moved == null) return said;
  final end = ' ${moved.lemma} ${parts[verb].lemma}';
  var front = said.substring(0, said.length - end.length);
  final kept = <String>[];
  while (true) {
    final next = after
        .where((part) =>
            part != moved &&
            (front == part.lemma || front.endsWith(' ${part.lemma}')))
        .firstOrNull;
    if (next == null) break;
    // Only a bare thing has to stand there, and "about" goes with that thing alone.
    if (kept.isEmpty && (next.pos != 'noun' || next.lemma != next.stem)) break;
    if (kept.isNotEmpty &&
        !_times.hasMatch(_meaning(moved)) &&
        next.pos != 'adjective') {
      break;
    }
    kept.insert(0, next.lemma);
    front = front.substring(0, front.length - next.lemma.length).trimRight();
  }
  return kept.isEmpty
      ? said
      : [if (front.isNotEmpty) front, moved.lemma, ...kept, parts[verb].lemma]
          .join(' ');
}

String? _inOrder(String text, List<Entry> parts) {
  // "In the garden of the school" is one place: مەكتەپنىڭ بېغىدا.
  for (var i = 1; i + 1 < parts.length; i++) {
    final [whose, place] = parts.sublist(i, i + 2);
    if (whose.lemma.endsWith('نىڭ') &&
        _meaning(whose).startsWith('of ') &&
        place.pos == 'noun' &&
        RegExp(r'^(in|on|at|to|from) the ').hasMatch(_meaning(place)) &&
        text
            .toLowerCase()
            .contains('${_meaning(place)} ${_meaning(whose)}'.toLowerCase())) {
      parts = [
        ...parts.take(i),
        _as(place, '${whose.lemma} ${place.lemma}'),
        ...parts.skip(i + 2)
      ];
    }
  }
  // "The last page of the book" is كىتابنىڭ ئاخىرقى بېتى.
  for (var i = 0; i + 2 < parts.length; i++) {
    final [quality, whose, thing] = parts.sublist(i, i + 3);
    if (quality.pos == 'adjective' &&
        whose.lemma.endsWith('نىڭ') &&
        _meaning(whose).startsWith('of ') &&
        thing.pos == 'noun' &&
        text.toLowerCase().contains('${_meaning(quality).split(',').first} '
            '${_meaning(thing).split(',').first} of ')) {
      parts = [...parts.take(i), whose, quality, thing, ...parts.skip(i + 3)];
      if (parts.length == 3 && text.toLowerCase().startsWith('the ')) {
        return _lemmas(parts);
      }
      break;
    }
  }
  // "The tenth page of your book": whose it is goes first.
  final nth = parts.indexWhere((part) =>
      part.pos == 'adjective' && RegExp(r'نچى$').hasMatch(part.lemma));
  if (nth >= 0 &&
      nth + 2 < parts.length &&
      parts[nth + 1].lemma.endsWith('نىڭ') &&
      parts[nth + 2].pos == 'noun' &&
      !RegExp(' of (?:the |this |[a-z]+ )?${RegExp.escape(_meaning(parts[nth]).split(' ').first)} ',
              caseSensitive: false)
          .hasMatch(text)) {
    parts = [
      ...parts.take(nth),
      parts[nth + 1],
      parts[nth],
      ...parts.skip(nth + 2)
    ];
  }
  // The parts for these are as for the plainer words.
  text = text
      .replaceFirst(RegExp(r"( am|'m| is|'s| are|'re) not used to "),
          ' did not get used to ')
      .replaceFirst(
          RegExp(r"( am|'m| is|'s| are|'re) used to "), ' got used to ')
      .replaceFirstMapped(
          RegExp(r'^(i|he|she|we|they) (remembers?|remembered) [a-z]+ing ',
              caseSensitive: false),
          (m) => '${m[1]} ${m[2]} that ${m[1]} did ');
  text = text.replaceFirst(
      RegExp(r' (is|was) over$', caseSensitive: false), ' finished');
  // "Take me to see him" is مېنى ئۇنى كۆرگىلى ئاپىرىڭ.
  final sees = parts.indexWhere((part) => part.lemma == 'كۆرگىلى');
  if (sees > 1 &&
      parts[sees - 2].pos == 'verb' &&
      RegExp(r'(take|took|bring|brought) [a-z]+ to see ')
          .hasMatch(text.toLowerCase())) {
    return _lemmas([
      ...parts.take(sees - 2),
      parts[sees - 1],
      ...parts.skip(sees + 1),
      parts[sees],
      parts[sees - 2]
    ]);
  }
  final plain = text.toLowerCase().replaceFirst(RegExp(r'[.?!]+$'), '');
  const someone = r'(the|my|your|his|her|our|their) [a-z]+';
  // "Where is my brother sleeping", and "is my brother sleeping".
  if (RegExp('^((where|when|why|how|what) )?(is|are|was|were) $someone [a-z]+ing\\b')
          .hasMatch(plain) &&
      parts.length > 1) {
    final asks = RegExp('^(is|are|was|were) ').hasMatch(plain) ? 0 : 1;
    final noun = parts.indexWhere((part) => part.pos == 'noun', asks);
    final verb = parts.indexWhere((part) => part.pos == 'verb');
    if (noun >= 0 &&
        verb == noun + 1 &&
        parts.where((part) => part.pos == 'verb').length == 1) {
      return _lemmas([
        ...parts.sublist(asks, verb),
        ...parts.skip(verb + 1),
        ...parts.take(asks),
        parts[verb]
      ]);
    }
  }
  // "I like tea more than coffee", "he is old and sick" and "my phone is broken".
  if (RegExp(' more than ').hasMatch(plain) &&
      parts.any((part) => part.lemma == 'بەكرەك')) {
    return _lemmas([
      ...parts.where((part) => part.pos != 'verb'),
      ...parts.where((part) => part.pos == 'verb')
    ]);
  }
  if (RegExp(r' (is|are|am|was|were) [a-z]+ and [a-z]+$').hasMatch(plain) &&
          parts.length < 5 &&
          parts.length > 2 &&
          parts[parts.length - 2].lemma == 'ۋە' ||
      RegExp(r' is broken$').hasMatch(plain) &&
          parts.length == 2 &&
          parts[1].lemma == 'بۇزۇلدى') {
    return _lemmas(parts);
  }
  if (RegExp(r' (is|was) broken$').hasMatch(plain) &&
      parts.length > 2 &&
      parts.last.lemma == 'بۇزۇلدى') {
    return inUyghurOrder(
        plain.replaceFirst(RegExp(r' (is|was) broken$'), ' broke down'), parts);
  }
  // "Wait until I come back" ends in "wait", and "I have been here for an hour" in "here".
  if (RegExp('^(please )?wait (until|till) ').hasMatch(plain) &&
      parts.length > 1 &&
      parts[0].lemma == 'كۈتۈڭ') {
    final rest = parts.skip(1);
    return _lemmas([
      ...rest.where((part) => part.pos != 'verb'),
      ...rest.where((part) => part.pos == 'verb'),
      parts[0]
    ]);
  }
  if (parts.length == 2 &&
      (RegExp(' (has|have) been .* for ').hasMatch(plain) &&
              parts[0].pos == 'noun' &&
              parts[1].lemma.endsWith(' بېرى') ||
          RegExp('^(will it|is it going to) (rain|snow) ').hasMatch(plain) &&
              parts[0].pos == 'verb' &&
              parts[1].pos == 'noun')) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "I do not have time to read the book" is كىتابنى ئوقۇيدىغان ۋاقتىم يوق.
  final time =
      parts.indexWhere((part) => part.lemma.startsWith(RegExp('ۋاق[تى]')));
  if (time >= 0 &&
      plain.contains(' time to ') &&
      time + 1 < parts.length &&
      parts[time + 1].lemma.endsWith('دىغان') &&
      parts.skip(time + 2).every((part) => part.pos != 'verb')) {
    return _lemmas([
      ...parts.take(time),
      ...parts.skip(time + 2),
      parts[time + 1],
      parts[time]
    ]);
  }
  // "Come here and sit down" is بۇياققا كېلىپ ئولتۇرۇڭ.
  final here = RegExp('^(please )?come here and ').firstMatch(plain);
  if (here != null && parts.length > 1 && parts[0].lemma == 'بۇياققا كېلىڭ') {
    final then = _half(plain.substring(here.end), parts.sublist(1));
    if (then != null) return 'بۇياققا كېلىپ $then';
  }
  // "Where was my brother yesterday" ends in ئىدى.
  if (parts.isNotEmpty && parts[0].lemma.startsWith('قەيەردە ئىد')) {
    return _lemmas([...parts.skip(1), parts[0]]);
  }
  // "My brother said that my father came".
  final says = RegExp('^$someone (said|says) (that )?').firstMatch(plain);
  final saying =
      parts.indexWhere((part) => part.lemma == 'دېدى' || part.lemma == 'دەيدۇ');
  if (says != null &&
      saying > 0 &&
      saying < parts.length - 1 &&
      parts.last.pos != 'interjection') {
    final told = _half(text.substring(says.end), parts.sublist(saying + 1));
    if (told != null)
      return '${_lemmas(parts.sublist(0, saying))} $told ${parts[saying].lemma}';
  }
  // "Two books are at the market".
  if (parts.length == 2 &&
      parts[0].pos == 'numeral' &&
      parts[1].pos == 'noun' &&
      RegExp(r' are (in|at|on) ').hasMatch(plain) &&
      RegExp(r'[دت][اە]$').hasMatch(parts[1].lemma)) {
    return _lemmas(parts);
  }
  // "Buy a big book" is چوڭ كىتاب سېتىۋالماق, as a dictionary has it.
  final words = plain.replaceFirst(RegExp('^to '), '').split(' ');
  if (words.length > 1 &&
      parts.length > 1 &&
      parts.length < 5 &&
      parts[0].pos == 'verb' &&
      parts[0].meanings.any((meaning) => meaning == 'to ${words[0]}') &&
      parts.last.pos == 'noun' &&
      parts.skip(1).every((part) =>
          const ['noun', 'adjective', 'numeral', 'determiner']
              .contains(part.pos) &&
          part.meanings.any((meaning) => words.skip(1).any((word) =>
              word.length > 1 &&
              RegExp('\\b${RegExp.escape(word)}')
                  .hasMatch(meaning.toLowerCase()))))) {
    return _lemmas([...parts.skip(1), parts[0]]);
  }
  // "The shop is open every day except Sunday" leaves Sunday out before "every day".
  final except = parts.indexWhere((part) => part.lemma.endsWith('ىن باشقا'));
  if (except > 1 && parts[except - 1].lemma == 'ھەر كۈنى') {
    return inUyghurOrder(text, [
      ...parts.take(except - 1),
      _as(parts[except - 1], '${parts[except].lemma} ھەر كۈنى'),
      ...parts.skip(except + 1)
    ]);
  }
  // "I walk to school" is مەكتەپكە پىيادە بارىمەن.
  final foot = parts.indexWhere((part) => part.lemma == 'پىيادە');
  if (foot > 0 &&
      RegExp(r'^[^ ]+[غقكگ][اە] ').hasMatch(parts[foot - 1].lemma) &&
      parts.where((part) => part.pos == 'verb').length == 1) {
    return _lemmas([...parts.take(foot - 1), ...parts.skip(foot + 1)]
        .followedBy([
      _as(parts[foot - 1], parts[foot - 1].lemma.replaceFirst(' ', ' پىيادە '))
    ]).toList());
  }
  // "He walked to the red house with me": پىيادە stands right before the verb.
  if (foot > 0) {
    final going = parts.indexWhere((part) => part.pos == 'verb');
    if (going >= 0 &&
        going < foot &&
        RegExp(r'^(بار|كەت|كەل)[^ ]*$').hasMatch(parts[going].lemma)) {
      final verb = parts[going].lemma;
      final rest = inUyghurOrder(text, [...parts]..removeAt(foot));
      final at = rest?.indexOf(verb) ?? -1;
      if (at >= 0) return rest!.replaceRange(at, at, 'پىيادە ');
    }
  }
  // "I got up late this morning": كەچ stands right before the verb.
  final late = parts.indexWhere((e) => e.lemma == 'كەچ');
  if (late > 0 &&
      parts.length > 2 &&
      RegExp(r'\blate( (last|this|yesterday|today|tonight|at|on|in|for)\b|[.!?]*$)')
          .hasMatch(plain)) {
    final verb = parts.where((e) => e.pos == 'verb').toList();
    final rest = verb.length == 1
        ? inUyghurOrder(plain.replaceFirst(RegExp(' late'), ''),
            [...parts.take(late), ...parts.skip(late + 1)])
        : null;
    return rest != null && rest.endsWith(' ${verb.first.lemma}')
        ? rest.replaceRange(rest.length - verb.first.lemma.length, null,
            _lately(verb.first.lemma))
        : null;
  }
  // "He walked for three days and three nights" is ئۈچ كۈن ئۈچ كېچە يۈردى.
  if (parts.length == 3 &&
      parts[0].pos == 'verb' &&
      parts.skip(1).every((e) => e.pos == 'numeral') &&
      RegExp(' days and [a-z0-9]+ nights').hasMatch(plain)) {
    return _lemmas([...parts.skip(1), parts[0]]);
  }
  // "As soon as he saw me he ran away"
  if (parts.length == 3 &&
      parts[0].lemma.endsWith(' ھامان') &&
      parts[2].pos == 'verb' &&
      parts[1].lemma.endsWith('نى') &&
      RegExp(r'^as soon as (i|you|he|she|we|they) [a-z]+ (the |my |your |his |her |our |their )?[a-z]+,? (i|you|he|she|we|they) ')
          .hasMatch(plain)) {
    final [who, ...rest] = parts[0].lemma.split(' ');
    return [who, parts[1].lemma, '${rest.join(' ')}،', parts[2].lemma]
        .join(' ');
  }
  // "Although he is old he still works"
  if (parts.length == 4 &&
      parts[0].lemma == 'گەرچە' &&
      parts[1].lemma.endsWith('سىمۇ') &&
      parts[2].pos == 'adverb' &&
      parts[3].pos == 'verb') {
    return 'گەرچە ${parts[1].lemma}، ${parts[2].lemma} ${parts[3].lemma}';
  }
  // "Instead of working he sleeps" is ئىشلەشنىڭ ئورنىغا ئۇخلايدۇ.
  if (parts.length > 2 &&
      plain.startsWith('instead of ') &&
      parts[0].lemma == 'ئورنىغا' &&
      parts[1].lemma.endsWith('شتىن') &&
      parts[2].pos == 'verb' &&
      parts.skip(3).every((e) => e.pos == 'adverb')) {
    final doing = parts[1].lemma;
    return [
      '${doing.substring(0, doing.length - 3)}نىڭ ئورنىغا',
      for (final e in parts.skip(3)) e.lemma,
      parts[2].lemma
    ].join(' ');
  }
  // "The soup needs salt" is شورپىغا تۇز كېرەك.
  if (parts.length == 2 &&
      RegExp(r'^needs? ').hasMatch(_meaning(parts[1])) &&
      parts[1].lemma.endsWith(' كېرەك')) {
    return _lemmas(parts);
  }
  // "The best food I have ever eaten" is مەن يېگەن ئەڭ ياخشى تاماق.
  if (parts.length == 4 &&
      const ['determiner', 'pronoun'].contains(parts[0].pos) &&
      parts[1].lemma.startsWith('ئەڭ ') &&
      parts[2].pos == 'adjective' &&
      _meaning(parts[2]).contains(' have ') &&
      parts[3].pos == 'noun') {
    final said = _lemmas([parts[0], parts[2], parts[1], parts[3]]);
    return plain.contains(' was the ') ? '$said ئىدى' : said;
  }
  // "I feel sorry for the children", "are you allergic to milk"
  if (parts.length == 2 &&
      RegExp('[غقگك][اە]\$').hasMatch(parts[0].lemma) &&
      (parts[1].lemma == 'ئىچىم ئاغرىيدۇ' ||
          parts[1].lemma == 'ئاللېرگىيىڭىز بارمۇ')) {
    return _lemmas(parts);
  }
  // "My house is five minutes from here" is a road of five minutes, and "it is ten
  // kilometres from here" comes to that.
  if (parts.length > 1 &&
      RegExp(r'\b(minutes?|hours?|days?|kilomet(er|re)s?|met(er|re)s?) from ')
          .hasMatch(plain) &&
      parts[parts.length - 2].pos == 'numeral' &&
      RegExp(r'[دت][ىۇ]ن$|[دت]ىن$').hasMatch(parts.last.lemma) &&
      parts.take(parts.length - 2).every((part) => part.pos != 'verb')) {
    final far = parts[parts.length - 2].lemma;
    final road = far.endsWith('مېتىر')
        ? '$far كېلىدۇ'
        : far.endsWith('مىنۇت')
            ? '${far}لۇق يول'
            : far.endsWith('كۈن')
                ? '${far}لۈك يول'
                : '${far}لىك يول';
    return '${_lemmas([...parts.take(parts.length - 2), parts.last])} $road';
  }
  // "He owes me money": first to whom.
  if (parts.length > 2 &&
      parts.first.lemma.startsWith('قەرزدار ') &&
      parts.last.pos == 'pronoun') {
    return _lemmas(
        [parts.last, ...parts.sublist(1, parts.length - 1), parts.first]);
  }
  // "As far as I know he is ill"
  if (parts.length > 1 && parts[0].lemma == 'مېنىڭ بىلىشىمچە') {
    final rest = parts.sublist(1);
    final said = inUyghurOrder(
        plain.replaceFirst(RegExp('^as far as i know,? '), ''), rest);
    return said == null && rest.length > 1
        ? null
        : '${parts[0].lemma}، ${said ?? rest.single.lemma}';
  }
  // "The shop near my house is closed"
  if (parts.length == 3 &&
      parts[2].lemma == 'يېپىق' &&
      parts.take(2).every((part) => part.pos == 'noun') &&
      RegExp(r'[دت][اە]$').hasMatch(parts[1].lemma)) {
    final place = parts[1].lemma;
    return '${place.substring(0, place.length - 1)}ىكى '
        '${parts[0].lemma} يېپىق';
  }
  // "She earns more than her husband" is ئېرىدىن كۆپ پۇل تاپىدۇ.
  if (parts.length > 2 &&
      parts[0].pos == 'verb' &&
      parts[1].lemma == 'كۆپ' &&
      parts.last.lemma.endsWith('ىن')) {
    return _lemmas([...parts.skip(2), parts[1], parts[0]]);
  }
  // "The boy who broke the window ran away" and "the woman who lives next door
  // is a doctor"
  if (parts.length == 4 &&
      parts[0].pos == 'adjective' &&
      _meaning(parts[0]).startsWith('who ') &&
      parts[1].pos == 'noun' &&
      RegExp(r'^the [a-z]+ who ').hasMatch(plain) &&
      (parts[2].lemma.endsWith('نى') ||
          RegExp(r'[دت][اە]$').hasMatch(parts[2].lemma))) {
    return _lemmas([parts[2], parts[0], parts[1], parts[3]]);
  }
  // "Everyone who came was happy" and "everyone who works here is happy"
  if ((parts.length == 3 ||
          (parts.length == 4 &&
              RegExp(r'[دت][اە]$').hasMatch(parts[2].lemma))) &&
      parts[0].pos == 'adjective' &&
      _meaning(parts[0]).startsWith('who ') &&
      parts[1].lemma == 'ھەممە' &&
      RegExp(r'[غقكگ][اە]ن$').hasMatch(parts[0].lemma)) {
    final many = parts[0].lemma.endsWith('ان') ? 'لارنىڭ' : 'لەرنىڭ';
    final where = parts.length == 4 ? '${parts[2].lemma} ' : '';
    return '$where${parts[0].lemma}$many ھەممىسى ${parts.last.lemma}';
  }
  // "When my father came home we ate dinner" is asked the other way round.
  if (RegExp(r'^when (.+ came home),? ((?:i|you|he|she|we|they) .+)$')
          .firstMatch(plain)
      case final home? when parts.last.lemma.endsWith('كەلگەندە')) {
    return _inOrder('${home[2]} when ${home[1]}', parts);
  }
  // "Since it is raining we will stay home"
  final hence = parts.indexWhere((e) => e.lemma == 'شۇڭا');
  if (RegExp(r"^since ((?:i|you|he|she|we|they|it) (?:am|is|are) .+?),? "
              r"((?:i|you|he|she|we|they|let.s|please|stay|go|come|do not|don.t) .+)$")
          .firstMatch(plain)
      case final since? when hence > 0 && hence + 1 < parts.length) {
    String? side(String text, List<Entry> these) =>
        these.length == 1 ? these.single.lemma : inUyghurOrder(text, these);
    final why = side(since[1]!, parts.sublist(0, hence)),
        what = side(since[2]!, parts.sublist(hence + 1));
    return why == null || what == null ? null : '$why، شۇڭا $what';
  }
  // "He studied hard to pass the test"
  if (parts.length > 1 &&
      parts.length < 4 &&
      parts[0].pos == 'verb' &&
      parts[1].pos == 'verb' &&
      parts[1].lemma.endsWith('ش ئۈچۈن') &&
      parts.skip(2).every((e) => e.pos == 'noun')) {
    return _lemmas([...parts.skip(2), parts[1], parts[0]]);
  }
  // "Although he is old he is strong"
  if (parts.length == 3 &&
      parts[0].lemma == 'گەرچە' &&
      parts[1].lemma.endsWith('سىمۇ') &&
      const ['adjective', 'verb'].contains(parts[2].pos)) {
    return 'گەرچە ${parts[1].lemma}، ${parts[2].lemma}';
  }
  // "Every time I see him he is reading"
  if (RegExp('^(?:every time|whenever) (?:i|you|he|she|we|they) [a-z]+'
              '(?: (me|you|him|her|us|them))?(?: home)?,? '
              r'((?:i|you|he|she|we|they) .+)$')
          .firstMatch(plain)
      case final often?
      when parts.length > (often[1] == null ? 1 : 2) &&
          parts[0].lemma.startsWith('ھەر قېتىم ') &&
          (often[1] == null || parts[1].pos == 'pronoun')) {
    final whom = often[1] == null ? '' : '${parts[1].lemma} ';
    final then = parts.sublist(often[1] == null ? 1 : 2);
    final said =
        then.length == 1 ? then.single.lemma : inUyghurOrder(often[2]!, then);
    return said == null ? null : '$whom${parts[0].lemma}، $said';
  }
  // "My favorite food is bread"
  if (parts.length == 3 &&
      RegExp(r'^(?:my|your|his|her|our|their) favou?rite [a-z]+ is ')
          .hasMatch(plain) &&
      parts[0].pos == 'adjective' &&
      parts[1].pos == 'noun') {
    return _lemmas(parts);
  }
  // "I have not eaten since he left"
  if (parts.length > 1 &&
      parts.length < 5 &&
      plain.contains(' since ') &&
      parts[0].pos == 'verb' &&
      parts.last.pos == 'verb' &&
      parts.last.lemma.endsWith(' بېرى')) {
    return _lemmas([
      parts.last,
      ...parts.sublist(1, parts.length - 1),
      parts[0],
    ]);
  }
  // "It seems that he is sick" and "my brother seems sick": sick he seems.
  final seems = parts.indexWhere((part) =>
      part.pos == 'verb' && RegExp('^(كۆرۈن|ئوخشا)').hasMatch(part.lemma));
  if (seems >= 0 &&
      seems < 2 &&
      seems == parts.length - 2 &&
      RegExp(r'^(it|i|you|he|she|we|they|(the|my|your|his|her|our|their) [a-z]+) (seem|look)s? ')
          .hasMatch(plain) &&
      const {'noun', 'adjective'}.contains(parts.last.pos)) {
    return _lemmas([...parts.take(seems), parts.last, parts[seems]]);
  }
  // "I am sure that my mother is here": that she is here, sure.
  if (parts.length > 1 && parts.last.lemma.startsWith('ئېنىق')) {
    if (RegExp(r'^(i am|are you) .*(sure|certain) ').hasMatch(plain)) {
      return _lemmas(parts);
    }
  }
  // "I am afraid that he left": what is so goes first, and how one feels last.
  if (parts.length == 2 &&
      RegExp(r'^i (doubt|am .*(afraid|proud|angry|sorry)) that ')
          .hasMatch(plain) &&
      parts[1].lemma.endsWith('دىن')) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "I am glad that my mother is here" goes the same way.
  if (parts.length > 1 &&
      parts.length < 4 &&
      RegExp(r'^(i|you|he|she|we|they) (know|doubt|understand|(am|is|are|was|were) .+) that ')
          .hasMatch(plain) &&
      RegExp(r'(ئىكەن|ئەمەس)لىك.*(نى|دىن)$').hasMatch(parts.last.lemma)) {
    return [
      ...parts.skip(1).map((part) => part.lemma),
      parts[0].lemma.replaceFirst('مەن بىلىمەن', 'بىلىمەن'),
    ].join(' ');
  }
  // "I am glad that you came"
  if (parts.length == 2 &&
      plain.contains(' that ') &&
      parts[0].pos == 'adjective' &&
      parts[1].pos == 'verb' &&
      RegExp(r'[دت]ىن$').hasMatch(parts[1].lemma)) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "Wherever you go I will go with you"
  if (parts.length > 1 &&
      RegExp('^(?:wherever|whatever|whoever|no matter wh)').hasMatch(plain) &&
      parts[0].pos == 'pronoun' &&
      parts[1].pos == 'verb' &&
      parts[1].lemma.endsWith('مۇ')) {
    final then = parts.sublist(2);
    if (then.isEmpty) return _lemmas(parts);
    final rest = RegExp(
            r'^.*?[a-z]+,? ((?:i|you|he|she|we|they|it|please|do not) .+)$')
        .firstMatch(plain.replaceFirst(
            RegExp(r'^(?:no matter )?[a-z]+ (?:(?:i|you|he|she|we|they) )?'),
            ''));
    final said = then.length == 1
        ? then.single.lemma
        : rest == null
            ? null
            : _inOrder(rest[1]!, then);
    return said == null ? null : '${parts[0].lemma} ${parts[1].lemma}، $said';
  }
  // "Men and women came" is one word for both, and what they did.
  if (parts.length == 2 &&
      parts[0].pos == 'noun' &&
      parts[0].lemma.contains('-') &&
      parts[1].pos == 'verb' &&
      RegExp(r'^((the|my|your|his|her|our|their) )?[a-z]+ and [a-z]+ ')
          .hasMatch(plain)) {
    return _lemmas(parts);
  }
  // "I saw a woman selling bread": what she sells stands before "selling".
  if (parts.length > 3 &&
      parts[0].pos == 'verb' &&
      _meaning(parts[1]).startsWith('who ') &&
      parts[2].pos == 'noun' &&
      RegExp('^(i|you|he|she|we|they) (saw|see|noticed) an? [a-z]+ '
              '((who|that) (is|was) )?[a-z]+ing ')
          .hasMatch(plain)) {
    return [
      for (final part in parts.skip(3)) part.lemma,
      parts[1].lemma,
      parts[2].lemma,
      parts[0].lemma
    ].join(' ');
  }
  // "It is good that he bought a car": that he a car bought, good.
  if (parts.length > 1 &&
      RegExp(r'^it (is|was) .*\b(that|for) ').hasMatch(plain) &&
      parts.last.lemma.split(' ').length < 3 &&
      parts.any((part) => RegExp(r'(گىن|كىن|غىن|قىن|ىش|لىك)(ى|ىڭىز|ىم|ىمىز)$')
          .hasMatch(part.lemma))) {
    final done = parts.indexWhere((part) =>
        RegExp(r'(گىن|كىن|غىن|قىن|ىش|لىك)(ى|ىڭىز|ىم|ىمىز)$')
            .hasMatch(part.lemma));
    return _lemmas([
      ...parts.sublist(0, done),
      ...parts.sublist(done + 1, parts.length - 1),
      parts[done],
      if (done < parts.length - 1) parts.last,
    ]);
  }
  // "He suddenly left" and "then he left": how or when, and what was done.
  if (parts.length == 2 &&
      parts[0].pos == 'adverb' &&
      parts[1].pos == 'verb' &&
      RegExp('^(then )?(i|you|he|she|it|we|they) ([a-z]+ )+[a-z]+\$|^then ')
          .hasMatch(plain) &&
      !plain.contains(' and ')) {
    return _lemmas(parts);
  }
  // "Nobody but him came" and "everyone except him came": who is left out goes first.
  if (parts.length > 2 &&
      parts[1].lemma.endsWith('ىن باشقا') &&
      RegExp(r'^(everyone|everybody|nobody|no one) (but|except) ')
          .hasMatch(plain)) {
    final said = _inOrder(
        text.replaceFirst(
            RegExp('(but|except) ((the|my|your|his|her|our|their) )?[a-z]+ ',
                caseSensitive: false),
            ''),
        [parts[0], ...parts.skip(2)]);
    return said == null ? null : '${parts[1].lemma} $said';
  }
  // "She looks as if she is sick" is كېسەل كۆرۈنىدۇ.
  if (parts.length == 2 &&
      parts[0].pos == 'verb' &&
      RegExp(r' (looks|looked|seems|seemed) as if (he|she|it|they) [a-z]+ [a-z]+$')
          .hasMatch(plain)) {
    return '${parts[1].lemma} ${parts[0].lemma}';
  }
  // "Since he left I have been alone"
  if (parts.length == 2 &&
      plain.startsWith('since ') &&
      parts[0].lemma.endsWith(' بېرى')) {
    return _lemmas(parts);
  }
  // "He let me use his phone"
  if (parts.length == 4 &&
      parts[0].lemma.startsWith('رۇخسەت ') &&
      parts[1].pos == 'pronoun' &&
      parts[2].pos == 'verb' &&
      parts[3].lemma.endsWith('نى')) {
    return _lemmas([parts[3], parts[2], parts[0]]);
  }
  // "I saw a man near the station"
  if (parts.length == 3 &&
      parts[0].pos == 'verb' &&
      parts[1].pos == 'noun' &&
      parts[2].lemma.endsWith(' يېنىدا') &&
      RegExp('^(?:i|you|he|she|we|they) (?:saw|met|found) an? [a-z]+ near ')
          .hasMatch(plain)) {
    return '${parts[2].lemma} بىر ${parts[1].lemma} ${parts[0].lemma}';
  }
  // "The fire is smoking" and "who is that man over there"
  if (parts.length == 3 &&
      (parts[1].lemma == 'ئىس' || parts[0].lemma == 'ئاۋۇ')) {
    return _lemmas(parts);
  }
  // "I prefer reading to watching television"
  if (parts.length == 3 &&
      parts[0].lemma.startsWith('ئەۋزەل ') &&
      parts[2].lemma == 'تېلېۋىزور كۆرۈشتىن') {
    return _lemmas([parts[2], parts[1], parts[0]]);
  }
  // "He is always late for school" is دائىم مەكتەپكە كېچىكىدۇ.
  if (RegExp(' (always|often|usually|sometimes|never) late').hasMatch(plain) &&
      parts.length > 1 &&
      parts.length < 5 &&
      parts.where((part) => part.pos == 'verb').length == 1 &&
      parts.any((part) => part.lemma.startsWith('كېچىك'))) {
    return _lemmas([
      ...parts.where((part) => part.pos != 'verb'),
      ...parts.where((part) => part.pos == 'verb')
    ]);
  }
  // "What is in the box on the table" is ئۈستەلدىكى قۇتىدا نېمە بار.
  if (parts.length == 3 &&
      RegExp('^what is (in|on|under|behind|near) the [a-z]+ '
              '(in|on|under|behind|near) the [a-z]+')
          .hasMatch(plain)) {
    final places = parts
        .where((part) =>
            part.lemma.endsWith('دا') ||
            part.lemma.endsWith('دە') ||
            part.lemma.endsWith('تا') ||
            part.lemma.endsWith('تە'))
        .toList();
    final what = parts.where((part) => part.lemma.startsWith('نېمە')).toList();
    if (places.length == 2 && what.length == 1) {
      final at = places[1].lemma.replaceFirst(RegExp(r'ە$|ا$'), 'ىكى');
      return '$at ${places[0].lemma} نېمە بار';
    }
  }
  // "What is on the table" is ئۈستەلدە نېمە بار.
  if (parts.length > 1 &&
      RegExp('^what is (in|on|under|behind|near) (the|this|that|your|my|his|her) ')
          .hasMatch(plain) &&
      parts.any((part) => part.lemma == 'نېمە') &&
      parts.every((part) => part.pos != 'verb')) {
    return '${_lemmas([
          for (final part in parts)
            if (part.lemma != 'نېمە') part
        ])} نېمە بار';
  }
  // "I know the way to the village" is يېزىغا بارىدىغان يولنى بىلىمەن.
  if (parts.length == 3 &&
      RegExp('^i know the way to ').hasMatch(plain) &&
      parts[1].lemma.endsWith(' بارىدىغان')) {
    return '${parts[1].lemma} يولنى بىلىمەن';
  }
  // "She is the oldest of the three sisters" is ئۈچ ئاچا-سىڭىلنىڭ ئەڭ چوڭى.
  if (RegExp('^(he|she|it) is the [a-z]+est of (?!all)').hasMatch(plain) &&
      parts.length > 1 &&
      parts.length < 4 &&
      parts.last.pos == 'noun' &&
      parts.first.pos == 'adjective') {
    final (best, tags) = (parts.first.lemma, _tagsOf(parts.last));
    final whose = tags == null
        ? null
        : uyghur.decline(parts.last.stem, [...tags, 'genitive']).firstOrNull;
    final one = best == 'ئەڭ كونا' ? 'چوڭ' : best.replaceFirst('ئەڭ ', '');
    final its = uyghur.decline(one, ['his-her-its-their']).firstOrNull;
    if (whose != null && its != null) {
      return [
        if (parts.length == 3) parts[1].lemma,
        whose,
        if (best.startsWith('ئەڭ ')) 'ئەڭ',
        its
      ].join(' ');
    }
  }
  // "It was the best day of my life"
  if (parts.length == 3 &&
      parts[0].lemma.startsWith('ئەڭ ') &&
      parts[1].lemma.endsWith('نىڭ') &&
      RegExp('^(?:it|this|that) (?:was|is) the ').hasMatch(plain)) {
    final was = RegExp('^[a-z]+ was ').hasMatch(plain) ? ' ئىدى' : '';
    return '${parts[1].lemma} ${parts[0].lemma} ${parts[2].lemma}$was';
  }
  // "What is the name of this street"
  if (parts.length == 3 &&
      parts[0].lemma.endsWith('نىڭ') &&
      parts[1].pos == 'noun' &&
      parts[2].lemma == 'نېمە') {
    return _lemmas(parts);
  }
  // "He is the father of that girl"
  if (parts.length == 2 &&
      parts[0].lemma.endsWith('نىڭ') &&
      _meaning(parts[0]).startsWith('of ') &&
      parts[1].pos == 'noun' &&
      RegExp('^(?:he|she|it|this|that) is the ').hasMatch(plain)) {
    return _lemmas(parts);
  }
  // "Who was the girl in the shop" is دۇكاندىكى قىز كىم ئىدى.
  if (RegExp(r'^(who|what) (was|were) (the|that|this|your|his|her|their|my) ')
          .hasMatch(plain) &&
      const {'كىم', 'نېمە'}.contains(parts.first.lemma) &&
      parts.every((part) => part.pos != 'verb')) {
    final now = inUyghurOrder(
        plain.replaceFirst(' was ', ' is ').replaceFirst(' were ', ' are '),
        parts);
    if (now != null) return '$now ئىدى';
  }
  // "Thank you for your help" is ياردىمىڭىز ئۈچۈن رەھمەت.
  if (parts.length == 2 &&
      parts[0].lemma.startsWith('رەھمەت') &&
      parts[1].lemma.endsWith(' ئۈچۈن')) {
    return '${parts[1].lemma} ${parts[0].lemma}';
  }
  // "Sorry, I do not speak Uyghur"
  if (parts.length > 1 &&
      parts[0].lemma == 'كەچۈرۈڭ' &&
      plain.startsWith('sorry')) {
    final said = parts.length == 2
        ? (parts[1].pos == 'verb' ? parts[1].lemma : null)
        : inUyghurOrder(
            plain.replaceFirst(RegExp('^sorry,? '), ''), parts.sublist(1));
    if (said != null) return 'كەچۈرۈڭ، $said';
  }
  // "I am just looking, thank you"
  if (parts.length > 1 &&
      parts.last.lemma.startsWith('رەھمەت') &&
      RegExp(r'[a-z],? (thank you|thanks)( very much)?$').hasMatch(plain)) {
    final before =
        plain.replaceFirst(RegExp(r',? (thank you|thanks)( very much)?$'), '');
    final said = parts.length == 2
        ? parts[0].lemma
        : inUyghurOrder(before, parts.sublist(0, parts.length - 1));
    if (said != null) return '$said، ${parts.last.lemma}';
  }
  // "The baby is sleeping so be quiet" is بوۋاق ئۇخلاۋاتىدۇ، شۇڭا جىم بولۇڭ.
  if (parts.length > 1 &&
      parts.last.lemma.endsWith('ڭ') &&
      RegExp(r'^[^,]+,? so (please )?[a-z]+').hasMatch(plain) &&
      !RegExp(r'\bso (that|much|many)\b').hasMatch(plain)) {
    final then = parts.last, before = parts.sublist(0, parts.length - 1);
    final [first, last] = plain.split(RegExp(',? so (?!.*,? so )'));
    if (last.split(' ').length < 4 &&
        before.last.pos != 'conjunction' &&
        _meaning(then).split(' ').any(last.split(' ').contains)) {
      final said =
          before.length == 1 ? before[0].lemma : inUyghurOrder(first, before);
      if (said != null) return '$said، شۇڭا ${then.lemma}';
    }
  }
  // "I wonder where my keys are" is ئاچقۇچلىرىم قەيەردىكىن.
  if (parts.length == 2 && parts[1].lemma == 'قەيەردىكىن') {
    return _lemmas(parts);
  }
  // "Do you have this in a bigger size" is بۇنىڭ چوڭرىقى بارمۇ.
  if (parts.length == 2 &&
      parts[0].lemma == 'بۇنىڭ' &&
      parts[1].lemma.endsWith(' بارمۇ')) {
    return _lemmas(parts);
  }
  // "My parents are coming to visit us next week": who, when, whom, what for.
  final comes = parts.indexWhere((e) => e.pos == 'verb');
  if (comes >= 0 &&
      comes < 2 &&
      comes + 2 < parts.length &&
      _meaning(parts[comes + 1]).startsWith('to ') &&
      RegExp(r'[غقگك]ىلى$').hasMatch(parts[comes + 1].lemma) &&
      (comes == 0 || parts[0].pos == 'noun' || parts[0].pos == 'name')) {
    final rest = parts.sublist(comes + 2);
    final when = RegExp(
        r'^(((next|this|last) [a-z]+)|today|tomorrow|yesterday|tonight)$');
    final times = [...rest.where((e) => when.hasMatch(_meaning(e)))];
    final whom = [...rest.where((e) => !times.contains(e))];
    if (whom.isNotEmpty &&
        whom.last.lemma.endsWith('نى') &&
        whom.every((e) =>
            const {'noun', 'name', 'pronoun', 'adjective'}.contains(e.pos))) {
      return _lemmas([
        ...parts.take(comes),
        ...times,
        ...whom,
        parts[comes + 1],
        parts[comes]
      ]);
    }
  }
  // "What is this called in English"
  if (parts.length == 2 && parts[0].lemma == 'بۇ نېمە دەپ ئاتىلىدۇ') {
    return 'بۇ ${parts[1].lemma} نېمە دەپ ئاتىلىدۇ';
  }
  // "A hotel near the station" alone
  if (parts.length == 2 &&
      parts.every((part) => part.pos == 'noun') &&
      RegExp(r'^(a|an|the) [a-z]+ (near|behind|next to|in front of) ')
          .hasMatch(plain) &&
      RegExp(r'[دت][اە]$').hasMatch(parts[1].lemma)) {
    final place = parts[1].lemma;
    return '${place.substring(0, place.length - 1)}ىكى ${parts[0].lemma}';
  }
  // "I know that you are busy": the verb goes last.
  if (parts.length == 2 &&
      parts[0].lemma == 'مەن بىلىمەن' &&
      parts[1].pos == 'adjective' &&
      parts[1].lemma.endsWith('نى')) {
    return '${parts[1].lemma} بىلىمەن';
  }
  // "I went to the shop to buy bread" is نان سېتىۋېلىش ئۈچۈن دۇكانغا باردىم.
  final purpose = parts.indexWhere((e) =>
      e.lemma.endsWith(' ئۈچۈن') &&
      e.meanings.first.startsWith('in order to '));
  final going = parts.isNotEmpty && parts[0].pos == 'verb' ? 0 : 1;
  bool isThing(Entry e) => const {'noun', 'name', 'pronoun'}.contains(e.pos);
  if (purpose > going &&
      parts[going].pos == 'verb' &&
      parts.take(going).every(isThing) &&
      parts.sublist(going + 1, purpose).every(isThing) &&
      parts.skip(purpose + 1).every(isThing)) {
    return _lemmas([
      ...parts.take(going),
      ...parts.skip(purpose + 1),
      parts[purpose],
      ...parts.sublist(going + 1, purpose),
      parts[going]
    ]);
  }
  // "Both my brothers are students" goes like "one of my brothers is a student".
  final both = parts.indexWhere((part) => part.lemma == 'ئىككىسى');
  if (both > 0 && plain.startsWith('both ')) {
    return inUyghurOrder(
            text.replaceFirst(
                RegExp('^both (of )?', caseSensitive: false), 'one of '),
            [...parts]..[both] = _as(parts[both], 'بىرى', 'one'))
        ?.replaceFirst('بىرى', 'ئىككىسى');
  }
  // "The man on the left is my uncle".
  if (parts.length > 1 &&
      parts[0].lemma.endsWith(' تەرەپتىكى') &&
      parts[1].pos == 'noun') {
    if (parts.length < 4) return _lemmas(parts);
    final rest = inUyghurOrder(
        plain.replaceFirst(RegExp(' on the (left|right)'), ''),
        parts.sublist(1));
    if (rest != null) return '${parts[0].lemma} $rest';
  }
  // "How much are these apples", and "I would like to have a dog".
  if (parts.length > 1 &&
      (RegExp(r'^how much (is|are|do|does|did) ').hasMatch(plain) &&
              parts.last.lemma == 'قانچە پۇل' ||
          parts.last.lemma.startsWith('بولسا دەيم'))) {
    return _lemmas(parts);
  }
  // "It takes two hours to get there" is ئۇ يەرگە بېرىشقا ئىككى سائەت كېتىدۇ.
  if (RegExp(r'^it (takes|took|will take) ').hasMatch(plain) &&
      parts.length > 2 &&
      RegExp(r'(كېتىدۇ|كەتتى)$').hasMatch(parts[0].lemma) &&
      parts[1].pos == 'numeral' &&
      parts[2].pos == 'verb' &&
      parts.skip(3).every((part) => part.pos != 'verb')) {
    return _lemmas([...parts.skip(3), parts[2], parts[1], parts[0]]);
  }
  // "Close the window, it is cold": the second half begins with the first word that only it has.
  if (RegExp(r'^[^,]+, [^,]+$').hasMatch(plain) &&
      parts.length > 1 &&
      RegExp(r'(ڭ|ڭلار|خەيرلىك كېچە)$').hasMatch(parts[0].lemma)) {
    final [first, then] = plain.split(', ');
    bool isIn(Entry part, String half) =>
        part.meanings.any((meaning) => RegExp('[a-z]{2,}|\\bi\\b')
            .allMatches(meaning.toLowerCase())
            .any((word) => RegExp('\\b${word[0]}\\b').hasMatch(half)));
    final at =
        parts.indexWhere((part) => isIn(part, then) && !isIn(part, first), 1);
    final one = at < 1 ? null : _half(first, parts.sublist(0, at));
    final other = at < 1 ? null : _half(then, parts.sublist(at));
    if (one != null && other != null) return '$one، $other';
  }
  // "It rained so we stayed", and "if you see him, give him the book".
  final joined = parts.indexWhere((part) =>
      part.lemma == 'شۇڭا' && part.meanings.first == 'so' ||
      part.lemma == 'بولمىسا' && part.meanings.first == 'or' ||
      part.lemma == 'ئاندىن' && part.meanings.first == 'then');
  if (joined > 0 && joined < parts.length - 1) {
    final word = parts[joined].meanings.first;
    final at = RegExp(',? (and )?$word ').firstMatch(text.toLowerCase());
    final first = at == null
        ? null
        : _half(text.substring(0, at.start), parts.sublist(0, joined));
    final then = at == null
        ? null
        : _half(text.substring(at.end), parts.sublist(joined + 1));
    if (first != null && then != null)
      return '$first، ${parts[joined].lemma} $then';
  }
  if (RegExp(
          r'^(if|when|after|before|while|until|since|although|even if) (?!(?:do|does|did|is|are|was|were|will|can|should|would) )')
      .hasMatch(text.toLowerCase())) {
    for (final order in RegExp((RegExp(
                        r'^[a-z]+ (?:the|my|your|his|her|our|their) [a-z]+ [a-z]+ (?:i|you|he|she|it|we|they) ')
                    .hasMatch(text.toLowerCase())
                ? ',? '
                : r'(?:, (?=(?:i|you|he|she|it|we|they) )|,? (?!(?:i|you|he|she|it|we|they) ))') +
            r"(i|you|he|she|it|we|they|give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b")
        .allMatches(text.toLowerCase())) {
      final at = parts.indexWhere((part) =>
          (part.pos == 'verb' || part.pos == 'interjection') &&
          part.meanings.any((meaning) =>
              meaning.toLowerCase() == order[1] ||
              meaning.toLowerCase().startsWith('${order[1]} ')));
      if (at < 1) continue;
      final before = parts.sublist(0, at),
          doing = before.where((part) => part.pos == 'verb').toList();
      final then = _half(
          text.substring(order.start).replaceFirst(RegExp('^,? '), ''),
          parts.sublist(at));
      if (then == null || doing.length > 1) continue;
      final if_ = before.where((part) => part.pos == 'conjunction');
      return '${_lemmas([
            ...if_,
            ...before.where(
                (part) => part.pos != 'verb' && part.pos != 'conjunction'),
            ...doing
          ])}، $then';
    }
  }
  // "I am so tired that I can not walk" is said one half after the other.
  final that = RegExp(r' so [a-z]+ that ').firstMatch(text.toLowerCase());
  final so =
      that == null ? -1 : parts.indexWhere((part) => part.lemma.endsWith('كى'));
  if (that != null &&
      so >= 0 &&
      parts.any((part) => part.lemma.startsWith('شۇنچىلىك'))) {
    String? half(String said, List<Entry> of) =>
        of.length == 1 ? of[0].lemma : inUyghurOrder(said, of);
    // The verb comes last, though it is found before "so fast".
    final last =
        parts.indexWhere((part) => part.lemma.startsWith('شۇنچىلىك')) > so
            ? parts.indexWhere((part) => part.lemma.startsWith('شۇنچىلىك')) + 1
            : so;
    final end = last > so && last < parts.length ? last + 1 : so + 1;
    final first = [
      ...parts.take(end).where((part) => part != parts[so]),
      parts[so]
    ];
    final then = half(text.substring(that.end), parts.sublist(end));
    return then == null ? null : '${_lemmas(first)}، $then';
  }
  // "My father and I went to the city" is ئاتام بىلەن مەن شەھەرگە باردۇق.
  final we = RegExp(
          r'^(both )?([a-z]+ )?[a-z]+ and i |^we (both|all) |^(the )?(all|both|most|many|some|none|two|three|four|five) of us ')
      .firstMatch(text.toLowerCase());
  if (we != null &&
      parts.length > 1 &&
      RegExp(r' بىلەن مەن$|^(ئىككى|ئۈچى|تۆتى|بەشى|ھەممى|كۆپچىلىكى|نۇرغۇنلىرى|بەزىلىرى|ھېچقايسى)مىز$')
          .hasMatch(parts[0].lemma)) {
    final rest = parts.sublist(1);
    final then = rest.length == 1
        ? rest[0].lemma
        : inUyghurOrder('we ${text.substring(we.end)}', rest);
    return then == null ? null : '${parts[0].lemma} $then';
  }
  // "He has my book" is كىتابىم ئۇنىڭدا بار, and "how long have you had a dog" قاچاندىن
  // بېرى ئىتىڭىز بار.
  if (parts.length > 1) {
    final asks = parts[0].lemma == 'قاچاندىن بېرى' ? 1 : 0, one = parts[asks];
    final rest = parts.sublist(asks + 1);
    final since =
        rest.isNotEmpty && RegExp(r' (بېرى|تارتىپ)$').hasMatch(rest.last.lemma);
    if (RegExp(r'^(مەندە|سىزدە|ئۇنىڭدا|بىزدە|ئۇلاردا|كىمدە|نېمە) (بار|يوق)')
            .hasMatch(one.lemma) ||
        asks == 1 &&
            parts.length == 2 &&
            RegExp(r'^how long (has|have) .* (been|had) ')
                .hasMatch(text.toLowerCase())) {
      return _lemmas([...rest, if (asks == 1) parts[0], one]);
    }
    // "I will have guests tomorrow", and "I have had a dog for ten years".
    if (parts.length == 2 &&
        RegExp(r' (بار|يوق|بولىدۇ|بولمايدۇ)( ئىدى)?$').hasMatch(one.lemma) &&
        RegExp(r"^(i|you|he|she|we|they)( will| won't| will not|'ll)? (have|has) ")
            .hasMatch(text.toLowerCase()) &&
        (since ||
            rest.length == 1 &&
                RegExp(r'^(today|tonight|tomorrow|next .*|this .*|soon)$')
                    .hasMatch(_meaning(rest[0])))) {
      return _lemmas([rest[0], one]);
    }
  }
  // "He knows I am here" and "tell her I am here"
  if (parts.length > 1 &&
      parts.length < 4 &&
      parts[0].pos == 'verb' &&
      RegExp(r' ئىكەنلىكى[^ ]*نى$').hasMatch(parts.last.lemma) &&
      (parts.length == 2 || parts[1].pos == 'pronoun')) {
    return _lemmas([...parts.sublist(1), parts[0]]);
  }
  // "How long does it take to learn Uyghur" is ئۇيغۇرچە ئۆگەنگىلى قانچە ئۇزۇن كېتىدۇ.
  if (parts.length > 2 &&
      parts.length < 6 &&
      parts[0].lemma == 'قانچە ئۇزۇن' &&
      parts[1].lemma == 'كېتىدۇ' &&
      parts[2].pos == 'verb' &&
      parts.skip(3).every((e) => e.pos != 'verb')) {
    return _lemmas([...parts.sublist(3), parts[2], parts[0], parts[1]]);
  }
  // "I missed the bus"
  if (parts.length == 2 &&
      parts[0].lemma.startsWith('ئۈلگۈرەلمەي ') &&
      parts[1].pos == 'noun') {
    return _lemmas([parts[1], parts[0]]);
  }
  // "Here is your book", and "it fits me"
  if (parts.length > 1 &&
      parts[0].lemma == 'مانا' &&
      text.toLowerCase().startsWith('here ') &&
      parts.skip(1).every((e) => const {
            'noun',
            'numeral',
            'determiner',
            'adjective'
          }.contains(e.pos))) {
    return _lemmas(parts);
  }
  if (parts.length == 2 &&
      parts[0].lemma.startsWith('ماس ') &&
      parts[1].pos == 'pronoun') {
    return _lemmas([parts[1], parts[0]]);
  }
  // "Give me two tickets to Kashgar"
  final ticket = parts.indexWhere((e) => e.lemma.endsWith('بېلەت'));
  if (ticket > 0 &&
      ticket + 2 == parts.length &&
      parts[0].pos == 'verb' &&
      RegExp(' (tickets? to |tickets? .* please)').hasMatch(' $plain')) {
    return _lemmas([
      ...parts.sublist(1, ticket),
      parts[ticket + 1],
      parts[ticket],
      parts[0]
    ]);
  }
  // "I came as soon as I could": how goes right before the verb.
  if (parts.length > 1 &&
      parts.first.pos == 'verb' &&
      parts.last.lemma.startsWith('ئىمكانقەدەر ')) {
    final rest = parts.sublist(0, parts.length - 1);
    final verb = rest.removeAt(0);
    return _lemmas([...rest, parts.last, verb]);
  }
  // "I saw someone who knows you" and "the woman who lives with me": the last
  // word belongs to what the person does.
  final who = parts.indexWhere((part) =>
      part.pos == 'adjective' && part.meanings.first.startsWith('who '));
  if (who >= 0 &&
      who == parts.length - 3 &&
      (who == 0 || (who == 1 && parts[0].pos == 'verb')) &&
      const ['noun', 'pronoun'].contains(parts[who + 1].pos) &&
      parts.last.pos == 'pronoun') {
    return _lemmas(
        [parts.last, parts[who], parts[who + 1], if (who == 1) parts[0]]);
  }
  // "I know the man you know"
  if (parts.length == 3 &&
      parts[0].pos == 'verb' &&
      parts[0].meanings.first.contains('know') &&
      parts[1].pos == 'adjective' &&
      parts[2].lemma.endsWith('نى')) {
    return _lemmas([parts[1], parts[2], parts[0]]);
  }
  // "She helped me cook" and "help me find my key"
  if (parts.length > 1 && parts.first.lemma.startsWith('ياردەم ')) {
    final goal = parts.indexWhere((part) =>
        part.pos == 'verb' &&
        part.meanings.first.startsWith('to ') &&
        RegExp(r'(غا|گە|قا|كە)$').hasMatch(part.lemma));
    if (goal == 1 || (goal == 2 && parts[1].pos == 'pronoun')) {
      return _lemmas([
        ...parts.sublist(1, goal),
        ...parts.skip(goal + 1),
        parts[goal],
        parts[0]
      ]);
    }
  }
  // "He is used to working at night"
  if (parts.length > 2 &&
      RegExp('^كۆن').hasMatch(parts[0].lemma) &&
      parts[1].pos == 'verb') {
    return _lemmas([...parts.skip(2), parts[1], parts[0]]);
  }
  // "I know everyone here", "everyone here knows me"
  final everyone = parts.indexWhere(
      (part) => RegExp('^(بۇ|ئۇ) يەردىكى ھەممە ').hasMatch(part.lemma));
  if (parts.length < 4 && parts.length > 1) {
    if (everyone == 0) {
      return _lemmas([parts[0], ...parts.skip(2), parts[1]]);
    }
    if (everyone == 1 && parts.length == 2 && parts[0].pos == 'verb') {
      return _lemmas([parts[1], parts[0]]);
    }
  }
  // "From Monday to Friday"
  if (parts.length == 2 &&
      parts[0].meanings.first.startsWith('from ') &&
      RegExp('^(to|until) ').hasMatch(parts[1].meanings.first) &&
      const ['noun', 'name', 'adverb'].contains(parts[1].pos)) {
    return _lemmas(parts);
  }
  // "My father let me drive the car"
  final whose = parts.indexWhere(
      (part) => part.pos == 'pronoun' && part.lemma.endsWith('نىڭ'));
  if (whose > 0 &&
      whose < 3 &&
      parts[whose - 1].lemma.startsWith('رۇخسەت ') &&
      whose + 1 < parts.length &&
      parts[whose + 1].pos == 'verb') {
    return _lemmas([
      ...parts.take(whose - 1),
      parts[whose],
      ...parts.skip(whose + 2),
      parts[whose + 1],
      parts[whose - 1]
    ]);
  }
  // "Thank you for helping me"
  if (parts.length > 1 &&
      parts.length < 4 &&
      parts[0].lemma == 'رەھمەت سىزگە' &&
      parts[1].pos == 'verb' &&
      parts[1].lemma.endsWith(' ئۈچۈن')) {
    return _lemmas([...parts.skip(2), parts[1], parts[0]]);
  }
  // "Are two men coming"
  if (parts.length == 2 &&
      parts[0].pos == 'numeral' &&
      parts[1].pos == 'verb' &&
      !parts[1].meanings.first.startsWith('to ')) {
    return _lemmas(parts);
  }
  // "My name is Alim"
  if (parts.length == 2 &&
      parts[0].lemma == 'مېنىڭ ئىسمىم' &&
      parts[1].pos == 'name') {
    return _lemmas(parts);
  }
  // "What time is breakfast" is ناشتا سائەت قانچىدە.
  if (parts.length == 2 &&
      parts[0].lemma == 'سائەت قانچىدە' &&
      parts[1].pos == 'noun') {
    return _lemmas([parts[1], parts[0]]);
  }
  // "Can you take a photo of us"
  if (parts.length == 2 &&
      parts[0].lemma.startsWith('سۈرەتكە ') &&
      parts[1].lemma.endsWith('نى')) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "Two tickets to Kashgar"
  if (parts.length == 2 &&
      parts[0].lemma.endsWith('بېلەت') &&
      RegExp(r'^[a-z0-9]+ tickets? to ').hasMatch(text.toLowerCase())) {
    return _lemmas([parts[1], parts[0]]);
  }
  // "Tell me the truth"
  if (parts.length == 2 &&
      parts[0].lemma.startsWith('راست') &&
      parts[0].pos == 'verb' &&
      parts[1].pos == 'pronoun') {
    return _lemmas([parts[1], parts[0]]);
  }
  // "I have neither money nor time" is نە پۇلۇم، نە ۋاقتىم يوق, and "he neither eats nor
  // drinks" يېمەيدۇ، ئىچمەيدۇ.
  if (parts.length == 2 &&
      (parts.every((e) => e.lemma.startsWith('نە ')) ||
          parts.every(
                  (e) => e.pos == 'verb' && _starts.hasMatch(_meaning(e))) &&
              RegExp(' (or|nor) ').hasMatch(text.toLowerCase()))) {
    return '${parts[0].lemma}، ${parts[1].lemma}';
  }
  // "Neither you nor I know" is نە سىز، نە مەن بىلمەيمىز.
  if (parts.length == 4 &&
      text.toLowerCase().startsWith('neither ') &&
      parts[0].lemma == 'نە' &&
      parts[1].pos == 'pronoun' &&
      parts[2].pos == 'pronoun') {
    return 'نە ${parts[1].lemma}، نە ${parts[2].lemma} ${parts[3].lemma}';
  }
  // "It is used to cut bread" is نان كېسىش ئۈچۈن ئىشلىتىلىدۇ.
  final aim = parts.indexWhere((e) =>
      e.lemma.endsWith(' ئۈچۈن') && _meaning(e).startsWith('in order to '));
  if (aim > 0 && parts.length <= aim + 3) {
    final does = parts[aim - 1], things = parts.sublist(aim + 1);
    final before = parts.sublist(0, aim - 1);
    if (does.pos == 'verb' &&
        things.every((e) => const {'noun', 'adjective'}.contains(e.pos)) &&
        before.every(
            (e) => const {'noun', 'determiner', 'pronoun'}.contains(e.pos))) {
      return _lemmas([...before, ...things, parts[aim], does]);
    }
  }
  // "He is the only one who came"
  if (parts.length == 3 &&
      parts[0].lemma == 'بىردىنبىر' &&
      _participle.hasMatch(parts[1].lemma) &&
      parts[2].pos == 'noun' &&
      RegExp(r'^(he|she|it|this|that) is the only ')
          .hasMatch(text.toLowerCase())) {
    return 'ئۇ ${_lemmas([parts[1], parts[0], parts[2]])}';
  }
  // "Close the door because it is cold", "let me know if you need help"
  final why =
      parts.indexWhere((e) => const {'چۈنكى', 'ئەگەر'}.contains(e.lemma));
  if (why > 0 &&
      parts.length == why + 2 &&
      RegExp(r'^(please )?(let me know|[a-z]+ (the|a|my|your|me|home|it|here|[a-z]+) ([a-z]+ )?)(because|if) ')
          .hasMatch('${text.toLowerCase()} ') &&
      RegExp(r'ڭ$').hasMatch(parts[0].lemma) &&
      !_infinitive.hasMatch(parts.last.lemma) &&
      !_starts.hasMatch(_meaning(parts[0]))) {
    final does = why == 1
        ? parts[0].lemma
        : _lemmas([...parts.sublist(1, why), parts[0]]);
    final clause = parts.last.lemma;
    if (parts[why].lemma == 'چۈنكى') return '$does، چۈنكى $clause';
    if (RegExp(r'سا(م|ڭ|ڭىز|ق)?$|سە(م|ڭ|ڭىز|ك)?$').hasMatch(clause)) {
      return 'ئەگەر $clause، $does';
    }
  }
  if (_order(text.toLowerCase(), parts) case final told?) return told;
  // "The difference between a cat and a dog" is مۈشۈك بىلەن ئىتنىڭ پەرقى.
  final differ = parts.indexWhere((e) => e.lemma == 'پەرقى');
  if (differ > 1 &&
      differ == parts.length - 1 &&
      RegExp(r'^(what is )?the difference between ')
          .hasMatch(text.toLowerCase())) {
    final asks = parts[0].lemma == 'نېمە';
    return [
      _lemmas(parts.sublist(asks ? 1 : 0)),
      if (asks) parts[0].lemma,
    ].join(' ');
  }
  // "It depends on the price" is باھاغا باغلىق.
  final tiedTo = parts.indexWhere((e) => e.lemma == 'باغلىق');
  if (tiedTo >= 0 &&
      parts.length > 1 &&
      parts.length < 5 &&
      RegExp(r'^([a-z]+ ){1,3}depend(s|ed) on ').hasMatch(text.toLowerCase()) &&
      parts.every((e) => e.pos != 'verb')) {
    return _lemmas([...parts]
      ..removeAt(tiedTo)
      ..add(parts[tiedTo]));
  }
  // "The biggest city in the world" is دۇنيادىكى ئەڭ چوڭ شەھەر.
  final n = parts.length;
  if ((n == 3 || n == 4) &&
      RegExp(r'^((this|that) is )?the ([a-z]+est|worst|most [a-z]+) [a-z]+ (in|on) [a-z ]+$')
          .hasMatch(text.toLowerCase()) &&
      parts[n - 3].lemma.startsWith('ئەڭ ') &&
      parts[n - 2].pos == 'noun' &&
      parts[n - 1].pos == 'noun' &&
      RegExp(r'[دت][اە]$').hasMatch(parts[n - 1].lemma)) {
    final place = parts[n - 1].lemma;
    return [
      if (n == 4) parts[0].lemma,
      '${place.substring(0, place.length - 1)}ىكى',
      parts[n - 3].lemma,
      parts[n - 2].lemma
    ].join(' ');
  }
  // "He is not only rich but also kind" is باي بولۇپلا قالماستىن، بەلكى مېھرىبان.
  final also = parts.indexWhere((e) => e.lemma == 'بەلكى');
  if (also > 0 &&
      parts[also - 1].lemma.endsWith(' بولۇپلا قالماستىن') &&
      also + 1 < parts.length &&
      !parts.any((e) => e.pos == 'verb')) {
    return '${_lemmas(parts.sublist(0, also))}، ${_lemmas(parts.sublist(also))}';
  }
  // "The more I read the more I learn" is قانچە ئوقۇسام، شۇنچە ئۆگىنىمەن.
  final soMuch = parts.indexWhere((e) => e.lemma == 'شۇنچە');
  if (soMuch > 1 &&
      soMuch + 1 < parts.length &&
      parts[0].lemma == 'قانچە' &&
      parts.where((e) => e.pos == 'verb').length == 2) {
    String verbLast(List<Entry> half) => _lemmas([
          ...half.where((e) => e.pos != 'verb'),
          ...half.where((e) => e.pos == 'verb')
        ]);
    return '${verbLast(parts.sublist(0, soMuch))}، ${verbLast(parts.sublist(soMuch))}';
  }
  final answers = _described(plain, parts);
  if (answers.length < 2 || answers.length > 10) return null;
  final low = plain;
  // "He is a doctor and works here"
  if (RegExp(
          r'^(he|she|it|(my|your|his|her|our|their) [a-z]+) is .* and [a-z]+s\b')
      .hasMatch(low)) {
    final verb = answers.indexWhere((e) => e.pos == 'verb');
    if (verb < 1 ||
        !_starts.hasMatch(_meaning(answers[verb])) ||
        !RegExp(r'^([a-z]+ )?[a-z]+ is ((a|an|the) )?[a-z]+ and [a-z]+s\b')
            .hasMatch(low)) {
      return null;
    }
    final then = _sentence('', answers.sublist(verb));
    return then == null ? null : '${_lemmas(answers.sublist(0, verb))}، $then';
  }
  // "The reason he left", "something I don't know" and "the man standing there" have
  // clauses that no answer has whole.
  if (_thingSaid(low, answers) case final said?) return said;
  final isWhole = answers.any((e) => _meaning(e).startsWith('that '));
  // "I know the man in the shop" has all its parts, but "I know the man you know" may not.
  final isKnown = (answers.first.lemma == 'تونۇيمەن' ||
          // "I know the teacher's name"
          answers.length == 3 &&
              answers.first.lemma == 'بىلىمەن' &&
              answers[1].lemma.endsWith('نىڭ') &&
              answers[2].lemma.endsWith('نى')) &&
      answers.skip(1).every((e) => const {'noun', 'name'}.contains(e.pos));
  if (_unsure.hasMatch(low) && !isKnown && !(isWhole && low.contains('thing ')))
    return null;
  // "Is the museum open today" and "I have been ill for three days" begin with the time.
  if (answers.length == 3 &&
      RegExp(r'^(is|are) .* (today|now|tomorrow|tonight)\??$').hasMatch(low) &&
      answers[0].pos == 'noun' &&
      answers[1].pos == 'adjective' &&
      answers[1].lemma.endsWith('مۇ')) {
    return _lemmas([answers[2], answers[0], answers[1]]);
  }
  if (answers.length == 2 &&
      answers[0].pos == 'adjective' &&
      answers[1].lemma.endsWith(' بېرى')) {
    return _lemmas([answers[1], answers[0]]);
  }
  // "I have a cat and a dog" is مۈشۈكۈم ۋە ئىتىم بار.
  if (answers.length == 2 &&
      RegExp(r'^[a-z]+ (have|has) [a-z ]+ and [a-z ]+[.!]?$').hasMatch(low) &&
      answers.every((e) => e.lemma.endsWith(' بار'))) {
    final one = answers.first.lemma;
    return '${one.substring(0, one.length - 4)} ۋە ${answers.last.lemma}';
  }
  if (_twoParts(low, answers) case final said?) return said;
  if (_paired(low, answers) case final said?) return said;
  // "I think this is a good book" has "this" in no answer.
  final pointed = RegExp(r' think (?:that )?(this|that) is ').firstMatch(low);
  if (pointed != null && answers.last.lemma.endsWith(' دەپ')) {
    final said = _sentence(low, answers);
    return said == null ? null : '${pointed[1] == 'this' ? 'بۇ' : 'ئۇ'} $said';
  }
  // "The king had three sons" is پادىشاھنىڭ ئۈچ ئوغلى بار ئىدى.
  if (answers.length == 2 &&
      answers.first.lemma.endsWith('نىڭ') &&
      RegExp(r' (بار|يوق)( ئىدى)?$').hasMatch(answers.last.lemma) &&
      _meaning(answers.last).startsWith(RegExp('ha[sd] '))) {
    return _lemmas(answers);
  }
  // "I don't feel well today"
  if (answers.length == 2 &&
      answers.first.lemma == 'مىجەزىم يوق' &&
      RegExp(r' well (today|now|this [a-z]+)[.!]?$').hasMatch(low)) {
    return _lemmas([answers[1], answers[0]]);
  }
  // "What happened yesterday" is تۈنۈگۈن نېمە بولدى.
  if (answers.length == 2 &&
      answers.first.lemma == 'نېمە بولدى' &&
      low.startsWith('what happened ')) {
    return _lemmas([answers[1], answers[0]]);
  }
  // "I wish I had more time" is كاشكى with what an "if" would say.
  if (answers.length > 1 && answers.first.lemma == 'كاشكى') {
    final own = answers.length == 2
        ? answers.last.lemma
        : _sentence('', answers.sublist(1));
    return own == null ? null : 'كاشكى $own';
  }
  // "The red one is mine"
  if (answers.length == 2 &&
      RegExp(r' (is|are) (mine|yours|hers|ours|theirs)[.!]?$').hasMatch(low) &&
      answers.last.lemma.endsWith('ڭكى')) {
    return _lemmas(answers);
  }
  if (_actions(low, answers) case final said?) return said;
  // "Bread and cheese" may have lost its "and".
  for (final (word, joined) in [(r'\band\b', 'ۋە'), (r'\bor\b', 'ياكى')]) {
    if (RegExp(word).allMatches(low).length !=
        answers.where((e) => e.lemma == joined).length) {
      return null;
    }
  }
  // "You are tired, aren't you?"
  if (answers.last.lemma == 'شۇنداقمۇ') {
    final said = _sentence(low, answers.sublist(0, answers.length - 1));
    return said == null ? null : '$said، شۇنداقمۇ';
  }
  final first = answers.first;
  // "Because I was sick I stayed at home" and "if I had money I would travel": the
  // first part is one answer when the next has a subject of its own.
  if (answers.length > 2 &&
      const ['چۈنكى', 'ئەگەر', 'گەرچە'].contains(first.lemma) &&
      _starts.hasMatch(_meaning(answers[2]))) {
    final then = _sentence('', answers.sublist(2));
    if (then == null) return null;
    return first.lemma == 'چۈنكى'
        ? '$then، چۈنكى ${answers[1].lemma}'
        : '${first.lemma} ${answers[1].lemma}، $then';
  }
  // "If you come tomorrow I will help you": the first part ends where the next
  // subject starts.
  if (first.lemma == 'ئەگەر') {
    final next = answers.indexWhere((e) => _starts.hasMatch(_meaning(e)), 2);
    if (next > 2 &&
        (answers[1].pos == 'verb' || answers[1].lemma.endsWith(' بولسا'))) {
      final said = answers[1];
      final own = _sentence('', [
        _as(said, said.lemma, _meaning(said).replaceFirst(RegExp('^if '), '')),
        ...answers.sublist(2, next)
      ]);
      final then = _sentence('', answers.sublist(next));
      return own == null || then == null ? null : 'ئەگەر $own، $then';
    }
  }
  // The words before the second part of the sentence.
  final head = low
      .split(RegExp(
          r' (because|but|if|even if|when|while|until|before|after|without|as soon as) '))
      .first;
  final joint = answers.indexWhere((e) => _between.contains(e.lemma));
  if (joint > 0) {
    final before = _sentence(head, answers.sublist(0, joint));
    final after = _sentence('', answers.sublist(joint + 1));
    return before == null || after == null
        ? null
        : '$before، ${answers[joint].lemma} $after';
  }
  // "I will go if you come"
  final condition = answers.indexWhere((e) => e.lemma == 'ئەگەر');
  if (condition > 0) {
    final main = _sentence(head, answers.sublist(0, condition));
    final own = _lemmas(answers.sublist(condition + 1));
    return main == null || condition + 2 != answers.length
        ? null
        : 'ئەگەر $own، $main';
  }
  // "When he came I was asleep", and "I was asleep when he came".
  final clause = answers.indexWhere((e) => _clause.hasMatch(_meaning(e)));
  if (clause == 0) {
    final then = _starts.hasMatch(_meaning(answers[1]))
        ? _sentence('', answers.sublist(1))
        : null;
    return then == null ? null : '${first.lemma}، $then';
  }
  if (clause > 0) {
    final main = _sentence(head, answers.sublist(0, clause));
    if (main == null) return null;
    final own = answers.sublist(clause + 1);
    return '${own.isEmpty ? answers[clause].lemma : _within(answers[clause].lemma, _lemmas(own))}، $main';
  }
  return _sentence(low, answers);
}

/// "The people I know" and "the first person I met": a thing with a clause of its own,
/// which comes first: مەن بىلىدىغان كىشىلەر.
String? _thingSaid(String text, List<Entry> answers) {
  final last = answers.last;
  // "The reason he left" is ئۇنىڭ كەتكەنلىكىنىڭ سەۋەبى.
  final why =
      RegExp(r"^the reason (?:why |that )?(i|you|he|she|we|they) [a-z']+$")
          .firstMatch(text);
  if (why != null &&
      answers.first.lemma == 'سەۋەب' &&
      last.pos == 'verb' &&
      last.lemma.contains(RegExp('[دت][ىۇ]'))) {
    final (who, owner) = switch (why[1]) {
      'i' => ('مېنىڭ', 'my'),
      'you' => ('سىزنىڭ', 'your-polite'),
      'we' => ('بىزنىڭ', 'our'),
      'they' => ('ئۇلارنىڭ', 'his-her-its-their'),
      _ => ('ئۇنىڭ', 'his-her-its-their'),
    };
    final done = uyghur.conjugate(last.stem, [
      'participle',
      'past',
      'having-or-being',
      owner,
      'genitive'
    ]).firstOrNull;
    return done == null ? null : '$who $done سەۋەبى';
  }
  if (!RegExp('^(the|all|everything|something|anything) ').hasMatch(text) ||
      !const ['noun', 'pronoun'].contains(last.pos) ||
      answers.length > 4) {
    return null;
  }
  final clause = answers.lastIndexWhere((e) =>
      e.pos == 'adjective' &&
      e.lemma != e.stem &&
      (answers.first.pos == 'noun' ||
          RegExp(r'^(that|where|who) |^(I|you|he|she|it|we|they) ')
              .hasMatch(_meaning(e))) &&
      _participle.hasMatch(e.lemma));
  if (clause != answers.length - 2) return null;
  // "The food my mother cooks" has its subject in front.
  final before = answers.sublist(0, clause);
  if (before.length == 1 &&
      before.single.pos == 'noun' &&
      _meaning(before.single).startsWith(RegExp('(my|your|his|her|our) '))) {
    return _lemmas(answers);
  }
  if (before.any((e) => e.pos != 'adjective')) return null;
  return _lemmas([answers[clause], ...before, last]);
}

/// "When I came the door opened" and "I came and the door opened": the second part has
/// a thing of its own that does something.
String? _twoParts(String text, List<Entry> answers) {
  final from = answers.length - 2;
  if (from < 1) return null;
  final [thing, does] = answers.sublist(from);
  final before = answers.sublist(0, from), last = before.last;
  if (thing.pos != 'noun' ||
      !const ['verb', 'adjective'].contains(does.pos) ||
      _starts.hasMatch(_meaning(does)) ||
      _meaning(does).startsWith('to ')) {
    return null;
  }
  final then = '${thing.lemma} ${does.lemma}';
  if (before.first.lemma == 'ئەگەر') {
    return before.length > 1 &&
            before.length < 4 &&
            _meaning(last).startsWith('if ')
        ? '${_lemmas(before)}، $then'
        : null;
  }
  if (RegExp('^(when|while) ').hasMatch(text)) {
    return before.length < 3 &&
            _meaning(last).startsWith(RegExp('(when|while) '))
        ? '${_lemmas(before)}، $then'
        : null;
  }
  // "She cried when the dog died" is ئىت ئۆلگەندە، يىغلىدى.
  final inner = RegExp(
          r'^(.*) (when|while|before|after|until|if) (the|my|your|his|her|our|their) [a-z]+ ')
      .firstMatch(text);
  if (inner != null &&
      (_meaning(does).startsWith('${inner[2]} ') ||
          last.lemma == 'ئەگەر' && does.lemma.endsWith(' بولسا'))) {
    final isIf = last.lemma == 'ئەگەر';
    final main = isIf ? before.sublist(0, before.length - 1) : before;
    final said = main.isEmpty ? null : _sentence(inner[1]!, main);
    return said == null ? null : '${isIf ? 'ئەگەر ' : ''}$then، $said';
  }
  final joined = RegExp(r'^(.*) and (the|my|your|his|her|our|their) [a-z]+ ')
      .firstMatch(text);
  if (joined == null || last.pos != 'verb' || does.pos != 'verb') return null;
  final first = _sentence(joined[1]!, before);
  return first == null ? null : '$first، $then';
}

/// Sentences with two things that belong together, or with a word order of their own:
/// "both my brother and my sister came", "neither he nor I" and "how much is the bread".
String? _paired(String text, List<Entry> answers) {
  final words = [for (final one in answers) one.lemma];
  // "My brother and my sister, both of them, came."
  if (words.length == 5 &&
      words[0] == 'ئىككىلىسى' &&
      words[2] == 'ۋە' &&
      text.startsWith('both ')) {
    return [...words.sublist(1, 4), words[0], words[4]].join(' ');
  }
  // "My father is a doctor and my mother is a teacher"
  if (words.length == 5 &&
      words[2] == 'ۋە' &&
      answers[0].pos == 'noun' &&
      answers[3].pos == 'noun' &&
      [answers[1], answers[4]]
          .every((one) => _meaning(one).startsWith(RegExp('(is|are) ')))) {
    return '${words[0]} ${words[1]}، ${words[3]} ${words[4]}';
  }
  // نە ئاكام نە ئاچام كەلمىدى
  if (words.length == 4 && text.contains(' nor ')) {
    if (words[0] == 'نە' && text.startsWith('neither ')) {
      return 'نە ${words[1]} نە ${words[2]} ${words[3]}';
    }
    if (words[1] == 'نە' && _starts.hasMatch(_meaning(answers[0]))) {
      return 'نە ${words[2]} نە ${words[3]} ${words[0]}';
    }
  }
  // "Either you or I will go" is يا سىز ياكى مەن كېتىمەن.
  if (words.length > 3 &&
      words.length < 6 &&
      words[0] == 'يا' &&
      words[2] == 'ياكى' &&
      answers.last.pos == 'verb' &&
      text.startsWith('either ')) {
    if (words.length == 5 && answers[3].pos == 'noun') return words.join(' ');
    if (words.length == 4 && _meaning(answers.last).startsWith('I ')) {
      return [...words.sublist(0, 3), 'مەن', words[3]].join(' ');
    }
  }
  // "I want either tea or coffee"
  if (words.length == 5 &&
      words[1] == 'يا' &&
      words[3] == 'ياكى' &&
      answers[4].pos == 'noun' &&
      _starts.hasMatch(_meaning(answers[0]))) {
    return [...words.sublist(1), words[0]].join(' ');
  }
  // "I like tea and my brother likes coffee" is two sentences.
  final second =
      RegExp(r'^(.+) and ((?:my|your|his|her|our|their) [a-z]+) [a-z]+(s|ed) ')
          .firstMatch(text);
  if (second != null) {
    final from = answers.indexWhere((one) => _meaning(one) == second[2]);
    if (from > 1 &&
        from + 3 == words.length &&
        answers[from + 1].pos == 'verb') {
      final one = _sentence(second[1]!, answers.sublist(0, from));
      final [who, does, what] = answers.sublist(from);
      return one == null || what.pos != 'noun'
          ? null
          : '$one، ${who.lemma} ${what.lemma} ${does.lemma}';
    }
  }
  // "I hope to see you again" is سىزنى يەنە كۆرۈشنى ئۈمىد قىلىمەن.
  if (words.length > 2 &&
      _meaning(answers[0]) == 'I hope' &&
      answers[1].pos == 'verb' &&
      words[1].endsWith('شنى') &&
      answers.skip(2).every((one) => one.pos != 'verb')) {
    return [...words.sublist(2), words[1], words[0]].join(' ');
  }
  // "He has never eaten meat" is گۆش يەپ باقمىغان.
  if (words.length == 2 &&
      _meaning(answers[0]).contains(' never ') &&
      words[0].endsWith(' باقمىغان') &&
      const ['noun', 'name'].contains(answers[1].pos)) {
    return '${words[1]} ${words[0]}';
  }
  // "Congratulations on your new job"
  if (words.length > 1 &&
      words[0] == 'مۇبارەك بولسۇن' &&
      RegExp(r'[غقگك][اە]$').hasMatch(words.last)) {
    return [...words.sublist(1), words[0]].join(' ');
  }
  // "This house is ours"
  if (words.length == 3 &&
      RegExp(r'^(this|that) [a-z]+ is (mine|yours|his|hers|ours|theirs)[.!]?$')
          .hasMatch(text)) {
    return words.join(' ');
  }
  // "I think I am hungry" is قورسىقىم ئاچتى دەپ ئويلايمەن.
  if (words.length == 2 &&
      _meaning(answers[0]) == 'I think' &&
      answers[1].pos == 'interjection' &&
      _meaning(answers[1]).startsWith('I ')) {
    return '${words[1]} دەپ ${words[0]}';
  }
  // "How was the film", "how much is a kilo of apples"
  if (words.length == 2 &&
      words[0] == 'قانداق' &&
      answers[1].pos == 'noun' &&
      RegExp(r'^how (is|are|was|were) ').hasMatch(text)) {
    return '${words[1]} قانداق${RegExp('^how w').hasMatch(text) ? ' ئىدى' : ''}';
  }
  if (words.length > 1 &&
      words.length < 4 &&
      words[0] == 'قانچىلىك' &&
      answers[1].pos == 'numeral' &&
      RegExp('^how much (is|are) ').hasMatch(text)) {
    return [...words.sublist(1), 'قانچە پۇل'].join(' ');
  }
  // "Between the house and the road" is ئۆي بىلەن يولنىڭ ئارىسىدا.
  final at = words.indexOf('ئارىسىدا');
  if (at == 1 && words.length == 4 && text.contains(' between ')) {
    final [first, last] = answers.sublist(2);
    final tags = _tagsOf(last);
    final whose = tags == null
        ? null
        : uyghur.decline(last.stem, [...tags, 'genitive']).firstOrNull;
    if (whose == null || first.pos != 'noun' || last.pos != 'noun') return null;
    final place = '${first.lemma} بىلەن $whose ئارىسىدا';
    if (answers[0].pos == 'verb' || words[0].endsWith(' بار')) {
      return '$place ${words[0]}';
    }
    return RegExp(r'^(the|my|your|his|her|our|their) [a-z ]+ (is|are) between ')
            .hasMatch(text)
        ? '${words[0]} $place'
        : null;
  }
  if (words.length != 2) return null;
  // "How much do the apples cost" is ئالمىلار قانچە پۇل.
  if (words[1] == 'قانچە پۇل' && answers[0].pos == 'noun') {
    return words.join(' ');
  }
  // "Next week I will be in Kashgar"
  if (RegExp('^((next|this|last) (week|month|year)|today|tomorrow|tonight|yesterday) $_person ')
          .hasMatch(text) &&
      _starts.hasMatch(_meaning(answers[1])) &&
      RegExp(' (بول|ئىدى)').hasMatch(words[1])) {
    return words.join(' ');
  }
  return null;
}

/// How an entry's word was built: ئاتىسى is ئاتا with an owner.
List<String>? _tagsOf(Entry entry) => entry.lemma == entry.stem
    ? const []
    : uyghur
        .analyze(entry.lemma)
        .where((reading) => reading.entry.stem == entry.stem)
        .firstOrNull
        ?.tags;

/// The [parts] as they come in the Uyghur [sentence], so that it can be read along with
/// them. One that is written otherwise there stays after the part before it.
List<Entry> inOrderOf(String sentence, List<Entry> parts) {
  final said = ' ${sentence.replaceAll(RegExp('[،.؟!]'), '')} ';
  final places = <int>[];
  for (final part in parts) {
    var place = said.indexOf(' ${part.lemma} ');
    // "The road" is يولنىڭ after "between".
    if (place < 0) place = said.indexOf(' ${part.lemma}');
    places.add(place >= 0 ? place : places.lastOrNull ?? -1);
  }
  final order = [for (var i = 0; i < parts.length; i++) i]..sort((a, b) {
      final by = places[a].compareTo(places[b]);
      return by != 0 ? by : a.compareTo(b);
    });
  return [for (final i in order) parts[i]];
}

/// The [entry] with only the meanings that the English [text] has words of: "you" is not
/// also "without". With none of them, or all, it stays as it is.
Entry meantBy(String text, Entry entry) {
  Set<String> wordsOf(String text) => {
        for (final word in text.toLowerCase().split(RegExp('[^a-z]+')))
          if (word.isNotEmpty &&
              !const {'a', 'an', 'the', 'to', 'of', 'be', 'as'}.contains(word))
            word,
      };
  final typed = wordsOf(text);
  final meant = [
    for (final meaning in entry.meanings)
      if (wordsOf(meaning).any((word) => typed.any(
          (one) => one == word || word.length > 2 && one.startsWith(word))))
        meaning,
  ];
  if (meant.isEmpty || meant.length == entry.meanings.length) return entry;
  return Entry(
      pos: entry.pos,
      lemma: entry.lemma,
      latin: entry.latin,
      ipa: entry.ipa,
      stem: entry.stem,
      meanings: meant,
      uncertain: entry.uncertain);
}

/// The [entry] written as [lemma], or said of something with a [meaning] of its own.
Entry _as(Entry entry, String lemma, [String? meaning]) => Entry(
    pos: meaning == null ? 'adjective' : entry.pos,
    lemma: lemma,
    latin: entry.latin,
    ipa: entry.ipa,
    stem: entry.stem,
    meanings: meaning == null ? entry.meanings : [meaning],
    uncertain: entry.uncertain);

final _where = RegExp(r'\b(in|on|at|behind|near|under|next to|in front of) ');

/// The [answers] with the place of a thing before it, when it tells which one is meant:
/// "do you know the man in the shop" is about دۇكاندىكى ئادەم, "some of the people in
/// the village" about يېزىدىكى كىشىلەرنىڭ بەزىلىرى, and "the girl with the red hat" is
/// قىزىل بۆكلۈك قىز.
List<Entry> _whichThing(String text, List<Entry> answers) {
  const kinds = {'noun', 'name'};
  const small = {'adjective', 'determiner', 'numeral', 'pronoun'};
  bool leads(Entry e) =>
      small.contains(e.pos) || kinds.contains(e.pos) && e.lemma.endsWith('نىڭ');
  // Where a run of describing words before [at] begins, no further than [from].
  int runs(int at, int from) {
    var start = at;
    while (start > from + 1 && leads(answers[start - 1])) {
      start--;
    }
    return start;
  }

  final where = _where.firstMatch(text);
  if (where != null &&
      !RegExp(r'\b(morning|evening|afternoon|night|winter|summer|spring|autumn|week|'
              r'month|year|end|moment|same time|home|first|last|\d+)\b')
          .hasMatch(text.substring(where.start))) {
    // "Is the water in the river cold" asks of the same water.
    final before = text.substring(0, where.start).replaceFirst(
        RegExp(r'^(is|are|was|were) (?=the|my|your|his|her|our|their)'), '');
    final isTold = RegExp(
                r'^((most|some|many|all|nobody|everyone|everybody|somebody|'
                r'someone) |(the|a|one|some|most|many|all|none|my|your|his|her|our|their) )')
            .hasMatch(before) &&
        !RegExp(r'\b(is|are|was|were|am|be|been|has|have|had|do|does|did|will|can|and)\b')
            .hasMatch(before);
    final isMeant = RegExp(
            r'(\b(know|knew|knows|like|likes|liked|love|loves|loved|hate|'
            r'hates|need|needs|want|wants|forgot|forget|remember|remembers|remembered|'
            r'(talk|talked|spoke|speak) to)|^who (is|was|are|were)) '
            r'(the|a|an|these|those|this|that) ([a-z]+ ){1,2}'
            r'(of (the|this|my|your|his|her|our|their) [a-z]+ )?$')
        .hasMatch(before);
    final place = answers.indexWhere(
        (e) => kinds.contains(e.pos) && RegExp(r'[دت][اە]$').hasMatch(e.lemma),
        1);
    // "The children playing in the street" play there.
    if ((isTold || isMeant) &&
        !answers.any(
            (e) => e.pos == 'adjective' && _participle.hasMatch(e.lemma)) &&
        place > 0 &&
        (isMeant || place + 1 < answers.length)) {
      // "In this" and "in the big" belong to the place, "of the people" to the thing.
      var led = place;
      while (led > 1 &&
          (const {'adjective', 'determiner', 'numeral'}
                  .contains(answers[led - 1].pos) ||
              const {'بۇ', 'ئۇ'}.contains(answers[led - 1].lemma) ||
              answers[led - 1].lemma.endsWith('نىڭ') &&
                  _where.matchAsPrefix(_meaning(answers[led - 1])) != null)) {
        led--;
      }
      final head = led - 1, thing = answers[head];
      final isAll = const {'pronoun', 'noun'}.contains(thing.pos) &&
          !(isMeant && thing.pos == 'pronoun');
      final from =
          isMeant ? answers.indexWhere((e) => kinds.contains(e.pos)) : 0;
      if (isAll &&
          from >= 0 &&
          from <= head &&
          answers
              .sublist(from, head)
              .every((e) => small.contains(e.pos) || e.lemma.endsWith('نىڭ'))) {
        final lemma = answers[place].lemma;
        final words = [
          ...answers.sublist(led, place).map((e) => e.lemma),
          '${lemma.substring(0, lemma.length - 1)}ىكى',
          ...answers.sublist(from, led).map((e) => e.lemma)
        ];
        // "Has a car": the car is the man's.
        if (place + 1 < answers.length &&
            RegExp('ى (بار|يوق)').hasMatch(answers[place + 1].lemma)) {
          words.last = '${words.last}نىڭ';
        }
        return [
          ...answers.take(from),
          _as(thing, words.join(' '), _meaning(thing)),
          ...answers.skip(place + 1)
        ];
      }
    }
  }
  // "She opened the letter from her brother" is ئاكىسىدىن كەلگەن خەتنى ئاچتى.
  final sent =
      RegExp(r'\b(the|a|this|that) (letter|message|gift|present|parcel|'
                  r'package|call|news|card|postcard) from ')
              .hasMatch(text)
          ? answers.indexWhere(
              (e) =>
                  kinds.contains(e.pos) && RegExp(r'[دت]ىن$').hasMatch(e.lemma),
              1)
          : -1;
  if (sent > 0) {
    final start = runs(sent, 0), thing = answers[start - 1];
    if (thing.pos == 'noun') {
      final words = [
        ...answers.sublist(start, sent + 1).map((e) => e.lemma),
        'كەلگەن',
        thing.lemma
      ];
      return [
        ...answers.take(start - 1),
        _as(thing, words.join(' '), _meaning(thing)),
        ...answers.skip(sent + 1)
      ];
    }
  }
  // "The girl with the red hat smiled", "she wants a coat with big pockets".
  final isHers = RegExp(r'^(the|a) [a-z]+ with (the|a|an) ').hasMatch(text) &&
      !RegExp(r'^(the|a) [a-z]+ with .* (is|are|was|were) ').hasMatch(text);
  final isOne = RegExp(
          r'\b(want|wants|need|needs|buy|buys|bought|saw|like|likes|'
          r'have|has|had|live in|lives in) an? [a-z]+ with (?!(me|my|his|her|the)\b)')
      .hasMatch(text);
  final end = answers.indexWhere((e) => e.lemma.endsWith(' بىلەن'), 1);
  if ((isHers && end + 1 < answers.length || isOne) &&
      end > 0 &&
      kinds.contains(answers[end].pos)) {
    final start = runs(end, 0), thing = answers[start - 1];
    final having = uyghur
        .decline(answers[end].stem, const ['having-or-being']).firstOrNull;
    if (having != null && kinds.contains(thing.pos)) {
      final words = [
        ...answers.sublist(start, end).map((e) => e.lemma),
        having,
        thing.lemma
      ];
      return [
        ...answers.take(start - 1),
        _as(thing, words.join(' '), _meaning(thing)),
        ...answers.skip(end + 1)
      ];
    }
  }
  return answers;
}

/// The [answers] with what describes a thing before it: "the flowers in the garden are"
/// باغدىكى گۈللەر, "the man with the white beard is" ئاق ساقاللىق ئادەم and "the man who
/// came yesterday" تۈنۈگۈن كەلگەن ئادەم.
List<Entry> _described(String text, List<Entry> answers) {
  final all = [..._whichThing(text, answers)];
  // "At a hotel near the station" and "tea without sugar"
  final near = RegExp(r'\b(in|at|to|from|of) (a|an|the) [a-z]+ '
              r'(near|behind|next to|in front of) ')
          .hasMatch(text) ||
      RegExp(r'\b(tea|coffee|food|soup|bread|rice|milk|water) without ')
          .hasMatch(text);
  for (var i = 1; near && i < all.length; i++) {
    if (all[i - 1].pos != 'noun') continue;
    final lemma = all[i].lemma, said = _meaning(all[i]);
    if (said.startsWith('without ') && all[i].pos == 'adjective') {
      all.insert(i - 1, all.removeAt(i));
      break;
    }
    if (RegExp('^(near|behind|next to|in front of) ').hasMatch(said) &&
        RegExp(r'[دت][اە]$').hasMatch(lemma)) {
      all[i] = _as(all[i], '${lemma.substring(0, lemma.length - 1)}ىكى');
      all.insert(i - 1, all.removeAt(i));
      break;
    }
  }
  // "The man in the car laughed" is ماشىنىدىكى ئادەم كۈلدى, and "the letter from my
  // brother arrived" ئاكامدىن كەلگەن خەت.
  final head = all.indexWhere((e) => e.pos == 'noun');
  if (RegExp(r'^(((where|what|when|why|how|who) )?(did|does|do|will|can|could|would) )?'
              r'(the|a|an|my|your|his|her|our|their) [a-z]+ '
              r'(in|on|at|near|under|behind|next to|in front of|from) ')
          .hasMatch(text) &&
      head >= 0 &&
      all.take(head).every((e) => const {'pronoun', 'adverb'}.contains(e.pos))) {
    final place = all.indexWhere(
        (e) =>
            const {'noun', 'name'}.contains(e.pos) &&
            RegExp(r'[دت](ى?ن|[اە])$').hasMatch(e.lemma),
        head + 1);
    if (place > 0 &&
        place + 1 < all.length &&
        (all[place + 1].pos == 'verb' ||
            RegExp(r' (بار|يوق)').hasMatch(all[place + 1].lemma)) &&
        all.sublist(head + 1, place).every((e) =>
            const {'adjective', 'determiner', 'pronoun', 'numeral'}
                .contains(e.pos) ||
            e.lemma.endsWith('نىڭ'))) {
      final lemma = all[place].lemma;
      final words = [
        ...all.sublist(head + 1, place).map((e) => e.lemma),
        lemma.endsWith('ن')
            ? '$lemma كەلگەن'
            : '${lemma.substring(0, lemma.length - 1)}ىكى',
        // "Has a car": the car is the man's.
        all[place + 1].lemma.contains('ى بار')
            ? '${all[head].lemma}نىڭ'
            : all[head].lemma
      ];
      all.replaceRange(head, place + 1, [_as(all[head], words.join(' '))]);
      return all;
    }
  }
  final thing = RegExp(r'^(the|my|your|his|her|our|their) [a-z]+ '
          r'(in|on|at|near|under|behind|next to|with) .* (is|are|was|were) ')
      .firstMatch(text);
  if (thing != null && all.length > 2 && all.first.pos == 'noun') {
    if (thing[2] == 'with') {
      final end = all.indexWhere((e) => e.lemma.endsWith(' بىلەن'));
      final having = end < 1
          ? null
          : uyghur
              .decline(all[end].stem, const ['having-or-being']).firstOrNull;
      if (having != null && end < 4 && end + 1 < all.length) {
        // "White beard" is one description: ئاق ساقاللىق.
        final words = [...all.sublist(1, end).map((e) => e.lemma), having];
        all.replaceRange(
            0, end + 1, [_as(all[end], words.join(' ')), all.first]);
        // "Is my uncle" is all that is left to say.
        if (all.length == 3 && !_says.hasMatch(_meaning(all.last))) {
          final last = all.last;
          all.last = _as(last, last.lemma, '${thing[3]} ${_meaning(last)}');
        }
      }
    } else if (all[1].pos == 'noun' &&
        RegExp(r'[دت][اە]$').hasMatch(all[1].lemma)) {
      final lemma = all[1].lemma;
      all[1] = _as(all[1], '${lemma.substring(0, lemma.length - 1)}ىكى');
      all.insert(1, all.removeAt(0));
    }
    return all;
  }
  // What stands between the thing and what is said of it belongs to the clause.
  final clause = all.indexWhere((e) =>
      e.pos == 'adjective' &&
      _participle.hasMatch(e.lemma) &&
      (e.lemma != e.stem || _meaning(e) == 'standing'));
  if (clause < 0 || clause + 2 >= all.length) return all;
  if (all[clause + 1].pos != 'noun') return all;
  var end = clause + 2;
  while (end < all.length &&
      const ['noun', 'adverb', 'name', 'numeral'].contains(all[end].pos) &&
      !_says.hasMatch(_meaning(all[end])) &&
      (_placed.hasMatch(_meaning(all[end])) ||
          const {'here', 'there', 'yesterday', 'today', 'last year'}
              .contains(_meaning(all[end])))) {
    end++;
  }
  // "The man who sold me the car is my neighbour": all before "is".
  final says = all.indexWhere((e) => _says.hasMatch(_meaning(e)), clause + 2);
  if (says > end &&
      _joins.hasMatch(_meaning(all[clause])) &&
      !all.sublist(end, says).any((e) => e.pos == 'verb')) {
    end = says;
  }
  final within = all.sublist(clause + 2, end);
  all.removeRange(clause + 2, end);
  all.insertAll(clause, within);
  // "Is my father" may have lost its "is".
  final said =
      RegExp(r' (is|are|was|were) (my|your|his|her|our|their|a|an) [a-z]+$')
          .firstMatch(text);
  if (said != null &&
      clause == 0 &&
      all.length == within.length + 3 &&
      all.last.pos == 'noun' &&
      !_says.hasMatch(_meaning(all.last))) {
    all.last =
        _as(all.last, all.last.lemma, '${said[1]} ${_meaning(all.last)}');
  }
  return all;
}

/// "Close your eyes" is كۆزىڭىزنى يۇمۇڭ, though the dictionary has the phrase "to close
/// one's eyes", كۆزىنى يۇمماق.
String? _order(String text, List<Entry> answers) {
  // "Turn off the light" is one phrase of the dictionary, told to somebody.
  if (answers.length == 1 &&
      answers.single.pos == 'verb' &&
      _infinitive.hasMatch(answers.single.lemma) &&
      _meaning(answers.single)
          .split(', ')
          .contains('to ${text.replaceFirst(RegExp(r'[.!]$'), '')}') &&
      RegExp(r'^[a-z]+( off| on)? the [a-z]+[.!]?$').hasMatch(text)) {
    return uyghur.conjugate(
        answers.single.stem, const ['imperative', '2sg-polite']).firstOrNull;
  }
  if (!RegExp(r'^[a-z]+( off| on)? your [a-z]+[.!]?$').hasMatch(text))
    return null;
  final phrases = answers.where((e) =>
      e.pos == 'verb' &&
      _infinitive.hasMatch(e.lemma) &&
      _meaning(e).contains("one's"));
  if (phrases.isEmpty || phrases.length != answers.length) return null;
  final entry = phrases.firstWhere((e) => e.lemma.contains('ىنى '),
      orElse: () => phrases.first);
  final told = uyghur
      .conjugate(entry.stem, const ['imperative', '2sg-polite']).firstOrNull;
  return told?.replaceFirst('ىنى ', 'ىڭىزنى ');
}

/// "He came and sat down" is كېلىپ ئولتۇردى, "coming, he sat": all but the last action
/// of one subject take ـىپ. Nothing for other sentences.
String? _actions(String text, List<Entry> answers) {
  final verbs = answers.where((e) => e.pos == 'verb').toList();
  final joints = RegExp(r',? and\b|, ');
  if (!text.contains(' and ') ||
      verbs.length < 2 ||
      joints.allMatches(text).length != verbs.length - 1 ||
      RegExp(r"^(what|who|where|when|why|how)\b|\b(if|but|or|not|never|can|must)\b|n't")
          .hasMatch(text) ||
      verbs.any((e) =>
          _infinitive.hasMatch(e.lemma) ||
          _tied.hasMatch(e.lemma) ||
          _clause.hasMatch(_meaning(e)))) {
    return null;
  }
  // "I came and he left" has two subjects.
  String who(Entry e) => _starts.firstMatch(_meaning(e))?[0] ?? '';
  final subject = who(verbs.last);
  if (verbs.any((e) => who(e) != subject) ||
      subject.isNotEmpty &&
          text
              .split(joints)
              .skip(1)
              .any((e) => e.trim().startsWith(subject.toLowerCase()))) {
    return null;
  }
  // "ئورنۇمدىن تۇرۇپ، يۈزۈمنى يۇيۇپ، ناشتا يېدىم"
  final said = <String>[];
  for (final (i, verb) in verbs.indexed) {
    final from = i == 0 ? 0 : answers.indexOf(verb);
    final to =
        i + 1 == verbs.length ? answers.length : answers.indexOf(verbs[i + 1]);
    final one = _sentence('', answers.sublist(from, to));
    if (one == null || !one.endsWith(verb.lemma)) return null;
    if (i + 1 == verbs.length) {
      said.add(one);
      continue;
    }
    // A phrase such as "open your mouth" is its own stem: its last word has the verb's.
    final stem = verb.stem != verb.lemma || !verb.lemma.contains(' ')
        ? verb.stem
        : uyghur
                .analyze(verb.lemma.split(' ').last)
                .where((reading) => reading.entry.pos == 'verb')
                .firstOrNull
                ?.entry
                .stem ??
            verb.stem;
    final converb =
        uyghur.conjugate(stem, const ['converb', 'and-then']).firstOrNull;
    if (converb == null) return null;
    // "I got up" is ئورنۇمدىن تۇردۇم, though the dictionary has ئورنىدىن تۇرماق.
    said.add([
      ...one.split(' ')..removeLast(),
      converb.split(' ').last,
    ].join(' '));
  }
  return said.join(said.length > 2 ? '، ' : ' ');
}

/// One clause with its verb last, or nothing when it has no sure verb.
String? _sentence(String text, List<Entry> answers) {
  if (answers.isEmpty) return null;
  // "The book I read" stays whole; a clause without its noun is no sure answer.
  bool isRelative(Entry e) =>
      e.pos == 'adjective' &&
      _participle.hasMatch(e.lemma) &&
      e.lemma != e.stem;
  // "I forgot" is a saying in the dictionary, but does what a verb does.
  bool isVerb(Entry e) =>
      e.pos == 'verb' ||
      _starts.hasMatch(_meaning(e)) &&
          e.pos == 'interjection' &&
          RegExp(r'(دىم|تىم|مەن)$').hasMatch(e.lemma);
  final verbs = answers.where(isVerb).toList();
  final tied = answers.where((e) =>
      _tied.hasMatch(e.lemma) && (isVerb(e) || e.lemma.endsWith(' دەپ')));
  for (final (i, e) in answers.indexed) {
    if (e.pos == 'conjunction' && !_joined.contains(e.lemma) ||
        e.pos == 'interjection' && !isVerb(e) && !_asks.hasMatch(_meaning(e)) ||
        _clause.hasMatch(_meaning(e)) ||
        _joins.hasMatch(_meaning(e)) &&
            !tied.contains(e) &&
            // "Which shop" asks.
            !_asks.hasMatch(_meaning(e)) &&
            // "Who told you that" asks.
            !(isVerb(e) && _asks.hasMatch(_meaning(answers.first))) &&
            // "The letter that she wrote" stands as it should.
            !isRelative(e) ||
        isRelative(e) &&
            (i + 1 == answers.length || answers[i + 1].pos != 'noun')) {
      return null;
    }
  }
  // "I hope you get well" and "used to getting up" are not finished sentences.
  if (tied.length > 2 ||
      verbs.any((e) =>
          _infinitive.hasMatch(e.lemma) ||
          _participle.hasMatch(e.lemma) ||
          _meaning(e).endsWith(' hope') &&
              !tied.any((e) => e.lemma.endsWith(' دەپ')))) {
    return null;
  }
  final main = verbs.where((e) => !tied.contains(e)).toList();
  // "She said she would come" ends with "she said".
  if (main.length == 2 &&
      answers.first == main.first &&
      main.first.stem == 'دە') {
    final said = _sentence('', answers.sublist(1));
    return said == null ? null : '$said ${main.first.lemma}';
  }
  // "She thinks that I am rich" and "the book you gave me is interesting" have a part
  // that is said in no answer.
  final being = RegExp(r"\b(is|are|was|were|am)\b");
  if (main.isNotEmpty &&
      (main.first.stem == 'ئويلا' && tied.isEmpty && text.contains(' that ') ||
          being.hasMatch(text) &&
              !tied.any((e) => e.lemma.endsWith(' دەپ')) &&
              !answers.any((e) => being.hasMatch(_meaning(e))))) {
    return null;
  }
  var last = main;
  if (main.isEmpty) {
    last = [
      for (final e in answers)
        if (!isVerb(e) &&
            !tied.contains(e) &&
            !isRelative(e) &&
            _says.hasMatch(_meaning(e)))
          e,
    ];
  }
  if (last.isEmpty) last = _predicate(text, answers, isRelative);
  if (last.isEmpty || main.length > 1) return null;
  if (last.length > 1 && last.any((e) => _says.hasMatch(_meaning(e))))
    return null;
  // "He is tall and thin" says two things at the end.
  final place = answers.indexOf(last.last);
  if (main.isEmpty &&
      last.length == 1 &&
      place + 2 < answers.length &&
      _joined.contains(answers[place + 1].lemma)) {
    last = answers.sublist(place, place + 3);
  }
  for (final (i, e) in answers.indexed) {
    if (_joined.contains(e.lemma) &&
        (i == 0 ||
            i + 1 == answers.length ||
            last.contains(answers[i - 1]) != last.contains(e) ||
            last.contains(answers[i + 1]) != last.contains(e))) {
      return null;
    }
  }
  final rest = [
    for (final e in answers)
      if (!last.contains(e) && !tied.contains(e)) e,
  ];
  // "He runs faster than me" is مەندىن تېزرەك.
  final than = rest.indexWhere((e) => _meaning(e).startsWith('than '));
  if (than > 0 && const ['adjective', 'adverb'].contains(rest[than - 1].pos)) {
    rest.insert(than - 1, rest.removeAt(than));
  }
  // "Too expensive for me" is مەن ئۈچۈن بەك قىممەت.
  if (main.isEmpty && last.length == 1 && last.single.pos == 'adjective') {
    final before = answers.indexOf(last.single) - 1;
    if (before >= 0 &&
        rest.contains(answers[before]) &&
        RegExp(r'^(too|very|so|quite|really|extremely)(,|$)')
            .hasMatch(_meaning(answers[before]))) {
      rest.remove(answers[before]);
      rest.add(answers[before]);
    }
  }
  final asks = rest.indexWhere((e) => _asks.hasMatch(_meaning(e)));
  if (asks >= 0) {
    final asked = rest.removeAt(asks);
    // "I forgot what he said" is ئۇنىڭ نېمە دېگەنلىكىنى ئۇنتۇپ قالدىم.
    if (tied.isNotEmpty) {
      return [
        if (rest.isNotEmpty) _lemmas(rest),
        ...tied.skip(1).toList().reversed.map((e) => e.lemma),
        _within(tied.first.lemma, asked.lemma),
        _lemmas(last),
      ].join(' ');
    }
    rest.add(asked);
  }
  // "He bought a ring for his wife" is ئايالى ئۈچۈن ئۈزۈك سېتىۋالدى, but "the book",
  // كىتابنى, stays in front.
  final thing = rest.length - 2;
  if (main.isNotEmpty &&
      thing >= 0 &&
      answers.indexOf(rest[thing]) == answers.indexOf(main.first) + 1 &&
      rest[thing].pos == 'noun' &&
      !rest[thing].lemma.endsWith('نى') &&
      !_placed.hasMatch(_meaning(rest[thing])) &&
      RegExp(r'^(for|in|at|on|under|from) ')
          .hasMatch(_meaning(rest[thing + 1]))) {
    rest.add(rest.removeAt(thing));
  }
  final said = _lemmas([...rest, ...tied.toList().reversed, ...last]);
  // "A lot of money" and "earns money" say it once: كۆپ پۇل تاپىدۇ.
  return said.replaceAllMapped(
      RegExp(r'(?<=^| )(\S+) \1(?= )'), (match) => match[1]!);
}

/// What is said of the subject where "is" has no word of its own: "taller" in "he is
/// taller than me", "the best student" in "he is the best student in our school".
List<Entry> _predicate(
    String text, List<Entry> answers, bool Function(Entry) isRelative) {
  if (!RegExp(r"\b(is|are|am)\b|'(s|m|re)\b").hasMatch(text)) return const [];
  // "What colour is your car"
  if (RegExp(r'^what [a-z]+ (is|are) ').hasMatch(text)) return const [];
  // "How is the weather" and "whose car is this".
  if (_asks.hasMatch(_meaning(answers.first))) return [answers.first];
  if (RegExp(r'^whose .* (is|are) (this|that)$').hasMatch(text)) {
    return answers.sublist(0, answers.length - 1);
  }
  // "Is your father at home" and "this is my wife".
  if (RegExp('^(is|are) ').hasMatch(text) &&
          answers.last.lemma.endsWith('مۇ') ||
      answers.length == 2 &&
          (RegExp(r'^(this|that|these|those) (is|are) ').hasMatch(text) ||
              // "My birthday is in May"
              answers.first.pos == 'noun' &&
                  answers.last.pos == 'noun' &&
                  RegExp(r'^[a-z]+( [a-z]+){0,2} (is|are) (in|on|at|under|near|behind) ')
                      .hasMatch(text))) {
    return [answers.last];
  }
  // "This is a good book" is بۇ ياخشى كىتاب.
  if (answers.length == 3 &&
      answers[1].pos == 'adjective' &&
      answers[2].pos == 'noun' &&
      RegExp(r'^(this|that) is (an?|the) |^(these|those) are [a-z]+ [a-z]+$')
          .hasMatch(text)) {
    return answers.sublist(1);
  }
  final hasPronoun = RegExp(r"^(i|you|he|she|it|we|they)('| )").hasMatch(text);
  // "It is my birthday today"
  if (hasPronoun &&
      answers.first.pos == 'noun' &&
      !_meaning(answers.first).startsWith('as ')) {
    return [answers.first];
  }
  for (final (i, e) in answers.indexed) {
    if (e.pos != 'adjective' || isRelative(e)) continue;
    // "The best book I have read" has its clause in between.
    if (i + 1 < answers.length && isRelative(answers[i + 1])) return const [];
    // "Taller than his brother", but "the best student".
    final isBare = i + 1 == answers.length ||
        answers[i + 1].pos != 'noun' ||
        RegExp(r'^(than|in|at|on|to|from|with|for|of|by|like|as) ')
            .hasMatch(_meaning(answers[i + 1]));
    // "It is important to sleep well": what follows the verb goes with it.
    if (i + 2 < answers.length && _joined.contains(answers[i + 1].lemma)) {
      return answers.sublist(i, i + 3);
    }
    // "It is a good idea" is ياخشى پىكىر.
    if (isBare ||
        text.startsWith('it') && !RegExp(r"^it('s| is) an? ").hasMatch(text)) {
      return [e];
    }
    if (hasPronoun) return [e, answers[i + 1]];
  }
  return const [];
}
