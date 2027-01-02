// "He didn't eat" has to be in the third person and negative, whatever the verb is: every
// subject with every verb and tense below, read back from the Uyghur that search gives.
import { test } from "node:test";
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import { analyzeText, conjugate, search } from "../src/index.js";

const verbs = `go went gone,eat ate eaten,drink drank drunk,see saw seen,know knew known,write wrote written,read read read,
buy bought bought,sell sold sold,give gave given,take took taken,find found found,lose lost lost,sleep slept slept,wake woke woken,
sit sat sat,stand stood stood,run ran run,swim swam swum,sing sang sung,dance danced danced,cook cooked cooked,wash washed washed,
open opened opened,close closed closed,work worked worked,play played played,study studied studied,learn learned learned,
teach taught taught,ask asked asked,answer answered answered,help helped helped,wait waited waited,walk walked walked,
drive drove driven,fly flew flown,arrive arrived arrived,leave left left,return returned returned,stay stayed stayed,
die died died,laugh laughed laughed,cry cried cried,believe believed believed,forget forgot forgotten,
remember remembered remembered,hate hated hated,try tried tried,start started started,finish finished finished,
stop stopped stopped,break broke broken,fix fixed fixed,build built built,throw threw thrown,catch caught caught,
bring brought brought,send sent sent,receive received received,pay paid paid,spend spent spent,win won won,fight fought fought,
listen listened listened,hear heard heard,rest rested rested,paint painted painted,draw drew drawn,climb climbed climbed,
jump jumped jumped,fall fell fallen,hide hid hidden,steal stole stolen,complain complained complained,refuse refused refused,
accept accepted accepted,decide decided decided,change changed changed,choose chose chosen,count counted counted,
translate translated translated,explain explained explained,show showed shown,touch touched touched,push pushed pushed,
pull pulled pulled,carry carried carried,wear wore worn,knock knocked knocked,shout shouted shouted,cough coughed coughed`
  .split(/,\s*/).map((verb) => verb.split(" "));
const subjects = { i: ["1sg", "am", "do"], you: ["2sg-polite", "are", "do"], he: ["3", "is", "does"], we: ["1pl", "are", "do"], they: ["3", "are", "do"] };
const withS = (verb) => (/(s|sh|ch|x|o)$/.test(verb) ? `${verb}es` : /[^aeiou]y$/.test(verb) ? `${verb.slice(0, -1)}ies` : `${verb}s`);
const withIng = (verb) => (verb === "die" ? "dying" : /[^e]e$/.test(verb) ? `${verb.slice(0, -1)}ing`
  : /^(sit|run|swim|stop|win)$/.test(verb) ? `${verb}${verb.at(-1)}ing` : `${verb}ing`);
const ways = {
  past: (who, [, past]) => `${who} ${past}`,
  present: (who, [verb]) => `${who} ${who === "he" ? withS(verb) : verb}`,
  future: (who, [verb]) => `${who} will ${verb}`,
  "right now": (who, [verb]) => `${who} ${subjects[who][1]} ${withIng(verb)}`,
  can: (who, [verb]) => `${who} can ${verb}`,
  "not past": (who, [verb]) => `${who} didn't ${verb}`,
  "not present": (who, [verb]) => `${who} ${subjects[who][2]} not ${verb}`,
  "not future": (who, [verb]) => `${who} won't ${verb}`,
  "not can": (who, [verb]) => `${who} can't ${verb}`,
  "asked past": (who, [verb]) => `did ${who} ${verb}`,
  "asked present": (who, [verb]) => `${subjects[who][2]} ${who} ${verb}`,
};
// What is said in a phrase of its own ("I see" is ھىم), or begins one ("I help").
const phrases = new Set(["i see", "you see", "i know", "you know", "do you know", "you wait", "i help"]);

