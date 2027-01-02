# C# guide

Look up Uyghur words, take apart conjugated and declined forms, build forms, and
convert between scripts. Everything runs locally; nothing is sent anywhere.

## Install

Needs .NET 8 or later. The package is not on NuGet; clone the repository and
reference the project:

```sh
git clone https://github.com/kealist/uyghur-dictionary.git
dotnet add reference uyghur-dictionary/dotnet/UyghurDictionary
```

The word list is built into the DLL, so there are no data files to copy.

## Quick start

```csharp
using Uyghur;

var uyghur = UyghurDictionary.Default;
var reading = uyghur.Analyze("كەلدۇق")[0];
reading.Entry.Lemma; // → "كەلمەك"
reading.Tags; // → ["past","1pl"]
```

`UyghurDictionary.Default` is the built-in dictionary. It loads on first use and
is safe to share between threads, so one is enough for a whole app.

## Read a word: `Analyze`

Takes any form of a word and returns every way to read it, the likeliest first.
A word it does not know gives an empty list.

```csharp
uyghur.Analyze("ئوقۇيالمايمەن")[0].Tags; // → ["ability","negative","present-future","1sg"]
uyghur.Analyze("بالىلىرىمىز")[0].Steps; // → ["بالا","بالىلار","بالىلىرىمىز"]
uyghur.Analyze("بالىلىرىمىز")[0].StepTags; // → [[],["plural"],["our"]]
uyghur.Analyze("قەلەم-دەپتەرلىرى")[0].Before; // → "قەلەم"
uyghur.Analyze("ئاتا-ئانىسى")[0].Entry.Lemma; // → "ئاتا-ئانا"
uyghur.Analyze("ياردەم بەردى")[0].Entry.Lemma; // → "ياردەم بەرمەك"
uyghur.Analyze("zzz").Count; // → 0
```

The order is by simplicity, not by the sentence, so show the other readings too
when it matters. Pass one word at a time; punctuation around it is ignored.

`AnalyzeText` does the same for every word of a text, with its place in the text. The words around
settle some readings: بېرىپ is "going", but "giving" after an object.
The pieces of a word split by a stray space or by a hyphen at the end of a line, as
often happens in text copied from a PDF, are joined. So is a pair printed with spaces
round its hyphen: سەل - پەل is سەل-پەل "a little".
Two words that are one entry, such as ياردەم بەرمەك "to help", come as one:

```csharp
uyghur.AnalyzeText("ئۇ ياردەم بەردى.").Select(word => word.Text); // → ["ئۇ","ياردەم بەردى"]
uyghur.AnalyzeText("ئۇ ياردەم بەردى.")[1].Start; // → 3
```

An idiom listed with "his", such as كۆزى يەتمەك "to be convinced", is found for any owner,
and any idiom with -مۇ or -لا after its first word (گەپمۇ قىلمىدى "did not even speak").
What is changed comes first in the tags:

```csharp
uyghur.AnalyzeText("كۆزۈم يەتتى")[0].Readings[0].Entry.Lemma; // → "كۆزى يەتمەك"
uyghur.AnalyzeText("كۆزۈم يەتتى")[0].Readings[0].Tags; // → ["my","past","3"]
```

Each reading holds:

| Field | Contents |
|---|---|
| `Tags` | What the endings mean, in order. See [grammar labels](grammar-labels.md) |
| `Steps` | The word as it grows, one ending at a time |
| `StepTags` | What each step adds: the tags of its ending |
| `Before` | In a hyphenated word, the parts before the last; otherwise empty |
| `Entry` | The dictionary entry, described next |

## Find an entry: `Lookup`

