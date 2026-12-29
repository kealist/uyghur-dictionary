// Builds data/verbs.json.
//   node tools/build-lexicon.mjs <headword list folder> <kaikki.jsonl> <ug_udt-ud-train.conllu>
// Then run tools/sync-data.mjs.
import { readFileSync, writeFileSync } from "node:fs";
import { createDictionary } from "../js/src/engine.js";
import { checkHandMeanings, decode, encode, extended, grammar, handMeanings, headwords, lines, phrases, repair, root, treebankWords, withCommon, hidesAWord } from "./sources.mjs";

const [listFolder, wiktPath, trainPath] = process.argv.slice(2);

// 1. Stems from the 2009 spelling dictionary, which prints them with their full
// last vowel (ئىشلە, چىرى). It also marks verbal nouns (ئىشلەش) as stems.
const { stems: listed, infinitives, modern } = headwords(listFolder);
const beforeEnding = (code) => (/^.?[ae]$/.test(code) ? code.slice(0, -1) + "é" : code.replace(/[ae]$/, "i"));
const infinitive = (code, ending) => [code, beforeEnding(code)].some((c) => infinitives.has(c + ending));
const stems = new Set([...listed].filter((code) =>
  !code.endsWith("š") || infinitive(code, "maq") || infinitive(code, "mek") ||
  !(listed.has(code.slice(0, -1)) || listed.has(code.slice(0, -2)))));
// Others are printed as infinitives, with the last vowel weakened: قالماق, توسىماق.
/** The full stem behind the one in an infinitive: ئىشلى- is ئىشلە, but چىرى- is چىرى. */
const fullStem = (weak, harmony, has) => (weak === "dé" ? "de" : weak === "yé" ? "ye"
  : !weak.endsWith("i") || has(weak) ? weak : weak.slice(0, -1) + (harmony === "back" ? "a" : "e"));
for (const word of modern) {
  const code = fullStem(word.slice(0, -3), word.endsWith("maq") ? "back" : "front", (c) => listed.has(c));
  if (/[aeouöüéi]/.test(code)) stems.add(code);
}

// Fragments such as با and ئو: every real verb this short has a meaning below.
for (const code of [...stems]) if (/^'?[^aeouöüéi']?[aeouöüéi]$/.test(code)) stems.delete(code);
// Rare verbs that look like a common one in an older spelling: كىلىدۇ is كېلىدۇ.
for (const rare of ["كىل", "سورۇ"]) stems.delete(encode(rare));

// 2. Wiktionary infinitives: the ending shows harmony, the senses give meanings.
const wikt = new Map();
for (const line of lines(wiktPath)) {
  if (!line) continue;
  const entry = JSON.parse(line);
  if (entry.pos !== "verb") continue;
  const code = encode(entry.word);
  const m = code?.match(/^(.+)(maq|mek)$/);
  if (!m) continue;
  const item = wikt.get(m[1]) ?? { harmony: m[2] === "maq" ? "back" : "front", meanings: [] };
  for (const sense of entry.senses) {
    const gloss = sense.glosses?.at(-1);
    if (gloss && !sense.form_of && !item.meanings.includes(gloss)) item.meanings.push(gloss);
  }
  wikt.set(m[1], item);
}


// 3. Harmony: printed infinitives, then the vowels, then the treebank's TRAINING part.
const seen = treebankWords(trainPath, "VERB");
const ENDINGS = { back: ["ğan", "qan", "may", "maq", "sa", "maydu", "masliq"], front: ["gen", "ken", "mey", "mek", "se", "meydu", "meslik"] };
function harmonyOf(code) {
  const printed = ["back", "front"].filter((h) => infinitive(code, h === "back" ? "maq" : "mek"));
  if (printed.length === 1) return { harmony: printed[0] };
  const deciding = [...code].reverse().find((ch) => "aoueöü".includes(ch));
  if (deciding) return { harmony: "aou".includes(deciding) ? "back" : "front" };
  const score = (h) => ENDINGS[h].filter((end) => seen.has(code + end)).length;
  if (score("back") !== score("front")) return { harmony: score("back") > score("front") ? "back" : "front" };
  if (/[qğx]/.test(code)) return { harmony: "back" };
  if (/[kg]/.test(code)) return { harmony: "front" };
  return { harmony: "front", harmonyGuessed: true };
}

// Stems whose last vowel never weakens: ئەۋەتىپ, not ئەۋېتىپ.
const FIXED = new Set(["'ewet"]);
const verbs = new Map(), unlisted = [];
const add = (code, info) => verbs.set(code, {
  stem: decode(code), ...info, ...(FIXED.has(code) ? { fixed: true } : {}), meanings: info.meanings ?? [],
});
for (const code of stems) add(code, harmonyOf(code));
// Wiktionary writes the infinitive, with the last vowel weakened: ئىشلىمەك.
for (const [weak, { harmony, meanings }] of wikt) {
  const spelled = fullStem(weak, harmony, (c) => verbs.has(c));
  const old = verbs.get(spelled);
  if (!old) add(spelled, { harmony, meanings });
  else Object.assign(old, { harmony, meanings: [...new Set([...old.meanings, ...meanings])] }), delete old.harmonyGuessed;
}

