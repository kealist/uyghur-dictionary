// Port of js/src/sound.js, which explains the letters and fields used in the
// endings. Keep the two in step; tests/cases.json and tools/parity.sh check that they agree.
namespace Uyghur;

/// <summary>One ending in the grammar, and where it leads.</summary>
internal sealed record Arc(
    string Form, string[] Tags, string? To = null, string? Harmony = null, string? After = null,
    string? Voice = null, string? Keep = null, bool Possessive = false, bool Long = false, bool Raise = false,
    bool Root = false, bool Drop = false, bool Hold = false, bool Final = false)
{
    /// <summary>The letters the ending can begin with; null if it may add nothing.</summary>
    public string? AfterConsonant { get; } = FirstLetters(Form, vowel: false);

    public string? AfterVowel { get; } = FirstLetters(Form, vowel: true);

    /// <summary>The letters that each place of the ending can hold.</summary>
    public string[] PlacesAfterConsonant { get; } = Places(Form, vowel: false, Root);

    public string[] PlacesAfterVowel { get; } = Places(Form, vowel: true, Root);

    /// <summary>Starts with a linking vowel, which becomes y after some vowels.</summary>
    public bool Linked { get; } = Form is ['(', 'A' or 'I' or 'U' or 'i', ..];

    // What each symbol can begin with. An a or e may still weaken to i or é.
    private static string Sounds(char ch) => ch switch
    {
        'A' or 'a' or 'e' => "aeié",
        'U' => "uü",
        'I' => "iuü",
        'Q' => "qk",
        'D' => "dt",
        'H' => "ğq",
        'G' => "ğgqk",
        _ => ch.ToString(),
    };

    private static string[] Places(string form, bool vowel, bool root)
    {
        if (form.StartsWith('('))
        {
            var linksVowels = form[1] is 'A' or 'I' or 'U' or 'i';
            form = (linksVowels != vowel ? form[1..2] : "") + form[3..];
        }
        // The l of -wal- is lost in some forms.
        if (root && form.EndsWith('l')) form = form[..^1];
        return [.. form.Select(ch => ch switch { 'Y' => "yi", 'Z' => "yaeié", _ => Sounds(ch) })];
    }

    private static string? FirstLetters(string form, bool vowel)
    {
        var at = 0;
        var first = "";
        if (form.StartsWith('('))
        {
            var linksVowels = form[1] is 'A' or 'I' or 'U' or 'i';
            if (linksVowels != vowel) return Sounds(form[1]);
            if (linksVowels) first = "y"; // dé-yi-š, su-yu-m
            at = 3;
        }
        if (at >= form.Length) return null;
        return first + form[at] switch
        {
            'Y' => vowel ? "y" : "i",
            'Z' => vowel ? "y" : Sounds('A'),
            var ch => Sounds(ch),
        };
    }
}

internal sealed record Word(
    string Pos, string Code, string Stem, string Harmony, bool HarmonyGuessed, bool Fixed, bool FixedGuessed,
    string? Short, bool Variant, string[] Meanings,
    string? Lemma, string Start, string[] Tags, int Common)
{
    /// <summary>Where the last part of the word starts, if it changes like a word of its own.</summary>
    public int Root { get; init; }
}

