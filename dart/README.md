# Uyghur dictionary for Dart and Flutter

Look up Uyghur words, take apart conjugated verbs and declined nouns, build forms,
convert between Arabic, Latin and Cyrillic script, and search in English. Everything
runs locally; nothing is sent anywhere.

It has no dependencies and works on every Flutter platform, including the web. Flutter's
licence page (`showLicensePage`) shows the credits for the word data by itself.

```dart
import 'package:uyghur_dictionary/uyghur_dictionary.dart';

final reading = uyghur.analyze('كەلدۇق').first;
reading.entry.lemma; // → "كەلمەك"
reading.tags; // → ["past","1pl"]
```

- [Guide](https://github.com/kealist/uyghur-dictionary/blob/main/docs/dart.md)
- [Grammar labels](https://github.com/kealist/uyghur-dictionary/blob/main/docs/grammar-labels.md)
- [Try it in a browser](https://kealist.github.io/uyghur-dictionary/)

The code is MIT. The word data is CC BY-SA 4.0: credit the sources in
[NOTICE.md](https://github.com/kealist/uyghur-dictionary/blob/main/NOTICE.md) in your app. Most meanings have not been
checked by a Uyghur speaker.