Takes a dictionary form (a verb's infinitive or stem, or a bare word) and returns
its entries. For any other form, use `Analyze`.

```csharp
uyghur.Lookup("kitab")[0].Lemma; // → "كىتاب"
```

Each entry holds:

| Field | Contents |
|---|---|
| `Entry.Pos` | Kind of word: `verb`, `noun`, `name`, `adjective`, `pronoun`, `determiner`, `numeral`, `copula`, `conjunction`, `postposition`, `adverb`, `interjection` or `particle` |
| `Entry.Lemma` | Dictionary form in Arabic script; in `search`, a name it does not know stays in Latin letters |
| `Entry.Latin` | The same in Latin letters (ULY) |
| `Entry.Ipa` | Pronunciation in IPA, worked out from the spelling; empty for a number in digits |
| `Entry.Stem` | The part endings join to |
| `Entry.Meanings` | English meanings; often empty |
| `Entry.Uncertain` | True when the sources disagree on how the word changes, so its forms may be wrong |

`Lookup` returns entries directly, so there it is `Lemma`, not `Entry.Lemma`.

## Names it does not know: `Guess`

No dictionary lists every name. For a word that cannot be read, `Guess` gives the
reading it would have as a name with endings, or null if it has none.
It is only a guess: a misspelt word gets one too.

```csharp
uyghur.Guess("كېپلېرنىڭ")!.Entry.Lemma; // → "كېپلېر"
uyghur.Guess("كېپلېرنىڭ")!.Tags; // → ["genitive"]
```

## Suggest a spelling: `Suggest`

For a word that cannot be read, returns known words one letter away, or two when that
finds nothing (both slips easily made, such as ئا for ئە), likeliest
first, in Arabic script. Words that were typed without their space or hyphen are taken
apart. The list is empty if the word can be read or nothing is close.

```csharp
uyghur.Suggest("كامىر"); // → ["كامىل","كامېر","كامار","كادىر","كامىرى"]
uyghur.Suggest("ياردەمقىلدى"); // → ["ياردەم قىلدى"]
```

## Search in English: `Search`

Takes an English word or phrase and returns the entries with that meaning, closest
and most common first. Forms such as "went", "cities", "refusal" and "tidiness" work
too, and so do both "color" and "colour".
A form that is also a word of its own gives both: "felt" gives the fabric, then to feel.
Verbs come first after "to", as in "to help", and nouns after "a" or "the".

```csharp
uyghur.Search("to see")[0].Lemma; // → "كۆرمەك"
uyghur.Search("21st")[0].Lemma; // → "يىگىرمە بىرىنچى"
```

For a misspelt word, `SuggestEnglish` returns known English words, likeliest first. The
list is empty if the word can be found, or if there are several words.

```csharp
uyghur.SuggestEnglish("recieve")[0]; // → "receive"
```

`CorrectEnglish` puts the slips of a whole sentence right. `Search` does not do so by itself: a word
it has nothing for is left out of the answer, so correct a sentence first if it was typed by hand.

```csharp
uyghur.CorrectEnglish("where is my broter?"); // → "where is my brother?"
```

Texts typed in a hurry are understood: "im hungry", "pls help me", "how r u". `InFull` gives
the text that is looked up.

```csharp
uyghur.InFull("im hungry"); // → "i am hungry"
```

Several sentences are answered one after the other. A name that the dictionary does not
have stays as it was typed, in Latin letters, with the Uyghur ending it needs. An ending that depends
on how the name is said, as in "to Tamika", is a best guess from its English spelling. Write it with a capital.

```csharp
uyghur.Search("I am hungry. Where is the station?").Count; // → 3
uyghur.Search("I saw Tamika")[1].Lemma; // → "Tamikaنى"
```

Numbers up to 999,999,999 are found in digits or in words: `21`, `21st`, `twenty-one`.
So are times, fractions and percentages: `five o'clock`, `quarter to five`, `5:30 pm`, `two thirds`, `10%`,
and counted things: `ten minutes`, `two hours ago`, `three days later`, `two big houses`.

Small words and verb endings may differ: "brushing my teeth" finds "to brush one's
teeth". A phrase that no entry has is answered part by part, if
there is an answer to most of them. The parts have the endings that English says in small words:

| English | Uyghur |
|---|---|
| I went, she is sleeping, did you see | باردىم، ئۇخلاۋاتىدۇ، كۆردىڭىزمۇ |
| the house was built by my father | ئۆي قۇرۇلدى، ئاتام تەرىپىدىن |
| I saw him, close the window, help my father | كۆردۈم ئۇنى، يېپىڭ دېرىزىنى، ياردەم بېرىڭ ئاتامغا |
| nobody came, I saw nothing | ھېچكىم كەلمىدى، كۆرمىدىم ھېچنەرسە |
| I have to go, should I go | كېتىشىم كېرەك، كېتىشىم كېرەكمۇ |
| this book, some people, a little water | بۇ كىتاب، بەزى كىشىلەر، ئازراق سۇ |
| the man who came, the house that he built | كەلگەن ئادەم، ئۇ قۇرغان ئۆي |
| give me the book, please sit | بېرىڭ ماڭا كىتابنى، ئولتۇرۇڭ |
| I want to go, he came to see me | خالايمەن كېتىشنى، كەلدى كۆرگىلى مېنى |
| he is afraid of dogs, let him go | قورقىدۇ ئىتتىن، كەتسۇن |
| whose book, he is not at home | كىمنىڭ كىتابى، ئۆيدە ئەمەس |
| at nine, how many books are there | سائەت توققۇزدا، قانچە كىتاب بار |
| as tall as my father, let my son go | ئاتامدەك ئېگىز، ئوغلۇم كەتسۇن |
| drinkable, reread, unpaid | ئىچكىلى بولىدىغان، قايتا ئوقۇماق، تۆلەنمىگەن |
| I was told, the man who has a car | ماڭا ئېيتىلدى، ماشىنىسى بار ئادەم |
| I know that he came | مەن بىلىمەن، ئۇنىڭ كەلگەنلىكىنى |
| when I was a child | بالا چېغىمدا |
| it will be hot, it may be true | ئىسسىق بولىدۇ، راست بولۇشى مۇمكىن |
| I know what he did | مەن بىلىمەن، نېمە، ئۇنىڭ قىلغانلىقىنى |
| where did he go, we live here | قەيەرگە، كەتتى، ياشايمىز، بۇ يەردە |
| he wants to be a doctor | خالايدۇ، دوختۇر بولۇشنى |
| I have a headache | بېشىم ئاغرىيدۇ |
| this is mine, a friend of mine | بۇ، مېنىڭكى، دوستۇم |
| he came and sat down | كەلدى، ئولتۇردى |
| the letter was written and sent | خەت، يېزىلدى، يوللاندى |
| sit down and eat | ئولتۇرۇڭ، يەڭ |
| the door opened | ئىشىك، ئېچىلدى |
| twice as big as this | ئىككى ھەسسە، چوڭ، بۇنىڭدىن |
| my father is old, the house is old | ئاتام، قېرى; ئۆي، كونا |
| one of my friends, all of us | دوستلىرىمنىڭ، بىرى; ھەممىمىز |
| you may be right, I was wrong | ھەقلىق بولۇشىڭىز مۇمكىن; خاتالاشتىم |
| I know what to do, who did you see | مەن بىلىمەن، نېمە، قىلىشنى; كىمنى، كۆردىڭىز |
| I disagree, didn't you eat | قوشۇلمايمەن; يېمىدىڭىزمۇ |
| isn't he sick, he no longer works | كېسەل ئەمەسمۇ; ئىشلىمەيدۇ + ئەمدى |
| I am not late, every two days | كېچىكمىدىم; ھەر ئىككى كۈندە |
| as soon as he came, on the fifth of May | ئۇ كەلگەن ھامان; 5-ماي كۈنى |
| he made me laugh, may I go | كۈلدۈردى + مېنى; كەتسەم بولامدۇ |
| the official said | ئەمەلدار دېدى |
| I wish you were here | كاشكى بۇ يەردە بولسىڭىز |
| when the water is hot | سۇ ئىسسىق بولغاندا |
| call me tomorrow | ماڭا تېلېفون قىلىڭ, ئەتە |
| I am not going to eat | يېمەيمەن |
| twice a day | كۈندە ئىككى قېتىم |
| he must have come | كەلگەن بولسا كېرەك |
| it cost a lot | قىممەت ئىدى |
| around the house | ئۆينىڭ ئەتراپىدا |
| more than ten years | ئون يىلدىن ئارتۇق |
| the children are tired | بالىلار ھارغىن |
| if you come, when he came, after eating | ئەگەر كەلسىڭىز، ئۇ كەلگەندە، يېگەندىن كېيىن |
| I am a good student, are you ready, he is not tired | ياخشى ئوقۇغۇچىمەن، تەييارمۇسىز، ھارغىن ئەمەس |
| the water is cold, my father has a house | سۇ سوغۇق، ئاتامنىڭ ئۆيى بار |
| I have a book, is there water, I don't have time | كىتابىم بار، سۇ بارمۇ، ۋاقتىم يوق |
| don't forget, let's eat | ئۇنتۇماڭ، يەيلى |
| my book, to the city, without sugar | كىتابىم، شەھەرگە، شېكەرسىز |
| under the table, with my friend | ئۈستەلنىڭ ئاستىدا، دوستۇم بىلەن |
| taller, the tallest | ئېگىزرەك، ئەڭ ئېگىز |

A verb stays an infinitive when its subject or tense is not clear, as in "my friend and I went". "You" is
the polite سىز. For an answer with endings, `Stem` is that of the dictionary word, so you can look
it up. The parts come in the order of the English. Each shows first the
meaning you asked for: `ئوچۇق` is "clear" and "open", and open in "the door is open".
It is not a translation.

```csharp
uyghur.Search("I am very tired")[0].Lemma; // → "بەك ھارغىنمەن"
uyghur.Search("I went to school")[0].Lemma; // → "مەكتەپكە باردىم"
uyghur.Search("to the city")[0].Lemma; // → "شەھەرگە"
uyghur.Search("to the city")[0].Stem; // → "شەھەر"
```

## Browse the words: `Browse`

Lists the words in the order of the Uyghur alphabet, a page at a time, with how many
there are in all. You can ask for one word class, for words that begin with certain
letters, for only the words that have a meaning, and for only the more common ones. The
options are `pos`, `start`, `explained`, `from`, `count` (100 unless you say
otherwise) and `common`. `common` goes from 1, for words seen now and then in books, to 8, for the most
frequent; 3 leaves some 9,800 words. Entries of two words or more count as 4.

```csharp
uyghur.Browse(pos: "verb", start: "ياز", count: 2).Entries.Select(e => e.Lemma); // → ["يازدۇرماق","يازغۇرماق"]
uyghur.Browse(pos: "verb", start: "ئۆت", common: 6).Entries.Select(e => e.Lemma); // → ["ئۆتكۈزمەك","ئۆتمەك"]
```

## Build a form: `Conjugate` and `Decline`

`Conjugate` is for verbs, `Decline` for everything else. Give the
[labels](grammar-labels.md) you want, in any order. You get every form with exactly
those labels, so there may be more than one, or none if they do not go together. Forms
whose endings come in the order you gave are listed first.

```csharp
uyghur.Conjugate("كەلمەك", "past", "1sg"); // → ["كەلدىم"]
uyghur.Conjugate("كەلمەك", "past", "reported", "3"); // → ["كەپتۇ","كېلىپتۇ"]
uyghur.Conjugate("كەلمەك", "past"); // → []
uyghur.Decline("شەھەر", "ablative"); // → ["شەھەردىن"]
uyghur.Decline("باش", "his-her-its-their"); // → ["بېشى"]
```

A finished verb needs a person: `past` alone gives nothing, `past` with `3` works.

## Change script: `Convert`

Rewrites a word or a whole text. The scripts are `arabic`, `latin` (ULY), `yengi`,
`turkish` and `cyrillic`. The other functions accept all of them and always
answer in Arabic script, so convert the answer if you need another.

```csharp
uyghur.Convert("ئۇيغۇرچە كىتاب", "latin"); // → "uyghurche kitab"
uyghur.Convert("ئۇيغۇرچە كىتاب", "ipa"); // → "ʔujʁurt͡ʃɛ kitɑp"
uyghur.Convert("ئۇيغۇرچە كىتاب", "cyrillic"); // → "уйғурчә китаб"
uyghur.Convert("uyğurçe", "arabic", "turkish"); // → "ئۇيغۇرچە"
```

The script is worked out from the letters. Where Latin letters fit more than one
alphabet, the one that gives the most known words is taken, so `yahxi` is ياخشى.
In a text typed without special letters, a word that is not one as it stands is spelt
as the word it is likeliest to be: `bolgan` is بولغان. To convert strictly letter by
letter, name the script, as in the last line. Words that do not fit are left alone.
`ipa` gives a broad phonetic transcription, without stress; it can be written but not read. An unknown
script name throws an `ArgumentException`.

## Your own meanings

Some words have no English meaning yet. `WithMeanings` returns a dictionary with
yours added, keyed by stem. They fill gaps and never replace built-in ones. It
loads the word list again, so keep the result instead of calling it each time.

```csharp
var mine = UyghurDictionary.WithMeanings(new Dictionary<string, string[]> { ["ئۆگەيسىن"] = ["to feel like an outsider"] });
mine.Lookup("ئۆگەيسىنمەك")[0].Meanings; // → ["to feel like an outsider"]
```

## Good to know

- In ASP.NET, register it once: `builder.Services.AddSingleton(UyghurDictionary.Default);`
- The first call loads the word list. Call `_ = UyghurDictionary.Default;` at
  startup if the first request must be fast.
- The grammar and most hand-written meanings have not been checked by a Uyghur
  speaker. See [known limits](../README.md#known-limits).

## Licence

The code is MIT. The word data is [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/):
your app can be closed source, but it must credit the sources in [NOTICE.md](../NOTICE.md),
and if you share a changed version of the word data, that must stay CC BY-SA 4.0.
