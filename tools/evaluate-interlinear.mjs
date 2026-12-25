// Scores the dictionary against a hand-parsed Adverbum .interlinear text, whose
// words look like قولۇڭ{your hand|قول + ۇڭ|n. + poss. 2 sg.}.
//   node tools/evaluate-interlinear.mjs <file.interlinear>
import { readFileSync } from "node:fs";
import { analyze } from "../js/src/index.js";

const POS = { "n.": ["noun", "name", "adjective"], "adj.": ["adjective", "noun"], "v.": ["verb"] };
// What each label means in our tags. Several choices mean any of them will do.
const TAGS = {
  "poss. 1 sg.": ["my"], "poss. 2 sg.": ["your"], "poss. 3": ["his-her-its-their"],
  "gen.": ["genitive"], "dat.": ["dative"], "acc.": ["accusative"], "loc.": ["locative"], "abl.": ["ablative"],
  "pl.": ["plural"], "priv.": ["without"], "neg.": ["negative"], "past": ["past"], "vn.": ["verbal-noun"],
  "cond.": ["conditional"], "conv.": ["converb"], "imp.": ["imperative"], "pres.": ["present-future"],
  "aor.": ["future-possible", "present-future"], "aor. ptc.": ["future-possible", "present-future"],
  "perf. ptc.": ["participle", "past-perfect"], "1 sg.": ["1sg"], "2 sg.": ["2sg"], "3": ["3"],
};
const names = Object.keys(TAGS).sort((a, b) => b.length - a.length);

/** "v. + neg. aor. 3" → [["negative"], ["future-possible", ...], ["3"]], or null if a label is unknown. */
function wanted(label) {
  let rest = label.replaceAll("+", " ").replace(/\((until|pred\.)\)/g, " ").trim();
  const out = [];
  while (rest) {
    const name = names.find((n) => rest.startsWith(n));
    if (!name) return null;
    out.push(TAGS[name]);
    rest = rest.slice(name.length).trim();
  }
  return out;
}

const count = { words: 0, read: 0, stem: 0, grammar: 0 };
const skipped = [], wrong = [];
for (const [, raw, inside] of readFileSync(process.argv[2], "utf8").matchAll(/([^\s{}]+)\{([^}]*)\}/g)) {
  const [, morphs, label] = inside.split("|");
  if (!label) continue;
  const word = raw.replace(/[^\u0600-\u06ff]|[،؛؟]/g, "");
  const pos = Object.keys(POS).find((p) => label.startsWith(p));
  const tags = pos && wanted(label.slice(pos.length));
  if (!tags) { skipped.push(`${word} (${label})`); continue; }
  count.words++;
  const readings = analyze(word).filter((r) => POS[pos].includes(r.pos));
  if (!readings.length) { wrong.push(`${word} (${label}): not read`); continue; }
  count.read++;
  // The gloss may cite a stem in its weakened form, تېتى for تېتى- or تېتا-.
  const weak = (s) => s.replace(/[اە]$/, "ى");
  const stem = weak(morphs.split(" + ")[0].trim());
  const same = readings.filter((r) => weak(r.stem) === stem || weak(r.lemma) === stem);
  if (!same.length) { wrong.push(`${word} (${label}): stem ${stem}, got ${readings[0].stem}`); continue; }
  count.stem++;
  if (same.some((r) => tags.every((choices) => choices.some((t) => r.tags.includes(t))))) count.grammar++;
  else wrong.push(`${word} (${label}): got ${same[0].tags.join("+") || "bare"}`);
}
const pct = (n) => `${n}/${count.words} (${((100 * n) / count.words).toFixed(1)}%)`;
console.log({ read: pct(count.read), rightStem: pct(count.stem), rightGrammar: pct(count.grammar) });
console.log(`not scored: ${skipped.join(", ")}`);
console.log(wrong.join("\n"));