// 4. Verbs the sources lack, found by counting words in printed Uyghur books.
// Picked and glossed by hand; the meanings have not been checked by a speaker.
const extra = JSON.parse(readFileSync(new URL("extra-verbs.json", import.meta.url)));
for (const [stem, info] of Object.entries(extra)) {
  const code = encode(stem);
  const old = verbs.get(code);
  if (!old) verbs.set(code, { stem, ...info });
  else if (!old.meanings.length) old.meanings = info.meanings;
}

// 5. Verbs whose harmony the sources leave open, settled by counting endings in
// printed books: سىزماق, never سىزمەك.
const settled = JSON.parse(readFileSync(new URL("book-vowels.json", import.meta.url))).verbs;
for (const [harmony, stems] of Object.entries(settled)) {
  for (const stem of stems) {
    const code = encode(stem), guess = code.replace(/a$/, "e");
    const found = verbs.get(code) ?? verbs.get(guess) ?? { meanings: [] };
    verbs.delete(guess);
    delete found.harmonyGuessed;
    verbs.set(code, { ...found, stem, harmony });
  }
}

// Verbs with a hand-written meaning that the printed list leaves out, such as قال.
for (const stem of [...Object.keys(handMeanings.verbs), ...JSON.parse(readFileSync(new URL("phrases.json", import.meta.url))).verb.map(([, last]) => last)]) {
  const code = encode(stem);
  if (code && !verbs.has(code)) add(code, harmonyOf(code)), unlisted.push(stem);
}
// ياتاتتى "used to lie" is from يات, not from a verb ياتات.
// Nor are these verbs: چۆچۈپ is from چۆچۈ, كۆزگە is كۆز "eye" with an ending, ئەمگەن is from ئەم.
const notVerbs = "چۆچ تاتىرى ئۈرك يىغىۋېل ئازىي بولۇ بولات تولات بۆلەت بۇلدۇق ئاتقان قازغان ئەمگەن كۈلەر ئاتقا سالغا كۆزگە بىرگە ئەرگە سايغا جىڭغا بالغا ئۆتكە كەمدە قۇمدا ئاردا بەلدە ئەندە قاندا".split(" ");
// The word lists have some verbs that are only slips: بۇلۇپ is بولۇپ "being", and
// كىلەتتى and بىرىش are كېلەتتى "used to come" and بېرىش "giving".
const slips = new Map(Object.entries({ بۇل: "بول", كۈر: "كۆر", تۇل: "تول", تۇش: "توش", سۇق: "سوق", سۇز: "سوز", سۇلا: "سولا", چۈچۈ: "چۆچۈ", تۇنۇ: "تونۇ",
  // Spelled by ear, and common in print.
  ئەيىپلە: "ئەيىبلە", ئازاپلا: "ئازابلا", ئازاپلان: "ئازابلان", كۆتەر: "كۆتۈر", شاتلان: "شادلان", ھېساپلا: "ھېسابلا", ھېساپلان: "ھېسابلان", ھىساپلان: "ھېسابلان", ئۈگەن: "ئۆگەن", ئۈگەت: "ئۆگەت", قۇچاغلا: "قۇچاقلا", ۋاقىرا: "ۋارقىرا", كۈزەت: "كۆزەت", تىڭىرقا: "تېڭىرقا", تىجە: "تېجە", ئىتتىر: "ئىتتەر", جازىلا: "جازالا", تىپىرلا: "تېپىرلا" }));
for (const stem of [...slips.keys(), "كىلە", "بىرا", "بۇق", "غۇژ", "جۇۋاينى", "جۇۋاينە", "يېز", "دەي", "ئەكىلى", "ياتات", "كۆرۈنەت", ...notVerbs]) verbs.delete(encode(stem));
for (const [code, entry] of verbs) if (!entry.meanings.length) entry.meanings = handMeanings.verbs[entry.stem] ?? [];

// 6. The dictionary builds ئىشلەت from ئىشلە by rule, so such verbs are listed only
// when they have a meaning of their own, or when the rules do not reach them.
const VOICE = /(?:[dt][uü]r|[ğqgk][uü]z|[iuü]?[lnš]|t)$/;
function derived(code) {
  const base = code.replace(VOICE, "");
  if (base === code || base.length < 3) return false;
  const opened = [base, base.replace(/[ié]([^aeouöüéi]?)$/, "a$1"), base.replace(/[ié]([^aeouöüéi]?)$/, "e$1")];
  return opened.some((b) => b !== code && verbs.has(b));
}
const optional = new Map();
for (const [code, entry] of verbs) if (!entry.meanings.length && derived(code)) optional.set(code, entry);
const { analyze } = createDictionary(grammar, { verbs: [...verbs].filter(([c]) => !optional.has(c)).map(([, e]) => e), nouns: [], functionWords: [] });
let byRule = 0;
for (const [code, entry] of optional) {
  const form = decode(code + (entry.harmony === "back" ? "ğan" : "gen").replace(/^./, (g) => (/[ptcxsšfqkhbd]$/.test(code) ? (g === "g" ? "k" : "q") : g)));
  if (analyze(form).length) verbs.delete(code), byRule++;
}

