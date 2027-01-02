import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyghur_dictionary/uyghur_dictionary.dart';

import 'browse.dart';
import 'copy.dart';
import 'endings.g.dart';
import 'english.dart';
import 'gloss.dart';
import 'labels.dart';
import 'order.dart';
import 'roles.dart';
import 'phrases.dart';
import 'practice.dart';
import 'random.dart';
import 'selectable.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in ['NotoSans', 'NotoNaskhArabic']) {
      yield LicenseEntryWithLineBreaks(
          [font], await rootBundle.loadString('assets/fonts/OFL-$font.txt'));
    }
  });
  await rememberChoices();
  final initialUri = Uri.tryParse(PlatformDispatcher.instance.defaultRouteName);
  linkedWord.value = initialUri == null ? null : wordInLink(initialUri);
  WidgetsBinding.instance.addObserver(LinkObserver());
  runApp(const DemoApp());
}

/// The word that the address of the page asks for: /word/كىتاب.
final linkedWord = ValueNotifier<String?>(null);

String? wordInLink(Uri link) => switch (link.pathSegments) {
      ['word', final word] when word.trim().isNotEmpty => word.trim(),
      _ => null,
    };

/// Shows the answers for [text] on the Look up page.
void lookUp(String text) {
  // Set anew, so that the same text works twice.
  linkedWord.value = null;
  linkedWord.value = text;
}

/// Puts the word looked up in the address of the page, so it can be shared or
/// kept as a bookmark. Without a word, the address is that of the app.
void showInAddress(String? word) => SystemNavigator.routeInformationUpdated(
    uri: word == null ? Uri(path: '/') : Uri(pathSegments: ['', 'word', word]),
    replace: true);

/// Follows a link opened while the app is running.
class LinkObserver with WidgetsBindingObserver {
  @override
  Future<bool> didPushRouteInformation(RouteInformation route) async {
    // Set anew, so that the same link works twice.
    linkedWord.value = null;
    linkedWord.value = wordInLink(route.uri);
    return true;
  }
}

/// The script words are shown in: a key of [scripts].
final chosenScript = ValueNotifier('arabic');

/// What was looked up lately, newest first.
final recent = ValueNotifier<List<String>>(const []);

/// The dictionary words starred by the reader, newest first.
final saved = ValueNotifier<List<String>>(const []);

void toggleSaved(String lemma) => saved.value = saved.value.contains(lemma)
    ? [...saved.value.where((word) => word != lemma)]
    : [lemma, ...saved.value];

void rememberLookup(String text) => recent.value =
    [text, ...recent.value.where((t) => t != text)].take(12).toList();

SharedPreferences? _kept;
var _keepingChoices = false;

void _saveChoice(Future<bool> Function(SharedPreferences) write) {
  final kept = _kept;
  if (kept != null) unawaited(write(kept).catchError((_) => false));
}

/// Brings back the script, text size and words of last time, and keeps new ones.
/// Where the browser allows no storage, the usual ones are used.
Future<void> rememberChoices() async {
  try {
    final kept = _kept = await SharedPreferences.getInstance();
    final script = kept.getString('script'), size = kept.getDouble('textSize');
    ownText.value = kept.getString('ownText') ?? '';
    saved.value = kept.getStringList('saved') ?? const [];
    meaningsShown.value = kept.getBool('meaningsShown') ?? false;
    recent.value = kept.getStringList('recent') ?? const [];
    if (scripts.containsKey(script)) chosenScript.value = script!;
    if (_textSizes.contains(size)) textSize.value = size!;
    if (!_keepingChoices) {
      _keepingChoices = true;
      ownText.addListener(
          () => _saveChoice((p) => p.setString('ownText', ownText.value)));
      meaningsShown.addListener(() =>
          _saveChoice((p) => p.setBool('meaningsShown', meaningsShown.value)));
      saved.addListener(
          () => _saveChoice((p) => p.setStringList('saved', saved.value)));
      recent.addListener(
          () => _saveChoice((p) => p.setStringList('recent', recent.value)));
      chosenScript.addListener(
          () => _saveChoice((p) => p.setString('script', chosenScript.value)));
      textSize.addListener(
          () => _saveChoice((p) => p.setDouble('textSize', textSize.value)));
    }
  } catch (error) {
    debugPrint('Choices are not kept: $error');
  }
}

const _ink = Color(0xFF17414B);
const _apricot = Color(0xFFE08A3C);

/// The same colour dark enough for text on a light page.
const _burntApricot = Color(0xFF9A4F0B);

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  ThemeData _theme(Brightness brightness) => ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: _ink,
            tertiary: brightness == Brightness.light ? _burntApricot : _apricot,
            brightness: brightness),
        fontFamily: 'NotoSans',
        fontFamilyFallback: const ['NotoNaskhArabic'],
      );

  static Route<void> _home() =>
      MaterialPageRoute<void>(builder: (_) => const Home());

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Uyghur dictionary demo',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        // The address names a word, not a page of its own.
        onGenerateInitialRoutes: (_) => [_home()],
        onGenerateRoute: (_) => _home(),
      );
}

/// How large the text is, as a multiple of the usual size.
final textSize = ValueNotifier(1.0);
const _textSizes = [.8, .9, 1.0, 1.15, 1.3, 1.5, 1.75, 2.0];

/// Shows its child at the chosen text size, on top of the device's own setting.
class SizedText extends StatelessWidget {
  const SizedText({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: textSize,
        builder: (context, size, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(
                  MediaQuery.textScalerOf(context).scale(1) * size)),
          child: child,
        ),
      );
}

/// A button that opens smaller and larger controls, which stay open while used.
class _TextSizeButton extends StatelessWidget {
  const _TextSizeButton();

  @override
  Widget build(BuildContext context) => MenuAnchor(
        builder: (_, menu, __) => IconButton(
          tooltip: 'Text size',
          icon: const Icon(Icons.format_size),
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
        menuChildren: [
          ValueListenableBuilder(
            valueListenable: textSize,
            builder: (context, size, _) {
              final at = _textSizes.indexOf(size);
              void choose(int i) => textSize.value = _textSizes[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Smaller text',
                    icon: const Icon(Icons.remove),
                    onPressed: at == 0 ? null : () => choose(at - 1),
                  ),
                  SizedBox(
                      width: 64,
                      child: Text('${(size * 100).round()}%',
                          textAlign: TextAlign.center)),
                  IconButton(
                    tooltip: 'Larger text',
                    icon: const Icon(Icons.add),
                    onPressed: at == _textSizes.length - 1
                        ? null
                        : () => choose(at + 1),
                  ),
                ]),
              );
            },
          ),
        ],
      );
}

/// The Uyghur ending of a name in Latin letters: the نى of Kevinنى.
final _afterLatin = RegExp('(?<=[A-Za-z])[\u0600-\u06ff]+');

/// A word in Arabic letters, written in another script.
String inScript(String word, String script) {
  if (script == 'arabic') return word;
  String written(String text) => uyghur.convert(text, script, from: 'arabic');
  return written(
      word.replaceAllMapped(_afterLatin, (ending) => written(ending[0]!)));
}

/// Which way a text of one's own runs, by its first letter: Uyghur in Arabic
/// script from right to left, so that the cursor stands where one writes.
TextDirection directionOf(String text) {
  final letter = RegExp(r'\p{L}', unicode: true).firstMatch(text)?[0];
  return letter != null &&
          RegExp('[\u0600-\u06ff\ufb50-\ufdff\ufe70-\ufeff]').hasMatch(letter)
      ? TextDirection.rtl
      : TextDirection.ltr;
}

/// A word or text in the chosen script, set right to left when Arabic.
class Uyghur extends StatelessWidget {
  const Uyghur(this.text, this.script,
      {super.key, this.size = 20, this.weight, this.color});

  final String text, script;
  final double size;
  final FontWeight? weight;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
        inScript(text, script),
        textDirection:
            script == 'arabic' ? TextDirection.rtl : TextDirection.ltr,
        style: uyghurStyle(script, size)
            .copyWith(fontWeight: weight, color: color),
      );
}

TextStyle uyghurStyle(String script, double size) => TextStyle(
      fontFamily: script == 'arabic' ? 'NotoNaskhArabic' : 'NotoSans',
      fontSize: script == 'arabic' ? size * 1.15 : size,
      height: script == 'arabic' ? 1.8 : 1.5,
    );

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String get _script => chosenScript.value;
  late var _tab = linkedWord.value == null ? 0 : 1;

  /// The word list is made when it is first opened, not when the app starts.
  var _browsed = false;

  @override
  void initState() {
    super.initState();
    linkedWord.addListener(_follow);
  }

  @override
  void dispose() {
    linkedWord.removeListener(_follow);
    super.dispose();
  }

  static const _browse = 3;

  void _open(int tab) {
    if (tab != 1) showInAddress(null);
    setState(() {
      _tab = tab;
      _browsed = _browsed || tab == _browse;
    });
  }

  void _follow() {
    if (linkedWord.value == null) return;
    // A pop-up would cover the word asked for.
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _tab = 1);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const FittedBox(
              fit: BoxFit.scaleDown, child: Text('Uyghur dictionary')),
          actions: [
            // Browse has its own, for the words listed there.
            if (_tab != _browse)
              IconButton(
                tooltip: 'Random word',
                icon: const Icon(Icons.casino_outlined),
                onPressed: () => showRandomWord(context, _script),
              ),
            PopupMenuButton<String>(
              tooltip: 'Choose a script',
              initialValue: _script,
              onSelected: (value) => setState(() => chosenScript.value = value),
              itemBuilder: (_) => [
                for (final MapEntry(:key, :value) in scripts.entries)
                  PopupMenuItem(value: key, child: Text(value)),
              ],
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: Row(children: [
                  // A phone has room for one word: "Latin", not "Latin (ULY)".
                  if (MediaQuery.sizeOf(context).width >= 480) ...[
                    const Icon(Icons.translate, size: 20),
                    const SizedBox(width: 8),
                    Text(scripts[_script]!),
                  ] else
                    Text(scripts[_script]!.split(RegExp('[ -]')).first),
                  const Icon(Icons.arrow_drop_down),
                ]),
              ),
            ),
            const _TextSizeButton(),
            IconButton(
              tooltip: 'About',
              icon: const Icon(Icons.info_outline),
              onPressed: () => showAboutDialog(
                context: context,
                applicationName: 'Uyghur dictionary demo',
                children: const [SelectableText(_about)],
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: SizedText(
                child: IndexedStack(index: _tab, children: [
                  ReadPage(script: _script),
                  LookupPage(script: _script, active: _tab == 1),
                  FormsPage(script: _script),
                  _browsed ? BrowsePage(script: _script) : const SizedBox(),
                ]),
              ),
            ),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _open,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.menu_book), label: 'Read'),
            NavigationDestination(icon: Icon(Icons.search), label: 'Look up'),
            NavigationDestination(icon: Icon(Icons.table_rows), label: 'Forms'),
            NavigationDestination(
                icon: Icon(Icons.sort_by_alpha), label: 'Browse'),
          ],
        ),
      );
}

const _about = '''
The proverbs were taken down by Albert von Le Coq near Turfan in 1905 and printed in 1911 (Sprichwörter und Lieder aus der Gegend von Turfan, public domain). The modern spelling and English translations are by Interlinear (kealist), CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/. The word-by-word glosses were left out here.

The dictionary's code is MIT and its word data CC BY-SA 4.0. The words come from the Uyghur Headword Lists by UyghurReferenceTexts (CC BY 4.0), Wiktionary (CC BY-SA 4.0) and the Uyghur UDT treebank (CC BY-SA 4.0), combined and changed here.

Many English meanings were written for this project and have not been checked by a Uyghur speaker.

Source: https://github.com/kealist/uyghur-dictionary''';

/// The proverbs. Tapping a word explains it.
class ReadPage extends StatefulWidget {
  const ReadPage({super.key, required this.script});

  final String script;

  @override
  State<ReadPage> createState() => _ReadPageState();
}

class _ReadPageState extends State<ReadPage> {
  final Future<List<dynamic>> _proverbs = rootBundle
      .loadString('assets/proverbs.json')
      .then((text) => jsonDecode(text) as List<dynamic>);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _proverbs,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
                child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Could not load the proverbs.'),
            ));
          }
          final proverbs = snapshot.data;
          if (proverbs == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return SelectablePage(children: [
            Text(
                'Thirty proverbs from Turfan, written down in 1905. '
                'Tap any word to see what it means and how it is built.',
                style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 8),
            ValueListenableBuilder(
              valueListenable: meaningsShown,
              builder: (context, shown, _) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Meanings under each word'),
                value: shown,
                onChanged: (value) => meaningsShown.value = value,
              ),
            ),
            const SizedBox(height: 8),
            OwnText(widget.script),
            for (final proverb in proverbs) ...[
              const Divider(height: 36),
              _Proverb(
                text: proverb['text'] as String,
                translation: proverb['translation'] as String,
                words: (proverb['words'] as Map?)?.cast<String, String>() ??
                    const {},
                script: widget.script,
              ),
            ],
          ]);
        },
      );
}

/// Whether each word on the Read page has its meaning under it.
final meaningsShown = ValueNotifier(false);

/// A text of the reader's own, kept for next time.
final ownText = ValueNotifier('');

/// [text] in Arabic script, or nothing if it is not mostly Uyghur.
String? asUyghurText(String text) {
  final written = uyghur.convert(text, 'arabic');
  final words = uyghur.analyzeText(written);
  final known = words.where((word) => word.readings.isNotEmpty).length;
  return words.isNotEmpty && known * 2 >= words.length ? written : null;
}

