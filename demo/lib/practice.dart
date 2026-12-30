import 'package:material_ui/material_ui.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';

import 'main.dart';

/// Opens cards for [words]: each shows a word, and its meaning when asked.
void showPractice(BuildContext context, List<String> words, String script) =>
    showWordSheet(context, (_) => Practice(words: words, script: script));

/// Goes through the words in a new order. One not known yet comes back later.
class Practice extends StatefulWidget {
  const Practice({super.key, required this.words, required this.script});

  final List<String> words;
  final String script;

  @override
  State<Practice> createState() => _PracticeState();
}

class _PracticeState extends State<Practice> {
  late final List<String> _left = [...widget.words]..shuffle();
  var _open = false;

  void _next({required bool known}) => setState(() {
        final word = _left.removeAt(0);
        if (!known) _left.add(word);
        _open = false;
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), count = widget.words.length;
    final word = _left.firstOrNull;
    if (word == null) {
      return _page([
        Text('You knew ${count == 1 ? 'the word' : 'all $count words'}.',
            textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ]);
    }
    final senses = uyghur
        .lookup(word)
        .where((e) => e.lemma == word && e.meanings.isNotEmpty);
    return _page([
      Text('${count - _left.length} of $count known',
          textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
      const SizedBox(height: 16),
      Center(
          child:
              Uyghur(word, widget.script, size: 34, weight: FontWeight.w700)),
      if (widget.script != 'ipa')
        Text('[${uyghur.convert(word, 'ipa', from: 'arabic')}]',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      const SizedBox(height: 20),
      if (!_open)
        FilledButton(
          onPressed: () => setState(() => _open = true),
          child: const Text('Show the meaning'),
        )
      else ...[
        for (final Entry(:pos, :meanings) in senses)
          Text('$pos: ${meanings.take(4).join('; ')}',
              textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
        if (senses.isEmpty)
          const Text('No English meaning yet.', textAlign: TextAlign.center),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => _next(known: false),
              child: const Text('Ask me again'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: () => _next(known: true),
              child: const Text('I knew it'),
            ),
          ),
        ]),
      ],
    ]);
  }

  Widget _page(List<Widget> children) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: SizedText(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        ),
      );
}
