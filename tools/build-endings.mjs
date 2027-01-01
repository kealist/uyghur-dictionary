// Writes demo/lib/endings.g.dart: for each ending, words that carry it, so the demo
// can explain an ending typed on its own. Run it after changing the grammar.
import { writeFileSync } from "node:fs";
import { analyze, conjugate, decline } from "../js/src/index.js";

const verbs = { ياز: "يازماق", كۆر: "كۆرمەك", ئوقۇ: "ئوقۇماق", ئىشلە: "ئىشلىمەك" };
const nouns = { كىتاب: "كىتاب", سۆز: "سۆز", بالا: "بالا", كېچە: "كېچە", قول: "قول", گۈل: "گۈل", مەكتەپ: "مەكتەپ" };

const persons = ["1sg", "2sg", "2sg-polite", "2sg-honorific", "3", "1pl", "2pl"];
const tenses = [["past"], ["present-future"], ["past-perfect"], ["pluperfect"], ["past-habitual"], ["conditional"],
  ["imperative"], ["progressive", "present-future"], ["future-possible"]];
const owners = ["my", "your", "your-polite", "his-her-its-their", "our", "your-plural"];
const cases = ["genitive", "accusative", "dative", "locative", "ablative", "up-to", "as-much-as", "like"];
const others = [["infinitive"], ["verbal-noun"], ["agent-noun"], ["participle", "past"], ["participle", "present-future"],
  ["converb", "and-then"], ["converb", "while"], ["converb", "until"], ["converb", "since"], ["converb", "in-order-to"],
  ["negative", "converb", "and-then"], ["passive"], ["causative"], ["reciprocal"], ["ability"],
  ["intention"], ["desire", "my"], ["be-doing", "3"]];
const nounTags = [["plural"], ["having-or-being"], ["without"], ["only"], ["also-or-question"], ["locative", "attributive"],
  ...persons.map((p) => ["is", p]), ...owners.map((o) => [o]), ...owners.map((o) => ["plural", o]), ...cases.map((c) => [c]),
  ...cases.map((c) => ["plural", c]), ...owners.flatMap((o) => cases.map((c) => [o, c]))];
const verbTags = [...others, ...tenses.flatMap((t) => persons.map((p) => [...t, p]))];
verbTags.push(...verbTags.map((t) => ["negative", ...t]));

const found = new Map();
for (const [words, tagLists, make] of [[verbs, verbTags, conjugate], [nouns, nounTags, decline]]) {
  for (const [stem, lemma] of Object.entries(words)) {
    for (const tags of tagLists) {
      for (const form of make(lemma, tags)) {
        if (!form.startsWith(stem) || form === stem) continue;
        const ending = form.slice(stem.length), list = found.get(ending) ?? [];
        found.set(ending, list);
        const same = list.some((other) => other.make === make && `${other.tags}` === `${tags}`);
        if (!same) list.push({ make, tags, form });
      }
    }
  }
}
const lines = [...found].sort(([a], [b]) => (a < b ? -1 : 1))
  .map(([ending, list]) => `  '${ending}': [${[...new Set(list.map((w) => w.form))].map((f) => `'${f}'`).join(", ")}],`);
for (const [, list] of found) for (const { form } of list) if (!analyze(form).length) throw new Error(`cannot read ${form}`);
writeFileSync(new URL("../demo/lib/endings.g.dart", import.meta.url),
  `// Made by tools/build-endings.mjs. Do not edit.\n\n/// Words that carry each ending.\nconst endingExamples = {\n${lines.join("\n")}\n};\n`);
console.log(`${found.size} endings`);
