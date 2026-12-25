import { test } from "node:test";
import assert from "node:assert/strict";
import shared from "../../tests/cases.json" with { type: "json" };
import { analyze, conjugate, lookup, withMeanings } from "../src/index.js";

for (const [verb, form, tags] of shared.cases) {
  test(`${verb} + ${tags.join(" ")} = ${form}`, () => {
    assert.ok(conjugate(verb, tags).includes(form), `got ${conjugate(verb, tags)}`);
    const readings = analyze(form);
    assert.ok(
      readings.some((r) => r.lemma === verb && r.tags.join(" ") === tags.join(" ")),
      JSON.stringify(readings),
    );
  });
}

for (const word of shared.notVerbs) {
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
