// Share of hand-tagged verbs in a treebank file that get at least one reading.
//   node tools/evaluate.mjs <file.conllu> [--missed]
import { readFileSync } from "node:fs";
import { analyze } from "../js/src/index.js";

const [path, flag] = process.argv.slice(2);
const counts = new Map();
const lemmas = new Map();
for (const line of readFileSync(path, "utf8").split("\n")) {
  const c = line.split("\t");
  if (c[3] !== "VERB") continue;
  counts.set(c[1], (counts.get(c[1]) ?? 0) + 1);
  if (c[2] !== "_") lemmas.set(c[1], c[2]);
}
let tokens = 0, hit = 0, typeHit = 0, lemmaTotal = 0, lemmaHit = 0;
const missed = [];
const start = performance.now();
for (const [word, n] of counts) {
  const readings = analyze(word);
  tokens += n;
  if (readings.length) { hit += n; typeHit++; } else missed.push([n, word]);
  const gold = lemmas.get(word);
  if (gold) {
    lemmaTotal++;
    const weak = (s) => s.replace(/[اە]$/, "ى");
    if (readings.some((r) => weak(r.stem) === weak(gold))) lemmaHit++;
  }
}
const pct = (a, b) => `${a}/${b} (${((100 * a) / b).toFixed(1)}%)`;
console.log({
  tokens: pct(hit, tokens), distinctWords: pct(typeHit, counts.size),
  agreesWithTreebankLemma: pct(lemmaHit, lemmaTotal),
  msPerWord: ((performance.now() - start) / counts.size).toFixed(2),
});
if (flag) console.log(missed.sort((a, b) => b[0] - a[0]).slice(0, 90).map(([n, w]) => `${w}:${n}`).join("  "));
