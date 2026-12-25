// Writes an input for tools/parity.sh with every entry (bare and with an ending),
// every English word in the meanings, and every entry in the other scripts.
//   node tools/parity-all.mjs <out.txt> && sh tools/parity.sh <out.txt>
import { readFileSync, writeFileSync } from "node:fs";

const data = (file) => Object.values(JSON.parse(readFileSync(new URL(`../data/${file}.json`, import.meta.url)))).find(Array.isArray);
const verbs = data("verbs"), others = [...data("nouns"), ...data("function-words")];
const lines = new Set();
for (const { stem } of verbs) for (const ending of ["", "دى", "ىپ"]) lines.add(stem + ending);
for (const { stem } of others) for (const ending of ["", "ى", "لار"]) lines.add(stem + ending);
for (const { meanings = [] } of [...verbs, ...others])
  for (const word of meanings.join(" ").toLowerCase().split(/[^a-z'-]+/)) if (word) lines.add(`?${word}`);
for (const script of ["latin", "yengi", "turkish", "cyrillic", "ipa"])
  for (const { stem } of [...verbs, ...others]) lines.add(`@${script}\t${stem}`);
writeFileSync(process.argv[2], [...lines].join("\n") + "\n");
console.log(`${lines.size} lines`);
