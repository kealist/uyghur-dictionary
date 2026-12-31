/// Uyghur dictionary that understands conjugated and declined forms.
library;

import 'dart:convert';

import 'src/data.g.dart';
import 'src/engine.dart';

export 'src/engine.dart'
    show UyghurDictionary, Entry, Reading, TextWord, WordPage;

/// The built-in dictionary. Loaded on first use.
final UyghurDictionary uyghur = withMeanings(const {});

/// The same dictionary with your own meanings added, by verb stem.
UyghurDictionary withMeanings(Map<String, List<String>> extra) =>
    UyghurDictionary(
      jsonDecode(grammarJson) as Map<String, dynamic>,
      {
        ...jsonDecode(verbsJson) as Map<String, dynamic>,
        ...jsonDecode(nounsJson) as Map<String, dynamic>,
        ...jsonDecode(functionWordsJson) as Map<String, dynamic>,
      },
      extraMeanings: extra,
    );
