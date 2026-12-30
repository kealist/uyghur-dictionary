// Builds data/function-words.json: pronouns, numbers, conjunctions, adverbs and
// other small words. The closed classes are written out here by hand; adverbs,
// interjections and postpositions are added from Wiktionary and
// from tools/word-classes.json.
//   node tools/build-function-words.mjs <kaikki Uyghur .jsonl>
// Then run tools/sync-data.mjs.
import { readFileSync, writeFileSync } from "node:fs";
import { decode, encode, handMeanings, lines, root, verbForms, withCommon } from "./sources.mjs";

const [wiktPath] = process.argv.slice(2);
const words = [];
const harmonyOf = (code) => {
  const deciding = [...code].reverse().find((ch) => "aoueöü".includes(ch));
  if (deciding) return "aou".includes(deciding) ? "back" : "front";
  return /[qğ]/.test(code) ? "back" : "front";
};
const add = (pos, stem, meanings, more = {}) =>
  words.push({ stem, pos, harmony: harmonyOf(encode(stem.split(" ").at(-1))), ...more, ...(meanings.length ? { meanings } : {}) });

/** "word=meaning/meaning, word=..." */
const table = (pos, text, more) => {
  for (const item of text.split(/,(?![^(]*\))/)) {
    const [stem, meanings] = item.trim().split("=");
    add(pos, stem, meanings.split("/"), more);
  }
};

// Personal pronouns. I and you (singular) have forms of their own.
const irregular = (lemma, meaning, forms) => {
  add("pronoun", lemma, [meaning], { start: "pronoun-irregular" });
  for (const [stem, tag] of forms) add("pronoun", stem, [meaning], { lemma, tags: [tag], start: "clitic" });
  add("pronoun", `${forms[0][0]}كى`, [meaning], { lemma, tags: ["genitive", "attributive"], start: "nominal", harmony: "front" });
};
irregular("مەن", "I", [["مېنىڭ", "genitive"], ["مېنى", "accusative"], ["ماڭا", "dative"]]);
irregular("سەن", "you (singular, informal)", [["سېنىڭ", "genitive"], ["سېنى", "accusative"], ["ساڭا", "dative"]]);
table("pronoun", "بىز=we, سىز=you (singular, polite), سىلەر=you (plural), سىزلەر=you (plural, polite), سەنلەر=you (plural, informal), ئۇلار=they", { start: "case" });
table("pronoun", "ئۇ=he/she/it/that, بۇ=this, شۇ=that, مۇشۇ=this, ئاشۇ=that, ئەشۇ=that, ماۋۇ=this one, ئاۋۇ=that one, مۇنۇ=this one, ئۇشبۇ=this", { start: "demonstrative" });
table("pronoun", "ئۆز=self/own, كىم=who, نېمە=what, نىمە=what, قايسى=which, ھەممە=all/every/everybody, ھېچكىم=nobody/no one, ھېچنېمە=nothing, ھېچقايسى=none, ھەركىم=everyone/anybody, ھەربىر=each, ھەرقايسى=each/every, بىراۋ=someone, قايسىسى=which one, بىرى=someone/one of them, بىرسى=someone/one of them, قەيەر=where, بارچە=all, باشقا=other, پالانى=so-and-so");
add("pronoun", "نە", ["where", "what"], { fixed: true });
// Spoken and older spellings that are common in books.
add("pronoun", "ئۆزەم", ["myself"], { lemma: "ئۆز", tags: ["spoken", "my"], start: "case" });
add("pronoun", "ئۆزەڭ", ["yourself"], { lemma: "ئۆز", tags: ["spoken", "your"], start: "case" });
add("pronoun", "ھەممىڭ", ["all"], { lemma: "ھەممە", tags: ["your"], start: "clitic" });
add("pronoun", "ھەممىڭلار", ["all of you"], { lemma: "ھەممە", tags: ["your-plural"], start: "case" });
add("pronoun", "ئاڭا", ["to him/her/it"], { lemma: "ئۇ", tags: ["old-form", "dative"], start: "clitic" });
// He, she, it and that in older texts and poems.
add("pronoun", "ئول", ["he", "she", "it", "that"], { lemma: "ئۇ", tags: ["old-form"], start: "clitic" });
add("pronoun", "ئولار", ["they"], { lemma: "ئۇلار", tags: ["old-form"], start: "case" });
for (const [stem, tag] of [["ئانىڭ", "genitive"], ["ئانى", "accusative"], ["ئانىڭدىن", "ablative"], ["ئانىڭدا", "locative"], ["ئانىڭغا", "dative"]])
  add("pronoun", stem, ["he", "she", "it", "that"], { lemma: "ئۇ", tags: ["old-form", tag], start: "clitic" });
