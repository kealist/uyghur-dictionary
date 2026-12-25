// Turns an English → Uyghur word list around, for private use.
//   node tools/import-meanings.mjs <english-uyghur.json>
// Input: { "Entries": [{ "word": "bind", "definition": "v. ① باغلىماق، ..." }] }
// Output: private/meanings.json, which git ignores. Do not publish it unless
// you have the right to redistribute the word list.
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { lookup } from "../js/src/index.js";

const { Entries } = JSON.parse(readFileSync(process.argv[2], "utf8"));
const cache = new Map();
const find = (word) => cache.get(word) ?? cache.set(word, lookup(word)).get(word);

const found = new Map(); // stem → [[position in the entry, English], ...]
for (const { word, definition } of Entries) {
  if (!/\bv(\.|[ti]\b)/.test(definition)) continue;
  const english = `to ${word.replace(/\s*\d+$/, "").trim()}`;
  const senses = definition.replace(/\([^)]*\)|<[^>]*>/g, " ").split(/[①-⑳.]/);
  senses.forEach((sense, position) => {
    // After a colon come example phrases, which translate more than the headword.
    for (const part of sense.split(":")[0].split(/[،؛;]/)) {
      const uyghur = part.replace(/[^\u0600-\u06ff ]/g, "").trim();
      if (!/^\S+(ماق|مەك)$/.test(uyghur)) continue;
      for (const { stem, meanings } of find(uyghur)) {
        if (meanings.length) continue;
        const list = found.get(stem) ?? found.set(stem, []).get(stem);
        if (!list.some(([, e]) => e === english)) list.push([position, english]);
      }
    }
  });
}
const result = Object.fromEntries(
  [...found].sort(([a], [b]) => (a < b ? -1 : 1)).map(([stem, list]) => [
    stem, list.sort((a, b) => a[0] - b[0]).map(([, english]) => english),
  ]),
);
const folder = new URL("../private/", import.meta.url);
mkdirSync(folder, { recursive: true });
writeFileSync(new URL("meanings.json", folder), JSON.stringify(result, null, 1) + "\n");
const hinted = Object.keys(result).filter((s) => lookup(s)[0].approximateMeanings.length).length;
console.log({ verbs: found.size, hadNothing: found.size - hinted, hadOnlyHints: hinted });