for (const [way, say] of Object.entries(ways))
  test(`person and "not" are right in the ${way}`, () => {
    for (const verb of verbs)
      for (const who of Object.keys(subjects)) {
        const english = say(who, verb);
        if (phrases.has(english)) continue;
        const [answer] = search(english), readings = analyzeText(answer?.lemma ?? "").at(-1)?.readings ?? [];
        const fits = readings.some(({ tags }) => tags.includes(subjects[who][0]) && tags.includes("negative") === way.startsWith("not ")
          && (!way.startsWith("asked") || tags.some((tag) => tag.includes("question"))));
        assert.ok(fits, `${english}: ${answer?.lemma}`);
      }
  });

test("after \"is a\" stands what somebody is, not what was done", () => {
  for (const adjective of "cold happy sad tired hungry thirsty angry kind quick full closed broken free ready late rude proud careful patient useful tight bitter good big old".split(" "))
    for (const english of [`this is a ${adjective} man`, `he is a ${adjective} man`, `it is a ${adjective} house`, `a ${adjective} man`])
      assert.ok(search(english).length && !search(english).some((entry) => entry.pos === "verb"), english);
});

test("what somebody will, can and must be has its verb in the right person", () => {
  const ways = { "i will be": "1sg", "you will be": "2sg-polite", "he will be": "3", "we will be": "1pl", "i won't be": "1sg", "he won't be": "3", "i can be": "1sg" };
  for (const adjective of "big small young good bad hot clean beautiful strong rich poor happy busy quiet slow empty dry wet calm honest famous useful dangerous".split(" "))
    for (const [start, person] of Object.entries(ways)) {
      const answers = search(`${start} ${adjective}`), tags = analyzeText(answers.at(-1)?.lemma ?? "").at(-1)?.readings.flatMap((reading) => reading.tags) ?? [];
      assert.ok(tags.includes(person), `${start} ${adjective}: ${answers.map((entry) => entry.lemma).join(" ")}`);
    }
});

test("what somebody is and has is theirs: I am a cook, she had two watches", () => {
  const tagsOf = (english) => search(english).flatMap((entry) => analyzeText(entry.lemma)).flatMap((word) => word.readings.flatMap((reading) => reading.tags));
  for (const job of "teacher student doctor driver cook writer engineer soldier policeman journalist guest friend foreigner vegetarian Christian fool".split(" "))
    for (const [start, person] of Object.entries({ "are you a": "2sg-polite", "I was a": "1sg", "I am not a": "1sg", "I will be a": "1sg" }))
      assert.ok(tagsOf(`${start} ${job}`).includes(person), `${start} ${job}`);
  for (const thing of "book car house dog phone key ticket brother daughter friend question problem job meeting shirt watch ring".split(" "))
    for (const [start, owner] of Object.entries({ "I have": "my", "he has": "his-her-its-their", "we have": "our", "do you have": "your-polite", "I don't have": "my" }))
      for (const many of [`a ${thing}`, `two ${thing === "watch" ? "watches" : `${thing}s`}`])
        assert.ok(tagsOf(`${start} ${many}`).includes(owner), `${start} ${many}`);
});

test("me, you, him, us and them are never left out", () => {
  const whom = { me: /^(مې|ما|مەن)/, you: /^(سى|سې)/, him: /^ئۇ/, us: /^بىز/, them: /^ئۇلار/ };
  for (const did of "saw,helped,told,asked,called,met,loved,knew,forgot,believed,thanked,visited,followed,found,taught,answered,left,waited for,looked at,listened to,talked to,talked about,thought about,laughed at,shouted at,argued with,went with,wrote to,worried about,cared for,took care of,looked for,sat beside,bought it for,gave it to".split(","))
    for (const [who, written] of Object.entries(whom)) {
      const words = search(`he ${did} ${who}`).flatMap((entry) => entry.lemma.split(" "));
      assert.ok(words.some((word) => written.test(word)), `he ${did} ${who}: ${words.join(" ")}`);
    }
});

