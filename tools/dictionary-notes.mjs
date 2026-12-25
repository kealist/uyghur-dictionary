// Takes from the printed Uyghur dictionaries what they say about spelling.
//   node tools/dictionary-notes.mjs <folder with the *_headwords.tsv files>
// The files are https://github.com/UyghurReferenceTexts/uyghur-headword-lists
// (CC BY 4.0). Output: tools/dictionary-notes.json, which the build tools read:
//   keeps:    nouns printed with a possessive that keeps its a or e (رومال, رومالى)
//   drops:    nouns whose last vowel drops out (بويۇن, بوينى)
//   standard: spellings by ear and the headword they stand for (كىتاپ, كىتاب)
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { decode, encode, root } from "./sources.mjs";

const folder = process.argv[2];
const heads = new Set(), keeps = new Set(), drops = new Set();
const isVowel = (ch) => "aeouöüéi".includes(ch);
for (const file of readdirSync(folder).filter((f) => f.endsWith("_headwords.tsv")).sort()) {
  // The 1990s volumes are older than today's spelling rules.
  if (file.includes("1990s")) continue;
  const byId = new Map();
  for (const line of readFileSync(`${folder}/${file}`, "utf8").split("\n").slice(1)) {
    const [id, entry, type] = line.split("\t");
    if (!entry) continue;
    const code = encode(entry.trim().replace(/[¹²³⁴⁵]+$/, ""));
    if (!code) continue;
    if (type === "headword") byId.set(id, code), heads.add(code);
    const word = type === "inflected" && byId.get(id.replace(/-i\d+$/, ""));
    if (!word) continue;
    const last = word.at(-1), vowelAt = isVowel(last) ? word.length - 1 : word.length - 2;
    if ("ae".includes(word[vowelAt]) && code === word + (isVowel(last) ? "si" : "i")) keeps.add(word);
    if (!isVowel(last) && isVowel(word[vowelAt]) && code === word.slice(0, vowelAt) + last + "i") drops.add(word);
  }
}
const nouns = JSON.parse(readFileSync(new URL("data/nouns.json", root))).nouns;
const standard = {};
for (const { stem } of nouns) {
  const code = encode(stem);
  if (!code) continue; // a two-word entry
  const right = code.replace(/p$/, "b").replace(/t$/, "d");
  if (right !== code && !heads.has(code) && heads.has(right)) standard[stem] = decode(right);
}
const list = (set) => [...set].map(decode).sort();
writeFileSync(new URL("tools/dictionary-notes.json", root), JSON.stringify({ keeps: list(keeps), drops: list(drops), standard }, null, 1) + "\n");
console.log({ keeps: keeps.size, drops: drops.size, standard: Object.keys(standard).length });
