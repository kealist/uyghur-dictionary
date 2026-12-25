// Counts how often each dictionary word occurs, so that English search can put
// everyday words first.
//   node tools/count-words.mjs <uyghur-train.conllu> [<counts.json> ...]
// A counts file holds [[word, count], ...]. Output: tools/common.json, which
// gives each word a level: 1 for 4 times, 2 for 8, 3 for 16, up to 8.
// Run the build tools after it.
import { readFileSync, writeFileSync } from "node:fs";
import { availableParallelism } from "node:os";
import { Worker, isMainThread, parentPort, workerData } from "node:worker_threads";
import { analyze, lookup } from "../js/src/index.js";
import { lines, root } from "./sources.mjs";

// Each worker counts the entries behind its share of the words.
if (!isMainThread) {
  const uses = new Map();
  for (const [word, n] of workerData) {
    const first = analyze(word)[0];
    if (!first || first.tags.includes("old-spelling")) continue;
    const key = `${first.pos}|${first.stem}`;
    uses.set(key, (uses.get(key) ?? 0) + n);
  }
  parentPort.postMessage(uses);
  parentPort.close();
} else await main();

async function main() {
  const [treebank, ...files] = process.argv.slice(2);
  const counts = new Map();
  const add = (word, n) => counts.set(word, (counts.get(word) ?? 0) + n);
  for (const line of lines(treebank)) {
    const [id, form, , pos] = line.split("\t");
    if (/^\d+$/.test(id) && pos !== "PUNCT") add(form, 1);
  }
  for (const file of files) for (const [word, n] of JSON.parse(readFileSync(file, "utf8"))) add(word, n);

  const uses = new Map();
  const shares = Array.from({ length: Math.max(1, availableParallelism() - 4) }, () => []);
  [...counts].forEach((item, i) => shares[i % shares.length].push(item));
  for (const part of await Promise.all(shares.map((workerData) => new Promise((done, fail) =>
    new Worker(new URL(import.meta.url), { workerData }).on("message", done).on("error", fail)))))
    for (const [key, n] of part) uses.set(key, (uses.get(key) ?? 0) + n);
  // كىتاپ is كىتاب spelled as it is said: count it for the standard spelling.
  const { standard } = JSON.parse(readFileSync(new URL("tools/dictionary-notes.json", root)));
  for (const [key, n] of [...uses]) {
    const [pos, stem] = key.split("|");
    const right = `${pos}|${standard[stem]}`;
    if (!standard[stem] || !lookup(standard[stem]).some((e) => e.pos === pos)) continue;
    uses.set(right, (uses.get(right) ?? 0) + n);
    uses.delete(key);
  }
  const levels = [...uses].filter(([, n]) => n >= 4).map(([key, n]) => [key, Math.min(8, Math.floor(Math.log2(n)) - 1)])
    .sort(([a], [b]) => (a < b ? -1 : 1));
  writeFileSync(new URL("tools/common.json", root), `{\n${levels.map(([k, n]) => `  ${JSON.stringify(k)}: ${n}`).join(",\n")}\n}\n`);
  console.log(counts.size, "different words;", levels.length, "dictionary words used at least 4 times");
}
