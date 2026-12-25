using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Uyghur;

/// <summary>A dictionary entry.</summary>
/// <param name="Lemma">The infinitive, in Arabic script.</param>
/// <param name="Latin">The infinitive, in Latin letters.</param>
/// <param name="Stem">The stem that suffixes join to.</param>
/// <param name="Meanings">English meanings.</param>
/// <param name="ApproximateMeanings">Reached through a Turkish translation, so only a hint.</param>
/// <param name="Turkish">The Turkish translation those came from.</param>
public sealed record Entry(
    string Lemma, string Latin, string Stem,
    IReadOnlyList<string> Meanings, IReadOnlyList<string> ApproximateMeanings, string? Turkish);

/// <summary>One way to read a conjugated word.</summary>
/// <param name="Entry">The verb it comes from.</param>
/// <param name="Tags">What the suffixes mean, in order.</param>
/// <param name="Steps">The word as it grows, one suffix at a time, from the stem.</param>
public sealed record Reading(Entry Entry, IReadOnlyList<string> Tags, IReadOnlyList<string> Steps);

/// <summary>Uyghur verb dictionary that understands conjugated forms. Safe to share between threads.</summary>
public sealed partial class UyghurDictionary
{
    private static readonly Lazy<UyghurDictionary> Shared = new(() => WithMeanings(new Dictionary<string, string[]>()));

    private readonly Dictionary<char, char> _toCode;
    private readonly Dictionary<char, char> _toArabic;
    private readonly Dictionary<char, string> _normalize;
    private readonly Dictionary<char, string> _latin;
    private readonly Dictionary<string, List<Arc>> _arcs = [];
    private readonly List<Verb> _verbs = [];
    private readonly Dictionary<string, List<Verb>> _byStart = new(StringComparer.Ordinal);
    private readonly Arc _citation;
    private readonly string _start;

    /// <summary>The built-in dictionary, loaded on first use.</summary>
    public static UyghurDictionary Default => Shared.Value;

    /// <summary>Number of verbs in the dictionary.</summary>
    public int Count => _verbs.Count;

    /// <summary>The same dictionary with your own meanings added, by stem. They never replace built-in ones.</summary>
    public static UyghurDictionary WithMeanings(IReadOnlyDictionary<string, string[]> extra)
    {
        using var grammar = Resource("grammar.json");
        using var verbs = Resource("verbs.json");
        return new UyghurDictionary(grammar.RootElement, verbs.RootElement, extra);
    }

    private UyghurDictionary(JsonElement grammar, JsonElement lexicon, IReadOnlyDictionary<string, string[]> extra)
    {
        _toCode = grammar.GetProperty("alphabet").EnumerateObject()
            .ToDictionary(p => p.Name[0], p => p.Value.GetString()![0]);
        _toArabic = _toCode.ToDictionary(p => p.Value, p => p.Key);
        _normalize = CharMap(grammar.GetProperty("normalize"));
        _latin = CharMap(grammar.GetProperty("latin"));
        _citation = Arc.Plain(grammar.GetProperty("citation").GetString()!);
        _start = grammar.GetProperty("start").GetString()!;

        var states = grammar.GetProperty("states");
        foreach (var state in states.EnumerateObject()) Expand(states, state.Name);

        foreach (var json in lexicon.GetProperty("verbs").EnumerateArray())
        {
            var stem = Text(json, "stem")!;
            var meanings = Strings(json, "meanings");
            if (meanings.Length == 0 && extra.TryGetValue(stem, out var added)) meanings = added;
            var verb = new Verb(
                Encode(stem)!, stem, Text(json, "harmony")!, Flag(json, "harmonyGuessed"), Flag(json, "fixed"),
                meanings, Strings(json, "approx"), Text(json, "turkish"));
            _verbs.Add(verb);
            var key = State.StablePart(verb.Code);
            if (!_byStart.TryGetValue(key, out var list)) _byStart[key] = list = [];
            list.Add(verb);
        }
    }

    /// <summary>Every reading of a conjugated verb, simplest first.</summary>
    public IReadOnlyList<Reading> Analyze(string word)
    {
        var target = Encode(word);
        if (string.IsNullOrEmpty(target)) return [];
        var seen = new HashSet<string>(StringComparer.Ordinal);
        var found = new List<Reading>();
        bool Keep(string text, List<string> tags) =>
            target.StartsWith(State.StablePart(text), StringComparison.Ordinal);

        for (var end = 1; end <= target.Length; end++)
        {
            if (!_byStart.TryGetValue(target[..end], out var verbs)) continue;
            foreach (var option in verbs.SelectMany(Options))
            foreach (var hit in Walk(State.ForStem(option), _start, [], [option.Code], Keep))
            {
                if (hit.Text != target || !seen.Add($"{option.Stem}|{string.Join(' ', hit.Tags)}")) continue;
                found.Add(new Reading(Describe(option), hit.Tags, hit.Steps.ConvertAll(Decode)));
            }
        }
        return found.OrderBy(r => r.Steps.Count).ThenByDescending(r => r.Entry.Meanings.Count).ToList();
    }

    /// <summary>Dictionary entries for a stem or an infinitive.</summary>
    public IReadOnlyList<Entry> Lookup(string word) => Find(word).Select(Describe).ToList();

