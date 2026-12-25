# uyghur-dictionary

A Uyghur dictionary for use in .NET, Flutter and JS. It recognises conjugated
verbs and leads you back to the dictionary form.

The JS, Dart (Flutter) and C# versions share one grammar and one verb list, and
give identical answers.

```js
import { analyze, conjugate, lookup } from "uyghur-dictionary";

analyze("ئوقۇيالمايمەن")[0];
// lemma: ئوقۇماق, meanings: ["to read", "to learn"],
// tags: ["ability", "negative", "present-future", "1sg"]

conjugate("كەلمەك", ["past", "1pl"]); // ["كەلدۇق"]
lookup("كەل");                        // dictionary entry for كەلمەك
```

```dart
import 'package:uyghur_dictionary/uyghur_dictionary.dart';
uyghur.analyze('كەلدۇق').first.entry.lemma; // كەلمەك
```

```csharp
using Uyghur;
UyghurDictionary.Default.Analyze("كەلدۇق")[0].Entry.Lemma; // كەلمەك
```

## Layout

| Path | Contents |
|---|---|
| `data/grammar.json` | Suffixes, their order and their tags |
| `data/verbs.json` | Verb stems, harmony and English meanings (generated) |
| `js/src/engine.js` | Sound rules and matching |
| `dart/`, `dotnet/` | The Dart and C# versions |
| `tests/cases.json` | Test cases every version must pass |
| `tools/` | Lexicon builder, accuracy check and version comparison |

## Tests

```sh
bun run test
(cd dart && dart test)
dotnet test dotnet/UyghurDictionary.Tests
tools/parity.sh words.txt   # one word per line; compares all three versions
```

After changing anything in `data/`, run `node tools/sync-data.mjs` to update the
Dart copy.

## Known limits

- Verbs only, in Arabic script.
- Most verbs have no English meaning yet. `approximateMeanings` were reached
  through a Turkish translation, so treat them as hints.
- `harmonyGuessed` marks stems whose front/back harmony is a guess.
- The test cases have not been reviewed by a Uyghur speaker.
