# Sources

This project is licensed under GPL-3.0 (see LICENSE). `data/verbs.json`,
`data/nouns.json` and part of `data/function-words.json` are generated from, and
change, these sources:

- **Apertium Uyghur** (https://github.com/apertium/apertium-uig), GPL-3.0:
  words, harmony and vowel marks, and some meanings.
- **Apertium Uyghur–Turkish** (https://github.com/apertium/apertium-uig-tur),
  GPL-3.0: Turkish translations and full stem spellings.
- **English Wiktionary**, by its contributors, CC BY-SA 4.0, as extracted by
  https://kaikki.org/dictionary/Uyghur/: meanings and some stems.
  Its Turkish entries (https://kaikki.org/dictionary/Turkish/) supply the
  `approx` meanings.
- **UD Uyghur UDT** (https://github.com/UniversalDependencies/UD_Uyghur-UDT),
  CC BY-SA 4.0: its training part settled doubtful stems. No text is included.
- **Uyghur Headword Lists**, by UyghurReferenceTexts
  (https://github.com/UyghurReferenceTexts/uyghur-headword-lists),
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/): `tools/dictionary-notes.json`,
  which says how nouns change and which spellings are standard, is drawn from its
  2009 and 2011 lists.

`tools/extra-verbs.json` and `tools/book-vowels.json` list single words settled by
counting spellings in printed Uyghur books. No text from those books is included.

The meanings in `tools/hand-meanings.json`, `tools/extra-nouns.json` and
`tools/extra-verbs.json`, and many of
those in `data/function-words.json`, were written for this project and have not
been checked by a Uyghur speaker.

## Demo app

- `demo/assets/proverbs.json`: thirty proverbs from Albert von Le Coq, *Sprichwörter
  und Lieder aus der Gegend von Turfan* (Leipzig and Berlin: Teubner, 1911; public
  domain). Modern spelling and English translations by Interlinear (kealist),
  [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Changed here: the
  word-by-word glosses were removed.
- Fonts: Noto Sans and Noto Naskh Arabic, SIL Open Font License 1.1
  (`demo/assets/fonts/OFL-*.txt`).
