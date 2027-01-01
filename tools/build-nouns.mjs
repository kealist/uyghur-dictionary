// Builds data/nouns.json: nouns, names and adjectives.
//   node tools/build-nouns.mjs <headword list folder> <kaikki Uyghur .jsonl> <ug_udt-ud-train.conllu>
// Then run tools/sync-data.mjs.
import { readFileSync, writeFileSync } from "node:fs";
import { createDictionary } from "../js/src/engine.js";
import { checkHandMeanings, decode, encode, extended, grammar, handMeanings, headwords, hidesAWord, lines, pairs, phrases, repair, root, treebankClasses, treebankWords, verbForms, withCommon } from "./sources.mjs";

const [listFolder, wiktPath, trainPath] = process.argv.slice(2);
const POS = { noun: "noun", name: "name", adj: "adjective" };
const isVowel = (ch) => "aeouöüéi".includes(ch);

const words = new Map(); // "pos|code" → what the sources say
const entryFor = (pos, code) => {
  const key = `${pos}|${code}`;
  return words.get(key) ?? words.set(key, { pos, code, harmony: new Set(), meanings: [], tables: new Set() }).get(key);
};

const extra = JSON.parse(readFileSync(new URL("extra-nouns.json", import.meta.url)));
// Stems that are only verbs: سات "sell!" is not also a noun because a word list has it.
const verbStems = new Set(JSON.parse(readFileSync(new URL("data/verbs.json", root))).verbs.filter((v) => v.meanings).map((v) => encode(v.stem)));

// 1. Wiktionary: meanings, harmony from the plural, irregular possessives.
for (const line of lines(wiktPath)) {
  if (!line) continue;
  const item = JSON.parse(line);
  const code = POS[item.pos] && encode(item.word);
  if (!code) continue;
  const glosses = item.senses
    .filter((s) => !s.form_of && !s.alt_of && s.glosses)
    .map((s) => s.glosses.at(-1))
    .filter((g) => !/transcription of|romani[sz]ation of/i.test(g));
  if (!glosses.length) continue;
  // Wiktionary files a few infinitives as nouns: كەتمەك "to go". They are in verbs.json.
  if (/(maq|mek)$/.test(code) && glosses.every((g) => /^to /.test(g))) continue;
  // extra.classes: where Wiktionary has the wrong word class.
  const entry = entryFor(extra.classes[item.word] ?? POS[item.pos], code);
  const form = (...tags) =>
    encode(item.forms?.find((f) => f.tags && tags.every((t) => f.tags.includes(t)))?.form ?? "");
  const plural = form("plural");
  if (plural?.endsWith("lar")) entry.harmony.add("back");
  if (plural?.endsWith("ler")) entry.harmony.add("front");
  const theirs = form("third-person", "nominative", "possessed-single");
  const table = theirs?.endsWith("yi") && !theirs.startsWith(code.slice(0, -1) + "is") ? "y" : theirs ? "s" : null;
  if (theirs) entry.tables.add(theirs);
  // Two words can share a spelling but decline differently, like بالا.
  (entry.byTable ??= new Map()).set(table, [...(entry.byTable.get(table) ?? []), ...glosses]);
  entry.meanings.push(...glosses.filter((g) => !entry.meanings.includes(g)));
}

// Words the sources lack, and nouns that lose a vowel (بۇرۇن, بۇرنى) or double a
// consonant (قەد, قەددى) before a possessive. Checked against printed books.
for (const [stem, pos, meanings] of extra.words) {
  const entry = entryFor(pos, encode(stem));
  if (!entry.meanings.length) entry.meanings = meanings;
}
for (const stem of extra.weakens) for (const pos of Object.values(POS)) {
  const entry = words.get(`${pos}|${encode(stem)}`);
  if (entry) entry.weakens = true;
}
const [drops, doubles] = [extra.drops, extra.doubles].map((list) => new Set(list.map(encode)));

