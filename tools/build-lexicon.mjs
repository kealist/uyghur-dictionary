// Builds data/verbs.json.
//   node tools/build-lexicon.mjs <uig.lexc> <kaikki.jsonl> <ug_udt-ud-train.conllu> \
//     <apertium-uig-tur.uig-tur.dix> <kaikki Turkish verbs .jsonl>
// Then run tools/sync-data.mjs.
import { readFileSync, writeFileSync } from "node:fs";
import { attach, stemState } from "../js/src/engine.js";
import { decode, encode, extended, grammar, handMeanings, lines, phrases, repair, root, treebankWords, turkishMeanings, turkishWords, withCommon, wrongHints } from "./sources.mjs";

const [lexcPath, wiktPath, trainPath, dixPath, turkishPath] = process.argv.slice(2);

// 1. Apertium stems, with its harmony marks and the few English meanings it has.
const raw = new Map();
for (const line of lines(lexcPath)) {
  const m = line.match(/^([^!:\s][^:]*):(.*?) V-(?:TV|IV|TD) *;(.*)$/);
  if (!m || m[1].includes("% ")) continue;
  const code = encode(m[1]);
  if (!code) continue;
  const entry = raw.get(code) ?? { meanings: new Set() };
  if (m[2].includes("%{e%}")) entry.harmony = "front";
  if (m[2].includes("%{a%}")) entry.harmony = "back";
  const gloss = m[3].match(/"([^"]+)"/)?.[1];
  if (gloss) entry.meanings.add(`to ${gloss.replace(/^to /, "")}`);
  raw.set(code, entry);
}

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

// Turkish translations, and English meanings of those Turkish verbs.
const turkish = new Map();
for (const [code, stem] of turkishWords(dixPath, "v")) {
  const vowel = [...stem].reverse().find((ch) => "aıoueiöü".includes(ch));
  if (vowel) turkish.set(code, stem + ("aıou".includes(vowel) ? "mak" : "mek"));
}
const viaTurkish = await turkishMeanings(turkishPath, new Set(turkish.values()));

// 3. Words seen in the treebank's TRAINING part, used only to settle doubtful stems.
const seen = treebankWords(trainPath, "VERB");
const forms = (stem, harmony, patterns) =>
  patterns.map((form) => attach(stemState(stem, harmony), { form }).text);

const consonantStems = new Set([...raw.keys()].filter((c) => !/[aeouöüéi]$/.test(c)));

function guessHarmony(code) {
  const deciding = [...code].reverse().find((ch) => "aoueöü".includes(ch));
  if (deciding) return { harmony: "aou".includes(deciding) ? "back" : "front" };
  const score = (h) =>
    forms(code, h, ["GAn", "mAy", "mAK", "sA", "mAydu", "GAndin", "GAnda", "mAsliK"]).filter((f) =>
      seen.has(f)).length;
  if (score("back") !== score("front"))
    return { harmony: score("back") > score("front") ? "back" : "front" };
  if (/[qğx]/.test(code)) return { harmony: "back" };
  if (/[kg]/.test(code)) return { harmony: "front" };
  // é often comes from a or e: يېزىل is from ياز, ئېزىل from ئەز.
  const m = code.match(/^(.*)é(.)i.$/);
  if (m) {
    const back = raw.has(`${m[1]}a${m[2]}`);
    const front = raw.has(`${m[1]}e${m[2]}`);
    if (back !== front) return { harmony: back ? "back" : "front" };
  }
  return { harmony: "front", harmonyGuessed: true };
}

// Both sources write vowel-final stems in weakened form (ئىشلى for ئىشلە).
// Restore the vowel unless there is evidence that the i is original (قېرى, چىرى).
function restoreVowel(code, harmony) {
  if (!code.endsWith("i")) return code;
  const body = code.slice(0, -1);
  const full = body + (harmony === "back" ? "a" : "e");
  if (consonantStems.has(body)) return full; // بىلىپ is from بىل, so it says nothing here
  const evidence = (stem) =>
    ["t"].filter((s) => consonantStems.has(stem + s)).length +
    ["p", "š", "ydu", "wat", "watidu", "watqan", "y"].filter((s) => seen.has(stem + s)).length;
  return evidence(code) > evidence(full) ? code : full;
}

