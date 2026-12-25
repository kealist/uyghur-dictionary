// Counts how often each dictionary word occurs, so that English search can put
// everyday words first.
//   node tools/count-words.mjs <uyghur-train.conllu> [<counts.json> ...]
// A counts file holds [[word, count], ...]. Output: tools/common.json, which
// gives each word a level: 1 for 4 times, 2 for 8, 3 for 16, up to 8.
// Run the build tools after it.
import { readFileSync, writeFileSync } from "node:fs";
import { analyze, lookup } from "../js/src/index.js";
import { lines, root } from "./sources.mjs";

const [treebank, ...files] = process.argv.slice(2);
const counts = new Map();
const add = (word, n) => counts.set(word, (counts.get(word) ?? 0) + n);
for (const line of lines(treebank)) {
  const [id, form, , pos] = line.split("\t");
  if (/^\d+$/.test(id) && pos !== "PUNCT") add(form, 1);
}
for (const file of files) for (const [word, n] of JSON.parse(readFileSync(file, "utf8"))) add(word, n);

const uses = new Map();
for (const [word, n] of counts) {
  const first = analyze(word)[0];
  if (!first || first.tags.includes("old-spelling")) continue;
  const key = `${first.pos}|${first.stem}`;
  uses.set(key, (uses.get(key) ?? 0) + n);
}
// كىتاپ is كىتاب spelled as it is said: count it for the standard spelling.
const parts = (e) => e.meanings.flatMap((m) => m.split(/[,;] */));
for (const [key, n] of [...uses]) {
  const [pos, stem] = key.split("|");
  const standard = stem.replace(/پ$/, "ب").replace(/ت$/, "د");
  if (standard === stem) continue;
  const [said, right] = [stem, standard].map((s) => lookup(s).find((e) => e.pos === pos && e.stem === s));
  if (!said || !right || !parts(said).some((m) => parts(right).includes(m))) continue;
  console.log(stem, "counts for", standard);
  uses.set(`${pos}|${standard}`, (uses.get(`${pos}|${standard}`) ?? 0) + n);
  uses.delete(key);
}
const levels = [...uses].filter(([, n]) => n >= 4).map(([key, n]) => [key, Math.min(8, Math.floor(Math.log2(n)) - 1)])
  .sort(([a], [b]) => (a < b ? -1 : 1));
writeFileSync(new URL("tools/common.json", root), `{\n${levels.map(([k, n]) => `  ${JSON.stringify(k)}: ${n}`).join(",\n")}\n}\n`);
console.log(counts.size, "different words;", levels.length, "dictionary words used at least 4 times");