/// A place to paste a text, which then reads like the proverbs.
class OwnText extends StatefulWidget {
  const OwnText(this.script, {super.key});

  final String script;

  @override
  State<OwnText> createState() => _OwnTextState();
}

class _OwnTextState extends State<OwnText> {
  final _field = TextEditingController(text: ownText.value);
  late var _open = ownText.value.isNotEmpty;
  late var _written = asUyghurText(ownText.value);
  Timer? _pause;

  void _changed(String text) {
    _pause?.cancel();
    // A long text is only read when typing or pasting is done.
    _pause = Timer(const Duration(milliseconds: 400), () {
      ownText.value = text.trim();
      setState(() => _written = asUyghurText(ownText.value));
    });
  }

  @override
  void dispose() {
    _pause?.cancel();
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_open) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.edit_note),
          label: const Text('Read a text of your own'),
          onPressed: () => setState(() => _open = true),
        ),
      );
    }
    final written = _written;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListenableBuilder(
        listenable: _field,
        builder: (context, _) => TextField(
          controller: _field,
          textDirection: directionOf(_field.text),
          onChanged: _changed,
          autocorrect: false,
          minLines: 2,
          maxLines: 6,
          style: const TextStyle(fontSize: 18),
          decoration: InputDecoration(
            labelText: 'Your text, in any Uyghur script',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: 'Remove the text',
              icon: const Icon(Icons.close),
              onPressed: () {
                _pause?.cancel();
                _field.clear();
                ownText.value = '';
                setState(() {
                  _written = null;
                  _open = false;
                });
              },
            ),
          ),
        ),
      ),
      if (written != null) ...[
        const SizedBox(height: 16),
        ReadingText(written, widget.script, key: ValueKey(written)),
      ] else if (ownText.value.isNotEmpty) ...[
        const SizedBox(height: 8),
        const Text('Most of these words are not in the dictionary. '
            'Is the text in Uyghur?'),
      ],
    ]);
  }
}

class _Proverb extends StatelessWidget {
  const _Proverb(
      {required this.text,
      required this.translation,
      required this.words,
      required this.script});

  final String text, translation, script;

  /// The dictionary word meant here, where another also fits: سال is “put”, not “raft”.
  final Map<String, String> words;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ReadingText(text, script, words: words),
        const SizedBox(height: 8),
        Text(translation, style: Theme.of(context).textTheme.bodyMedium),
      ]);
}

/// A text to read, plain or with the meaning under each word.
class ReadingText extends StatelessWidget {
  const ReadingText(this.text, this.script, {super.key, this.words = const {}});

  final String text, script;
  final Map<String, String> words;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: meaningsShown,
      builder: (context, shown, _) => shown
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final line in text.split('\n'))
                if (line.trim().isNotEmpty)
                  Interlinear(line, uyghur.analyzeText(line), script,
                      meant: words),
            ])
          : TappableText(text, script, words: words));
}

/// A text in Arabic script, shown in the chosen one. Tapping a word explains it.
class TappableText extends StatefulWidget {
  const TappableText(this.text, this.script,
      {super.key, this.words = const {}});

  final String text, script;

  /// The dictionary word meant, for a word that also fits another.
  final Map<String, String> words;

  @override
  State<TappableText> createState() => _TappableTextState();
}

class _TappableTextState extends State<TappableText> {
  late List<TextWord> _words;
  late List<TapGestureRecognizer> _taps;

  @override
  void initState() {
    super.initState();
    _initText();
  }

  void _initText() {
    _words = uyghur.analyzeText(widget.text);
    _taps = [
      for (final word in _words)
        TapGestureRecognizer()..onTap = () => _explain(word),
    ];
  }

  void _disposeTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
  }

  @override
  void didUpdateWidget(TappableText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _disposeTaps();
      _initText();
    }
  }

  @override
  void dispose() {
    _disposeTaps();
    super.dispose();
  }

  void _explain(TextWord word) => showWord(context, word.text, widget.script,
      meant: widget.words[word.text], readings: word.readings);

  @override
  Widget build(BuildContext context) {
    final arabic = widget.script == 'arabic';
    String written(int start, int end) {
      final part = widget.text.substring(start, end);
      return arabic
          ? part
          : uyghur.convert(part, widget.script, from: 'arabic');
    }

    var end = 0;
    return Text.rich(
        TextSpan(children: [
          for (final (i, word) in _words.indexed) ...[
            TextSpan(text: written(end, word.start)),
            TextSpan(
              text: written(word.start, end = word.start + word.text.length),
              recognizer: _taps[i],
              mouseCursor: SystemMouseCursors.click,
            ),
          ],
          TextSpan(text: written(end, widget.text.length)),
        ]),
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
        style: uyghurStyle(widget.script, 24));
  }
}

/// Opens a pop-up that explains a word, with its forms if [forms] is set.
void showWord(BuildContext context, String word, String script,
        {String? meant, bool forms = false, List<Reading>? readings}) =>
    showWordSheet(
        context,
        (_) => WordDetails(word, script,
            meant: meant, forms: forms, readings: readings));

void showWordSheet(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
          maxWidth: 760, maxHeight: MediaQuery.sizeOf(context).height * .75),
      builder: builder,
    );

/// All there is to say about a word, as the scrolling contents of a pop-up.
class WordDetails extends StatelessWidget {
  const WordDetails(this.word, this.script,
      {super.key, this.meant, this.forms = false, this.readings});

  final String word, script;
  final String? meant;

  /// Those the whole text gave, which know the words beside this one.
  final List<Reading>? readings;
  final bool forms;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: SelectionArea(
            child: SelectableTextArea(
                child: SizedText(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
              // The entry of a dictionary word begins with the word itself.
              if (!forms ||
                  uyghur.lookup(word).every((e) => e.lemma != word)) ...[
                _TappedWord(word, script),
                const SizedBox(height: 12),
              ],
              Readings(
                  word: word,
                  script: script,
                  meant: meant,
                  linked: !forms,
                  readings: readings),
              if (forms) ...[
                const SizedBox(height: 28),
                ...formTables(context, word, script, entry: true),
              ],
            ])))),
      );
}

/// The word as it stands in the text, with how it sounds.
class _TappedWord extends StatelessWidget {
  const _TappedWord(this.word, this.script);

  final String word, script;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(children: [
      Uyghur(word, script, size: 32, weight: FontWeight.w700),
      if (script != 'ipa')
        Text(
            [
              if (script == 'arabic')
                uyghur.convert(word, 'latin', from: 'arabic'),
              '[${uyghur.convert(word, 'ipa', from: 'arabic')}]',
            ].join('  '),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    ]);
  }
}

/// A dictionary word that fits what was typed, with its senses and its form.
class WordMatch {
  WordMatch(this.lemma, this.latin, this.written, this.tags, this.steps,
      this.stepTags);

  final String lemma, latin;

  /// The word as typed, in Arabic script: kordum is كۆردۈم when it means “I saw”.
  final String written;
  final List<String> tags, steps;
  final List<List<String>> stepTags;
  final senses = <Entry>[];

  bool get _explained => senses.any((e) => e.meanings.isNotEmpty);

  /// The meaning in a word or two, for a line under the word.
  String? get short {
    // بار and يوق are what "there is" and "there is not" are said with.
    if (tags.isEmpty && lemma == 'بار') return 'there is';
    if (tags.isEmpty && lemma == 'يوق') return 'there is not';
    final said = gloss ?? senses.expand((e) => e.meanings).firstOrNull ?? '';
    // "I have, will have a headache" is short for "I have a headache".
    final now = said.replaceFirstMapped(
        _later,
        (match) => match[2] == null || match[3] == 'be'
            ? '${match[1]}${match[4]}'
            : '${match[1]} ${match[3]}${match[4]}');
    // ئۇ is "she" and "it" as well.
    final brief = now
        .replaceAll(_aside, '')
        .trim()
        .replaceFirst(RegExp(r'^he$'), 'he/she/it')
        .replaceFirst(RegExp(r'\bhim$'), 'him/her/it');
    return said.isEmpty
        ? null
        : brief.isEmpty
            ? said
            : brief;
  }

  /// How a form in a loose spelling is usually written: كىتابلارنى for كىتاپلارنى.
  late final String? usual = _usual();

  String? _usual() {
    if (!tags.contains('old-spelling')) return null;
    final endings = [...tags]..remove('old-spelling');
    if (endings.isEmpty) return null;
    final Entry(:stem, :pos) = senses.first;
    final form = (pos == 'verb'
            ? uyghur.conjugate(stem, endings)
            : uyghur.decline(stem, endings))
        .firstOrNull;
    return form == written ? null : form;
  }

  /// What the whole form means, "he/she/it wrote", when that can be said shortly.
  String? get gloss => [
        for (final e in senses) glossOf(e.pos, e.meanings, tags, lemma: e.lemma)
      ].nonNulls.firstOrNull;
}

final _later = RegExp(r'^(.*?), will (not )?(\S+)(.*)$');
final _aside = RegExp(r' *\([^)]*\)|[;,].*');

final _read = <String, List<Reading>>{};

/// The readings of a word, remembered: a page asks for the same word many times.
List<Reading> read(String word) {
  if (_read.length > 500) _read.clear();
  return _read[word] ??= _readAnew(word);
}

final _found = <String, List<Entry>>{};

/// The words of an English phrase that the dictionary has nothing for. "Wherever" has no
/// answer alone, but [answers] may have it in "wherever you go".
List<String> missingIn(String typed, [List<Entry> answers = const []]) => [
      if (uyghur.inFull(typed) case final text when text.trim().contains(' '))
        for (final word in {...text.split(RegExp(r'[^A-Za-z\u2019\x27]+'))})
          if (word.length > 2 &&
              word.toLowerCase() != 'cannot' &&
              !word.contains(RegExp(r'[\u2019\x27]')) &&
              searchFor(word).isEmpty &&
              // A name that no entry has is kept as it was typed: مەن Adam.
              !answers.any((e) =>
                  // "Consists" is no word of its own, but "it consists" is answered.
                  e.meanings.any((meaning) => meaning
                      .toLowerCase()
                      .split(RegExp(r'[^a-z\u2019\x27]+'))
                      .contains(word.toLowerCase())) ||
                  e.stem.toLowerCase() == word.toLowerCase()))
            word,
    ];

/// Whether a phrase was answered part by part: two answers mean different words of it.
bool _isWordByWord(String text, List<Entry> english) {
  if (!text.contains(' ')) return false;
  List<String> starts(String text) => [
        for (final word in text.toLowerCase().split(RegExp('[^a-z]+')))
          if (word.length > 2) word.substring(0, 3),
      ];
  final typed = starts(text).toSet();
  final shared = [
    for (final entry in english)
      if (typed.intersection(entry.meanings.expand(starts).toSet())
          case final words when words.isNotEmpty)
        words,
  ];
  return shared
      .any((one) => shared.any((other) => one.intersection(other).isEmpty));
}

/// Where a sentence ends, and "hello" before one, as the dictionary has it.
final sentenceEnds = [
  for (final end in const [
    r"""(?<=[.?!])(?<!\b(?:mr|mrs|ms|dr|st|vs|[a-z])\.) +(?=[a-z"'])""",
    r"""(?<=^(?:hello|hello there|hi|hi there|hey|yes|yeah|no|ok|okay|wow|of course|good morning|good evening|good night|good day|thank you|thanks|fine|i am fine|i'm fine|my friend|my dear|mother|father|mom|mum|dad|teacher|doctor|sir)), +(?!thank|and (?!you))|(?<=[a-z ]{4}), +(?=(?:my friend|thank you|thanks|goodbye|bye|teacher|mother|father|doctor)[.!]*$)"""
  ])
    RegExp(end, caseSensitive: false)
];

/// The dictionary's one answer for the whole of a sentence, which it gives among others.
Entry? _wholeOf(String sentence) {
  final said = sentence.replaceAll(RegExp(r'[.?!]+$'), '');
  final among = searchFor('hello! $said');
  return among.length == 2 ? among[1] : null;
}

/// "Hello! Where are you from?": each sentence in Uyghur, with the signs between them.
String? _together(List<String> sentences) {
  final said = <String>[];
  for (final (i, sentence) in sentences.indexed) {
    final answers = searchFor(sentence);
    if (answers.isEmpty || missingIn(sentence, answers).isNotEmpty) return null;
    final uyghur = answers.length == 1
        ? _saysWho(sentence, answers[0].lemma)
        : sentenceShown(sentence, answers) ?? _wholeOf(sentence)?.lemma;
    if (uyghur == null) return null;
    final sign = switch (sentence[sentence.length - 1]) {
      '?' => '؟',
      '.' => '.',
      '!' => '!',
      _ => i < sentences.length - 1 ? '،' : ''
    };
    said.add(uyghur.endsWith(sign) ? uyghur : '$uyghur$sign');
  }
  return said.join(' ');
}