test("a contraction, a curly apostrophe and capitals change no answer", () => {
  const same = (one, other) => assert.deepEqual(search(one).map((entry) => entry.lemma), search(other).map((entry) => entry.lemma), `${one} / ${other}`);
  for (const rest of ["hungry", "a teacher", "in a hurry", "at home", "almost ready", "sorry", "going home", "afraid of dogs", "not ill", "very tired"]) {
    same(`I'm ${rest}`, `I am ${rest}`);
    same(`he's ${rest}`, `he is ${rest}`);
    same(`they’re ${rest}`, `they are ${rest}`);
  }
  for (const rest of ["tell anyone", "worry about me", "leave me", "open the door", "forget"]) same(`don’t ${rest}`, `don't ${rest}`);
  for (const english of ["Where is the station", "I am very tired", "My brother bought a car", "I saw Kevin yesterday"]) same(english.toUpperCase(), english);
});

test("what is said of him is said of her in the same words", () => {
  const shared = JSON.parse(readFileSync(new URL("../../tests/cases.json", import.meta.url), "utf8"));
  let compared = 0;
  for (const [english] of shared.search) {
    // "It is his" would be "it is hers".
    if (/\b(she|her|hers|herself)\b|\bhis$/i.test(english) || !/\b(he|him|his|himself)\b/i.test(english)) continue;
    const other = english.replace(/\bhe\b/g, "she").replace(/\bHe\b/g, "She").replace(/\bhi[ms]\b/g, "her").replace(/\bHis\b/g, "Her").replace(/\bhimself\b/g, "herself");
    assert.deepEqual(search(other).map((entry) => entry.lemma), search(english).map((entry) => entry.lemma), other);
    compared++;
  }
  assert.ok(compared > 300);
});

test("what is not mine is no mine for coal", () => {
  const whose = { mine: "مېنىڭكى", yours: "سىزنىڭكى", his: "ئۇنىڭكى", hers: "ئۇنىڭكى", ours: "بىزنىڭكى", theirs: "ئۇلارنىڭكى" };
  for (const thing of ["this", "the book", "this house", "my brother's car", "it"])
    for (const [english, uyghur] of Object.entries(whose)) {
      assert.equal(search(`${thing} is ${english}`).at(-1).lemma, uyghur, `${thing} is ${english}`);
      assert.equal(search(`${thing} is not ${english}`).at(-1).lemma, `${uyghur} ئەمەس`, `${thing} is not ${english}`);
    }
});

test("an idiom is the same idiom in every tense", () => {
  const verb = (sentence) => search(sentence).map((part) => part.lemma).join(" ");
  const idioms = [["walk into the room", "walks into the room", "كىر"], ["keep his word", "keeps his word", "تۇر"], ["miss the bus", "misses the bus", "قال|قېلى"], ["run away", "runs away", "قاچ|قېچ"], ["have a shower", "has a shower", "يۇيۇن"]];
  for (const [now, does, stem] of idioms)
    for (const sentence of [`he will ${now}`, `he won't ${now}`, `will he ${now}?`, `he can ${now}`, `he can't ${now}`, `he must ${now}`, `he wants to ${now}`, `he ${does}`, `he doesn't ${now}`, `don't ${now}`])
      assert.match(verb(sentence), new RegExp(stem), sentence);
});

test("what he does, my brother does in the same words", () => {
  const said = (sentence) => search(sentence).map((part) => part.lemma).filter((lemma) => lemma !== "ئاكام");
  for (const does of ["failed the exam", "will fail the exam", "got a good mark", "missed the bus", "will miss the bus", "went up the stairs", "goes up the stairs", "made me eat bread", "is late for school", "hit the nail", "knows me very well", "took it two days ago", "is never late", "has been here for an hour"])
    assert.deepEqual(said(`my brother ${does}`), said(`he ${does}`), does);
});

test("you know is not only said for emphasis", () => {
  for (const what of ["me", "him", "my brother", "the teacher", "everything", "it", "I am here", "where he is", "Uyghur", "how to swim"]) {
    const [first] = search(`you know ${what}`);
    assert.ok(["بىلىسىز", "تونۇيسىز"].includes(first.lemma), `you know ${what}: ${first.lemma}`);
  }
});

