import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';

import 'main.dart';

/// How common a word must be to be worth learning first, of 8 grades.
const commonEnough = 3;

/// How common the thousand or so words are that come first to a learner.
const mostUsed = 5;

/// A common word by chance, with a meaning, but no names, which would mostly say
/// "a personal name".
Entry anyWord([Random? random]) {
  random ??= Random();
  final total =
      uyghur.browse(explained: true, common: commonEnough, count: 0).total;
  while (true) {
    final word = uyghur
        .browse(
            explained: true,
            common: commonEnough,
            from: random.nextInt(total),
            count: 1)
        .entries
        .single;
    if (word.pos != 'name') return word;
  }
}

/// Opens a pop-up with a word by chance and a button for the next one.
void showRandomWord(BuildContext context, String script,
        {Entry Function() pick = anyWord}) =>
    showWordSheet(context, (_) => RandomWord(script: script, pick: pick));

/// A word by chance, with its forms. The buttons stay in place under the word, so
/// one can go on without looking for them, and back to a word passed too quickly.
class RandomWord extends StatefulWidget {
  const RandomWord({super.key, required this.script, required this.pick});

  final String script;
  final Entry Function() pick;

  @override
  State<RandomWord> createState() => _RandomWordState();
}

class _RandomWordState extends State<RandomWord> {
  late final _seen = [widget.pick()];
  var _at = 0;

  void _next() => setState(() {
        if (++_at < _seen.length) return;
        var word = widget.pick();
        // Not the same word twice running, unless there is no other.
        for (var tries = 0;
            tries < 5 && word.lemma == _seen.last.lemma;
            tries++) {
          word = widget.pick();
        }
        _seen.add(word);
      });

  @override
  Widget build(BuildContext context) {
    final word = _seen[_at].lemma;
    return Column(children: [
      Expanded(
        // A new page for each word, which starts at its top.
        child: WordDetails(word, widget.script,
            key: ValueKey(_at), meant: word, forms: true),
      ),
      const Divider(height: 1),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(children: [
            IconButton.outlined(
              tooltip: 'Previous word',
              icon: const Icon(Icons.arrow_back),
              onPressed: _at == 0 ? null : () => setState(() => _at--),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.casino_outlined),
                label: const Text('Another word'),
                onPressed: _next,
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}
