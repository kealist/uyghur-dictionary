// Builds data/nouns.json: nouns, names and adjectives.
//   node tools/build-nouns.mjs <uig.lexc> <kaikki Uyghur .jsonl> <ug_udt-ud-train.conllu> \
//     <apertium-uig-tur.uig-tur.dix> <kaikki Turkish nouns .jsonl> <kaikki Turkish adjectives .jsonl>
// Then run tools/sync-data.mjs.
import { readFileSync, writeFileSync } from "node:fs";
import { attach, stemState } from "../js/src/engine.js";
import { decode, encode, extended, grammar, handMeanings, lines, phrases, repair, root, treebankWords, turkishMeanings, turkishWords, verbForms, withCommon, wrongHints } from "./sources.mjs";

const [lexcPath, wiktPath, trainPath, dixPath, turkishNouns, turkishAdjectives] = process.argv.slice(2);
const POS = { noun: "noun", name: "name", adj: "adjective" };
const isVowel = (ch) => "aeouöüéi".includes(ch);

const words = new Map(); // "pos|code" → what the sources say
const entryFor = (pos, code) => {
  const key = `${pos}|${code}`;
  return words.get(key) ?? words.set(key, { pos, code, harmony: new Set(), meanings: [], tables: new Set() }).get(key);
};

// 1. Apertium: the words, and marks for harmony, unweakened and dropped vowels.
for (const line of lines(lexcPath)) {
  const m = line.match(/^([^!:\s][^:]*):(.*?) (N1|A[1-4]|NP-[A-Z-]+) *;/);
  const code = m && encode(m[1]);
  if (!code) continue;
  const entry = entryFor(m[3] === "N1" ? "noun" : m[3][0] === "A" ? "adjective" : "name", code);
  if (m[2].includes("%{e%}")) entry.harmony.add("front");
  if (m[2].includes("%{a%}")) entry.harmony.add("back");
  if (m[2].includes("%{☫%}")) entry.fixed = true;
  if (m[2].includes("%{û%}")) entry.drops = true;
}

// 2. Wiktionary: meanings, harmony from the plural, irregular possessives.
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
  const entry = entryFor(POS[item.pos], code);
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
const extra = JSON.parse(readFileSync(new URL("extra-nouns.json", import.meta.url)));
for (const [stem, pos, meanings] of extra.words) {
  const entry = entryFor(pos, encode(stem));
  if (!entry.meanings.length) entry.meanings = meanings;
}
for (const stem of extra.weakens) for (const pos of Object.values(POS)) {
  const entry = words.get(`${pos}|${encode(stem)}`);
  if (entry) entry.weakens = true;
}
const [drops, doubles] = [extra.drops, extra.doubles].map((list) => new Set(list.map(encode)));

// 3. Turkish translations for words with no direct meaning.
const turkish = { noun: turkishWords(dixPath, "n"), adjective: turkishWords(dixPath, "adj") };
const [nounMeanings, adjectiveMeanings] = await Promise.all([
  turkishMeanings(turkishNouns, new Set(turkish.noun.values())),
  turkishMeanings(turkishAdjectives, new Set(turkish.adjective.values())),
]);
const viaTurkish = { noun: nounMeanings, adjective: adjectiveMeanings };

// 4. The treebank's TRAINING part settles what the others leave open.
const seen = treebankWords(trainPath, "NOUN", "PROPN", "ADJ");
const possessive = [{ c: "Um", v: "m" }, { c: "Uñ", v: "ñ" }, { c: "i", v: "si" }, { c: "imiz", v: "miz" }];
const endings = ["", "niñ", "ni", "GA", "DA", "Din", "Diki"];
function count(code, harmony, fixed, short, forms) {
  let n = 0;
  for (const form of forms) {
    const base = attach(stemState(code, harmony, fixed, short, "noun"), { form });
    for (const ending of endings) if (seen.has(attach(base, { form: ending }).text)) n++;
  }
  return n;
}

for (const [key, entry] of [...words]) {
  const right = repair(entry.code, (c) => words.has(`${entry.pos}|${c}`));
  if (right === entry.code) continue;
  words.delete(key);
  if (right) words.set(`${entry.pos}|${right}`, { ...entry, code: right });
}

// 5. Which nouns keep a final-syllable a or e (ئىلھامى) and which weaken it,
// settled by counting both spellings in some 480 printed books.
const books = JSON.parse(readFileSync(new URL("book-vowels.json", import.meta.url)));
const [keeps, weakens] = [books.keeps, books.weakens].map((list) => new Set(list.map(encode)));

// What the 2009 spelling dictionary and the 2011 dictionary print about them.
const notes = JSON.parse(readFileSync(new URL("dictionary-notes.json", import.meta.url)));
const printedKeeps = new Set(notes.keeps.map(encode));
for (const stem of notes.drops) drops.add(encode(stem));

const known = new Set([...words.values()].map((w) => w.code));