test("it was him, and it was not, always have an answer", () => {
  for (const who of ["me", "you", "him", "her", "us", "them"]) {
    for (const is of ["it is", "it was", "it is not", "it was not", "it isn't", "it wasn't"]) {
      const found = search(`${is} ${who}`);
      assert.equal(found[0]?.pos, "pronoun", `${is} ${who}`);
      assert.equal(found.some((e) => e.lemma.startsWith("ئەمەس")), /n[o']t/.test(is), `${is} ${who}`);
    }
  }
});

test("what someone is doing to somebody is a verb, in questions too", () => {
  for (const doing of ["following", "leading", "mocking", "robbing", "insulting", "opposing", "covering"]) {
    for (const whom of ["me", "him", "us", "the man"]) {
      for (const asked of ["are you", "is he", "why are you"]) {
        const found = search(`${asked} ${doing} ${whom}`);
        assert.ok(found.some((e) => e.pos === "verb" && e.lemma.includes("ۋات")), `${asked} ${doing} ${whom}`);
      }
    }
  }
});

test("verbs that make someone do something have every form, though no dictionary lists them", () => {
  assert.deepEqual(conjugate("يالۋۇرت", ["past", "3"]), ["يالۋۇرتتى"]);
  assert.deepEqual(conjugate("يالۋۇرت", ["negative", "present-future", "3"]), ["يالۋۇرتمايدۇ"]);
  assert.deepEqual(conjugate("كىتاب", ["past", "3"]), []);
  for (const verb of ["beg", "suffer", "run", "live", "shout", "smile", "climb", "cough", "ask", "return"]) {
    const found = search(`he made me ${verb}`);
    assert.ok(/[دت]ى$/.test(found[0].lemma), verb);
    assert.ok(found.some((e) => e.meanings[0] === "me"), verb);
  }
});

test("words that are things and say what something is like take the ending of a thing", () => {
  for (const [thing, lemma] of [["past", "ئۆتمۈش"], ["back", "دۈمبە"]]) {
    for (const [asked, ending] of [["i saw his X", /نى$/], ["it is in his X", /د[ەا]$/], ["my X is good", /م$/]]) {
      const question = asked.replace("X", thing);
      assert.ok(search(question).some((e) => e.lemma.startsWith(lemma.slice(0, 4)) && ending.test(e.lemma)), question);
    }
  }
});

test("how a sentence is typed does not change its answer", () => {
  const shared = JSON.parse(readFileSync(new URL("../../tests/cases.json", import.meta.url), "utf8"));
  const show = (english) => search(english).map((entry) => entry.lemma);
  for (const [english] of shared.search.filter(([english], i) => i % 3 === 0 && /^[a-z][a-z' ]+ [a-z]+[.?!]?$/i.test(english))) {
    const plain = show(english);
    for (const typed of [`"${english}"`, `“${english}”`, `  ${english.replaceAll(" ", "  ")} `, english.replaceAll("'", "’")]) assert.deepEqual(show(typed), plain, typed);
    if (/^please /i.test(english)) assert.deepEqual(show(english.replace(/^please /i, "Please, ")), plain, english);
    if (english.split(" ").length > 2 && !/^and /i.test(english)) assert.deepEqual(show(`And ${english}`), plain, `And ${english}`);
    assert.equal(show(`${english.replace(/[.?!]$/, "")}, right?`).at(-1), english.includes(" ") ? "شۇنداقمۇ" : show(`${english}, right?`).at(-1), english);
  }
});

test("nobody and never deny what is known, and not the question inside it", () => {
  const meanings = (english) => search(english).map((entry) => entry.meanings.join()).join(" | ");
  for (const who of ["nobody", "no one"])
    for (const question of ["where he lives", "why she left", "how he did it", "what he said", "when he will come", "where the man went"])
      for (const verb of ["knows", "knew", "asked"]) {
        const found = search(`${who} ${verb} ${question}`), denied = found.filter((entry) => /م[اەى]/.test(entry.lemma) && entry.meanings[0].includes("negative"));
        assert.equal(denied.length, 1, `${who} ${verb} ${question}: ${meanings(`${who} ${verb} ${question}`)}`);
      }
  for (const verb of ["go", "sleep", "forget", "drink", "come", "stop", "run", "write", "buy"])
    assert.ok(search(`it is important not to ${verb}`).some((entry) => /م[اە]سلى[قك]$/.test(entry.lemma)), verb);
});