/// The whole sentence in Uyghur that is shown above the answers for its parts, or null.
String? sentenceShown(String typed, List<Entry> english) {
  final also = _asAlso(typed, english);
  if (also != null) return also;
  final framed = _asFramed(typed, english);
  if (framed != null) return framed;
  final said = _sentenceShown(typed, english) ?? _asBeside(typed, english);
  if (said != null) {
    // "I think Tom is at home" is توم ئۆيدە دەپ ئويلايمەن.
    final known = said.replaceFirst(
        RegExp(r'(?<=.) مەن (?=(?:بىلىمەن|بىلمەيمەن)$)'), ' ');
    final thought = _thinks.hasMatch(typed.trim()) && !said.contains('دەپ')
        ? said.replaceFirst(RegExp(r' ئويلايمەن$'), ' دەپ ئويلايمەن')
        : known;
    // "He said he was ill" is ئۇ ئۆزىنىڭ كېسەل ئىكەنلىكىنى ئېيتتى.
    if (_ofHimself.hasMatch(typed.trim())) {
      final own = thought
          .replaceFirst(RegExp('(?<=^| )ئۇنىڭ '), 'ئۆزىنىڭ ')
          .replaceFirst(RegExp('(?<=^| )ئۇلارنىڭ '), 'ئۆزلىرىنىڭ ')
          .replaceFirst(RegExp('(?<=^| )مېنىڭ '), 'ئۆزۈمنىڭ ');
      return _saysWho(typed, own);
    }
    // "I think he is a teacher" is ئۇ ئوقۇتقۇچى دەپ ئويلايمەن.
    final hopes = _hopes.firstMatch(typed.trim());
    final end =
        RegExp(r' دەپ (?:ئويلايمەن|ئۈمىد قىلىمەن)$').firstMatch(thought);
    if (hopes != null && end != null) {
      return '${_saysWho(hopes[1]!, thought.substring(0, end.start))}${end[0]}';
    }
    return _saysWhoElse(typed, _saysWho(typed, thought));
  }
  // "He is stubborn" has one answer, which does not say who.
  if (english.length != 1 || missingIn(typed, english).isNotEmpty) return null;
  final one = english.first.lemma, whole = _saysWho(typed, one);
  return whole == one ? null : whole;
}

final _alsoOf = RegExp(
    r'^(?!.*\b(?:and|but|because|if|when|or|only|not also)\b)([^,;]+?)(?:,? (?:too|also|as well)| also ([^,;]+?))([.?!]*)$',
    caseSensitive: false);
final _alsoSaid = RegExp(r' (?:too|also|as well)$');

/// "My brother came too": what "my brother came" is, with مۇ on my brother.
String? _asAlso(String typed, List<Entry> english) {
  final found = _alsoOf.firstMatch(typed.trim());
  if (found == null) return null;
  final part = english
      .where((e) =>
          e.lemma.contains('مۇ') &&
          _alsoSaid.hasMatch(e.meanings.firstOrNull ?? ''))
      .firstOrNull;
  if (part == null || missingIn(typed, english).isNotEmpty) return null;
  final rest = found[2] == null ? found[1]! : '${found[1]} ${found[2]}';
  final plain = _together(['$rest${found[3]}']);
  if (plain == null) return null;
  final words = part.lemma.split(' ');
  final marked =
      words.take(words.indexWhere((word) => word.endsWith('مۇ')) + 1).join(' ');
  String also(String one) =>
      '${one.replaceFirst(RegExp(r'(?<=..)[اە]$'), 'ى')}مۇ';
  final said = plain.split(' '), size = marked.split(' ').length;
  for (var i = 0; i + size <= said.length; i++) {
    if (also(said.skip(i).take(size).join(' ')) != marked) continue;
    return [...said.take(i), marked, ...said.skip(i + size)].join(' ');
  }
  return part.pos == 'pronoun' && size == 1 ? '$marked $plain' : null;
}

final _seems = RegExp(
    r'^(?:it )?(?:seems|looks|sounds|appears)(?: like| that| as if| as though)? (.+)$',
    caseSensitive: false);
final _onlyThere = RegExp(r'^(there (?:is|are|was|were)) (only|one) (.+)$',
    caseSensitive: false);
final _thinks = RegExp(r'^I think (?:that )?(.+)$', caseSensitive: false);
final _ofHimself = RegExp(
    r'^(he|she|they|I) (?:said|told (?:me|you|him|her|us|them)) (?:that )?\1 ',
    caseSensitive: false);
final _hopes = RegExp(
    r'^I (?:think|hope) (?:that )?((?:he|she|they)\b.+?)[.!]*$',
    caseSensitive: false);
final _honestly = RegExp(r'^(?:to be honest|honestly|after all),? (.+)$',
    caseSensitive: false);
final _in = RegExp(r'[دت][اە]$');

final _howVery = RegExp(r'^how ([a-z]+) (.+) (is|are|was|were|am)[.!]*$',
    caseSensitive: false);
final _twoOfThem = RegExp(
    r'^(?!.*\b(?:has|have|had)\b)(.+) (an?|the) ([a-z]+) ([a-z]+) and (?:an?|the) ([a-z]+) \4([.!?]*)$',
    caseSensitive: false);

/// "I bought a red apple and a green apple": قىزىل ۋە يېشىل ئالما سېتىۋالدىم.
String? _twoKinds(RegExpMatch found) {
  String? of(String kind) =>
      _together(['${found[1]} ${found[2]} $kind ${found[4]}${found[6]}']);
  final one = of(found[3]!)?.split(' '), other = of(found[5]!)?.split(' ');
  if (one == null || other == null || one.length != other.length) return null;
  final differ = [
    for (var i = 0; i < one.length; i++)
      if (one[i] != other[i]) i
  ];
  if (differ.length != 1) return null;
  final at = differ.single;
  return [...one.take(at + 1), 'ۋە', ...other.skip(at)].join(' ');
}

/// A whole sentence with something said about it: "it seems that he came" is
/// قارىغاندا ئۇ كەلدى, "there are only books on the shelf" تەكچىدە پەقەت كىتابلار بار.
String? _asFramed(String typed, List<Entry> english) {
  final text = typed.trim();
  if (english.length < 2 || missingIn(text, english).isNotEmpty) return null;
  final lemma = english.first.lemma;
  final after = switch (lemma) {
    'قارىغاندا' => _seems,
    'راستىنى ئېيتسام' || 'نېمىلا دېگەنبىلەن' => _honestly,
    _ => null
  }
      ?.firstMatch(text);
  if (after != null) {
    final said = _together([after[1]!]);
    return said == null
        ? null
        : '$lemma${lemma.contains(' ') ? '،' : ''} $said';
  }
  // "The girl standing near the door is my friend" goes as the one sitting there.
  final standing = _whoStands.firstMatch(text);
  if (standing != null && lemma == 'تۇرغان') {
    final said = _together(['${standing[1]} sitting ${standing[2]}']);
    return said != null && said.contains('ئولتۇرۇۋاتقان')
        ? said.replaceFirst('ئولتۇرۇۋاتقان', lemma)
        : null;
  }
  // "It snows a lot here" is بۇ يەردە قار كۆپ ياغىدۇ: the word stands by what is done.
  final much = _aLot.firstMatch(text);
  if (much != null && english.any((e) => e.lemma == 'كۆپ')) {
    final does = english.where((e) => e.pos == 'verb').firstOrNull?.lemma;
    final said = _together(['${much[1]}${much[2]}']);
    if (does == null || said == null || !said.endsWith(does)) return null;
    final falls = RegExp('^(يامغۇر|قار) ').firstMatch(does)?[0] ?? '';
    final verb = does.substring(falls.length);
    return '${said.substring(0, said.length - verb.length)}كۆپ $verb';
  }
  // "Every child needs love" is ھەر بالىغا مۇھەببەت كېرەك.
  if (english.length == 3 &&
      lemma == 'ھەر' &&
      english[2].lemma.endsWith(' كېرەك')) {
    return english.map((e) => e.lemma).join(' ');
  }
  // "He came late to school" is ئۇ مەكتەپكە كەچ كەلدى: how stands by what is done.
  // "He used the box as a chair" is قۇتىنى ئورۇندۇق قىلىپ ئىشلەتتى.
  final used = _usedAs.firstMatch(text);
  if (used != null && english.last.lemma == 'قىلىپ') {
    final said = _together([used[1]!])?.split(' ');
    return said == null
        ? null
        : [
            ...said.take(said.length - 1),
            english[english.length - 2].lemma,
            'قىلىپ',
            said.last
          ].join(' ');
  }
  // "It often rains here" is بۇ يەردە دائىم يامغۇر ياغىدۇ.
  if (_oftenFalls.hasMatch(text) && english.first.pos == 'adverb') {
    final said = _sentenceShown(typed, english);
    final falls = said?.indexOf(RegExp('(يامغۇر|قار) ')) ?? -1;
    return falls > 0 && said!.startsWith('$lemma ')
        ? '${said.substring(lemma.length + 1, falls)}$lemma ${said.substring(falls)}'
        : null;
  }
  final manner = _howDone.firstMatch(text);
  if (manner != null) {
    final rest = '${manner[1]}${manner[4] ?? ''}', said = _together([rest]);
    // "He lives in Kashgar" has another verb than "he lives" alone.
    final does = [...english, ...searchFor(rest)]
        .where((e) => e.pos == 'verb' && (said?.endsWith(e.lemma) ?? false))
        .firstOrNull
        ?.lemma;
    if (does == null || rest.contains(' walk')) return null;
    return '${said!.substring(0, said.length - does.length)}'
        '${manner[2] != null ? 'بەك ' : ''}${_howWords[manner[3]!.toLowerCase()]} $does';
  }
  // "How beautiful this city is" is بۇ شەھەر نېمىدېگەن گۈزەل.
  final how = _howVery.firstMatch(text);
  if (how != null && lemma == 'نېمىدېگەن') {
    final said = _together(['${how[2]} ${how[3]} ${how[1]}'])?.split(' ');
    return said == null
        ? null
        : [...said.take(said.length - 1), lemma, said.last].join(' ');
  }
  // "Who did you give it to" is ئۇنى كىمگە بەردىڭىز.
  if (english.length == 3 &&
      lemma == 'كىمگە' &&
      english[1].pos == 'verb' &&
      english[2].lemma.endsWith('نى')) {
    return '${english[2].lemma} $lemma ${english[1].lemma}';
  }
  final twice = _twoOfThem.firstMatch(text);
  if (twice != null) return _twoKinds(twice);
  final only = _onlyThere.firstMatch(text);
  if (only != null && (lemma == 'پەقەت' || lemma == 'بىر')) {
    final there = only[2]!.toLowerCase() == 'one' ? 'a ' : '';
    final said = _together(['${only[1]} $there${only[3]}'])?.split(' ');
    if (said == null) return null;
    final at = said.indexWhere(_in.hasMatch) + 1;
    return [...said.take(at), lemma, ...said.skip(at)].join(' ');
  }
  return null;
}

final _usedAs =
    RegExp(r'^(.*\buse[sd]? .+?) as an? [a-z]+[.!]*$', caseSensitive: false);
final _oftenFalls = RegExp(
    r'^it (?:always|often|sometimes|never|usually|rarely) (?:rain|snow)s? ',
    caseSensitive: false);
final _whoStands = RegExp(
    r'^(the [a-z]+) standing (.+ (?:is|are|was|were) [^.?!]+)[.!]*$',
    caseSensitive: false);
const _howWords = {
  'late': 'كەچ', 'early': 'بالدۇر', 'fast': 'تېز', 'quickly': 'تېز', //
  'slowly': 'ئاستا', 'well': 'ياخشى', 'happily': 'خۇشال', 'little': 'ئاز'
};
final _howDone = RegExp(
    r'^((?:i|you|he|she|we|they|(?:my|your|his|her|our|their|the) [a-z]+) '
    r"(?:always |often |usually |never |sometimes )?(?!am |is |are |was |were |feel|felt|look|has |have |had |do|did|can|could|will|would)[a-z]+) "
    r'(very )?(late|early|fast|quickly|slowly|well|happily|(?<=very )little)'
    r'( (?:to|at|in|on|from|into|about|every|yesterday|today|last|this|here|there)\b[^,.?!]*)[.!]*$',
    caseSensitive: false);
final _aLot = RegExp(
    r'^([^,]+) a lot((?! (?:of|to|more|less|about)\b) [^,.?!]+)[.!]*$',
    caseSensitive: false);

final _besideFirst = RegExp(
    r'^(for example|but|oh|now|then|so|today|tomorrow|yesterday|of course),? (.+)$',
    caseSensitive: false);
final _besideLast = RegExp(
    r'^([^,]+?),? (now|today|tomorrow|yesterday)([.?!]*)$',
    caseSensitive: false);
final _ofSomebody = RegExp(
    r"^((?:he|she|it|this|that) (?:is|was)) ([A-Z][a-z]+)['’]s ([a-z]+)([.?!]*)$",
    caseSensitive: false);

final _besideComma = RegExp(r'^([^,]+), ([^,]+)$');
final _while = RegExp(r'^([^,]+) while [a-z]+ing [^,]+$', caseSensitive: false);
final _both =
    RegExp(r'^(.+) both ([a-z]+ and [a-z]+[.!]*)$', caseSensitive: false);
final _whatFor = RegExp(
    r"^(?:this|that) [a-z]+ is (?:for [^,]+|[a-z ]+['’]s)[.!]*$",
    caseSensitive: false);