// 2. The printed dictionaries: every word that both list, and those that one lists
// if the treebank or the books use them. They give no word class, so that comes from
// the treebank, from the ending, or from tools/word-classes.json.
const { heads } = headwords(listFolder);
const classes = treebankClasses(trainPath);
const used = new Set(JSON.parse(readFileSync(new URL("book-words.json", import.meta.url))).map(encode));
// A misspelt form of a noun takes only its own place, not that of the noun.
const small = new Set(JSON.parse(readFileSync(new URL("data/function-words.json", root))).functionWords.flatMap((w) => (w.pos === "noun" ? [w.stem] : [w.stem, w.lemma ?? w.stem])).map(encode));
const chosen = JSON.parse(readFileSync(new URL("word-classes.json", import.meta.url)));
const listed = new Set([...words.values()].map((w) => w.code));
const unclassed = [];
const wanted = new Set([...heads].filter(([code, n]) => n > 1 || used.has(code) || classes.has(code)).map(([code]) => code));
for (const stem of Object.keys(handMeanings.others)) wanted.add(encode(stem));
for (const code of wanted) {
  if (!code || listed.has(code) || small.has(code)) continue;
  const stem = decode(code), counts = classes.get(code) ?? {};
  // The dictionaries also list some plain forms: قولىدا "in the hand".
  if (/(?:i[dt][ae]|i[dt]in|[dt]iki|l[ie]ri)$/.test(code) && !chosen[stem] && !handMeanings.others[stem]) continue;
  const total = Object.values(counts).reduce((a, b) => a + b, 0);
  const share = (tag) => (counts[tag] ?? 0) / (total || 1);
  let as = chosen[stem] ?? [];
  if (!as.length) as = [share("NOUN") > 0.15 && "noun", share("ADJ") > 0.15 && "adjective"].filter(Boolean);
  if (!as.length) {
    if (handMeanings.others[stem]) unclassed.push(stem);
    as = [/(?:siz|raq|rek)$/.test(code) ? "adjective" : "noun"];
  }
  // Letter names and fragments: يى, نى.
  if (code.replace(/^'/, "").length < 3 && !chosen[stem] && !handMeanings.others[stem]) continue;
  for (const pos of as) entryFor(pos, code).fromPrint = true;
}
for (const stem of Object.keys(handMeanings.names)) entryFor("name", encode(stem));

// 3. The treebank's TRAINING part settles what the others leave open.
const seen = treebankWords(trainPath, "NOUN", "PROPN", "ADJ");
const bareForms = (h) => (h === "back" ? ["lar", "larni", "larniñ", "ğa", "qa", "larğa"] : ["ler", "lerni", "lerniñ", "ge", "ke", "lerge"]);
/** The stem as it stands before a possessive: خەۋەر, خەۋىرى and باش, بېشى. */
const theirStem = (code, fixed) => {
  if (fixed) return code;
  const at = isVowel(code.at(-1)) ? code.length - 1 : code.length - 2;
  if (!"ae".includes(code[at])) return code;
  return code.slice(0, at) + ([...code].filter(isVowel).length === 1 ? "é" : "i") + code.slice(at + 1);
};
/** How many possessive forms of the word the treebank has, if it changes in this way. */
function count(code, harmony, fixed, short) {
  const stem = short ?? theirStem(code, fixed), back = harmony === "back";
  const open = isVowel(stem.at(-1));
  const round = [...code].reverse().find(isVowel);
  const link = open ? "" : "ou".includes(round) ? "u" : "öü".includes(round) ? "ü" : "i";
  const dative = back ? "ğa" : "ge", da = back ? "da" : "de";
  let n = 0;
  for (const form of [link + "m", link + "ñ", open ? "si" : "i", open ? "miz" : "imiz"])
    for (const end of ["", "niñ", "ni", dative, da, "din", "diki"]) if (seen.has(stem + form + end)) n++;
  return n;
}

for (const [key, entry] of [...words]) {
  const right = repair(entry.code, (c) => words.has(`${entry.pos}|${c}`));
  if (right === entry.code) continue;
  words.delete(key);
  if (right) words.set(`${entry.pos}|${right}`, { ...entry, code: right });
}

// 4. Which nouns keep a final-syllable a or e (ئىلھامى) and which weaken it,
// settled by counting both spellings in some 480 printed books.
const books = JSON.parse(readFileSync(new URL("book-vowels.json", import.meta.url)));
const [keeps, weakens, mostlyKeeps, mostlyWeakens, backNouns, frontNouns] =
  [books.keeps, books.weakens, books.mostlyKeeps, books.mostlyWeakens, books.nouns.back, books.nouns.front].map((list) => new Set(list.map(encode)));

// What the 2009 spelling dictionary and the 2011 dictionary print about them.
const notes = JSON.parse(readFileSync(new URL("dictionary-notes.json", import.meta.url)));
const usuallyKeeps = new Set(extra.usuallyKeeps.map(encode));
const usuallyWeakens = new Set(extra.usuallyWeakens.map(encode));
const endsInShortWord = new Set(extra.endsInShortWord.map(encode));
const printedKeeps = new Set(notes.keeps.map(encode));
for (const stem of notes.drops) drops.add(encode(stem));

// A variant spelling that no source lists is made from the standard word.
// ئاللىقاچان is among the function words, so its variant takes the meaning from there.
const adverbs = new Map(JSON.parse(readFileSync(new URL("data/function-words.json", root))).functionWords
  .filter((w) => w.pos === "adverb" && w.meanings).map((w) => [w.stem, { pos: "adverb", harmony: new Set([w.harmony]), meanings: w.meanings, tables: new Set() }]));
for (const [variant, standard] of Object.entries(extra.standard)) for (const pos of ["noun", "adjective", "name", "adverb"]) {
  const code = encode(variant), of = words.get(`${pos}|${encode(standard)}`) ?? (pos === "adverb" ? adverbs.get(standard) : undefined);
  const meanings = of?.meanings.length ? of.meanings : (pos === "name" ? handMeanings.names : handMeanings.others)[standard];
  if (of && meanings && !words.has(`${pos}|${code}`)) words.set(`${pos}|${code}`, { ...of, code, meanings });
}

const known = new Set([...words.values()].map((w) => w.code));

// Books settle some words whose vowels do not tell: تېزرەك 2,100 times, تېزراق 290. Both are read.
const endings = new Map(Object.entries(extra.endings).map(([stem, harmony]) => [encode(stem), harmony]));
function harmonyOf({ code, harmony }, pos) {
  if (backNouns.has(code) && endings.get(code) !== "front") return { harmony: "back" };
  // A guess would also let the last vowel change (خەنزۇچا).
  if (endings.has(code)) return { harmony: endings.get(code), ...(/[ae]$/.test(code) ? {} : { harmonyGuessed: true }) };
  if (frontNouns.has(code)) return { harmony: "front" };
  // Languages and small things in -چە follow the word before it: خەنزۇچىغا, تامچىغا.
  if (pos === "noun" && /[aou][^aoueöü]*ce$/.test(code)) return { harmony: "back" };
  if (harmony.size === 1) return { harmony: [...harmony][0] };
  const deciding = [...code].reverse().find((ch) => "aoueöü".includes(ch));
  if (deciding) return { harmony: "aou".includes(deciding) ? "back" : "front" };
  const score = (h) => bareForms(h).filter((form) => seen.has(code + form)).length;
  const [back, front] = [score("back"), score("front")];
  if (back !== front) return { harmony: back > front ? "back" : "front" };
  const last = [...code].reverse().find((ch) => "qğkg".includes(ch));
  if (last) return { harmony: "qğ".includes(last) ? "back" : "front" };
  return { harmony: "back", harmonyGuessed: true };
}

/** How the stem changes before a possessive vowel. */
function changesOf(entry, harmony) {
  const { code, tables } = entry;
  // The standard is ناھىيەسى, but many books have ناھىيىسى: accept both. With both
  // marks the kept vowel is the usual form, with fixedGuessed alone the weakened one.
  const booksWeaken = weakens.has(code) || mostlyWeakens.has(code) || mostlyKeeps.has(code);
  if (printedKeeps.has(code) && /iye$/.test(code)) return { fixedGuessed: true };
  if (printedKeeps.has(code)) return { fixed: true, ...(booksWeaken ? { fixedGuessed: true } : {}) };
  // Text has ناھىيىسى and پائالىيىتى.
  if (/iyet?$/.test(code)) return {};
  const last = code.at(-1);
  // قەددى from قەد, رەڭگى from رەڭ.
  if (doubles.has(code)) return { fixed: true, short: code + (last === "ñ" ? "g" : last) };
  // باش is بېشى, and so are its compounds: يالاڭبېشى, قاشتېشى.
  if (endsInShortWord.has(code)) return { short: code.slice(0, -2) + "é" + last };
  if (isVowel(last)) {
    const short = code + "y";
    if (tables.has("süyi")) return { short: "süy" };
    if (!entry.weakens && seen.has(short + "i")) return { fixed: true, short };
    if (!"ae".includes(last) || entry.weakens) return {};
    return tables.has(code.slice(0, -1) + "isi") ? {} : guess(code, harmony);
  }
  const vowelAt = code.length - 2;
  if (!isVowel(code[vowelAt])) return {};
  const short = code.slice(0, vowelAt) + last;
  const canDrop = [...code].filter(isVowel).length > 1 && !isVowel(code[vowelAt - 1]);
  if (canDrop && (drops.has(code) || tables.has(short + "i"))) return { short };
  // Without a source that says so, a dropped i, u or ü needs two forms seen in
  // text, and no other word that would explain them (ئالما for ئالم-).
  const explained = ["", "a", "e", "i", "u"].some((end) => known.has(short + end));
  if (canDrop && !"ae".includes(code[vowelAt]) && !explained && count(code, harmony, false, short) > 1)
    return { short };
  if (!"ae".includes(code[vowelAt])) return {};
  const weak = theirStem(code, false) + "i";
  return tables.has(weak) ? {} : guess(code, harmony);
}
function guess(code, harmony) {
  if (mostlyKeeps.has(code)) return { fixed: true, fixedGuessed: true };
  if (mostlyWeakens.has(code)) return { fixedGuessed: true };
  const weak = count(code, harmony, false);
  const fixed = count(code, harmony, true);
  // Forms that look the same either way count on both sides and cancel out.
  if (weak !== fixed) return fixed > weak ? { fixed: true } : {};
  if (keeps.has(code)) return { fixed: true };
  return weakens.has(code) ? {} : { fixedGuessed: true };
}

const list = [], printOnly = new Set();
for (const entry of words.values()) {
  const { pos, code, byTable } = entry;
  if (![...code].some(isVowel) || code.length < 2) continue;
  const byHandToo = handMeanings[pos === "name" ? "names" : "others"][decode(code)];
  if (!entry.meanings.length && !byHandToo && (verbForms.has(decode(code)) || verbStems.has(code))) continue;
  const harmony = harmonyOf(entry, pos);
  const base = { stem: decode(code), pos, ...harmony };
  if (byTable?.has("y") && byTable?.has("s") && /[ae]$/.test(code)) {
    list.push({ ...base, meanings: extended(pos, decode(code), byTable.get("s")) });
    list.push({ ...base, fixed: true, short: decode(code + "y"), meanings: extended(pos, decode(code + "y"), byTable.get("y")) });
    continue;
  }
  const { short, ...changes } = changesOf(entry, harmony.harmony);
  // Writers often weaken a last a or e whatever the dictionaries say: كالىلار for كالالار.
  if (changes.fixed && !short && /[ae]$/.test(code)) changes.fixedGuessed = true;
  // Books print ئۇكىسى and سېپى, whatever a few words elsewhere say; ئۇكاسى is still read.
  if (usuallyWeakens.has(code) || (/[ae]$/.test(code) && !/iye$/.test(code) && changes.fixed && !short && weakens.has(code))) {
    delete changes.fixed;
    changes.fixedGuessed = true;
  }
  // They print بوستانى, seldom بوستىنى.
  if (usuallyKeeps.has(code)) Object.assign(changes, { fixed: true, fixedGuessed: true });
  // Names keep the vowel: ئابدۇللانىڭ, پەرىدەنى, فەۋزىيەنى. A few that books weaken (ئافرىقىنىڭ) do not. Older books print ئەنگلىيىنىڭ, today it is ئەنگلىيەنىڭ.
  if (pos === "name" && /[ae]$/.test(code) && !usuallyWeakens.has(code) && (/iye$/.test(code) || !(weakens.has(code) || mostlyWeakens.has(code)))) Object.assign(changes, { fixed: true, fixedGuessed: true });
  // Some write the vowel of a short word that weakens: غۇلجادا, قارانىڭ. In longer words that is read as a slip.
  // Not ئالا, or ئالالار "they can take" would be its plural.
  if (!changes.fixed && !extra.alwaysWeakens.includes(base.stem) && /^[^aeouöüéi]*[aeouöüéi][^aeouöüéi]+[ae]$/.test(code)) changes.fixedGuessed = true;
  const item = { ...base, ...changes, ...(short ? { short: decode(short) } : {}) };
  const byHand = handMeanings[pos === "name" ? "names" : "others"][item.stem];
  if (entry.meanings.length) item.meanings = extended(item.pos, item.stem, entry.meanings);
  else if (byHand) item.meanings = extended(item.pos, item.stem, byHand);
  // شۇئار is read as شوئار, and an English search gives only the standard spelling.
  if (extra.standard[item.stem]) {
    Object.assign(item, { lemma: extra.standard[item.stem], tags: ["old-spelling"] });
    // خەلقى belongs to the usual خەلق, not to the old spelling خەلىق.
    if (item.short === item.lemma) delete item.short;
  }
  list.push(item);
  if (entry.fromPrint && !item.meanings) printOnly.add(item);
}

// 5. A printed word with no meaning is listed only when the rules do not build it:
// ئابرۇيسىز is ئابرۇي "prestige" and -سىز. A reading that is likely a coincidence, such
// as توقۇما "textile" read as "don't weave!", does not count.
const BUILDS = new Set(["without", "having-or-being", "agent-noun", "verbal-noun", "plural", "like", "locative", "ablative",
  "dative", "ordinal", "together", "in-numbers-of", "attributive", "that", "participle", "past", "converb", "and-then", "conditional", "3",
  "intention", "negative", "passive", "causative", "reciprocal"]);
const data = (name) => JSON.parse(readFileSync(new URL(`data/${name}.json`, root)));
const { analyze } = createDictionary(grammar, {
  verbs: data("verbs").verbs.filter((v) => v.meanings),
  nouns: list.filter((item) => item.meanings),
  functionWords: data("function-words").functionWords,
});
let byRule = 0;
// ئالتاي is the name Altai, so a noun of the same spelling that nothing explains is not listed.
const named = new Set(list.filter((item) => item.pos === "name" && item.meanings).map((item) => item.stem));
for (let i = list.length - 1; i >= 0; i--) {
  if (hidesAWord(list[i].pos, list[i]) || (list[i].pos === "noun" && !list[i].meanings && named.has(list[i].stem))) {
    list.splice(i, 1);
    continue;
  }
  if (!printOnly.has(list[i])) continue;
  const built = analyze(list[i].stem).some((r) => r.tags.length && r.tags.every((tag) => BUILDS.has(tag)));
  if (built) list.splice(i, 1), byRule++;
}

list.push(...phrases("noun", list), ...pairs(list).map((pair) => extra.pairsKeep.includes(pair.stem) ? { ...pair, fixed: true, fixedGuessed: true } : pair));
// The plural of كۆز يېشى "tear" changes inside the word: كۆز ياشلىرى. It is listed as a form of it.
{
  const { analyze, decline } = createDictionary(grammar, { verbs: [], functionWords: [], nouns: list.filter((item) => item.pos === "noun" && item.meanings && !/[ -]/.test(item.stem)) });
  const stems = new Set(list.map((entry) => entry.stem));
  for (const entry of list.filter((item) => item.pos === "noun" && / \S*ى$/.test(item.stem) && !item.stem.includes("-"))) {
    const at = entry.stem.lastIndexOf(" ") + 1;
    const its = analyze(entry.stem.slice(at)).find((r) => r.tags.join() === "his-her-its-their");
    // Its endings are those of its last noun: ئورمان ئىچىگە, كۆز يېشىغا.
    if (its) entry.harmony = /[ەې]$/.test(decline(its.stem, ["his-her-its-their", "dative"])[0]) ? "front" : "back";
    const stem = its && entry.stem.slice(0, at) + decline(its.stem, ["plural", "his-her-its-their"])[0];
    if (!its || stems.has(stem)) continue;
    const harmony = decline(its.stem, ["plural"])[0].endsWith("لەر") ? "front" : "back";
    stems.add(stem);
    list.push({ stem, pos: "noun", harmony, meanings: entry.meanings, lemma: entry.stem, tags: ["plural"] });
  }
}
checkHandMeanings(list, "noun", "adjective", "name");
list.sort((a, b) => (a.stem < b.stem ? -1 : a.stem > b.stem ? 1 : a.pos < b.pos ? -1 : a.pos > b.pos ? 1 : 0));
// "My sleep" is ئۇيقۇم, but "my wish" is ئارزۇيۇم, and so are loans in -o (كىنويۇم).
const { longPossessive } = JSON.parse(readFileSync(new URL("first-forms.json", import.meta.url), "utf8"));
for (const entry of list) if (entry.pos === "noun" && (longPossessive.includes(entry.stem) || /[وۆ]$/.test(entry.stem))) entry.start = "noun-long";
// A variant spelling that a word list has as a word of its own still means what the usual one does.
for (const entry of list) {
  if (!entry.lemma || entry.meanings) continue;
  const usual = list.filter((e) => e.stem === entry.lemma && e.meanings);
  const same = usual.find((e) => e.pos === entry.pos) ?? usual[0];
  if (same) Object.assign(entry, { pos: same.pos, meanings: same.meanings });
}
const listedOnce = new Set();
for (let i = list.length - 1; i >= 0; i--) {
  const e = list[i];
  const key = `${e.pos}|${e.stem}|${e.harmony}|${e.short ?? ""}|${e.lemma ?? ""}|${(e.tags ?? []).join(",")}`;
  if (listedOnce.has(key)) list.splice(i, 1);
  else listedOnce.add(key);
}
writeFileSync(
  new URL("data/nouns.json", root),
  `{"nouns":[\n${list.map((v) => JSON.stringify(withCommon(v))).join(",\n")}\n]}\n`,
);
if (unclassed.length) console.log("no word class known, taken as nouns:", unclassed.join(" "));
const n = (test) => list.filter(test).length;
console.log({
  words: list.length, leftToTheRules: byRule, nouns: n((v) => v.pos === "noun"), adjectives: n((v) => v.pos === "adjective"), names: n((v) => v.pos === "name"),
  withMeanings: n((v) => v.meanings),
  harmonyGuessed: n((v) => v.harmonyGuessed), fixed: n((v) => v.fixed), fixedGuessed: n((v) => v.fixedGuessed),
  short: list.filter((v) => v.short).map((v) => `${v.stem}→${v.short}`).join(" "),
});