add("pronoun", "ئوز", ["self", "own"], { lemma: "ئۆز", tags: ["old-spelling"] });
add("postposition", "بىلە", ["with", "and", "by"], { lemma: "بىلەن", tags: ["old-form"], fixed: true });
add("postposition", "ئىلە", ["with", "and", "by"], { lemma: "بىلەن", tags: ["old-form"], fixed: true });
add("postposition", "كىيىن", ["after"], { lemma: "كېيىن", tags: ["old-spelling"] });
// "Without looking at" has become a word of its own.
add("postposition", "قارىماستىن", ["despite", "regardless of"]);
add("postposition", "سەۋەبلىك", ["because of, owing to"]);
// Misprints that are common in scanned books.
add("adjective", "نۇرغان", ["numerous", "many"], { lemma: "نۇرغۇن", tags: ["old-spelling"], fixed: true });
add("adverb", "ناھايىنى", ["very"], { lemma: "ناھايىتى", tags: ["old-spelling"], fixed: true });
add("pronoun", "ئۇنىك", ["he", "she", "it", "that"], { lemma: "ئۇ", tags: ["old-spelling", "genitive"], start: "clitic" });
add("copula", "ئىگەن", ["is apparently", "turns out to be"], { lemma: "ئىكەن", tags: ["old-spelling"], start: "copula" });
add("adverb", "ئوڭچە", ["alone, in private"], { fixed: true });
// "The three of them" has the ending twice; بىرىسى is from بىرى "someone".
for (const [stem, meaning] of [["ئۈچ", "three"], ["تۆت", "four"], ["بەش", "five"]]) add("numeral", `${stem}ىسى`, [meaning], { lemma: stem, tags: ["his-her-its-their"], start: "case" });
// Written apart in some books.
for (const [pos, apart, ...meanings] of [["adverb", "بىر دەم", "a moment, a while"], ["determiner", "بىر قانچە", "several"], ["determiner", "بىر نەچچە", "several"], ["pronoun", "ھېچ نەرسە", "nothing"], ["determiner", "ھەر قانداق", "any, every kind of"], ["determiner", "ھەر قايسى", "each, every"]]) add(pos, apart, meanings, { lemma: apart.replace(" ", ""), tags: ["old-spelling"] });
for (const spoken of ["ئىككىلەن", "ئىككەيلەن"]) add("adverb", spoken, ["both of them"], { lemma: "ئىككىيلەن", tags: ["old-spelling"] });
for (const [word, ...meanings] of [["ھەدېسىلا", "at every turn, always"], ["ھەدېمەيلا", "in no time, before you know it"], ["بېشىچىلاپ", "headfirst; headlong"], ["باشچىلاپ", "headfirst; headlong"], ["تۇلۇمچىلاپ", "whole, like a bag (of skinning an animal)"]]) add("adverb", word, meanings, { fixed: true });
add("adverb", "يېنىچە", ["on one's side, sideways"], { fixed: true });
add("adverb", "ئۆلگۈدەك", ["terribly, to death"], { fixed: true });
add("adverb", "قانداقچە", ["how on earth, how come"], { fixed: true });
add("adverb", "پۇقراچە", ["in plain clothes, like an ordinary person"], { fixed: true });
add("adverb", "نېمىشقىدۇر", ["for some reason"], { fixed: true });
add("adverb", "نېمىگىدۇر", ["for some reason"], { fixed: true });
add("pronoun", "كىمدۇر", ["someone"], { fixed: true });
add("pronoun", "نېمىدۇر", ["something"], { fixed: true });
add("interjection", "سىزچۇ", ["what about you? how about you? and you?"], { fixed: true });
add("interjection", "ياشىسۇن", ["long live!"], { fixed: true });
add("interjection", "يارايدۇ", ["well done","all right"], { fixed: true });
add("interjection", "ئوھۇي", ["oh, wow"], { fixed: true });
add("interjection", "ئاپپاي", ["oh my, goodness"], { fixed: true });
add("interjection", "ئايلىناي", ["my dear (said with affection)"], { fixed: true });
add("adverb", "خويمۇ", ["really, very much"], { fixed: true });
add("adverb", "ھالا", ["now (literary)"], { fixed: true });
add("adverb", "ئاستىن", ["below, underneath"], { fixed: true });
add("pronoun", "ئۇز", ["self", "own"], { lemma: "ئۆز", tags: ["old-spelling"] });
add("adverb", "ھىلى", ["just now","still"], { lemma: "ھېلى", tags: ["old-spelling"] });
add("noun", "ئويدە", ["house, room", "home"], { lemma: "ئۆي", tags: ["old-spelling", "locative"], start: "clitic" });
add("noun", "ھىل", ["kind"], { lemma: "خىل", tags: ["old-spelling"], fixed: true });
add("pronoun", "ئونىڭ", ["he", "she", "it", "that"], { lemma: "ئۇ", tags: ["old-spelling", "genitive"], start: "clitic" });
add("noun", "بىشى", ["head"], { lemma: "باش", tags: ["old-spelling", "his-her-its-their"], start: "case" });
add("postposition", "بىلان", ["with", "and", "by"], { lemma: "بىلەن", tags: ["old-spelling"], fixed: true });
add("conjunction", "باكى", ["or"], { lemma: "ياكى", tags: ["old-spelling"], fixed: true });
// Misprints and old spellings of everyday words that would otherwise read as rarer ones:
// ئۆرىنى for ئۆزىنى would be "the upright one", قۇلىدا for قولىدا "in his slave".
for (const [pos, stem, lemma, meanings] of [
  ["pronoun", "ئۆرى", "ئۆز", ["self", "own"]],
  ["pronoun", "ھاممىسى", "ھەممە", ["all"]],
  ["noun", "يىنى", "يان", ["side, edge"]],
  ["noun", "كۈزى", "كۆز", ["eye"]],
  ["noun", "كۆرى", "كۆز", ["eye"]],
  ["noun", "سۈزى", "سۆز", ["word", "speech"]],
  ["noun", "ئاۋارى", "ئاۋاز", ["sound, noise", "voice"]],
]) add(pos, stem, meanings, { lemma, tags: ["old-spelling", "his-her-its-their"], start: "case", ...(stem === "يىنى" && { harmony: "back" }) });
for (const [pos, stem, lemma, meanings, tags = []] of [
  ["noun", "قۇلىنى", "قول", ["hand", "arm"], ["his-her-its-their", "accusative"]],
  ["noun", "قۇلىدا", "قول", ["hand", "arm"], ["his-her-its-their", "locative"]],
  ["noun", "قۇلىدىكى", "قول", ["hand", "arm"], ["his-her-its-their", "locative", "attributive"]],
  ["noun", "قۇلىدىن", "قول", ["hand", "arm"], ["his-her-its-their", "ablative"]],
  ["noun", "ئۇينىڭ", "ئۆي", ["house, room", "home"], ["genitive"]],
  ["noun", "ئىشلەر", "ئىش", ["work, business, job", "matter"], ["plural"]],
  ["pronoun", "ئوزۇڭ", "ئۆز", ["self", "own"], ["your"]],
  ["pronoun", "بەرىلەر", "بەزى", ["some"], ["plural"]],
  ["conjunction", "ئەممە", "ئەمما", ["but"]],
  ["adverb", "بەنە", "يەنە", ["again", "also"]],
  ["adverb", "پەنە", "يەنە", ["again", "also"]],
  ["adverb", "كېمىن", "كېيىن", ["later", "after"]],
  ["noun", "كىشلەر", "كىشى", ["person, human being"], ["plural"]],
  ["noun", "بەرگە", "يەر", ["land, ground", "place"], ["dative"]],
  ["numeral", "ئىكى", "ئىككى", ["two"]],
  ["numeral", "ئالتى", "ئالتە", ["six"]],
  ["determiner", "ئانداغ", "ئۇنداق", ["like that"]],
  ["conjunction", "گۇيا", "گويا", ["as if"]],
  ["determiner", "نېچە", "نەچچە", ["how many", "several"]],
  ["conjunction", "شۈكى", "شۇ", ["that is, namely"], ["that"]],
  ["postposition", "بۇيىچە", "بويىچە", ["according to", "along"]],
  ["adverb", "ئۆستىدە", "ئۈستىدە", ["on, top", "about, concerning"]],
  ["adverb", "ئەندىن", "ئاندىن", ["then", "afterwards"]],
  ["adverb", "خىلىلا", "خېلىلا", ["quite, rather"]],
  ["adverb", "تۈرۈپلا", "تۇرۇپلا", ["suddenly"]],
  ["adverb", "بەڭمۇ", "بەك", ["very"], ["also-or-question"]],
]) add(pos, stem, meanings, { lemma, tags: ["old-spelling", ...tags], start: "clitic" });
add("interjection", "لەببەي", ["yes?, here I am"], { fixed: true });
// -زە makes a word insist: ئەمدىزە "well now". Only these are common, and the ending would fit too many scraps.
for (const [pos, word, meaning] of [["conjunction", "لېكىنزە", "but then"], ["conjunction", "ئەممازە", "but then"], ["conjunction", "بىراقزە", "but then"], ["adverb", "ئەمدىزە", "well now"], ["conjunction", "دېمەككىم", "that is to say (old)"], ["adverb", "ئەتىگەنرەك", "rather early"]]) add(pos, word, [meaning], { fixed: true });
add("interjection", "ئەلەيھىسالام", ["peace be upon him"], { fixed: true });
add("conjunction", "خاھى", ["whether … or"], { fixed: true });
add("interjection", "ھايت", ["hey!"], { fixed: true });
add("conjunction", "ۋەھالەنكى", ["however", "whereas"], { fixed: true });
add("interjection", "ۋىيەي", ["oh!, oh my! (surprise, mostly by women)"], { fixed: true });
add("interjection", "خۇدايىمەي", ["oh my God"], { fixed: true });
add("adverb", "نېخى", ["still, yet"], { lemma: "تېخى", tags: ["old-spelling"], fixed: true });
add("adverb", "تەدرىجى", ["gradually, step by step"], { lemma: "تەدرىجىي", tags: ["old-spelling"], fixed: true });
add("determiner", "نەچىچە", ["how many", "several"], { lemma: "نەچچە", tags: ["old-spelling"] });
add("pronoun", "تۆز", ["self", "own"], { lemma: "ئۆز", tags: ["old-spelling"] });
add("postposition", "يۈزىسىدىن", ["out of", "on account of", "from the point of view of"], { fixed: true });
add("postposition", "ۋەجىدىن", ["because of", "for the reason that"], { fixed: true });
add("adverb", "خېلىغىچە", ["for quite a while"], { fixed: true });
add("determiner", "قاي", ["which"], { start: "clitic" });
add("postposition", "بىلا", ["with", "and", "by"], { lemma: "بىلەن", tags: ["old-form"], fixed: true });
add("adverb", "يانە", ["again", "still", "more"], { lemma: "يەنە", tags: ["old-form"], fixed: true });
add("postposition", "كىبى", ["like"], { lemma: "كەبى", tags: ["old-spelling"] });
add("postposition", "ئىلەن", ["with", "and", "by"], { lemma: "بىلەن", tags: ["spoken"], fixed: true });
add("postposition", "تۈگۈل", ["let alone", "not to mention"]);
add("postposition", "سارى", ["towards"]);
add("pronoun", "بەرى", ["all", "all of them"], { fixed: true });
add("pronoun", "مۇندىن", ["from this"], { lemma: "بۇ", tags: ["old-form", "ablative"], start: "clitic" });
add("interjection", "ئايا", ["O"], { fixed: true });
add("interjection", "يائاللا", ["O God"]);
add("adverb", "نېرىدا", ["over there", "further off"]);
add("adverb", "خېلىدىن", ["for quite a while"]);
add("adverb", "ئۇستىدە", ["on, top", "about, concerning"], { lemma: "ئۈستىدە", tags: ["old-spelling"] });
add("postposition", "دەستىدىن", ["because of", "at the hands of"]);
add("postposition", "كويىدا", ["intent on", "in pursuit of"]);
add("adverb", "لىق", ["full to the brim"]);
add("adverb", "بارا", ["gradually (said twice: بارا-بارا)"]);
add("pronoun", "موشۇ", ["this"], { lemma: "مۇشۇ", tags: ["spoken"], start: "demonstrative" });
add("pronoun", "مونۇ", ["this one"], { lemma: "مۇنۇ", tags: ["spoken"], start: "demonstrative" });
add("pronoun", "ھىچكىم", ["nobody"], { lemma: "ھېچكىم", tags: ["old-spelling"] });
add("determiner", "ھىچ", ["no", "any"], { lemma: "ھېچ", tags: ["old-spelling"] });
add("pronoun", "ھېچنىمە", ["nothing"], { lemma: "ھېچنېمە", tags: ["old-spelling"] });
add("pronoun", "ھىچنېمە", ["nothing"], { lemma: "ھېچنېمە", tags: ["old-spelling"] });
add("pronoun", "ھىچنىمە", ["nothing"], { lemma: "ھېچنېمە", tags: ["old-spelling"] });
add("pronoun", "بىزلەر", ["we"], { lemma: "بىز", tags: ["plural"], start: "case" });
add("adverb", "نېمىشكە", ["why"], { lemma: "نېمىشقا", tags: ["spoken"] });
add("adverb", "نىمىشكە", ["why"], { lemma: "نېمىشقا", tags: ["spoken"] });
add("adverb", "ئۇڭغىچە", ["by then, meanwhile"], { lemma: "ئۇنىڭغىچە", tags: ["spoken"] });
add("adverb", "بۇڭغىچە", ["until now"], { lemma: "بۇنىڭغىچە", tags: ["spoken"] });
for (const [stem, lemma, meaning, tag] of [["مىنىڭ", "مەن", "I", "genitive"], ["سىنىڭ", "سەن", "you (singular, informal)", "genitive"], ["سىنى", "سەن", "you (singular, informal)", "accusative"]])
  add("pronoun", stem, [meaning], { lemma, tags: ["old-spelling", tag], start: "clitic" });