/// What is in pieces only for a word beside it, or for how it is put: "but he is my
/// brother", "I do not need money now", "he is Tom's brother", "this is a Chinese book".
String? _asBeside(String typed, List<Entry> english) {
  const beside = {
    'for example': 'مەسىلەن،', 'but': 'لېكىن', 'oh': 'ۋاي،', 'now': 'ھازىر', //
    'then': 'ئاندىن', 'so': 'شۇڭا', 'today': 'بۈگۈن', 'tomorrow': 'ئەتە',
    'yesterday': 'تۈنۈگۈن', 'of course': 'ئەلۋەتتە،'
  };
  final text = typed.trim();
  if (english.length < 2 || missingIn(text, english).isNotEmpty) return null;
  final first = _besideFirst.firstMatch(text),
      last = _besideLast.firstMatch(text);
  if (first != null || last != null) {
    final rest = first != null ? first[2]! : '${last![1]}${last[3]}';
    final said = rest.contains(' ') ? _together([rest]) : null;
    return said == null
        ? null
        : '${beside[(first?[1] ?? last![2])!.toLowerCase()]} '
            '${said.replaceFirst(RegExp('^قېنى '), '')}';
  }
  final thinks = _thinks.firstMatch(text);
  if (thinks != null && english.first.lemma == 'ئويلايمەن') {
    final said = _together([thinks[1]!.replaceFirst(RegExp(r'[.!]+$'), '')]);
    return said == null ? null : '$said دەپ ئويلايمەن';
  }
  // "In any case, he is your brother"
  final comma = _besideComma.firstMatch(text);
  if (comma != null) {
    final before = english.first, rest = comma[2]!;
    final alone = const [
          'adverb',
          'interjection',
          'conjunction',
          'postposition'
        ].contains(before.pos) &&
        before.meanings.any((m) => m
            .toLowerCase()
            .split(RegExp(r'[,;] ?'))
            .contains(comma[1]!.toLowerCase()));
    final said = alone && rest.contains(' ') ? _together([rest]) : null;
    if (said != null) return '${before.lemma}، $said';
  }
  // "He chatted with me while drinking his tea"
  final doing = english
      .indexWhere((e) => (e.meanings.firstOrNull ?? '').startsWith('while '));
  final during = _while.firstMatch(text);
  if (during != null && doing > 0 && doing == english.length - 2) {
    final said = _together([during[1]!]);
    if (said != null) {
      return '${english.last.lemma} ${english[doing].lemma} '
          '${said.replaceFirst(RegExp('^ئۇ '), '')}';
    }
  }
  // "I like both tea and coffee"
  final both = _both.firstMatch(text);
  if (both != null) return _together(['${both[1]} ${both[2]}']);
  // "Tom is still at home"
  if (english.length == 3 &&
      english[1].lemma == 'تېخى' &&
      _in.hasMatch(english[2].lemma)) {
    return english.map((e) => e.lemma).join(' ');
  }
  // "My brother may be at home"
  if (english.length == 2 &&
      const ['noun', 'name'].contains(english[0].pos) &&
      RegExp(r' (مۇمكىن|كېرەك)$').hasMatch(english[1].lemma) &&
      RegExp(r'^[^,]+ (may|might|must) (not )?be ').hasMatch(text)) {
    return '${english[0].lemma} ${english[1].lemma}';
  }
  // "I speak English and Uyghur"
  if (english.length > 2 &&
      english.first.pos == 'verb' &&
      text.contains(' and ') &&
      english.skip(1).every((e) => e.pos == 'noun' && e.lemma.endsWith('چە'))) {
    final tongues = [for (final e in english.skip(1)) e.lemma];
    return '${tongues.take(tongues.length - 1).join('، ')} ۋە ${tongues.last} '
        '${english.first.lemma}';
  }
  // "Is your child a boy or a girl"
  if (english.length == 4 &&
      english[2].lemma == 'ياكى' &&
      english[1].lemma.endsWith('مۇ') &&
      english[3].lemma.endsWith('مۇ')) {
    return english.map((e) => e.lemma).join(' ');
  }
  // "This letter is for my mother", "this book is my father's"
  if (english.length == 3 &&
      _whatFor.hasMatch(text) &&
      RegExp(r'( ئۈچۈن|نىڭكى)$').hasMatch(english.last.lemma)) {
    return english.map((e) => e.lemma).join(' ');
  }
  final whose = _ofSomebody.firstMatch(text);
  if (whose != null) {
    return _together(['${whose[1]} the ${whose[3]} of ${whose[2]}${whose[4]}']);
  }
  // A Chinese book is one thing.
  for (var i = 0; i + 1 < english.length; i++) {
    final tongue = english[i], thing = english[i + 1];
    if (tongue.lemma.endsWith('چە') &&
        (tongue.meanings.firstOrNull ?? '').contains('anguage') &&
        thing.pos == 'noun') {
      final what = RegExp(r'\b(?:a|an|the) ([a-z]+) ([a-z]+)[.?!]*$',
              caseSensitive: false)
          .firstMatch(text);
      if (what == null) return null;
      return _sentenceShown(text, [
        ...english.take(i),
        Entry(
            pos: 'noun',
            lemma: '${tongue.lemma} ${thing.lemma}',
            latin: '${tongue.latin} ${thing.latin}',
            ipa: '${tongue.ipa} ${thing.ipa}',
            stem: thing.stem,
            meanings: ['${what[1]} ${what[2]}'],
            uncertain: false),
        ...english.skip(i + 2)
      ]);
    }
  }
  return null;
}

final _elseOf = RegExp(
    r"^\W*([a-z]+) [^,.?!]*,? (but|because) (i|you|he|she|we|they)\b[^,.?!]*[.!]*$",
    caseSensitive: false);

/// "I went, but he did not" has to say who did not: باردىم، لېكىن ئۇ بارمىدى.
String _saysWhoElse(String typed, String uyghur) {
  final found = _elseOf.firstMatch(typed);
  if (found == null) return uyghur;
  final who = found[3]!.toLowerCase();
  if (found[1]!.toLowerCase() == who) return uyghur;
  final joined = found[2]!.toLowerCase() == 'but' ? '، لېكىن ' : '، چۈنكى ';
  final halves = uyghur.split(joined);
  if (halves.length != 2) return uyghur;
  const people = {
    'i': ('مەن', 'مېنىڭ'), 'you': ('سىز', 'سىزنىڭ'), 'he': ('ئۇ', 'ئۇنىڭ'), //
    'she': ('ئۇ', 'ئۇنىڭ'), 'we': ('بىز', 'بىزنىڭ'),
    'they': ('ئۇلار', 'ئۇلارنىڭ')
  };
  final (does, has) = people[who]!;
  if (RegExp('(^| )($does|$has)( |\$)').hasMatch(halves[1])) return uyghur;
  final owns =
      RegExp(r'(^| )(بار|يوق|كېرەك)( ئىدى)?[.!]?$').hasMatch(halves[1]);
  return '${halves[0]}$joined${owns ? has : does} ${halves[1]}';
}

/// "I wonder where he lives": ئۇ قەيەردە ياشايدىكىن.
final _wondersOf = RegExp(
    r'^\W*i wonder (?:if|whether|(?:who|what|where|when|why|how)(?: [a-z]+)?) (he|she|they)\b',
    caseSensitive: false);

final _asksOf = RegExp(
    r"^\W*(?:(?:who|whom|what|where|when|why|how|which)(?: [a-z]+){0,2} )?"
    r"(?:is|are|was|were|do|does|did|has|have|had|will|can|could|would|should|must)(?:n['’]t)? "
    r"(he|she|they)\b",
    caseSensitive: false);

/// "He came" and "they came" are both كەلدى: who it was is said too, as people do,
/// ئۇ كەلدى and ئۇلار كەلدى.
String _saysWho(String typed, String uyghur) {
  // "He came", and "where does he live".
  final who = RegExp(r"^\W*(he|she|they)(['’][a-z]+)? ", caseSensitive: false)
          .firstMatch(typed) ??
      _asksOf.firstMatch(typed) ??
      _wondersOf.firstMatch(typed);
  if (who == null ||
      RegExp('^(ئۇ|ئۇلار|ئۇنىڭ|ئۇلارنىڭ|ئۇنىڭغا|ئۇلارغا) ').hasMatch(uyghur)) {
    return uyghur;
  }
  final they = who[1]!.toLowerCase() == 'they';
  final him = they ? 'ئۇلاردا ' : 'ئۇنىڭدا ';
  if (uyghur.contains(' $him')) return him + uyghur.replaceFirst(him, '');
  // "He went home although I was sick": what he did comes after the other clause.
  final clause = uyghur.indexOf('، ');
  if (clause > 0 &&
      RegExp(r' (when|before|after|although|though|if|while|as soon as|since) ')
          .hasMatch(typed.split(',').first)) {
    return '${uyghur.substring(0, clause + 2)}${they ? 'ئۇلار' : 'ئۇ'} '
        '${uyghur.substring(clause + 2)}';
  }
  // "He has a car" is ئۇنىڭ ماشىنىسى بار.
  final owns = RegExp(
              r"^\W*(he|she|they)( (has|have|had|does not have|do not have|did not have|doesn['’]t have|don['’]t have|didn['’]t have)|['’]s got) ",
              caseSensitive: false)
          .hasMatch(typed) ||
      RegExp(r"\b(do|does|did|has|have|had)(n['’]t)? (he|she|they)( still| even| also| ever)? (have|got)\b",
              caseSensitive: false)
          .hasMatch(typed);
  // "She broke her arm" is ئۇنىڭ قولى سۇندى, and "he has a headache" ئۇنىڭ بېشى ئاغرىيدۇ.
  final hurts = RegExp(
          '(^| )(قولى|پۇتى|بارمىقى|بۇرنى|چىشى|بېشى|قورسىقى|كۆزى|بېلى|گېلى|قۇلىقى|بىلىكى) (بەك |قاتتىق )?(سۇن|ئاغرى)[^ ]*\$')
      .hasMatch(uyghur);
  final has =
      owns && RegExp('(بار|يوق)(مۇ| ئىدى| ئىدىمۇ)?[.!؟]?\$').hasMatch(uyghur) ||
          RegExp('(ئاللېرگىيىسى) (بار|يوق)').hasMatch(uyghur) ||
          // "He wants to go" is ئۇنىڭ بارغۇسى بار.
          RegExp('[غقگك][ۇۈ]سى (بار|يوق)').hasMatch(uyghur);
  return has || hurts
      ? '${they ? 'ئۇلارنىڭ' : 'ئۇنىڭ'} $uyghur'
      : '${they ? 'ئۇلار' : 'ئۇ'} $uyghur';
}

String? _sentenceShown(String typed, List<Entry> english) {
  // "I want to know where she went" is said as "I don't know where she went" is.
  const wants = 'بىلگۈم بار', knows = 'مەن بىلمەيمەن';
  final wish = english.indexWhere((e) => e.lemma == wants);
  final wishes = RegExp(r'^\W*i want to know ', caseSensitive: false);
  if (wish >= 0 && english.length > 1 && wishes.hasMatch(typed)) {
    final own = english[wish];
    final said = _sentenceShown(typed.replaceFirst(wishes, "I don't know "), [
      ...english.take(wish),
      Entry(
          pos: own.pos,
          lemma: knows,
          latin: own.latin,
          ipa: own.ipa,
          stem: 'بىل',
          meanings: const ["I don't know"],
          uncertain: own.uncertain),
      ...english.skip(wish + 1)
    ]);
    return said?.replaceFirst(knows, wants);
  }
  // "Helen, come here"
  final called =
      RegExp(r'^\s*[A-Z][a-z]{2,}, ([^,]+ [^,]+)$').firstMatch(typed);
  if (called != null && english.length > 1 && english.first.pos == 'name') {
    final said = _together([called[1]!]);
    if (said != null) return '${english.first.lemma}، $said';
  }
  final text = uyghur.inFull(typed);
  for (final end in sentenceEnds) {
    final sentences = text.trim().split(end);
    if (sentences.length > 1) return _together(sentences);
  }
  if (!text.trim().contains(' ') || missingIn(text, english).isNotEmpty) {
    return null;
  }
  // "Too late" and "is not" have several answers, each for the whole of it.
  final asked = text.trim().toLowerCase();
  // "Lock the door" is to lock it, and then the command: the command is what is said.
  if (english.length == 2 &&
      english.every((entry) => entry.pos == 'verb') &&
      english[0].stem == english[1].stem &&
      english[0].meanings.first.startsWith('to ') &&
      !english[1].meanings.first.startsWith('to ')) {
    return english[1].lemma;
  }
  // "He suddenly left" is how and what: two parts, not two answers.
  final isHow = english.length == 2 &&
      english[0].pos == 'adverb' &&
      english[1].pos == 'verb' &&
      RegExp('^(i|you|he|she|it|we|they) ').hasMatch(asked);
  // "Who came" is who and what was done.
  final isWho = english.length == 2 &&
      const ['كىم', 'نېمە'].contains(english[0].lemma) &&
      english[1].pos == 'verb' &&
      RegExp('^(who|what) ').hasMatch(asked);
  if (english.length > 1 &&
      !isHow &&
      !isWho &&
      asked.split(' ').length < 4 &&
      !_isWordByWord(text, english) &&
      english.any((e) => e.meanings.any((m) => m.contains(asked)))) {
    return null;
  }
  // The order of a question does not hang on its mark.
  final ordered =
      inUyghurOrder(text.replaceFirst(RegExp(r'[\s.?!]+$'), ''), english);
  if (ordered != null) return ordered;
  // "I am from America and I live in Kashgar": two sentences in one.
  var clauses = text.trim().split(_andThey);
  if (clauses.length != 2) clauses = _twoClauses(text.trim());
  if (clauses.length != 2) {
    return _twoActions(text.trim(), english) ?? byRole(text, english);
  }
  // "He came and I left" has to say who: ئۇ كەلدى، مەن كەتتىم.
  const whom = {
    'i': 'مەن', 'you': 'سىز', 'he': 'ئۇ', 'she': 'ئۇ', 'it': 'ئۇ', //
    'we': 'بىز', 'they': 'ئۇلار'
  };
  final who = [
    for (final clause in clauses) clause.toLowerCase().split(' ').first
  ];
  final said = [
    for (final clause in clauses) _together([clause])
  ];
  if (said.contains(null)) return null;
  // "I want to go and he wants to stay" is مېنىڭ بارغۇم بار.
  const whose = {'i': 'مېنىڭ', 'you': 'سىزنىڭ', 'we': 'بىزنىڭ'};
  final wanted = RegExp('[غقگك][ۇۈ](م|ڭىز|مىز) (بار|يوق)');
  return [
    for (final (i, one) in said.indexed)
      who[0] == who[1] ||
              !whom.containsKey(who[i]) ||
              one!.startsWith(whom[who[i]]!)
          ? one!
          : '${wanted.hasMatch(one) ? whose[who[i]] ?? whom[who[i]] : whom[who[i]]} $one'
  ].join('، ');
}

