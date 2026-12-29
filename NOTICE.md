# Licences and sources

- **Code**, including the grammar in `data/grammar.json`: MIT (see LICENSE).
- **Word data**: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (see
  LICENSE-DATA). This covers `data/verbs.json`, `data/nouns.json`,
  `data/function-words.json`, their copy in `dart/lib/src/data.g.dart`, and the word
  lists in `tools/*.json`.

If you share an app that contains the word data, credit the sources below. If you share
a changed version of the data, share it under CC BY-SA 4.0 too.

Versions up to commit 107f8a0 were GPL-3.0 and used word lists from Apertium. The word
lists were since rebuilt without them, and the endings and sound rules
(`data/grammar.json`, `js/src/sound.js` and its ports) were written again from scratch
by an AI agent that was not given Apertium's files.

## Where the words come from

The word data combines and changes these sources:

- **Uyghur Headword Lists**, by UyghurReferenceTexts
  (https://github.com/UyghurReferenceTexts/uyghur-headword-lists, DOI
  10.5281/zenodo.22747775), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/):
  words, verb stems, how nouns change, and standard spellings. The licence covers their
  lists, not the printed dictionaries behind them. No definitions were used.
- **uyghur-normalizer**, by UyghurReferenceTexts
  (https://github.com/UyghurReferenceTexts/uyghur-normalizer, DOI
  10.5281/zenodo.22000836). Its data is under CC BY 4.0. Some 500 older and
  variant spellings in `tools/extra-nouns.json` were selected from its spelling
  maps.
- **English Wiktionary**, by its contributors, CC BY-SA 4.0: its Uyghur translations of
  English words, read from the site, and its Uyghur entries, as extracted by
  https://kaikki.org/dictionary/Uyghur/: meanings, word classes and some words.
- **UD Uyghur UDT** (https://github.com/UniversalDependencies/UD_Uyghur-UDT),
  CC BY-SA 4.0: its training part settled word classes and doubtful stems. No text is
  included.

`tools/extra-verbs.json`, `tools/extra-nouns.json`, `tools/book-vowels.json`,
`tools/book-words.json` and `tools/common.json` hold single words settled by counting
spellings in printed Uyghur books. No text from those books is included.

The meanings in `tools/hand-meanings.json`, `tools/extra-nouns.json` and
`tools/extra-verbs.json`, and many of those in `data/function-words.json`, were written
for this project and have not been checked by a Uyghur speaker.

## Demo app

- `demo/assets/proverbs.json`: thirty proverbs from Albert von Le Coq, *Sprichwörter
  und Lieder aus der Gegend von Turfan* (Leipzig and Berlin: Teubner, 1911; public
  domain). Modern spelling and English translations by Interlinear (kealist),
  [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Changed here: the
  word-by-word glosses were removed.
- Fonts: Noto Sans and Noto Naskh Arabic, SIL Open Font License 1.1
  (`demo/assets/fonts/OFL-*.txt`).
