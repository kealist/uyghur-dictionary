// Prints one line per input line, for tools/parity.sh.
using System.Text;
using Uyghur;

var dictionary = UyghurDictionary.WithMeanings(args.Length > 2
    ? System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, string[]>>(File.ReadAllText(args[2]))!
    : []);
var output = new StringBuilder();
foreach (var line in File.ReadAllLines(args[0]))
{
    var parts = line.Split('\t');
    if (parts[0].StartsWith('@'))
    {
        output.Append($"{line} = {dictionary.Convert(parts[1], parts[0][1..])}\n");
        continue;
    }
    if (line.StartsWith('='))
    {
        output.Append($"{line} = {string.Join(" # ", dictionary.AnalyzeText(line[1..]).Select(w => $"{w.Start}|{w.Text}|{string.Join(';', w.Readings.Select(r => r.Entry.Lemma))}"))}\n");
        continue;
    }
    if (line.StartsWith('!'))
    {
        output.Append($"{line} = {string.Join(' ', dictionary.SuggestEnglish(line[1..]))} {dictionary.CorrectEnglish(line[1..])}\n");
        continue;
    }
    if (line.StartsWith('~'))
    {
        output.Append($"{line} = {string.Join(' ', dictionary.Suggest(line[1..]))}\n");
        continue;
    }
    if (line.StartsWith('^'))
    {
        var r = dictionary.Guess(line[1..]);
        output.Append(r is null ? $"{line} = \n" : $"{line} = {r.Entry.Lemma}|{(r.Entry.Uncertain ? "true" : "false")}|{string.Join('+', r.Tags)}|{string.Join('>', r.Steps)}|{string.Join('>', r.StepTags.Select(t => string.Join('+', t)))}\n");
        continue;
    }
    if (line.StartsWith('%'))
    {
        var pos = parts[0][1..].Replace("+", "");
        var page = dictionary.Browse(pos.Length > 0 ? pos : null, parts[1], parts[0].Contains('+'), int.Parse(parts[2]), 200, parts.Length > 3 ? int.Parse(parts[3]) : 0);
        output.Append($"{line} = {page.Total} {string.Join(" # ", page.Entries.Select(e => $"{e.Pos}|{e.Lemma}"))}\n");
        continue;
    }
    if (line.StartsWith('?'))
    {
        output.Append($"{line} = {string.Join(" # ", dictionary.Search(line[1..]).Select(e => $"{e.Pos}|{e.Lemma}|{e.Stem}|{string.Join(';', e.Meanings)}"))}\n");
        continue;
    }
    if (parts.Length > 1)
    {
        output.Append($"{line} = {string.Join(' ', dictionary.Conjugate(parts[0], parts[1..]).Concat(dictionary.Decline(parts[0], parts[1..])))}\n");
        continue;
    }
    var readings = dictionary.Analyze(line).Select(r => string.Join('|',
        r.Entry.Pos, r.Entry.Uncertain ? "true" : "false", r.Entry.Lemma, r.Entry.Latin, r.Entry.Ipa, r.Entry.Stem,
        string.Join(';', r.Entry.Meanings), string.Join('+', r.Tags), string.Join('>', r.Steps), string.Join('>', r.StepTags.Select(t => string.Join('+', t))), r.Before));
    output.Append($"{line} = {string.Join(" # ", readings)}\n");
}
File.WriteAllText(args[1], output.ToString());
