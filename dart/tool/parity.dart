// Prints one line per input line, for tools/parity.sh.
import 'dart:convert';
import 'dart:io';

import 'package:uyghur_dictionary/uyghur_dictionary.dart' hide uyghur;

void main(List<String> args) {
  final Map<String, dynamic> extra =
      args.length > 2 ? jsonDecode(File(args[2]).readAsStringSync()) : {};
  final uyghur = withMeanings(
      {for (final e in extra.entries) e.key: (e.value as List).cast<String>()});
  final out = StringBuffer();
  for (final line in const LineSplitter().convert(File(args[0]).readAsStringSync())) {
    final [word, ...tags] = line.split('\t');
    if (word.startsWith('@')) {
      out.write('$line = ${uyghur.convert(tags[0], word.substring(1))}\n');
      continue;
    }
    if (line.startsWith('=')) {
      out.write('$line = ${uyghur.analyzeText(line.substring(1)).map((w) => '${w.start}|${w.text}|${w.readings.map((r) => r.entry.lemma).join(';')}').join(' # ')}\n');
      continue;
    }
    if (line.startsWith('!')) {
      out.write('$line = ${uyghur.suggestEnglish(line.substring(1)).join(' ')} ${uyghur.correctEnglish(line.substring(1))}\n');
      continue;
    }
    if (line.startsWith('~')) {
      out.write('$line = ${uyghur.suggest(line.substring(1)).join(' ')}\n');
      continue;
    }
    if (line.startsWith('^')) {
      final r = uyghur.guess(line.substring(1));
      out.write('$line = ${r == null ? '' : '${r.entry.lemma}|${r.entry.uncertain}|${r.tags.join('+')}|${r.steps.join('>')}|${r.stepTags.map((t) => t.join('+')).join('>')}'}\n');
      continue;
    }
    if (word.startsWith('%')) {
      final pos = word.substring(1).replaceAll('+', '');
      final page = uyghur.browse(pos: pos.isEmpty ? null : pos, start: tags[0], explained: word.contains('+'), common: tags.length > 2 ? int.parse(tags[2]) : 0, from: int.parse(tags[1]), count: 200);
      out.write('$line = ${page.total} ${page.entries.map((e) => '${e.pos}|${e.lemma}').join(' # ')}\n');
      continue;
    }
    if (line.startsWith('?')) {
      out.write('$line = ${uyghur.search(line.substring(1)).map((e) => '${e.pos}|${e.lemma}|${e.stem}|${e.meanings.join(';')}').join(' # ')}\n');
      continue;
    }
    if (tags.isNotEmpty) {
      out.write('$line = ${[...uyghur.conjugate(word, tags), ...uyghur.decline(word, tags)].join(' ')}\n');
      continue;
    }
    final readings = uyghur.analyze(word).map((r) => [
          r.entry.pos, r.entry.uncertain, r.entry.lemma, r.entry.latin, r.entry.ipa, r.entry.stem,
          r.entry.meanings.join(';'), r.tags.join('+'), r.steps.join('>'), r.stepTags.map((t) => t.join('+')).join('>'), r.before,
        ].join('|'));
    out.write('$word = ${readings.join(' # ')}\n');
  }
  File(args[1]).writeAsStringSync(out.toString());
}
