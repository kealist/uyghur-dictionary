// Writes tests/common-words.json: the commonest words of printed books that the
// dictionary reads, each with its first reading's dictionary form. The tests check that
// every one can still be read, so that no change loses everyday words unnoticed.
//   node tools/list-common-words.mjs <counts.json>
// A counts file holds [[word, count], ...]. Words that were listed but no longer read
// are printed; look at them before keeping the new list.
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { analyze } from "../js/src/index.js";

const SIZE = 5000;
const path = new URL("../tests/common-words.json", import.meta.url);
const before = existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : [];
const lost = before.filter(([word, lemma]) => !analyze(word).some((r) => r.lemma === lemma));
if (lost.length) console.log("no longer read as before:", lost.map((pair) => pair.join(" from ")).join(", "));

const counts = JSON.parse(readFileSync(process.argv[2], "utf8")).sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1));
const list = [];
for (const [word] of counts) {
  const first = analyze(word)[0];
  if (first?.meanings.length && !/ی/.test(word)) list.push([word, first.lemma]);
  if (list.length === SIZE) break;
}
writeFileSync(path, `[\n${list.map((pair) => JSON.stringify(pair)).join(",\n")}\n]\n`);
console.log({ words: list.length });