// Printed books show these keep their i: ئىرغىپ, never ئىرغاپ.
const FINAL_I = new Set(
  ("ئالجا ئىتتە ئىرغا ئىششە ئىۋە ئېرە ئېرەنشە ئەرزە ئەكچە تاراقشا جىجە رەنجە سارقا ساقا سىرغا سىلكە سىيرە سەمرە سەگە شالاقشا غودۇڭشا غىڭشا قايرا قوداڭشا قېرا كاپشا كەڭرە لايقا مىجە نالا يانجا يانچىلا يەڭگە پالاقشا چاپچا چىمدە ھالقا ھاۋشا ۋاڭشا").split(" "));

// Stems whose last vowel never weakens: ئەۋەتىپ, not ئەۋېتىپ.
const FIXED = new Set(["'ewet"]);

const verbs = new Map();
function add(code, info) {
  // The Turkish dictionary spells vowel-final stems in full: تەستىقلە.
  const body = code.slice(0, -1);
  const full = code.endsWith("i") ? ["a", "e"].filter((v) => turkish.has(body + v)) : [];
  const spelled = full.length === 1 ? body + full[0] : null;
  const known = info.harmony ?? wikt.get(code)?.harmony ??
    (spelled ? (full[0] === "a" ? "back" : "front") : undefined);
  const { harmony, harmonyGuessed } = known ? { harmony: known } : guessHarmony(code);
  const restored = code === "di" ? "de" : code === "yé" ? "ye" : spelled ?? restoreVowel(code, harmony);
  const stem = FINAL_I.has(decode(restored)) ? restored.slice(0, -1) + "i" : restored;
  const citation = attach(stemState(stem, harmony), { form: grammar.citation }).text.slice(0, -3);
  const meanings = [...new Set([...(wikt.get(citation)?.meanings ?? []), ...(info.meanings ?? [])])];
  const old = verbs.get(stem);
  verbs.set(stem, {
    stem: decode(stem),
    harmony: old && !old.harmonyGuessed ? old.harmony : harmony,
    ...(harmonyGuessed && (!old || old.harmonyGuessed) ? { harmonyGuessed: true } : {}),
    ...(FIXED.has(stem) ? { fixed: true } : {}),
    meanings: [...new Set([...(old?.meanings ?? []), ...meanings])],
  });
}
for (const [code, info] of raw) {
  // Skip bare leftovers such as ئى and forms of "to come/give" with a raised vowel.
  if (["'i", "mu", "me", "'idi"].includes(code)) continue;
  if (/^'?.?é[^aeouöüéi]$/.test(code) && raw.has(code.replace("é", "e"))) continue;
  add(code, info);
}
const covered = new Set([...verbs.keys()].map((stem) => {
  const { harmony } = verbs.get(stem);
  return attach(stemState(stem, harmony), { form: grammar.citation }).text.slice(0, -3);
}));
for (const [code, info] of wikt) if (!covered.has(code)) add(code, info);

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
    const found = verbs.get(code) ?? verbs.get(guess);
    if (!found) throw new Error(`no verb ${stem}`);
    verbs.delete(guess);
    delete found.harmonyGuessed;
    verbs.set(code, { ...found, stem, harmony });
  }
}

const list = [...verbs]
  .filter(([code, v]) => {
    const right = repair(code, (c) => verbs.has(c));
    if (right) v.stem = decode(right);
    return right;
  })
  .map(([code, v]) => {
    if (!v.meanings.length) v.meanings = handMeanings.verbs[v.stem] ?? [];
    v.meanings = extended("verb", v.stem, v.meanings);
    if (!v.meanings.length) {
      delete v.meanings;
      const word = turkish.get(code);
      const approx = viaTurkish.get(word);
      if (approx?.length && !wrongHints.has(v.stem)) Object.assign(v, { turkish: word, approx });
    }
    return v;
  })
  .flatMap((v, _, all) => (v === all[0] ? [v, ...phrases("verb", all)] : [v]))
  // Older books spell دې- as دى-: دىگەن, دىدى.
  .concat({ stem: "دى", harmony: "front", lemma: "دېمەك", tags: ["old-spelling"], meanings: verbs.get("de").meanings })
  .sort((a, b) => (a.stem < b.stem ? -1 : a.stem > b.stem ? 1 : 0));
writeFileSync(
  new URL("data/verbs.json", root),
  `{"verbs":[\n${list.map((v) => JSON.stringify(withCommon(v, "verb"))).join(",\n")}\n]}\n`,
);
console.log({
  verbs: list.length,
  withMeanings: list.filter((v) => v.meanings).length,
  withApproximateMeanings: list.filter((v) => v.approx).length,
  harmonyGuessed: list.filter((v) => v.harmonyGuessed).length,
  keptOriginalI: list.filter((v) => v.stem.endsWith("ى")).map((v) => v.stem).join(" "),
});