const list = [...verbs]
  .filter(([code, v]) => {
    const right = repair(code, (c) => verbs.has(c));
    if (right) v.stem = decode(right);
    return right;
  })
  .map(([, v]) => {
    v.meanings = extended("verb", v.stem, v.meanings);
    if (!v.meanings.length) delete v.meanings;
    return v;
  })
  .flatMap((v, _, all) => (v === all[0] ? [v, ...phrases("verb", all)] : [v]))
  // To run and to stumble take a vowel before the present endings: يۈگۈرەيدۇ.
  .concat(["يۈگۈر", "مۈدۈر"].map((stem) => ({ stem: `${stem}ە`, harmony: "front", lemma: `${stem}مەك`, tags: ["spoken"], meanings: verbs.get(encode(stem)).meanings })))
  // Older books spell دې- as دى-: دىگەن, دىدى.
  .concat({ stem: "دى", harmony: "front", lemma: "دېمەك", tags: ["old-spelling"], meanings: verbs.get("de").meanings })
  .concat([...slips].map(([slip, stem]) => {
    const { harmony, meanings } = verbs.get(encode(stem));
    return { stem: slip, harmony, lemma: stem.replace(/[اە]$/, "ى") + (harmony === "back" ? "ماق" : "مەك"), tags: ["old-spelling"], meanings };
  }))
  // Older books and some dialects say تۈشتى for چۈشتى.
  .concat({ stem: "تۈش", harmony: "front", lemma: "چۈشمەك", tags: ["old-form"], meanings: verbs.get(encode("چۈش")).meanings })
  // كوردى for كۆردى would otherwise be "his Kurd".
  .concat({ stem: "كور", harmony: "front", lemma: "كۆرمەك", tags: ["old-spelling"], meanings: verbs.get(encode("كۆر")).meanings })
  // كۆتۈپ for كۈتۈپ, which would otherwise be a verb without a meaning.
  .concat({ stem: "كۆت", harmony: "front", lemma: "كۈتمەك", tags: ["old-spelling"], meanings: verbs.get(encode("كۈت")).meanings })
  .concat({ stem: "كور", harmony: "back", lemma: "كۆرمەك", tags: ["old-spelling"], meanings: verbs.get(encode("كۆر")).meanings })
  // بۇلغان for بولغان.
  .concat({ stem: "بۇل", harmony: "back", lemma: "بولماق", tags: ["old-spelling"], meanings: verbs.get(encode("بول")).meanings })
  .concat({ stem: "كورۇش", harmony: "back", lemma: "كۆرۈشمەك", tags: ["old-spelling"], meanings: verbs.get(encode("كۆرۈش")).meanings })
  // Some books write يېتىشقان for يېتىشكەن.
  .concat({ stem: "يېتىش", harmony: "back", lemma: "يېتىشمەك", tags: ["old-spelling"], meanings: verbs.get(encode("يېتىش")).meanings })
  .filter((entry) => !hidesAWord("verb", entry))
  .sort((a, b) => (a.stem < b.stem ? -1 : a.stem > b.stem ? 1 : 0));
checkHandMeanings(list, "verb");
// After t and r the causative is usually -guz (تۇتقۇز); a few short verbs in ch and sh take -ur (ئۇچۇر).
const firstForms = JSON.parse(readFileSync(new URL("first-forms.json", import.meta.url), "utf8"));
// ئەكەل "bring" changes like كەل alone: ئەكېلىپ. root is where that last part starts.
const compounds = { ئەكەل: 2, ئەكەت: 2, ئەپكەل: 3, ئەپكەت: 3, ئەپقاچ: 3, ئەسقات: 3, ھاڭۋاق: 3, داڭقات: 3 };
for (const entry of list) {
  if (compounds[entry.stem]) entry.root = compounds[entry.stem];
  // So does سېتىۋال "buy", like ئال: سېتىۋېلىپ; and تاشلىۋەت, like ئەت: تاشلىۋېتىپ.
  const helper = encode(entry.stem)?.match(/[iuü]w(?:al|et|er)$/);
  if (helper) entry.root = helper.index + 1;
  const last = entry.stem.split(" ").at(-1);
  if (firstForms.causativeUr.includes(last)) entry.start = "verb-ur";
  else if (firstForms.causativeGuz.includes(last) || (/[تر]$/.test(last) && !firstForms.causativeDur.includes(last))) entry.start = "verb-guz";
}
writeFileSync(
  new URL("data/verbs.json", root),
  `{"verbs":[\n${list.map((v) => JSON.stringify(withCommon(v, "verb"))).join(",\n")}\n]}\n`,
);
console.log({
  verbs: list.length,
  withMeanings: list.filter((v) => v.meanings).length,
  harmonyGuessed: list.filter((v) => v.harmonyGuessed).length,
  leftToTheRules: byRule, notInPrint: unlisted.join(" "),
});
