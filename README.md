# uyghur-dictionary

A Uyghur dictionary for use in .NET, Flutter and JS. It recognises conjugated
verbs and declined nouns, names, adjectives, pronouns and numbers, and leads you back
to the dictionary form.

The JS, Dart (Flutter) and C# versions share one grammar and one word list, and
give identical answers.

```js
import { analyze, browse, conjugate, convert, decline, lookup, search, suggest } from "uyghur-dictionary";

// "I can't read"
analyze("ئوقۇيالمايمەن")[0].lemma; // → "ئوقۇماق"
analyze("ئوقۇيالمايمەن")[0].tags; // → ["ability","negative","present-future","1sg"]
lookup("ئوقۇماق")[0].meanings; // → ["to read","to learn"]

// "our children", from بالا "child"
analyze("بالىلىرىمىز")[0].tags; // → ["plural","our"]

// Build a form
conjugate("كەلمەك", ["past", "1pl"]); // → ["كەلدۇق"]
decline("باش", ["his-her-its-their"]); // → ["بېشى"]

// Search in English, and correct a misspelt word
search("house")[0].lemma; // → "ئۆي"
suggest("بەرەمسىز")[0]; // → "بېرەمسىز"

// Page through the words in alphabetical order
browse({ pos: "verb", start: "ياز", count: 2 }).entries.map((e) => e.lemma); // → ["يازدۇرماق","يازغۇرماق"]
```

```dart
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
uyghur.analyze('كەلدۇق').first.entry.lemma; // → "كەلمەك"
```

```csharp
using Uyghur;
UyghurDictionary.Default.Analyze("كەلدۇق")[0].Entry.Lemma; // → "كەلمەك"
```

## Documentation

- [JavaScript guide](docs/javascript.md)
- [Dart and Flutter guide](docs/dart.md)
- [C# guide](docs/csharp.md)
- [Grammar labels](docs/grammar-labels.md): every label, with an example

## Scripts

Every function takes words in any of these scripts and works out which it is.
Answers are in Arabic script; `convert` rewrites a word or a whole text.

Russian loanwords in Cyrillic are matched to their Xinjiang spelling where it differs:
партия finds پارتىيە.

| Name | Example |
|---|---|
| `arabic` | ئۇيغۇرچە |
| `latin` (ULY) | uyghurche |
| `yengi` (Yëngi Yéziq) | uyƣurqə |
| `turkish` (Turkish-style letters) | uyğurçe |
| `cyrillic` | уйғурчә |
| `ipa` (pronunciation, only written) | ʔujʁurt͡ʃɛ |

```js
analyze("кәлдим")[0].lemma; // → "كەلمەك"
convert("ئۇيغۇرچە", "cyrillic"); // → "уйғурчә"

// Name the script when Latin is ambiguous
convert("uyğurçe", "arabic", "turkish"); // → "ئۇيغۇرچە"
```

## Layout

| Path | Contents |
|---|---|
| `data/grammar.json` | Suffixes, their order and their tags |
| `data/verbs.json` | Verb stems, harmony and English meanings (generated) |
| `data/nouns.json` | Nouns, names and adjectives, and how each changes (generated) |
| `data/function-words.json` | Pronouns, numbers, conjunctions, adverbs and other small words (generated) |
| `js/src/scripts.js`, `dart/lib/src/scripts.dart`, `dotnet/UyghurDictionary/Scripts.cs` | Reading and writing the scripts |
| `js/src/sound.js` | Sound rules, and what the letters and fields in the endings mean |
| `js/src/engine.js` | Matching words to entries and endings |
| `dart/`, `dotnet/` | The Dart and C# versions |
| `tests/cases.json` | Test cases every version must pass |
| `tools/` | Lexicon builder, accuracy check and version comparison |

## Demo app

Try it: https://kealist.github.io/uyghur-dictionary/

`demo/` is a Flutter app: tap any word of thirty proverbs to see what it means and
how it is built, look up a word in any script or in English, see verb and noun tables, and open words at random.

```sh
cd demo && flutter run -d chrome
```

## Your own meanings

Each version can load extra English meanings, as JSON that maps a stem to a
list: `{ "ئۆگەيسىن": ["to feel like an outsider"] }`. They fill gaps and never replace built-in ones.

- JS: `withMeanings(extra)`
- Dart: `withMeanings(extra)`
- C#: `UyghurDictionary.WithMeanings(extra)`

`tools/import-meanings.mjs` makes such a file from an English–Uyghur word list
and saves it as `private/meanings.json`. Git ignores `private/`, and no package
includes it, so use it for data you may not redistribute.

## Tests

```sh
bun run test
(cd dart && dart test)
dotnet test dotnet/UyghurDictionary.Tests
tools/parity.sh words.txt   # one word per line; compares all three versions
node tools/check-docs.mjs   # runs every example in this file and docs/
```

`tools/evaluate.mjs` scores a Universal Dependencies file and
`tools/evaluate-interlinear.mjs` a parsed Adverbum `.interlinear` text.

`tools/dictionary-notes.mjs` takes noun changes and standard spellings from the
printed dictionaries. `tools/count-words.mjs` counts how common each word is, for the order of English
search results. After changing anything in `data/`, run `node tools/sync-data.mjs` to update the
Dart copy, and after changing a licence or NOTICE.md too.

## Known limits

- Latin typed without accents gives the readings as typed first, then those with
  ö, ü or ë: `ot` gives ئوت before ئۆت.
- Words typed without the special letters of an alphabet are read too: *bolgan* for *bolghan*,
  *kandak* for *ⱪandaⱪ*, *yaxsi* for *yaxşi*, *кандак* for *қандақ*. When the word as typed is
  one itself, up to three common others follow: `kol` gives كۆل, then قول.
- Cyrillic drops the hamza after a consonant (хәлқаралиқ), so a few words do
  not come back exactly.
- Spellings found in older books (باشلىغى, بولۇب) and some spellings by ear
  (بولۇدۇغان, كىلىدۇ) are read as the standard word and tagged `old-spelling`.
- The Persian ی is read as ي beside a vowel and as ى elsewhere.
- Common pairs such as ئاتا-ئانا "parents" are entries of their own. Other hyphenated
  words are described by their last part, the one with the endings (`before` has the
  rest), and so are words stuck to a number (1934يىلى).
- Some 5,400 common entries of two or more words, such as ياردەم بەرمەك "to help", are read and
  conjugated like one word. They are listed in `tools/phrases.json`. `analyzeText`
  reads a whole text and finds them in it.
- Some 6,000 of the 30,000 entries have no English meaning yet. They are mostly rare
  words: in running text, more than nine words in ten get a meaning.
- Most of the meanings were written for this project and have not been checked by a
  Uyghur speaker.
- `uncertain` marks words whose vowel changes the sources do not settle.
  `analyze` tries each possibility; `decline` and `conjugate` give the likelier.
- The test cases have not been reviewed by a Uyghur speaker.

## Licence

The code is MIT. The word data is CC BY-SA 4.0, so credit the sources in
[NOTICE.md](NOTICE.md), and share any changed version of the data under the same terms.