add("pronoun", "سىلى", ["you (respectful, spoken)"], { start: "case" });
// Common in books and speech, but not in the word lists.
add("pronoun", "مەشە", ["this very place, right here"], { fixed: true });
add("pronoun", "ئىككىلىمىز", ["both of us"], { start: "case" });
add("pronoun", "ئىككىلىڭلار", ["both of you"], { start: "case" });
add("pronoun", "ئۈچىلىسى", ["all three of them"], { start: "case" });
add("pronoun", "ئۈچىلىمىز", ["all three of us"], { start: "case" });
add("pronoun", "قاچانلار", ["what time, when exactly"], { start: "case" });
add("noun", "ئالدىلىرى", ["in front of, before (someone, respectful)"], { lemma: "ئالد", tags: ["plural", "his-her-its-their"], start: "case" });
add("adverb", "ئالدىغىراق", ["a little further forward"]);
add("adverb", "كەينىگىرەك", ["a little further back"]);
add("adverb", "ھەقاچان", ["surely, probably, I suppose"]);
add("adverb", "ھەقىچان", ["surely, probably, I suppose"], { lemma: "ھەقاچان", tags: ["spoken"] });
add("postposition", "بىرلەن", ["with", "and", "by"], { lemma: "بىلەن", tags: ["old-form"], fixed: true });
add("pronoun", "قايەر", ["where, what place"], { lemma: "قەيەر", tags: ["spoken"], start: "case", harmony: "front" });
add("determiner", "ھېلىق", ["that (just mentioned)"], { lemma: "ھېلىقى", tags: ["spoken"], harmony: "back" });
add("pronoun", "قىسمىسى", ["part of it, the rest of it"], { lemma: "قىسىم", tags: ["spoken", "his-her-its-their"], start: "case" });
for (const [who, meaning] of [["بىز", "us"], ["سىز", "you (polite)"], ["سىلەر", "you (plural)"], ["ئۇلار", "them"], ["بۇلار", "these"], ["شۇلار", "those"]])
  add("pronoun", `${who}سىز`, [`without ${meaning}`], { lemma: who, tags: ["without"], start: "clitic" });
