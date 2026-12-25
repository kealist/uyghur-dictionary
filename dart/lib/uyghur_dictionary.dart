/// Uyghur verb dictionary that understands conjugated forms.
library;

import 'dart:convert';

import 'src/data.g.dart';
import 'src/engine.dart';

export 'src/engine.dart' show UyghurDictionary, Entry, Reading;

/// The built-in dictionary. Loaded on first use.
final UyghurDictionary uyghur = UyghurDictionary(
  jsonDecode(grammarJson) as Map<String, dynamic>,
  jsonDecode(verbsJson) as Map<String, dynamic>,
);