    /// <summary>The forms of a verb carrying exactly these tags, e.g. "past", "1sg".</summary>
    public IReadOnlyList<string> Conjugate(string word, params string[] tags)
    {
        // The grammar has loops, so only follow suffixes that were asked for.
        bool Asked(string text, List<string> used) =>
            used.All(t => used.Count(u => u == t) <= tags.Count(u => u == t));
        return Find(word)
            .SelectMany(verb => Walk(State.ForStem(verb), _start, [], [], Asked))
            .Where(hit => hit.Tags.Count == tags.Length)
            .Select(hit => Decode(hit.Text))
            .Distinct()
            .ToList();
    }

    private sealed record Hit(string Text, List<string> Tags, List<string> Steps);

    private IEnumerable<Hit> Walk(
        State state, string name, List<string> tags, List<string> steps, Func<string, List<string>, bool> keep)
    {
        foreach (var arc in _arcs[name])
        {
            if (!state.Allows(arc)) continue;
            var next = state.Attach(arc);
            List<string> nextTags = [.. tags, .. arc.Tags];
            if (!keep(next.Text, nextTags)) continue;
            List<string> nextSteps = arc.C.Length == 0 ? steps : [.. steps, next.Text];
            if (arc.Final) yield return new Hit(next.Text, nextTags, nextSteps);
            else
                foreach (var hit in Walk(next, arc.To!, nextTags, nextSteps, keep))
                    yield return hit;
        }
    }

    /// <summary>Where harmony is only a guess, try both; a final a/e follows it.</summary>
    private IEnumerable<Verb> Options(Verb verb)
    {
        if (!verb.Guessed)
        {
            yield return verb;
            yield break;
        }
        foreach (var harmony in new[] { "front", "back" })
        {
            var code = verb.Code;
            if (code[^1] is 'a' or 'e') code = code[..^1] + (harmony == "back" ? 'a' : 'e');
            yield return verb with { Code = code, Stem = Decode(code), Harmony = harmony };
        }
    }

    private IEnumerable<Verb> Find(string word)
    {
        var code = Encode(word);
        return code is null ? [] : _verbs.Where(v => v.Code == code || LemmaCode(v) == code);
    }

    private string LemmaCode(Verb verb) => State.ForStem(verb).Attach(_citation).Text;

    private Entry Describe(Verb verb)
    {
        var code = LemmaCode(verb);
        var latin = string.Concat(code.Select(ch => _latin.TryGetValue(ch, out var s) ? s : ch.ToString()));
        return new Entry(Decode(code), latin, verb.Stem, verb.Meanings, verb.Approximate, verb.Turkish);
    }

    [GeneratedRegex(@"[\u200b-\u200f\u202a-\u202e\u2066-\u2069\u0640\ufeff]")]
    private static partial Regex Invisible();

    private string? Encode(string word)
    {
        var clean = new StringBuilder();
        foreach (var ch in Invisible().Replace(word, "").Replace("\u064a\u0654", "\u0626", StringComparison.Ordinal))
            clean.Append(_normalize.TryGetValue(ch, out var plain) ? plain : ch.ToString());
        var letters = clean.ToString().Trim().ToCharArray();
        for (var i = 0; i < letters.Length; i++)
            if (!_toCode.TryGetValue(letters[i], out letters[i])) return null;
        return new string(letters);
    }

    private string Decode(string code) => string.Concat(code.Select(ch => _toArabic[ch]));

    private List<Arc> Expand(JsonElement states, string name)
    {
        if (_arcs.TryGetValue(name, out var done)) return done;
        var list = new List<Arc>();
        foreach (var arc in states.GetProperty(name).EnumerateArray())
        {
            if (Text(arc, "use") is { } use) list.AddRange(Expand(states, use));
            else list.Add(ReadArc(arc));
        }
        return _arcs[name] = list;
    }

    private static Arc ReadArc(JsonElement json)
    {
        var form = json.GetProperty("form");
        var plain = form.ValueKind == JsonValueKind.String ? form.GetString() : null;
        return new Arc(
            plain ?? Text(form, "c")!, plain ?? Text(form, "v")!,
            plain is null ? Text(form, "v1") : null, plain is null ? Text(form, "v1r") : null,
            [.. Strings(json, "tags"), .. Strings(json, "add")], Text(json, "to"), Text(json, "harmony"),
            Text(json, "only")?[0], Text(json, "unless")?[0], Text(json, "drop")?[0],
            Flag(json, "keep"), Flag(json, "compound"), Flag(json, "final"));
    }

    private static JsonDocument Resource(string name)
    {
        using var stream = typeof(UyghurDictionary).Assembly.GetManifestResourceStream(name)!;
        return JsonDocument.Parse(stream);
    }

    private static Dictionary<char, string> CharMap(JsonElement json) =>
        json.EnumerateObject().ToDictionary(p => p.Name[0], p => p.Value.GetString()!);

    private static string? Text(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) ? value.GetString() : null;

    private static bool Flag(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && value.GetBoolean();

    private static string[] Strings(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) ? [.. value.EnumerateArray().Select(v => v.GetString()!)] : [];
}