// Without endings, so that ئاسمىنى is only "its sky".
add("adjective", "ئاسما", ["hanging", "suspended"], { start: "clitic" });
for (const [ending, tag] of [["غا", "dative"], ["دا", "locative"], ["سى", "his-her-its-their"]]) add("adjective", `ئاسمى${ending}`, ["hanging"], { lemma: "ئاسما", tags: [tag], start: "clitic" });
add("determiner", "قىسما", ["sort, kind (in ھەر قىسما, بىر قىسما)"], { fixed: true });
add("adverb", "ئانچىۋالا", ["that much, so very"]);
add("determiner", "بېزى", ["some"], { lemma: "بەزى", tags: ["old-spelling"], harmony: "back" });
add("conjunction", "گوبا", ["as if"], { lemma: "گويا", tags: ["old-spelling"] });
add("adverb", "ھېلىتىن", ["already, so soon"]);
add("adverb", "ئالاھەزەل", ["roughly, probably"]);
add("adverb", "ئاتايىتەن", ["on purpose, specially"]);
add("adverb", "پۈتۈنسۈرۈك", ["entirely, wholly"]);
add("adverb", "غىققىدە", ["with a choke, chokingly"]);
add("adverb", "تاراققىدە", ["with a clatter"]);
add("adverb", "ھېلىراقتا", ["just a little while ago"]);
add("adverb", "شۇچاغدا", ["at that time"]);
add("adverb", "ئەلبەتتە", ["of course"], { lemma: "ئەلۋەتتە", tags: ["old-spelling"] });
add("interjection", "ھەيھات", ["alas"], { fixed: true });
add("pronoun", "گاھىلىرى", ["some of them"], { start: "case" });
add("noun", "ۋەھاكازالار", ["and so on, and other such things"], { start: "case" });
add("noun", "سەۋىۋى", ["cause, reason"], { lemma: "سەۋەب", tags: ["old-spelling", "his-her-its-their"], start: "case" });
add("adverb", "ئەلھال", ["now, at present"]);
add("interjection", "ياقەي", ["oh no, not at all"], { fixed: true });
add("interjection", "ئىلاھا", ["O God"], { fixed: true });
add("interjection", "دەيمىنا", ["I tell you!, so I say"], { fixed: true });
add("interjection", "دەمسىنا", ["you mean...?, is that what you say?"], { fixed: true });
add("adverb", "ئاڭغىچە", ["meanwhile, until then"], { lemma: "ئۇنىڭغىچە", tags: ["spoken"] });
add("postposition", "كۆرە", ["rather than, than"]);
add("postposition", "قېشىغا", ["to, over to (someone)"]);
add("postposition", "قېشىدا", ["beside, with (someone)"]);
add("postposition", "قېشىمغا", ["over to my side"]);
add("postposition", "قېشىمدا", ["at my side"]);
add("postposition", "قېشىمدىن", ["from my side"]);
add("postposition", "قېشىڭغا", ["over to your side"]);
add("postposition", "قېشىڭدا", ["at your side"]);
add("postposition", "قېشىڭدىن", ["from your side"]);
add("postposition", "قېشىمىزغا", ["over to our side"]);
add("postposition", "قېشىمىزدا", ["at our side"]);
add("postposition", "قېشىمىزدىن", ["from our side"]);
add("postposition", "قېشىڭىزغا", ["over to your side (polite)"]);
add("postposition", "قېشىڭىزدا", ["at your side (polite)"]);
add("postposition", "قېشىڭىزدىن", ["from your side (polite)"]);
add("postposition", "قېشىڭلارغا", ["over to your side (to several people)"]);
add("postposition", "قېشىڭلاردا", ["at your side (to several people)"]);
add("postposition", "قېشىڭلاردىن", ["from your side (to several people)"]);
add("postposition", "قېشىدىكى", ["near, beside (someone); who is with"]);
add("adverb", "ھاپىلا", ["hastily (in ھاپىلا-شاپىلا)"]);
add("adverb", "شاپىلا", ["hastily (in ھاپىلا-شاپىلا)"]);
add("postposition", "قېشىدىن", ["from beside, from (someone)"]);
add("postposition", "توغرىلىق", ["about, concerning"]);
add("adjective", "باردۇ", ["there probably is"], { lemma: "بار", tags: ["is", "supposed"] });
add("pronoun", "بىرنىمە", ["something"], { lemma: "بىرنېمە", tags: ["old-spelling"] });
add("determiner", "بىرنىچچە", ["several"], { lemma: "بىرنەچچە", tags: ["old-spelling"] });
add("pronoun", "ھەرنېمە", ["whatever, anything"]);
add("adverb", "دايىم", ["always"], { lemma: "دائىم", tags: ["old-spelling"] });
add("determiner", "موشۇنداق", ["like this"], { lemma: "مۇشۇنداق", tags: ["spoken"] });
for (const [stem, lemma, meaning] of [["مېنىڭ", "مەن", "I"], ["سېنىڭ", "سەن", "you (singular, informal)"]]) {
  add("pronoun", `${stem}دىن`, [meaning], { lemma, tags: ["spoken", "ablative"], start: "clitic" });
  add("pronoun", `${stem}دە`, [meaning], { lemma, tags: ["spoken", "locative"], start: "clitic" });
  add("pronoun", `${stem}دەك`, [meaning], { lemma, tags: ["genitive", "like"], start: "clitic" });
}
table("pronoun", "بىرنېمە=something, بىرنەرسە=something, بىرەرسى=any one (of them), كىمدۇ=someone, قانداقتۇ=some kind of/somehow, ئاللىقانداق=some unknown kind of, ئۇيان=that side/that way, ئۇياق=that side/that way");
// With endings بارلىق is the noun "existence".
table("adverb", "سېنىڭچە=in your opinion, سىزنىڭچە=in your opinion (polite), سىلەرنىڭچە=in your opinion (plural), ئۇنىڭچە=in his or her opinion, بىزنىڭچە=in our opinion, ئۇلارنىڭچە=in their opinion, ھېچبولمىسا=at least, قانداقسىگە=how come/how on earth");
// ‑كىن "I wonder" and ‑دۇ, short for ‑دۇر, after question words and a few others. After any
// noun they would be read into other words: ئىچكىن is "do drink", ئاتىدۇ "shoots".
const CASES = [["", [], ""], ["نى", ["accusative"], ""], ["نىڭ", ["genitive"], "whose, of "], ["گە", ["dative"], "to "], ["دە", ["locative"], "in, at, on "], ["دىن", ["ablative"], "from "]];
const asked = [["نېمى", "نېمە", "what", CASES], ["نېمىلەر", "نېمە", "what things", CASES], ["كىم", "كىم", "who", CASES], ["كىملەر", "كىم", "who (of several)", CASES], ["قەيەر", "قەيەر", "where, what place", CASES], ["نە", "نە", "where", CASES.slice(3)], ["قايسى", "قايسى", "which", CASES.slice(0, 1)]];
const whole = [["adverb", "نېمىشقا", "why"], ["adverb", "نىمىشقا", "why", "نېمىشقا"], ["adverb", "قانداق", "how"], ["adverb", "قاچان", "when"], ["adverb", "قاياققا", "where to"], ["determiner", "قانچە", "how many"], ["determiner", "قانچىلىك", "how much"], ["adjective", "بار", "there is"], ["adjective", "يوق", "there is not"], ["adverb", "شۇنداق", "so"], ["postposition", "ئۈچۈن", "for"]];
const wondered = [
  ...asked.flatMap(([stem, lemma, meaning, cases]) => cases.map(([ending, tags, before]) => ["pronoun", stem + ending, before + meaning, lemma, [...(stem.endsWith("لەر") ? ["plural"] : []), ...tags]])),
  ...whole.map(([pos, word, meaning, lemma = word]) => [pos, word, meaning, lemma, []]),
];
for (const [pos, word, meaning, lemma, tags] of wondered) {
  const stem = word.replace(/[اە]$/, "ى");
  add(pos, `${stem}كىن`, [`${meaning}, I wonder`], { lemma, tags: [...tags, "wondering"], start: "wondering" });
  const some = `${stem}${/[قكچشتپسخف]$/.test(stem) ? "تۇ" : "دۇ"}`;
  if (some !== "كىمدۇ" && some !== "قانداقتۇ") add(pos, some, [meaning], { lemma, tags: [...tags, "certainly-or-some", "spoken"], fixed: true });
}
add("determiner", "بارلىق", ["all", "every"], { start: "clitic" });
table("determiner", "ھېچبىر=not any, قايسىبىر=a certain/some");
for (const [stem, meaning] of [["بالدۇر", "early"], ["كېيىن", "later"], ["بۇرۇن", "earlier"]])
  add("adverb", `${stem}راق`.replace("كېيىنراق", "كېيىنرەك"), [meaning], { lemma: stem, tags: ["comparative"] });
