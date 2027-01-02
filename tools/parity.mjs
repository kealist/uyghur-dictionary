// Prints one line per input line, for tools/parity.sh.
import { readFileSync, writeFileSync } from "node:fs";
import { withMeanings } from "../js/src/index.js";

const [input, output, extra] = process.argv.slice(2);
const { analyze, analyzeText, browse, guess, suggest, suggestEnglish, correctEnglish, conjugate, convert, decline, search } = withMeanings(extra ? JSON.parse(readFileSync(extra, "utf8")) : {});
let out = "";
const raw = readFileSync(input, "utf8").replace(/\r\n/g, "\n").replace(/\n$/, "");
for (const line of raw ? raw.split("\n") : []) {
  const [word, ...tags] = line.split("\t");
  if (word.startsWith("@")) {
    out += `${line} = ${convert(tags[0], word.slice(1))}\n`;
    continue;
  }
  if (line.startsWith("=")) {
    out += `${line} = ${analyzeText(line.slice(1)).map((w) => `${w.start}|${w.text}|${w.readings.map((r) => r.lemma).join(";")}`).join(" # ")}\n`;
    continue;
  }
  if (line.startsWith("~")) {
    out += `${line} = ${suggest(line.slice(1)).join(" ")}\n`;
    continue;
  }
  if (line.startsWith("!")) {
    out += `${line} = ${suggestEnglish(line.slice(1)).join(" ")} ${correctEnglish(line.slice(1))}\n`;
    continue;
  }
  if (line.startsWith("^")) {
    const r = guess(line.slice(1));
    out += `${line} = ${r ? `${r.lemma}|${r.uncertain}|${r.tags.join("+")}|${r.steps.join(">")}|${r.stepTags.map((t) => t.join("+")).join(">")}` : ""}\n`;
    continue;
  }
  if (word.startsWith("%")) {
    const [start, from, common = 0] = tags, page = browse({ pos: word.slice(1).replace("+", "") || undefined, start, explained: word.includes("+"), common: Number(common), from: Number(from), count: 200 });
    out += `${line} = ${page.total} ${page.entries.map((e) => `${e.pos}|${e.lemma}`).join(" # ")}\n`;
    continue;
  }
  if (line.startsWith("?")) {
    out += `${line} = ${search(line.slice(1)).map((e) => `${e.pos}|${e.lemma}|${e.stem}|${e.meanings.join(";")}`).join(" # ")}\n`;
    continue;
  }
  if (tags.length) {
    out += `${line} = ${[...conjugate(word, tags), ...decline(word, tags)].join(" ")}\n`;
    continue;
  }
  const readings = analyze(word).map((r) =>
    [r.pos, r.uncertain, r.lemma, r.latin, r.ipa, r.stem, r.meanings.join(";"), r.tags.join("+"), r.steps.join(">"), r.stepTags.map((t) => t.join("+")).join(">"), r.before].join("|"));
  out += `${word} = ${readings.join(" # ")}\n`;
}
writeFileSync(output, out);
