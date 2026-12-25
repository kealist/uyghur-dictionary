// Builds data/verbs.json.
//   node tools/build-lexicon.mjs <uig.lexc> <kaikki.jsonl> <ug_udt-ud-train.conllu> \
//     <apertium-uig-tur.uig-tur.dix> <kaikki Turkish verbs .jsonl>
// Then run tools/sync-data.mjs.
import { createReadStream, readFileSync, writeFileSync } from "node:fs";
import { createInterface } from "node:readline";
import { attach, stemState } from "../js/src/engine.js";

const [lexcPath, wiktPath, trainPath, dixPath, turkishPath] = process.argv.slice(2);
const root = new URL("..", import.meta.url);
const grammar = JSON.parse(readFileSync(new URL("data/grammar.json", root)));
const toArabic = Object.fromEntries(Object.entries(grammar.alphabet).map(([a, c]) => [c, a]));
const decode = (code) => [...code].map((ch) => toArabic[ch]).join("");
const encode = (word) => {
  const clean = word.normalize("NFKC").replace(/[\u200b-\u200f]/g, "").replace(/ک/g, "ك");
  let out = "";
  for (const ch of clean) {
    if (!(ch in grammar.alphabet)) return null;
    out += grammar.alphabet[ch];
  }
  return out;
};
const lines = (path) => readFileSync(path, "utf8").split("\n");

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
for (const line of lines(dixPath)) {
  const m = line.match(/^\s*<e[^>]*><p><l>([^<]+)<s n="v"\/>.*<r>((?:[^<]|<b\/>)+)<s n="v"\/>/);
  const code = m && encode(m[1]);
  if (!code) continue;
  const stem = m[2].replaceAll("<b/>", " ");
  const vowel = [...stem].reverse().find((ch) => "aıoueiöü".includes(ch));
  if (vowel && !turkish.has(code)) turkish.set(code, stem + ("aıou".includes(vowel) ? "mak" : "mek"));
}
const wanted = new Set(turkish.values());
const turkishMeanings = new Map();
for await (const line of createInterface({ input: createReadStream(turkishPath) })) {
  const word = line.match(/"word": ?"([^"]+)"/)?.[1];
  if (!wanted.has(word)) continue;
  const entry = JSON.parse(line);
  if (entry.word !== word || entry.lang_code !== "tr") continue;
  const list = turkishMeanings.get(word) ?? [];
  for (const sense of entry.senses) {
    const gloss = sense.glosses?.at(-1);
    if (gloss && !sense.form_of && !sense.alt_of && list.length < 2 && !list.includes(gloss)) list.push(gloss);
  }
  turkishMeanings.set(word, list);
}

// 3. Words seen in the treebank's TRAINING part, used only to settle doubtful stems.
const seen = new Set();
for (const line of lines(trainPath)) {
  const cols = line.split("\t");
  if (cols[3] === "VERB") seen.add(encode(cols[1]));
}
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
  const stem = code === "di" ? "de" : code === "yé" ? "ye" : spelled ?? restoreVowel(code, harmony);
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

const list = [...verbs]
  .map(([code, v]) => {
    if (!v.meanings.length) {
      delete v.meanings;
      const word = turkish.get(code);
      const approx = turkishMeanings.get(word);
      if (approx?.length) Object.assign(v, { turkish: word, approx });
    }
    return v;
  })
  .sort((a, b) => (a.stem < b.stem ? -1 : a.stem > b.stem ? 1 : 0));
writeFileSync(
  new URL("data/verbs.json", root),
  `{"verbs":[\n${list.map((v) => JSON.stringify(v)).join(",\n")}\n]}\n`,
);
console.log({
  verbs: list.length,
  withMeanings: list.filter((v) => v.meanings).length,
  withApproximateMeanings: list.filter((v) => v.approx).length,
  harmonyGuessed: list.filter((v) => v.harmonyGuessed).length,
  keptOriginalI: list.filter((v) => v.stem.endsWith("ى")).map((v) => v.stem).join(" "),
});