table("adverb", "باياتىن=a while ago/just now, ئەگىپ=around (going around something), كاشكى=if only, ھەرھالدا=in any case, نېمانداق=how/what a, قاياققا=where to, يېنىشلاپ=again and again, دەماللىققا=for the moment/right away, دائىما=always/constantly, ھېچبولمىغاندا=at least, دەسلىپىدە=at first, نەزەرىدە=in the opinion of, شارتتىدە=abruptly/with a snap, لىققىدە=full to the brim, چىپپىدە=tightly/firmly, ۋىللىدە=with a whoosh/in a flash, شاققىدە=with a crack/abruptly, پىسىڭڭىدە=with a faint smile, ھۈپپىدە=in a burst, كۈنلەپ=for days on end, ئالايىتەن=specially/on purpose, ئاتايىن=specially/on purpose, بىئىختىيار=involuntarily, بەجانىدىل=wholeheartedly, باتۇرانە=heroically, مەغرۇرانە=proudly, روبىرو=face to face, بەھۇزۇر=at ease, تۈركۈملەپ=in batches/in groups, لىككىدە=suddenly/with a start, شۈككىدە=suddenly silent, بۈككىدە=densely/thickly, بەزەنلىرى=some of them, ئەپسۇسكى=unfortunately, ھېچيەردە=nowhere, شۇغىنىسى=only/the trouble is, چورت=flatly/abruptly, ئوڭدىسىغا=on one's back, نېمىدەپ=why, شۇنچىۋالا=so much, بۇنچىۋالا=this much, ئۇنچىۋالا=that much, لەپپىدە=in a flash/suddenly");
table("interjection", "ھەببەللى=well done/exactly, ھىم=hmm/I see, ئەستاغپۇرۇللا=God forgive me, ئەستا=good heavens/oh dear, ئەينا=there!/you see, يوقسۇ=not at all/no indeed, ۋەسسالام=and that is all, بەللى=well done/bravo, ۋاييەي=ouch/oh dear, ئەسسالام=peace (be upon you), ۋەئەلەيكۇم=and upon you");
add("noun", "سىڭلىسى", ["younger sister"], { lemma: "سىڭىل", tags: ["his-her-its-their"], start: "case", harmony: "back" });
add("particle", "دە", ["and then", "(adds emphasis)"]);
add("particle", "يۇ", ["but, and yet (after a verb)"]);
table("determiner", "ھەر=every, ھېچ=no/any, بەزى=some, بىرنەچچە=several, بىرقانچە=several, بىرمۇنچە=quite a few, نەچچە=how many/several, قانچە=how many/how much, قانچىلىك=how much, شۇنچە=so much, بۇنچە=this much, مۇنچە=this much, ئۇنچە=that much, شۇنچىلىك=so much, ھەرقانداق=any, قانداق=how/what kind of, قانداقتۇر=some kind of, مۇنداق=like this, بۇنداق=like this, ئۇنداق=like that, شۇنداق=like that/yes, مۇشۇنداق=like this, ئاشۇنداق=like that, ھېچقانداق=no kind of");