/// "My sister made tea and told me not to worry": what one person did, and then did,
/// if the two together are all that was found.
String? _twoActions(String text, List<Entry> english) {
  final said = RegExp(
          r'^(i|you|he|she|we|they|(?:my|your|his|her|our|their|the) [a-z]+) (.+) and ([a-z]+ .+)$')
      .firstMatch(text.toLowerCase());
  if (said == null) return null;
  final who = said[1]!.contains(' ') ? 'he' : said[1]!;
  final clauses = ['${said[1]} ${said[2]}', '$who ${said[3]}'];
  final found = [for (final clause in clauses) searchFor(clause)];
  if (found.any((parts) => !parts.any((part) => part.pos == 'verb')) ||
      [for (final parts in found) ...parts.map((part) => part.lemma)]
              .join(' ') !=
          english.map((part) => part.lemma).join(' ')) {
    return null;
  }
  final ordered = [
    for (final (i, clause) in clauses.indexed)
      found[i].length == 1 ? found[i][0].lemma : inUyghurOrder(clause, found[i])
  ];
  return ordered.contains(null) ? null : ordered.join('، ');
}

/// "We sat by the fire and my grandfather told a story": where the second sentence begins
/// with somebody else, and has a verb of its own. Otherwise the text as it is.
List<String> _twoClauses(String text) {
  if (RegExp(
          r'^(if|when|after|before)\b|\b(that|think|say|says|said|know|knew|who)\b',
          caseSensitive: false)
      .hasMatch(text)) {
    return [text];
  }
  for (final match in _newClause.allMatches(text)) {
    final clauses = [text.substring(0, match.start), text.substring(match.end)];
    if (clauses.every((clause) =>
        RegExp(r'\b(am|is|are|was|were|have|has|had|thank)\b',
                caseSensitive: false)
            .hasMatch(clause) ||
        searchFor(clause).any((part) =>
            part.pos == 'verb' &&
            !RegExp(r'(ماق|مەك|لىق|لىك)$').hasMatch(part.lemma)))) {
      return clauses;
    }
  }
  return [text];
}

final _newClause = RegExp(
    r',? and (?=(?:my|your|his|her|our|their|the) [a-z]+ )|'
    r', (?=(?:i|you|he|she|it|we|they) [a-z]+)',
    caseSensitive: false);

final _andThey = RegExp(
    r'(?<=^(?:i|you|he|she|it|we|they|my|your|his|her|our|their|the) .+) and '
    r'(?=(?:i|you|he|she|it|we|they) [a-z]+)',
    caseSensitive: false);

/// The answers for an English text, remembered in the same way.
List<Entry> searchFor(String text) {
  if (_found.length > 500) _found.clear();
  return _found[text] ??= uyghur.search(text);
}

/// A word split by a stray space, such as قالغا ن, or at the end of a line is
/// only read as a text.
List<Reading> _readAnew(String word) {
  if (word.trim().contains(RegExp(r'\s'))) {
    final words = uyghur.analyzeText(word);
    if (words.length == 1 && words.first.readings.isNotEmpty) {
      return words.first.readings;
    }
  }
  return uyghur.analyze(word);
}

/// A suggested spelling as it can be shown. Two words that were typed as one, such as
/// كىتاب ئوقۇدۇم, are no entry, so each is shown by itself.
List<String> _asEntries(String close) => matchesFor(close).isNotEmpty
    ? [close]
    : [
        for (final part in close.split(' '))
          if (matchesFor(part).isNotEmpty) part,
      ];

/// One match per dictionary word, likeliest first. A word's noun and adjective
/// senses go together; its less likely grammar is left out.
/// In a text, [readings] are those the whole text gave.
List<WordMatch> matchesFor(String word, [List<Reading>? readings]) {
  final found = <String, WordMatch>{};
  for (final Reading(:entry, :tags, :steps, :stepTags, :before)
      in readings ?? read(word)) {
    WordMatch asRead() => WordMatch(
        entry.lemma,
        entry.latin,
        before.isEmpty ? steps.last : uyghur.convert(word, 'arabic'),
        tags,
        steps,
        stepTags);
    var match = found.putIfAbsent(entry.lemma, asRead);
    // "kordum" fits both the misprint كوردۇم and كۆردۈم: show the correct one.
    if (match.tags.contains('old-spelling') &&
        listEquals([...match.tags]..remove('old-spelling'), tags)) {
      match = found[entry.lemma] = asRead();
    }
    if (!listEquals(match.tags, tags)) continue;
    match.senses.add(entry);
  }
  final explained = found.values.where((match) => match._explained).toList();
  return explained.isEmpty ? found.values.take(1).toList() : explained;
}

/// Every dictionary word that fits what was typed, as one list. Tapping a row
/// opens how the form is built and how it is written in each script.
class Readings extends StatelessWidget {
  const Readings(
      {super.key,
      required this.word,
      required this.script,
      this.meant,
      this.linked = true,
      this.readings});

  final String word, script;
  final List<Reading>? readings;

  /// Whether each word leads to its table of forms.
  final bool linked;

  /// The dictionary word known to be meant, which then comes first.
  final String? meant;

  @override
  Widget build(BuildContext context) {
    var matches =
        matchesFor(word, (readings?.isEmpty ?? true) ? null : readings);
    if (meant != null) {
      matches = [
        ...matches.where((match) => match.lemma == meant),
        ...matches.where((match) => match.lemma != meant),
      ];
    }
    // A page about a dictionary word is not about what else it may be a form of.
    final itself = matches.where((match) => match.lemma == (meant ?? word));
    if (!linked && itself.isNotEmpty) matches = [itself.first];
    if (matches.isEmpty) {
      final words = uyghur.analyzeText(word);
      final known = words.where((w) => w.readings.isNotEmpty).length;
      return words.length > 1 && known * 2 >= words.length
          ? _WordByWord(words, script)
          : _NotFound(word, script);
    }
    return ResultList(
      title: matches.length == 1
          ? null
          : '${matches.length} words fit “$word”, likeliest first',
      children: [
        for (final match in matches)
          _MatchTile(match, script,
              key: ValueKey((word, match.lemma)),
              // Where the forms follow, they should be in view.
              open: matches.length == 1 && linked,
              linked: linked),
      ],
    );
  }
}

/// The likeliest match for each word of a text.
/// What a word says together with a form of a verb before it, where neither says it
/// alone: چېكىشكە بولمايدۇ "smoking is not allowed", كەلگەندىن كېيىن "after coming".
String? _builtWith(TextWord before, TextWord word) {
  final entry = word.readings.firstOrNull?.entry;
  final first = before.readings.firstOrNull;
  if (entry == null || first == null) return null;
  // بېرىش is "going", a noun of its own, and also a form of "to go".
  final doing = before.readings
      .where((one) => one.tags.contains('verbal-noun'))
      .firstOrNull
      ?.tags;
  final tags = first.entry.pos == 'verb' ? first.tags : const <String>[];
  final isDone = tags.contains('participle') && tags.contains('past');
  switch (entry.stem) {
    case 'كېرەك' || 'لازىم' when doing != null:
      return 'must, have to';
    case 'مۇمكىن' when doing != null:
      return 'may, might';
    case 'ئۈچۈن' when doing != null:
      return 'in order to do that';
    case 'ئۈچۈن' when isDone && tags.contains('having-or-being'):
      return 'because of that';
    case 'بۇرۇن' || 'ئىلگىرى' when doing?.last == 'ablative':
      return 'before doing that';
    case 'كېيىن' when isDone && tags.last == 'ablative':
      return 'after doing that';
    case 'ئىد' when isDone:
      return tags.contains('progressive') ? 'was doing' : 'had done';
    case 'بول' when doing?.last == 'dative':
      return 'whether that is allowed';
    case 'بول' when tags.contains('intention'):
      return 'to decide to do that';
    case 'بول' when isDone && tags.last == 'past':
      return word.readings.first.tags.contains('conditional')
          ? 'if that had been so'
          : null;
  }
  return null;
}

/// What a verb says together with the verb before it, if it may be its helper.
String? helpFrom(List<TextWord> words, int at) {
  Entry? verb(TextWord word) {
    final entry = word.readings.firstOrNull?.entry;
    return entry?.pos == 'verb' ? entry : null;
  }

  bool follows(int i) =>
      words[i].start == words[i - 1].start + words[i - 1].text.length + 1;
  String? ending(TextWord word) =>
      verb(word) == null ? null : word.readings.first.tags.lastOrNull;
  if (at == 0 || !follows(at)) return null;
  if (_builtWith(words[at - 1], words[at]) case final meaning?) {
    return 'With the verb before it: $meaning';
  }
  final helper = verb(words[at])?.stem;
  if (helper == null) return null;
  final before = ending(words[at - 1]);
  if (before == 'and-then') {
    final adds = helperVerbs[helper];
    return adds == null ? null : 'Or a helper for the verb before it: $adds';
  }
  if (helper != 'بول') return null;
  if (before == 'in-order-to') {
    return 'With the verb before it: whether that can be done';
  }
  // توي قىلغىلى ئىككى يىل بولدى: two years since marrying.
  for (var i = at - 1; i > 0 && i >= at - 3 && follows(i); i--) {
    if (verb(words[i]) != null) return null;
    if (ending(words[i - 1]) == 'in-order-to') {
      return 'With the verb in -ghili before it: how long it has been since';
    }
  }
  return null;
}

/// Whether the likeliest reading of a [word] is as the helper of the verb before it.
bool _isHelper(TextWord word) =>
    word.readings.firstOrNull?.entry.meanings.firstOrNull
        ?.contains('(after another verb)') ??
    false;

class _WordByWord extends StatelessWidget {
  const _WordByWord(this.words, this.script);

  final List<TextWord> words;
  final String script;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (words.length > 2) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('At a glance',
                style: Theme.of(context).textTheme.titleSmall),
          ),
          Interlinear(null, words, script),
          const SizedBox(height: 20),
        ],
        ResultList(
          title: 'Word by word, with the likeliest meaning of each',
          children: [
            for (final (i, word) in words.indexed)
              if (word.readings.isNotEmpty)
                _MatchTile(matchesFor(word.text, word.readings).first, script,
                    key: ValueKey((i, word.text)),
                    open: false,
                    showWritten: true,
                    // The meaning shown may say it already.
                    helped: i + 1 < words.length &&
                        _isHelper(words[i + 1]) &&
                        word.readings.first.tags.lastOrNull == 'and-then',
                    helps: _isHelper(word) ? null : helpFrom(words, i))
              else if (uyghur.suggest(word.text, most: 1).firstOrNull
                  case final close?)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Text('“${word.text}” is not in the dictionary. '
                        'Did you mean this?'),
                  ),
                  for (final part in {..._asEntries(close)})
                    _MatchTile(matchesFor(part).first, script,
                        key: ValueKey((i, part)),
                        open: false,
                        showWritten: true),
                ])
              else if (uyghur.guess(word.text) case final guess?)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Text('“${word.text}” is not in the dictionary. '
                        'It may be a name with endings:'),
                  ),
                  _MatchTile(matchesFor(word.text, [guess]).first, script,
                      key: ValueKey((i, word.text)), open: false),
                ])
              else
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('“${word.text}” is not in the dictionary.'),
                ),
          ],
        ),
      ]);
}

/// The [words] of a [text], each with a short meaning under it, as in a reader for
/// learners. A tap on a word tells the rest.
class Interlinear extends StatelessWidget {
  const Interlinear(this.text, this.words, this.script,
      {super.key, this.meant = const {}});

  /// The words with their marks: "سۇ،" and "«كىتاب»". Nothing leaves the marks out.
  final String? text;
  final List<TextWord> words;
  final String script;

  /// The dictionary word meant, for a word that also fits another.
  final Map<String, String> meant;

  /// The marks before and after a word.
  (String, String) _marks(int i) {
    final text = this.text;
    if (text == null) return ('', '');
    int end(int i) => words[i].start + words[i].text.length;
    final before = text.substring(i == 0 ? 0 : end(i - 1), words[i].start);
    final after = text.substring(
        end(i), i + 1 == words.length ? text.length : words[i + 1].start);
    final opening = before.contains(' ') ? before.split(' ').last : '';
    return (
      i == 0 ? before.trim() : opening,
      i + 1 == words.length ? after.trim() : after.split(' ').first,
    );
  }

