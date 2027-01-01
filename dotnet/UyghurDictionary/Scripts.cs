// Port of js/src/scripts.js. Keep the two in step; tests/cases.json and
// tools/parity.sh check that they agree.
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Uyghur;

/// <summary>
/// Reads and writes Uyghur in its different scripts. The letter tables are in
/// data/grammar.json; everything goes through the internal code.
/// </summary>
internal sealed partial class Scripts
{
    private readonly Dictionary<char, char> _toCode;
    private readonly Dictionary<char, char> _toArabic;
    private readonly Dictionary<char, string> _normalize;
    private readonly Dictionary<char, string[]> _loose;
    private readonly (string Script, Dictionary<char, string[]> Others)[] _typed;
    private readonly string _yengiLetters;
    private readonly Dictionary<string, Dictionary<string, string>> _read = [];
    private readonly Dictionary<string, Dictionary<string, string>> _write = [];

    public Scripts(JsonElement grammar)
    {
        _toCode = grammar.GetProperty("alphabet").EnumerateObject()
            .ToDictionary(p => p.Name[0], p => p.Value.GetString()![0]);
        _toArabic = _toCode.ToDictionary(p => p.Value, p => p.Key);
        _normalize = grammar.GetProperty("normalize").EnumerateObject()
            .ToDictionary(p => p.Name[0], p => p.Value.GetString()!);
        _loose = Choices(grammar.GetProperty("loose"));
        _typed = [.. grammar.GetProperty("typed").EnumerateObject().Select(p => (p.Name, Choices(p.Value)))];
        _yengiLetters = grammar.GetProperty("yengiLetters").GetString()!;
        foreach (var script in grammar.GetProperty("scripts").EnumerateObject())
        {
            if (script.Value.TryGetProperty("read", out var read)) _read[script.Name] = Table(read);
            if (script.Value.TryGetProperty("write", out var write)) _write[script.Name] = Table(write);
        }
    }

    private static Dictionary<char, string[]> Choices(JsonElement json) =>
        json.EnumerateObject().ToDictionary(p => p.Name[0], p => p.Value.EnumerateArray().Select(s => s.GetString()!).ToArray());