// Numbers. A few ordinals weaken the final vowel, which the rules do not cover.
table("numeral", "نۆل=zero, بىر=one/a, ئىككى=two, ئۈچ=three, تۆت=four, تۆرت=four, سەككىز=eight, توققۇز=nine, ئون=ten, ئوتتۇز=thirty, قىرىق=forty, ئەللىك=fifty, ئاتمىش=sixty, ئالتمىش=sixty, يەتمىش=seventy, سەكسەن=eighty, توقسان=ninety, يۈز=hundred, مىليون=million, مىليارد=billion, يېرىم=half");
table("numeral", "مىڭ=thousand", { harmony: "back" });
table("numeral", "بەش=five, ئون بەش=fifteen", { fixed: true });
table("numeral", "ئون بىر=eleven, ئون ئىككى=twelve, ئون ئۈچ=thirteen, ئون تۆت=fourteen, ئون سەككىز=eighteen, ئون توققۇز=nineteen");
for (const [stem, meaning] of [["ئالتە", "six"], ["يەتتە", "seven"], ["يىگىرمە", "twenty"], ["ئون ئالتە", "sixteen"], ["ئون يەتتە", "seventeen"]]) {
  add("numeral", stem, [meaning]);
  add("numeral", `${stem.slice(0, -1)}ىنچى`, [meaning], { lemma: stem, tags: ["ordinal"], start: "nominal" });
}
// The commonest ordinals are words of their own, like ئۈچىنچى "third"; the rules build the rest.
table("adjective", "ئىككىنچى=second (2nd), بەشىنچى=fifth, ئالتىنچى=sixth, يەتتىنچى=seventh, سەككىزىنچى=eighth, توققۇزىنچى=ninth, ئونىنچى=tenth");

