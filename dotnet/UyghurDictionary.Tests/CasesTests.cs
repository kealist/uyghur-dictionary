using System.Globalization;
using System.Text.Json;
using Xunit;

namespace Uyghur.Tests;

public class CasesTests
{
    private static readonly JsonElement Shared =
        JsonDocument.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "cases.json"))).RootElement;

    private static readonly UyghurDictionary Dictionary = UyghurDictionary.Default;

    public static TheoryData<string, string, string> Cases() => Read("cases");

    public static TheoryData<string, string, string> Nouns() => Read("nouns");

    public static TheoryData<string, string, string> Others() => Read("others");

    private static TheoryData<string, string, string> Read(string section)
    {
        var data = new TheoryData<string, string, string>();
        foreach (var c in Shared.GetProperty(section).EnumerateArray())
            data.Add(c[0].GetString()!, c[1].GetString()!,
                string.Join(' ', c[2].EnumerateArray().Select(t => t.GetString())));
        return data;
    }

    public static TheoryData<string> NotVerbs() =>
        new(Shared.GetProperty("notVerbs").EnumerateArray().Concat(Shared.GetProperty("notWords").EnumerateArray())
            .Select(w => w.GetString()!));

    [Theory, MemberData(nameof(Cases))]
    public void ConjugatesAndAnalyzes(string verb, string form, string tags)
    {
        Assert.Contains(form, Dictionary.Conjugate(verb, tags.Split(' ')));
        Assert.Contains(Dictionary.Analyze(form), r => r.Entry.Lemma == verb && string.Join(' ', r.Tags) == tags);
    }

    [Theory, MemberData(nameof(Nouns)), MemberData(nameof(Others))]
    public void DeclinesAndAnalyzes(string noun, string form, string tags)
    {
        Assert.Contains(form, Dictionary.Decline(noun, tags.Split(' ')));
        Assert.Contains(Dictionary.Analyze(form), r => r.Entry.Lemma == noun && string.Join(' ', r.Tags) == tags);
    }

    [Theory, MemberData(nameof(NotVerbs))]
    public void RejectsOtherWords(string word) => Assert.Empty(Dictionary.Analyze(word));

    public static TheoryData<string, string, string> Spellings() => Read("spellings");

    public static TheoryData<string, string> ScriptTexts()
    {
        var data = new TheoryData<string, string>();
        foreach (var s in Shared.GetProperty("scripts").EnumerateArray()) data.Add(s[0].GetString()!, s[1].GetString()!);
        return data;
    }

    [Theory, MemberData(nameof(ScriptTexts))]
    public void ConvertsBetweenScripts(string script, string text)
    {
        var arabic = Shared.GetProperty("scripts")[0][1].GetString()!;
        Assert.Equal(text, Dictionary.Convert(arabic, script));
        Assert.Equal(arabic, Dictionary.Convert(text, "arabic", script));
        // Turkish-style spelling has to be named; the others show in the letters.
        if (script != "turkish") Assert.Equal(arabic, Dictionary.Convert(text, "arabic"));
    }

    [Theory, MemberData(nameof(Spellings))]
    public void ReadsOtherScripts(string word, string lemma, string tags) =>
        Assert.Contains(Dictionary.Analyze(word), r => r.Entry.Lemma == lemma && string.Join(' ', r.Tags) == tags);

    [Fact]
    public void BuildsTheUsualFormFirst()
    {
        foreach (var c in Shared.GetProperty("built").EnumerateArray())
        {
            var word = c[0].GetString()!;
            var tags = c[1].EnumerateArray().Select(t => t.GetString()!).ToArray();
            Assert.Equal(c[2].GetString(), Dictionary.Decline(word, tags).Concat(Dictionary.Conjugate(word, tags)).First());
        }
    }

    public static TheoryData<string, string> FirstReadings()
    {
        var data = new TheoryData<string, string>();
        foreach (var c in Shared.GetProperty("first").EnumerateArray()) data.Add(c[0].GetString()!, c[1].GetString()!);
        return data;
    }

    [Theory, MemberData(nameof(FirstReadings))]
    public void PutsTheLikeliestWordFirst(string word, string lemma) =>
        Assert.Equal(lemma, Dictionary.Analyze(word)[0].Entry.Lemma);

    public static TheoryData<string, string, string, string> Numbers()
    {
        var data = new TheoryData<string, string, string, string>();
        foreach (var c in Shared.GetProperty("numbers").EnumerateArray())
            data.Add(c[0].GetString()!, c[1].GetString()!, c[2].GetString()!, string.Join(' ', c[3].EnumerateArray().Select(t => t.GetString())));
        return data;
    }

    [Theory, MemberData(nameof(Numbers))]
    public void ReadsNumbersInDigits(string word, string lemma, string before, string tags)
    {
        var reading = Dictionary.Analyze(word)[0];
        Assert.Equal((lemma, before, tags), (reading.Entry.Lemma, reading.Before, string.Join(' ', reading.Tags)));
    }

    [Fact]
    public void GuessesTheEndingsOfUnknownNames()
    {
        foreach (var c in Shared.GetProperty("guess").EnumerateArray())
        {
            var found = Dictionary.Guess(c[0].GetString()!);
            Assert.Equal(c[1].GetString(), found?.Entry.Lemma ?? "");
            Assert.Equal(c[2].EnumerateArray().Select(t => t.GetString()!), found?.Tags ?? []);
        }
    }

    [Fact]
    public void BrowsesInAlphabeticalOrder()
    {
        foreach (var c in Shared.GetProperty("browse").EnumerateArray())
        {
            var pos = c[0].GetString()!;
            var page = Dictionary.Browse(pos == "" ? null : pos, c[1].GetString()!, count: 3);
            Assert.Equal(c[2].EnumerateArray().Select(t => t.GetString()!), page.Entries.Select(e => e.Lemma));
        }
    }

    [Fact]
    public void BrowsesOnlyCommonWords()
    {
        foreach (var c in Shared.GetProperty("browseCommon").EnumerateArray())
        {
            var pos = c[0].GetString()!;
            var page = Dictionary.Browse(pos == "" ? null : pos, c[1].GetString()!, common: c[2].GetInt32());
            Assert.Equal(c[3].EnumerateArray().Select(t => t.GetString()!), page.Entries.Select(e => e.Lemma));
        }
    }

    [Fact]
    public void DoesNotGuessAtALongText()
    {
        foreach (var (text, times) in new[] { ("كىتاب ", 500), ("maq", 80), ("o", 300) })
            Assert.Null(Dictionary.Guess(string.Concat(Enumerable.Repeat(text, times))));
    }

    [Fact]
    public void WorksOutTheScript()
    {
        foreach (var c in Shared.GetProperty("convert").EnumerateArray())
            Assert.Equal(c[1].GetString(), Dictionary.Convert(c[0].GetString()!, "arabic"));
    }

    [Fact]
    public void KeepsATurkishCapital() => Assert.Equal("Istanbul", Dictionary.Convert("İstanbul", "latin"));

    [Fact]
    public void ShowsTheMeaningAskedForFirst()
    {
        foreach (var c in Shared.GetProperty("gloss").EnumerateArray())
            Assert.Equal(c[2].GetString(), Dictionary.Search(c[0].GetString()!).First(e => e.Lemma == c[1].GetString()).Meanings[0]);
    }

    [Fact]
    public void WritesInFull()
    {
        foreach (var c in Shared.GetProperty("inFull").EnumerateArray())
            Assert.Equal(c[1].GetString(), Dictionary.InFull(c[0].GetString()!));
    }

    [Fact]
    public void SuggestsEnglishSpellings()
    {
        foreach (var c in Shared.GetProperty("correctEnglish").EnumerateArray())
            Assert.Equal(c[1].GetString(), Dictionary.CorrectEnglish(c[0].GetString()!));
        foreach (var c in Shared.GetProperty("suggestEnglish").EnumerateArray())
            Assert.Equal(c[1].GetString(), Dictionary.SuggestEnglish(c[0].GetString()!).FirstOrDefault() ?? "");
    }

    [Fact]
    public void SuggestsWordsOneLetterAway()
    {
        foreach (var c in Shared.GetProperty("suggest").EnumerateArray())
        {
            var (word, best) = (c[0].GetString()!, c[1].GetString()!);
            if (best == "") Assert.Empty(Dictionary.Suggest(word));
            else Assert.Contains(best, Dictionary.Suggest(word));
        }
    }

    public static TheoryData<string, string> Searches()
    {
        var data = new TheoryData<string, string>();
        foreach (var c in Shared.GetProperty("search").EnumerateArray())
            data.Add(c[0].GetString()!, string.Join('|', c[1].EnumerateArray().Select(t => t.GetString())));
        return data;
    }

    [Fact]
    public void WritesIpa()
    {
        foreach (var c in Shared.GetProperty("ipa").EnumerateArray())
            Assert.Equal(c[1].GetString(), Dictionary.Convert(c[0].GetString()!, "ipa"));
        Assert.Throws<ArgumentException>(() => Dictionary.Convert("kitɑp", "arabic", "ipa"));
    }

    [Fact]
    public void ReadsTexts()
    {
        foreach (var c in Shared.GetProperty("texts").EnumerateArray())
            Assert.Equal(
                c[1].EnumerateArray().Select(w => (w[0].GetString()!, w[1].GetInt32(), w[2].GetString())),
                Dictionary.AnalyzeText(c[0].GetString()!).Select(w => (w.Text, w.Start, w.Readings.FirstOrDefault()?.Entry.Lemma)));
    }

    [Fact]
    public void GivesTheRightSenseFirst()
    {
        foreach (var c in Shared.GetProperty("senses").EnumerateArray())
            Assert.Equal(
                c[1].EnumerateArray().Select(w => w.GetString()!),
                Dictionary.AnalyzeText(c[0].GetString()!).Select(w => w.Readings[0].Entry.Meanings[0]));
    }

    [Fact]
    public void ReadsTheRightWordsInTexts()
    {
        foreach (var c in Shared.GetProperty("firstReadings").EnumerateArray())
            Assert.Equal(
                c[1].EnumerateArray().Select(w => w.GetString()!),
                Dictionary.AnalyzeText(c[0].GetString()!).Select(w => $"{w.Readings[0].Entry.Pos}|{w.Readings[0].Entry.Stem}"));
    }

    [Theory, MemberData(nameof(Searches))]
    public void FindsWordsByMeaning(string english, string lemmas) =>
        Assert.Equal(lemmas, string.Join('|', Dictionary.Search(english).Take(lemmas.Split('|').Length).Select(e => e.Lemma)));

    [Fact]
    public void ListsANounThatCanLoseAVowelOnlyOnce() =>
        Assert.Single(Dictionary.Analyze("كۆڭۈلنى"));

    [Fact]
    public void ConvertKeepsCapitalsAndOtherTextAndRejectsUnknownScripts()
    {
        Assert.Equal("Qeshqer 1,5 km", Dictionary.Convert("Қәшқәр 1,5 km", "latin"));
        Assert.Throws<ArgumentException>(() => Dictionary.Convert("a", "greek"));
    }

    [Fact]
    public void ExtraMeaningsFillGapsAndNeverReplaceBuiltInOnes()
    {
        var added = new[] { "Zamzam water" };
        var dict = UyghurDictionary.WithMeanings(new Dictionary<string, string[]>
        {
            ["ئۆگەيسىن"] = ["to feel like an outsider"],
            ["ئابىزەمزەم"] = added,
            ["كەل"] = ["wrong"],
        });
        added[0] = "mutated";
        Assert.Equal(["to feel like an outsider"], dict.Analyze("ئۆگەيسىندى")[0].Entry.Meanings);
        Assert.Equal(["Zamzam water"], dict.Lookup("ئابىزەمزەم")[0].Meanings);
        Assert.Equal(Dictionary.Lookup("كەل")[0].Meanings, dict.Lookup("كەل")[0].Meanings);
        Assert.Empty(Dictionary.Lookup("ئۆگەيسىن")[0].Meanings);
        Assert.Empty(Dictionary.Lookup("ئابىزەمزەم")[0].Meanings);
        Assert.IsNotType<string[]>(Dictionary.Lookup("كەل")[0].Meanings);
    }

    [Fact]
    public void SearchHandlesMultiWordNumeralsUnknownNounsAndTurkishCulture()
    {
        Assert.Equal("يىگىرمە بىردىن ئارتۇق", Dictionary.Search("more than 21")[0].Lemma);
        Assert.Equal("يىگىرمە بەشتىن ئارتۇق", Dictionary.Search("over 25")[0].Lemma);
        Assert.NotNull(Dictionary.Search("I know the zzzzz I saw"));

        var previous = CultureInfo.CurrentCulture;
        try
        {
            CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo("tr-TR");
            Assert.Equal(
                Dictionary.Search("i came home, ate and slept").Select(e => e.Lemma),
                Dictionary.Search("I came home, ate and slept").Select(e => e.Lemma));
        }
        finally
        {
            CultureInfo.CurrentCulture = previous;
        }
    }

    [Fact]
    public void ConvertKeepsKeyboardSlipLookupBesideTurkishCapitalI() =>
        Assert.Equal("ئىستانبۇل بولغان", Dictionary.Convert("İstanbul bolgan", "arabic"));

    [Fact]
    public void LookupFindsTheWordAnIrregularFormBelongsTo()
    {
        Assert.Equal("مەن", Assert.Single(Dictionary.Lookup("ماڭا")).Lemma);
        Assert.Single(Dictionary.Lookup("مەن"));
        Assert.Contains("was", Dictionary.Lookup("ئىدى")[0].Meanings);
    }

    [Fact]
    public void TheCommonestWordsOfBooksAreAllRead()
    {
        var common = JsonDocument.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "common-words.json"))).RootElement;
        Assert.Empty(common.EnumerateArray().Select(pair => (Word: pair[0].GetString()!, Lemma: pair[1].GetString()))
            .Where(pair => Dictionary.Analyze(pair.Word).All(r => r.Entry.Lemma != pair.Lemma)).Select(pair => pair.Word));
    }

    [Fact]
    public void LookupTakesAnInfinitiveOrAStem()
    {
        Assert.Equal("كەلمەك", Dictionary.Lookup("كەل")[0].Lemma);
        Assert.NotEmpty(Dictionary.Lookup("كەلمەك")[0].Meanings);
    }
}
