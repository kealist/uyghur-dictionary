import { test } from "node:test";
import { readdirSync, readFileSync } from "node:fs";
import assert from "node:assert/strict";
import shared from "../../tests/cases.json" with { type: "json" };
import grammar from "../../data/grammar.json" with { type: "json" };
import common from "../../tests/common-words.json" with { type: "json" };
import { browse, analyze, analyzeText, conjugate, convert, decline, guess, inFull, lookup, search, suggest, suggestEnglish, correctEnglish, withMeanings } from "../src/index.js";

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

test("the commonest words of books are all read", () => {
  const lost = common.filter(([word, lemma]) => !analyze(word).some((r) => r.lemma === lemma));
  assert.deepEqual(lost, []);
});

test("extra meanings fill gaps and never replace built-in ones", () => {
  const dict = withMeanings({ ئۆگەيسىن: ["to feel like an outsider"], كەل: ["wrong"] });
  assert.deepEqual(dict.analyze("ئۆگەيسىندى")[0].meanings, ["to feel like an outsider"]);
  assert.deepEqual(dict.lookup("كەل"), lookup("كەل"));
  assert.deepEqual(lookup("ئۆگەيسىن")[0].meanings, []);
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

for (const [text, arabic] of shared.convert)
  test(`works out the script of ${text}`, () => assert.equal(convert(text, "arabic"), arabic));

for (const [script, text] of shared.scripts) {
  test(`converts to and from ${script}`, () => {
    const arabic = shared.scripts[0][1];
    assert.equal(convert(arabic, script), text);
    assert.equal(convert(text, "arabic", script), arabic);
    // Turkish-style spelling has to be named; the others show in the letters.
    if (script !== "turkish") assert.equal(convert(text, "arabic"), arabic);
  });
}

for (const [word, lemma, tags] of shared.spellings) {
  test(`reads ${word}`, () => {
    assert.ok(analyze(word).some((r) => r.lemma === lemma && r.tags.join(" ") === tags.join(" ")));
  });
}

for (const [word, tags, form] of shared.built) {
  test(`${word} + ${tags} gives ${form} first`, () =>
    assert.equal([...decline(word, tags), ...conjugate(word, tags)][0], form));
}
for (const [word, lemma] of shared.first) {
  test(`${word} is first read as ${lemma}`, () => assert.equal(analyze(word)[0].lemma, lemma));
}

for (const [word, lemma, before, tags] of shared.numbers) {
  test(`reads the number in ${word}`, () => {
    const [r] = analyze(word);
    assert.deepEqual([r.lemma, r.before, r.tags], [lemma, before, tags]);
  });
}

for (const [text, ipa] of shared.ipa) {
  test(`says ${text}`, () => assert.equal(convert(text, "ipa"), ipa));
}
test("IPA is only written", () => assert.throws(() => convert("kitɑp", "arabic", "ipa")));

for (const [text, words] of shared.texts) {
  test(`reads the text "${text}"`, () =>
    assert.deepEqual(analyzeText(text).map((w) => [w.text, w.start, w.readings[0]?.lemma ?? null]), words));
}

for (const [text, words] of shared.firstReadings)
  test(`reads the right words in "${text}"`, () =>
    assert.deepEqual(analyzeText(text).map((w) => `${w.readings[0]?.pos}|${w.readings[0]?.stem}`), words));

for (const [text, meanings] of shared.senses)
  test(`gives the right sense first in "${text}"`, () =>
    assert.deepEqual(analyzeText(text).map((w) => w.readings[0]?.meanings[0]), meanings));

for (const [word, lemma, tags] of shared.guess)
  test(`guesses "${lemma}" in "${word}"`, () => {
    const found = guess(word);
    assert.deepEqual([found?.lemma ?? "", found?.tags ?? []], [lemma, tags]);
  });

test("a long text is not guessed at", () => {
  for (const text of ["كىتاب ".repeat(500), "maq".repeat(80), "o".repeat(300)]) assert.equal(guess(text), null);
});

for (const [word, best] of shared.suggest)
  test(`suggests "${best}" for "${word}"`, () => assert.ok(best ? suggest(word).includes(best) : !suggest(word).length));

// In a sentence, a word shows the meaning that was asked for first.
for (const [english, lemma, meaning] of shared.gloss)
  test(`"${lemma}" in "${english}" is "${meaning}"`, () => assert.equal(search(english).find((e) => e.lemma === lemma)?.meanings[0], meaning));

for (const [typed, full] of shared.inFull) test(`writes "${typed}" in full`, () => assert.equal(inFull(typed), full));

for (const [typed, meant] of shared.correctEnglish)
  test(`puts the slips of "${typed}" right`, () => assert.equal(correctEnglish(typed), meant));

for (const [typed, best] of shared.suggestEnglish)
  test(`suggests "${best}" for the English "${typed}"`, () => assert.equal(suggestEnglish(typed)[0] ?? "", best));

for (const [pos, start, lemmas] of shared.browse)
  test(`browses ${pos || "all"} words from "${start}"`, () =>
    assert.deepEqual(browse({ pos: pos || undefined, start, count: 3 }).entries.map((e) => e.lemma), lemmas));

for (const [pos, start, common, lemmas] of shared.browseCommon)
  test(`browses ${pos || "all"} words from "${start}" at least as common as ${common}`, () =>
    assert.deepEqual(browse({ pos: pos || undefined, start, common }).entries.map((e) => e.lemma), lemmas));

test("browsing in pages gives every word once, in order", () => {
  const { total } = browse({ count: 0 }), all = browse({ count: total }).entries;
  assert.equal(all.length, total);
  assert.deepEqual([...browse({ count: 50 }).entries, ...browse({ from: 50, count: 50 }).entries], all.slice(0, 100));
  assert.ok(browse({ explained: true, count: total }).entries.every((e) => e.meanings.length));
});

test("names in an answer keep their capitals", () => {
  for (const [english, meaning] of [["to kashgar", "to Kashgar"], ["on monday", "on Monday"], ["to the city", "to the city"]]) assert.equal(search(english)[0].meanings[0], meaning);
  assert.equal(search("ali's book")[0].meanings[0], "Ali's");
});

for (const [english, lemmas] of shared.search) {
  test(`finds "${english}" by meaning`, () => assert.deepEqual(search(english).slice(0, Math.max(1, lemmas.length)).map((e) => e.lemma), lemmas));
}

test("the answers chosen by hand for common English words come first", () => {
  const { mine } = grammar.english;
  for (const [english, chosen] of Object.entries(grammar.english.first)) {
    // "Mine" is مېنىڭكى, a built word, before the chosen ones; "his" is also "his book".
    const isBuilt = english !== "his" && Object.hasOwn(mine.words, english);
    const best = isBuilt ? [`pronoun|${mine.words[english]}${mine.ending}`, ...chosen] : chosen;
    assert.deepEqual(search(english).slice(0, best.length).map((e) => `${e.pos}|${e.stem}`), best, english);
  }
});

test("lists a noun that can lose a vowel only once", () => {
  assert.equal(analyze("كۆڭۈلنى").length, 1);
});

test("convert keeps capitals and other text, and rejects unknown scripts", () => {
  assert.equal(convert("Қәшқәр 1,5 km", "latin"), "Qeshqer 1,5 km");
  assert.throws(() => convert("a", "greek"));
});

// JSON keeps only the last of two equal keys, so the first would be lost unseen.
test("no key is written twice in the hand-written lists", () => {
  const twice = [];
  for (const folder of ["../../tools/", "../../data/"]) {
    for (const file of readdirSync(new URL(folder, import.meta.url)).filter((name) => name.endsWith(".json"))) {
      const text = readFileSync(new URL(folder + file, import.meta.url), "utf8"), open = [];
      for (const [mark, key, colon] of text.matchAll(/"((?:[^"\\]|\\.)*)"(\s*:)?|[{}[\]]/g)) {
        if (mark === "{" || mark === "[") open.push(new Set());
        else if (mark === "}" || mark === "]") open.pop();
        else if (colon) {
          if (open.at(-1).has(key)) twice.push(`${file}: ${key}`);
          open.at(-1).add(key);
        }
      }
    }
  }
  assert.deepEqual(twice, []);
});

test("search handles multi-word numerals, prototype keys, and unknown nouns safely", () => {
  assert.equal(search("more than 21")[0].lemma, "يىگىرمە بىردىن ئارتۇق");
  assert.equal(search("over 25")[0].lemma, "يىگىرمە بەشتىن ئارتۇق");
  assert.equal(search("less than 21")[0].lemma, "يىگىرمە بىردىن ئاز");
  for (const query of [
    "have constructor ever eaten it",
    "constructor has been ill since monday",
    "which city are constructor from",
    "say constructor in uyghur",
    "constructor and i are students",
    "I know the zzzzz I saw",
  ]) {
    assert.ok(Array.isArray(search(query)), query);
  }
});

test("Reading.before is always a string", () => {
  assert.equal(analyze("يىگىرمە بىرىنچى")[0].before, "");
  assert.equal(analyze("كەلدى-يۇ")[0].before, "");
});

test("withMeanings fills noun gaps and ignores later caller mutation", () => {
  const added = ["Zamzam water"];
  const dict = withMeanings({ ئابىزەمزەم: added });
  added.push("mutated");
  assert.deepEqual(dict.lookup("ئابىزەمزەم")[0].meanings, ["Zamzam water"]);
});