function harmonyOf({ code, harmony }) {
  if (harmony.size === 1) return { harmony: [...harmony][0] };
  const deciding = [...code].reverse().find((ch) => "aoueöü".includes(ch));
  if (deciding) return { harmony: "aou".includes(deciding) ? "back" : "front" };
  const score = (h) => count(code, h, false, null, ["", "lAr"]);
  const [back, front] = [score("back"), score("front")];
  if (back !== front) return { harmony: back > front ? "back" : "front" };
  const last = [...code].reverse().find((ch) => "qğkg".includes(ch));
  if (last) return { harmony: "qğ".includes(last) ? "back" : "front" };
  return { harmony: "back", harmonyGuessed: true };
}

/** How the stem changes before a possessive vowel. */
function changesOf(entry, harmony) {
  const { code, tables } = entry;
  // The standard is ناھىيەسى, but many books have ناھىيىسى: accept both.
  if (printedKeeps.has(code)) return /iye$/.test(code) || weakens.has(code) ? { fixedGuessed: true } : { fixed: true };
  // Apertium marks these unweakened, but text has ناھىيىسى and پائالىيىتى.
  if (/iyet?$/.test(code)) return {};
  const last = code.at(-1);
  if (doubles.has(code)) return { fixed: true, short: code + last };
  if (isVowel(last)) {
    const short = code + "y";
    if (tables.has("süyi")) return { short: "süy" };
    if (!entry.weakens && seen.has(short + "i") || (entry.fixed && tables.has(short + "i"))) return { fixed: true, short };
    if (!"ae".includes(last) || entry.weakens) return {};
    if (entry.fixed) return { fixed: true };
    return tables.has(code.slice(0, -1) + "isi") ? {} : guess(code, harmony, [...possessive, "lAr", ""]);
  }
  const vowelAt = code.length - 2;
  if (!isVowel(code[vowelAt])) return {};
  const short = code.slice(0, vowelAt) + last;
  const canDrop = [...code].filter(isVowel).length > 1 && !isVowel(code[vowelAt - 1]);
  if (canDrop && (entry.drops || drops.has(code) || tables.has(short + "i"))) return { short };
  // Without a source that says so, a dropped i, u or ü needs two forms seen in
  // text, and no other word that would explain them (ئالما for ئالم-).
  const explained = ["", "a", "e", "i", "u"].some((end) => known.has(short + end));
  if (canDrop && !"ae".includes(code[vowelAt]) && !explained && count(code, harmony, false, short, possessive) > 1)
    return { short };
  if (!"ae".includes(code[vowelAt])) return {};
  if (entry.fixed) return { fixed: true };
  const weak = attach(stemState(code, harmony, false, null, "noun"), { form: "i" }).text;
  return tables.has(weak) ? {} : guess(code, harmony, possessive);
}
function guess(code, harmony, forms) {
  const weak = count(code, harmony, false, null, forms);
  const fixed = count(code, harmony, true, null, forms);
  // Forms that look the same either way count on both sides and cancel out.
  if (weak !== fixed) return fixed > weak ? { fixed: true } : {};
  if (keeps.has(code)) return { fixed: true };
  return weakens.has(code) ? {} : { fixedGuessed: true };
}

const list = [];
for (const entry of words.values()) {
  const { pos, code, byTable } = entry;
  if (![...code].some(isVowel) || code.length < 2) continue;
  if (!entry.meanings.length && verbForms.has(decode(code))) continue;
  const harmony = harmonyOf(entry);
  const base = { stem: decode(code), pos, ...harmony };
  if (byTable?.has("y") && byTable?.has("s") && /[ae]$/.test(code)) {
    list.push({ ...base, meanings: byTable.get("s") });
    list.push({ ...base, fixed: true, short: decode(code + "y"), meanings: byTable.get("y") });
    continue;
  }
  const { short, ...changes } = changesOf(entry, harmony.harmony);
  const item = { ...base, ...changes, ...(short ? { short: decode(short) } : {}) };
  const word = turkish[pos]?.get(code);
  const approx = viaTurkish[pos]?.get(word);
  const byHand = handMeanings[pos === "name" ? "names" : "others"][item.stem];
  if (entry.meanings.length) item.meanings = extended(item.pos, item.stem, entry.meanings);
  else if (byHand) item.meanings = byHand;
  else if (approx?.length && !wrongHints.has(item.stem)) Object.assign(item, { turkish: word, approx });
  list.push(item);
}
list.push(...phrases("noun", list));
list.sort((a, b) => (a.stem < b.stem ? -1 : a.stem > b.stem ? 1 : a.pos < b.pos ? -1 : a.pos > b.pos ? 1 : 0));
writeFileSync(
  new URL("data/nouns.json", root),
  `{"nouns":[\n${list.map((v) => JSON.stringify(withCommon(v))).join(",\n")}\n]}\n`,
);
const n = (test) => list.filter(test).length;
console.log({
  words: list.length, nouns: n((v) => v.pos === "noun"), adjectives: n((v) => v.pos === "adjective"), names: n((v) => v.pos === "name"),
  withMeanings: n((v) => v.meanings), withApproximateMeanings: n((v) => v.approx),
  harmonyGuessed: n((v) => v.harmonyGuessed), fixed: n((v) => v.fixed), fixedGuessed: n((v) => v.fixedGuessed),
  short: list.filter((v) => v.short).map((v) => `${v.stem}→${v.short}`).join(" "),
});