  @override
  Widget build(BuildContext context) => Wrap(
        textDirection:
            script == 'arabic' ? TextDirection.rtl : TextDirection.ltr,
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final (i, word) in words.indexed) _cell(context, word, _marks(i))
        ],
      );

  Widget _cell(BuildContext context, TextWord word, (String, String) marks) {
    final theme = Theme.of(context);
    final matches = word.readings.isEmpty
        ? const <WordMatch>[]
        : matchesFor(word.text, word.readings);
    final match =
        matches.where((match) => match.lemma == meant[word.text]).firstOrNull ??
            matches.firstOrNull;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => showWord(context, word.text, script,
          meant: meant[word.text] ?? match?.lemma, readings: word.readings),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, maxWidth: 150),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Uyghur(
                '${marks.$1}${match?.written ?? word.text}${marks.$2}', script),
            Text(match?.short ?? '?',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound(this.word, this.script, {this.better});

  final String word, script;

  /// The answers for the English word this may be a slip for. They come first
  /// when no Uyghur word is spelled nearly like this.
  final Widget? better;

  @override
  Widget build(BuildContext context) {
    final close = [
      for (final other in uyghur.suggest(word))
        // Two words typed as one are less likely than a slip in an English word.
        if (better == null || matchesFor(other).isNotEmpty) other,
    ];
    final guess = uyghur.guess(word);
    final isLost = close.isEmpty && guess == null;
    final message = isLost && better == null
        ? '“$word” is not in the dictionary. Check the spelling, '
            'or try the word without its endings.'
        : '“$word” is not in the dictionary.';
    final alike = isLost ? wordsBeginningLike(word) : const <Entry>[];
    // There is no page to turn to under a pop-up.
    final home = context.findAncestorStateOfType<_HomeState>();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(message, style: Theme.of(context).textTheme.bodyLarge),
      ),
      if (isLost)
        if (better case final better?) ...[better, const SizedBox(height: 28)],
      if (close.isNotEmpty)
        ResultList(
          title: 'Did you mean one of these?',
          children: [
            for (final other in {...close.expand(_asEntries)})
              _MatchTile(matchesFor(other).first, script,
                  key: ValueKey((word, other)), open: false, showWritten: true),
          ],
        ),
      if (guess != null)
        ResultList(
          title: 'It may be a name with endings',
          children: [
            _MatchTile(matchesFor(word, [guess]).first, script,
                key: ValueKey((word, 'guess')), open: false),
          ],
        ),
      if (alike.isNotEmpty) ...[
        ResultList(
          title: 'Uyghur words that begin much like this',
          children: [
            for (final Entry(:lemma) in alike)
              _MatchTile(matchesFor(lemma).first, script,
                  key: ValueKey((word, lemma)), open: false),
          ],
        ),
        const SizedBox(height: 16),
      ],
      if (!isLost)
        if (better case final better?) ...[const SizedBox(height: 28), better],
      if (isLost && better == null && home != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.sort_by_alpha, size: 18),
            label: const Text('Browse all words'),
            onPressed: () => home._open(_HomeState._browse),
          ),
        ),
    ]);
  }
}

/// The first few dictionary words that share the longest beginning of [word], in any
/// spelling: q is also a "ch". Nothing when they share less than half of it, or
/// under 3 letters.
List<Entry> wordsBeginningLike(String word) {
  if (word.contains(' ')) return const [];
  final least = max(3, (word.length + 1) ~/ 2);
  for (var length = word.length; length >= least; length--) {
    final start = word.substring(0, length);
    final entries =
        uyghur.browse(start: start, explained: true, count: 5).entries;
    if (entries.isNotEmpty) return entries;
  }
  return const [];
}

/// [text] in Arabic script. Plain Latin letters are taken as ULY: as an ending maq
/// is -ماق, though in the old New Script it is the word ماچ "kiss".
String _asEnding(String text) => uyghur.convert(text, 'arabic',
    from: RegExp("^[-a-z'’]+\$", caseSensitive: false).hasMatch(text)
        ? 'latin'
        : null);

/// What [text] does as an ending, each with a word that carries it: for maq,
/// "to do" as in يازماق. Empty if it is no ending.
List<WordMatch> endingsFor(String text) {
  final bare = text.replaceFirst(RegExp('^[-‐‑–…]+'), '');
  if (bare.length < (bare == text ? 2 : 1)) return const [];
  // No ending has a space, and a sentence takes long to convert.
  if (bare.trim().contains(' ')) return const [];
  final ending = _asEnding(bare).replaceFirst(RegExp('^ئ'), '');
  final found = <String, WordMatch>{};
  for (final example in endingExamples[ending] ?? const <String>[]) {
    final stem = example.substring(0, example.length - ending.length);
    for (final reading in read(example)) {
      final Reading(:entry, :tags, :steps, :stepTags) = reading;
      if (steps.first != stem ||
          steps.last != example ||
          entry.meanings.isEmpty ||
          tags.contains('old-spelling')) {
        continue;
      }
      found.putIfAbsent(
          tags.map(labelFor).join(' + '),
          () => WordMatch(
              entry.lemma, entry.latin, example, tags, steps, stepTags)
            ..senses.add(entry));
    }
  }
  return found.values.take(4).toList();
}

/// Explains an ending typed on its own.
class _Endings extends StatelessWidget {
  const _Endings(this.text, this.endings, this.script);

  final String text, script;
  final List<WordMatch> endings;

  @override
  Widget build(BuildContext context) => ResultList(
        title: '“$text” is an ending. It is added to words like these:',
        children: [
          for (final match in endings)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _Grown(match.steps.first, match.written, script),
                    for (final tag in match.tags) _TagLabel(labelFor(tag)),
                    Text('on “${match.senses.first.meanings.first}”'),
                  ]),
            ),
        ],
      );
}

/// Rows in one outlined card, with a line between them.
class ResultList extends StatelessWidget {
  const ResultList({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(title!, style: Theme.of(context).textTheme.titleSmall),
          ),
        Card.outlined(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const Divider(height: 1),
              child,
            ],
          ]),
        ),
      ]);
}

/// A dictionary word with its meanings, one line for each kind of word.
class _Headword extends StatelessWidget {
  const _Headword(this.senses, this.script);

  final List<Entry> senses;
  final String script;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Uyghur(senses.first.lemma, script,
                size: 22, weight: FontWeight.w600),
            if (script != 'ipa')
              Text(
                  [
                    if (script == 'arabic') senses.first.latin,
                    if (senses.first.ipa.isNotEmpty) '[${senses.first.ipa}]',
                  ].join('  '),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
      for (final entry in senses)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: '${classOf(entry)}  ',
                  style: TextStyle(
                      color: theme.colorScheme.tertiary,
                      fontStyle: FontStyle.italic)),
              TextSpan(text: _meaning(entry)),
            ]),
            style: theme.textTheme.bodyLarge,
          ),
        ),
    ]);
  }

  static String _meaning(Entry entry) {
    if (entry.meanings.isNotEmpty) {
      return entry.meanings
          .take(4)
          .map((meaning) => asStatement(entry, meaning))
          .join('; ');
    }
    return 'No English meaning yet.';
  }
}

/// The verb found for "what is he doing" says "he is doing": only a verb with an
/// ending such as مۇ asks.
String asStatement(Entry entry, String meaning) {
  if (entry.pos != 'verb' ||
      RegExp(r'مۇ$|ام(دۇ|سىز|سەن|سىلەر)$|ەم(دۇ|سىز|سەن|سىلەر)$')
          .hasMatch(entry.lemma)) return meaning;
  final asked = RegExp(
          r'^(is|are|am|was|were|will|can) (i|I|you|he|she|it|we|they) (.+)$')
      .firstMatch(meaning);
  if (asked == null) return meaning;
  return '${asked[2] == 'i' ? 'I' : asked[2]} ${asked[1]} ${asked[3]}';
}

class _MatchTile extends StatefulWidget {
  const _MatchTile(this.match, this.script,
      {super.key,
      required this.open,
      this.showWritten = false,
      this.helps,
      this.helped = false,
      this.linked = true});

  final WordMatch match;
  final String script;
  final bool open;

  /// Whether to show the word as it is in the text above its dictionary word.
  final bool showWritten;

  /// What it says together with the verb before it, if it may be a helper.
  final String? helps;

  /// Whether the next word is its helper: one deed, not one "and then" another.
  final bool helped;

  /// Whether to lead to the word's table of forms.
  final bool linked;

  @override
  State<_MatchTile> createState() => _MatchTileState();
}

class _MatchTileState extends State<_MatchTile> {
  late var _open = widget.open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final _MatchTile(:match, :script) = widget;
    return InkWell(
      onTap: () {
        clearSelection(context);
        setState(() => _open = !_open);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.showWritten && match.written != match.lemma)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Uyghur(match.written, script, size: 16),
            ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _Headword(match.senses, script)),
            _SaveButton(match.lemma),
            // As high as the star beside it.
            SizedBox(
              height: 48,
              child: Icon(_open ? Icons.expand_less : Icons.expand_more,
                  semanticLabel: _open ? 'Hide details' : 'Show details',
                  color: theme.colorScheme.onSurfaceVariant),
            ),
          ]),
          if (match.usual case final usual?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Usually written'),
                    Uyghur(usual, script, size: 18),
                  ]),
            ),
          if (match.gloss case final gloss?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  widget.helped
                      ? '“${gloss.split(', and then').first}”, together with the next word'
                      : '“$gloss”',
                  style: theme.textTheme.titleMedium),
            ),
          if (widget.helps case final helps?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(helps),
            ),
          // "to do" on a dictionary word says nothing.
          if (match.tags.isNotEmpty &&
              match.written != match.lemma &&
              !(_open && match.steps.length > 1))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final tag in match.tags)
                      if (!widget.helped || tag != 'and-then')
                        _TagLabel(labelFor(tag)),
                  ]),
            ),
          if (_open) ...[
            if (match.steps.length > 1) ...[
              const SizedBox(height: 16),
              _Steps(match, script),
            ],
            const SizedBox(height: 16),
            Text('In each script', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final MapEntry(:key, :value) in scripts.entries)
              Row(children: [
                SizedBox(width: 130, child: Text(value)),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Uyghur(match.usual ?? match.written, key, size: 17),
                  ),
                ),
                CopyButton(match.usual ?? match.written, key),
              ]),
            if (widget.linked && _hasForms(match.senses))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.table_rows, size: 18),
                    label: const Text('All its forms'),
                    onPressed: () =>
                        showWord(context, match.lemma, script, forms: true),
                  ),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

/// A star that keeps a word in the list on the look-up page.
class _SaveButton extends StatelessWidget {
  const _SaveButton(this.lemma);

  final String lemma;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: saved,
        builder: (context, words, _) {
          final kept = words.contains(lemma);
          return IconButton(
            tooltip: kept ? 'Remove from saved words' : 'Save this word',
            isSelected: kept,
            icon: const Icon(Icons.star_border, size: 20),
            selectedIcon: Icon(Icons.star,
                size: 20, color: Theme.of(context).colorScheme.tertiary),
            onPressed: () => toggleSaved(lemma),
          );
        },
      );
}

/// The word growing from its stem, one line for each ending, with what it adds.
class _Steps extends StatelessWidget {
  const _Steps(this.match, this.script);

  final WordMatch match;
  final String script;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final first = match.senses.first;
    final meaning = first.meanings.firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('How the word is put together', style: theme.textTheme.titleSmall),
      const SizedBox(height: 2),
      Text('Each line adds an ending. New or changed letters are in colour.',
          style: theme.textTheme.bodySmall?.merge(muted)),
      const SizedBox(height: 8),
      Table(
        columnWidths: const {
          0: IntrinsicColumnWidth(flex: 1),
          1: FlexColumnWidth(2)
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder(
            horizontalInside:
                BorderSide(color: theme.colorScheme.outlineVariant)),
        children: [
          for (final (i, step) in match.steps.indexed)
            TableRow(children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child:
                      _Grown(i == 0 ? step : match.steps[i - 1], step, script),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 0, 6),
                child: i == 0
                    ? Text(
                        [
                          first.pos == 'verb' ? 'verb stem' : 'dictionary word',
                          if (meaning != null) meaning,
                          ...match.stepTags[i].map(labelFor),
                        ].join(': '),
                        style: muted)
                    : Text('+ ${match.stepTags[i].map(labelFor).join(' + ')}'),
              ),
            ]),
        ],
      ),
    ]);
  }
}

/// A word with the letters that differ from [before] in colour.
class _Grown extends StatelessWidget {
  const _Grown(this.before, this.word, this.script);

  final String before, word, script;

  @override
  Widget build(BuildContext context) {
    String write(String text) => script == 'arabic'
        ? text
        : uyghur.convert(text, script, from: 'arabic');
    final old = write(before), now = write(word);
    var same = 0;
    while (same < old.length && same < now.length && old[same] == now[same]) {
      same++;
    }
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: now.substring(0, same)),
        TextSpan(
            text: now.substring(same),
            style: TextStyle(color: Theme.of(context).colorScheme.tertiary)),
      ]),
      textDirection: script == 'arabic' ? TextDirection.rtl : TextDirection.ltr,
      style: uyghurStyle(script, 18),
    );
  }
}

class _TagLabel extends StatelessWidget {
  const _TagLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(color: colors.onSecondaryContainer)),
    );
  }
}

/// A text field with examples to try underneath, which make room for the answers
/// once something is typed, and come back when the field is empty.
class _WordField extends StatefulWidget {
  const _WordField(
      {required this.controller,
      required this.label,
      required this.examples,
      required this.onChanged,
      this.recents = false});

  final TextEditingController controller;
  final String label;
  final List<String> examples;
  final VoidCallback onChanged;

  /// Whether to offer what was looked up lately.
  final bool recents;

  @override
  State<_WordField> createState() => _WordFieldState();
}

class _WordFieldState extends State<_WordField> {
  /// Whether the text was typed. After a tap on an example, one may want the next.
  var _typed = false;