/// <summary>A word so far, and what decides how the next ending joins it.</summary>
/// <param name="Text">The word so far, in code.</param>
/// <param name="Front">Whether the next ending takes front vowels.</param>
/// <param name="Fixed">Whether the last vowel stays as it is before an ending.</param>
/// <param name="Short">The stem used before a possessive vowel (ئورۇن, ئورن).</param>
/// <param name="Pos">The word class.</param>
/// <param name="Root">Where the last word or auxiliary verb starts.</param>
internal readonly record struct State(string Text, bool Front, bool Fixed, string? Short, string Pos, int Root)
{
    private const string Vowels = "aeouöüéi";
    private const string Rounded = "ouöü";
    // b and d are said p and t at the end of a syllable, so they count: كىتابقا.
    private const string Voiceless = "ptkqcšsxfhbd";
    private static readonly HashSet<string> LosesL = ["kel", "qal", "'al", "bol", "qil", "wal", "sal"];

    public static bool IsVowel(char ch) => Vowels.Contains(ch);

    private static char Last(string s) => s.Length == 0 ? '\0' : s[^1];

    private static char BeforeLast(string s) => s.Length < 2 ? '\0' : s[^2];

    private static int CountVowels(ReadOnlySpan<char> s)
    {
        var n = 0;
        foreach (var ch in s) if (IsVowel(ch)) n++;
        return n;
    }

    public static State ForStem(Word word) => new(
        word.Code, word.Harmony == "front", word.Fixed, word.Short, word.Pos,
        Math.Max(word.Root, word.Code.LastIndexOf(' ') + 1));

    private bool IsShort => CountVowels(Text.AsSpan(Root)) == 1;

    /// <summary>de- "say" and ye- "eat".</summary>
    private bool IsSayOrEat => Pos == "verb" && (Last(Text) is 'e' or 'é') && IsShort;

    /// <summary>su "water" becomes süy- before a possessive.</summary>
    private bool IsWater => Pos == "noun" && Last(Text) == 'u' && IsShort;

    private bool LosesItsL => LosesL.Contains(Text[Root..]);

    /// <summary>The start that this state shares with every form made from it.</summary>
    public string StableStart()
    {
        var end = Text.Length;
        if (Short is not null)
        {
            var same = 0;
            while (same < end && same < Short.Length && Text[same] == Short[same]) same++;
            end = same;
        }
        if (IsSayOrEat || IsWater) end = Math.Min(end, Text.Length - 1);
        if (!Fixed)
        {
            var last = Last(Text);
            if (last is 'a' or 'e') end = Math.Min(end, Text.Length - 1);
            else if (!IsVowel(last) && (BeforeLast(Text) is 'a' or 'e')) end = Math.Min(end, Text.Length - 2);
        }
        if (Pos == "verb" && LosesItsL) end = Math.Min(end, Text.Length - 1);
        return Text[..end];
    }

    public bool EndsInVowel => IsVowel(Last(Text));

    /// <summary>
    /// A quick look before joining: can the letters of the ending stand at the start of
    /// one of these, what the words being read have next?
    /// </summary>
    public bool MayFit(Arc arc, string[] rests)
    {
        var last = Last(Text);
        // These change the length of the stem, so the ending starts somewhere else.
        if (arc.Drop || (arc.Possessive && (Short is not null || last == 'u'))) return true;
        var vowel = IsVowel(last);
        var places = vowel ? arc.PlacesAfterVowel : arc.PlacesAfterConsonant;
        foreach (var rest in rests)
        {
            if (vowel && arc.Linked && rest.StartsWith('y')) return true; // dé-yi-š
            if (rest.Length < places.Length) continue;
            var at = 0;
            while (at < places.Length && places[at].Contains(rest[at])) at++;
            if (at == places.Length) return true;
        }
        return false;
    }

    public bool Allows(Arc arc)
    {
        if (arc.Drop && !LosesItsL) return false;
        if (arc.Hold && (Fixed || !Text.EndsWith("iye", StringComparison.Ordinal))) return false;
        var last = Last(Text);
        var afterVowel = IsVowel(last);
        if (arc.After == "C" && afterVowel) return false;
        if (arc.After == "V" && !afterVowel) return false;
        if (arc.After is { Length: > 1 } after && !Text.EndsWith(after, StringComparison.Ordinal)) return false;
        if (arc.Voice is null) return true;

        // -n- after l (él-in, bašla-n), -l- after the rest (yéz-il, oqu-l).
        var nearL = last == 'l' || (afterVowel && BeforeLast(Text) == 'l');
        var takesT = afterVowel ? !IsSayOrEat : !IsShort && (last is 'r' or 'y');
        return arc.Voice switch
        {
            "n" => nearL,
            "l" => !nearL,
            "t" => takesT,
            "dur" => !afterVowel && !takesT,
            "ur" => IsShort && (last is 'c' or 'š'),
            "guz" => IsSayOrEat || (!afterVowel && (IsShort || last is 't' or 'r')),
            _ => false,
        };
    }

    /// <summary>Joins one ending, applying harmony, assimilation and vowel weakening.</summary>
    public State Attach(Arc arc)
    {
        if (arc.Form.Length == 0) return arc.Hold ? this with { Fixed = true } : this;

        var text = Text;
        var front = Front;
        if (arc.Possessive && Short is not null)
        {
            text = Short;
            front = front || text.Contains('ü') || text.Contains('ö');
        }
        else if (arc.Possessive && IsWater)
        {
            text = text[..^1] + "üy";
            front = true;
        }
        if (arc.Drop) text = text[..^1];

        var ending = Spell(arc, text, front);
        text = Weaken(text, ending, arc);
        return new State(
            text + ending,
            arc.Harmony is null ? front : arc.Harmony == "front",
            // Only the last a/e of the stem itself is protected, not that of an ending.
            Fixed && CountVowels(ending) == 0,
            null, Pos,
            arc.Root ? text.Length + ending.IndexOf('w') : Root);
    }

    /// <summary>The ending as it sounds after a text.</summary>
    private string Spell(Arc arc, string text, bool front)
    {
        var form = arc.Form;
        var all = text;
        var at = 0;
        if (form[0] == '(')
        {
            var link = form[1];
            var afterVowel = IsVowel(Last(text));
            at = 3;
            if (link is 'A' or 'I' or 'U' or 'i')
            {
                var roundPossessive = arc.Possessive && Rounded.Contains(Last(text));
                if (!afterVowel) all += SoundOf(link, text, front);
                else if (roundPossessive || (arc.Long && IsSayOrEat)) all += "y" + SoundOf(link, text, front);
            }
            else if (afterVowel) all += link;
        }
        for (; at < form.Length; at++) all += SoundOf(form[at], all, front);
        return all[text.Length..];
    }

    /// <summary>One letter of a form as it sounds after the text so far.</summary>
    private static char SoundOf(char ch, string before, bool front)
    {
        var last = Last(before);
        var voiceless = Voiceless.Contains(last);
        switch (ch)
        {
            case 'A': return front ? 'e' : 'a';
            case 'U': return front ? 'ü' : 'u';
            case 'I':
                var at = before.AsSpan().LastIndexOfAny(Vowels);
                if (at < 0 || !Rounded.Contains(before[at])) return 'i';
                return front ? 'ü' : 'u';
            case 'Q': return front ? 'k' : 'q';
            case 'D': return voiceless ? 't' : 'd';
            case 'H': return voiceless ? 'q' : 'ğ';
            case 'G':
                if (voiceless || last is 'ğ' or 'g') return front && last != 'q' ? 'k' : 'q';
                return front ? 'g' : 'ğ';
            case 'Y': return IsVowel(last) ? 'y' : 'i';
            case 'Z': return IsVowel(last) ? 'y' : front ? 'e' : 'a';
            default: return ch;
        }
    }

    /// <summary>a and e weaken when the ending leaves them in an open syllable: bala → bali-lar, baš → béš-i.</summary>
    private string Weaken(string text, string ending, Arc arc)
    {
        var last = Last(text);
        var first = ending.Length == 0 ? '\0' : ending[0];
        var opens = !IsVowel(first) && ending.Length > 1 && IsVowel(ending[1]);
        if (IsSayOrEat) return text[..^1] + (opens && arc.Keep != "open" ? 'é' : 'e');
        if (Fixed || arc.Drop) return text;

        var isShort = CountVowels(Root < text.Length ? text.AsSpan(Root) : []) == 1;
        if (last is 'a' or 'e')
            return isShort || arc.Keep == "open" || !(opens || arc.Raise) ? text : text[..^1] + "i";
        var vowel = BeforeLast(text);
        if (IsVowel(last) || vowel is not ('a' or 'e') || !IsVowel(first) || arc.Keep == "closed") return text;
        if (!isShort) return text[..^2] + "i" + last;
        // In a short word e always weakens, a only before i, and not in the present: bar-idu.
        return vowel == 'e' || (first == 'i' && arc.Form[0] != 'Y') ? text[..^2] + "é" + last : text;
    }
}