table("conjunction", "ۋە=and, ھەم=and/also, ھەمدە=and also, ياكى=or, يا=or/either, ئەمما=but, لېكىن=but/however, بىراق=but/however, چۈنكى=because, ئەگەر=if, گەرچە=although, يەنى=that is/namely, شۇڭا=therefore/hence/accordingly, شۇڭلاشقا=therefore, بەلكى=but rather/perhaps, ئەگەردە=if, ھالبۇكى=whereas, گويا=as if, كى=that, نە=neither/nor, خۇددى=just like, مانا=here is, مەيلى=whether/never mind");
table("postposition", "بىلەن=with/and/by, ئۈچۈن=for/in order to, كېيىن=after, بۇرۇن=before/ago, ئىلگىرى=before/earlier/previously, توغۇرلۇق=about/concerning, قەدەر=until/as far as, بۇيان=since, باشلاپ=starting from, تارتىپ=since/from, توغرىسىدا=about, توغرۇلۇق=about, ھەققىدە=about, بويىچە=according to/along, ئارقىلىق=through/by means of, قاتارلىق=such as/and so on, سېرى=the more, تامان=towards, قاراپ=towards, كەبى=like, ئوخشاش=like/same, قارىغاندا=compared with/according to");
table("adverb", "يەنە=again/also, تېخى=still/yet, تېخىمۇ=even more, ھەتتا=even, ھازىر=now, ئەمدى=now/from now on, ناھايىتى=very, ئىنتايىن=extremely, بەك=very, ئەڭ=most, خېلى=quite/fairly, دەرھال=immediately/instantly, دەل=exactly/precisely, نېمىشقا=why, نېمىگە=why, قاچان=when, قېنى=where is, ھەرگىز=never, زادى=after all/ever, زادىلا=not at all, قايتا=again, ئەلۋەتتە=of course, ئاۋۋال=first/earlier, ئاندىن=then/after that, بەلكىم=maybe, بايا=just now, شۇنداقلا=as well as, مەسىلەن=for example, ھەقىقەتەن=really, ئاللىقاچان=already/long ago, پەقەت=only, دائىم=always, ھېلى=just now/still, ھېلىمۇ=still/even now, ئاران=barely/hardly, ئاستا=slowly, بىردىن=suddenly, بىرگە=together, بىللە=together, بىرلا=only one, نېرى=away/further, بېرى=since/this side, قايتىدىن=anew, ئەسلىدە=originally/actually, بۈگۈن=today, تۈنۈگۈن=yesterday, ئەتە=tomorrow, كەينىدىن=after, مۇبادا=in case, پەقەتلا=only, ھامان=always/sooner or later, ئەنە=there/look");
table("interjection", "ھەئە=yes, ياق=no, ھە=yes/well, ھەي=hey, ۋاي=oh/ouch, ۋاھ=wow, ئېھ=oh, ئاھ=ah, خوش=well/goodbye, قېنى=come on, رەھمەت=thank you, مەرھەمەت=please");

// The verb "to be".
const was = { start: "idi", harmony: "back" };
add("copula", "ئىد", ["was", "were"], { ...was, lemma: "ئىدى", tags: ["past"] });
add("copula", "ئېد", ["was", "were"], { ...was, lemma: "ئىدى", tags: ["old-spelling", "past"] });
add("copula", "ئېرد", ["was", "were"], { ...was, lemma: "ئىدى", tags: ["old-spelling", "past"] });
// "Is" in older poems.
add("copula", "ئېرۇر", ["is"], { start: "copula" });
add("copula", "دۇرۇر", ["is"], { start: "copula" });
for (const stem of ["ئىرۇر", "ئەرۇر"]) add("copula", stem, ["is"], { lemma: "ئېرۇر", tags: ["old-spelling"], start: "copula" });
add("copula", "ئىكەن", ["is apparently", "turns out to be"], { start: "copula" });
add("copula", "ئىكەنلىك", ["being", "the fact of being"], { lemma: "ئىكەن", tags: ["verbal-noun"], start: "nominal" });
add("copula", "ئەمەس", ["is not"], { start: "copula" });
add("copula", "ئىمەس", ["is not"], { lemma: "ئەمەس", tags: ["old-spelling"], start: "copula" });
add("copula", "ئېمەس", ["is not"], { lemma: "ئەمەس", tags: ["old-spelling"], start: "copula" });
add("copula", "ئەمەسلىك", ["not being"], { lemma: "ئەمەس", tags: ["verbal-noun"], start: "nominal" });
add("copula", "ئىمىش", ["is said to be"], { start: "copula" });

