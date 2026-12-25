// Port of js/src/engine.js. Keep the two in step; tests/cases.json and
// tools/parity.sh check that they agree.
using System.Text.RegularExpressions;

namespace Uyghur;

internal sealed record Arc(
    string C, string V, string? V1, string? V1R, string[] Tags, string? To,
    string? Harmony, char? Only, char? Unless, char? Drop, bool Keep, bool Compound, bool Final)
{
    public static Arc Plain(string form) =>
        new(form, form, null, null, [], null, null, null, null, null, false, false, true);
}

internal sealed record Verb(
    string Code, string Stem, string Harmony, bool Guessed, bool Fixed,
    string[] Meanings, string[] Approximate, string? Turkish);

internal readonly partial record struct State(string Text, string Harmony, bool Single, bool Fixed)
{
    private const string Vowels = "aeouöüéi";
    private const string Voiceless = "ptcxsšfqkh";
    private const string VowelSymbols = "aeouöüéiıAUW";

    [GeneratedRegex("[aeiuüé]w(al|et|er)$|^'ekel$", RegexOptions.CultureInvariant)]
    private static partial Regex CompoundVerb();

    private static bool IsVowel(char ch) => Vowels.Contains(ch);

    private static int LastVowel(string s)
    {
        for (var i = s.Length - 1; i >= 0; i--)
            if (IsVowel(s[i])) return i;
        return -1;
    }

    /// <summary>The part of a surface form that no later suffix can change.</summary>
    public static string StablePart(string s)
    {
        var i = LastVowel(s);
        if (i >= 0 && i >= s.Length - 2 && (s[i] is 'a' or 'e')) return s[..i];
        return s.EndsWith('l') ? s[..^1] : s;
    }

    public static State ForStem(Verb verb) => new(
        verb.Code, verb.Harmony,
        verb.Code.Count(IsVowel) == 1 || CompoundVerb().IsMatch(verb.Code), verb.Fixed);

    private string Pick(Arc arc)
    {
        if (Text.Length == 0 || !IsVowel(Text[^1])) return arc.C;
        if (Single && (Text[^1] is 'u' or 'ü') && arc.V1R is not null) return arc.V1R;
        if (Single && arc.V1 is not null) return arc.V1;
        return arc.V;
    }

    public bool Allows(Arc arc)
    {
        if (arc.Drop is { } drop) return Text.EndsWith(drop);
        if (arc.Only is null && arc.Unless is null) return true;
        var consonant = Text.LastOrDefault(ch => !IsVowel(ch));
        return arc.Only is { } only ? consonant == only : consonant != arc.Unless;
    }

    /// <summary>Join one suffix, applying harmony, assimilation and vowel weakening.</summary>
    public State Attach(Arc arc)
    {
        var pattern = Pick(arc);
        var back = Harmony == "back";
        var text = arc.Drop is null ? Text : Text[..^1];

        if (pattern.Length > 0 && arc.Drop is null && !Fixed)
        {
            var at = LastVowel(text);
            var vowel = at < 0 ? '\0' : text[at];
            var endsInVowel = at == text.Length - 1;
            var startsWithVowel = VowelSymbols.Contains(pattern[0]);
            var opens = endsInVowel
                ? !startsWithVowel && pattern.Length > 1 && VowelSymbols.Contains(pattern[1])
                : at == text.Length - 2 && startsWithVowel;
            if (opens && !(arc.Keep && endsInVowel) && (vowel is 'a' or 'e'))
            {
                var weak = 'i';
                if (Single) weak = vowel == 'e' || (pattern[0] is 'i' or 'U') ? 'é' : vowel;
                text = text[..at] + weak + text[(at + 1)..];
            }
        }

        foreach (var symbol in pattern)
        {
            var prev = text.Length == 0 ? '\0' : text[^1];
            var voiceless = Voiceless.Contains(prev);
            text += symbol switch
            {
                'A' => back ? 'a' : 'e',
                'W' => back ? 'u' : 'ü',
                'K' => back ? 'q' : 'k',
                'ı' => 'i',
                'D' => voiceless ? 't' : 'd',
                'G' when voiceless || (prev is 'ğ' or 'g') => back ? 'q' : 'k',
                'G' => back ? 'ğ' : 'g',
                'U' => Rounded(text),
                _ => symbol,
            };
        }

        return pattern.Length == 0
            ? this with { Text = text, Harmony = arc.Harmony ?? Harmony }
            : new State(text, arc.Harmony ?? Harmony, arc.Compound, false);
    }

    private static char Rounded(string text)
    {
        var i = LastVowel(text);
        return i < 0 ? 'i' : text[i] switch { 'o' or 'u' => 'u', 'ö' or 'ü' => 'ü', _ => 'i' };
    }
}
