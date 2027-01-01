import 'package:material_ui/material_ui.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';

import 'main.dart';

/// One card: what it asks, and what is shown when asked for.
typedef PracticeCard = ({
  List<Widget> Function(ThemeData) asks,
  List<Widget> Function(ThemeData) answers,
});

/// Opens cards for [words]: each shows a word, and its meaning when asked.
void showPractice(BuildContext context, List<String> words, String script) =>
    showWordSheet(
        context,
        (_) => Practice(
            [for (final word in words) _wordCard(word, script)], 'word'));

/// Opens cards for [phrases], in English and Uyghur: each shows the English, and the
/// Uyghur when asked.
void showPhrasePractice(
        BuildContext context, List<(String, String)> phrases, String script) =>
    showWordSheet(
        context,
        (_) => Practice([
              for (final (english, said) in phrases)
                (
                  asks: (theme) => [
                        Text(english,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall),
                      ],
                  answers: (theme) => _shown(said, script, theme, size: 26),
                ),
            ], 'phrase'));

/// Opens cards for the forms of a word: each shows the English, with what it is about,
/// and the Uyghur when asked.
void showFormPractice(BuildContext context,
        List<(String, String, String)> forms, String script) =>
    showWordSheet(
        context,
        (_) => Practice([
              for (final (english, about, form) in forms)
                (
                  asks: (theme) => [
                        Text(english,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall),
                        if (about.isNotEmpty)
                          Text(about,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant)),
                      ],
                  answers: (theme) => _shown(form, script, theme),
                ),
            ], 'form'));

/// A word large, with how it is said.
List<Widget> _shown(String word, String script, ThemeData theme,
        {double size = 34}) =>
    [
      Center(child: Uyghur(word, script, size: size, weight: FontWeight.w700)),
      if (script != 'ipa')
        Text('[${uyghur.convert(word, 'ipa', from: 'arabic')}]',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    ];

PracticeCard _wordCard(String word, String script) => (
      asks: (theme) => _shown(word, script, theme),
      answers: (theme) {
        final senses = uyghur
            .lookup(word)
            .where((e) => e.lemma == word && e.meanings.isNotEmpty);
        return [
          for (final Entry(:pos, :meanings) in senses)
            Text('$pos: ${meanings.take(4).join('; ')}',
                textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          if (senses.isEmpty)
            const Text('No English meaning yet.', textAlign: TextAlign.center),
        ];
      },
    );

/// Goes through the cards in a new order. One not known yet comes back later. [kind] is
/// what a card has: a "word", a "form" or a "phrase".
class Practice extends StatefulWidget {
  const Practice(this.cards, this.kind, {super.key});

  final List<PracticeCard> cards;
  final String kind;

  @override
  State<Practice> createState() => _PracticeState();
}

class _PracticeState extends State<Practice> {
  late final List<PracticeCard> _left = [...widget.cards]..shuffle();
  var _open = false;

  void _next({required bool known}) => setState(() {
        final card = _left.removeAt(0);
        if (!known) _left.add(card);
        _open = false;
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), count = widget.cards.length;
    final kind = widget.kind, card = _left.firstOrNull;
    if (card == null) {
      return _page([
        Text('You knew ${count == 1 ? 'the $kind' : 'all $count ${kind}s'}.',
            textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ]);
    }
    return _page([
      Text('${count - _left.length} of $count known',
          textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
      const SizedBox(height: 16),
      ...card.asks(theme),
      const SizedBox(height: 20),
      if (!_open)
        FilledButton(
          onPressed: () => setState(() => _open = true),
          child: Text(kind == 'word' ? 'Show the meaning' : 'Show the Uyghur'),
        )
      else ...[
        ...card.answers(theme),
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

  Widget _page(List<Widget> children) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: SizedText(
            child: ConstrainedBox(
              // Forms and phrases stand on the page behind, so their cards hide it.
              constraints: BoxConstraints(
                  minHeight: widget.kind != 'word' && constraints.hasBoundedHeight
                      ? (constraints.maxHeight - 28).clamp(0.0, double.infinity)
                      : 0),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children),
            ),
          ),
        ),
      );
}