// Forms with endings that have become adverbs.
for (const [stem, meanings] of Object.entries({ "ئۈستىگە": ["onto", "on top of", "in addition to"], "راستىنلا": ["really", "truly"], "راستتىنلا": ["really", "indeed"], "يەنىلا": ["still", "all the same"], "ھەرگىزمۇ": ["never", "by no means"], "يېقىندا": ["recently", "soon"], "ھەقتە": ["about"], "ئارقىدىنلا": ["right after", "immediately afterwards"], "شۇنىڭدىن": ["from that", "after that"], "بىراقلا": ["all at once", "in one go"], "توغرىسى": ["to tell the truth", "to be precise"], "قىسقىسى": ["in short"], "قارىسىغا": ["blindly", "at random"], "تەسلىكتە": ["with difficulty"], "ئەتىمال": ["possibly, perhaps"], "جۇمۇڭلا": ["mind you (to several people)"], "ئەتىمالىم": ["probably, perhaps"], "ياققا": ["to the side, towards"], "جۇمۇ": ["mind you", "you know (for emphasis)"] })) add("adverb", stem, meanings);
table("determiner", "ھېلىقى=that (which we know of)/the one in question");

// Endings written apart, as after a quotation mark: «...» نىڭ.
const apart = "(ending written apart)";
table("particle", `نىڭ=of/'s ${apart}, نى=marks the object ${apart}, دا=in/at/on ${apart}, تا=in/at/on ${apart}, تە=in/at/on ${apart}`, { start: "clitic" });
table("particle", `دۇر=is ${apart}, تىن=from ${apart}, دەك=like ${apart}, دىكى=in/at/on ${apart}`, { start: "clitic" });
for (const stem of ["غا", "قا", "گە", "كە"]) add("particle", stem, [`to ${apart}`], { start: "clitic" });
for (const stem of ["لار", "لەر"]) add("particle", stem, [`plural ${apart}`], { start: "nominal" });

// Open classes; anything above keeps its own entry.
// گەپنىڭ is only "of the talk"; "in short" is the phrase گەپنىڭ قىسقىسى.
const have = new Set([...words.map((w) => w.stem), "گەپنىڭ"]);
const found = new Map();
const more = (pos, word, glosses) => {
  const code = encode(word);
  if (!code || code.length < 2 || have.has(decode(code)) || !/[aeouöüéi]/.test(code)) return;
  const entry = found.get(code) ?? found.set(code, { pos, glosses: [] }).get(code);
  entry.glosses.push(...glosses.filter((g) => !entry.glosses.includes(g)));
};
const WIKT = { adv: "adverb", intj: "interjection", postp: "postposition", conj: "conjunction", particle: "particle" };
for (const line of lines(wiktPath)) {
  if (!line) continue;
  const item = JSON.parse(line);
  if (!WIKT[item.pos]) continue;
  const glosses = item.senses.filter((s) => s.glosses && !s.form_of && !s.alt_of).map((s) => s.glosses.at(-1))
    .filter((g) => !/transcription of|spelling of|romani[sz]ation of/i.test(g));
  if (glosses.length) more(WIKT[item.pos], item.word, glosses);
}
// Words with a hand-written meaning whose class was also chosen by hand.
for (const [stem, classes] of Object.entries(JSON.parse(readFileSync(new URL("word-classes.json", import.meta.url)))))
  for (const pos of classes) if (Object.values(WIKT).includes(pos)) more(pos, stem, handMeanings.others[stem]);
for (const [code, { pos, glosses }] of found) if (glosses.length || !verbForms.has(decode(code))) add(pos, decode(code), glosses.length ? glosses : handMeanings.others[decode(code)] ?? []);

// Further meanings written by hand. A key that matches no word is a mistake.
// These keep their last vowel before an ending: شۇنچىۋالامۇ, ئىچرەدۇر.
const KEEPS = ["ئىچرە", "بىرلە", "مەرھابا"];
for (const w of words) if (w.stem.endsWith("چىۋالا") || KEEPS.includes(w.stem)) w.fixed = true;
// Nouns, adjectives, names and verbs get theirs in the other builders.
const elsewhere = ["noun", "adjective", "name", "verb"];
for (const [key, meanings] of Object.entries(handMeanings.also)) {
  const [pos, stem] = key.split("|");
  if (elsewhere.includes(pos)) continue;
  const same = words.filter((w) => w.pos === pos && w.stem === stem && !w.lemma);
  if (!same.length) throw new Error(`No ${key} to give more meanings to`);
  for (const w of same) w.meanings = [...new Set([...(w.meanings ?? []), ...meanings])];
}

// چۇنكى is read as چۈنكى, and an English search gives only the standard spelling.
const { standard } = JSON.parse(readFileSync(new URL("extra-nouns.json", import.meta.url)));
for (const w of words) if (!w.lemma && words.some((s) => s.pos === w.pos && s.stem === standard[w.stem] && !s.lemma)) Object.assign(w, { lemma: standard[w.stem], tags: ["old-spelling"] });

words.sort((a, b) => (a.stem < b.stem ? -1 : a.stem > b.stem ? 1 : 0));
writeFileSync(
  new URL("data/function-words.json", root),
  `{"functionWords":[\n${words.map((w) => JSON.stringify(withCommon(w))).join(",\n")}\n]}\n`,
);
const by = {};
for (const w of words) by[w.pos] = (by[w.pos] ?? 0) + 1;
console.log(words.length, by, "with meanings:", words.filter((w) => w.meanings).length);
