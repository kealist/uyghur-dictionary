// Prints one line per input line, for tools/parity.sh.
import { readFileSync, writeFileSync } from "node:fs";
import { analyze, conjugate } from "../js/src/index.js";

const [input, output] = process.argv.slice(2);
let out = "";
for (const line of readFileSync(input, "utf8").split("\n").slice(0, -1)) {
  const [word, ...tags] = line.split("\t");
  if (tags.length) {
    out += `${line} = ${conjugate(word, tags).join(" ")}\n`;
    continue;
  }
  const readings = analyze(word).map((r) =>
    [r.lemma, r.latin, r.stem, r.meanings.join(";"), r.approximateMeanings.join(";"),
      r.turkish ?? "", r.tags.join("+"), r.steps.join(">")].join("|"));
  out += `${word} = ${readings.join(" # ")}\n`;
}
writeFileSync(output, out);
