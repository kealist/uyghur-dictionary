import { test } from "node:test";
import assert from "node:assert/strict";
import shared from "../../tests/cases.json" with { type: "json" };
import { analyze, conjugate, decline, lookup, withMeanings } from "../src/index.js";

const all = [...shared.cases.map((c) => [conjugate, ...c]), ...[...shared.nouns, ...shared.others].map((c) => [decline, ...c])];
for (const [inflect, verb, form, tags] of all) {
  test(`${verb} + ${tags.join(" ")} = ${form}`, () => {
    assert.ok(inflect(verb, tags).includes(form), `got ${inflect(verb, tags)}`);
    const readings = analyze(form);
    assert.ok(
      readings.some((r) => r.lemma === verb && r.tags.join(" ") === tags.join(" ")),
      JSON.stringify(readings),
    );
  });
}

for (const word of [...shared.notVerbs, ...shared.notWords]) {
  test(`"${word}" is not accepted`, () => assert.deepEqual(analyze(word), []));
}

test("extra meanings fill gaps and never replace built-in ones", () => {
  const dict = withMeanings({ شورا: ["to absorb"], كەل: ["wrong"] });
  assert.deepEqual(dict.analyze("شورىدى")[0].meanings, ["to absorb"]);
  assert.deepEqual(dict.lookup("كەل"), lookup("كەل"));
  assert.deepEqual(lookup("شورا")[0].meanings, []);
});

test("lookup takes an infinitive or a stem", () => {
  assert.equal(lookup("كەل")[0].lemma, "كەلمەك");
  assert.ok(lookup("كەلمەك")[0].meanings.length > 0);
});

test("lookup finds the word an irregular form belongs to", () => {
  assert.deepEqual(lookup("ماڭا").map((e) => e.lemma), ["مەن"]);
  assert.equal(lookup("مەن").length, 1);
  assert.ok(lookup("ئىدى")[0].meanings.includes("was"));
});
