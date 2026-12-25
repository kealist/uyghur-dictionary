// How well the dictionary reads the hand-tagged words of a treebank file.
//   node tools/evaluate.mjs <file.conllu> [VERB|NOUN|ADJ|PRON|...] [--missed]
import { readFileSync } from "node:fs";
import { analyze } from "../js/src/index.js";

const [path, wordClass = "VERB", flag] = process.argv.slice(2);
const POS = { VERB: ["verb"], NOUN: ["noun", "name", "adjective"], ADJ: ["noun", "name", "adjective"] };
const fits = (r) => !POS[wordClass] || POS[wordClass].includes(r.pos);
const CASES = { Nom: null, Gen: "genitive", Acc: "accusative", Dat: "dative", Loc: "locative", Abl: "ablative" };
const caseTags = Object.values(CASES).filter(Boolean);

const cache = new Map();
const read = (word) => cache.get(word) ?? cache.set(word, analyze(word).filter(fits)).get(word);
const score = { tokens: [0, 0], lemma: [0, 0], case: [0, 0], possessive: [0, 0], plural: [0, 0] };
const add = (name, ok) => { score[name][0] += ok ? 1 : 0; score[name][1]++; };
const missed = new Map(), wrongCase = new Map();
const start = performance.now();
for (const line of readFileSync(path, "utf8").split("\n")) {
  const c = line.split("\t");
  if (c[3] !== wordClass) continue;
  const readings = read(c[1]);
  add("tokens", readings.length);
  if (!readings.length) { missed.set(c[1], (missed.get(c[1]) ?? 0) + 1); continue; }
  const weak = (s) => s.replace(/[اە]$/, "ى");
  if (c[2] !== "_") add("lemma", readings.some((r) => weak(r.stem) === weak(c[2]) || r.lemma === c[2]));
  if (wordClass !== "NOUN" || c[5] === "_") continue;
  // The simplest reading must have the case, possessor and number that people tagged.
  const tags = readings[0].tags;
  const gold = c[5].match(/Case=(\w+)/)?.[1];
  if (gold in CASES) {
    // The treebank calls forms in -دىكى and -نىڭكى nominative.
    const ending = tags.at(-1) === "attributive" ? null : tags.findLast((t) => caseTags.includes(t)) ?? null;
    const ok = ending === CASES[gold];
    add("case", ok);
    if (!ok) wrongCase.set(`${c[1]}(${gold})`, (wrongCase.get(`${c[1]}(${gold})`) ?? 0) + 1);
  }
  add("possessive", tags.some((t) => /^(my|our|your|his)/.test(t)) === c[5].includes("Person[psor]"));
  add("plural", tags.includes("plural") === /(^|\|)Number=Plur/.test(c[5]));
}
const pct = ([a, b]) => `${a}/${b} (${((100 * a) / b).toFixed(1)}%)`;
const report = { file: path.split("/").at(-1), wordClass, read: pct(score.tokens) };
for (const name of ["lemma", "case", "possessive", "plural"]) if (score[name][1]) report[name] = pct(score[name]);
report.msPerWord = ((performance.now() - start) / cache.size).toFixed(2);
console.log(report);
if (flag) {
  const top = (m) => [...m].sort((a, b) => b[1] - a[1]).slice(0, 70).map(([w, n]) => `${w}:${n}`).join("  ");
  console.log("missed:", top(missed), "\nwrong case:", top(wrongCase));
}
