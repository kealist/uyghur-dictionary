using System.Globalization;
using System.Collections.Concurrent;
using System.Runtime.CompilerServices;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Uyghur;

/// <summary>A dictionary entry.</summary>
/// <param name="Pos">verb, noun, name, adjective, pronoun, determiner, numeral, copula, conjunction,
/// postposition, adverb, interjection or particle.</param>
/// <param name="Lemma">The infinitive of a verb or the bare word, in Arabic script.</param>
/// <param name="Latin">The same in Latin letters.</param>
/// <param name="Ipa">A broad phonetic transcription (IPA), worked out from the spelling; empty for a number in digits.</param>
/// <param name="Stem">The stem that suffixes join to.</param>
/// <param name="Meanings">English meanings.</param>
/// <param name="Uncertain">True when the sources do not settle how this word changes, so its forms may be wrong.</param>
public sealed record Entry(
    string Pos, string Lemma, string Latin, string Ipa, string Stem,
    IReadOnlyList<string> Meanings, bool Uncertain)
{
    /// <inheritdoc />
    public bool Equals(Entry? other) => other is not null && Pos == other.Pos && Lemma == other.Lemma
        && Latin == other.Latin && Ipa == other.Ipa && Stem == other.Stem && Uncertain == other.Uncertain
        && Meanings.SequenceEqual(other.Meanings);

    /// <inheritdoc />
    public override int GetHashCode()
    {
        var hash = new HashCode();
        hash.Add(Pos);
        hash.Add(Lemma);
        hash.Add(Latin);
        hash.Add(Ipa);
        hash.Add(Stem);
        hash.Add(Uncertain);
        foreach (var m in Meanings) hash.Add(m);
        return hash.ToHashCode();
    }
}

/// <summary>One way to read a conjugated or declined word.</summary>
/// <param name="Entry">The word it comes from.</param>
/// <param name="Tags">What the suffixes mean, in order.</param>
/// <param name="Steps">The word as it grows, one suffix at a time, from the stem.</param>
/// <param name="StepTags">What each step adds: the tags of its suffix, with one list for every step.</param>
/// <param name="Before">In a hyphenated word such as قەلەم-دەپتەرلىرى, the parts before the last (قەلەم).</param>
public sealed record Reading(
    Entry Entry, IReadOnlyList<string> Tags, IReadOnlyList<string> Steps,
    IReadOnlyList<IReadOnlyList<string>> StepTags, string Before = "")
{
    /// <inheritdoc />
    public bool Equals(Reading? other) => other is not null && Entry.Equals(other.Entry) && Before == other.Before
        && Tags.SequenceEqual(other.Tags) && Steps.SequenceEqual(other.Steps)
        && StepTags.Count == other.StepTags.Count
        && StepTags.Zip(other.StepTags).All(pair => pair.First.SequenceEqual(pair.Second));

    /// <inheritdoc />
    public override int GetHashCode()
    {
        var hash = new HashCode();
        hash.Add(Entry);
        hash.Add(Before);
        foreach (var t in Tags) hash.Add(t);
        foreach (var s in Steps) hash.Add(s);
        foreach (var st in StepTags)
            foreach (var t in st) hash.Add(t);
        return hash.ToHashCode();
    }
}

/// <summary>A word of a text, or two words that are one entry.</summary>
/// <param name="Text">The word as written in the text.</param>
/// <param name="Start">Where it starts in the text.</param>
/// <param name="Readings">Likeliest first; empty if the word is not known.</param>
public sealed record TextWord(string Text, int Start, IReadOnlyList<Reading> Readings)
{
    /// <inheritdoc />
    public bool Equals(TextWord? other) => other is not null && Text == other.Text && Start == other.Start
        && Readings.SequenceEqual(other.Readings);

    /// <inheritdoc />
    public override int GetHashCode()
    {
        var hash = new HashCode();
        hash.Add(Text);
        hash.Add(Start);
        foreach (var r in Readings) hash.Add(r);
        return hash.ToHashCode();
    }
}

/// <summary>Some words of the dictionary, and how many there are in all.</summary>
public sealed record WordPage(int Total, IReadOnlyList<Entry> Entries)
{
    /// <inheritdoc />
    public bool Equals(WordPage? other) => other is not null && Total == other.Total
        && Entries.SequenceEqual(other.Entries);

    /// <inheritdoc />
    public override int GetHashCode()
    {
        var hash = new HashCode();
        hash.Add(Total);
        foreach (var e in Entries) hash.Add(e);
        return hash.ToHashCode();
    }
}

/// <summary>Uyghur dictionary that understands conjugated and declined forms. Safe to share between threads.</summary>
public sealed partial class UyghurDictionary
{
    private static readonly Lazy<UyghurDictionary> Shared = new(() => WithMeanings(new Dictionary<string, string[]>()));

    private readonly Scripts _scripts;
    private readonly Dictionary<string, List<Arc>> _arcs = [];
    private readonly List<Word> _words = [];
    private readonly Dictionary<string, List<Word>> _byStart = new(StringComparer.Ordinal);
    private readonly Arc _citation;
    private readonly (Regex Find, string Put)[][] _spellingStages, _slipStages;
    private readonly Regex _leftOut, _putIn, _owned;
    private readonly (string Stem, string BeforeVowel, string Vowels) _linked;
    private readonly Regex[] _havingPatterns;
    private readonly Regex _saysWhat;
    private readonly HashSet<string> _yet, _mayI, _notGot, _asksTo;
    private readonly string _allowed;
    private readonly string[][] _said;
    private readonly Dictionary<string, string> _makes;
    private readonly string _desireStem, _alsoAnd;
    private readonly Dictionary<string, string> _alsoWhoever, _howSoOwn;
    private readonly string _howSoFrom, _howSoWhy, _howSoHow;
    private readonly HashSet<string> _howSoNot;
    private readonly Dictionary<string, (string Owner, string End)> _desireEnds;
    private readonly Dictionary<string, string> _desireBeing, _desireWhose;
    private readonly HashSet<string> _notSo, _notAfterNoun, _whole, _notForced;
    private readonly Dictionary<string, HashSet<string>> _actedOn, _thingAfter, _howItIs;
    private readonly Dictionary<string, string> _months;
    private readonly Dictionary<string, string[]> _around;
    private readonly Dictionary<string, string> _pointing;
    private readonly Dictionary<string, string> _beingPersons, _beingPointers, _much, _beingWords, _personal;
    private readonly HashSet<string> _notOwned, _eaten, _orderedAt, _homeward, _lessons, _metWith, _metOnly;
    private readonly Dictionary<string, string> _havingLater, _havingAsker, _havingGiving, _havingGiven;
    private readonly Dictionary<string, string> _havers, _having;
    private readonly Dictionary<string, string> _owners;
    private readonly (string Particle, string Tag)[] _particles;
    private readonly string[] _ones, _tens;
    private readonly Dictionary<string, int> _values, _englishValues;
    private readonly Dictionary<string, string> _ordinals;
    private readonly Dictionary<string, string> _amounts, _counted, _helpers;
    private readonly Dictionary<string, Mode> _modes;
    private readonly Dictionary<string, HashSet<string>> _plainly;
    private readonly Dictionary<string, string> _stillSo, _heldWith, _heldWhat, _wholly, _aboutWho, _aboutBy, _aboutOwn, _aboutTo, _makesDo, _selves;
    private readonly HashSet<string> _ownThings;
    private readonly HashSet<string> _heldNot, _handedNot;
    private readonly HashSet<string> _subjects, _being, _wishes, _degrees, _beforeThing, _afterAction, _justDoing, _alwaysDoing, _splitIt, _splitAnywhere, _splitLast, _splitVerbs, _splitWhose, _notBefore, _pointers, _likings, _beforeLike, _motion, _manyWords, _times, _dayNames, _genitiveFirst, _measures, _spans, _helping, _saidAdverbs, _notAfter, _sameInPast, _short, _notPassive, _toSomeone;
    private readonly Dictionary<string, List<string>> _whomDone;
    private readonly Dictionary<string, string> _whomWith, _tongues, _takes, _moves, _asksThat, _gets, _breaks;
    private readonly HashSet<string> _oftenPer;
    private readonly Dictionary<string, string> _oftenSpans;
    private readonly string _oftenTime;
    private readonly HashSet<string> _goingsIs, _goingsNot, _goingsTo, _goingsWas, _goingsWasNot, _machines, _notFull, _notSkilled, _oldThings, _named, _namedThings;
    private readonly HashSet<string> _tongueVerbs, _movesTo, _seasons, _ages;
    private readonly HashSet<string> _alsoThings, _wishOpens, _wishPast, _lasting;
    private readonly Dictionary<string, string> _wishWords;
    private readonly Dictionary<string, string> _beforeAdjective, _beforeDoing, _comparedIrregular, _withEnding, _commands, _ownerTags, _whose, _persons, _asking;
    private readonly Dictionary<string, string[]> _plainTenses, _doingTenses, _passiveTenses;
    private readonly Dictionary<string, string> _pronounsSaid;
    private readonly Dictionary<string, Clause> _clauses;
    private readonly Dictionary<string, Relation> _relations;
    private readonly Relation _crossing;
    private readonly Dictionary<string, string> _saidSo, _saidEndings, _saidFacts, _beyond;
    private readonly string _roughlySaid;
    private readonly string[] _saidHappened;
    private readonly HashSet<string> _saidAsking, _saidOpeners, _saidIs, _saidKinds, _roughlyWords, _roughlyAlways, _roughlyAfter;
    private readonly Dictionary<string, string[]> _had, _acting;
    private readonly Dictionary<string, string> _placeWords, _needing, _neededWho;
    private readonly HashSet<string> _leadsTime, _eyes;
    private readonly string _leadsTimed;
    private readonly HashSet<string> _crossingOf, _crossingAfter, _notCounted;
    private readonly Relation _doneBy;
    private readonly Dictionary<string, Amount> _amountWords;
    private readonly Dictionary<string, string> _singular;
    private readonly HashSet<string> _mass;
    private readonly HashSet<string> _states, _sourceVerbs, _anyObject, _givesTo, _ownerVerbs, _tiredOf, _timeTo, _timeAlone, _goneAfter, _leaving, _leftPlaces;
    private readonly HashSet<string> _toldTo, _askedOf, _askingDone, _doneAlike, _nowToo, _staying;
    private readonly Dictionary<string, string> _reported, _reportedOwners, _reportedWhose;
    private readonly HashSet<string> _somewhere, _going, _ill, _joinedNot, _noObject, _still, _foldMuch, _agedPeople, _former, _agedBetween, _partMany, _notWhole, _rightWords, _rightBetween, _rightModes, _rightAfter, _howAsks, _howObject, _whomAsk, _whomAsks, _whomAfter, _oppositeHelpers, _requests, _cost, _costNot;
    private readonly Dictionary<string, string> _partWords, _partMass, _partOwners, _partWhose, _opposites, _alsoSo, _feels, _oppositeSays, _oppositeAsked, _howWhere, _whomKnow, _agedSays, _rightSays, _turns, _whichDay, _mineWords, _mineOwners, _mineEndings;
    private readonly string _fold, _foldMore, _mineEnding, _mineAsks;
    private readonly string _askedPlace;
    private readonly string _reportedAs, _time, _toDoIt;
    private readonly HashSet<string> _reportedAsks, _reportedAsked, _tellsSomeone, _didWords, _didBefore, _didAfter;
    private readonly Regex _later;
    private readonly Dictionary<string, string> _toldWhom, _askedFrom;
    private readonly HashSet<string> _notLikened, _apart, _alsoHow, _asQuality, _neverDerived;
    private readonly Dictionary<string, string> _derived, _derivedBefore;
    private readonly Dictionary<string, string> _likened, _timed, _timeEnds, _timeAfter, _howMany;
    private readonly Dictionary<string, string> _sources;
    private readonly (string Tag, HashSet<string> Verbs)[] _ruled;
    private readonly HashSet<string> _ruledBare, _ruledUnowned, _seenVerbs, _seemingVerbs, _notDoing, _feelings, _seeming, _gerundThanks, _gerundWords, _leadsPlain, _leadsDative, _leadsMoved;
    private readonly string _leadsVery, _leadsEnough;
    private readonly Dictionary<string, string> _leadsInstead;
    private readonly HashSet<string> _purposeVerbs, _wishVerbs, _otherVerbs;
    private readonly Dictionary<string, string[]> _ruledOwners;
    private readonly Dictionary<string, string> _gerundAfter, _leadsOrder;
    private readonly Dictionary<string, Dictionary<string, string>> _whomCases;
    private readonly HashSet<string> _links, _tellers, _clauseDays, _clausePlaces, _clauseRoads;
    private readonly HashSet<string> _means, _needPast, _needForced;
    private readonly Dictionary<string, string> _needOwners, _withObject;
    private readonly HashSet<string> _besidePersons, _besideOwners;
    private readonly int _besideWithin;
    private readonly List<(string Always, Lazy<Regex> Said, string As, List<(string From, string To)> Back, string? Drop, string? Cut, string Put, string? Stem)> _smoother;
    private readonly List<(string Word, string Means, bool Bare, List<string>? Before, string? Ending, int Back, List<string>? After, string? Own, bool Any, bool All, bool Owned, List<string>? Unless, string? Without, string? Has, string? Over, List<string>? Not, string? Moved, bool Free)> _senses;
    private readonly List<string> _besideOrders, _besideStates, _besideWhose, _besideAfter;
    private readonly string _besideNamed;
    private readonly (string Told, string Meant, string Building, List<string> Places) _besideGoing;
    private readonly (string Told, string Meant, HashSet<string> Things) _besideThrown;
    private readonly Dictionary<string, string[]> _needSaid;
    private readonly Dictionary<string, Dictionary<string, string>> _guesses;
    private readonly HashSet<string> _none, _nots, _stops, _someone, _people;
    private readonly Dictionary<string, string[]> _any;
    private readonly Dictionary<string, string> _nobodyThere;
    private readonly string _noWord;
    private readonly HashSet<string> _definite, _objectPointers, _objectVerbs, _goalVerbs, _givers;
    private readonly Dictionary<string, string> _objectPronouns, _goals;
    private readonly string _most, _dayAfter;
    private readonly HashSet<string> _plurals;
    private readonly string[] _confused;
    private readonly char[] _alphabet;
    private readonly Lazy<Dictionary<string, int>> _commonness;

    /// <summary>Every word with its letters, in the order of the alphabet. Made by the first browse.</summary>
    private readonly Lazy<List<(Word Word, string Code)>> _inOrder;
    private readonly HashSet<string> _rare, _settled, _finishes, _nounEndings;
    private readonly Dictionary<string, string> _respelled, _afterHyphen;
    private readonly int _mostWords; // how many words the longest entry has
    private readonly Dictionary<string, int> _phraseLength; // how many words the longest entry has that begins with a word
    private readonly HashSet<string> _guess; // the endings that a word not in the dictionary may carry
    private readonly Dictionary<string, string> _zeros;
    private readonly Dictionary<string, string> _irregular, _spellings;
    private readonly HashSet<string> _smallWords;

    /// <summary>Small words that do not matter inside a phrase.</summary>
    private readonly HashSet<string> _between;

    /// <summary>The entries that have each phrase without its small words.</summary>
    private readonly Lazy<Dictionary<string, List<int>>> _loosePlaces;
    private readonly Dictionary<string, List<string>> _bestAnswers;
    private readonly (Regex Find, string Put)[] _englishEndings;

    /// <summary>The places in _words of each word, by its letters and those it is listed under. Made by the first look-up.</summary>
    private readonly Lazy<ILookup<string, int>> _places;

    /// <summary>Each word with its meanings, made by the first search.</summary>
    private readonly Lazy<List<(Word Word, List<string> Parts)>> _meaningParts;

    /// <summary>Which of those have an English word in a meaning, or are a "pos|stem"; and each whole meaning, those of pairs apart.</summary>
    private readonly Lazy<(Dictionary<string, List<int>> Places, HashSet<string> Whole, HashSet<string> Paired)> _meaningPlaces;
    private readonly Lazy<Dictionary<string, int>> _englishWords;

    // Those of them that are the whole meaning of a common Uyghur word.
    private readonly HashSet<string> _everyday = new(StringComparer.Ordinal);

    private readonly Dictionary<string, string> _startStates;

    /// <summary>The built-in dictionary, loaded on first use.</summary>
    public static UyghurDictionary Default => Shared.Value;

    /// <summary>Number of words in the dictionary.</summary>
    public int Count => _words.Count;

    /// <summary>The same dictionary with your own meanings added, by stem. They never replace built-in ones.</summary>
    public static UyghurDictionary WithMeanings(IReadOnlyDictionary<string, string[]> extra)
    {
        using var grammar = Resource("grammar.json");
        using var verbs = Resource("verbs.json");
        using var nouns = Resource("nouns.json");
        using var functionWords = Resource("function-words.json");
        return new UyghurDictionary(
            grammar.RootElement, verbs.RootElement, nouns.RootElement, functionWords.RootElement, extra);
    }

    private UyghurDictionary(
        JsonElement grammar, JsonElement verbs, JsonElement nouns, JsonElement functionWords,
        IReadOnlyDictionary<string, string[]> extra)
    {
        _scripts = new Scripts(grammar);
        _citation = new Arc(grammar.GetProperty("citation").GetString()!, []);
        _spellingStages = SpellingStages(grammar.GetProperty("oldSpellings"));
        var linked = grammar.GetProperty("linked");
        _linked = (linked.GetProperty("stem").GetString()!, linked.GetProperty("beforeVowel").GetString()!, linked.GetProperty("vowels").GetString()!);
        _leftOut = new Regex(grammar.GetProperty("leftOut").GetString()!);
        _putIn = new Regex(grammar.GetProperty("putIn").GetString()!);
        _slipStages = [.. grammar.GetProperty("slips").EnumerateArray().Select(stage => RulesOf(stage).ToArray())];

        _confused = Strings(grammar, "confused");
        _alphabet = [.. grammar.GetProperty("alphabet").EnumerateObject()
            .Select(p => p.Value.GetString()![0]).Where(ch => ch is not (' ' or '\'')).Distinct()];
        _places = new(() => _words.SelectMany((w, at) => new[] { w.Code, LemmaCode(w) }.Distinct().Select(code => (code, at)))
            .ToLookup(pair => pair.code, pair => pair.at));
        _inOrder = new(() => [.. _words.Where(w => w.Lemma is null).Select(w => (Word: w, Code: LemmaCode(w)))
            .OrderBy(w => string.Concat(w.Code.Where(ch => ch != '\'').Select(ch => (char)(33 + Array.IndexOf(_alphabet, ch)))), StringComparer.Ordinal)]);
        _commonness = new(() => _words.GroupBy(w => $"{w.Pos}|{w.Stem}").ToDictionary(g => g.Key, g => g.Max(w => w.Common)));

        var ranking = grammar.GetProperty("ranking");
        _rare = [.. Strings(ranking, "rare")];
        _settled = [.. Strings(ranking, "settled")];
        _finishes = [.. Strings(ranking, "finishes")];
        _afterHyphen = grammar.GetProperty("afterHyphen").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!, StringComparer.Ordinal);
        // By code, so that it does not matter which ى or ك a word was typed with.
        var beside = grammar.GetProperty("beside");
        (_withObject, _besideWithin) = (Pairs(beside.GetProperty("withObject")), beside.GetProperty("within").GetInt32());
        (_besideOrders, _besideStates, _besideWhose, _besideAfter) = ([.. ListIn(beside, "orders")], [.. ListIn(beside, "states")], [.. ListIn(beside, "whose")], [.. ListIn(beside, "after")]);
        _besideNamed = beside.GetProperty("named").GetString()!;
        var thrown = beside.GetProperty("thrown");
        _besideThrown = (thrown.GetProperty("told").GetString()!, thrown.GetProperty("meant").GetString()!, [.. ListIn(thrown, "things")]);
        var going = beside.GetProperty("going");
        _besideGoing = (going.GetProperty("told").GetString()!, going.GetProperty("meant").GetString()!, going.GetProperty("building").GetString()!, [.. ListIn(going, "places")]);
        _senses = [.. beside.GetProperty("senses").EnumerateArray().Select(rule =>
        {
            List<string>? Listed(string name) => rule.TryGetProperty(name, out _) ? [.. ListIn(rule, name)] : null;
            string? Said(string name) => rule.TryGetProperty(name, out var said) ? said.GetString() : null;
            return (Said("word")!, Said("means")!, rule.TryGetProperty("bare", out _), Listed("before"), Said("ending"), rule.TryGetProperty("back", out var back) ? back.GetInt32() : 1, Listed("after"), Said("own"), rule.TryGetProperty("any", out _), rule.TryGetProperty("all", out _), rule.TryGetProperty("owned", out _), Listed("unless"), Said("without"), Said("has"), Said("over"), Listed("not"), Said("moved"), rule.TryGetProperty("free", out _));
        })];
        (_besidePersons, _besideOwners) = (ListIn(beside, "persons"), ListIn(beside, "owners"));
        _owned = new Regex(grammar.GetProperty("idioms").GetProperty("find").GetString()!, RegexOptions.CultureInvariant);
        _particles = [("", ""), .. grammar.GetProperty("idioms").GetProperty("particles").EnumerateObject().Select(p => (p.Name, p.Value.GetString()!))];
        _owners = grammar.GetProperty("idioms").GetProperty("owners").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!, StringComparer.Ordinal);
        _respelled = grammar.GetProperty("respelled").EnumerateObject().ToDictionary(p => _scripts.Encode(p.Name)!, p => p.Value.GetString()!, StringComparer.Ordinal);
        _nounEndings = [.. Strings(ranking, "nounEndings")];
        _guess = [.. Strings(grammar, "guess")];
        var numbers = grammar.GetProperty("numbers");
        _ones = Strings(numbers, "ones");
        _tens = Strings(numbers, "tens");
        _values = numbers.GetProperty("values").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetInt32());
        _englishValues = numbers.GetProperty("english").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetInt32());
        _ordinals = numbers.GetProperty("ordinals").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _numberNamed = new Regex(numbers.GetProperty("named").GetProperty("pattern").GetString()!);
        _namedAs = numbers.GetProperty("named").GetProperty("as").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _pointing = numbers.GetProperty("pointing").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _around = numbers.GetProperty("around").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToArray());
        _counted = numbers.GetProperty("counted").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _plurals = numbers.GetProperty("plurals").EnumerateArray().Select(p => p.GetString()!).ToHashSet();
        _amounts = numbers.GetProperty("amounts").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _zeros = numbers.GetProperty("zeros").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);

        var english = grammar.GetProperty("english");
        _sentenceEnds = [.. ListIn(english.GetProperty("sentences"), "ends").Select(end => new Regex(end, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))];
        var casual = english.GetProperty("casual");
        _casualAlone = casual.GetProperty("alone").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _casualWords = casual.GetProperty("words").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _casualPhrases = [.. casual.GetProperty("phrases").EnumerateArray().Select(pair => (new Regex(pair[0].GetString()!, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant), pair[1].GetString()!))];
        _irregular = english.GetProperty("irregular").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _spellings = english.GetProperty("spellings").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _subjects = english.GetProperty("subjects").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        HashSet<string> Split(string name) => english.GetProperty("split").GetProperty(name).EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        (_splitIt, _splitAnywhere, _splitLast, _splitVerbs, _splitWhose) = (Split("it"), Split("anywhere"), Split("last"), Split("verbs"), Split("whose"));
        _actedOn = english.GetProperty("actedOn").EnumerateObject().Where(p => p.Name != "about").ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToHashSet());
        _notForced = ListIn(english.GetProperty("compared"), "notForced");
        _howItIs = english.GetProperty("howItIs").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToHashSet());
        _thingAfter = english.GetProperty("thingAfter").EnumerateObject().Where(p => p.Name != "about").ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToHashSet());
        _beforeThing = english.GetProperty("beforeThing").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _alsoThings = english.GetProperty("alsoThings").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _plainly = english.GetProperty("plainly").EnumerateObject().Where(list => list.Value.ValueKind == JsonValueKind.Array).ToDictionary(list => list.Name, list => list.Value.EnumerateArray().Select(w => w.GetString()!).ToHashSet());
        var held = english.GetProperty("held");
        _ownThings = [.. ListIn(english.GetProperty("owned"), "verbs")];
        _selves = Pairs(english.GetProperty("owned").GetProperty("selves"));
        _makesDo = Pairs(english.GetProperty("owned").GetProperty("made"));
        var related = english.GetProperty("related");
        (_aboutWho, _aboutBy, _aboutOwn, _aboutTo) = (Pairs(related.GetProperty("who")), Pairs(related.GetProperty("by")), Pairs(related.GetProperty("own")), Pairs(related.GetProperty("to")));
        _wholly = Pairs(english.GetProperty("wholly").GetProperty("words"));
        _handedNot = ListIn(english.GetProperty("handed"), "not");
        (_heldWith, _heldWhat, _heldNot) = (Pairs(held.GetProperty("with")), Pairs(held.GetProperty("what")), ListIn(held, "not"));
        _stillSo = english.GetProperty("stillSo").EnumerateObject().ToDictionary(verb => verb.Name, verb => verb.Value.GetString()!);
        _alwaysDoing = english.GetProperty("alwaysDoing").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _justDoing = english.GetProperty("justDoing").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _afterAction = english.GetProperty("afterAction").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _degrees = english.GetProperty("degrees").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _most = english.GetProperty("compared").GetProperty("most").GetString()!;
        _comparedIrregular = english.GetProperty("compared").GetProperty("irregular").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        HashSet<string> Listed(string name) => english.GetProperty(name).EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        (_likings, _beforeLike) = (Listed("likings"), Listed("beforeLike"));
        (_pointers, _motion, _manyWords, _times) = (Listed("pointers"), Listed("motion"), Listed("plurals"), Listed("times"));
        var amounts = english.GetProperty("amounts");
        _amountWords = amounts.GetProperty("words").EnumerateObject().ToDictionary(p => p.Name, p => new Amount(Part(p.Value, "any"), Part(p.Value, "one"), Part(p.Value, "many"), Part(p.Value, "mass"),
            Part(p.Value, "quality"), Part(p.Value, "alone"), Part(p.Value, "itself"), p.Value.TryGetProperty("isBare", out _), p.Value.TryGetProperty("isMany", out _), p.Value.TryGetProperty("isOwner", out _)));
        _singular = amounts.GetProperty("singular").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _mass = amounts.GetProperty("mass").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        var ruled = english.GetProperty("ruled");
        HashSet<string> Rule(string name) => ruled.GetProperty(name).EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _ruled = [.. new[] { "accusative", "dative", "ablative" }.Select(name => (name, Rule(name)))];
        (_purposeVerbs, _wishVerbs, _otherVerbs) = (Rule("purpose"), Rule("wishes"), Rule("others"));
        (_ruledBare, _ruledUnowned, _seenVerbs, _seemingVerbs) = (Rule("bare"), Rule("unowned"), Rule("seen"), Rule("seeming"));
        _gerundWords = ListIn(english.GetProperty("gerunds"), "words");
        _leadsOrder = Pairs(english.GetProperty("leads").GetProperty("order"));
        _gerundThanks = ListIn(english.GetProperty("gerunds"), "thanks").ToHashSet();
        _gerundAfter = Pairs(english.GetProperty("gerunds").GetProperty("after"));
        var leads = english.GetProperty("leads");
        (_leadsPlain, _leadsDative, _leadsMoved) = ([.. ListIn(leads, "plain")], [.. ListIn(leads, "dative")], [.. ListIn(leads, "moved")]);
        (_leadsVery, _leadsEnough) = (leads.GetProperty("very").GetString()!, leads.GetProperty("enough").GetString()!);
        _leadsInstead = Pairs(leads.GetProperty("instead"));
        _ruledOwners = ruled.GetProperty("owners").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToArray());
        _links = english.GetProperty("relative").GetProperty("words").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        (_clauseDays, _clausePlaces, _clauseRoads) = (ListIn(english.GetProperty("relative"), "days"), ListIn(english.GetProperty("relative"), "places"), ListIn(english.GetProperty("relative"), "roads"));
        _tellers = english.GetProperty("relative").GetProperty("notAfter").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        var needs = english.GetProperty("needs");
        _means = english.GetProperty("means").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _needPast = needs.GetProperty("past").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _needForced = needs.GetProperty("forced").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _guesses = english.GetProperty("guesses").EnumerateObject().ToDictionary(p => p.Name, p => Pairs(p.Value));
        _needOwners = needs.GetProperty("owners").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _needSaid = needs.GetProperty("said").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToArray());
        var none = english.GetProperty("none");
        HashSet<string> None(string name) => none.GetProperty(name).EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        (_none, _nots, _stops, _someone, _people) = (None("words"), None("not"), None("stops"), None("subjects"), None("people"));
        _any = none.GetProperty("any").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToArray());
        _nobodyThere = none.GetProperty("there").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _noWord = none.GetProperty("no").GetString()!;
        var objects = english.GetProperty("objects");
        HashSet<string> Objects(string name) => objects.GetProperty(name).EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        (_objectPointers, _objectVerbs, _goalVerbs, _givers) = (Objects("pointers"), Objects("verbs"), Objects("goalVerbs"), Objects("givers"));
        _objectPronouns = objects.GetProperty("pronouns").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _sourceVerbs = Objects("sourceVerbs");
        _anyObject = Objects("anyObject");
        _givesTo = Objects("givesTo");
        var desire = english.GetProperty("desire");
        Dictionary<string, string> Desire(string name) => desire.GetProperty(name).EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!, StringComparer.Ordinal);
        (_desireStem, _desireBeing, _desireWhose) = (desire.GetProperty("stem").GetString()!, Desire("being"), Desire("whose"));
        var howSo = english.GetProperty("howSo");
        (_howSoFrom, _howSoWhy, _howSoHow) = (howSo.GetProperty("from").GetString()!, howSo.GetProperty("why").GetString()!, howSo.GetProperty("how").GetString()!);
        _howSoOwn = howSo.GetProperty("own").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!, StringComparer.Ordinal);
        _howSoNot = [.. howSo.GetProperty("not").EnumerateArray().Select(p => p.GetString()!)];
        var alsoSaid = english.GetProperty("also");
        _alsoAnd = alsoSaid.GetProperty("and").GetString()!;
        _alsoWhoever = alsoSaid.GetProperty("whoever").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!, StringComparer.Ordinal);
        _desireEnds = desire.GetProperty("ends").EnumerateObject().ToDictionary(p => p.Name, p => (p.Value[0].GetString()!, p.Value[1].GetString()!), StringComparer.Ordinal);
        _ownerVerbs = Objects("ownerVerbs");
        _tiredOf = Objects("tiredOf");
        _sources = objects.GetProperty("sources").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _states = english.GetProperty("told").GetProperty("states").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _goals = objects.GetProperty("goals").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        var having = english.GetProperty("having");
        _havingPatterns = [.. having.GetProperty("patterns").EnumerateArray().Select(p => new Regex(p.GetString()!, RegexOptions.CultureInvariant))];
        _notOwned = having.GetProperty("notOwned").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _eaten = ListIn(having, "eaten");
        _whomWith = Pairs(english.GetProperty("whomWith"));
        _whomDone = english.GetProperty("whomDone").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToList());
        (_metWith, _metOnly, _orderedAt, _homeward, _lessons) = (ListIn(english, "metWith"), ListIn(english, "metOnly"), ListIn(english, "orderedAt"), ListIn(english, "homeward"), ListIn(english, "lessons"));
        _havingGiven = Pairs(having.GetProperty("given"));
        (_havingLater, _havingAsker, _havingGiving) = (Pairs(having.GetProperty("later")), Pairs(having.GetProperty("asker")), Pairs(having.GetProperty("giving")));
        _havers = having.GetProperty("owners").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _having = having.EnumerateObject().Where(p => p.Value.ValueKind == JsonValueKind.String).ToDictionary(p => p.Name, p => p.Value.GetString()!);
        var what = english.GetProperty("saysWhat");
        Dictionary<string, string> Pairs(JsonElement of) => of.EnumerateObject().Where(p => p.Value.ValueKind == JsonValueKind.String).ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _beingWords = Pairs(what);
        _likened = Pairs(english.GetProperty("likened").GetProperty("whom"));
        _notLikened = english.GetProperty("likened").GetProperty("not").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _apart = Listed("apart");
        _alsoHow = Listed("alsoHow");
        _asQuality = Listed("asQuality");
        var toldTo = english.GetProperty("told").GetProperty("toldTo");
        (_toldWhom, _askedFrom) = (Pairs(toldTo.GetProperty("whom")), Pairs(toldTo.GetProperty("from")));
        _toldTo = toldTo.GetProperty("verbs").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _askedOf = toldTo.GetProperty("asked").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        var derived = english.GetProperty("derived");
        (_derived, _derivedBefore) = (Pairs(derived), Pairs(derived.GetProperty("before")));
        _neverDerived = derived.GetProperty("never").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        var timed = english.GetProperty("timed");
        (_timed, _timeEnds, _timeAfter, _howMany) = (Pairs(timed), Pairs(timed.GetProperty("ends")), Pairs(timed.GetProperty("after")), Pairs(timed.GetProperty("howMany")));
        var often = timed.GetProperty("often");
        (_oftenPer, _oftenSpans, _oftenTime) = ([.. often.GetProperty("per").EnumerateArray().Select(w => w.GetString()!)], Pairs(often.GetProperty("spans")), often.GetProperty("time").GetString()!);
        HashSet<string> TimeWords(string name) => timed.GetProperty(name).EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        (_whole, _months) = (TimeWords("whole"), Pairs(timed.GetProperty("months")));
        (_timeTo, _timeAlone, _goneAfter, _leaving, _leftPlaces) = (TimeWords("to"), TimeWords("alone"), TimeWords("goneAfter"), TimeWords("leaving"), TimeWords("places"));
        _saysWhat = new Regex(_beingWords["pattern"], RegexOptions.CultureInvariant);
        _notSo = what.GetProperty("notSo").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _notAfterNoun = what.GetProperty("notAfterNoun").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _personal = Pairs(what.GetProperty("personal"));
        (_beingPersons, _beingPointers, _much) = (Pairs(what.GetProperty("persons")), Pairs(what.GetProperty("pointers")), Pairs(what.GetProperty("much")));
        var told = english.GetProperty("told");
        HashSet<string> Words(string name) => told.GetProperty(name).EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        (_askingDone, _doneAlike, _nowToo, _staying) = (Words("askingDone"), Words("doneAlike"), Words("nowToo"), Words("staying"));
        var reported = english.GetProperty("told").GetProperty("reported");
        (_reportedOwners, _reportedWhose) = (Pairs(reported.GetProperty("owners")), Pairs(reported.GetProperty("whose")));
        HashSet<string> ListIn(JsonElement of, string name) => of.GetProperty(name).EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        (_reportedAsks, _reportedAsked, _tellsSomeone) = (ListIn(reported, "asks"), ListIn(reported, "asked"), ListIn(reported, "toSomeone"));
        var didIt = told.GetProperty("didIt");
        (_didWords, _didBefore, _didAfter, _toDoIt) = (ListIn(didIt, "words"), ListIn(didIt, "before"), ListIn(didIt, "after"), didIt.GetProperty("verb").GetString()!);
        _turnsOneself = ListIn(english.GetProperty("turns"), "oneself");
        (_turns, _noObject, _still) = (Pairs(english.GetProperty("turns").GetProperty("pairs")), ListIn(english.GetProperty("turns"), "noObject"), ListIn(english.GetProperty("turns"), "being"));
        var parts = english.GetProperty("parts");
        (_partWords, _partMass, _partOwners, _partWhose, _partMany) = (Pairs(parts.GetProperty("words")), Pairs(parts.GetProperty("mass")), Pairs(parts.GetProperty("owners")), Pairs(parts.GetProperty("whose")), ListIn(parts, "many"));
        var wish = english.GetProperty("wish");
        (_wishOpens, _wishPast, _lasting) = (ListIn(wish, "opens"), ListIn(wish, "past"), ListIn(wish, "lasting"));
        _wishWords = new() { ["word"] = wish.GetProperty("word").GetString()!, ["meaning"] = wish.GetProperty("meaning").GetString()!, ["if"] = wish.GetProperty("if").GetString()! };
        var opposite = english.GetProperty("opposite");
        (_opposites, _oppositeSays, _oppositeAsked) = (Pairs(opposite.GetProperty("verbs")), Pairs(opposite.GetProperty("says")), Pairs(opposite.GetProperty("asked")));
        (_makes, _notGot, _asksTo) = (Pairs(opposite.GetProperty("makes")), ListIn(opposite, "notGot"), ListIn(opposite, "asksTo"));
        _said = [.. opposite.GetProperty("said").EnumerateArray().Select(pair => pair.EnumerateArray().Select(w => w.GetString()!).ToArray())];
        (_yet, _mayI, _allowed) = (Words("yet"), Words("mayI"), told.GetProperty("allowed").GetString()!);
        (_oppositeHelpers, _requests, _cost, _costNot) = (ListIn(opposite, "helpers"), ListIn(opposite, "requests"), ListIn(opposite, "cost"), ListIn(opposite, "costNot"));
        (_seasons, _ages) = (ListIn(what, "seasons"), ListIn(what, "ages"));
        (_goingsIs, _goingsNot, _goingsTo) = (ListIn(opposite.GetProperty("goings"), "is"), ListIn(opposite.GetProperty("goings"), "not"), ListIn(opposite.GetProperty("goings"), "to"));
        (_goingsWas, _goingsWasNot) = (ListIn(opposite.GetProperty("goings"), "was"), ListIn(opposite.GetProperty("goings"), "wasNot"));
        (_gets, _breaks) = (Pairs(opposite.GetProperty("gets")), Pairs(opposite.GetProperty("breaks")));
        _gets.Remove("about");
        _breaks.Remove("about");
        _oldThings = ListIn(opposite, "oldThings");
        (_notFull, _notSkilled) = (ListIn(opposite, "notFull"), ListIn(opposite, "notSkilled"));
        (_machines, _named, _namedThings) = (ListIn(opposite, "machines"), ListIn(opposite.GetProperty("named"), "words"), ListIn(opposite.GetProperty("named"), "things"));
        _asksThat = Pairs(opposite.GetProperty("asks"));
        _asksThat.Remove("about");
        (_tongues, _takes, _moves) = (Pairs(opposite.GetProperty("tongues")), Pairs(opposite.GetProperty("takes")), Pairs(opposite.GetProperty("moves")));
        (_tongueVerbs, _movesTo) = (ListIn(opposite, "tongueVerbs"), ListIn(opposite, "movesTo"));
        (_alsoSo, _feels) = (Pairs(what.GetProperty("alsoSo")), Pairs(what.GetProperty("feels")));
        var howTo = english.GetProperty("howTo");
        (_howAsks, _howObject, _howWhere) = (ListIn(howTo, "asks"), ListIn(howTo, "accusative"), Pairs(howTo.GetProperty("where")));
        var whomRules = english.GetProperty("whom");
        (_whomKnow, _whomAsk, _whomAsks, _whomAfter) = (Pairs(whomRules.GetProperty("know")), ListIn(whomRules, "ask"), ListIn(whomRules, "asks"), ListIn(whomRules, "after"));
        _whomCases = new[] { "who", "this", "that", "these", "those" }.ToDictionary(name => name, name => Pairs(whomRules.GetProperty(name)));
        var right = english.GetProperty("right");
        (_rightSays, _rightWords, _rightBetween, _rightModes, _rightAfter) = (Pairs(right.GetProperty("says")), ListIn(right, "words"), ListIn(right, "between"), ListIn(right, "modes"), ListIn(right, "after"));
        _notWhole = ListIn(english, "notWhole");
        var agedRules = english.GetProperty("aged");
        (_agedSays, _agedPeople, _former, _agedBetween) = (Pairs(agedRules.GetProperty("says")), ListIn(agedRules, "people"), ListIn(agedRules, "former"), ListIn(agedRules, "between"));
        var fold = english.GetProperty("fold");
        (_fold, _foldMore, _foldMuch) = (fold.GetProperty("word").GetString()!, fold.GetProperty("more").GetString()!, ListIn(fold, "much"));
        (_ill, _joinedNot, _whichDay) = (ListIn(told, "ill"), ListIn(told, "joinedNot"), Pairs(english.GetProperty("days").GetProperty("which")));
        var ownWords = english.GetProperty("mine");
        (_mineWords, _mineOwners, _mineEndings) = (Pairs(ownWords.GetProperty("words")), Pairs(ownWords.GetProperty("owners")), Pairs(ownWords.GetProperty("endings")));
        (_mineEnding, _mineAsks) = (ownWords.GetProperty("ending").GetString()!, ownWords.GetProperty("asks").GetString()!);
        var somewhere = english.GetProperty("somewhere");
        (_somewhere, _going, _askedPlace) = (ListIn(somewhere, "words"), ListIn(somewhere, "going"), somewhere.GetProperty("asked").GetString()!);
        _later = new Regex(_beingWords["later"], RegexOptions.CultureInvariant);
        (_reportedAs, _time) = (reported.GetProperty("as").GetString()!, english.GetProperty("told").GetProperty("time").GetString()!);
        _reported = new[] { "facts", "thoughts", "words" }.SelectMany(kind => reported.GetProperty(kind).EnumerateArray().Select(stem => (Stem: stem.GetString()!, kind))).ToDictionary(one => one.Stem, one => one.kind);
        Dictionary<string, string[]> Tenses(string name) => told.GetProperty(name).EnumerateObject().ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToArray());
        (_notDoing, _feelings, _seeming) = (Words("notDoing"), Words("feelings"), Words("seeming"));
        (_helping, _saidAdverbs, _notAfter, _sameInPast, _short) = (Words("between"), Words("adverbs"), Words("notAfter"), Words("sameInPast"), Words("short"));
        (_plainTenses, _doingTenses, _passiveTenses) = (Tenses("plain"), Tenses("doing"), Tenses("passive"));
        (_notPassive, _toSomeone) = (Words("notPassive"), Words("toSomeone"));
        _pronounsSaid = told.GetProperty("pronouns").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _clauses = told.GetProperty("clauses").EnumerateObject().ToDictionary(p => p.Name, p => new Clause(
            [.. p.Value.GetProperty("tags").EnumerateArray().Select(tag => tag.GetString()!)], Part(p.Value, "word"), p.Value.TryGetProperty("person", out _), p.Value.TryGetProperty("keeps", out _), Part(p.Value, "lead"), p.Value.TryGetProperty("owned", out _), p.Value.TryGetProperty("also", out _), p.Value.TryGetProperty("words", out var ofWhom) ? Pairs(ofWhom) : null));
        _persons = told.GetProperty("persons").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _asking = told.GetProperty("asking").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        (_genitiveFirst, _measures, _spans) = (Listed("genitiveFirst"), Listed("measures"), Listed("spans"));
        _whichOnes = english.GetProperty("whichOnes").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _wholeOnes = Listed("wholeOnes");
        _thenWhen = Listed("thenWhen");
        _smallWord = new[] { "in", "after", "goes", "comes", "places" }.ToDictionary(name => name, name => ListIn(english.GetProperty("smallWord"), name));
        _nounToo = Listed("nounToo");
        _pointed = english.GetProperty("pointed").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _whose = english.GetProperty("whose").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _doneBy = new Relation(null, english.GetProperty("doneBy").GetProperty("word").GetString(), null, null);
        _definite = english.GetProperty("definite").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _relations = english.GetProperty("relations").EnumerateObject().ToDictionary(p => p.Name, p => new Relation(
            Part(p.Value, "ending"), Part(p.Value, "word"), Part(p.Value, "place"), Part(p.Value, "placeEnding")));
        var said = english.GetProperty("saidToBe");
        _saidSo = new[] { "was", "not", "fact" }.ToDictionary(name => name, name => said.GetProperty(name).GetString()!);
        (_saidEndings, _saidFacts) = (Pairs(said.GetProperty("endings")), Pairs(said.GetProperty("facts")));
        (_saidAsking, _saidHappened) = ([.. ListIn(said, "asking")], [.. ListIn(said, "happened")]);
        (_saidOpeners, _saidIs, _saidKinds) = ([.. ListIn(said, "openers")], [.. ListIn(said, "is")], [.. ListIn(said, "kinds")]);
        var roughly = english.GetProperty("roughly");
        (_roughlyWords, _roughlyAlways, _roughlyAfter) = ([.. ListIn(roughly, "words")], [.. ListIn(roughly, "always")], [.. ListIn(roughly, "after")]);
        _roughlySaid = roughly.GetProperty("said").GetString()!;
        _beyond = Pairs(roughly.GetProperty("beyond"));
        var needing = english.GetProperty("having").GetProperty("needing");
        _neededWho = Pairs(needing.GetProperty("who"));
        _needing = needing.EnumerateObject().Where(p => p.Value.ValueKind == System.Text.Json.JsonValueKind.String).Concat(needing.GetProperty("whom").EnumerateObject()).ToDictionary(p => p.Name, p => p.Value.GetString()!);
        (_leadsTime, _leadsTimed) = (ListIn(english.GetProperty("leads"), "time"), english.GetProperty("leads").GetProperty("timed").GetString()!);
        _eyes = ListIn(english.GetProperty("right"), "eyes");
        _placeWords = english.GetProperty("somewhere").GetProperty("places").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _acting = english.GetProperty("acting").EnumerateObject().Where(p => p.Value.ValueKind == System.Text.Json.JsonValueKind.Array)
            .ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToArray());
        _had = english.GetProperty("none").GetProperty("had").EnumerateObject().Where(p => p.Value.ValueKind == System.Text.Json.JsonValueKind.Array)
            .ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(w => w.GetString()!).ToArray());
        var crossing = english.GetProperty("crossing");
        _crossing = new Relation(Part(crossing, "ending"), Part(crossing, "word"), null, null);
        _crossingOf = [.. ListIn(crossing, "of")];
        _crossingAfter = [.. ListIn(crossing, "after")];
        _notCounted = [.. ListIn(english, "notCounted")];
        _dayNames = english.GetProperty("days").GetProperty("names").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _dayAfter = english.GetProperty("days").GetProperty("after").GetString()!;
        _ownerTags = english.GetProperty("owners").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _commands = english.GetProperty("commands").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _notBefore = english.GetProperty("notBefore").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _withEnding = english.GetProperty("withEnding").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _beforeDoing = english.GetProperty("beforeDoing").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _beforeAdjective = english.GetProperty("beforeAdjective").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        _wishes = english.GetProperty("wishes").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _being = english.GetProperty("being").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _helpers = english.GetProperty("helpers").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
        static string? Part(JsonElement mode, string name) => mode.TryGetProperty(name, out var part) ? part.GetString() : null;
        _modes = english.GetProperty("modes").EnumerateObject().ToDictionary(p => p.Name, p => new Mode(
            p.Value.TryGetProperty("tags", out var tags) ? [.. tags.EnumerateArray().Select(tag => tag.GetString()!)] : null,
            Part(p.Value, "after"), Part(p.Value, "english"), Part(p.Value, "alone")));
        _smallWords = english.GetProperty("skip").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        var whether = english.GetProperty("whether");
        string[] WhetherAll(string name) => [.. whether.GetProperty(name).EnumerateArray().Select(one => one.GetString()!)];
        _whetherSaid = new Regex(whether.GetProperty("pattern").GetString()!, RegexOptions.CultureInvariant);
        (_whetherTold, _whetherTeller, _whetherEnding) = (whether.GetProperty("told").GetString()!, whether.GetProperty("teller").GetString()!, whether.GetProperty("ending").GetString()!);
        _whetherLone = whether.GetProperty("lone").EnumerateObject().ToDictionary(p => p.Name, p => (p.Value[0].GetString()!, p.Value[1].GetString()!, p.Value.GetArrayLength() > 2 ? p.Value[2].GetString()! : p.Name));
        _whetherBeing = [.. whether.GetProperty("being").EnumerateArray().Select(pair => (pair[0].GetString()!, pair[1].GetString()!))];
        (_whetherBefore, _whetherTenses, _whetherOwners) = (WhetherAll("before"), WhetherAll("tenses"), WhetherAll("owners"));
        var tellings = english.GetProperty("retold");
        static string? TextIn(JsonElement element, string name) => element.TryGetProperty(name, out var value) ? value.GetString() : null;
        static string[] AllIn(JsonElement element) => [.. element.EnumerateArray().Select(one => one.GetString()!)];
        _addedTo = new Regex(tellings.GetProperty("added").GetString()!, RegexOptions.CultureInvariant);
        _toldBefore = [.. tellings.GetProperty("before").EnumerateArray().Select(AllIn)];
        _toldPeople = [.. tellings.GetProperty("people").EnumerateArray().Select(one => (one[0].GetString()!, one[1].GetString()!))];
        _frames = [.. tellings.GetProperty("frames").EnumerateArray().Select(frame => new Frame(
            new Regex(frame.GetProperty("head").GetString()!, RegexOptions.CultureInvariant), TextIn(frame, "form") ?? "now", AllIn(frame.GetProperty("tense")),
            TextIn(frame, "end") ?? "", TextIn(frame, "wish"), frame.GetProperty("shown").GetString()!, frame.TryGetProperty("order", out _)))];
        _idioms = [.. tellings.GetProperty("idioms").EnumerateArray().Select(idiom =>
        {
            var (now, was, does, doing, tail) = (TextIn(idiom, "now")!, TextIn(idiom, "was")!, TextIn(idiom, "does")!, TextIn(idiom, "doing")!, TextIn(idiom, "tail")!);
            return new Idiom(new Regex($"^(?:(.+) )?({now}|{does}|{doing}) ({tail})$", RegexOptions.CultureInvariant), now, was, does, doing,
                TextIn(idiom, "who") is { } who ? new Regex($"^(?:{who})$", RegexOptions.CultureInvariant) : null, TextIn(idiom, "stem"), idiom.TryGetProperty("noOrder", out _));
        })];
        _smoother = [.. english.GetProperty("plainer").EnumerateArray().Select(rule => (
            PlainTextOf(rule.GetProperty("said").GetString()!),
            MadeWhenNeeded(rule.GetProperty("said").GetString()!),
            rule.GetProperty("as").GetString()!,
            rule.TryGetProperty("back", out var back) ? back.EnumerateArray().Select(pair => (pair[0].GetString()!, pair[1].GetString()!)).ToList() : [],
            rule.TryGetProperty("drop", out var drop) ? drop.GetString() : null,
            rule.TryGetProperty("cut", out var cut) ? cut.GetString() : null,
            rule.TryGetProperty("put", out var put) ? put.GetString()! : "",
            rule.TryGetProperty("stem", out var stem) ? stem.GetString() : null))];
        _bestAnswers = english.GetProperty("first").EnumerateObject()
            .ToDictionary(p => p.Name, p => p.Value.EnumerateArray().Select(word => word.GetString()!).ToList());
        _englishEndings = [.. english.GetProperty("endings").EnumerateArray()
            .Select(rule => (new Regex(rule[0].GetString()!), rule[1].GetString()!))];
        _englishWords = new(CountEnglish);
        _between = english.GetProperty("between").EnumerateArray().Select(w => w.GetString()!).ToHashSet();
        _loosePlaces = new(PlaceLoosely);
        _meaningPlaces = new(PlaceMeanings);
        _meaningParts = new(() => [.. _words
            .Where(w => w.Lemma is null && w.Meanings.Length > 0)
            .Select(w => (w, PartsOf(w.Meanings)))]);

        _startStates = grammar.GetProperty("start").EnumerateObject()
            .ToDictionary(p => p.Name, p => p.Value.GetString()!);

        var states = grammar.GetProperty("states");
        foreach (var state in states.EnumerateObject()) Expand(states, state.Name);

        Word WithExtra(Word word) =>
            word.Meanings.Length == 0 && extra.TryGetValue(word.Stem, out var added) && added.Length > 0
                ? word with { Meanings = [.. added] }
                : word;

        foreach (var json in verbs.GetProperty("verbs").EnumerateArray())
            Add(WithExtra(ReadWord(json, "verb")));
        foreach (var json in nouns.GetProperty("nouns").EnumerateArray()
            .Concat(functionWords.GetProperty("functionWords").EnumerateArray()))
            Add(WithExtra(ReadWord(json, Text(json, "pos")!)));
        _phraseLength = _words.Where(w => w.Code.Contains(' ')).Select(w => w.Code.Split(' '))
            .GroupBy(parts => parts[0]).ToDictionary(g => g.Key, g => g.Max(parts => parts.Length));
        _mostWords = _phraseLength.Values.DefaultIfEmpty(1).Max();
    }

    // Pairs such as ئاتا-ئانا "parents" are matched like two words, and shown with their hyphen.
    private static string Open(string word) => Hyphens().Replace(word, " ");

    private static bool IsPair(string stem) => stem.Contains('-');

    // Each space becomes the space or hyphen the entry has there: ئۈچ-تۆت يۈز "three or four hundred".
    private static string Show(string stem, string text)
    {
        if (!IsPair(stem)) return text;
        var gaps = new Queue<char>(stem.Where(c => c is ' ' or '-'));
        return string.Concat(text.Select(c => c != ' ' ? c : gaps.Count > 0 ? gaps.Dequeue() : '-'));
    }

    private Word ReadWord(JsonElement json, string pos)
    {
        var stem = Text(json, "stem")!;
        var shortStem = Text(json, "short");
        return new Word(
            pos, Encode(stem) ?? Encode(Open(stem))!, stem, Text(json, "harmony")!, Flag(json, "harmonyGuessed"),
            Flag(json, "fixed"), Flag(json, "fixedGuessed"), shortStem is null ? null : Encode(Open(shortStem)),
            shortStem is not null, Strings(json, "meanings"),
            Text(json, "lemma"), Text(json, "start") ?? _startStates[pos], Strings(json, "tags"),
            json.TryGetProperty("common", out var common) ? common.GetInt32() : 0)
        {
            Root = json.TryGetProperty("root", out var root) ? root.GetInt32() : 0,
        };
    }

    private void Add(Word word)
    {
        _words.Add(word);
        // Where the lexicon only guesses, the vowel may weaken: list the word under the shorter start.
        var unsure = word.FixedGuessed || word.HarmonyGuessed;
        var key = State.ForStem(unsure ? word with { Fixed = false } : word).StableStart();
        if (!_byStart.TryGetValue(key, out var list)) _byStart[key] = list = [];
        list.Add(word);
    }

    /// <summary>
    /// Every reading of a conjugated or declined word in any script, simplest first.
    /// In a word such as قەلەم-دەپتەرلىرى the last part carries the endings, so that is
    /// the part described; <see cref="Reading.Before"/> holds the rest (قاش).
    /// A pair that is an entry of its own, such as ئاتا-ئانا "parents", comes first, as one word.
    /// </summary>
    public IReadOnlyList<Reading> Analyze(string word) =>
        AnalyzeWord(word) is { Count: > 0 } readings ? readings : ReadChanged(word) is { Count: > 0 } changed ? changed : ReadSpokenNumber(word);

    // A word said twice: چوڭ-چوڭ "many big ones", قاراپ-قاراپ "looking again and again".
    // So said, a verb may end in ا or ە: ماڭا-ماڭا, from ماڭماق, is "walking on and on".
    private IEnumerable<Reading> SaidTwice(string word, List<Reading> said)
    {
        string[] ending = ["converb", "repeated"];
        var verbs = (word[^1] is 'ا' or 'ە' ? new[] { word, word[..^1] } : []).SelectMany(stem => ReadSingle(stem)
            .Where(r => r.Entry.Pos == "verb" && r.Tags.Count > 1 && r.Tags[^2] == "imperative" && r.Tags[^1] == "2sg" && r.Steps[^1] == stem
                && !r.Tags.Contains("old-spelling") && !r.Tags.Contains("negative"))
            .Select(r =>
            {
                string[] own = [.. r.StepTags[^1].SkipLast(2)];
                return r with
                {
                    Before = word,
                    Tags = [.. r.Tags.SkipLast(2), .. ending],
                    Steps = stem == word ? r.Steps : [.. r.Steps, word],
                    StepTags = stem == word ? [.. r.StepTags.SkipLast(1), [.. own, .. ending]] : [.. r.StepTags.SkipLast(1), own, ending],
                };
            }));
        var plain = said.Select(r => r with
        {
            Before = word,
            Tags = [.. r.Tags, "repeated"],
            StepTags = [.. r.StepTags.SkipLast(1), [.. r.StepTags[^1], "repeated"]],
        });
        return said.Count > 0 && said[0].Tags.Count == 0 ? plain.Concat(verbs) : verbs.Concat(plain);
    }

    // A word and its echo in پ or م: چاي-پاي is "tea and such", and ئات-پاتلىرى "his horses and such".
    private List<Reading> Echoed(string first, string last)
    {
        if (first.Length < 3 || last.Length < 2 || last[0] is not ('پ' or 'م') || first[0] == last[0] || last[1] != first[1]) return [];
        return [.. ReadSingle(first[0] + last[1..])
            .Where(r => r.Entry.Stem == first && r.Entry.Pos is ("noun" or "adjective" or "adverb" or "conjunction")
                && r.Entry.Meanings.Count > 0 && !r.Tags.Contains("old-spelling"))
            .Select(r => r with
            {
                Before = first,
                Tags = ["and-such", .. r.Tags],
                StepTags = [["and-such", .. r.StepTags[0]], .. r.StepTags.Skip(1)],
            })];
    }

    // Two parts that make one form: كەلدى-يۇ is كەلدىيۇ "came, but", and كىرە-كىرمەيلا,
    // the verb and then its negative, is "had hardly entered".
    private IEnumerable<Reading> Together(string[] parts)
    {
        if (parts.Length != 2) return [];
        var first = _scripts.Convert(parts[0], "arabic", null);
        var last = _scripts.Convert(parts[1], "arabic", null);
        if (_afterHyphen.TryGetValue(last, out var tag))
            return ReadSingle(first + last).Where(r => r.Tags.LastOrDefault() == tag && !r.Tags.Contains("imperative"));
        // "Towards" is never said twice, but "looking" is.
        if (first.Length > 0 && first == last)
            return SaidTwice(first, [.. ReadSingle(parts[1]).OrderBy(r => r.Entry.Pos == "postposition" ? 1 : 0)]);
        if (Echoed(first, last) is { Count: > 0 } such) return such;
        if (first.Length == 0 || !last.StartsWith(first[..^1], StringComparison.Ordinal)) return [];
        bool Matches(Reading r)
        {
            var at = r.StepTags.ToList().FindIndex(tags => tags.Contains("negative"));
            return at > 0 && r.Tags.Contains("converb") && new[] { "", "ا", "ە" }.Any(vowel => r.Steps[at - 1] + vowel == first);
        }
        return ReadSingle(last).Where(Matches).Select(r => r with
        {
            Before = first,
            Tags = [.. r.Tags, "no-sooner"],
            StepTags = [.. r.StepTags.Take(r.StepTags.Count - 1), [.. r.StepTags[^1], "no-sooner"]],
        });
    }

    // With standardOnly, no old spellings are tried.
    // كېلىدىغان-كەلمەيدىغان: a verb and then its negative, coming or not.
    private bool IsOrNot(string[] parts, Reading r) =>
        parts.Length == 1 && r.Entry.Pos == "verb" && r.Tags.Contains("negative") && ReadSingle(parts[0]).Any(one => one.Entry.Stem == r.Entry.Stem && !one.Tags.Contains("negative"));

    private IReadOnlyList<Reading> AnalyzeWord(string word, bool standardOnly = false)
    {
        var parts = Hyphens().Split(Scripts.TrimWord(word));
        var pairs = parts.Length > 1 ? ReadSingle(string.Join(' ', parts)).Concat(Together(parts)).ToList() : [];
        if (pairs.Any(r => r.Tags.Contains("repeated") || r.Tags.Contains("and-such"))) return [.. pairs];
        if (!parts[..^1].All(p => Number().IsMatch(p) || ReadSingle(p).Count > 0)) return [.. pairs];
        var before = string.Join('-', parts[..^1].Select(p => _scripts.Convert(p, "arabic", null)));
        // After a hyphen دە is the particle (چۈشتى-دە), not "say!".
        var last = parts[^1];
        return pairs.Concat((last.Length > 0 && char.IsAsciiDigit(last[0]) ? ReadNumber(last) : ReadSingle(last, standardOnly))
            .Select(r => r with { Before = string.Join('-', new[] { before, r.Before }.Where(p => p.Length > 0)) })
            .Select(r => IsOrNot(parts[..^1], r) ? r with { Tags = [.. r.Tags, "or-not"], StepTags = [.. r.StepTags.Take(r.StepTags.Count - 1), [.. r.StepTags[^1], "or-not"]] } : r)
            .OrderBy(r => parts.Length > 1 && r.Entry.Pos == "particle" ? 0 : 1))
            .ToList();
    }

    // The first word of an idiom may change. One listed with "his" is said of anyone: كۆزۈم يەتتى "I was
    // convinced" is كۆزى يەتمەك. And مۇ or لا may follow it: گەپمۇ قىلمىدى "did not even speak" is گەپ قىلماق.
    /// <summary>The word as an entry of several words begins with it, and the tags of what is changed.</summary>
    private (string Listed, string[] Tags)? AsListed(string code)
    {
        foreach (var (particle, tag) in _particles)
        {
            if (!code.EndsWith(particle, StringComparison.Ordinal)) continue;
            var word = code[..^particle.Length];
            string[] own = tag.Length > 0 ? [tag] : [];
            // A last a or e is weakened before these: ئېسىگە, ئېسىگىمۇ.
            string[] spelt = own.Length > 0 && word.EndsWith('i') ? [word, word[..^1] + "e", word[..^1] + "a"] : [word];
            foreach (var listed in spelt)
            {
                if (own.Length > 0 && _phraseLength.ContainsKey(listed)) return (listed, own);
                var match = _owned.Match(listed);
                if (!match.Success || !(match.Groups[1].Success || match.Groups[2].Success)) continue;
                var his = listed[..match.Index] + "i" + match.Groups[3].Value;
                if (!_phraseLength.ContainsKey(his)) continue;
                // ئىشىكنىڭ ئاچقۇچى is the key of the door, no "your opening the door".
                if (!match.Groups[3].Success && ReadSingle(_scripts.Decode(his)).FirstOrDefault()?.Tags is ["accusative"]) continue;
                string[] plural = match.Groups[1].Success ? ["plural"] : [];
                return (his, [.. plural, _owners.GetValueOrDefault(match.Groups[2].Value, "his-her-its-their"), .. own]);
            }
        }
        return null;
    }

    private List<Reading> ReadChanged(string said)
    {
        foreach (var code in _scripts.Candidates(said).SelectMany(codes => codes))
        {
            var first = code.Split(' ')[0];
            if (first == code || AsListed(first) is not { } found) continue;
            string typed = Decode(first), listed = Decode(found.Listed);
            var readings = ReadSingle(listed + Decode(code[first.Length..]))
                .Where(r => r.Entry.Pos == "verb" && r.Entry.Stem.StartsWith(listed + " ", StringComparison.Ordinal) && !r.Tags.Contains("old-spelling"))
                .Select(r => r with
                {
                    Tags = [.. found.Tags, .. r.Tags],
                    Steps = [.. r.Steps.Select(step => typed + step[listed.Length..])],
                    StepTags = [[.. found.Tags, .. r.StepTags[0]], .. r.StepTags.Skip(1)],
                }).ToList();
            if (readings.Count > 0) return readings;
        }
        return [];
    }

    /// <summary>
    /// The words of a text in order, each with its place and its readings. Words that
    /// are one entry together, such as ياردەم بەردى, come as one. So do the pieces of a word
    /// split at the end of a line, كىتاب-⏎لار, or by a stray space, such as قالغا ن, if one
    /// of them means nothing alone,
    /// and the words of a number, such as مىڭ توققۇز يۈز.
    /// </summary>
    public IReadOnlyList<TextWord> AnalyzeText(string text) =>
        // The mark at the start of some files is a blank in the other languages, and not in .NET.
        !text.Contains('\uFEFF') ? AnalyzeBlanks(text)
            : [.. AnalyzeBlanks(MarkOutsideWord().Replace(text, marks => new string(' ', marks.Length))).Select(word => word with { Text = text.Substring(word.Start, word.Text.Length) })];

    private List<TextWord> AnalyzeBlanks(string text)
    {
        var found = InText().Matches(text);
        var latin = _scripts.LatinOf(text);
        // In the alphabet of the whole text first, then in any other.
        IReadOnlyList<Reading> ReadAnew(string words) =>
            latin != "latin" && words.Any(char.IsAsciiLetter) && AnalyzeWord(_scripts.Convert(words, "arabic", latin)) is { Count: > 0 } readings
                ? readings : AnalyzeWord(words);
        var known = new Dictionary<string, IReadOnlyList<Reading>>();
        IReadOnlyList<Reading> Read(string words) =>
            known.TryGetValue(words, out var before) ? before : known[words] = ReadAnew(words);
        // Pieces are only joined into a word in standard spelling.
        var joins = new Dictionary<string, IReadOnlyList<Reading>>();
        IReadOnlyList<Reading> Joined(string word) =>
            joins.TryGetValue(word, out var before) ? before : joins[word] = AnalyzeWord(word, true);
        bool IsNumeral(Reading r) => r.Entry.Pos == "numeral" && _values.ContainsKey(r.Entry.Stem);
        // بىر يۈز is "one face" and ئىككى يۈزى "both sides of it", not 100 and 200.
        bool IsFace(Reading r) => r.Entry.Lemma == $"{_ones[1]} {_zeros["2"]}"
            || (r.Entry.Lemma.EndsWith(_zeros["2"], StringComparison.Ordinal) && r.Tags.Contains("his-her-its-their"));
        // The longest number in several words that begins with this one.
        (int Last, TextWord Word)? NumberAt(int i)
        {
            var last = i;
            while (last + 1 < found.Count && string.IsNullOrWhiteSpace(text[(found[last].Index + found[last].Length)..found[last + 1].Index])
                && Read(found[last].Value).Any(r => IsNumeral(r) && r.Tags.Count == 0) && Read(found[last + 1].Value).Any(IsNumeral)) last++;
            for (; last > i; last--)
            {
                var said = text[found[i].Index..(found[last].Index + found[last].Length)];
                var entry = Read(said);
                var readings = (entry.Count > 0 ? entry : ReadSpokenNumber(latin != "latin" ? _scripts.Convert(said, "arabic", latin) : said))
                    .Where(r => r.Entry.Pos == "numeral" && !IsFace(r)).ToList();
                if (readings.Count > 0) return (last, new TextWord(said, found[i].Index, readings));
            }
            return null;
        }
        // The longest entry of several words that begins with this one.
        (int Last, TextWord Word)? PhraseAt(int i)
        {
            var most = _scripts.Candidates(found[i].Value).SelectMany(codes => codes)
                .Select(code => _phraseLength.TryGetValue(code, out var most) || (AsListed(code) is { } changed && _phraseLength.TryGetValue(changed.Listed, out most)) ? most : 1).DefaultIfEmpty(1).Max();
            var last = i;
            while (last + 1 < Math.Min(found.Count, i + most)
                && string.IsNullOrWhiteSpace(text[(found[last].Index + found[last].Length)..found[last + 1].Index])) last++;
            for (; last > i; last--)
            {
                var said = text[found[i].Index..(found[last].Index + found[last].Length)];
                var readings = Read(said);
                if (readings.Count == 0) readings = ReadChanged(latin != "latin" ? _scripts.Convert(said, "arabic", latin) : said);
                if (readings.Count > 0) return (last, new TextWord(said, found[i].Index, readings));
            }
            return null;
        }
        var result = new List<TextWord>();
        // Whether something is given here, not gone to: پۇلنى مەكتەپكە بېرىۋاتىدۇ is no "going to school".
        bool IsGiving(int last, TextWord several, int at) =>
            result.LastOrDefault() is { } before && before.Readings.FirstOrDefault()?.Tags.LastOrDefault() == "accusative"
            && several.Readings[0].Tags.LastOrDefault() != "and-then" && several.Readings[0].Entry.Stem.EndsWith(" " + _besideGoing.Meant, StringComparison.Ordinal)
            && string.IsNullOrWhiteSpace(text[(before.Start + before.Text.Length)..found[at].Index])
            && Read(found[last].Value).Any(one => one.Entry.Stem == _besideGoing.Told && one.Entry.Pos == "verb");
        for (var i = 0; i < found.Count; i++)
        {
            var word = found[i];
            if ((NumberAt(i) ?? PhraseAt(i)) is { } several && !IsGiving(several.Last, several.Word, i))
            {
                result.Add(several.Word);
                i = several.Last;
                continue;
            }
            if (i + 1 < found.Count && found[i + 1] is var second && text[(word.Index + word.Length)..second.Index] is var gap
                && (LineEnd().IsMatch(gap) || Halved().IsMatch(gap) || Spaced().IsMatch(gap)))
            {
                var pair = Read($"{word.Value}-{second.Value}"); // چوڭ-⏎كىچىك and چوڭ - كىچىك keep the hyphen
                var whole = pair.Count > 0 && (pair[0].Before.Length == 0 || pair[0].Tags.Contains("no-sooner") || pair[0].Tags.Contains("repeated") || pair[0].Tags.Contains("and-such")) ? pair
                    : LineEnd().IsMatch(gap) || (Halved().IsMatch(gap) && (Read(word.Value).Count == 0 || Read(second.Value).Count == 0)) ? Read(word.Value + second.Value) : [];
                if (whole.Count > 0 && whole[0].Entry.Meanings.Count > 0 && !whole[0].Tags.Contains("old-spelling"))
                {
                    // ئۈچ - تۆت يۈز is "three or four hundred".
                    var end = second.Index + second.Length;
                    if (whole[0].Entry.Pos == "numeral" && i + 2 < found.Count && found[i + 2] is var third && string.IsNullOrWhiteSpace(text[end..third.Index])
                        && Read($"{word.Value}-{second.Value} {third.Value}").Where(r => r.Entry.Pos == "numeral").ToList() is { Count: > 0 } more)
                    {
                        result.Add(new TextWord(text[word.Index..(third.Index + third.Length)], word.Index, more));
                        i += 2;
                        continue;
                    }
                    result.Add(new TextWord(text[word.Index..(second.Index + second.Length)], word.Index, whole));
                    i++;
                    continue;
                }
            }
            if (i + 1 < found.Count && found[i + 1] is var next && next.Index == word.Index + word.Length + 1
                && char.IsWhiteSpace(text[next.Index - 1]) && next.Index + next.Length - word.Index > 4
                && Arabic().IsMatch(word.Value) && Arabic().IsMatch(next.Value)
                && (Read(word.Value).Count == 0 || Read(next.Value).Count == 0)
                && Joined(word.Value + next.Value) is { Count: > 0 } joined
                && joined[0].Entry.Meanings.Count > 0 && !joined[0].Tags.Contains("old-spelling"))
            {
                result.Add(new TextWord(text[word.Index..(next.Index + next.Length)], word.Index, joined));
                i++;
                continue;
            }
            result.Add(new TextWord(word.Value, word.Index, Read(word.Value)));
        }
        return InSense(text, BesideOthers(text, result));
    }

    /// <summary>The words of a text with the reading first that the words around ask for: ماڭا كىتابنى بېرىپ is about giving, not going.</summary>
    private List<TextWord> BesideOthers(string text, List<TextWord> found)
    {
        bool IsPlainGap(int i) => string.IsNullOrWhiteSpace(text[(found[i].Start + found[i].Text.Length)..found[i + 1].Start]);
        static bool EndsIn(Reading? reading, string tag) => reading?.Tags.LastOrDefault() == tag;
        bool IsSaid(Reading one) => one.Entry.Pos == "verb" && one.Tags.Count > 0 && _besidePersons.Contains(one.Tags[^1]);
        for (var i = 1; i < found.Count; i++)
        {
            var (word, start, readings) = found[i];
            if (readings.Count < 2 || !IsPlainGap(i - 1)) continue;
            Reading top = readings[0];
            var before = found[i - 1].Readings.FirstOrDefault();
            void First(Func<Reading, bool> isMeant)
            {
                if (found[i].Readings.FirstOrDefault(isMeant) is { } chosen) found[i] = new TextWord(word, start, [chosen, .. readings.Where(one => !ReferenceEquals(one, chosen))]);
            }
            // "Somebody's front", not "took".
            if (EndsIn(before, "genitive") && IsSaid(top)) First(one => one.Entry.Pos != "verb" && one.Tags.Any(_besideOwners.Contains));
            // What ends a sentence after its object, or after "washed and", is a verb.
            if ((EndsIn(before, "accusative") || (before?.Entry.Pos == "verb" && EndsIn(before, "and-then"))) && top.Entry.Pos != "verb" && SentenceEnd().IsMatch(text[(start + word.Length)..]))
            {
                bool IsLikely(Reading one) => IsSaid(one) && _withObject.ContainsValue(one.Entry.Stem);
                First(readings.Any(IsLikely) ? IsLikely : IsSaid);
            }
            var ends = SentenceEnd().IsMatch(text[(start + word.Length)..]);
            var isOwned = before?.Entry.Pos == "noun" && before.Tags.Count > 0 && _besideOwners.Contains(before.Tags[^1]);
            // "Drink water", not "the inside of water"; "he is sick", not "that illness"; "my name is Alim".
            if (ends && top.Entry.Pos == "noun" && before is { Entry.Pos: "noun", Tags.Count: 0 }) First(one => _besideOrders.Contains(one.Entry.Stem) && one.Entry.Pos == "verb" && string.Join(",", one.Tags) == "imperative,2sg-polite");
            if (top.Entry.Pos == "noun" && _besideStates.Contains(top.Entry.Stem) && top.Tags.Count == 0
                && (isOwned || before?.Entry.Pos is "adverb" or "postposition" || (before?.Entry.Stem == "ۋە" && i > 1 && found[i - 2].Readings.FirstOrDefault()?.Entry.Pos == "adjective") || (before is { Entry.Pos: "pronoun", Tags.Count: 0 } && _besideWhose.Contains(before.Entry.Stem)))
                && (ends || (i + 1 < found.Count && IsPlainGap(i) && found[i + 1].Readings.FirstOrDefault() is { } then && _besideAfter.Contains(then.Entry.Stem)))) First(one => one.Entry.Pos == "adjective" && one.Entry.Stem == top.Entry.Stem);
            if (((isOwned && before!.Entry.Stem == _besideNamed) || before?.Entry.Stem.EndsWith(" ئىسمىم", StringComparison.Ordinal) == true) && top.Entry.Pos == "noun") First(one => one.Entry.Pos == "name" && one.Tags.Count == 0);
            // بازارغا بېرىۋاتىمەن is "going", though it may as well be "giving".
            if (top.Entry.Stem == _besideGoing.Told && top.Tags.FirstOrDefault() == "progressive" && EndsIn(before, "dative")
                && (_besideGoing.Places.Contains(before!.Entry.Stem) || before.Entry.Stem.EndsWith(_besideGoing.Building, StringComparison.Ordinal))) First(one => one.Entry.Stem == _besideGoing.Meant);
            // توپنى ئۇرۇشنى is "to hit", not "the war", and ماشىنىنى يۇغان "who washed", not "big": what has an object is a verb.
            if (EndsIn(before, "accusative") && top.Entry.Pos != "verb")
            {
                if (top.Entry.Stem.EndsWith('ش')) First(one => one.Entry.Pos == "verb" && one.Tags.FirstOrDefault() == "verbal-noun" && one.Tags.Skip(1).SequenceEqual(top.Tags));
                else if (top.Tags.Contains("old-spelling")) First(one => one.Entry.Pos == "verb" && string.Join(',', one.Tags) == "participle,past");
            }
            // ماڭا ئىشىنىڭ is "believe me": "of his work" ends no sentence.
            if (ends && EndsIn(before, "dative") && EndsIn(top, "genitive")) First(IsSaid);
            // A ball is thrown, توپنى ئېتىۋاتىدۇ, not done.
            if (found[i].Readings[0].Entry.Stem == _besideThrown.Told && before is not null && _besideThrown.Things.Contains(before.Entry.Stem)) First(one => one.Entry.Pos == "verb" && one.Entry.Stem == _besideThrown.Meant);
            var now = found[i].Readings[0].Entry;
            if (now.Pos != "verb" || !_withObject.TryGetValue(now.Stem, out var other)) continue;
            for (var k = i - 1; k >= Math.Max(0, i - _besideWithin) && IsPlainGap(k); k--)
            {
                var earlier = found[k].Readings.FirstOrDefault();
                if (EndsIn(earlier, "accusative")) First(one => one.Entry.Pos == "verb" && one.Entry.Stem == other);
                if (EndsIn(earlier, "accusative") || earlier?.Entry.Pos == "verb") break;
            }
        }
        return found;
    }

    /// <summary>The words of a text with the sense first that the words beside them ask for: "month" in ئۈچ ئاي, not "moon".</summary>
    private List<TextWord> InSense(string text, List<TextWord> found)
    {
        bool IsPlainGap(int i) => string.IsNullOrWhiteSpace(text[(found[i].Start + found[i].Text.Length)..found[i + 1].Start]);
        static bool IsIn(List<string> stems, Reading? one) => one is not null && (stems.Contains(one.Entry.Stem) || (one.Entry.Pos == "numeral" && stems.Contains("#")));
        for (var i = 0; i < found.Count; i++)
        {
            var (word, start, readings) = found[i];
            foreach (var rule in _senses)
            {
                if (readings.FirstOrDefault(one => (rule.Word == "name|*" ? one.Entry.Pos == "name" && (rule.Over is null || readings[0].Entry.Pos == rule.Over) && rule.Not?.Contains(one.Entry.Stem) != true : $"{one.Entry.Pos}|{one.Entry.Stem}" == rule.Word) && (one.Tags.Count == 0 || (!rule.Bare && (rule.Any || ReferenceEquals(one, readings[0]))))) is not { } chosen) continue;
                var meanings = chosen.Entry.Meanings.ToList();
                var at = meanings.FindIndex(meaning => meaning.Contains(rule.Means, StringComparison.Ordinal));
                if (at < 0) continue;
                var isBefore = rule.After is not null && i + 1 < found.Count && IsPlainGap(i) && IsIn(rule.After, found[i + 1].Readings.FirstOrDefault())
                    // "That girl" is ئۇ قىزنى, but ئۇ قىزىنى is "he … his daughter".
                    && !(rule.Free && found[i + 1].Readings[0].Tags.Any(_besideOwners.Contains));
                if ((rule.All && !isBefore) || (rule.Without is not null && chosen.Tags.Contains(rule.Without)) || (rule.Has is not null && !chosen.Tags.Contains(rule.Has))) continue;
                var fits = rule.Own == string.Join(",", chosen.Tags) || (rule.Owned && chosen.Tags.Any(_besideOwners.Contains)) || (!rule.All && isBefore);
                for (var k = i - 1; !fits && (rule.Before ?? (object?)rule.Ending) is not null && k >= Math.Max(0, i - rule.Back) && IsPlainGap(k); k--)
                {
                    // كىتابنى كۇتۇپخانىغا بېرىڭ gives the book to the library.
                    if (rule.Moved is not null && k > 0 && IsPlainGap(k - 1) && found[k - 1].Readings.FirstOrDefault()?.Tags.LastOrDefault() == rule.Moved) continue;
                    fits = found[k].Readings.FirstOrDefault() is { } one && (one.Entry.Pos != "verb" || rule.Ending is "and-then" or "in-order-to" or "conditional" or "past") && rule.Unless?.Contains(one.Entry.Stem) != true && (rule.Before is null || IsIn(rule.Before, one)) && (rule.Ending is null || one.Tags.LastOrDefault() == rule.Ending || (rule.Ending == "conditional" && one.Tags.Contains(rule.Ending)));
                }
                if (!fits) continue;
                var sense = chosen with { Entry = chosen.Entry with { Meanings = [meanings[at], .. meanings.Where((_, k) => k != at)] } };
                found[i] = new TextWord(word, start, [sense, .. readings.Where(one => !ReferenceEquals(one, chosen))]);
                break;
            }
        }
        return found;
    }

    [GeneratedRegex(@"^\s*([.!?؟…\n]|\z)", RegexOptions.CultureInvariant)]
    private static partial Regex SentenceEnd();

    [GeneratedRegex("(?<=[a-z])=+")]
    private static partial Regex Marks();

    [GeneratedRegex(@"^[\u0620-\u06ff]+\z")]
    private static partial Regex Arabic();

    // Between the halves of a word: a hyphen at the end of a line, or one with a space after it.
    [GeneratedRegex(@"^(?:\u00ad|[-‐‑\u00ad]\s*[\r\n]\s*)\z")]
    private static partial Regex LineEnd();

    [GeneratedRegex(@"^[-‐‑]\s+\z")]
    private static partial Regex Halved();

    [GeneratedRegex(@"^\s+[-‐‑]\s*\z")]
    private static partial Regex Spaced();

    // A word in running text: with hyphens, apostrophes, and numbers such as 1,5.
    [GeneratedRegex(@"(?!\ufeff)[\p{L}\p{M}\p{N}\u200b-\u200f\u00ad\u2060\ufeff]+(?:(?:['’ʼ‘`\-_‐‑–]|(?<=\p{N})[.,](?=\p{N}))[\p{L}\p{M}\p{N}\u200b-\u200f\u00ad\u2060\ufeff]+)*")]
    private static partial Regex InText();

    [GeneratedRegex("[-_‐‑–—]+")]
    private static partial Regex Hyphens();

    [GeneratedRegex(@"^\p{N}+\z")]
    private static partial Regex Number();

    [GeneratedRegex(@"([1-9]?)(0*)\z")]
    private static partial Regex NumberEnd();

    [GeneratedRegex(@"^([0-9]+(?:[.,][0-9]+)*)(.*)\z", RegexOptions.Singleline)]
    private static partial Regex NumberStart();

    /// <summary>The last spoken word of a number: 40 → قىرىق, 1200 → يۈز.</summary>
    private string? SpokenEnd(string digits)
    {
        var match = NumberEnd().Match(digits);
        int last = match.Groups[1].Length == 0 ? 0 : digits[match.Index] - '0', zeros = match.Groups[2].Length;
        if (last == 0 || zeros == 0) return _ones[last];
        return zeros == 1 ? _tens[last] : _zeros.GetValueOrDefault(zeros.ToString(CultureInfo.InvariantCulture));
    }

    /// <summary>What a number in words is worth (two hundred and one: 201), or 0 if the words are not one number.</summary>
    private static int Worth(IReadOnlyList<string> names, Dictionary<string, int> values)
    {
        int total = 0, part = 0, scale = int.MaxValue;
        for (var i = 0; i < names.Count; i++)
        {
            var value = values.GetValueOrDefault(names[i]);
            if (value == 0 || (value >= 100 && part == 0 && i > 0)) return 0;
            if (value >= 1000)
            {
                if (value >= scale) return 0;
                total += Math.Max(part, 1) * value;
                (part, scale) = (0, value);
            }
            else if (value == 100)
            {
                if (part > 9) return 0;
                part = Math.Max(part, 1) * 100;
            }
            else
            {
                var last = part % 100;
                if (last > 0 && (value > 9 || last % 10 > 0)) return 0;
                part += value;
            }
        }
        return total + part;
    }

    /// <summary>A number as it is said: 1984 is مىڭ توققۇز يۈز سەكسەن تۆت.</summary>
    private string Spell(int number)
    {
        var said = new List<string>();
        void Below1000(int n)
        {
            if (n >= 200) said.Add(_ones[n / 100]);
            if (n >= 100) said.Add(_zeros["2"]);
            if (n % 100 >= 10) said.Add(_tens[n / 10 % 10]);
            if (n % 10 > 0) said.Add(_ones[n % 10]);
        }
        int millions = number / 1000000, thousands = number / 1000 % 1000;
        Below1000(millions);
        if (millions > 0) said.Add(_zeros["6"]);
        if (thousands > 1) Below1000(thousands);
        if (thousands > 0) said.Add(_zeros["3"]);
        Below1000(number % 1000);
        return string.Join(' ', said);
    }

    /// <summary>A number in several words, with endings on the last: يىگىرمە بىرىنچى.</summary>
    private List<Reading> ReadSpokenNumber(string word)
    {
        var names = Scripts.TrimWord(word).Split(' ', StringSplitOptions.RemoveEmptyEntries);
        if (names.Length < 2) return [];
        List<Reading> Numerals(string name) => ReadSingle(name).FindAll(r =>
            r.Entry.Pos == "numeral" && _values.ContainsKey(r.Entry.Stem) && !r.Tags.Contains("old-spelling"));
        var before = names[..^1].Select(name => Numerals(name).Find(r => r.Tags.Count == 0)?.Entry.Stem).OfType<string>().ToList();
        if (before.Count < names.Length - 1) return [];
        var start = string.Join(' ', before) + " ";
        return Numerals(names[^1])
            .Select(r => (Reading: r, Value: Worth([.. before, r.Entry.Stem], _values)))
            .Where(r => r.Value > 0)
            .Select(r => r.Reading with
            {
                Entry = InWords(start + r.Reading.Entry.Stem, r.Value.ToString(CultureInfo.InvariantCulture)),
                Steps = [.. r.Reading.Steps.Select(step => start + step)],
            })
            .ToList();
    }

    private Entry InWords(string lemma, string meaning)
    {
        // A pair such as ئاتا-ئانا is written one part at a time, and the year in 1990-يىلى in digits.
        string Written(string script) => string.Join('-', lemma.Split('-').Select(part =>
            part.All(char.IsAsciiDigit) || Encode(part) is not { } code ? part : _scripts.Write(code, script)));
        return new Entry("numeral", lemma, Written("latin"), Written("ipa"), lemma, [Marks().Replace(meaning, "")], false);
    }

    /// <summary>Some words with an ending on the last.</summary>
    private string EndedLast(string said, string tag)
    {
        var names = said.Split(' ');
        names[^1] = Decline(names[^1], tag)[0];
        return string.Join(' ', names);
    }

    /// <summary>"As tall as my father", ئاتامدەك ئېگىز.</summary>
    private (int Size, List<Entry> Entries)? Likened(string[] all, int at)
    {
        if (at + 3 >= all.Length || all[at] != "as" || all[at + 2] != "as" || _smallWords.Contains(all[at + 1]) || _notLikened.Contains(all[at + 1])) return null;
        bool Stops(int next) => next >= all.Length || _smallWords.Contains(all[next]) || _times.Contains(all[next]);
        if (SearchPhrase(all[at + 1], all[at + 1]).FirstOrDefault() is not { Pos: "adjective" or "adverb" } quality) return null;
        var next = at + 3;
        if (_likened.TryGetValue(all[next], out var whom) && Stops(next + 1))
            return (4, [InWords(whom, AsSaid(all[(at + 2)..(next + 1)])) with { Pos = "pronoun" }, quality]);
        var owner = _ownerTags.GetValueOrDefault(all[next]);
        var from = owner is not null || all[next] is "a" or "an" or "the" ? next + 1 : next;
        if (from >= all.Length || _smallWords.Contains(all[from]) || NounAt(all, from, false) is not { } thing || !Stops(from + thing.Size)) return null;
        next = from + thing.Size;
        string[] tags = [.. new[] { thing.IsPlural ? "plural" : null, owner, "like" }.OfType<string>()];
        if (Decline(thing.Entry.Stem, tags).FirstOrDefault() is not { } lemma) return null;
        return (next - at, [InWords(lemma, AsSaid(all[(at + 2)..next])) with { Pos = thing.Entry.Pos, Stem = thing.Entry.Stem }, quality]);
    }

    /// <summary>When something is, "at nine", "from nine to five", "in 1990" and "in May", and "how many books are there".</summary>
    /// <summary>A day of the year: "May 5" is 5-ماي, and "on the fifth of May" 5-ماي كۈنى.</summary>
    private (int Size, List<Entry> Entries)? Dated(string[] all, int at)
    {
        string WordAt(int place) => place >= 0 && place < all.Length ? all[place] : "";
        // The day of the month that begins here, its words, and whether it is said as "fifth".
        (int Number, int Size, bool IsSaid)? DayAt(int from)
        {
            foreach (var size in new[] { 2, 1 })
            {
                if (from + size > all.Length) continue;
                var last = all[from + size - 1];
                var digits = Regex.Match(size == 1 ? last : "", "^([0-9]{1,2})(st|nd|rd|th)?$");
                var cardinal = _ordinals.TryGetValue(last, out var irregular) ? irregular
                    : last.EndsWith("ieth", StringComparison.Ordinal) ? last[..^4] + "y"
                    : last.EndsWith("th", StringComparison.Ordinal) ? last[..^2] : last;
                var number = digits.Success ? int.Parse(digits.Groups[1].Value, CultureInfo.InvariantCulture)
                    : cardinal != last ? CountOf(string.Join(' ', [.. all[from..(from + size - 1)], cardinal])) : 0;
                if (number is > 0 and < 32) return (number, size, !digits.Success);
            }
            return null;
        }
        var isOn = all[at] == "on";
        var from = at + (isOn ? 1 : 0);
        string month;
        int day, end;
        if (_months.ContainsKey(WordAt(from)))
        {
            if (_persons.ContainsKey(WordAt(from - 1))) return null;
            var start = from + (WordAt(from + 1) == "the" ? 2 : 1);
            if (DayAt(start) is not { } found || (found.IsSaid && start == from + 1)) return null;
            (month, day, end) = (_months[all[from]], found.Number, start + found.Size);
        }
        else
        {
            var start = from + (WordAt(from) == "the" ? 1 : 0);
            if (DayAt(start) is not { } found) return null;
            var hasOf = WordAt(start + found.Size) == "of";
            var place = start + found.Size + (hasOf ? 1 : 0);
            if (!_months.ContainsKey(WordAt(place)) || (found.IsSaid && !hasOf)) return null;
            (month, day, end) = (_months[all[place]], found.Number, place + 1);
        }
        List<Entry> entries = [InWords($"{day.ToString(CultureInfo.InvariantCulture)}-{month}{(isOn ? " " + _timed["day"] : "")}", AsSaid(all[at..end])) with { Pos = "noun", Stem = month }];
        if (Regex.IsMatch(WordAt(end), "^(1[0-9]|20)[0-9][0-9]$"))
        {
            entries.Insert(0, InWords($"{all[end]}-{Decline(_timed["year"], "his-her-its-their")[0]}", all[end]) with { Pos = "noun", Stem = _timed["year"] });
            end++;
        }
        return (end - at, entries);
    }

    private (int Size, List<Entry> Entries)? Timed(string[] all, int at)
    {
        var small = all[at];
        string Word(int at) => at < all.Length ? all[at] : "";
        Entry Made(string lemma, int end, string pos, string? stem = null) => InWords(lemma, AsSaid(all[at..end])) with { Pos = pos, Stem = stem ?? lemma };
        bool Stops(int next) => next >= all.Length || _smallWords.Contains(all[next]) || _times.Contains(all[next]);
        // "How big is your house" asks for a size: قانچە چوڭ.
        if (small == "how" && !_howMany.ContainsKey(Word(at + 1)) && (Word(at + 2) is "is" or "are" or "was" or "were" || all.Length == 2))
        {
            var asked = Word(at + 1);
            if (asked == "" || _smallWords.Contains(asked) || IsKnown("how " + asked)) return null;
            return SearchPhrase(asked, asked).FirstOrDefault() is { Pos: "adjective" } much ? (2, [Made($"{_timed["howSo"]} {much.Lemma}", at + 2, "adjective", much.Stem)]) : null;
        }
        // "Three times a week" is ھەپتىدە ئۈچ قېتىم.
        var often = small is "once" or "twice" ? at + 1 : new[] { at + 2, at + 3 }.FirstOrDefault(end => Word(end - 1) == "times");
        if (often > 0 && _oftenPer.Contains(Word(often)) && _oftenSpans.TryGetValue(Word(often + 1), out var each))
        {
            var number = small == "once" ? 1 : small == "twice" ? 2 : CountOf(string.Join(' ', all.Skip(at).Take(often - 1 - at)));
            if (number > 0) return (often + 2 - at, [Made($"{Decline(each, "locative")[0]} {Spell(number)} {_oftenTime}", often + 2, "adverb", each)]);
        }
        if (small == "how" && _howMany.TryGetValue(Word(at + 1), out var howMany))
        {
            if (at + 2 >= all.Length || _smallWords.Contains(all[at + 2]) || NounAt(all, at + 2, false) is not { } thing) return null;
            var next = at + 2 + thing.Size;
            var (asks, who) = (Word(next), Word(next + 1));
            var hasOwner = asks is "do" or "does" or "did" && Word(next + 2) == "have" && _persons.ContainsKey(who);
            var end = next + (hasOwner ? 3 : 2);
            if ((!hasOwner && !(asks is "are" or "is" or "were" or "was" && who == "there")) || !Stops(end)) return null;
            var lemma = hasOwner ? Decline(thing.Entry.Stem, _havers[who]).FirstOrDefault() : thing.Entry.Lemma;
            return lemma is null ? null : (end - at, [Made($"{howMany} {lemma} {_having["yes"]}{(asks is "did" or "were" or "was" ? " " + _having["past"] : "")}", end, "noun", thing.Entry.Stem)]);
        }
        if (!_timeEnds.TryGetValue(small, out var tag)) return null;
        string After(string lemma) => _timeAfter.TryGetValue(small, out var word) ? $"{lemma} {word}" : lemma;
        if (Word(at + 1) == "may" && Stops(at + 2) && !_persons.ContainsKey(Word(at + 2))) return (2, [Made(After(Decline(_timed["may"], tag)[0]), at + 2, "noun", _timed["may"])]);
        if (Regex.IsMatch(Word(at + 1), "^(1[0-9]|20)[0-9][0-9]$") && small != "at" && Stops(at + 2))
        {
            string[] own = small == "in" ? ["his-her-its-their"] : ["his-her-its-their", tag];
            return (2, [Made(After($"{all[at + 1]}-{Decline(_timed["year"], own)[0]}"), at + 2, "noun", _timed["year"])]);
        }
        if (small == "in") return null;
        // The clock time that begins here: where it ends, what is said, and whether it is only a number.
        (int End, string Said, bool IsBare)? Clock(int from)
        {
            for (var size = Math.Min(4, all.Length - from); size > 0; size--)
            {
                var text = string.Join(' ', all[from..(from + size)]);
                if (!Stops(from + size) || text.Contains(" past ", StringComparison.Ordinal) || text.Contains(" to ", StringComparison.Ordinal)) continue;
                if (SearchTime(text) is { } said) return (from + size, said.Lemma, false);
                if (size == 1 && CountOf(text) is > 0 and < 13 and var number) return (from + 1, Spell(number), true);
            }
            return null;
        }
        if (Clock(at + 1) is not { } time) return null;
        var until = small == "from" && _timeTo.Contains(Word(time.End)) ? Clock(time.End + 1) : null;
        if (time.IsBare && until is null && !_timeAlone.Contains(small)) return null;
        var first = Made(After(EndedLast(time.IsBare && until is null ? $"{_amounts["hour"]} {time.Said}" : time.Said, tag)), time.End, "numeral");
        return until is { } last ? (last.End - at, [first, InWords(EndedLast(last.Said, "up-to"), AsSaid(all[time.End..last.End]))]) : (time.End - at, [first]);
    }

    /// <summary>"Twenty years old" as a place in life, يىگىرمە ياشتا.</summary>
    private (int Size, List<Entry?> Entries, int Over, bool IsPlain)? Aged(string[] words, int at)
    {
        for (var end = at + 2; end < words.Length; end++)
        {
            if (words[end] != "old" || words[end - 1] is not ("year" or "years")) continue;
            var number = CountOf(string.Join(' ', words[at..(end - 1)]));
            return number == 0 ? null : (end + 1 - at, [InWords($"{Spell(number)} {Decline(_amounts["old"], "locative")[0]}", "") with { Pos = "noun", Stem = _amounts["old"] }], 0, false);
        }
        return null;
    }

    /// <summary>What an English number is worth, in digits or words; 0 if it is none.</summary>
    private int CountOf(string said) => said.Length is > 0 and < 10 && said.All(char.IsAsciiDigit)
        ? int.Parse(said, CultureInfo.InvariantCulture)
        : Worth(said.Split(' ').Where(name => name != "and").ToList(), _englishValues);

    /// <summary>So many of something: ten minutes, two hours ago, three days later, twenty years old.</summary>
    private Entry? SearchCounted(string phrase)
    {
        var all = phrase.Split(' ');
        // "In two days" and "after two days" are ئىككى كۈندىن كېيىن, "every two days" ھەر ئىككى كۈندە.
        if (_around.TryGetValue(all[0], out var around))
        {
            if (all.Length < 3 || !_spans.Contains(all[^1]) || _around.ContainsKey(all[1]) || SearchCounted(string.Join(' ', all[1..])) is not { } span) return null;
            string[] parts = [around[1], around[0] == "" ? span.Lemma : EndedLast(span.Lemma, around[0]), around[2]];
            return InWords(string.Join(' ', parts.Where(part => part != "")), all[0] + " " + span.Meanings[0]);
        }
        var size = all.Length - 1;
        while (size > 0 && (all[size - 1] == "and" || CountOf(string.Join(' ', all[..size])) == 0)) size--;
        if (size == 0) return null;
        var number = CountOf(string.Join(' ', all[..size]));
        var rest = string.Join(' ', all[size..]);
        var meaning = number.ToString(CultureInfo.InvariantCulture) + " " + rest;
        if (Regex.IsMatch(rest, "^(next|last|this|every) ")) return null;
        if (rest is "year old" or "years old") return InWords($"{Spell(number)} {_amounts["old"]}", meaning);
        var when = rest.EndsWith(" ago", StringComparison.Ordinal) ? "ago" : rest.EndsWith(" later", StringComparison.Ordinal) ? "later" : null;
        var thing = when is null ? rest : rest[..^(when.Length + 1)];
        var last = thing.Split(' ')[^1];
        if (number > 1 && !_counted.ContainsKey(last) && !last.EndsWith('s') && !_plurals.Contains(last)) return null;
        // "Cars", then "fast cars" and "big red cars".
        string? lemma;
        var names = new List<string>();
        for (var head = thing; ;)
        {
            if (!_counted.TryGetValue(head, out lemma) && IsKnown(head)
                && SearchPhrase("the " + head, head).FirstOrDefault() is { Pos: "noun" } noun && Encode(noun.Lemma) is not null) lemma = noun.Lemma;
            if (lemma is not null) break;
            var space = head.IndexOf(' ');
            if (space < 1 || names.Count > 1) return null;
            var word = head[..space];
            if (!IsKnown(word) || SearchPhrase(word, word).FirstOrDefault() is not { Pos: "adjective" } quality) return null;
            names.Add(quality.Lemma);
            head = head[(space + 1)..];
        }
        var said = when == "later" ? Decline(lemma, "ablative").FirstOrDefault() : lemma;
        return said is null ? null : InWords($"{string.Join(' ', [Spell(number), .. names, said])}{(when is null ? "" : " " + _amounts[when])}", meaning);
    }

    [GeneratedRegex(@"^(at )?(.+?)(?: (am|a m|pm|p m))?\z")]
    private static partial Regex TimeParts();

    [GeneratedRegex(@"^(.+) (past|to) (.+)\z")]
    private static partial Regex PastOrTo();

    [GeneratedRegex(@"^([0-9]{1,2}) ([0-5][0-9])\z")]
    private static partial Regex DigitalTime();

    [GeneratedRegex(@"^(.+) (thirty|o clock)\z")]
    private static partial Regex PlainTime();

    /// <summary>An English time: five o'clock, 5:30, half past three, quarter to five, at ten past six, 5 pm.</summary>
    private Entry? SearchTime(string text)
    {
        // "At nine o'clock" is سائەت توققۇزدا.
        Entry Whole(string at, string said, string meaning) => InWords(at == "" ? said : EndedLast(said, "locative"), at + meaning);
        if (TimeParts().Match(text) is not { Success: true } parts) return null;
        var at = parts.Groups[1].Value;
        var rest = parts.Groups[2].Value;
        var half = parts.Groups[3].Success ? parts.Groups[3].Value.Replace(" ", "") : null;
        var day = half is null ? "" : _amounts[half] + " ";
        var tail = half is null ? "" : " " + half;
        var sided = PastOrTo().Match(rest);
        var before = sided.Success ? sided.Groups[1].Value : null;
        var way = sided.Success ? sided.Groups[2].Value : "past";
        var exact = DigitalTime().Match(rest) is { Success: true } digital ? digital : PlainTime().Match(rest);
        var left = exact.Success ? exact.Groups[2].Value : null;
        var plain = before ?? (exact.Success ? exact.Groups[1].Value : half is null ? null : rest);
        if (plain is null) return null;
        int hour = CountOf(sided.Success ? sided.Groups[3].Value : plain), minutes = 0;
        if (before is not null)
        {
            var spoken = before.EndsWith(" minutes", StringComparison.Ordinal) ? before[..^8]
                : before.EndsWith(" minute", StringComparison.Ordinal) ? before[..^7] : before;
            minutes = before == "half" ? 30 : before is "quarter" or "a quarter" ? 15 : CountOf(spoken);
            // "Two to three" is not a time.
            if (minutes == 0 || minutes > (way == "to" ? 29 : 30) || (spoken == before && minutes % 5 != 0)) return null;
        }
        else if (left is not null and not "o clock") minutes = left == "thirty" ? 30 : int.Parse(left, CultureInfo.InvariantCulture);
        if (hour == 0 || hour > (half is not null || before is not null || left == "thirty" ? 12 : 24)) return null;
        static string Digits(int number) => number.ToString(CultureInfo.InvariantCulture);
        var clock = $"{day}{_amounts["hour"]} ";
        if (minutes == 0) return Whole(at, clock + Spell(hour), half is null ? $"{Digits(hour)} o'clock" : Digits(hour) + tail);
        if (minutes == 30) return Whole(at, $"{clock}{Spell(hour)} {_amounts["half"]}", before is null ? $"{Digits(hour)}:30{tail}" : $"half past {Digits(hour)}{tail}");
        var names = Spell(hour).Split(' ');
        names[^1] = Decline(names[^1], way == "to" ? "dative" : "ablative")[0];
        var said = minutes == 15 ? _amounts["quarter"] : $"{Spell(minutes)} {_amounts["minutes"]}";
        var meaning = before is null ? $"{Digits(hour)}:{Digits(minutes).PadLeft(2, '0')}" : $"{(minutes == 15 ? "quarter" : Digits(minutes))} {way} {Digits(hour)}";
        return InWords($"{clock}{string.Join(' ', names)} {said} {_amounts[at + way]}", at + meaning + tail);
    }

    /// <summary>An English time, share or percentage: five o'clock, half past three, two thirds, 10%.</summary>
    private List<Entry> SearchAmount(string english)
    {
        var text = Bare(PercentSign().Replace(english, " percent"));
        static string Digits(int number) => number.ToString(CultureInfo.InvariantCulture);
        if (SearchTime(text) is { } time) return [time];
        if (Share().Match(text) is { Success: true } share)
        {
            var number = CountOf(share.Groups[1].Value);
            return number > 0 ? [InWords($"{Spell(number)} {_amounts["percent"]}", $"{Digits(number)}%")] : [];
        }
        if (Fraction().Match(text) is not { Success: true } parts) return [];
        var top = CountOf(parts.Groups[1].Value);
        var under = parts.Groups[2].Value;
        if (top == 0 || (top > 1) != under.EndsWith('s')) return [];
        var part = top > 1 ? under[..^1] : under;
        var name = part == "quarter" ? "four"
            : _ordinals.TryGetValue(part, out var irregular) ? irregular
            : part.EndsWith("ieth", StringComparison.Ordinal) ? part[..^4] + "y"
            : part.EndsWith("th", StringComparison.Ordinal) ? part[..^2] : part;
        var bottom = name == part ? 0 : Worth([name], _englishValues);
        if (bottom < 3 || top >= bottom) return [];
        var names = Spell(bottom).Split(' ');
        names[^1] = Decline(names[^1], "ablative")[0];
        return [InWords($"{string.Join(' ', names)} {Spell(top)}", $"{Digits(top)}/{Digits(bottom)}")];
    }

    [GeneratedRegex(@"%\s*\z")]
    private static partial Regex PercentSign();

    [GeneratedRegex(@"^(.+) (percent|per cent)\z")]
    private static partial Regex Share();

    [GeneratedRegex(@"^(.+) ([a-z]+)\z")]
    private static partial Regex Fraction();

    [GeneratedRegex(@"^([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(st|nd|rd|th)?\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex Digits();

    /// <summary>The entry for an English number, in digits (21, 21st) or in several words.</summary>
    private List<Entry> SearchNumber(string english)
    {
        int number;
        bool ordinal;
        if (Digits().Match(english.Trim()) is { Success: true } match)
        {
            var plain = match.Groups[1].Value.Replace(",", "").TrimStart('0');
            number = plain.Length is 0 or > 9 ? 0 : int.Parse(plain, CultureInfo.InvariantCulture);
            ordinal = match.Groups[2].Success;
        }
        else
        {
            var all = Bare(english).Split(' ');
            var parts = all.Where((name, i) => name != "and" || i == 0 || i == all.Length - 1).ToList();
            var last = parts[^1];
            var cardinal = _ordinals.TryGetValue(last, out var irregular) ? irregular
                : last.EndsWith("ieth", StringComparison.Ordinal) ? last[..^4] + "y"
                : last.EndsWith("th", StringComparison.Ordinal) ? last[..^2] : last;
            ordinal = cardinal != last;
            parts[^1] = cardinal;
            number = parts.Count > 1 || last.EndsWith("ieth", StringComparison.Ordinal) ? Worth(parts, _englishValues) : 0;
        }
        if (number == 0) return [];
        var names = Spell(number).Split(' ');
        if (ordinal) names[^1] = Decline(names[^1], "ordinal")[0];
        var said = string.Join(' ', names);
        var known = _words.FindAll(w => w.Lemma is null && w.Stem == said && w.Pos is ("numeral" or "adjective"));
        if (known.Count > 0) return known.ConvertAll(Describe);
        return [ordinal ? InWords(said, Nth(number)) with { Pos = "adjective" } : InWords(said, number.ToString(CultureInfo.InvariantCulture))];
    }

    // 1st, 2nd, 11th.
    private static string Nth(int number) => number.ToString(CultureInfo.InvariantCulture)
        + (number % 100 is > 10 and < 14 ? "th" : (number % 10) switch { 1 => "st", 2 => "nd", 3 => "rd", _ => "th" });

    /// <summary>A number in digits with an ending (40تىن) or stuck to a word (1934يىلى).</summary>
    private List<Reading> ReadNumber(string word)
    {
        var match = NumberStart().Match(word);
        string number = match.Groups[1].Value, rest = match.Groups[2].Value;
        var ending = _scripts.Convert(rest, "arabic", null);
        if (ending.StartsWith('ئ')) ending = ending[1..];
        // Not everyone matches the ending to the number (50قا), so then try the others.
        foreach (var spoken in new[] { SpokenEnd(number.Replace(".", "").Replace(",", "")) }.Concat(_ones).Concat(_tens).OfType<string>())
        {
            // Endings weaken the last vowel of يەتتە and ئالتە: 7دىن is read يەتتىدىن.
            var weak = spoken[^1] is 'ە' or 'ا' ? spoken[..^1] + 'ى' : spoken;
            var found = new[] { spoken, weak }.Distinct()
                .SelectMany(start => ReadSingle(start + ending))
                .Where(r => r.Entry.Pos == "numeral" && r.Entry.Stem == spoken && !r.Tags.Contains("old-spelling"))
                .Select(r => r with
                {
                    Entry = r.Entry with { Lemma = number, Latin = number, Ipa = "", Stem = number, Meanings = [number] },
                    Steps = [.. r.Steps.Select(step => number + step[spoken.Length..])],
                })
                .ToList();
            if (found.Count > 0) return found;
        }
        return ReadSingle(rest).ConvertAll(r => r with { Before = number });
    }

    private static Reading AsOldSpelling(Reading r) => r.Tags.Contains("old-spelling") ? r : r with
    {
        Tags = ["old-spelling", .. r.Tags],
        StepTags = [["old-spelling", .. r.StepTags[0]], .. r.StepTags.Skip(1)],
    };

    // A few old spellings are also a form of another word, but in the books seldom
    // that: پۇتكەن is پۈتكەن "finished", not "is a foot". Those come first.
    private List<Reading> ReadSingle(string word, bool standardOnly = false) => _scripts.Encode(word) is { } code && _respelled.TryGetValue(code, out var standard)
        ? [.. ReadSpelt(standard).Select(AsOldSpelling), .. ReadSpelt(word, standardOnly)]
        : ReadSpelt(word, standardOnly);

    private List<Reading> ReadSpelt(string word, bool standardOnly = false)
    {
        // No ending adds a word, so a whole sentence is no entry: do not try all its spellings.
        if (Regex.Count(Scripts.TrimWord(word), @"\s+") >= _mostWords) return [];
        foreach (var codes in _scripts.Candidates(word))
        {
            var found = ReadingsOf(codes);
            if (found.Count == 0) continue;
            // Typed without accents, "kordum" may also be kördüm: list those after.
            var others = _scripts.IsPlain(word)
                ? ReadingsOf(_scripts.ReadLoosely(word).Where(code => !codes.Contains(code)))
                : [];
            List<Reading> exact = [.. SimplestFirst(found), .. SimplestFirst(others)];
            return _scripts.IsBare(word) ? WithTyped(word, exact) : exact;
        }
        if (standardOnly) return [];
        foreach (var codes in _scripts.AsTyped(word))
        {
            var found = ReadingsOf(codes).Where(r => r.Entry.Meanings.Count > 0).ToList();
            if (found.Count > 0) return [.. SimplestFirst(found)];
        }
        return ReadOldSpelling(word);
    }

    // Each stage adds its rules to those of the stages before it.
    private static (Regex Find, string Put)[][] SpellingStages(JsonElement stages)
    {
        var rules = new List<(Regex Find, string Put)>();
        var result = new List<(Regex Find, string Put)[]>();
        foreach (var stage in stages.EnumerateArray())
        {
            rules.AddRange(RulesOf(stage));
            result.Add([.. rules]);
        }
        return [.. result];
    }

    private static IEnumerable<(Regex Find, string Put)> RulesOf(JsonElement rules) =>
        rules.EnumerateArray().Select(rule => (new Regex(rule[0].GetString()!), rule[1].GetString()!));

    // Older books write باشلىغى and بولۇب for باشلىقى and بولۇپ. If that does not
    // explain a word, then spellings by ear: بولۇدۇغان, كىلىدۇ, بولمايتى, سورۇدۇم.
    // Last come single slips, each tried alone and only for words with a meaning:
    // كۈتۈرۈپ for كۆتۈرۈپ, تىتىرەپ for تىترەپ; and an ى too few or too many:
    // كىشلەر for كىشىلەر, دوسىت for دوست.
    private List<Reading> ReadOldSpelling(string word)
    {
        var groups = _scripts.Candidates(word).Where(codes => codes.Length > 0).ToList();
        var tried = new HashSet<string>(groups.SelectMany(codes => codes), StringComparer.Ordinal);
        List<string> Untried(IEnumerable<string> codes) => [.. codes.Where(tried.Add)];
        foreach (var (spellings, i) in _spellingStages.Concat(_slipStages).Select((stage, at) => (stage, at)))
        foreach (var codes in groups)
        {
            var modern = Untried(codes.Select(code => spellings.Aggregate(code, (text, rule) => rule.Find.Replace(text, rule.Put))));
            if (modern.Count == 0) continue;
            var found = ReadingsOf(modern)
                .Where(r => i < _spellingStages.Length || r.Entry.Meanings.Count > 0).ToList();
            if (found.Count > 0)
                return SimplestFirst(found).Select(AsOldSpelling).ToList();
        }
        foreach (var codes in groups)
        {
            var whole = Untried(codes.Where(code => code.Length <= Longest)
                .SelectMany(code => _leftOut.Matches(code).Select(gap => code.Insert(gap.Index, "i"))
                    .Concat(_putIn.Matches(code).Select(extra => code.Remove(extra.Index, 1)))));
            if (whole.Count == 0) continue;
            var found = ReadingsOf(whole).Where(r => r.Entry.Meanings.Count > 0).ToList();
            if (found.Count > 0)
                return SimplestFirst(found).Select(AsOldSpelling).ToList();
        }
        return [];
    }

    // A word with no meaning counts as three steps further: such entries are often
    // plain forms of a better one, like a noun قالدى beside قالماق "to remain".
    // A rare word that looks like a form of a common one counts as two steps further:
    // ئېلىپ is more often "taking" than "alif".
    /// <summary>Every spelling one letter away, with 1 for a slip that is easily made and 2 for any other.</summary>
    private Dictionary<string, int> Slips(string code)
    {
        var slips = new Dictionary<string, int>(StringComparer.Ordinal);
        void Add(string text, bool easy)
        {
            var cost = easy ? 1 : 2;
            if (text != code && cost < slips.GetValueOrDefault(text, 3)) slips[text] = cost;
        }
        for (var i = 0; i <= code.Length; i++)
        {
            var start = code[..i];
            var before = i > 0 ? code[i - 1] : '\0';
            var ch = i < code.Length ? code[i] : '\0';
            var rest = i < code.Length ? code[(i + 1)..] : "";
            foreach (var letter in _alphabet)
            {
                if (ch != '\0') Add($"{start}{letter}{rest}", _confused.Any(group => group.Contains(ch) && group.Contains(letter)));
                Add($"{start}{letter}{code[i..]}", letter == before || letter == ch || letter == 'i');
            }
            if (ch != '\0') Add(start + rest, ch == before || ch == 'i');
            if (rest.Length > 0) Add($"{start}{rest[0]}{ch}{rest[1..]}", true); // two letters swapped
        }
        return slips;
    }

    // Up to three common words that a word typed on another keyboard may also be:
    // kol is كۆل, but may be قول. They come after the rest, or before it when
    // nothing there has a meaning: qong is چوڭ rather than an unknown قوڭ.
    private List<Reading> WithTyped(string word, List<Reading> exact)
    {
        var listed = exact.Select(r => r.Entry.Lemma).ToHashSet();
        var more = new List<Reading>();
        foreach (var codes in _scripts.AsTyped(word))
        foreach (var r in SimplestFirst(ReadingsOf(codes)))
        {
            if (more.Count == 3) break;
            if (r.Entry.Meanings.Count == 0 || listed.Contains(r.Entry.Lemma) || r.Tags.Contains("old-spelling")
                || _commonness.Value.GetValueOrDefault($"{r.Entry.Pos}|{r.Entry.Stem}") < 6) continue;
            listed.Add(r.Entry.Lemma);
            more.Add(r);
        }
        return exact.Any(r => r.Entry.Meanings.Count > 0) ? [.. exact, .. more] : [.. more, .. exact];
    }

    /// <summary>Every spelling two easily made slips away.</summary>
    private Dictionary<string, int> TwoSlips(Dictionary<string, int> once)
    {
        var result = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (var text in once.Where(slip => slip.Value == 1).Select(slip => slip.Key))
        foreach (var (further, cost) in Slips(text))
            if (cost == 1 && !once.ContainsKey(further)) result[further] = 2;
        return result;
    }

    // Letters: anything longer is no word, and would take too long to guess at.
    private const int Longest = 40;

    /// <summary>
    /// What a word that cannot be read would be if it were a name with endings:
    /// كېپلېرنىڭ is "of كېپلېر". The most endings win. Null for a word that can be
    /// read, and when no ending is found.
    /// </summary>
    public Reading? Guess(string word)
    {
        if (Analyze(word).Count > 0) return null;
        foreach (var code in _scripts.Candidates(Scripts.TrimWord(word)).SelectMany(codes => codes).Where(code => !code.Contains(' ') && code.Length <= Longest))
        for (var cut = 3; cut < code.Length; cut++)
        {
            var start = code[..cut];
            if (start.IndexOfAny(['a', 'e', 'o', 'u', 'ö', 'ü', 'é', 'i']) < 0) continue;
            // Foreign names take either kind of ending: جېفنى, نيۇيوركتا.
            foreach (var harmony in new[] { "back", "front" })
            {
                var name = new Word("name", start, Decode(start), harmony, true, true, false, null, false, [], null, _startStates["name"], [], 0);
                bool Keep(State state, List<string> tags) =>
                    code.StartsWith(state.StableStart(), StringComparison.Ordinal) && tags.TrueForAll(_guess.Contains);
                var hit = Walk(State.ForStem(name), name.Start, [], [(start, 0)], Keep)
                    .FirstOrDefault(hit => hit.Text == code && hit.Tags.Exists(tag => tag is not ("also-or-question" or "only")));
                if (hit is not null)
                    return new Reading(Describe(name), hit.Tags, hit.Parts.ConvertAll(part => Decode(part.Text)),
                        hit.Parts.Select((part, i) => hit.Tags[(i == 0 ? 0 : hit.Parts[i - 1].Tags)..part.Tags]).ToList());
            }
        }
        return null;
    }

    /// <summary>What a word may be that has lost its space or hyphen: ياردەم قىلدى for ياردەمقىلدى, and بىر-بىرىگە for بىربىرىگە.</summary>
    private (IEnumerable<string> Listed, IEnumerable<string> Pairs) Apart(string code)
    {
        List<(string Text, int Weight)> listed = [], pairs = [];
        static bool IsPlain(Reading r) => r.Entry.Meanings.Count > 0 && !r.Tags.Contains("old-spelling");
        int Weight(Reading r) => Distance(r) - _commonness.Value.GetValueOrDefault($"{r.Entry.Pos}|{r.Entry.Stem}");
        for (var i = 2; i <= code.Length - 2; i++)
        {
            string first = Decode(code[..i]), then = Decode(code[i..]);
            foreach (var sign in "- ")
            {
                var text = first + sign + then;
                if (Analyze(text).FirstOrDefault(r => IsPlain(r) && r.Entry.Stem.Trim('-', ' ') == r.Entry.Stem && (r.Entry.Stem.Contains(sign) || r.Tags.Contains("repeated"))) is { } found)
                    listed.Add((text, Weight(found)));
            }
            if ((i < 3 && code[..i] != "bu") || i > code.Length - 3) continue;
            if (ReadSingle(first).FirstOrDefault(IsPlain) is { } one && ReadSingle(then).FirstOrDefault(IsPlain) is { } other)
                pairs.Add(($"{first} {then}", Weight(one) + Weight(other)));
        }
        static IEnumerable<string> Likeliest(List<(string Text, int Weight)> found) => found.OrderBy(f => f.Weight).ThenBy(f => f.Text, StringComparer.Ordinal).Select(f => f.Text);
        return (Likeliest(listed), Likeliest(pairs));
    }

    /// <summary>
    /// Known words one letter away from a word that cannot be read, likeliest first,
    /// in Arabic script: for كامىر, كامېر; or its parts, if they were typed as one. Empty for a word that can be read.
    /// </summary>
    public IReadOnlyList<string> Suggest(string word, int most = 5)
    {
        var code = _scripts.Candidates(word).SelectMany(codes => codes).FirstOrDefault() ?? "";
        if (code.Length < 3 || code.Length > Longest || Analyze(word).Count > 0) return [];
        var once = Slips(code);
        var scores = new Dictionary<string, int>(StringComparer.Ordinal);
        void Weigh(Dictionary<string, int> costs)
        {
            foreach (var r in ReadingsOf(costs.Keys))
            {
                if (r.Entry.Meanings.Count == 0 || r.Tags.Contains("old-spelling")) continue;
                var text = r.Steps[^1];
                var score = 4 * costs[_scripts.Encode(Open(text))!] + 2 * Distance(r) - _commonness.Value.GetValueOrDefault($"{r.Entry.Pos}|{r.Entry.Stem}");
                if (score < scores.GetValueOrDefault(text, int.MaxValue)) scores[text] = score;
            }
        }
        Weigh(once);
        var (listed, pairs) = Apart(code);
        if (scores.Count == 0 && !listed.Any() && code.Length is >= 6 and <= 20) Weigh(TwoSlips(once));
        List<string> near = [.. listed, .. scores.OrderBy(s => s.Value).ThenBy(s => s.Key, StringComparer.Ordinal).Select(s => s.Key)];
        return (near.Count > 0 ? near : pairs).Distinct().Take(most).ToList();
    }

    // A few words whose reading the books settle, against the rules below: قىلدىكى is "did, that", not "on the hair",
    // and بېرىۋات- is "giving", not "going". What is built on such a word is settled with it.
    private bool IsSettled(Reading r) => r.Steps.Any(step => _settled.Contains($"{step}|{r.Entry.Pos}|{r.Entry.Stem}"));

    private int Distance(Reading r) =>
        (IsSettled(r) ? -9 : 0) + r.Steps.Count + (_rare.Contains($"{r.Entry.Pos}|{r.Entry.Stem}") ? 2 : 0) + (r.Entry.Meanings.Count == 0 ? 3 : 0)
        // So does a bare command: ياغ is more often "fat" than "rain!", بارمۇ "is there?".
        + (r.Tags.Contains("imperative") && !r.Tags.Contains("negative") && r.Tags.Count == r.Steps.Count + (r.Tags[0] == "old-spelling" ? 2 : 1) ? 1 : 0)
        + (IsUnlikely(r) ? 2 : 0);

    // Adverbs seldom take case endings (ئاستىدا is "under", not from "slowly"), and
    // -ki is seldom "that": بويىدىكى is "by the side of", not "painted, that".
    // قوللارغا is "to the hands", seldom "to one who will support".
    // بېرىمىز is "we give", seldom "our existing"; پەسلىدە is "in the season", not "do go down!".
    // بارمىكىن is "I wonder if there is", not "go!, I wonder"; بارمىش is "there is, they say", seldom the old "who went".
    // كىرمىدى is "did not enter", seldom "was it dirt?"; ئاچىمەن is "I open", not "I am a sister".
    // كېتىشكەن is "they left", not "it is leaving, they say"; ياقتا is "on the side", not "at no".
    private bool IsUnlikely(Reading r) =>
        IsFinished(r) || r.Tags.Contains("that")
        // سۆزلەش is "speaking", not "talk with!".
        || (r.Entry.Stem.Length > 4 && r.Entry.Stem.EndsWith('ش') && r.Tags is ["imperative", "2sg"])
        || (r.Tags.Contains("imperative") && r.Tags.Any(tag => tag is "emphasis" or "wondering" or "certainly-or-some"))
        || (r.Tags.Contains("future-possible") && r.Tags.Contains("dative"))
        || (r.Tags.Contains("participle") && r.Tags.Contains("old-form"))
        || (r.Tags.Contains("is") && r.Tags.SkipWhile(tag => tag != "is").Skip(1).FirstOrDefault() is "question" or "past" or "1sg" or "1pl" or "reported")
        || (r.Entry.Pos is "adverb" or "interjection" && r.Tags.Any(tag => tag == "is" || _nounEndings.Contains(tag)));

    // قىلىۋېتىش is "doing completely" and ئىچىۋېتىپ "having drunk up", not "is drinking"; ئوقۇۋېتىپ is "while reading".
    private bool IsFinished(Reading r)
    {
        var after = r.Tags.SkipWhile(tag => tag != "progressive").Skip(1).Take(2).ToList();
        return after.Count > 0 && (after[0] is "verbal-noun" or "imperative"
            || (_finishes.Contains(r.Entry.Stem) && (after[0] == "converb" || after is [_, "reported"])));
    }

    // With a noun ending, a word that is both is the noun: بالىلار is "children", not "immature".
    private IEnumerable<Reading> SimplestFirst(List<Reading> all)
    {
        // شەھىرى is simply "his city" of شەھەر, so its old spelling شەھىر need not be named.
        var usual = all.Where(r => !r.Tags.Contains("old-spelling")).Select(r => (r.Entry.Pos, r.Entry.Lemma)).ToHashSet();
        var readings = all.Where(r => !r.Tags.Contains("old-spelling") || !usual.Contains((r.Entry.Pos, r.Entry.Lemma))).ToList();
        var nouns = readings.Where(r => r.Entry.Pos == "noun" && r.Entry.Meanings.Count > 0).Select(r => r.Entry.Stem).ToHashSet();
        // A name that is also an everyday word comes after it: باھار "spring".
        var others = readings.Where(r => r.Entry.Pos != "name" && r.Entry.Meanings.Count > 0).Select(r => r.Entry.Stem).ToHashSet();
        int Oddly(Reading r) =>
            (r.Entry.Pos == "adjective" && nouns.Contains(r.Entry.Stem) && r.Tags.Any(_nounEndings.Contains))
            || (r.Entry.Pos == "name" && others.Contains(r.Entry.Stem)) ? 1 : 0;
        var weDo = readings.Any(r => r.Tags.Count == 2 && r.Tags[0] == "present-future" && r.Tags[1] == "1pl"
            && !_rare.Contains($"{r.Entry.Pos}|{r.Entry.Stem}"));
        // باسقۇچى is "its stage", seldom "one who presses"; ئېلىنىڭ is "of the country", not "be taken!".
        var its = readings.Any(r => r.Entry.Pos == "noun" && r.Tags.FirstOrDefault() == "his-her-its-their");
        // تاشلا is "throw!", seldom "only a stone".
        var doIt = readings.Any(r => r.Entry.Meanings.Count > 0 && r.Tags is ["imperative", "2sg"]);
        int Far(Reading r) => Distance(r) + (!IsSettled(r) && ((weDo && r.Tags.Contains("our")) || (doIt && ((r.Entry.Pos == "noun" && r.Tags is ["only"]) || r.Tags is ["imperative", "2sg", "only"])) || (its && (string.Join(",", r.Tags.Take(3)) is "participle,past,his-her-its-their" or "participle,past,your"
            || r.Tags.Contains("agent-noun")
            || r.Tags.Contains("2sg-honorific") || (r.Tags.Contains("imperative") && r.Tags.Contains("2sg-polite"))))) ? 2 : 0);
        // ئاتىمىز is "our father" (ئاتا), since "our horse" (ئات) is ئېتىمىز.
        bool HasFuller(Reading b) => b.Entry.Pos == "noun" && b.Entry.Stem.Length == 3
            && b.Tags.FirstOrDefault() is "my" or "your" or "your-polite" or "our"
            && readings.Any(a => a.Entry.Pos == "noun" && a.Entry.Stem == b.Entry.Stem + "ا" && a.Tags.SequenceEqual(b.Tags));
        return readings.OrderBy(Far).ThenBy(Oddly).ThenBy(r => HasFuller(r) ? 1 : 0).ThenByDescending(r => r.Entry.Meanings.Count);
    }

    /// <summary>
    /// Rewrites a text in another script: arabic, latin (ULY), yengi, turkish or cyrillic, or in IPA (ipa).
    /// The script it is in is worked out from its letters unless you name it;
    /// words that do not fit are left alone. Where the letters fit several Latin
    /// alphabets, the one that gives the most known words is taken: yahxi is ياخشى, not ياھخى.
    /// A word that is none by its letters, but is one when typed on another keyboard,
    /// is written as that: bolgan is بولغان. Not so in a text that has special
    /// letters of its alphabet, such as ö or қ.
    /// </summary>
    public string Convert(string text, string to, string? from = null)
    {
        if (from is not null) return _scripts.Convert(text, to, from);
        var spelt = new Dictionary<string, string?>(StringComparer.Ordinal);
        var hasSpecial = SpecialLetter().IsMatch(text.Replace('İ', 'i').ToLowerInvariant());
        string? Spell(string word, string script)
        {
            if (hasSpecial) return null;
            if (spelt.TryGetValue(word, out var known)) return known;
            var byLetters = Analyze(_scripts.Convert(word, "arabic", script))
                .Any(r => r.Entry.Meanings.Count > 0 && !r.Tags.Contains("old-spelling"));
            return spelt[word] = byLetters ? null : Analyze(word)
                .FirstOrDefault(r => r.Entry.Meanings.Count > 0 && r.Before.Length == 0 && !r.Tags.Contains("old-spelling"))?.Steps[^1];
        }
        if (_scripts.LatinOf(text) != "latin") return _scripts.Convert(text, to, null, Spell);
        var words = LatinWord().Matches(text).Take(40).Select(m => m.Value).ToList();
        string? best = null;
        var most = 0;
        foreach (var script in new[] { "latin", "yengi", "turkish" })
        {
            var known = words.Count(word => _scripts.Convert(word, "arabic", script) is var arabic && arabic != word
                && Analyze(arabic).Any(r => r.Entry.Meanings.Count > 0 && !r.Tags.Contains("old-spelling")));
            if (known > most) (best, most) = (script, known);
        }
        return _scripts.Convert(text, to, best == "latin" ? null : best, Spell);
    }

    // A letter that English, Russian and Arabic-script keyboards do not have.
    [GeneratedRegex(@"[\p{L}-[a-zа-яё\u0600-\u06ff\ufb50-\ufefe]]")]
    private static partial Regex SpecialLetter();

    [GeneratedRegex(@"[a-z\u00c0-\u024f\u0259'’ʼ‘`]+", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex LatinWord();

    // The readings of each spelling in turn. A word typed without accents has up to
    // 256 of them, sharing most stems and endings, so all are followed in one walk.
    private List<Reading> ReadingsOf(IEnumerable<string> spellings)
    {
        var targets = spellings.Where(target => target.Length <= 80).ToList();
        if (targets.Count == 0) return [];
        var found = targets.Distinct().ToDictionary(target => target, _ => new List<Reading>(), StringComparer.Ordinal);
        var seen = new HashSet<string>(StringComparer.Ordinal);
        var starts = new HashSet<string>(StringComparer.Ordinal) { "" };
        var inOrder = new List<string>();
        for (var end = 1; end <= targets.Select(target => target.Length).DefaultIfEmpty().Max(); end++)
        foreach (var target in targets)
            if (end <= target.Length && starts.Add(target[..end])) inOrder.Add(target[..end]);
        bool Keep(State state, List<string> tags) => starts.Contains(state.StableStart());
        // What follows a state in the words that can still be meant.
        var following = new Dictionary<(int, string), (string, string[])>();
        (string, string[]) Letters(State state)
        {
            var (at, start) = (state.Text.Length, state.StableStart());
            if (!following.TryGetValue((at, start), out var next))
            {
                string[] rests = [.. targets
                    .Where(target => at <= target.Length && target.StartsWith(start, StringComparison.Ordinal))
                    .Select(target => target[at..]).Distinct()];
                following[(at, start)] = next = (string.Concat(rests.Where(rest => rest != "").Select(rest => rest[0]).Distinct().Order()), rests);
            }
            return next;
        }

        foreach (var start in inOrder)
        {
            if (!_byStart.TryGetValue(start, out var words)) continue;
            foreach (var option in words.SelectMany(Options))
            foreach (var hit in Walk(State.ForStem(option), option.Start, [.. option.Tags], [(option.Code, option.Tags.Count())], Keep, Letters))
            {
                if (!found.TryGetValue(hit.Text, out var readings)
                    || !seen.Add($"{hit.Text}|{option.Pos}|{option.Stem}|{option.Variant}|{string.Join(' ', hit.Tags)}")) continue;
                readings.Add(new Reading(Describe(option), hit.Tags, hit.Parts.ConvertAll(part => Show(option.Stem, Decode(part.Text))),
                    hit.Parts.Select((part, i) => hit.Tags[(i == 0 ? 0 : hit.Parts[i - 1].Tags)..part.Tags]).ToList()));
            }
        }
        return targets.SelectMany(target => found[target]).ToList();
    }

    /// <summary>Dictionary entries for a word, verb stem or infinitive.</summary>
    public IReadOnlyList<Entry> Lookup(string word)
    {
        var all = Find(word).ToList();
        var main = all.FindAll(w => w.Lemma is null);
        return (main.Count > 0 ? main : all).Select(Describe).ToList();
    }

    /// <summary>
    /// The words in the order of the Uyghur alphabet, a page at a time: count of them,
    /// after the first from. Only one word class with pos, only words that begin with
    /// start, only words with a meaning with explained, and only words at least as common
    /// in books as common, from 1 to 8 (0 for any word).
    /// </summary>
    public WordPage Browse(string? pos = null, string start = "", bool explained = false, int from = 0, int count = 100, int common = 0)
    {
        var fits = _inOrder.Value.FindAll(w => (pos is null || w.Word.Pos == pos) && (!explained || w.Word.Meanings.Length > 0) && w.Word.Common >= common);
        var found = fits;
        if (Scripts.TrimWord(start).Length > 0)
        {
            found = [];
            foreach (var codes in _scripts.Candidates(Open(start)))
            {
                found = fits.FindAll(w => codes.Any(begin => w.Code.StartsWith(begin, StringComparison.Ordinal)));
                if (found.Count > 0) break;
            }
        }
        return new WordPage(found.Count, found.Skip(from).Take(count).Select(w => Describe(w.Word)).ToList());
    }

    /// <summary>
    /// Entries with an English word or phrase among their meanings. First those that
    /// mean just that, main meanings before later ones; then those that mention it.
    /// A form such as
    /// "went" or "cities" is looked up as "go" or "city" if nothing means just that.
    /// "Brushing my teeth" finds "to brush one's teeth".
    /// A phrase that no entry has is answered part by part, without small words such
    /// as "the", if there is an answer to each: "I am very tired" gives very and tired.
    /// Verbs come first for "to help", nouns for "a help" or "the help".
    /// </summary>
    public IReadOnlyList<Entry> Search(string english)
    {
        // Marks that are not seen come along from web pages: a soft hyphen, or one that turns the writing round.
        var seen = Unseen().Replace(english, "").Replace('\uFEFF', ' ');
        var said = InFull(SimplySaid(Spaces().Replace(seen, " ").Trim()));
        if (AsksSo.Match(said) is { Success: true } asks) return [.. Search(asks.Groups[1].Value), InWords("شۇنداقمۇ", "is that so") with { Pos = "interjection" }];
        return AsTongues(said, AsChoice(said, AsAlso(said, AsCompared(said, AsGiven(AsDesire(AsHowSo(said) ?? EachSentence(said) ?? CalledOut(said) ?? AsBrother(said) ?? KeepingName(said) ?? [.. AnswersTo(JoinedByAnd(said)).Select(AsNamed)]))))));
    }

    [GeneratedRegex(@"\b(?:speak|spoke|know|knew|learn|stud[iy]|read|writ|wrote|teach|taught|underst)", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex TongueVerb();

    [GeneratedRegex("^[a-z]+", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex OpeningWord();

    [GeneratedRegex(@"^(.+) why ((?:(?:the|this|that|my|your|his|her|our|their) )?[a-z]+) (is|was|are|were|am) ([a-z]+)[.?!]*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex WhySo();

    [GeneratedRegex(@"^(.*(?:know|knows|knew|see|sees|saw|understand|remember|forgot|(?:tell|told|ask|asked) (?:me|him|her|us|them|you))) how ([a-z]+) ((?:(?:the|this|that|my|your|his|her|our|their) )?[a-z]+) (is|was|are|were|am)[.?!]*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex HowSo();

    /// <summary>"I know why she is sad" is نېمىشقا كۆڭلى يېرىم ئىكەنلىكىنى, as "where she is" is قەيەردە ئىكەنلىكىنى; "how big it is" قانچىلىك چوڭ.</summary>
    private IReadOnlyList<Entry>? AsHowSo(string said)
    {
        var why = WhySo().Match(said);
        var how = why.Success ? Match.Empty : HowSo().Match(said);
        if (!why.Success && !how.Success) return null;
        var (teller, who, isSo, so) = why.Success ? (why.Groups[1].Value, why.Groups[2].Value, why.Groups[3].Value, why.Groups[4].Value)
            : (how.Groups[1].Value, how.Groups[3].Value, how.Groups[4].Value, how.Groups[2].Value);
        var small = so.ToLowerInvariant();
        if (_howSoNot.Contains(small)) return null;
        var own = how.Success ? _howSoOwn.GetValueOrDefault(small) : null;
        var first = own is not null ? null : AnswersTo(small).FirstOrDefault();
        if (own is null && first?.Pos != "adjective") return null;
        var parts = AnswersTo($"{teller} where {who} {isSo}");
        if (parts.Count < 2 || parts[^1].Lemma.IndexOf(_howSoFrom, StringComparison.Ordinal) is var at && at < 0) return null;
        var last = parts[^1];
        var asked = own ?? $"{(why.Success ? _howSoWhy : _howSoHow)} {first!.Lemma}";
        return [.. parts.Take(parts.Count - 1), InWords($"{last.Lemma[..at]}{asked} ئىكەن{last.Lemma[(at + _howSoFrom.Length)..]}", why.Success ? $"why {who} {isSo} {so}" : $"how {so} {who} {isSo}") with { Pos = last.Pos, Stem = last.Stem }];
    }

    /// <summary>"He speaks English and Uyghur" says both alike: ئىنگلىزچە ۋە ئۇيغۇرچە.</summary>
    private IReadOnlyList<Entry> AsTongues(string said, IReadOnlyList<Entry> parts)
    {
        if (!TongueVerb().IsMatch(said) || !parts.Any(part => part.Lemma.EndsWith("چە", StringComparison.Ordinal) && _tongues.ContainsValue(part.Lemma))) return parts;
        return [.. parts.Select(part =>
        {
            if (part.Pos is not ("noun" or "name" or "adjective") || part.Meanings.Count == 0 || !_tongues.TryGetValue(OpeningWord().Match(part.Meanings[0]).Value.ToLowerInvariant(), out var tongue)) return part;
            var people = tongue[..^2];
            return part.Lemma == people || part.Lemma == people + " تىلى" || part.Lemma == people + " تىلىنى"
                ? InWords(tongue, "") with { Pos = "noun", Stem = tongue, Meanings = part.Meanings } : part;
        })];
    }

    [GeneratedRegex("^(?:is|are|am|was|were) ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex IsIt();

    [GeneratedRegex("مۇ(?:سىز|سىلەر)?$")]
    private static partial Regex AsksEnd();

    /// <summary>"Is it a cat or a dog" asks about both: مۈشۈكمۇ ياكى ئىتمۇ.</summary>
    private IReadOnlyList<Entry> AsChoice(string said, IReadOnlyList<Entry> parts)
    {
        var at = parts.Count - 2;
        if (at < 1 || parts[at].Lemma != "ياكى" || !IsIt().IsMatch(said)) return parts;
        var asked = AsksEnd().Match(parts[at - 1].Lemma);
        var last = parts[^1];
        if (!asked.Success || last.Pos is not ("noun" or "adjective" or "name") || AsksEnd().IsMatch(last.Lemma)) return parts;
        return [.. parts.Take(at + 1), InWords(OpenEnd().Replace(last.Lemma, "ى") + asked.Value, "") with { Pos = last.Pos, Stem = last.Stem, Meanings = last.Meanings }];
    }

    /// <summary>The comma of "1,500 books", which is one number.</summary>
    [GeneratedRegex(@"(?<=\b[0-9]{1,3}(?:,[0-9]{3})*),(?=[0-9]{3}\b)")]
    private static partial Regex InNumber();

    /// <summary>"He came too", "he also came".</summary>
    [GeneratedRegex(@"^(?!.*\b(?:and|but|because|if|when|or|only|not also)\b)([^,;]+?)(?:,? (?:too|also|as well)| also ([^,;]+?))[.?!]*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex Also();

    [GeneratedRegex(" (too|as well)[.?!]*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex TooOr();

    /// <summary>Whoever it is about.</summary>
    [GeneratedRegex(@"^(?:(?:is|are|am|was|were|do|does|did|can|could|will|would|should|has|have) )?(?:(i|you|he|she|it|we|they)|(?:there (?:is|are|was|were) )?((?:(?:the|a|an|some|my|your|his|her|our|their|this|that|these|those) )?[a-z']+))\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex AlsoWho();

    [GeneratedRegex("^(?:ماڭا|سىزگە|ئۇنىڭ|بىزگە|ئۇلار|مېنىڭ|سىزنىڭ|بىزنىڭ)")]
    private static partial Regex Owned();

    /// <summary>"My brother came too" is ئاكاممۇ كەلدى: whoever it is true of takes مۇ.</summary>
    private IReadOnlyList<Entry> AsAlso(string said, IReadOnlyList<Entry> parts)
    {
        var tooOr = TooOr().Match(said);
        if ((!tooOr.Value.StartsWith(" as well", StringComparison.OrdinalIgnoreCase) && !parts.Any(part => part.Lemma == _alsoAnd)) || Also().Match(said) is not { Success: true } so) return parts;
        var rest = so.Groups[2].Success ? $"{so.Groups[1].Value} {so.Groups[2].Value}" : so.Groups[1].Value;
        var of = AlsoWho().Match(rest);
        var known = Search(rest);
        if (!of.Success || known.Any(part => part.Lemma == _alsoAnd)) return parts;
        var word = tooOr.Success ? tooOr.Groups[1].Value.ToLowerInvariant() : "also";
        var person = of.Groups[1].Success ? of.Groups[1].Value : null;
        var one = person is not null ? _alsoWhoever[person.ToLowerInvariant()] : AnswersTo(of.Groups[2].Value).LastOrDefault(each => known.Any(part => part.Lemma == each.Lemma || part.Lemma.StartsWith(each.Lemma + " ", StringComparison.Ordinal)))?.Lemma;
        Entry Put(string lemma, string pos, string stem, IReadOnlyList<string> meanings) => InWords(lemma, "") with { Pos = pos, Stem = stem, Meanings = [$"{meanings[0]} {word}", .. meanings.Skip(1)] };
        for (var at = 0; one is not null && at < known.Count; at++)
        {
            var part = known[at];
            if (part.Lemma != one && !part.Lemma.StartsWith(one + " ", StringComparison.Ordinal)) continue;
            return [.. known.Take(at), Put(OpenEnd().Replace(one, "ى") + "مۇ" + part.Lemma[one.Length..], part.Pos, part.Stem, part.Meanings), .. known.Skip(at + 1)];
        }
        if (person is null || known.Count == 0 || Owned().IsMatch(known[0].Lemma)) return parts;
        return [Put(one + "مۇ", "pronoun", one!, [person is "i" or "I" ? "I" : person]), .. known];
    }

    [GeneratedRegex("(?:نى|نىڭ|[غقگك][اە]|[دت][اە]|[دت]ىن)$")]
    private static partial Regex HasEnding();

    [GeneratedRegex("[غقگك][اە]$")]
    private static partial Regex ToEnding();

    [GeneratedRegex("^(?:my|your|his|her|our|their) ")]
    private static partial Regex OwnOne();

    /// <summary>"He told Mary his age" is مارىيەگە يېشىنى: whoever is told or given something, before what it is.</summary>
    private IReadOnlyList<Entry> AsGiven(IReadOnlyList<Entry> parts) => [.. parts.Select((part, i) =>
    {
        if (i == 0 || i + 1 >= parts.Count) return part;
        Entry verb = parts[i - 1], next = parts[i + 1];
        var meaning = part.Meanings.Count > 0 ? part.Meanings[0] : "";
        bool isOwn = OwnOne().IsMatch(meaning), isName = part.Pos == "name";
        if (verb.Pos != "verb" || !_givesTo.Contains(verb.Stem) || !(part.Pos == "noun" || isName) || HasEnding().IsMatch(part.Lemma)) return part;
        if (!(next.Lemma.EndsWith("نى", StringComparison.Ordinal) || ((isOwn || isName) && next.Lemma.EndsWith(" ھەققىدە", StringComparison.Ordinal)))) return part;
        var to = AnswersTo($"to {(isOwn || isName ? "" : "the ")}{meaning.Split(',')[0]}").FirstOrDefault(one => one.Stem == part.Stem && ToEnding().IsMatch(one.Lemma));
        return to is null ? part : to with { Pos = part.Pos, Meanings = part.Meanings };
    })];

    [GeneratedRegex("^(.+)(?:راق|رەك)(مەن|سىز|سىلەر|مىز|مۇ|مۇسىز|دۇر| .+)?$")]
    private static partial Regex MoreSo();

    /// <summary>"Taller than you" is سىزدىن ئېگىز: where something is compared with something, ئېگىزرەك says no more.</summary>
    private IReadOnlyList<Entry> AsCompared(string said, IReadOnlyList<Entry> parts)
    {
        if (!said.Contains(" than ", StringComparison.OrdinalIgnoreCase) || !parts.Any(part => part.Lemma.EndsWith("دىن", StringComparison.Ordinal) || part.Lemma.EndsWith("تىن", StringComparison.Ordinal))) return parts;
        return [.. parts.Select(part =>
        {
            if (part.Pos is not ("adjective" or "adverb") || string.IsNullOrEmpty(part.Stem) || MoreSo().Match(part.Lemma) is not { Success: true } more) return part;
            var before = more.Groups[1].Value;
            return before.Length < part.Stem.Length ? part
                : InWords(before[..^part.Stem.Length] + part.Stem + more.Groups[2].Value, "") with { Pos = part.Pos, Stem = part.Stem, Meanings = part.Meanings };
        })];
    }

    [GeneratedRegex("^(?:not )?to ")]
    private static partial Regex WishedThing();

    [GeneratedRegex("(?:ش|لىق|لىك)(?:نى)?$")]
    private static partial Regex WishedForm();

    [GeneratedRegex(@"\b(?:i|you|he|she|it|we|they)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex WishWho();

    [GeneratedRegex("(?<=..)[اە]$")]
    private static partial Regex OpenEnd();

    /// <summary>"I want to go" is بارغۇم بار, and "my son wants to go" ئوغلۇمنىڭ بارغۇسى بار, if each wish is for one thing.</summary>
    private IReadOnlyList<Entry> AsDesire(IReadOnlyList<Entry> parts)
    {
        bool IsWish(Entry part) => part.Stem == _desireStem && _desireEnds.ContainsKey(part.Lemma);
        var at = 0;
        while (at < parts.Count && !IsWish(parts[at])) at++;
        if (at + 1 >= parts.Count) return parts;
        static bool IsDone(Entry part) => part.Meanings.Count > 0 && WishedThing().IsMatch(part.Meanings[0]) && WishedForm().IsMatch(part.Lemma);
        Entry wish = parts[at], next = parts[at + 1];
        if (!IsDone(next) || parts.Where((part, i) => IsDone(part) && (i == 0 || !IsWish(parts[i - 1]))).Any()) return parts;
        var (owner, end) = _desireEnds[wish.Lemma];
        var wanting = wish.Meanings[0];
        var said = $"{(wanting.EndsWith(" to", StringComparison.Ordinal) ? wanting[..^3] : wanting)} {next.Meanings[0]}";
        List<Entry> rest = [.. parts.Take(at)];
        const string be = "بولۇشنى";
        if (next.Lemma.EndsWith(be, StringComparison.Ordinal))
            return _desireBeing.TryGetValue(wish.Lemma, out var will) ? [.. rest, InWords(next.Lemma[..^be.Length] + will, said) with { Pos = "verb", Stem = next.Stem }, .. AsDesire([.. parts.Skip(at + 2)])] : parts;
        if (next.Pos != "verb") return parts;
        var plain = Conjugate(next.Stem, "verbal-noun", "accusative").FirstOrDefault();
        var form = Conjugate(next.Stem, "desire", owner).FirstOrDefault();
        if (plain is null || form is null || !next.Lemma.EndsWith(plain, StringComparison.Ordinal)) return parts;
        // Whoever wants it owns the wish.
        var who = at - 1;
        while (who > 0 && parts[who].Pos == "adverb") who--;
        if (who >= 0 && (_desireWhose.ContainsKey(parts[who].Lemma.Split(' ')[^1]) || (parts[who].Pos is "noun" or "name" or "pronoun" && !WishWho().IsMatch(wanting))))
        {
            var one = parts[who];
            var words = one.Lemma.Split(' ');
            var last = words[^1];
            words[^1] = _desireWhose.TryGetValue(last, out var of) ? of : (one.Pos == "noun" ? OpenEnd().Replace(last, "ى") : last) + "نىڭ";
            rest[who] = InWords(string.Join(' ', words), "") with { Pos = one.Pos, Stem = one.Stem, Meanings = one.Meanings };
        }
        return [.. rest, InWords($"{next.Lemma[..^plain.Length]}{form} {end}", said) with { Pos = "verb", Stem = next.Stem }, .. AsDesire([.. parts.Skip(at + 2)])];
    }

    /// <summary>"He is here, right?" and "he is here, isn't he?"</summary>
    private static readonly Regex AsksSo = new(@"^([^ ]+ .+?), ?(?:right|correct|is that right|am i right|huh|eh|(?:is|are|was|were|do|does|did|can|could|will|would|should|has|have|had|wo|ca)n['’]?t (?:i|you|he|she|it|we|they))\?*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    private static readonly (Regex Pattern, string Put)[] Simpler =
    [
        (new(@"^[""“”«»]([^""“”«»]+)[""“”«»]([.?!]*)$", RegexOptions.CultureInvariant), "$1$2"),
        (new(@"^please, ?(?=[a-z])", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant), "please "),
        (new(@"^and,? (?=[^ ]+ [^ ]+ [^ ])", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant), ""),
        (new(@"(^(?:why )?|, )(is|are|was|were|do|does|did|could|would|should|has|have|had) not (?=(?:i|you|he|she|it|we|they)(?: |\?*$))", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant), "$1$2n't "),
        (new(@"^((?:why )?)(is|are|was|were|does|did) not (?=(?:my|your|his|her|our|their|the|this|that) )", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant), "$1$2n't "),
    ];

    /// <summary>Without what changes nothing: the marks of a quotation, the comma of "please, sit", the "and" a sentence begins with, and "is not he" for "isn't he".</summary>
    private static string SimplySaid(string said) => Simpler.Aggregate(said, (all, each) => each.Pattern.Replace(all, each.Put));

    /// <summary>Where a name is said to do something, and where something is done with it.</summary>
    private static readonly Regex[] NamedIn =
    [
        new(@"^(?!(?:whoever|whichever|wherever|whenever|thus|furthermore|guys|gentlemen)\b)([a-z]{3,}) (?:and i|loves|likes|lives|works|wants|knows|studies|teaches|speaks|reads|writes|plays|eats|drinks|goes|comes|needs|sleeps|sings|cooks|went|came|said|met|saw|bought|ate|drank|gave|told|read|wrote)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant),
        new(@"\b(?:met|meet|help|helped|tell|told|ask|asked|(?:go|going|went|come|came|play|played|live|work|worked|talk|talked|talking|speak|spoke) with|(?:talk|talked|talking|speak|spoke) to) ([a-z]{3,})(?= |\W*$)", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant),
        new(@"^(?!(?:whoever|whichever|wherever|whenever|thus|furthermore|guys|gentlemen)\b)([a-z]{3,}) ([a-z]+)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant),
        new(@"\b(?:did|does|will|can|could|should|would|is|was|has) (?!there\b|this\b|that\b)([a-z]{3,})(?= [a-z])", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant),
    ];

    /// <summary>Whether "he yawned" is one verb, so that "Kevin yawned" says what Kevin did.</summary>
    private bool DoesSo(string word) =>
        AnswersTo($"he {word}") is [{ Pos: "verb" } answer] && answer.Meanings[0] == $"he {word}";

    /// <summary>The endings that go by the sounds of a name: as on جون, and then on a name with back vowels, back and hard (ماكس), front, front and hard (كەيت).</summary>
    private static readonly (string Put, string Latin)[][] NameEndings =
    [
        [("غا", "gha"), ("غا", "gha"), ("قا", "qa"), ("گە", "ge"), ("كە", "ke")],
        [("غىچە", "ghiche"), ("غىچە", "ghiche"), ("قىچە", "qiche"), ("گىچە", "giche"), ("كىچە", "kiche")],
        [("دىكى", "diki"), ("دىكى", "diki"), ("تىكى", "tiki"), ("دىكى", "diki"), ("تىكى", "tiki")],
        [("دىن", "din"), ("دىن", "din"), ("تىن", "tin"), ("دىن", "din"), ("تىن", "tin")],
        [("دەك", "dek"), ("دەك", "dek"), ("تەك", "tek"), ("دەك", "dek"), ("تەك", "tek")],
        [("دا", "da"), ("دا", "da"), ("تا", "ta"), ("دە", "de"), ("تە", "te")],
    ];

    /// <summary>
    /// An ending on a name that no entry has, and that in Latin letters: غا is قا after Mark and كە after Kate.
    /// English spelling tells the sounds of a name only roughly. Nothing if it is no ending of a name.
    /// </summary>
    private static (string Put, string Latin)? OnName(string name, string ending, string latin)
    {
        if (ending is "" or "نى" or "نىڭ" or "مۇ" || ending.StartsWith(' ')) return (ending, latin);
        const RegexOptions plain = RegexOptions.CultureInvariant;
        var found = NameEndings.FirstOrDefault(forms => ending.StartsWith(forms[0].Put, StringComparison.Ordinal) && Regex.IsMatch(ending[forms[0].Put.Length..], @"^(?:مەن|سىز|مىز|مۇ)*\z", plain));
        if (found is null) return null;
        var low = name.ToLowerInvariant();
        var isSilent = Regex.IsMatch(low, @"[aeiouy][^aeiouy]+e\z", plain);
        var said = isSilent ? low[..^1] : low;
        var isHard = Regex.IsMatch(said, @"(?:[ptksfxcq]|[cstp]h)\z", plain);
        var last = Regex.Match(said, @"[aeou]+[iy]?(?=[^aeou]*\z)", plain);
        var isBack = isSilent ? !Regex.IsMatch(said, @"(?:a[iy]?|e[aeiy]?)[^aeiouy]+\z", plain) : last.Success && !Regex.IsMatch(last.Value, @"(?:e|[ae][iy]|ea)\z", plain);
        var (_, asLatin) = found[0];
        var (put, putLatin) = found[1 + (isBack ? 0 : 2) + (isHard ? 1 : 0)];
        var apart = said.EndsWith('n') && putLatin.StartsWith('g') ? "'" : "";
        return (put + ending[found[0].Put.Length..], apart + putLatin + new Regex("'").Replace(latin, "", 1)[asLatin.Length..]);
    }

    [GeneratedRegex(@"^([A-Z][a-z]{2,}), (?!(?:and|or|but|who|whose|which|where|the|a|an) |[A-Z][a-z]+(?:,| (?:and|or)\b))([^,]+ [^,]+)\z")]
    private static partial Regex Called();

    /// <summary>"Helen, this is my cousin": the name, and then what is said.</summary>
    private IReadOnlyList<Entry>? CalledOut(string said)
    {
        var found = Called().Match(said);
        if (!found.Success) return null;
        string name = found.Groups[1].Value, rest = found.Groups[2].Value;
        var known = AnswersTo(name.ToLowerInvariant()).FirstOrDefault();
        if (known is not null && known.Pos != "name") return null;
        var answers = Search(rest);
        if (answers.Count == 0) return null;
        return [known ?? InWords(name, name) with { Pos = "name", Lemma = name, Latin = name, Ipa = "", Stem = name }, .. BestOf(rest, answers) is { } best ? [best] : answers];
    }

    /// <summary>
    /// "John and I are friends", "I went with Kevin" and "Kevin loves music" are said as of "my brother",
    /// ئاكام, and the name is put in its place.
    /// </summary>
    private IReadOnlyList<Entry>? AsBrother(string said)
    {
        if (Regex.IsMatch(said, @"\bbrother\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)) return null;
        foreach (var shape in NamedIn)
        {
            var found = shape.Match(said);
            if (!found.Success) continue;
            string typed = found.Groups[1].Value, low = typed.ToLowerInvariant();
            var known = AnswersTo(low).FirstOrDefault();
            if (known is not null ? known.Pos != "name" : !char.IsAsciiLetterUpper(typed[0])) continue;
            // "Kevin yawned": whatever verb it is, "he yawned" has an answer.
            if (found.Groups.Count > 2 && !DoesSo(found.Groups[2].Value.ToLowerInvariant())) continue;
            var name = char.ToUpperInvariant(typed[0]) + typed[1..];
            var stem = known?.Stem ?? name;
            var at = found.Index + found.Value.IndexOf(typed, StringComparison.Ordinal);
            var parts = Search(said[..at] + "my brother" + said[(at + typed.Length)..]);
            // The name as said here, or nothing if it cannot take this ending.
            Entry? Put(Entry part)
            {
                var ending = part.Lemma[5..];
                var asked = ending switch { "غا" => "to", "دىن" => "from", _ => null };
                var form = asked is null || known is null ? null : AnswersTo($"{asked} {low}").FirstOrDefault(entry => entry.Stem == stem);
                var on = form is not null || (known is not null && asked is not null) ? null : OnName(known?.Latin ?? name, ending, part.Latin[4..]);
                if (form is null && on is null) return null;
                return part with { Pos = part.Pos == "noun" ? "name" : part.Pos, Lemma = form?.Lemma ?? (known?.Lemma ?? name) + on!.Value.Put, Latin = form?.Latin ?? (known?.Latin ?? name) + on!.Value.Latin, Ipa = "", Stem = stem, Meanings = [new Regex("my brother").Replace(part.Meanings[0], name, 1)] };
            }
            static bool IsBrother(Entry part) => part.Stem == "ئاكا" && part.Lemma.StartsWith("ئاكام", StringComparison.Ordinal);
            var all = parts.Select(part => IsBrother(part) ? Put(part) : part).OfType<Entry>().ToList();
            if (parts.Any(IsBrother) && all.Count > 0) return all;
        }
        return null;
    }

    [GeneratedRegex(@"^(?:my|your|his|her) name is ([a-z]{2,})\W*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex ToldName();

    [GeneratedRegex(@"(?<=[a-z,] )[A-Z][a-z]{2,}\b|^(?!(?:Who|Which|Where|When)ever\b|Thus\b|Furthermore\b|Guys\b|Gentlemen\b)[A-Z][a-z]{2,}(?=['’]s |,? (?:is|was|will|can|has|had|and|does|did|doesn['’]t|didn['’]t|won['’]t|can['’]t|isn['’]t|wasn['’]t|loves|likes|lives|works|wants|knows|went|came|said) )")]
    private static partial Regex TypedName();

    [GeneratedRegex(@"\b(?:[Mm]rs?|[Mm]s|Miss)\.? (?!John\b)([A-Z][a-z]{2,})\b")]
    private static partial Regex Titled();

    /// <summary>
    /// "My name is Adam" and "Kevin is my friend": a name that no entry has stays as it was typed.
    /// John, which has one, stands in for it, and it is put back if no ending was added.
    /// </summary>
    private IReadOnlyList<Entry>? KeepingName(string said)
    {
        var told = ToldName().Match(said);
        var titled = Titled().Match(said);
        // "Mr. Smith" is no blacksmith.
        var typed = told.Success ? told.Groups[1].Value : titled.Success ? titled.Groups[1].Value
            : TypedName().Matches(said).Select(word => word.Value).FirstOrDefault(word => AnswersTo(word.ToLowerInvariant()).Count == 0);
        if (typed is null) return null;
        var known = told.Success ? AnswersTo(typed.ToLowerInvariant()) : [];
        if ((known.Count > 0 && known[0].Pos == "name") || (known.Count > 0 && known[0].Pos != "noun" && !char.IsAsciiLetterUpper(typed[0]))) return null;
        // A second name needs another to stand in for it: "Brenda and Keisha".
        var (stand, standsAs) = Regex.IsMatch(said, @"\bJohn\b") ? ("Tom", "توم") : ("John", "جون");
        if (Regex.IsMatch(said, $@"\b{stand}\b")) return null;
        var name = char.ToUpperInvariant(typed[0]) + typed[1..];
        var parts = Search(new Regex($@"\b{typed}\b").Replace(said, stand, 1));
        // Mark is a sign first, but there is a name too. "I am Adam" is مەن Adam, with no ending on the name.
        var own = known.FirstOrDefault(entry => entry.Pos == "name" && entry.Meanings[0].StartsWith(name, StringComparison.Ordinal));
        string lemma = own?.Lemma ?? name, latin = own?.Latin ?? name;
        bool IsMe(Entry part) => part.Lemma == standsAs + "مەن";
        (string Put, string Latin)? Tail(Entry part) => !part.Lemma.StartsWith(standsAs, StringComparison.Ordinal) || part.Meanings.Count == 0 || !part.Meanings[0].Contains(stand, StringComparison.Ordinal) ? null
            : IsMe(part) ? ("", "") : OnName(latin, part.Lemma[3..], part.Latin[3..]);
        if (!parts.Any(part => Tail(part) is not null)) return null;
        return [.. parts.Select(part => Tail(part) is not { } on ? part
            : part with { Lemma = IsMe(part) ? "مەن " + lemma : lemma + on.Put, Latin = IsMe(part) ? "men " + latin : latin + on.Latin, Ipa = on.Put == "" ? own?.Ipa ?? "" : "", Stem = own?.Stem ?? name, Meanings = [new Regex(stand).Replace(part.Meanings[0], name, 1)] })];
    }

    [GeneratedRegex(@"\s+")]
    private static partial Regex Spaces();

    [GeneratedRegex(@"[\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069\u00ad]")]
    private static partial Regex Unseen();

    [GeneratedRegex(@"(?<![\p{L}\p{M}\p{N}\u200b-\u200f\u00ad\u2060\uFEFF])\uFEFF+")]
    private static partial Regex MarkOutsideWord();

    private readonly Regex[] _sentenceEnds;

    private static string InLetters(string text) => Regex.Replace(text.ToLowerInvariant(), "[^a-z' ]", "").Trim();

    /// <summary>The one answer for the whole of a sentence, or nothing if each answer is for a part of it. "Wait!" is a command.</summary>
    private Entry? BestOf(string sentence, IReadOnlyList<Entry> answers)
    {
        var whole = InLetters(sentence);
        var isWord = !whole.Contains(' ');
        var first = answers.FirstOrDefault();
        var same = answers.FirstOrDefault(entry => entry.Meanings.Any(meaning => meaning.Split(',', ';', '(').Any(one => InLetters(one) == whole)));
        if (first is null || (!isWord && same is null)) return null;
        if (first.Pos != "verb" || !first.Meanings[0].StartsWith("to ", StringComparison.Ordinal)) return first;
        return (isWord ? Search($"please {whole}").FirstOrDefault() : same) ?? first;
    }

    /// <summary>"Hello! Where are you from?" is two sentences, each with its own answers; of several for the whole of one, the best.</summary>
    private IReadOnlyList<Entry>? EachSentence(string said)
    {
        foreach (var end in _sentenceEnds)
        {
            var sentences = end.Split(said);
            if (sentences.Length < 2) continue;
            return [.. sentences.SelectMany(sentence =>
            {
                var answers = Search(sentence);
                return BestOf(sentence, answers) is { } best ? [best] : answers;
            })];
        }
        return null;
    }

    private readonly Dictionary<string, string> _casualAlone, _casualWords;
    private readonly (Regex Said, string As)[] _casualPhrases;

    [GeneratedRegex(@"\S\s+\S")]
    private static partial Regex SeveralWords();

    [GeneratedRegex("[a-zA-Z]+")]
    private static partial Regex TypedWord();

    [GeneratedRegex("(?<![a-zA-Z'’])[a-zA-Z]+(?![a-zA-Z'’])")]
    private static partial Regex WholeWord();

    /// <summary>
    /// An English text as it is typed in a hurry, written in full: "im hungry" is "i am hungry", and "how r u"
    /// is "how are you". Any other text is returned as it is. <see cref="Search"/> does this by itself.
    /// </summary>
    public string InFull(string english)
    {
        static string Own(Dictionary<string, string> words, string word) => words.GetValueOrDefault(word.ToLowerInvariant(), word);
        if (!SeveralWords().IsMatch(english)) return TypedWord().Replace(english, word => Own(_casualAlone, word.Value), 1);
        // "WHERE ARE YOU" is not shouted here.
        var calm = english.Any(char.IsAsciiLetterLower) ? english : english.ToLowerInvariant();
        var said = WholeWord().Replace(InNumber().Replace(calm, ""), word => Own(_casualWords, word.Value));
        return _casualPhrases.Aggregate(said, (text, pair) => pair.Said.Replace(text, pair.As));
    }

    /// <summary>"He came home, ate and slept" is "he came home and ate and slept", but "I bought bread, milk and eggs" stays.</summary>
    private string JoinedByAnd(string english) =>
        // "For a living" adds nothing to "what do you do".
        Regex.IsMatch(english, @"^ *what do(es)? .* do for a living\W*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant) ? Regex.Replace(english, @" for a living\W*$", "", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)
        : !Regex.IsMatch(english, @"^ *(i|you|he|she|we|they|(my|your|his|her|our|their|the) [a-z]+) [^?]*, .*\band ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant) || Regex.IsMatch(english, @"\b(am|is|are|was|were|be|been|have|has|had|not|if|when|because|while|after|before|although|who|that|which)\b|n't", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant) ? english
            : Regex.Replace(english, @", ([a-z]+)\b", part => IsPastForm(part.Groups[1].Value.ToLowerInvariant()) ? " and " + part.Groups[1].Value : part.Value, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    /// <summary>"In kashgar" is "in Kashgar": the capitals of names, as the dictionary word behind the answer has them.</summary>
    private Entry AsNamed(Entry answer)
    {
        // "My Uyghur" is marked as the language on the way.
        if (answer.Meanings is [{ } marked, ..] && marked.Contains("_tongue", StringComparison.Ordinal)) answer = answer with { Meanings = [marked.Replace("_tongue", "", StringComparison.Ordinal)] };
        if (answer.Meanings.Count != 1 || answer.Meanings[0] is not { Length: > 0 } meaning || Regex.IsMatch(meaning, "[A-Z][a-z]")) return answer;
        var names = Lookup(answer.Stem).Where(entry => entry.Stem == answer.Stem)
            .SelectMany(entry => entry.Meanings.SelectMany(one => Regex.Matches(one, @"\b[A-Z][a-z]+", RegexOptions.ECMAScript).Select(match => match.Value))).ToHashSet();
        if (names.Count == 0) return answer;
        var said = Regex.Replace(meaning, @"\b[a-z]+", word => names.TryGetValue(char.ToUpperInvariant(word.Value[0]) + word.Value[1..], out var name) ? name : word.Value, RegexOptions.ECMAScript);
        return said == meaning ? answer : answer with { Meanings = [said] };
    }

    /// <summary>The verb of "closed", "written" and "covering", though there are things that are so.</summary>
    private Entry? DoneVerb(string word, int from = 0) =>
        (_irregular.TryGetValue(word, out var irregular) ? [Spelt(irregular)] : FormsOf(word).Skip(from)).Select(form => SearchPhrase("to " + form, form).FirstOrDefault()).FirstOrDefault(entry => entry?.Pos == "verb");

    /// <summary>"Too small" and "so kind", though there are verbs that mean to be so.</summary>
    private bool IsTooSo(string[] words, int at) => at + 1 < words.Length && _degrees.Contains(words[at]) && SearchPhrase(words[at + 1], words[at + 1]).FirstOrDefault()?.Pos == "adjective";

    /// <summary>Whether a thing is said to be so: "clean house" and "open doors".</summary>
    private bool IsSoAt(string[] words, int at) => at + 1 < words.Length && SearchPhrase(words[at], words[at]).Any(entry => entry.Pos == "adjective") && NounAt(words, at + 1, true) is not null;

    /// <summary>"Seeing" in "without seeing" and "building" in "without building it", but no "warning" in "without warning".</summary>
    private bool IsDoingAt(string[] words, int at) => at < words.Length && words[at].EndsWith("ing", StringComparison.Ordinal)
        && (!_actedOn["things"].Contains(words[at]) || (at + 1 < words.Length && _objectPronouns.ContainsKey(words[at + 1]))) && DoneVerb(words[at], 1) is not null;

    private bool IsUndoing(string[] words) => words[0] == "without" && IsDoingAt(words, 1);

    private static bool IsHaving(Entry entry) => entry.Meanings.Any(meaning => Regex.IsMatch(meaning, @"\bto have\b"));

    /// <summary>Whether something is done here, and not said of a thing: "I have closed it", "clean it" and "she is covering it".</summary>
    private string? IsActedOn(string[] words, int at)
    {
        if (at >= words.Length) return null;
        string word = words[at], before = at > 0 ? words[at - 1] : "";
        var had = _actedOn["had"];
        var isPerfect = had.Contains(before) || (at > 1 && _actedOn["between"].Contains(before) && (had.Contains(words[at - 2]) || (before == "t" && words[at - 2] is "haven" or "hasn" or "hadn")));
        var isTold = (at == 0 || _actedOn["opens"].Contains(before)) && at + 1 < words.Length && _actedOn["whom"].Contains(words[at + 1]) && !_smallWords.Contains(word);
        return (isPerfect ? word != "been" && WasDone(word) : isTold) && DoneVerb(word) is not null ? (isPerfect ? "had" : "told") : null;
    }

    /// <summary>Whether someone or something stands here, as after "covering" in "she is covering it".</summary>
    private bool IsObjectAt(string[] words, int at) => at < words.Length && (_objectPronouns.ContainsKey(words[at]) || _beforeThing.Contains(words[at]));

    /// <summary>"My leg is broken" is پۇتۇم سۇندى, as "I broke my leg" is, and pills are drunk: "take two pills" is ئىككى تابلىت ئىچىڭ.</summary>
    private IReadOnlyList<Entry>? Unwell(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (Regex.Match(said, "^(my|your|his|her) ([a-z]+) (?:is|was) broken$") is { Success: true } bone)
        {
            var whose = bone.Groups[1].Value;
            var broke = AnswersTo($"{(whose switch { "my" => "i", "your" => "you", "his" => "he", _ => "she" })} broke {whose} {bone.Groups[2].Value}").FirstOrDefault();
            return broke is not null && broke.Lemma.Contains(" سۇن") ? [broke with { Meanings = [said] }] : null;
        }
        if (Regex.IsMatch(said, "^how long (have|has) [a-z]+ been sick$")) return AnswersTo(said[..^4] + "ill");
        var pills = Regex.Match(said, @"^(.*\b)?(take|takes|took|taking) ((?:(?:this|that|these|those|my|your|his|her|our|their|the|any|some|more|an?|[a-z]+) ){1,2})(medicines?|pills?|tablets?)(?! (?:to|from|out|back|away)\b)\b");
        if (!pills.Success || (Regex.IsMatch(" " + pills.Groups[3].Value, " (?!this|that|these|those|my|your|his|her|our|their|the|any|some|more|an?)[a-z]+ $") && CountOf(pills.Groups[3].Value.Trim().Split(' ')[^1]) <= 0)) return null;
        var before = pills.Groups[1].Value;
        var drinks = pills.Groups[2].Value switch { "take" => "drink", "takes" => "drinks", "took" => "drank", _ => "drinking" };
        return AnswersTo($"{before}{drinks} {said[(before.Length + pills.Groups[2].Length + 1)..]}");
    }

    /// <summary>"The chair I sat on" is مەن ئولتۇرغان ئورۇندۇق, "everything you need" سىزگە كېرەكلىك ھەممە نەرسە, and "as soon as you can" ئىمكانقەدەر تېز.</summary>
    private IReadOnlyList<Entry>? AboutWhom(string english)
    {
        var said = Regex.Replace(english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!'), @"n['’]t\b", " not");
        // Two blanks say that this was asked here already.
        if (said.Contains("  ")) return null;
        if (Regex.IsMatch(said, @"\b(go|goes|went|going|gone) on (?:a )?(?:holiday|vacation)\b")) return AnswersTo(Regex.Replace(said, " on (a )?(holiday|vacation)", " on  vacation"));
        if (Regex.IsMatch(said, @"\bon (?:a )?(?:holiday|vacation)\b")) return AnswersTo(Regex.Replace(said, @"\bon (?:a )?(?:holiday|vacation)\b", "on  vacation"));
        if (Regex.Match(said, @"^(i|you|he|she|we|they) (know|knows|knew) (the (?!reason)[a-z]+ (?:i|you|he|she|we|they|who) .+)$") is { Success: true } known)
        {
            var knows = AnswersTo($"{known.Groups[1].Value} {known.Groups[2].Value} {string.Join(' ', known.Groups[3].Value.Split(' ').Take(2))}").FirstOrDefault();
            var seen = AnswersTo("i saw " + known.Groups[3].Value);
            return knows is not null && seen.Count > 1 && seen[0].Pos == "verb" ? [knows, .. seen.Skip(1)] : null;
        }
        if (Regex.Match(said, @"^(.*\b)?everything (i|you|he|she|we|they) (have|has|had|need|needs)$") is { Success: true } all)
        {
            var start = all.Groups[1].Value;
            var please = start != "" && !Regex.IsMatch(start, "^(i|you|he|she|we|they|please) ") ? "please " : "";
            var parts = AnswersTo($"{please}{start}everything").Take(start == "" ? 1 : int.MaxValue).ToList();
            var spot = parts.FindIndex(part => part.Lemma.StartsWith("ھەممە", StringComparison.Ordinal) || part.Lemma.StartsWith("ھەممى", StringComparison.Ordinal));
            if (spot < 0) return null;
            var isGoal = parts[spot].Lemma.EndsWith("نى", StringComparison.Ordinal);
            var (owner, has) = (all.Groups[2].Value, all.Groups[3].Value);
            var said2 = has.StartsWith("ha", StringComparison.Ordinal) ? $"بار {_aboutOwn[owner]} ھەممىسى{(isGoal ? "نى" : "")}" : $"{_aboutTo[owner]} كېرەكلىك ھەممە {(isGoal ? "نەرسىنى" : "نەرسە")}";
            parts[spot] = InWords(said2, $"everything {(owner == "i" ? "I" : owner)} {has}") with { Pos = "noun", Stem = "نەرسە" };
            return parts;
        }
        if (Regex.Match(said, @"^nothing ((?:i|you|he|she|we|they) (?:say|says|said|did|does|do|told me)) (is|was) ([a-z]+)$") is { Success: true } nothing)
        {
            var parts = AnswersTo($"everything {nothing.Groups[1].Value} {nothing.Groups[2].Value} not {nothing.Groups[3].Value}");
            return parts.Any(part => part.Lemma == "ھەممە نەرسە") ? [.. parts.Select(part => part.Lemma == "ھەممە نەرسە" ? InWords("ھېچنەرسە", "nothing") with { Pos = "noun" } : part)] : null;
        }
        if (Regex.Match(said, @"^(.+?) as (much|many|soon|fast|quickly|early|often|slowly|quietly|well|long) as (?:(?:i|you|he|she|we|they) (?:can|could)|possible)$") is { Success: true } can)
        {
            var asked = can.Groups[1].Value;
            var parts = AnswersTo((Regex.IsMatch(asked, "^(i|you|he|she|we|they) ") ? "" : "please ") + asked);
            var how = can.Groups[2].Value switch { "much" or "many" or "often" => "كۆپ", "early" => "بالدۇر", "slowly" => "ئاستا", "quietly" => "جىم", "well" => "ياخشى", "long" => "ئۇزۇن", _ => "تېز" };
            return parts.FirstOrDefault()?.Pos == "verb" ? [.. parts, InWords("ئىمكانقەدەر " + how, new Regex(@"\bi\b").Replace(said[(asked.Length + 1)..], "I", 1)) with { Pos = "adverb" }] : null;
        }
        if (Regex.Match(said, @"^(i|he|she|we|they) (am not|is not|are not|am|is|are|got|have got|has got) used to ([a-z]+ing\b.*)$") is { Success: true } used)
        {
            var what = used.Groups[3].Value;
            var got = AnswersTo(used.Groups[1].Value + (used.Groups[2].Value.EndsWith("not", StringComparison.Ordinal) ? " did not get" : " got") + " used to it")[0];
            var worked = Worked(Regex.Replace(what, "^getting up", "get up"));
            var verb = worked.FirstOrDefault();
            var goal = verb?.Pos == "verb" ? Conjugate(verb.Stem, "verbal-noun", "dative").FirstOrDefault() : null;
            if (goal is null) return null;
            var early = Regex.IsMatch(what, @"\bearly\b") && !verb!.Lemma.Contains("بالدۇر") ? "بالدۇر " : "";
            return [got, InWords(early + goal, "to " + (worked.Count > 1 ? what.Split(' ')[0] : what)) with { Pos = "verb", Stem = verb!.Stem }, .. worked.Skip(1).Where(part => early == "" || !part.Lemma.Contains("بالدۇر"))];
        }
        if (Regex.Match(said, @"^([a-z]+) is spoken (here|there|in [a-z ]+)$") is { Success: true } spoken)
        {
            var parts = AnswersTo($"{spoken.Groups[1].Value}  is spoken {spoken.Groups[2].Value}").ToList();
            var spot = parts.FindIndex(part => part.Lemma == "ئاغزاكى");
            if (spot < 0) return null;
            parts.RemoveAt(spot);
            return [InWords("سۆزلىنىدۇ", "is spoken") with { Pos = "verb", Stem = "سۆزلەن" }, .. parts];
        }
        if (Regex.Match(said, @"^((?:i|you|he|she|we|they) (?:(?!(?:tell|tells|told|say|says|said|think|thinks|thought|hope|know|knows|knew|ask|asked|am|is|are|was|were|if|when)\b)[a-z]+ ){1,3})?(?:(the|a) (?!(?:day|time|moment|morning|evening|afternoon|night|week|month|year|way|reason|last|next|first|second|other|same|fact|only|more|less|sooner|better)\b)([a-z]+)|someone) (i|you|he|she|we|they) ([a-z]+(?: [a-z]+){0,3})$") is not { Success: true } about) return null;
        var (before, thing, one, clause) = (about.Groups[1].Value, about.Groups[3].Value, about.Groups[4].Value, about.Groups[5].Value);
        var (named, who) = (thing == "" ? "a person" : $"{about.Groups[2].Value} {thing}", _aboutWho[one] + " ");
        var usual = AnswersTo($"{before}{(thing == "" ? "someone" : named)}  {one} {clause}");
        if (usual.Any(part => part.Pos == "adjective" && part.Lemma.StartsWith(who, StringComparison.Ordinal))) return usual[^1].Pos == "postposition" ? [.. usual.SkipLast(1)] : usual;
        var whole = AnswersTo(before + named).Take(before == "" ? 1 : int.MaxValue).ToList();
        var at = whole.FindLastIndex(part => part.Pos == "noun");
        if (at < 0) return null;
        var own = AnswersTo($"the {(thing == "" ? "person" : thing)}  {one} {clause}").FirstOrDefault();
        if (own?.Pos == "adjective" && own.Lemma.StartsWith(who, StringComparison.Ordinal)) return [.. whole.Take(at), own, .. whole.Skip(at)];
        var split = Regex.Match(clause, @"^(.+?)(?: (in|on|at|to|with|for|from|about|by|under))?$");
        var words = split.Groups[1].Value.Split(' ');
        if (words.Any(word => word is "to" or "will" or "can" or "could" or "would" or "should" or "must" or "have" or "has" or "had" or "and" or "or" or "but" or "that" or "because")) return null;
        var doing = AnswersTo($"{one} {split.Groups[1].Value}");
        var (isNot, isNow) = (words.Length > 1 && words[1] == "not", words[0] is "am" or "is" or "are" or "was" or "were");
        if (doing.FirstOrDefault()?.Pos != "verb" || doing.Count > 2 || doing.Skip(1).Any(part => part.Pos is not ("noun" or "pronoun" or "adverb")) || (isNow && !(words.Length > 1 && words[1].EndsWith("ing", StringComparison.Ordinal)))) return null;
        var isPast = isNow || words[0] is "did" or "read" || (!isNot && IsPastForm(words[0]));
        string[] tags = [.. isNow ? ["progressive"] : Array.Empty<string>(), .. isNot ? ["negative"] : Array.Empty<string>(), "participle", isPast ? "past" : "present-future"];
        if (Conjugate(doing[0].Stem, tags).FirstOrDefault() is not { } form) return null;
        var lemma = string.Join(' ', [(split.Groups[2].Value == "with" ? _aboutBy : _aboutWho)[one], .. doing.Skip(1).Select(part => part.Lemma), form]);
        return [.. whole.Take(at), InWords(lemma, $"{(one == "i" ? "I" : one)} {clause}") with { Pos = "adjective", Stem = doing[0].Stem }, .. whole.Skip(at)];
    }

    /// <summary>What "work at night" and "working at night" are, the verb first: a bare "work" is a noun.</summary>
    private IReadOnlyList<Entry> Worked(string said)
    {
        var words = said.Split(' ');
        foreach (var form in new[] { words[0] }.Concat(FormsOf(words[0])).Distinct())
        {
            var parts = AnswersTo(string.Join(' ', ["i will", form, .. words.Skip(1)]));
            if (parts.FirstOrDefault()?.Pos == "verb" && parts.Count <= words.Length) return parts;
        }
        return [];
    }

    /// <summary>"She helped me cook" is ماڭا پىشۇرۇشۇمغا ياردەم بەردى, "everyone here" بۇ يەردىكى ھەممە ئادەم, "as much as you want" خالىغانچە, and "it is raining" يامغۇر يېغىۋاتىدۇ.</summary>
    private IReadOnlyList<Entry>? HelpedTo(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        if (Regex.IsMatch(said, @"\bit\b.* rain(?:s|ed|ing)?\b"))
            return [.. AnswersTo(new Regex(" rain").Replace(said, "  rain", 1)).Select(part => part.Pos == "verb" && Regex.IsMatch(part.Lemma, "^(ياغ|يېغ)") ? InWords("يامغۇر " + part.Lemma, part.Meanings[0]) with { Pos = part.Pos, Stem = "يامغۇر ياغ" } : part)];
        if (Regex.Match(said, @"^please (help (?!me\b|us\b|with\b|out\b).+)$") is { Success: true } please) return AnswersTo(please.Groups[1].Value);
        if (Regex.Match(said, @"^(.*\b)?point(s|ed|ing)? (?:at|to) (.+)$") is { Success: true } point)
            return AnswersTo($"{point.Groups[1].Value}{point.Groups[2].Value switch { "s" => "shows", "ed" => "showed", "ing" => "showing", _ => "show" }} {point.Groups[3].Value}");
        if (Regex.Match(said, @"^(.*\b(?:forget|forgot|remember|remembered|(?:tell|told|ask|asked|want|wants|wanted) (?:me|him|her|us|them|you)) to) call (me|him|her|us|them|you)$") is { Success: true } phone) return AnswersTo($"{phone.Groups[1].Value} phone {phone.Groups[2].Value}");
        if (Regex.Match(said, @"^(?:please )?(.+?) as (?:much|many|long|often) as (?:i|you|he|she|we|they) (?:want|wants|wanted|like|likes|liked)$") is { Success: true } want)
        {
            var does = want.Groups[1].Value;
            var parts = AnswersTo((Regex.IsMatch(does, "^(i|you|he|she|we|they) ") ? "" : "please ") + does);
            return parts.FirstOrDefault()?.Pos == "verb" ? [.. parts, InWords("خالىغانچە", new Regex(@"\bi\b").Replace(said[(said.IndexOf(does, StringComparison.Ordinal) + does.Length + 1)..], "I", 1)) with { Pos = "adverb" }] : null;
        }
        var first = Regex.Match(said, @"^(everyone|everybody|everything) (?:here|there) (.+)$");
        var last = Regex.Match(said, @"^(.+) (?:everyone|everybody|everything) (here|there)$");
        if (first.Success || last.Success)
        {
            // "My father" stands in for "everyone", and "him" for "everyone" too.
            var isThing = said.Contains("everything");
            var parts = AnswersTo(first.Success ? "my father " + first.Groups[2].Value : last.Groups[1].Value + " him").ToList();
            var at = parts.FindIndex(part => part.Lemma == (first.Success ? "دادام" : "ئۇنى"));
            if (at < 0 || parts.Count < 2) return null;
            var where = Regex.IsMatch(said, @" there\b") ? "there" : "here";
            var what = isThing ? (first.Success ? "نەرسە" : "نەرسىنى") : first.Success ? "ئادەم" : "ئادەمنى";
            var all = InWords($"{(where == "here" ? "بۇ" : "ئۇ")} يەردىكى ھەممە {what}", $"{(isThing ? "everything" : "everyone")} {where}") with { Pos = "noun", Stem = isThing ? "نەرسە" : "ئادەم" };
            parts.RemoveAt(at);
            parts.Insert(first.Success ? 0 : at, all);
            return parts;
        }
        if (Regex.Match(said, @"^(.*\b)?(help|helps|helped|helping) (me|him|her|us|them|you) (?:to )?(?!(?:with|in|at|on|now|today|yesterday|tomorrow|again|here|there|please|a|an|the|and|out|from|if|when|because|last|next|every|this|that|more|very|so|by|for|up|too|often|always|but|or|not|after|before|until|while)\b)([a-z]+(?: .+)?)$") is not { Success: true } help || (help.Groups[1].Value == "" && help.Groups[3].Value == "you")) return null;
        var before = help.Groups[1].Value;
        var helped = AnswersTo($"{(before == "please " ? "" : before)}{help.Groups[2].Value} {help.Groups[3].Value}");
        var doing = Worked(help.Groups[4].Value);
        if (doing.Count == 0 || helped.Count is 0 or > 3 || !helped[0].Lemma.StartsWith("ياردەم", StringComparison.Ordinal)) return null;
        var owner = help.Groups[3].Value switch { "me" => "my", "us" => "our", "you" => "your-polite", _ => "his-her-its-their" };
        if (Conjugate(doing[0].Stem, "verbal-noun", owner, "dative").FirstOrDefault() is not { } goal) return null;
        return [.. helped[0].Pos == "interjection" ? helped.Take(1) : helped, InWords(goal, Regex.Replace(doing[0].Meanings[0], "^I will ", "to ")) with { Pos = "verb", Stem = doing[0].Stem }, .. doing.Skip(1)];
    }

    /// <summary>"He let me go" is مېنىڭ كېتىشىمگە رۇخسەت بەردى; the "her" of "made her sad" is no "her sadness", and "someone knocking" goes like "him knocking".</summary>
    private IReadOnlyList<Entry>? AllowedTo(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        if (Regex.Match(said, @"^(.*\bma(?:de|ke|kes) (?:me|him|her|us|them|you) sit) down$") is { Success: true } sit) return AnswersTo(sit.Groups[1].Value);
        if (Regex.Match(said, @"^(.*\b(?:made|make|makes|saw|heard|see|hear) )(her|someone|somebody) ([a-z]+(?: .+)?)$") is { Success: true } her)
        {
            var found = AnswersTo($"{her.Groups[1].Value}him {her.Groups[3].Value}").ToList();
            var at = found.FindIndex(part => part.Lemma is ("ئۇنى" or "ئۇنىڭ") && part.Meanings[0] == "him");
            if (at < 0 || found.Count < 3 || !(found[at].Lemma == "ئۇنىڭ" || (Regex.IsMatch(her.Groups[1].Value, "ma(de|ke|kes) $") && at + 1 < found.Count && found[at + 1].Pos == "adjective"))) return null;
            var whom = her.Groups[2].Value;
            found[at] = InWords(whom == "her" ? found[at].Lemma : found[at].Lemma == "ئۇنى" ? "بىرىنى" : "بىرىنىڭ", whom) with { Pos = "pronoun" };
            return found;
        }
        if (Regex.Match(said, @"^((?:.+ )?)(let|lets|allow|allows|allowed) (me|him|her|us|them|you) (?:to )?(?!(?:in|out|down|off|be|by|on|up|through|pass|know|have|alone)\b)([a-z]+(?: .+)?)$") is not { Success: true } allow) return null;
        var (before, verb, who) = (allow.Groups[1].Value, allow.Groups[2].Value, allow.Groups[3].Value);
        if (verb.StartsWith("let", StringComparison.Ordinal) && before is ("" or "please ")) return null;
        var form = verb == "lets" ? "allows" : verb != "let" ? verb : Regex.IsMatch(before, @"\b(?:do|does|did|will|would|can|could|should|must|may|not|to) $|n['’]t $") ? "allow" : "allowed";
        var parts = AnswersTo($"{(before == "please " ? "" : before)}{form} it");
        var doing = Worked(allow.Groups[4].Value);
        var kept = parts.Where(part => part.Lemma != "ئۇنىڭغا").ToList();
        if (doing.Count == 0 || kept.Count == parts.Count || !kept.Any(part => part.Lemma.StartsWith("رۇخسەت ", StringComparison.Ordinal))) return null;
        var (whose, owner) = who switch { "me" => ("مېنىڭ", "my"), "us" => ("بىزنىڭ", "our"), "you" => ("سىزنىڭ", "your-polite"), "them" => ("ئۇلارنىڭ", "his-her-its-their"), _ => ("ئۇنىڭ", "his-her-its-their") };
        if (Conjugate(doing[0].Stem, "verbal-noun", owner, "dative").FirstOrDefault() is not { } goal) return null;
        return [.. kept, InWords(whose, who) with { Pos = "pronoun" }, InWords(goal, Regex.Replace(doing[0].Meanings[0], "^I will ", "to ")) with { Pos = "verb", Stem = doing[0].Stem }, .. doing.Skip(1)];
    }

    /// <summary>"Read it slowly" is as much about "it" as "read it" is, and "he got us the book" is بىزگە كىتابنى ئېلىپ بەردى.</summary>
    private IReadOnlyList<Entry>? KeptObject(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        if (Regex.Match(said, @"^(.+) (myself|yourself|himself|herself|ourselves|themselves)$") is { Success: true } self)
        {
            var does2 = self.Groups[1].Value;
            var own = AnswersTo($"{does2}  {self.Groups[2].Value}").Any(part => part.Lemma == "ئۆز") ? AnswersTo(does2) : [];
            return own.FirstOrDefault()?.Pos == "verb" ? [.. own, InWords(_selves[self.Groups[2].Value], self.Groups[2].Value) with { Pos = "pronoun", Stem = "ئۆز" }] : null;
        }
        if (Regex.Match(said, @"^(.*\b)?(get|gets|got|getting) (me|you|him|her(?= (?:the|this|that|these|those|my|your|his|our|their) )|us|them) (?!(?:a|an|some|to|in|on|out|off|up|down|back|all|any|no|two|three|four|five|six|ten|[0-9]+|into|from|away|through|there|here|home|ready|wrong|right)\b)([a-z]+(?: [a-z]+){0,3})$") is { Success: true } got)
        {
            var parts = AnswersTo($"{got.Groups[1].Value}{got.Groups[2].Value} {got.Groups[3].Value} a book");
            var what = got.Groups[4].Value;
            var isThe = Regex.IsMatch(what, "^(?:the|this|that|these|those|my|your|his|her|our|their) ");
            var thing = AnswersTo(isThe ? "i saw " + what : what);
            var things = (isThe ? thing.Skip(1) : thing.Take(what.Split(' ').Length)).ToList();
            return parts.Count > 1 && parts[^2].Pos == "pronoun" && parts[^1].Lemma == "كىتاب" && things.Count > 0 && things[^1].Pos == "noun" ? [.. parts.SkipLast(1), .. things] : null;
        }
        if (Regex.Match(said, @"^(?!say (?:it|this|that) again$)(.+) (?<!\b(?:do|does|did|can|could|will|would|shall|should|may|might|must|is|are|was|were|have|has|had|and|or|am|if|when|that|let|than|as) )(it|this|that|these|those|you|me|him|her|them|us) ((?!(?:only|family|early|ugly|lovely|friendly|silly|lonely|fly|july)\b)(?:[a-z]+ly|aloud|loud|fast|well|first|now|today|tomorrow|yesterday|tonight|again|later|together|every|at|in|here|there|once|twice|tight|often|sometimes|outside|inside)\b(?: [a-z]+){0,3}|(?:for|to) (?:me|you|him|her|us|them))$") is not { Success: true } kept) return null;
        var (does, whomSaid, how) = (kept.Groups[1].Value, kept.Groups[2].Value, kept.Groups[3].Value);
        var plain = AnswersTo($"{does} {whomSaid}");
        var whom = plain.FirstOrDefault(part => part.Pos == "pronoun" && Regex.IsMatch(part.Lemma, "^(?:ئۇ|بۇ|شۇ|مېن|ما|سى|بىز)") && part.Meanings[0].EndsWith(whomSaid, StringComparison.Ordinal));
        if (whom is null || plain[0].Pos != "verb" || AnswersTo($"{does} {whomSaid}  {how}").Any(part => part.Lemma == whom.Lemma || (part.Pos == "pronoun" && part.Meanings[0].EndsWith(whomSaid, StringComparison.Ordinal)))) return null;
        var slept = AnswersTo("he slept " + how);
        return slept.Count > 1 && slept[0].Pos == "verb" ? [.. plain, .. slept.Skip(1)] : null;
    }

    /// <summary>"Two men came" goes on as "the men came" does; "keep it clean" is پاكىز تۇتۇڭ, "paint it red" قىزىل رەڭدە بوياڭ, and "leave it clean" پاكىز قالدۇرۇڭ.</summary>
    private IReadOnlyList<Entry>? CountedOnes(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        if (Regex.Match(said, @"^((?:did|do|are|were|will|have) )?((?:the )?(?:two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|twenty|thirty|forty|fifty|hundred|thousand|[0-9]+)) (?!of\b|days?\b|weeks?\b|months?\b|years?\b|times\b)([a-z]+ .+)$") is { Success: true } counted)
        {
            if (AnswersTo($"{counted.Groups[2].Value}  {counted.Groups[3].Value}").FirstOrDefault() is not { Pos: "numeral" } ones) return null;
            var rest = AnswersTo($"{counted.Groups[1].Value}the {counted.Groups[3].Value}").ToList();
            var named = rest.FindIndex(part => part.Pos == "noun" && part.Meanings[0] == ones.Meanings[0].Split(' ')[^1]);
            return named >= 0 && rest.Any(part => part.Pos == "verb" && !part.Meanings[0].StartsWith("to ", StringComparison.Ordinal)) ? [.. rest.Take(named).Where(part => part.Pos != "adjective"), ones, .. rest.Skip(named + 1)] : null;
        }
        static bool IsSaid(Entry part) => part.Pos == "verb" && !part.Meanings[0].StartsWith("to ", StringComparison.Ordinal);
        if (Regex.Match(said, @"^((?:(?:the|my|your|his|her|our|their|these|those) (?:[a-z]+ )?)?(?:[a-z]+s|children|people|men|women)) (work|play|love|dance|talk|sleep|fight|cook|drink|walk|study|rest|visit|travel|smoke|shop|swim|hope|farm|cry|laugh|need|run|help|like|live)( .+)?$") is { Success: true } many)
        {
            // "Work" is a noun and what teachers do.
            var action = many.Groups[2].Value + many.Groups[3].Value;
            if (AnswersTo($"{many.Groups[1].Value}  {action}").Any(IsSaid)) return null;
            var who = AnswersTo(many.Groups[1].Value + " came");
            var acts = AnswersTo("they " + action).Where(part => part.Lemma != "ئۇلار").ToList();
            return who.Count > 1 && IsSaid(who[^1]) && who[^2].Pos == "noun" && acts.Any(IsSaid) ? [.. who.SkipLast(1), .. acts] : null;
        }
        if (Regex.Match(said, @"^(.*\b)?(?:(keep|keeps|kept|keeping|paint|paints|painted|painting|leave) ((?:the|my|your|his|her|our|their|this|that|these|those) [a-z]+|it|this|that|these|those|him|her|them|me|you|us)|(make|makes|made|making) (it|this|that|these|those|the room)) ((?:very |too )?(?!open\b|alone\b|still\b|waiting\b|up\b|down\b)[a-z]+)$") is not { Success: true } so) return null;
        var (doing, asked) = (so.Groups[2].Value + so.Groups[4].Value, so.Groups[6].Value);
        var how = AnswersTo(asked).Take(asked.Split(' ').Length).ToList();
        var thing = AnswersTo("i saw " + so.Groups[3].Value + so.Groups[5].Value).Skip(1).ToList();
        if (how.LastOrDefault()?.Pos != "adjective" || thing.Count == 0) return null;
        var does = doing switch { "leave" => "leave it open", "keep" => "hold it", "keeps" => "holds it", "kept" => "held it", "keeping" => "holding it", _ => doing + " it" };
        var parts = AnswersTo(so.Groups[1].Value + does).ToList();
        var at = parts.FindIndex(part => part.Lemma == "ئۇنى");
        if (at < 1 || parts[at - 1].Pos != "verb") return null;
        var (verb, lemma) = (parts[at - 1], string.Join(' ', how.Select(part => part.Lemma)));
        if (doing == "leave")
            return verb.Lemma.StartsWith("ئوچۇق ", StringComparison.Ordinal)
                ? [.. parts.Take(at - 1), InWords(verb.Lemma.Replace("ئوچۇق", lemma), "leave " + asked) with { Pos = "verb", Stem = verb.Stem.Replace("ئوچۇق", lemma) }, .. thing] : null;
        return [.. parts.Take(at), .. thing, .. parts.Skip(at + 1), doing.StartsWith("paint", StringComparison.Ordinal) ? InWords(lemma + " رەڭدە", asked) with { Pos = "adverb" } : InWords(lemma, asked) with { Pos = "adjective", Stem = how[^1].Stem }];
    }

    /// <summary>"The boy is standing" does so as "the boy is sleeping" does: تۇرۇۋاتىدۇ is no ئۆرە. "I shopped" went shopping, "fried an egg" is no fried egg, and "my father thought" is no thought.</summary>
    private IReadOnlyList<Entry>? SaidOtherwise(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        static bool IsSaid(Entry part) => part.Pos == "verb" && !part.Meanings[0].StartsWith("to ", StringComparison.Ordinal);
        List<Entry> Reworded(string other, string from, string to) => [.. AnswersTo(other).Select(part => part with { Meanings = [.. part.Meanings.Select(meaning => new Regex(from).Replace(meaning, to, 1))] })];
        var read = new Regex(@"\bshopped\b").Replace(said, "went shopping", 1);
        read = Regex.Replace(read, @"^((?:if |when )?(?:he|she|(?:the|my|your|his|her|our|their) [a-z]+) )shops\b", "$1goes shopping");
        read = Regex.Replace(read, @"^(?!.*\b(?:go|goes|went|come|came|gone|way|next) to shop\b)(.*\b(?:i|you|we|they|to|not|t|will|can|must|should|would|may) )shop\b(?! (?:is|was|are|were|in the)\b)", "$1go shopping");
        read = new Regex(@"(\b(?:am|is|are|was|were|likes?|loves?|hates?|enjoys?)(?: not| you| he| she| they)? )shopping\b").Replace(read, "$1going shopping", 1);
        read = Regex.Replace(read, @"^(.*\b(?:am|is|are|was|were) )moving( to .+)$", "$1migrating$2");
        if (read != said) return Reworded(read, "migrating", "moving");
        if (Regex.IsMatch(said, @"^((?!(?:please |can you |could you |will you )?call\b).*\bcall(?:ed|ing|s)?) the doctor\b")) return Reworded(Regex.Replace(said, @"^((?!(?:please |can you |could you |will you )?call\b).*\bcall(?:ed|ing|s)?) the doctor\b", "$1 a doctor"), "^a doctor", "the doctor");
        if (Regex.Match(said, @"^(?!.*\b(?:film|movie|story|song|book|speech|wind|cold)\b)((?:.*[a-z] )?(?:am|is|are|was|were)(?: not| still)? |(?:(?:why|where|when|who|what) )?(?:am|is|are|was|were) (?:(?:the|my|your|his|her|our|their) )?(?!very\b|so\b|too\b|really\b|the\b|an?\b)(?:[a-z]+ ){1,2})(standing|smiling|moving|succeeding|limping|wandering|biting|beginning)((?: (?:in|at|on|by|near|under|behind|here|there|outside|now|again|slowly|fast|quickly|today|yesterday|together|alone)\b.*)?)$") is { Success: true } doing && !Regex.IsMatch(said, @"[a-z] (?:who|that|which) (?:am|is|are|was|were)\b"))
        {
            var typed = doing.Groups[2].Value;
            var stem = typed switch { "standing" => "تۇر", "smiling" => "كۈلۈمسىرە", "moving" => "ھەرىكەتلەن", "succeeding" => "مۇۋەپپەق بول", "limping" => "ئاقسا", "wandering" => "تېنە", "biting" => "چىشلە", _ => "باشلان" };
            var shape = Conjugate(stem, ["progressive", "present-future", "3"]).FirstOrDefault();
            var parts = AnswersTo($"{doing.Groups[1].Value}sleeping{doing.Groups[3].Value}").ToList();
            var at = parts.FindIndex(part => part.Lemma.Contains("ئۇخلاۋات"));
            if (shape is null || at < 0) return null;
            parts[at] = InWords(parts[at].Lemma.Replace("ئۇخلاۋات", shape[..^3]), parts[at].Meanings[0].Replace("sleeping", typed)) with { Pos = "verb", Stem = stem };
            return parts;
        }
        if (Regex.Match(said, @"^((?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) [a-z]+)(?: (?:am|is|are|was|were|has|have|had))? (?:fried|boiled|boiling)) (?!it\b|in\b|for\b|and\b|over\b|on\b)(.+)$") is { Success: true } it)
        {
            var parts = AnswersTo(it.Groups[1].Value + " it").ToList();
            var what = AnswersTo("i saw " + it.Groups[2].Value).Skip(1).ToList();
            var at = parts.FindIndex(part => part.Lemma == "ئۇنى");
            return at > 0 && IsSaid(parts[at - 1]) && what.Count > 0 ? [.. parts.Take(at), .. what, .. parts.Skip(at + 1)] : null;
        }
        if (Regex.Match(said, @"^((?:the|my|your|his|her|our|their) (?:[a-z]+ ){1,2})((?:thought|paid|loves|loved)\b.*)$") is not { Success: true } noun) return null;
        var (who, does) = (AnswersTo(noun.Groups[1].Value + "came"), AnswersTo("he " + noun.Groups[2].Value));
        return who.Count > 1 && IsSaid(who[^1]) && who[^2].Pos == "noun" && does.Count > 0 && IsSaid(does[0])
            ? [.. who.SkipLast(1), does[0] with { Meanings = [.. does[0].Meanings.Select(meaning => Regex.Replace(meaning, "^he ", ""))] }, .. does.Skip(1)] : null;
    }

    /// <summary>"I am very afraid" is بەك قورقىمەن, "why are you so excited" بۇنچە, and "you look bored" زېرىككەندەك كۆرۈنىسىز: what one feels is a verb.</summary>
    private IReadOnlyList<Entry>? FeelsSo(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        var other = Regex.Replace(said, @"\b(to|will|would) have a child\b", "$1 have a baby");
        other = Regex.Replace(other, @"^(?:are|were|is|was) (you|we|they|he|she) lost\b", "did $1 get lost");
        other = Regex.Replace(other, @"^(.*\b(?:you|we|they|he|she)) (?:am|is|are|was|were) lost\b(?! in\b)", "$1 got lost");
        other = Regex.Replace(other, @"^((?:.* )?([a-z]+)) (?:got|became) (afraid|scared|excited|bored|disappointed|confused|interested)\b", m => $"{m.Groups[1].Value} {(m.Groups[2].Value is "you" or "we" or "they" ? "were" : "was")} {m.Groups[3].Value}");
        if (other != said) return [.. AnswersTo(other).Select(part => part with { Meanings = [.. part.Meanings.Select(meaning => meaning.Replace("have a baby", "have a child"))] })];
        if (Regex.Match(said, @"^(.*\b(?:i|you|we|they|he|she|not) (?:have|has)) a dream$") is { Success: true } dream)
            return [.. AnswersTo(dream.Groups[1].Value + " a wish").Select(part => part with { Meanings = [.. part.Meanings.Select(meaning => meaning.Replace("wish", "dream"))] })];
        if (Regex.Match(said, @"^(?!i am interested in (?!it$))((?:.* )?interested) in (.+)$") is { Success: true } into)
        {
            var (feels, isIt) = (AnswersTo(into.Groups[1].Value), into.Groups[2].Value == "it");
            var what = AnswersTo("i am interested in " + (isIt ? "him" : into.Groups[2].Value)).Skip(1).ToList();
            if (feels.LastOrDefault() is not { Pos: "verb" } last || last.Meanings[0].StartsWith("to ", StringComparison.Ordinal) || what.Count == 0) return null;
            return isIt ? [.. feels, what[0] with { Meanings = ["it"] }] : [.. feels, .. what];
        }
        if (Regex.Match(said, @"^(where|when) (?:is|are) ((?:the|my|your|his|her|our|their) (?:guests?|wedding))$") is { Success: true } where)
            return [.. AnswersTo(where.Groups[1].Value + " is my book").Take(1), .. AnswersTo(where.Groups[2].Value + " came").SkipLast(1)];
        if (Regex.Match(said, @"^(.*\b(?:look|looks|looked)) (afraid|scared|excited|bored|disappointed|confused|interested)$") is { Success: true } look)
        {
            var seen = AnswersTo("it seems he is " + look.Groups[2].Value).LastOrDefault();
            var seems = AnswersTo(look.Groups[1].Value + " happy").ToList();
            var felt = seems.FindIndex(part => part.Pos == "adjective");
            if (felt < 0 || seen is null || !seen.Lemma.StartsWith("ئۇ ", StringComparison.Ordinal)) return null;
            seems[felt] = InWords(seen.Lemma[3..], look.Groups[2].Value) with { Pos = "adjective", Stem = seen.Stem };
            return seems;
        }
        if (Regex.Match(said, @"^(?!.*\b(?:that|how)\b)(.*\b(?:am|is|are|was|were|m|re|s)\b(?: [a-z]+){0,3}?) (very|so|too|really|extremely) ((?:afraid|scared|excited|bored|disappointed|confused|interested)\b|proud of\b)(.*)$") is not { Success: true } degree) return null;
        var parts = AnswersTo($"{degree.Groups[1].Value} {degree.Groups[3].Value}{degree.Groups[4].Value}").ToList();
        var at = parts.FindIndex(part => (part.Pos == "verb" && !part.Meanings[0].StartsWith("to ", StringComparison.Ordinal)) || part.Pos == "interjection");
        if (at < 0) return null;
        var (much, feeling) = (degree.Groups[2].Value == "so" && said.StartsWith("why ", StringComparison.Ordinal) ? "بۇنچە" : "بەك", degree.Groups[3].Value.Split(' ')[0]);
        parts[at] = InWords($"{much} {parts[at].Lemma}", new Regex(feeling).Replace(parts[at].Meanings[0], $"{degree.Groups[2].Value} {feeling}", 1)) with { Pos = "verb", Stem = parts[at].Stem };
        return parts;
    }

    /// <summary>"So tired that I can not walk" is شۇنچىلىك ھارغىنمەنكى; "he saw himself" ئۆزىنى; "stop crying" is "do not cry"; "I told you not to go" كەتمەسلىكىڭىزنى; "I wear his glasses" keeps whose.</summary>
    private IReadOnlyList<Entry>? ThusSaid(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        static bool IsSaid(Entry? part) => part is { Pos: "verb" } && !part.Meanings[0].StartsWith("to ", StringComparison.Ordinal);
        static string Once(string text, string from, string to) => new Regex(from).Replace(text, to, 1);
        if (Regex.Match(said, @"^((?:please )?)buy (me|him|her|us|them) (.+)$") is { Success: true } buy)
        {
            var gives = AnswersTo($"give {buy.Groups[2].Value} {buy.Groups[3].Value}");
            return gives.Count > 2 && gives[0].Lemma == "بېرىڭ" ? [InWords("سېتىۋېلىپ بېرىڭ", "buy") with { Pos = "verb", Stem = "سېتىۋېلىپ بەر" }, .. gives.Skip(1)] : null;
        }
        if (Regex.Match(said, @"^(.+) so (?!happy\b|glad\b|sorry\b|proud\b|sure\b|pleased\b)([a-z]+) that (.+)$") is { Success: true } so)
        {
            var tells = AnswersTo($"{so.Groups[1].Value} very {so.Groups[2].Value}").ToList();
            var much = tells.FindIndex(part => part.Lemma == "بەك" || part.Lemma.StartsWith("بەك ", StringComparison.Ordinal));
            if (much < 0)
            {
                tells = AnswersTo($"{so.Groups[1].Value} {so.Groups[2].Value}").ToList();
                if (tells.Count == 0) return null;
                much = tells.Count - 1;
                tells.Insert(much, InWords("بەك", "very") with { Pos = "adverb" });
            }
            var rest = AnswersTo(so.Groups[3].Value);
            var says = tells.FindLastIndex(IsSaid);
            if (says < 0) says = tells.Count - 1;
            if (rest.Count == 0 || tells.Any(part => part.Pos == "verb" && !IsSaid(part))) return null;
            foreach (var i in new[] { much, says }.Distinct())
                tells[i] = InWords((i == much ? Once(tells[i].Lemma, "بەك", "شۇنچىلىك") : tells[i].Lemma) + (i == says ? "كى" : ""), Once(tells[i].Meanings[0], "very", "so") + (i == says ? " that" : "")) with { Pos = tells[i].Pos, Stem = tells[i].Stem };
            return [.. tells, .. rest];
        }
        var other = Once(Once(Once(said, @"^(.*\b(?:the|my|your|his|her|our|their) [a-z]+) (?:is|was) over$", "$1 finished"), @"\bthe (week|month|year) after next\b", "in two $1s"), @"\bthe (week|month|year) before last\b", "two $1s ago");
        if (other != said) return AnswersTo(other);
        var fell = Once(Once(said, @"^((?:(?:when|if|because|did|will|do|don't) )?(?:(?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) (?:[a-z]+ )?(?:boy|girl|child|children|baby|man|men|woman|women|son|daughter|father|mother|friend|brother|sister|teacher|student|grandfather|grandmother|horse|dog|cat))(?: (?:will|did|do|does|have|has|am|is|are|was|were|can|could|not|almost|nearly|just|always|often))*|do not|don't) (?:not )?)(fall|falls|fell|falling|fallen)(?! (?:asleep|in love|down|off|from|into|to|behind|out|ill|sick|apart|for|on (?:me|him|her|us|them)))\b(.*)$", "$1$2 down$3"), @"\b(fall|falls|fell|falling|fallen) into (?=(?:the|a|my|your|his|her|our|their) )", "$1 to ");
        if (fell != said) return [.. AnswersTo(fell).Select(part => part with { Meanings = [.. part.Meanings.Select(meaning => Once(meaning, " down", ""))] })];
        var hurt = Once(Once(Once(said, @"\bhurts (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)", "injures "), @"\b((?:not|to|will|can|could|would|did (?:i|you|he|she|we|they)|don't|didn't|won't|can't|never) )hurt (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)", "$1injure "), @"^((?:.* )?(?:i|you|he|she|it|we|they|that|who|(?:the|my|your|his|her|our|their) [a-z]+) )hurt (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)", "$1injured ");
        if (hurt != said) return [.. AnswersTo(hurt).Select(part => part with { Meanings = [.. part.Meanings.Select(meaning => Once(meaning, "injured?", "hurt"))] })];
        if (Regex.Match(said, @"^(?!.*\b(?:it|this|that|them|him|her|by|for|with|of|to|about) (?:myself|yourself|himself|herself|itself|ourselves|themselves)\b)(.*[a-z]) (myself|yourself|himself|herself|itself|ourselves|themselves)\b(.*)$") is { Success: true } self)
        {
            var sees = AnswersTo($"{self.Groups[1].Value} him{self.Groups[3].Value}").ToList();
            var him = sees.FindIndex(part => part.Lemma is "ئۇنى" or "ئۇنىڭغا");
            if (him < 1 || !(self.Groups[1].Value.EndsWith(" at", StringComparison.Ordinal) || _objectVerbs.Contains(sees[him - 1].Stem))) return null;
            var own = self.Groups[2].Value switch { "myself" => "ئۆزۈمنى", "yourself" => "ئۆزىڭىزنى", "ourselves" => "ئۆزىمىزنى", "themselves" => "ئۆزلىرىنى", _ => "ئۆزىنى" };
            sees[him] = InWords(sees[him].Lemma == "ئۇنى" ? own : own[..^2] + "گە", self.Groups[2].Value) with { Pos = "pronoun", Stem = "ئۆز" };
            return sees;
        }
        if (Regex.Match(said, @"^(.*\b(?:take|took|bring|brought) (?:me|you|him|her|us|them)) to see (.+)$") is { Success: true } see)
        {
            var (take, sees) = (AnswersTo(see.Groups[1].Value + " to him"), AnswersTo("i came to see " + see.Groups[2].Value).Skip(1).ToList());
            return take.LastOrDefault()?.Lemma == "ئۇنىڭغا" && sees.Count > 0 ? [.. take.SkipLast(1), .. sees] : null;
        }
        if (Regex.Match(said, @"^(?:please )?stop (?!working\b|raining\b)([a-z]+ing)( .+)?$") is { Success: true } stop)
        {
            var doing = AnswersTo($"he is {stop.Groups[1].Value}{stop.Groups[2].Value}").ToList();
            var does = doing.FindIndex(part => part.Lemma.Contains("ۋاتىدۇ"));
            if (does < 0 || Conjugate(doing[does].Stem, "negative", "imperative", "2sg-polite").FirstOrDefault() is not { } order) return null;
            doing[does] = InWords(order, "stop " + stop.Groups[1].Value) with { Pos = "verb", Stem = doing[does].Stem };
            return doing;
        }
        if (Regex.Match(said, @"^(.*\btold) you not to (.+)$") is { Success: true } not)
        {
            var told = AnswersTo($"{not.Groups[1].Value} him not to {not.Groups[2].Value}").ToList();
            var (denied, whom) = (told.FindIndex(part => Regex.IsMatch(part.Lemma, "ماسلىقىنى$|مەسلىكىنى$")), told.FindIndex(part => part.Lemma == "ئۇنىڭغا"));
            if (denied < 0 || whom < 0) return null;
            told[denied] = InWords(told[denied].Lemma[..^2] + "ڭىزنى", told[denied].Meanings[0]) with { Pos = "verb", Stem = told[denied].Stem };
            told[whom] = InWords("سىزگە", "you") with { Pos = "pronoun" };
            return told;
        }
        var wear = Regex.Match(said, @"^(.*\b(?:wear|wears|wore|wearing)) ((?:my|your|his|her|our|their) (?:[a-z]+ )?glasses)\b(.*)$");
        var whose = wear.Success ? wear : Regex.Match(said, @"^(?!sing\b|please sing\b|.*\b(?:after|before|without) singing\b)(.*\b(?:sing|sings|sang|singing)) (it|(?:a|the|my|your|his|her|our|their|this|that) (?:[a-z]+ )?songs?)\b(.*)$");
        if (whose.Success)
        {
            var thing = wear.Success ? "كۆزئەينەك " : "ناخشا ";
            var wears = AnswersTo(whose.Groups[1].Value + (wear.Success ? " glasses" : "") + whose.Groups[3].Value).ToList();
            var on = wears.FindIndex(part => part.Pos == "verb" && part.Lemma.StartsWith(thing, StringComparison.Ordinal));
            var worn = AnswersTo("i saw " + whose.Groups[2].Value).Skip(1).ToList();
            if (on < 0 || worn.Count == 0) return null;
            var verb = InWords(wears[on].Lemma[thing.Length..], Once(wears[on].Meanings[0], " glasses", "")) with { Pos = "verb", Stem = wears[on].Stem[thing.Length..] };
            return [.. wears.Take(on), verb, .. worn, .. wears.Skip(on + 1)];
        }
        if (Regex.Match(said, @"^((?:when|if|because) (?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) [a-z]+) (?:fry|fries|fried|boil|boils|boiled)) (?!it\b)(.+)$") is not { Success: true } when) return null;
        var parts = AnswersTo(when.Groups[1].Value + " it").ToList();
        var at = parts.FindIndex(part => part.Lemma == "ئۇنى");
        var what = AnswersTo("i saw " + when.Groups[2].Value).Skip(1).ToList();
        return at > 0 && what.Count > 0 ? [.. parts.Take(at), .. what, .. parts.Skip(at + 1)] : null;
    }

    /// <summary>"When it rains, close the window" is one half after the other, and so is "it rained so we stayed" with its شۇڭا. "I know that he has a car" is بارلىقىنى, and "he said" so بار دەپ.</summary>
    private IReadOnlyList<Entry>? Halved(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ") || said.Split(' ').Length < 4) return null;
        static bool IsWhole(IReadOnlyList<Entry> parts) => parts.Count > 0 && !parts.Any(part => part.Pos == "verb" && part.Meanings[0].StartsWith("to ", StringComparison.Ordinal));
        static string Once(string text, string from, string to) => new Regex(from).Replace(text, to, 1);
        IReadOnlyList<Entry> Usual() => AnswersTo(Once(said, " ", "  "));
        // "When the bus was late" is as "when the bus left" is.
        if (Regex.Match(said, @"\b(when|if|after|while|since|although|even if|even though) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) ((?:is|are|am|was|were) late)\b") is { Success: true } late)
        {
            var leaves = AnswersTo(said.Replace(late.Value, $"{late.Groups[1].Value} {late.Groups[2].Value} left")).ToList();
            var at = leaves.FindIndex(part => part.Stem == "كەت" && Regex.IsMatch(part.Lemma, "^(?:.* )?ك[ەې]ت"));
            if (at >= 0)
            {
                leaves[at] = InWords(Once(leaves[at].Lemma, "ك[ەې]ت", "كېچىك"), Once(leaves[at].Meanings[0], "left", late.Groups[3].Value)) with { Pos = "verb", Stem = "كېچىك" };
                return leaves;
            }
        }
        var other = Once(Once(Once(said, @"\b(when|if|after|before|while|until|since|although|even if|even though) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (?:was|were) late\b", "$1 $2 came late"), @"\b(after|before|until|since) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (?:is|are|am|was|were) sick\b", "$1 $2 got sick"), @"\bwhile ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (was|were|is|are|am) (sick|hungry|tired|young|small|angry|happy|alone)\b", "when $1 $2 $3");
        if (other != said) return AnswersTo(other);
        if (Regex.Match(said, @"^((?:(?:do|did) (?=you know\b|you think\b|you believe\b))?(?:i|you|he|she|we|they|my [a-z]+) (?:do not |don't |did not |didn't )?(?:know|knows|knew|think|thinks|thought|say|says|said|hope|hopes|hoped|believe|believes|believed))(?: that)? ((?:i|you|he|she|we|they|(?:my|your|his|her|our|their|the) [a-z]+) (?:has|have|had|does not have|doesn't have|do not have|don't have|did not have|didn't have) .+)$") is { Success: true } has)
        {
            var (tells, what) = (AnswersTo(has.Groups[1].Value + " that he came").SkipLast(1).ToList(), AnswersTo(has.Groups[2].Value));
            if (tells.Count > 0 && what.Count > 0 && Regex.IsMatch(what[^1].Lemma, " (?:بار|يوق)(?: ئىدى)?$"))
            {
                var owns = what[^1];
                var lemma = Regex.IsMatch(has.Groups[1].Value, @"\bkn[eo]w") ? Once(Once(Once(owns.Lemma, " ئىدى$", ""), "بار$", "بارلىقىنى"), "يوق$", "يوقلۇقىنى") : owns.Lemma + " دەپ";
                return [.. tells, .. what.SkipLast(1), InWords(lemma, owns.Meanings[0]) with { Pos = owns.Pos, Stem = owns.Stem }];
            }
        }
        static IReadOnlyList<Entry> Single(IReadOnlyList<Entry> parts) => [.. parts.Where((part, i) => i == 0 || part.Pos != "interjection")];
        IReadOnlyList<Entry>? Both(string left, string right, Entry[]? how = null, bool mayTell = true)
        {
            var one = Single(AnswersTo(left));
            var two = IsWhole(one) ? Single(AnswersTo(right)) : [];
            // "Eat" and "buy bread" tell one to.
            if (mayTell && two.FirstOrDefault() is { Pos: "verb" } first && first.Meanings[0].StartsWith("to ", StringComparison.Ordinal) && Regex.IsMatch(right, @"^(?:give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b") && Conjugate(first.Stem, "imperative", "2sg-polite").FirstOrDefault() is { } order)
                two = [InWords(order, first.Meanings[0][3..]) with { Pos = "verb", Stem = first.Stem }, .. two.Skip(1).FirstOrDefault()?.Pos == "verb" ? [] : two.Skip(1)];
            return IsWhole(two) ? [.. one, .. how ?? [], .. two] : null;
        }
        if (Regex.Match(said, @"^((?:if|when|because|after|before|while|until|since|although|even if|even though) [^,]+), (?:then )?([^,]+)$") is { Success: true } comma) return Both(comma.Groups[1].Value, comma.Groups[2].Value);
        if (Regex.IsMatch(said, @"^(?:if|when|because|after|before|while|until|since|although|even if|even though) "))
        {
            var words = said.Replace(",", "").Split(' ');
            var starts = Enumerable.Range(0, words.Length).Where(i => i > 2 && Regex.IsMatch(string.Join(' ', words.Skip(i)), @"^(?:(?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)|give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b") && words[i - 1] is not ("to" or "not" or "can" or "will" or "do" or "did")).ToList();
            if (starts.Count == 0 || (!Regex.IsMatch(said, " (?:him|her|me|us|them|it) (?:give|tell|call|take|bring) ") && IsWhole(Usual()))) return null;
            return starts.Where(i => AnswersTo(string.Join(' ', words.Take(i))).Any(part => part.Pos is "verb" or "adjective" || Regex.IsMatch(part.Lemma, " (?:بار|يوق)"))).Select(i => Both(Once(string.Join(' ', words.Take(i)), " then$", ""), string.Join(' ', words.Skip(i)))).FirstOrDefault(found => found is not null);
        }
        if (Regex.Match(said, @"^(?!(?:if|when|because|after|before|while|until|since|although|even if|even though) )(.+?)(?<! that),? (?:and )?(so|then|because|but|or|and) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the) .+|(?:give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b.*)$") is { Success: true } middle && (middle.Groups[2].Value is "so" or "then" or "because" or "but" || !IsWhole(Usual())))
        {
            var join = middle.Groups[2].Value;
            var lemma = join switch { "so" => "شۇڭا", "then" => "ئاندىن", "because" => "چۈنكى", "but" => "لېكىن", "or" => "ياكى", _ => null };
            Entry[] how = lemma is null ? [] : [InWords(lemma, join) with { Pos = join == "then" ? "adverb" : "conjunction" }];
            if (middle.Groups[1].Value.Contains(' ') && Both(middle.Groups[1].Value, middle.Groups[3].Value, how, join is not ("and" or "or") || Regex.IsMatch(middle.Groups[1].Value, @"^(?!let\b)(?:please )?(?:give|tell|call|come|go|open|close|take|bring|wait|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|stay)\b")) is { } found) return found;
        }
        return Regex.Match(said, @"^(?!(?:if|when|because|after|before|while|until|since|although|even if|even though) )(.+?)(?<! that),? ((?:if|when|because|after|before|while|until|since|although|even if|even though) (?:i|you|he|she|it|we|they|my|your|his|her|our|their|the) .+)$") is { Success: true } under && under.Groups[1].Value.Contains(' ') && !IsWhole(Usual()) ? Both(under.Groups[1].Value, under.Groups[2].Value) : null;
    }

    /// <summary>More everyday sentences: "it is on the left", "he is angry with me", "he said he would come", "I drink tea in the morning", and "I would like to have a dog".</summary>
    /// <summary>What says the same in plainer words, by the table "plainer" of the grammar. " | " stands between pieces
    /// asked one by one; of one after "=" only the first answer counts; what follows "#" is the Uyghur itself.</summary>
    // "#", "=" and "|" are the table's own marks, so any in what was asked are left out.
    private static string WithoutMarks(string english) =>
        english.IndexOfAny(['#', '=', '|']) < 0 ? english : Regex.Replace(english, @"[#=|\s]+", " ");

    private static Lazy<Regex> MadeWhenNeeded(string pattern) => new(() => new Regex(pattern, RegexOptions.CultureInvariant));

    /// <summary>
    /// The longest plain text that whatever fits a pattern must contain: " managed to " for "^(.+) managed to (.+)$".
    /// Without it there is no need to make or try the pattern.
    /// </summary>
    private static string PlainTextOf(string pattern)
    {
        var depth = 0;
        string run = "", longest = "";
        void End()
        {
            if (run.Length > longest.Length) longest = run;
            run = "";
        }
        for (var i = 0; i < pattern.Length; i++)
        {
            var c = pattern[i];
            if (c == '\\') i++;
            else if (c == '[') while (pattern[i] != ']') i += pattern[i] == '\\' ? 2 : 1;
            else if (c == '(') depth++;
            else if (c == ')')
            {
                depth--;
                continue;
            }
            else if (depth > 0) continue;
            else if (c == '|') return "";
            else if (c is '?' or '*' or '{') run = run.Length > 0 ? run[..^1] : run; // may be left out
            else if (c is >= 'a' and <= 'z' or ' ' or '\'')
            {
                run += c;
                continue;
            }
            if (depth == 0 || c == '(') End();
        }
        End();
        return longest;
    }

    private readonly Regex _whetherSaid;
    private readonly string _whetherTold, _whetherTeller, _whetherEnding;
    private readonly List<(string Is, string OrNot)> _whetherBeing;
    private readonly Dictionary<string, (string Said, string Stem, string Meaning)> _whetherLone;
    private readonly string[] _whetherBefore, _whetherTenses, _whetherOwners;

    // "I do not know if he will come": whether he will come is that he will come or not, كېلىدىغان-كەلمەيدىغانلىقىنى.
    private List<Entry>? ComesOrNot(string said)
    {
        if (_whetherSaid.Match(said) is not { Success: true } asked) return null;
        var lead = asked.Groups[1].Value;
        var first = _whetherLone.TryGetValue(lead, out var lone) ? [InWords(lone.Said, lone.Meaning) with { Pos = "verb", Stem = lone.Stem }] : AnswersTo(lead);
        var told = AnswersTo(_whetherTold + asked.Groups[2].Value).Where(part => part.Lemma != _whetherTeller).ToList();
        for (var i = told.Count - 1; i >= 0 && first.Count > 0; i--)
        {
            if (OrNot(told[i]) is not { } lemma) continue;
            told[i] = InWords(lemma, Regex.Replace(told[i].Meanings[0], "^that ", "if ")) with { Pos = told[i].Pos, Stem = told[i].Stem };
            return [.. first, .. told];
        }
        return null;
    }

    // كەلگەنلىكىنى, "that he came", as "whether he came": كەلگەن-كەلمىگەنلىكىنى.
    private string? OrNot(Entry entry)
    {
        var lemma = entry.Lemma;
        foreach (var (being, both) in _whetherBeing)
            if (lemma.IndexOf(being, StringComparison.Ordinal) is var at and >= 0) return lemma[..at] + both + lemma[(at + being.Length)..];
        if (entry.Pos != "verb" || string.IsNullOrEmpty(entry.Stem)) return null;
        var verb = entry.Stem.Split(' ')[^1];
        foreach (var before in _whetherBefore)
            foreach (var tense in _whetherTenses)
                foreach (var owner in _whetherOwners)
                {
                    string[] start = before.Length > 0 ? [before] : [], rest = ["participle", tense, _whetherEnding, owner, "accusative"];
                    if (Conjugate(verb, [.. start, .. rest]).FirstOrDefault() is not { } it || !(lemma == it || lemma.EndsWith(" " + it, StringComparison.Ordinal))) continue;
                    var plain = Conjugate(verb, [.. start, "participle", tense]).FirstOrDefault();
                    var not = Conjugate(verb, [.. start, "negative", .. rest]).FirstOrDefault();
                    return plain is null || not is null ? null : $"{lemma[..^it.Length]}{plain}-{not}";
                }
        return null;
    }

    private sealed record Frame(Regex Head, string Form, string[] Tags, string End, string? Wish, string Shown, bool IsOrder);
    private sealed record Idiom(Regex Said, string Now, string Was, string Does, string Doing, Regex? Who, string? Stem, bool NoOrder)
    {
        public string In(string form) => form switch { "does" => Does, "doing" => Doing, _ => Now };
    }
    private readonly Regex _addedTo;
    private readonly List<string[]> _toldBefore;
    private readonly List<(string Who, string Whose)> _toldPeople;
    private readonly List<Frame> _frames;
    private readonly List<Idiom> _idioms;

    // "He will walk into the room" is "he walked into the room" with its verb in another tense: كىردى is كىرىدۇ.
    private List<Entry>? Retold(string english)
    {
        var said = WithoutMarks(english).Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ") || !_idioms.Any(idiom => idiom.Said.IsMatch(said))) return null;
        // "When will the plane take off", "I always keep my word": what was added is asked by itself.
        if (_addedTo.Match(said) is not { Success: true } added) return ToldAs(said, false);
        var (asks, often) = (added.Groups[1], added.Groups[2]);
        var rest = ToldAs((said[..added.Index] + (often.Success ? " " : "") + said[(added.Index + added.Length)..]).Trim(), asks.Success);
        return rest is null ? null : [.. AnswersTo(asks.Success ? asks.Value : often.Value).Take(1), .. rest];
    }

    // "Told" is that a question word asks already, so that the verb does not: "when will he come" is قاچان كېلىدۇ.
    private List<Entry>? ToldAs(string said, bool told)
    {
        foreach (var idiom in _idioms)
        {
            if (idiom.Said.Match(said) is not { Success: true } found) continue;
            foreach (var frame in _frames)
            {
                if (found.Groups[2].Value != idiom.In(frame.Form) || frame.Head.Match(found.Groups[1].Value) is not { Success: true } head) continue;
                if ((frame.IsOrder && idiom.NoOrder) || (idiom.Who is not null && (frame.IsOrder || !idiom.Who.IsMatch(head.Groups[1].Value)))) continue;
                var (who, tail) = (frame.IsOrder ? "you" : head.Groups[1].Value, found.Groups[3].Value);
                var past = $"{who} {idiom.Was} {tail}";
                // "I hit the nail" is past already.
                if (past == said) continue;
                var parts = AnswersTo(past);
                for (var i = 0; i < parts.Count; i++)
                {
                    var part = parts[i];
                    if (InTense(part.Lemma, idiom.Stem ?? (part.Pos == "verb" ? part.Stem : ""), frame, told) is not { } lemma) continue;
                    var meaning = part.Meanings[0];
                    var now = new Regex("now|does|doing").Replace(frame.Shown, form => idiom.In(form.Value), 1);
                    if (now.StartsWith("is ", StringComparison.Ordinal)) now = (who == "i" ? "am" : who is "you" or "we" or "they" ? "are" : "is") + now[2..];
                    var person = frame.IsOrder || frame.Wish is not null ? "" : Regex.Match(meaning, "^(?:I|you|he|she|it|we|they) ").Value;
                    var whole = meaning.Contains(tail.Split(' ')[^1], StringComparison.Ordinal) ? " " + tail : meaning.EndsWith(" " + tail.Split(' ')[0], StringComparison.Ordinal) ? " " + tail.Split(' ')[0] : "";
                    List<Entry> wish = frame.Wish is null ? [] : [.. AnswersTo($"{found.Groups[1].Value} come").Where(one => one.Lemma.StartsWith(frame.Wish, StringComparison.Ordinal))];
                    if (frame.Wish is not null && wish.Count == 0) return null;
                    return [.. parts.Take(i), .. wish, InWords(lemma, person + now + whole) with { Pos = "verb", Stem = part.Stem }, .. parts.Skip(i + 1)];
                }
            }
        }
        return null;
    }

    // كىردى in the tense of a frame, for whom it was said: كىرىدۇ, كىرەلەيدۇ, كىرىشى كېرەك.
    private string? InTense(string lemma, string stem, Frame frame, bool told)
    {
        var verb = stem.Split(' ')[^1];
        if (verb.Length == 0) return null;
        foreach (var before in _toldBefore)
            foreach (var (who, whose) in _toldPeople)
            {
                if (Conjugate(verb, [.. before, "past", who]).FirstOrDefault() is not { } was || !(lemma == was || lemma.EndsWith(" " + was, StringComparison.Ordinal))) continue;
                var now = Conjugate(verb, [.. before, .. frame.Tags.Where(tag => !(told && tag == "question")).Select(tag => tag == "who" ? who : tag == "whose" ? whose : tag)]).FirstOrDefault();
                return now is null ? null : lemma[..^was.Length] + now + frame.End;
            }
        return null;
    }

    private IReadOnlyList<Entry>? Smoothed(string english)
    {
        var said = WithoutMarks(english).Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        if (ComesOrNot(said) is { } isOrNot) return isOrNot;
        foreach (var (always, pattern, asSaid, back, drop, cut, put, stem) in _smoother)
        {
            if (!said.Contains(always, StringComparison.Ordinal)) continue;
            if (pattern.Value.Match(said) is not { Success: true } match) continue;
            var parts = match.Result(asSaid).Split(" | ").Select(piece => piece.StartsWith('#') ? [InWords(piece[1..].Split('=')[0], piece.Contains('=') ? piece.Split('=')[1] : english.Trim().TrimEnd('.', '?', '!')) with { Pos = piece.Split('=').ElementAtOrDefault(2) ?? "interjection" }] : piece.StartsWith('=') ? [.. AnswersTo(piece[1..]).Take(1)] : AnswersTo(piece.Trim())).ToList();
            // "Cut" is an ending taken off the part that has it: كەلگىنىدىن is كەلگىنى.
            bool IsCut(Entry part) => cut is not null && part.Lemma.EndsWith(cut, StringComparison.Ordinal);
            if (parts.Any(part => part.Count == 0) || (cut is not null && !parts.Any(part => part.Any(IsCut)))) continue;
            return [.. parts.SelectMany(part => part).Where(part => part.Lemma != drop).Select(part =>
            {
                var meaning = back.Aggregate(part.Meanings[0], (text, pair) => new Regex(Regex.Escape(pair.From)).Replace(text, pair.To, 1));
                var lemma = IsCut(part) ? part.Lemma[..^cut!.Length] + put : part.Lemma;
                return meaning == part.Meanings[0] && lemma == part.Lemma ? part : InWords(lemma, meaning) with { Pos = part.Pos, Stem = lemma == part.Lemma ? part.Stem : stem ?? part.Stem };
            })];
        }
        return null;
    }

    // "Page ten" and "bus number five" are the tenth page and the fifth bus.
    private readonly Regex _numberNamed;
    private readonly Dictionary<string, string> _pointed;
    private readonly Dictionary<string, string> _namedAs;
    private IReadOnlyList<Entry>? Numbered(string english)
    {
        var found = _numberNamed.Match(english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!'));
        var number = found.Success ? CountOf(found.Groups[3].Value.Replace('-', ' ')) : 0;
        var name = found.Groups[2].Value;
        return number == 0 ? null : AnswersTo($"{found.Groups[1].Value}the {Nth(number)} {_namedAs.GetValueOrDefault(name, name)}{found.Groups[4].Value}");
    }

    private IReadOnlyList<Entry>? Plainer(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        Entry Made(string lemma, string meaning, string pos, string stem) => InWords(lemma, meaning) with { Pos = pos, Stem = stem };
        // "I lie on the bed" tells no lies.
        if (Regex.Match(said, @"^(?!to )(.*\b)(lies?|lying|lay) (?:down ?)?((?:in|on|under|there|here|beside|next to|by)\b.*|(?<=down))$") is { Success: true } lying)
        {
            var (saidSo, form) = (lying.Groups[2].Value, lying.Groups[2].Value switch { "lie" => "recline", "lies" => "reclines", "lying" => "reclining", _ => "reclined" });
            return [.. AnswersTo($"{lying.Groups[1].Value}{form} {lying.Groups[3].Value}").Select(part => part.Stem == "يات" ? Made(part.Lemma, part.Meanings[0].Replace(form, saidSo), part.Pos, part.Stem) : part)];
        }
        if (Regex.Match(said, @"^(?!.* and )both (?:of )?((?:my|your|his|her|our|their) [a-z]+) ((are|were) ([a-z]+)s|.+)$") is { Success: true } both)
        {
            var isKind = both.Groups[4].Success;
            var pair = isKind ? AnswersTo($"one of {both.Groups[1].Value} {(both.Groups[3].Value == "are" ? "is" : "was")} a {both.Groups[4].Value}") : AnswersTo(Regex.Replace(said, "^both (?:of )?", "both  of "));
            return pair.Any(part => part.Lemma == "بىرى") ? [.. pair.Select(part => part.Lemma == "بىرى" ? Made("ئىككىسى", "both", "pronoun", "ئىككى") : isKind && ReferenceEquals(part, pair[^1]) ? Made(part.Lemma, both.Groups[2].Value, part.Pos, part.Stem) : part)] : isKind ? null : pair;
        }
        if (Regex.Match(said, @"^(the|my|a|an) ([a-z]+) on the (left|right)((?: (?!side\b).+)?)$") is { Success: true } which)
            return [Made(which.Groups[3].Value == "left" ? "سول تەرەپتىكى" : "ئوڭ تەرەپتىكى", "on the " + which.Groups[3].Value, "adjective", "تەرەپ"), .. AnswersTo($"{which.Groups[1].Value} {which.Groups[2].Value}{which.Groups[4].Value}").Take(which.Groups[4].Length > 0 ? 99 : 1)];
        if (Regex.Match(said, @"^(in the (?:morning|evening|afternoon)|at night),? ((?:i|you|he|she|it|we|they|(?:the|my|your|his|her|our|their) [a-z]+) .+)$") is { Success: true } when) return [.. AnswersTo(when.Groups[1].Value).Take(1), .. AnswersTo(when.Groups[2].Value)];
        if (Regex.IsMatch(said, @"\bon the (?:left|right)$")) return AnswersTo(said + " side");
        if (said.EndsWith(" to have children", StringComparison.Ordinal)) return AnswersTo(said[..^8] + "a child");
        if (Regex.Match(said, @"^(.*\bangry) (?:with|at) (me|you|him|her|us|them|(?:the|my|your|his|her|our|their) [a-z]+)$") is { Success: true } angry)
        {
            var (isAngry, whom) = (AnswersTo(angry.Groups[1].Value), AnswersTo("from " + angry.Groups[2].Value));
            return isAngry.Count > 0 && whom.Count == 1 ? [.. isAngry, Made(whom[0].Lemma, "with " + angry.Groups[2].Value, whom[0].Pos, whom[0].Stem)] : null;
        }
        if (Regex.Match(said, @"^((i|you|he|she|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) said (?:that )?(i|you|he|she|it|we|they|(?:the|my|your|his|her|our|their) [a-z]+) (?:would|will) (.+)$") is { Success: true } told)
        {
            var (teller, person, about) = (told.Groups[1].Value, told.Groups[2].Value, told.Groups[3].Value);
            var what = AnswersTo($"he knows that {about} will {told.Groups[4].Value}").Skip(1).ToList();
            var who = AnswersTo(teller + " told");
            if (!what.Any(part => Regex.IsMatch(part.Lemma, "(?:لىق|لىك)[^ ]*نى$")) || who.Count == 0) return null;
            var first = teller == about || (person == "" && (about is "he" or "she")) ? Made(Regex.Replace(what[0].Lemma, @"^(?:مېنىڭ|سىزنىڭ|ئۇنىڭ|بىزنىڭ|ئۇلارنىڭ) ", ""), what[0].Meanings[0], what[0].Pos, what[0].Stem) : what[0];
            return [.. who.SkipLast(1), Made(who[^1].Lemma, person == "" ? "said" : (person == "i" ? "I" : person) + " said", "verb", who[^1].Stem), first, .. what.Skip(1)];
        }
        if (Regex.Match(said, @"^(?!.*\b(?:early|late|at|o'clock)\b)(?:(.+) )?in the morning$") is { Success: true } time)
        {
            var morning = Made("ئەتىگەندە", "in the morning", "adverb", "ئەتىگەن");
            return time.Groups[1].Success ? [.. AnswersTo(time.Groups[1].Value), morning] : [morning, .. AnswersTo(new Regex(" ").Replace(said, "  ", 1))];
        }
        if (Regex.Match(said, @"^(.*\b(?:come|comes|came|coming)) (in the (?:evening|afternoon))$") is { Success: true } come) return [.. AnswersTo(come.Groups[1].Value), .. AnswersTo(come.Groups[2].Value).Take(1)];
        if (Regex.Match(said, @"^(i|we) (?:want|would like) to have (?:an? )?((?:big |small |new |good )?(?:dog|cat|horse|cow|sheep|car|house|garden|bicycle|bike|son|daughter|family|shop))$") is not { Success: true } own) return null;
        var isOne = own.Groups[1].Value == "i";
        var mine = AnswersTo($"{(isOne ? "my" : "our")} {own.Groups[2].Value} came");
        return mine.Count < 2 ? null : [.. mine.SkipLast(1), Made(isOne ? "بولسا دەيمەن" : "بولسا دەيمىز", (isOne ? "I" : "we") + " would like to have", "verb", "بولسا دە")];
    }

    /// <summary>Short everyday sentences: "I am still learning Uyghur", "I will be back soon", "is it cold outside", "I love you very much", "I love you more than him", "where can I find a taxi", and "close the window, it is cold".</summary>
    private IReadOnlyList<Entry>? Everyday(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        IReadOnlyList<Entry> Usual() => AnswersTo(new Regex(" ").Replace(said, "  ", 1));
        Entry Made(string lemma, string meaning, string pos, string stem) => InWords(lemma, meaning) with { Pos = pos, Stem = stem };
        static bool IsSaid(Entry part) => part.Pos != "noun" && !part.Meanings[0].StartsWith("to ", StringComparison.Ordinal);
        // The words between "me" and "love" in one answer of several words: سىزنى بەك ياخشى كۆرىمەن.
        IReadOnlyList<Entry>? Within(IReadOnlyList<Entry> parts, string words) => parts.Count == 1 && IsSaid(parts[0]) && Regex.Match(parts[0].Lemma, @"^(مەن|[^ ]+نى) (.+)$") is { Success: true } whole ? [Made($"{whole.Groups[1].Value} {words} {whole.Groups[2].Value}", Regex.Replace(said, @"\bi\b", "I"), "verb", parts[0].Stem)] : null;
        if (Regex.Match(said, @"^((?:i am|(?:you|we|they) are|(?:he|she|it) is|(?:the|my|your|his|her|our|their) [a-z]+ (?:is|are))) still ([a-z]+ing\b.*)$") is { Success: true } still)
        {
            var goesOn = AnswersTo($"{still.Groups[1].Value} {still.Groups[2].Value}");
            static bool Has(IReadOnlyList<Entry> list) => list.Any(part => Regex.IsMatch(part.Lemma, "[ىۇۈ]ۋات"));
            return Has(goesOn) && !Has(Usual()) ? [.. goesOn.TakeWhile(part => part.Pos != "verb"), Made("تېخى", "still", "adverb", "تېخى"), .. goesOn.SkipWhile(part => part.Pos != "verb")] : null;
        }
        if (Regex.Match(said, @"^(?!see you|.*\bwell\b)(.+) soon$") is { Success: true } soon)
        {
            var back = Regex.IsMatch(soon.Groups[1].Value, @"\bback$");
            var comes = back ? AnswersTo(soon.Groups[1].Value) : [.. Usual().Where(part => part.Lemma != "پات")];
            return comes.Any(part => part.Pos == "verb") && !comes.Any(part => part.Meanings[0].StartsWith("to ", StringComparison.Ordinal)) && (back || comes.Count < Usual().Count) ? [.. comes, Made("پات ئارىدا", "soon", "adverb", "پات ئارىدا")] : null;
        }
        if (Regex.Match(said, @"^((?:is|was|will) it(?: be)?|it(?: is|'s| was| will be)) ([a-z ]+) outside$") is { Success: true } outside)
        {
            var weather = AnswersTo($"{outside.Groups[1].Value} {outside.Groups[2].Value}");
            return weather.Count == 1 && weather[0].Pos == "adjective" ? [Made("سىرت", "outside", "noun", "سىرت"), weather[0]] : null;
        }
        if (Regex.Match(said, @"^(?!.*(?:n't|\bnot\b))(.*\b(?:love|like|miss)(?:s|d|ed|es)?\b.*) very much$") is { Success: true } much)
        {
            var liked = AnswersTo(much.Groups[1].Value);
            return Within(liked, "بەك") ?? (liked.Count > 1 && liked[0].Pos == "verb" && IsSaid(liked[0]) ? [.. liked, Made("بەك", "very much", "adverb", "بەك")] : null);
        }
        if (Regex.Match(said, @"^((?:i|you|he|she|we|they) (?:love|like)s? (?:me|you|him|her|us|them)) more than .+$") is { Success: true } more)
        {
            var loved = AnswersTo(more.Groups[1].Value);
            if (Usual().FirstOrDefault(part => part.Meanings[0].StartsWith("than ", StringComparison.Ordinal)) is not { } than) return null;
            return Within(loved, than.Lemma + " بەكرەك") ?? (loved.Count == 2 && IsSaid(loved[0]) ? [.. loved, than, Made("بەكرەك", "more", "adverb", "بەكرەك")] : null);
        }
        if (Regex.IsMatch(said, @"^where (?:can|could|did|do|will|should|may) .*\bfind\b")) return [.. Usual().Select(part => part.Lemma == "قەيەردە" ? Made("قەيەردىن", "where", "pronoun", "قەيەر") : part)];
        if (Regex.Match(said, @"^((?:please )?(?:be careful|be quiet|good night)|(?:please )?(?:close|open|wait|sit|stop|come|eat|drink|take|turn|put|give|bring|wake|get|go|listen|look|help)\b[^,]*), ((?:i|you|he|she|it|we|they|the|my|your|his|her|our|their)\b[^,]+|sleep well)$") is not { Success: true } after) return null;
        var order = AnswersTo(after.Groups[1].Value);
        if (order.Count == 0) return null;
        var first = order[0];
        IReadOnlyList<Entry> told = Regex.IsMatch(after.Groups[1].Value, "^(?:please )?be |^good") ? [first]
            : IsSaid(first) ? order
            : first.Pos == "verb" ? [Made(Conjugate(first.Stem, "imperative", "2sg-polite")[0], first.Meanings[0][3..].Split(", ")[0], "verb", first.Stem), .. order.Skip(1)] : [];
        var then = after.Groups[2].Value == "sleep well" ? [Made("ياخشى ئۇخلاڭ", "sleep well", "verb", "ئۇخلا")] : AnswersTo(after.Groups[2].Value);
        return told.Count > 0 && then.Count > 0 ? [.. told, .. then] : null;
    }

    /// <summary>What is weighed or joined: "I like tea more than coffee", "the older the better", "tired and hungry", "hurry up or we will be late", and also "I know which man came" and "I made him read the book".</summary>
    private IReadOnlyList<Entry>? Weighed(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ")) return null;
        IReadOnlyList<Entry> Usual() => AnswersTo(new Regex(" ").Replace(said, "  ", 1));
        Entry Made(string lemma, string meaning, string pos, string stem) => InWords(lemma, meaning) with { Pos = pos, Stem = stem };
        static bool IsTo(Entry? part) => part?.Pos == "verb" && part.Meanings[0].StartsWith("to ", StringComparison.Ordinal);
        IReadOnlyList<Entry> AsOrder(IReadOnlyList<Entry> parts) => IsTo(parts.FirstOrDefault()) ? [Made(Conjugate(parts[0].Stem, "imperative", "2sg-polite")[0], parts[0].Meanings[0][3..], "verb", parts[0].Stem), .. parts.Skip(1)] : parts;
        if (Regex.Match(said, @"^the ([a-z]+er|(?:more|less) [a-z]+) the ([a-z]+er|(?:more|less) [a-z]+)$") is { Success: true } the)
        {
            var words = new[] { the.Groups[1].Value, the.Groups[2].Value }.Select(word => AnswersTo(word).FirstOrDefault() is { } found ? Regex.Replace(found.Lemma, "ر(?:اق|ەك)$", "") : null).ToList();
            return words.Contains(null) || the.Groups[1].Value == "sooner" ? null : [Made($"قانچە {words[0]} بولسا شۇنچە {words[1]}", said, "adjective", words[1]!)];
        }
        if (Regex.IsMatch(said, @"\b(?:like|likes|love|loves)\b .+ more than "))
        {
            var liked = Usual().ToList();
            var than = liked.FindIndex(part => part.Meanings[0].StartsWith("than ", StringComparison.Ordinal));
            var likes = liked.FindIndex(part => part.Pos == "verb");
            if (than < 0 || likes < 0 || !liked.Any(part => part.Lemma == "تېخىمۇ") || than == likes + 1 || liked.ElementAtOrDefault(likes + 1) is not { Pos: "noun" } thing) return null;
            return [.. liked.Take(likes + 1), thing.Lemma == thing.Stem ? Made(thing.Lemma + "نى", thing.Meanings[0], "noun", thing.Stem) with { Meanings = thing.Meanings } : thing, liked[than], Made("بەكرەك", "more", "adverb", "بەكرەك")];
        }
        if (Regex.IsMatch(said, @"^(?:please )?[a-z]+ some [a-z]+$")) return IsTo(Usual().FirstOrDefault()) ? AsOrder(Usual()) : null;
        if (Regex.Match(said, @"^(?:please )?(?:do|finish) your (home)?work$") is { Success: true } work) return [work.Groups[1].Success ? Made("ئىشلەڭ", "do", "verb", "ئىشلە") : Made("قىلىڭ", "do", "verb", "قىل"), .. AnswersTo(new Regex(@"\b(?:do|finish)\b").Replace(said, "see", 1)).TakeLast(1)];
        if (Regex.Match(said, @"^(i|you|he|she|we|they) (?:(?:have|has) )?(?:ran|run) out of ([a-z]+)$") is { Success: true } ranOut)
        {
            var my = ranOut.Groups[1].Value switch { "i" => "my", "you" => "your", "he" => "his", "she" => "her", "we" => "our", _ => "their" };
            var whose = AnswersTo($"{my} {ranOut.Groups[2].Value} came");
            return whose.Count == 2 ? [whose[0], Made("تۈگەپ قالدى", "ran out", "verb", "تۈگەپ قال")] : null;
        }
        if (Regex.Match(said, @"^((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) (?:is|are|am|was|were) )([a-z]+) and ([a-z]+)$") is { Success: true } two)
        {
            var (one, other) = (AnswersTo(two.Groups[1].Value + two.Groups[2].Value), AnswersTo(two.Groups[1].Value + two.Groups[3].Value));
            bool Are(IReadOnlyList<Entry> parts) => parts.Count > 0 && (parts[^1].Pos is "adjective" or "interjection" || parts[^1].Pos == "verb" && Regex.IsMatch(said, "ing and [a-z]+ing$") && Usual()[^1].Pos == "noun") && !IsTo(parts[^1]);
            var last = Regex.IsMatch(said, "^(?:i|you|he|she|it|we|they) ") ? 0 : 1;
            return Are(one) && Are(other) && one.Count > last && other.Count > last ? [.. one.Take(last + 1), Made("ۋە", "and", "conjunction", "ۋە"), other[last]] : null;
        }
        if (Regex.Match(said, @"^(.*\b(?:know|knows|knew|remember|forgot|tell me|told me|asked me|ask him)) which ([a-z]+) ((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )?((?:[a-z]+ )*[a-z]+)(?<! in| at| to| from| on)$") is { Success: true } which)
        {
            var (knows, noun, who, does_) = (which.Groups[1].Value, which.Groups[2].Value, which.Groups[3], which.Groups[4].Value);
            var known = AnswersTo(who.Success ? $"{knows} what {who.Value}{does_}" : $"{knows} that the {noun} {does_}").ToList();
            var asked = known.FindIndex(part => who.Success ? part.Lemma == "نېمە" : part.Pos == "noun" && part.Lemma.EndsWith("نىڭ", StringComparison.Ordinal));
            if (asked < 0 || !Regex.IsMatch(known[^1].Lemma, "(?:لىق|لىك)[^ ]*نى$") || AnswersTo(noun).FirstOrDefault() is not { Pos: "noun" } named) return null;
            var ask = Made("قايسى", "which", "pronoun", "قايسى");
            return who.Success ? [.. known.Take(asked), ask, Made(named.Lemma + "نى", noun, "noun", named.Stem), .. known.Skip(asked + 1)] : [.. known.Take(asked), ask, .. known.Skip(asked)];
        }
        if (Regex.Match(said, @"^((?:please )?(?!(?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )[a-z]+(?: [a-z]+){0,4}),? or ((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) (?:will|won't|will not) .+)$") is { Success: true } or)
        {
            var first = or.Groups[1].Value == "hurry up" ? [Made("تېز بولۇڭ", "hurry up", "interjection", "تېز بول")] : AsOrder([.. AnswersTo(or.Groups[1].Value).Take(or.Groups[1].Value.Contains(' ') ? 99 : 1)]);
            var then = AnswersTo(or.Groups[2].Value);
            return first.Count > 0 && Regex.IsMatch(first[0].Lemma, "(?:ڭ|ڭلار)$") && then.Count > 0 ? [.. first, Made("بولمىسا", "or", "conjunction", "بولمىسا"), .. then] : null;
        }
        if (Regex.Match(said, @"^((?:please )?wait) ((?:until|till) .+)$") is { Success: true } wait) return [Made("كۈتۈڭ", "wait", "verb", "كۈت"), .. AnswersTo(wait.Groups[2].Value)];
        if (Regex.Match(said, @"^((?:i|you|he|she|we|they) made) (me|him|her|us|them|(?:the|my|your|his|her|our|their) [a-z]+) ([a-z]+) ((?:the|my|your|his|her|our|their|a|an|some) .+)$") is not { Success: true } makes) return null;
        var makesDo = AnswersTo($"{makes.Groups[1].Value} {makes.Groups[2].Value} {makes.Groups[3].Value}");
        var whom = AnswersTo($"give {makes.Groups[2].Value} bread").ElementAtOrDefault(1);
        var what = AnswersTo($"he saw {makes.Groups[4].Value}").Skip(1).ToList();
        return makesDo.Count == 2 && makesDo[0].Meanings[0].Contains("made") && whom is not null && Regex.IsMatch(whom.Lemma, "[غقكگڭ][اە]$") && what.Count > 0 ? [makesDo[0], whom, .. what] : null;
    }

    /// <summary>"Where is he living" is about staying, not being alive; "which book did your brother buy" is as "which book did he buy", with who; and "who cooked it" as "he cooked it".</summary>
    private IReadOnlyList<Entry>? Questioned(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (said.Contains("  ") || !Regex.IsMatch(said, "^(?:what|where|when|why|how|who|which|whose) ")) return null;
        static bool IsSaid(Entry part) => part.Pos == "verb" && !part.Meanings[0].StartsWith("to ", StringComparison.Ordinal);
        static bool IsBroken(IReadOnlyList<Entry> parts) => !parts.Any(part => IsSaid(part) || part.Pos == "interjection") || parts.Any(part => part.Pos == "verb" && !IsSaid(part));
        static IEnumerable<Entry> Reworded(IEnumerable<Entry> parts, string from, string to) => parts.Select(part => part with { Meanings = [.. part.Meanings.Select(meaning => new Regex(from).Replace(meaning, to, 1))] });
        if (said != "what are you doing" && Regex.Match(said, @"^(what (?:is|are|was|were|am) (?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )doing( .+)?$") is { Success: true } doing)
            return [.. Reworded(AnswersTo($"{doing.Groups[1].Value}sleeping{doing.Groups[2].Value}"), "sleeping", "doing").Select(part => part.Lemma.StartsWith("ئۇخلاۋات", StringComparison.Ordinal) ? InWords("قىلى" + part.Lemma["ئۇخلا".Length..], part.Meanings[0]) with { Pos = "verb", Stem = "قىل" } : part)];
        // "Where were you" was some time ago.
        if (Regex.Match(said, @"^where (?:was|were) (?:(i|you|he|she|it|we|they)|((?:the|my|your|his|her|our|their) [a-z]+))( (?:yesterday|today|before|last [a-z]+|this [a-z]+|on [a-z]+|then))?$") is { Success: true } wasIn)
        {
            var was = wasIn.Groups[1].Value switch { "i" => "ئىدىم", "you" => "ئىدىڭىز", "we" => "ئىدۇق", _ => "ئىدى" };
            return [InWords("قەيەردە " + was, said[..^wasIn.Groups[3].Length]) with { Pos = "pronoun", Stem = "قەيەر" }, .. wasIn.Groups[2].Success ? AnswersTo(wasIn.Groups[2].Value + " came").SkipLast(1) : [], .. wasIn.Groups[3].Success ? AnswersTo("he came" + wasIn.Groups[3].Value).Skip(1) : []];
        }
        if (Regex.Match(said, @"^((?:where|when|why|how|who) (?:is|are|was|were|am) (?:i |you |he |she |it |we |they |(?:(?:the|my|your|his|her|our|their) [a-z]+) )?)living( .+)?$") is { Success: true } living) return [.. Reworded(AnswersTo($"{living.Groups[1].Value}staying{living.Groups[2].Value}"), "staying", "living")];
        if (Regex.IsMatch(said, @"^how (?=(?:are|is|were|was) (?:you|he|she|we|they|(?:(?:the|my|your|his|her|our|their) [a-z]+)) (?!doing$)[a-z]+ing\b)")) return [InWords("قانداق", "how") with { Pos = "determiner" }, .. AnswersTo("why " + said[4..]).Skip(1)];
        IReadOnlyList<Entry> Usual() => AnswersTo(new Regex(" ").Replace(said, "  ", 1));
        if (Regex.Match(said, @"^((?:what|where|when|why|how|who|which|whose) (?:[a-z]+ ){0,3}?(?:(?:do|does|did|will|can) |(?:is|are|was|were) (?=[a-z]+ [a-z]+ [a-z]+ing\b)))((?:(?:the|my|your|his|her|our|their) [a-z]+)) (.+)$") is { Success: true } sub && IsBroken(Usual()))
        {
            var parts = AnswersTo($"{Regex.Replace(Regex.Replace(Regex.Replace(sub.Groups[1].Value, @"\bdo $", "does "), @"\bare $", "is "), @"\bwere $", "was ")}he {sub.Groups[3].Value}").ToList();
            var at = parts.FindIndex(IsSaid);
            var subject = AnswersTo(sub.Groups[2].Value + " came").SkipLast(1).ToList();
            return at < 1 || subject.Count == 0 ? null : Regex.IsMatch(said, "^(?:which|whose) ") ? [.. subject, .. parts] : [.. parts.Take(at), .. subject, .. parts.Skip(at)];
        }
        // What "which book" was read is قايسى كىتابنى, and where one lives قايسى شەھەردە.
        if (Regex.IsMatch(said, @"^(?:which|whose) (?!.*\b(?:take|taking|catch|ride)\b)[a-z]+ (?:[a-z]+ )?(?:do|does|did|are|is|was|were|will|can|should|have|has) (?:i|you|he|she|we|they)\b"))
        {
            var inIt = Regex.Match(said, "^(which [a-z]+ .+ (?:live|living|work|working|stay|staying|sleep|sleeping|study|studying|born)) (?:in|at)$");
            var asks = (inIt.Success ? AnswersTo(new Regex(" ").Replace(inIt.Groups[1].Value, "  ", 1)) : Usual()).ToList();
            var place = asks.FirstOrDefault()?.Meanings[0] == "which one" ? 0 : 1;
            var last = asks.FindLastIndex(IsSaid);
            if (last != place + 1) return null;
            var thing = asks[place];
            if (!(place == 0 ? thing.Lemma == "قايسىسى" : thing.Pos == "noun" && (said.StartsWith("whose", StringComparison.Ordinal) ? thing.Lemma.EndsWith('ى') : thing.Lemma == thing.Stem))
                || asks.Skip(last + 1).Any(part => part.Lemma.EndsWith("نى", StringComparison.Ordinal))) return null;
            var lemma = inIt.Success ? (place == 0 ? null : Decline(thing.Stem, "locative").FirstOrDefault()) : _objectVerbs.Contains(asks[last].Stem) ? thing.Lemma + "نى" : null;
            if (lemma is null) return null;
            asks[place] = InWords(lemma, thing.Meanings[0]) with { Meanings = thing.Meanings, Pos = thing.Pos, Stem = thing.Stem };
            return asks;
        }
        if (Regex.Match(said, @"^who ((?:will |can |has |did not |does not )?)([a-z]+)( .+)?$") is not { Success: true } who || said == "who left" || who.Groups[2].Value is "is" or "are" or "was" or "were" or "am" or "do" or "does" or "did" or "will" or "can" or "has" or "have" or "else" or "would" or "should" || !IsBroken(Usual())) return null;
        var does = AnswersTo($"he {who.Groups[1].Value}{who.Groups[2].Value}{who.Groups[3].Value}");
        return does.Any(IsSaid) ? [InWords("كىم", "who") with { Pos = "pronoun" }, .. Reworded(does, "^he ", "")] : null;
    }

    /// <summary>"My name is Joshua" has no Uyghur for Joshua, "how many times a day" is كۈندە قانچە قېتىم, and "a room for three nights" ئۈچ كېچىلىك ياتاق.</summary>
    private IReadOnlyList<Entry>? Visiting(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (_wholly.TryGetValue(said, out var all)) return [InWords(all, english.Trim().TrimEnd('.', '?', '!')) with { Pos = "interjection" }];
        if (Regex.Match(said, @"^my name is ([a-z]+)$") is { Success: true } name)
            return SearchPhrase(name.Groups[1].Value, name.Groups[1].Value).Any() ? null : [InWords("مېنىڭ ئىسمىم", "my name is …") with { Pos = "interjection" }];
        if (Regex.Match(said, @"^(how many times) (?:a|each|per) (day|week|month|year)( .+)?$") is { Success: true } times)
        {
            var whole = AnswersTo(times.Groups[1].Value + times.Groups[3].Value);
            if (whole.FirstOrDefault()?.Lemma != "قانچە قېتىم") return null;
            var span = times.Groups[2].Value switch { "day" => "كۈندە", "week" => "ھەپتىدە", "month" => "ئايدا", _ => "يىلدا" };
            var often = InWords(span + " قانچە قېتىم", "how many times a " + times.Groups[2].Value) with { Pos = "adverb" };
            return times.Groups[3].Success ? [often, .. whole.Skip(1)] : [often];
        }
        if (Regex.Match(said, @"^(.+ )a room for ([a-z]+|[0-9]+) (people|persons|nights?)( please)?$") is { Success: true } room && CountOf(room.Groups[2].Value) > 0 && !Regex.IsMatch(said, @"^(?:please give me )?a room for (?:one|two) nights?(?: please)?$"))
        {
            var parts = AnswersTo($"{room.Groups[1].Value}a room{room.Groups[4].Value}").ToList();
            var at = parts.FindIndex(part => Regex.IsMatch(part.Lemma, "(^| )ئۆي"));
            if (at < 0) return null;
            var kind = room.Groups[3].Value.StartsWith("night", StringComparison.Ordinal) ? "كېچىلىك" : "كىشىلىك";
            var lemma = new Regex("ئۆي").Replace(parts[at].Lemma.Replace("ئۆيىڭىز", "ياتىقىڭىز"), "ياتاق", 1);
            lemma = new Regex("يات").Replace(lemma, $"{AnswersTo(room.Groups[2].Value)[0].Lemma} {kind} يات", 1);
            parts[at] = InWords(lemma, new Regex("room").Replace(parts[at].Meanings[0], $"room for {room.Groups[2].Value} {room.Groups[3].Value}", 1)) with { Pos = parts[at].Pos, Stem = parts[at].Stem };
            return parts;
        }
        if (Regex.Match(said, @"^(.*\b)?((?:take|takes|took) (?:a|some) (?:photos?|pictures?)) of (.+)$") is { Success: true } photo)
        {
            var taken = AnswersTo(photo.Groups[1].Value + photo.Groups[2].Value);
            var seen = AnswersTo("i saw " + photo.Groups[3].Value);
            return taken.Count > 0 && seen.Count > 1 && seen[0].Pos == "verb" ? [taken[0], .. seen.Skip(1)] : null;
        }
        if (Regex.IsMatch(said, @"(?:photos?|pictures?) (?:here|there)$") && !english.Contains("  "))
            return [.. AnswersTo(Regex.Replace(said, " (here|there)$", "  $1")).Select(part => Regex.IsMatch(part.Lemma, "^(بۇ|ئۇ) يەرگە$") ? InWords(part.Lemma.Replace("گە", "دە"), part.Meanings[0]) with { Pos = "noun", Stem = part.Stem } : part)];
        return Regex.Match(said, @"^(i|you|we|they|he|she) only (speak|speaks|know|knows|understand|understands|eat|eats|drink|drinks|have|has|want|wants|need|needs) (a little|a few .+)$") is { Success: true } only ? AnswersTo($"{only.Groups[1].Value} {only.Groups[2].Value} only {only.Groups[3].Value}") : null;
    }

    /// <summary>"Two cups of tea please" is asking to be given them, "a table for two" ئىككى كىشىلىك, and "it fits me" ماڭا ماس كېلىدۇ.</summary>
    private IReadOnlyList<Entry>? Ordered(string english)
    {
        var said = Regex.Replace(Regex.Replace(english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!'), ", please$", " please"), "^(i|we)['’]ll ", "$1 will ");
        if (Regex.Match(said, @"^(.*\b)?a table for ([a-z]+|[0-9]+)(?: people)?( please)?$") is { Success: true } table)
        {
            var parts = AnswersTo($"{table.Groups[1].Value}a table{table.Groups[3].Value}").ToList();
            var at = parts.FindIndex(part => part.Lemma.StartsWith("ئۈستەل", StringComparison.Ordinal));
            if (at < 0 || CountOf(table.Groups[2].Value) <= 0) return null;
            parts[at] = InWords($"{AnswersTo(table.Groups[2].Value)[0].Lemma} كىشىلىك {parts[at].Lemma}", "table for " + table.Groups[2].Value) with { Pos = "noun", Stem = parts[at].Stem };
            return table.Groups[1].Length > 0 || table.Groups[3].Success ? parts : [parts[0]];
        }
        if (Regex.Match(said, @"^(.+) (fits?|suits?) (me|you|him|her|us|them)$") is { Success: true } suits)
        {
            var found = AnswersTo($"{suits.Groups[1].Value} {suits.Groups[2].Value.Replace("fit", "suit")}");
            return found.Any(part => part.Lemma.StartsWith("ماس ", StringComparison.Ordinal)) ? [.. found, AnswersTo("to " + suits.Groups[3].Value)[0]] : null;
        }
        if (Regex.IsMatch(said, @"^how much is (?:it|this|that|everything) (?:altogether|in total|in all|all together)$")) return [InWords("جەمئىي قانچە پۇل", said) with { Pos = "interjection" }];
        if (Regex.IsMatch(said, "^how much are (these|those)$")) return [InWords(said.EndsWith("these", StringComparison.Ordinal) ? "بۇلار قانچە پۇل" : "ئۇلار قانچە پۇل", said) with { Pos = "interjection" }];
        var other = Regex.Replace(said, @"^((?:(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another|the|without|with) (?!(?:minute|moment|second|hour)s?\b).+)|this one|that one|this|that) please$", "please give me $1");
        other = Regex.Replace(other, @"^(?:can|could|may) (i|we) (?:please )?have ((?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another) .* of .+?)(?: please)?$", found => $"can you give {(found.Groups[1].Value == "i" ? "me" : "us")} {found.Groups[2].Value}");
        other = Regex.Replace(other, @"^(i|we) (?:will|[’']ll) have (?=(?:the|this|that|(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another) [a-z]+ of) (?!(?:baby|time|chance|money|results?|opportunity)\b))", "$1 will take ");
        other = Regex.Replace(other, @"^(is|was) ((?:this|that|the) (?:table|room|chair|bed)) free$", "$1 $2 empty");
        other = Regex.Replace(other, @"\b(too|very) big (?=for )", "$1 large ");
        other = Regex.Replace(other, @"\b(do you have|is there) (a [a-z]+er) size$", "$1 $2 one");
        return other == said ? null : AnswersTo(other);
    }

    /// <summary>"Take a taxi to the airport" is going there by taxi, "walk to school" going on foot, and "you can eat anything" ھەرقانداق نەرسىنى.</summary>
    private IReadOnlyList<Entry>? Travelled(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        static string Goes(string verb) => verb switch { "take" => "go", "takes" => "goes", "took" => "went", "taken" => "gone", "taking" => "going", "walk" => "go", "walks" => "goes", "walked" => "went", "walking" => "going", _ => verb };
        static string Gets(string verb) => verb switch { "take" => "get", "takes" => "gets", "took" => "got", "taken" => "got", "taking" => "getting", _ => verb };
        if (Regex.Match(said, @"^(.* )?(miss|missed|misses) ((?:the|a|an|my|your|his|her|our|their|this|that) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat|flight|class|lesson|meeting))$") is { Success: true } missed)
        {
            // The two blanks keep this from being asked again.
            var late = AnswersTo($"{missed.Groups[1].Value}{missed.Groups[2].Value} the  bus").FirstOrDefault();
            var thing = AnswersTo("to " + missed.Groups[3].Value).FirstOrDefault();
            return late is { Pos: "verb" } && thing is not null ? [late with { Meanings = [.. late.Meanings.Select(meaning => Regex.Replace(meaning, " the +bus", ""))] }, thing] : null;
        }
        if (Regex.IsMatch(said, @"^(?!anything$)(?!(?:do|does|did|is|are|was|were|am|can|could|will|would|have|has|had|if) )(?!.*\b(?:not|never|without|if|hardly|nor|than|nobody|no|there)\b)(?!.*['’]t\b)((?:.* )?)(?<!\b(?:have|has|had) )anything(?! (?:else|but|like|to|about))\b"))
        {
            var parts = AnswersTo(Regex.Replace(new Regex("anything").Replace(said, "everything", 1), @"\bask (me|him|her|us|them) (?=everything\b)", "ask from $1 ")).ToList();
            var at = parts.FindIndex(part => Regex.IsMatch(part.Meanings[0], @"\b(everything|all)\b") && part.Lemma.StartsWith("ھەم", StringComparison.Ordinal));
            if (at < 0) return null;
            parts[at] = InWords(parts[at].Lemma.EndsWith("نى", StringComparison.Ordinal) ? "ھەرقانداق نەرسىنى" : "ھەرقانداق نەرسە", "anything") with { Pos = "noun" };
            return parts;
        }
        if (Regex.IsMatch(said, @"^which (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat) (.* )?(?:take|get on)$"))
        {
            var parts = AnswersTo(Regex.Replace(said, "(take|get on)$", "get  on")).ToList();
            var at = parts.FindIndex(part => part.Pos == "noun");
            if (at >= 0 && Decline(parts[at].Stem, "dative").FirstOrDefault() is { } dative)
            {
                var updated = InWords(dative, parts[at].Meanings.FirstOrDefault() ?? "");
                parts[at] = parts[at] with { Lemma = updated.Lemma, Latin = updated.Latin, Ipa = updated.Ipa };
            }
            return parts;
        }
        var other = Regex.Replace(said, @"\b(take|takes|took|taken|taking) (?:the |an? )(taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat) (home|there|to (?:(?:the|a|an|my|your|his|her|our|their|this|that) )?[a-z]+)\b", found => $"{Goes(found.Groups[1].Value)} {found.Groups[3].Value} by {found.Groups[2].Value}");
        other = Regex.Replace(other, @"\b(take|takes|took|taken|taking) (?!the bus\b)((?:the|an?|this|that|the next|the last|the first) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat))\b", found => $"{Gets(found.Groups[1].Value)} on {found.Groups[2].Value}");
        other = Regex.Replace(other, @"\b((?:get|gets|got|getting) off) (?=(?:the|a|an|my|your|his|her|our|their|this|that) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat)\b)", "$1 from ");
        other = Regex.Replace(other, @"\b(get|got|getting) off at (the next|this|that|the last) stop\b", "$1 off at $2 station");
        other = Regex.Replace(other, @"\b(?<!\b(?:the|a) )(walk|walks|walked|walking) (home|there|to (?:(?:the|a|an|my|your|his|her|our|their|this|that|these|those|every|another|some|both) )?(?:(?:[a-z]+(?:'s)? ){0,3}?[a-z]+(?= (?:with|yesterday|today|tomorrow|every|in|on|at|from|and|because|when|alone|together|again)\b|$)|[a-z]+))\b", found => $"{Goes(found.Groups[1].Value)} {found.Groups[2].Value} on foot");
        return other == said ? null : AnswersTo(Regex.IsMatch(said, "^(take|walk) ") && other.StartsWith("go ", StringComparison.Ordinal) ? "please " + other : other);
    }

    /// <summary>"Take me home" is ئاپىرىڭ, "ask him his name" ئۇنىڭدىن سوراڭ, "pay me" ماڭا تۆلەڭ and "tell her I am here" بۇ يەردە ئىكەنلىكىمنى ئېيتىڭ.</summary>
    private IReadOnlyList<Entry>? Handed(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (Regex.Match(said, @"^(.*\b)?(tell|tells|told|telling) (me|you|him|her|us|them) the truth$") is { Success: true } truth)
        {
            var found = AnswersTo($"{(said.StartsWith("tell", StringComparison.Ordinal) ? "please " : truth.Groups[1].Value)}{truth.Groups[2].Value} the truth").FirstOrDefault();
            var who = AnswersTo("to " + truth.Groups[3].Value).FirstOrDefault();
            return found is not null && who is not null && found.Lemma.StartsWith("راست", StringComparison.Ordinal) ? [found, who] : null;
        }
        if (Regex.Match(said, @"^((?:.* )?(?:tell|told) (?:me|you|him|her|us|them)) (?:that )?((?:i|you|he|she|we|they|it|the [a-z]+|my [a-z]+) (?:am|is|are) .+)$") is { Success: true } tell)
        {
            var first = AnswersTo(tell.Groups[1].Value);
            var then = AnswersTo("he knows that " + tell.Groups[2].Value);
            return first.Count == 2 && first[0].Pos == "verb" && then.Count == 2 && then[1].Lemma.Contains(" ئىكەنلىكى") ? [.. first, then[1]] : null;
        }
        var take = Regex.Match(said, @"\b(take|takes|took|taken|taking) ((?:me|you|him|her|it|us|them|(?:my|your|his|her|our|their|the|this|that|these|those) (?:([a-z]+) )?([a-z]+))) (home|there|to (?:(?:the|my|your|his|her|our|their|an?|this|that) )?([a-z]+))\b");
        var to = take.Groups[6].Value;
        if (take.Success && !_handedNot.Contains(take.Groups[3].Value) && !_handedNot.Contains(take.Groups[4].Value) && !_handedNot.Contains(to) && (to is "" or "me" or "you" or "him" or "her" or "us" or "them" || SearchPhrase(to, to).FirstOrDefault()?.Pos is "noun" or "name"))
        {
            var verb = take.Groups[1].Value;
            var carry = verb switch { "take" => "carry", "takes" => "carries", "taking" => "carrying", _ => "carried" };
            var rest = Regex.Replace(said[(take.Index + verb.Length)..], @"^(.*?) there\b", "$1 to there");
            return [.. AnswersTo(said[..take.Index] + carry + rest).Select(part => part with { Meanings = [.. part.Meanings.Select(meaning => meaning.Replace(carry, verb).Replace("carry", "take"))] })];
        }
        var other = Regex.Replace(said, @"\b(take|bring) ((?:him|her|it|them|(?:my|your|his|her|our|their|the|this|that|these|those) [a-z]+)) with you$", "$1 $2 together");
        other = Regex.Replace(other, @"\b(ask|asks|asked|asking) (me|you|him|her|us|them) (?=(?:an?|some|the|my|your|his|her|our|their|this|that|two|three) )", "$1 from $2 ");
        other = Regex.Replace(other, @"\b(send|sends|sent|sending) (me|you|him|her|us|them) (?!(?:home|to|back|away|out|there|here|for|off|by|in|on|from|with|and|today|tomorrow|yesterday)\b)", "$1 to $2 ");
        other = Regex.Replace(other, @"\b(pay|pays|paid|paying) (me|you|him|her|us|them)\b(?! (?:back|off|a visit|attention))", "$1 to $2");
        return other == said ? null : AnswersTo(other);
    }

    /// <summary>"He has my book" is كىتابىم ئۇنىڭدا بار, "I have had a dog for ten years" ئون يىلدىن بېرى ئىتىم بار and "what do you have" نېمىڭىز بار.</summary>
    private IReadOnlyList<Entry>? Holding(string english)
    {
        var said = Regex.Replace(Regex.Replace(english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!'), @"n['’]t\b", " not"), @"['’]ve\b", " have");
        static string Has(string who) => who is "he" or "she" ? "has" : "have";
        var ongoing = Regex.Match(said, @"^(i|you|he|she|we|they) (?:have|has) had (.+?) (?:since (.+)|for (an?|[a-z]+|[0-9]+) ((?:minute|hour|day|week|month|year)s?))$");
        if (ongoing.Success && (ongoing.Groups[3].Success || ongoing.Groups[4].Length < 3 || CountOf(ongoing.Groups[4].Value) > 0))
        {
            var many = ongoing.Groups[4].Value;
            var since = ongoing.Groups[3].Success ? ongoing.Groups[3].Value : $"{(many is "a" or "an" ? "one" : many)} {ongoing.Groups[5].Value}";
            return AnswersTo($"{ongoing.Groups[1].Value} {Has(ongoing.Groups[1].Value)} {ongoing.Groups[2].Value} since {since}");
        }
        if (Regex.Match(said, "^how long (?:have|has) (i|you|he|she|we|they) had (.+)$") is { Success: true } asked)
        {
            var had = AnswersTo($"{asked.Groups[1].Value} {Has(asked.Groups[1].Value)} {asked.Groups[2].Value}");
            if (had.Count == 0) return null;
            return [InWords("قاچاندىن بېرى", "how long, since when") with { Pos = "adverb" }, .. Regex.IsMatch(asked.Groups[2].Value, "^(an?|two|three) ") ? had.Take(1) : had];
        }
        if (Regex.Match(said, "^what (do|does|did) (i|you|he|she|we|they) have(?: ((?:in|on) .+))?$") is { Success: true } what)
        {
            var there = what.Groups[3].Success ? AnswersTo(what.Groups[3].Value).FirstOrDefault() : null;
            var held = InWords((there is null ? _heldWhat[what.Groups[2].Value] : "نېمە") + " بار" + (what.Groups[1].Value == "did" ? " ئىدى" : ""), $"what {what.Groups[1].Value} {(what.Groups[2].Value == "i" ? "I" : what.Groups[2].Value)} have") with { Pos = "pronoun" };
            return there is null ? [held] : [held, there];
        }
        var whole = Regex.Match(said, "^(?:(do|does|did) )?(i|you|he|she|we|they|who) (?:(do|does|did) not )?(have|has|had) (it|them|(this|that|these|those|my|your|his|her|our|their|the) ([a-z]+ )?([a-z]+))( since .+| now)?$");
        if (!whole.Success) return null;
        var (asks, who, denies, verb) = (whole.Groups[1].Value, whole.Groups[2].Value, whole.Groups[3].Value, whole.Groups[4].Value);
        var (described, noun) = (whole.Groups[7].Value.Trim(), whole.Groups[8].Value);
        if (_heldNot.Contains(described) || _heldNot.Contains(noun) || (asks != "" && denies != "") || (described != "" && SearchPhrase(described, described).FirstOrDefault()?.Pos != "adjective")) return null;
        IReadOnlyList<Entry> found = noun == "" ? [] : AnswersTo(whole.Groups[5].Value);
        var things = found.FirstOrDefault()?.Pos is "determiner" or "adjective" ? found : [.. found.Take(1)];
        if (noun != "" && things.LastOrDefault()?.Pos != "noun") return null;
        var isPast = asks == "did" || denies == "did" || verb == "had";
        var ending = denies != "" ? "يوق" : asks == "" ? "بار" : isPast ? "بارمىدى" : "بارمۇ";
        var time = whole.Groups[9].Success ? AnswersTo(whole.Groups[9].Value.Trim()).FirstOrDefault() : null;
        var holds = InWords($"{_heldWith[who]} {ending}{(isPast && asks == "" ? " ئىدى" : "")}", $"{(asks == "" ? "" : asks + " ")}{(who == "i" ? "I" : who)} {(denies == "" ? "" : denies + " not ")}{verb}") with { Pos = "pronoun" };
        return time is null ? [holds, .. things] : [holds, .. things, time];
    }

    /// <summary>"In an hour", "an hour ago" and "after a few days" as the whole of what is asked.</summary>
    private IReadOnlyList<Entry>? ShortTime(string english)
    {
        var said = english.Trim().ToLowerInvariant().TrimEnd('.', '?', '!');
        if (Regex.Match(said, "^(in|after|within|for) (an?|one|half an|a few) ((?:minute|hour|day|week|month|year)s?)$") is { Success: true } asked)
        {
            var (when, many, span) = (asked.Groups[1].Value, asked.Groups[2].Value, asked.Groups[3].Value);
            if (many == "a few")
            {
                if (SearchPhrase(span, span).FirstOrDefault() is not { } thing) return null;
                List<Entry?> parts = [InWords("بىر نەچچە", "a few"), thing with { Meanings = [span] }];
                InTime(parts, said);
                return parts.Count == 1 ? [parts[0]!] : null;
            }
            if (when != "for" && many != "half an") return AnswersTo($"{(when == "within" ? when : "after")} 1 {span}");
            if (when == "in") return AnswersTo("after half an " + span);
        }
        if (said == "since last year") return [InWords("بۇلتۇردىن بېرى", said) with { Pos = "adverb", Stem = "بۇلتۇر" }];
        return Regex.Match(said, "^an? (minute|hour|day|week|month|year) (ago|later)$") is { Success: true } past ? AnswersTo($"1 {past.Groups[1].Value} {past.Groups[2].Value}") : null;
    }

    // How many questions wait for the one being answered. Ordinary sentences need four; past
    // eight, two rewritings are undoing each other, so the words are then taken as they stand.
    // So they are at once when the same question comes round again.
    [ThreadStatic] private static HashSet<string>? _waiting;

    private IReadOnlyList<Entry>? Rewritten(string english)
    {
        var waiting = _waiting ??= [];
        var question = english.ToLowerInvariant().TrimEnd('.', '?', '!', ' ');
        if (waiting.Count > 8 || !waiting.Add(question)) return null;
        try
        {
            return Retold(english) ?? Smoothed(english) ?? Numbered(english) ?? Everyday(english) ?? Plainer(english) ?? Weighed(english) ?? Questioned(english) ?? Halved(english) ?? ShortTime(english) ?? Unwell(english) ?? Holding(english) ?? Handed(english) ?? Travelled(english) ?? Ordered(english) ?? Visiting(english) ?? AboutWhom(english) ?? HelpedTo(english) ?? AllowedTo(english) ?? ThusSaid(english) ?? KeptObject(english) ?? CountedOnes(english) ?? SaidOtherwise(english) ?? FeelsSo(english);
        }
        finally
        {
            waiting.Remove(question);
        }
    }

    private IReadOnlyList<Entry> AnswersTo(string english)
    {
        if (Rewritten(english) is { } early) return early;
        var wanted = Bare(english);
        var isUndone = IsUndoing(wanted.Split(' ')) || Regex.IsMatch(wanted, "^it is [a-z]+er$");
        // "Without leaving" is no "without leave", and "it is later" no "it is late".
        // "Find it" is about finding, though "stop it" has a phrase, and "the man's name" is no name.
        var said = wanted.Split(' ');
        var isOrder = said.Length == 2 && IsActedOn(said, 0) == "told" && !IsExact(wanted);
        var isOwned = said.Length > 1 && said[^2] == "s" && Regex.IsMatch(english, "^ *the ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        // "The clean house" is a house, though "to clean house" is to do so.
        var hasArticle = Regex.IsMatch(english, "^ *(an?|the) ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        var isSaidSo = (hasArticle && IsSoAt(said, 0)) || (said.Length == 2 && IsTooSo(said, 0));
        List<Entry> found = wanted.Length == 0 || isOrder ? [] : [.. SearchPhrase(english, wanted).Where(entry => (!isUndone || entry.Meanings.Contains(wanted)) && !(isOwned && entry.Pos == "name") && !(isSaidSo && entry.Pos == "verb"))];
        var each = wanted.Split(' ').Distinct().Where(word => !_smallWords.Contains(word)).ToList();
        var parted = AgedOf(RightOf(Plainly(wanted.Split(' '), hasArticle)));
        if (wanted.Length > 0 && !Regex.IsMatch(english, "^ *to ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)
            && Compared(parted, 0) is { } more && more.Size == parted.Length) return [more.Entry, .. found];
        // "To the city" and "to me" have lost their "to", as "to go" does.
        if (Regex.IsMatch(english, "^ *to ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant) && (found.FirstOrDefault()?.Pos == "name" || _beforeThing.Contains(parted[0]) || _pointers.Contains(parted[0]) || _splitIt.Contains(parted[0]) || (parted.Length > 1 && CountOf(parted[0]) > 1))) parted = ["to", .. parted];
        // "Mine" is مېنىڭكى before كان, but "the mine" is a thing.
        if (parted.Length == 1 && wanted != "his" && _mineWords.TryGetValue(wanted, out var mine) && !Regex.IsMatch(english, "^ *(an?|the|to) ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))
            return [InWords(mine + _mineEnding, wanted) with { Pos = "pronoun" }, .. found.Where(entry => entry.Lemma != mine + _mineEnding)];
        // "Disagree" is قوشۇلماسلىق, not to agree.
        if (parted.Length == 1 && _opposites.TryGetValue(parted[0], out var agree) && SearchPhrase("to " + agree, agree)[0] is var plain)
            return [InWords(Conjugate(plain.Stem, "negative", "verbal-noun")[0], "to " + parted[0]) with { Pos = "verb", Stem = plain.Stem }, .. found];
        // "One of them" is ئۇلارنىڭ بىرى before the pronouns that also mean it.
        if (PartAt(parted, 0)?.Size == parted.Length - 1 && Ended(parted, 0) is { } part && part.Size == parted.Length)
            return [.. part.Entries.OfType<Entry>(), .. found.Where(entry => entry.Lemma != part.Entries[0]!.Lemma)];
        // "At home" is ئۆيدە before the entries that only mention it.
        if (parted.Length == 1 || (IsExact(wanted) && parted[0] != "to" && found.Count > 0)) return found;
        if ((HasThing(parted, 0) ?? IsThing(parted, 0)) is { } has && has.Size == parted.Length) return [has.Entry, .. found];
        if (Ended(parted, 0) is { } things && things.Size == parted.Length && !things.Entries.Contains(null) && (found.Count == 0 || parted[0] == "to" || !IsKnown(wanted)))
            return [.. things.Entries.OfType<Entry>(), .. found];
        if (found.Count > 0) return found;
        if (SearchCounted(wanted) is { } counted) return [Pointed(counted, Regex.Match(english, "^ *(these|those) ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant) is { Success: true } these ? these.Groups[1].Value.ToLowerInvariant() : "")];
        // "I know her" is not only "I know".
        // "I have written it" is no "have something written".
        var isHaving = Enumerable.Range(0, parted.Length).Any(i => IsActedOn(parted, i) == "had");
        List<Entry> loosely = isUndone || isOrder || isSaidSo || (said.Length == 2 && _pointers.Contains(said[0]) && NounAt(said, 1, true) is not null) || _notWhole.Any(opening => wanted.StartsWith(opening + " ", StringComparison.Ordinal) && IsObjectOnly(parted, opening.Split(' ').Length)) ? [] : [.. SearchLoosely(wanted).Where(entry => (!isHaving || !IsHaving(entry)) && !IsVerbTheThing(wanted.Split(' '), entry))];
        if (loosely.Count > 0 || each.Count > 40)
        {
            // "She burst into tears" is one verb.
            var verb = Array.FindIndex(parted, 1, word => !_helping.Contains(word));
            return loosely.Count > 0 && loosely[0].Pos == "verb" && _persons.ContainsKey(parted[0]) && verb > 0
                && Told(loosely[0], parted, verb, parted.Length - verb, -1, false) is { } saying ? [saying.Said, .. loosely] : loosely;
        }
        var answers = new List<Entry>();
        var parts = PartsKnown(Rejoined(ToldToDo(parted, english)), Regex.Match(english, "^ *(an?|the|to) ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant).Groups[1].Value.ToLowerInvariant());
        if (parts.Count > 1 && IsWish(wanted.Split(' ')))
            return [InWords(_wishWords["word"], _wishWords["meaning"]) with { Pos = "adverb" }, .. parts.Skip(parts[0]?.Lemma == _wishWords["if"] ? 1 : 0).OfType<Entry>()
                .Select(part => part with { Meanings = [.. part.Meanings.Select(one => one.StartsWith("if ", StringComparison.Ordinal) ? one[3..] : one)] })];
        AlmostDid(parts, wanted.Split(' '));
        NeverDid(parts, wanted.Split(' '));
        KeepTyped(parts, wanted.Split(' '));
        SaidToBe(parts, wanted.Split(' '));
        ThoughtOfMe(parts, wanted.Split(' '));
        SeenDoing(parts);
        WhatFor(parts);
        Besides(parts, wanted);
        InTime(parts, wanted);
        // "Give me two of these" is بۇلارنىڭ ئىككىسىنى.
        if (parts.Count > 1 && parts.Exists(part => part?.Stem == "بەر") && parts[^1] is { } some && Regex.IsMatch(some.Lemma, "^(بۇلارنىڭ|ئۇلارنىڭ) .*ى$")) parts[^1] = InWords(some.Lemma + "نى", some.Meanings[0]) with { Pos = "pronoun", Stem = some.Stem };
        // "How long have you lived here" asks since when.
        if (parts.Count > 0 && Regex.IsMatch(wanted, "^how long (have|has) ") && parts[0]?.Lemma == "قانچە ئۇزۇن") parts[0] = InWords("قاچاندىن بېرى", "how long, since when") with { Pos = "adverb" };
        EachOther(parts, wanted.Split(' '));
        WhichFrom(parts, wanted.Split(' '));
        NotOnly(parts, wanted);
        Differing(parts, wanted);
        // "I remember seeing him" is about what I did: ئۇنى كۆرگەنلىكىمنى.
        if (Regex.IsMatch(wanted, @"^(i|he|she|we|they) (remember|remembers|remembered) ([a-z]+ing|that \1) "))
            for (var i = 0; i < parts.Count; i++)
                if (parts[i] is { Pos: "verb" } did && Regex.Match(did.Lemma, "^(مېنىڭ|ئۇنىڭ|بىزنىڭ|ئۇلارنىڭ) (.*نى)$") is { Success: true } own)
                {
                    var updated = InWords(own.Groups[2].Value, did.Meanings.FirstOrDefault() ?? "");
                    parts[i] = did with { Lemma = updated.Lemma, Latin = updated.Latin, Ipa = updated.Ipa };
                }
        WayTo(parts, wanted.Split(' '));
        InTongue(parts, wanted.Split(' '));
        // An unknown word or two is left out, but most of the sentence must be known.
        if (parts.Count(part => part is not null) * 2 <= parts.Count) return [];
        foreach (var answer in parts.OfType<Entry>())
        {
            if (!answers.Exists(a => a.Pos == answer.Pos && a.Lemma == answer.Lemma)) answers.Add(answer);
        }
        return answers;
    }

    /// <summary>Whether some entry means just this English word or phrase, in some form.</summary>
    private bool IsKnown(string phrase)
    {
        if (Regex.IsMatch(phrase, "^make_[a-z]+$")) return true;
        var (_, whole, paired) = _meaningPlaces.Value;
        return FormsOf(phrase).Exists(form => _bestAnswers.ContainsKey(form) || whole.Contains(form) || paired.Contains(form));
    }

    /// <summary>
    /// "He came and sat down" becomes "he came and he sat down", and "I have a brother and a sister" "… and I have a sister".
    /// After a noun, as in "my father came and sat down", an "=" stands for it. "Don't come and go" is "don't come and don't go".
    /// </summary>
    private void CarrySubject(List<string> all)
    {
        if (all.Count < 4 || all.IndexOf("and", 2) < 0) return;
        var isPerson = _persons.ContainsKey(all[0]);
        var isOrder = new[] { 4, 3, 2, 1 }.Where(n => n < all.Count && !_persons.ContainsKey(all[n])).Select(n => string.Join(' ', all.Take(n)))
            .Any(said => _commands.ContainsKey(said) || (all[0] == "let" && _helpers.ContainsKey(said)));
        var isAsked = !isPerson && !isOrder && _asking.ContainsKey(all[0]) && !_being.Contains(all[0]) && _persons.ContainsKey(all[1]);
        var whose = _splitWhose.Contains(all[0]) ? 1 : 0;
        var noun = isPerson || isAsked || isOrder || _smallWords.Contains(all[whose]) ? null : NounAt([.. all], whose, false);
        if (!isPerson && !isAsked && !isOrder && noun is null) return;
        string[] who = isPerson ? [all[0]] : isAsked ? [.. all.Take(all.Count > 2 && all[2] == "not" ? 3 : 2)] : isOrder ? [] : ["="];
        var start = noun is { } thing ? whose + thing.Size : who.Length;
        if (start >= all.Count) return;
        bool IsVerb(string word) => SearchPhrase("to " + word, word).FirstOrDefault()?.Pos == "verb";
        bool IsPast(string word) => _irregular.TryGetValue(word, out var plain) ? plain != word && IsVerb(plain) : word.EndsWith("ed", StringComparison.Ordinal) && FormsOf(word).Skip(1).Any(IsVerb);
        bool IsDone(string word) => WasDone(word) && SearchPhrase(word, word).FirstOrDefault()?.Pos != "adjective";
        // "It was written and sent" is "… and it was sent", but "he was old and died" "… and he died".
        var isPassive = _being.Contains(all[start]);
        // "He is a doctor and works here" is "… and he works here".
        var second = all.IndexOf("and");
        if (all[start] == "is" && second > start + 1 && second + 2 < all.Count && all.LastIndexOf("and") == second && Regex.IsMatch(all[second + 1], "[^s]s$") && !_smallWords.Contains(all[second + 1])
            && (_smallWords.Contains(all[second + 2]) || _somewhere.Contains(all[second + 2]) || all[second + 2] is "hard" or "well") && FormsOf(all[second + 1]).Skip(1).Any(IsVerb))
        {
            all.Insert(second + 1, isPerson ? all[0] : "he");
            return;
        }
        var isJoined = isPassive && start + 3 < all.Count && all[start + 2] == "and" && IsDone(all[start + 3]);
        var isOver = isJoined && !IsDone(all[start + 1]);
        if (isPassive && (!isJoined || (isOver && !(all[start] is ("was" or "were") && IsPast(all[start + 3]))))) return;
        var size = isOver ? 0 : isPassive ? 1 : _wishes.Contains(all[start]) && start + 1 < all.Count && all[start + 1] == "to" ? 2
            : new[] { 4, 3, 2, 1 }.FirstOrDefault(n => start + n < all.Count && _helpers.ContainsKey(string.Join(' ', all.Skip(start).Take(n))));
        if (size == 0 && !isOver && all[start] is ("will" or "ll" or "would" or "d")) size = 1;
        string[] opening = [.. who, .. all.Skip(start).Take(size)];
        var isHelped = size > 0 || isAsked;
        var verb = all[start];
        var owns = !isHelped && verb is ("have" or "has" or "had");
        for (var i = start + size + 1; i + 1 < all.Count; i++)
        {
            var next = all[i + 1];
            if (_joinedNot.Contains(all[i]) || (_persons.ContainsKey(next) && all[i] == "and")) return;
            if (all[i] != "and") continue;
            var isOwned = owns && HasThing([.. who, .. all.Skip(start).Take(i - start)], 0)?.Size == who.Length + i - start && HasThing([.. who, verb, .. all.Skip(i + 1)], 0) is not null;
            // "He did not eat and went to bed" did go, and "she sat down and read a book" did read.
            var isGone = !isPassive && (opening.Contains("did") || opening.Contains("didn")) && !_smallWords.Contains(next) && IsPast(next);
            var after = i + 2 < all.Count ? all[i + 2] : "";
            var isRead = !isPassive && !isHelped && IsPast(verb) && _sameInPast.Contains(next) && !IsPast(next) && (_beforeThing.Contains(after) || _objectPronouns.ContainsKey(after));
            if (!isOwned && !isGone && !isRead)
            {
                if (_smallWords.Contains(next)) return;
                // "I will eat and sleep" and "I ate and slept", but "I will eat bread and fish" and "the school bag and book".
                var last = all[i - 1];
                var goesOn = isPassive || (isHelped || !(IsPast(verb) || (_sameInPast.Contains(verb) && IsPast(next)))
                    ? (i == start + size + 1 && IsVerb(last) && IsVerb(next) && (noun is null || isHelped || (last.EndsWith('s') && next.EndsWith('s')))) || (isHelped && SearchPhrase(next, next).FirstOrDefault()?.Pos == "verb")
                    : IsPast(next));
                // "I bought bread and milk and went home"
                if (!goesOn && !isPassive && !isHelped && IsPast(verb)) continue;
                if (!goesOn) return;
            }
            string[] carried = isOwned ? [.. who, verb] : isGone ? [.. who] : isRead ? [.. who, "did"] : opening;
            all.InsertRange(i + 1, carried);
            i += carried.Length;
        }
    }

    /// <summary>"Throw it away" as "throw away it", and "turn the light off" as "turn off the light", if the dictionary has that verb.</summary>
    private string[] Rejoined(string[] words)
    {
        var all = words.ToList();
        // "Are you going to come" is "will you come", but "are you going to the city" asks where.
        for (var i = 0; i < 2 && i + 4 < all.Count; i++)
        {
            if (all[i] is not ("am" or "is" or "are") || !_persons.ContainsKey(all[i + 1]) || all[i + 2] != "going" || all[i + 3] != "to") continue;
            if (!_smallWords.Contains(all[i + 4]) && SearchPhrase("to " + all[i + 4], all[i + 4]).FirstOrDefault()?.Pos == "verb") all = [.. all[..i], "will", all[i + 1], .. all[(i + 4)..]];
            break;
        }
        CarrySubject(all);
        // "I stay home" is "I stay at home".
        var home = Enumerable.Range(1, Math.Max(all.Count - 1, 0)).FirstOrDefault(i => all[i] == "home" && _staying.Contains(all[i - 1]));
        if (home > 0) all.Insert(home, "at");
        // "This tastes good" has a verb, but "this bus" is a thing.
        if (all.Count > 1 && all[0] is "this" or "that" && all[1].EndsWith('s') && !_smallWords.Contains(all[1]) && !_being.Contains(all[1]) && all[1] is not ("has" or "does")
            && FormsOf(all[1]).Skip(1).Any(form => SearchPhrase("to " + form, form).FirstOrDefault()?.Pos == "verb") && !(all.Count > 2 && IsPastForm(all[2])))
        {
            all[0] += "=";
            all.Insert(1, "=");
        }
        // "She smiled at him" is ئۇنىڭغا.
        for (var i = 0; i + 2 < all.Count; i++) if (all[i + 1] == "at" && Regex.IsMatch(all[i], "^(smil(e|es|ed|ing)|bark(s|ed|ing)?)$")) all[i + 1] = "to";
        // "Turn right at the corner" is بۇلۇڭدىن, "pay by card" كارت بىلەن, "take this medicine" is to drink it, "where can I buy a ticket" قەيەردىن and "I have been ill for three days" ئۈچ كۈندىن بېرى.
        for (var i = 0; i + 2 < all.Count; i++)
        {
            if (all[i].StartsWith("turn", StringComparison.Ordinal) && (all[i + 1] is "left" or "right") && all[i + 2] == "at" && i + 3 < all.Count) all[i + 2] = "from";
            else if (Regex.IsMatch(all[i], "^(pay(s|ing)?|paid)$") && all[^2] == "by" && (all[^1] is "card" or "check" or "cheque")) all[^2] = "with";
            else if ((all[i] is "take" or "takes" or "took" or "taking") && (all[i + 1] is "this" or "that" or "these" or "those" || _splitWhose.Contains(all[i + 1])) && (all[i + 2] is "medicine" or "medicines" or "pill" or "pills") && !(i + 3 < all.Count && all[i + 3] == "to"))
                all[i] = all[i] switch { "take" => "drink", "takes" => "drinks", "took" => "drank", _ => "drinking" };
        }
        StillSo(all);
        // "I have lived here for two years" goes on: ئىككى يىلدىن بېرى ياشايمەن.
        var goesOn = all.Count - 3;
        if (goesOn > 2 && (all[1] is "have" or "has" or "ve") && (all[2] is "been" or "lived" or "known") && all[3] != "to" && all[goesOn] == "for" && CountOf(all[goesOn + 1]) > 0 && _spans.Contains(all[goesOn + 2]))
        {
            all[goesOn] = "since";
            if (all[2] != "been")
            {
                var plainly = all[2] == "lived" ? "live" : "know";
                all[1] = all[1] == "has" ? plainly + "s" : plainly;
                all.RemoveAt(2);
            }
            else if (!all[3].EndsWith("ing", StringComparison.Ordinal))
            {
                // "We have been friends" is "we are friends", but "I have been waiting" stays.
                all[1] = all[0] == "i" ? "am" : all[1] == "has" ? "is" : "are";
                all.RemoveAt(2);
            }
        }
        // "Better than that one" counts nothing.
        for (var i = 0; i + 2 < all.Count; i++) if (all[i] == "than" && (all[i + 1] is "this" or "that") && all[i + 2] == "one") all.RemoveAt(i + 2);
        if (string.Join(" ", all) == "where does it hurt")
        {
            all.Clear();
            all.Add("where_does_it_hurt=");
        }
        if (all.Count > 3 && all[0] == "where" && (all[1] is "can" or "could" or "do" or "did" or "does") && _persons.ContainsKey(all[2]) && all[3] == "buy" && !all.Contains("from")) all.Add("from");
        // "Uyghur is difficult" is about the language, "at seven every morning" is "every morning at seven", "he failed the exam" and "he failed the exam" ئىمتىھاندىن ئۆتمىدى.
        if (all.Count > 2 && all[0] == "uyghur" && (all[1] is "is" or "was")) all[0] = "uyghur_language=";
        for (var i = 0; i + 2 < all.Count; i++)
        {
            if (i + 3 < all.Count && all[i] == "at" && CountOf(all[i + 1]) > 0 && all[i + 2] == "every" && (_spans.Contains(all[i + 3]) || all[i + 3] is "morning" or "evening"))
            {
                (all[i], all[i + 1], all[i + 2], all[i + 3]) = ("every", all[i + 3], "at", all[i + 1]);
                continue;
            }
            if (i == 0 || !(all[i] is "fail" or "fails" or "failed") || !_persons.ContainsKey(all[i - 1]) || !(all[all[i + 1] == "the" || _splitWhose.Contains(all[i + 1]) ? i + 2 : i + 1] is "exam" or "test")) continue;
            all[i] = all[i] switch { "fail" => "do", "fails" => "does", _ => "did" };
            all.InsertRange(i + 1, ["not", "pass"]);
        }
        // "I am in a hurry" is ئالدىراۋاتىمەن, and "he is almost ready" "almost he is ready".
        for (var i = 0; i + 3 < all.Count; i++)
        {
            if (!(all[i] is "am" or "is" or "are" or "was" or "were")) continue;
            for (var j = i + 1; j < i + 3 && j + 2 < all.Count; j++)
            {
                if (all[j] != "in" || all[j + 1] != "a" || all[j + 2] != "hurry") continue;
                all.RemoveRange(j, 2);
                all[j] = "hurrying";
            }
        }
        if (all.Count == 4 && all[0] != "it" && _persons.ContainsKey(all[0]) && (all[1] is "am" or "is" or "are") && (all[2] is "almost" or "nearly") && SearchPhrase(all[3], all[3]).FirstOrDefault()?.Pos == "adjective")
        {
            all.Insert(0, all[2]);
            all.RemoveAt(3);
        }
        // "This helps me" has a verb, for it does something to me.
        if (all.Count > 2 && (all[0] is "this" or "that") && (all[2] is "me" or "him" or "her" or "us" or "them" or "you") && !_smallWords.Contains(all[1]) && !_being.Contains(all[1]) && (all[1].EndsWith('s') || IsPastForm(all[1])))
        {
            all[0] += "=";
            all.Insert(1, "=");
        }
        for (var i = 0; i + 2 < all.Count; i++)
        {
            // "A cup of tea" is بىر پىيالە چاي, and "my back hurts" is about the body.
            if ((all[i] is "a" or "an") && all[i + 2] == "of" && i + 3 < all.Count && (all[i + 1] is "cup" or "glass" or "piece" or "bottle" or "bowl" or "plate" or "slice" or "kilo" or "kilogram" or "pair" or "box" or "bag" or "handful")) all[i] = "one";
            else if (_splitWhose.Contains(all[i]) && all[i + 1] == "back" && (all[i + 2] is "hurts" or "aches" or "ached" or "hurt")) all[i + 1] = "back=";
            // "My eyes hurt" is said of now.
            if (i + 3 == all.Count && _splitWhose.Contains(all[i]) && all[i + 2] == "hurt" && (all[i + 1].EndsWith('s') || (all[i + 1] is "teeth" or "feet"))) all[i + 2] = "hurts";
        }
        for (var i = 0; i + 2 < all.Count; i++)
        {
            // "An hour ago" is بىر سائەت بۇرۇن.
            if ((all[i] is "a" or "an") && all[i + 2] == "ago" && (all[i + 1] is "second" or "minute" or "hour" or "day" or "week" or "month" or "year" or "century")) all[i] = "one";
            // "They were singing and dancing" says "were" of both.
            if (i > 0 && (all[i - 1] is "was" or "were" or "are" or "is" or "am") && all[i].EndsWith("ing", StringComparison.Ordinal) && all[i + 1] == "and" && all[i + 2].EndsWith("ing", StringComparison.Ordinal) && all[i] is not ("eating" or "reading")) all.InsertRange(i + 2, [i > 1 && (all[i - 2] is "i" or "we" or "you") ? all[i - 2] : "they", all[i - 1]]);
            // "To get there" is to go there, and "to book a room" to order it.
            if (all[i] == "to" && all[i + 1] == "get" && all[i + 2] == "there")
            {
                all[i + 1] = "go";
                all.Insert(i + 2, "to");
            }
            if (all[i] == "to" && all[i + 1] == "book" && (all[i + 2] is "a" or "an" or "the" or "two" or "this" or "my")) all[i + 1] = "book=";
        }
        // "After the guests left" is about leaving, not about a left hand.
        for (var i = 3; i < all.Count; i++)
        {
            if (all[i] != "left" || all[i - 3] is not ("before" or "after" or "until") || !_beforeThing.Contains(all[i - 2])
                || !(i + 1 == all.Count || _persons.ContainsKey(all[i + 1]) || _beforeThing.Contains(all[i + 1]))) continue;
            all[i] = "went";
            all.Insert(i + 1, "away");
        }
        // "What does he look like" asks how he seems.
        if (all.Count > 3 && (all[0] is "what" or "how") && (all[1] is "do" or "does" or "did"))
        {
            var looks = all[0] == "what" ? all.Count - 2 : all.Count - 1;
            if (looks > 2 && all[looks] == "look" && (all[0] == "how" || all[^1] == "like"))
            {
                all.RemoveRange(looks, all.Count - looks);
                all.Add("seem");
                all[0] = "how";
            }
        }
        for (var i = 1; i + 1 < all.Count; i++)
        {
            // "He is standing at the door" is تۇرۇۋاتىدۇ.
            if (all[i] == "standing" && !(i > 1 && (all[i - 2] is "who" or "that")) && (all[i - 1] is "am" or "m" or "is" or "s" or "are" or "re" or "was" or "were") && (all[i + 1] is "at" or "in" or "on" or "by" or "near" or "under" or "behind" or "next" or "there" or "here" or "outside")) all[i] = "staying";
            // "It will cost a lot" is as "it will be expensive".
            if (all[i] == "cost" && (all[i - 1] is "will" or "ll" or "would") && i + 2 < all.Count && all[i + 1] == "a" && all[i + 2] == "lot")
            {
                all.RemoveRange(i, 3);
                all.InsertRange(i, ["be", "expensive"]);
            }
        }
        if (all.Count > 1 && all[0] == "congratulations" && all[1] == "on") all[1] = "to";
        // "Which door did he come from" asks where he came from.
        if (all.Count > 4 && all[0] is "which" or "what" && all[^1] == "from" && all[2] is "do" or "does" or "did")
        {
            all.RemoveAt(0);
            all[0] = "where";
        }
        Timing(all);
        Pairing(all);
        Describing(all);
        Sensing(all);
        SimplerWords(all);
        // "He went in" is كىردى.
        for (var i = 0; i + 1 < all.Count; i++)
        {
            var entered = all[i] switch { "go" => "enter", "goes" => "enters", "went" => "entered", "going" => "entering", _ => null };
            if (entered is null || all[i + 1] != "in" || (i + 2 < all.Count && all[i + 2] != "and")) continue;
            all.RemoveAt(i + 1);
            all[i] = entered;
        }
        // "He is asleep" is ئۇخلاۋاتىدۇ.
        for (var i = 1; i < all.Count; i++) if (all[i] == "asleep" && all.Take(i).Any(word => word is "am" or "is" or "are" or "was" or "were" or "m" or "s" or "re")) all[i] = "sleeping";
        // "The day we met" is "the day that we met", "the city I was born in" "the city where I was born", "the road to the village" "the road that goes to the village" and "the man standing at the door" ئىشىكتە تۇرغان ئادەم.
        for (var i = -1; i + 2 < all.Count; i++)
        {
            if ((i >= 0 && all[i] != "the") || all.Take(i).Any(_tellers.Contains)) continue;
            var (thing, next, after) = (all[i + 1], all[i + 2], i + 3 < all.Count ? all[i + 3] : null);
            var isWho = next == "who" && (after is "is" or "was" or "are" or "were") && i + 4 < all.Count && all[i + 4] == "standing";
            var last = i + 4 < all.Count ? all.FindIndex(i + 4, word => word is "in" or "at" or "to") : -1;
            while (last > 0 && last + 1 < all.Count && !_being.Contains(all[last + 1])) last = all.FindIndex(last + 1, word => word is "in" or "at" or "to");
            if (_agedPeople.Contains(thing) && (isWho || next == "standing"))
            {
                all.RemoveRange(i + 1, isWho ? 4 : 2);
                all.InsertRange(i + 1, ["standing=", thing]);
            }
            else if (_clauseDays.Contains(thing) && next == "when" && after is not null) all[i + 2] = "that";
            else if (_clauseDays.Contains(thing) && after is not null && (_persons.ContainsKey(next) || _splitWhose.Contains(next))) all.Insert(i + 2, "that");
            else if (_clausePlaces.Contains(thing) && last > 0 && _persons.ContainsKey(next))
            {
                all.RemoveAt(last);
                all.Insert(i + 2, "where");
            }
            else if (_clauseRoads.Contains(thing) && next == "to" && i < 1 && after is not null && NounAt([.. all], after == "the" ? i + 4 : i + 3, true) is not null && SearchPhrase("to " + after, after).FirstOrDefault()?.Pos != "verb")
            {
                // "The train to Urumqi leaves" has no leaves of a tree.
                var leaves = all.IndexOf("leaves");
                if (leaves > i + 3) all[leaves] = "departs";
                all.InsertRange(i + 2, ["that", "goes"]);
            }
            else continue;
            break;
        }
        // "The food my mother cooked" is "the food that my mother cooked", and "the girl sitting there" "the girl who is sitting there".
        for (var i = -1; i + 2 < all.Count; i++)
        {
            if ((i >= 0 && all[i] != "the") || all.Take(i).Any(_tellers.Contains) || NounAt([.. all], i + 1, true) is not { } thing) continue;
            var at = i + 1 + thing.Size;
            if (at + 1 >= all.Count) continue;
            if (_agedPeople.Contains(all[at - 1]) && all[at] is not ("being" or "having") && all[at].EndsWith("ing", StringComparison.Ordinal) && DoneVerb(all[at], 1) is not null)
            {
                all.InsertRange(at, ["who", "is"]);
                break;
            }
            if (!_splitWhose.Contains(all[at]) || _spans.Contains(all[at - 1]) || NounAt([.. all], at + 1, true) is not { } owned || at + 1 + owned.Size >= all.Count) continue;
            var did = all[at + 1 + owned.Size];
            if (!IsPastForm(did) || !FormsOf(did).Any(form => SearchPhrase("to " + form, form).FirstOrDefault() is { Pos: "verb" } verb && (_objectVerbs.Contains(verb.Stem) || _givers.Contains(verb.Stem)))) continue;
            all.Insert(at, "that");
            break;
        }
        // "He died of hunger" is ئاچلىقتىن.
        for (var i = 0; i + 2 < all.Count; i++) if (all[i] is "die" or "dies" or "died" or "dying" && all[i + 1] == "of") all[i + 1] = "from";
        // "Would you like tea" is "do you want tea".
        for (var i = 0; i + 2 < all.Count; i++)
        {
            if (all[i] != "would" || !_persons.ContainsKey(all[i + 1]) || all[i + 2] != "like") continue;
            (all[i], all[i + 2]) = (all[i + 1] is "he" or "she" or "it" ? "does" : "do", "want");
            break;
        }
        // "Let my son go" is "my son, let him go".
        var lets = all.IndexOf("let");
        var from = lets > 1 && all[lets - 1] is ("t" or "not") ? lets - 2 : lets;
        if (lets >= 0 && lets + 1 < all.Count && all.Take(from).All(word => word == "please"))
        {
            var isMarked = _splitWhose.Contains(all[lets + 1]);
            var start = lets + (isMarked ? 2 : 1);
            if (start < all.Count && !_smallWords.Contains(all[start]) && NounAt([.. all], start, false) is { } thing && (isMarked || thing.IsPlural || thing.Entry.Pos == "name")
                && start + thing.Size is var next && next < all.Count && !_smallWords.Contains(all[next]) && !_splitAnywhere.Contains(all[next])
                && SearchPhrase("to " + all[next], all[next]).FirstOrDefault()?.Pos == "verb")
                all = [.. all[..from], .. all[(lets + 1)..next], .. all[from..(lets + 1)], thing.IsPlural ? "them" : "him", .. all[next..]];
        }
        for (var i = 0; i + 2 < all.Count; i++)
        {
            if (_smallWords.Contains(all[i]) && !_splitVerbs.Contains(all[i])) continue;
            int[] places = [.. _splitIt.Contains(all[i + 1]) ? [i + 2] : Array.Empty<int>(), .. _splitWhose.Contains(all[i + 1]) ? [i + 3] : Array.Empty<int>()];
            var at = places.FirstOrDefault(at => at < all.Count
                && ((_splitAnywhere.Contains(all[at]) && (at + 1 == all.Count || !_beforeThing.Contains(all[at + 1]))) || (_splitLast.Contains(all[at]) && at + 1 == all.Count)));
            if (at == 0 || !IsKnown($"{all[i]} {all[at]}")) continue;
            var word = all[at];
            all.RemoveAt(at);
            all.Insert(i + 1, word);
        }
        return [.. all];
    }

    /// <summary>"Taller" (ئېگىزرەك), "tallest" (ئەڭ ئېگىز) or "more beautiful" (گۈزەلرەك), unless an entry means just that: how many words it takes, and its entry.</summary>
    private (int Size, Entry Entry)? Compared(string[] all, int at)
    {
        var word = all[at];
        // "Lower than" compares, though "to lower" does not.
        var after = at + 1 < all.Length ? all[at + 1] : null;
        var isSaid = at > 0 && _being.Contains(all[at - 1]) && (after is null || _howItIs["then"].Contains(after));
        var isForced = !_notForced.Contains(word) && (after == "than" || (isSaid && word.EndsWith("er", StringComparison.Ordinal) && SearchPhrase(word, word).FirstOrDefault()?.Pos != "adjective"));
        var isLong = word is "more" or "most" && at + 1 < all.Length && !_smallWords.Contains(all[at + 1]);
        var changed = _comparedIrregular.GetValueOrDefault(word);
        var size = isLong ? 2 : 1;
        var asked = string.Join(' ', all[at..(at + size)]);
        if (!isLong && changed is null && (word.Length < 5 || !(word.EndsWith("er", StringComparison.Ordinal) || word.EndsWith("est", StringComparison.Ordinal)))) return null;
        var (_, whole, paired) = _meaningPlaces.Value;
        if (changed is null && !isForced && (_bestAnswers.ContainsKey(asked) || whole.Contains(asked) || paired.Contains(asked))) return null;
        var plain = (isLong ? [all[at + 1]] : changed is not null ? [changed] : FormsOf(word).Skip(1))
            .Select(form => (Form: form, Found: SearchPhrase(form, form))).Select(one => (isForced || _asQuality.Contains(one.Form)) && one.Found.FirstOrDefault()?.Pos is not ("adjective" or "adverb") ? one.Found.FirstOrDefault(entry => entry.Pos == "adjective") : one.Found.FirstOrDefault())
            .FirstOrDefault(entry => entry is not null);
        if (plain?.Pos is not ("adjective" or "adverb")) return null;
        var lemma = asked.StartsWith("most ", StringComparison.Ordinal) || Unmarked(word).EndsWith("st", StringComparison.Ordinal)
            ? $"{_most} {plain.Lemma}" : Decline(plain.Stem, "comparative").FirstOrDefault();
        return lemma is null ? null : (size, InWords(lemma, asked) with { Pos = plain.Pos, Stem = plain.Stem });
    }

    /// <summary>Whether this phrase ends in a comparison and is only known without it: "runs faster" as "run fast".</summary>
    private bool HidesCompared(string[] all, int last, string phrase)
    {
        if (Compared(all, last) is null) return false;
        var (_, whole, paired) = _meaningPlaces.Value;
        return !FormsOf(phrase).Exists(form => form.EndsWith(" " + all[last], StringComparison.Ordinal) && (_bestAnswers.ContainsKey(form) || whole.Contains(form) || paired.Contains(form)));
    }

    /// <summary>Whether an entry means just this English word or phrase, as it stands.</summary>
    private bool IsExact(string phrase)
    {
        var (_, whole, paired) = _meaningPlaces.Value;
        return _bestAnswers.ContainsKey(phrase) || whole.Contains(phrase) || paired.Contains(phrase);
    }

    /// <summary>The noun that begins at this word, of up to three words, how many it takes, and whether it is a plural. With isStrict, only words that are nouns first.</summary>
    private (Entry Entry, int Size, bool IsPlural)? NounAt(string[] all, int at, bool isStrict)
    {
        // "The end of the book" and "the middle of the city" are things, though "to end" and "middle" come first.
        var isOwned = at + 2 < all.Length && all[at + 1] == "of" && (_beforeThing.Contains(all[at + 2]) || _pointers.Contains(all[at + 2]));
        // "Friends" are more than one friend, but "parents" and "news" have entries of their own.
        bool IsMany(string asked, Entry entry) => _manyWords.Contains(asked) || (asked.EndsWith('s')
            && !entry.Meanings.Any(meaning => $" {Bare(meaning)} ".Contains($" {asked} ", StringComparison.Ordinal))
            && FormsOf(asked).Skip(1).Any(form => SearchPhrase(form, form).FirstOrDefault()?.Stem == entry.Stem));
        for (var size = Math.Min(3, all.Length - at); size > 0; size--)
        {
            var asked = string.Join(' ', all[at..(at + size)]);
            // "Something to do" is a thing, though "do" is a small word.
            if (_smallWords.Contains(all[at]) || (_smallWords.Contains(all[at + size - 1]) && !asked.EndsWith("thing to do", StringComparison.Ordinal)) || (size > 1 && !IsKnown(asked))) continue;
            var first = SearchPhrase(asked, asked).FirstOrDefault();
            if (size == 1 && first?.Pos == "adjective" && !isOwned) return null;
            // "A man's name" is said of many names, but it is no thing.
            if (size == 3 && all[at + 1] == "s" && first?.Pos == "name") continue;
            var entry = first?.Pos is "noun" or "name" || size > 1 || (isStrict && !isOwned) ? first : SearchPhrase("a " + asked, asked).FirstOrDefault();
            if (entry?.Pos is "noun" or "name") return (entry, size, IsMany(asked, entry));
        }
        return null;
    }

    /// <summary>The ending of "here" or "where", as in "he lives here", "he went there" and "where does he come from"; none in "there is".</summary>
    private string? SomewhereEnding(string[] all, int at)
    {
        if (all.Length == 1) return null;
        bool Moves(int from, int to) => all[from..to].Any(word => _going.Contains(word) || _motion.Contains(word));
        var word = all[at];
        var next = at + 1 < all.Length ? all[at + 1] : "";
        // "He is outside", but "outside the house" and "the outside" are about a thing.
        bool IsPlace(int i) => i < all.Length && _placeWords.ContainsKey(all[i]) && (i + 1 == all.Length || _times.Contains(all[i + 1]));
        if (_withEnding.GetValueOrDefault(word) == "ablative" && (_somewhere.Contains(next) || IsPlace(at + 1))) return "ablative";
        if (at > 1 && all[at - 1] == "to" && all[at - 2] == "been" && _somewhere.Contains(word)) return "dative";
        if (word == _askedPlace) return all[^1] == "from" ? "ablative" : Moves(at, all.Length) ? "dative" : "locative";
        if (at > 0 && IsPlace(at) && !(all[at - 1] is "a" or "an" or "the") && !_splitWhose.Contains(all[at - 1])) return Moves(0, at) ? "dative" : "locative";
        if (at == 0 || !_somewhere.Contains(word) || (word == "there" && ((all[..at].Contains("how") && _being.Contains(all[at - 1])) || _being.Contains(next) || next == "s" || (at == 1 && _being.Contains(all[0]))))) return null;
        return Moves(0, at) ? "dative" : "locative";
    }

    /// <summary>
    /// A thing with the endings that English says in small words: "without sugar" (شېكەرسىز), "my book" (كىتابىم),
    /// "to the city" (شەھەرگە), "in my father's house" (دادامنىڭ ئۆيىدە). How many English words it takes, and its entries.
    /// </summary>
    /// <summary>How many of something: "one of", "most of" and "three of".</summary>
    private (int Size, string Said, string Stem, bool IsMany)? PartAt(string[] all, int at)
    {
        for (var size = 3; size > 0; size--)
        {
            if (at + size >= all.Length || all[at + size] != "of") continue;
            var said = string.Join(' ', all[at..(at + size)]);
            if (_partWords.TryGetValue(said, out var word)) return (size + 1, said, word, _partMany.Contains(said));
            if (CountOf(said) is > 1 and var number) return (size + 1, said, Spell(number), false);
        }
        return null;
    }

    private readonly Dictionary<string, string> _whichOnes;
    private readonly HashSet<string> _wholeOnes, _thenWhen;

    // The words from here that describe a noun, such as "every", "another big", "a very old" and "three small red", where the noun begins, and the noun.
    private (List<Entry> Entries, int Next, (Entry Entry, int Size, bool IsPlural) Thing)? LedUpTo(string[] all, int at)
    {
        Entry? First(string word) => SearchPhrase(word, word).FirstOrDefault();
        List<Entry> entries = [];
        var next = at;
        while (next < all.Length && entries.Count < 5)
        {
            var word = all[next];
            if (word is "o" or "clock") return null;
            if (entries.Count > 0 && NounAt(all, next, true) is { } thing)
            {
                if (_times.Contains(word) || _spans.Contains(word) || _measures.Contains(word)) return null;
                // "Three houses" and "both houses" are ئۈچ ئۆي and ھەر ئىككى ئۆي.
                return (entries, next, thing with { IsPlural = thing.IsPlural && !entries.Any(entry => entry.Pos == "numeral" || entry.Meanings[0] == "both") });
            }
            var after = next + 1 < all.Length ? all[next + 1] : "";
            if (Compared(all, next) is { } more)
            {
                entries.Add(more.Entry);
                next += more.Size;
            }
            else if (_whichOnes.TryGetValue(word, out var one))
            {
                entries.Add(InWords(one, word) with { Pos = "determiner" });
                next++;
                if (word is "all" or "both" && (after == "the" || _pointers.Contains(after)))
                {
                    if (after != "the") entries.Add(First(_singular.GetValueOrDefault(after, after))!);
                    next++;
                }
            }
            else if (_degrees.Contains(word) && after != "" && First(after)?.Pos == "adjective")
            {
                entries.AddRange(IsExact($"{word} {after}") ? [First($"{word} {after}")!] : [First(word)!, First(after)!]);
                next += 2;
            }
            else
            {
                // "Five hundred" is one number.
                var size = 3;
                while (size > 0 && (next + size > all.Length || CountOf(string.Join(' ', all[next..(next + size)])) < 2)) size--;
                if (size > 0)
                {
                    var said = string.Join(' ', all[next..(next + size)]);
                    entries.Add(InWords(Spell(CountOf(said)), said));
                    next += size;
                    continue;
                }
                if (_smallWords.Contains(word) || First(word) is not { Pos: "adjective" } entry) return null;
                entries.Add(entry);
                next++;
            }
        }
        return null;
    }

    private (int Size, List<Entry?> Entries, int Over, bool IsPlain)? Ended(string[] all, int at, Relation? doneBy = null)
    {
        const string theirs = "his-her-its-their";
        var small = all[at];
        if (doneBy is null && SomewhereEnding(all, at) is { } placed)
        {
            var length = _withEnding.ContainsKey(small) ? 2 : 1;
            var word = all[at + length - 1];
            var spot = _placeWords.ContainsKey(word) ? null : SearchPhrase(word, word).FirstOrDefault();
            return (_placeWords.GetValueOrDefault(word) ?? spot?.Stem) is { } spotStem && Decline(spotStem, placed).FirstOrDefault() is { } there
                ? (length, [InWords(there, string.Join(' ', all[at..(at + length)])) with { Pos = spot?.Pos ?? "noun", Stem = spotStem }], 0, false) : null;
        }
        // "Under the table" is ئۈستەلنىڭ ئاستىدا: the small word comes after the noun.
        var over = doneBy is not null ? 1 : new[] { 4, 3, 2, 1 }.FirstOrDefault(size => at + size <= all.Length && _relations.ContainsKey(string.Join(' ', all[at..(at + size)])));
        var isCrossed = over == 1 && at > 0 && _crossingOf.Contains(small) && _crossingAfter.Contains(all[at - 1]);
        var relation = doneBy ?? (isCrossed ? _crossing : over > 0 ? _relations[string.Join(' ', all[at..(at + over)])] : null);
        var ending = relation is null ? _withEnding.GetValueOrDefault(small) : relation.Ending;
        var next = at + (over > 0 ? over : ending is null ? 0 : 1);
        var isMarked = relation is not null || ending is not null;
        // "Before he left", "after eating" and "after the war ended" are about what is done.
        var isClause = _clauses.ContainsKey(small);
        bool IsVerb(int place) => place < all.Length && !_smallWords.Contains(all[place]) && SearchPhrase("to " + all[place], all[place]).FirstOrDefault()?.Pos == "verb";
        if (isClause && next < all.Length && ((all[next].EndsWith("ing", StringComparison.Ordinal) && IsVerb(next))
            || (_persons.ContainsKey(all[next]) && next + 1 < all.Length && (_helping.Contains(all[next + 1]) || IsVerb(next + 1))))) return null;
        if (next == all.Length || (!isMarked && !_ownerTags.ContainsKey(small) && !all.Contains("s") && !all.Contains("of"))) return null;
        // "He came near the river" goes to its side: يېنىغا.
        var moves = all[..at].Any(_motion.Contains) || (at > 0 && _smallWord["places"].Contains(small) && (_smallWord["goes"].Contains(all[at - 1]) || _smallWord["comes"].Contains(all[at - 1])));
        // "Leaves fall in autumn" says when.
        if (ending == "locative" && moves && !(small == "in" && next < all.Length && _seasons.Contains(all[next]))) ending = "dative";
        string Following(string tag) => relation is null or { Word: null, Place: null } ? "" : (" " + (relation.Word ?? Decline(relation.Place!, tag, moves ? "dative" : relation.PlaceEnding!)[0])).Replace(" +", "", StringComparison.Ordinal);
        var isPlain = small is "without" or "than";
        Entry? First(string word) => SearchPhrase(word, word).FirstOrDefault();
        Entry? Made(Entry entry, IEnumerable<string?> tags, int from, int to, string after = "", string before = "")
        {
            string[] given = [.. tags.OfType<string>()];
            var lemma = given.Length == 0 ? entry.Lemma : Decline(entry.Stem, given).FirstOrDefault();
            if (lemma is null) return null;
            var meaning = string.Join(' ', all[from..to]).Replace(" s ", "'s ", StringComparison.Ordinal);
            if (meaning.EndsWith(" s", StringComparison.Ordinal)) meaning = meaning[..^2] + "'s";
            return InWords(before + lemma + after, meaning) with { Pos = small == "without" ? "adjective" : entry.Pos, Stem = entry.Stem };
        }
        // "Than yours" is سىزنىڭكىدىن.
        if (small == "than" && over == 0 && _mineWords.TryGetValue(all[next], out var ownWord) && (next + 1 == all.Length || _smallWords.Contains(all[next + 1])))
            return (next + 1 - at, [InWords(ownWord + _mineEnding + _mineEndings["ablative"], string.Join(' ', all[at..(next + 1)])) with { Pos = "pronoun", Stem = ownWord + _mineEnding }], over, false);
        if (PartAt(all, next) is { } part)
        {
            var start = next + part.Size;
            var said = start < all.Length ? all[start] : "";
            var isPointer = _pointers.Contains(said);
            var whose = isPointer && start + 1 < all.Length && !_smallWords.Contains(all[start + 1]) ? null : _partOwners.GetValueOrDefault(said);
            var built = new List<Entry?>();
            var stop = start + 1;
            var isMass = said is "it" or "this" or "that";
            if (whose is null)
            {
                var master = _ownerTags.GetValueOrDefault(said);
                if (stop >= all.Length || _smallWords.Contains(all[stop]) || (master is null && said != "the" && !isPointer)) return null;
                if (isPointer) built.Add(First(_singular.GetValueOrDefault(said) ?? said));
                var one = NounAt(all, stop, said == "her");
                var since = start - 1;
                if (one is null)
                {
                    var before = Compared(all, stop) ?? (First(all[stop]) is { Pos: "adjective" } quality ? (1, quality) : null);
                    if (before is null || (one = NounAt(all, stop + before.Value.Size, true)) is null) return null;
                    built.Add(before.Value.Entry);
                    since = stop += before.Value.Size;
                }
                isMass = !one.Value.IsPlural;
                stop += one.Value.Size;
                // "Most of the time" is a word of its own.
                if ((stop < all.Length && all[stop] is "s" or "of") || IsKnown(string.Join(' ', all[next..stop]))) return null;
                built.Add(Made(one.Value.Entry, [one.Value.IsPlural ? "plural" : null, master, "genitive"], since, stop));
            }
            // "Some of the water" is a part of it, "some of the books" are a few.
            var mass = isMass ? _partMass.GetValueOrDefault(part.Said) : null;
            var stem = mass ?? part.Stem;
            var names = stem.Split(' ');
            if (Decline(names[^1], [.. new[] { part.IsMany && mass is null ? "plural" : null, whose ?? theirs, ending }.OfType<string>()]).FirstOrDefault() is not { } last) return null;
            var by = whose is null ? null : _partWhose.GetValueOrDefault(said);
            built.Add(InWords(string.Join(' ', new[] { by }.OfType<string>().Concat(names[..^1]).Append(last)) + Following(theirs), AsSaid(all[at..(whose is null ? start - 1 : stop)])) with { Pos = "pronoun", Stem = stem });
            return (stop - at, built, stop - at, !isMarked);
        }
        bool GoesOn(int place) => place < all.Length && !_smallWords.Contains(all[place]) && NounAt(all, place, true) is not null;
        if (isMarked && (isPlain || _splitIt.Contains(all[next])) && !((_ownerTags.ContainsKey(all[next]) || _pointers.Contains(all[next])) && GoesOn(next + 1))
            && First(all[next]) is { Pos: "pronoun" } pronoun && Made(pronoun, [ending ?? (doneBy is null && _genitiveFirst.Contains(all[next]) ? "genitive" : null)], at, next + 1, Following(_whose.GetValueOrDefault(all[next]) ?? theirs)) is { } whom)
            return (next + 1 - at, [whom], over, false);
        // "For a week" is only how long.
        if (small == "for" && all.Skip(next).Take(2).Any(_spans.Contains)) return null;
        var owner = small == "without" ? null : _ownerTags.GetValueOrDefault(all[next]);
        var entries = new List<Entry?>();
        var isNamed = owner is null && !_beforeThing.Contains(all[next]) && !_pointers.Contains(all[next]);
        if (_pointers.Contains(all[next])) entries.Add(First(_singular.GetValueOrDefault(all[next], all[next])));
        if (!isNamed || all[next] == "any") next++;
        // In "in the old city" and "in North Africa" the last word has the ending.
        var leading = next < all.Length ? Compared(all, next) : null;
        var from = entries.Count > 0 ? next : at;
        var thing = leading is not null ? null : NounAt(all, next, (next > at && all[next - 1] == "her") || (ending is null && owner is null) || (relation is not null && isNamed));
        // "Without seeing" is كۆرمەي, about doing so.
        if ((isClause || (at > 0 && _gerundAfter.ContainsKey(small) && _gerundWords.Contains(all[at - 1]))) && owner is null && isNamed && IsDoingAt(all, next)) return null;
        var isDay = small == "on" && relation is null && next < all.Length && _dayNames.Contains(all[next]);
        // "In two houses" is ئىككى ئۆيدە, but "in two days" is about time.
        var isCounted = (isMarked || owner is not null) && leading is null && thing is null && all[next - 1] is not ("without" or "than" or "about") && next + 1 < all.Length && CountOf(all[next]) is > 1 and < 1000
            && !_spans.Contains(all[next + 1]) && !_measures.Contains(all[next + 1]) && !_notCounted.Contains(all[next + 1]) && First(all[next])?.Pos == "numeral";
        var led = next < all.Length && (isMarked || owner is not null) && small != "without" && !isDay && !(isCounted && NounAt(all, next + 1, true) is not null)
            && (thing is null || _whichOnes.ContainsKey(all[next])) && leading is null
            && (_whichOnes.ContainsKey(all[next]) || !(First(all[next])?.Pos == "adjective" && next + 1 < all.Length && NounAt(all, next + 1, true) is not null)) ? LedUpTo(all, next) : null;
        if (led is { } found)
        {
            entries.AddRange(found.Entries);
            from = next = found.Next;
            thing = found.Thing;
        }
        else if (next < all.Length && !_smallWords.Contains(all[next])
            && (thing is null || (isMarked && !isDay && thing.Value.Size == 1 && !(next + 1 < all.Length && (_times.Contains(all[next + 1]) || _thenWhen.Contains(all[next + 1]))) && GoesOn(next + 1))))
        {
            var itself = thing?.Entry ?? First(all[next]);
            var lead = leading ?? (thing is not null || isCounted || itself?.Pos == "adjective" ? (1, itself!) : null);
            thing = lead is null ? null : NounAt(all, next + lead.Value.Size, true);
            if (thing is null) return null;
            if (isCounted) thing = (thing.Value.Entry, thing.Value.Size, false);
            entries.Add(lead!.Value.Entry);
            next += lead.Value.Size;
            from = next;
        }
        if (thing is null) return small == "without" ? (next + 1 - at, [null], over, false) : null;
        // "To school" is a place, "to work" is a verb.
        if (small == "to" && isNamed && !isCounted && SearchPhrase("to " + all[next], all[next]).FirstOrDefault()?.Pos == "verb") return null;
        var (entry, size, isPlural) = thing.Value;
        if (isDay) return (next + 1 - at, [Made(entry, [], at, next + 1, " " + _dayAfter)], over, false);
        string?[] tags = [isPlural && small != "without" ? "plural" : null, owner];
        var end = next + size;
        if (isClause && small != "without" && end < all.Length && (_helping.Contains(all[end]) ? all[end] != "to"
            : (all[end].EndsWith("ed", StringComparison.Ordinal) || all[end].EndsWith('s') || _irregular.ContainsKey(all[end])) && IsVerb(end))) return null;
        // "Between the house and the river" is about both.
        if (small == "between" && end < all.Length && all[end] == "and") return null;
        // "The end of the book" is كىتابنىڭ ئاخىرى, but "a cup of tea" has no owner.
        if (end + 1 < all.Length && all[end] == "of" && owner is null && !_measures.Contains(all[end - 1]))
        {
            var master = _ownerTags.GetValueOrDefault(all[end + 1]);
            var isWhich = all[end - 1] != "one" && (_whichOnes.ContainsKey(all[end + 1]) || CountOf(all[end + 1]) > 1);
            var isKnownOne = isWhich || master is not null || _beforeThing.Contains(all[end + 1]) || _pointers.Contains(all[end + 1]);
            var start = end + (isKnownOne && !isWhich ? 2 : 1);
            // "Of this village" and "of the old house" say which one.
            var plain = start < all.Length ? NounAt(all, start, true) : null;
            var how = isKnownOne && all[end - 1] != "one" && (plain is null || isWhich) ? LedUpTo(all, start) : null;
            var since = how?.Next ?? start;
            if ((how is { } described ? described.Thing : isWhich ? null : plain) is { } who && (isKnownOne || who.Entry.Pos == "name")
                && !(since + who.Size < all.Length && all[since + who.Size] is "s" or "of"))
            {
                var stop = since + who.Size;
                string?[] which = [_pointed.GetValueOrDefault(all[end + 1]), .. (how?.Entries ?? []).Select(entry => entry.Lemma)];
                entries.Add(Made(who.Entry, [who.IsPlural ? "plural" : null, master, "genitive"], end, stop, "", string.Concat(which.OfType<string>().Select(word => word + " "))));
                entries.Add(Made(entry, [.. tags, theirs, ending], from, end, Following(theirs)));
                return (stop - at, entries, stop - at - 1, !isMarked);
            }
        }
        // "It is my father's" is ئاتامنىڭكى.
        if (end + 1 == all.Length && all[end] == "s" && !isMarked && at > 0 && _being.Contains(all[at - 1])) return (end + 1 - at, [.. entries, Made(thing.Value.Entry, [.. tags, "genitive"], from, end + 1, _mineEnding)], 0, false);
        var isOwner = end < all.Length && all[end] == "s";
        var its = isOwner ? NounAt(all, end + 1, true) : null;
        var toIt = isOwner && its is null ? LedUpTo(all, end + 1) : null;
        if ((toIt?.Thing ?? its) is { } own)
        {
            var begins = toIt?.Next ?? end + 1;
            var last = begins + own.Size;
            entries.Add(Made(entry, [.. tags, "genitive"], from, end + 1));
            entries.AddRange(toIt?.Entries ?? []);
            entries.Add(Made(own.Entry, [own.IsPlural ? "plural" : null, theirs, ending], begins, last, Following(theirs)));
            return (last - at, entries, over, !isMarked);
        }
        if (!isMarked && owner is null) return null;
        if (Made(entry, [.. tags, ending], from, end, Following(theirs)) is not { } made) return null;
        entries.Add(made);
        return (end - at, entries, over, !isMarked);
    }

    /// <summary>A word without the "=" that says more of it: "old=" is "old", and "=" alone is nothing.</summary>
    private static string Unmarked(string word) => word.TrimEnd('=').Replace('_', ' ');

    /// <summary>Whether the rest is only a thing or a person, as after "I know" in "I know him" and "I know the man", but not in "I know he came".</summary>
    private bool IsObjectOnly(string[] all, int at)
    {
        var left = all.Length - at;
        if (left < 1) return false;
        if (_objectPronouns.ContainsKey(all[at]) && (left == 1 || all[at] is not ("you" or "it" or "her") || SaysWhen(all, at + 1))) return true;
        if (left == 1 && (_any.ContainsKey(all[at]) || _someone.Contains(all[at]) || (all[at] != "the" && _objectPointers.Contains(all[at])))) return true;
        if (PartAt(all, at) is not null) return Ended(all, at)?.Size == left;
        var start = at + (all[at] is "a" or "an" or "the" || _pointers.Contains(all[at]) || _ownerTags.ContainsKey(all[at]) ? 1 : 0);
        // "I know the man in the shop" is about him too.
        bool IsOwned(int end) => end > at && end + 1 < all.Length && all[end] == "s" && end + 1 + (NounAt(all, end + 1, true)?.Size ?? 0) == all.Length;
        bool IsEnd(int end) => end == all.Length || IsOwned(end) || (end > at && all[end] is "in" or "on" or "at" or "near" or "behind" && Ended(all, end)?.Size == all.Length - end);
        return new[] { start, start + 1 }.Any(from => from < all.Length && IsEnd(from + (NounAt(all, from, true)?.Size ?? -from))
            && (from == start || SearchPhrase(all[start], all[start]).FirstOrDefault()?.Pos == "adjective"));
    }

    private readonly Dictionary<string, HashSet<string>> _smallWord;

    /// <summary>Whether the last small word of a verb belongs to what comes next: "he came in winter", "I went on Monday", "we waited for a long time", "I went with my sister".</summary>
    private bool BelongsToNext(string[] all, int at, int size)
    {
        if (size < 2 || at + size >= all.Length) return false;
        var (last, next, then) = (all[at + size - 1], all[at + size], at + size + 1 < all.Length ? all[at + size + 1] : "");
        if (_smallWord["in"].Contains(last)) return _seasons.Contains(next) || _dayNames.Contains(next) || _months.ContainsKey(next) || Regex.IsMatch(next, "^[12][0-9]{3}$");
        if (last == "for") return (next is "a" or "an" && (_spans.Contains(then) || (then == "long" && at + size + 2 < all.Length && all[at + size + 2] == "time"))) || (CountOf(next) > 1 && _spans.Contains(then));
        if (last == "after") return _smallWord["after"].Contains(next);
        if (size != 2) return false;
        if (last == "near") return _smallWord["comes"].Contains(all[at]);
        return last == "with" && _smallWord["goes"].Contains(all[at]) && ((_objectPronouns.ContainsKey(next) && next is not ("it" or "this" or "that") && !_agedPeople.Contains(then))
            || ((_ownerTags.ContainsKey(next) || next is "the" or "a" or "an") && (_agedPeople.Contains(then) || then is "friend" or "friends" or "family")));
    }

    /// <summary>Whether these three words do something to a thing: "opened the letter" is no "open letter".</summary>
    private bool IsVerbTheThing(string[] part, Entry found) =>
        part.Length == 3 && (part[1] is "the" or "a" or "an") && found.Pos == "noun" && !found.Meanings.Any(meaning => meaning.Contains($" {part[1]} ", StringComparison.Ordinal))
        && FormsOf(part[0]).Any(form => SearchPhrase("to " + form, form).FirstOrDefault()?.Pos == "verb");

    /// <summary>Whether this begins as "I wish I could", "I wish you were" and "if only I had" do.</summary>
    private bool IsWish(IReadOnlyList<string> words)
    {
        if (words.Count < 4 || !_wishOpens.Contains($"{words[0]} {words[1]}")) return false;
        var from = words[2] == "that" ? 3 : 2;
        var isPerson = _persons.ContainsKey(words[from]);
        return (isPerson || _beforeThing.Contains(words[from]) || _splitWhose.Contains(words[from]))
            && words.Skip(from + 1).Take(isPerson ? 1 : 3).Any(word => _wishPast.Contains(word) || IsPastForm(word));
    }

    /// <summary>"Everything he said", "the food my mother cooks" and "the best film I have ever seen" say of a thing what "that" would open.</summary>
    private void Describing(List<string> all)
    {
        static bool IsWho(string? word) => word is "i" or "you" or "he" or "she" or "we" or "they";
        string? WordAt(int at) => at >= 0 && at < all.Count ? all[at] : null;
        // A "the" that opened the whole has gone by now.
        bool IsThe(int at) => at < 0 || all[at] == "the";
        bool IsThing(string? word) => !string.IsNullOrEmpty(word) && !_smallWords.Contains(word);
        bool IsNoun(string word) => IsThing(word) && !_times.Contains(word) && (word.EndsWith('=') || SearchPhrase(word, word).FirstOrDefault()?.Pos == "noun");
        // "Someone you know" is a person that you know, and "what is it used for" asks نېمىگە.
        for (var i = 1; i + 2 < all.Count; i++)
        {
            if (!(all[i] is "someone" or "somebody") || !IsWho(all[i + 1]) || all[i - 1] is "met" or "meet") continue;
            all[i] = "the";
            all.Insert(i + 1, "person");
        }
        if (all.Count is > 4 and < 7 && all[0] == "what" && all[1] is "is" or "are" && all[^2] == "used" && all[^1] == "for")
        {
            string[] asked = [.. all.Count == 5 && all[2] is "this" or "that" or "these" or "those" ? [all[1] == "is" ? "it" : "they"] : all.Skip(2).Take(all.Count - 4), all[1], "used", "what_to="];
            all.Clear();
            all.AddRange(asked);
        }
        if (all.Count > 2 && all[0] == "all" && IsWho(all[1])) all[0] = "everything";
        for (var i = 0; i + 2 < all.Count; i++)
        {
            // "The only friend" and "the first person" that somebody met.
            var isMet = IsWho(all[i + 2]) || all[i + 2] == "that";
            if (all[i] == "only" && IsThe(i - 1) && all[i + 1] == "one" && all[i + 2] is "who" or "that") all[i + 1] = "person";
            if (all[i] == "only" && IsThe(i - 1) && all[i + 1] is not ("one" or "ones" or "people") && IsThing(all[i + 1]) && (i > 0 || isMet || all[i + 2] == "who")) all[i] = "only=";
            if ((all[i] is "first" or "last" or "only=") && all[i + 1] == "person" && (isMet || all[i + 2] == "who")) all[i + 1] = "person=";
            // "The best film I have ever seen"
            if (all[i + 2] == "ever" && (all[i + 1] is "have" or "ve" or "has" or "had") && IsWho(all[i]) && all.Take(i).Any(word => Regex.IsMatch(word, "^(best|worst|most|first|only=)$|est$"))) all.RemoveAt(i + 2);
            // "The food my mother cooks"
            if (IsThe(i - 1) && IsNoun(all[i]) && all[i + 1] is not ("a" or "an" or "the") && _beforeThing.Contains(all[i + 1]) && IsThing(WordAt(i + 2)) && WordAt(i + 3) is { } does && IsThing(does)
                && Regex.IsMatch(does, "[a-z]s$") && !_being.Contains(does) && SearchPhrase("to " + does, does).FirstOrDefault()?.Pos == "verb") all.Insert(i + 1, "that");
            var after = all[i + 1] == "that" ? i + 2 : i + 1;
            if (!IsWho(WordAt(after)) || after + 1 >= all.Count) continue;
            var next = all[after + 1];
            var isAny = (all[i] is "everything" or "something" or "anything") && WordAt(i - 1) is not ("t" or "not") && !_being.Contains(next) && next is not ("need" or "needs" or "have" or "has" or "had");
            if (isAny) all[i] += "=";
            // "I know" is no phrase in "the people I know".
            var at = next is "don" or "doesn" or "didn" ? after + 3 : after + 1;
            var isKnowing = (WordAt(at) is "know" or "knows" or "knew") && IsNoun(all[i]) && (isAny || IsThe(i - 1) || (IsThe(i - 2) && IsThing(WordAt(i - 1))));
            if (isKnowing) all[at] += "=";
            if ((isAny || isKnowing) && after == i + 1) all.Insert(i + 1, "that");
        }
    }

    /// <summary>"Try to sleep" tells somebody to: ئۇخلاشقا ئۇرۇنۇڭ. "Remember to come" is "don't forget to come", كېلىشنى ئۇنتۇماڭ.</summary>
    private string[] ToldToDo(string[] words, string english)
    {
        if (Regex.IsMatch(english, "^ *to ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)) return words;
        var at = words[0] == "please" ? 1 : 0;
        if (words.Length > at + 2 && words[at] == "remember" && words[at + 1] == "to") return ["do", "not", "forget", .. words.Skip(at + 1)];
        // "Close the door because it is cold"
        var why = Array.FindIndex(words, word => word is "because" or "if");
        if (at == 0 && why > 1 && why + 2 < words.Length && IsPlain("orders", words[0])) return ["please", .. words];
        // "Drink a lot of water" and "eat two apples"
        if (at == 0 && words.Length > 2 && IsPlain("orders", words[0]) && (CountOf(words[1]) > 0 || words[1] is "some" or "more" or "less" || (words[1] == "a" && words[2] is "lot" or "glass" or "cup" or "bottle" or "piece" or "little"))) return ["please", .. words];
        if (at > 0 || words.Length < 2 || !(words[0] is "start" or "stop" or "begin" or "try" or "forget" or "finish")) return words;
        var isMore = (words[1] == "to" && words.Length > 2) || (Regex.IsMatch(words[1], "^[a-z]{2,}ing$") && !(words[1] is "something" or "anything" or "everything" or "nothing"));
        return isMore ? ["please", .. words] : words;
    }

    /// <summary>"Afraid of the dark" is قاراڭغۇلۇقتىن, and "I heard him singing" as "I heard him sing".</summary>
    private void Sensing(List<string> all)
    {
        // "I have been ill since Monday" says that I am.
        if (all.Count > 5 && all[1] is "have" or "has" or "ve" && all[2] == "been" && all[4] == "since" && all[3] != "to" && !all[3].EndsWith("ing", StringComparison.Ordinal)
            && all[0] switch { "i" => "am", "he" or "she" or "it" => "is", "you" or "we" or "they" => "are", _ => null } is { } now)
        {
            all.RemoveAt(1);
            all[1] = now;
        }
        // "It depends on the price" is باھاغا باغلىق.
        for (var i = 1; i + 2 < all.Count; i++)
        {
            if (all[i - 1] == "i" && all[i] is "agree" or "agreed" && all[i + 1] == "with")
            {
                var isPast = all[i] == "agreed";
                (all[i], all[i + 1]) = ("agree=", "to");
                if (isPast) all.Insert(i, "did");
            }
            if (!(all[i] is "depends" or "depended") || all[i + 1] != "on") continue;
            (all[i], all[i + 1]) = (all[i] == "depends" ? "is" : "was", "connected=");
            all.Insert(i + 2, "to");
        }
        // "My sister is younger than me" is about a younger sister, and "my Uyghur is good" about the language.
        for (var i = 0; i + 1 < all.Count; i++)
        {
            if (all[i] == "younger" && all[i + 1] is "sister" or "brother" or "sisters" or "brothers") all[i] = "little";
            if (all[i] is "sister" or "brother" && all[i + 1] is "is" or "was" or "s" && i + 2 < all.Count && all[i + 2] == "younger" && !(i > 0 && all[i - 1] is "little" or "younger" or "older" or "elder" or "big")) all.Insert(i, "little");
            if (i > 0 && _splitWhose.Contains(all[i - 1]) && all[i] is "uyghur" or "english" or "chinese" or "russian" or "turkish" && all[i + 1] is "is" or "was") all[i] += "_tongue=";
        }
        for (var i = 0; i < all.Count; i++)
        {
            // "There is no water in the glass" is about one to drink from.
            if (i > 1 && all[i] == "glass" && all[i - 1] == "the" && all[i - 2] is "in" or "into" or "from") all[i] = "glass=";
            // "The difference between these words" is theirs.
            if (all[i] == "difference" && i + 4 == all.Count && all[i + 1] == "between" && all[i + 2] is "these" or "those" or "the") all[i + 1] = "of";
        }
        bool IsTime(string word) => _dayNames.Contains(word) || word is "morning" or "noon" or "evening" or "night" or "midnight" or "today" or "tomorrow";
        for (var i = 0; i < all.Count; i++)
        {
            // "An hour late" is "late one hour", and "sick for a week" ill.
            if (all[i] == "late" && i > 2 && Regex.IsMatch(all[i - 1], "^(second|minute|hour|day|week|month|year)s?$") && all[i - 3] is "am" or "m" or "is" or "s" or "are" or "re" or "was" or "were" or "be" or "been")
            {
                (all[i - 2], all[i - 1], all[i]) = ("late", all[i - 2] is "a" or "an" ? "one" : all[i - 2], all[i - 1]);
            }
            if (all[i] == "late" && i > 1 && all[i - 2] is "a" or "an" && all[i - 1] is "minute" or "hour" or "day" or "week") all[i - 2] = "one";
            if (all[i] == "sick" && i > 0 && all[i - 1] is "been" or "am" or "m" or "are" or "re" && i + 1 < all.Count && all[i + 1] is "for" or "since") all[i] = "ill";
            // "From morning to night" is ئەتىگەندىن كەچكىچە.
            if (all[i] == "from" && i + 3 < all.Count && all[i + 2] == "to" && IsTime(all[i + 1]) && IsTime(all[i + 3]))
            {
                all[i + 2] = "until";
                if (all[i + 1] == "morning" && all[i + 3] == "night") all[i + 3] = "evening";
            }
        }
        for (var i = 1; i < all.Count; i++)
        {
            if (all[i] == "dark" && all[i - 1] == "the" && i > 1 && (i + 1 == all.Count || (all[i + 1] is "and" or "or" or "but" or "with" or "when" or "because"))) all[i] = "darkness";
            if (i + 1 >= all.Count || !(all[i - 1] is "saw" or "see" or "heard" or "hear") || !(all[i] is "me" or "you" or "him" or "us" or "them") || !Regex.IsMatch(all[i + 1], "^[a-z]{2,}ing$")) continue;
            if (FormsOf(all[i + 1]).Skip(1).FirstOrDefault(form => SearchPhrase("to " + form, form).FirstOrDefault()?.Pos == "verb") is { } plain) all[i + 1] = plain;
        }
    }

    /// <summary>If a <paramref name="word"/> is in one of the lists for <see cref="SimplerWords"/>.</summary>
    private bool IsPlain(string list, string word) => _plainly[list].Contains(word);

    /// <summary>"The bill please" is "give me the bill", and "I feel tired" "I am tired".</summary>
    private void SimplerWords(List<string> all)
    {
        if (all.Count is > 1 and < 5 && all[^1] == "please")
        {
            var thing = all[^2];
            var isCounted = all.Count > 2 && CountOf(all[0]) > 0 && !IsPlain("times", thing) && SearchPhrase(thing, thing).FirstOrDefault()?.Pos == "noun";
            if (isCounted || IsPlain("served", thing) || (thing == "check" && all.Count == 2))
            {
                all.RemoveAt(all.Count - 1);
                if (thing == "check") all[0] = "bill";
                all.InsertRange(0, all[0] is "bill" or "menu" ? ["please", "give", "me", "the"] : ["please", "give", "me"]);
            }
        }
        // "How do you spell it" is how it is written.
        if (all.Count > 3 && all[0] == "how")
            for (var i = 2; i < all.Count; i++) if (all[i] is "spell" or "spelled" or "spelt") all[i] = all[i] == "spell" ? "write" : "written";
        // "Do you have this in red"
        if (all.Count == 6 && all[1] == "you" && all[2] == "have" && IsPlain("ones", all[3]) && all[4] == "in" && IsPlain("colours", all[5])) (all[3], all[4], all[5]) = ("a", all[5], "one");
        static bool IsWho(string word) => word is "i" or "you" or "he" or "she" or "it" or "we" or "they";
        static bool IsBeing(string word) => word is "am" or "m" or "is" or "s" or "are" or "re";
        static string Be(string who, bool isPast) => who == "i" ? (isPast ? "was" : "am") : who is "he" or "she" or "it" ? (isPast ? "was" : "is") : isPast ? "were" : "are";
        for (var i = 1; i + 1 < all.Count; i++)
        {
            var isPast = all[i] == "felt" || (i > 1 && all[i - 2] == "did");
            if (all[i] is "feel" or "feels" or "felt" && IsPlain("states", all[i + 1]) && !(isPast && all[i + 1] == "better"))
            {
                if (i == 2 && all[0] is "do" or "does" or "did" && IsWho(all[1]))
                {
                    (all[0], all[1]) = (Be(all[1], isPast), all[1]);
                    all.RemoveAt(2);
                }
                else if (i > 2 && all[i - 1] == "not" && all[i - 2] is "do" or "does" or "did" && IsWho(all[i - 3]) && all[i + 1] != "well")
                {
                    all[i - 2] = Be(all[i - 3], isPast);
                    all.RemoveAt(i);
                }
                else if (IsWho(all[i - 1])) all[i] = Be(all[i - 1], isPast);
            }
            if (i + 1 < all.Count && all[i] == "feeling" && IsPlain("states", all[i + 1]) && (IsBeing(all[i - 1]) || (i > 1 && IsBeing(all[i - 2])))) all.RemoveAt(i);
            // "I am used to it" is "I got used to it", but "it is used to cut" is not.
            if (i + 2 < all.Count && all[i] == "used" && all[i + 1] == "to" && IsPlain("ones", all[i + 2]))
            {
                if (i + 3 < all.Count && all[i + 2] == "the" && all[i + 3] is "cold" or "heat") all[i + 3] += "=";
                if (IsBeing(all[i - 1])) all[i - 1] = "got";
                else if (i > 1 && all[i - 1] == "not" && IsBeing(all[i - 2]))
                {
                    (all[i - 2], all[i - 1]) = ("did", "not");
                    all.Insert(i, "get");
                }
            }
            if (i + 1 >= all.Count) break;
            // "I remember seeing him" is "I remember that I saw him".
            if (all[i] is "remember" or "remembers" or "remembered" && IsWho(all[i - 1]) && Regex.IsMatch(all[i + 1], "^[a-z]{2,}ing$")
                && FormsOf(all[i + 1]).Skip(1).FirstOrDefault(form => SearchPhrase("to " + form, form).FirstOrDefault()?.Pos == "verb") is { } plain)
            {
                all[i + 1] = "that";
                all.InsertRange(i + 2, [all[i - 1], "did", plain]);
            }
            // "It is used to cut bread" and "used for cutting" say what for.
            if (all[i] == "used" && i + 2 < all.Count && all[i - 1] is "is" or "are" or "was" or "were" or "s" or "be" && !(i > 1 && all[i - 2] is "i" or "you" or "he" or "she" or "we"))
            {
                bool IsVerb(string form) => SearchPhrase("to " + form, form).FirstOrDefault()?.Pos == "verb";
                var doing = all[i + 2];
                var used = all[i + 1] == "to" ? (!IsPlain("ones", doing) && IsVerb(doing) ? doing : null) : all[i + 1] == "for" && Regex.IsMatch(doing, "^[a-z]{2,}ing$") ? FormsOf(doing).Skip(1).FirstOrDefault(IsVerb) : null;
                if (used is not null)
                {
                    all.RemoveRange(i + 1, 2);
                    all.InsertRange(i + 1, ["in", "order", "to", used]);
                }
            }
            if (all[i] == "made" && all[i + 1] == "of" && all[i - 1] is "is" or "are" or "was" or "were" or "s") all[i + 1] = "from";
            // "The man who left" went away.
            if (i + 2 == all.Count && all[i + 1] == "left" && all[i] == "who")
            {
                all[i + 1] = "went";
                all.Add("away");
            }
        }
    }

    /// <summary>"I have worked here since May" goes on, "I will have to go" is "I have to go", and "have you eaten yet" "have you eaten".</summary>
    private void StillSo(List<string> all)
    {
        static bool IsWho(string word) => word is "i" or "you" or "he" or "she" or "it" or "we" or "they";
        static bool IsOne(string word) => word is "he" or "she" or "it";
        if (all.Count > 2 && all[0] is "have" or "has" or "did" or "is" or "are" && IsWho(all[1]) && all[^1] == "yet" && !all.Contains("not")) all.RemoveAt(all.Count - 1);
        for (var i = 1; i + 3 < all.Count; i++)
        {
            if (!IsWho(all[i - 1])) continue;
            if (all[i] == "will" && all[i + 1] == "have" && all[i + 2] == "to")
            {
                all[i] = IsOne(all[i - 1]) ? "has" : "have";
                all.RemoveAt(i + 1);
            }
        }
        if (all.Count > 5 && all[0] == "how" && all[1] == "long" && all[2] is "have" or "has" && IsWho(all[3]))
        {
            var who = all[3];
            string[] now = _stillSo.TryGetValue(all[4], out var goes) ? [IsOne(who) ? "does" : "do", who, goes] : all[4] == "been" ? [who, who == "i" ? "am" : IsOne(who) ? "is" : "are"] : [];
            if (now.Length == 0) return;
            all.RemoveRange(2, 3);
            all.InsertRange(2, now);
            return;
        }
        if (all.Count < 3 || !IsWho(all[0]) || !(all[1] is "have" or "has" or "ve") || !_stillSo.TryGetValue(all[2], out var plain)) return;
        var from = all.Count - 3;
        var isLong = string.Join(' ', all).EndsWith(" for a long time", StringComparison.Ordinal) || all.IndexOf("since") > 2;
        var isSpan = from > 2 && all[from] == "for" && (all[from + 1] is "a" or "an" || CountOf(all[from + 1]) > 0) && _spans.Contains(all[from + 2]);
        if (!isLong && !isSpan) return;
        if (isSpan && !isLong) (all[from], all[from + 1]) = ("since", CountOf(all[from + 1]) > 0 ? all[from + 1] : "one");
        all[1] = IsOne(all[0]) ? plain + "s" : plain;
        all.RemoveAt(2);
    }

    /// <summary>"In an hour" is after one, but "I finished it in an hour" within one, and "by Friday" until then.</summary>
    private void Timing(List<string> all)
    {
        static bool IsOne(string word) => word is "a" or "an" or "one";
        static bool IsSpan(string word) => word is "minute" or "hour" or "day" or "week" or "month" or "year";
        static bool IsSpans(string word) => word.EndsWith('s') && IsSpan(word[..^1]);
        string At(int i) => i < all.Count ? all[i] : "";
        // "There are seven days in a week" and "twice in a day" say how many.
        var isMany = all.Exists(word => word is "are" or "is" or "there" or "many" or "much" or "once" or "twice" or "times");
        for (var i = 0; i + 1 < all.Count; i++)
        {
            var isPast = !all.Contains("will") && all.Take(i).Any(word => word == "read" || IsPastForm(word));
            var after = isPast ? "within" : "after";
            if (all[i] is "in" or "within" or "after" && IsOne(all[i + 1]) && IsSpan(At(i + 2)) && At(i + 3) != "of" && !(all[i] == "in" && isMany))
            {
                all[i + 1] = "one";
                if (all[i] == "in") all[i] = after;
            }
            else if (all[i] == "in" && all[i + 1] == "half" && IsOne(At(i + 2)) && IsSpan(At(i + 3))) all[i] = after;
            else if (all[i] == "in" && isPast && CountOf(all[i + 1]) > 1 && IsSpans(At(i + 2))) all[i] = "within";
            else if (all[i] is "in" or "after" or "within" or "for" && all[i + 1] == "a" && At(i + 2) == "few" && IsSpans(At(i + 3))) all.RemoveAt(i);
            else if (IsOne(all[i]) && IsSpan(all[i + 1]) && At(i + 2) is "ago" or "later") all[i] = "one";
            else if (all[i] == "by" && i + 2 == all.Count && (_dayNames.Contains(all[i + 1]) || all[i + 1] is "noon" or "evening" or "midnight" or "tomorrow" or "then")) all[i] = "until";
        }
    }

    /// <summary>"After a few days" is بىر نەچچە كۈندىن كېيىن, and "within half an hour" يېرىم سائەت ئىچىدە.</summary>
    private void InTime(List<Entry?> parts, string wanted)
    {
        var few = Regex.Match(wanted, @"^(.*?)\b(in|after|within|for) a few (?:minute|hour|day|week|month|year)s\b");
        for (var i = 0; i + 1 < parts.Count; i++)
        {
            if (parts[i]?.Lemma == "ئاخىرقى" && parts[i + 1]?.Lemma == "يىلدىن بېرى")
            {
                parts[i] = InWords("بۇلتۇردىن بېرى", "since last year") with { Pos = "adverb", Stem = "بۇلتۇر" };
                parts.RemoveAt(i + 1);
                continue;
            }
            if (parts[i + 1] is not { Pos: "noun" } two) continue;
            if (few.Success && parts[i]?.Lemma == "بىر نەچچە")
            {
                var doing = few.Groups[2].Value;
                var isWithin = doing == "within" || (doing == "in" && !few.Groups[1].Value.Contains("will ") && few.Groups[1].Value.Split(' ').Any(word => word == "read" || IsPastForm(word)));
                var lemma = doing == "for" ? two.Stem : isWithin ? two.Stem + " ئىچىدە" : Decline(two.Stem, "ablative").FirstOrDefault() + " كېيىن";
                parts[i] = InWords("بىر نەچچە " + lemma, $"{doing} a few {two.Meanings[0]}") with { Pos = "adverb", Stem = two.Stem };
                parts.RemoveAt(i + 1);
            }
            else if (parts[i]?.Lemma == "ئىچ" && Regex.IsMatch(wanted, @"\b(within|in half) "))
            {
                parts[i] = InWords(two.Lemma + " ئىچىدە", "within " + two.Meanings[0]) with { Pos = "noun", Stem = two.Stem };
                parts.RemoveAt(i + 1);
            }
        }
    }

    /// <summary>"Both you and I" is "you and I", "I do not have money or time" "I have neither", and "he neither eats nor drinks" "he does not eat and does not drink".</summary>
    private void Pairing(List<string> all)
    {
        static bool IsWho(string word) => word is "i" or "you" or "he" or "she" or "we" or "they";
        bool IsVerb(string form) => SearchPhrase("to " + form, form).FirstOrDefault()?.Pos == "verb";
        if (all.Count > 2 && all[0] == "both" && IsWho(all[1]) && all[2] == "and") all.RemoveAt(0);
        if (all.Count > 2 && all[0] == "we" && all[1] == "both") all.RemoveAt(1);
        for (var i = 1; i + 1 < all.Count; i++) if (all[i - 1] == "and" && all[i] == "i" && all[i + 1] == "know") all[i + 1] = "know=";
        if (all.Count == 0 || !IsWho(all[0])) return;
        var isNot = all.Count > 2 && all[1] is "do" or "does" or "did" && all[2] == "not";
        var or = all.LastIndexOf("or");
        if (isNot && all[1] != "did" && or > 4 && all[3] == "have" && or + 1 < all.Count && all.Count < 10)
        {
            all[or] = "nor=";
            (all[1], all[2]) = (all[0] is "he" or "she" ? "has" : "have", "neither");
            all.RemoveAt(3);
        }
        else if (isNot && all.Count == 6 && or == 4 && IsVerb(all[3]) && IsVerb(all[5]))
        {
            all[4] = "and";
            all.InsertRange(5, [all[0], all[1], "not"]);
        }
        else if (all.Count == 5 && all[1] == "neither" && all[3] == "nor=" && FormsOf(all[2]).LastOrDefault(IsVerb) is { } one && FormsOf(all[4]).LastOrDefault(IsVerb) is { } two)
        {
            var help = one == all[2] ? "do" : all[2].EndsWith('s') ? "does" : "did";
            all.RemoveRange(1, 4);
            all.AddRange([help, "not", one, "and", all[0], help, "not", two]);
        }
    }

    /// <summary>"My father and I went" is ئاتام بىلەن مەن, "two and a half hours" ئىككى يېرىم سائەت, and "I have neither money nor time" نە پۇلۇم نە ۋاقتىم يوق.</summary>
    private void Besides(List<Entry?> parts, string wanted)
    {
        var me = Regex.Match(wanted, "^(?:both )?((?:[a-z]+ )?[a-z]+) and i(?: |$)").Groups[1].Value;
        var who = me switch { "you" => "سىز", "he" or "she" => "ئۇ", "they" => "ئۇلار", _ => null };
        var isNoun = who is null && Regex.IsMatch(me, "^(my|your|his|her|our|their|the) ") && parts.Count > 0 && parts[0]?.Pos == "noun";
        var from = isNoun ? 1 : 0;
        var does = me == "" ? -1 : parts.FindIndex(from, part => part is not null && Regex.IsMatch(part.Lemma, "(ۇق|ۈق|مىز)$"));
        if ((who is not null || isNoun) && (does >= 0 || parts.Count == from))
        {
            if (does >= 0) parts[does] = parts[does]! with { Meanings = [.. parts[does]!.Meanings.Select(one => Regex.Replace(one, "^I ", "we "))] };
            var with = isNoun
                ? InWords($"{parts[0]!.Lemma} بىلەن مەن", $"{parts[0]!.Meanings[0]} and I") with { Pos = "pronoun", Stem = parts[0]!.Stem }
                : InWords($"{who} بىلەن مەن", $"{me} and I") with { Pos = "pronoun", Stem = "مەن" };
            if (isNoun) parts[0] = with;
            else parts.Insert(0, with);
        }
        if (wanted.StartsWith("we both ", StringComparison.Ordinal) && parts.Count > 0) parts.Insert(0, InWords("ئىككىمىز", "both of us") with { Pos = "pronoun" });
        for (var i = 0; i + 1 < parts.Count; i++)
        {
            if (parts[i] is not { Pos: "numeral" } many || many.Lemma.Contains(' ') || parts[i + 1]?.Lemma != "بىر يېرىم") continue;
            var span = i + 2 < parts.Count && parts[i + 2] is { Pos: "noun" } next ? next : null;
            parts[i] = InWords(many.Lemma + " يېرىم" + (span is null ? "" : " " + span.Lemma), many.Meanings[0] + " and a half" + (span is null ? "" : " " + span.Meanings[0])) with { Pos = "numeral" };
            parts.RemoveRange(i + 1, span is null ? 1 : 2);
        }
        var owner = wanted.Split(' ')[0] switch { "i" => "my", "you" => "your-polite", "he" or "she" or "they" => "his-her-its-their", "we" => "our", _ => null };
        var things = parts.OfType<Entry>().Where(part => part.Lemma != "نە").ToList();
        if (owner is null || things.Count != 2 || !Regex.IsMatch(wanted, " (have|has|had) ") || parts[0]?.Lemma != "نە" || things[0] is not { Pos: "noun" } first || things[1] is not { Pos: "noun" } last) return;
        if (Decline(first.Stem, owner).FirstOrDefault() is not { } mine || Decline(last.Stem, owner).FirstOrDefault() is not { } other) return;
        var none = wanted.Contains(" had ") ? "يوق ئىدى" : "يوق";
        parts.Clear();
        parts.Add(InWords($"نە {mine}", $"neither {first.Meanings[0]}") with { Pos = "noun", Stem = first.Stem });
        parts.Add(InWords($"نە {other} {none}", $"nor {last.Meanings[0]}") with { Pos = "noun", Stem = last.Stem });
    }

    /// <summary>"In order to learn" is ئۆگىنىش ئۈچۈن, and "I know something you said" سىز دېگەن نەرسىنى.</summary>
    private void WhatFor(List<Entry?> parts)
    {
        for (var i = 0; i + 1 < parts.Count; i++)
        {
            if (parts[i] is not { Lemma: "ئۈچۈن" } link || link.Meanings.FirstOrDefault() != "in order to" || parts[i + 1] is not { Pos: "verb" } does || !Regex.IsMatch(does.Lemma, "م[اە][قك]$")) continue;
            if (Conjugate(does.Stem, "verbal-noun").FirstOrDefault() is not { } doing) continue;
            parts[i] = InWords(doing + " ئۈچۈن", "in order " + does.Meanings[0]) with { Pos = "verb", Stem = does.Stem };
            parts.RemoveAt(i + 1);
        }
        if (parts.Count > 2 && parts[0]?.Lemma == "مەن بىلىمەن" && parts[1] is { Pos: "adjective" } said && Regex.IsMatch(said.Lemma, "[غقگك][اە]ن$") && parts[2] is { Lemma: "نەرسە" } thing)
            parts[2] = InWords("نەرسىنى", thing.Meanings[0]) with { Pos = "noun", Stem = thing.Stem };
    }

    /// <summary>"Which door did he come from" is قايسى ئىشىكتىن, and "which city are you from" سىز قايسى شەھەردىن.</summary>
    private void WhichFrom(List<Entry?> parts, string[] words)
    {
        if (words.Length < 5 || !(words[0] is "which" or "what") || words[^1] != "from") return;
        if (SearchPhrase(words[1], words[1]).FirstOrDefault() is not { Pos: "noun" } thing || Decline(thing.Stem, "ablative").FirstOrDefault() is not { } from) return;
        var at = parts.FindIndex(part => part?.Lemma == "قەيەردىن");
        var who = words[3] switch { "you" => "سىز", "he" or "she" or "it" => "ئۇ", "they" => "ئۇلار", _ => null };
        if (at >= 0) parts[at] = InWords($"قايسى {from}", $"which {words[1]}") with { Pos = "pronoun", Stem = thing.Stem };
        else if (words.Length == 5 && words[2] is "is" or "are" && who is not null)
        {
            parts.Clear();
            parts.Add(InWords($"{who} قايسى {from}", string.Join(' ', words)) with { Pos = "noun", Stem = thing.Stem });
        }
    }

    /// <summary>"He is not only rich but also kind" is باي بولۇپلا قالماستىن، بەلكى مېھرىبان.</summary>
    private void NotOnly(List<Entry?> parts, string wanted)
    {
        if (!Regex.IsMatch(" " + wanted, " not only .* but also ")) return;
        var at = -1;
        for (var i = 0; i + 1 < parts.Count && at < 0; i++) if (parts[i]?.Lemma == "ئەمەس" && parts[i + 1]?.Lemma == "پەقەت") at = i;
        var but = parts.FindIndex(part => part?.Lemma == "لېكىن");
        if (at < 0 || but < at + 3 || parts[but - 1] is not { } one || one.Pos == "verb") return;
        var also = but + 1 < parts.Count && parts[but + 1]?.Lemma == "ھەم" ? 2 : 1;
        parts.RemoveRange(but - 1, also + 1);
        parts.InsertRange(but - 1, [InWords($"{one.Lemma} بولۇپلا قالماستىن", $"not only {one.Meanings[0]}") with { Pos = one.Pos, Stem = one.Stem }, InWords("بەلكى", "but also") with { Pos = "conjunction" }]);
        parts.RemoveRange(at, 2);
    }

    /// <summary>"The difference between a cat and a dog" is مۈشۈك بىلەن ئىتنىڭ پەرقى.</summary>
    private void Differing(List<Entry?> parts, string wanted)
    {
        var at = parts.FindIndex(part => part?.Lemma == "پەرق");
        if (at < 0 || !wanted.Contains("difference between ")) return;
        var rest = parts.Skip(at + 1).OfType<Entry>().ToList();
        if (rest.Count == 0 || rest.Count != parts.Count - at - 1 || rest.Exists(part => part.Pos == "verb")) return;
        var last = rest[^1];
        var difference = InWords("پەرقى", parts[at]!.Meanings[0]) with { Pos = "noun", Stem = "پەرق" };
        // "These two words"
        if (last.Lemma.EndsWith("نىڭ ئارىسىدا", StringComparison.Ordinal))
        {
            parts.RemoveRange(at, parts.Count - at);
            parts.AddRange([.. rest.SkipLast(1), InWords(last.Lemma[..^9], last.Meanings[0]) with { Pos = last.Pos, Stem = last.Stem }, difference]);
        }
        else if (rest.Count == 3 && rest[0].Lemma == "ئارىسىدا" && rest[1].Pos == "noun" && last.Pos == "noun" && WithEnding(last, "genitive") is { } whose)
        {
            parts.RemoveRange(at, parts.Count - at);
            parts.AddRange([InWords(rest[1].Lemma + " بىلەن", rest[1].Meanings[0]) with { Pos = "noun", Stem = rest[1].Stem }, InWords(whose, last.Meanings[0]) with { Pos = "noun", Stem = last.Stem }, difference]);
        }
    }

    /// <summary>"The way to the station" is بېكەتكە بارىدىغان يول.</summary>
    private void WayTo(List<Entry?> parts, string[] words)
    {
        var way = Array.IndexOf(words, "way");
        if (way < 0 || way + 1 >= words.Length || words[way + 1] != "to") return;
        for (var i = 0; i + 1 < parts.Count; i++)
        {
            if (parts[i] is not { Pos: "noun", Stem: "يول" } || parts[i + 1] is not { Pos: "noun" } place || !Regex.IsMatch(place.Lemma, "[غقگك][اە]$")) continue;
            parts.RemoveAt(i + 1);
            // "Is this the way to the market" is بۇ بازارغا بارىدىغان يولمۇ.
            var road = parts[i]!;
            var opens = road.Lemma.StartsWith("بۇ ", StringComparison.Ordinal) ? "بۇ " : "";
            if (opens != "") parts[i] = InWords(road.Lemma[3..], road.Meanings[0]) with { Pos = road.Pos, Stem = road.Stem };
            parts.Insert(i, InWords($"{opens}{place.Lemma} بارىدىغان", place.Meanings[0]) with { Pos = "adjective", Stem = "بار" });
            return;
        }
    }

    /// <summary>"How do you say this in Uyghur" is بۇنى ئۇيغۇرچە قانداق دەيسىز.</summary>
    private void InTongue(List<Entry?> parts, string[] words)
    {
        if (words.Length < 3 || words[^2] != "in" || parts.Count == 0 || parts[^1] is not { } tongue) return;
        var what = words[^3] switch { "this" => "بۇنى", "that" => "ئۇنى", _ => null };
        if (what is null || !parts.Exists(part => part?.Pos == "verb") || !Regex.IsMatch(tongue.Lemma, "چ(ە|ىنى)$| تىلىدا$")) return;
        parts[^1] = InWords(what, words[^3]) with { Pos = "pronoun" };
        parts.Add(InWords(Regex.Replace(tongue.Lemma, "ىنى$", "ە"), tongue.Meanings[0]) with { Pos = tongue.Pos, Stem = tongue.Stem });
    }

    /// <summary>"We know each other" is بىر-بىرىمىزنى.</summary>
    private void EachOther(List<Entry?> parts, string[] words)
    {
        var at = parts.FindIndex(part => part?.Lemma is "بىر-بىرى" or "بىر-بىرىگە");
        var verb = parts.Find(part => part?.Pos == "verb");
        if (at < 0 || verb is null || !words.Contains("each")) return;
        var other = parts[at]!;
        var isObject = other.Lemma == "بىر-بىرى";
        if (isObject && !_objectVerbs.Contains(verb.Stem)) return;
        var own = words[0] == "we" || (words.Contains("we") && !words.Contains("they")) ? "مىز" : "";
        parts[at] = InWords($"بىر-بىرى{own}{(isObject ? "نى" : "گە")}", other.Meanings[0]) with { Pos = other.Pos, Stem = other.Stem };
    }

    /// <summary>"I saw the children playing" is بالىلارنىڭ ئوينىغىنىنى, and "I helped my mother cook" ئانامغا پىشۇرۇشقا.</summary>
    private void SeenDoing(List<Entry?> parts)
    {
        for (var i = 0; i + 2 < parts.Count; i++)
        {
            if (parts[i] is not { Pos: "verb" } does || parts[i + 1] is not { Pos: "noun" } who || parts[i + 2] is not { Pos: "verb" } doing || !Regex.IsMatch(doing.Lemma, "م[اە][قك]$")) continue;
            var isSeen = (does.Stem is "كۆر" or "ئاڭلا") && who.Lemma.EndsWith("نى", StringComparison.Ordinal);
            var isHelped = (does.Stem is "ياردەم بەر" or "ياردەم قىل") && Regex.IsMatch(who.Lemma, "[غقگك][اە]$");
            if (!isSeen && !isHelped) continue;
            var lemma = (isSeen ? Conjugate(doing.Stem, "participle", "past", "his-her-its-their", "accusative") : Conjugate(doing.Stem, "verbal-noun", "dative")).FirstOrDefault();
            if (lemma is null) continue;
            parts[i + 2] = InWords(lemma, doing.Meanings[0]) with { Pos = "verb", Stem = doing.Stem };
            if (isSeen) parts[i + 1] = InWords(who.Lemma[..^2] + "نىڭ", who.Meanings[0]) with { Pos = who.Pos, Stem = who.Stem };
        }
    }

    /// <summary>"He thinks I will come" is مېنى كېلىدۇ دەپ: with كېلىمەن it would be himself.</summary>
    private void ThoughtOfMe(List<Entry?> parts, string[] words)
    {
        var thinks = Array.FindIndex(words, word => Regex.IsMatch(word, "^(think|thinks|thought|believes?|believed|hopes?|hoped)$"));
        var who = Array.FindIndex(words, word => word is "i" or "we");
        var told = parts.FindIndex(part => part is not null && _reported.GetValueOrDefault(part.Stem) == "thoughts");
        if (thinks < 1 || who < thinks || told < 0) return;
        var at = parts.FindIndex(told + 1, part => part?.Pos == "verb" && part.Lemma.EndsWith(" دەپ", StringComparison.Ordinal));
        if (at < 0) return;
        var verb = parts[at]!;
        var lemma = Regex.Replace(Regex.Replace(Regex.Replace(verb.Lemma, "([دت])(ىم|[ۇۈ]ق) دەپ$", "$1ى دەپ"), "(ى|ي)(مەن|مىز) دەپ$", "$1دۇ دەپ"), "ان(مەن|مىز) دەپ$", "ان دەپ");
        var isMine = lemma.StartsWith("قورسىقىم ", StringComparison.Ordinal);
        if (lemma == verb.Lemma && !isMine) return;
        parts[at] = InWords(isMine ? lemma.Replace("قورسىقىم ", "مېنىڭ قورسىقىمنى ") : lemma, verb.Meanings[0]) with { Pos = "verb", Stem = verb.Stem };
        if (isMine) return;
        var whom = words[who] == "i" ? "me" : "us";
        parts.Insert(told + 1, InWords(_objectPronouns[whom], whom) with { Pos = "pronoun" });
    }

    /// <summary>What was read as another word is said as it was typed: "he is standing", not "he is staying".</summary>
    private static void KeepTyped(List<Entry?> parts, string[] words)
    {
        foreach (var (typed, read) in new[] { ("standing", "staying"), ("left", "went away") })
        {
            if (!words.Contains(typed) || words.Contains(read.Split(' ')[0])) continue;
            for (var i = 0; i < parts.Count; i++)
                if (parts[i] is { Pos: "verb" } part && part.Meanings.Any(meaning => meaning.Contains(read)))
                    parts[i] = part with { Meanings = [.. part.Meanings.Select(meaning => meaning.Replace(read, typed))] };
        }
    }

    /// <summary>"I have never seen the sea" is كۆرۈپ باقمىغانمەن, and "have you ever eaten it" يەپ باققانمۇسىز.</summary>
    private void NeverDid(List<Entry?> parts, string[] words)
    {
        var isAsked = (words[0] is "have" or "has") && words.Contains("ever");
        var never = -1;
        for (var i = 2; i < words.Length && never < 0; i++)
            if ((words[i] == "never" && (words[i - 1] is "have" or "has" or "ve")) || (words[i] == "ever" && words[i - 1] == "t" && (words[i - 2] is "haven" or "hasn"))) never = i;
        if ((!isAsked && never < 0) || parts.Count(part => part?.Pos == "verb") != 1) return;
        var place = parts.FindIndex(part => part?.Pos == "verb");
        var verb = parts[place]!;
        if (Conjugate(verb.Stem, "converb", "and-then").FirstOrDefault() is not { } doing) return;
        var from = isAsked ? 1 : never - (words[never] == "ever" ? 3 : 2);
        var person = from < 0 || from >= words.Length ? "" : words[from] switch { "i" => "مەن", "you" => "سىز", "we" => "مىز", _ => "" };
        parts[place] = InWords($"{doing} {(isAsked ? "باققانمۇ" : "باقمىغان")}{person}", verb.Meanings[0]) with { Pos = "verb", Stem = verb.Stem };
        var adverb = parts.FindIndex(part => part?.Stem == "ھەرگىز");
        if (adverb >= 0) parts.RemoveAt(adverb);
    }

    /// <summary>"I disagree" as "I don't agree", and "is unable to" as "is not able to".</summary>
    /// <summary>"I almost fell" is چۈشكىلى تاس قالدىم, "almost always" دائىم دېگۈدەك and "I have almost finished" ئاساسەن تۈگەتتىم.</summary>
    private void AlmostDid(List<Entry?> parts, string[] words)
    {
        var at = Array.FindIndex(words, word => word is "almost" or "nearly");
        if (at < 0 || at + 1 >= words.Length) return;
        for (var i = 0; i + 1 < parts.Count; i++)
        {
            if (parts[i] is not { Pos: "adverb", Stem: "تاس" } || parts[i + 1] is not { } next) continue;
            Entry Almost(string stem) => InWords(stem, words[at]) with { Pos = "adverb", Stem = stem };
            if (next.Pos is not ("verb" or "adjective"))
            {
                // "Almost all of the students": ئوقۇغۇچىلارنىڭ ھەممىسى دېگۈدەك.
                var isOwner = next.Lemma.EndsWith("نىڭ", StringComparison.Ordinal) && i + 2 < parts.Count && parts[i + 2] is not null;
                parts.Insert(i + (isOwner ? 3 : 2), Almost("دېگۈدەك"));
                parts.RemoveAt(i);
            }
            else if (at > 0 && next.Pos == "verb" && IsPastForm(words[at + 1]) && (_persons.ContainsKey(words[at - 1]) || !_smallWords.Contains(words[at - 1])))
            {
                var doing = Conjugate(next.Stem, "converb", "in-order-to").FirstOrDefault();
                var failed = Conjugate("تاس قال", "past", _persons.GetValueOrDefault(words[at - 1]) ?? "3").FirstOrDefault();
                if (doing is null || failed is null) return;
                parts[i] = InWords($"{doing} {failed}", next.Meanings[0]) with { Pos = "verb", Stem = next.Stem };
                parts.RemoveAt(i + 1);
            }
            else parts[i] = Almost("ئاساسەن");
            return;
        }
    }

    /// <summary>"I know that he is ill": what he is said to be gets its ending.</summary>
    private void SaidToBe(List<Entry?> parts, string[] words)
    {
        bool IsTelling(Entry? part) => part is not null && (_reported.GetValueOrDefault(part.Stem) == "facts" || _reportedAsked.Contains(part.Stem));
        // "Tell me what happened" is نېمە بولغانلىقىنى.
        if (words[^1] == "happened" && parts.Count > 0 && parts[^1] is { } happened && happened.Lemma == _saidHappened[0] && parts.Take(parts.Count - 1).Any(IsTelling))
        {
            parts[^1] = InWords(_saidHappened[1], "what happened") with { Pos = "pronoun", Stem = happened.Stem };
            return;
        }
        var tells = Array.FindIndex(words, word => _saidOpeners.Contains(word) || _saidAsking.Contains(word));
        if (tells < 0 || tells + 1 >= words.Length) return;
        var opener = _objectPronouns.ContainsKey(words[tells + 1]) ? tells + 1 : tells;
        if (opener + 1 >= words.Length) return;
        // "I know where he is" is ئۇنىڭ قەيەردە ئىكەنلىكىنى.
        if (words[opener + 1] is ("where" or "who" or "what") && opener + 3 < words.Length && words[^1] is ("am" or "is" or "are" or "was" or "were"))
        {
            string who = words[opener + 2];
            var isOne = words.Length == opener + 4;
            if (isOne ? _persons.ContainsKey(who) : words.Length <= opener + 6 && (_beforeThing.Contains(who) || _splitWhose.Contains(who)))
            {
                var teller = parts.FindIndex(IsTelling);
                var where = teller + 1 + opener - tells;
                if (teller < 0 || parts.Contains(null) || parts.Count < where + (isOne ? 1 : 2) || parts[where]!.Pos != "pronoun") return;
                var place = parts[where]!;
                var known = $"{place.Lemma} {_saidSo["fact"]}{(isOne ? _saidFacts.GetValueOrDefault(_persons[who]) : null) ?? _saidFacts["3"]}";
                List<Entry?> made;
                if (isOne) made = [InWords($"{_reportedWhose.GetValueOrDefault(who)} {known}".Trim(), AsSaid(words[(opener + 1)..])) with { Pos = "pronoun", Stem = place.Stem }];
                else if (parts[^1]! is var thing && WithEnding(thing, "genitive") is { } theirs)
                    made = [.. parts.Skip(where + 1).Take(parts.Count - where - 2), InWords(theirs, thing.Meanings[0]) with { Pos = thing.Pos, Stem = thing.Stem }, InWords(known, $"{words[opener + 1]} … {words[^1]}") with { Pos = "pronoun", Stem = place.Stem }];
                else return;
                parts.RemoveRange(where, parts.Count - where);
                parts.AddRange(made);
                return;
            }
        }
        // "He told me that she is ill" names who heard it first.
        var opens = Array.FindIndex(words, _saidOpeners.Contains);
        if (opens < 1 || opens + 1 >= words.Length) return;
        var whom = opens + 2 < words.Length && words[opens + 2] == "that" && _objectPronouns.ContainsKey(words[opens + 1]) ? 1 : 0;
        var start = opens + whom + (words[opens + whom + 1] == "that" ? 2 : 1);
        if (start >= words.Length) return;
        var subject = words[start];
        if (!(_persons.ContainsKey(subject) || _beforeThing.Contains(subject) || _splitWhose.Contains(subject) || subject is "this" or "that" or "these" or "those")) return;
        var being = Array.FindIndex(words, start + 1, _saidIs.Contains);
        var at = parts.FindIndex(part => part is not null && _reported.GetValueOrDefault(part.Stem) is "facts" or "thoughts");
        if (being < 0 || being > start + 3 || being + 1 == words.Length || at < 0 || at + whom + 1 >= parts.Count || parts.Skip(at + 1).Contains(null)) return;
        // "I saw my brother's book" says whose it is, not what he is.
        if (words[being] == "s" && !words.Skip(being + 1).Any(_saidIs.Contains) && parts.Any(part => part is not null && part.Lemma.EndsWith("نىڭ", StringComparison.Ordinal) && part.Meanings.FirstOrDefault()?.EndsWith("'s", StringComparison.Ordinal) == true)) return;
        string was = _saidSo["was"], not = _saidSo["not"];
        // "That he is not ill" has a word of its own for "not".
        var denied = parts.FindIndex(at + whom + 1, part => part!.Lemma == not.Trim());
        var isDenied = denied >= 0 && denied + 1 < parts.Count;
        if (isDenied) parts.RemoveAt(denied);
        var last = parts[^1]!;
        bool isFact = _reported[parts[at]!.Stem] == "facts", wasSo = last.Lemma.EndsWith(was, StringComparison.Ordinal), isNot = isDenied || last.Lemma.EndsWith(not, StringComparison.Ordinal);
        if (!_saidKinds.Contains(last.Pos) && !wasSo && !isNot) return;
        // Without its ending بۇ يەردىسىز is بۇ يەردە again.
        static string Bare(string lemma, string? ending) => ending is not null && lemma.EndsWith(ending, StringComparison.Ordinal) ? Regex.Replace(lemma[..^ending.Length], "([دت])ى$", "$1ە") : lemma;
        // "He thinks that I am rich" is مېنى باي دەپ: with مەن it would be himself.
        var isOther = !isFact && (subject is "i" or "we") && !words.Take(opens).Any(word => word is "i" or "we");
        var plain = isFact ? Bare(Bare(Bare(last.Lemma, was), _saidEndings.GetValueOrDefault(subject)), not) : (isOther ? Bare(last.Lemma, _saidEndings.GetValueOrDefault(subject)) : last.Lemma) + (isDenied ? not : "");
        string Fact() => (isNot ? not.Trim() : _saidSo["fact"]) + (_saidFacts.GetValueOrDefault(_persons.GetValueOrDefault(subject) ?? "3") ?? _saidFacts["3"]);
        void Set(int i, string lemma, string meaning) => parts[i] = InWords(lemma, meaning) with { Pos = parts[i]!.Pos, Stem = parts[i]!.Stem };
        Set(parts.Count - 1, $"{plain} {(isFact ? Fact() : _reportedAs)}", at + whom + 2 == parts.Count ? AsSaid(["that", .. words[start..]]) : last.Meanings[0]); // One answer for all of it means all of it.
        if (isOther) Set(at + whom + 1, $"{_objectPronouns[subject == "i" ? "me" : "us"]} {parts[at + whom + 1]!.Lemma}", parts[at + whom + 1]!.Meanings[0]);
        if (isFact && _reportedWhose.TryGetValue(subject, out var whose)) Set(at + whom + 1, $"{whose} {parts[at + whom + 1]!.Lemma}", parts[at + whom + 1]!.Meanings[0]);
        // "That my mother is here" is ئانامنىڭ بۇ يەردە ئىكەنلىكى.
        if (isFact && !_persons.ContainsKey(subject) && parts.Count == at + whom + 3 && parts[at + whom + 1] is { Pos: "noun" } owner && WithEnding(owner, "genitive") is { } owned) Set(at + whom + 1, owned, owner.Meanings[0]);
    }

    /// <summary>Whether what comes next has nothing of "her" in it: "I saw her there" and "I saw her last year", but not "her last book".</summary>
    private bool SaysWhen(string[] all, int at) =>
        at < all.Length && (_times.Contains(all[at]) || all[at] is "there" or "here" or "again" or "often" || ((all[at] is "every" or "last" or "next") && at + 1 < all.Length && _spans.Contains(all[at + 1])));

    /// <summary>"More than ten" is ئوندىن ئارتۇق, "more than ten years" ئون يىلدىن ئارتۇق.</summary>
    private (int Size, Entry Entry)? BeyondAt(string[] all, int at)
    {
        var size = all[at] == "over" ? 1 : 2;
        if (at + size >= all.Length || !_beyond.TryGetValue(string.Join(' ', all[at..(at + size)]), out var word)) return null;
        var number = all[at + size];
        if (CountOf(number) < 2 || (size == 1 && at > 0 && !_roughlyAfter.Contains(all[at - 1]))) return null;
        if (SearchPhrase(number, number).FirstOrDefault() is not { Pos: "numeral" } numeral) return null;
        var next = at + size + 1;
        var span = next < all.Length && _spans.Contains(all[next]) ? NounAt(all, next, true) : null;
        var end = next + (span?.Size ?? 0);
        var endWord = span is { } noun
            ? Decline(_counted.GetValueOrDefault(all[next]) ?? noun.Entry.Stem, "ablative").FirstOrDefault()
            : Decline(numeral.Stem.Split(' ')[^1], "ablative").FirstOrDefault();
        if (endWord is null) return null;
        var parts = numeral.Lemma.Split(' ');
        var lemma = span is not null ? $"{numeral.Lemma} {endWord}" : string.Join(' ', [.. parts[..^1], endWord]);
        return (end - at, InWords($"{lemma} {word}", string.Join(' ', all[at..end])) with { Pos = "numeral", Stem = numeral.Stem });
    }

    private string[] Plainly(string[] words, bool isThing = false)
    {
        List<string> all = [.. words];
        // "Didn't you eat" is "did you not eat".
        var start = _reportedAsks.Contains(all[0]) ? 1 : 0;
        if (all.Count > start + 3 && all[start + 1] == "t" && _oppositeAsked.TryGetValue(all[start], out var asks))
        {
            var isThis = all[start + 2] is "this" or "that" && SearchPhrase(all[start + 3], all[start + 3]).FirstOrDefault()?.Pos != "noun";
            var from = start + 2 + (_splitWhose.Contains(all[start + 2]) || all[start + 2] is "this" or "that" or "these" or "those" ? 1 : 0);
            var end = isThis || _persons.ContainsKey(all[start + 2]) ? start + 3
                : from < all.Count && !_smallWords.Contains(all[from]) && (from > start + 2 || SearchPhrase("to " + all[from], all[from]).FirstOrDefault()?.Pos != "verb")
                    ? from + (NounAt([.. all], from, true)?.Size ?? all.Count) : all.Count;
            if (end < all.Count)
            {
                string[] asked = [asks, .. all.GetRange(start + 2, end - start - 2), "not"];
                all.RemoveRange(start, end - start);
                all.InsertRange(start, asked);
            }
        }
        void Put(int at, int size, params string[] put)
        {
            all.RemoveRange(at, size);
            all.InsertRange(at, put);
        }
        bool IsSubject(string word) => word == "the" || _persons.ContainsKey(word) || _beforeThing.Contains(word) || _splitWhose.Contains(word);
        // "I wish I could go" and "if only I could go" are كاشكى كېتەلىسەم, if I could go.
        if (IsWish(all)) Put(0, all[2] == "that" ? 3 : 2, "if");
        // "What is the weather like" is "how is the weather".
        if (all.Count > 3 && all[0] == "what" && all[1] is ("is" or "was" or "are" or "were") && all[^1] == "like") Put(0, all.Count, ["how", .. all[1..^1]]);
        var asksWhom = all.Count > 3 && all[0] is ("who" or "whom" or "what") && (_whomAsks.Contains(all[1]) || (_being.Contains(all[1]) && all[^2].EndsWith("ing", StringComparison.Ordinal)));
        // "Who did you go with" is about كىم بىلەن, and so is "who did you meet".
        if (asksWhom && all.Count > 4)
        {
            var asked = all[0] == "whom" ? "who" : all[0];
            var isDone = _whomDone.TryGetValue(all[^1], out var done) && done.Contains(all[^2]);
            var said = isDone ? (asked == "who" ? "whom=" : "what=") : $"{asked}_{all[^1]}=";
            if (_whomWith.ContainsKey(said))
            {
                all[0] = said;
                if (!isDone) all.RemoveAt(all.Count - 1);
                if (all[^1] == "living") all[^1] = "dwelling";
            }
        }
        if (asksWhom && all.Count == 4 && all[0] is ("who" or "whom") && _metWith.Contains(all[3]) && !_metOnly.Contains(all[3])) all[0] = "who_with=";
        // "The more you read the more you learn" is قانچە ئوقۇسىڭىز شۇنچە ئۆگىنىسىز.
        bool StartsAt(int i) => i < all.Count && (_persons.ContainsKey(all[i]) || _beforeThing.Contains(all[i]));
        if (isThing && all[0] == "more" && StartsAt(1))
        {
            for (var i = 3; i + 1 < all.Count; i++)
            {
                var isBetter = all[i + 1] == "better" && i + 2 == all.Count;
                if (all[i] != "the" || !(isBetter || (all[i + 1] == "more" && StartsAt(i + 2)))) continue;
                Put(i, 2, isBetter ? ["so_much_more=", "good"] : ["so_much_more="]);
                Put(0, 1, ["how_much_more=", "if="]);
                break;
            }
        }
        // "If you read you learn" has two parts.
        if (all.Count > 4 && all[0] is ("if" or "when" or "whenever") && all[1] == "you" && all.IndexOf("you", 3) is > 0 and var second && second + 1 < all.Count && all[second - 1] is not ("so" or "then" or "and" or "or" or "but" or "that")) all.Insert(second, "so");
        // "Go there" is "go to there", ئۇ يەرگە بار.
        for (var i = 0; i + 1 < all.Count; i++) if (all[i] is ("go" or "goes" or "going" or "went" or "gone") && all[i + 1] == "there") all.Insert(i + 1, "to");
        // "Keep talking" is گەپ قىلىۋېرىڭ, and "he kept talking" گەپ قىلىۋەردى, one verb.
        var orders = all[0] == "please" ? 1 : 0;
        if (orders + 1 < all.Count && all[orders] == "keep")
        {
            var size = all[orders + 1] == "on" ? 2 : 1;
            if (orders + size < all.Count && all[orders + size].EndsWith("ing", StringComparison.Ordinal)) Put(orders, size, ["do_keep"]);
        }
        for (var i = 1; i + 1 < all.Count; i++)
        {
            if (all[i] is not ("keep" or "keeps" or "kept")) continue;
            var doing = all[i + 1] == "on" ? i + 2 : i + 1;
            if (doing < all.Count && all[doing].EndsWith("ing", StringComparison.Ordinal) && !_notDoing.Contains(all[doing])) Put(i, doing - i, [all[i] + "_doing"]);
        }
        // "Who is it for" is about it being for whom.
        if (all.Count > 3 && all[0] is ("who" or "whom") && all[1] is ("is" or "are" or "was" or "were") && all[^1] == "for") Put(0, all.Count, [.. all.GetRange(2, all.Count - 3), all[1], "who_for="]);
        // "I am allergic to nuts" has an allergy.
        for (var i = 1; i < all.Count; i++) if (all[i] == "allergic" && all[i - 1] is ("am" or "is" or "are" or "m" or "s" or "re")) Put(i - 1, 2, [all[i - 1] is ("is" or "s") ? "has" : "have", "an", "allergy"]);
        // "Two more books" are يەنە ئىككى كىتاب.
        for (var i = 0; i + 1 < all.Count; i++) if (all[i + 1] == "more" && (i + 2 >= all.Count || all[i + 2] != "than") && (_englishValues.ContainsKey(all[i]) || all[i].All(char.IsAsciiDigit))) Put(i, 2, ["yet_more=", all[i]]);
        // "Would you have come" asks كەلگەن بولاتتىڭىزمۇ, and "what would you have done" has a word that asks.
        var would = all.IndexOf("would");
        if (would is >= 0 and < 3 && would + 3 < all.Count && _persons.ContainsKey(all[would + 1]) && all[would + 2] == "have") Put(would, 2, [all[would + 1], would > 0 ? "would" : "would_it"]);
        // "If he had come" is ئەگەر ئۇ كەلگەن بولسا, and "if he had not come" كەلمىگەن بولسا.
        for (var i = 0; i + 3 < all.Count; i++)
        {
            if (all[i] != "if" || !_persons.ContainsKey(all[i + 1]) || all[i + 2] != "had") continue;
            var isNot = all[i + 3] == "not";
            var done = i + (isNot ? 4 : 3) < all.Count ? all[i + (isNot ? 4 : 3)] : "had";
            if (done != "had" && (IsPastForm(done) || _sameInPast.Contains(done) || done is "come" or "become" or "run")) Put(i, 3, isNot ? ["if_had", all[i + 1], "did"] : ["if_had", all[i + 1]]);
        }
        // "You are tired, aren't you" asks شۇنداقمۇ at its end.
        if (all.Count > 4 && all[^2] == "t" && _persons.ContainsKey(all[^1]) && _oppositeAsked.ContainsKey(all[^3])) Put(all.Count - 3, 3, ["is_that_so="]);
        // "Neither he nor I" is نە ئۇ نە مەن.
        if (all.Contains("neither"))
            for (var i = 1; i < all.Count; i++)
            {
                if (all[i] != "nor") continue;
                all[i] = "nor=";
                // "Neither you nor I know" is what we don't know.
                if (i + 2 >= all.Count || all[i + 2] is "or" or "nor" || !_persons.ContainsKey(all[i - 1]) || !_persons.ContainsKey(all[i + 1])) continue;
                string[] two = [all[i - 1], all[i + 1]];
                all.Insert(i + 2, two.Any(word => word is "i" or "we") ? "we" : "he");
            }
        // "On the other side of the street" is across it.
        for (var i = 0; i + 5 < all.Count; i++) if (string.Join(' ', all.GetRange(i, 5)) == "on the other side of") Put(i, 5, ["across"]);
        for (var i = 0; i + 1 < all.Count; i++)
        {
            string word = all[i], next = all[i + 1], before = i > 0 ? all[i - 1] : "", whom = next != "with" ? next : i + 2 < all.Count ? all[i + 2] : "";
            // "I am living here" is about where one lives, not about being alive.
            if (word == "living" && i > 0 && next is ("in" or "with" or "at" or "here" or "there" or "near" or "alone")) all[i] = "dwelling";
            // "Walk home" and "take me home" are about the way there: ئۆيگە.
            if (next == "home" && ((i > 0 && _objectPronouns.ContainsKey(word) && !_being.Contains(before)) || (_homeward.Contains(word) && !word.StartsWith("go", StringComparison.Ordinal) && word != "went"))) all.Insert(i + 1, "to");
            // "He met my friend" is "he met with my friend", دوستۇم بىلەن.
            else if (_metWith.Contains(word) && !_being.Contains(before) && (next == "with" || !_metOnly.Contains(word)) && (_objectPronouns.ContainsKey(whom) || _splitWhose.Contains(whom)))
            {
                if (next == "with") all[i + 1] = "with=";
                else all.Insert(i + 1, "with=");
                if (word == "talk" && (i == 0 || (i == 1 && before == "to"))) all[i] = "talk=";
            }
            // "He taught my son English" is "he taught English to my son".
            else if ((word is "teach" or "teaches" or "taught" or "teaching") && _splitWhose.Contains(next) && i + 4 == all.Count && _agedPeople.Contains(all[i + 2]) && _tongues.ContainsKey(all[i + 3])) Put(i + 1, 3, [all[i + 3], "to", all[i + 1], all[i + 2]]);
            // "He taught my son" is "he taught to my son", ئوغلۇمغا.
            else if ((word is "teach" or "teaches" or "taught" or "teaching" or "tell" or "tells" or "told") && _splitWhose.Contains(next) && i + 2 < all.Count && _agedPeople.Contains(all[i + 2]) && (i + 3 == all.Count || all[i + 3] == "to" || (all[i + 3] == "not" && i + 4 < all.Count && all[i + 4] == "to"))) all.Insert(i + 1, "to");
            // "Class starts at eight" is about a lesson.
            else if (word == "class" && _lessons.Contains(next)) all[i] = "lesson";
            // "Eight hours a day" is so many every day.
            else if (next == "a" && i + 2 < all.Count && Regex.IsMatch(word, "^(hour|minute|day|week|month)s?$") && all[i + 2] is ("day" or "week" or "month" or "year")) all[i + 1] = "every";
            // "He just left" was only now: ئەمدىلا.
            else if (word == "just" && i > 0 && (before is "have" or "has" or "had" or "ve" or "s" || _persons.ContainsKey(before)) && (IsPastForm(next) || next == "come")) all[i] = "just=";
        }
        // "I waited for an hour" is about one of them.
        for (var i = 0; i + 2 < all.Count; i++) if (all[i] == "for" && all[i + 1] is "a" or "an" && _lasting.Contains(all[i + 2])) all[i + 1] = "one";
        // "About ten people" is roughly so many.
        for (var i = 0; i + 1 < all.Count; i++)
        {
            if (!_roughlyWords.Contains(all[i]) || CountOf(all[i + 1]) < 2 || !(i == 0 || _roughlyAlways.Contains(all[i]) || _roughlyAfter.Contains(all[i - 1]))) continue;
            if (i > 0 && all[i - 1] == "at") (all[i - 1], all[i]) = (_roughlySaid, "at");
            else all[i] = _roughlySaid;
        }
        // "Even though" and "though" are "although".
        for (var i = 0; i + 2 < all.Count; i++)
        {
            if (all[i] == "even" && all[i + 1] == "though") Put(i, 2, "although");
            else if (all[i] == "though" && IsSubject(all[i + 1])) all[i] = "although";
        }
        // "I got a letter" is about taking it.
        for (var i = 1; i + 2 < all.Count; i++)
        {
            var (ahead, isGot) = (all[i - 1], all[i] == "got");
            if (!(isGot ? _persons.ContainsKey(ahead) : all[i] == "get" && (ahead == "t" || _oppositeHelpers.Contains(ahead) || (i > 1 && _oppositeHelpers.Contains(all[i - 2]) && _persons.ContainsKey(ahead))))) continue;
            if ((all[i + 1] is not ("a" or "an" or "the") && !_splitWhose.Contains(all[i + 1]) && CountOf(all[i + 1]) == 0) || _notGot.Contains(all[i + 2])) continue;
            Put(i++, 1, isGot ? ["did", "get="] : ["get="]);
        }
        // "I speak Uyghur" is about the language: ئۇيغۇرچە.
        for (var i = 1; i < all.Count; i++)
        {
            var by = i > 2 && all[i - 1] == "little" && all[i - 2] == "a" ? i - 3 : _objectPronouns.ContainsKey(all[i - 1]) ? i - 2 : i - 1;
            if (_tongues.ContainsKey(all[i]) && by >= 0 && _tongueVerbs.Contains(all[by]) && (i + 1 == all.Count || _smallWords.Contains(all[i + 1])
                || SearchPhrase(all[i + 1], all[i + 1]).FirstOrDefault()?.Pos is not ("noun" or "name")))
            {
                all[i] += "=";
                if (by == i - 3) Put(i - 2, 2, ["a_little="]);
            }
        }
        // "I am going to sleep" is ئۇخلايمەن, not "I am falling asleep".
        var going = all.IndexOf("going");
        // "I am not going to eat" is "I will not eat", but "I am not going to school" is about the way there.
        if (going > 1 && going + 2 < all.Count && all[going + 1] == "to" && _goingsNot.Contains(all[going - 2] + " " + all[going - 1]))
        {
            var next = all[going + 2];
            if (_goingsTo.Contains(next)) Put(going - 2, 3, ["will", "not", "go"]);
            else if (next is "be" or "have" || (!_smallWords.Contains(next) && !IsKnown("go to " + next) && SearchPhrase("to " + next, next).FirstOrDefault()?.Pos == "verb")) Put(going - 2, 4, ["will", "not"]);
        }
        else if (going > 0 && going + 2 < all.Count && all[going + 1] == "to" && _goingsTo.Contains(all[going + 2]) && all.Take(going).Any(_goingsIs.Contains)) all[going + 2] += "=";
        // "I was going to eat" is about meaning to, but "I was going to school" about the way there.
        if (going >= 0 && going + 2 < all.Count && all[going + 1] == "to" && (all[going + 2] is "be" or "have" or "sleep" || (!_smallWords.Contains(all[going + 2]) && !IsKnown("go to " + all[going + 2]) && SearchPhrase("to " + all[going + 2], all[going + 2]).FirstOrDefault()?.Pos == "verb")))
        {
            if (going > 2 && _goingsWasNot.Contains(all[going - 2] + " " + all[going - 1])) Put(going - 2, 3, ["did", "not", "intend"]);
            else if (going > 1 && _goingsWas.Contains(all[going - 1]) && all[going + 2] is "be" or "have") Put(going - 1, 2, ["intended"]);
            else if (going > 1 && _goingsWas.Contains(all[going - 1])) all[going] = "about";
            else if (going == 2 && _goingsWas.Contains(all[0]) && _persons.ContainsKey(all[1])) Put(0, 3, ["did", all[1], "intend"]);
        }
        string? WordAt(int i) => i < all.Count ? all[i] : null;
        for (var i = 0; i < all.Count; i++)
        {
            // "He got me a book" is ئېلىپ بەردى, got it for me.
            if (_gets.TryGetValue(all[i], out var getter) && WordAt(i + 1) is { } forWhom && forWhom != "it" && _objectPronouns.ContainsKey(forWhom) && (WordAt(i + 2) is "a" or "an" or "some") && i + 3 < all.Count)
                Put(i, 1, getter == "" ? ["get=="] : [getter, "get=="]);
            // "Somewhere else" is one place, باشقا يەر.
            if (i > 0 && all[i] == "somewhere" && WordAt(i + 1) == "else") Put(i, 2, ["elsewhere="]);
            // "A light bag" and "it is very light" are about weight, and "two open doors" about how they are.
            if (_howItIs["words"].Contains(all[i]))
            {
                var last = i == 0 ? null : all[i - 1] == "t" && i > 1 ? all[i - 2] : all[i - 1];
                var after = WordAt(i + 1);
                var isLast = after is null || _howItIs["then"].Contains(after);
                var isBefore = !isLast && (last is null ? isThing || all[i] == "light" : _beforeThing.Contains(last) || CountOf(last) > 1) && !IsKnown($"{all[i]} {after}") && NounAt([.. all], i + 1, true) is not null;
                if (isBefore || (isLast && last is not null && _howItIs["after"].Contains(last) && !all.Contains("there") && (last != "not" || (i > 1 && _being.Contains(all[i - 2]))))) all[i] += "=";
            }
            // "This well is deep" is about water, "he works well" is not.
            bool IsWell(int at) => at == 0 ? isThing : _howItIs["well"].Contains(all[at - 1]);
            if (all[i] == "well" && (i + 1 == all.Count || all[i + 1] == "s" || _smallWords.Contains(all[i + 1]) || _being.Contains(all[i + 1]))
                && (IsWell(i) || (i > 0 && IsWell(i - 1) && SearchPhrase(all[i - 1], all[i - 1]).FirstOrDefault()?.Pos == "adjective"))) all[i] = "well==";
            // Eyes that are closed are يۇمۇق, a door is يېپىق.
            if (all[i] is "closed" or "shut" && all.Take(i).Any(_eyes.Contains)) all[i] += "=";
            // "They won" is no "won't", and "she grew flowers" is about growing them.
            var thing = i + (WordAt(i + 1) is { } givenTo && _objectPronouns.ContainsKey(givenTo) ? 2 : 1);
            var given = thing + (WordAt(thing) is { } leading && (leading is "the" or "some" or "a" or "these" or "those" or "this" or "that" || _splitWhose.Contains(leading)) ? 1 : 0);
            if (all[i] != "passing" && _acting.TryGetValue(all[i], out var acts) && (all[i] == "won" ? WordAt(i + 1) != "t"
                : all[i].StartsWith("pass", StringComparison.Ordinal) ? _acting["passing"].Contains(WordAt(given))
                : given < all.Count && !_smallWords.Contains(all[given]) && NounAt([.. all], given, true) is not null))
                Put(i, 1, acts);
            // "Two glasses of water" are not for the eyes.
            if (i > 0 && (all[i] is "glass" or "glasses") && WordAt(i + 1) == "of" && CountOf(all[i - 1]) > 0) Put(i++, 0, ["drinking"]);
            // "My phone is broken" is بۇزۇلدى, though a window is چېقىلدى.
            if (i > 0 && WordAt(i + 1) == "broken" && i + 2 == all.Count && _breaks.TryGetValue(all[i], out var breaker) && _machines.Contains(all[i - 1])) Put(i, 2, [breaker, "broken", "down"]);
            // "A man named Ali" has that name, ئىسىملىك.
            if (i > 0 && _named.Contains(all[i]) && (i > 1 ? all[i - 2] is "a" or "an" : _namedThings.Contains(all[0])) && WordAt(i + 1) is { } name && !_smallWords.Contains(name) && (all[i] == "named" || SearchPhrase(name, name).FirstOrDefault() is { Pos: "name" } or { Meanings: [[>= 'A' and <= 'Z', ..], ..] })) Put(i, 1, ["having", "the", "name"]);
        }
        // "What is the name of this village" asks for a name, not "what is your name".
        if (all.Count > 5 && all[0] == "what" && (all[1] is "is" or "s" or "was") && all[2] == "the" && all[3] == "name" && all[4] == "of")
        {
            Put(0, 2, []);
            Put(all.Count, 0, ["what"]);
        }
        // "Let's go to school" is بارايلى, though "let's go" alone is قېنى ماڭايلى.
        for (var i = 2; i + 1 < all.Count; i++)
            if (all[i] == "go" && all[i - 2] == "let" && all[i - 1] is ("s" or "us") && (all[i + 1] == "there" || (all[i + 1] == "to" && all.Count > i + 2))) all[i] = "go=";
        // "He asked me to come" is ئۆتۈندى, but "he asked me" and "he asked the way" سورىدى.
        for (var i = 0; i + 3 < all.Count; i++)
        {
            var next = _objectPronouns.ContainsKey(all[i + 1]) ? i + 2 : i + 3;
            var to = all[next] == "not" ? next + 1 : next;
            if (to >= all.Count) continue;
            if (!_asksThat.TryGetValue(all[i], out var asker) || all[to] != "to" || to + 1 >= all.Count || (next == i + 3 && _smallWords.Contains(all[i + 2]))
                || SearchPhrase("to " + all[to + 1], all[to + 1]).FirstOrDefault()?.Pos != "verb") continue;
            Put(i, 1, asker == "" ? ["ask="] : [asker, "ask="]);
            break;
        }
        // "It takes two hours" is كېتىدۇ, and "he moved here" كۆچتى.
        for (var i = 1; i < all.Count; i++)
        {
            var by = i + 1 < all.Count && _objectPronouns.ContainsKey(all[i + 1]) ? i + 2 : i + 1;
            var isOne = by < all.Count && all[by] is "a" or "an";
            var isIt = all.IndexOf("it") is var it && it >= 0 && it < i;
            var isLong = _takes.ContainsKey(all[i]) && (isIt || !(_persons.ContainsKey(all[i - 1]) || _smallWords.Contains(all[i - 1]) || all.Contains("off")))
                && ((all[0] == "how" && all[1] == "long") || (isIt && by < all.Count && all[by] == "time") || new[] { 2, 3 }.Any(size => by + size <= all.Count
                    && _spans.Contains(all[by + size - 1]) && (isOne || CountOf(string.Join(' ', all.GetRange(by, size - 1))) > 0)));
            if (!isLong && !(_moves.ContainsKey(all[i]) && i + 1 < all.Count && _movesTo.Contains(all[i + 1]))) continue;
            if (isLong && isOne) all[by] = "one";
            var does = (isLong ? _takes : _moves)[all[i]];
            var mark = isLong ? "take=" : "move=";
            Put(i, isLong ? by - i : 1, does == "" ? [mark] : [does, mark]);
            break;
        }
        // "He made me laugh" is كۈلدۈردى, a verb of its own.
        for (var i = 0; i + 2 < all.Count; i++)
        {
            if (!_makes.TryGetValue(all[i], out var helper)) continue;
            var next = all[i + 1] == "the" || _splitWhose.Contains(all[i + 1]) ? i + 2 : i + 1;
            var end = _objectPronouns.ContainsKey(all[i + 1]) ? i + 2 : _smallWords.Contains(all[next]) ? all.Count : next + (NounAt([.. all], next, true)?.Size ?? all.Count);
            if (end >= all.Count || _smallWords.Contains(all[end])) continue;
            var doing = all[end];
            if (SearchPhrase("to " + doing, doing).FirstOrDefault() is not { Pos: "verb" } found || (_objectVerbs.Contains(found.Stem) && !(_objectPronouns.ContainsKey(all[i + 1]) && end + 1 == all.Count && doing is ("eat" or "drink" or "read" or "write" or "wait"))) || found.Stem.Contains(' ')
                || (end + 1 < all.Count && !_smallWords.Contains(all[end + 1])) || SearchPhrase(doing, doing).FirstOrDefault()?.Pos == "adjective") continue;
            string[] put = [.. helper != "" ? [helper] : Array.Empty<string>(), "make_" + doing, .. all.GetRange(i + 1, end - i - 1)];
            Put(i, end - i + 1, put);
            break;
        }
        // "As soon as he came" and "every time he comes" begin as "when he came" does.
        foreach (var opening in _clauses.Keys.Where(name => name.Contains('_')))
        {
            var size = opening.Split('_').Length;
            var at = Enumerable.Range(0, Math.Max(all.Count - size - 1, 0)).Where(i => string.Join('_', all.GetRange(i, size)) == opening).Select(i => (int?)i).FirstOrDefault();
            if (at is not { } place || !IsSubject(all[place + size])) continue;
            Put(place, size, opening);
            if (opening == "so_that" && place + 2 < all.Count && all[place + 2] is "can" or "could" or "may" or "might" or "will" or "would") all.RemoveAt(place + 2);
        }
        // "I have never been there" is about going.
        var been = all.IndexOf("been");
        var hasGone = been > 0 && WordAt(been + 1) == "there" && WordAt(been + 2) is not ("for" or "since") && all[..been].Exists(word => word is "have" or "has" or "had" or "ve" or "s");
        if (hasGone || (been > 0 && WordAt(been + 1) is "there" or "here" && _persons.ContainsKey(all[0]) && all.Contains("never"))) all.Insert(been + 1, "to");
        // "Have you ever seen it" asks as "have you seen it" does: only "never" is ھەرگىز.
        var ever = all.IndexOf("ever");
        if (ever > 1 && ever + 1 < all.Count && all[0] is "do" or "does" or "did" or "have" or "has" or "had" && all[ever - 1] != "hardly") all.RemoveAt(ever);
        // "Does it matter" is "is it important", and "it costs a lot" is "it is expensive".
        static string Is(string verb) => verb is "does" or "matters" or "costs" ? "is" : "was";
        var price = all.FindIndex(Math.Min(1, all.Count), word => word is "cost" or "costs");
        var isDear = price > 0 && string.Join(' ', all[(price + 1)..]) is "much" or "a lot" or "a lot of money";
        if (all.Count == 3 && all[0] is "does" or "did" && all[1] is "it" or "this" or "that" && all[2] == "matter") (all[0], all[2]) = (Is(all[0]), "important");
        else if (all.Count == 2 && all[0] is "it" or "this" or "that" && all[1] is "matters" or "mattered") Put(1, 1, [Is(all[1]), "important"]);
        else if (isDear && price > 1 && all[0] is "does" or "did")
        {
            all[0] = Is(all[0]);
            Put(price, all.Count - price, ["expensive"]);
        }
        else if (isDear && all[^1] != "much" && !_oppositeHelpers.Contains(all[0]) && !_oppositeHelpers.Contains(all[price - 1]) && all[price - 1] is not ("not" or "t" or "to")) Put(price, all.Count - price, [Is(all[price]), "expensive"]);
        // "The bus is full" is لىق تولغان, though a person or the moon is not.
        if (all.Count > 2 && all[^1] == "full" && (_being.Contains(all[^2]) || (_being.Contains(all[0]) && all.Count > 3)) && !all.Exists(word => _notFull.Contains(word) || (word != "it" && _persons.ContainsKey(word)))) all[^1] = "packed";
        // "Good at chess" is شاھماتقا ماھىر, skilful to it.
        for (var i = 0; i + 2 < all.Count; i++)
        {
            if (all[i] != "good" || all[i + 1] != "at") continue;
            if (!_smallWords.Contains(all[i + 2]) && !_notSkilled.Contains(all[i + 2]) && !IsKnown("good at " + all[i + 2])) Put(i, 2, ["skillful", "to"]);
            break;
        }
        var isHowMuch = all.Count > 2 && all[0] == "how" && all[1] == "much";
        // "How much does this book cost" is "how much is this book", and "it costs ten dollars" is about its price.
        if (isHowMuch && _cost.Contains(all[^1]) && all[2] is "do" or "does" or "did" or "will")
        {
            all[2] = "is";
            all.RemoveAt(all.Count - 1);
        }
        // "How old is your house" asks how many years it has been for it: ئۆيىڭىزگە نەچچە يىل بولدى.
        if (all.Count > 4 && all[0] == "how" && all[1] == "old" && all[2] is "is" or "are" && _oldThings.Contains(all[^1]) && IsObjectOnly([.. all], 3))
        {
            Put(0, 3, ["to"]);
            all.AddRange(["how", "many", "years", "has", "it", "been"]);
        }
        // "How much is this book" asks of the book: بۇ كىتاب قانچە پۇل.
        if (isHowMuch && all[2] is "is" or "are" && all.Count > 4 && IsObjectOnly([.. all], 3))
        {
            all.RemoveRange(0, 3);
            all.AddRange(["how", "much", "is", "it"]);
        }
        // "He no longer works" is "he does not work anymore".
        for (var i = 1; i + 2 < all.Count; i++)
        {
            if (all[i] != "no" || all[i + 1] != "longer") continue;
            var works = all[i + 2];
            if (_being.Contains(all[i - 1]) || _oppositeHelpers.Contains(all[i - 1])) Put(i, 2, "not");
            else
            {
                var plain = FormsOf(works).Skip(1).FirstOrDefault(form => SearchPhrase("to " + form, form).FirstOrDefault()?.Pos == "verb");
                Put(i, 3, plain is null ? "don" : works.EndsWith('s') ? "doesn" : "didn", "t", plain ?? works);
            }
            all.Add("anymore");
            break;
        }
        var costs = all.FindIndex(1, _cost.Contains);
        // "It cost me ten dollars" is about its price too.
        if (costs > 0 && costs + 1 < all.Count && (!_costNot.Contains(all[costs + 1]) || (all[costs + 1] != "of" && costs + 2 < all.Count && CountOf(all[costs + 2]) > 0)))
        {
            var owner = all[costs - 1];
            if (owner == "it") Put(costs - 1, 2, "its", "price");
            else if (!_smallWords.Contains(owner) && SearchPhrase("a " + owner, owner).FirstOrDefault()?.Pos is "noun" or "name") Put(costs, 1, "s", "price");
        }
        for (var i = 0; i < all.Count; i++)
        {
            if (all[i] == "unable" && i > 0 && i + 1 < all.Count && all[i + 1] == "to" && _being.Contains(all[i - 1])) Put(i++, 1, "not", "able");
            var word = all[i];
            var before = i > 0 ? all[i - 1] : "";
            if (new[] { word }.Concat(FormsOf(word).Skip(1)).FirstOrDefault(_opposites.ContainsKey) is not { } root) continue;
            var verb = _opposites[root];
            var isRoot = word == root;
            if (isRoot && (i == 0 || (before == "to" && i == 1) || (i == 2 && all[0] == "don" && before == "t")))
            {
                // "Don't disobey" is "obey".
                if (i == 2) Put(0, 3, verb);
            }
            else if (isRoot && before == "not") Put(--i, 2, verb);
            // "He didn't disagree" is "he did agree".
            else if (isRoot && before == "t" && i > 1 && all[i - 2] is "don" or "doesn" or "didn")
            {
                i -= 2;
                Put(i, 3, all[i][..^1], verb);
            }
            else if (isRoot && before == "to") Put(i - 1, 2, "not", "to", verb);
            else if (isRoot && (_oppositeHelpers.Contains(before) || (_oppositeHelpers.Contains(all[0]) && i == 2 && _persons.ContainsKey(before)))) Put(i++, 1, "not", verb);
            else if (word.EndsWith("ing", StringComparison.Ordinal) || before == "t") continue;
            else
            {
                Put(i, 1, word.EndsWith('s') ? "doesn" : isRoot ? "don" : "didn", "t", verb);
                i += 2;
            }
        }
        return [.. all];
    }

    /// <summary>"Right" with a mark where it is about what is said or done, and "erred" for a person who was wrong.</summary>
    private string[] RightOf(string[] words)
    {
        List<string> all = [.. words];
        for (var i = 1; i < all.Count; i++)
        {
            if (!_rightWords.Contains(all[i]) || (i + 1 < all.Count && (!_smallWords.Contains(all[i + 1]) || _rightAfter.Contains(all[i + 1])))) continue;
            var start = i;
            while (start > 0 && (_agedBetween.Contains(all[start - 1]) || _rightModes.Contains(all[start - 1]) || _rightBetween.Contains(all[start - 1])) && all[start - 1] != "the") start--;
            var isAsked = start == i && _being.Contains(all[0]);
            var has = all.GetRange(start, i - start);
            if (!isAsked && !has.Any(word => _being.Contains(word) || word == "be")) continue;
            var isPerson = start > 0 && _persons.ContainsKey(all[start - 1]) && all[start - 1] is not ("it" or "they" or "=");
            var isWrong = isPerson && all[i] == "wrong";
            if (isWrong && !isAsked && has.Count == 1 && has[0] != "been")
            {
                all.RemoveRange(start, 2);
                all.Insert(start, "erred");
            }
            else if (isWrong && has.Count == 2 && _rightModes.Contains(has[0]) && has[1] == "be")
            {
                all.RemoveRange(i - 1, 2);
                all.Insert(i - 1, "err");
            }
            else all[i] += isPerson && !isWrong ? "==" : "=";
        }
        return [.. all];
    }

    /// <summary>"Old" with a mark where it is about a person: "old=" in "he is old" and "old==" in "as old as me".</summary>
    private string[] AgedOf(string[] words)
    {
        bool IsPerson(string word) => _agedPeople.Contains(word) || (_persons.ContainsKey(word) && word is not ("it" or "they" or "="));
        return [.. words.Select((word, i) =>
        {
            if (word is not ("old" or "oldest")) return word;
            var next = i + 1 < words.Length ? words[i + 1] : null;
            if (word == "old" && i > 0 && words[i - 1] == "as" && next == "as")
                return words.Skip(i + 2).Take(2).Any(one => IsPerson(one) || (one is not ("it" or "them") && _objectPronouns.ContainsKey(one))) ? "old==" : word;
            var isNamed = next is not null && _agedPeople.Contains(next) && !IsExact($"{word} {next}") && !(word == "old" && _former.Contains(next));
            var subject = i - 1;
            while (subject >= 0 && _agedBetween.Contains(words[subject])) subject--;
            var isSaid = subject >= 0 && (subject < i - 1 || _being.Contains(words[0])) && IsPerson(words[subject]) && (next is null || (_smallWords.Contains(next) && next != "as"));
            return isNamed || isSaid ? word + "=" : word;
        })];
    }

    /// <summary>Words as they were typed, with "don t" as "don't" again.</summary>
    private static string ReplaceFirst(string text, string find, string put) =>
        text.IndexOf(find, StringComparison.Ordinal) is >= 0 and var at ? text[..at] + put + text[(at + find.Length)..] : text;

    private string AsSaid(string[] words) => string.Concat(_said.Aggregate(string.Join(' ', words), (text, pair) => ReplaceFirst(" " + text, " " + pair[0], " " + pair[1]).Trim()).Split(' ').Select(Unmarked).Where(word => word != "").Select(word => _short.Contains(word) ? "'" + word : word == "i" ? " I" : " " + word)).Trim();

    /// <summary>
    /// What someone has, or what there is: "I have a book" is كىتابىم بار and "is there water" سۇ بارمۇ. "I have eaten", "I have to go" and
    /// "I have a cold" are none of these.
    /// </summary>
    private (int Size, Entry Entry)? HasThing(string[] words, int at, string? later = null, string opening = "", string? giving = null)
    {
        if (later is null && HavingLater(words, at) is { } willHave) return willHave;
        // "There must be a way" is يول بولۇشى كېرەك.
        if (later is null && words.Contains("there") && LaterBe(words, at) is { } willBe && willBe.Asked[at] == "there")
        {
            if (HasThing([.. willBe.Asked, .. words[(at + willBe.Size)..]], at, willBe.Become) is not { } same) return null;
            var length = same.Size - 2 + willBe.Size;
            return (length, same.Entry with { Meanings = [AsSaid(words[at..(at + length)])] });
        }
        var text = string.Join(' ', words[at..]);
        if (_havingPatterns.Select(pattern => pattern.Match(text)).FirstOrDefault(m => m.Success) is not { } match) return null;
        string Group(string name) => match.Groups[name].Value;
        string ask = Group("ask"), who = Group("who"), not = Group("not"), have = Group("have"), how = Group("how"), before = at > 0 ? words[at - 1] : "";
        bool isYet = _yet.Contains(before), isIf = before == "if" || isYet, isMany = Regex.IsMatch(how, "lot|m[au]"), isWhen = before == "when" && have != "" && ask == "" && !have.StartsWith("need", StringComparison.Ordinal) && who != "there";
        if ((ask == "" && have == "") || (not != "" && isMany) || (!isIf && !isWhen && _notAfter.Contains(before)) || _asking.ContainsKey(before) || before == "t" || (who == "i" && before == "and" && !words[..at].Contains("i"))) return null;
        var next = at + match.Value.Trim().Split(' ').Length;
        // "I need a key" is said much as "I have a key" is: ماڭا ئاچقۇچ كېرەك.
        var isNeed = have.StartsWith("need", StringComparison.Ordinal);
        var saying = isNeed ? _needing : _having;
        // "There is no one" is not "no" with "one".
        var isNoOne = who == "there" && how == "no" && next < words.Length && words[next] == "one";
        if (isNoOne) next--;
        // "I have one hour" is no "one watch".
        if (how == "one" && next < words.Length && _spans.Contains(words[next])) return null;
        for (var size = 2; size > 0 && who == "there" && have != "" && not == "" && (how == "" || isNoOne); size--)
        {
            if (next + size > words.Length || !_nobodyThere.TryGetValue(string.Join(' ', words[next..(next + size)]), out var none)) continue;
            if (later is not null) return null;
            var there = $"{none} {_having[isIf ? "ifNot" : "no"]}{(have is "was" or "were" && !isIf ? " " + _having["past"] : "")}";
            return (next + size - at, InWords(there, AsSaid(words[at..(next + size)])) with { Pos = "pronoun" });
        }
        // "I need you" is ماڭا سىز كېرەك.
        var needed = isNeed && how == "" && next < words.Length && (next + 1 == words.Length || _smallWords.Contains(words[next + 1])) ? _neededWho.GetValueOrDefault(words[next]) : null;
        if (next >= words.Length || (_smallWords.Contains(words[next]) && needed is null) || words[next] == "twice" || ((later is null || who != "there") && _notOwned.Contains(words[next])) || (later is not null && who != "there" && giving is null && _eaten.Contains(words[next]))) return null;
        var word = words[next];
        if (who != "there" && !isNeed)
        {
            if (how == "" && !_manyWords.Contains(word) && (word.EndsWith("ed", StringComparison.Ordinal) || (word.EndsWith("ing", StringComparison.Ordinal) && !word.EndsWith("thing", StringComparison.Ordinal))
                || _sameInPast.Contains(word) || _irregular.ContainsKey(word))) return null;
            // "To have a cold" and "to have lunch" are verbs.
            var isEnough = word == "enough" && next + 1 < words.Length && !_smallWords.Contains(words[next + 1]);
            for (var size = isEnough ? 4 : 1; size <= 3 && next + size <= words.Length; size++)
            {
                var phrase = "have " + (how is "a" or "an" ? how + " " : "") + string.Join(' ', words[next..(next + size)]);
                if (giving is null && IsKnown(phrase) && SearchPhrase("to " + phrase, phrase).FirstOrDefault()?.Pos == "verb") return null;
            }
        }
        // "I have nothing" is ھېچنېمەم يوق, and "I don't have anything" as well.
        var whole = how == "no" && word == "one" ? "no one" : how == "" ? word : "";
        // "Nothing to eat" is not having "anything to eat".
        var toDo = who != "there" && whole.EndsWith("thing", StringComparison.Ordinal) ? NounAt([.. words[..next], "anything", .. words[(next + 1)..]], next, false) : null;
        var isMore = toDo is { Size: > 1 };
        var own = who == "there" || isMore ? null : _had.GetValueOrDefault(whole);
        var isNone = own?.Length == 2 || (isMore && whole == "nothing");
        var from = isNone || not != "" ? 0 : 2;
        var glue = own is null ? "" : own[from];
        var found = needed is not null ? (InWords(needed, word) with { Pos = "pronoun", Stem = needed }, 1, false) : own is null ? isMore ? toDo : NounAt(words, next, false) : (Lookup(own[from + 1])[0] with { Pos = "pronoun" }, 1, false);
        var lead = isMany ? _having["many"] : how == "one" ? "بىر" : how == "any more" ? (not == "" ? "يەنە" : "") : how == "more" ? "تېخىمۇ كۆپ" : "";
        // "I have a bigger one" is چوڭرىقى بار.
        var isOne = false;
        if (found is null && (how is "a" or "an") && next + 1 < words.Length && words[next + 1] == "one")
        {
            var better = Compared(words, next);
            var quality = better is { } known ? known.Size == 1 ? known.Entry : null : SearchPhrase(word, word).FirstOrDefault();
            if (quality is { Pos: "adjective" } && WithEnding(quality, "his-her-its-their") is { } whichOne)
            {
                found = (InWords(whichOne, word + " one") with { Pos = "adjective", Stem = quality.Stem }, 2, false);
                isOne = true;
            }
        }
        if (found is null)
        {
            // "I have more interesting books" is about how interesting they are.
            if (how.EndsWith("more", StringComparison.Ordinal)) return null;
            if (SearchPhrase(word, word).FirstOrDefault() is not { } first || (word != "another" && first.Pos is not ("adjective" or "numeral"))) return null;
            found = NounAt(words, next + 1, true);
            lead = $"{lead} {(word == "another" ? _amountWords["another"].Any : first.Lemma)}".Trim();
            next++;
        }
        if (found is not { } thing) return null;
        var end = next + thing.Size;
        // "I have a school bag" is about the bag, and "a cup of tea" about the tea.
        if (end < words.Length && (words[end] is "s" or "of" || (words[end] != "here" && !(_relations.ContainsKey(words[end]) && end + 1 < words.Length) && !_smallWords.Contains(words[end]) && !_times.Contains(words[end])
            && SearchPhrase(words[end], words[end]).FirstOrDefault()?.Pos is "noun" or "name"))) return null;
        bool isNo = not != "" || how == "no" || isNone, isAsked = ask != "" && !isIf, isPast = Regex.IsMatch($"{ask} {not} {have}", @"\b(did|had|was|were|needed)");
        List<string> tags = thing.IsPlural && lead == "" && !isNo && !isAsked && !isIf ? ["plural"] : [];
        if (giving is { Length: > 0 }) tags.Add(giving);
        else if (giving is null && !isNeed && !isOne && _havers.TryGetValue(who, out var owner)) tags.Add(owner);
        var lemma = tags.Count == 0 ? thing.Entry.Lemma : Decline(thing.Entry.Stem, [.. tags]).FirstOrDefault();
        if (lemma is null || (isAsked && isNo) || (later is not null && (isNo || isIf))) return null;
        var uyghur = $"{lead} {glue}{lemma} {later ?? saying[isWhen ? (isNo ? "whenNot" : "when") : isIf ? (isNo ? "ifNot" : "if") : isNo ? "no" : isAsked ? (isPast ? "askedPast" : "asked") : "yes"]}".Trim();
        if (isYet) uyghur = Regex.Replace(uyghur, "ا$", "ىمۇ");
        if (isPast && !isIf && !isWhen && !isAsked) uyghur += " " + _having["past"];
        if (opening != "") uyghur = $"{opening} {uyghur}";
        if (isNeed) uyghur = $"{_needing.GetValueOrDefault(who)} {uyghur}".Trim();
        return (end - at, InWords(uyghur, AsSaid(words[at..end])) with { Pos = thing.Entry.Pos, Stem = thing.Entry.Stem });
    }

    /// <summary>"I will have a car" is ماشىنام بولىدۇ, "who has a car" كىمنىڭ ماشىنىسى بار and "can I have a pen" قەلەم بېرەمسىز.</summary>
    private (int Size, Entry Entry)? HavingLater(string[] words, int at)
    {
        if (at >= words.Length) return null;
        string who = words[at], before = at > 0 ? words[at - 1] : "";
        bool isAsked = at == 0 && who == "who", isGiven = at == 0 && who is ("can" or "could" or "may");
        if (!isAsked && !isGiven && (who == "=" || !_havers.ContainsKey(who) || _notAfter.Contains(before) || before == "t")) return null;
        var from = isGiven ? at : at + 1;
        var table = isAsked ? _havingAsker : isGiven ? _havingGiving : _havingLater;
        for (var size = 4; size > 0; size--)
        {
            if (from + size >= words.Length || !table.TryGetValue(string.Join(' ', words[from..(from + size)]), out var said)) continue;
            var parts = said.Split('|');
            // "Can I have this" is بۇنى بېرەمسىز.
            for (var more = 2; isGiven && more > 0; more--)
                if (from + size + more is var end && end <= words.Length && _havingGiven.TryGetValue(string.Join(' ', words[(from + size)..end]), out var given) && (end == words.Length || _smallWords.Contains(words[end])))
                    return (end - at, InWords($"{given} {parts[1]}", AsSaid(words[at..end])) with { Pos = "pronoun" });
            var isThe = isGiven && words[from + size] == "the";
            var skipped = from + size + (isThe ? 1 : 0);
            if (HasThing([isAsked ? "he" : isGiven ? "i" : who, "have", .. words[skipped..]], 0, parts[1], parts[0], isGiven ? (isThe ? "accusative" : "") : null) is not { } found) return null;
            var length = found.Size - 2 + skipped - at;
            return (length, found.Entry with { Meanings = [AsSaid(words[at..(at + length)])] });
        }
        return null;
    }

    /// <summary>
    /// "It will be hot" is ئىسسىق بولىدۇ, and "it may be true" راست بولۇشى مۇمكىن: how many words that takes, what stands after the word, and
    /// the same with "is".
    /// </summary>
    private (int Size, string Become, string[] Asked)? LaterBe(string[] words, int at)
    {
        var match = _later.Match(string.Join(' ', words[at..]));
        if (!match.Success) return null;
        string asks = match.Groups["asks"].Value, who = match.Groups["who"].Value, helper = match.Groups["helper"].Value;
        if (asks == "" == (helper == "")) return null;
        var said = asks + (helper == "could" ? "might" : helper) + (match.Groups["no"].Success ? " not" : "");
        var person = _beingPersons.GetValueOrDefault(who, "3");
        string? become = null;
        // "He used to be a teacher" is what he was, and "there used to be a school" what there was.
        if (said == "used to") become = who == "there" ? $"{_having["yes"]} {_having["past"]}" : Decline(_beingWords["past"], "past", person).FirstOrDefault();
        else if (_plainTenses.TryGetValue(said, out var tags))
        {
            string[] ending = asks == "" ? [person] : tags[^1] == "present-future" ? ["question", person] : [person, "also-or-question"];
            become = Conjugate(_beingWords["become"], [.. tags, .. ending]).FirstOrDefault();
        }
        else if (asks == "" && _helpers.TryGetValue(said, out var name) && _modes[name] is { After: { } after, Tags: { } modeTags })
            // "He must have been ill" is بولغان بولسا كېرەك, whoever it is about.
            become = $"{Conjugate(_beingWords["become"], modeTags.Contains("3") ? modeTags : [.. modeTags, _reportedOwners[person]]).FirstOrDefault()} {after}{(_needPast.Contains(said) ? " " + _beingWords["past"] : "")}".Trim();
        if (become is null) return null;
        return (match.Value.Trim().Split(' ').Length, become, [.. words[..at], who, who == "i" ? "am" : _beingPersons.ContainsKey(who) || who == "they" ? "are" : "is"]);
    }

    /// <summary>
    /// What someone is: "I am a student" is ئوقۇغۇچىمەن, "are you ready" تەييارمۇسىز and "he is not tired" ھارغىن ئەمەس. For "she is beautiful"
    /// the adjective is enough.
    /// </summary>
    private (int Size, Entry Entry)? IsThing(string[] words, int at, bool afterNoun = false, string? later = null)
    {
        if (later is null && LaterBe(words, at) is { } willBe)
        {
            if (IsThing([.. willBe.Asked, .. words[(at + willBe.Size)..]], at, afterNoun, willBe.Become) is not { } same) return null;
            var whole = same.Size - 2 + willBe.Size;
            return (whole, same.Entry with { Meanings = [AsSaid(words[at..(at + whole)])] });
        }
        var match = _saysWhat.Match(string.Join(' ', words[at..]));
        if (!match.Success) return null;
        string Group(string name) => match.Groups[name].Value;
        string ask = Group("ask"), who = Group("who"), be = Group("be"), not = Group("not"), how = Group("how"), much = Group("much"), before = at > 0 ? words[at - 1] : "";
        var isYet = _yet.Contains(before);
        var isIf = before == "if" || isYet;
        var person = who == "i" && before == "and" && be is "are" or "were" ? "1pl" : _beingPersons.GetValueOrDefault(who, "3");
        if ((ask != "" && be != "") || (ask == "" && be == "" && !not.EndsWith(" t", StringComparison.Ordinal)) || (!isIf && before != "when" && _notAfter.Contains(before))
            || _asking.ContainsKey(before) || before == "t") return null;
        bool isPast = (ask != "" ? ask : be != "" ? be : not).StartsWith("was", StringComparison.Ordinal) || (ask != "" ? ask : be != "" ? be : not).StartsWith("were", StringComparison.Ordinal);
        // "Why is he here" has no مۇ.
        var isAsked = ask != "" && !_reportedAsks.Contains(before);
        var isWhen = before == "when";
        if (isWhen && (not != "" || ask != "")) return null;
        if (person == "3" && not == "" && !isAsked && !isPast && !isIf && !isWhen && !afterNoun && later is null) return null;
        var next = at + match.Value.Trim().Split(' ').Length;
        string[] ifTags = [.. not != "" ? ["negative"] : Array.Empty<string>(), "conditional", person, .. isYet ? ["also-or-question"] : Array.Empty<string>()];
        var ifSo = isIf ? Conjugate(_beingWords["become"], ifTags).FirstOrDefault() : null;
        // "I am at home" is ئۆيدىمەن, "he is not at home" ئۆيدە ئەمەس.
        if (how == "" && much == "" && !isWhen && next < words.Length && words[next] != "out" && (Ended(words, next) ?? Aged(words, next)) is { IsPlain: false } where && !where.Entries.Contains(null)
            && Regex.IsMatch(where.Entries[^1]!.Lemma, "([دت][اە]|[دت]ىن)$"))
        {
            var (spot, last, isShort) = (where.Entries[^1]!, next + where.Size, not == "" && !isPast && !isIf && later is null);
            var lemma = isShort && (isAsked || person != "3") ? Regex.Replace(spot.Lemma, "[اە]$", "ى") : spot.Lemma;
            string[] endings = isAsked ? ["also-or-question"] : [];
            var being = isShort || later is not null ? later : isIf ? ifSo : isPast ? Decline(_beingWords["past"], ["past", person, .. endings]).FirstOrDefault() : Decline(_beingWords["not"], [person, .. endings]).FirstOrDefault();
            string?[] spoken = [_beingPointers.GetValueOrDefault(who), .. where.Entries[..^1].Select(entry => entry!.Lemma),
                isShort ? $"{lemma}{(isAsked ? "مۇ" : "")}{_personal.GetValueOrDefault(person)}" : lemma, not != "" && isPast && !isIf ? _beingWords["not"] : null, being];
            return (last - at, InWords(string.Join(' ', spoken.OfType<string>()), AsSaid(words[at..last])) with { Pos = spot.Pos, Stem = spot.Stem });
        }
        // "I am not late" is كېچىكمىدىم, and "are you cold" توڭلىدىڭىزمۇ.
        if (next < words.Length && _feels.TryGetValue(words[next], out var feels) && (not != "" || ask != "") && !isIf && !isWhen && later is null && how == "" && much == ""
            && (afterNoun ? words[next] == "late" : who is not ("it" or "this" or "that")) && !(next + 1 < words.Length && words[next + 1] is "for" or "of"))
        {
            string[] feeling = [.. not != "" ? ["negative"] : Array.Empty<string>(), not == "never" ? "present-future" : "past", person, .. isAsked ? ["also-or-question"] : Array.Empty<string>()];
            if (Conjugate(feels, feeling).FirstOrDefault() is { } felt)
                return (next + 1 - at, InWords(not == "never" ? $"{_beingWords["never"]} {felt}" : felt, AsSaid(words[at..(next + 1)])) with { Pos = "verb", Stem = feels });
        }
        // "When I was six" is ئالتە يېشىمدا.
        if (isWhen && how == "" && much == "" && not == "")
        {
            var many = new[] { 2, 1 }.FirstOrDefault(n => next + n <= words.Length && CountOf(string.Join(' ', words[next..(next + n)])) > 0);
            var last = next + many + (next + many + 1 < words.Length && words[next + many] == "years" && words[next + many + 1].StartsWith("old", StringComparison.Ordinal) ? 2 : 0);
            if (many > 0 && (last == words.Length || _smallWords.Contains(words[last]) || _persons.ContainsKey(words[last])))
                return (last - at, InWords($"{Spell(CountOf(string.Join(' ', words[next..(next + many)])))} {Decline("ياش", _reportedOwners[person], "locative")[0]}", AsSaid(words[(at - 1)..last])) with { Pos = "noun", Stem = "ياش" });
        }
        // "She is covering it" is about doing so.
        if (next < words.Length && words[next].EndsWith("ing", StringComparison.Ordinal) && (IsObjectAt(words, next + 1) || _alwaysDoing.Contains(words[next])) && DoneVerb(words[next]) is not null) return null;
        if (next >= words.Length || _smallWords.Contains(words[next]) || (afterNoun ? _notAfterNoun.Contains(words[next]) : who is not ("it" or "this" or "that") && _notSo.Contains(words[next]))) return null;
        var word = words[next];
        // "It will be built" is what is done, and "he will be tired" has a verb of its own.
        if (later is not null && (WasDone(word) || (how == "" && who is not ("it" or "this" or "that")
            && SearchPhrase("to be " + word, word).FirstOrDefault() is { Pos: "verb" } own && !own.Stem.EndsWith(" " + _beingWords["become"], StringComparison.Ordinal)))) return null;
        var more = Compared(words, next);
        var isSo = more is null && (not != "" || ask != "" || isIf || isWhen) && _alsoSo.ContainsKey(word);
        // "Open" is first of all to open, but "is it open" is ئوچۇق.
        var quality = more?.Entry ?? (isSo ? Lookup(_alsoSo[word]) : SearchPhrase(word, word)).FirstOrDefault();
        var isQuality = more is not null || isSo || (quality?.Pos == "adjective" && !_irregular.ContainsKey(word));
        var past = next + (more?.Size ?? 1);
        List<string> lead = much == "" ? [] : [_much[much]];
        var place = isQuality ? past : next;
        var found = place < words.Length ? NounAt(words, place, true) : null;
        if (found is { } noun && how == "" && !(who == "it" && _seasons.Contains(word)) && !noun.IsPlural && !Regex.IsMatch(noun.Entry.Meanings.FirstOrDefault() ?? "", "^[A-Z](?!.*language)")) found = null;
        if (isQuality && (found is not null || how == ""))
        {
            next = past;
            if (found is not null) lead.Add(quality!.Lemma);
            else found = (quality!, 0, false);
        }
        else if (found is null || much != "" || isQuality) return null;
        var thing = found.Value;
        var end = next + thing.Size;
        if (end < words.Length && (words[end] is "s" or "of" || (words[end] == "by" && word.EndsWith("ed", StringComparison.Ordinal)) || (!_smallWords.Contains(words[end]) && !_times.Contains(words[end])
            && SearchPhrase(words[end], words[end]).FirstOrDefault()?.Pos is "noun" or "name"))) return null;
        if (!afterNoun && later is null && !isIf && !isWhen && !words.Contains("since") && IsKnown(string.Join(' ', words[at..end]))) return null;
        var question = isAsked && !isIf;
        string[] asks = question ? ["also-or-question"] : [];
        // "Taller" has an ending of its own, ئېگىزرەك, and "tallest" a word, ئەڭ ئېگىز.
        var isMore = more is not null && ReferenceEquals(thing.Entry, more.Value.Entry);
        var isMost = isMore && thing.Entry.Lemma.Contains(' ');
        List<string> tags = isMore && !isMost ? ["comparative"] : [];
        if (thing.IsPlural && person == "3") tags.Add("plural");
        if (_ownerTags.TryGetValue(how, out var owner)) tags.Add(owner);
        if (!isIf && !isWhen && not == "" && !isPast && later is null) tags.AddRange(person == "3" ? asks : question ? ["is", "question", person] : ["is", person]);
        var said = tags.Count == 0 ? thing.Entry.Lemma : Decline(isMost ? thing.Entry.Lemma : thing.Entry.Stem, [.. tags]).FirstOrDefault();
        // "When I was a child" is بالا چېغىمدا.
        if (isWhen)
        {
            var isAge = _beingPersons.ContainsKey(who) || how != "" || _ages.Contains(word) || (isPast && !afterNoun && who != "it");
            var spell = isAge ? Decline(_time, [_reportedOwners[person], "locative"]) : Conjugate(_beingWords["become"], ["participle", "past", "locative"]);
            string?[] then = [.. lead, said, spell.FirstOrDefault()];
            return (end - at, InWords(string.Join(' ', then.OfType<string>()), AsSaid(words[(at - 1)..end])) with { Pos = thing.Entry.Pos, Stem = thing.Entry.Stem });
        }
        var copula = later is not null ? later : isIf ? ifSo
            : isPast ? Decline(_beingWords["past"], ["past", person, .. asks]).FirstOrDefault()
            : not != "" ? Decline(_beingWords["not"], [person, .. asks]).FirstOrDefault() : "";
        if (said is null || copula is null) return null;
        string?[] parts = [_beingPointers.GetValueOrDefault(who), not == "never" ? _beingWords["never"] : null, .. lead, said, isPast && not != "" && !isIf ? _beingWords["not"] : null, copula];
        return (end - at, InWords(string.Join(' ', parts.Where(part => !string.IsNullOrEmpty(part))), AsSaid(words[at..end])) with { Pos = thing.Entry.Pos, Stem = thing.Entry.Stem });
    }

    /// <summary>
    /// What a noun before this has or is: "my father has a house" is ئاتامنىڭ ئۆيى بار, "the water is cold" سۇ سوغۇق and "is the food good"
    /// تاماق ياخشىمۇ. The rules are those for "it".
    /// </summary>
    private (int Size, Entry Entry, bool HasIt, bool Drops)? AfterNoun(string[] words, int at)
    {
        if (at + 1 < words.Length && words[at + 1] == "there" && words[..at].Contains("how")) return null;
        var asks = _asking.ContainsKey(words[0]) && (_being.Contains(words[0]) ? !_being.Contains(words[at]) : words[at] == "have" || (words[at] == "be" && words[0] is ("will" or "would")));
        var opening = words[..at].LastOrDefault(_notAfter.Contains);
        var isWhen = opening == "when" && _being.Contains(words[at]);
        var isIf = opening is not null && (opening == "if" || isWhen || _yet.Contains(opening));
        List<string> added = isIf ? [opening!] : [];
        if (asks) added.Add(words[0]);
        added.Add("it");
        // "Nobody has a car" is as "nobody does not have a car".
        var verb = words[at];
        string[] isNot = !IsDenied(words, at) ? [verb] : verb == "had" ? ["did", "not", "have"] : verb == "has" || (verb == "have" && !asks) ? ["does", "not", "have"]
            : _being.Contains(verb) ? [verb, "not"] : [verb];
        string[] asked = [.. added, .. isNot, .. words[(at + 1)..]];
        var start = isIf ? 1 : 0;
        var has = HasThing(asked, start);
        if ((has ?? IsThing(asked, start, true)) is not { } found || found.Size + start - added.Count - isNot.Length + 1 <= 0) return null;
        var size = found.Size + start - added.Count - isNot.Length + 1;
        return (size, found.Entry with { Meanings = [AsSaid(words[at..(at + size)])] }, has is not null, isWhen);
    }

    /// <summary>
    /// Whether "nobody", "nothing" or "never" makes the verb here negative, in the same part of the sentence. With isNot, a "not" does too.
    /// </summary>
    private bool IsDenied(string[] words, int at, bool isNot = false)
    {
        bool Denies(int i) => _none.Contains(words[i]) || (words[i] is "none" or "neither" && ((i + 1 < words.Length && words[i + 1] == "of") || words.Contains("nor="))) || (words[i] == "no" && i + 1 < words.Length && !_smallWords.Contains(words[i + 1])) || (isNot && _nots.Contains(words[i]));
        for (var i = at; i >= 0 && (i == at || !_stops.Contains(words[i])); i--) if (Denies(i)) return true;
        for (var i = at + 1; i < words.Length && !_stops.Contains(words[i]); i++) if (Denies(i)) return true;
        return false;
    }

    /// <summary>A verb without the "again" of "reread" or the "wrongly" of "misread".</summary>
    private string WithoutBefore(string word) => _derivedBefore.Values.FirstOrDefault(one => word.StartsWith(one + " ", StringComparison.Ordinal)) is { } before ? word[(before.Length + 1)..] : word;

    /// <summary>Whether the "I" here is one of us, as in "my friend and I".</summary>
    private bool IsUs(string[] words, int at, int nounEnd) => at > 1 && words[at] == "i" && words[at - 1] == "and" && (nounEnd == at - 1 || _persons.ContainsKey(words[at - 2]));

    /// <summary>Whether an adjective is a noun too, as "official" is.</summary>
    private bool IsThingToo(string word) => _alsoThings.Contains(word);

    private bool IsPastForm(string verb) => verb is "was" or "were" || (_irregular.ContainsKey(verb) && !verb.EndsWith('s'))
        || (verb.EndsWith("ed", StringComparison.Ordinal) && !Regex.IsMatch(verb, "(?<!agr|fr|guarant)eed$"));

    /// <summary>"Built" and "killed", as in "was built": what may be done to something.</summary>
    private bool WasDone(string word) => ((_irregular.ContainsKey(word) && !word.EndsWith('s')) || word.EndsWith("ed", StringComparison.Ordinal) || _sameInPast.Contains(word)) && !_notPassive.Contains(word);

    /// <summary>
    /// A verb after another, as the first one asks: "began to cry" is يىغلاشقا باشلىدى, "came to see" كۆرگىلى كەلدى.
    /// In "want him to come" the ruler has "him"; then also gives him as the owner, ئۇنىڭ.
    /// </summary>
    /// <summary>What the word before asks of "to do": "easy to learn" is ئۆگىنىش ئاسان. May change the answers before it.</summary>
    /// <summary>Whether a word is a verb in -ing: "eating", but not "sing".</summary>
    private bool IsVerbInIng(string word) => word.EndsWith("ing", StringComparison.Ordinal) && !_notDoing.Contains(word);

    private Entry? Led(Entry entry, string[] words, int at, int size, List<Entry?> answers, bool isTold, bool isTooMuch)
    {
        var isTo = at > 0 && words[at - 1] == "to";
        if (!isTo && !IsVerbInIng(words[at])) return null;
        Entry? Said(params string[] tags) => Conjugate(entry.Stem, tags).FirstOrDefault() is { } lemma
            ? InWords(lemma, AsSaid(words[(isTo ? at - 1 : at)..(at + size)])) with { Pos = "verb", Stem = entry.Stem } : null;
        // "Eating is good", "tired of eating" and "thank you for eating".
        if (!isTo && !isTold && at == 0 && at + size < words.Length && _being.Contains(words[at + size])) return Said("verbal-noun");
        if (answers.Count == 0 || answers[^1] is not { } last) return null;
        if (!isTo && at > 0 && last.Pos != "noun" && _gerundAfter.TryGetValue(words[at - 1], out var asks))
        {
            if (words[at - 1] != "for") return Said("verbal-noun", asks);
            var thanked = at > 1 && _gerundThanks.Contains(words[at - 2]) ? Said("participle", "past", "your-polite") : Said("verbal-noun");
            if (thanked is null) return null;
            var updated = InWords($"{thanked.Lemma} {asks}", thanked.Meanings.FirstOrDefault() ?? "");
            return thanked with { Lemma = updated.Lemma, Latin = updated.Latin, Ipa = updated.Ipa };
        }
        // "To start working" and "to go to see".
        if (last.Pos == "verb" && Regex.IsMatch(last.Lemma, "م[اە][قك]$") && !(at > 1 && _smallWords.Contains(words[at - 2])))
        {
            var tag = _ruled.FirstOrDefault(rule => rule.Verbs.Contains(last.Stem)).Tag;
            return tag is not null ? Said("verbal-noun", tag) : isTo && _purposeVerbs.Contains(last.Stem) ? Said("converb", "in-order-to") : null;
        }
        if (!isTo) return null;
        // "It is time to eat" is one thing: يەيدىغان ۋاقىت بولدى.
        if (at == 4 && _leadsTime.Contains(string.Join(' ', words[..3])))
        {
            answers.Clear();
            return InWords($"{Conjugate(entry.Stem, "participle", "present-future")[0]} {_leadsTimed}", AsSaid(words[..(at + size)])) with { Pos = "verb", Stem = entry.Stem };
        }
        void Instead(int place)
        {
            if (answers[place] is { } old && _leadsInstead.TryGetValue(old.Stem, out var word))
                answers[place] = InWords(ReplaceFirst(old.Lemma, old.Stem, word), old.Meanings[0]) with { Pos = old.Pos, Stem = word };
        }
        var before = answers.Count > 1 ? answers[^2] : null;
        var isEnough = last.Lemma == _leadsEnough && at > 1 && words[at - 2] == "enough" && answers.Count > 1;
        var isMuch = before?.Lemma == _leadsEnough && at > 2 && words[at - 3] == "enough" && last.Pos == "noun";
        if (isEnough || isMuch)
        {
            if (Said("converb", "enough-to") is not { } enough) return null;
            answers.RemoveAt(answers.Count - (isEnough ? 1 : 2));
            if (isEnough) Instead(answers.Count - 1);
            return enough;
        }
        if (last.Pos == "adjective" && isTooMuch && before?.Lemma == _leadsVery)
        {
            if (Said("ability", "negative", "converb", "enough-to") is not { } tooMuch) return null;
            answers.RemoveAt(answers.Count - 2);
            Instead(answers.Count - 1);
            return tooMuch;
        }
        // "The first to come" is بىرىنچى بولۇپ كەلگەن.
        if (at > 1 && _leadsOrder.TryGetValue(words[at - 2], out var order))
        {
            answers[^1] = InWords(order, words[at - 2]) with { Pos = "adverb", Stem = last.Stem };
            return Said("participle", words.Any(word => word is "will" or "ll") ? "present-future" : "past");
        }
        // "It takes two hours to go there" is بېرىشقا.
        if (last.Pos == "numeral" && words[0] == "it" && words.Contains("take=")) return Said("verbal-noun", "dative");
        if (last.Pos == "noun" && !isTold) return Said("participle", "present-future");
        if (last.Pos != "adjective") return null;
        if (_leadsDative.Contains(last.Stem)) return Said("verbal-noun", "dative");
        // "Happy to see you" is كۆرۈپ خۇشال, and "happy to help" ياردەم قىلىشتىن خۇشال.
        if (_leadsMoved.Contains(last.Stem)) return _seenVerbs.Contains(entry.Stem) ? Said("converb", "and-then") : Said("verbal-noun", "ablative");
        if (!last.Stem.Split(' ').Any(_leadsPlain.Contains)) return null;
        Instead(answers.Count - 1);
        return Said("verbal-noun");
    }

    private (Entry Said, string? Owner)? Ruled(Entry entry, string[] words, int at, int size, Ruler ruler)
    {
        var tag = _ruled.FirstOrDefault(rule => rule.Verbs.Contains(ruler.Stem)).Tag;
        var isTo = at > 0 && words[at - 1] == "to";
        var from = at;
        if (isTo && ruler.End < from) from--;
        var isDenial = ruler.End < from && words[from - 1] == "not";
        if (isDenial) from--;
        // "I saw him come" is ئۇنىڭ كەلگىنىنى كۆردۈم.
        if (ruler.Who is { } seen && ruler.End == at && _seenVerbs.Contains(ruler.Stem))
            return Conjugate(entry.Stem, "participle", "past", _ruledOwners[seen][0], "accusative").FirstOrDefault() is { } came
                ? (InWords(came, AsSaid(words[at..(at + size)])) with { Pos = "verb", Stem = entry.Stem }, _ruledOwners[seen][1]) : null;
        // "He seems to know" is بىلىدىغاندەك كۆرۈنىدۇ.
        if (ruler.End == from && ruler.Who is null && isTo && _seemingVerbs.Contains(ruler.Stem))
        {
            var spoken = AsSaid(words[from..(at + size)]);
            // "He seems to be happy" is خۇشال كۆرۈنىدۇ.
            if (words[at] == "be" && !isDenial && entry.Stem.EndsWith(" بول", StringComparison.Ordinal))
                return (InWords(entry.Stem[..^4], spoken) with { Pos = "adjective", Stem = entry.Stem[..^4] }, null);
            string[] seems = [.. isDenial ? ["negative"] : Array.Empty<string>(), "participle", "present-future", "like"];
            return Conjugate(entry.Stem, seems).FirstOrDefault() is { } alike ? (InWords(alike, spoken) with { Pos = "verb", Stem = entry.Stem }, null) : null;
        }
        if (ruler.End != from || !(isTo || (ruler.Who is null && words[at].EndsWith("ing", StringComparison.Ordinal)) || _ruledBare.Contains(ruler.Stem))) return null;
        var isPurpose = _purposeVerbs.Any(one => ruler.Stem == one || ruler.Stem.EndsWith(" " + one, StringComparison.Ordinal))
            && !(at > 1 && words[at - 2] == "going") && !isDenial && ruler.Who is null && isTo;
        if (tag is null && !isPurpose) return null;
        var owner = ruler.Who is null || _ruledUnowned.Contains(ruler.Stem) ? null : _ruledOwners.GetValueOrDefault(ruler.Who);
        string[] tags = isPurpose ? ["converb", "in-order-to"] : [.. new[] { isDenial ? "negative" : null, "verbal-noun", owner?[0], tag }.OfType<string>()];
        if (Conjugate(entry.Stem, tags).FirstOrDefault() is not { } lemma) return null;
        return (InWords(lemma, AsSaid(words[(isTo ? Math.Min(from, at - 1) : at)..(at + size)])) with { Pos = "verb", Stem = entry.Stem }, _wishVerbs.Contains(ruler.Stem) ? owner?[1] : null);
    }

    /// <summary>What is asked about in "how to swim", "which book to read" and "I know what to do".</summary>
    private Entry? AskedHow(Entry entry, string[] words, int at, int size, (string Stem, int End)? teller)
    {
        if (at < 2 || words[at - 1] != "to") return null;
        var ask = at - 2;
        while (ask > 0 && ask > at - 4 && !_howAsks.Contains(words[ask]) && !_smallWords.Contains(words[ask])) ask--;
        if (!_howAsks.Contains(words[ask])) return null;
        var isObject = teller is { } last && last.End <= ask && _howObject.Contains(last.Stem);
        var stem = (words[ask] == "where" ? _howWhere.GetValueOrDefault(entry.Stem) : null) ?? entry.Stem;
        string[] tags = isObject ? ["verbal-noun", "accusative"] : ["verbal-noun"];
        return Conjugate(stem, tags).FirstOrDefault() is { } lemma ? InWords(lemma, AsSaid(words[(at - 1)..(at + size)])) with { Pos = "verb", Stem = stem } : null;
    }

    /// <summary>The verb before, where it ended, and who is between, with the place among the answers: "want him" in "want him to go".</summary>
    private sealed record Ruler(string Stem, int End, string? Who = null, int? Place = null, Entry? Owner = null);

    /// <summary>
    /// The verb of a clause about a noun: "the man who came" is كەلگەن ئادەم, "the house that he built" ئۇ سالغان ئۆي.
    /// The clause begins after link, the place of its "who" or of the noun itself in "the house he built", which is
    /// bare. Also tells whether the noun itself does it.
    /// </summary>
    private (Entry Said, bool IsItself, int More)? Related(Entry entry, string[] words, int at, int size, int nounEnd, int link, bool isBare)
    {
        var verb = words[at];
        var (start, end) = (at - 1, at + size);
        while (start > link && (_helping.Contains(words[start]) || _saidAdverbs.Contains(words[start]))) start--;
        var isItself = start == link;
        var isNoun = !isItself && nounEnd == start + 1;
        var helper = string.Join(' ', words[(start + 1)..at].Where(word => !_saidAdverbs.Contains(word)));
        if (isNoun ? _helping.Contains(words[link + 1]) : !isItself && !(start == link + 1 && _persons.ContainsKey(words[start]))) return null;
        // "The book you gave me" is سىز ماڭا بەرگەن كىتاب.
        var given = !isItself && end < words.Length && _givers.Contains(entry.Stem) ? _goals.GetValueOrDefault(words[end]) : null;
        if (isBare && given is null && (!_objectVerbs.Contains(entry.Stem) || (end < words.Length && (_beforeThing.Contains(words[end]) || _objectPronouns.ContainsKey(words[end]))))) return null;
        var isDoing = verb.EndsWith("ing", StringComparison.Ordinal);
        var isOver = IsPastForm(verb) || _sameInPast.Contains(verb) || verb is "am" or "is" or "are" or "be";
        var said = (WasDone(verb) ? _passiveTenses.GetValueOrDefault(helper) : null)
            ?? (helper != "" ? (isDoing ? _doingTenses : _plainTenses).GetValueOrDefault(helper) : isDoing ? null : [isOver ? "past" : "present-future"]);
        if (said is null) return null;
        string[] kept = [.. said.Where(tag => tag is not ("past" or "present-future" or "past-habitual"))];
        if (IsDenied(words, at) && !kept.Contains("negative")) kept = [.. kept, "negative"];
        if (Conjugate(entry.Stem, [.. kept, "participle", said.Contains("present-future") && !said.Contains("progressive") ? "present-future" : "past"]).FirstOrDefault() is not { } lemma) return null;
        var name = isItself || isNoun ? "" : _pronounsSaid.GetValueOrDefault(words[start], "") + " ";
        return (InWords((name + (given is null ? "" : given + " ") + lemma).Trim(), AsSaid(words[(isNoun ? start + 1 : isBare ? link + 1 : link)..(given is null ? end : end + 1)])) with { Pos = "adjective", Stem = entry.Stem }, isItself, given is null ? 0 : 1);
    }

    /// <summary>The words with those before a new sentence left empty: "the door opened" in "when I came the door opened".</summary>
    private string[]? Anew(string[] words, int nounFrom, (string Stem, int End)? teller)
    {
        var from = nounFrom > 0 && _beforeThing.Contains(words[nounFrom - 1]) ? nounFrom - 1 : nounFrom;
        var last = teller ?? ("", 0);
        if (last.End > from || !_beforeThing.Contains(words[from])) return null;
        // "She cried when the dog died" has a clause of its own.
        var isInner = from > 1 && last.End < from && _clauses.ContainsKey(words[from - 1]);
        var led = words[last.End..from];
        var begins = (led.Length > 0 && led[^1] is "and" or "but" or "because") || isInner
            || ((words[0] == "if" || _clauses.ContainsKey(words[0])) && (led.Length > 0 || !_objectVerbs.Contains(last.Stem) || words[last.End - 1].EndsWith("ing", StringComparison.Ordinal)) && !led.Any(word => word is "that" or "who" or "which" or "or" or "and" or "to" || _notAfter.Contains(word)));
        return begins ? [.. words.Select((word, i) => i < (isInner ? from - 1 : from) ? "" : word)] : null;
    }

    /// <summary>
    /// A verb as its subject says it: "I went" is باردىم and "she is sleeping" ئۇخلاۋاتىدۇ. The verb begins at this word; nounEnd is where
    /// a noun that may be its subject ended. Without a sure subject and tense there is no answer. "When he came" is ئۇ كەلگەندە, and drops its "when".
    /// </summary>
    private (Entry Said, bool Drops, bool IsDone, bool IsOwned)? Told(Entry entry, string[] words, int at, int size, int nounEnd, bool hadVerb, int clauseEnd = 0, (string Stem, int End)? teller = null, int nounFrom = 0)
    {
        var verb = words[at];
        // In "the man who has no car died" he did die.
        var denied = IsDenied([.. words.Select((word, i) => i < clauseEnd ? "" : word)], at);
        // The verb of "nobody came" is negative, though "came" is not.
        string Spoken(int from) => AsSaid(words[from..(at + size)]) + (denied && !words[from..(at + size)].Any(word => word is "never" or "not" or "t" or "cannot") ? " (negative)" : "");
        Clause? ClauseOf(int place) => place >= 0 ? _clauses.GetValueOrDefault(words[place]) : null;
        (Entry, bool, bool, bool)? InClause(Clause clause, int from, string[] before, string? who = null, string? subject = null)
        {
            if (denied && !before.Contains("negative") && !clause.Tags.Contains("negative")) before = [.. before, "negative"];
            string[] tags = [.. before.Where(tag => tag is not ("present-future" or "past" or "past-habitual") && !clause.Tags.Contains(tag)), .. clause.Tags];
            if (ConjugateAs(entry, who ?? "3", one => clause.HasPerson ? [.. tags, clause.IsOwned ? _reportedOwners[one] : one, .. clause.HasAlso ? ["also-or-question"] : Array.Empty<string>()] : tags) is not { } form) return null;
            var name = clause.HasPerson || subject is null ? null : _pronounsSaid.GetValueOrDefault(subject);
            return (InWords(string.Join(' ', new[] { clause.Lead, name, form, clause.Word ?? clause.Words?.GetValueOrDefault(who ?? "3") }.OfType<string>()), Spoken(from)) with { Pos = "verb", Stem = entry.Stem }, !clause.Keeps, false, false);
        }
        // "After eating" has no subject.
        var isDoing = IsVerbInIng(verb);
        if (isDoing && ClauseOf(at - 1) is { HasPerson: false } unowned) return InClause(unowned, at - 1, []);
        var start = at - 1;
        while (start >= 0 && (_helping.Contains(words[start]) || _saidAdverbs.Contains(words[start]))) start--;
        if (start < 0) return null;
        var helper = string.Join(' ', words[(start + 1)..at].Where(word => !_saidAdverbs.Contains(word)));
        // "He is about to come".
        if (start > 1 && words[start] == "about" && helper == "to" && words[start - 1] is "m" or "s" or "re" or "am" or "is" or "are" or "was" or "were") (helper, start) = ($"{words[start - 1]} about to", start - 2);
        // "Who else came" and "which of them came" are about one person or more.
        if (start > 0 && words[start] == "else" && words[start - 1] == "who") start--;
        var isWhich = start == 2 && words[0] == "which" && words[1] == "of" && _objectPronouns.ContainsKey(words[2]);
        // "Did you not eat" asks as "did you eat" does.
        if (helper == "not" && words[..start].Any(word => _asking.ContainsKey(word) || _askingDone.Contains(word))) (helper, denied) = ("", true);
        var isNoun = nounEnd == start + 1;
        var isAsked = false;
        var subject = words[start];
        var before = start > 0 ? words[start - 1] : "";
        // "I know that he came" and "I think my father came" tell of something else that is done.
        string? kind = null;
        if (teller is { } tells && tells.End <= start)
        {
            var led = words[tells.End..Math.Max(tells.End, isNoun ? nounFrom : start)];
            var isLed = Enumerable.Range(0, led.Length).All(i => led[i] is "that" or "the" || _beforeThing.Contains(led[i]) || _reportedAsks.Contains(led[i])
                || (i == 0 && _tellsSomeone.Contains(tells.Stem) && _objectPronouns.ContainsKey(led[i])));
            if (isLed) kind = _reported.GetValueOrDefault(tells.Stem);
            // "I know what he did" and "tell me where he lives".
            if (isLed && led.Any(_reportedAsks.Contains))
                kind = _reportedAsked.Contains(tells.Stem) || kind is "facts" or "words" ? "facts" : null;
        }
        // "I am happy that he came" is ئۇنىڭ كەلگىنىدىن.
        var whoAt = !isNoun ? start : nounFrom > 0 && _beforeThing.Contains(words[nounFrom - 1]) ? nounFrom - 1 : nounFrom;
        var isFelt = whoAt > 1 && words[whoAt - 1] == "that" && _feelings.Contains(words[whoAt - 2]);
        if (isFelt) kind = "felt";
        // "It seems that he came" is كەلگەندەك كۆرۈنىدۇ.
        var seemsAt = whoAt - (whoAt > 0 && words[whoAt - 1] == "that" ? 2 : 1);
        var isSeen = seemsAt >= 0 && _seeming.Contains(words[seemsAt]);
        if (isSeen) kind = "seen";
        if (hadVerb && kind is null && (isNoun || (subject is "you" or "it" && (start < 1 || words[start - 1] is not ("and" or "so" or "then" or "so_much_more=")) && !(start > 1 && words[start - 2] == "and" && words[start - 1] == words[0]) && ClauseOf(start - 1) is null))) return null;
        var person = isNoun || isWhich || subject == "who" || (subject == "what" && start == 0 && (IsPastForm(verb) || verb.EndsWith('s'))) ? "3" : !hadVerb && IsUs(words, start, nounEnd) ? "1pl" : _persons.GetValueOrDefault(subject);
        if (person is null || before == "t") return null;
        // "I have a fever" is how I am, not what I do: I caught one.
        var isIll = size == 3 && _ill.Contains(words[at + 2]);
        if (verb is "have" or "has" && at + 1 < words.Length && words[at + 1] is "a" or "an" && size < 3) return null;
        // "Did you see" and "where does your brother live": the helper stands before the subject.
        var asks = helper != "" || isFelt || isSeen ? -1 : isNoun ? Array.FindIndex(words, 0, Math.Min(AskedWithin(words), start), _asking.ContainsKey) : _asking.ContainsKey(before) ? start - 1 : -1;
        if (asks >= 0) (helper, isAsked) = (_asking[words[asks]], asks == 0 || (words[asks - 1] == "and" && words[asks] == words[0]));
        // "Have you eaten" and "has my father come".
        var isAskedDone = asks < 0 && helper == "" && _askingDone.Contains(words[0]) && (isNoun || start == 1) && (IsPastForm(verb) || _sameInPast.Contains(verb) || _doneAlike.Contains(verb));
        if (isAskedDone) (helper, isAsked) = (words[0], true);
        // "May I go" is كەتسەم بولامدۇ.
        if (helper == "" && start == 1 && !isNoun && subject is "i" or "we" && _mayI.Contains(words[0]) && !denied && !IsPastForm(verb) && !isDoing)
            return ConjugateAs(entry, _persons[subject], one => ["conditional", one]) is { } may ? (InWords($"{may} {_allowed}", Spoken(0)) with { Pos = "verb", Stem = entry.Stem }, false, false, false) : null;
        var whom = isNoun || size > 1 ? null : _toldTo.Contains(verb) ? _toldWhom.GetValueOrDefault(subject) : _askedOf.Contains(verb) ? _askedFrom.GetValueOrDefault(subject) : null;
        if (whom is not null && _passiveTenses.TryGetValue(helper, out var given) && !(asks < 0 && _notAfter.Contains(before)))
        {
            string[] ends = isAsked ? ["3", "also-or-question"] : ["3"];
            return Conjugate(entry.Stem, [.. denied && !given.Contains("negative") ? [.. given[..^1], "negative", given[^1]] : given, .. ends]).FirstOrDefault() is { } told
                ? (InWords($"{whom} {told}", Spoken(asks >= 0 ? asks : start)) with { Pos = "verb", Stem = entry.Stem }, false, true, false) : null;
        }
        // "The house was built" is what was done to it.
        var done = WasDone(verb) && (isNoun || subject is "it" or "=" || !_toSomeone.Contains(verb)) ? _passiveTenses.GetValueOrDefault(helper) : null;
        if (asks < 0 && !isWhich)
        {
            // "Which bus goes there" is a question of its own.
            var from = isNoun ? Array.FindLastIndex(words[..start], _notAfter.Contains) is var last && last == 0 && (words[0] is "which" or "whose") ? -1 : last : _notAfter.Contains(before) ? start - 1 : -1;
            if (kind is null && from >= (isNoun ? clauseEnd : 0))
            {
                var had = done ?? (helper != "" ? (isDoing ? _doingTenses : _plainTenses).GetValueOrDefault(helper) : isDoing ? null : []);
                if (ClauseOf(from) is not { } clause || had is null || (verb is "am" or "is" or "are" or "was" or "were" or "be" && !(at + 1 < words.Length && WasDone(words[at + 1])))) return null;
                return InClause(clause, from, had, person, isNoun ? null : subject);
            }
        }
        var isPast = IsPastForm(verb);
        string[]? tags = null;
        var isBuilt = done is null && person == "3" && size == 1 && (WasDone(verb) || _states.Contains(verb)) && !(at + 1 < words.Length && words[at + 1] == "to")
            && Regex.IsMatch(helper, "^(is|are|isn|aren)( not| t)?$") && (isNoun || !_toSomeone.Contains(verb)) && _objectVerbs.Contains(entry.Stem);
        // "He is afraid" is a state, and so is "not afraid".
        var state = size > 1 && verb is ("am" or "is" or "are") ? words[Math.Min(at + 1, words.Length - 1)]
            : entry.Meanings.Any(meaning => (" " + Bare(meaning)).Contains("be " + verb, StringComparison.Ordinal)) || (_states.Contains(verb) && !_objectVerbs.Contains(entry.Stem)) || verb == "gone" ? verb : null;
        if (state is not null && (state != verb || Regex.IsMatch(helper, "^(am|is|are|was|were|m|s|re|isn|aren|wasn|weren)( not| t)?$")))
        {
            var (wasSo, isNot) = (helper.StartsWith('w'), helper.EndsWith('t'));
            // "She is happy" is no more than خۇشال.
            if (entry.Stem.EndsWith(" بول", StringComparison.Ordinal) && !wasSo)
            {
                if (person != "3" || isAsked || isNot || denied) return null;
                var adjective = entry.Stem[..^4];
                return (InWords(adjective, Spoken(isNoun ? start + 1 : start)) with { Pos = "adjective", Stem = adjective }, false, false, false);
            }
            var tense = wasSo || !_states.Contains(state) ? "past" : "present-future";
            tags = isNot ? ["negative", tense] : [tense];
        }
        else if (done is not null) tags = done;
        // "The house is built" is قۇرۇلغان, but "tea is sold here" is what happens.
        else if (isBuilt) tags = [.. new[] { "passive", helper.EndsWith('t') ? "negative" : null, _states.Contains(verb) ? "present-future" : "past-perfect" }.OfType<string>()];
        else if (isDoing || helper != "") tags = (isDoing ? _doingTenses : _plainTenses).GetValueOrDefault(helper);
        // "I put the book there" is over, but "I put on shoes" may be what I do.
        else if (_sameInPast.Contains(Regex.Replace(verb, "^(re|mis)(?=[a-z]{3})", "")))
        {
            var next = at + 1 < words.Length ? words[at + 1] : "";
            tags = (person == "3" && subject != "they") || (subject != "you" && (next is "a" or "an" or "it" || _objectPointers.Contains(next) || _ownerTags.ContainsKey(next)) && !words.Any(said => said is "every" or "always" or "usually" or "often")) ? ["past"] : _nowToo.Contains(verb) ? ["present-future"] : null;
        }
        // "Traitor, rebel" are two nouns: after one thing, a verb has its -s.
        else if (isNoun && !isPast && !words[Math.Max(0, nounFrom - 2)..nounFrom].Contains("and") && !verb.EndsWith('s') && !words[nounFrom..(start + 1)].Any(word => (word.EndsWith('s') && word != "this") || _manyWords.Contains(word))) return null;
        else if (verb is not ("am" or "is" or "are" or "be")) tags = [isPast ? "past" : "present-future"];
        if (isIll && tags?[^1] == "present-future" && !Regex.IsMatch(helper, "will|ll|going")) tags = [.. tags[..^1], "past"];
        if (tags is null) return null;
        if (denied && !tags.Contains("negative")) tags = [.. tags[..^1], "negative", tags[^1]];
        if (kind == "seen")
            return ConjugateAs(entry, person, _ => [.. tags[..^1], "participle", tags[^1] == "present-future" ? "present-future" : "past", "like"]) is { } alike
                ? (InWords($"{(isNoun ? null : _pronounsSaid.GetValueOrDefault(subject))} {alike}".Trim(), Spoken(isNoun ? start + 1 : start)) with { Pos = "verb", Stem = entry.Stem }, false, done is not null, false) : null;
        if (kind is "facts" or "felt")
        {
            var isNow = tags[^1] == "present-future" && !tags.Contains("progressive");
            var from = isNoun ? start + 1 : before == "that" ? start - 1 : start;
            return ConjugateAs(entry, person, one => [.. tags[..^1], "participle", isNow ? "present-future" : "past", .. isFelt ? Array.Empty<string>() : ["having-or-being"], _reportedOwners[one], isFelt ? "ablative" : "accusative"]) is { } fact
                ? (InWords(isNoun ? fact : $"{_reportedWhose.GetValueOrDefault(subject)} {fact}".Trim(), Spoken(from)) with { Pos = "verb", Stem = entry.Stem }, false, done is not null, isNoun) : null;
        }
        string[] EndingFor(string one) => !isAsked ? [one] : tags[^1] == "present-future" ? ["question", one] : [one, "also-or-question"];
        if (ConjugateAs(entry, person, one => [.. tags, .. EndingFor(one)]) is not { } lemma) return null;
        return (InWords(kind == "thoughts" ? $"{lemma} {_reportedAs}" : lemma, Spoken(isNoun ? start + 1 : isAskedDone || isWhich ? 0 : asks >= 0 ? asks : start)) with { Pos = "verb", Stem = entry.Stem }, false,
            done is not null || isBuilt || (size > 1 && verb is "was" or "were" && at + 1 < words.Length && WasDone(words[at + 1])), false);
    }

    /// <summary>How far into a question its "do" may stand: "what time does the train leave".</summary>
    private int AskedWithin(string[] words) => words.Length > 0 && _reportedAsks.Contains(words[0]) ? 6 : 2;

    private readonly HashSet<string> _nounToo, _turnsOneself;

    /// <summary>The words up to a verb that is a noun too: "in the shop" of "the man in the shop works here".</summary>
    private string[] UpToVerb(string[] all, int at, int nounFrom)
    {
        var isMany = all[nounFrom..at].Any(word => word.EndsWith('s') || _manyWords.Contains(word)) || all[..nounFrom].Any(_asking.ContainsKey);
        for (var i = at + 2; i < all.Length; i++)
            if (_nounToo.Contains(all[i].EndsWith('s') ? all[i][..^1] : all[i]) && (all[i].EndsWith('s') || isMany) && !_smallWords.Contains(all[i - 1]) && !(i + 1 < all.Length && all[i + 1] is "of" or "s" or "and"))
                return all[..i];
        return all;
    }

    /// <summary>In بېشى ئاغرىماق, to have a headache, the noun agrees with the person: بېشىم ئاغرىيدۇ.</summary>
    private string? ConjugateAs(Entry entry, string person, Func<string, string[]> tagsFor)
    {
        const string theirs = "his-her-its-their";
        if (person == "3" || !IsOwnNoun(entry)) return Conjugate(entry.Stem, tagsFor(person)).FirstOrDefault();
        // "To make (someone) angry" is about the anger of another.
        if (entry.Meanings.Any(meaning => meaning.Contains("someone", StringComparison.Ordinal))) return null;
        var words = entry.Stem.Split(' ');
        var at = Array.FindIndex(words, word => Analyze(word).FirstOrDefault()?.Tags.Contains(theirs) == true);
        var noun = Analyze(words[at])[0];
        var own = Decline(noun.Entry.Stem, [.. noun.Tags.Select(tag => tag == theirs ? _reportedOwners[person] : tag)]).FirstOrDefault();
        var lemma = Conjugate(entry.Stem, tagsFor(noun.Tags[^1] == theirs ? "3" : person)).FirstOrDefault();
        return own is null || lemma is null ? null : string.Join(' ', lemma.Split(' ').Select((word, i) => i == at ? own : word));
    }

    /// <summary>In ئاچچىقى كەلمەك, to get angry, the noun would have to agree with the subject as well.</summary>
    private bool IsOwnNoun(Entry entry) => entry.Stem.Split(' ')[..^1].Any(word => Analyze(word).FirstOrDefault()?.Tags.Contains("his-her-its-their") == true);

    /// <summary>"These two books" is بۇ ئىككى كىتاب.</summary>
    private Entry Pointed(Entry entry, string word) => !_pointing.TryGetValue(word, out var said) || !entry.Lemma.Contains(' ') ? entry
        : InWords($"{said} {entry.Lemma}", $"{word} {entry.Meanings[0]}");

    /// <summary>An answer with one more ending: ئاتام, my father, and ئاتامنىڭ.</summary>
    private string? WithEnding(Entry entry, string tag)
    {
        if (entry.Pos == "numeral" && entry.Lemma.Contains(' ')) return EndedLast(entry.Lemma, tag);
        // In ئۇلارنىڭ بىرى the last word has it.
        if (entry.Pos == "pronoun" && entry.Lemma.Contains(' ') && entry.Lemma != entry.Stem)
        {
            var space = entry.Lemma.LastIndexOf(' ') + 1;
            var last = WithEnding(entry with { Lemma = entry.Lemma[space..], Stem = entry.Stem.Split(' ')[^1] }, tag);
            return last is null ? null : entry.Lemma[..space] + last;
        }
        var had = entry.Lemma == entry.Stem ? [] : Analyze(entry.Lemma).FirstOrDefault(reading => reading.Entry.Stem == entry.Stem)?.Tags;
        return had is null ? null : Decline(entry.Stem, [.. had, tag]).FirstOrDefault();
    }

    /// <summary>The first answer to each part of a sentence: the longest expressions that the dictionary has, then single words.</summary>
    private List<Entry?> PartsKnown(string[] words, string article)
    {
        // "The bill please" is "please give me the bill" by now.
        if (words.Length > 0 && words[0] == "please") article = "";
        var followsThe = article is not ("" or "to");
        // Whether a passive came before, so that "by" says who did it, and whether a "the" did, perhaps with an adjective between.
        bool wasDone = false, isDefinite = article == "the";
        // The ending that the verb before this gives its object, whether it can give, and whether a "the" came after it.
        int helpFrom = 0, helpTo = 0; // where the last helper stands
        string? takes = null;
        bool gives = false, isPointed = false, takesAny = false;
        // "She looks very tired" is how she seems, not what she looks at. And "too" is "also" but for "too salty".
        string Meant(string word, int i)
        {
            if (_beforeDoing.TryGetValue(word, out var doing) && i + 1 < words.Length && words[i + 1].EndsWith("ing", StringComparison.Ordinal) && !IsKnown($"{word} {words[i + 1]}")) return doing;
            if (!_beforeAdjective.TryGetValue(word, out var other) || i + 1 == words.Length || IsKnown($"{word} {words[i + 1]}")) return word;
            var next = _degrees.Contains(words[i + 1]) && i + 2 < words.Length ? words[i + 2] : words[i + 1];
            return _alsoHow.Contains(next) || SearchPhrase(next, next).FirstOrDefault()?.Pos == "adjective" ? other : word;
        }
        var all = words.Select(Meant).ToArray();
        var answers = new List<Entry?>();
        var ands = new List<Entry>();
        // What a "not", "can" or "must" before this does to the next verb, and where it stood.
        string? mode = null;
        var place = 0;
        // "Going to sleep" is about to do so, but "going to school" and "going to the city" go there.
        bool IsGoingToDo(int at) => at < all.Length && (all[at] == "have" || (all[at] == "get" && at + 1 < all.Length && IsKnown("get " + all[at + 1])) || (!_smallWords.Contains(all[at]) && !IsKnown("go to " + all[at])
            && SearchPhrase("to " + all[at], all[at]).FirstOrDefault()?.Pos == "verb"));
        // Where a noun that may be a subject ended, and where the answer for a "when" or "after" stands.
        int nounEnd = -1, nounFrom = 0, clausePlace = -1;
        (string Stem, int End)? lastVerb = null; // the last verb and where it ended: "know" in "I know that he came"
        // Whether "have a headache" or "have breakfast" is one verb.
        bool HasDone(int at) => new[] { 4, 3, 2 }.Where(size => at + size <= all.Length).Select(size => string.Join(' ', all[at..(at + size)]))
            .Any(part => IsKnown(part) && SearchPhrase("to " + part, part).FirstOrDefault()?.Pos == "verb");
        string? HelperAt(int start) => new[] { 4, 3, 2, 1 }.Where(words => start + words <= all.Length).Select(words => string.Join(' ', all[start..(start + words)]))
            .FirstOrDefault(words => _helpers.ContainsKey(words) && (!words.EndsWith("going to", StringComparison.Ordinal) || IsGoingToDo(start + words.Split(' ').Length))
                && (words.Split(' ')[0] is ("will" or "ll" or "won" or "would" or "would_it" or "wouldn" or "d" or "must" or "may" or "might") || !(words.EndsWith(" have", StringComparison.Ordinal) && HasDone(start + words.Split(' ').Length - 1)))
                // "He must have come", but "you must have a ticket".
                && (words is not ("would_it have" or "would have" or "would not have" or "wouldn t have" or "d have" or "will have" or "ll have" or "will not have" or "won t have" or "must have" or "must ve" or "must not have" or "may have" or "might have" or "may not have" or "might not have")
                    || (start + words.Split(' ').Length is var done && done < all.Length && (IsPastForm(all[done]) || _sameInPast.Contains(all[done]) || all[done] is "come" or "become" or "run") && !(all[done] == "been" && done + 1 < all.Length && (all[done + 1] is "there" or "here"))))
                // "In May" and "the might" are things.
                && (words is not ("may" or "might") || (start + 1 < all.Length && (nounEnd == start || (start > 0 && _persons.ContainsKey(all[start - 1]))))));
        // Whether a helper that begins in this part goes on after it, as "need to" does after "I need".
        bool CutsHelper(int from, int to) => Enumerable.Range(from, to - from).Any(i => i + (HelperAt(i)?.Split(' ').Length ?? 0) > to);
        // Whether a "do" is a verb, as in "he did it" and "what do you do".
        // Whether a "does it" asks of a verb: "does it hurt".
        bool AsksOfIt(int at) => at + 2 < all.Length && all[at + 1] == "it" && (all[at] is "do" or "does" or "did") && !_smallWords.Contains(all[at + 2]) && SearchPhrase("to " + all[at + 2], all[at + 2]).FirstOrDefault()?.Pos == "verb";
        bool IsDone(int at)
        {
            if (!_didWords.Contains(all[at])) return false;
            var next = at + 1 < all.Length ? all[at + 1] : null;
            if (at == 0) return (next == "it" && !AsksOfIt(at)) || (all.Length == 2 && next is ("this" or "that"));
            if (all[at - 1] == "who" && at + 2 == all.Length && next is ("it" or "this" or "that")) return true;
            if (!_persons.ContainsKey(all[at - 1]) && nounEnd != at && mode is null && !_didAfter.Contains(all[at - 1])) return false;
            // "What did you do yesterday" and "who did this".
            if (all[at] == "do" && all[..at].Any(_reportedAsks.Contains) && (mode is not null || all[..at].Any(word => _didWords.Contains(word) || (word != "to" && _didAfter.Contains(word))))) return true;
            // "What kind of books does your father read" asks about reading.
            if (next is not null and not "it" && all[..at].Any(_reportedAsks.Contains)) return false;
            if (next is null) return mode is not null || all.Any(_reportedAsks.Contains);
            return _didBefore.Contains(next) || _ownerTags.ContainsKey(next)
                || (!_smallWords.Contains(next) && !_persons.ContainsKey(next) && SearchPhrase("to " + next, next).FirstOrDefault()?.Pos is "noun" or "pronoun");
        }
        void StandsAlone()
        {
            if (_modes[mode!].Alone is { } alone) answers.Insert(place, alone == "" ? null : SearchPhrase(alone, alone).FirstOrDefault());
        }
        // "I saw the man" is about him; in "I know the man came", he came.
        // "I bought a car this year" says when.
        bool IsThisYear(int at) => at + 1 < all.Length && all[at] == "this" && _spans.Contains(all[at + 1]);
        bool EndsHere(int at) => at >= all.Length || IsThisYear(at) || !(_being.Contains(all[at]) || (all[at] != "to" && !(all[at] == "not" && at + 1 < all.Length && all[at + 1] == "to") && _helping.Contains(all[at])) || _irregular.ContainsKey(all[at])
            || all[at].EndsWith("ed", StringComparison.Ordinal) || all[at].EndsWith('s'));
        // "Show me the book" and "I gave my brother a book" name first who gets it.
        // Whether a word that is also a verb is a thing here: "every watch", "this saw", "a big fly" and "I like watches".
        bool IsThingHere(int at)
        {
            if (all[at].EndsWith("ing", StringComparison.Ordinal)) return false;
            var isEnd = at + 1 == all.Length || _being.Contains(all[at + 1]) || (_smallWords.Contains(all[at + 1]) && !_objectPronouns.ContainsKey(all[at + 1]));
            return _thingAfter["always"].Contains(all[at - 1])
                || (isEnd && mode is null && (_thingAfter["atEnd"].Contains(all[at - 1]) || (_thingAfter["unlessPast"].Contains(all[at - 1]) && nounEnd != at - 1 && !IsPastForm(all[at]))
                    || (answers.LastOrDefault()?.Pos == "adjective" && !(at > 1 && _being.Contains(all[at - 2])))))
                || (takes == "accusative" && answers.LastOrDefault()?.Pos == "verb" && all[at].EndsWith('s') && !all[at].EndsWith("ss", StringComparison.Ordinal));
        }
        // Something more is given in "give the man that book", but not in "the car that my father bought".
        bool OpensClause(int at) => all[at] == "that" && at + 1 < all.Length && (IsAnything(at - 1) || !all[..at].Any(word => word.StartsWith("show", StringComparison.Ordinal) || _tellers.Contains(word))) && (_persons.ContainsKey(all[at + 1]) || _ownerTags.ContainsKey(all[at + 1]));
        // "Everything" that a clause describes, in "tell me everything he said".
        bool IsAnything(int at) => at >= 0 && all[at] is "everything=" or "something=" or "anything=";
        bool IsGiven(int at) => at < all.Length && !OpensClause(at) && !IsThisYear(at) && (all[at] is "a" or "an" or "the" or "some" or "everything" or "everything=" or "something=" || _objectPointers.Contains(all[at]) || _ownerTags.ContainsKey(all[at]));
        Entry AsObject(Entry entry, int end) => WithEnding(entry, IsGiven(end) && takes != "ablative" ? "dative" : takes!) is { } lemma
            ? InWords(lemma, entry.Meanings[0]) with { Meanings = entry.Meanings, Pos = entry.Pos, Stem = entry.Stem } : entry;
        Ruler? ruler = null;
        // "I want my son to come" is about his coming: ئوغلۇمنىڭ كېلىشىنى.
        Entry? OwnerOf(Entry? entry, int from, int end) => ruler is not null && entry is not null && (ruler.End == from || (ruler.End == from - 1 && all[from - 1] == "the"))
            && end < all.Length && (all[end] == "not" && end + 1 < all.Length ? all[end + 1] : all[end]) == "to" && (_wishVerbs.Contains(ruler.Stem) || _otherVerbs.Contains(ruler.Stem)) && (_otherVerbs.Contains(ruler.Stem) ? entry.Lemma : WithEnding(entry, "genitive")) is { } lemma ? InWords(lemma, entry.Meanings[0]) with { Meanings = entry.Meanings, Pos = entry.Pos, Stem = entry.Stem } : null;
        // Whether a "whose" came before, and the ending of the object before an "and": "sell the house and the car" sells both.
        var isOwned = false;
        string? joined = null;
        bool IsAnd(int at) => at < all.Length && all[at] == "and";
        // "Close the window" and "please sit" are orders, but "wash clothes" may only name what is done.
        var wasOrder = false;
        bool PointsAt(int at) => at < all.Length && (_objectPointers.Contains(all[at]) || _ownerTags.ContainsKey(all[at]) || _objectPronouns.ContainsKey(all[at]));
        bool IsOrdered(int at, int size)
        {
            var next = at + size;
            if (article == "to" || followsThe || IsPastForm(all[at]) || Regex.IsMatch(all[at], "([aeiouy].*ing|[^s]s|ation)$")) return false;
            if (wasOrder && all[at - 1] is "and" or "or") return true;
            if (!all[..at].All(word => word == "please")) return false;
            // "Sit down and eat", though "to sit and eat" is no command.
            if (next + 1 < all.Length && all[next] == "and" && !_smallWords.Contains(all[next + 1]) && SearchPhrase("to " + all[next + 1], all[next + 1]).FirstOrDefault()?.Pos == "verb") return true;
            // "Stop here" and "come tomorrow".
            return at > 0 || all[^1] == "please" || (next < all.Length && all[at] != "out" && _orderedAt.Contains(all[next])) || PointsAt(next) || (size > 1 && PointsAt(next - 1))
                || (next < all.Length && (_none.Contains(all[next]) || ((_withEnding.ContainsKey(all[next]) || _relations.ContainsKey(all[next])) && PointsAt(next + 1))));
        }
        // The clause that began last, as in "the man who": where, the place of its noun among the answers and in the
        // words, and whether it has no "who". Then where the last of those ended.
        (int At, int Place, int From, bool IsBare)? relative = null;
        // Whether a person comes next, and no clause about one: "him", "my father" and "the man who came", but not "the man came".
        bool IsSomeoneAt(int at)
        {
            bool IsLast(int at) => at >= all.Length || _whomAfter.Contains(all[at]);
            if (at >= all.Length) return false;
            if (_objectPronouns.ContainsKey(all[at])) return all[at] != "it" && IsLast(at + 1);
            // "We know each other"
            if (all[at] == "each" && at + 1 < all.Length && all[at + 1] == "other") return true;
            var first = at + (all[at] is "a" or "an" or "the" || _pointers.Contains(all[at]) || _ownerTags.ContainsKey(all[at]) ? 1 : 0);
            // "My brother's friend"
            var from = first + (first + 1 < all.Length && all[first + 1] == "s" ? 2 : 0);
            return from < all.Length && IsLast(from + 1) && (_agedPeople.Contains(all[from]) || (!_smallWords.Contains(all[from]) && SearchPhrase(all[from], all[from]).FirstOrDefault()?.Pos == "name"));
        }
        // Whether the verb here has a "who" before it as its object: "who did you see" and "I know who to ask".
        bool HasWho(int at) => (at + 1 == all.Length || (at + 1 < all.Length && _times.Contains(all[at + 1])))
            && ((all[0] is "who" or "whom" && all.Length > 1 && _whomAsks.Contains(all[1])) || (at > 1 && all[at - 2] is "who" or "whom" && all[at - 1] == "to"));
        // "He opened the door" is ئاچتى, but "the door opened" ئېچىلدى: the verb of the two that fits.
        Entry Turned(Entry entry, int at)
        {
            var pair = _turns.FirstOrDefault(pair => pair.Key == entry.Stem || pair.Value == entry.Stem);
            var next = at + 1 < all.Length ? all[at + 1] : null;
            if (pair.Key is null || next == "to") return entry;
            var isObject = next is not null && !_noObject.Contains(next) && !_times.Contains(next) && !next.EndsWith("ing", StringComparison.Ordinal)
                && (_beforeThing.Contains(next) || _objectPronouns.ContainsKey(next) || _objectPointers.Contains(next) || (!_smallWords.Contains(next) && NounAt(all, at + 1, true) is not null));
            var start = at - 1;
            while (start >= 0 && (_helping.Contains(all[start]) || _saidAdverbs.Contains(all[start]))) start--;
            var isPast = IsPastForm(all[at]) || _sameInPast.Contains(all[at]);
            // "The door is open" and "is the door open" are about ئوچۇق.
            if (!isPast && !all[at].EndsWith("ing", StringComparison.Ordinal) && (all[(start + 1)..at].Any(_still.Contains) || (at > 0 && _still.Contains(all[0]) && (nounEnd == at || (at == 2 && _persons.ContainsKey(all[1]))))))
                return SearchPhrase(all[at], all[at]).FirstOrDefault(other => other.Pos == "adjective") ?? entry;
            // "The door was opened", and "the door that he opened".
            var isPassive = at > 0 && _being.Contains(all[at - 1]) && isPast;
            var isOfIt = relative is { } link && at > link.At + 1;
            var isItself = !isObject && !isPassive && !isOfIt && start >= 0 && (nounEnd == start + 1 || all[start] is "it" or "=" || relative is not null || _turnsOneself.Contains(pair.Value));
            var stem = isObject || isPassive || isOfIt ? pair.Key : isItself ? pair.Value : entry.Stem;
            return stem == entry.Stem ? entry : SearchPhrase("to " + all[at], all[at]).Concat(Lookup(Conjugate(stem, "infinitive")[0])).FirstOrDefault(other => other.Stem == stem) ?? entry;
        }
        var clauseEnd = 0;
        for (int at = 0, size; at < all.Length; at += size)
        {
            Entry? found = null;
            if (BeyondAt(all, at) is { } beyond)
            {
                size = beyond.Size;
                answers.Add(beyond.Entry);
                continue;
            }
            // "Neither he nor I" names both.
            if (at > 0 && (_persons.ContainsKey(all[at]) || _objectPronouns.ContainsKey(all[at])) && (all[at - 1] is "neither" or "nor=" or "either" || (all[at - 1] == "or" && all.Contains("either"))) && (at + 1 == all.Length || all[at + 1] is "or" or "nor=" || (all[at - 1] == "nor=" && _persons.ContainsKey(all[at + 1]))))
            {
                size = 1;
                answers.Add(SearchPhrase(all[at], all[at]).FirstOrDefault());
                continue;
            }
            // "I told my father that he came" tells what "I told him that he came" does.
            if (lastVerb is { } telling && !IsAnything(at - 1) && (all[at] == "that" || _reportedAsks.Contains(all[at])) && nounEnd == at && nounFrom >= telling.End && _tellsSomeone.Contains(telling.Stem) && all[telling.End..nounFrom].All(_beforeThing.Contains)) lastVerb = (telling.Stem, at);
            if (answers.Count > 0 && answers[^1]?.Pos is "noun" or "name" or "pronoun" && (IsAnything(at - 1) || !all[..at].Any(_tellers.Contains)))
            {
                var isLink = _links.Contains(all[at]) && at + 1 < all.Length && !_smallWords.Contains(all[at - 1]);
                // "The book I bought", but not "the day he came".
                var isBare = !isLink && nounEnd == at && _persons.ContainsKey(all[at]) && !_spans.Contains(all[at - 1])
                    && ((article == "the" && nounFrom == 0) || all[nounFrom] == "the" || (nounFrom > 0 && all[nounFrom - 1] == "the")
                        || (answers.Count > 1 && answers[^2]?.Pos == "adjective" && (nounFrom > 1 ? all[nounFrom - 2] == "the" : nounFrom == 1 && article == "the")));
                if (isLink || isBare) relative = (isLink ? at : at - 1, answers.Count - 1, nounFrom, isBare);
                if (isLink)
                {
                    size = 1;
                    continue;
                }
            }
            // "The man who has a car" is ماشىنىسى بار ئادەم.
            if (relative is { IsBare: false } teller && at == teller.At + 1 && all[at] is ("have" or "has" or "had") && HasThing(["they", "have", .. all[(at + 1)..]], 0) is { } holds)
            {
                size = holds.Size - 1;
                answers.Insert(teller.Place, InWords(holds.Entry.Lemma, AsSaid(all[(at - 1)..(at + size)])) with { Pos = "adjective", Stem = holds.Entry.Stem });
                (nounFrom, nounEnd, clauseEnd, relative, takes, gives) = (teller.From, at + size, at + size, null, null, false);
                continue;
            }
            if ((Dated(all, at) ?? Timed(all, at) ?? Likened(all, at)) is { } when)
            {
                size = when.Size;
                answers.AddRange(when.Entries);
                (nounEnd, clausePlace, takes, gives) = (-1, -1, null, false);
                continue;
            }
            if (ManyTimes(all, at) is { } folds)
            {
                size = folds.Size;
                answers.Add(folds.Entry);
                // "Twice as big as this" is twice bigger than it.
                var asAt = folds.IsAs ? Array.IndexOf(all, "as", at + size) : -1;
                if (asAt >= 0 && asAt <= at + size + 2) all[asAt] = "than";
                (takes, gives) = (null, false);
                continue;
            }
            // "It is mine" is مېنىڭكى and "a friend of mine" دوستۇم, but "the gold mine" is a thing.
            var isLast = at + 1 == all.Length;
            if (_mineWords.TryGetValue(all[at], out var whoseOwn) && (at == 0 ? !isLast && _being.Contains(all[1]) && article == ""
                : all[at - 1] is not ("a" or "an" or "the") && (_smallWords.Contains(all[at - 1]) || answers.LastOrDefault()?.Pos == "verb") && (isLast || (all[at] != "his" && _smallWords.Contains(all[at + 1])))))
            {
                var mine = whoseOwn + _mineEnding;
                if (at > 1 && all[at - 1] == "of" && answers.LastOrDefault() is { Pos: "noun" } friend
                    && Decline(friend.Stem, NounAt(all, at - 2, true)?.IsPlural == true ? ["plural", _mineOwners[all[at]]] : [_mineOwners[all[at]]]).FirstOrDefault() is { } friends)
                    answers[^1] = InWords(friends, $"{all[at - 2]} of {all[at]}") with { Pos = "noun", Stem = friend.Stem };
                else answers.Add(InWords(mine + (takes is not null && _mineEndings.TryGetValue(takes, out var mineEnd) ? mineEnd : isLast && _being.Contains(all[0]) ? _mineAsks : ""), all[at]) with { Pos = "pronoun", Stem = mine });
                (nounFrom, nounEnd, takes, gives, size) = (at, at + 1, null, false, 1);
                continue;
            }
            if (mode is null && nounEnd == at && AfterNoun(Anew(words, nounFrom, lastVerb) ?? words, at) is { } after)
            {
                if (after.HasIt && answers.Count > 0 && answers[^1] is { } owner)
                {
                    // "My father needs a car" is ئاتامغا ماشىنا كېرەك.
                    var isNeed = words[at..(at + after.Size)].Any(one => one.StartsWith("need", StringComparison.Ordinal));
                    if (WithEnding(owner, isNeed ? "dative" : "genitive") is { } whose) answers[^1] = InWords(whose, isNeed ? AsSaid(words[nounFrom..at]) : Regex.Replace(AsSaid(words[nounFrom..at]) + "'s", "s's$", "s'")) with { Pos = owner.Pos, Stem = owner.Stem };
                }
                size = after.Size;
                if (after.Drops && clausePlace >= 0) answers.RemoveAt(clausePlace);
                answers.Add(after.Entry);
                nounEnd = clausePlace = -1;
                continue;
            }
            if (mode is null && (HasThing(words, at) ?? IsThing(words, at)) is { } has)
            {
                size = has.Size;
                if (at > 0 && (all[at - 1] is "when" or "even_if") && clausePlace >= 0) answers.RemoveAt(clausePlace);
                answers.Add(has.Entry);
                nounEnd = clausePlace = -1;
                continue;
            }
            if (at > 0 && all[at] == "about" && _being.Contains(all[at - 1]) && at + 2 < all.Length && all[at + 1] == "to" && !_smallWords.Contains(all[at + 2]))
            {
                size = 2;
                continue;
            }
            // "He works", "is cooking" and "can work" ask for a verb.
            var before = at > 0 ? all[at - 1] : "";
            // A verb in -ed right after its subject, as in "I cooked".
            var hasCooked = all[at].EndsWith("ed", StringComparison.Ordinal) && (_persons.ContainsKey(before) || (relative is not null && nounEnd == at)) && !_irregular.ContainsKey(all[at]);
            var isDoing = all[at].EndsWith("ing", StringComparison.Ordinal)
                && (mode == "be" ? before is not ("a" or "an" or "the") : _being.Contains(before) || _beforeDoing.ContainsKey(before) || (at > 1 && _gerundAfter.ContainsKey(before) && _gerundWords.Contains(all[at - 2])) || (before == "s" && at > 1 && _persons.ContainsKey(all[at - 2])) || _clauses.GetValueOrDefault(before) is { HasPerson: false });
            // "Does your father work" asks for a verb after the noun.
            var isAsked = nounEnd == at && (_askingDone.Contains(all[0]) || all.Take(AskedWithin(all)).Any(word => _asking.ContainsKey(word) && !_being.Contains(word)));
            // "It will work" is about working, not about work.
            var will = at - 1;
            while (will > 0 && _saidAdverbs.Contains(all[will])) will--;
            var isToCome = will >= 0 && all[will] is ("will" or "would" or "ll") && ((will > 0 && _persons.ContainsKey(all[will - 1])) || nounEnd == will || nounEnd == at);
            // Where "to" or "not to" begins.
            var denied = at > 1 && all[at - 2] == "not" ? at - 2 : at - 1;
            var isWished = before == "to" && at > 1 && (_wishes.Contains(all[at - 2]) || (denied > 1 && _objectPronouns.ContainsKey(all[denied - 1]) && _asksTo.Contains(all[denied - 2])) || (ruler?.Owner is not null && ruler.End == denied));
            // "The woman left" and "she had already left" are no "left hand".
            var isGone = all[at] == _timed["gone"] && (nounEnd == at || _goneAfter.Contains(before));
            var isActed = IsActedOn(all, at);
            // "Too hot to drink" and "ready to work" are about doing so.
            var isLed = before == "to" && answers.LastOrDefault() is { Pos: "adjective" } led
                && ((words.Contains("too") && answers.Count > 1 && answers[^2]?.Lemma == _leadsVery) || words.Contains("enough") || _leadsPlain.Contains(led.Stem) || _leadsDative.Contains(led.Stem) || _leadsMoved.Contains(led.Stem));
            var asked = isLed || isActed is not null || isDoing || isWished || isAsked || isGone || isToCome || (at > 2 && before == "not" && _persons.ContainsKey(all[at - 2]) && _asking.ContainsKey(all[at - 3]) && !_being.Contains(all[at - 3])) || (mode is null ? (_subjects.Contains(before) && !(_saidAdverbs.Contains(all[at]) && at + 1 < all.Length)) || (at > 1 && _subjects.Contains(all[at - 2]) && _saidAdverbs.Contains(before)) : mode is not ("be" or "have")) ? "to " : "";
            for (size = Math.Min(6, all.Length - at); size > 1; size--)
            {
                var part = all[at..(at + size)];
                var phrase = string.Join(' ', part);
                if ((part.All(_smallWords.Contains) && !FormsOf(phrase).Any(_bestAnswers.ContainsKey)) || _helpers.ContainsKey(phrase) || (phrase == "got to" && IsGoingToDo(at + 2)) || CutsHelper(at + 1, at + size) || HidesCompared(all, at + size - 1, phrase)) continue;
                // "You speak very well" is no "very well, I will".
                if (answers.Count > 0 && answers[^1]?.Pos == "verb" && _apart.Contains(phrase)) continue;
                // "I know him" is about knowing him, though "I know" is a phrase.
                if (_notWhole.Any(opening => (phrase + " ").StartsWith(opening + " ", StringComparison.Ordinal) && IsObjectOnly(all, at + opening.Split(' ').Length))) continue;
                // "He came here" and "I look at you" are no orders: "come here!"
                // "He often comes here" is no greeting.
                var isOften = at > 1 && _persons.ContainsKey(all[at - 2]) && _saidAdverbs.Contains(before);
                if (at > 0 && (_persons.ContainsKey(before) || isOften || nounEnd == at || before is "to" or "t" or "not" || _oppositeHelpers.Contains(before)) && !(before == "you" && at > 1 && _requests.Contains(all[at - 2]))
                    && SearchPhrase(phrase, phrase).FirstOrDefault()?.Pos == "interjection" && (SearchPhrase("to " + all[at], all[at]).FirstOrDefault()?.Pos == "verb" || IsPastForm(all[at]))) continue;
                // "Write it" is no "write it down for me", and "I have stopped it" no "stop it!"
                if (_actedOn["whom"].Contains(all[at + 1]) && ((size == 2 && !IsExact(phrase) && !_smallWords.Contains(all[at]) && SearchPhrase("to " + all[at], all[at]).FirstOrDefault()?.Pos == "verb") || (isActed is not null && at > 0))) continue;
                // "After drinking water" is about doing so.
                if (size == 2 && _clauses.ContainsKey(before) && part[0].EndsWith("ing", StringComparison.Ordinal) && SearchPhrase(phrase, phrase).FirstOrDefault()?.Pos == "noun" && DoneVerb(part[0], 1) is not null) continue;
                // "Without eating" is no "without eating or drinking".
                if (size == 2 && IsUndoing(part) && SearchPhrase(phrase, phrase).FirstOrDefault()?.Meanings.Contains(phrase) != true) continue;
                // "Who is that man" asks of the man.
                // "Does it hurt" is about hurting, though "he did it" is about doing.
                if (size == 2 && AsksOfIt(at)) continue;
                if (at + size < all.Length && _whole.Contains(phrase) && !_smallWords.Contains(all[at + size]) && !_times.Contains(all[at + size])) continue;
                // "Come in two days" is no "come in".
                if (part[^1] == "in" && at + size + 1 < all.Length && CountOf(all[at + size]) > 0 && _spans.Contains(all[at + size + 1])) continue;
                // "Where to buy bread" is about a place, not about where it goes.
                if (phrase == "where to" && at + size < all.Length) continue;
                // "I know nobody" is no "I know".
                if (_persons.ContainsKey(all[at]) && IsDenied(all, at) && !IsExact(string.Join(' ', all)) && !part.Any(_none.Contains)) continue;
                // Nor is "is being built" about being.
                if (part[1] == "being" && _being.Contains(part[0])) continue;
                // "Who lives here is" is no "here is".
                if (((at > 0 && part[0] == "here") || (part[0] == "where" && size < all.Length)) && _being.Contains(part[1])) continue;
                // "He was given" is about him, not about giving.
                if (size == 2 && part[0] is ("was" or "were") && _toldWhom.ContainsKey(before) && _toldTo.Contains(part[1])) continue;
                // "The king's son" is not about "king's".
                if (part[^1] == "s" && at + size < all.Length && !IsExact(phrase)) continue;
                // "Was reading" is no form of "to be read", nor is there "you see" in "did you see".
                if ((_being.Contains(part[0]) && part[1].EndsWith("ing", StringComparison.Ordinal) && !IsExact(phrase)) || ((_asking.ContainsKey(before) || (at == 1 && _askingDone.Contains(all[0]))) && _persons.ContainsKey(all[at]))) continue;
                // "The man's name" is no name, though "a man's name" is said of many.
                if (size == 3 && part[1] == "s" && (at > 0 ? before : article) == "the" && SearchPhrase(phrase, phrase).FirstOrDefault()?.Pos == "name") continue;
                // "Talk about it" is about "it".
                if (part[^1] == "about" && at + size < all.Length && _objectPronouns.ContainsKey(all[at + size])) continue;
                // "He is about to come" is said in one word.
                if (part[^1] == "to" && part[^2] == "about" && at + size < all.Length && !_smallWords.Contains(all[at + size])) continue;
                // "If you see it" is no "you see".
                if (size == 2 && _persons.ContainsKey(all[at]) && _clauses.ContainsKey(before) && SearchPhrase(phrase, phrase).FirstOrDefault()?.Pos is not (null or "verb")) continue;
                // "I have been ill for three days" is no "I fell ill": ئاغرىپ قالدىم.
                if (size > 1 && all[at] == "i" && all[at + 1] == "am" && all.Contains("since") && SearchPhrase(phrase, phrase).FirstOrDefault()?.Pos == "interjection") continue;
                // "He thinks I am ill" is not what I say either.
                if (at > 0 && size > 1 && all[at] == "i" && all[at + 1] == "am" && (before == "that" && at > 1 ? all[at - 2] : before) is ("think" or "thinks" or "thought" or "believe" or "believes")
                    && !all.Take(at).Contains("i") && SearchPhrase(phrase, phrase).FirstOrDefault()?.Pos == "interjection") continue;
                // "She cooked rice" is not about cooked rice.
                if (hasCooked && SearchPhrase(phrase, phrase).FirstOrDefault()?.Pos == "noun") continue;
                // "He likes this song" and "I really like this song" are about liking it.
                if (part.Length > 1 && _pointers.Contains(part[1]) && (_likings.Contains(part[0]) || (part[0] == "like" && at > 1 && _beforeLike.Contains(all[at - 1]) && _persons.ContainsKey(all[at - 2])))) continue;
                // "I like this song" is not about songs like this.
                if (part[0] == "like" && (_persons.ContainsKey(before) || nounEnd == at || (at > 1 && before is ("not" or "t") && _asking.ContainsKey(Regex.Replace(all[at - 2], "n$", "")) && !_being.Contains(all[at - 2]))) && _pointers.Contains(part[1]) && (at + 2 == all.Length || !_smallWords.Contains(all[at + 2]))) continue;
                found = IsKnown(phrase) ? SearchPhrase(asked + phrase, phrase).FirstOrDefault()
                    : SearchNumber(phrase).FirstOrDefault() ?? (at > 0 && all[at - 1] == "from" ? null : SearchAmount(phrase).FirstOrDefault()) ?? SearchCounted(phrase);
                // "It will rain" is about raining.
                if (found is null && !part.Where((word, i) => word is "will" or "would" && at + i > 0 && _persons.ContainsKey(all[at + i - 1])).Any() && !_between.Contains(part[0]) && !_between.Contains(part[^1])) found = SearchLoosely(phrase).FirstOrDefault();
                // "He is calling the police" is no "call the police!"
                if (at > 0 && size > 1 && found?.Pos == "interjection" && (part[0].EndsWith("ing", StringComparison.Ordinal) || (!_smallWords.Contains(part[0]) && (Regex.IsMatch(part[0], "(ed|[^s]s)$", RegexOptions.CultureInvariant) || IsPastForm(part[0])))) && !found.Meanings.Any(meaning => meaning.ToLowerInvariant().StartsWith(part[0] + " ", StringComparison.Ordinal))) found = null;
                // "I want a clean house" is not about cleaning it.
                if (size == 2 && found?.Pos == "verb" && IsTooSo(all, at)) found = null;
                if (size == 2 && found?.Pos == "verb" && (at == 0 ? followsThe : _beforeThing.Contains(before) || CountOf(before) > 1) && IsSoAt(all, at)) found = null;
                // "Whose name is this" is no "my name is".
                if (size == 2 && found?.Pos == "interjection" && _being.Contains(part[1]) && !IsExact(phrase) && NounAt(all, at, true)?.Size == 1) found = null;
                // "I have filled it" is no "have one's fill".
                if (found is not null && IsHaving(found) && IsActedOn(all, at + 1) == "had") found = null;
                // "She opened the letter" is about opening it, no "open letter".
                if (found is not null && IsVerbTheThing(part, found)) found = null;
                if (found?.Pos == "verb" && BelongsToNext(all, at, size)) found = null;
                if (found is not null) break;
            }
            // "Go to the city" leaves its "to" to the city: شەھەرگە.
            if (found?.Pos == "verb" && size > 1 && all[at + size - 1] is "to" or "from" && at + size < all.Length && Ended(all, at + size - 1) is not null) size--;
            // "In my house" is one answer, but "in the morning" and "at last" have their own.
            var next = at + 1 < all.Length ? all[at + 1] : null;
            if (!(found is not null && size > 1))
            {
                if (_any.TryGetValue(all[at], out var any))
                {
                    var isDenied = IsDenied(all, at, true);
                    var isQuestion = _asking.ContainsKey(all[0]) && !isDenied;
                    if (isQuestion || isDenied) (found, size) = (InWords(any[isQuestion ? 1 : 0], all[at]) with { Pos = "pronoun" }, 1);
                }
                if (all[at] == "no" && next is not null && NounAt(all, at + 1, false) is not null)
                {
                    answers.Add(InWords(_noWord, "no") with { Pos = "determiner" });
                    size = 1;
                    continue;
                }
            }
            // "I saw her there" and "I saw her yesterday" have no word of hers.
            var isAlone = SaysWhen(all, at + 1);
            if ((takes is not null || gives) && !(found is not null && size > 1) && _objectPronouns.ContainsKey(all[at]) && (all[at] != "her" || next is null || isAlone || NounAt(all, at + 1, true) is null)
                && (all[at] is not ("you" or "it" or "her") || next is null or "and" || IsGiven(at + 1) || _withEnding.ContainsKey(next) || _relations.ContainsKey(next) || _clauses.ContainsKey(next) || isAlone || (lastVerb is not null && _reportedAsks.Contains(next))))
            {
                // "Show me what you bought" shows it to me.
                var isShown = lastVerb is { } shows && ((_tellsSomeone.Contains(shows.Stem) && at + 1 < all.Length && _reportedAsks.Contains(all[at + 1])) || (shows.Stem == "كۆرسەت" && !(at + 1 < all.Length && all[at + 1] == "to")));
                var isGoal = takes == "dative" || ((gives || isShown || IsGiven(at + 1)) && all[at] != "it");
                var whom = (takes == "ablative" ? _sources : isGoal ? _goals : _objectPronouns)[all[at]];
                answers.Add(InWords(whom, all[at]) with { Pos = "pronoun", Stem = Analyze(whom).FirstOrDefault()?.Entry.Stem ?? whom });
                joined = IsAnd(at + 1) ? takes : null;
                ruler = ruler?.End == at ? new Ruler(ruler.Stem, at + 1, all[at], answers.Count - 1) : null;
                (size, takes, gives, nounEnd) = (1, IsGiven(at + 1) ? "accusative" : null, false, -1);
                continue;
            }
            // "I saw this" is بۇنى كۆردۈم.
            if (((lastVerb?.End == at && answers.Count > 0 && answers[^1]?.Pos == "verb" && !(at > 1 && _being.Contains(all[at - 2]))) || (takes is not null && at > 0 && _objectPronouns.ContainsKey(all[at - 1])))
                && _objectPointers.Contains(all[at]) && all[at] != "the" && next is null or "and" or "or" or "but" or "because")
            {
                answers.Add(InWords(_whomCases[all[at]][takes ?? "accusative"], all[at]) with { Pos = "pronoun" });
                (size, takes, gives, nounEnd) = (1, null, false, -1);
                continue;
            }
            // "I want to drink tea" is about drinking, not about a thing one goes to.
            var isToDo = all[at] == "to" && ruler?.End == at && at + 1 < all.Length && _ruled.Any(rule => rule.Tag is "accusative" or "dative" && rule.Verbs.Contains(ruler.Stem))
                && SearchPhrase("to " + all[at + 1], all[at + 1]).FirstOrDefault()?.Pos == "verb";
            var isOfNoun = at > 0 && nounEnd == at && nounFrom <= AskedWithin(all) && !answers.Any(answer => answer?.Pos == "verb");
            if (!isToDo && Ended(isOfNoun ? UpToVerb(all, at, nounFrom) : all, at, all[at] != "by" ? null : at + 1 < all.Length && _means.Contains(all[at + 1]) ? new Relation("locative", null, null, null) : wasDone ? _doneBy : null) is { } things && (found is null || (things.Size >= size && (size <= things.Over || !IsKnown(string.Join(' ', all[at..(at + size)]))))))
            {
                size = things.Size;
                var isNext = IsGiven(at + size);
                if ((things.IsPlain || all[at] == "to") && OwnerOf(things.Entries[^1], at, at + size) is { } owns) ruler = new Ruler(ruler!.Stem, at + size, "him", answers.Count + things.Entries.Count - 1, owns);
                joined = things.IsPlain && IsAnd(at + size) ? takes : null;
                if ((takes is not null || (gives && isNext)) && things.IsPlain && things.Entries[^1] is { } thing && EndsHere(at + size)) things.Entries[^1] = AsObject(thing, at + size);
                (takes, gives) = ((takes is not null || gives) && isNext ? "accusative" : null, false);
                answers.AddRange(things.Entries);
                // "The man who works in the city knows": the man does.
                if (!things.IsPlain && at > 0 && clauseEnd == at) nounEnd = clauseEnd = at + size;
                // "The man in the car laughed": the man did.
                else if (!things.IsPlain && isOfNoun) nounEnd = at + size;
                else (nounFrom, nounEnd) = (at, things.IsPlain ? at + size : -1);
                continue;
            }
            // "Next Monday" is كېلەر دۈشەنبە.
            if (_whichDay.TryGetValue(all[at], out var which) && at + 1 < all.Length && _dayNames.Contains(all[at + 1]))
            {
                size = 2;
                answers.Add(InWords($"{which} {SearchPhrase(all[at + 1], all[at + 1])[0].Lemma}", $"{all[at]} {all[at + 1]}") with { Pos = "noun" });
                (nounEnd, takes, gives) = (-1, null, false);
                continue;
            }
            if (AmountAt(all, at, at == 0 && article == "a") is { } amount && (found is null || size <= amount.Size)
                && !(all[at] == "more" && ((answers.Count > 0 && answers[^1]?.Pos == "numeral") || (at > 0 && all[at - 1] is ("no" or "any")))))
            {
                if (_definite.Contains(all[at]) || amount.IsMany) isDefinite = true;
                isOwned = amount.IsOwner;
                if (_objectPointers.Contains(all[at])) isPointed = true;
                size = amount.Size;
                answers.Add(amount.Entry);
                continue;
            }
            // "The biggest city" is more than a big city, which is one word.
            if (Compared(all, at) is { } more && (found is null || size <= more.Size || (Regex.IsMatch(all[at], "(est|er)$") && !found.Meanings.Any(meaning => meaning.Contains(all[at]))))) (size, found) = more;
            // "The red one" is قىزىلى.
            if (at > 0 && size == 1 && all[at] is ("one" or "ones") && !(at + 1 < all.Length && all[at + 1] == "of") && answers.LastOrDefault() is { Pos: "adjective" } quality && !_smallWords.Contains(all[at - 1]))
            {
                string? lemma = quality.Lemma;
                foreach (var tag in new[] { all[at] == "ones" ? "plural" : null, "his-her-its-their", takes }.OfType<string>())
                    if (lemma is not null) lemma = WithEnding(quality with { Lemma = lemma }, tag);
                if (lemma is not null)
                {
                    answers[^1] = InWords(lemma, $"{all[at - 1]} {all[at]}") with { Pos = "adjective", Stem = quality.Stem };
                    (nounEnd, takes, gives) = (at + 1, null, false);
                    continue;
                }
            }
            // "He wants to be a doctor" is دوختۇر بولۇشنى, "please be strong" كۈچلۈك بولۇڭ and "be strong" كۈچلۈك بولماق.
            if (all[at] == "be" && found?.Pos != "verb" && at + 1 < all.Length)
            {
                var become = _beingWords["become"];
                var wished = ruler is null ? null : Ruled(InWords(become, "") with { Pos = "verb", Stem = become }, all, at, 1, ruler);
                var opens = mode is null && all[..at].All(word => word == "please");
                var tags = mode is "don't" or "let's" or "let's not" || (opens && at > 0) ? _modes[mode ?? "please"].Tags : opens ? ["infinitive"] : null;
                var form = wished?.Said.Lemma ?? (tags is null ? null : Conjugate(become, tags).FirstOrDefault());
                if (form is not null && IsThing([.. all[..at], "it", "is", .. all[(at + 1)..]], at, false, form) is { } what)
                {
                    size = what.Size - 1;
                    if (wished?.Owner is { } wisher && ruler!.Place is { } spot && answers[spot] is { } them) answers[spot] = ruler.Owner ?? InWords(wisher, ruler.Who!) with { Pos = them.Pos, Stem = them.Stem };
                    answers.Add(what.Entry with { Meanings = [AsSaid(all[(wished is not null ? at - 1 : mode is not null ? helpFrom : at)..(at + size)])] });
                    (mode, ruler, nounEnd, clausePlace, takes, gives) = (null, null, -1, -1, null, false);
                    continue;
                }
            }
            if (found is null && IsDone(at)) found = SearchPhrase(_toDoIt, "do").FirstOrDefault();
            if (found is null)
            {
                // "A can" is no helper.
                var helper = at > 0 && all[at - 1] is "a" or "an" or "the" ? null : HelperAt(at);
                if (helper is not null)
                {
                    if (mode is not null) StandsAlone();
                    (place, size) = (answers.Count, helper.Split(' ').Length);
                    (helpFrom, helpTo) = (at, at + size);
                    var opens = (all[..at].All(word => word == "please") || (before == "and" && all[at] == all[0])) && (at + size == all.Length || !_notBefore.Contains(all[at + size]));
                    mode = opens && _commands.TryGetValue(helper, out var command) ? command : _helpers[helper];
                    continue;
                }
                if (_definite.Contains(all[at])) isDefinite = true;
                if (_objectPointers.Contains(all[at])) isPointed = true;
                else if (_smallWords.Contains(all[at]) && all[at] is not ("a" or "an" or "the") && !(takes == "ablative" && all[at] == "of")) (takes, gives) = (all[at] == "and" ? joined : null, false);
                if (ruler?.End == at && _ruledOwners.ContainsKey(all[at]) && at + 1 < all.Length && (all[at + 1] == "to" || (_seenVerbs.Contains(ruler.Stem) && !_smallWords.Contains(all[at + 1])))) ruler = new Ruler(ruler.Stem, at + 1, all[at]);
                if (all[at] == "and" && answers.LastOrDefault() is { } joinedTo && !(at + 1 < all.Length && _persons.ContainsKey(all[at + 1]))) ands.Add(joinedTo);
                if (_smallWords.Contains(all[at]) || (all[at] == "being" && _being.Contains(before) && at + 1 < all.Length)) continue;
                found = SearchPhrase(asked + all[at], all[at].EndsWith('=') ? all[at] : Bare(all[at])).FirstOrDefault();
                // In "the train leaves" and "the men help me", the first verb after a noun is no noun.
                var isMany = nounEnd == at && IsObjectAt(all, at + 1) && all[nounFrom..at].Any(word => (word.EndsWith('s') && word != "this") || _manyWords.Contains(word));
                var isAfterNoun = found?.Pos == "noun" && answers.Count > 0 && (answers[^1]?.Pos == "noun" || (nounEnd == at && answers[^1]?.Pos == "pronoun")) && !answers.Exists(answer => answer?.Pos == "verb")
                    && !_smallWords.Contains(before) && (isMany || (!_bestAnswers.ContainsKey(all[at]) && FormsOf(all[at]).Count > 1))
                    && !(at + 1 < all.Length && _being.Contains(all[at + 1]));
                // "Feed the cat" and "to book a room" begin with a verb; "the lift" and "my walk" are things.
                var isAction = (((at == 0 && !followsThe) || before is "to" or "please") && at + 1 < all.Length && _afterAction.Contains(all[at + 1]))
                    || (wasOrder && before == "and" && answers.LastOrDefault()?.Pos == "verb");
                if (found?.Pos == "verb" && asked == "" && (at == 0 ? followsThe : _beforeThing.Contains(before) || IsThingHere(at))
                    && SearchPhrase("the " + all[at], all[at]).FirstOrDefault() is { Pos: "noun" } thing) found = thing;
                // "The official said" and "I saw the general" are about people, "the official letter" is not.
                if (found?.Pos == "adjective" && asked == "" && IsThingToo(all[at]) && (at == 0 ? followsThe : _beforeThing.Contains(before))
                    && (at + 1 == all.Length || _smallWords.Contains(all[at + 1]) || _being.Contains(all[at + 1]) || IsPastForm(all[at + 1])))
                    found = SearchPhrase("the " + all[at], all[at]).FirstOrDefault() ?? found;
                // "The shop closed" is no closed shop.
                var hasClosed = found?.Pos == "adjective" && nounEnd == at && all[at].EndsWith("ed", StringComparison.Ordinal) && (relative is not null || !answers.Exists(answer => answer?.Pos == "verb")) && !_states.Contains(all[at]);
                if (((asked.Length > 0 || isAfterNoun || isAction) && found?.Pos == "noun") || (asked.Length > 0 && (mode is not null || isGone || _persons.ContainsKey(before)) && found?.Pos == "adjective" && (hasCooked || _irregular.ContainsKey(all[at]))) || hasClosed)
                    found = (found!.Pos == "adjective" && !hasCooked && !hasClosed ? [Spelt(_irregular[all[at]])] : FormsOf(all[at]).Skip(asked.Length > 0 || isAction || isMany ? 0 : 1)).Select(form => SearchPhrase("to " + form, form).FirstOrDefault())
                        .FirstOrDefault(entry => entry?.Pos == "verb") ?? found;
            }
            // "I have written it" is about writing, and "she is covering it" and "are you following me" about doing so.
            var isAskedDoing = at > 0 && at < all.Length && all[at].EndsWith("ing", StringComparison.Ordinal) && (_being.Contains(all[0]) || _being.Contains(all[1])) && all[at - 1] is not ("a" or "an" or "the") && (_persons.ContainsKey(all[at - 1]) || nounEnd == at);
            if (size == 1 && (isActed == "had" || (found?.Pos != "verb" && (isActed is not null || (relative is { IsBare: false } told && at == told.At + 1 && all[at].EndsWith("ed", StringComparison.Ordinal) && IsObjectAt(all, at + 1)) || ((isDoing || isAskedDoing) && (IsObjectAt(all, at + 1) || _alwaysDoing.Contains(all[at]))))))) found = DoneVerb(all[at]) ?? found;
            // "Very patient" and "so light" tell how something is.
            if (size == 1 && found?.Pos == "noun" && at > 0 && _asQuality.Contains(all[at]) && _degrees.Contains(all[at - 1]))
                found = SearchPhrase(all[at], all[at]).FirstOrDefault(entry => entry.Pos == "adjective") ?? found;
            // "Please dance" asks for it to be done, and "he is worrying" is no worrying thing.
            if (size == 1 && at + 1 == all.Length && found?.Pos is "noun" or "adjective" && ((at == 1 && all[0] == "please") || (at > 1 && _justDoing.Contains(all[at]) && (all[at - 1] == "s" || _being.Contains(all[at - 1])) && all[at - 2] is "i" or "you" or "he" or "she" or "we" or "they"))) found = DoneVerb(all[at]) ?? found;
            // "Dry your hands" is what to do with them.
            if ((at == 0 ? article == "" : (wasOrder && before == "and") || before == "please") && size == 1 && at + 1 < all.Length && found?.Pos == "adjective" && _afterAction.Contains(all[at + 1]))
                found = SearchPhrase("to " + all[at], all[at]).FirstOrDefault(entry => entry.Pos == "verb" && _objectVerbs.Contains(entry.Stem)) ?? found;
            if (size == 1 && found?.Pos == "verb") found = Turned(found, at);
            // "I know him" is about being acquainted.
            if (size == 1 && found?.Pos == "verb" && _whomKnow.TryGetValue(found.Stem, out var acquainted) && (IsSomeoneAt(at + 1) || HasWho(at)))
                found = Lookup(Conjugate(acquainted, "infinitive")[0]).First(other => other.Pos == "verb");
            var need = mode is not null && found is not null ? Needed(found, all, at, size, mode, helpFrom, helpTo, nounEnd, answers.Exists(answer => answer?.Pos == "verb")) : null;
            var clause = need is null && relative is { } link && found?.Pos == "verb" ? Related(found, words, at, size, nounEnd, link.At, link.IsBare) : null;
            if (relative is { } its && (clause is not null || (found?.Pos == "adjective" && at > its.At + 1 && all[(its.At + 1)..at].All(_being.Contains))))
            {
                // The clause goes before its noun, with all that is in it.
                var within = answers[(its.Place + 1)..];
                answers.RemoveRange(its.Place + 1, within.Count);
                answers.InsertRange(its.Place, [.. within, clause?.Said ?? found]);
                takes = clause?.IsItself != true ? null : _objectVerbs.Contains(found!.Stem) ? "accusative" : _goalVerbs.Contains(found.Stem) ? "dative" : null;
                (mode, relative, gives, isDefinite, isPointed) = (null, null, false, false, false);
                size += clause?.More ?? 0;
                (nounFrom, nounEnd, clauseEnd) = (its.From, at + size, at + size);
                continue;
            }
            var hadVerb = answers.Exists(answer => answer?.Pos == "verb");
            var fresh = nounEnd > nounFrom ? Anew(words, nounFrom, lastVerb) : null;
            var saying = need is not null || found?.Pos != "verb" ? null
                : Told(found, words, at, size, nounEnd, hadVerb, clauseEnd, lastVerb, nounFrom) ?? (fresh is null ? null : Told(found, fresh, at, size, nounEnd, false, 0, null, nounFrom));
            var isOrder = need is null && saying is null && mode is null && found?.Pos == "verb" && IsOrdered(at, size);
            if (need is not null) (found, mode) = (need, null);
            else if (saying is { } said)
            {
                (found, mode, wasDone) = (said.Said, null, said.IsDone);
                if (said.Drops && clausePlace >= 0) answers.RemoveAt(clausePlace);
                clausePlace = -1;
                // "I know my father came" is about his coming: ئاتامنىڭ كەلگەنلىكىنى.
                if (said.IsOwned && answers.LastOrDefault() is { } comer && WithEnding(comer, "genitive") is { } theirs)
                    answers[^1] = InWords(theirs, "") with { Pos = comer.Pos, Stem = comer.Stem, Meanings = comer.Meanings };
            }
            else if ((mode is not null || isOrder || (found?.Pos == "verb" && before != "to" && IsDenied(all, at))) && found?.Pos != "adverb")
            {
                // "Never forget" is ئۇنتۇماڭ.
                mode ??= !IsDenied(all, at) ? "please" : isOrder || (at == 1 && all[0] == "never") ? "don't" : "do";
                wasOrder |= isOrder;
                var verb = found is null ? null : Helped(found, _modes[mode], string.Join(' ', all[at..(at + size)]));
                if (verb is null) StandsAlone();
                (found, mode) = (verb ?? found, null);
            }
            if (ruler is not null && need is null && saying is null && !isOrder && found?.Pos == "verb" && Ruled(found, all, at, size, ruler) is { } ruled)
            {
                (found, mode) = (ruled.Said, null);
                if (ruled.Owner is not null && ruler.Place is { } whose && answers[whose] is { } who) answers[whose] = ruler.Owner ?? InWords(ruled.Owner, ruler.Who!) with { Pos = who.Pos, Stem = who.Stem };
            }
            // "What to do" is نېمە قىلىش, and "I know what to do" نېمە قىلىشنى بىلىمەن.
            else if (need is null && saying is null && !isOrder && found?.Pos == "verb") found = AskedHow(found, all, at, size, lastVerb) ?? Led(found, all, at, size, answers, lastVerb is not null || article == "to", words.Contains("too")) ?? found;
            // "The children" are بالىلار, but "apples", any apples, just ئالما.
            if (_definite.Contains(all[at])) isDefinite = true;
            var start = _definite.Contains(all[at]) ? at + 1 : at;
            if (isDefinite && found?.Pos == "noun" && start < all.Length && NounAt(all, start, true) is { IsPlural: true } many
                && start + many.Size == at + size && many.Entry.Stem == found.Stem && Decline(found.Stem, "plural").FirstOrDefault() is { } plural)
                found = InWords(plural, AsSaid(all[at..(at + size)])) with { Pos = "noun", Stem = found.Stem };
            if (isOwned && found?.Pos == "noun")
            {
                if (Decline(found.Stem, "his-her-its-their").FirstOrDefault() is { } owned) found = InWords(owned, AsSaid(all[at..(at + size)])) with { Pos = "noun", Stem = found.Stem };
                isOwned = false;
            }
            var isWhen = IsThisYear(at) && answers.Count > 0 && answers[^1]?.Pos != "verb";
            if (_objectPointers.Contains(all[at]) && !isWhen) isPointed = true;
            var whoever = found?.Pos == "name" || (found?.Pos == "noun" && before == "the") ? OwnerOf(found, at, at + size) : null;
            ruler = whoever is not null ? new Ruler(ruler!.Stem, at + size, "him", answers.Count, whoever)
                : found?.Pos is "verb" or "interjection" && !Regex.IsMatch(found.Lemma, "م[اە][قك]$") ? new Ruler(found.Stem, at + size) : null;
            if (found is not null && (found.Pos == "verb" || ruler is not null)) lastVerb = (found.Stem, at + size);
            if (found is not null) found = AskedFirst(found, string.Join(' ', all[at..(at + size)]));
            var had = takes;
            if (found is { Pos: "numeral" } && at > 0) found = Pointed(found, all[at - 1]);
            var isObject = false;
            var given = IsGiven(at + size);
            var whole = string.Join(' ', all[at..(at + size)]);
            // "I like tea and coffee" is چاي ۋە قەھۋەنى: the ending waits for the last of them, as it does in "Japanese food".
            var isAnyThing = takesAny && takes == "accusative" && !isPointed && (found?.Pos is "noun" or "name");
            var waits = !isAnyThing ? null : IsAnd(at + size) ? (NounAt(all, at + size + 1, true) is not null ? "and" : null) : at + size < all.Length && NounAt(all, at + size, true) is not null ? "thing" : null;
            if (found is not null && waits is null && (takes is not null || (gives && given)) && ((found.Pos == "numeral" && found.Lemma.Contains(' ') && ((at > 0 && _objectPointers.Contains(all[at - 1])) || (takes is not null && takes != "accusative"))) || ((isPointed || (takes is not null && (takes != "accusative" || (takesAny && whole != "each other")))) && found.Pos == "noun") || found.Pos == "name" || whole is "everything" or "everything=" or "something=" || _people.Contains(whole)) && EndsHere(at + size)) (found, isObject) = (AsObject(found, at + size), true);
            // "He spoke to every student": the ending is for what comes next.
            var isWhich = size == 1 && _whichOnes.ContainsKey(all[at]) && (takes is not null || gives) && !isObject && at + 1 < all.Length;
            if (isWhich) isPointed |= _wholeOnes.Contains(all[at]);
            if (found is not null && found.Pos != "adjective" && !isWhich)
            {
                // "Killed the" may have been found as one.
                var last = size > 1 ? all[at + size - 1] : "";
                (isDefinite, isPointed) = (_definite.Contains(last), _objectPointers.Contains(last));
                // "She was afraid of the dog" is ئىتتىن قورقتى.
                var isOf = at + size < all.Length && all[at + size] == "of";
                var isTired = isOf && _tiredOf.Contains(found.Stem);
                var isMoved = isTired || (isOf && _sourceVerbs.Contains(found.Stem));
                var acts = (found.Pos == "verb" || (found.Pos == "interjection" && _objectVerbs.Contains(found.Stem))) && (saying?.IsDone != true || isMoved);
                takes = !acts ? ((takes is not null || gives) && given ? "accusative" : null) : _objectVerbs.Contains(WithoutBefore(found.Stem)) ? "accusative" : _goalVerbs.Contains(found.Stem) ? "dative" : _sourceVerbs.Contains(found.Stem) ? "ablative"
                    // "They prevented the war" is ئۇرۇشنىڭ ئالدىنى ئالدى.
                    : _ownerVerbs.Contains(found.Stem) && !(at + size < all.Length && all[at + size] is "me" or "you" or "us") ? "genitive" : null;
                if (acts && isTired) takes = "ablative";
                // "He made me beg" is done to me.
                if (acts && takes is null && all[at].StartsWith("make_", StringComparison.Ordinal)) takes = "accusative";
                gives = acts && _givers.Contains(found.Stem);
                // "I like cats" is مۈشۈكنى ياخشى كۆرىمەن, any cats at all.
                takesAny = waits is not null || (acts && _anyObject.Contains(found.Stem));
                if (waits == "thing") takes = "accusative";
                if (acts && _whomAsk.Contains(found.Stem)) takes = IsSomeoneAt(at + size) || HasWho(at) ? "ablative" : "accusative";
                if (acts && HasWho(at) && (takes is not null || gives) && answers.FindLastIndex(answer => answer?.Lemma == _whomCases["who"]["nominative"]) is >= 0 and var asked1)
                    answers[asked1] = InWords(_whomCases["who"][takes ?? "dative"], all[0] is "who" or "whom" ? all[0] : all[at - 2]) with { Pos = "pronoun", Stem = answers[asked1]!.Stem };
                // "He left the room" and "he came out of the room" are ئۆيدىن.
                var target = all.Skip(at + size).FirstOrDefault(word => !_beforeThing.Contains(word));
                if (acts && ((_leaving.Contains(all[at + size - 1]) && target is not null && _leftPlaces.Contains(target))
                    || (all[at + size - 1] == "out" && at + size < all.Length && all[at + size] == "of"))) takes = "ablative";
            }
            joined = (isObject && IsAnd(at + size)) || waits == "and" ? had : null;
            if (found?.Pos is "noun" or "name" || _someone.Contains(whole)) (nounFrom, nounEnd) = (at, at + size);
            if (size == 1 && _clauses.ContainsKey(all[at])) clausePlace = answers.Count;
            answers.Add(found);
        }
        if (mode is not null) StandsAlone();
        // "Bread and cheese" are نان ۋە پىشلاق. "I read a book and my father slept" joins no things.
        static string? Kind(Entry? entry) => entry is null || NotJoined().IsMatch(entry.Lemma) ? null
            : entry.Pos is "noun" or "name" or "pronoun" ? "thing" : entry.Pos == "adjective" ? "adjective" : null;
        foreach (var left in ands)
        {
            var index = answers.FindIndex(entry => ReferenceEquals(entry, left));
            var right = index + 1 < answers.Count ? answers[index + 1] : null;
            if (index < 0 || all.Contains("between") || Kind(left) is not { } kind || left.Lemma == right?.Lemma || kind != Kind(right)
                || (answers.Take(index).Any(entry => entry?.Pos == "verb") && answers.Skip(index + 2).Any(entry => entry?.Pos == "verb"))) continue;
            answers.Insert(index + 1, InWords("ۋە", "and") with { Pos = "conjunction", Stem = "ۋە" });
        }
        return answers;
    }

    [GeneratedRegex("(^| )(بار|يوق|بارمۇ|يوقمۇ|ئىدى|كېرەك|بىلەن|ئۈچۈن)$")]
    private static partial Regex NotJoined();

    [GeneratedRegex(@"(?:^|[,;] )to ([^,;(]*[^,;( ])")]
    private static partial Regex ToDo();

    /// <summary>What an English helper does to a verb: the tags of its form, the word after it, how that reads in English, and the English for the helper alone.</summary>
    private sealed record Clause(string[] Tags, string? Word, bool HasPerson, bool Keeps, string? Lead, bool IsOwned, bool HasAlso, Dictionary<string, string>? Words);

    private sealed record Relation(string? Ending, string? Word, string? Place, string? PlaceEnding);

    private sealed record Mode(string[]? Tags, string? After, string? English, string? Alone);

    /// <summary>
    /// "This", "some" or "a little" before a noun: بۇ كىتاب, بەزى ئادەملەر, ئازراق سۇ. An "a" may stand before the
    /// words. Also tells whether the noun gets its plural.
    /// </summary>
    private (int Size, Entry Entry, bool IsMany, bool IsOwner)? AmountAt(string[] all, int at, bool followsA)
    {
        for (var size = 4; size > 0; size--)
        {
            if (at + size > all.Length) continue;
            var said = (followsA ? "a " : "") + string.Join(' ', all[at..(at + size)]);
            if (!_amountWords.TryGetValue(said, out var amount)) continue;
            var next = at + size;
            var isLast = next == all.Length;
            var isQuality = !isLast && SearchPhrase(all[next], all[next]).FirstOrDefault()?.Pos == "adjective";
            var noun = isLast ? null : NounAt(all, next, false) ?? (isQuality && !amount.IsBare && next + 1 < all.Length ? NounAt(all, next + 1, true) : null);
            var isIt = amount.Itself is not null && (at == 0 ? !isLast && _being.Contains(all[next]) : _being.Contains(all[at - 1]) && noun is null);
            var word = isIt ? amount.Itself : isLast ? (at > 0 ? amount.Alone : null) : amount.Mass is not null && _mass.Contains(all[next]) ? amount.Mass
                : noun is null ? (isQuality ? amount.Quality : null) : (noun.Value.IsPlural ? amount.Many : amount.One) ?? amount.Any;
            return word is null ? null : (size, InWords(word, said) with { Pos = "determiner" }, amount.IsMany && word == amount.Many, amount.IsOwner && noun is not null);
        }
        return null;
    }

    private sealed record Amount(string? Any, string? One, string? Many, string? Mass, string? Quality, string? Alone, string? Itself, bool IsBare, bool IsMany, bool IsOwner);

    /// <summary>
    /// "I have to go" is كېتىشىم كېرەك, my going is needed. The helper stands from one place to another in the
    /// words, before the verb; its subject stands before it, or after it in "should I go".
    /// </summary>
    private Entry? Needed(Entry entry, string[] words, int at, int size, string mode, int from, int to, int nounEnd, bool hadVerb)
    {
        // "He must have come" is كەلگەن بولسا كېرەك, and "you had better go" كەتسىڭىز ياخشى بولاتتى.
        var guess = mode is "would_it have" or "would have" or "would not have" or "will have" or "will not have" or "must have" or "must not have" or "may have" or "may not have" or "had better" or "had better not" or "rather" or "rather not" ? _guesses[mode.Split(' ')[0]] : null;
        if (entry.Pos != "verb" || (guess is null && !_needSaid.ContainsKey(mode))) return null;
        var isTurned = to - from == 1 && to < at && _persons.ContainsKey(words[to]);
        if (!words[(isTurned ? to + 1 : to)..at].All(_saidAdverbs.Contains)) return null;
        var start = isTurned ? to : from - 1;
        while (!isTurned && start >= 0 && _saidAdverbs.Contains(words[start])) start--;
        var isNoun = !isTurned && start >= 0 && nounEnd == start + 1;
        var person = isNoun ? "3" : !hadVerb && IsUs(words, start, nounEnd) ? "1pl" : start >= 0 ? _persons.GetValueOrDefault(words[start]) : null;
        if (person is null) return null;
        if (guess is not null)
        {
            string[] isNot = mode.Contains(" not") ? ["negative"] : [];
            return ConjugateAs(entry, person, one => mode.StartsWith("had", StringComparison.Ordinal) || mode.StartsWith("rather", StringComparison.Ordinal) ? [.. isNot, "conditional", one] : [.. isNot, "past-perfect", "3"]) is { } guessed
                ? InWords($"{guessed} {guess[person]}", AsSaid(words[(isNoun ? from : start)..(at + size)])) with { Pos = "verb", Stem = entry.Stem }
                : null;
        }
        // "Do I have to go" and "does my father have to work".
        var asks = isTurned ? from : isNoun ? Array.FindIndex(words, 0, Math.Min(AskedWithin(words), start), _asking.ContainsKey) : start > 0 && _asking.ContainsKey(words[start - 1]) ? start - 1 : -1;
        var helper = string.Join(' ', words[from..to]);
        var isPast = _needPast.Contains(helper) || (asks >= 0 && words[asks] == "did");
        // Nobody has to: there is no need. Nobody should: it is needed not to.
        if (mode == "must" && IsDenied(words, at)) mode = _needForced.Contains(helper) ? "need not" : "must not";
        if (mode == "may" && IsDenied(words, at)) mode = "may not";
        string[] TagsFor(string person) => mode switch
        {
            "must" or "may" => ["verbal-noun", _needOwners[person]],
            "must not" or "may not" => ["negative", "verbal-noun", _needOwners[person]],
            _ => ["verbal-noun", _needOwners[person], "genitive"],
        };
        return ConjugateAs(entry, person, TagsFor) is { } lemma
            ? InWords($"{lemma} {_needSaid[mode][asks < 0 && start > 0 && words[isNoun ? 0 : start - 1] == "if" ? 4 : (isPast ? 1 : 0) + (asks == 0 ? 2 : 0)]}", AsSaid(words[(isNoun ? from : asks >= 0 ? asks : start)..(at + size)])) with { Pos = "verb", Stem = entry.Stem }
            : null;
    }

    /// <summary>A verb as an English helper makes it: كەلمەسلىك, not to come; كېلەلىمەك, to be able to come; كېلىش كېرەك, to have to come.</summary>
    private Entry? Helped(Entry entry, Mode mode, string asked)
    {
        if (entry.Pos != "verb" || mode.Tags is null) return null;
        var lemma = Conjugate(entry.Stem, mode.Tags).FirstOrDefault();
        var forms = FormsOf(asked);
        // The meaning asked for, or else the first.
        var meanings = entry.Meanings.SelectMany(meaning => ToDo().Matches(meaning).Select(match => match.Groups[1].Value)).ToList();
        var meaning = meanings.Find(forms.Contains) ?? meanings.FirstOrDefault();
        return lemma is null || meaning is null ? null
            : InWords(mode.After is null ? lemma : $"{lemma} {mode.After}", $"{mode.English} {(mode.English != "keep" ? meaning : asked.StartsWith("to ", StringComparison.Ordinal) ? asked[3..] : asked)}".Trim()) with { Pos = "verb", Stem = entry.Stem };
    }

    /// <summary>"Twice as" before "big" and "three times" before "bigger": ئىككى ھەسسە. "Three times more" is ئۈچ ھەسسە كۆپ.</summary>
    private (int Size, bool IsAs, Entry Entry)? ManyTimes(string[] all, int at)
    {
        string? WordAt(int i) => i < all.Length ? all[i] : null;
        bool IsQuality(int i) => i < all.Length && SearchPhrase(all[i], all[i]).FirstOrDefault()?.Pos == "adjective";
        int Number(int size) => CountOf(string.Join(' ', all[at..(at + size - 1)]));
        var size = all[at] == "twice" ? 1 : new[] { 5, 4, 3, 2 }.FirstOrDefault(size => WordAt(at + size - 1) == "times" && Number(size) > 1);
        if (size == 0) return null;
        var isAs = WordAt(at + size) == "as";
        var next = at + size + (isAs ? 1 : 0);
        var isMore = isAs ? WordAt(next) is { } much && much != "more" && _foldMuch.Contains(much) : WordAt(next) == "more" && !IsQuality(next + 1);
        if (!isMore && !(isAs ? IsQuality(next) : next < all.Length && Compared(all, next) is not null)) return null;
        var end = next + (isMore ? 1 : 0);
        return (end - at, isAs, InWords($"{Spell(size == 1 ? 2 : Number(size))} {_fold}{(isMore ? " " + _foldMore : "")}", AsSaid(all[at..end])) with { Pos = "adverb" });
    }

    /// <summary>An entry with the meaning that was asked for first: ئوچۇق is "clear" and "open", but in "the door is open" it is open.</summary>
    private Entry AskedFirst(Entry entry, string phrase)
    {
        if (entry.Meanings.Count < 2) return entry;
        var said = entry.Meanings.Select(meaning => Regex.Replace(meaning, @"\([^)]*\)", "").Split(',', ';')
            .Select(part => part.Trim()).Select(part => part.StartsWith("to ", StringComparison.Ordinal) ? part[3..] : part).ToList()).ToList();
        foreach (var form in FormsOf(phrase))
        {
            var at = said.FindIndex(parts => parts.Contains(form));
            if (at == 0) return entry;
            if (at > 0) return entry with { Meanings = [entry.Meanings[at], .. entry.Meanings.Where((_, i) => i != at)] };
        }
        return entry;
    }

    /// <summary>
    /// What a word may be a form of, itself first: "cities" of "city", "went" of "go".
    /// In a phrase the first word may change as well: "made mistakes" is "make mistake".
    /// </summary>
    private List<string> FormsOf(string wanted)
    {
        IEnumerable<string> Simpler(string text) => (_irregular.TryGetValue(text, out var irregular) ? [Spelt(irregular)] : Array.Empty<string>())
            .Concat(_englishEndings.Select(e => Spelt(e.Find.Replace(text, e.Put, 1))).Where(t => t.Length > 1));
        var forms = Simpler(wanted).Prepend(wanted);
        var space = wanted.IndexOf(' ');
        if (space > 0)
            forms = forms.Concat(Simpler(wanted[..space]).Distinct().Select(start => start + wanted[space..])
                .SelectMany(phrase => Simpler(phrase).Prepend(phrase)));
        return forms.Distinct().ToList();
    }

    /// <summary>A phrase without the small words inside it: "wash the dishes" is "wash dishes".</summary>
    private string Loosened(string phrase) => string.Join(' ', phrase.Split(' ').Where(word => !_between.Contains(word)));

    private Dictionary<string, List<int>> PlaceLoosely()
    {
        var places = new Dictionary<string, List<int>>(StringComparer.Ordinal);
        for (var at = 0; at < _meaningParts.Value.Count; at++)
        foreach (var key in _meaningParts.Value[at].Parts.Where(part => part.Contains(' ')).Select(Loosened).Distinct())
        {
            if (!key.Contains(' ')) continue;
            if (!places.TryGetValue(key, out var list)) places[key] = list = [];
            list.Add(at);
        }
        return places;
    }

    /// <summary>Entries that mean a phrase but for its small words and the form of its first word.</summary>
    private List<Entry> SearchLoosely(string wanted)
    {
        var places = FormsOf(Loosened(wanted)).Select(form => _loosePlaces.Value.GetValueOrDefault(form))
            .FirstOrDefault(list => list is not null) ?? [];
        return places.Select(at => _meaningParts.Value[at].Word).OrderByDescending(word => word.Common)
            .Select(EntryOf).DistinctBy(entry => entry.Lemma)
            // "Read her book" is no "read a book".
            .Where(entry => !(Regex.IsMatch(wanted, @"\b(my|your|his|her|our|their) [a-z]+$") && _ownThings.Contains(entry.Stem))).ToList();
    }

    [GeneratedRegex(@"^ *(to|an?|the) ", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex AsksFor();

    // One sentence asks for the same words many times over. Forgotten when there are many.
    private readonly ConcurrentDictionary<(string English, string Wanted), List<Entry>> _phrases = new();
    private int _phraseCount;

    private List<Entry> SearchPhrase(string english, string wanted)
    {
        if (_phrases.TryGetValue((english, wanted), out var known)) return [.. known];
        var found = PhraseAnew(english, wanted);
        // The dictionary's own count would hold up the other threads.
        if (Interlocked.Increment(ref _phraseCount) > 5000)
        {
            Interlocked.Exchange(ref _phraseCount, 0);
            _phrases.Clear();
        }
        _phrases[(english, wanted)] = found;
        return [.. found];
    }

    private List<Entry> PhraseAnew(string english, string wanted)
    {
        // "Make laugh" is كۈلدۈر, built on كۈل.
        if (Regex.Match(english, "^(?:to )?make_([a-z]+)$") is { Success: true } makes)
        {
            var made = makes.Groups[1].Value;
            var plain = SearchPhrase("to " + made, made).Find(one => one.Pos == "verb");
            var forced = _makesDo.TryGetValue(made, out var own) ? Conjugate(own, "infinitive") : plain is null ? [] : Conjugate(plain.Stem, "causative", "infinitive");
            return forced.FirstOrDefault() is { } lemma
                ? [InWords(lemma, "to make " + made) with { Pos = "verb", Stem = Regex.Replace(lemma, "(مەك|ماق)$", "") }] : [];
        }
        if (_whomWith.TryGetValue(wanted, out var whomSaid))
        {
            var said = whomSaid.Split('|');
            return [InWords(said[^1], Unmarked(wanted)) with { Pos = said.Length > 1 ? said[0] : "pronoun", Stem = said[^1] }];
        }
        if (wanted.EndsWith('=') && _tongues.TryGetValue(wanted[..^1], out var tongue)) return Lookup(tongue).Where(one => one.Pos == (wanted == "just=" ? "adverb" : "noun")).ToList();
        if (_oppositeSays.TryGetValue(wanted, out var agree))
            return [.. Lookup(Conjugate(agree, "infinitive")[0]).Where(one => one.Pos == "verb").Select(one => one with { Meanings = ["to " + Unmarked(wanted), .. one.Meanings] })];
        if (_agedSays.TryGetValue(wanted, out var marked) || _rightSays.TryGetValue(wanted, out marked))
        {
            var meant = Lookup(marked);
            var quality = meant.FirstOrDefault(one => one.Pos == "adjective") ?? meant[0];
            return [quality with { Pos = "adjective", Meanings = [Unmarked(wanted), .. quality.Meanings] }];
        }
        var terms = FormsOf(wanted);
        var irregular = _irregular.GetValueOrDefault(wanted);
        var (places, whole, paired) = _meaningPlaces.Value;
        bool IsWhole(string t) => _bestAnswers.ContainsKey(t) || whole.Contains(t);
        // "Flowers" is first of all "flower"; the pair that means just "flowers" comes after.
        var known = terms.FindAll(t => IsWhole(t) || paired.Contains(t));
        var term = known.Find(t => !t.EndsWith('s') || IsWhole(t)) ?? known.FirstOrDefault() ?? wanted;
        // Words that mean it, then words that mention it. Within each, common words
        // first; a word's later meanings count less.
        // Before both, the answers chosen by hand for common English words.
        // A word that is also a form of another, as felt is of feel, gets the answers
        // to that one too, before the words that only mention it.
        var origin = term == wanted && irregular != null ? Spelt(irregular) : paired.Contains(wanted) ? wanted : term;
        // "Hated" and "to hate" ask for a verb, "a hope" and "the hope" for a noun: those come first.
        // "A lot" is an expression, not a kind of lot.
        var before = _bestAnswers.ContainsKey(wanted) && wanted.StartsWith("a ", StringComparison.Ordinal) ? ""
            : AsksFor().Match(english).Groups[1].Value.ToLowerInvariant();
        var asked = before == "to" || (before == "" && term != wanted && (wanted.EndsWith("ed", StringComparison.Ordinal) || wanted.EndsWith("ing", StringComparison.Ordinal))) ? "verb"
            : before == "" && !(term != wanted && wanted.EndsWith('s') && IsThingToo(term)) ? null : "noun"; // "officials" are people
        // Groups: the kind asked for, chosen or not; then chosen, mean it, chosen for the base, mean the base, mention it.
        var found = new List<(int Group, int Score, Word Word)>();
        foreach (var sought in new[] { term, origin }.Distinct())
        {
            var own = sought == term;
            var best = _bestAnswers.GetValueOrDefault(sought) ?? [];
            foreach (var entry in best.Prepend(sought.Split(' ')[0]).SelectMany(key => places.GetValueOrDefault(key) ?? []).Distinct().Order())
            {
                var (word, parts) = _meaningParts.Value[entry];
                var at = parts.IndexOf(sought);
                var place = best.IndexOf($"{word.Pos}|{word.Stem}");
                var from = word.Pos == asked ? 0 : 2;
                if (place >= 0) found.Add((own ? from : 4, -place, word));
                else if (at >= 0) found.Add((own ? from + 1 : 5, word.Common - 2 * at - (IsPaired(word) ? 3 : 0), word));
                else if (own && parts.Exists(part => $" {part} ".Contains($" {sought} ", StringComparison.Ordinal))) found.Add((6, word.Common, word));
            }
        }
        var numbers = SearchNumber(english);
        if (numbers.Count == 0) numbers = SearchAmount(english);
        // A word that is both adjective and noun, as white is, is listed once.
        if (numbers.Count == 0 && found.Count == 0) return Derived(wanted) is { } derived ? [derived] : [];
        return numbers.Concat(found.OrderBy(f => f.Group).ThenByDescending(f => f.Score).ThenByDescending(f => f.Word.Common)
            .Select(f => EntryOf(f.Word))).DistinctBy(e => e.Lemma).ToList();
    }

    private static readonly Regex _built = new("^(?:(un)?([a-z]{2,})[ai]ble|([a-z]{3,})less|(un|re|mis)([a-z]{3,}))$", RegexOptions.CultureInvariant);

    /// <summary>A word that no entry means, made of one that an entry does: "drinkable", "unpaid", "treeless", "reread".</summary>
    private Entry? Derived(string wanted)
    {
        if (wanted.EndsWith("fold", StringComparison.Ordinal) && CountOf(wanted[..^4]) is > 1 and var folds) return InWords($"{Spell(folds)} {_fold}", wanted) with { Pos = "adverb" };
        if (_built.Match(wanted) is not { Success: true } match || _neverDerived.Contains(wanted)) return null;
        string able = match.Groups[2].Value, less = match.Groups[3].Value, again = match.Groups[5].Value;
        Entry? VerbOf(string form)
        {
            var isWord = IsExact(form) || (again != "" && ((Regex.IsMatch(form, "(ed|ing|s)$") && IsKnown(form)) || _irregular.ContainsKey(form)));
            if (!isWord) return null;
            var found = SearchPhrase("to " + form, form).Take(again != "" && match.Groups[4].Value != "un" ? 1 : 3).Where(entry => entry.Pos == "verb").ToList();
            return (again != "" && match.Groups[4].Value != "un" ? null : found.Find(entry => _objectVerbs.Contains(entry.Stem))) ?? found.FirstOrDefault();
        }
        Entry? Made(string? lemma, string pos, string? stem = null) => lemma is null ? null : InWords(lemma, wanted) with { Pos = pos, Stem = stem ?? lemma };
        if (able != "")
        {
            var forms = new List<string> { able, able + "e" };
            if (able[^1] == able[^2]) forms.Add(able[..^1]);
            if (able[^1] == 'i') forms.Add(able[..^1] + "y");
            if (forms.Select(VerbOf).FirstOrDefault(entry => entry is not null && _objectVerbs.Contains(entry.Stem)) is not { } done) return null;
            return Conjugate(done.Stem, "converb", "in-order-to").FirstOrDefault() is { } form ? Made($"{form} {_derived[match.Groups[1].Success ? "unable" : "able"]}", "adjective") : null;
        }
        if (less != "")
            return IsExact(less) && SearchPhrase("the " + less, less).FirstOrDefault() is { Pos: "noun" } thing ? Made(Decline(thing.Stem, "without").FirstOrDefault(), "adjective") : null;
        var verb = VerbOf(again);
        if (match.Groups[4].Value != "un")
        {
            var before = _derivedBefore[match.Groups[4].Value];
            return verb is null ? null : Made($"{before} {verb.Lemma}", "verb", $"{before} {verb.Stem}")! with { Meanings = [$"to {match.Groups[4].Value}{FormsOf(again).Find(IsExact) ?? again}"] };
        }
        if (verb is not null && WasDone(again) && _objectVerbs.Contains(verb.Stem))
            return Made(Conjugate(verb.Stem, "passive", "negative", "past-perfect", "3").FirstOrDefault(), "adjective");
        return IsExact(again) && SearchPhrase(again, again).FirstOrDefault() is { Pos: "adjective" } quality ? Made($"{quality.Lemma} {_derived["not"]}", "adjective") : null;
    }

    // What it costs to turn one English word into another: 2 for a letter too many or
    // a wrong one, but 1 for the usual slips: a letter left out, a doubled letter, a vowel for
    // another, two letters in the wrong order. Stops once it must be over the limit.
    private static int Misspelling(string typed, string known, int limit)
    {
        static bool IsVowel(char ch) => "aeiouy".Contains(ch);
        var cost = new int[typed.Length + 1, known.Length + 1];
        for (var i = 0; i <= typed.Length; i++) cost[i, 0] = 2 * i;
        for (var j = 0; j <= known.Length; j++) cost[0, j] = j;
        var within = limit / 2; // the last row that is not all over the limit
        for (var i = 1; i <= typed.Length; i++)
        for (var j = 1; j <= known.Length; j++)
        {
            if (i > within + 2) return limit + 1;
            char a = typed[i - 1], b = known[j - 1];
            var least = Math.Min(cost[i - 1, j] + (i > 1 && a == typed[i - 2] ? 1 : 2), cost[i, j - 1] + 1);
            least = Math.Min(least, cost[i - 1, j - 1] + (a == b ? 0 : IsVowel(a) && IsVowel(b) ? 1 : 2));
            if (i > 1 && j > 1 && a == known[j - 2] && typed[i - 2] == b) least = Math.Min(least, cost[i - 2, j - 2] + 1);
            cost[i, j] = least;
            if (least <= limit) within = Math.Max(within, i);
        }
        return cost[typed.Length, known.Length];
    }

    // A pair such as گۈل-چېچەك "flowers", which comes after the plain word گۈل.
    private static bool IsPaired(Word word) => word.Stem.Contains('-');

    private (Dictionary<string, List<int>>, HashSet<string>, HashSet<string>) PlaceMeanings()
    {
        var places = new Dictionary<string, List<int>>(StringComparer.Ordinal);
        for (var at = 0; at < _meaningParts.Value.Count; at++)
        {
            var (word, parts) = _meaningParts.Value[at];
            foreach (var key in parts.SelectMany(part => part.Split(' ')).Append($"{word.Pos}|{word.Stem}"))
            {
                if (!places.TryGetValue(key, out var list)) places[key] = list = [];
                if (list.Count == 0 || list[^1] != at) list.Add(at);
            }
        }
        HashSet<string> Wholes(bool paired) => _meaningParts.Value.Where(m => IsPaired(m.Word) == paired).SelectMany(m => m.Parts).ToHashSet(StringComparer.Ordinal);
        return (places, Wholes(false), Wholes(true));
    }

    // The English words of all meanings, with how many meanings have them.
    private Dictionary<string, int> CountEnglish()
    {
        var counts = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (var (entry, parts) in _meaningParts.Value)
        foreach (var part in parts)
        foreach (var word in part.Split(' '))
        {
            if (!EnglishWord().IsMatch(word)) continue;
            counts[word] = counts.GetValueOrDefault(word) + 1;
            if (part == word && entry.Common > 0) _everyday.Add(word);
        }
        foreach (var (form, word) in _irregular)
            if (counts.ContainsKey(word))
            {
                counts.TryAdd(form, 1);
                if (_everyday.Contains(word)) _everyday.Add(form);
            }
        // Those with an answer chosen by hand are the everyday ones.
        foreach (var word in _bestAnswers.Keys.Concat(_smallWords))
            if (counts.TryGetValue(word, out var count))
            {
                counts[word] = count + 20;
                _everyday.Add(word);
            }
        return counts;
    }

    [GeneratedRegex(@"^[a-z]{3,}\z")]
    private static partial Regex EnglishWord();

    /// <summary>
    /// Known English words for a misspelt one, likeliest first: receive for recieve.
    /// Empty for a word that can be found, or for several words.
    /// </summary>
    public IReadOnlyList<string> SuggestEnglish(string english, int most = 5)
    {
        var typed = Bare(english);
        if (!EnglishWord().IsMatch(typed) || typed.Length > Longest || Search(english).Count > 0) return [];
        var limit = typed.Length < 4 ? 1 : typed.Length < 7 ? 2 : 4;
        List<(string Word, int Count, int Cost)> found = [.. _englishWords.Value.Where(w => Math.Abs(w.Key.Length - typed.Length) <= limit)
            .Select(w => (Word: w.Key, Count: w.Value, Cost: Misspelling(typed, w.Key, limit))).Where(w => w.Cost <= limit)];
        // "Arrrived" is "arrived", though only "arrive" is listed.
        if (EndedWord.Match(typed) is { Success: true } ended)
        {
            var ending = ended.Groups[2].Value;
            bool isMany = ending == "s", isY = ending is "ied" or "ies";
            var stem = isY ? ended.Groups[1].Value + "y" : ended.Groups[1].Value;
            foreach (var word in _englishWords.Value.Keys)
            {
                var start = !isMany && word.EndsWith('e') && !word.EndsWith("ee", StringComparison.Ordinal) ? word[..^1] : word;
                if ((isMany ? word.EndsWith('s') : word.Length < 4) || Math.Abs(start.Length - stem.Length) > 1) continue;
                var cost = Misspelling(stem, start, 2);
                var form = (isY && start.EndsWith('y') ? start[..^1] : start) + ending;
                if (cost <= Math.Min(2, limit) && !_englishWords.Value.ContainsKey(form) && form != typed
                    && (isMany ? Search(word).FirstOrDefault()?.Pos != "adjective" && !word.EndsWith("ed", StringComparison.Ordinal) : Search("to " + word).FirstOrDefault()?.Pos == "verb")
                    && Search(form).Count > 0) found.Add((form, 1, cost));
            }
        }
        return found.OrderBy(w => 2 * w.Cost + (w.Word[0] == typed[0] ? 0 : 1)).ThenByDescending(w => w.Count).ThenBy(w => w.Word, StringComparer.Ordinal)
            .Select(w => w.Word).Distinct().Take(most).ToList();
    }

    private static readonly Regex EndedWord = new(@"^(.{3,}?)(ied|ies|ing|ed|s)\z", RegexOptions.CultureInvariant);
    private static readonly Regex TypedEnglish = new("(?<![a-z'’])[a-z]{4,40}(?![a-z'’])", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    private static readonly Regex ShortNot = new(@"^(ca|do|does|did|is|are|was|were|wo|would|could|should|have|has|had)nt\z", RegexOptions.CultureInvariant);
    private static readonly Regex InsideSentence = new(@"[a-z0-9,;:] *\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    /// <summary>An English sentence with its slips put right: "where is my broter" is "where is my brother". Only a word that
    /// nothing is found for is changed, and only for an everyday one that is a letter or two away and begins alike.
    /// What is written with a capital inside a sentence is a name, and stays.</summary>
    public string CorrectEnglish(string english) => TypedEnglish.Replace(english, match =>
    {
        var word = match.Value;
        // Only plain letters: ignoring case would let a Kelvin sign through as a "k".
        if (word.Any(ch => !char.IsAsciiLetter(ch)) || word.Skip(1).Any(char.IsAsciiLetterUpper) || (char.IsAsciiLetterUpper(word[0]) && InsideSentence.IsMatch(english[..match.Index]))) return word;
        var typed = word.ToLowerInvariant();
        if (typed is "cannot" or "borne" || ShortNot.IsMatch(typed)) return word;
        // "Wanna" is understood as it is.
        if (!InFull($"i {typed} go").Contains(typed, StringComparison.Ordinal)) return word;
        var likely = SuggestEnglish(typed, 1).FirstOrDefault();
        if (likely is null || likely[0] != typed[0] || FormsOf(typed).Exists(_englishWords.Value.ContainsKey) || Misspelling(typed, likely, 2) > 2) return word;
        // A rare word is no better than what was typed: "kevin" is no "kelvin".
        if (!FormsOf(likely).Exists(_everyday.Contains)) return word;
        return word[0] == typed[0] ? likely : char.ToUpperInvariant(likely[0]) + likely[1..];
    });

    private List<string> PartsOf(string[] meanings) =>
        meanings.SelectMany(m => (m.Contains('(') ? Brackets().Replace(m, " ") : m).Split(',', ';', '/')).Select(Bare).ToList();

    /// <summary>"Colour" is looked up as "color", in searches and in meanings alike.</summary>
    private string Spelt(string english) =>
        string.Join(' ', english.Split(' ').Select(word => _spellings.GetValueOrDefault(word, word)));

    /// <summary>"To go" and "a house" are found as "go" and "house".</summary>
    private string Bare(string english)
    {
        var text = english.Trim();
        // Most meanings are plain letters and single spaces already.
        if (text.AsSpan().IndexOfAnyExcept(Plain) >= 0 || text.Contains("  ", StringComparison.Ordinal))
            text = NotLetters().Replace(text.Replace('İ', 'i').ToLowerInvariant(), " ").Trim();
        // "A lot" has an answer of its own.
        return _bestAnswers.ContainsKey(text) ? text : Spelt(LeadingWord().Replace(text, ""));
    }

    private static readonly System.Buffers.SearchValues<char> Plain = System.Buffers.SearchValues.Create("abcdefghijklmnopqrstuvwxyz ");

    [GeneratedRegex(@"\([^)]*\)")]
    private static partial Regex Brackets();

    [GeneratedRegex(@"[^\p{L}\p{N}]+")]
    private static partial Regex NotLetters();

    [GeneratedRegex("^(to|a|an|the) ")]
    private static partial Regex LeadingWord();

    /// <summary>The forms of a verb carrying exactly these tags, e.g. "past", "1sg".</summary>
    public IReadOnlyList<string> Conjugate(string word, params string[] tags)
    {
        List<Word> verbs = [.. MainOf(word).Where(w => w.Pos == "verb")];
        // "Reread" is no verb of the dictionary, but its forms are those of "read".
        var bareVerb = WithoutBefore(word);
        if (bareVerb != word && verbs.Count == 0) return [.. Conjugate(bareVerb, tags).Select(form => word[..^bareVerb.Length] + form)];
        // "Make beg", يالۋۇرت, is no word of the dictionary, but is built on يالۋۇر.
        if (verbs.Count == 0)
            return new[] { "ماق", "مەك" }.SelectMany(end => Analyze(word + end)).FirstOrDefault(one => one.Entry.Pos == "verb" && string.Join(",", one.Tags) == "causative,infinitive" && one.Entry.Stem != word) is { } made
                ? [.. Conjugate(made.Entry.Stem, ["causative", .. tags]).Where(form => form.StartsWith(word[..^1], StringComparison.Ordinal)).Take(1)] : [];
        var forms = Inflect(verbs, tags);
        var whole = verbs.Count > 0 ? verbs[0].Stem : "";
        var (stem, before, vowels) = _linked;
        if (whole != stem && !whole.EndsWith(" " + stem, StringComparison.Ordinal)) return forms;
        var linked = Inflect(MainOf(before).Where(w => w.Pos == "verb"), tags).Where(form => form.Length > before.Length && vowels.Contains(form[before.Length]));
        return [.. linked.Select(form => whole[..^stem.Length] + form).Concat(forms).Distinct()];
    }

    /// <summary>The same for everything that is not a verb, e.g. "plural", "dative".</summary>
    public IReadOnlyList<string> Decline(string word, params string[] tags) =>
        Inflect(MainOf(word).Where(w => w.Pos != "verb"), tags);

    /// <summary>What to build forms of: for ماڭا or the spelling شۇئار, the words مەن and شوئار.</summary>
    private IEnumerable<Word> MainOf(string word)
    {
        List<Word> found = [.. Find(word)];
        return found.Count > 0 && found.All(w => w.Lemma is not null) ? Find(found[0].Lemma!) : found;
    }

    private List<string> Inflect(IEnumerable<Word> entries, string[] tags)
    {
        // The grammar has loops, so only follow suffixes that were asked for.
        bool Asked(State state, List<string> used) =>
            used.All(t => used.Count(u => u == t) <= tags.Count(u => u == t));
        // Listed exceptions (سىڭلىسى) first, then common words; then endings in the order asked for, so that
        // his + in + being gives قولىدىكى before قولدىكىسى.
        return entries
            .OrderByDescending(IsException)
            .ThenByDescending(entry => entry.Common)
            .SelectMany(entry => Walk(State.ForStem(entry), entry.Start, [.. entry.Tags], [], Asked)
                .Select(hit => hit with { Text = Show(entry.Stem, Decode(hit.Text)) }))
            .Where(hit => hit.Tags.Count == tags.Length)
            .OrderByDescending(hit => hit.Tags.SequenceEqual(tags))
            .Select(hit => hit.Text)
            .Distinct()
            .ToList();
    }

    /// <summary>An irregular form listed under its word, not just another spelling. ئۈچىسى is rarer than the regular ئۈچى.</summary>
    private static bool IsException(Word word) =>
        word.Lemma is not null && word.Pos != "numeral" && !word.Tags.Any(tag => tag is "old-spelling" or "spoken" or "old-form");

    /// <summary>Parts: the word as it grows, with how many tags it has at each step.</summary>
    private sealed record Hit(string Text, List<string> Tags, List<(string Text, int Tags)> Parts);

    /// <summary>The endings of a state that can come next, remembered by the letters that follow.</summary>
    private readonly ConcurrentDictionary<(string Name, bool Vowel, string Next), List<Arc>> _following = [];

    private List<Arc> ArcsAfter(string name, State state, string? next)
    {
        if (next is null) return _arcs[name];
        if (_following.Count > 10_000) _following.Clear();
        return _following.GetOrAdd((name, state.EndsInVowel, next), key => _arcs[key.Name]
            .Where(arc => arc.Drop || arc.Possessive || (key.Vowel ? arc.AfterVowel : arc.AfterConsonant) is not { } first
                || key.Next.AsSpan().IndexOfAny(first) >= 0)
            .ToList());
    }

    private IEnumerable<Hit> Walk(
        State state, string name, List<string> tags, List<(string, int)> parts, Func<State, List<string>, bool> keep,
        Func<State, (string Next, string[] Rests)>? letters = null)
    {
        // letters: gives the next letters of the words being read and all that is left of them, if any are being read.
        var after = letters?.Invoke(state);
        foreach (var arc in ArcsAfter(name, state, after?.Next))
        {
            if (after is { } left && !state.MayFit(arc, left.Rests)) continue;
            if (!state.Allows(arc)) continue;
            var next = state.Attach(arc);
            List<string> nextTags = [.. tags, .. arc.Tags];
            if (!keep(next, nextTags)) continue;
            // An ending that is not written adds its tags to the last step.
            var before = arc.Form.Length == 0 && parts.Count > 0 ? parts[..^1] : parts;
            List<(string, int)> nextParts = [.. before, (next.Text, nextTags.Count)];
            if (arc.Final) yield return new Hit(next.Text, nextTags, nextParts);
            else
                foreach (var hit in Walk(next, arc.To!, nextTags, nextParts, keep, letters))
                    yield return hit;
        }
    }

    /// <summary>Where the lexicon only guesses, try both; a final a/e follows harmony.</summary>
    private IEnumerable<Word> Options(Word word)
    {
        Word[] options = [word];
        // ئەكەل "bring" changes like كەل alone (ئەكېلىپ), but is also written as one long word: ئەكىلىپ.
        if (word.Root > 0) return [word, word with { Root = 0 }];
        if (word.HarmonyGuessed) options = [WithHarmony(word, "front"), WithHarmony(word, "back")];
        if (word.FixedGuessed) return options.SelectMany(o => new[] { o, o with { Fixed = !o.Fixed } });
        // Some writers keep the vowel that others drop: تەرىپى beside تەرپى.
        return word.Short is not null && !State.IsVowel(word.Code[^1])
            ? options.SelectMany(o => new[] { o, o with { Short = null } })
            : options;
    }

    private Word WithHarmony(Word word, string harmony)
    {
        var code = word.Code;
        if (code[^1] is 'a' or 'e') code = code[..^1] + (harmony == "back" ? 'a' : 'e');
        return word with { Code = code, Stem = Show(word.Stem, Decode(code)), Harmony = harmony };
    }

    private IEnumerable<Word> Find(string word)
    {
        foreach (var codes in _scripts.Candidates(Open(word)))
        {
            var found = codes.SelectMany(code => _places.Value[code]).Distinct().Order().Select(at => _words[at]).ToList();
            if (found.Count > 0) return found;
        }
        return [];
    }

    /// <summary>Verbs are listed as infinitives, irregular forms (ماڭا) under their word (مەن).</summary>
    private string LemmaCode(Word word) =>
        word.Lemma is not null ? Encode(word.Lemma)! : word.Pos == "verb" ? State.ForStem(word).Attach(_citation).Text : word.Code;

    // One search may meet a word of the lexicon a dozen times, so its entry is made once.
    private readonly ConditionalWeakTable<Word, Entry> _entries = [];
    private Entry EntryOf(Word word) => _entries.GetValue(word, Describe);

    private Entry Describe(Word verb)
    {
        var code = LemmaCode(verb);
        return new Entry(
            verb.Pos, Show(verb.Stem, Decode(code)), Show(verb.Stem, _scripts.Write(code, "latin")), _scripts.Write(code, "ipa"), verb.Stem, Array.AsReadOnly(verb.Meanings),
            verb.HarmonyGuessed || verb.FixedGuessed);
    }

    private string? Encode(string word) => _scripts.Encode(word);

    private string Decode(string code) => _scripts.Decode(code);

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
        return new Arc(
            Text(json, "form")!, [.. Strings(json, "tags"), .. Strings(json, "add")], Text(json, "to"),
            Text(json, "harmony"), Text(json, "after"), Text(json, "voice"), Text(json, "keep"),
            Flag(json, "poss"), Flag(json, "long"), Flag(json, "raise"), Flag(json, "root"),
            Flag(json, "drop"), Flag(json, "hold"), Flag(json, "final"));
    }

    private static JsonDocument Resource(string name)
    {
        using var stream = typeof(UyghurDictionary).Assembly.GetManifestResourceStream(name)!;
        return JsonDocument.Parse(stream);
    }

    private static string? Text(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) ? value.GetString() : null;

    private static bool Flag(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && value.GetBoolean();

    private static string[] Strings(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) ? [.. value.EnumerateArray().Select(v => v.GetString()!)] : [];
}
