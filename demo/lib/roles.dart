import 'package:uyghur_dictionary/uyghur_dictionary.dart';

/// The parts of one English clause by what they do in it: when, who, where and how, to
/// whom, what, and the verb last. It is asked when no surer order is known, and says
/// nothing where the verb is not clear.
String? byRole(String asked, List<Entry> parts) {
  final text = asked.trim().toLowerCase().replaceAll(RegExp(r'[.?!]+$'), '');
  if (parts.length < 2 ||
      parts.length > 9 ||
      _manyClauses.hasMatch(text) ||
      // "He is good at maths and works at home" says two things.
      text.contains(' and ') && parts.every((part) => part.lemma != 'ۋە') ||
      parts.any((part) =>
          const ['conjunction', 'interjection'].contains(part.pos) &&
              part.lemma != 'ۋە' ||
          _untold.hasMatch(part.lemma) ||
          _clause.hasMatch(part.meanings.firstOrNull ?? ''))) {
    return null;
  }
  final verbs = [
    for (final (i, part) in parts.indexed)
      if (part.pos == 'verb') i
  ];
  if (verbs.length > 1) return null;
  if (verbs.isEmpty) return _isSo(text, parts);
  final at = verbs.single;
  final before = _groups(parts.sublist(0, at));
  final after = _groups(parts.sublist(at + 1));
  if (before == null || after == null) return null;
  final all = [...before, ...after];
  List<_Group> those(Iterable<_Group> some, _Role role) => [
        for (final group in some)
          if (group.role == role) group
      ];
  // What stands before the verb without an ending is who does it.
  final who = those(before, _Role.what), what = those(after, _Role.what);
  if (who.length > 1 || what.length > 1) return null;
  return [
    ...those(all, _Role.when),
    ...who,
    ...those(all, _Role.whom),
    ...those(after, _Role.where).reversed,
    ...those(before, _Role.where),
    ...what,
    ...those(all, _Role.how),
    ...those(all, _Role.asked),
  ].map((group) => group.said).followedBy([parts[at].lemma]).join(' ');
}

/// "Kate is the best singer in my class": what is said of her comes last.
String? _isSo(String text, List<Entry> parts) {
  final is_ =
      RegExp(r"^(.+?)(?: (?:is|are|was|were)|['’]s) (.+)$").firstMatch(text);
  if (is_ == null || _asking.hasMatch(text)) return null;
  final subject = is_[1]!;
  var from = 0;
  while (from < parts.length && _isSaidIn(subject, parts[from])) {
    from++;
  }
  if (from == parts.length || from == 0) return null;
  final who = _groups(parts.sublist(0, from));
  final so = _groups(parts.sublist(from));
  if (who == null || so == null) return null;
  // "The man with my father is a doctor": nobody knows whose the second word is.
  if (who.length > 1 && !subject.contains(' and ')) return null;
  final last = [
    for (final group in so)
      if (group.role == _Role.what) group
  ];
  if (last.length != 1) return null;
  final others = [
    for (final group in so)
      if (group != last[0]) group
  ];
  final was = RegExp(' (was|were) ').hasMatch(text) &&
      !last[0].said.endsWith('ئىدى') &&
      !last[0].said.endsWith('ئەمەس');
  return [
    for (final group in others)
      if (group.role == _Role.when) group.said,
    for (final group in who) group.said,
    for (final group in others.reversed)
      if (group.role != _Role.when) group.said,
    was ? '${last[0].said} ئىدى' : last[0].said,
  ].join(' ');
}

bool _isSaidIn(String text, Entry part) => (part.meanings.firstOrNull ?? '')
    .toLowerCase()
    .split(RegExp('[^a-z]+'))
    .any((word) => word.length > 1 && RegExp('\\b$word').hasMatch(text));

enum _Role { when, whom, where, what, how, asked }

typedef _Group = ({String said, _Role role});

/// A verb that nobody does yet, or that belongs to a thing: no end for a sentence.
final _untold = RegExp(
    r'(ماق|مەك|دەپ|ماسلىق|مەسلىك|دىغان|[قك]ان|[غگ]ان|كەن|گەن|[ىۇۈ]پ|يوق|بار)$');
final _clause = RegExp(
    '^(if|when|while|before|after|because|until|although|who|which|that .+ )\\b');
final _manyClauses = RegExp(
    r'[,;:"“”]|[.?!] |\b(if|when|while|because|although|though|until|unless|so that|than|but|or|who|which|whose|not only|neither|nor|as|think|like|called|required|to|and (i|you|he|she|it|we|they|the|my|your|his|her|our|their))\b|[a-z]s?[\x27’]s\b');
final _asking = RegExp(
    '^(who|what|which|where|when|why|how|whose|is|are|was|were|do|does|did)\\b');
final _placed = RegExp(
    r'(دا|دە|تا|تە|دىن|تىن|غا|گە|قا|كە)$| (بىلەن|ئۈچۈن|ئارقىلىق|ھەققىدە|ئىچىدە|قەدەر)$');
const _when = {
  'ھازىر', 'بۈگۈن', 'تۈنۈگۈن', 'ئەتە', 'ئاخشام', 'كەچقۇرۇن', 'ئەتىگەندە', //
  'كېچىدە', 'بۇلتۇر', 'ھەر كۈنى', 'دائىم', 'پات-پات', 'بەزىدە', 'ئادەتتە',
  'ئۆگۈن', 'بۇرۇن', 'كېيىن'
};
const _whom = {
  'مېنى', 'سېنى', 'سىزنى', 'ئۇنى', 'بىزنى', 'ئۇلارنى', //
  'ماڭا', 'ساڭا', 'سىزگە', 'ئۇنىڭغا', 'بىزگە', 'ئۇلارغا'
};
const _question = {
  'نېمە',
  'قەيەردە',
  'قاچان',
  'نېمىشقا',
  'قانداق',
  'كىمنى',
  'نېمىنى'
};

/// Words that belong together: what tells more about a thing stands before it.
List<_Group>? _groups(List<Entry> parts) {
  final groups = <_Group>[];
  final waiting = <Entry>[];
  for (final part in parts) {
    final lemma = part.lemma;
    if (waiting.isEmpty &&
        (_when.contains(lemma) ||
            RegExp('(كۈنى|يىلى|ئاي|ھەپتە)\$').hasMatch(lemma) &&
                part.pos == 'adverb')) {
      groups.add((said: lemma, role: _Role.when));
    } else if (waiting.isEmpty && _whom.contains(lemma)) {
      groups.add((said: lemma, role: _Role.whom));
    } else if (waiting.isEmpty && _question.contains(lemma)) {
      groups.add((said: lemma, role: _Role.asked));
    } else if (part.pos == 'adverb' && waiting.isEmpty) {
      groups.add((said: lemma, role: _Role.how));
    } else if (const ['noun', 'name'].contains(part.pos) &&
        !lemma.endsWith('نىڭ')) {
      final said = [...waiting.map((e) => e.lemma), lemma].join(' ');
      waiting.clear();
      groups.add((
        said: said,
        role: _placed.hasMatch(lemma) && lemma != part.stem
            ? _Role.where
            : _Role.what
      ));
    } else {
      waiting.add(part);
    }
  }
  if (waiting.isNotEmpty) {
    // "Is very big": told by itself.
    if (waiting.any((part) => part.pos == 'verb')) return null;
    groups.add((said: waiting.map((e) => e.lemma).join(' '), role: _Role.what));
  }
  return groups;
}
