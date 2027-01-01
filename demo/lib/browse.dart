import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';

import 'labels.dart';
import 'main.dart';
import 'phrases.dart';
import 'random.dart';

/// All the words in alphabetical order, by kind of word and first letters.
///
/// Only the rows on screen are built, from pages of the dictionary fetched as
/// they are reached, so the length of the list does not matter.
class BrowsePage extends StatefulWidget {
  const BrowsePage({super.key, required this.script});

  final String script;

  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  static const _pageSize = 60;

  final _scroll = ScrollController();

  /// The first letters typed, in any script. A letter tapped takes their place.
  final _start = TextEditingController();
  final _pages = <int, List<Entry>>{};
  var _kind = '', _letter = '', _explained = true, _common = true;
  late int _total = _fetch(0, 0).total;

  String get _letters =>
      _start.text.trim().isEmpty ? _letter : _start.text.trim();

  WordPage _fetch(int from, int count) => uyghur.browse(
      pos: _kind.isEmpty ? null : _kind,
      start: _letters,
      explained: _explained,
      common: _common ? mostUsed : 0,
      from: from,
      count: count);

  /// How many there are of the words now listed when rare ones count too.
  int get _everyWord => uyghur
      .browse(
          pos: _kind.isEmpty ? null : _kind,
          start: _letters,
          explained: _explained,
          count: 0)
      .total;

  Entry _entry(int at) => (_pages[at ~/ _pageSize] ??=
      _fetch(at - at % _pageSize, _pageSize).entries)[at % _pageSize];

  void _choose(VoidCallback change) {
    setState(() {
      change();
      _pages.clear();
      _total = _fetch(0, 0).total;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// One of the words now listed.
  void _anyWord() => showRandomWord(context, widget.script,
      pick: () => _fetch(Random().nextInt(_total), 1).entries.single);

  @override
  void dispose() {
    _scroll.dispose();
    _start.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
        controller: _scroll,
        child: CustomScrollView(controller: _scroll, slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            sliver: SliverToBoxAdapter(child: _choices(context)),
          ),
          SliverFixedExtentList.builder(
            // A new list for each choice, or it would keep the length of the last.
            key: ValueKey((_kind, _letters, _explained, _common)),
            itemExtent: MediaQuery.textScalerOf(context).scale(76),
            itemCount: _total,
            itemBuilder: (_, at) => _Row(_entry(at), widget.script),
          ),
        ]),
      );

  Widget _choices(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.textScalerOf(context).scale(150)),
              child: DropdownButton<String>(
                isExpanded: true,
                value: _kind,
                onChanged: (kind) => _choose(() => _kind = kind!),
                items: [
                  for (final MapEntry(:key, :value) in wordKinds.entries)
                    DropdownMenuItem(
                        value: key,
                        child: Text(value, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            ActionChip(
              avatar: const Icon(Icons.casino_outlined, size: 18),
              label: const Text('Random word'),
              onPressed: _total == 0 ? null : _anyWord,
            ),
            ActionChip(
              avatar: const Icon(Icons.forum_outlined, size: 18),
              label: const Text('Phrases'),
              onPressed: () => showPhrases(context, widget.script),
            ),
            FilterChip(
              label: const Text('Most used'),
              selected: _common,
              onSelected: (value) => _choose(() => _common = value),
            ),
            FilterChip(
              label: const Text('With a meaning'),
              selected: _explained,
              onSelected: (value) => _choose(() => _explained = value),
            ),
          ]),
      const SizedBox(height: 12),
      Directionality(
        textDirection:
            widget.script == 'arabic' ? TextDirection.rtl : TextDirection.ltr,
        child: Wrap(children: [
          _letterButton(theme, '', const Text('All')),
          for (final letter in firstLetters)
            _letterButton(
                theme, letter, Uyghur(letter, widget.script, size: 17)),
        ]),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _start,
        textDirection: directionOf(_start.text),
        autocorrect: false,
        // What is typed is looked for among all the words.
        onChanged: (_) => _choose(() {
          _letter = '';
          _common = false;
        }),
        decoration: InputDecoration(
          labelText: 'Begins with, in any script',
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: _start.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Clear',
                  onPressed: () => _choose(_start.clear)),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
                '${_grouped(_total)} ${_common ? 'most used ' : ''}${_total == 1 ? 'word' : 'words'}',
                style: theme.textTheme.titleSmall),
            if (_common)
              TextButton(
                onPressed: () => _choose(() => _common = false),
                child: Text('Show all ${_grouped(_everyWord)}'),
              ),
          ]),
    ]);
  }

  Widget _letterButton(ThemeData theme, String letter, Widget label) {
    final chosen = letter == _letters;
    return Semantics(
      button: true,
      selected: chosen,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _choose(() {
          _letter = letter;
          _start.clear();
        }),
        // The gaps between the letters can be tapped too.
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Ink(
            decoration: BoxDecoration(
                color: chosen
                    ? theme.colorScheme.secondaryContainer
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 39, minHeight: 44),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: DefaultTextStyle.merge(
                  style: chosen
                      ? TextStyle(color: theme.colorScheme.onSecondaryContainer)
                      : null,
                  child: label,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _grouped(int number) => number >= 1000
      ? '${number ~/ 1000},${'${number % 1000}'.padLeft(3, '0')}'
      : '$number';
}

/// A word on one line and its main meanings on the next. A tap explains it.
class _Row extends StatelessWidget {
  const _Row(this.entry, this.script);

  final Entry entry;
  final String script;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => showWord(context, entry.lemma, script, forms: true),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
            border: Border(
                top: BorderSide(color: theme.colorScheme.outlineVariant))),
        child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(children: [
                  Uyghur(entry.lemma, script,
                      size: 20, weight: FontWeight.w600),
                  if (script == 'arabic') ...[
                    const SizedBox(width: 12),
                    Text(entry.latin,
                        style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ]),
              ),
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: '${classOf(entry)}  ',
                      style: TextStyle(
                          color: theme.colorScheme.tertiary,
                          fontStyle: FontStyle.italic)),
                  TextSpan(
                      text: entry.meanings.isEmpty
                          ? 'No English meaning yet.'
                          : entry.meanings.take(3).join('; ')),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ]),
      ),
    );
  }
}