    private static Dictionary<string, string> Table(JsonElement json) =>
        json.EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!, StringComparer.Ordinal);

    private static bool IsVowel(char ch) => State.IsVowel(ch);

    /// <summary>Drops quotation marks and other punctuation around a word.</summary>
    public static string TrimWord(string word) => Edges().Replace(word, "");

    [GeneratedRegex(@"^[^\p{L}\p{M}\p{N}]+|[^\p{L}\p{M}\p{N}]+\z")]
    private static partial Regex Edges();

    /// <summary>Arabic script to code, or null if a letter is not Uyghur.</summary>
    public string? Encode(string word)
    {
        if (EncodePlain(word) is { } plain) return plain;
        var clean = QuoteBeforeHamza().Replace(Invisible().Replace(word, "").Replace("\u064a\u0654", "\u0626", StringComparison.Ordinal), "");
        clean = PersianYeh().Replace(clean, "ي").Replace('\u06cc', 'ى');
        var text = string.Concat(clean.Select(ch => _normalize.TryGetValue(ch, out var s) ? s : ch.ToString()));
        return EncodePlain(Space().Replace(text, " ").Trim());
    }

    /// <summary>Letter by letter; null if something in the word is not a plain letter or a single space.</summary>
    private string? EncodePlain(string word)
    {
        var result = new StringBuilder(word.Length);
        var afterSpace = true;
        foreach (var ch in word)
        {
            if (!_toCode.TryGetValue(ch, out var code) || (afterSpace && code == ' ')) return null;
            afterSpace = code == ' ';
            result.Append(code);
        }
        return afterSpace && word.Length > 0 ? null : result.ToString();
    }

    public string Decode(string code) => string.Concat(code.Select(ch => _toArabic[ch]));

    /// <summary>Replaces the longest listed run at each point; null if something is not listed.</summary>
    private static string? Translate(string text, Dictionary<string, string> table)
    {
        var result = new StringBuilder(text.Length);
        for (var at = 0; at < text.Length;)
        {
            var size = Math.Min(3, text.Length - at);
            while (size > 0 && !table.ContainsKey(text.Substring(at, size))) size--;
            if (size == 0) return null;
            result.Append(table[text.Substring(at, size)]);
            at += size;
        }
        return result.ToString();
    }

    private static string Lower(string word) =>
        Space().Replace(Invisible().Replace(word, "").Replace('İ', 'i').ToLowerInvariant(), " ").Trim();

    // Persian keyboards have one letter for ي and ى: beside a vowel it is ي.
    [GeneratedRegex(@"(?<=[اەېىوۇۆۈ])\u06cc|\u06cc(?=[اەېىوۇۆۈ])")]
    private static partial Regex PersianYeh();

    [GeneratedRegex(@"\s+")]
    private static partial Regex Space();

    /// <summary>What a Latin or Cyrillic spelling can stand for, likeliest first.</summary>
    private string[] ReadAs(string word, string script)
    {
        var raw = Translate(word, _read[script]);
        if (string.IsNullOrEmpty(raw)) return [];
        // Arabic script writes ئ before a vowel that starts a word; elsewhere the
        // apostrophe only counts before a vowel (sa'et), not when it splits n'g.
        var code = string.Concat(raw.Where((ch, i) => ch != '\'' || (i + 1 < raw.Length && IsVowel(raw[i + 1]))));
        if (code.Length > 0 && IsVowel(code[0])) code = "'" + code;
        var split = string.Concat(code.Select((ch, i) =>
            i > 0 && IsVowel(ch) && (code[i - 1] == ' ' || IsVowel(code[i - 1])) ? $"'{ch}" : ch.ToString()));
        return split == code ? [code] : [split, code];
    }

    /// <summary>With o, u and e also standing for ö, ü and é, as typed without accents.</summary>
    public string[] ReadLoosely(string word) => ReadWith(Lower(TrimWord(word)), "latin", _loose, 256);

    /// <summary>
    /// Groups of codes for a word typed on a keyboard that lacks some letters of its
    /// alphabet: bolgan for bolghan, kandak for ⱪandaⱪ, кандак for қандақ.
    /// </summary>
    public IEnumerable<string[]> AsTyped(string given)
    {
        var word = Lower(TrimWord(given));
        if (Arabic().IsMatch(word)) yield break;
        var cyrillic = Cyrillic().IsMatch(word);
        foreach (var (script, others) in _typed)
            if ((script == "cyrillic") == cyrillic) yield return ReadWith(word, script, others, 1024);
    }

    /// <summary>The same with some letters also standing for others; nothing if that makes more than <paramref name="most"/> spellings.</summary>
    private string[] ReadWith(string word, string script, Dictionary<char, string[]> others, int most) => ReadAs(word, script).SelectMany(code =>
    {
        List<string> all = [""];
        foreach (var ch in code)
        {
            string[] choices = others.TryGetValue(ch, out var s) ? s : [ch.ToString()];
            all = [.. all.SelectMany(start => choices.Select(c => start + c))];
            if (all.Count > most) return [];
        }
        return all;
    }).ToArray();

    /// <summary>Whether a word is Latin without any accent, so o, u and e may be ö, ü and é.</summary>
    public bool IsPlain(string word) => Plain().IsMatch(Lower(TrimWord(word)));

    /// <summary>The same, or Cyrillic with only the letters of a Russian keyboard.</summary>
    public bool IsBare(string word) => IsPlain(word) || Russian().IsMatch(Lower(TrimWord(word)));

    [GeneratedRegex(@"^[а-яё ]+\z")]
    private static partial Regex Russian();

    private bool IsYengi(string text) => text.Any(ch => _yengiLetters.Contains(ch));

    /// <summary>
    /// Which Latin alphabet a text is in. One ə settles it for every word, also those
    /// that would mean something else alone: qong is چوڭ beside mən. So does a c that
    /// is not ch in a text with ş, ç or ğ: there can is جان.
    /// </summary>
    public string LatinOf(string text)
    {
        var small = text.ToLowerInvariant();
        if (IsYengi(small)) return "yengi";
        var plainC = small.Where((ch, i) => ch == 'c' && (i + 1 == small.Length || small[i + 1] != 'h')).Any();
        return plainC && small.Any("çşğ".Contains) ? "turkish" : "latin";
    }

    /// <summary>Spellings that leave out the apostrophe of mes'ul or düshmen'ge.</summary>
    private static string[] WithApostrophe(string[] codes) => codes.SelectMany(code => code.Select((ch, i) =>
        ch == 'ñ' && i + 1 < code.Length && IsVowel(code[i + 1]) ? $"{code[..i]}ng{code[(i + 1)..]}"
        : i > 0 && IsVowel(ch) && !IsVowel(code[i - 1]) && !"' ".Contains(code[i - 1]) ? $"{code[..i]}'{code[i..]}"
        : null).OfType<string>()).ToArray();

    /// <summary>Groups of possible codes for a word in any script; try each group in turn.</summary>
    public IEnumerable<string[]> Candidates(string given)
    {
        var word = TrimWord(given);
        if (Arabic().IsMatch(word))
        {
            if (Encode(word) is { Length: > 0 } code) yield return [code];
            yield break;
        }
        var text = Lower(word);
        if (Cyrillic().IsMatch(text))
        {
            yield return ReadAs(text, "cyrillic");
            yield return WithApostrophe(ReadAs(text, "cyrillic"));
            yield break;
        }
        var yengi = IsYengi(text);
        if (yengi) yield return ReadAs(text, "yengi");
        yield return ReadAs(text, "latin");
        yield return ReadAs(text, "turkish");
        yield return ReadAs(text, "common");
        if (!yengi) yield return ReadAs(text, "yengi");
        yield return ReadLoosely(text);
        yield return WithApostrophe(ReadAs(text, "latin"));
    }

    // A b, d or g that ends a word is said p, t or k: كىتاب is /kitɑp/.
    private static string Spoken(string code) =>
        FinalStop().Replace(code, m => m.Value switch { "b" => "p", "d" => "t", _ => "k" });

    [GeneratedRegex(@"[bdg](?= |\z)")]
    private static partial Regex FinalStop();

    /// <summary>Code to a script: arabic, latin, yengi, turkish, cyrillic or ipa. Only ipa shows a hamza that starts a word.</summary>
    public string Write(string code, string script) =>
        script == "arabic" ? Decode(code)
        : Translate(script == "ipa" ? Spoken(code) : (code.StartsWith('\'') ? code[1..] : code).Replace(" '", " "), _write[script])!;

    /// <summary>Rewrites a text in another script; words that do not fit are left alone.</summary>
    /// <remarks><paramref name="spell"/> may give the Arabic spelling of a word, or null to go by its letters.</remarks>
    public string Convert(string text, string to, string? from, Func<string, string, string?>? spell = null)
    {
        if (to != "arabic" && !_write.ContainsKey(to)) throw new ArgumentException($"unknown script: {to}", nameof(to));
        if (from is not null && from != "arabic" && !_read.ContainsKey(from))
            throw new ArgumentException($"unknown script: {from}", nameof(from));
        var latin = LatinOf(text);
        var result = WordPattern().Replace(text, match =>
        {
            var word = match.Value;
            var script = from ?? (Arabic().IsMatch(word) ? "arabic" : Cyrillic().IsMatch(word) ? "cyrillic" : latin);
            var spelt = script == "arabic" ? null : spell?.Invoke(word, script);
            var code = script == "arabic" || spelt is not null ? Encode(spelt ?? word) : ReadAs(Lower(word), script).FirstOrDefault();
            if (string.IsNullOrEmpty(code)) return word;
            var written = Write(code, to);
            if (written.Length == 0) return word;
            // .NET has no invariant small letter for İ, so it looks small already.
            return to == "ipa" || (word[0] != 'İ' && word[0] == char.ToLowerInvariant(word[0])) ? written : char.ToUpperInvariant(written[0]) + written[1..];
        });
        return to == "arabic"
            ? LatinMarks().Replace(result, m => m.Value switch { "," => "،", ";" => "؛", _ => "؟" })
            : ArabicMarks().Replace(result, m => m.Value switch { "،" => ",", "؛" => ";", _ => "?" });
    }

    /// <summary>As in رە‘ئىسى.</summary>
    [GeneratedRegex("['’ʼ‘`](?=\\u0626)")]
    private static partial Regex QuoteBeforeHamza();

    [GeneratedRegex(@"[\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069\u00ad\u0640\ufeff]")]
    private static partial Regex Invisible();

    [GeneratedRegex(@"^[a-z'’ʼ‘` ]+\z")]
    private static partial Regex Plain();

    [GeneratedRegex(@"[\u0600-\u06ff\ufb50-\ufefe]")]
    private static partial Regex Arabic();

    [GeneratedRegex(@"[\u0400-\u052f]")]
    private static partial Regex Cyrillic();

    [GeneratedRegex(@"[\p{L}\p{M}]+(?:['’ʼ‘`][\p{L}\p{M}]+)*")]
    private static partial Regex WordPattern();

    [GeneratedRegex(@"[,;?](?![0-9])")]
    private static partial Regex LatinMarks();

    [GeneratedRegex("[،؛؟]")]
    private static partial Regex ArabicMarks();
}