  void _enter(String text) {
    widget.controller.text = text;
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final _WordField(:controller, :label, :examples, :onChanged, :recents) =
        widget;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: controller,
        textDirection: directionOf(controller.text),
        onChanged: (text) {
          _typed = text.trim().isNotEmpty;
          onChanged();
        },
        autocorrect: false,
        // A sentence stays in sight, and Enter still does not begin a new line.
        minLines: 1,
        maxLines: 3,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 20),
        decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      controller.clear();
                      _typed = false;
                      onChanged();
                    },
                  )),
      ),
      if (!_typed) ...[
        const SizedBox(height: 12),
        if (recents)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ActionChip(
                avatar: const Icon(Icons.forum_outlined, size: 18),
                label: const Text('Phrases for travelling'),
                onPressed: () => showPhrases(context, chosenScript.value),
              ),
            ),
          ),
        // With words of one's own to tap, the examples are only in the way.
        ValueListenableBuilder(
          valueListenable: recent,
          builder: (context, texts, _) => recents && texts.length >= 3
              ? const SizedBox()
              : _ChipLine(label: 'Try', texts: examples, onChosen: _enter),
        ),
        if (recents) ...[
          _kept(
              'Recent',
              recent,
              IconButton(
                tooltip: 'Forget these words',
                icon: const Icon(Icons.delete_outline, size: 20),
                onPressed: () => recent.value = const [],
              )),
          // These are removed one by one, with their star.
          _kept(
              'Saved',
              saved,
              IconButton(
                tooltip: 'Practise these words',
                icon: const Icon(Icons.school_outlined, size: 20),
                onPressed: () =>
                    showPractice(context, saved.value, chosenScript.value),
              )),
        ],
      ],
    ]);
  }

  Widget _kept(String label, ValueNotifier<List<String>> list, Widget action) =>
      ValueListenableBuilder(
        valueListenable: list,
        builder: (context, texts, _) => texts.isEmpty
            ? const SizedBox()
            : Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _ChipLine(
                    label: label,
                    texts: texts,
                    onChosen: _enter,
                    action: action),
              ),
      );
}

/// Words to tap, on one line that scrolls sideways, so the results stay in view.
class _ChipLine extends StatelessWidget {
  const _ChipLine(
      {required this.label,
      required this.texts,
      required this.onChosen,
      this.action});

  final String label;
  final List<String> texts;
  final ValueChanged<String> onChosen;

  /// A button for the whole line, at its end.
  final Widget? action;

  @override
  Widget build(BuildContext context) => SelectionContainer.disabled(
        child: Row(children: [
          Text(label),
          const SizedBox(width: 8),
          Expanded(
            child: ScrollConfiguration(
              // A mouse can drag the line too.
              behavior: ScrollConfiguration.of(context).copyWith(
                  scrollbars: false,
                  dragDevices: PointerDeviceKind.values.toSet()),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final text in texts)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                          label: Text(text), onPressed: () => onChosen(text)),
                    ),
                ]),
              ),
            ),
          ),
          if (action case final button?) button,
        ]),
      );
}

class LookupPage extends StatefulWidget {
  const LookupPage({super.key, required this.script, this.active = true});

  final String script;
  final bool active;

  @override
  State<LookupPage> createState() => _LookupPageState();
}

class _LookupPageState extends State<LookupPage> {
  final _word =
      TextEditingController(text: linkedWord.value ?? 'ئوقۇيالمايمەن');

  @override
  void initState() {
    super.initState();
    linkedWord.addListener(_follow);
  }

  void _follow() {
    if (linkedWord.value case final word?) {
      _word.text = word;
      _changed();
    }
  }

  /// The text the results are for.
  late var _shown = _word.text;
  Timer? _pause, _settled;

  @override
  void didUpdateWidget(LookupPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) _settled?.cancel();
  }

  /// Shows a known word at once. Sentences and unknown words take longer to work
  /// out, so those wait until typing stops.
  void _changed() {
    _pause?.cancel();
    final text = _word.text.trim();
    void show() => setState(() => _shown = text);
    _settled?.cancel();
    if (text.isNotEmpty) {
      // Not the half-typed words on the way.
      _settled = Timer(const Duration(seconds: 2), () {
        if (!mounted || !widget.active) return;
        showInAddress(text);
        if (read(text).isNotEmpty || searchFor(text).isNotEmpty) {
          rememberLookup(text);
        }
      });
    }
    if (text.isEmpty ||
        read(text).isNotEmpty ||
        endingsFor(text).isNotEmpty ||
        searchFor(text).isNotEmpty && missingIn(text).isEmpty) {
      show();
    } else {
      setState(() {});
      _pause = Timer(const Duration(milliseconds: 300), show);
    }
  }

  @override
  void dispose() {
    _pause?.cancel();
    _settled?.cancel();
    linkedWord.removeListener(_follow);
    _word.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectablePage(children: [
        _WordField(
          controller: _word,
          label: 'Uyghur or English word or sentence',
          examples: const [
            'بالىلىرىمىز',
            'house',
            'I am learning Uyghur',
            'kelduq',
            'ئۇ ماڭا ياردەم بەردى',
            'кәлдим',
            'uyƣurqə',
            'kordum',
            'باشلىغى'
          ],
          onChanged: _changed,
          recents: true,
        ),
        const SizedBox(height: 24),
        ..._resultsShown(),
      ]);

  /// The answers for the rest of an English sentence with unknown words in it. A thing
  /// that is known stands in for each, as "I love" alone would find "I love you".
  List<Entry> _aroundUnknown(String text, List<String> unknown) {
    final hasCar = text.toLowerCase().contains(RegExp(r'\bcars?\b'));
    final (word, sign) =
        hasCar ? ('book', RegExp('كىت[اى]ب')) : ('car', RegExp('ماشىن'));
    final known = unknown.fold(
        text,
        (text, one) =>
            text.replaceAll(RegExp('\\b${RegExp.escape(one)}\\b'), word));
    return [
      for (final entry in searchFor(known))
        if (!entry.lemma.contains(sign)) entry,
    ];
  }

  String? _likely(String word) =>
      uyghur.suggestEnglish(word, most: 1).firstOrNull;

  /// Whether a word that is not known is a name, and no slip: the "Kevin" of "help Kevin".
  bool _isName(String text, String word) =>
      RegExp('[a-z,] ${RegExp.escape(word)}\\b').hasMatch(text) &&
      RegExp(r'^[A-Z][a-z]+$').hasMatch(word);

  String _corrected(String text, Iterable<String> missing) =>
      missing.fold(text, (text, word) {
        final likely = _isName(text, word) ? null : _likely(word);
        return likely == null
            ? text
            : text.replaceAll(RegExp('\\b$word\\b'), likely);
      });

  /// What an English sentence is missing below, with the likely spelling to tap.
  Widget _notFound(String text, List<String> missing) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (missing.where((word) => !_isName(text, word)).toList()
                case final words when words.isNotEmpty)
              Text('Nothing for ${words.map((w) => '“$w”').join(', ')}'),
            if (missing.where((word) => _isName(text, word)).toList()
                case final names when names.isNotEmpty)
              Text(
                  'The name ${names.map((w) => '“$w”').join(', ')} is left out'),
            for (final word in missing.take(3))
              if (_isName(text, word) ? null : _likely(word) case final likely?)
                ActionChip(
                  label: Text('Try “$likely”'),
                  onPressed: () {
                    _word.text = _corrected(text, [word]);
                    _changed();
                  },
                ),
          ],
        ),
      );

  (String, String)? _drawnFor;
  var _drawn = const <Widget>[];

  /// The results, worked out again only for another text or script.
  List<Widget> _resultsShown() {
    final now = (_shown, widget.script);
    if (_drawnFor != now) {
      _drawnFor = now;
      _drawn = _results(_shown);
    }
    return _drawn;
  }

  List<Widget> _results(String text) {
    if (text.isEmpty) return const [];
    // "Im hungry" is asked as "i am hungry".
    final said = uyghur.inFull(text);
    var asked = said, english = searchFor(said);
    final matches = matchesFor(text), endings = endingsFor(text);
    var unknown = const <String>[];
    // "Where is my broter" has an answer for "where is" alone, so what was meant is asked.
    if (english.isNotEmpty &&
        text.trim().contains(' ') &&
        missingIn(said, english).isNotEmpty &&
        uyghur
                    .analyzeText(text)
                    .where((word) => word.readings.isNotEmpty)
                    .length *
                2 <
            RegExp(r'\S+').allMatches(text).length) {
      final meant = uyghur.correctEnglish(said);
      if (meant != said) {
        final better = searchFor(meant);
        if (better.isNotEmpty) (asked, english) = (meant, better);
      }
    }
    // For "recieve", which is no Uyghur either, the answers for "receive".
    if (english.isEmpty && matches.isEmpty && endings.isEmpty) {
      final words = uyghur.analyzeText(text);
      final isUyghur =
          words.where((w) => w.readings.isNotEmpty).length * 2 >= words.length;
      final meant = text.contains(' ')
          ? isUyghur
              ? text
              : _corrected(said, missingIn(said))
          : _likely(text) ?? said;
      if (meant != said) {
        asked = meant;
        english = searchFor(meant);
      }
      // "I love tiramisu" still has an answer for "I love".
      if (english.isEmpty && text.contains(' ') && !isUyghur) {
        final left = missingIn(meant);
        if (left.length < RegExp(r'\S+').allMatches(meant).length) {
          unknown = left;
          english = left.isEmpty ? english : _aroundUnknown(meant, left);
        }
      }
    }
    final explained = [
      if (endings.isNotEmpty) _Endings(text, endings, widget.script),
    ];
    final asWord = [
      if (matches.isNotEmpty ||
          (endings.isEmpty &&
              unknown.isEmpty &&
              (english.isEmpty || asked != said)))
        Readings(word: text, script: widget.script),
    ];
    // A word spelled just like this comes before the ending.
    final isWord = explained.isNotEmpty &&
        matches.any((match) => match.written == _asEnding(text));
    final answers = english.isEmpty
        ? null
        : _english(asked, english,
            meant: asked != said, isPart: unknown.isNotEmpty);
    // Without a space, another text is asked for only when this is no word.
    final isSlip = answers != null && asked != said && !text.contains(' ');
    final sections = isSlip
        ? [_NotFound(text, widget.script, better: answers)]
        : [
            ...isWord ? [...asWord, ...explained] : [...explained, ...asWord],
            if (answers != null) answers,
          ];
    final missing = unknown.isNotEmpty
        ? unknown
        : english.isEmpty
            ? const <String>[]
            : missingIn(asked, english);
    return [
      for (final (i, section) in sections.indexed) ...[
        if (i > 0) const SizedBox(height: 28),
        section,
      ],
      if (missing.isNotEmpty) _notFound(asked, missing),
    ];
  }

  Widget _english(String text, List<Entry> english,
      {bool meant = false, bool isPart = false}) {
    final ordered = isPart ? null : sentenceShown(text, english);
    final isByWord = isPart ||
        ordered != null && english.length > 1 ||
        _isWordByWord(text, english);
    final shown = ordered == null ? english : inOrderOf(ordered, english);
    final parts = ResultList(
      title: isByWord
          ? ordered != null
              ? 'Uyghur for each part'
              : 'Not a translation: Uyghur for each part'
                  '${verbComesEarly(english) ? '. The verb goes last in Uyghur.' : ''}'
          : meant
              ? 'If you meant “$text” in English'
              : 'Uyghur for “$text”',
      children: [
        for (final (i, entry) in shown.take(20).indexed)
          Builder(
            builder: (context) => InkWell(
              onTap: () {
                clearSelection(context);
                _word.text = entry.lemma;
                _changed();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 16),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _Headword(
                                  [isByWord ? meantBy(text, entry) : entry],
                                  widget.script),
                              if (wordBehind(entry) case final word?)
                                _From(word, widget.script),
                              if (i < 3)
                                if (wordsOf(entry) case final words
                                    when words.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child:
                                        Interlinear(null, words, widget.script),
                                  ),
                            ]),
                      ),
                      CopyButton(entry.lemma, widget.script),
                      if (wordBehind(entry) case final word?)
                        _SaveButton(word.lemma)
                      else if (uyghur.lookup(entry.lemma).any((e) =>
                          e.lemma == entry.lemma && e.meanings.isNotEmpty))
                        _SaveButton(entry.lemma),
                    ]),
              ),
            ),
          ),
      ],
    );
    // What was meant is named above the sentence, unless the title below does so.
    final isNamed = ordered == null && !isByWord;
    if (ordered == null && (!meant || isNamed)) return parts;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (meant)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text('If you meant “$text”'),
        ),
      if (ordered != null) ...[
        _InOrder(ordered, script: widget.script, onOpen: (sentence) {
          _word.text = sentence;
          _changed();
        }),
        const SizedBox(height: 28),
      ],
      parts,
    ]);
  }
}

/// The parts of an English sentence joined in Uyghur order, with the verb last. A
/// tap reads the sentence word by word.
class _InOrder extends StatelessWidget {
  const _InOrder(this.sentence, {required this.script, required this.onOpen});

  /// In Arabic letters.
  final String sentence;
  final String script;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.titleSmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return ResultList(title: 'A rough Uyghur sentence', children: [
      InkWell(
        onTap: () {
          clearSelection(context);
          onOpen(sentence);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Uyghur(sentence, script, size: 22, weight: FontWeight.w600),
                    if (script == 'arabic')
                      Text(inScript(sentence, 'latin'), style: quiet),
                    const SizedBox(height: 4),
                    Text(
                        'The parts below, put in Uyghur order with the verb last. '
                        'It may need changes to sound natural.',
                        style: theme.textTheme.bodySmall),
                  ]),
            ),
            CopyButton(sentence, script),
          ]),
        ),
      ),
    ]);
  }
}

