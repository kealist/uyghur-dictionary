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

    [Fact]
    public void ExtraMeaningsFillGapsAndNeverReplaceBuiltInOnes()
    {
        var dict = UyghurDictionary.WithMeanings(new Dictionary<string, string[]>
        {
            ["شورا"] = ["to absorb"],
            ["كەل"] = ["wrong"],
        });
        Assert.Equal(["to absorb"], dict.Analyze("شورىدى")[0].Entry.Meanings);
        Assert.Equal(Dictionary.Lookup("كەل")[0].Meanings, dict.Lookup("كەل")[0].Meanings);
        Assert.Empty(Dictionary.Lookup("شورا")[0].Meanings);
    }

    [Fact]
    public void LookupFindsTheWordAnIrregularFormBelongsTo()
    {
        Assert.Equal("مەن", Assert.Single(Dictionary.Lookup("ماڭا")).Lemma);
        Assert.Single(Dictionary.Lookup("مەن"));
        Assert.Contains("was", Dictionary.Lookup("ئىدى")[0].Meanings);
    }

    [Fact]
    public void LookupTakesAnInfinitiveOrAStem()
    {
        Assert.Equal("كەلمەك", Dictionary.Lookup("كەل")[0].Lemma);
        Assert.NotEmpty(Dictionary.Lookup("كەلمەك")[0].Meanings);
    }
}
