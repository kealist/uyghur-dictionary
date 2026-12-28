# Uyghur dictionary for .NET

Look up Uyghur words, take apart conjugated verbs and declined nouns, build forms,
convert between Arabic, Latin and Cyrillic script, and search in English. Everything
runs locally; nothing is sent anywhere.

It needs .NET 8 or later. The word list is built into the DLL.

```csharp
using Uyghur;

var uyghur = UyghurDictionary.Default;
var reading = uyghur.Analyze("كەلدۇق")[0];
reading.Entry.Lemma; // → "كەلمەك"
reading.Tags; // → ["past","1pl"]
```

- [Guide](https://github.com/kealist/uyghur-dictionary/blob/main/docs/csharp.md)
- [Grammar labels](https://github.com/kealist/uyghur-dictionary/blob/main/docs/grammar-labels.md)
- [Try it in a browser](https://kealist.github.io/uyghur-dictionary/)

The code is MIT. The word data is CC BY-SA 4.0: credit the sources in
[NOTICE.md](https://github.com/kealist/uyghur-dictionary/blob/main/NOTICE.md) in your app. Most meanings have not been
checked by a Uyghur speaker.