/// What kind of word [entry] is, or "phrase" for one of several words that is no
/// single thing, such as "good morning" or "that he is ill".
String classOf(Entry entry) {
  if (!entry.lemma.contains(' ') || entry.pos == 'verb') return entry.pos;
  return entry.pos == 'interjection' ||
          uyghur.lookup(entry.lemma).every((e) => e.lemma != entry.lemma)
      ? 'phrase'
      : entry.pos;
}

/// The words of an [entry] that is a phrase such as "how old are you", to tell what
/// each says, or none if one of them is unknown.
List<TextWord> wordsOf(Entry entry) {
  if (classOf(entry) != 'phrase' || wordBehind(entry) != null) return const [];
  var words = uyghur.analyzeText(entry.lemma);
  if (words.length == 1) {
    // The dictionary has the phrase itself.
    words = [
      for (final word in entry.lemma.split(' ')) ...uyghur.analyzeText(word)
    ];
  }
  return words.every((word) =>
          word.readings.firstOrNull?.entry.meanings.isNotEmpty ?? false)
      ? words
      : const [];
}

/// Whether a verb stands before other answers, as in English: "I want a book".
bool verbComesEarly(List<Entry> answers) =>
    answers.take(answers.isEmpty ? 0 : answers.length - 1).any((entry) =>
        entry.pos == 'verb' ||
        entry.pos == 'interjection' &&
            read(entry.lemma.split(' ').last).firstOrNull?.entry.pos == 'verb');

/// The dictionary word that an English answer such as باردىم "I went" is made from,
/// or nothing for an answer that is a dictionary word itself.
Entry? wordBehind(Entry answer) {
  if (answer.stem == answer.lemma) return null;
  final words = uyghur.lookup(answer.stem).where((e) => e.stem == answer.stem);
  if (words.any((e) => e.lemma == answer.lemma)) return null;
  return words.where((e) => e.pos == answer.pos).firstOrNull ??
      words.firstOrNull;
}

/// "from بارماق  to go to", under an answer with endings.
class _From extends StatelessWidget {
  const _From(this.word, this.script);

  final Entry word;
  final String script;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('from', style: style),
            Uyghur(word.lemma, script, size: 16),
            if (word.meanings.isNotEmpty)
              Text(word.meanings.first, style: style),
          ]),
    );
  }
}

/// The classes shown with noun endings, the likeliest to be meant first. An adverb
/// or "with" can take a few, but a table of them says nothing.
const _declined = [
  'noun',
  'name',
  'adjective',
  'pronoun',
  'numeral',
  'determiner'
];

/// Whether [formTables] has a table for any of these.
bool _hasForms(List<Entry> senses) =>
    senses.any((e) => e.pos == 'verb' || _declined.contains(e.pos));

/// The dictionary words that take endings and are meant by [text], which may be
/// one itself, a form such as كەلدىم, or English. Each comes with its senses.
List<List<Entry>> wordsWithForms(String text) {
  if (text.isEmpty) return const [];
  final found = <String, List<Entry>>{};
  void add(Iterable<Entry> entries) {
    for (final entry in entries) {
      if (!_hasForms([entry])) continue;
      final list = found[entry.lemma] ??= [];
      final seen = list.any((other) =>
          other.pos == entry.pos &&
          other.stem == entry.stem &&
          other.meanings.join(';') == entry.meanings.join(';'));
      if (!seen) list.add(entry);
    }
  }

  final own = uyghur.lookup(text);
  final explained = own.where((e) => e.meanings.isNotEmpty);
  // ياز is "summer" before it is the stem of "to write".
  add(explained.where((e) => e.lemma == text));
  add(explained.where((e) => e.lemma != text));
  if (found.isEmpty) add(own);
  // بىلەن "with" has no forms, though it could be read as one of another word.
  if (own.isEmpty) add(matchesFor(text).expand((match) => match.senses));
  if (own.isEmpty && found.isEmpty) {
    // "to the city" is answered with شەھەرگە, which is made from شەھەر.
    add(searchFor(text).map((entry) => wordBehind(entry) ?? entry));
  }
  return found.values.take(5).toList();
}

/// The forms of a dictionary word, one table for each way it changes.
/// The noun سەيلە "outing" is also the stem of a verb. With [entry], the word is
/// the entry itself, so only its own forms are shown; without it, also those of a
/// stem, unless that verb or noun has no meaning and another entry does.
List<Widget> formTables(BuildContext context, String word, String script,
    {bool entry = false}) {
  final all = word.isEmpty ? const <Entry>[] : uyghur.lookup(word);
  final own = all.where((e) => e.lemma == word);
  final entries = entry && own.isNotEmpty ? own : all;
  final explained = entries.where((e) => e.meanings.isNotEmpty);
  final shown = explained.isEmpty ? entries : explained;
  final verb = [
    for (final e in shown)
      if (e.pos == 'verb') tableVerb(e.meanings)
  ].nonNulls.firstOrNull;
  // قىزىل is "red" before it is the township of Kizil.
  final nouns = [
    for (final pos in _declined)
      for (final e in shown)
        if (e.pos == pos)
          if (tableWord(pos, e.meanings) case final word?) word
  ];
  String labelOf(String label, Object table) {
    if (table == verbTable) return verbLabel(label, verb ?? 'to come');
    if (nouns.isEmpty) return label;
    final (noun, name) = nouns.first;
    return nounLabel(label, noun, name: name);
  }

  final noun = [
    for (final e in shown)
      if (e.pos == 'noun') tableWord('noun', e.meanings) ?? const ('…', false)
  ].firstOrNull;
  final tables = [
    if (shown.any((e) => e.pos == 'verb'))
      (
        'Verb forms',
        verb == null
            ? 'The English shows each form with the verb “come”.'
            : null,
        verbTable,
        uyghur.conjugate
      ),
    // A noun has its own section, where every ending can be chosen.
    if (noun == null && shown.any((e) => _declined.contains(e.pos)))
      (
        shown.any((e) => e.pos == 'name')
            ? 'Noun forms'
            : 'Forms with noun endings',
        null,
        nounTable,
        uyghur.decline
      ),
  ];
  final children = <Widget>[
    if (shown.any((e) => e.pos == 'verb'))
      WholeTense(word, script, english: verb, key: ValueKey(word)),
    if (noun != null)
      WholeNoun(word, script,
          english: noun.$1, bare: noun.$2, key: ValueKey('$word noun')),
  ];
  for (final (title, note, table, make) in tables) {
    final rows = [
      for (final MapEntry(:key, :value) in table.entries)
        (key, make(word, value)),
    ].where((row) => row.$2.isNotEmpty);
    if (rows.isEmpty) continue;
    children.addAll([
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      if (note != null) Text(note),
      const SizedBox(height: 8),
      for (final (label, forms) in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(labelOf(label, table))),
            Expanded(
              child: Wrap(spacing: 16, children: [
                for (final form in forms.toSet().take(3)) Uyghur(form, script),
              ]),
            ),
          ]),
        ),
      const SizedBox(height: 28),
    ]);
  }
  return children;
}

/// A heading, [chips] to choose with, and the forms that are chosen, by what each
/// is in English. The usual form comes first and its variants smaller. [about] says on a
/// practice card what the English of a row leaves out.
Widget _chosenForms(BuildContext context, String script,
        {required String title,
        required List<Widget> chips,
        String? note,
        String about = '',
        required List<(String, List<String>)> rows}) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
        SelectionContainer.disabled(
          child: TextButton.icon(
            onPressed: () => showFormPractice(
                context,
                [
                  for (final (label, forms) in rows)
                    if (forms.isNotEmpty) (label, about, forms.first)
                ],
                script),
            icon: const Icon(Icons.school_outlined, size: 20),
            label: const Text('Practise'),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      SelectionContainer.disabled(
        child: Wrap(spacing: 8, runSpacing: 8, children: chips),
      ),
      const SizedBox(height: 8),
      if (note != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(note,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      for (final (label, forms) in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(label)),
            Expanded(
              child: Wrap(
                spacing: 14,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Uyghur(forms.firstOrNull ?? '–', script),
                  for (final variant in forms.toSet().skip(1).take(2))
                    Uyghur(variant, script,
                        size: 15,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                ],
              ),
            ),
          ]),
        ),
      const SizedBox(height: 28),
    ]);

/// One tense of a verb for every person, with and without a "not".
class WholeTense extends StatefulWidget {
  const WholeTense(this.verb, this.script, {super.key, this.english});

  final String verb, script;

  /// The verb in English, such as "to come", for the example. Null when unknown.
  final String? english;

  @override
  State<WholeTense> createState() => _WholeTenseState();
}

class _WholeTenseState extends State<WholeTense> {
  var _tense = 0;
  var _isNot = false;

  @override
  Widget build(BuildContext context) {
    final (_, says, saysNot, before, after) = wholeTenses[_tense];
    final english = widget.english;
    return _chosenForms(
      context,
      widget.script,
      title: 'One tense, every person',
      chips: [
        for (final (i, tense) in wholeTenses.indexed)
          ChoiceChip(
            label: Text(tense.$1),
            selected: i == _tense,
            onSelected: (_) => setState(() => _tense = i),
          ),
        FilterChip(
          label: const Text('with “not”'),
          selected: _isNot,
          onSelected: (value) => setState(() => _isNot = value),
        ),
      ],
      note: english == null
          ? null
          : 'The first is “${verbLabel(_isNot ? saysNot : says, english)}”.',
      about:
          '${english ?? 'this verb'}: ${wholeTenses[_tense].$1.toLowerCase()}'
          '${_isNot ? ', with “not”' : ''}',
      rows: [
        for (final MapEntry(key: tag, value: who) in persons.entries)
          (
            who,
            uyghur.conjugate(
                widget.verb, [...before, if (_isNot) 'negative', ...after, tag])
          ),
      ],
    );
  }
}

/// A noun in every case, for the owner that is chosen, one thing or more.
class WholeNoun extends StatefulWidget {
  const WholeNoun(this.noun, this.script,
      {super.key, this.english = '…', this.bare = false});

  final String noun, script;

  /// The noun in English, such as "city".
  final String english;

  /// Whether [english] goes without an article, such as "God".
  final bool bare;

  @override
  State<WholeNoun> createState() => _WholeNounState();
}

class _WholeNounState extends State<WholeNoun> {
  var _owner = '';
  var _isPlural = false;

  @override
  Widget build(BuildContext context) => _chosenForms(
        context,
        widget.script,
        title: 'Noun forms',
        chips: [
          for (final MapEntry(:key, value: (name, _)) in owners.entries)
            ChoiceChip(
              label: Text(name),
              selected: key == _owner,
              onSelected: (_) => setState(() => _owner = key),
            ),
          FilterChip(
            label: const Text('more than one'),
            selected: _isPlural,
            onSelected: (value) => setState(() => _isPlural = value),
          ),
        ],
        rows: [
          for (final MapEntry(key: tag, value: label) in cases.entries)
            (
              nounLabel(
                  label
                      .replaceFirst('the', owners[_owner]!.$2)
                      .replaceFirst('…', _isPlural ? '… (plural)' : '…'),
                  widget.english,
                  name: widget.bare),
              [_owner, tag].every((e) => e.isEmpty) && !_isPlural
                  ? [widget.noun]
                  : uyghur.decline(widget.noun, [
                      if (_isPlural) 'plural',
                      if (_owner.isNotEmpty) _owner,
                      if (tag.isNotEmpty) tag,
                    ])
            ),
          if (_owner.isEmpty && !_isPlural)
            (
              nounLabel('without any …', widget.english, name: widget.bare),
              uyghur.decline(widget.noun, ['without'])
            ),
        ],
      );
}

class FormsPage extends StatefulWidget {
  const FormsPage({super.key, required this.script});

  final String script;

  @override
  State<FormsPage> createState() => _FormsPageState();
}

class _FormsPageState extends State<FormsPage> {
  final _word = TextEditingController(text: 'كەلمەك');

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  /// The word chosen where the text means more than one.
  String? _chosen;

  void _changed() => setState(() => _chosen = null);

  @override
  Widget build(BuildContext context) {
    final text = _word.text.trim();
    final words = wordsWithForms(text);
    final shown =
        words.where((senses) => senses.first.lemma == _chosen).firstOrNull ??
            words.firstOrNull;
    final entries = text.isEmpty ? const <Entry>[] : uyghur.lookup(text);
    return SelectablePage(children: [
      _WordField(
        controller: _word,
        label: 'A word in Uyghur or English',
        examples: const [
          'كەلمەك',
          'to go',
          'يازدىم',
          'oqumaq',
          'بالا',
          'китаб',
          'city'
        ],
        onChanged: _changed,
      ),
      const SizedBox(height: 24),
      if (words.length > 1) ...[
        SelectionContainer.disabled(
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final senses in words)
              ChoiceChip(
                label: Uyghur(senses.first.lemma, widget.script, size: 16),
                selected: senses == shown,
                onSelected: (_) => setState(() => _chosen = senses.first.lemma),
              ),
          ]),
        ),
        const SizedBox(height: 20),
      ],
      if (shown != null) ...[
        _Headword(shown, widget.script),
        const SizedBox(height: 20),
        ...formTables(context, shown.first.lemma, widget.script, entry: true),
      ] else if (entries.isNotEmpty)
        Text('“$text” (${entries.first.meanings.take(3).join('; ')}) '
            'has no table of forms.')
      else if (text.isNotEmpty)
        _NotFound(text, widget.script),
    ]);
  }
}
