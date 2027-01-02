// Uyghur word engine. The endings are in data/grammar.json and the sound rules in
// sound.js; this file walks them. Ports must pass tests/cases.json.

import { createScripts, trim } from "./scripts.js";
import { allLetters, allowed, attach, firstLetters, mayFit, mayFollow, stableStart, stemState } from "./sound.js";

const VOWELS = new Set("aeouöüéi");
const isVowel = (ch) => VOWELS.has(ch);
/** A word in running text: with hyphens, apostrophes, and numbers such as 1,5. */
const ARABIC = /^[\u0620-\u06ff]+$/;
// Between the halves of a word: a hyphen at the end of a line, or one with a space after it.
const LINE_END = /^(?:\u00ad|[-‐‑\u00ad]\s*[\r\n]\s*)$/, HALVED = /^[-‐‑]\s+$/, SPACED = /^\s+[-‐‑]\s*$/;
/** Where a name is said to do something, and where something is done with it. */
// "He is here, right?" and "he is here, isn't he?"
const ASKS_SO = /^([^ ]+ .+?), ?(?:right|correct|is that right|am i right|huh|eh|(?:is|are|was|were|do|does|did|can|could|will|would|should|has|have|had|wo|ca)n['’]?t (?:i|you|he|she|it|we|they))\?*$/i;
/** The endings that go by the sounds of a name: as on جون, and then on a name with back vowels, back and hard (ماكس), front, front and hard (كەيت). */
const NAME_ENDINGS = [
  [["غا","gha"],["غا","gha"],["قا","qa"],["گە","ge"],["كە","ke"]],
  [["غىچە","ghiche"],["غىچە","ghiche"],["قىچە","qiche"],["گىچە","giche"],["كىچە","kiche"]],
  [["دىكى","diki"],["دىكى","diki"],["تىكى","tiki"],["دىكى","diki"],["تىكى","tiki"]],
  [["دىن","din"],["دىن","din"],["تىن","tin"],["دىن","din"],["تىن","tin"]],
  [["دەك","dek"],["دەك","dek"],["تەك","tek"],["دەك","dek"],["تەك","tek"]],
  [["دا","da"],["دا","da"],["تا","ta"],["دە","de"],["تە","te"]],
];
/** A name that is called out: "Helen, this is my cousin". */
const CALLED = /^([A-Z][a-z]{2,}), (?!(?:and|or|but|who|whose|which|where|the|a|an) |[A-Z][a-z]+(?:,| (?:and|or)\b))([^,]+ [^,]+)$/;
/** "I know why she is sad", "I know how big it is". */
const WHY_SO = /^(.+) why ((?:(?:the|this|that|my|your|his|her|our|their) )?[a-z]+) (is|was|are|were|am) ([a-z]+)[.?!]*$/i, HOW_SO = /^(.*(?:know|knows|knew|see|sees|saw|understand|remember|forgot|(?:tell|told|ask|asked) (?:me|him|her|us|them|you))) how ([a-z]+) ((?:(?:the|this|that|my|your|his|her|our|their) )?[a-z]+) (is|was|are|were|am)[.?!]*$/i;
/** "He came too", "he also came". */
const ALSO = /^(?!.*\b(?:and|but|because|if|when|or|only|not also)\b)([^,;]+?)(?:,? (?:too|also|as well)| also ([^,;]+?))[.?!]*$/i;
/** Whoever it is about. */
const ALSO_WHO = /^(?:(?:is|are|am|was|were|do|does|did|can|could|will|would|should|has|have) )?(?:(i|you|he|she|it|we|they)|(?:there (?:is|are|was|were) )?((?:(?:the|a|an|some|my|your|his|her|our|their|this|that|these|those) )?[a-z']+))\b/i;
const NAMED_IN = [/^(?!(?:whoever|whichever|wherever|whenever|thus|furthermore|guys|gentlemen)\b)([a-z]{3,}) (?:and i|loves|likes|lives|works|wants|knows|studies|teaches|speaks|reads|writes|plays|eats|drinks|goes|comes|needs|sleeps|sings|cooks|went|came|said|met|saw|bought|ate|drank|gave|told|read|wrote)\b/i, /\b(?:met|meet|help|helped|tell|told|ask|asked|(?:go|going|went|come|came|play|played|live|work|worked|talk|talked|talking|speak|spoke) with|(?:talk|talked|talking|speak|spoke) to) ([a-z]{3,})(?= |\W*$)/i, /^(?!(?:whoever|whichever|wherever|whenever|thus|furthermore|guys|gentlemen)\b)([a-z]{3,}) ([a-z]+)\b/i, /\b(?:did|does|will|can|could|should|would|is|was|has) (?!there\b|this\b|that\b)([a-z]{3,})(?= [a-z])/i];
const IN_TEXT = /(?!\ufeff)[\p{L}\p{M}\p{N}\u200b-\u200f\u00ad\u2060\ufeff]+(?:(?:['’ʼ‘`\-_‐‑–]|(?<=\p{N})[.,](?=\p{N}))[\p{L}\p{M}\p{N}\u200b-\u200f\u00ad\u2060\ufeff]+)*/gu;
/** A letter that English, Russian and Arabic-script keyboards do not have. */
const SPECIAL_LETTER = /[^\P{L}a-zа-яё\u0600-\u06ff\ufb50-\ufefe]/u;
const LATIN_WORD = /[a-z\u00c0-\u024f\u0259'’ʼ‘`]+/gi;

function vowelCount(s) {
  let n = 0;
  for (const ch of s) if (isVowel(ch)) n++;
  return n;
}

function lastVowelIndex(s) {
  for (let i = s.length - 1; i >= 0; i--) if (isVowel(s[i])) return i;
  return -1;
}

/** extraMeanings maps a stem to English meanings, used where the lexicon has none. */
export function createDictionary(grammar, lexicon, extraMeanings = {}) {
  const { encode, decode, candidates, asTyped, latinOf, isPlain, isBare, readLoosely, write, convert: rewrite } = createScripts(grammar);
  const ownProp = (obj, key) => (Object.hasOwn(obj, key) ? obj[key] : undefined);

  // Expand "use" links once, so walking the grammar is a plain loop.
  const arcs = {};
  const expand = (name) =>
    (arcs[name] ??= grammar.states[name].flatMap((arc) => (arc.use ? expand(arc.use) : [{ ...arc, first: firstLetters(arc.form), letters: allLetters(arc.form, arc.root) }])));
  Object.keys(grammar.states).forEach(expand);

  // Pairs such as ئاتا-ئانا "parents" are matched like two words, and shown with their hyphen.
  const HYPHENS = /[-_‐‑–—]+/g;
  const open = (word) => word.replace(HYPHENS, " ");
  const isPair = (word) => word.stem.includes("-");
  // Each space becomes the space or hyphen the entry has there: ئۈچ-تۆت يۈز "three or four hundred".
  const show = (word, text) => {
    if (!isPair(word)) return text;
    const gaps = word.stem.match(/[ -]/g);
    return text.replaceAll(" ", () => gaps.shift() ?? "-");
  };

  const withExtra = (word) => {
    if (word.meanings?.length) return word;
    const added = ownProp(extraMeanings ?? {}, word.stem);
    return added?.length ? { ...word, meanings: [...added] } : word;
  };

  const words = [
    ...lexicon.verbs.map((verb) => ({ ...verb, pos: "verb" })),
    ...lexicon.nouns,
    ...lexicon.functionWords,
  ].map((word) => {
    const filled = withExtra(word);
    return { ...filled, code: encode(open(filled.stem)), shortCode: filled.short ? encode(open(filled.short)) : null };
  });
  const startOf = (word) => stemState(word.code, word.harmony, word.fixed, word.shortCode, word.pos, word.root);
  const stateOf = (word) => word.start ?? grammar.start[word.pos];
  const byStart = new Map();
  for (const word of words) {
    // Where the lexicon only guesses, the vowel may weaken: list the word under the shorter start.
    const unsure = word.fixedGuessed || word.harmonyGuessed;
    const key = stableStart(startOf(unsure ? { ...word, fixed: false } : word));
    if (!byStart.has(key)) byStart.set(key, []);
    byStart.get(key).push(word);
  }

  /** Verbs are listed as infinitives, irregular forms (ماڭا) under their word (مەن). */
  const citation = (word) =>
    word.lemma ? encode(word.lemma) : word.pos === "verb" ? attach(startOf(word), { form: grammar.citation }).text : word.code;

  /** The endings of a state that fit what is left of the words being read, remembered by its beginning. */
  const following = new Map();
  const LONGEST_FORM = Math.max(...Object.values(arcs).flat().flatMap((arc) => [arc.letters.vowel.length, arc.letters.consonant.length]));
  function rememberedFor(rests) {
    const start = [...new Set(rests.map((rest) => rest.slice(0, LONGEST_FORM) + ","))].sort().join("");
    let lists = following.get(start);
    if (!lists) {
      if (following.size > 10000) following.clear();
      following.set(start, lists = new Map());
    }
    return lists;
  }
  function arcsAfter(name, state, after) {
    if (!after) return arcs[name];
    const last = state.text.at(-1), vowel = isVowel(last);
    const key = name + (vowel ? (last === "u" ? "u" : "V") : "C") + (state.short ? "s" : "");
    let list = after.lists.get(key);
    if (!list) {
      list = arcs[name].filter((arc) => (arc.drop || arc.poss || mayFollow({ text: vowel ? "a" : "b" }, arc, after.next)) && mayFit(state, arc, after.rests));
      after.lists.set(key, list);
    }
    return list;
  }

  /** letters: gives the next letters of the words being read and all that is left of them, if any are being read. */
  function* walk(state, name, tags, parts, keep, letters) {
    const after = letters?.(state);
    for (const arc of arcsAfter(name, state, after)) {
      if (!allowed(state, arc)) continue;
      const next = attach(state, arc);
      const nextTags = [...tags, ...arc.tags, ...(arc.add ?? [])];
      if (!keep(next, nextTags)) continue;
      // Each part is the word so far and how many tags it has; an ending that is not written adds to the last.
      const before = arc.form === "" ? parts.slice(0, -1) : parts;
      const nextParts = [...before, [next.text, nextTags.length]];
      if (arc.final) yield { text: next.text, tags: nextTags, parts: nextParts };
      else yield* walk(next, arc.to, nextTags, nextParts, keep, letters);
    }
  }

  const commonness = new Map();
  for (const { pos, stem, common = 0 } of words) commonness.set(`${pos}|${stem}`, Math.max(common, commonness.get(`${pos}|${stem}`) ?? 0));
  const alphabet = [...new Set(Object.values(grammar.alphabet))].filter((ch) => ch !== " " && ch !== "'");

  const describe = (verb) => {
    const code = citation(verb);
    return {
      pos: verb.pos,
      lemma: show(verb, decode(code)),
      latin: show(verb, write(code, "latin")),
      ipa: write(code, "ipa"),
      stem: verb.stem,
      meanings: verb.meanings ?? [],
      // True when the sources do not settle how this word changes, so forms
      // made from it may be wrong.
      uncertain: Boolean(verb.harmonyGuessed || verb.fixedGuessed),
    };
  };

  // One search may meet a word of the lexicon a dozen times, so its entry is made once.
  const entries = new WeakMap();
  const entryOf = (word) => {
    let entry = entries.get(word);
    if (!entry) entries.set(word, (entry = describe(word)));
    return { ...entry };
  };

  // By code, so that it does not matter which ى or ك a word was typed with.
  const respelled = new Map(Object.entries(grammar.respelled).map(([old, standard]) => [encode(old), standard]));

  /** Where the lexicon only guesses, try both; a final a/e follows harmony. */
  const optionsFor = (word) => {
    let options = [word];
    // ئەكەل "bring" changes like كەل alone (ئەكېلىپ), but is also written as one long word: ئەكىلىپ.
    if (word.root) return [word, { ...word, root: 0 }];
    if (word.harmonyGuessed) {
      options = ["front", "back"].map((harmony) => {
        const code = word.code.replace(/[ae]$/, harmony === "back" ? "a" : "e");
        return { ...word, harmony, code, stem: show(word, decode(code)) };
      });
    }
    if (word.fixedGuessed) return options.flatMap((o) => [o, { ...o, fixed: !o.fixed }]);
    // Some writers keep the vowel that others drop: تەرىپى beside تەرپى.
    const dropped = word.shortCode && !isVowel(word.code.at(-1));
    return dropped ? options.flatMap((o) => [o, { ...o, short: undefined, shortCode: null }]) : options;
  };

  /**
   * The readings of each spelling in turn. A word typed without accents has up to
   * 256 of them, sharing most stems and endings, so all are followed in one walk.
   */
  function readingsOf(targets) {
    targets = targets.filter((target) => target.length <= 80);
    if (!targets.length) return [];
    const found = new Map(targets.map((target) => [target, new Map()]));
    const starts = new Set([""]);
    const longest = Math.max(0, ...targets.map((target) => target.length));
    for (let end = 1; end <= longest; end++) {
      for (const target of targets) if (end <= target.length) starts.add(target.slice(0, end));
    }
    const keep = (state) => starts.has(stableStart(state));
    // What follows a state in the words that can still be meant.
    const next = new Map();
    const letters = (state) => {
      const start = stableStart(state), at = state.text.length, key = `${at} ${start}`;
      let all = next.get(key);
      if (all === undefined) {
        const rests = [...new Set(targets.filter((target) => target.startsWith(start)).map((target) => target.slice(at)))];
        all = { next: [...new Set(rests.map((rest) => rest.charAt(0)))].join(""), rests, lists: rememberedFor(rests) };
        next.set(key, all);
      }
      return all;
    };
    for (const start of starts) {
      for (const verb of byStart.get(start) ?? []) {
        for (const option of optionsFor(verb)) {
          for (const hit of walk(startOf(option), stateOf(option), option.tags ?? [], [[option.code, option.tags?.length ?? 0]], keep, letters)) {
            const readings = found.get(hit.text);
            if (!readings) continue;
            const key = `${option.pos}|${option.stem}|${verb.short ?? ""}|${hit.tags.join(" ")}`;
            if (readings.has(key)) continue;
            readings.set(key, {
              ...describe(option),
              tags: hit.tags,
              steps: hit.parts.map(([text]) => show(option, decode(text))),
              stepTags: hit.parts.map(([, end], i) => hit.tags.slice(hit.parts[i - 1]?.[1] ?? 0, end)),
            });
          }
        }
      }
    }
    return targets.flatMap((target) => [...found.get(target).values()]);
  }

  // A word with no meaning counts as three steps further: such entries are often
  // plain forms of a better one, like a noun قالدى beside قالماق "to remain".
  // A bare command counts as one: ياغ is more often "fat" than "rain!", بارمۇ "is there?".
  // A rare word that looks like a form of a common one counts as two steps further:
  // ئېلىپ is more often "taking" than "alif".
  const rare = new Set(grammar.ranking.rare), nounEndings = new Set(grammar.ranking.nounEndings);
  // Adverbs seldom take case endings (ئاستىدا is "under", not from "slowly"), and
  // -ki is seldom "that": بويىدىكى is "by the side of", not "painted, that".
  // قوللارغا is "to the hands", seldom "to one who will support".
  // بېرىمىز is "we give", seldom "our existing"; پەسلىدە is "in the season", not "do go down!".
  // بارمىكىن is "I wonder if there is", not "go!, I wonder"; بارمىش is "there is, they say", seldom the old "who went".
  // كىرمىدى is "did not enter", seldom "was it dirt?"; ئاچىمەن is "I open", not "I am a sister".
  // كېتىشكەن is "they left", not "it is leaving, they say"; ياقتا is "on the side", not "at no".
  // سۆزلەش is "speaking", not "talk with!".
  // قىلىۋېتىش is "doing completely" and ئىچىۋېتىپ "having drunk up", not "is drinking"; ئوقۇۋېتىپ is "while reading".
  const finishes = new Set(grammar.ranking.finishes);
  const isFinished = (r) => { const at = r.tags.indexOf("progressive"); return at >= 0 && (["verbal-noun", "imperative"].includes(r.tags[at + 1]) || (finishes.has(r.stem) && (r.tags[at + 1] === "converb" || r.tags[at + 2] === "reported"))); };
  const isUnlikely = (r) => isFinished(r) || r.tags.includes("that") || (r.tags.join() === "imperative,2sg" && r.stem.length > 4 && r.stem.endsWith("ش")) || (r.tags.includes("imperative") && ["emphasis", "wondering", "certainly-or-some"].some((tag) => r.tags.includes(tag))) || (r.tags.includes("future-possible") && r.tags.includes("dative")) || (r.tags.includes("participle") && r.tags.includes("old-form")) || (r.tags.includes("is") && ["question", "past", "1sg", "1pl", "reported"].includes(r.tags[r.tags.indexOf("is") + 1])) || (["adverb", "interjection"].includes(r.pos) && r.tags.some((tag) => tag === "is" || nounEndings.has(tag)));
  // A few words whose reading the books settle, against the rules above: قىلدىكى is "did, that", not "on the hair",
  // and بېرىۋات- is "giving", not "going". What is built on such a word is settled with it.
  const settled = new Set(grammar.ranking.settled);
  const isSettled = (r) => r.steps.some((step) => settled.has(`${step}|${r.pos}|${r.stem}`));
  const distance = (r) => (isSettled(r) ? -9 : 0) + r.steps.length + (rare.has(`${r.pos}|${r.stem}`) ? 2 : 0) + (r.meanings.length ? 0 : 3)
    + (r.tags.includes("imperative") && !r.tags.includes("negative") && r.tags.length === r.steps.length + (r.tags[0] === "old-spelling" ? 2 : 1) ? 1 : 0) + (isUnlikely(r) ? 2 : 0);
  // With a noun ending, a word that is both is the noun: بالىلار is "children", not "immature".
  function simplestFirst(all) {
    // شەھىرى is simply "his city" of شەھەر, so its old spelling شەھىر need not be named.
    const usual = new Set(all.filter((r) => !r.tags.includes("old-spelling")).map((r) => `${r.pos}|${r.lemma}`));
    const readings = all.filter((r) => !r.tags.includes("old-spelling") || !usual.has(`${r.pos}|${r.lemma}`));
    const nouns = new Set(readings.filter((r) => r.pos === "noun" && r.meanings.length).map((r) => r.stem));
    // A name that is also an everyday word comes after it: باھار "spring".
    const others = new Set(readings.filter((r) => r.pos !== "name" && r.meanings.length).map((r) => r.stem));
    const oddly = (r) => Number(
      (r.pos === "adjective" && nouns.has(r.stem) && r.tags.some((tag) => nounEndings.has(tag))) ||
      (r.pos === "name" && others.has(r.stem)));
    const weDo = readings.some((r) => r.tags.length === 2 && r.tags[0] === "present-future" && r.tags[1] === "1pl" && !rare.has(`${r.pos}|${r.stem}`));
    // باسقۇچى is "its stage", seldom "one who presses"; ئېلىنىڭ is "of the country", not "be taken!".
    const its = readings.some((r) => r.pos === "noun" && r.tags[0] === "his-her-its-their");
    // تاشلا is "throw!", seldom "only a stone".
    const doIt = readings.some((r) => r.meanings.length && r.tags.join() === "imperative,2sg");
    const far = (r) => distance(r) + (!isSettled(r) && ((weDo && r.tags.includes("our")) || (doIt && ((r.pos === "noun" && r.tags.join() === "only") || r.tags.join() === "imperative,2sg,only")) || (its && (r.tags.slice(0, 3).join() === "participle,past,his-her-its-their" || r.tags.slice(0, 3).join() === "participle,past,your"
      || r.tags.includes("agent-noun")
      || r.tags.includes("2sg-honorific") || (r.tags.includes("imperative") && r.tags.includes("2sg-polite"))))) ? 2 : 0);
    // ئاتىمىز is "our father" (ئاتا), since "our horse" (ئات) is ئېتىمىز.
    const owned = new Set(["my", "your", "your-polite", "our"]);
    const hasFuller = (b) => Number(b.pos === "noun" && b.stem.length === 3 && owned.has(b.tags[0])
      && readings.some((a) => a.pos === "noun" && a.stem === b.stem + "ا" && a.tags.join() === b.tags.join()));
    return readings.sort((a, b) =>
      far(a) - far(b) || oddly(a) - oddly(b) || hasFuller(a) - hasFuller(b) || b.meanings.length - a.meanings.length);
  }

  /**
   * Every reading of a conjugated or declined word in any script, simplest first.
   * In a word such as قەلەم-دەپتەرلىرى the last part carries the endings, so that is
   * the part described; "before" holds the rest (قاش). A pair that is an entry
   * of its own, such as ئاتا-ئانا "parents", comes first, as one word.
   */
  function analyze(word) {
    const readings = analyzeWord(word);
    if (readings.length) return readings;
    const changed = readChanged(word);
    return changed.length ? changed : readSpokenNumber(word);
  }

  // A word said twice: چوڭ-چوڭ "many big ones", قاراپ-قاراپ "looking again and again".
  // So said, a verb may end in ا or ە: ماڭا-ماڭا, from ماڭماق, is "walking on and on".
  function saidTwice(word, said) {
    const verbs = (/[اە]$/.test(word) ? [word, word.slice(0, -1)] : []).flatMap((stem) => readWord(stem)
      .filter((r) => r.pos === "verb" && r.tags.slice(-2).join() === "imperative,2sg" && r.steps.at(-1) === stem
        && !r.tags.includes("old-spelling") && !r.tags.includes("negative"))
      .map((r) => {
        const own = r.stepTags.at(-1).slice(0, -2), ending = ["converb", "repeated"];
        return {
          ...r, before: word, tags: [...r.tags.slice(0, -2), ...ending], steps: stem === word ? r.steps : [...r.steps, word],
          stepTags: [...r.stepTags.slice(0, -1), ...(stem === word ? [[...own, ...ending]] : [own, ending])],
        };
      }));
    const plain = said.map((r) => ({
      ...r, before: word, tags: [...r.tags, "repeated"], stepTags: [...r.stepTags.slice(0, -1), [...r.stepTags.at(-1), "repeated"]],
    }));
    return said.length && !said[0].tags.length ? [...plain, ...verbs] : [...verbs, ...plain];
  }

  // A word and its echo in پ or م: چاي-پاي is "tea and such", and ئات-پاتلىرى "his horses and such".
  const ECHOES = new Set(["noun", "adjective", "adverb", "conjunction"]);
  function echoed(first, last) {
    if (first.length < 3 || !/^[پم]/.test(last) || first[0] === last[0] || last[1] !== first[1]) return [];
    return readWord(first[0] + last.slice(1))
      .filter((r) => r.stem === first && ECHOES.has(r.pos) && r.meanings.length && !r.tags.includes("old-spelling"))
      .map((r) => ({
        ...r, before: first, tags: ["and-such", ...r.tags], stepTags: [["and-such", ...r.stepTags[0]], ...r.stepTags.slice(1)],
      }));
  }

  // Two parts that make one form: كەلدى-يۇ is كەلدىيۇ "came, but", and كىرە-كىرمەيلا,
  // the verb and then its negative, is "had hardly entered".
  function together(parts) {
    if (parts.length !== 2) return [];
    const [first, last] = parts.map((part) => rewrite(part, "arabic"));
    if (Object.hasOwn(grammar.afterHyphen, last)) return readWord(first + last)
      .filter((r) => r.tags.at(-1) === grammar.afterHyphen[last] && !r.tags.includes("imperative"))
      .map((r) => ({ ...r, before: "" }));
    if (first === last) {
      // "Towards" is never said twice, but "looking" is.
      const said = readWord(parts[1]), after = (r) => r.pos === "postposition";
      return saidTwice(first, [...said.filter((r) => !after(r)), ...said.filter(after)]);
    }
    const such = echoed(first, last);
    if (such.length) return such;
    if (!first || !last.startsWith(first.slice(0, -1))) return [];
    return readWord(last).filter((r) => {
      const at = r.stepTags.findIndex((tags) => tags.includes("negative"));
      return at > 0 && r.tags.includes("converb") && ["", "ا", "ە"].some((vowel) => r.steps[at - 1] + vowel === first);
    }).map((r) => ({
      ...r, before: first, tags: [...r.tags, "no-sooner"],
      stepTags: [...r.stepTags.slice(0, -1), [...r.stepTags.at(-1), "no-sooner"]],
    }));
  }

  /** كېلىدىغان-كەلمەيدىغان: a verb and then its negative, coming or not. */
  const isOrNot = (parts, r) => parts.length === 1 && r.pos === "verb" && r.tags.includes("negative") && readWord(parts[0]).some((one) => one.stem === r.stem && !one.tags.includes("negative"));

  /** With `standardOnly`, no old spellings are tried. */
  function analyzeWord(word, standardOnly = false) {
    const parts = trim(word).split(HYPHENS);
    const pairs = parts.length > 1 ? [...readWord(parts.join(" ")).map((r) => ({ ...r, before: "" })), ...together(parts)] : [];
    if (pairs.some((r) => r.tags.includes("repeated") || r.tags.includes("and-such"))) return pairs;
    const last = parts.pop();
    if (!parts.every((part) => /^\p{N}+$/u.test(part) || readWord(part).length)) return pairs;
    const before = parts.map((part) => rewrite(part, "arabic")).join("-");
    const readings = (/^[0-9]/.test(last) ? readNumber(last) : readWord(last, standardOnly))
      .map((r) => ({ ...r, before: [before, r.before].filter(Boolean).join("-") })).map((r) => (isOrNot(parts, r) ? {
        ...r, tags: [...r.tags, "or-not"], stepTags: [...r.stepTags.slice(0, -1), [...r.stepTags.at(-1), "or-not"]],
      } : r));
    // After a hyphen دە is the particle (چۈشتى-دە), not "say!".
    const particle = (r) => parts.length > 0 && r.pos === "particle";
    return [...pairs, ...readings.filter(particle), ...readings.filter((r) => !particle(r))];
  }

  /** Every spelling one letter away, with 1 for a slip that is easily made and 2 for any other. */
  function slips(code) {
    const out = new Map();
    const add = (text, cost) => text !== code && out.set(text, Math.min(cost, out.get(text) ?? cost));
    for (let i = 0; i <= code.length; i++) {
      const start = code.slice(0, i), ch = code[i] ?? "", rest = code.slice(i + 1), before = code[i - 1] ?? "";
      for (const letter of alphabet) {
        if (ch) add(start + letter + rest, grammar.confused.some((group) => group.includes(ch) && group.includes(letter)) ? 1 : 2);
        add(start + letter + ch + rest, letter === before || letter === ch || letter === "i" ? 1 : 2);
      }
      if (ch) add(start + rest, ch === before || ch === "i" ? 1 : 2);
      if (rest) add(start + rest[0] + ch + rest.slice(1), 1); // two letters swapped
    }
    return out;
  }

  /** Every spelling two easily made slips away. */
  function twoSlips(once) {
    const out = new Map();
    for (const [text, cost] of once) if (cost === 1) for (const [further, more] of slips(text)) if (more === 1 && !once.has(further)) out.set(further, 2);
    return out;
  }

  /** What a word may be that has lost its space or hyphen: ياردەم قىلدى for ياردەمقىلدى, and بىر-بىرىگە for بىربىرىگە. */
  function apart(code) {
    const listed = [], pairs = [];
    for (let i = 2; i <= code.length - 2; i++) {
      const first = decode(code.slice(0, i)), then = decode(code.slice(i));
      for (const sign of ["-", " "]) {
        const text = first + sign + then, found = analyze(text).find((r) => r.meanings.length && !r.tags.includes("old-spelling") && !/^[- ]|[- ]$/.test(r.stem) && (r.stem.includes(sign) || r.tags.includes("repeated")));
        if (found) listed.push([text, distance(found) - (commonness.get(`${found.pos}|${found.stem}`) ?? 0)]);
      }
      if ((i < 3 && code.slice(0, i) !== "bu") || i > code.length - 3) continue;
      const two = [first, then].map((word) => readWord(word).find((r) => r.meanings.length && !r.tags.includes("old-spelling")));
      if (two.every(Boolean)) pairs.push([`${first} ${then}`, distance(two[0]) + distance(two[1]) - (commonness.get(`${two[0].pos}|${two[0].stem}`) ?? 0) - (commonness.get(`${two[1].pos}|${two[1].stem}`) ?? 0)]);
    }
    const likeliest = (found) => found.sort((a, b) => a[1] - b[1] || (a[0] < b[0] ? -1 : 1)).map(([text]) => text);
    return { listed: likeliest(listed), pairs: likeliest(pairs) };
  }

  /**
   * Known words one letter away from a word that cannot be read, likeliest first:
   * for كامىر, كامېر; or its parts, if they were typed as one. Nothing for a word that can be read.
   */
  function suggest(word, most = 5) {
    most = Math.max(0, most);
    const code = [...candidates(word)].flat()[0] ?? "";
    if (!most || code.length < 3 || code.length > LONGEST || analyze(word).length) return [];
    const once = slips(code), scores = new Map();
    const weigh = (costs) => {
      for (const r of readingsOf([...costs.keys()])) {
        if (!r.meanings.length || r.tags.includes("old-spelling")) continue;
        const text = r.steps.at(-1);
        const score = 4 * costs.get(encode(open(text))) + 2 * distance(r) - (commonness.get(`${r.pos}|${r.stem}`) ?? 0);
        if (!(scores.get(text) <= score)) scores.set(text, score);
      }
    };
    weigh(once);
    const { listed, pairs } = apart(code);
    if (!scores.size && !listed.length && code.length >= 6 && code.length <= 20) weigh(twoSlips(once));
    const near = [...scores].sort((a, b) => a[1] - b[1] || (a[0] < b[0] ? -1 : 1)).map(([text]) => text);
    return [...new Set([...listed, ...near, ...(near.length || listed.length ? [] : pairs)])].slice(0, most);
  }

  // How many words the longest entry has that begins with a word.
  const phraseLength = new Map();
  for (const parts of words.map((w) => w.code.split(" ")).filter((parts) => parts.length > 1))
    phraseLength.set(parts[0], Math.max(parts.length, phraseLength.get(parts[0]) ?? 0));
  const mostWords = Math.max(1, ...phraseLength.values());

  // The first word of an idiom may change. One listed with "his" is said of anyone: كۆزۈم يەتتى "I was
  // convinced" is كۆزى يەتمەك. And مۇ or لا may follow it: گەپمۇ قىلمىدى "did not even speak" is گەپ قىلماق.
  const owned = new RegExp(grammar.idioms.find), { owners } = grammar.idioms;
  const particles = Object.entries(grammar.idioms.particles);
  /** The word as an entry of several words begins with it, and the tags of what is changed. */
  function asListed(code) {
    for (const [particle, tag] of [["", ""], ...particles]) {
      if (!code.endsWith(particle)) continue;
      const word = code.slice(0, code.length - particle.length), own = tag ? [tag] : [];
      // A last a or e is weakened before these: ئېسىگە, ئېسىگىمۇ.
      for (const listed of tag && word.endsWith("i") ? [word, word.slice(0, -1) + "e", word.slice(0, -1) + "a"] : [word]) {
        if (tag && phraseLength.has(listed)) return { listed, tags: own };
        const match = listed.match(owned);
        if (!match || !(match[1] || match[2])) continue;
        const his = `${listed.slice(0, match.index)}i${match[3] ?? ""}`;
        // ئىشىكنىڭ ئاچقۇچى is the key of the door, no "your opening the door".
        if (!match[3] && phraseLength.has(his) && readWord(decode(his))[0]?.tags.join() === "accusative") continue;
        if (phraseLength.has(his)) return { listed: his, tags: [...(match[1] ? ["plural"] : []), owners[match[2]] ?? "his-her-its-their", ...own] };
      }
    }
    return null;
  }
  function readChanged(said) {
    for (const code of [...candidates(said)].flat()) {
      const first = code.split(" ")[0], found = first !== code && asListed(first);
      if (!found) continue;
      const typed = decode(first), listed = decode(found.listed);
      const readings = readWord(listed + decode(code.slice(first.length)))
        .filter((r) => r.pos === "verb" && r.stem.startsWith(listed + " ") && !r.tags.includes("old-spelling"));
      if (readings.length) return readings.map((r) => ({
        ...r, before: "", tags: [...found.tags, ...r.tags], steps: r.steps.map((step) => typed + step.slice(listed.length)),
        stepTags: [[...found.tags, ...r.stepTags[0]], ...r.stepTags.slice(1)],
      }));
    }
    return [];
  }

  /**
   * The words of a text in order, each with its place and its readings. Words that
   * are one entry together, such as ياردەم بەردى, come as one. So do the pieces of a word
   * split at the end of a line, كىتاب-⏎لار, or by a stray space, such as قالغا ن, if one
   * of them means nothing alone,
   * and the words of a number, such as مىڭ توققۇز يۈز.
   */
  function analyzeText(text) {
    const found = [...text.matchAll(IN_TEXT)].map((m) => ({ start: m.index, end: m.index + m[0].length }));
    const latin = latinOf(text);
    // In the alphabet of the whole text first, then in any other.
    const known = new Map();
    const read = (words) => known.get(words) ?? (known.set(words, readAnew(words)), known.get(words));
    const readAnew = (words) => {
      const readings = latin !== "latin" && /[a-z]/i.test(words) ? analyzeWord(rewrite(words, "arabic", latin)) : [];
      return readings.length ? readings : analyzeWord(words);
    };
    // Pieces are only joined into a word in standard spelling.
    const whole = new Map();
    const joined = (word) => whole.get(word) ?? (whole.set(word, analyzeWord(word, true)), whole.get(word));
    const { ones, zeros, values } = grammar.numbers;
    const isNumeral = (r) => r.pos === "numeral" && Object.hasOwn(values, r.stem);
    const wordAt = (i) => text.slice(found[i].start, found[i].end);
    // بىر يۈز is "one face" and ئىككى يۈزى "both sides of it", not 100 and 200.
    const isFace = (r) => r.lemma === `${ones[1]} ${zeros[2]}` || (r.lemma.endsWith(zeros[2]) && r.tags.includes("his-her-its-their"));
    /** The longest number in several words that begins with this one. */
    const numberAt = (i) => {
      let last = i;
      while (last + 1 < found.length && !text.slice(found[last].end, found[last + 1].start).trim()
        && read(wordAt(last)).some((r) => isNumeral(r) && !r.tags.length) && read(wordAt(last + 1)).some(isNumeral)) last++;
      for (; last > i; last--) {
        const said = text.slice(found[i].start, found[last].end);
        const entry = read(said);
        const readings = (entry.length ? entry : readSpokenNumber(latin !== "latin" ? rewrite(said, "arabic", latin) : said))
          .filter((r) => r.pos === "numeral" && !isFace(r));
        if (readings.length) return { last, text: said, start: found[i].start, readings };
      }
    };
    /** The longest entry of several words that begins with this one. */
    const phraseAt = (i) => {
      const most = Math.max(...[...candidates(wordAt(i))].flat().map((code) => phraseLength.get(code) ?? phraseLength.get(asListed(code)?.listed) ?? 1), 1);
      let last = i;
      while (last + 1 < Math.min(found.length, i + most) && !text.slice(found[last].end, found[last + 1].start).trim()) last++;
      for (; last > i; last--) {
        const said = text.slice(found[i].start, found[last].end), entry = read(said);
        const readings = entry.length ? entry : readChanged(latin !== "latin" ? rewrite(said, "arabic", latin) : said);
        if (readings.length) return { last, text: said, readings };
      }
    };
    const out = [];
    /** Whether something is given here, not gone to: پۇلنى مەكتەپكە بېرىۋاتىدۇ is no "going to school". */
    const isGiving = ({ last, readings }, at) => {
      const { told, meant } = grammar.beside.going, before = out.at(-1);
      return before?.readings[0]?.tags.at(-1) === "accusative" && readings[0].tags.at(-1) !== "and-then" && readings[0].stem.endsWith(` ${meant}`)
        && !text.slice(before.start + before.text.length, found[at].start).trim() && read(wordAt(last)).some((one) => one.stem === told && one.pos === "verb");
    };
    for (let i = 0; i < found.length; i++) {
      const { start, end } = found[i], next = found[i + 1];
      const word = wordAt(i), several = next && (numberAt(i) ?? phraseAt(i));
      if (several && !isGiving(several, i)) {
        out.push({ text: several.text, start, readings: several.readings });
        i = several.last;
        continue;
      }
      const gap = next ? text.slice(end, next.start) : "", rest = next && wordAt(i + 1);
      if (LINE_END.test(gap) || HALVED.test(gap) || SPACED.test(gap)) {
        const pair = read(`${word}-${rest}`); // چوڭ-⏎كىچىك and چوڭ - كىچىك keep the hyphen
        const readings = pair.length && (!pair[0].before || ["no-sooner", "repeated", "and-such"].some((tag) => pair[0].tags.includes(tag))) ? pair
          : LINE_END.test(gap) || (HALVED.test(gap) && !(read(word).length && read(rest).length)) ? read(word + rest) : [];
        if (readings[0]?.meanings.length && !readings[0].tags.includes("old-spelling")) {
          // ئۈچ - تۆت يۈز is "three or four hundred".
          const third = readings[0].pos === "numeral" && found[i + 2], more = third && !text.slice(next.end, third.start).trim()
            ? read(`${word}-${rest} ${wordAt(i + 2)}`).filter((r) => r.pos === "numeral") : [];
          if (more.length) {
            out.push({ text: text.slice(start, third.end), start, readings: more });
            i += 2;
            continue;
          }
          out.push({ text: text.slice(start, next.end), start, readings });
          i++;
          continue;
        }
      }
      if (next && next.start === end + 1 && /\s/.test(gap) && next.end - start > 4) {
        if (ARABIC.test(word) && ARABIC.test(rest) && !(read(word).length && read(rest).length)) {
          const readings = joined(word + rest);
          if (readings[0]?.meanings.length && !readings[0].tags.includes("old-spelling")) {
            out.push({ text: text.slice(start, next.end), start, readings });
            i++;
            continue;
          }
        }
      }
      out.push({ text: word, start, readings: read(word) });
    }
    return inSense(text, besideOthers(text, out));
  }

  /** The words of a text with the reading first that the words around ask for: ماڭا كىتابنى بېرىپ is about giving, not going. */
  function besideOthers(text, found) {
    const { withObject, within, persons, owners, orders, states, whose, after, named, going, thrown } = grammar.beside, out = [...found];
    const isPlainGap = (i) => !text.slice(out[i].start + out[i].text.length, out[i + 1].start).trim();
    const endsIn = (reading, tag) => reading?.tags.at(-1) === tag;
    for (let i = 1; i < out.length; i++) {
      const { text: word, start, readings } = out[i], top = readings[0], before = out[i - 1].readings[0];
      if (readings.length < 2 || !isPlainGap(i - 1)) continue;
      const first = (chosen) => chosen && (out[i] = { text: word, start, readings: [chosen, ...readings.filter((one) => one !== chosen)] });
      const isSaid = (one) => one.pos === "verb" && persons.includes(one.tags.at(-1));
      // "Somebody's front", not "took".
      if (endsIn(before, "genitive") && isSaid(top)) first(readings.find((one) => one.pos !== "verb" && one.tags.some((tag) => owners.includes(tag))));
      // What ends a sentence after its object, or after "washed and", is a verb.
      if ((endsIn(before, "accusative") || (before?.pos === "verb" && endsIn(before, "and-then"))) && top.pos !== "verb" && /^\s*([.!?؟…\n]|$)/.test(text.slice(start + word.length))) first(readings.find((one) => isSaid(one) && Object.values(withObject).includes(one.stem)) ?? readings.find(isSaid));
      const ends = /^\s*([.!?؟…\n]|$)/.test(text.slice(start + word.length)), isOwned = before?.pos === "noun" && owners.includes(before.tags.at(-1));
      // "Drink water", not "the inside of water"; "he is sick", not "that illness"; "my name is Alim".
      if (ends && top.pos === "noun" && before?.pos === "noun" && !before.tags.length) first(readings.find((one) => orders.includes(one.stem) && one.pos === "verb" && one.tags.join() === "imperative,2sg-polite"));
      if (top.pos === "noun" && states.includes(top.stem) && !top.tags.length && (isOwned || ["adverb", "postposition"].includes(before?.pos) || (before?.stem === "ۋە" && out[i - 2]?.readings[0]?.pos === "adjective") || (before?.pos === "pronoun" && whose.includes(before.stem) && !before.tags.length)) && (ends || (i + 1 < out.length && isPlainGap(i) && after.includes(out[i + 1].readings[0]?.stem)))) first(readings.find((one) => one.pos === "adjective" && one.stem === top.stem));
      if (((isOwned && before.stem === named) || before?.stem.endsWith(" ئىسمىم")) && top.pos === "noun") first(readings.find((one) => one.pos === "name" && !one.tags.length));
      // بازارغا بېرىۋاتىمەن is "going", though it may as well be "giving".
      if (top.stem === going.told && top.tags[0] === "progressive" && endsIn(before, "dative") && (going.places.includes(before.stem) || before.stem.endsWith(going.building))) first(readings.find((one) => one.stem === going.meant));
      // توپنى ئۇرۇشنى is "to hit", not "the war", and ماشىنىنى يۇغان "who washed", not "big": what has an object is a verb.
      if (endsIn(before, "accusative") && top.pos !== "verb") {
        if (top.stem.endsWith("ش")) first(readings.find((one) => one.pos === "verb" && one.tags[0] === "verbal-noun" && one.tags.slice(1).join() === top.tags.join()));
        else if (top.tags.includes("old-spelling")) first(readings.find((one) => one.pos === "verb" && one.tags.join() === "participle,past"));
      }
      // ماڭا ئىشىنىڭ is "believe me": "of his work" ends no sentence.
      if (ends && endsIn(before, "dative") && endsIn(top, "genitive")) first(readings.find(isSaid));
      // A ball is thrown, توپنى ئېتىۋاتىدۇ, not done.
      if (out[i].readings[0].stem === thrown.told && thrown.things.includes(before?.stem)) first(readings.find((one) => one.pos === "verb" && one.stem === thrown.meant));
      const now = out[i].readings[0], other = now.pos === "verb" && Object.hasOwn(withObject, now.stem) ? withObject[now.stem] : undefined;
      for (let k = i - 1; other && k >= Math.max(0, i - within) && isPlainGap(k); k--) {
        const earlier = out[k].readings[0];
        if (endsIn(earlier, "accusative")) first(out[i].readings.find((one) => one.pos === "verb" && one.stem === other));
        if (endsIn(earlier, "accusative") || earlier?.pos === "verb") break;
      }
    }
    return out;
  }

  /** The words of a text with the sense first that the words beside them ask for: "month" in ئۈچ ئاي, not "moon". */
  function inSense(text, out) {
    const isPlainGap = (i) => !text.slice(out[i].start + out[i].text.length, out[i + 1].start).trim();
    const isIn = (stems, one) => one && (stems.includes(one.stem) || (one.pos === "numeral" && stems.includes("#")));
    for (const [i, { text: word, start, readings }] of out.entries()) {
      for (const { word: meant, means, bare, any, before, ending, back = 1, after, all, own, owned, unless, without, has, over, not, moved, free } of grammar.beside.senses) {
        const chosen = readings.find((one) => (meant === "name|*" ? one.pos === "name" && (!over || readings[0].pos === over) && !not?.includes(one.stem) : `${one.pos}|${one.stem}` === meant) && (!one.tags.length || (!bare && (any || one === readings[0])))), at = chosen?.meanings.findIndex((meaning) => meaning.includes(means)) ?? -1;
        if (at < 0) continue;
        // "That girl" is ئۇ قىزنى, but ئۇ قىزىنى is "he … his daughter".
        const isBefore = after && i + 1 < out.length && isPlainGap(i) && isIn(after, out[i + 1].readings[0]) && !(free && out[i + 1].readings[0].tags.some((tag) => grammar.beside.owners.includes(tag)));
        if ((all && !isBefore) || chosen.tags.includes(without) || (has && !chosen.tags.includes(has))) continue;
        let fits = own === chosen.tags.join() || (owned && chosen.tags.some((tag) => grammar.beside.owners.includes(tag))) || (!all && isBefore);
        for (let k = i - 1; !fits && (before || ending) && k >= Math.max(0, i - back) && isPlainGap(k); k--) {
          const one = out[k].readings[0];
          // كىتابنى كۇتۇپخانىغا بېرىڭ gives the book to the library.
          if (moved && k > 0 && isPlainGap(k - 1) && out[k - 1].readings[0]?.tags.at(-1) === moved) continue;
          fits = one && (one.pos !== "verb" || ["and-then", "in-order-to", "conditional", "past"].includes(ending)) && !unless?.includes(one.stem) && (!before || isIn(before, one)) && (!ending || one.tags.at(-1) === ending || (ending === "conditional" && one.tags.includes(ending)));
        }
        if (!fits) continue;
        const { meanings } = chosen;
        out[i] = { text: word, start, readings: [{ ...chosen, meanings: [meanings[at], ...meanings.filter((_, k) => k !== at)] }, ...readings.filter((one) => one !== chosen)] };
        break;
      }
    }
    return out;
  }

  /** The last spoken word of a number: 40 → قىرىق, 1200 → يۈز. */
  function spokenEnd(digits) {
    const { ones, tens, zeros } = grammar.numbers;
    const [, last, end] = digits.match(/([1-9]?)(0*)$/);
    if (!last || !end) return ones[last || 0];
    return end.length === 1 ? tens[last] : zeros[end.length];
  }

  /** What a number in words is worth (two hundred and one: 201), or 0 if the words are not one number. */
  function worth(names, values) {
    let total = 0, part = 0, scale = Infinity;
    for (const [i, name] of names.entries()) {
      const value = Object.hasOwn(values, name) ? values[name] : 0;
      if (!value || (value >= 100 && !part && i > 0)) return 0;
      if (value >= 1000) {
        if (value >= scale) return 0;
        total += (part || 1) * value;
        [part, scale] = [0, value];
      } else if (value === 100) {
        if (part > 9) return 0;
        part = (part || 1) * 100;
      } else {
        const last = part % 100;
        if (last && (value > 9 || last % 10)) return 0;
        part += value;
      }
    }
    return total + part;
  }

  /** A number as it is said: 1984 is مىڭ توققۇز يۈز سەكسەن تۆت. */
  function spell(number) {
    const { ones, tens, zeros } = grammar.numbers;
    const below1000 = (n) => [n >= 200 && ones[Math.floor(n / 100)], n >= 100 && zeros[2],
      n % 100 >= 10 && tens[Math.floor(n / 10) % 10], n % 10 && ones[n % 10]];
    const millions = Math.floor(number / 1000000), thousands = Math.floor(number / 1000) % 1000;
    return [...below1000(millions), millions && zeros[6], ...(thousands > 1 ? below1000(thousands) : []),
      thousands && zeros[3], ...below1000(number % 1000)].filter(Boolean).join(" ");
  }

  /** A number in several words, with endings on the last: يىگىرمە بىرىنچى. */
  function readSpokenNumber(word) {
    const names = trim(word).split(/ +/);
    if (names.length < 2) return [];
    const { values } = grammar.numbers;
    const numerals = (name) => readWord(name).filter((r) => r.pos === "numeral" && Object.hasOwn(values, r.stem) && !r.tags.includes("old-spelling"));
    const last = numerals(names.pop());
    const before = names.map((name) => numerals(name).find((r) => !r.tags.length)?.stem);
    if (before.includes(undefined)) return [];
    const start = before.join(" ") + " ";
    return last.flatMap((r) => {
      const value = worth([...before, r.stem], values), lemma = start + r.stem;
      return value ? [{ ...r, ...inWords(lemma, String(value)), before: "", steps: r.steps.map((step) => start + step) }] : [];
    });
  }

  const inWords = (lemma, meaning) => {
    // A pair such as ئاتا-ئانا is written one part at a time, and the year in 1990-يىلى in digits.
    const written = (script) => lemma.split("-").map((part) => /^[0-9]+$/.test(part) || encode(part) === null ? part : write(encode(part), script)).join("-");
    return { pos: "numeral", lemma, latin: written("latin"), ipa: written("ipa"), stem: lemma, meanings: [meaning.replace(/([a-z])=+/g, "$1")], uncertain: false };
  };

  /** The entry for an English number, in digits (21, 21st) or in several words. */
  function searchNumber(english) {
    const { english: values, ordinals } = grammar.numbers;
    const digits = english.trim().match(/^([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(st|nd|rd|th)?$/i);
    let number, ordinal;
    if (digits) {
      const plain = digits[1].replaceAll(",", "").replace(/^0+/, "");
      [number, ordinal] = [plain.length > 9 ? 0 : Number(plain), Boolean(digits[2])];
    } else {
      const names = bare(english).split(" ").filter((name, i, all) => name !== "and" || i === 0 || i === all.length - 1);
      const last = names.pop();
      const cardinal = Object.hasOwn(ordinals, last) ? ordinals[last] : last.replace(/ieth$/, "y").replace(/th$/, "");
      ordinal = cardinal !== last;
      number = names.length || last.endsWith("ieth") ? worth([...names, cardinal], values) : 0;
    }
    if (!number) return [];
    const names = spell(number).split(" ");
    if (ordinal) names.push(decline(names.pop(), ["ordinal"])[0]);
    const said = names.join(" "), known = words.filter((w) => !w.lemma && w.stem === said && ["numeral", "adjective"].includes(w.pos));
    if (known.length) return known.map(describe);
    return [ordinal ? { ...inWords(said, nth(number)), pos: "adjective" } : inWords(said, `${number}`)];
  }

  /** 1st, 2nd, 11th. */
  const nth = (number) => number + (number % 100 > 10 && number % 100 < 14 ? "th" : ["th", "st", "nd", "rd"][number % 10] ?? "th");

  /** What an English number is worth, in digits or words; 0 if it is none. */
  const count = (said) => /^[0-9]{1,9}$/.test(said) ? Number(said)
    : worth(said.split(" ").filter((name) => name !== "and"), grammar.numbers.english);

  /** So many of something: ten minutes, two hours ago, three days later, twenty years old. */
  function searchCounted(phrase) {
    const { amounts, counted, plurals, around } = grammar.numbers, all = phrase.split(" ");
    // "In two days" and "after two days" are ئىككى كۈندىن كېيىن, "every two days" ھەر ئىككى كۈندە.
    if (Object.hasOwn(around, all[0])) {
      const [tag, before, after] = around[all[0]], span = all.length > 2 && grammar.english.spans.includes(all.at(-1)) && !Object.hasOwn(around, all[1]) ? searchCounted(all.slice(1).join(" ")) : undefined;
      return span && inWords([before, tag ? endedLast(span.lemma, tag) : span.lemma, after].filter(Boolean).join(" "), `${all[0]} ${span.meanings[0]}`);
    }
    let size = all.length - 1;
    while (size && (all[size - 1] === "and" || !count(all.slice(0, size).join(" ")))) size--;
    if (!size) return undefined;
    const number = count(all.slice(0, size).join(" ")), rest = all.slice(size).join(" "), meaning = `${number} ${rest}`;
    if (/^(next|last|this|every) /.test(rest)) return undefined;
    if (/^years? old$/.test(rest)) return inWords(`${spell(number)} ${amounts.old}`, meaning);
    const [, thing, when] = rest.match(/^(.+?)(?: (ago|later))?$/);
    const last = thing.split(" ").at(-1);
    if (number > 1 && !Object.hasOwn(counted, last) && !last.endsWith("s") && !plurals.includes(last)) return undefined;
    // "Cars", then "fast cars" and "big red cars".
    let lemma, names = [], head = thing;
    while (!lemma) {
      const noun = isKnown(head) && !Object.hasOwn(counted, head) ? searchPhrase(`the ${head}`, head)[0] : undefined;
      lemma = Object.hasOwn(counted, head) ? counted[head] : noun?.pos === "noun" && encode(noun.lemma) ? noun.lemma : undefined;
      if (lemma) break;
      const space = head.indexOf(" "), word = head.slice(0, Math.max(space, 0));
      const quality = space > 0 && names.length < 2 && isKnown(word) ? searchPhrase(word, word)[0] : undefined;
      if (quality?.pos !== "adjective") return undefined;
      names.push(quality.lemma);
      head = head.slice(space + 1);
    }
    const said = when === "later" ? decline(lemma, ["ablative"])[0] : lemma;
    return said && inWords([spell(number), ...names, said, ...(when ? [amounts[when]] : [])].join(" "), meaning);
  }

  /** "These two books" is بۇ ئىككى كىتاب. */
  const pointed = (entry, word) => !Object.hasOwn(grammar.numbers.pointing, word ?? "") || !entry.lemma.includes(" ") ? entry
    : inWords(`${grammar.numbers.pointing[word]} ${entry.lemma}`, `${word} ${entry.meanings[0]}`);

  /** Some words with an ending on the last. */
  const endedLast = (said, tag) => { const names = said.split(" "); return [...names.slice(0, -1), decline(names.at(-1), [tag])[0]].join(" "); };

  /** When something is, "at nine", "from nine to five", "in 1990" and "in May", and "how many books are there". */
  /** A day of the year: "May 5" is 5-ماي, and "on the fifth of May" 5-ماي كۈنى. */
  function dated(all, at) {
    const { timed: { months, day, year }, told: { persons } } = grammar.english, { ordinals } = grammar.numbers;
    /** The day of the month that begins here, and whether it is said as "fifth". */
    const dayAt = (from) => {
      for (const size of [2, 1]) {
        const names = all.slice(from, from + size), last = names.at(-1) ?? "", digits = size === 1 && last.match(/^([0-9]{1,2})(st|nd|rd|th)?$/);
        const cardinal = Object.hasOwn(ordinals, last) ? ordinals[last] : last.replace(/ieth$/, "y").replace(/th$/, "");
        const number = names.length < size ? 0 : digits ? Number(digits[1]) : cardinal !== last ? count([...names.slice(0, -1), cardinal].join(" ")) : 0;
        if (number > 0 && number < 32) return { number, size, isSaid: !digits };
      }
    };
    const isOn = all[at] === "on", from = at + (isOn ? 1 : 0), isThe = all[from] === "the";
    let month, number, end;
    if (Object.hasOwn(months, all[from] ?? "")) {
      if (Object.hasOwn(persons, all[from - 1] ?? "")) return undefined;
      const hasThe = all[from + 1] === "the", found = dayAt(from + (hasThe ? 2 : 1));
      if (!found || (found.isSaid && !hasThe)) return undefined;
      [month, number, end] = [all[from], found.number, from + (hasThe ? 2 : 1) + found.size];
    } else {
      const found = dayAt(from + (isThe ? 1 : 0)), next = from + (isThe ? 1 : 0) + (found?.size ?? 0), hasOf = all[next] === "of";
      if (!found || !Object.hasOwn(months, all[next + (hasOf ? 1 : 0)] ?? "") || (found.isSaid && !hasOf)) return undefined;
      [month, number, end] = [all[next + (hasOf ? 1 : 0)], found.number, next + (hasOf ? 2 : 1)];
    }
    const entries = [{ ...inWords(`${number}-${months[month]}${isOn ? ` ${day}` : ""}`, asSaid(all.slice(at, end))), pos: "noun", stem: months[month] }];
    if (/^(1[0-9]|20)[0-9][0-9]$/.test(all[end] ?? "")) entries.unshift({ ...inWords(`${all[end]}-${decline(year, ["his-her-its-their"])[0]}`, all[end++]), pos: "noun", stem: year });
    return { size: end - at, entries };
  }

  function timed(all, at) {
    const { timed: rules, skip, times, having, told: { persons } } = grammar.english, { hour } = grammar.numbers.amounts, small = all[at];
    const made = (lemma, end, pos, stem) => ({ ...inWords(lemma, asSaid(all.slice(at, end))), pos, ...(stem && { stem }) });
    if (small === "how" && Object.hasOwn(rules.howMany, all[at + 1] ?? "")) {
      const thing = at + 2 < all.length && !skip.includes(all[at + 2]) ? nounAt(all, at + 2, false) : undefined, next = at + 2 + (thing?.size ?? 0);
      const who = ["do", "does", "did"].includes(all[next]) && all[next + 2] === "have" && Object.hasOwn(persons, all[next + 1]) ? all[next + 1] : undefined, end = next + (who ? 3 : 2);
      if (!thing || !(who || (["are", "is", "were", "was"].includes(all[next]) && all[next + 1] === "there")) || (end < all.length && !skip.includes(all[end]) && !times.includes(all[end]))) return undefined;
      const lemma = who ? decline(thing.entry.stem, [having.owners[who]])[0] : thing.entry.lemma;
      return lemma && { size: end - at, entries: [made([rules.howMany[all[at + 1]], lemma, having.yes, ["did", "were", "was"].includes(all[next]) && having.past].filter(Boolean).join(" "), end, "noun", thing.entry.stem)] };
    }
    // "How big is your house" asks for a size: قانچە چوڭ.
    if (small === "how" && (["is", "are", "was", "were"].includes(all[at + 2]) || all.length === 2) && !skip.includes(all[at + 1] ?? "is") && !isKnown(`how ${all[at + 1]}`)) {
      const size = searchPhrase(all[at + 1], all[at + 1])[0];
      return size?.pos === "adjective" ? { size: 2, entries: [made(`${rules.howSo} ${size.lemma}`, at + 2, "adjective", size.stem)] } : undefined;
    }
    // "Three times a week" is ھەپتىدە ئۈچ قېتىم.
    const often = ["once", "twice"].includes(small) ? at + 1 : [2, 3].map((size) => at + size).find((end) => all[end - 1] === "times");
    if (often && rules.often.per.includes(all[often]) && Object.hasOwn(rules.often.spans, all[often + 1] ?? "")) {
      const number = small === "once" ? 1 : small === "twice" ? 2 : count(all.slice(at, often - 1).join(" ")), span = rules.often.spans[all[often + 1]];
      if (number > 0) return { size: often + 2 - at, entries: [made(`${decline(span, ["locative"])[0]} ${spell(number)} ${rules.often.time}`, often + 2, "adverb", span)] };
    }
    if (!Object.hasOwn(rules.ends, small)) return undefined;
    const stops = (next) => next >= all.length || skip.includes(all[next]) || times.includes(all[next]);
    const after = (tag, lemma) => tag && [lemma, rules.after[small]].filter(Boolean).join(" ");
    const tag = rules.ends[small], word = all[at + 1] ?? "";
    if (word === "may" && stops(at + 2) && !Object.hasOwn(persons, all[at + 2] ?? "")) return { size: 2, entries: [made(after(tag, decline(rules.may, [tag])[0]), at + 2, "noun", rules.may)] };
    if (/^(1[0-9]|20)[0-9][0-9]$/.test(word) && small !== "at" && stops(at + 2)) {
      const own = ["his-her-its-their", ...(small === "in" ? [] : [tag])];
      return { size: 2, entries: [made(after(tag, `${word}-${decline(rules.year, own)[0]}`), at + 2, "noun", rules.year)] };
    }
    if (small === "in") return undefined;
    /** The clock time that begins here: how many words, and what is said. */
    const clock = (from) => {
      for (let size = Math.min(4, all.length - from); size > 0; size--) {
        const text = all.slice(from, from + size).join(" ");
        if (!stops(from + size) || / (past|to) /.test(text)) continue;
        const said = searchTime(text)?.lemma, number = said ? 0 : count(text);
        if (said || (size === 1 && number > 0 && number < 13)) return { end: from + size, said: said ?? spell(number), isBare: !said };
      }
    };
    const time = clock(at + 1), until = small === "from" && time && rules.to.includes(all[time.end]) ? clock(time.end + 1) : undefined;
    if (!time || (time.isBare && !until && !rules.alone.includes(small))) return undefined;
    const first = made(after(tag, endedLast((time.isBare && !until ? `${hour} ` : "") + time.said, tag)), time.end, "numeral");
    if (!until) return { size: time.end - at, entries: [first] };
    return { size: until.end - at, entries: [first, { ...inWords(endedLast(until.said, "up-to"), asSaid(all.slice(time.end, until.end))), pos: "numeral" }] };
  }

  /** "As tall as my father", ئاتامدەك ئېگىز. */
  function likened(all, at) {
    const { likened: { whom, not }, owners, skip, times } = grammar.english, word = all[at + 1];
    if (all[at] !== "as" || all[at + 2] !== "as" || at + 3 >= all.length || skip.includes(word) || not.includes(word)) return undefined;
    const quality = searchPhrase(word, word)[0], stops = (next) => next >= all.length || skip.includes(all[next]) || times.includes(all[next]);
    if (!["adjective", "adverb"].includes(quality?.pos)) return undefined;
    let next = at + 3, lemma, pos = "pronoun", stem;
    if (Object.hasOwn(whom, all[next]) && stops(next + 1)) lemma = whom[all[next++]];
    else {
      const owner = Object.hasOwn(owners, all[next]) ? owners[all[next]] : undefined, from = owner || ["a", "an", "the"].includes(all[next]) ? next + 1 : next;
      const thing = from < all.length && !skip.includes(all[from]) ? nounAt(all, from, false) : undefined;
      next = from + (thing?.size ?? 0);
      if (!thing || !stops(next)) return undefined;
      lemma = decline(thing.entry.stem, [thing.isPlural && "plural", owner, "like"].filter(Boolean))[0];
      ({ pos, stem } = thing.entry);
    }
    return lemma && { size: next - at, entries: [{ ...inWords(lemma, asSaid(all.slice(at + 2, next))), pos, stem: stem ?? lemma }, quality] };
  }

  /** An English time: five o'clock, 5:30, half past three, quarter to five, at ten past six, 5 pm. */
  function searchTime(text) {
    const { amounts } = grammar.numbers;
    const [, at, rest, half] = text.match(/^(at )?(.+?)(?: (am|a m|pm|p m))?$/) ?? [];
    if (!rest) return undefined;
    const day = half ? `${amounts[half.replace(" ", "")]} ` : "", tail = half ? ` ${half.replace(" ", "")}` : "";
    const [, before, side, after] = rest.match(/^(.+) (past|to) (.+)$/) ?? [];
    const [, exact, left] = rest.match(/^([0-9]{1,2}) ([0-5][0-9])$/) ?? rest.match(/^(.+) (thirty|o clock)$/) ?? [];
    const plain = before ?? exact ?? (half && rest);
    if (!plain) return undefined;
    const hour = count(after ?? plain), way = side ?? "past";
    let minutes = 0;
    if (before) {
      const spoken = before.replace(/ minutes?$/, "");
      minutes = before === "half" ? 30 : /^(a )?quarter$/.test(before) ? 15 : count(spoken);
      // "Two to three" is not a time.
      if (!minutes || minutes > (side === "to" ? 29 : 30) || (spoken === before && minutes % 5)) return undefined;
    } else if (left && left !== "o clock") minutes = left === "thirty" ? 30 : Number(left);
    if (!hour || hour > (half || before || left === "thirty" ? 12 : 24)) return undefined;
    const clock = `${day}${amounts.hour} `, digits = String(minutes).padStart(2, "0");
    // "At nine o'clock" is سائەت توققۇزدا.
    const whole = (said, meaning) => inWords(at ? endedLast(said, "locative") : said, (at ?? "") + meaning);
    if (!minutes) return whole(clock + spell(hour), half ? hour + tail : `${hour} o'clock`);
    if (minutes === 30) return whole(`${clock}${spell(hour)} ${amounts.half}`, before ? `half past ${hour}${tail}` : `${hour}:30${tail}`);
    const names = spell(hour).split(" ");
    names.push(decline(names.pop(), [way === "to" ? "dative" : "ablative"])[0]);
    const said = minutes === 15 ? amounts.quarter : `${spell(minutes)} ${amounts.minutes}`;
    const meaning = before ? `${minutes === 15 ? "quarter" : minutes} ${way} ${hour}` : `${hour}:${digits}`;
    return inWords(`${clock}${names.join(" ")} ${said} ${amounts[(at ?? "") + way]}`, (at ?? "") + meaning + tail);
  }

  /** An English time, share or percentage: five o'clock, half past three, two thirds, 10%. */
  function searchAmount(english) {
    const { english: values, ordinals, amounts } = grammar.numbers;
    const text = bare(english.replace(/%\s*$/, " percent"));
    const time = searchTime(text);
    if (time) return [time];
    const share = text.match(/^(.+) (percent|per cent)$/);
    if (share) {
      const number = count(share[1]);
      return number ? [inWords(`${spell(number)} ${amounts.percent}`, `${number}%`)] : [];
    }
    const [, over, under] = text.match(/^(.+) ([a-z]+)$/) ?? [];
    const top = under ? count(over) : 0;
    if (!top || (top > 1) !== under.endsWith("s")) return [];
    const part = top > 1 ? under.slice(0, -1) : under;
    const name = part === "quarter" ? "four" : Object.hasOwn(ordinals, part) ? ordinals[part] : part.replace(/ieth$/, "y").replace(/th$/, "");
    const bottom = name === part ? 0 : worth([name], values);
    if (bottom < 3 || top >= bottom) return [];
    const names = spell(bottom).split(" ");
    names.push(decline(names.pop(), ["ablative"])[0]);
    return [inWords(`${names.join(" ")} ${spell(top)}`, `${top}/${bottom}`)];
  }

  /** A number in digits with an ending (40تىن) or stuck to a word (1934يىلى). */
  function readNumber(word) {
    const [, number, rest] = word.match(/^([0-9]+(?:[.,][0-9]+)*)(.*)$/su);
    const { ones, tens } = grammar.numbers;
    const ending = rewrite(rest, "arabic").replace(/^ئ/, "");
    // Endings weaken the last vowel of يەتتە and ئالتە: 7دىن is read يەتتىدىن.
    // Not everyone matches the ending to the number (50قا), so then try the others.
    for (const spoken of [spokenEnd(number.replace(/[.,]/g, "")), ...ones, ...tens]) {
      if (!spoken) continue;
      const found = [...new Set([spoken, spoken.replace(/[ەا]$/, "ى")])].flatMap((start) => readWord(start + ending))
        .filter((r) => r.pos === "numeral" && r.stem === spoken && !r.tags.includes("old-spelling"));
      if (found.length) return found.map((r) => ({
        ...r, lemma: number, latin: number, ipa: "", stem: number, meanings: [number],
        steps: r.steps.map((step) => number + step.slice(spoken.length)),
      }));
    }
    return readWord(rest).map((r) => ({ ...r, before: number }));
  }

  const rulesOf = (rules) => rules.map(([find, put]) => [new RegExp(find, "gu"), put]);
  // Each stage adds its rules to those of the stages before it.
  const spellingStages = grammar.oldSpellings.map((_, i) =>
    rulesOf(grammar.oldSpellings.slice(0, i + 1).flat()));

  const slipStages = grammar.slips.map(rulesOf);
  const leftOut = new RegExp(grammar.leftOut, "gu"), putIn = new RegExp(grammar.putIn, "gu");

  /**
   * Older books write باشلىغى and بولۇب for باشلىقى and بولۇپ. If that does not
   * explain a word, then spellings by ear: بولۇدۇغان, كىلىدۇ, بولمايتى, سورۇدۇم.
   * Last come single slips, each tried alone and only for words with a meaning:
   * كۈتۈرۈپ for كۆتۈرۈپ, تىتىرەپ for تىترەپ; and an ى too few or too many:
   * كىشلەر for كىشىلەر, دوسىت for دوست.
   */
  function readOldSpelling(word) {
    // Several steps often give the same spelling: each is looked up only once.
    const groups = [...candidates(word)].filter((codes) => codes.length);
    const tried = new Set(groups.flat());
    const untried = (codes) => codes.filter((code) => !tried.has(code) && tried.add(code));
    for (const [i, spellings] of [...spellingStages, ...slipStages].entries()) for (const codes of groups) {
      const modern = untried(codes.map((code) => spellings.reduce((text, [find, put]) => text.replace(find, put), code)));
      if (!modern.length) continue;
      const found = readingsOf(modern)
        .filter((r) => i < spellingStages.length || r.meanings.length);
      if (found.length) return simplestFirst(found).map(asOldSpelling);
    }
    for (const codes of groups) {
      const whole = untried(codes.filter((code) => code.length <= LONGEST).flatMap((code) => [
        ...[...code.matchAll(leftOut)].map(({ index }) => code.slice(0, index) + "i" + code.slice(index)),
        ...[...code.matchAll(putIn)].map(({ index }) => code.slice(0, index) + code.slice(index + 1)),
      ]));
      if (!whole.length) continue;
      const found = readingsOf(whole).filter((r) => r.meanings.length);
      if (found.length) return simplestFirst(found).map(asOldSpelling);
    }
    return [];
  }

  const asOldSpelling = (r) => r.tags.includes("old-spelling") ? r : ({
    ...r, tags: ["old-spelling", ...r.tags],
    stepTags: [["old-spelling", ...r.stepTags[0]], ...r.stepTags.slice(1)],
  });

  /**
   * A few old spellings are also a form of another word, but in the books seldom
   * that: پۇتكەن is پۈتكەن "finished", not "is a foot". Those come first.
   */
  function readWord(word, standardOnly = false) {
    const standard = respelled.get(encode(word));
    return standard ? [...readSpelt(standard).map(asOldSpelling), ...readSpelt(word, standardOnly)] : readSpelt(word, standardOnly);
  }

  function readSpelt(word, standardOnly = false) {
    // No ending adds a word, so a whole sentence is no entry: do not try all its spellings.
    if (trim(word).split(/\s+/).length > mostWords) return [];
    for (const codes of candidates(word)) {
      const found = readingsOf(codes);
      if (!found.length) continue;
      // Typed without accents, "kordum" may also be kördüm: list those after.
      const others = isPlain(word) ? readLoosely(word).filter((code) => !codes.includes(code)) : [];
      const exact = [...simplestFirst(found), ...simplestFirst(readingsOf(others))];
      return isBare(word) ? withTyped(word, exact) : exact;
    }
    if (standardOnly) return [];
    for (const codes of asTyped(word)) {
      const found = readingsOf(codes).filter((r) => r.meanings.length);
      if (found.length) return simplestFirst(found);
    }
    return readOldSpelling(word);
  }

  /**
   * Up to three common words that a word typed on another keyboard may also be:
   * kol is كۆل, but may be قول. They come after the rest, or before it when
   * nothing there has a meaning: qong is چوڭ rather than an unknown قوڭ.
   */
  function withTyped(word, exact) {
    const listed = new Set(exact.map((r) => r.lemma)), more = [];
    for (const codes of asTyped(word)) for (const r of simplestFirst(readingsOf(codes))) {
      if (more.length === 3) break;
      if (!r.meanings.length || listed.has(r.lemma) || r.tags.includes("old-spelling") || (commonness.get(`${r.pos}|${r.stem}`) ?? 0) < 6) continue;
      listed.add(r.lemma);
      more.push(r);
    }
    return exact.some((r) => r.meanings.length) ? [...exact, ...more] : [...more, ...exact];
  }

  const LONGEST = 40; // letters: anything longer is no word, and would take too long to guess at

  /**
   * What a word that cannot be read would be if it were a name with endings:
   * كېپلېرنىڭ is "of كېپلېر". The most endings win. Null for a word that can be
   * read, and when no ending is found.
   */
  function guess(word) {
    if (analyze(word).length) return null;
    const plain = new Set(grammar.guess);
    for (const code of [...candidates(trim(word))].flat()) {
      if (code.includes(" ") || code.length > LONGEST) continue;
      for (let cut = 3; cut < code.length; cut++) {
        const start = code.slice(0, cut);
        if (lastVowelIndex(start) < 0) continue;
        // Foreign names take either kind of ending: جېفنى, نيۇيوركتا.
        for (const harmony of ["back", "front"]) {
          const name = { pos: "name", stem: decode(start), code: start, harmony, fixed: true, shortCode: null, harmonyGuessed: true };
          const keep = (state, tags) => code.startsWith(stableStart(state)) && tags.every((tag) => plain.has(tag));
          for (const hit of walk(startOf(name), stateOf(name), [], [[start, 0]], keep)) {
            if (hit.text !== code || !hit.tags.some((tag) => tag !== "also-or-question" && tag !== "only")) continue;
            return {
              ...describe(name), tags: hit.tags, steps: hit.parts.map(([text]) => decode(text)),
              stepTags: hit.parts.map(([, end], i) => hit.tags.slice(hit.parts[i - 1]?.[1] ?? 0, end)), before: "",
            };
          }
        }
      }
    }
    return null;
  }

  /** The places in words of each word, by its letters and those it is listed under. Made by the first look-up. */
  let places;
  function placesOf(code) {
    if (!places) {
      places = new Map();
      words.forEach((word, at) => {
        for (const key of new Set([word.code, citation(word)])) {
          if (!places.has(key)) places.set(key, []);
          places.get(key).push(at);
        }
      });
    }
    return places.get(code) ?? [];
  }

  function find(word) {
    for (const codes of candidates(open(word))) {
      const found = new Set(codes.flatMap(placesOf));
      if (found.size) return [...found].sort((a, b) => a - b).map((at) => words[at]);
    }
    return [];
  }

  /** Dictionary entries for a word, verb stem or infinitive. */
  const lookup = (word) => {
    const all = find(word), main = all.filter((w) => !w.lemma);
    return (main.length ? main : all).map(describe);
  };

  let inOrder; // every word with its place in the alphabet, made by the first browse
  const sortKey = (code) => code.replace(/'/g, "").replace(/./gu, (ch) => String.fromCharCode(33 + alphabet.indexOf(ch)));

  /**
   * The words in the order of the Uyghur alphabet, a page at a time: `count` of
   * them, after the first `from`. Only one word class with `pos`, only words that
   * begin with `start`, only words with a meaning with `explained`, and only words at
   * least as common in books as `common`, from 1 to 8 (0 for any word).
   */
  function browse({ pos, start = "", explained = false, common = 0, from = 0, count = 100 } = {}) {
    inOrder ??= words.filter((w) => !w.lemma)
      .map((word, at) => ({ word, at, code: citation(word), key: sortKey(citation(word)) }))
      .sort((a, b) => (a.key < b.key ? -1 : a.key > b.key ? 1 : a.at - b.at));
    const fits = inOrder.filter(({ word }) => (!pos || word.pos === pos) && (!explained || word.meanings?.length) && (word.common ?? 0) >= common);
    let found = fits;
    if (trim(start)) {
      found = [];
      for (const codes of candidates(open(start))) {
        found = fits.filter(({ code }) => codes.some((begin) => code.startsWith(begin)));
        if (found.length) break;
      }
    }
    const startAt = Math.max(0, from), take = Math.max(0, count);
    return { total: found.length, entries: found.slice(startAt, startAt + take).map(({ word }) => describe(word)) };
  }

  /** What to build forms of: for ماڭا or the spelling شۇئار, the words مەن and شوئار. */
  function mainOf(word) {
    const found = find(word);
    return found.length && found.every((w) => w.lemma) ? find(found[0].lemma) : found;
  }

  /** An irregular form listed under its word, not just another spelling. ئۈچىسى is rarer than the regular ئۈچى. */
  const isException = (word) =>
    Number(Boolean(word.lemma) && word.pos !== "numeral" && !["old-spelling", "spoken", "old-form"].some((tag) => word.tags?.includes(tag)));

  function inflect(entries, tags) {
    const wanted = [...tags].sort().join(" ");
    // The grammar has loops, so only follow suffixes that were asked for.
    const count = (list, tag) => list.filter((t) => t === tag).length;
    const asked = (_, used) => used.every((t) => count(used, t) <= count(tags, t));
    // Listed exceptions (سىڭلىسى) first, then common words; then endings in the order asked for, so that
    // his + in + being gives قولىدىكى before قولدىكىسى.
    const forms = new Set(), others = new Set();
    for (const entry of [...entries].sort((a, b) => isException(b) - isException(a) || (b.common ?? 0) - (a.common ?? 0))) {
      for (const hit of walk(startOf(entry), stateOf(entry), entry.tags ?? [], [], asked)) {
        if ([...hit.tags].sort().join(" ") === wanted)
          (hit.tags.join(" ") === tags.join(" ") ? forms : others).add(show(entry, decode(hit.text)));
      }
    }
    return [...new Set([...forms, ...others])];
  }

  /** A verb without the "again" of "reread" or the "wrongly" of "misread". */
  const withoutBefore = (word) => { const before = Object.values(grammar.english.derived.before).find((one) => word.startsWith(`${one} `)); return before ? word.slice(before.length + 1) : word; };
  /** The forms of a verb carrying exactly these tags, e.g. conjugate("كەلمەك", ["past", "1sg"]). */
  const causativeOf = (word) => ["ماق", "مەك"].flatMap((end) => analyze(word + end)).find((one) => one.pos === "verb" && one.tags.join() === "causative,infinitive" && one.stem !== word)?.stem;
  const conjugate = (word, tags) => {
    // "Reread" is no verb of the dictionary, but its forms are those of "read".
    const bareVerb = withoutBefore(word);
    if (bareVerb !== word && !mainOf(word).some((w) => w.pos === "verb")) return conjugate(bareVerb, tags).map((form) => word.slice(0, -bareVerb.length) + form);
    const verbs = mainOf(word).filter((w) => w.pos === "verb");
    // "Make beg", يالۋۇرت, is no word of the dictionary, but is built on يالۋۇر.
    if (!verbs.length) {
      const on = causativeOf(word);
      return on ? conjugate(on, ["causative", ...tags]).filter((form) => form.startsWith(word.slice(0, -1))).slice(0, 1) : [];
    }
    const forms = inflect(verbs, tags), { stem, beforeVowel, vowels } = grammar.linked;
    const whole = verbs[0]?.stem ?? "";
    if (whole !== stem && !whole.endsWith(` ${stem}`)) return forms;
    const linked = inflect(mainOf(beforeVowel).filter((w) => w.pos === "verb"), tags).filter((form) => vowels.includes(form[beforeVowel.length] ?? "-"));
    return [...new Set([...linked.map((form) => whole.slice(0, -stem.length) + form), ...forms])];
  };

  /** The same for everything that is not a verb, e.g. decline("بالا", ["plural", "dative"]). */
  const decline = (word, tags) => inflect(mainOf(word).filter((w) => w.pos !== "verb"), tags);

  /** "Colour" is looked up as "color", in searches and in meanings alike. */
  const { spellings } = grammar.english;
  const speltWord = (word) => (Object.hasOwn(spellings, word) ? spellings[word] : word);
  const spelt = (english) => (english.includes(" ") ? english.replace(/[^ ]+/g, speltWord) : speltWord(english));

  /** "To go" and "a house" are found as "go" and "house". */
  const bare = (english) => {
    const text = english.trim();
    // Most meanings are plain letters and single spaces already.
    const clean = /^[a-z]+( [a-z]+)*$/.test(text) ? text
      : text.replaceAll("İ", "i").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim();
    // "A lot" has an answer of its own.
    return Object.hasOwn(grammar.english.first, clean) ? clean : spelt(clean.replace(/^(to|a|an|the) /, ""));
  };

  const laterPattern = new RegExp(grammar.english.saysWhat.later), saysWhatPattern = new RegExp(grammar.english.saysWhat.pattern);
  const havingPatterns = grammar.english.having.patterns.map((pattern) => new RegExp(pattern));
  const englishEndings = grammar.english.endings.map(([find, put]) => [new RegExp(find, "u"), put]);
  const partsOf = (meanings) =>
    (meanings ?? []).flatMap((m) => (m.includes("(") ? m.replace(/\([^)]*\)/g, " ") : m).split(/[,;/]/)).map(bare);
  let meaningParts, whole, paired, mentions; // made by the first search
  /** A pair such as گۈل-چېچەك "flowers", which comes after the plain word گۈل. */
  const isPaired = (word) => word.stem.includes("-");

  /** Lists the English meanings: whole has each of them, paired those of pairs, mentions says which entries have a word, or are a "pos|stem". */
  function readMeanings() {
    meaningParts = words.filter((w) => !w.lemma && w.meanings).map((word) => ({ word, parts: partsOf(word.meanings) }));
    whole = new Set();
    paired = new Set();
    mentions = new Map();
    const add = (key, at) => {
      const list = mentions.get(key);
      if (!list) mentions.set(key, [at]);
      else if (list.at(-1) !== at) list.push(at);
    };
    meaningParts.forEach(({ word, parts }, at) => {
      add(`${word.pos}|${word.stem}`, at);
      for (const part of parts) {
        (isPaired(word) ? paired : whole).add(part);
        if (part.includes(" ")) for (const each of part.split(" ")) add(each, at);
        else add(part, at);
      }
    });
  }

  /**
   * Entries with an English word or phrase among their meanings. First those that
   * mean just that, main meanings before later ones; then those that mention it.
   * A form such as
   * "went" or "cities" is looked up as "go" or "city" if nothing means just that.
   * "Brushing my teeth" finds "to brush one's teeth".
   * A phrase that no entry has is answered part by part, without small words such
   * as "the", if there is an answer to each: "I am very tired" gives very and tired.
   * Verbs come first for "to help", nouns for "a help" or "the help".
   */
  function search(english) {
    // Marks that are not seen come along from web pages: a soft hyphen, or one that turns the writing round.
    const seen = english.replace(/[\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069\u00ad]/g, "").replace(/\ufeff/g, " ");
    const said = inFull(simplySaid(seen.replace(/\s+/g, " ").trim()));
    const asks = ASKS_SO.exec(said);
    if (asks) return [...search(asks[1]), { ...inWords("شۇنداقمۇ", "is that so"), pos: "interjection" }];
    return asTongues(asChoice(asAlso(asCompared(asGiven(asDesire(asHowSo(said) ?? eachSentence(said) ?? calledOut(said) ?? asBrother(said) ?? keepingName(said) ?? answersTo(joinedByAnd(said)).map(asNamed))), said), said), said), said);
  }

  /** "I know why she is sad" is نېمىشقا كۆڭلى يېرىم ئىكەنلىكىنى, as "where she is" is قەيەردە ئىكەنلىكىنى; "how big it is" قانچىلىك چوڭ. */
  function asHowSo(said) {
    const why = WHY_SO.exec(said), how = why ? null : HOW_SO.exec(said), rules = grammar.english.howSo;
    if (!why && !how) return undefined;
    const [, teller, who, is, so] = why ?? [how[0], how[1], how[3], how[4], how[2]], small = so.toLowerCase();
    if (rules.not.includes(small)) return undefined;
    const own = how && Object.hasOwn(rules.own, small) ? rules.own[small] : undefined, first = own ? undefined : answersTo(small)[0];
    if (!own && first?.pos !== "adjective") return undefined;
    const parts = answersTo(`${teller} where ${who} ${is}`), last = parts.at(-1);
    if (parts.length < 2 || !last.lemma.includes(rules.from)) return undefined;
    const asked = own ?? `${why ? rules.why : rules.how} ${first.lemma}`, meaning = why ? `why ${who} ${is} ${so}` : `how ${so} ${who} ${is}`;
    return [...parts.slice(0, -1), { ...inWords(last.lemma.replace(rules.from, `${asked} ئىكەن`), meaning), pos: last.pos, stem: last.stem }];
  }

  /** "He speaks English and Uyghur" says both alike: ئىنگلىزچە ۋە ئۇيغۇرچە. */
  function asTongues(parts, said) {
    const { tongues } = grammar.english.opposite, all = Object.values(tongues);
    if (!/\b(?:speak|spoke|know|knew|learn|stud[iy]|read|writ|wrote|teach|taught|underst)/i.test(said) || !parts.some((part) => part.lemma.endsWith("چە") && all.includes(part.lemma))) return parts;
    return parts.map((part) => {
      const name = /^[a-z]+/i.exec(part.meanings[0] ?? "")?.[0].toLowerCase(), tongue = name && Object.hasOwn(tongues, name) ? tongues[name] : "", people = tongue.slice(0, -2);
      return tongue && ["noun", "name", "adjective"].includes(part.pos) && [people, `${people} تىلى`, `${people} تىلىنى`].includes(part.lemma) ? { ...inWords(tongue, ""), pos: "noun", stem: tongue, meanings: part.meanings } : part;
    });
  }

  /** "Is it a cat or a dog" asks about both: مۈشۈكمۇ ياكى ئىتمۇ. */
  function asChoice(parts, said) {
    const at = parts.length - 2, asked = /^(?:is|are|am|was|were) /i.test(said) && parts[at]?.lemma === "ياكى" ? /مۇ(?:سىز|سىلەر)?$/.exec(parts[at - 1]?.lemma) : null, last = parts[at + 1];
    if (!asked || !["noun", "adjective", "name"].includes(last.pos) || /مۇ(?:سىز|سىلەر)?$/.test(last.lemma)) return parts;
    return [...parts.slice(0, -1), { ...inWords(last.lemma.replace(/(?<=..)[اە]$/, "ى") + asked[0], ""), pos: last.pos, stem: last.stem, meanings: last.meanings }];
  }

  /** "My brother came too" is ئاكاممۇ كەلدى: whoever it is true of takes مۇ. */
  function asAlso(parts, said) {
    const { and, whoever } = grammar.english.also, so = / as well[.?!]*$/i.test(said) || parts.some((part) => part.lemma === and) ? ALSO.exec(said) : null;
    if (!so) return parts;
    const rest = so[2] ? `${so[1]} ${so[2]}` : so[1], of = ALSO_WHO.exec(rest), known = search(rest), word = /(too|as well)[.?!]*$/i.exec(said)?.[1].toLowerCase() ?? "also";
    if (!of || known.some((part) => part.lemma === and)) return parts;
    const one = of[1] ? whoever[of[1].toLowerCase()] : answersTo(of[2]).findLast((each) => known.some((part) => part.lemma === each.lemma || part.lemma.startsWith(`${each.lemma} `)))?.lemma, at = known.findIndex((part) => one && (part.lemma === one || part.lemma.startsWith(`${one} `)));
    const put = (lemma, part) => ({ ...inWords(lemma, ""), pos: part.pos, stem: part.stem, meanings: [`${part.meanings[0]} ${word}`, ...part.meanings.slice(1)] });
    if (at >= 0) return known.map((part, i) => (i === at ? put(one.replace(/(?<=..)[اە]$/, "ى") + "مۇ" + part.lemma.slice(one.length), part) : part));
    return !of[1] || /^(?:ماڭا|سىزگە|ئۇنىڭ|بىزگە|ئۇلار|مېنىڭ|سىزنىڭ|بىزنىڭ)/.test(known[0]?.lemma ?? "") || !known.length ? parts : [put(one + "مۇ", { pos: "pronoun", stem: one, meanings: [of[1].toLowerCase() === "i" ? "I" : of[1]] }), ...known];
  }

  /** "He told Mary his age" is مارىيەگە يېشىنى: whoever is told or given something, before what it is. */
  function asGiven(parts) {
    return parts.map((part, i) => {
      const verb = parts[i - 1], next = parts[i + 1], meaning = part.meanings[0] ?? "", isOwn = /^(?:my|your|his|her|our|their) /.test(meaning);
      if (!verb || !next || verb.pos !== "verb" || !grammar.english.objects.givesTo.includes(verb.stem) || !["noun", "name"].includes(part.pos)) return part;
      if (/(?:نى|نىڭ|[غقگك][اە]|[دت][اە]|[دت]ىن)$/.test(part.lemma) || !(next.lemma.endsWith("نى") || ((isOwn || part.pos === "name") && next.lemma.endsWith(" ھەققىدە")))) return part;
      const to = answersTo(`to ${isOwn || part.pos === "name" ? "" : "the "}${meaning.split(",")[0]}`).find((one) => one.stem === part.stem && /[غقگك][اە]$/.test(one.lemma));
      return to ? { ...to, pos: part.pos, meanings: part.meanings } : part;
    });
  }

  /** "Taller than you" is سىزدىن ئېگىز: where something is compared with something, ئېگىزرەك says no more. */
  function asCompared(parts, said) {
    if (!/ than /i.test(said) || !parts.some((part) => /[دت]ىن$/.test(part.lemma))) return parts;
    return parts.map((part) => {
      const [, base, rest] = ["adjective", "adverb"].includes(part.pos) ? /^(.+)(?:راق|رەك)(مەن|سىز|سىلەر|مىز|مۇ|مۇسىز|دۇر| .+)?$/.exec(part.lemma) ?? [] : [];
      if (!base || !part.stem || base.length < part.stem.length) return part;
      const plain = base.slice(0, base.length - part.stem.length) + part.stem;
      return { ...part, ...inWords(`${plain}${rest ?? ""}`, ""), pos: part.pos, stem: part.stem, meanings: part.meanings };
    });
  }

  /** "I want to go" is بارغۇم بار, and "my son wants to go" ئوغلۇمنىڭ بارغۇسى بار, if each wish is for one thing. */
  function asDesire(parts) {
    const { stem, ends, being, whose } = grammar.english.desire;
    const isWish = (part) => part?.stem === stem && Object.hasOwn(ends, part.lemma), at = parts.findIndex(isWish), wish = parts[at], next = parts[at + 1];
    const isDone = (part) => /^(?:not )?to /.test(part.meanings[0] ?? "") && /(?:ش|لىق|لىك)(?:نى)?$/.test(part.lemma);
    if (!wish || !next || !isDone(next) || parts.some((part, i) => isDone(part) && !isWish(parts[i - 1]))) return parts;
    const [owner, end] = ends[wish.lemma], said = `${wish.meanings[0].replace(/ to$/, "")} ${next.meanings[0]}`, rest = [...parts.slice(0, at)];
    const put = (lemma) => ({ ...inWords(lemma, said), pos: "verb", stem: next.stem });
    if (next.lemma.endsWith("بولۇشنى")) return being[wish.lemma] ? [...rest, put(next.lemma.slice(0, -"بولۇشنى".length) + being[wish.lemma]), ...asDesire(parts.slice(at + 2))] : parts;
    const plain = next.pos === "verb" ? conjugate(next.stem, ["verbal-noun", "accusative"])[0] : undefined, form = plain && conjugate(next.stem, ["desire", owner])[0];
    if (!form || !next.lemma.endsWith(plain)) return parts;
    // Whoever wants it owns the wish.
    let who = at - 1;
    while (who > 0 && parts[who].pos === "adverb") who--;
    if (who >= 0 && (Object.hasOwn(whose, parts[who].lemma.split(" ").at(-1)) || (["noun", "name", "pronoun"].includes(parts[who].pos) && !/\b(?:i|you|he|she|it|we|they)\b/i.test(wish.meanings[0])))) {
      const one = parts[who], words = one.lemma.split(" "), last = words.pop();
      const of = whose[last] ?? (one.pos === "noun" ? last.replace(/(?<=..)[اە]$/, "ى") : last) + "نىڭ";
      rest[who] = { ...inWords([...words, of].join(" "), one.meanings[0]), pos: one.pos, stem: one.stem, meanings: one.meanings };
    }
    return [...rest, put(`${next.lemma.slice(0, next.lemma.length - plain.length)}${form} ${end}`), ...asDesire(parts.slice(at + 2))];
  }

  /** Without what changes nothing: the marks of a quotation, the comma of "please, sit", the "and" a sentence begins with, and "is not he" for "isn't he". */
  function simplySaid(said) {
    return said.replace(/^["“”«»]([^"“”«»]+)["“”«»]([.?!]*)$/, "$1$2").replace(/^please, ?(?=[a-z])/i, "please ").replace(/^and,? (?=[^ ]+ [^ ]+ [^ ])/i, "")
      .replace(/(^(?:why )?|, )(is|are|was|were|do|does|did|could|would|should|has|have|had) not (?=(?:i|you|he|she|it|we|they)(?: |\?*$))/i, "$1$2n't ").replace(/^((?:why )?)(is|are|was|were|does|did) not (?=(?:my|your|his|her|our|their|the|this|that) )/i, "$1$2n't ");
  }

  /** Whether "he yawned" is one verb, so that "Kevin yawned" says what Kevin did. */
  function doesSo(word) {
    const answers = answersTo(`he ${word}`);
    return answers.length === 1 && answers[0].pos === "verb" && answers[0].meanings[0] === `he ${word}`;
  }

  /**
   * An ending on a name that no entry has, and that in Latin letters: غا is قا after Mark and كە after Kate.
   * English spelling tells the sounds of a name only roughly. Nothing if it is no ending of a name.
   */
  function onName(name, ending, latin) {
    if (["", "نى", "نىڭ", "مۇ"].includes(ending) || ending.startsWith(" ")) return [ending, latin];
    const found = NAME_ENDINGS.find(([[as]]) => ending.startsWith(as) && /^(?:مەن|سىز|مىز|مۇ)*$/.test(ending.slice(as.length)));
    if (!found) return undefined;
    const low = name.toLowerCase(), isSilent = /[aeiouy][^aeiouy]+e$/.test(low), said = isSilent ? low.slice(0, -1) : low;
    const isHard = /(?:[ptksfxcq]|[cstp]h)$/.test(said), last = /[aeou]+[iy]?(?=[^aeou]*$)/.exec(said)?.[0];
    const isBack = isSilent ? !/(?:a[iy]?|e[aeiy]?)[^aeiouy]+$/.test(said) : last !== undefined && !/(?:e|[ae][iy]|ea)$/.test(last);
    const [[as, asLatin]] = found, [put, putLatin] = found[1 + (isBack ? 0 : 2) + (isHard ? 1 : 0)];
    return [put + ending.slice(as.length), (said.endsWith("n") && putLatin.startsWith("g") ? "'" : "") + putLatin + latin.replace("'", "").slice(asLatin.length)];
  }

  /** "Helen, this is my cousin": the name, and then what is said. */
  function calledOut(said) {
    const [, name, rest] = CALLED.exec(said) ?? [];
    if (!name) return undefined;
    const known = answersTo(name.toLowerCase())[0];
    if (known && known.pos !== "name") return undefined;
    const answers = search(rest), best = bestOf(rest, answers);
    return answers.length ? [known ?? { lemma: name, latin: name, ipa: "", pos: "name", stem: name, tags: [], meanings: [name] }, ...(best ? [best] : answers)] : undefined;
  }

  /**
   * "John and I are friends", "I went with Kevin" and "Kevin loves music" are said as of "my brother",
   * ئاكام, and the name is put in its place.
   */
  function asBrother(said) {
    if (/\bbrother\b/i.test(said)) return undefined;
    for (const shape of NAMED_IN) {
      const typed = shape.exec(said)?.[1];
      if (!typed) continue;
      const known = answersTo(typed.toLowerCase())[0], did = shape.exec(said)[2];
      if (known ? known.pos !== "name" : !/^[A-Z]/.test(typed)) continue;
      // "Kevin yawned": whatever verb it is, "he yawned" has an answer.
      if (did && !doesSo(did.toLowerCase())) continue;
      const name = typed[0].toUpperCase() + typed.slice(1), own = known ?? { lemma: name, latin: name, stem: name };
      const at = shape.exec(said).index + shape.exec(said)[0].indexOf(typed), parts = search(said.slice(0, at) + "my brother" + said.slice(at + typed.length));
      /** The name as said here, or nothing if it cannot take this ending. */
      const put = (part) => {
        const ending = part.lemma.slice(5), asked = { "غا": "to", "دىن": "from" }[ending];
        const form = asked && known ? answersTo(`${asked} ${typed.toLowerCase()}`).find((entry) => entry.stem === own.stem) : undefined;
        const [put, latin] = form ? [] : known && asked ? [] : onName(own.latin, ending, part.latin.slice(4)) ?? [];
        if (!form && put === undefined) return undefined;
        return { ...part, pos: part.pos === "noun" ? "name" : part.pos, lemma: form?.lemma ?? own.lemma + put, latin: form?.latin ?? own.latin + latin, ipa: "", stem: own.stem, meanings: [part.meanings[0].replace("my brother", name)] };
      };
      const isBrother = (part) => part.stem === "ئاكا" && part.lemma.startsWith("ئاكام");
      const all = parts.map((part) => (isBrother(part) ? put(part) : part)).filter(Boolean);
      if (parts.some(isBrother) && all.length) return all;
    }
    return undefined;
  }

  /**
   * "My name is Adam" and "Kevin is my friend": a name that no entry has stays as it was typed.
   * John, which has one, stands in for it, and it is put back if no ending was added.
   */
  function keepingName(said) {
    const told = /^(?:my|your|his|her) name is ([a-z]{2,})\W*$/i.exec(said);
    const typed = told?.[1] ?? /\b(?:[Mm]rs?|[Mm]s|Miss)\.? (?!John\b)([A-Z][a-z]{2,})\b/.exec(said)?.[1] /* "Mr. Smith" is no blacksmith. */ ?? said.match(/(?<=[a-z,] )[A-Z][a-z]{2,}\b|^(?!(?:Who|Which|Where|When)ever\b|Thus\b|Furthermore\b|Guys\b|Gentlemen\b)[A-Z][a-z]{2,}(?=['’]s |,? (?:is|was|will|can|has|had|and|does|did|doesn['’]t|didn['’]t|won['’]t|can['’]t|isn['’]t|wasn['’]t|loves|likes|lives|works|wants|knows|went|came|said) )/g)?.find((word) => !answersTo(word.toLowerCase()).length);
    if (!typed) return undefined;
    const known = told ? answersTo(typed.toLowerCase()) : [];
    if (known[0]?.pos === "name" || (known.length && known[0].pos !== "noun" && !/^[A-Z]/.test(typed))) return undefined;
    // A second name needs another to stand in for it: "Brenda and Keisha".
    const [stand, as] = [["John", "جون"], ["Tom", "توم"]].find(([one]) => !new RegExp(`\\b${one}\\b`).test(said)) ?? [];
    if (!stand) return undefined;
    const name = typed[0].toUpperCase() + typed.slice(1), parts = search(said.replace(new RegExp(`\\b${typed}\\b`), stand));
    // Mark is a sign first, but there is a name too. "I am Adam" is مەن Adam, with no ending on the name.
    const own = known.find((entry) => entry.pos === "name" && entry.meanings[0].startsWith(name)) ?? { lemma: name, latin: name, ipa: "", stem: name };
    const isMe = (part) => part.lemma === `${as}مەن`;
    const tail = (part) => (!part.lemma.startsWith(as) || !part.meanings[0]?.includes(stand) ? undefined : isMe(part) ? ["", ""] : onName(own.latin, part.lemma.slice(3), part.latin.slice(3)));
    if (!parts.some(tail)) return undefined;
    return parts.map((part) => {
      const on = tail(part);
      return on ? { ...part, lemma: isMe(part) ? `مەن ${own.lemma}` : own.lemma + on[0], latin: isMe(part) ? `men ${own.latin}` : own.latin + on[1], ipa: on[0] ? "" : own.ipa, stem: own.stem, meanings: [part.meanings[0].replace(stand, name)] } : part;
    });
  }

  const sentenceEnds = grammar.english.sentences.ends.map((end) => new RegExp(end, "i"));
  const inLetters = (text) => text.toLowerCase().replace(/[^a-z' ]/g, "").trim();

  /** The one answer for the whole of a sentence, or nothing if each answer is for a part of it. "Wait!" is a command. */
  function bestOf(sentence, answers) {
    const whole = inLetters(sentence), isWord = !whole.includes(" "), first = answers[0];
    const same = answers.find((entry) => entry.meanings.some((meaning) => meaning.split(/[,;(]/).some((one) => inLetters(one) === whole)));
    if (!first || (!isWord && !same)) return undefined;
    if (first.pos !== "verb" || !first.meanings[0].startsWith("to ")) return first;
    return (isWord ? search(`please ${whole}`)[0] : same) ?? first;
  }

  /** "Hello! Where are you from?" is two sentences, each with its own answers; of several for the whole of one, the best. */
  function eachSentence(said) {
    for (const end of sentenceEnds) {
      const sentences = said.split(end);
      if (sentences.length < 2) continue;
      return sentences.flatMap((sentence) => {
        const answers = search(sentence), best = bestOf(sentence, answers);
        return best ? [best] : answers;
      });
    }
    return undefined;
  }

  const casual = grammar.english.casual, casualPhrases = casual.phrases.map(([said, as]) => [new RegExp(said, "gi"), as]);

  /**
   * An English text as it is typed in a hurry, written in full: "im hungry" is "i am hungry",
   * and "how r u" is "how are you". Any other text is returned as it is.
   */
  function inFull(english) {
    const own = (words, word) => (Object.hasOwn(words, word.toLowerCase()) ? words[word.toLowerCase()] : word);
    if (!/\S\s+\S/.test(english)) return english.replace(/[a-z]+/i, (word) => own(casual.alone, word));
    // "WHERE ARE YOU" is not shouted here.
    const calm = /[a-z]/.test(english) ? english : english.toLowerCase();
    // "1,500 books" is one number.
    const said = calm.replace(/(?<=\b[0-9]{1,3}(?:,[0-9]{3})*),(?=[0-9]{3}\b)/g, "").replace(/(?<![a-z'’])[a-z]+(?![a-z'’])/gi, (word) => own(casual.words, word));
    return casualPhrases.reduce((text, [pattern, as]) => text.replace(pattern, as), said);
  }

  /** "He came home, ate and slept" is "he came home and ate and slept", but "I bought bread, milk and eggs" stays. */
  function joinedByAnd(english) {
    // "For a living" adds nothing to "what do you do".
    if (/^ *what do(es)? .* do for a living\W*$/i.test(english)) return english.replace(/ for a living\W*$/i, "");
    if (!/^ *(i|you|he|she|we|they|(my|your|his|her|our|their|the) [a-z]+) [^?]*, .*\band /i.test(english) || /\b(am|is|are|was|were|be|been|have|has|had|not|if|when|because|while|after|before|although|who|that|which)\b|n't/i.test(english)) return english;
    return english.replace(/, ([a-z]+)\b/gi, (part, word) => (isPastForm(word.toLowerCase()) ? ` and ${word}` : part));
  }

  /** "In kashgar" is "in Kashgar": the capitals of names, as the dictionary word behind the answer has them. */
  function asNamed(answer) {
    // "My Uyghur" is marked as the language on the way.
    if (answer.meanings[0]?.includes("_tongue")) answer = { ...answer, meanings: [answer.meanings[0].replace("_tongue", "")] };
    const [meaning, ...others] = answer.meanings;
    if (others.length || !meaning || /[A-Z][a-z]/.test(meaning)) return answer;
    const names = new Set(lookup(answer.stem).filter((entry) => entry.stem === answer.stem).flatMap((entry) => entry.meanings.flatMap((one) => one.match(/\b[A-Z][a-z]+/g) ?? [])));
    if (!names.size) return answer;
    const said = meaning.replace(/\b[a-z]+/g, (word) => (names.has(word[0].toUpperCase() + word.slice(1)) ? word[0].toUpperCase() + word.slice(1) : word));
    return said === meaning ? answer : { ...answer, meanings: [said] };
  }

  /** "My leg is broken" is پۇتۇم سۇندى, as "I broke my leg" is, and pills are drunk: "take two pills" is ئىككى تابلىت ئىچىڭ. */
  function unwell(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    const [, whose, bone] = /^(my|your|his|her) ([a-z]+) (?:is|was) broken$/.exec(said) ?? [];
    if (whose) {
      const [found] = answersTo(`${{ my: "i", your: "you", his: "he", her: "she" }[whose]} broke ${whose} ${bone}`);
      return found?.lemma.includes(" سۇن") ? [{ ...found, meanings: [said] }] : undefined;
    }
    if (/^how long (have|has) [a-z]+ been sick$/.test(said)) return answersTo(said.replace(/sick$/, "ill"));
    const pills = /^(.*\b)?(take|takes|took|taking) ((?:(?:this|that|these|those|my|your|his|her|our|their|the|any|some|more|an?|[a-z]+) ){1,2})(medicines?|pills?|tablets?)(?! (?:to|from|out|back|away)\b)\b/.exec(said);
    if (!pills || (/ (?!this|that|these|those|my|your|his|her|our|their|the|any|some|more|an?)[a-z]+ $/.test(` ${pills[3]}`) && !(count(pills[3].trim().split(" ").at(-1)) > 0))) return undefined;
    return answersTo(`${pills[1] ?? ""}${{ take: "drink", takes: "drinks", took: "drank", taking: "drinking" }[pills[2]]} ${said.slice((pills[1] ?? "").length + pills[2].length + 1)}`);
  }

  /** "The chair I sat on" is مەن ئولتۇرغان ئورۇندۇق, "everything you need" سىزگە كېرەكلىك ھەممە نەرسە, and "as soon as you can" ئىمكانقەدەر تېز. */
  function aboutWhom(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "").replace(/n['’]t\b/g, " not"), { related: rules } = grammar.english;
    // Two blanks say that this was asked here already.
    if (said.includes("  ")) return undefined;
    if (/\b(go|goes|went|going|gone) on (?:a )?(?:holiday|vacation)\b/.test(said)) return answersTo(said.replace(/ on (a )?(holiday|vacation)/, " on  vacation"));
    if (/\bon (?:a )?(?:holiday|vacation)\b/.test(said)) return answersTo(said.replace(/\bon (?:a )?(?:holiday|vacation)\b/, "on  vacation"));
    const known = /^(i|you|he|she|we|they) (know|knows|knew) (the (?!reason)[a-z]+ (?:i|you|he|she|we|they|who) .+)$/.exec(said);
    if (known) {
      const [knows, seen] = [answersTo(`${known[1]} ${known[2]} ${known[3].split(" ").slice(0, 2).join(" ")}`)[0], answersTo(`i saw ${known[3]}`)];
      return seen[0]?.pos === "verb" && seen.length > 1 ? [knows, ...seen.slice(1)] : undefined;
    }
    const all = /^(.*\b)?everything (i|you|he|she|we|they) (have|has|had|need|needs)$/.exec(said);
    if (all) {
      const parts = answersTo(`${all[1] && !/^(i|you|he|she|we|they|please) /.test(all[1]) ? "please " : ""}${all[1] ?? ""}everything`).slice(0, all[1] ? undefined : 1), at = parts.findIndex((part) => part.lemma.startsWith("ھەممە") || part.lemma.startsWith("ھەممى"));
      if (at < 0) return undefined;
      const end = parts[at].lemma.endsWith("نى") ? "نى" : "", isOwn = all[3].startsWith("ha");
      const lemma = isOwn ? `بار ${rules.own[all[2]]} ھەممىسى${end}` : `${rules.to[all[2]]} كېرەكلىك ھەممە ${end ? "نەرسىنى" : "نەرسە"}`;
      return parts.map((part, i) => (i === at ? { ...inWords(lemma, `everything ${all[2] === "i" ? "I" : all[2]} ${all[3]}`), pos: "noun", stem: "نەرسە" } : part));
    }
    const nothing = /^nothing ((?:i|you|he|she|we|they) (?:say|says|said|did|does|do|told me)) (is|was) ([a-z]+)$/.exec(said);
    if (nothing) {
      const parts = answersTo(`everything ${nothing[1]} ${nothing[2]} not ${nothing[3]}`);
      return parts.some((part) => part.lemma === "ھەممە نەرسە") ? parts.map((part) => (part.lemma === "ھەممە نەرسە" ? { ...inWords("ھېچنەرسە", "nothing"), pos: "noun" } : part)) : undefined;
    }
    const can = /^(.+?) as (much|many|soon|fast|quickly|early|often|slowly|quietly|well|long) as (?:(?:i|you|he|she|we|they) (?:can|could)|possible)$/.exec(said);
    if (can) {
      const parts = answersTo(`${/^(i|you|he|she|we|they) /.test(can[1]) ? "" : "please "}${can[1]}`), how = { much: "كۆپ", many: "كۆپ", soon: "تېز", fast: "تېز", quickly: "تېز", early: "بالدۇر", often: "كۆپ", slowly: "ئاستا", quietly: "جىم", well: "ياخشى", long: "ئۇزۇن" }[can[2]];
      return parts[0]?.pos === "verb" ? [...parts, { ...inWords(`ئىمكانقەدەر ${how}`, said.slice(can[1].length + 1).replace(/\bi\b/, "I")), pos: "adverb" }] : undefined;
    }
    const used = /^(i|he|she|we|they) (am not|is not|are not|am|is|are|got|have got|has got) used to ([a-z]+ing\b.*)$/.exec(said);
    if (used) {
      const [got, [doing, ...rest]] = [answersTo(`${used[1]} ${used[2].endsWith("not") ? "did not get" : "got"} used to it`)[0], worked(used[3].replace(/^getting up/, "get up"))];
      const goal = doing?.pos === "verb" && conjugate(doing.stem, ["verbal-noun", "dative"])[0], early = goal && /\bearly\b/.test(used[3]) && !doing.lemma.includes("بالدۇر") ? "بالدۇر " : "";
      return goal ? [got, { ...inWords(early + goal, `to ${used[3].replace(rest.length ? / .+$/ : /$^/, "")}`), pos: "verb", stem: doing.stem }, ...rest.filter((part) => !early || !part.lemma.includes("بالدۇر"))] : undefined;
    }
    const spoken = /^([a-z]+) is spoken (here|there|in [a-z ]+)$/.exec(said);
    if (spoken) {
      const parts = answersTo(`${spoken[1]}  is spoken ${spoken[2]}`), at = parts.findIndex((part) => part.lemma === "ئاغزاكى");
      return at < 0 ? undefined : [{ ...inWords("سۆزلىنىدۇ", "is spoken"), pos: "verb", stem: "سۆزلەن" }, ...parts.filter((_, i) => i !== at)];
    }
    const about = /^((?:i|you|he|she|we|they) (?:(?!(?:tell|tells|told|say|says|said|think|thinks|thought|hope|know|knows|knew|ask|asked|am|is|are|was|were|if|when)\b)[a-z]+ ){1,3})?(?:(the|a) (?!(?:day|time|moment|morning|evening|afternoon|night|week|month|year|way|reason|last|next|first|second|other|same|fact|only|more|less|sooner|better)\b)([a-z]+)|someone) (i|you|he|she|we|they) ([a-z]+(?: [a-z]+){0,3})$/.exec(said);
    if (!about) return undefined;
    const [, before, the, thing, one, clause] = about, what = thing ? `${the} ${thing}` : "a person", usual = answersTo(`${before ?? ""}${thing ? what : "someone"}  ${one} ${clause}`);
    if (usual.some((part) => part.pos === "adjective" && part.lemma.startsWith(`${rules.who[one]} `))) return usual.at(-1).pos === "postposition" ? usual.slice(0, -1) : usual;
    const whole = answersTo(`${before ?? ""}${what}`).slice(0, before ? undefined : 1), at = whole.findLastIndex((part) => part.pos === "noun");
    if (at < 0) return undefined;
    const own = answersTo(`the ${thing ?? "person"}  ${one} ${clause}`)[0];
    if (own?.pos === "adjective" && own.lemma.startsWith(`${rules.who[one]} `)) return [...whole.slice(0, at), own, ...whole.slice(at)];
    const [, says, last] = /^(.+?)(?: (in|on|at|to|with|for|from|about|by|under))?$/.exec(clause), words = says.split(" ");
    if (words.some((word) => ["to", "will", "can", "could", "would", "should", "must", "have", "has", "had", "and", "or", "but", "that", "because"].includes(word))) return undefined;
    const doing = answersTo(`${one} ${says}`), isNot = words[1] === "not", isNow = ["am", "is", "are", "was", "were"].includes(words[0]);
    if (doing[0]?.pos !== "verb" || doing.length > 2 || doing.slice(1).some((part) => !["noun", "pronoun", "adverb"].includes(part.pos)) || (isNow && !words[1]?.endsWith("ing"))) return undefined;
    const isPast = isNow || words[0] === "did" || words[0] === "read" || (!isNot && isPastForm(words[0]));
    const [form] = conjugate(doing[0].stem, [...(isNow ? ["progressive"] : []), ...(isNot ? ["negative"] : []), "participle", isPast ? "past" : "present-future"]);
    if (!form) return undefined;
    const lemma = [last === "with" ? rules.by[one] : rules.who[one], ...doing.slice(1).map((part) => part.lemma), form].join(" ");
    return [...whole.slice(0, at), { ...inWords(lemma, `${one === "i" ? "I" : one} ${clause}`), pos: "adjective", stem: doing[0].stem }, ...whole.slice(at)];
  }

  /** What "work at night" and "working at night" are, the verb first: a bare "work" is a noun. */
  function worked(said) {
    const [doing, ...rest] = said.split(" "), bases = [...new Set([doing, ...formsOf(doing)])];
    for (const base of bases) {
      const parts = answersTo(["i will", base, ...rest].join(" "));
      if (parts[0]?.pos === "verb" && parts.length <= rest.length + 1) return parts;
    }
    return [];
  }

  /** "She helped me cook" is ماڭا پىشۇرۇشۇمغا ياردەم بەردى, "everyone here" بۇ يەردىكى ھەممە ئادەم, "as much as you want" خالىغانچە, and "it is raining" يامغۇر يېغىۋاتىدۇ. */
  function helpedTo(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    if (/\bit\b.* rain(?:s|ed|ing)?\b/.test(said)) return answersTo(said.replace(" rain", "  rain")).map((part) => (part.pos === "verb" && /^(ياغ|يېغ)/.test(part.lemma) ? { ...inWords(`يامغۇر ${part.lemma}`, part.meanings[0]), pos: part.pos, stem: "يامغۇر ياغ" } : part));
    const please = /^please (help (?!me\b|us\b|with\b|out\b).+)$/.exec(said);
    if (please) return answersTo(please[1]);
    const point = /^(.*\b)?point(s|ed|ing)? (?:at|to) (.+)$/.exec(said);
    if (point) return answersTo(`${point[1] ?? ""}${{ s: "shows", ed: "showed", ing: "showing" }[point[2]] ?? "show"} ${point[3]}`);
    const phone = /^(.*\b(?:forget|forgot|remember|remembered|(?:tell|told|ask|asked|want|wants|wanted) (?:me|him|her|us|them|you)) to) call (me|him|her|us|them|you)$/.exec(said);
    if (phone) return answersTo(`${phone[1]} phone ${phone[2]}`);
    const want = /^(?:please )?(.+?) as (?:much|many|long|often) as (?:i|you|he|she|we|they) (?:want|wants|wanted|like|likes|liked)$/.exec(said);
    if (want) {
      const parts = answersTo(`${/^(i|you|he|she|we|they) /.test(want[1]) ? "" : "please "}${want[1]}`);
      return parts[0]?.pos === "verb" ? [...parts, { ...inWords("خالىغانچە", said.slice(said.indexOf(want[1]) + want[1].length + 1).replace(/\bi\b/, "I")), pos: "adverb" }] : undefined;
    }
    const first = /^(everyone|everybody|everything) (?:here|there) (.+)$/.exec(said), last = first ? null : /^(.+) (?:everyone|everybody|everything) (here|there)$/.exec(said);
    if (first || last) {
      // "My father" stands in for "everyone", and "him" for "everyone" too.
      const isThing = said.includes("everything"), parts = answersTo(first ? `my father ${first[2]}` : `${last[1]} him`), at = parts.findIndex((part) => part.lemma === (first ? "دادام" : "ئۇنى"));
      if (at < 0 || parts.length < 2) return undefined;
      const where = / there\b/.test(said) ? "there" : "here", lemma = `${where === "here" ? "بۇ" : "ئۇ"} يەردىكى ھەممە ${isThing ? (first ? "نەرسە" : "نەرسىنى") : first ? "ئادەم" : "ئادەمنى"}`;
      const all = { ...inWords(lemma, `${isThing ? "everything" : "everyone"} ${where}`), pos: "noun", stem: isThing ? "نەرسە" : "ئادەم" }, rest = parts.filter((_, i) => i !== at);
      return first ? [all, ...rest] : [...rest.slice(0, at), all, ...rest.slice(at)];
    }
    const help = /^(.*\b)?(help|helps|helped|helping) (me|him|her|us|them|you) (?:to )?(?!(?:with|in|at|on|now|today|yesterday|tomorrow|again|here|there|please|a|an|the|and|out|from|if|when|because|last|next|every|this|that|more|very|so|by|for|up|too|often|always|but|or|not|after|before|until|while)\b)([a-z]+(?: .+)?)$/.exec(said);
    if (!help || (!help[1] && help[3] === "you")) return undefined;
    const helped = answersTo(`${/^please $/.test(help[1] ?? "") ? "" : help[1] ?? ""}${help[2]} ${help[3]}`), [doing, ...rest] = worked(help[4]);
    if (!doing || !helped[0]?.lemma.startsWith("ياردەم") || helped.length > 3) return undefined;
    const [goal] = conjugate(doing.stem, ["verbal-noun", {"me":"my","him":"his-her-its-their","her":"his-her-its-their","us":"our","them":"his-her-its-their","you":"your-polite"}[help[3]], "dative"]);
    return goal ? [...(helped[0].pos === "interjection" ? helped.slice(0, 1) : helped), { ...inWords(goal, doing.meanings[0].replace(/^I will /, "to ")), pos: "verb", stem: doing.stem }, ...rest] : undefined;
  }

  /** "He let me go" is مېنىڭ كېتىشىمگە رۇخسەت بەردى; the "her" of "made her sad" is no "her sadness", and "someone knocking" goes like "him knocking". */
  function allowedTo(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const sit = /^(.*\bma(?:de|ke|kes) (?:me|him|her|us|them|you) sit) down$/.exec(said);
    if (sit) return answersTo(sit[1]);
    const her = /^(.*\b(?:made|make|makes|saw|heard|see|hear) )(her|someone|somebody) ([a-z]+(?: .+)?)$/.exec(said);
    if (her) {
      const parts = answersTo(`${her[1]}him ${her[3]}`), at = parts.findIndex((part) => (part.lemma === "ئۇنى" || part.lemma === "ئۇنىڭ") && part.meanings[0] === "him");
      if (at < 0 || parts.length < 3 || !(parts[at].lemma === "ئۇنىڭ" || (/ma(de|ke|kes) $/.test(her[1]) && parts[at + 1]?.pos === "adjective"))) return undefined;
      const lemma = her[2] === "her" ? parts[at].lemma : parts[at].lemma === "ئۇنى" ? "بىرىنى" : "بىرىنىڭ";
      return parts.map((part, i) => (i === at ? { ...inWords(lemma, her[2]), pos: "pronoun" } : part));
    }
    const allow = /^((?:.+ )?)(let|lets|allow|allows|allowed) (me|him|her|us|them|you) (?:to )?(?!(?:in|out|down|off|be|by|on|up|through|pass|know|have|alone)\b)([a-z]+(?: .+)?)$/.exec(said);
    if (!allow || (allow[2].startsWith("let") && ["", "please "].includes(allow[1]))) return undefined;
    const isAfterAux = /\b(?:do|does|did|will|would|can|could|should|must|may|not|to) $|n['’]t $/.test(allow[1]), form = allow[2] === "lets" ? "allows" : allow[2] !== "let" ? allow[2] : isAfterAux ? "allow" : "allowed";
    const parts = answersTo(`${allow[1] === "please " ? "" : allow[1]}${form} it`), [doing, ...rest] = worked(allow[4]);
    const kept = parts.filter((part) => part.lemma !== "ئۇنىڭغا"), who = allow[3];
    if (!doing || kept.length === parts.length || !kept.some((part) => part.lemma.startsWith("رۇخسەت "))) return undefined;
    const [goal] = conjugate(doing.stem, ["verbal-noun", { me: "my", us: "our", you: "your-polite" }[who] ?? "his-her-its-their", "dative"]);
    return goal ? [...kept, { ...inWords({"me":"مېنىڭ","him":"ئۇنىڭ","her":"ئۇنىڭ","us":"بىزنىڭ","them":"ئۇلارنىڭ","you":"سىزنىڭ"}[who], who), pos: "pronoun" }, { ...inWords(goal, doing.meanings[0].replace(/^I will /, "to ")), pos: "verb", stem: doing.stem }, ...rest] : undefined;
  }

  /** "Read it slowly" is as much about "it" as "read it" is, and "he got us the book" is بىزگە كىتابنى ئېلىپ بەردى. */
  function keptObject(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const self = /^(.+) (myself|yourself|himself|herself|ourselves|themselves)$/.exec(said);
    if (self) {
      const parts = answersTo(`${self[1]}  ${self[2]}`), base = parts.some((part) => part.lemma === "ئۆز") ? answersTo(self[1]) : [];
      return base[0]?.pos === "verb" ? [...base, { ...inWords(grammar.english.owned.selves[self[2]], self[2]), pos: "pronoun", stem: "ئۆز" }] : undefined;
    }
    const got = /^(.*\b)?(get|gets|got|getting) (me|you|him|her(?= (?:the|this|that|these|those|my|your|his|our|their) )|us|them) (?!(?:a|an|some|to|in|on|out|off|up|down|back|all|any|no|two|three|four|five|six|ten|[0-9]+|into|from|away|through|there|here|home|ready|wrong|right)\b)([a-z]+(?: [a-z]+){0,3})$/.exec(said);
    if (got) {
      const parts = answersTo(`${got[1] ?? ""}${got[2]} ${got[3]} a book`), isThe = /^(?:the|this|that|these|those|my|your|his|her|our|their) /.test(got[4]), thing = answersTo(isThe ? `i saw ${got[4]}` : got[4]);
      const things = isThe ? thing.slice(1) : thing.slice(0, got[4].split(" ").length);
      return parts.at(-2)?.pos === "pronoun" && parts.at(-1).lemma === "كىتاب" && things.length && things.at(-1).pos === "noun" ? [...parts.slice(0, -1), ...things] : undefined;
    }
    const kept = /^(?!say (?:it|this|that) again$)(.+) (?<!\b(?:do|does|did|can|could|will|would|shall|should|may|might|must|is|are|was|were|have|has|had|and|or|am|if|when|that|let|than|as) )(it|this|that|these|those|you|me|him|her|them|us) ((?!(?:only|family|early|ugly|lovely|friendly|silly|lonely|fly|july)\b)(?:[a-z]+ly|aloud|loud|fast|well|first|now|today|tomorrow|yesterday|tonight|again|later|together|every|at|in|here|there|once|twice|tight|often|sometimes|outside|inside)\b(?: [a-z]+){0,3}|(?:for|to) (?:me|you|him|her|us|them))$/.exec(said);
    if (!kept) return undefined;
    const base = answersTo(`${kept[1]} ${kept[2]}`), whom = base.find((part) => part.pos === "pronoun" && /^(?:ئۇ|بۇ|شۇ|مېن|ما|سى|بىز)/.test(part.lemma) && part.meanings[0].endsWith(kept[2]));
    if (base[0]?.pos !== "verb" || !whom || answersTo(`${kept[1]} ${kept[2]}  ${kept[3]}`).some((part) => part.lemma === whom.lemma || (part.pos === "pronoun" && part.meanings[0].endsWith(kept[2])))) return undefined;
    const how = answersTo(`he slept ${kept[3]}`);
    return how.length > 1 && how[0].pos === "verb" ? [...base, ...how.slice(1)] : undefined;
  }

  /** "Two men came" goes on as "the men came" does; "keep it clean" is پاكىز تۇتۇڭ, "paint it red" قىزىل رەڭدە بوياڭ, and "leave it clean" پاكىز قالدۇرۇڭ. */
  function countedOnes(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const counted = /^((?:did|do|are|were|will|have) )?((?:the )?(?:two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|twenty|thirty|forty|fifty|hundred|thousand|[0-9]+)) (?!of\b|days?\b|weeks?\b|months?\b|years?\b|times\b)([a-z]+ .+)$/.exec(said);
    if (counted) {
      const [ones] = answersTo(`${counted[2]}  ${counted[3]}`), rest = answersTo(`${counted[1] ?? ""}the ${counted[3]}`), last = ones?.meanings[0].split(" ").at(-1);
      const at = ones?.pos === "numeral" ? rest.findIndex((part) => part.pos === "noun" && part.meanings[0] === last) : -1;
      return at >= 0 && rest.some((part) => part.pos === "verb" && !part.meanings[0].startsWith("to ")) ? [...rest.slice(0, at), ones, ...rest.slice(at + 1)].filter((part, i) => i >= at || part.pos !== "adjective") : undefined;
    }
    const many = /^((?:(?:the|my|your|his|her|our|their|these|those) (?:[a-z]+ )?)?(?:[a-z]+s|children|people|men|women)) (work|play|love|dance|talk|sleep|fight|cook|drink|walk|study|rest|visit|travel|smoke|shop|swim|hope|farm|cry|laugh|need|run|help|like|live)( .+)?$/.exec(said), isSaid = (part) => part.pos === "verb" && !part.meanings[0].startsWith("to ");
    if (many) {
      // "Work" is a noun and what teachers do.
      if (answersTo(`${many[1]}  ${many[2]}${many[3] ?? ""}`).some(isSaid)) return undefined;
      const who = answersTo(`${many[1]} came`), does = answersTo(`they ${many[2]}${many[3] ?? ""}`).filter((part) => part.lemma !== "ئۇلار");
      return who.length > 1 && isSaid(who.at(-1)) && who.at(-2).pos === "noun" && does.some(isSaid) ? [...who.slice(0, -1), ...does] : undefined;
    }
    const so = /^(.*\b)?(?:(keep|keeps|kept|keeping|paint|paints|painted|painting|leave) ((?:the|my|your|his|her|our|their|this|that|these|those) [a-z]+|it|this|that|these|those|him|her|them|me|you|us)|(make|makes|made|making) (it|this|that|these|those|the room)) ((?:very |too )?(?!open\b|alone\b|still\b|waiting\b|up\b|down\b)[a-z]+)$/.exec(said);
    if (!so) return undefined;
    const doing = so[2] ?? so[4], what = so[3] ?? so[5], how = answersTo(so[6]).slice(0, so[6].split(" ").length), object = answersTo(`i saw ${what}`).slice(1);
    if (how.at(-1)?.pos !== "adjective" || !object.length) return undefined;
    const does = doing === "leave" ? "leave it open" : `${{"keep":"hold","keeps":"holds","kept":"held","keeping":"holding"}[doing] ?? doing} it`, parts = answersTo(`${so[1] ?? ""}${does}`), at = parts.findIndex((part) => part.lemma === "ئۇنى");
    if (at < 1 || parts[at - 1].pos !== "verb") return undefined;
    const verb = parts[at - 1], lemma = how.map((part) => part.lemma).join(" ");
    if (doing === "leave") return verb.lemma.startsWith("ئوچۇق ") ? [...parts.slice(0, at - 1), { ...inWords(verb.lemma.replace("ئوچۇق", lemma), `leave ${so[6]}`), pos: "verb", stem: verb.stem.replace("ئوچۇق", lemma) }, ...object] : undefined;
    return [...parts.slice(0, at), ...object, ...parts.slice(at + 1), doing.startsWith("paint") ? { ...inWords(`${lemma} رەڭدە`, so[6]), pos: "adverb" } : { ...inWords(lemma, so[6]), pos: "adjective", stem: how.at(-1).stem }];
  }

  /** "The boy is standing" does so as "the boy is sleeping" does: تۇرۇۋاتىدۇ is no ئۆرە. "I shopped" went shopping, "fried an egg" is no fried egg, and "my father thought" is no thought. */
  function saidOtherwise(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const other = said.replace(/\bshopped\b/, "went shopping").replace(/^((?:if |when )?(?:he|she|(?:the|my|your|his|her|our|their) [a-z]+) )shops\b/, "$1goes shopping").replace(/^(?!.*\b(?:go|goes|went|come|came|gone|way|next) to shop\b)(.*\b(?:i|you|we|they|to|not|t|will|can|must|should|would|may) )shop\b(?! (?:is|was|are|were|in the)\b)/, "$1go shopping").replace(/(\b(?:am|is|are|was|were|likes?|loves?|hates?|enjoys?)(?: not| you| he| she| they)? )shopping\b/, "$1going shopping").replace(/^(.*\b(?:am|is|are|was|were) )moving( to .+)$/, "$1migrating$2");
    if (other !== said) return answersTo(other).map((part) => ({ ...part, meanings: part.meanings.map((meaning) => meaning.replace("migrating", "moving")) }));
    if (/^((?!(?:please |can you |could you |will you )?call\b).*\bcall(?:ed|ing|s)?) the doctor\b/.test(said)) return answersTo(said.replace(/^((?!(?:please |can you |could you |will you )?call\b).*\bcall(?:ed|ing|s)?) the doctor\b/, "$1 a doctor")).map((part) => ({ ...part, meanings: part.meanings.map((meaning) => meaning.replace(/^a doctor/, "the doctor")) }));
    const doing = /^(?!.*\b(?:film|movie|story|song|book|speech|wind|cold)\b)((?:.*[a-z] )?(?:am|is|are|was|were)(?: not| still)? |(?:(?:why|where|when|who|what) )?(?:am|is|are|was|were) (?:(?:the|my|your|his|her|our|their) )?(?!very\b|so\b|too\b|really\b|the\b|an?\b)(?:[a-z]+ ){1,2})(standing|smiling|moving|succeeding|limping|wandering|biting|beginning)((?: (?:in|at|on|by|near|under|behind|here|there|outside|now|again|slowly|fast|quickly|today|yesterday|together|alone)\b.*)?)$/.exec(said), isVerb = (part) => part.pos === "verb" && !part.meanings[0].startsWith("to ");
    if (doing && !/[a-z] (?:who|that|which) (?:am|is|are|was|were)\b/.test(said)) {
      const stem = { standing: "تۇر", smiling: "كۈلۈمسىرە", moving: "ھەرىكەتلەن", succeeding: "مۇۋەپپەق بول", limping: "ئاقسا", wandering: "تېنە", biting: "چىشلە", beginning: "باشلان" }[doing[2]], shape = conjugate(stem, ["progressive", "present-future", "3"])[0]?.slice(0, -3);
      const parts = answersTo(`${doing[1]}sleeping${doing[3]}`), at = parts.findIndex((part) => part.lemma.includes("ئۇخلاۋات"));
      if (!shape || at < 0) return undefined;
      return parts.map((part, i) => (i === at ? { ...inWords(part.lemma.replace("ئۇخلاۋات", shape), part.meanings[0].replace("sleeping", doing[2])), pos: "verb", stem } : part));
    }
    const it = /^((?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) [a-z]+)(?: (?:am|is|are|was|were|has|have|had))? (?:fried|boiled|boiling)) (?!it\b|in\b|for\b|and\b|over\b|on\b)(.+)$/.exec(said);
    if (it) {
      const parts = answersTo(`${it[1]} it`), what = answersTo(`i saw ${it[2]}`).slice(1), at = parts.findIndex((part) => part.lemma === "ئۇنى");
      return at > 0 && isVerb(parts[at - 1]) && what.length ? [...parts.slice(0, at), ...what, ...parts.slice(at + 1)] : undefined;
    }
    const noun = /^((?:the|my|your|his|her|our|their) (?:[a-z]+ ){1,2})((?:thought|paid|loves|loved)\b.*)$/.exec(said);
    if (!noun) return undefined;
    const who = answersTo(`${noun[1]}came`), does = answersTo(`he ${noun[2]}`);
    return who.length > 1 && isVerb(who.at(-1)) && who.at(-2).pos === "noun" && does.length && isVerb(does[0]) ? [...who.slice(0, -1), { ...does[0], meanings: does[0].meanings.map((meaning) => meaning.replace(/^he /, "")) }, ...does.slice(1)] : undefined;
  }

  /** "I am very afraid" is بەك قورقىمەن, "why are you so excited" بۇنچە, and "you look bored" زېرىككەندەك كۆرۈنىسىز: what one feels is a verb. */
  function feelsSo(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const other = said.replace(/\b(to|will|would) have a child\b/, "$1 have a baby").replace(/^(?:are|were|is|was) (you|we|they|he|she) lost\b/, "did $1 get lost").replace(/^(.*\b(?:you|we|they|he|she)) (?:am|is|are|was|were) lost\b(?! in\b)/, "$1 got lost").replace(/^((?:.* )?([a-z]+)) (?:got|became) (afraid|scared|excited|bored|disappointed|confused|interested)\b/, (all, before, who, felt) => `${before} ${["you", "we", "they"].includes(who) ? "were" : "was"} ${felt}`);
    if (other !== said) return answersTo(other).map((part) => ({ ...part, meanings: part.meanings.map((meaning) => meaning.replace("have a baby", "have a child")) }));
    const dream = /^(.*\b(?:i|you|we|they|he|she|not) (?:have|has)) a dream$/.exec(said);
    if (dream) return answersTo(`${dream[1]} a wish`).map((part) => ({ ...part, meanings: part.meanings.map((meaning) => meaning.replace("wish", "dream")) }));
    const into = /^(?!i am interested in (?!it$))((?:.* )?interested) in (.+)$/.exec(said);
    if (into) {
      const feels = answersTo(into[1]), what = answersTo(`i am interested in ${into[2] === "it" ? "him" : into[2]}`).slice(1);
      return feels.at(-1)?.pos === "verb" && !feels.at(-1).meanings[0].startsWith("to ") && what.length ? [...feels, ...(into[2] === "it" ? [{ ...what[0], meanings: ["it"] }] : what)] : undefined;
    }
    const where = /^(where|when) (?:is|are) ((?:the|my|your|his|her|our|their) (?:guests?|wedding))$/.exec(said);
    if (where) return [...answersTo(`${where[1]} is my book`).slice(0, 1), ...answersTo(`${where[2]} came`).slice(0, -1)];
    const look = /^(.*\b(?:look|looks|looked)) (afraid|scared|excited|bored|disappointed|confused|interested)$/.exec(said), degree = /^(?!.*\b(?:that|how)\b)(.*\b(?:am|is|are|was|were|m|re|s)\b(?: [a-z]+){0,3}?) (very|so|too|really|extremely) ((?:afraid|scared|excited|bored|disappointed|confused|interested)\b|proud of\b)(.*)$/.exec(said);
    if (look) {
      const seen = answersTo(`it seems he is ${look[2]}`).at(-1), parts = answersTo(`${look[1]} happy`), at = parts.findIndex((part) => part.pos === "adjective");
      return at >= 0 && seen?.lemma.startsWith("ئۇ ") ? parts.map((part, i) => (i === at ? { ...inWords(seen.lemma.slice(3), look[2]), pos: "adjective", stem: seen.stem } : part)) : undefined;
    }
    if (!degree) return undefined;
    const parts = answersTo(`${degree[1]} ${degree[3]}${degree[4]}`), at = parts.findIndex((part) => (part.pos === "verb" && !part.meanings[0].startsWith("to ")) || part.pos === "interjection");
    const lemma = degree[2] === "so" && said.startsWith("why ") ? "بۇنچە" : "بەك";
    return at < 0 ? undefined : parts.map((part, i) => (i === at ? { ...inWords(`${lemma} ${part.lemma}`, part.meanings[0].replace(degree[3].split(" ")[0], `${degree[2]} ${degree[3].split(" ")[0]}`)), pos: "verb", stem: part.stem } : part));
  }

  /** "So tired that I can not walk" is شۇنچىلىك ھارغىنمەنكى; "he saw himself" ئۆزىنى; "stop crying" is "do not cry"; "I told you not to go" كەتمەسلىكىڭىزنى; "I wear his glasses" keeps whose. */
  function thusSaid(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const isVerb = (part) => part?.pos === "verb" && !part.meanings[0].startsWith("to ");
    const reworded = (parts, from, to) => parts.map((part) => ({ ...part, meanings: part.meanings.map((meaning) => meaning.replace(from, to)) }));
    const buy = /^((?:please )?)buy (me|him|her|us|them) (.+)$/.exec(said);
    if (buy) {
      const gives = answersTo(`give ${buy[2]} ${buy[3]}`);
      return gives[0]?.lemma === "بېرىڭ" && gives.length > 2 ? [{ ...inWords("سېتىۋېلىپ بېرىڭ", "buy"), pos: "verb", stem: "سېتىۋېلىپ بەر" }, ...gives.slice(1)] : undefined;
    }
    const so = /^(.+) so (?!happy\b|glad\b|sorry\b|proud\b|sure\b|pleased\b)([a-z]+) that (.+)$/.exec(said);
    if (so) {
      let parts = answersTo(`${so[1]} very ${so[2]}`), much = parts.findIndex((part) => part.lemma === "بەك" || part.lemma.startsWith("بەك "));
      if (much < 0) {
        parts = answersTo(`${so[1]} ${so[2]}`);
        much = parts.length - 1;
        if (much < 0) return undefined;
        parts = [...parts.slice(0, much), { ...inWords("بەك", "very"), pos: "adverb" }, ...parts.slice(much)];
      }
      const rest = answersTo(so[3]), says = parts.findLastIndex(isVerb), at = says < 0 ? parts.length - 1 : says;
      if (!rest.length || parts.some((part) => part.pos === "verb" && !isVerb(part))) return undefined;
      return [...parts.map((part, i) => {
        const lemma = (i === much ? part.lemma.replace("بەك", "شۇنچىلىك") : part.lemma) + (i === at ? "كى" : "");
        return lemma === part.lemma ? part : { ...inWords(lemma, part.meanings[0].replace("very", "so") + (i === at ? " that" : "")), pos: part.pos, stem: part.stem };
      }), ...rest];
    }
    const other = said.replace(/^(.*\b(?:the|my|your|his|her|our|their) [a-z]+) (?:is|was) over$/, "$1 finished").replace(/\bthe (week|month|year) after next\b/, "in two $1s").replace(/\bthe (week|month|year) before last\b/, "two $1s ago");
    if (other !== said) return answersTo(other);
    const fell = said.replace(/^((?:(?:when|if|because|did|will|do|don't) )?(?:(?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) (?:[a-z]+ )?(?:boy|girl|child|children|baby|man|men|woman|women|son|daughter|father|mother|friend|brother|sister|teacher|student|grandfather|grandmother|horse|dog|cat))(?: (?:will|did|do|does|have|has|am|is|are|was|were|can|could|not|almost|nearly|just|always|often))*|do not|don't) (?:not )?)(fall|falls|fell|falling|fallen)(?! (?:asleep|in love|down|off|from|into|to|behind|out|ill|sick|apart|for|on (?:me|him|her|us|them)))\b(.*)$/, "$1$2 down$3").replace(/\b(fall|falls|fell|falling|fallen) into (?=(?:the|a|my|your|his|her|our|their) )/, "$1 to ");
    if (fell !== said) return reworded(answersTo(fell), " down", "");
    const hurt = said.replace(/\bhurts (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)/, "injures ").replace(/\b((?:not|to|will|can|could|would|did (?:i|you|he|she|we|they)|don't|didn't|won't|can't|never) )hurt (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)/, "$1injure ").replace(/^((?:.* )?(?:i|you|he|she|it|we|they|that|who|(?:the|my|your|his|her|our|their) [a-z]+) )hurt (?=(?:me|you|him|her|us|them|myself|yourself|himself|herself|ourselves|themselves|(?:my|your|his|her|our|their|the) [a-z]+)\b)/, "$1injured ");
    if (hurt !== said) return reworded(answersTo(hurt), /injured?/, "hurt");
    const self = /^(?!.*\b(?:it|this|that|them|him|her|by|for|with|of|to|about) (?:myself|yourself|himself|herself|itself|ourselves|themselves)\b)(.*[a-z]) (myself|yourself|himself|herself|itself|ourselves|themselves)\b(.*)$/.exec(said);
    if (self) {
      const parts = answersTo(`${self[1]} him${self[3]}`), at = parts.findIndex((part) => part.lemma === "ئۇنى" || part.lemma === "ئۇنىڭغا"), own = { myself: "ئۆزۈمنى", yourself: "ئۆزىڭىزنى", himself: "ئۆزىنى", herself: "ئۆزىنى", itself: "ئۆزىنى", ourselves: "ئۆزىمىزنى", themselves: "ئۆزلىرىنى" }[self[2]];
      return at < 1 || !(self[1].endsWith(" at") || grammar.english.objects.verbs.includes(parts[at - 1].stem)) ? undefined : parts.map((part, i) => (i === at ? { ...inWords(part.lemma === "ئۇنى" ? own : `${own.slice(0, -2)}گە`, self[2]), pos: "pronoun", stem: "ئۆز" } : part));
    }
    const see = /^(.*\b(?:take|took|bring|brought) (?:me|you|him|her|us|them)) to see (.+)$/.exec(said);
    if (see) {
      const take = answersTo(`${see[1]} to him`), sees = answersTo(`i came to see ${see[2]}`).slice(1);
      return take.at(-1)?.lemma === "ئۇنىڭغا" && sees.length ? [...take.slice(0, -1), ...sees] : undefined;
    }
    const stop = /^(?:please )?stop (?!working\b|raining\b)([a-z]+ing)( .+)?$/.exec(said);
    if (stop) {
      const doing = answersTo(`he is ${stop[1]}${stop[2] ?? ""}`), at = doing.findIndex((part) => part.lemma.includes("ۋاتىدۇ")), lemma = at >= 0 && conjugate(doing[at].stem, ["negative", "imperative", "2sg-polite"])[0];
      return lemma ? doing.map((part, i) => (i === at ? { ...inWords(lemma, `stop ${stop[1]}`), pos: "verb", stem: part.stem } : part)) : undefined;
    }
    const not = /^(.*\btold) you not to (.+)$/.exec(said);
    if (not) {
      const parts = answersTo(`${not[1]} him not to ${not[2]}`), at = parts.findIndex((part) => /ماسلىقىنى$|مەسلىكىنى$/.test(part.lemma)), him = parts.findIndex((part) => part.lemma === "ئۇنىڭغا");
      return at < 0 || him < 0 ? undefined : parts.map((part, i) => (i === him ? { ...inWords("سىزگە", "you"), pos: "pronoun" } : i === at ? { ...inWords(`${part.lemma.slice(0, -2)}ڭىزنى`, part.meanings[0]), pos: "verb", stem: part.stem } : part));
    }
    const wear = /^(.*\b(?:wear|wears|wore|wearing)) ((?:my|your|his|her|our|their) (?:[a-z]+ )?glasses)\b(.*)$/.exec(said), sing = /^(?!sing\b|please sing\b|.*\b(?:after|before|without) singing\b)(.*\b(?:sing|sings|sang|singing)) (it|(?:a|the|my|your|his|her|our|their|this|that) (?:[a-z]+ )?songs?)\b(.*)$/.exec(said), whose = wear ?? sing;
    if (whose) {
      const thing = wear ? "كۆزئەينەك " : "ناخشا ", parts = answersTo(`${whose[1]}${wear ? " glasses" : ""}${whose[3]}`), at = parts.findIndex((part) => part.pos === "verb" && part.lemma.startsWith(thing)), what = answersTo(`i saw ${whose[2]}`).slice(1);
      return at < 0 || !what.length ? undefined : [...parts.slice(0, at), { ...inWords(parts[at].lemma.slice(thing.length), parts[at].meanings[0].replace(" glasses", "")), pos: "verb", stem: parts[at].stem.slice(thing.length) }, ...what, ...parts.slice(at + 1)];
    }
    const when = /^((?:when|if|because) (?:i|you|he|she|we|they|(?:the|my|your|his|her|our|their) [a-z]+) (?:fry|fries|fried|boil|boils|boiled)) (?!it\b)(.+)$/.exec(said);
    if (!when) return undefined;
    const parts = answersTo(`${when[1]} it`), at = parts.findIndex((part) => part.lemma === "ئۇنى"), what = answersTo(`i saw ${when[2]}`).slice(1);
    return at > 0 && what.length ? [...parts.slice(0, at), ...what, ...parts.slice(at + 1)] : undefined;
  }

  /** "When it rains, close the window" is one half after the other, and so is "it rained so we stayed" with its شۇڭا. "I know that he has a car" is بارلىقىنى, and "he said" so بار دەپ. */
  function halved(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ") || said.split(" ").length < 4) return undefined;
    const isWhole = (parts) => parts.length > 0 && !parts.some((part) => part.pos === "verb" && part.meanings[0].startsWith("to ")), usual = () => answersTo(said.replace(" ", "  "));
    // "When the bus was late" is as "when the bus left" is.
    const late = /\b(when|if|after|while|since|although|even if|even though) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) ((?:is|are|am|was|were) late)\b/.exec(said);
    if (late) {
      const parts = answersTo(said.replace(late[0], `${late[1]} ${late[2]} left`)), at = parts.findIndex((part) => part.stem === "كەت" && /^(?:.* )?ك[ەې]ت/.test(part.lemma));
      if (at >= 0) return parts.map((part, i) => (i === at ? { ...inWords(part.lemma.replace(/ك[ەې]ت/, "كېچىك"), part.meanings[0].replace("left", late[3])), pos: "verb", stem: "كېچىك" } : part));
    }
    const other = said.replace(/\b(when|if|after|before|while|until|since|although|even if|even though) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (?:was|were) late\b/, "$1 $2 came late").replace(/\b(after|before|until|since) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (?:is|are|am|was|were) sick\b/, "$1 $2 got sick").replace(/\bwhile ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)(?: [a-z]+)??) (was|were|is|are|am) (sick|hungry|tired|young|small|angry|happy|alone)\b/, "when $1 $2 $3");
    if (other !== said) return answersTo(other);
    const has = /^((?:(?:do|did) (?=you know\b|you think\b|you believe\b))?(?:i|you|he|she|we|they|my [a-z]+) (?:do not |don't |did not |didn't )?(?:know|knows|knew|think|thinks|thought|say|says|said|hope|hopes|hoped|believe|believes|believed))(?: that)? ((?:i|you|he|she|we|they|(?:my|your|his|her|our|their|the) [a-z]+) (?:has|have|had|does not have|doesn't have|do not have|don't have|did not have|didn't have) .+)$/.exec(said);
    if (has) {
      const tells = answersTo(`${has[1]} that he came`).slice(0, -1), what = answersTo(has[2]), last = what.at(-1), knows = /\bkn[eo]w/.test(has[1]);
      if (tells.length && last && / (?:بار|يوق)(?: ئىدى)?$/.test(last.lemma)) return [...tells, ...what.slice(0, -1), { ...inWords(knows ? last.lemma.replace(/ ئىدى$/, "").replace(/بار$/, "بارلىقىنى").replace(/يوق$/, "يوقلۇقىنى") : `${last.lemma} دەپ`, last.meanings[0]), pos: last.pos, stem: last.stem }];
    }
    const both = (left, right, how = [], mayTell = true) => {
      const single = (parts) => parts.filter((part, i) => i === 0 || part.pos !== "interjection"), one = single(answersTo(left));
      let two = isWhole(one) ? single(answersTo(right)) : [];
      // "Eat" and "buy bread" tell one to.
      const order = mayTell && two[0]?.pos === "verb" && two[0].meanings[0].startsWith("to ") && /^(?:give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b/.test(right) && conjugate(two[0].stem, ["imperative", "2sg-polite"])[0];
      if (order) two = [{ ...inWords(order, two[0].meanings[0].slice(3)), pos: "verb", stem: two[0].stem }, ...(two[1]?.pos === "verb" ? [] : two.slice(1))];
      return isWhole(two) ? [...one, ...how, ...two] : undefined;
    };
    const comma = /^((?:if|when|because|after|before|while|until|since|although|even if|even though) [^,]+), (?:then )?([^,]+)$/.exec(said);
    if (comma) return both(comma[1], comma[2]);
    if (/^(?:if|when|because|after|before|while|until|since|although|even if|even though) /.test(said)) {
      const words = said.replace(/,/g, "").split(" "), starts = words.map((word, i) => i).filter((i) => i > 2 && /^(?:(?:i|you|he|she|it|we|they|my|your|his|her|our|their|the)|give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b/.test(words.slice(i).join(" ")) && !["to", "not", "can", "will", "do", "did"].includes(words[i - 1]));
      if (!starts.length || (isWhole(usual()) && !/ (?:him|her|me|us|them|it) (?:give|tell|call|take|bring) /.test(said))) return undefined;
      for (const i of starts) {
        // "Until the children" says nothing yet.
        if (!answersTo(words.slice(0, i).join(" ")).some((part) => ["verb", "adjective"].includes(part.pos) || / (?:بار|يوق)/.test(part.lemma))) continue;
        const found = both(words.slice(0, i).join(" ").replace(/ then$/, ""), words.slice(i).join(" "));
        if (found) return found;
      }
      return undefined;
    }
    const middle = /^(?!(?:if|when|because|after|before|while|until|since|although|even if|even though) )(.+?)(?<! that),? (?:and )?(so|then|because|but|or|and) ((?:i|you|he|she|it|we|they|my|your|his|her|our|their|the) .+|(?:give|tell|call|come|go|open|close|take|bring|wait|let|please|do not|don't|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|sleep|stay|be careful)\b.*)$/.exec(said);
    if (middle && (["so", "then", "because", "but"].includes(middle[2]) || !isWhole(usual()))) {
      const lemma = { so: "شۇڭا", then: "ئاندىن", because: "چۈنكى", but: "لېكىن", or: "ياكى" }[middle[2]];
      const found = middle[1].includes(" ") && both(middle[1], middle[3], lemma ? [{ ...inWords(lemma, middle[2]), pos: middle[2] === "then" ? "adverb" : "conjunction" }] : [], !["and", "or"].includes(middle[2]) || /^(?!let\b)(?:please )?(?:give|tell|call|come|go|open|close|take|bring|wait|help|ask|eat|drink|write|read|look|sit|stop|show|buy|put|turn|leave|send|say|drive|stay)\b/.test(middle[1]));
      if (found) return found;
    }
    const under = /^(?!(?:if|when|because|after|before|while|until|since|although|even if|even though) )(.+?)(?<! that),? ((?:if|when|because|after|before|while|until|since|although|even if|even though) (?:i|you|he|she|it|we|they|my|your|his|her|our|their|the) .+)$/.exec(said);
    return under && under[1].includes(" ") && !isWhole(usual()) ? both(under[1], under[2]) : undefined;
  }

  /** More everyday sentences: "it is on the left", "he is angry with me", "he said he would come", "I drink tea in the morning", and "I would like to have a dog". */
  /**
   * The longest plain text that whatever fits a pattern must contain: " managed to " for
   * "^(.+) managed to (.+)$". Without it there is no need to make or try the pattern.
   */
  function plainTextOf(pattern) {
    let depth = 0, run = "", longest = "";
    const end = () => {
      if (run.length > longest.length) longest = run;
      run = "";
    };
    for (let i = 0; i < pattern.length; i++) {
      const c = pattern[i];
      if (c === "\\") i++;
      else if (c === "[") while (pattern[i] !== "]") i += pattern[i] === "\\" ? 2 : 1;
      else if (c === "(") depth++;
      else if (c === ")") {
        depth--;
        continue;
      } else if (depth) continue;
      else if (c === "|") return "";
      else if (c === "?" || c === "*" || c === "{") run = run.slice(0, -1); // may be left out
      else if (/[a-z ']/.test(c)) {
        run += c;
        continue;
      }
      if (!depth || c === "(") end();
    }
    end();
    return longest;
  }
  const smoother = grammar.english.plainer.map((rule) => ({ ...rule, always: plainTextOf(rule.said), pattern: undefined }));

  /** What says the same in plainer words, by the table "plainer" of the grammar.
   *  " | " stands between pieces asked one by one; of one after "=" only the first answer counts;
   *  what follows "#" is the Uyghur itself, with its meaning after "=" if that is not all that was asked,
   *  and what kind of word it is after a second one, if it is no whole saying. "drop" is a part that is left out,
   *  and "cut" an ending taken off the part that has it: كەلگىنىدىن is كەلگىنى. "Put" is what stands there instead. */
  // "#", "=" and "|" are the table's own marks, so any in what was asked are left out.
  const withoutMarks = (english) => (/[#=|]/.test(english) ? english.replace(/[#=|\s]+/g, " ") : english);

  const { whether } = grammar.english, whetherSaid = new RegExp(whether.pattern);

  /** "I do not know if he will come": whether he will come is that he will come or not, كېلىدىغان-كەلمەيدىغانلىقىنى. */
  function comesOrNot(said) {
    const asked = whetherSaid.exec(said);
    if (!asked) return undefined;
    const lone = Object.hasOwn(whether.lone, asked[1]) && whether.lone[asked[1]];
    const first = lone ? [{ ...inWords(lone[0], lone[2] ?? asked[1]), pos: "verb", stem: lone[1] }] : answersTo(asked[1]), told = answersTo(whether.told + asked[2]).filter((part) => part.lemma !== whether.teller);
    for (let i = told.length - 1; i >= 0 && first.length; i--) {
      const lemma = orNot(told[i]);
      if (!lemma) continue;
      told[i] = { ...inWords(lemma, told[i].meanings[0].replace(/^that /, "if ")), pos: told[i].pos, stem: told[i].stem };
      return [...first, ...told];
    }
    return undefined;
  }

  /** كەلگەنلىكىنى, "that he came", as "whether he came": كەلگەن-كەلمىگەنلىكىنى. */
  function orNot({ lemma, pos, stem }) {
    const being = whether.being.find(([is]) => lemma.includes(is));
    if (being) return lemma.replace(...being);
    if (pos !== "verb" || !stem) return undefined;
    const verb = stem.split(" ").at(-1);
    for (const before of whether.before) for (const tense of whether.tenses) for (const owner of whether.owners) {
      const start = before ? [before] : [], rest = ["participle", tense, whether.ending, owner, "accusative"];
      const is = conjugate(verb, [...start, ...rest])[0];
      if (!is || !(lemma === is || lemma.endsWith(` ${is}`))) continue;
      const plain = conjugate(verb, [...start, "participle", tense])[0], not = conjugate(verb, [...start, "negative", ...rest])[0];
      return plain && not && `${lemma.slice(0, -is.length)}${plain}-${not}`;
    }
    return undefined;
  }

  const { retold: tellings } = grammar.english, idioms = tellings.idioms.map((idiom) => ({ ...idiom, pattern: new RegExp(`^(?:(.+) )?(${idiom.now}|${idiom.does}|${idiom.doing}) (${idiom.tail})$`) })), frames = tellings.frames.map((frame) => ({ ...frame, pattern: new RegExp(frame.head) })), addedTo = new RegExp(tellings.added);

  /** "He will walk into the room" is "he walked into the room" with its verb in another tense: كىردى is كىرىدۇ. */
  function retold(english) {
    const said = withoutMarks(english).trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ") || !idioms.some((idiom) => idiom.pattern.test(said))) return undefined;
    // "When will the plane take off", "I always keep my word": what was added is asked by itself.
    const added = addedTo.exec(said);
    if (added) {
      const rest = toldAs(said.replace(added[0], added[2] ? " " : "").trim(), !!added[1]);
      return rest && [...answersTo(added[1] ?? added[2]).slice(0, 1), ...rest];
    }
    return toldAs(said, false);
  }

  /** "Told" is that a question word asks already, so that the verb does not: "when will he come" is قاچان كېلىدۇ. */
  function toldAs(said, told) {
    for (const idiom of idioms) {
      const found = idiom.pattern.exec(said);
      if (!found) continue;
      for (const frame of frames) {
        const head = found[2] === idiom[frame.form ?? "now"] && frame.pattern.exec(found[1] ?? "");
        if (!head || (frame.order && idiom.noOrder) || (idiom.who && (frame.order || !new RegExp(`^(?:${idiom.who})$`).test(head[1])))) continue;
        const who = frame.order ? "you" : head[1], past = `${who} ${idiom.was} ${found[3]}`;
        // "I hit the nail" is past already.
        if (past === said) continue;
        const parts = answersTo(past);
        for (let i = 0; i < parts.length; i++) {
          const lemma = inTense(parts[i].lemma, idiom.stem ?? (parts[i].pos === "verb" ? parts[i].stem : ""), frame, told);
          if (!lemma) continue;
          const meaning = parts[i].meanings[0], now = frame.shown.replace(/now|does|doing/, (form) => idiom[form]).replace(/^is /, who === "i" ? "am " : /^(?:you|we|they)$/.test(who) ? "are " : "is ");
          const person = /^(?:I|you|he|she|it|we|they) /.exec(meaning)?.[0] ?? "";
          const object = meaning.includes(found[3].split(" ").at(-1)) ? ` ${found[3]}` : meaning.endsWith(` ${found[3].split(" ")[0]}`) ? ` ${found[3].split(" ")[0]}` : "";
          const verb = { ...inWords(lemma, (frame.order || frame.wish ? "" : person) + now + object), pos: "verb", stem: parts[i].stem };
          const wish = frame.wish ? answersTo(`${found[1]} come`).filter((part) => part.lemma.startsWith(frame.wish)) : [];
          return frame.wish && !wish.length ? undefined : [...parts.slice(0, i), ...wish, verb, ...parts.slice(i + 1)];
        }
      }
    }
    return undefined;
  }

  /** كىردى in the tense of a frame, for whom it was said: كىرىدۇ, كىرەلەيدۇ, كىرىشى كېرەك. */
  function inTense(lemma, stem, { tense, end = "" }, told) {
    const verb = (stem ?? "").split(" ").at(-1);
    if (!verb) return undefined;
    for (const before of tellings.before) for (const [who, whose] of tellings.people) {
      const was = conjugate(verb, [...before, "past", who])[0];
      if (!was || !(lemma === was || lemma.endsWith(` ${was}`))) continue;
      const is = conjugate(verb, [...before, ...tense.filter((tag) => !(told && tag === "question")).map((tag) => (tag === "who" ? who : tag === "whose" ? whose : tag))])[0];
      return is && lemma.slice(0, -was.length) + is + end;
    }
    return undefined;
  }

  function smoothed(english) {
    const said = withoutMarks(english).trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const isOrNot = comesOrNot(said);
    if (isOrNot) return isOrNot;
    for (const rule of smoother) {
      if (!said.includes(rule.always)) continue;
      const pattern = (rule.pattern ??= new RegExp(rule.said)), { as, back = [], drop, cut, put = "", stem } = rule;
      if (!pattern.test(said)) continue;
      const parts = said.replace(pattern, as).split(" | ").map((piece) => (piece.startsWith("#") ? [{ ...inWords(piece.slice(1).split("=")[0], piece.split("=")[1] ?? english.trim().replace(/[.?!]+$/, "")), pos: piece.split("=")[2] ?? "interjection" }] : piece.startsWith("=") ? answersTo(piece.slice(1)).slice(0, 1) : answersTo(piece.trim())));
      if (parts.some((part) => part.length === 0) || (cut && !parts.flat().some((part) => part.lemma.endsWith(cut)))) continue;
      return parts.flat().filter((part) => part.lemma !== drop).map((part) => {
        const meaning = back.reduce((text, [from, to]) => text.replace(from, to), part.meanings[0]);
        const lemma = cut && part.lemma.endsWith(cut) ? part.lemma.slice(0, -cut.length) + put : part.lemma;
        return meaning === part.meanings[0] && lemma === part.lemma ? part : { ...inWords(lemma, meaning), pos: part.pos, stem: lemma === part.lemma ? part.stem : stem ?? part.stem };
      });
    }
    return undefined;
  }

  /** "Page ten" and "bus number five" are the tenth page and the fifth bus. */
  const named = new RegExp(grammar.numbers.named.pattern);
  function numbered(english) {
    const found = named.exec(english.trim().toLowerCase().replace(/[.?!]+$/, "")), number = found && count(found[3].replaceAll("-", " "));
    return number ? answersTo(`${found[1]}the ${nth(number)} ${grammar.numbers.named.as[found[2]] ?? found[2]}${found[4] ?? ""}`) : undefined;
  }

  function plainer(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const usual = () => answersTo(said.replace(" ", "  ")), made = (lemma, meaning, pos, stem) => ({ ...inWords(lemma, meaning), pos, stem });
    // "I lie on the bed" tells no lies.
    const lying = /^(?!to )(.*\b)(lies?|lying|lay) (?:down ?)?((?:in|on|under|there|here|beside|next to|by)\b.*|(?<=down))$/.exec(said), forms = { lie: "recline", lies: "reclines", lying: "reclining", lay: "reclined" };
    if (lying) return answersTo(`${lying[1]}${forms[lying[2]]} ${lying[3]}`).map((part) => (part.stem === "يات" ? made(part.lemma, part.meanings[0].replace(forms[lying[2]], lying[2]), part.pos, part.stem) : part));
    const both = /^(?!.* and )both (?:of )?((?:my|your|his|her|our|their) [a-z]+) ((are|were) ([a-z]+)s|.+)$/.exec(said);
    if (both) {
      const parts = both[4] ? answersTo(`one of ${both[1]} ${both[3] === "are" ? "is" : "was"} a ${both[4]}`) : answersTo(said.replace(/^both (?:of )?/, "both  of ")), one = parts.findIndex((part) => part.lemma === "بىرى");
      return one < 0 ? (both[4] ? undefined : parts) : parts.map((part, i) => (i === one ? made("ئىككىسى", "both", "pronoun", "ئىككى") : both[4] && part === parts.at(-1) ? made(part.lemma, both[2], part.pos, part.stem) : part));
    }
    const which = /^(the|my|a|an) ([a-z]+) on the (left|right)((?: (?!side\b).+)?)$/.exec(said);
    if (which) return [made(which[3] === "left" ? "سول تەرەپتىكى" : "ئوڭ تەرەپتىكى", `on the ${which[3]}`, "adjective", "تەرەپ"), ...answersTo(`${which[1]} ${which[2]}${which[4]}`).slice(0, which[4] ? undefined : 1)];
    const first = /^(in the (?:morning|evening|afternoon)|at night),? ((?:i|you|he|she|it|we|they|(?:the|my|your|his|her|our|their) [a-z]+) .+)$/.exec(said);
    if (first) return [...answersTo(first[1]).slice(0, 1), ...answersTo(first[2])];
    if (/\bon the (?:left|right)$/.test(said)) return answersTo(`${said} side`);
    if (/ to have children$/.test(said)) return answersTo(said.replace(/children$/, "a child"));
    const angry = /^(.*\bangry) (?:with|at) (me|you|him|her|us|them|(?:the|my|your|his|her|our|their) [a-z]+)$/.exec(said);
    if (angry) {
      const parts = answersTo(angry[1]), whom = answersTo(`from ${angry[2]}`);
      return parts.length && whom.length === 1 ? [...parts, made(whom[0].lemma, `with ${angry[2]}`, whom[0].pos, whom[0].stem)] : undefined;
    }
    const told = /^((i|you|he|she|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) said (?:that )?(i|you|he|she|it|we|they|(?:the|my|your|his|her|our|their) [a-z]+) (?:would|will) (.+)$/.exec(said);
    if (told) {
      const [first, ...rest] = answersTo(`he knows that ${told[3]} will ${told[4]}`).slice(1), who = answersTo(`${told[1]} told`);
      if (![first, ...rest].some((part) => /(?:لىق|لىك)[^ ]*نى$/.test(part?.lemma)) || !who.length) return undefined;
      const same = told[1] === told[3] || (!told[2] && /^(?:he|she)$/.test(told[3]));
      return [...who.slice(0, -1), made(who.at(-1).lemma, told[2] ? `${told[2] === "i" ? "I" : told[2]} said` : "said", "verb", who.at(-1).stem),
        same ? { ...first, ...inWords(first.lemma.replace(/^(?:مېنىڭ|سىزنىڭ|ئۇنىڭ|بىزنىڭ|ئۇلارنىڭ) /, ""), first.meanings[0]), pos: first.pos, stem: first.stem } : first, ...rest];
    }
    const time = /^(?!.*\b(?:early|late|at|o'clock)\b)(?:(.+) )?in the morning$/.exec(said);
    if (time) return [...(time[1] ? answersTo(time[1]) : []), made("ئەتىگەندە", "in the morning", "adverb", "ئەتىگەن"), ...(time[1] ? [] : usual())];
    const come = /^(.*\b(?:come|comes|came|coming)) (in the (?:evening|afternoon))$/.exec(said);
    if (come) return [...answersTo(come[1]), ...answersTo(come[2]).slice(0, 1)];
    const own = /^(i|we) (?:want|would like) to have (?:an? )?((?:big |small |new |good )?(?:dog|cat|horse|cow|sheep|car|house|garden|bicycle|bike|son|daughter|family|shop))$/.exec(said);
    if (!own) return undefined;
    const parts = answersTo(`${own[1] === "i" ? "my" : "our"} ${own[2]} came`).slice(0, -1);
    return parts.length ? [...parts, made(own[1] === "i" ? "بولسا دەيمەن" : "بولسا دەيمىز", `${own[1] === "i" ? "I" : "we"} would like to have`, "verb", "بولسا دە")] : undefined;
  }

  /** Short everyday sentences: "I am still learning Uyghur", "I will be back soon", "is it cold outside", "I love you very much", "I love you more than him", "where can I find a taxi", and "close the window, it is cold". */
  function everyday(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const usual = () => answersTo(said.replace(" ", "  ")), made = (lemma, meaning, pos, stem) => ({ ...inWords(lemma, meaning), pos, stem }), isSaid = (part) => part && part.pos !== "noun" && !part.meanings[0].startsWith("to ");
    // The words between "me" and "love" in one answer of several words: سىزنى بەك ياخشى كۆرىمەن.
    const within = (parts, words) => (parts.length === 1 && isSaid(parts[0]) && /^(مەن|[^ ]+نى) (.+)$/.test(parts[0].lemma) ? [made(parts[0].lemma.replace(/^(مەن|[^ ]+نى) (.+)$/, `$1 ${words} $2`), said.replace(/\bi\b/g, "I"), "verb", parts[0].stem)] : undefined);
    const still = /^((?:i am|(?:you|we|they) are|(?:he|she|it) is|(?:the|my|your|his|her|our|their) [a-z]+ (?:is|are))) still ([a-z]+ing\b.*)$/.exec(said);
    if (still) {
      const parts = answersTo(`${still[1]} ${still[2]}`), has = (list) => list.some((part) => /[ىۇۈ]ۋات/.test(part.lemma));
      return has(parts) && !has(usual()) ? parts.toSpliced(parts.findIndex((part) => part.pos === "verb"), 0, made("تېخى", "still", "adverb", "تېخى")) : undefined;
    }
    const soon = /^(?!see you|.*\bwell\b)(.+) soon$/.exec(said);
    if (soon) {
      const parts = /\bback$/.test(soon[1]) ? answersTo(soon[1]) : usual().filter((part) => part.lemma !== "پات");
      return parts.length && parts.some((part) => part.pos === "verb") && parts.every((part) => !part.meanings[0].startsWith("to ")) && (/\bback$/.test(soon[1]) || parts.length < usual().length) ? [...parts, made("پات ئارىدا", "soon", "adverb", "پات ئارىدا")] : undefined;
    }
    const out = /^((?:is|was|will) it(?: be)?|it(?: is|'s| was| will be)) ([a-z ]+) outside$/.exec(said);
    if (out) {
      const parts = answersTo(`${out[1]} ${out[2]}`);
      return parts.length === 1 && parts[0].pos === "adjective" ? [made("سىرت", "outside", "noun", "سىرت"), parts[0]] : undefined;
    }
    const much = /^(?!.*(?:n't|\bnot\b))(.*\b(?:love|like|miss)(?:s|d|ed|es)?\b.*) very much$/.exec(said);
    if (much) {
      const parts = answersTo(much[1]);
      return within(parts, "بەك") ?? (parts.length > 1 && parts[0].pos === "verb" && isSaid(parts[0]) ? [...parts, made("بەك", "very much", "adverb", "بەك")] : undefined);
    }
    const more = /^((?:i|you|he|she|we|they) (?:love|like)s? (?:me|you|him|her|us|them)) more than .+$/.exec(said);
    if (more) {
      const than = usual().find((part) => part.meanings[0].startsWith("than ")), parts = answersTo(more[1]);
      if (!than) return undefined;
      return within(parts, `${than.lemma} بەكرەك`) ?? (parts.length === 2 && isSaid(parts[0]) ? [...parts, than, made("بەكرەك", "more", "adverb", "بەكرەك")] : undefined);
    }
    if (/^where (?:can|could|did|do|will|should|may) .*\bfind\b/.test(said)) return usual().map((part) => (part.lemma === "قەيەردە" ? made("قەيەردىن", "where", "pronoun", "قەيەر") : part));
    const after = /^((?:please )?(?:be careful|be quiet|good night)|(?:please )?(?:close|open|wait|sit|stop|come|eat|drink|take|turn|put|give|bring|wake|get|go|listen|look|help)\b[^,]*), ((?:i|you|he|she|it|we|they|the|my|your|his|her|our|their)\b[^,]+|sleep well)$/.exec(said);
    if (!after) return undefined;
    const [first, ...others] = answersTo(after[1]), told = /^(?:please )?be |^good/.test(after[1]) ? [first] : isSaid(first) ? [first, ...others] : first?.pos === "verb" ? [made(conjugate(first.stem, ["imperative", "2sg-polite"])[0], first.meanings[0].slice(3).split(", ")[0], "verb", first.stem), ...others] : [];
    const then = after[2] === "sleep well" ? [made("ياخشى ئۇخلاڭ", "sleep well", "verb", "ئۇخلا")] : answersTo(after[2]);
    return told.length && then.length ? [...told, ...then] : undefined;
  }

  /** What is weighed or joined: "I like tea more than coffee", "the older the better", "tired and hungry", "hurry up or we will be late", and also "I know which man came" and "I made him read the book". */
  function weighed(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ")) return undefined;
    const usual = () => answersTo(said.replace(" ", "  ")), made = (lemma, meaning, pos, stem) => ({ ...inWords(lemma, meaning), pos, stem }), isTo = (part) => part?.pos === "verb" && part.meanings[0].startsWith("to ");
    const asOrder = (parts) => (isTo(parts[0]) ? [made(conjugate(parts[0].stem, ["imperative", "2sg-polite"])[0], parts[0].meanings[0].slice(3), "verb", parts[0].stem), ...parts.slice(1)] : parts);
    const the = /^the ([a-z]+er|(?:more|less) [a-z]+) the ([a-z]+er|(?:more|less) [a-z]+)$/.exec(said);
    if (the) {
      const [first, then] = [the[1], the[2]].map((word) => answersTo(word)[0]?.lemma.replace(/ر(?:اق|ەك)$/, ""));
      return first && then && !/^(?:more|sooner)$/.test(the[1]) ? [made(`قانچە ${first} بولسا شۇنچە ${then}`, said, "adjective", then)] : undefined;
    }
    if (/\b(?:like|likes|love|loves)\b .+ more than /.test(said)) {
      const parts = usual(), than = parts.findIndex((part) => part.meanings[0].startsWith("than ")), more = parts.findIndex((part) => part.lemma === "تېخىمۇ"), verb = parts.findIndex((part) => part.pos === "verb"), thing = parts[verb + 1];
      if (than < 0 || more < 0 || verb < 0 || thing?.pos !== "noun" || than === verb + 1) return undefined;
      return [...parts.slice(0, verb + 1), thing.lemma === thing.stem ? { ...thing, ...inWords(`${thing.lemma}نى`, thing.meanings[0]), meanings: thing.meanings, pos: "noun", stem: thing.stem } : thing, parts[than], made("بەكرەك", "more", "adverb", "بەكرەك")];
    }
    if (/^(?:please )?[a-z]+ some [a-z]+$/.test(said)) return isTo(usual()[0]) ? asOrder(usual()) : undefined;
    const work = /^(?:please )?(?:do|finish) your (home)?work$/.exec(said);
    if (work) return [work[1] ? made("ئىشلەڭ", "do", "verb", "ئىشلە") : made("قىلىڭ", "do", "verb", "قىل"), ...answersTo(said.replace(/\b(?:do|finish)\b/, "see")).slice(-1)];
    const out = /^(i|you|he|she|we|they) (?:(?:have|has) )?(?:ran|run) out of ([a-z]+)$/.exec(said);
    if (out) {
      const whose = answersTo(`${{ i: "my", you: "your", he: "his", she: "her", we: "our", they: "their" }[out[1]]} ${out[2]} came`);
      return whose.length === 2 ? [whose[0], made("تۈگەپ قالدى", "ran out", "verb", "تۈگەپ قال")] : undefined;
    }
    const two = /^((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) (?:is|are|am|was|were) )([a-z]+) and ([a-z]+)$/.exec(said);
    if (two) {
      const [one, other] = [two[2], two[3]].map((word) => answersTo(two[1] + word)), are = (parts) => ["adjective", "interjection", ...(/ing and [a-z]+ing$/.test(said) && usual().at(-1)?.pos === "noun" ? ["verb"] : [])].includes(parts.at(-1)?.pos) && !isTo(parts.at(-1));
      return are(one) && are(other) && (/^(?:i|you|he|she|it|we|they) /.test(said) ? [one[0], other[0]] : [one[1], other[1]]).every(Boolean) ? [...one.slice(0, /^(?:i|you|he|she|it|we|they) /.test(said) ? 1 : 2), made("ۋە", "and", "conjunction", "ۋە"), ...other.slice(/^(?:i|you|he|she|it|we|they) /.test(said) ? 0 : 1).slice(0, 1)] : undefined;
    }
    const which = /^(.*\b(?:know|knows|knew|remember|forgot|tell me|told me|asked me|ask him)) which ([a-z]+) ((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )?((?:[a-z]+ )*[a-z]+)(?<! in| at| to| from| on)$/.exec(said);
    if (which) {
      const ask = made("قايسى", "which", "pronoun", "قايسى"), parts = answersTo(which[3] ? `${which[1]} what ${which[3]}${which[4]}` : `${which[1]} that the ${which[2]} ${which[4]}`), at = parts.findIndex((part) => (which[3] ? part.lemma === "نېمە" : part.pos === "noun" && /نىڭ$/.test(part.lemma))), thing = answersTo(which[2])[0];
      if (at < 0 || !/(?:لىق|لىك)[^ ]*نى$/.test(parts.at(-1).lemma) || thing?.pos !== "noun") return undefined;
      return which[3] ? [...parts.slice(0, at), ask, made(`${thing.lemma}نى`, which[2], "noun", thing.stem), ...parts.slice(at + 1)] : [...parts.slice(0, at), ask, ...parts.slice(at)];
    }
    const or = /^((?:please )?(?!(?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )[a-z]+(?: [a-z]+){0,4}),? or ((?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) (?:will|won't|will not) .+)$/.exec(said);
    if (or) {
      const first = or[1] === "hurry up" ? [made("تېز بولۇڭ", "hurry up", "interjection", "تېز بول")] : asOrder(answersTo(or[1]).slice(0, or[1].includes(" ") ? undefined : 1)), then = answersTo(or[2]);
      return /(?:ڭ|ڭلار)$/.test(first[0]?.lemma) && then.length ? [...first, made("بولمىسا", "or", "conjunction", "بولمىسا"), ...then] : undefined;
    }
    const wait = /^((?:please )?wait) ((?:until|till) .+)$/.exec(said);
    if (wait) return [made("كۈتۈڭ", "wait", "verb", "كۈت"), ...answersTo(wait[2])];
    const makes = /^((?:i|you|he|she|we|they) made) (me|him|her|us|them|(?:the|my|your|his|her|our|their) [a-z]+) ([a-z]+) ((?:the|my|your|his|her|our|their|a|an|some) .+)$/.exec(said);
    if (!makes) return undefined;
    const does = answersTo(`${makes[1]} ${makes[2]} ${makes[3]}`), to = answersTo(`give ${makes[2]} bread`)[1], what = answersTo(`he saw ${makes[4]}`).slice(1);
    return does.length === 2 && does[0].meanings[0].includes("made") && /[غقكگڭ][اە]$/.test(to?.lemma) && what.length ? [does[0], to, ...what] : undefined;
  }

  /** "Where is he living" is about staying, not being alive; "which book did your brother buy" is as "which book did he buy", with who; and "who cooked it" as "he cooked it". */
  function questioned(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    if (said.includes("  ") || !/^(?:what|where|when|why|how|who|which|whose) /.test(said)) return undefined;
    const isSaid = (part) => part.pos === "verb" && !part.meanings[0].startsWith("to "), isBroken = (parts) => !parts.some((part) => isSaid(part) || part.pos === "interjection") || parts.some((part) => part.pos === "verb" && !isSaid(part));
    const reworded = (parts, from, to) => parts.map((part) => ({ ...part, meanings: part.meanings.map((meaning) => meaning.replace(from, to)) }));
    const doing = /^(what (?:is|are|was|were|am) (?:(?:i|you|he|she|it|we|they)|(?:the|my|your|his|her|our|their) [a-z]+) )doing( .+)?$/.exec(said);
    if (doing && said !== "what are you doing") return reworded(answersTo(`${doing[1]}sleeping${doing[2] ?? ""}`), "sleeping", "doing").map((part) => (part.lemma.startsWith("ئۇخلاۋات") ? { ...part, ...inWords(part.lemma.replace("ئۇخلا", "قىلى"), part.meanings[0]), pos: "verb", stem: "قىل" } : part));
    // "Where were you" was some time ago.
    const wasIn = /^where (?:was|were) (?:(i|you|he|she|it|we|they)|((?:the|my|your|his|her|our|their) [a-z]+))( (?:yesterday|today|before|last [a-z]+|this [a-z]+|on [a-z]+|then))?$/.exec(said);
    if (wasIn) return [{ ...inWords(`قەيەردە ${{ i: "ئىدىم", you: "ئىدىڭىز", we: "ئىدۇق" }[wasIn[1]] ?? "ئىدى"}`, said.slice(0, said.length - (wasIn[3] ?? "").length)), pos: "pronoun", stem: "قەيەر" }, ...(wasIn[2] ? answersTo(`${wasIn[2]} came`).slice(0, -1) : []), ...(wasIn[3] ? answersTo(`he came${wasIn[3]}`).slice(1) : [])];
    const living = /^((?:where|when|why|how|who) (?:is|are|was|were|am) (?:i |you |he |she |it |we |they |(?:(?:the|my|your|his|her|our|their) [a-z]+) )?)living( .+)?$/.exec(said);
    if (living) return reworded(answersTo(`${living[1]}staying${living[2] ?? ""}`), "staying", "living");
    if (/^how (?=(?:are|is|were|was) (?:you|he|she|we|they|(?:(?:the|my|your|his|her|our|their) [a-z]+)) (?!doing$)[a-z]+ing\b)/.test(said)) return [{ ...inWords("قانداق", "how"), pos: "determiner" }, ...answersTo(said.replace(/^how /, "why ")).slice(1)];
    const sub = /^((?:what|where|when|why|how|who|which|whose) (?:[a-z]+ ){0,3}?(?:(?:do|does|did|will|can) |(?:is|are|was|were) (?=[a-z]+ [a-z]+ [a-z]+ing\b)))((?:(?:the|my|your|his|her|our|their) [a-z]+)) (.+)$/.exec(said), usual = () => answersTo(said.replace(" ", "  "));
    if (sub && isBroken(usual())) {
      const parts = answersTo(`${sub[1].replace(/\bdo $/, "does ").replace(/\bare $/, "is ").replace(/\bwere $/, "was ")}he ${sub[3]}`), at = parts.findIndex(isSaid), who = answersTo(`${sub[2]} came`).slice(0, -1);
      return at > 0 && who.length ? (/^(?:which|whose) /.test(said) ? [...who, ...parts] : [...parts.slice(0, at), ...who, ...parts.slice(at)]) : undefined;
    }
    // What "which book" was read is قايسى كىتابنى, and where one lives قايسى شەھەردە.
    if (/^(?:which|whose) (?!.*\b(?:take|taking|catch|ride)\b)[a-z]+ (?:[a-z]+ )?(?:do|does|did|are|is|was|were|will|can|should|have|has) (?:i|you|he|she|we|they)\b/.test(said)) {
      const inIt = /^(which [a-z]+ .+ (?:live|living|work|working|stay|staying|sleep|sleeping|study|studying|born)) (?:in|at)$/.exec(said), parts = inIt ? answersTo(inIt[1].replace(" ", "  ")) : usual(), last = parts.findLastIndex(isSaid), verb = parts[last], at = parts[0]?.meanings[0] === "which one" ? 0 : 1, thing = parts[at];
      if (last !== at + 1 || !(at ? thing.pos === "noun" && (said.startsWith("whose") ? /ى$/.test(thing.lemma) : thing.lemma === thing.stem) : thing.lemma === "قايسىسى") || parts.slice(last + 1).some((part) => part.lemma.endsWith("نى"))) return undefined;
      const lemma = inIt ? at && decline(thing.stem, ["locative"])[0] : grammar.english.objects.verbs.includes(verb.stem) && `${thing.lemma}نى`;
      return lemma ? parts.map((part, i) => (i === at ? { ...part, ...inWords(lemma, part.meanings[0]), meanings: part.meanings, pos: part.pos, stem: part.stem } : part)) : undefined;
    }
    const who = /^who ((?:will |can |has |did not |does not )?)([a-z]+)( .+)?$/.exec(said);
    if (!who || said === "who left" || ["is", "are", "was", "were", "am", "do", "does", "did", "will", "can", "has", "have", "else", "would", "should"].includes(who[2]) || !isBroken(usual())) return undefined;
    const does = answersTo(`he ${who[1]}${who[2]}${who[3] ?? ""}`);
    return does.some(isSaid) ? [{ ...inWords("كىم", "who"), pos: "pronoun" }, ...reworded(does, /^he /, "")] : undefined;
  }

  /** "My name is Joshua" has no Uyghur for Joshua, "how many times a day" is كۈندە قانچە قېتىم, and "a room for three nights" ئۈچ كېچىلىك ياتاق. */
  function visiting(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    const { words } = grammar.english.wholly;
    if (Object.hasOwn(words, said)) return [{ ...inWords(words[said], english.trim().replace(/[.?!]+$/, "")), pos: "interjection" }];
    const name = /^my name is ([a-z]+)$/.exec(said);
    if (name) return searchPhrase(name[1], name[1]).length ? undefined : [{ ...inWords("مېنىڭ ئىسمىم", "my name is …"), pos: "interjection" }];
    const times = /^(how many times) (?:a|each|per) (day|week|month|year)( .+)?$/.exec(said);
    if (times) {
      const whole = answersTo(`${times[1]}${times[3] ?? ""}`);
      if (whole[0]?.lemma !== "قانچە قېتىم") return undefined;
      const first = { ...inWords(`${{ day: "كۈندە", week: "ھەپتىدە", month: "ئايدا", year: "يىلدا" }[times[2]]} قانچە قېتىم`, `how many times a ${times[2]}`), pos: "adverb" };
      return times[3] ? [first, ...whole.slice(1)] : [first];
    }
    const room = /^(.+ )a room for ([a-z]+|[0-9]+) (people|persons|nights?)( please)?$/.exec(said);
    if (room && count(room[2]) > 0 && !/^(?:please give me )?a room for (?:one|two) nights?(?: please)?$/.test(said)) {
      const parts = answersTo(`${room[1]}a room${room[4] ?? ""}`), many = answersTo(room[2])[0].lemma, at = parts.findIndex((part) => /(^| )ئۆي/.test(part.lemma));
      if (at < 0) return undefined;
      const lemma = parts[at].lemma.replace("ئۆيىڭىز", "ياتىقىڭىز").replace("ئۆي", "ياتاق").replace("يات", `${many} ${room[3].startsWith("night") ? "كېچىلىك" : "كىشىلىك"} يات`);
      return parts.map((part, i) => (i === at ? { ...inWords(lemma, part.meanings[0].replace("room", `room for ${room[2]} ${room[3]}`)), pos: part.pos, stem: part.stem } : part));
    }
    const photo = /^(.*\b)?((?:take|takes|took) (?:a|some) (?:photos?|pictures?)) of (.+)$/.exec(said);
    if (photo) {
      const [taken, seen] = [answersTo(`${photo[1] ?? ""}${photo[2]}`), answersTo(`i saw ${photo[3]}`)];
      return taken.length && seen.length > 1 && seen[0].pos === "verb" ? [taken[0], ...seen.slice(1)] : undefined;
    }
    if (/(?:photos?|pictures?) (?:here|there)$/.test(said) && !english.includes("  ")) return answersTo(said.replace(/ (here|there)$/, "  $1")).map((part) => (/^(بۇ|ئۇ) يەرگە$/.test(part.lemma) ? { ...inWords(part.lemma.replace("گە", "دە"), part.meanings[0]), pos: "noun", stem: part.stem } : part));
    const only = /^(i|you|we|they|he|she) only (speak|speaks|know|knows|understand|understands|eat|eats|drink|drinks|have|has|want|wants|need|needs) (a little|a few .+)$/.exec(said);
    return only ? answersTo(`${only[1]} ${only[2]} only ${only[3]}`) : undefined;
  }

  /** "Two cups of tea please" is asking to be given them, "a table for two" ئىككى كىشىلىك, and "it fits me" ماڭا ماس كېلىدۇ. */
  function ordered(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "").replace(/, please$/, " please").replace(/^(i|we)['’]ll /, "$1 will ");
    const table = /^(.*\b)?a table for ([a-z]+|[0-9]+)(?: people)?( please)?$/.exec(said);
    if (table) {
      const parts = answersTo(`${table[1] ?? ""}a table${table[3] ?? ""}`), many = answersTo(table[2])[0], at = parts.findIndex((part) => part.lemma.startsWith("ئۈستەل"));
      if (at < 0 || !(count(table[2]) > 0)) return undefined;
      const lemma = `${many.lemma} كىشىلىك ${parts[at].lemma}`;
      return parts.slice(0, (table[1] || table[3]) ? undefined : 1).map((part, i) => (i === at ? { ...inWords(lemma, `table for ${table[2]}`), pos: "noun", stem: part.stem } : part));
    }
    const suits = /^(.+) (fits?|suits?) (me|you|him|her|us|them)$/.exec(said);
    if (suits) {
      const [found, who] = [answersTo(`${suits[1]} ${suits[2].replace("fit", "suit")}`), answersTo(`to ${suits[3]}`)[0]];
      return found.some((part) => part.lemma.startsWith("ماس ")) ? [...found, who] : undefined;
    }
    if (/^how much is (?:it|this|that|everything) (?:altogether|in total|in all|all together)$/.test(said)) return [{ ...inWords("جەمئىي قانچە پۇل", said), pos: "interjection" }];
    if (/^how much are (these|those)$/.test(said)) return [{ ...inWords(said.endsWith("these") ? "بۇلار قانچە پۇل" : "ئۇلار قانچە پۇل", said), pos: "interjection" }];
    const other = said.replace(/^((?:(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another|the|without|with) (?!(?:minute|moment|second|hour)s?\b).+)|this one|that one|this|that) please$/, "please give me $1").replace(/^(?:can|could|may) (i|we) (?:please )?have ((?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another) .* of .+?)(?: please)?$/, (_, who, thing) => `can you give ${who === "i" ? "me" : "us"} ${thing}`)
      .replace(/^(i|we) (?:will|[’']ll) have (?=(?:the|this|that|(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|[0-9]+|some|another) [a-z]+ of) (?!(?:baby|time|chance|money|results?|opportunity)\b))/, "$1 will take ").replace(/^(is|was) ((?:this|that|the) (?:table|room|chair|bed)) free$/, "$1 $2 empty").replace(/\b(too|very) big (?=for )/, "$1 large ").replace(/\b(do you have|is there) (a [a-z]+er) size$/, "$1 $2 one");
    return other === said ? undefined : answersTo(other);
  }

  /** "Take a taxi to the airport" is going there by taxi, "walk to school" going on foot, and "you can eat anything" ھەرقانداق نەرسىنى. */
  function travelled(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    const missed = /^(.* )?(miss|missed|misses) ((?:the|a|an|my|your|his|her|our|their|this|that) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat|flight|class|lesson|meeting))$/.exec(said);
    if (missed) {
      // The two blanks keep this from being asked again.
      const [late, thing] = [answersTo(`${missed[1] ?? ""}${missed[2]} the  bus`)[0], answersTo(`to ${missed[3]}`)[0]];
      return late?.pos === "verb" && thing ? [{ ...late, meanings: late.meanings.map((meaning) => meaning.replace(/ the +bus/, "")) }, thing] : undefined;
    }
    if (/^(?!anything$)(?!(?:do|does|did|is|are|was|were|am|can|could|will|would|have|has|had|if) )(?!.*\b(?:not|never|without|if|hardly|nor|than|nobody|no|there)\b)(?!.*['’]t\b)((?:.* )?)(?<!\b(?:have|has|had) )anything(?! (?:else|but|like|to|about))\b/.test(said)) {
      const parts = answersTo(said.replace("anything", "everything").replace(/\bask (me|him|her|us|them) (?=everything\b)/, "ask from $1 ")), at = parts.findIndex((part) => /\b(everything|all)\b/.test(part.meanings[0]) && part.lemma.startsWith("ھەم"));
      if (at < 0) return undefined;
      return parts.map((part, i) => (i === at ? { ...inWords(part.lemma.endsWith("نى") ? "ھەرقانداق نەرسىنى" : "ھەرقانداق نەرسە", "anything"), pos: "noun" } : part));
    }
    const go = { take: "go", takes: "goes", took: "went", taken: "gone", taking: "going", walk: "go", walks: "goes", walked: "went", walking: "going" }, get = { take: "get", takes: "gets", took: "got", taken: "got", taking: "getting" };
    const other = said.replace(/\b(take|takes|took|taken|taking) (?:the |an? )(taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat) (home|there|to (?:(?:the|a|an|my|your|his|her|our|their|this|that) )?[a-z]+)\b/, (_, take, by, to) => `${go[take]} ${to} by ${by}`).replace(/\b(take|takes|took|taken|taking) (?!the bus\b)((?:the|an?|this|that|the next|the last|the first) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat))\b/, (_, take, thing) => `${get[take]} on ${thing}`)
      .replace(/\b((?:get|gets|got|getting) off) (?=(?:the|a|an|my|your|his|her|our|their|this|that) (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat)\b)/, "$1 from ").replace(/\b(get|got|getting) off at (the next|this|that|the last) stop\b/, "$1 off at $2 station").replace(/\b(?<!\b(?:the|a) )(walk|walks|walked|walking) (home|there|to (?:(?:the|a|an|my|your|his|her|our|their|this|that|these|those|every|another|some|both) )?(?:(?:[a-z]+(?:'s)? ){0,3}?[a-z]+(?= (?:with|yesterday|today|tomorrow|every|in|on|at|from|and|because|when|alone|together|again)\b|$)|[a-z]+))\b/, (_, walk, to) => `${go[walk]} ${to} on foot`);
    if (/^which (?:taxi|cab|bus|train|plane|metro|subway|tram|ferry|boat) (.* )?(?:take|get on)$/.test(said)) {
      const parts = answersTo(said.replace(/(take|get on)$/, "get  on")), at = parts.findIndex((part) => part.pos === "noun");
      const dative = at >= 0 ? decline(parts[at].stem, ["dative"])[0] : undefined;
      return !dative ? parts : parts.map((part, i) => (i === at ? { ...part, ...inWords(dative, part.meanings[0] ?? ""), pos: part.pos, stem: part.stem, meanings: part.meanings, uncertain: part.uncertain } : part));
    }
    return other === said ? undefined : answersTo(/^(take|walk) /.test(said) && other.startsWith("go ") ? `please ${other}` : other);
  }

  /** "Take me home" is ئاپىرىڭ, "ask him his name" ئۇنىڭدىن سوراڭ, "pay me" ماڭا تۆلەڭ and "tell her I am here" بۇ يەردە ئىكەنلىكىمنى ئېيتىڭ. */
  function handed(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, ""), { not } = grammar.english.handed;
    const truth = /^(.*\b)?(tell|tells|told|telling) (me|you|him|her|us|them) the truth$/.exec(said);
    if (truth) {
      const [found, who] = [answersTo(`${truth[1] ?? (truth[2] === "tell" ? "please " : "")}${truth[2]} the truth`)[0], answersTo(`to ${truth[3]}`)[0]];
      return found?.lemma.startsWith("راست") && who ? [found, who] : undefined;
    }
    const tell = /^((?:.* )?(?:tell|told) (?:me|you|him|her|us|them)) (?:that )?((?:i|you|he|she|we|they|it|the [a-z]+|my [a-z]+) (?:am|is|are) .+)$/.exec(said);
    if (tell) {
      const [first, then] = [answersTo(tell[1]), answersTo(`he knows that ${tell[2]}`)];
      return first.length === 2 && first[0].pos === "verb" && then.length === 2 && then[1].lemma.includes(" ئىكەنلىكى") ? [...first, then[1]] : undefined;
    }
    const take = /\b(take|takes|took|taken|taking) ((?:me|you|him|her|it|us|them|(?:my|your|his|her|our|their|the|this|that|these|those) (?:([a-z]+) )?([a-z]+))) (home|there|to (?:(?:the|my|your|his|her|our|their|an?|this|that) )?([a-z]+))\b/.exec(said);
    if (take && ![take[3], take[4]].some((word) => not.includes(word)) && !not.includes(take[6]) && (!take[6] || ["me", "you", "him", "her", "us", "them"].includes(take[6]) || ["noun", "name"].includes(searchPhrase(take[6], take[6])[0]?.pos))) {
      const other = { take: "carry", takes: "carries", took: "carried", taken: "carried", taking: "carrying" }[take[1]], from = take.index + take[1].length;
      const rest = said.slice(from).replace(/^(.*?) there\b/, "$1 to there");
      return answersTo(said.slice(0, take.index) + other + rest).map((part) => ({ ...part, meanings: part.meanings.map((meaning) => meaning.replaceAll(other, take[1]).replaceAll("carry", "take")) }));
    }
    const other = said.replace(/\b(take|bring) ((?:him|her|it|them|(?:my|your|his|her|our|their|the|this|that|these|those) [a-z]+)) with you$/, "$1 $2 together").replace(/\b(ask|asks|asked|asking) (me|you|him|her|us|them) (?=(?:an?|some|the|my|your|his|her|our|their|this|that|two|three) )/, "$1 from $2 ").replace(/\b(send|sends|sent|sending) (me|you|him|her|us|them) (?!(?:home|to|back|away|out|there|here|for|off|by|in|on|from|with|and|today|tomorrow|yesterday)\b)/, "$1 to $2 ").replace(/\b(pay|pays|paid|paying) (me|you|him|her|us|them)\b(?! (?:back|off|a visit|attention))/, "$1 to $2");
    return other === said ? undefined : answersTo(other);
  }

  /** "He has my book" is كىتابىم ئۇنىڭدا بار, "I have had a dog for ten years" ئون يىلدىن بېرى ئىتىم بار and "what do you have" نېمىڭىز بار. */
  function holding(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "").replace(/n['’]t\b/g, " not").replace(/['’]ve\b/g, " have"), { held } = grammar.english, has = (who) => (who === "he" || who === "she" ? "has" : "have");
    const long = /^(i|you|he|she|we|they) (?:have|has) had (.+?) (?:since (.+)|for (an?|[a-z]+|\d+) ((?:minute|hour|day|week|month|year)s?))$/.exec(said);
    if (long && (long[3] || long[4].length < 3 || count(long[4]) > 0)) return answersTo(`${long[1]} ${has(long[1])} ${long[2]} since ${long[3] ?? `${/^an?$/.test(long[4]) ? "one" : long[4]} ${long[5]}`}`);
    const asked = /^how long (?:have|has) (i|you|he|she|we|they) had (.+)$/.exec(said);
    if (asked) {
      const found = answersTo(`${asked[1]} ${has(asked[1])} ${asked[2]}`);
      return found.length ? [{ ...inWords("قاچاندىن بېرى", "how long, since when"), pos: "adverb" }, ...(/^(an?|two|three) /.test(asked[2]) ? found.slice(0, 1) : found)] : undefined;
    }
    const what = /^what (do|does|did) (i|you|he|she|we|they) have(?: ((?:in|on) .+))?$/.exec(said);
    if (what) {
      const there = what[3] && answersTo(what[3])[0], lemma = `${there ? "نېمە" : held.what[what[2]]} بار${what[1] === "did" ? " ئىدى" : ""}`;
      return [{ ...inWords(lemma, `what ${what[1]} ${what[2] === "i" ? "I" : what[2]} have`), pos: "pronoun" }, ...(there ? [there] : [])];
    }
    const whole = /^(?:(do|does|did) )?(i|you|he|she|we|they|who) (?:(do|does|did) not )?(have|has|had) (it|them|(this|that|these|those|my|your|his|her|our|their|the) ([a-z]+ )?([a-z]+))( since .+| now)?$/.exec(said);
    if (!whole) return undefined;
    const [, asks, who, denies, verb, thing, , described, noun, when] = whole;
    if ([described?.trim(), noun].some((word) => held.not.includes(word)) || (asks && denies) || (described && searchPhrase(described.trim(), described.trim())[0]?.pos !== "adjective")) return undefined;
    const found = noun ? answersTo(thing) : [], things = ["determiner", "adjective"].includes(found[0]?.pos) ? found : found.slice(0, 1);
    if (noun && things.at(-1)?.pos !== "noun") return undefined;
    const isPast = [asks, denies].includes("did") || verb === "had";
    const lemma = `${held.with[who]} ${denies ? "يوق" : asks && !isPast ? "بارمۇ" : asks ? "بارمىدى" : "بار"}${isPast && !asks ? " ئىدى" : ""}`;
    const time = when && answersTo(when.trim())[0];
    return [{ ...inWords(lemma, `${asks ? `${asks} ` : ""}${who === "i" ? "I" : who} ${denies ? `${denies} not ` : ""}${verb}`), pos: "pronoun" }, ...things, ...(time ? [time] : [])];
  }

  /** "In an hour", "an hour ago" and "after a few days" as the whole of what is asked. */
  function shortTime(english) {
    const said = english.trim().toLowerCase().replace(/[.?!]+$/, "");
    const [, when, many, span] = /^(in|after|within|for) (an?|one|half an|a few) ((?:minute|hour|day|week|month|year)s?)$/.exec(said) ?? [];
    if (many === "a few") {
      const thing = searchPhrase(span, span)[0], parts = [inWords("بىر نەچچە", "a few"), thing && { ...thing, meanings: [span] }];
      inTime(parts, said);
      return parts.length === 1 ? parts : undefined;
    }
    if (when && when !== "for" && many !== "half an") return answersTo(`${when === "within" ? when : "after"} 1 ${span}`);
    if (when === "in") return answersTo(`after half an ${span}`);
    if (said === "since last year") return [{ ...inWords("بۇلتۇردىن بېرى", said), pos: "adverb", stem: "بۇلتۇر" }];
    const past = /^an? (minute|hour|day|week|month|year) (ago|later)$/.exec(said);
    return past ? answersTo(`1 ${past[1]} ${past[2]}`) : undefined;
  }

  // How many questions wait for the one being answered. Ordinary sentences need four; past
  // eight, two rewritings are undoing each other, so the words are then taken as they stand.
  // So they are at once when the same question comes round again.
  const waiting = new Set();

  function rewritten(english) {
    const question = english.toLowerCase().replace(/[.?! ]+$/, "");
    if (waiting.size > 8 || waiting.has(question)) return undefined;
    waiting.add(question);
    try {
      return retold(english) ?? smoothed(english) ?? numbered(english) ?? everyday(english) ?? plainer(english) ?? weighed(english) ?? questioned(english) ?? halved(english) ?? shortTime(english) ?? unwell(english) ?? holding(english) ?? handed(english) ?? travelled(english) ?? ordered(english) ?? visiting(english) ?? aboutWhom(english) ?? helpedTo(english) ?? allowedTo(english) ?? thusSaid(english) ?? keptObject(english) ?? countedOnes(english) ?? saidOtherwise(english) ?? feelsSo(english);
    } finally {
      waiting.delete(question);
    }
  }

  function answersTo(english) {
    const short = rewritten(english);
    if (short) return short;
    const wanted = bare(english), isUndone = isUndoing(wanted.split(" ")) || /^it is [a-z]+er$/.test(wanted);
    // "Without leaving" is no "without leave", and "it is later" no "it is late".
    // "Find it" is about finding, though "stop it" has a phrase, and "the man's name" is no name.
    const words = wanted.split(" "), isOrder = words.length === 2 && isActedOn(words, 0) === "told" && !isExact(wanted), isOwned = words.at(-2) === "s" && /^ *the /i.test(english);
    // "The clean house" is a house, though "to clean house" is to do so.
    const isSaidSo = (/^ *(an?|the) /i.test(english) && isSoAt(words, 0)) || (words.length === 2 && isTooSo(words));
    const found = wanted ? searchPhrase(english, wanted).filter((entry) => (!isUndone || entry.meanings.includes(wanted)) && !isOrder && !(isOwned && entry.pos === "name") && !(isSaidSo && entry.pos === "verb")) : [];
    const each = [...new Set(wanted.split(" "))].filter((word) => !grammar.english.skip.includes(word));
    const parted = agedOf(rightOf(plainly(wanted.split(" "), /^ *(an?|the) /i.test(english)))), more = wanted && !/^ *to /i.test(english) && compared(parted, 0);
    if (more && more.size === parted.length) return [more.entry, ...found];
    // "To the city" and "to me" have lost their "to", as "to go" does.
    const { beforeThing, split } = grammar.english;
    if (/^ *to /i.test(english) && (found[0]?.pos === "name" || beforeThing.includes(parted[0]) || grammar.english.pointers.includes(parted[0]) || split.it.includes(parted[0]) || (parted.length > 1 && count(parted[0]) > 1))) parted.unshift("to");
    // "Mine" is مېنىڭكى before مەن, but "the mine" is a thing.
    const { mine } = grammar.english;
    if (parted.length === 1 && wanted !== "his" && Object.hasOwn(mine.words, wanted) && !/^ *(an?|the|to) /i.test(english)) {
      const lemma = mine.words[wanted] + mine.ending;
      return [{ ...inWords(lemma, wanted), pos: "pronoun" }, ...found.filter((entry) => entry.lemma !== lemma)];
    }
    // "Disagree" is قوشۇلماسلىق, not to agree.
    const { opposite } = grammar.english;
    if (parted.length === 1 && Object.hasOwn(opposite.verbs, parted[0])) {
      const plain = searchPhrase(`to ${opposite.verbs[parted[0]]}`, opposite.verbs[parted[0]])[0];
      return [{ ...inWords(conjugate(plain.stem, ["negative", "verbal-noun"])[0], `to ${parted[0]}`), pos: "verb", stem: plain.stem }, ...found];
    }
    // "One of them" is ئۇلارنىڭ بىرى before the pronouns that also mean it.
    if (partAt(parted, 0)?.size === parted.length - 1) {
      const part = ended(parted, 0);
      if (part?.size === parted.length) return [...part.entries, ...found.filter((entry) => entry.lemma !== part.entries[0].lemma)];
    }
    // "At home" is ئۆيدە before the entries that only mention it.
    if (parted.length === 1 || (isExact(wanted) && parted[0] !== "to" && found.length)) return found;
    const has = hasThing(parted, 0) ?? isThing(parted, 0);
    if (has?.size === parted.length) return [has.entry, ...found];
    const things = ended(parted, 0);
    if (things?.size === parted.length && things.entries.every(Boolean) && (!found.length || parted[0] === "to" || !isKnown(wanted))) return [...things.entries, ...found];
    if (found.length) return found;
    const counted = searchCounted(wanted);
    if (counted) return [pointed(counted, english.match(/^ *(these|those) /i)?.[1].toLowerCase())];
    // "I know her" is not only "I know".
    // "I have written it" is no "have something written".
    const isHaving = parted.some((_, i) => isActedOn(parted, i) === "had"), noCausing = (entries) => (isHaving ? entries.filter((entry) => !entry.meanings.some((meaning) => /\bto have\b/.test(meaning))) : entries);
    const loosely = grammar.english.notWhole.some((opening) => wanted.startsWith(`${opening} `) && isObjectOnly(parted, opening.split(" ").length)) || isUndone || isOrder || isSaidSo || (words.length === 2 && grammar.english.pointers.includes(words[0]) && nounAt(words, 1, true)) ? [] : noCausing(searchLoosely(wanted)).filter((entry) => !isVerbTheThing(words, entry));
    if (loosely.length || each.length > 40) {
      // "She burst into tears" is one verb.
      const { persons, between } = grammar.english.told, verb = parted.findIndex((word, i) => i > 0 && !between.includes(word));
      const saying = loosely[0]?.pos === "verb" && Object.hasOwn(persons, parted[0]) && verb > 0 && told(loosely[0], parted, verb, parted.length - verb, -1, false);
      return saying ? [saying.said, ...loosely] : loosely;
    }
    const parts = partsKnown(rejoined(toldToDo(parted, english)), english.match(/^ *(an?|the|to) /i)?.[1].toLowerCase());
    if (parts.length > 1 && isWish(wanted.split(" "))) {
      const { word, meaning } = grammar.english.wish;
      const wished = parts.slice(parts[0]?.lemma === grammar.english.wish.if ? 1 : 0).filter(Boolean);
      return [{ ...inWords(word, meaning), pos: "adverb" }, ...wished.map((part) => ({ ...part, meanings: part.meanings.map((one) => one.replace(/^if /, "")) }))];
    }
    almostDid(parts, wanted.split(" "));
    neverDid(parts, wanted.split(" "));
    keepTyped(parts, wanted.split(" "));
    saidToBe(parts, wanted.split(" "));
    thoughtOfMe(parts, wanted.split(" "));
    seenDoing(parts);
    whatFor(parts);
    besides(parts, wanted);
    inTime(parts, wanted);
    // "How long have you lived here" asks since when.
    // "Give me two of these" is بۇلارنىڭ ئىككىسىنى.
    if (parts.length > 1 && parts.some((part) => part?.stem === "بەر") && /^(بۇلارنىڭ|ئۇلارنىڭ) .*ى$/.test(parts.at(-1)?.lemma ?? "")) parts[parts.length - 1] = { ...inWords(`${parts.at(-1).lemma}نى`, parts.at(-1).meanings[0]), pos: "pronoun", stem: parts.at(-1).stem };
    if (/^how long (have|has) /.test(wanted) && parts[0]?.lemma === "قانچە ئۇزۇن") parts[0] = { ...inWords("قاچاندىن بېرى", "how long, since when"), pos: "adverb" };
    eachOther(parts, wanted.split(" "));
    whichFrom(parts, wanted.split(" "));
    notOnly(parts, wanted);
    differing(parts, wanted);
    // "I remember seeing him" is about what I did: ئۇنى كۆرگەنلىكىمنى.
    if (/^(i|he|she|we|they) (remember|remembers|remembered) ([a-z]+ing|that \1) /.test(wanted)) parts.forEach((part, i) => {
      const own = part?.pos === "verb" && /^(مېنىڭ|ئۇنىڭ|بىزنىڭ|ئۇلارنىڭ) (.*نى)$/.exec(part.lemma);
      if (own) parts[i] = { ...part, ...inWords(own[2], part.meanings[0] ?? ""), pos: part.pos, stem: part.stem, meanings: part.meanings, uncertain: part.uncertain };
    });
    wayTo(parts, wanted.split(" "));
    inTongue(parts, wanted.split(" "));
    const answers = parts.filter(Boolean);
    // An unknown word or two is left out, but most of the sentence must be known.
    if (answers.length * 2 <= parts.length) return [];
    return answers.filter((a, i) => answers.findIndex((b) => b.pos === a.pos && b.lemma === a.lemma) === i);
  }

  /** A verb as an English helper makes it: كەلمەسلىك, not to come; كېلەلىمەك, to be able to come; كېلىش كېرەك, to have to come. */
  function helped(entry, { tags, after, english }, asked) {
    if (entry.pos !== "verb" || !tags) return undefined;
    const lemma = conjugate(entry.stem, tags)[0], forms = formsOf(asked);
    // The meaning asked for, or else the first.
    const meanings = entry.meanings.flatMap((meaning) => [...meaning.matchAll(/(?:^|[,;] )to ([^,;(]*[^,;( ])/g)].map((match) => match[1]));
    const meaning = meanings.find((one) => forms.includes(one)) ?? meanings[0];
    return lemma && meaning && { ...inWords(after ? `${lemma} ${after}` : lemma, `${english} ${english === "keep" ? asked.replace(/^to /, "") : meaning}`.trim()), pos: "verb", stem: entry.stem };
  }

  /** Whether some entry means just this English word or phrase, in some form. */
  const isKnown = (phrase) => /^make_[a-z]+$/.test(phrase) || formsOf(phrase).some((form) => Object.hasOwn(grammar.english.first, form) || whole.has(form) || paired.has(form));

  /**
   * "He came and sat down" becomes "he came and he sat down", and "I have a brother and a sister" "… and I have a sister".
   * After a noun, as in "my father came and sat down", an "=" stands for it. "Don't come and go" is "don't come and don't go".
   */
  function carrySubject(all) {
    const { skip, being, helpers, irregular, commands, wishes, split, told: { persons, joinedNot, asking, sameInPast } } = grammar.english;
    if (all.indexOf("and", 2) < 0) return;
    const isOrder = [4, 3, 2, 1].some((n) => n < all.length && !Object.hasOwn(persons, all[n]) && (Object.hasOwn(commands, all.slice(0, n).join(" ")) || (all[0] === "let" && Object.hasOwn(helpers, all.slice(0, n).join(" ")))));
    const isPerson = Object.hasOwn(persons, all[0]), isAsked = !isPerson && !isOrder && Object.hasOwn(asking, all[0]) && !being.includes(all[0]) && Object.hasOwn(persons, all[1]);
    const whose = split.whose.includes(all[0]) ? 1 : 0, noun = isPerson || isAsked || isOrder || skip.includes(all[whose]) ? undefined : nounAt(all, whose, false);
    if (!isPerson && !isAsked && !isOrder && !noun) return;
    const who = isPerson ? [all[0]] : isAsked ? all.slice(0, all[2] === "not" ? 3 : 2) : isOrder ? [] : ["="], start = noun ? whose + noun.size : who.length;
    const isVerb = (word) => searchPhrase(`to ${word}`, word)[0]?.pos === "verb";
    const isPast = (word) => Object.hasOwn(irregular, word) ? irregular[word] !== word && isVerb(irregular[word]) : word.endsWith("ed") && formsOf(word).slice(1).some(isVerb);
    const isDone = (word) => wasDone(word) && searchPhrase(word, word)[0]?.pos !== "adjective";
    const isPassive = being.includes(all[start]);
    // "He is a doctor and works here" is "… and he works here".
    const second = all.indexOf("and");
    if (all[start] === "is" && second > start + 1 && second + 2 < all.length && all.lastIndexOf("and") === second && /[^s]s$/.test(all[second + 1]) && !skip.includes(all[second + 1]) && (skip.includes(all[second + 2]) || grammar.english.somewhere.words.includes(all[second + 2]) || ["hard","well"].includes(all[second + 2])) && formsOf(all[second + 1]).slice(1).some(isVerb)) { all.splice(second + 1, 0, isPerson ? all[0] : "he"); return; }
    // "It was written and sent" is "… and it was sent", but "he was old and died" "… and he died".
    const isJoined = isPassive && all[start + 2] === "and" && isDone(all[start + 3]), isOver = isJoined && !isDone(all[start + 1]);
    if (isPassive && (!isJoined || (isOver && !(["was", "were"].includes(all[start]) && isPast(all[start + 3]))))) return;
    const size = isOver ? 0 : isPassive ? 1 : wishes.includes(all[start]) && all[start + 1] === "to" ? 2
      : [4, 3, 2, 1].find((n) => start + n < all.length && Object.hasOwn(helpers, all.slice(start, start + n).join(" "))) ?? (["will", "ll", "would", "d"].includes(all[start]) ? 1 : 0);
    const opening = [...who, ...all.slice(start, start + size)], isHelped = size > 0 || isAsked, owns = !isHelped && ["have", "has", "had"].includes(all[start]);
    for (let i = start + size + 1; i + 1 < all.length; i++) {
      const next = all[i + 1];
      if (joinedNot.includes(all[i]) || (Object.hasOwn(persons, next) && all[i] === "and")) return;
      if (all[i] !== "and") continue;
      const owned = owns && hasThing([...who, ...all.slice(start, i)], 0)?.size === who.length + i - start && hasThing([...who, all[start], ...all.slice(i + 1)], 0) ? [...who, all[start]] : undefined;
      // "He did not eat and went to bed" did go, and "she sat down and read a book" did read.
      const isOver = !isPassive && (opening.includes("did") || opening.includes("didn")) && !skip.includes(next) && isPast(next), after = all[i + 2] ?? "";
      const isRead = !isPassive && !isHelped && isPast(all[start]) && sameInPast.includes(next) && !isPast(next) && (grammar.english.beforeThing.includes(after) || Object.hasOwn(grammar.english.objects.pronouns, after));
      const carried = owned ?? (isOver ? who : isRead ? [...who, "did"] : opening);
      if (!owned && !isOver && !isRead) {
        if (skip.includes(next)) return;
        // "I will eat and sleep" and "I ate and slept", but "I will eat bread and fish" and "the school bag and book".
        const goesOn = isPassive || (isHelped || !(isPast(all[start]) || (sameInPast.includes(all[start]) && isPast(next)))
          ? (i === start + size + 1 && isVerb(all[i - 1]) && isVerb(next) && (!noun || isHelped || (all[i - 1].endsWith("s") && next.endsWith("s")))) || (isHelped && searchPhrase(next, next)[0]?.pos === "verb")
          : isPast(next));
        // "I bought bread and milk and went home"
        if (!goesOn && !isPassive && !isHelped && isPast(all[start])) continue;
        if (!goesOn) return;
      }
      all.splice(i + 1, 0, ...carried);
      i += carried.length;
    }
  }

  /** "Throw it away" as "throw away it", and "turn the light off" as "turn off the light", if the dictionary has that verb. */
  function rejoined(words) {
    const { split, beforeThing, skip, told: { persons } } = grammar.english, all = [...words];
    // "Are you going to come" is "will you come", but "are you going to the city" asks where.
    const asks = [0, 1].find((i) => ["am", "is", "are"].includes(all[i]) && Object.hasOwn(persons, all[i + 1] ?? "") && all[i + 2] === "going" && all[i + 3] === "to" && i + 4 < all.length);
    if (asks !== undefined && !skip.includes(all[asks + 4]) && searchPhrase(`to ${all[asks + 4]}`, all[asks + 4])[0]?.pos === "verb") all.splice(asks, 4, "will", all[asks + 1]);
    carrySubject(all);
    const home = all.findIndex((word, i) => i > 0 && word === "home" && grammar.english.told.staying.includes(all[i - 1]));
    if (home > 0) all.splice(home, 0, "at");
    // "This tastes good" has a verb, but "this bus" is a thing.
    if (["this", "that"].includes(all[0]) && all[1]?.endsWith("s") && !skip.includes(all[1]) && !grammar.english.being.includes(all[1]) && !["has", "does"].includes(all[1]) && formsOf(all[1]).slice(1).some((form) => searchPhrase(`to ${form}`, form)[0]?.pos === "verb") && !(all.length > 2 && isPastForm(all[2]))) all.splice(0, 1, `${all[0]}=`, "=");
    // "She smiled at him" is ئۇنىڭغا.
    for (let i = 0; i + 2 < all.length; i++) if (/^(smil(e|es|ed|ing)|bark(s|ed|ing)?)$/.test(all[i]) && all[i + 1] === "at") all[i + 1] = "to";
    // "Turn right at the corner" is بۇلۇڭدىن, "pay by card" كارت بىلەن, "take this medicine" is to drink it, "where can I buy a ticket" قەيەردىن and "I have been ill for three days" ئۈچ كۈندىن بېرى.
    for (let i = 0; i + 2 < all.length; i++) {
      if (/^turn/.test(all[i]) && ["left", "right"].includes(all[i + 1]) && all[i + 2] === "at" && all[i + 3]) all[i + 2] = "from";
      else if (/^(pay(s|ing)?|paid)$/.test(all[i]) && all.at(-2) === "by" && ["card", "check", "cheque"].includes(all.at(-1))) all[all.length - 2] = "with";
      else if (/^(take|takes|took|taking)$/.test(all[i]) && (["this", "that", "these", "those"].includes(all[i + 1]) || split.whose.includes(all[i + 1])) && ["medicine", "medicines", "pill", "pills"].includes(all[i + 2]) && all[i + 3] !== "to") all[i] = { take: "drink", takes: "drinks", took: "drank", taking: "drinking" }[all[i]];
    }
    stillSo(all);
    // "I have lived here for two years" goes on: ئىككى يىلدىن بېرى ياشايمەن.
    const long = all.length - 3;
    if (long > 2 && ["have", "has", "ve"].includes(all[1]) && ["been", "lived", "known"].includes(all[2]) && all[3] !== "to" && all[long] === "for" && count(all[long + 1]) > 0 && grammar.english.spans.includes(all[long + 2])) {
      all[long] = "since";
      const plain = { lived: "live", known: "know" }[all[2]];
      if (plain) all.splice(1, 2, all[1] === "has" ? `${plain}s` : plain);
      // "We have been friends" is "we are friends", but "I have been waiting" stays.
      else if (!all[3].endsWith("ing")) all.splice(1, 2, all[0] === "i" ? "am" : all[1] === "has" ? "is" : "are");
    }
    // "Better than that one" counts nothing.
    for (let i = 0; i + 2 < all.length; i++) if (all[i] === "than" && ["this", "that"].includes(all[i + 1]) && all[i + 2] === "one") all.splice(i + 2, 1);
    if (all.join(" ") === "where does it hurt") all.splice(0, 4, "where_does_it_hurt=");
    if (all[0] === "where" && ["can", "could", "do", "did", "does"].includes(all[1]) && Object.hasOwn(persons, all[2] ?? "") && all[3] === "buy" && !all.includes("from")) all.push("from");
    // "Uyghur is difficult" is about the language, "at seven every morning" is "every morning at seven", and "he failed the exam" ئىمتىھاندىن ئۆتمىدى.
    if (all[0] === "uyghur" && ["is", "was"].includes(all[1]) && all.length > 2) all[0] = "uyghur_language=";
    for (let i = 0; i + 2 < all.length; i++) {
      if (i + 3 < all.length && all[i] === "at" && count(all[i + 1]) > 0 && all[i + 2] === "every" && grammar.english.spans.concat("morning", "evening").includes(all[i + 3])) all.splice(i, 4, "every", all[i + 3], "at", all[i + 1]);
      else if (["fail", "fails", "failed"].includes(all[i]) && ["exam", "test"].includes(all[i + 1] === "the" || split.whose.includes(all[i + 1]) ? all[i + 2] : all[i + 1]) && (Object.hasOwn(persons, all[i - 1] ?? ""))) all.splice(i, 1, { fail: "do", fails: "does", failed: "did" }[all[i]], "not", "pass");
    }
    // "I am in a hurry" is ئالدىراۋاتىمەن, and "he is almost ready" "almost he is ready".
    for (let i = 0; i + 3 < all.length; i++) {
      if (!["am", "is", "are", "was", "were"].includes(all[i])) continue;
      const hurry = all.findIndex((word, j) => j > i && j < i + 3 && word === "in" && all[j + 1] === "a" && all[j + 2] === "hurry");
      if (hurry > 0) all.splice(hurry, 3, "hurrying");
    }
    if (all.length === 4 && all[0] !== "it" && Object.hasOwn(persons, all[0]) && ["am", "is", "are"].includes(all[1]) && ["almost", "nearly"].includes(all[2]) && searchPhrase(all[3], all[3])[0]?.pos === "adjective") all.unshift(...all.splice(2, 1));
    // "This helps me" has a verb, for it does something to me.
    if (["this", "that"].includes(all[0]) && ["me", "him", "her", "us", "them", "you"].includes(all[2]) && !skip.includes(all[1]) && !grammar.english.being.includes(all[1]) && (all[1].endsWith("s") || isPastForm(all[1]))) all.splice(0, 1, `${all[0]}=`, "=");
    for (let i = 0; i + 2 < all.length; i++) {
      // "A cup of tea" is بىر پىيالە چاي, and "my back hurts" is about the body.
      if (["a", "an"].includes(all[i]) && all[i + 2] === "of" && i + 3 < all.length && ["cup", "glass", "piece", "bottle", "bowl", "plate", "slice", "kilo", "kilogram", "pair", "box", "bag", "handful"].includes(all[i + 1])) all[i] = "one";
      else if (split.whose.includes(all[i]) && all[i + 1] === "back" && ["hurts", "aches", "ached", "hurt"].includes(all[i + 2])) all[i + 1] = "back=";
      // "My eyes hurt" is said of now.
      if (i + 3 === all.length && split.whose.includes(all[i]) && all[i + 2] === "hurt" && (all[i + 1].endsWith("s") || ["teeth", "feet"].includes(all[i + 1]))) all[i + 2] = "hurts";
    }
    for (let i = 0; i + 2 < all.length; i++) {
      // "An hour ago" is بىر سائەت بۇرۇن.
      if (["a", "an"].includes(all[i]) && all[i + 2] === "ago" && ["second", "minute", "hour", "day", "week", "month", "year", "century"].includes(all[i + 1])) all[i] = "one";
      // "They were singing and dancing" says "were" of both.
      if (i > 0 && ["was", "were", "are", "is", "am"].includes(all[i - 1]) && all[i].endsWith("ing") && all[i + 1] === "and" && all[i + 2]?.endsWith("ing") && !["eating", "reading"].includes(all[i])) all.splice(i + 2, 0, ["i", "we", "you"].includes(all[i - 2]) ? all[i - 2] : "they", all[i - 1]);
      // "To get there" is to go there, and "to book a room" to order it.
      if (all[i] === "to" && all[i + 1] === "get" && all[i + 2] === "there") all.splice(i + 1, 1, "go", "to");
      if (all[i] === "to" && all[i + 1] === "book" && ["a", "an", "the", "two", "this", "my"].includes(all[i + 2])) all[i + 1] = "book=";
    }
    // "After the guests left" is about leaving, not about a left hand.
    for (let i = 3; i < all.length; i++) if (all[i] === "left" && ["before", "after", "until"].includes(all[i - 3]) && grammar.english.beforeThing.includes(all[i - 2]) && (i + 1 === all.length || Object.hasOwn(persons, all[i + 1]) || grammar.english.beforeThing.includes(all[i + 1]))) all.splice(i, 1, "went", "away");
    // "What does he look like" asks how he seems.
    if (["what", "how"].includes(all[0]) && ["do", "does", "did"].includes(all[1])) {
      const end = all[0] === "what" ? all.length - 2 : all.length - 1;
      if (end > 2 && all[end] === "look" && (all[0] === "how" || all.at(-1) === "like")) all.splice(0, all.length, "how", ...all.slice(1, end), "seem");
    }
    for (let i = 1; i + 1 < all.length; i++) {
      // "He is standing at the door" is تۇرۇۋاتىدۇ.
      if (all[i] === "standing" && ["am", "m", "is", "s", "are", "re", "was", "were"].includes(all[i - 1]) && !["who", "that"].includes(all[i - 2]) && ["at", "in", "on", "by", "near", "under", "behind", "next", "there", "here", "outside"].includes(all[i + 1])) all[i] = "staying";
      // "It will cost a lot" is as "it will be expensive".
      if (all[i] === "cost" && ["will", "ll", "would"].includes(all[i - 1]) && all[i + 1] === "a" && all[i + 2] === "lot") all.splice(i, 3, "be", "expensive");
    }
    if (all[0] === "congratulations" && all[1] === "on") all[1] = "to";
    // "Which door did he come from" asks where he came from.
    if (["which", "what"].includes(all[0]) && all.at(-1) === "from" && all.length > 4 && ["do", "does", "did"].includes(all[2])) all.splice(0, 2, "where");
    timing(all);
    pairing(all);
    describing(all);
    sensing(all);
    simplerWords(all);
    // "He went in" is كىردى.
    for (let i = 0; i + 1 < all.length; i++) {
      const entered = { go: "enter", goes: "enters", went: "entered", going: "entering" };
      if (Object.hasOwn(entered, all[i]) && all[i + 1] === "in" && (i + 2 === all.length || all[i + 2] === "and")) all.splice(i, 2, entered[all[i]]);
    }
    // "He is asleep" is ئۇخلاۋاتىدۇ.
    for (let i = 1; i < all.length; i++) if (all[i] === "asleep" && all.slice(0, i).some((word) => ["am", "is", "are", "was", "were", "m", "s", "re"].includes(word))) all[i] = "sleeping";
    // "The day we met" is "the day that we met", "the city I was born in" "the city where I was born", "the road to the village" "the road that goes to the village" and "the man standing at the door" ئىشىكتە تۇرغان ئادەم.
    for (let i = -1; i + 2 < all.length; i++) {
      const { relative, aged, being } = grammar.english, thing = all[i + 1], next = all[i + 2], after = all[i + 3];
      if ((i >= 0 && all[i] !== "the") || all.slice(0, Math.max(i, 0)).some((word) => relative.notAfter.includes(word))) continue;
      const isWho = next === "who" && ["is", "was", "are", "were"].includes(after) && all[i + 4] === "standing";
      const last = all.findIndex((word, k) => k > i + 3 && ["in", "at", "to"].includes(word) && (k + 1 === all.length || being.includes(all[k + 1])));
      if (aged.people.includes(thing) && (isWho || next === "standing")) all.splice(i + 1, isWho ? 4 : 2, "standing=", thing);
      else if (relative.days.includes(thing) && next === "when" && after) all[i + 2] = "that";
      else if (relative.days.includes(thing) && after && (Object.hasOwn(persons, next) || split.whose.includes(next))) all.splice(i + 2, 0, "that");
      else if (relative.places.includes(thing) && last > 0 && Object.hasOwn(persons, next)) { all.splice(last, 1); all.splice(i + 2, 0, "where"); }
      else if (relative.roads.includes(thing) && next === "to" && i < 1 && nounAt(all, after === "the" ? i + 4 : i + 3, true) && searchPhrase(`to ${after}`, after)[0]?.pos !== "verb") {
        // "The train to Urumqi leaves" has no leaves of a tree.
        if (all.indexOf("leaves") > i + 3) all[all.indexOf("leaves")] = "departs";
        all.splice(i + 2, 0, "that", "goes");
      }
      else continue;
      break;
    }
    // "The food my mother cooked" is "the food that my mother cooked", and "the girl sitting there" "the girl who is sitting there".
    for (let i = -1; i + 2 < all.length; i++) {
      const { relative, objects, aged, spans } = grammar.english, at = i < 0 || all[i] === "the" ? i + 1 + (nounAt(all, i + 1, true)?.size ?? all.length) : all.length;
      if (at + 1 >= all.length || all.slice(0, Math.max(i, 0)).some((word) => relative.notAfter.includes(word))) continue;
      if (aged.people.includes(all[at - 1]) && all[at].endsWith("ing") && !["being", "having"].includes(all[at]) && doneVerb(all[at], 1)) all.splice(at, 0, "who", "is");
      else if (split.whose.includes(all[at]) && !spans.includes(all[at - 1])) {
        const did = all[at + 1 + (nounAt(all, at + 1, true)?.size ?? all.length)] ?? "";
        if (isPastForm(did) && formsOf(did).some((form) => { const verb = searchPhrase(`to ${form}`, form)[0]; return verb?.pos === "verb" && (objects.verbs.includes(verb.stem) || objects.givers.includes(verb.stem)); })) all.splice(at, 0, "that");
        else continue;
      } else continue;
      break;
    }
    // "He died of hunger" is ئاچلىقتىن.
    for (let i = 0; i + 2 < all.length; i++) if (["die", "dies", "died", "dying"].includes(all[i]) && all[i + 1] === "of") all[i + 1] = "from";
    // "Would you like tea" is "do you want tea".
    const wish = all.findIndex((word, i) => word === "would" && Object.hasOwn(persons, all[i + 1] ?? "") && all[i + 2] === "like");
    if (wish >= 0) all.splice(wish, 3, ["he", "she", "it"].includes(all[wish + 1]) ? "does" : "do", all[wish + 1], "want");
    // "Let my son go" is "my son, let him go".
    const lets = all.indexOf("let"), isNot = lets > 1 && (all[lets - 1] === "t" || all[lets - 1] === "not"), from = isNot ? lets - 2 : lets;
    if (lets >= 0 && all.slice(0, from).every((word) => word === "please")) {
      const isMarked = split.whose.includes(all[lets + 1]), thing = lets + (isMarked ? 2 : 1) < all.length && !skip.includes(all[lets + (isMarked ? 2 : 1)]) ? nounAt(all, lets + (isMarked ? 2 : 1), false) : undefined;
      const next = lets + (isMarked ? 2 : 1) + (thing?.size ?? 0);
      if (thing && (isMarked || thing.isPlural || thing.entry.pos === "name") && next < all.length && ![...skip, ...split.anywhere].includes(all[next]) && searchPhrase(`to ${all[next]}`, all[next])[0]?.pos === "verb")
        all.splice(from, next - from, ...all.slice(lets + 1, next), ...all.slice(from, lets + 1), thing.isPlural ? "them" : "him");
    }
    for (let i = 0; i + 2 < all.length; i++) {
      if (skip.includes(all[i]) && !split.verbs.includes(all[i])) continue;
      const at = [split.it.includes(all[i + 1]) ? i + 2 : 0, split.whose.includes(all[i + 1]) ? i + 3 : 0].find((at) => at && at < all.length
        && (split.anywhere.includes(all[at]) && !beforeThing.includes(all[at + 1]) || split.last.includes(all[at]) && at + 1 === all.length));
      if (at && isKnown(`${all[i]} ${all[at]}`)) all.splice(i + 1, 0, ...all.splice(at, 1));
    }
    return all;
  }

  /** "Taller" (ئېگىزرەك), "tallest" (ئەڭ ئېگىز) or "more beautiful" (گۈزەلرەك), unless an entry means just that: how many words it takes, and its entry. */
  function compared(all, at) {
    const { first, skip, compared: { most, irregular, notForced } } = grammar.english, word = all[at];
    // "Lower than" compares, though "to lower" does not.
    const { being, howItIs } = grammar.english, isSaid = being.includes(all[at - 1]) && (at + 1 === all.length || howItIs.then.includes(all[at + 1]));
    const isForced = !notForced.includes(word) && (all[at + 1] === "than" || (isSaid && /er$/.test(word) && searchPhrase(word, word)[0]?.pos !== "adjective"));
    const isLong = (word === "more" || word === "most") && at + 1 < all.length && !skip.includes(all[at + 1]);
    const changed = Object.hasOwn(irregular, word), size = isLong ? 2 : 1, asked = all.slice(at, at + size).join(" ");
    if (!isLong && !changed && (word.length < 5 || !/(er|est)$/.test(word))) return undefined;
    if (!changed && !isForced && (Object.hasOwn(first, asked) || whole.has(asked) || paired.has(asked))) return undefined;
    const plain = (isLong ? [all[at + 1]] : changed ? [irregular[word]] : formsOf(word).slice(1))
      .map((form) => {
        const found = searchPhrase(form, form);
        return (isForced || grammar.english.asQuality.includes(form)) && !["adjective", "adverb"].includes(found[0]?.pos) ? found.find((entry) => entry.pos === "adjective") : found[0];
      }).find(Boolean);
    if (!["adjective", "adverb"].includes(plain?.pos)) return undefined;
    const lemma = asked.startsWith("most ") || /st=?$/.test(word) ? `${most} ${plain.lemma}` : decline(plain.stem, ["comparative"])[0];
    return lemma && { size, entry: { ...inWords(lemma, asked), pos: plain.pos, stem: plain.stem } };
  }

  /** Whether this phrase ends in a comparison and is only known without it: "runs faster" as "run fast". */
  const hidesCompared = (all, last, phrase) => Boolean(compared(all, last))
    && !formsOf(phrase).some((form) => form.endsWith(` ${all[last]}`) && (Object.hasOwn(grammar.english.first, form) || whole.has(form) || paired.has(form)));

  /** Whether an entry means just this English word or phrase, as it stands. */
  const isExact = (phrase) => Object.hasOwn(grammar.english.first, phrase) || whole.has(phrase) || paired.has(phrase);

  /** The noun that begins at this word, of up to three words, how many it takes, and whether it is a plural. With isStrict, only words that are nouns first. */
  function nounAt(all, at, isStrict) {
    const { skip, plurals, beforeThing, pointers } = grammar.english;
    // "The end of the book" and "the middle of the city" are things, though "to end" and "middle" come first.
    const isOwned = all[at + 1] === "of" && (beforeThing.includes(all[at + 2]) || pointers.includes(all[at + 2]));
    // "Friends" are more than one friend, but "parents" and "news" have entries of their own.
    const isMany = (asked, entry) => plurals.includes(asked) || (asked.endsWith("s")
      && !entry.meanings.some((meaning) => ` ${bare(meaning)} `.includes(` ${asked} `))
      && formsOf(asked).slice(1).some((form) => searchPhrase(form, form)[0]?.stem === entry.stem));
    for (let size = Math.min(3, all.length - at); size > 0; size--) {
      const words = all.slice(at, at + size), asked = words.join(" ");
      // "Something to do" is a thing, though "do" is a small word.
      if (skip.includes(words[0]) || (skip.includes(words.at(-1)) && !asked.endsWith("thing to do")) || (size > 1 && !isKnown(asked))) continue;
      const first = searchPhrase(asked, asked)[0], isNoun = (entry) => entry?.pos === "noun" || entry?.pos === "name";
      if (size === 1 && first?.pos === "adjective" && !isOwned) return undefined;
      // "A man's name" is said of many names, but it is no thing.
      if (size === 3 && words[1] === "s" && first?.pos === "name") continue;
      const entry = isNoun(first) || size > 1 || (isStrict && !isOwned) ? first : searchPhrase(`a ${asked}`, asked)[0];
      if (isNoun(entry)) return { entry, size, isPlural: isMany(asked, entry) };
    }
    return undefined;
  }

  /**
   * A thing with the endings that English says in small words: "without sugar" (شېكەرسىز), "my book" (كىتابىم),
   * "to the city" (شەھەرگە), "in my father's house" (دادامنىڭ ئۆيىدە). How many English words it takes, and its entries.
   */
  /** The ending of "here" or "where", as in "he lives here", "he went there" and "where does he come from"; none in "there is". */
  function somewhere(all, at) {
    const { somewhere: { words, asked, going, places }, withEnding, motion, being, times, split } = grammar.english, word = all[at], moves = (from, to) => all.slice(from, to).some((word) => going.includes(word) || motion.includes(word));
    if (all.length === 1) return undefined;
    // "He is outside", but "outside the house" and "the outside" are about a thing.
    const isPlace = (i) => Object.hasOwn(places, all[i] ?? "") && (i + 1 === all.length || times.includes(all[i + 1]));
    if (withEnding[word] === "ablative" && (words.includes(all[at + 1]) || isPlace(at + 1))) return "ablative";
    if (at > 1 && all[at - 1] === "to" && all[at - 2] === "been" && words.includes(word)) return "dative";
    if (word === asked) return all.at(-1) === "from" ? "ablative" : moves(at, all.length) ? "dative" : "locative";
    if (at && isPlace(at) && !["a", "an", "the"].includes(all[at - 1]) && !split.whose.includes(all[at - 1])) return moves(0, at) ? "dative" : "locative";
    if (!at || !words.includes(word) || (word === "there" && ((all.slice(0, at).includes("how") && being.includes(all[at - 1])) || being.includes(all[at + 1]) || all[at + 1] === "s" || (at === 1 && being.includes(all[0]))))) return undefined;
    return moves(0, at) ? "dative" : "locative";
  }
  /** How many of something: "one of", "most of" and "three of". */
  function partAt(all, at) {
    const { words, many } = grammar.english.parts;
    for (let size = 3; size; size--) {
      if (all[at + size] !== "of") continue;
      const said = all.slice(at, at + size).join(" "), number = count(said);
      if (Object.hasOwn(words, said)) return { size: size + 1, said, stem: words[said], isMany: many.includes(said) };
      if (number > 1) return { size: size + 1, said, stem: spell(number), isMany: false };
    }
    return undefined;
  }

  /** The words from here that describe a noun, such as "every", "another big", "a very old" and "three small red", and where the noun begins. */
  function ledUpTo(all, at) {
    const { whichOnes, degrees, skip, pointers, times, spans, measures } = grammar.english, first = (word) => searchPhrase(word, word)[0], entries = [];
    let next = at;
    while (next < all.length && entries.length < 5) {
      if (["o", "clock"].includes(all[next])) return undefined;
      const thing = entries.length ? nounAt(all, next, true) : undefined;
      // "Three houses" and "both houses" are ئۈچ ئۆي and ھەر ئىككى ئۆي.
      if (thing) return times.includes(all[next]) || spans.includes(all[next]) || measures.includes(all[next]) ? undefined : { entries, next, thing: { ...thing, isPlural: thing.isPlural && !entries.some((entry) => entry.pos === "numeral" || entry.meanings[0] === "both") } };
      const more = compared(all, next), word = all[next];
      if (more) {
        entries.push(more.entry);
        next += more.size;
      } else if (Object.hasOwn(whichOnes, word)) {
        entries.push({ ...inWords(whichOnes[word], word), pos: "determiner" });
        next++;
        if (["all", "both"].includes(word) && all[next] === "the") next++;
        else if (["all", "both"].includes(word) && pointers.includes(all[next])) entries.push(first(grammar.english.amounts.singular[all[next]] ?? all[next++]));
      } else if (degrees.includes(word) && first(all[next + 1] ?? "")?.pos === "adjective") {
        const both = `${word} ${all[next + 1]}`;
        entries.push(...(isExact(both) ? [first(both)] : [first(word), first(all[next + 1])]));
        next += 2;
      } else {
        // "Five hundred" is one number.
        const size = [3, 2, 1].find((size) => next + size <= all.length && count(all.slice(next, next + size).join(" ")) > 1);
        const said = all.slice(next, next + (size ?? 1)).join(" "), entry = size ? inWords(spell(count(said)), said) : skip.includes(word) ? undefined : first(word);
        if (!size && entry?.pos !== "adjective") return undefined;
        entries.push(entry);
        next += size ?? 1;
      }
    }
    return undefined;
  }

  function ended(all, at, doneBy) {
    const placed = doneBy ? undefined : somewhere(all, at);
    if (placed) {
      const size = Object.hasOwn(grammar.english.withEnding, all[at]) ? 2 : 1, word = all[at + size - 1];
      const { places } = grammar.english.somewhere, entry = Object.hasOwn(places, word) ? { stem: places[word], pos: "noun" } : searchPhrase(word, word)[0], lemma = entry && decline(entry.stem, [placed])[0];
      return lemma && { size, entries: [{ ...inWords(lemma, all.slice(at, at + size).join(" ")), pos: entry.pos, stem: entry.stem }], over: 0, isPlain: false };
    }
    const { withEnding, owners, pointers, beforeThing, split, skip, motion, days, times, relations, whose, genitiveFirst, measures, spans, amounts, being, mine } = grammar.english, small = all[at];
    // "Under the table" is ئۈستەلنىڭ ئاستىدا: the small word comes after the noun.
    const over = doneBy ? 1 : [4, 3, 2, 1].find((size) => at + size <= all.length && Object.hasOwn(relations, all.slice(at, at + size).join(" "))) ?? 0;
    const { crossing, notCounted } = grammar.english, isCrossed = over === 1 && at > 0 && crossing.of.includes(small) && crossing.after.includes(all[at - 1]);
    const relation = doneBy ?? (isCrossed ? crossing : over ? relations[all.slice(at, at + over).join(" ")] : undefined);
    let ending = relation ? relation.ending : Object.hasOwn(withEnding, small) ? withEnding[small] : undefined, next = at + (over || (ending ? 1 : 0));
    const isMarked = Boolean(relation || ending);
    // "Before he left", "after eating" and "after the war ended" are about what is done.
    const { clauses, persons, between } = grammar.english.told, isClause = Object.hasOwn(clauses, small);
    const isVerb = (at) => at < all.length && !skip.includes(all[at]) && searchPhrase(`to ${all[at]}`, all[at])[0]?.pos === "verb";
    if (isClause && ((all[next]?.endsWith("ing") && isVerb(next)) || (Object.hasOwn(persons, all[next] ?? "") && (between.includes(all[next + 1]) || isVerb(next + 1))))) return undefined;
    if (next === all.length || !(isMarked || Object.hasOwn(owners, small) || all.includes("s") || all.includes("of"))) return undefined;
    // "He came near the river" goes to its side: يېنىغا.
    const { goes, comes, places } = grammar.english.smallWord;
    const moves = all.slice(0, at).some((word) => motion.includes(word)) || (at > 0 && places.includes(small) && [...goes, ...comes].includes(all[at - 1]));
    // "Leaves fall in autumn" says when.
    if (ending === "locative" && moves && !(small === "in" && grammar.english.saysWhat.seasons.includes(all[next]))) ending = "dative";
    const following = (owner) => !relation?.word && !relation?.place ? "" : ` ${relation.word ?? decline(relation.place, [owner, moves ? "dative" : relation.placeEnding])[0]}`.replace(" +", "");
    const isPlain = small === "without" || small === "than", first = (word) => searchPhrase(word, word)[0];
    const made = (entry, tags, from, to, after = "", before = []) => {
      const lemma = tags.length ? decline(entry.stem, tags)[0] : entry.lemma;
      return lemma && { ...inWords([...before, lemma + after].join(" "), all.slice(from, to).join(" ").replaceAll(" s ", "'s ").replace(/ s$/, "'s")), pos: small === "without" ? "adjective" : entry.pos, stem: entry.stem };
    };
    // "Than yours" is سىزنىڭكىدىن.
    if (small === "than" && !over && Object.hasOwn(mine.words, all[next]) && (next + 1 === all.length || skip.includes(all[next + 1]))) {
      const stem = mine.words[all[next]] + mine.ending;
      return { size: next + 1 - at, entries: [{ ...inWords(stem + mine.endings.ablative, all.slice(at, next + 1).join(" ")), pos: "pronoun", stem }], over, isPlain: false };
    }
    const part = partAt(all, next);
    if (part) {
      const { parts } = grammar.english, start = next + part.size, entries = [];
      const whom = Object.hasOwn(parts.owners, all[start] ?? "") && !(pointers.includes(all[start]) && start + 1 < all.length && !skip.includes(all[start + 1])) ? parts.owners[all[start]] : undefined;
      let end = start + 1, isMass = ["it", "this", "that"].includes(all[start]);
      if (!whom) {
        const master = ownProp(owners, all[start]);
        if (end >= all.length || skip.includes(all[end])) return undefined;
        if (!master && all[start] !== "the" && !pointers.includes(all[start])) return undefined;
        if (pointers.includes(all[start])) entries.push(first(amounts.singular[all[start]] ?? all[start]));
        let thing = nounAt(all, end, all[start] === "her"), from = next + part.size - 1;
        if (!thing) {
          const lead = compared(all, end) ?? (first(all[end])?.pos === "adjective" ? { size: 1, entry: first(all[end]) } : undefined);
          thing = lead && nounAt(all, end + lead.size, true);
          if (!thing) return undefined;
          entries.push(lead.entry);
          from = end += lead.size;
        }
        isMass = !thing.isPlural;
        end += thing.size;
        // "Most of the time" is a word of its own.
        if (["s", "of"].includes(all[end]) || isKnown(all.slice(next, end).join(" "))) return undefined;
        entries.push(made(thing.entry, [thing.isPlural && "plural", master, "genitive"].filter(Boolean), from, end));
      }
      // "Some of the water" is a part of it, "some of the books" are a few.
      const mass = isMass ? parts.mass[part.said] : undefined, stem = mass ?? part.stem;
      const names = stem.split(" "), last = decline(names.pop(), [part.isMany && !mass && "plural", whom ?? "his-her-its-their", ending].filter(Boolean))[0];
      const said = [whom && parts.whose[all[start]], ...names, last].filter(Boolean).join(" ") + following("his-her-its-their");
      entries.push({ ...inWords(said, asSaid(all.slice(at, whom ? end : start - 1))), pos: "pronoun", stem });
      return last && { size: end - at, entries, over: end - at, isPlain: !isMarked };
    }
    const goesOn = (at) => at < all.length && !skip.includes(all[at]) && nounAt(all, at, true);
    if (isMarked && (isPlain || split.it.includes(all[next])) && !((Object.hasOwn(owners, all[next]) || pointers.includes(all[next])) && goesOn(next + 1))) {
      const itself = first(all[next]), tag = ending ?? (!doneBy && genitiveFirst.includes(all[next]) ? "genitive" : undefined);
      const entry = itself?.pos === "pronoun" && made(itself, tag ? [tag] : [], at, next + 1, following(whose[all[next]] ?? "his-her-its-their"));
      if (entry) return { size: next + 1 - at, entries: [entry], over, isPlain: !isMarked };
    }
    // "For a week" is only how long.
    if (small === "for" && all.slice(next, next + 2).some((word) => spans.includes(word))) return undefined;
    const owner = small !== "without" && Object.hasOwn(owners, all[next]) ? owners[all[next]] : undefined, entries = [];
    const isNamed = !owner && ![...beforeThing, ...pointers].includes(all[next]);
    if (pointers.includes(all[next])) entries.push(first(amounts.singular[all[next]] ?? all[next]));
    if (owner || !isNamed || all[next] === "any") next++;
    // In "in the old city" and "in North Africa" the last word has the ending.
    const leading = next < all.length ? compared(all, next) : undefined;
    let from = entries.length ? next : at, thing = leading ? undefined : nounAt(all, next, all[next - 1] === "her" || !(ending || owner) || Boolean(relation && isNamed));
    // "Without seeing" is كۆرمەي, about doing so.
    if ((isClause || (Object.hasOwn(grammar.english.gerunds.after, small) && at && grammar.english.gerunds.words.includes(all[at - 1]))) && !owner && isNamed && all[next]?.endsWith("ing") && (!grammar.english.actedOn.things.includes(all[next]) || Object.hasOwn(grammar.english.objects.pronouns, all[next + 1] ?? "")) && doneVerb(all[next], 1)) return undefined;
    const isDay = small === "on" && !relation && days.names.includes(all[next]);
    // "In two houses" is ئىككى ئۆيدە, but "in two days" is about time.
    const isCounted = (isMarked || owner) && !leading && !thing && !["without", "than", "about"].includes(all[next - 1]) && next + 1 < all.length && count(all[next]) > 1 && count(all[next]) < 1000
      && ![...spans, ...measures, ...notCounted].includes(all[next + 1]) && first(all[next])?.pos === "numeral";
    const led = next < all.length && (isMarked || owner) && small !== "without" && !isDay && !(isCounted && nounAt(all, next + 1, true)) && (!thing || Object.hasOwn(grammar.english.whichOnes, all[next])) && !leading && !(first(all[next])?.pos === "adjective" && nounAt(all, next + 1, true) && !Object.hasOwn(grammar.english.whichOnes, all[next])) ? ledUpTo(all, next) : undefined;
    if (led) {
      entries.push(...led.entries);
      from = next = led.next;
      thing = led.thing;
    } else if (next < all.length && !skip.includes(all[next]) && (!thing || (isMarked && !isDay && thing.size === 1 && !times.includes(all[next + 1]) && !grammar.english.thenWhen.includes(all[next + 1]) && goesOn(next + 1)))) {
      const itself = thing?.entry ?? first(all[next]), lead = leading ?? (thing || isCounted || itself?.pos === "adjective" ? { size: 1, entry: itself } : undefined);
      thing = lead && nounAt(all, next + lead.size, true);
      if (!thing) return undefined;
      if (isCounted) thing = { ...thing, isPlural: false };
      entries.push(lead.entry);
      next += lead.size;
      from = next;
    }
    if (!thing) return small === "without" ? { size: next + 1 - at, entries: [undefined], over, isPlain: false } : undefined;
    // "To school" is a place, "to work" is a verb.
    if (small === "to" && isNamed && !isCounted && searchPhrase(`to ${all[next]}`, all[next])[0]?.pos === "verb") return undefined;
    if (isDay) return { size: next + 1 - at, entries: [made(thing.entry, [], at, next + 1, ` ${days.after}`)], over, isPlain: !isMarked };
    const tags = [thing.isPlural && small !== "without" && "plural", owner].filter(Boolean), end = next + thing.size;
    if (isClause && small !== "without" && end < all.length && (between.includes(all[end]) ? all[end] !== "to" : /(ed|s)$/.test(all[end]) || Object.hasOwn(grammar.english.irregular, all[end])) && (between.includes(all[end]) || isVerb(end))) return undefined;
    // "Between the house and the river" is about both.
    if (small === "between" && all[end] === "and") return undefined;
    // "The end of the book" is كىتابنىڭ ئاخىرى, but "a cup of tea" has no owner.
    if (all[end] === "of" && !owner && !measures.includes(all[end - 1])) {
      const isWhich = all[end - 1] !== "one" && (Object.hasOwn(grammar.english.whichOnes, all[end + 1] ?? "") || count(all[end + 1] ?? "") > 1), master = ownProp(owners, all[end + 1]), isKnownOne = master || beforeThing.includes(all[end + 1]) || pointers.includes(all[end + 1]) || isWhich, start = end + (isKnownOne && !isWhich ? 2 : 1);
      // "Of this village" and "of the old house" say which one.
      const plain = start < all.length ? nounAt(all, start, true) : undefined, how = isKnownOne && all[end - 1] !== "one" && (!plain || isWhich) ? ledUpTo(all, start) : undefined;
      const who = how ? how.thing : isWhich ? undefined : plain, last = (how?.next ?? start) + (who?.size ?? 0);
      const which = [ownProp(grammar.english.pointed, all[end + 1]), ...(how?.entries ?? []).map((entry) => entry.lemma)].filter(Boolean);
      if (who && (isKnownOne || who.entry.pos === "name") && !["s", "of"].includes(all[last])) {
        entries.push(made(who.entry, [who.isPlural && "plural", master, "genitive"].filter(Boolean), end, last, "", which),
          made(thing.entry, [...tags, "his-her-its-their", ending].filter(Boolean), from, end, following("his-her-its-their")));
        return { size: last - at, entries, over: last - at - 1, isPlain: !isMarked };
      }
    }
    // "It is my father's" is ئاتامنىڭكى.
    if (all[end] === "s" && end + 1 === all.length && !isMarked && being.includes(all[at - 1])) return { size: end + 1 - at, entries: [...entries, made(thing.entry, [...tags, "genitive"], from, end + 1, mine.ending)], over: 0, isPlain: false };
    const how = all[end] === "s" && !nounAt(all, end + 1, true) ? ledUpTo(all, end + 1) : undefined, begins = how?.next ?? end + 1;
    const own = all[end] === "s" && (how?.thing ?? nounAt(all, begins, true));
    if (own) {
      entries.push(made(thing.entry, [...tags, "genitive"], from, end + 1), ...(how?.entries ?? []),
        made(own.entry, [own.isPlural && "plural", "his-her-its-their", ending].filter(Boolean), begins, begins + own.size, following("his-her-its-their")));
      return { size: begins + own.size - at, entries, over, isPlain: !isMarked };
    }
    if (!isMarked && !owner) return undefined;
    entries.push(made(thing.entry, [...tags, ending].filter(Boolean), from, end, following("his-her-its-their")));
    return entries.at(-1) && { size: end - at, entries, over, isPlain: !isMarked };
  }

  /** A word without the "=" that says more of it: "old=" is "old", and "=" alone is nothing. */
  const unmarked = (word) => word.replace(/=+$/, "").replaceAll("_", " ");
  /** Words as they were typed, with "don t" as "don't" again. */
  const asSaid = (words) => grammar.english.opposite.said.reduce((text, [made, said]) => ` ${text}`.replace(` ${made}`, ` ${said}`).trim(), words.join(" ")).split(" ").map(unmarked).filter(Boolean).map((word) => (grammar.english.told.short.includes(word) ? `'${word}` : word === "i" ? " I" : ` ${word}`)).join("").trim();

  /**
   * What someone has, or what there is: "I have a book" is كىتابىم بار and "is there water" سۇ بارمۇ. "I have eaten", "I have to go" and "I have
   * a cold" are none of these.
   */
  function hasThing(words, at, later = undefined, { lead: opening, giving } = {}) {
    const willHave = later ? undefined : havingLater(words, at);
    if (willHave) return willHave;
    // "There must be a way" is يول بولۇشى كېرەك.
    const willBe = later || !words.includes("there") ? undefined : laterBe(words, at);
    if (willBe?.asked[at] === "there") {
      const found = hasThing([...willBe.asked, ...words.slice(at + willBe.size)], at, willBe.become), size = found && found.size - 2 + willBe.size;
      return found && { size, entry: { ...found.entry, meanings: [asSaid(words.slice(at, at + size))] } };
    }
    const { having, skip, plurals, irregular, told: { notAfter, sameInPast, asking } } = grammar.english, text = words.slice(at).join(" ");
    const match = havingPatterns.map((pattern) => text.match(pattern)).find(Boolean), before = words[at - 1] ?? "";
    if (!match) return undefined;
    const { ask, who, not, have, how } = match.groups, isYet = grammar.english.told.yet.includes(before), isIf = before === "if" || isYet, isMany = /lot|m[au]/.test(how ?? ""), helper = `${ask ?? ""} ${not ?? ""} ${have ?? ""}`;
    // "I need a key" is said much as "I have a key" is: ماڭا ئاچقۇچ كېرەك.
    const isNeed = have?.startsWith("need") ?? false, saying = isNeed ? having.needing : having;
    const isWhen = before === "when" && Boolean(have) && !ask && !isNeed && who !== "there";
    if (!(ask || have) || (not && isMany) || (!isIf && !isWhen && notAfter.includes(before)) || (before && Object.hasOwn(asking, before)) || before === "t" || (who === "i" && before === "and" && !words.slice(0, at).includes("i"))) return undefined;
    let next = at + match[0].trim().split(" ").length;
    const isNoOne = who === "there" && how === "no" && words[next] === "one";
    if (isNoOne) next--;
    // "I have one hour" is no "one watch".
    if (how === "one" && grammar.english.spans.includes(words[next])) return undefined;
    const word = words[next], { there } = grammar.english.none, none = who === "there" ? [2, 1].find((size) => next + size <= words.length && Object.hasOwn(there, words.slice(next, next + size).join(" "))) : undefined;
    if (none && later) return undefined;
    if (none && have && !not && (!how || isNoOne)) {
      const end = next + none, isPast = ["was", "were"].includes(have);
      return { size: end - at, entry: { ...inWords([there[words.slice(next, end).join(" ")], isIf ? having.ifNot : having.no, isPast && !isIf && having.past].filter(Boolean).join(" "), asSaid(words.slice(at, end))), pos: "pronoun" } };
    }
    // "I need you" is ماڭا سىز كېرەك.
    const needed = isNeed && !how && Object.hasOwn(saying.who, word ?? "") && (next + 1 === words.length || skip.includes(words[next + 1])) ? saying.who[word] : undefined;
    if (next >= words.length || (skip.includes(word) && !needed) || word === "twice" || ((!later || who !== "there") && having.notOwned.includes(word)) || (later && who !== "there" && giving === undefined && having.eaten.includes(word))) return undefined;
    if (who !== "there" && !isNeed) {
      if (!how && !plurals.includes(word) && ((/(ed|ing)$/.test(word) && !word.endsWith("thing")) || sameInPast.includes(word) || Object.hasOwn(irregular, word))) return undefined;
      // "To have a cold" and "to have lunch" are verbs.
      for (let size = word === "enough" && !skip.includes(words[next + 1] ?? "to") ? 4 : 1; size <= 3 && next + size <= words.length; size++) {
        const phrase = `have ${how === "a" || how === "an" ? `${how} ` : ""}${words.slice(next, next + size).join(" ")}`;
        if (isKnown(phrase) && giving === undefined && searchPhrase(`to ${phrase}`, phrase)[0]?.pos === "verb") return undefined;
      }
    }
    // "I have nothing" is ھېچنېمەم يوق, and "I don't have anything" as well.
    const { had } = grammar.english.none, whole = how === "no" && word === "one" ? "no one" : how ? "" : word;
    // "Nothing to eat" is not having "anything to eat".
    const toDo = who !== "there" && whole.endsWith("thing") ? nounAt([...words.slice(0, next), "anything", ...words.slice(next + 1)], next, false) : undefined, isMore = toDo?.size > 1;
    const had2 = who !== "there" && !isMore && whole !== "about" && Object.hasOwn(had, whole) ? had[whole] : undefined;
    const isNone = had2?.length === 2 || (isMore && whole === "nothing"), [glue, stem] = had2 ? (isNone || not ? had2 : had2.slice(2)) : [""];
    let thing = needed ? { entry: { lemma: needed, pos: "pronoun", stem: needed }, size: 1, isPlural: false } : had2 ? { entry: { ...lookup(stem)[0], pos: "pronoun" }, size: 1, isPlural: false } : isMore ? toDo : nounAt(words, next, false), lead = isMany ? having.many : how === "one" ? "بىر" : how === "any more" ? (not ? undefined : "يەنە") : how === "more" ? "تېخىمۇ كۆپ" : undefined;
    // "I have a bigger one" is چوڭرىقى بار.
    let isOne = false;
    if (!thing && ["a", "an"].includes(how) && words[next + 1] === "one") {
      const more = compared(words, next), quality = more ? more.size === 1 && more.entry : searchPhrase(word, word)[0];
      const lemma = quality?.pos === "adjective" && withEnding(quality, "his-her-its-their");
      if (lemma) [thing, isOne] = [{ entry: { ...inWords(lemma, `${word} one`), pos: "adjective", stem: quality.stem }, size: 2, isPlural: false }, true];
    }
    if (!thing) {
      // "I have more interesting books" is about how interesting they are.
      if (how?.endsWith("more")) return undefined;
      const first = searchPhrase(word, word)[0];
      thing = ["adjective", "numeral"].includes(first?.pos) || word === "another" ? nounAt(words, next + 1, true) : undefined;
      if (!thing) return undefined;
      const more = word === "another" ? grammar.english.amounts.words.another.any : first.lemma;
      lead = lead ? `${lead} ${more}` : more;
      next++;
    }
    const end = next + thing.size, after = words[end];
    // "I have a school bag" is about the bag, and "a cup of tea" about the tea.
    // "There is a cat under the table" is not about a cat under.
    const isPlace = Object.hasOwn(grammar.english.relations, after ?? "") && end + 1 < words.length;
    if (["s", "of"].includes(after) || (after && after !== "here" && !isPlace && !skip.includes(after) && ["noun", "name"].includes(searchPhrase(after, after)[0]?.pos) && !grammar.english.times.includes(after))) return undefined;
    const isNo = Boolean(not) || how === "no" || isNone, isAsked = Boolean(ask) && !isIf;
    const tags = [thing.isPlural && !lead && !isNo && !isAsked && !isIf && "plural", giving ?? (!isNeed && !isOne && having.owners[who])].filter(Boolean);
    const lemma = tags.length ? decline(thing.entry.stem, tags)[0] : thing.entry.lemma;
    const isPast = /\b(did|had|was|were|needed)/.test(helper), is = later && !isNo && !isIf ? later : isWhen ? (isNo ? having.whenNot : having.when) : isIf ? (isNo ? saying.ifNot : saying.if) : isNo ? saying.no : isAsked ? (isPast ? saying.askedPast : saying.asked) : saying.yes;
    if (!lemma || (isAsked && isNo) || (later && (isNo || isIf))) return undefined;
    const uyghur = [isNeed && saying.whom[who], opening, lead, glue + lemma, isYet ? is.replace(/ا$/, "ىمۇ") : is, isPast && !isIf && !isWhen && !isAsked && having.past].filter(Boolean).join(" ");
    return { size: end - at, drops: isWhen, entry: { ...inWords(uyghur, asSaid(words.slice(at, end))), pos: thing.entry.pos, stem: thing.entry.stem } };
  }

  /** "I will have a car" is ماشىنام بولىدۇ, "who has a car" كىمنىڭ ماشىنىسى بار and "can I have a pen" قەلەم بېرەمسىز. */
  function havingLater(words, at) {
    const { having, skip, told: { notAfter } } = grammar.english, { later, asker, giving, owners } = having, who = words[at], before = words[at - 1];
    const isAsked = at === 0 && who === "who", isGiven = at === 0 && ["can", "could", "may"].includes(who);
    if (!isAsked && !isGiven && (who === "=" || !Object.hasOwn(owners, who ?? "") || (before && (notAfter.includes(before) || before === "t")))) return undefined;
    const from = isGiven ? at : at + 1, table = isAsked ? asker : isGiven ? giving : later;
    const size = [4, 3, 2, 1].find((size) => from + size < words.length && Object.hasOwn(table, words.slice(from, from + size).join(" ")));
    if (!size) return undefined;
    const [lead, become] = table[words.slice(from, from + size).join(" ")].split("|"), rest = words.slice(from + size);
    // "Can I have this" is بۇنى بېرەمسىز.
    const given = isGiven ? [2, 1].find((size) => Object.hasOwn(having.given, rest.slice(0, size).join(" ")) && (size >= rest.length || skip.includes(rest[size]))) : undefined;
    if (given) return { size: from - at + size + given, entry: { ...inWords(`${having.given[rest.slice(0, given).join(" ")]} ${become}`, asSaid(words.slice(at, from + size + given))), pos: "pronoun" } };
    const isThe = isGiven && rest[0] === "the";
    const added = [isAsked ? "he" : isGiven ? "i" : who, "have"], found = hasThing([...added, ...rest.slice(isThe ? 1 : 0)], 0, become, { lead, giving: isGiven ? (isThe ? "accusative" : "") : undefined });
    if (!found) return undefined;
    const length = found.size - 2 + from - at + size + (isThe ? 1 : 0);
    return { size: length, entry: { ...found.entry, meanings: [asSaid(words.slice(at, at + length))] } };
  }

  /**
   * What someone is: "I am a student" is ئوقۇغۇچىمەن, "are you ready" تەييارمۇسىز and "he is not tired" ھارغىن ئەمەس. For "she is beautiful"
   * the adjective is enough.
   */
  /** "Twenty years old" as a place in life, يىگىرمە ياشتا. */
  const aged = (words, at) => {
    const end = words.findIndex((word, i) => i > at && word === "old" && /^years?$/.test(words[i - 1])), number = end > at + 1 ? count(words.slice(at, end - 1).join(" ")) : 0;
    const { old } = grammar.numbers.amounts;
    return number ? { size: end + 1 - at, isPlain: false, entries: [{ ...inWords(`${spell(number)} ${decline(old, ["locative"])[0]}`, ""), pos: "noun", stem: old }] } : undefined;
  };
  /** "It will be hot" is ئىسسىق بولىدۇ, and "it may be true" راست بولۇشى مۇمكىن: what stands after the word. */
  function laterBe(words, at) {
    const { saysWhat, helpers, modes, told: { plain, reported } } = grammar.english, match = words.slice(at).join(" ").match(laterPattern);
    if (!match || Boolean(match.groups.asks) === Boolean(match.groups.helper)) return undefined;
    const { asks, who, helper, no } = match.groups, said = `${asks ?? (helper === "could" ? "might" : helper)}${no ? " not" : ""}`, person = saysWhat.persons[who] ?? "3", tags = plain[said], mode = modes[helpers[said]];
    const isNow = tags?.at(-1) === "present-future";
    // "He used to be a teacher" is what he was, and "there used to be a school" what there was.
    const { having } = grammar.english, become = said === "used to" ? (who === "there" ? `${having.yes} ${having.past}` : decline(saysWhat.past, ["past", person])[0]) : tags ? conjugate(saysWhat.become, [...tags, ...(asks && isNow ? ["question"] : []), person, ...(asks && !isNow ? ["also-or-question"] : [])])[0]
      // "He must have been ill" is بولغان بولسا كېرەك, whoever it is about.
      : mode?.after && !asks ? [conjugate(saysWhat.become, mode.tags.includes("3") ? mode.tags : [...mode.tags, reported.owners[person]])[0], mode.after, grammar.english.needs.past.includes(said) && saysWhat.past].filter(Boolean).join(" ") : undefined;
    return become && { size: match[0].trim().split(" ").length, become, asked: [...words.slice(0, at), who, who === "i" ? "am" : saysWhat.persons[who] || who === "they" ? "are" : "is"] };
  }
  /** The verb of "closed", "written" and "covering", though there are things that are so. */
  const doneVerb = (word, from = 0) => (Object.hasOwn(grammar.english.irregular, word) ? [spelt(grammar.english.irregular[word])] : formsOf(word).slice(from)).map((form) => searchPhrase(`to ${form}`, form)[0]).find((entry) => entry?.pos === "verb");
  /** "Too small" and "so kind", though there are verbs that mean to be so. */
  const isTooSo = (words, at = 0) => grammar.english.degrees.includes(words[at]) && at + 1 < words.length && searchPhrase(words[at + 1], words[at + 1])[0]?.pos === "adjective";
  /** Whether a thing is said to be so: "clean house" and "open doors". */
  const isSoAt = (words, at) => at + 1 < words.length && searchPhrase(words[at], words[at]).some((entry) => entry.pos === "adjective") && Boolean(nounAt(words, at + 1, true));
  /** "Without seeing" and "without building it", about doing so, but not "without warning". */
  const isUndoing = (words, at = 0) => words[at] === "without" && Boolean(words[at + 1]?.endsWith("ing")) && (!grammar.english.actedOn.things.includes(words[at + 1]) || Object.hasOwn(grammar.english.objects.pronouns, words[at + 2] ?? "")) && Boolean(doneVerb(words[at + 1], 1));
  /** Whether something is done here, and not said of a thing: "I have closed it", "clean it" and "she is covering it". */
  function isActedOn(words, at) {
    const { had, between, opens, whom } = grammar.english.actedOn, word = words[at], before = words[at - 1];
    const isPerfect = had.includes(before) || (between.includes(before) && (had.includes(words[at - 2]) || (before === "t" && ["haven", "hasn", "hadn"].includes(words[at - 2]))));
    const isTold = (!at || opens.includes(before)) && whom.includes(words[at + 1]) && !grammar.english.skip.includes(word);
    return (isPerfect ? word !== "been" && wasDone(word) : isTold) && doneVerb(word) ? (isPerfect ? "had" : "told") : undefined;
  }
  /** Whether someone or something stands here, as after "covering" in "she is covering it". */
  const isObjectAt = (words, at) => Object.hasOwn(grammar.english.objects.pronouns, words[at] ?? "") || grammar.english.beforeThing.includes(words[at]);
  function isThing(words, at, afterNoun = false, later = undefined) {
    const willBe = later ? undefined : laterBe(words, at);
    if (willBe) {
      const found = isThing([...willBe.asked, ...words.slice(at + willBe.size)], at, afterNoun, willBe.become), size = found && found.size - 2 + willBe.size;
      return found && { size, entry: { ...found.entry, meanings: [asSaid(words.slice(at, at + size))] } };
    }
    const { saysWhat, skip, irregular, owners, times, told: { notAfter, asking } } = grammar.english, before = words[at - 1] ?? "";
    const match = words.slice(at).join(" ").match(saysWhatPattern);
    if (!match) return undefined;
    const { ask, who, be, not, how = "", much } = match.groups, isYet = grammar.english.told.yet.includes(before), isIf = before === "if" || isYet, person = who === "i" && before === "and" && ["are", "were"].includes(be) ? "1pl" : saysWhat.persons[who] ?? "3";
    if ((ask && be) || !(ask || be || not?.endsWith(" t")) || (!isIf && before !== "when" && notAfter.includes(before)) || Object.hasOwn(asking, before) || before === "t") return undefined;
    const isPast = /^was|^were/.test(ask ?? be ?? not), isWhen = before === "when";
    if (isWhen && (not || ask)) return undefined;
    // "Why is he here" has no مۇ.
    const isAsked = Boolean(ask) && !grammar.english.told.reported.asks.includes(before);
    if (person === "3" && !not && !isAsked && !isPast && !isIf && !isWhen && !afterNoun && !later) return undefined;
    let next = at + match[0].trim().split(" ").length;
    const word = words[next];
    const ifSo = isIf ? conjugate(saysWhat.become, [...(not ? ["negative"] : []), "conditional", person, ...(isYet ? ["also-or-question"] : [])])[0] : undefined;
    // "I am at home" is ئۆيدىمەن, "he is not at home" ئۆيدە ئەمەس.
    const place = !how && !much && !isWhen && next < words.length && word !== "out" ? ended(words, next) ?? aged(words, next) : undefined, spot = place?.entries.at(-1);
    if (spot && !place.isPlain && place.entries.every(Boolean) && /([دت][اە]|[دت]ىن)$/.test(spot.lemma)) {
      const isShort = !not && !isPast && !later && !isIf, stem = isShort && (isAsked || person !== "3") ? spot.lemma.replace(/[اە]$/, "ى") : spot.lemma, asks = isAsked ? "مۇ" : "";
      const copula = later ?? (isShort ? undefined : isIf ? ifSo : isPast ? decline(saysWhat.past, ["past", person, ...(isAsked ? ["also-or-question"] : [])])[0] : decline(saysWhat.not, [person, ...(isAsked ? ["also-or-question"] : [])])[0]);
      const uyghur = [saysWhat.pointers[who], ...place.entries.slice(0, -1).map((entry) => entry.lemma), isShort ? stem + asks + (saysWhat.personal[person] ?? "") : stem, not && isPast && !isIf && saysWhat.not, copula].filter(Boolean).join(" ");
      return { size: next + place.size - at, entry: { ...inWords(uyghur, asSaid(words.slice(at, next + place.size))), pos: spot.pos, stem: spot.stem } };
    }
    // "I am not late" is كېچىكمىدىم, and "are you cold" توڭلىدىڭىزمۇ.
    if (Object.hasOwn(saysWhat.feels, word ?? "") && (not || ask) && !isIf && !isWhen && !later && !how && !much && (afterNoun ? word === "late" : !["it", "this", "that"].includes(who)) && !["for", "of"].includes(words[next + 1])) {
      const stem = saysWhat.feels[word], said = conjugate(stem, [...(not ? ["negative"] : []), not === "never" ? "present-future" : "past", person, ...(isAsked ? ["also-or-question"] : [])])[0];
      if (said) return { size: next + 1 - at, entry: { ...inWords(not === "never" ? `${saysWhat.never} ${said}` : said, asSaid(words.slice(at, next + 1))), pos: "verb", stem } };
    }
    // "When I was six" is ئالتە يېشىمدا.
    if (isWhen && !how && !much && !not) {
      const size = [2, 1].find((n) => next + n <= words.length && count(words.slice(next, next + n).join(" "))), old = size && words[next + size] === "years" && words[next + size + 1]?.startsWith("old") ? 2 : 0;
      const end = next + size + old, { reported } = grammar.english.told;
      if (size && (end === words.length || skip.includes(words[end]) || Object.hasOwn(grammar.english.told.persons, words[end])))
        return { size: end - at, drops: true, entry: { ...inWords(`${spell(count(words.slice(next, next + size).join(" ")))} ${decline("ياش", [reported.owners[person], "locative"])[0]}`, asSaid(words.slice(at - 1, end))), pos: "noun", stem: "ياش" } };
    }
    // "She is covering it" is about doing so.
    if (word?.endsWith("ing") && (isObjectAt(words, next + 1) || grammar.english.alwaysDoing.includes(word)) && doneVerb(word)) return undefined;
    if (next >= words.length || skip.includes(word) || (afterNoun ? saysWhat.notAfterNoun : ["it", "this", "that"].includes(who) ? [] : saysWhat.notSo).includes(word)) return undefined;
    // "It will be built" is what is done, and "he will be tired" has a verb of its own.
    if (later && (wasDone(word) || !how && (saysWhat.persons[who] ?? (afterNoun || ["it", "this", "that"].includes(who) ? undefined : who)) && ((verb) => verb?.pos === "verb" && !verb.stem.endsWith(` ${saysWhat.become}`))(searchPhrase(`to be ${word}`, word)[0]))) return undefined;
    const more = compared(words, next), isSo = !more && Boolean(not || ask || isIf || isWhen) && Object.hasOwn(saysWhat.alsoSo, word);
    // "Open" is first of all to open, but "is it open" is ئوچۇق.
    const quality = more?.entry ?? (isSo ? lookup(saysWhat.alsoSo[word]) : searchPhrase(word, word))[0];
    const isQuality = Boolean(more) || isSo || (quality?.pos === "adjective" && !Object.hasOwn(irregular, word)), past = next + (more?.size ?? 1), lead = much ? [saysWhat.much[much]] : [];
    let thing = nounAt(words, isQuality ? past : next, true);
    if (thing && !(how || (who === "it" && saysWhat.seasons.includes(word)) || thing.isPlural || /^[A-Z](?!.*language)/.test(thing.entry.meanings[0] ?? ""))) thing = undefined;
    if (isQuality && (thing || !how)) {
      next = past;
      if (thing) lead.push(quality.lemma);
      else thing = { entry: quality, size: 0 };
    } else if (!thing || much || isQuality) return undefined;
    const end = next + thing.size, after = words[end];
    if (["s", "of"].includes(after) || (after === "by" && word.endsWith("ed")) || (after && !skip.includes(after) && ["noun", "name"].includes(searchPhrase(after, after)[0]?.pos) && !times.includes(after))) return undefined;
    if (!afterNoun && !later && !isIf && !isWhen && !words.includes("since") && isKnown(words.slice(at, end).join(" "))) return undefined;
    // "Taller" has an ending of its own, ئېگىزرەك, and "tallest" a word, ئەڭ ئېگىز.
    const { entry } = thing, isMore = entry === more?.entry, isMost = isMore && entry.lemma.includes(" ");
    const stem = isMost ? entry.lemma : entry.stem, tags = [isMore && !isMost && "comparative", thing.isPlural && person === "3" && "plural", owners[how]].filter(Boolean), question = isAsked && !isIf;
    // "When I was a child" is بالا چېغىمدا.
    if (isWhen) {
      const { reported, time } = grammar.english.told, isAge = saysWhat.persons[who] || how || saysWhat.ages.includes(word) || (isPast && !afterNoun && who !== "it"), when = isAge ? decline(time, [reported.owners[person], "locative"])[0] : conjugate(saysWhat.become, ["participle", "past", "locative"])[0];
      return { size: end - at, drops: true, entry: { ...inWords([...lead, tags.length ? decline(stem, tags)[0] : entry.lemma, when].filter(Boolean).join(" "), asSaid(words.slice(at - 1, end))), pos: entry.pos, stem: entry.stem } };
    }
    const isBare = isIf || not || isPast || later, ending = isBare ? [] : person === "3" ? (question ? ["also-or-question"] : []) : ["is", ...(question ? ["question"] : []), person];
    const said = tags.length + ending.length ? decline(stem, [...tags, ...ending])[0] : entry.lemma, asks = question ? ["also-or-question"] : [];
    const copula = later ? later : isIf ? ifSo
      : isPast ? decline(saysWhat.past, ["past", person, ...asks])[0] : not ? decline(saysWhat.not, [person, ...asks])[0] : "";
    if (!said || copula === undefined) return undefined;
    const uyghur = [saysWhat.pointers[who], not === "never" && saysWhat.never, ...lead, said, isPast && not && !isIf && saysWhat.not, copula].filter(Boolean).join(" ");
    return { size: end - at, entry: { ...inWords(uyghur, asSaid(words.slice(at, end))), pos: entry.pos, stem: entry.stem } };
  }

  /**
   * What a noun before this has or is: "my father has a house" is ئاتامنىڭ ئۆيى بار, "the water is cold" سۇ سوغۇق and "is the food good"
   * تاماق ياخشىمۇ. The rules are those for "it".
   */
  function afterNoun(words, at) {
    if (words[at + 1] === "there" && words.slice(0, at).includes("how")) return undefined;
    const { being, told: { asking, notAfter, yet } } = grammar.english, isBe = being.includes(words[0]), asks = Object.hasOwn(asking, words[0]) && (isBe ? !being.includes(words[at]) : words[at] === "have" || (words[at] === "be" && ["will", "would"].includes(words[0])));
    const opening = words.slice(0, at).findLast((word) => notAfter.includes(word)), isIf = opening === "if" || (opening === "when" && being.includes(words[at])) || yet.includes(opening), added = [...(isIf ? [opening] : []), ...(asks ? [words[0]] : []), "it"], start = isIf ? 1 : 0;
    // "Nobody has a car" is as "nobody does not have a car".
    const verb = words[at], isNot = !isDenied(words, at) ? [verb] : verb === "had" ? ["did", "not", "have"] : verb === "has" || (verb === "have" && !asks) ? ["does", "not", "have"] : being.includes(verb) ? [verb, "not"] : [verb];
    const asked = [...added, ...isNot, ...words.slice(at + 1)], has = hasThing(asked, start), found = has ?? isThing(asked, start, true), size = found && found.size + start - added.length - isNot.length + 1;
    return found && size > 0 ? { size, hasIt: Boolean(has), drops: found.drops, entry: { ...found.entry, meanings: [asSaid(words.slice(at, at + size))] } } : undefined;
  }

  /** Whether "nobody", "nothing" or "never" makes the verb here negative, in the same part of the sentence. With isNot, a "not" does too. */
  function isDenied(words, at, isNot = false) {
    const { words: none, not, stops } = grammar.english.none;
    const denies = (i) => none.includes(words[i]) || (["none", "neither"].includes(words[i]) && (words[i + 1] === "of" || words.includes("nor="))) || (words[i] === "no" && i + 1 < words.length && !grammar.english.skip.includes(words[i + 1])) || (isNot && not.includes(words[i]));
    for (let i = at; i >= 0 && (i === at || !stops.includes(words[i])); i--) if (denies(i)) return true;
    for (let i = at + 1; i < words.length && !stops.includes(words[i]); i++) if (denies(i)) return true;
    return false;
  }

  /** "This", "some" or "a little" before a noun: بۇ كىتاب, بەزى ئادەملەر, ئازراق سۇ. An "a" may stand before the words. */
  function amountAt(all, at, followsA) {
    const { words, mass } = grammar.english.amounts, start = followsA ? "a " : "", size = [4, 3, 2, 1].find((size) => at + size <= all.length && Object.hasOwn(words, start + all.slice(at, at + size).join(" ")));
    if (!size) return undefined;
    const said = start + all.slice(at, at + size).join(" "), { any, one, many, quality, alone, itself, isBare, isMany, isOwner, ...rest } = words[said], next = at + size, { being } = grammar.english;
    const isQuality = next < all.length && searchPhrase(all[next], all[next])[0]?.pos === "adjective";
    const direct = next < all.length ? nounAt(all, next, false) : undefined, noun = direct ?? (isQuality && !isBare && next + 1 < all.length ? nounAt(all, next + 1, true) : undefined);
    const isIt = itself && (at === 0 ? being.includes(all[next]) : being.includes(all[at - 1]) && !noun);
    const word = isIt ? itself : next === all.length ? at > 0 && alone : mass.includes(all[next]) && rest.mass ? rest.mass : !noun ? isQuality && quality : (noun.isPlural ? many : one) ?? any;
    return word ? { size, isOwner: isOwner && Boolean(noun), isMany: isMany && word === many, entry: { ...inWords(word, said), pos: "determiner" } } : undefined;
  }

  /**
   * "I have to go" is كېتىشىم كېرەك, my going is needed. The helper stands from one place to another in the
   * words, before the verb; its subject stands before it, or after it in "should I go".
   */
  /** Whether the "I" here is one of us, as in "my friend and I". */
  const isUs = (words, at, nounEnd) => words[at] === "i" && at > 1 && words[at - 1] === "and" && (nounEnd === at - 1 || Object.hasOwn(grammar.english.told.persons, words[at - 2]));
  function needed(entry, words, at, size, mode, from, to, nounEnd, hadVerb) {
    const { needs, told } = grammar.english, isSmall = (word) => told.adverbs.includes(word);
    // "He must have come" is كەلگەن بولسا كېرەك, and "you had better go" كەتسىڭىز ياخشى بولاتتى.
    const guess = /^(will|would|would_it|must|may)( not)? have$|^(had better|rather)/.test(mode) ? grammar.english.guesses[mode.split(" ")[0]] : undefined;
    if (entry.pos !== "verb" || !(guess || Object.hasOwn(needs.said, mode))) return undefined;
    const isTurned = to - from === 1 && to < at && Object.hasOwn(told.persons, words[to]);
    if (!words.slice(isTurned ? to + 1 : to, at).every(isSmall)) return undefined;
    let start = isTurned ? to : from - 1;
    while (!isTurned && start >= 0 && isSmall(words[start])) start--;
    const isNoun = !isTurned && start >= 0 && nounEnd === start + 1;
    const person = isNoun ? "3" : !hadVerb && isUs(words, start, nounEnd) ? "1pl" : start >= 0 && Object.hasOwn(told.persons, words[start]) ? told.persons[words[start]] : undefined;
    if (!person) return undefined;
    if (guess) {
      const isNot = mode.includes(" not") ? ["negative"] : [];
      const lemma = conjugateAs(entry, person, (one) => [...isNot, ...(/^(had|rather)/.test(mode) ? ["conditional", one] : ["past-perfect", "3"])]);
      return lemma && { ...inWords(`${lemma} ${guess[person]}`, asSaid(words.slice(isNoun ? from : start, at + size))), pos: "verb", stem: entry.stem };
    }
    // "Do I have to go" and "does my father have to work".
    const asks = isTurned ? from : isNoun ? words.slice(0, Math.min(start, askedWithin(words))).findIndex((word) => Object.hasOwn(told.asking, word)) : start > 0 && Object.hasOwn(told.asking, words[start - 1]) ? start - 1 : -1;
    const helper = words.slice(from, to).join(" "), isPast = needs.past.includes(helper) || (asks >= 0 && words[asks] === "did");
    // Nobody has to: there is no need. Nobody should: it is needed not to.
    if (mode === "must" && isDenied(words, at)) mode = needs.forced.includes(helper) ? "need not" : "must not";
    if (mode === "may" && isDenied(words, at)) mode = "may not";
    const [first, ...rest] = ["must", "may"].includes(mode) ? ["verbal-noun"] : ["must not", "may not"].includes(mode) ? ["negative", "verbal-noun"] : ["verbal-noun", "genitive"];
    const lemma = conjugateAs(entry, person, (person) => (mode === "need not" ? [first, needs.owners[person], ...rest] : [first, ...rest, needs.owners[person]]));
    return lemma && { ...inWords(`${lemma} ${needs.said[mode][asks < 0 && words[isNoun ? 0 : start - 1] === "if" ? 4 : (isPast ? 1 : 0) + (asks === 0 ? 2 : 0)]}`, asSaid(words.slice(isNoun ? from : asks >= 0 ? asks : start, at + size))), pos: "verb", stem: entry.stem };
  }

  /** Whether an adjective is a noun too, as "official" is. */
  const isThingToo = (word) => grammar.english.alsoThings.includes(word);
  const isPastForm = (verb) => verb === "was" || verb === "were" || (Object.hasOwn(grammar.english.irregular, verb) && !verb.endsWith("s"))
    || (verb.endsWith("ed") && !/(?<!agr|fr|guarant)eed$/.test(verb));
  /** "Built" and "killed", as in "was built": what may be done to something. */
  const wasDone = (word) => Boolean(word) && ((Object.hasOwn(grammar.english.irregular, word) && !word.endsWith("s")) || word.endsWith("ed") || grammar.english.told.sameInPast.includes(word))
    && !grammar.english.told.notPassive.includes(word);

  /** A verb after another, as the first one asks: "began to cry" is يىغلاشقا باشلىدى, "came to see" كۆرگىلى كەلدى. */
  /** What is asked about in "how to swim", "which book to read" and "I know what to do". */
  function askedHow(entry, words, at, size, teller) {
    const { howTo: { asks, accusative, where }, skip } = grammar.english;
    if (words[at - 1] !== "to") return undefined;
    let ask = at - 2;
    while (ask > 0 && ask > at - 4 && !asks.includes(words[ask]) && !skip.includes(words[ask])) ask--;
    if (ask < 0 || !asks.includes(words[ask])) return undefined;
    const isObject = teller && teller.end <= ask && accusative.includes(teller.stem), stem = (words[ask] === "where" && where[entry.stem]) || entry.stem;
    const lemma = conjugate(stem, ["verbal-noun", ...(isObject ? ["accusative"] : [])])[0];
    return lemma && { ...inWords(lemma, asSaid(words.slice(at - 1, at + size))), pos: "verb", stem };
  }

  /** What the word before asks of "to do": "easy to learn" is ئۆگىنىش ئاسان. May change the answers before it. */
  function led(entry, words, at, size, answers, isTold, isTooMuch) {
    const { leads, gerunds, ruled: rules, told: { notDoing } } = grammar.english, isTo = words[at - 1] === "to", last = answers.at(-1);
    if (!isTo && (!words[at].endsWith("ing") || notDoing.includes(words[at]))) return undefined;
    const said = (tags) => {
      const lemma = conjugate(entry.stem, tags)[0];
      return lemma && { ...inWords(lemma, asSaid(words.slice(isTo ? at - 1 : at, at + size))), pos: "verb", stem: entry.stem };
    };
    // "Eating is good", "tired of eating" and "thank you for eating".
    if (!isTo && !isTold && at === 0 && grammar.english.being.includes(words[at + size])) return said(["verbal-noun"]);
    if (!last) return undefined;
    const asks = isTo || last.pos === "noun" ? undefined : ownProp(gerunds.after, words[at - 1]);
    if (asks && words[at - 1] === "for") {
      const found = said(gerunds.thanks.includes(words[at - 2]) ? ["participle", "past", "your-polite"] : ["verbal-noun"]);
      return found && { ...found, ...inWords(`${found.lemma} ${asks}`, found.meanings[0] ?? ""), pos: found.pos, stem: found.stem, meanings: found.meanings, uncertain: found.uncertain };
    }
    if (asks) return said(["verbal-noun", asks]);
    // "To start working" and "to go to see".
    if (last.pos === "verb" && /م[اە][قك]$/.test(last.lemma) && !grammar.english.skip.includes(words[at - 2])) {
      const tag = ["accusative", "dative", "ablative"].find((name) => rules[name].includes(last.stem));
      return tag ? said(["verbal-noun", tag]) : isTo && rules.purpose.includes(last.stem) ? said(["converb", "in-order-to"]) : undefined;
    }
    if (!isTo) return undefined;
    // "It is time to eat" is one thing: يەيدىغان ۋاقىت بولدى.
    if (at === 4 && leads.time.includes(words.slice(0, 3).join(" "))) {
      const lemma = conjugate(entry.stem, ["participle", "present-future"])[0];
      answers.length = 0;
      return { ...inWords(`${lemma} ${leads.timed}`, asSaid(words.slice(0, at + size))), pos: "verb", stem: entry.stem };
    }
    const instead = (place) => {
      if (!answers[place]) return;
      const { lemma, stem, pos, meanings } = answers[place], word = Object.keys(leads.instead).find((word) => word === stem);
      if (word) answers[place] = { ...inWords(lemma.replace(word, leads.instead[word]), meanings[0]), pos, stem: leads.instead[word] };
    };
    const isEnough = last.lemma === leads.enough && words[at - 2] === "enough" && answers.length > 1, isMuch = answers.at(-2)?.lemma === leads.enough && words[at - 3] === "enough" && last.pos === "noun";
    if (isEnough || isMuch) {
      const found = said(["converb", "enough-to"]);
      if (found) answers.splice(isEnough ? -1 : -2, 1);
      if (found && isEnough) instead(answers.length - 1);
      return found;
    }
    if (last.pos === "adjective" && isTooMuch && answers.at(-2)?.lemma === leads.very) {
      const found = said(["ability", "negative", "converb", "enough-to"]);
      if (found) answers.splice(-2, 1);
      if (found) instead(answers.length - 1);
      return found;
    }
    // "The first to come" is بىرىنچى بولۇپ كەلگەن.
    if (Object.hasOwn(leads.order, words[at - 2] ?? "")) {
      answers[answers.length - 1] = { ...inWords(leads.order[words[at - 2]], words[at - 2]), pos: "adverb", stem: last.stem };
      return said(["participle", words.some((word) => ["will", "ll"].includes(word)) ? "present-future" : "past"]);
    }
    // "It takes two hours to go there" is بېرىشقا.
    if (last.pos === "numeral" && words[0] === "it" && words.includes("take=")) return said(["verbal-noun", "dative"]);
    if (last.pos === "noun" && !isTold) return said(["participle", "present-future"]);
    if (last.pos !== "adjective") return undefined;
    if (leads.dative.includes(last.stem)) return said(["verbal-noun", "dative"]);
    // "Happy to see you" is كۆرۈپ خۇشال, and "happy to help" ياردەم قىلىشتىن خۇشال.
    if (leads.moved.includes(last.stem)) return said(rules.seen.includes(entry.stem) ? ["converb", "and-then"] : ["verbal-noun", "ablative"]);
    if (!leads.plain.some((word) => last.stem.split(" ").includes(word))) return undefined;
    instead(answers.length - 1);
    return said(["verbal-noun"]);
  }

  function ruled(entry, words, at, size, { stem, end, who }) {
    const rules = grammar.english.ruled, tag = ["accusative", "dative", "ablative"].find((name) => rules[name].includes(stem));
    let from = at;
    if (words[from - 1] === "to" && end < from) from--;
    const isDenial = words[from - 1] === "not" && end < from;
    if (isDenial) from--;
    // "I saw him come" is ئۇنىڭ كەلگىنىنى كۆردۈم.
    if (who && end === at && rules.seen.includes(stem)) {
      const lemma = conjugate(entry.stem, ["participle", "past", rules.owners[who][0], "accusative"])[0];
      return lemma && { said: { ...inWords(lemma, asSaid(words.slice(at, at + size))), pos: "verb", stem: entry.stem }, owner: rules.owners[who][1] };
    }
    // "He seems to know" is بىلىدىغاندەك كۆرۈنىدۇ.
    if (end === from && !who && words[at - 1] === "to" && rules.seeming.includes(stem)) {
      // "He seems to be happy" is خۇشال كۆرۈنىدۇ.
      if (words[at] === "be" && !isDenial && entry.stem.endsWith(" بول")) return { said: { ...inWords(entry.stem.slice(0, -4), asSaid(words.slice(from, at + size))), pos: "adjective", stem: entry.stem.slice(0, -4) } };
      const lemma = conjugate(entry.stem, [...(isDenial ? ["negative"] : []), "participle", "present-future", "like"])[0];
      return lemma && { said: { ...inWords(lemma, asSaid(words.slice(from, at + size))), pos: "verb", stem: entry.stem } };
    }
    if (end !== from || !(words[at - 1] === "to" || (!who && words[at].endsWith("ing")) || rules.bare.includes(stem))) return undefined;
    const isPurpose = rules.purpose.some((one) => stem === one || stem.endsWith(` ${one}`)) && words[at - 2] !== "going" && !isDenial && !who && words[at - 1] === "to";
    if (!tag && !isPurpose) return undefined;
    const [owner, whose] = who && !rules.unowned.includes(stem) ? rules.owners[who] : [], lemma = conjugate(entry.stem, isPurpose ? ["converb", "in-order-to"] : [...(isDenial ? ["negative"] : []), "verbal-noun", ...(owner ? [owner] : []), tag])[0];
    return lemma && { said: { ...inWords(lemma, asSaid(words.slice(words[at - 1] === "to" ? Math.min(from, at - 1) : at, at + size))), pos: "verb", stem: entry.stem }, owner: rules.wishes.includes(stem) ? whose : undefined };
  }

  /**
   * The verb of a clause about a noun: "the man who came" is كەلگەن ئادەم, "the house that he built"
   * ئۇ سالغان ئۆي. The clause begins after `link`, the place of its "who" or of the noun itself in "the
   * house he built", which is bare. Also tells whether the noun itself does it.
   */
  function related(entry, words, at, size, nounEnd, link, isBare) {
    const { persons, pronouns, plain, doing, passive, between, adverbs, sameInPast } = grammar.english.told, { objects, beforeThing } = grammar.english, verb = words[at];
    let start = at - 1;
    while (start > link && (between.includes(words[start]) || adverbs.includes(words[start]))) start--;
    const isItself = start === link, isNoun = !isItself && nounEnd === start + 1, helper = words.slice(start + 1, at).filter((word) => !adverbs.includes(word)).join(" ");
    if (isNoun ? between.includes(words[link + 1]) : !isItself && !(start === link + 1 && Object.hasOwn(persons, words[start]))) return undefined;
    // "The book you gave me" is سىز ماڭا بەرگەن كىتاب.
    const given = !isItself && objects.givers.includes(entry.stem) && Object.hasOwn(objects.goals, words[at + size] ?? "") ? objects.goals[words[at + size]] : undefined;
    if (isBare && !given && (!objects.verbs.includes(entry.stem) || (at + size < words.length && (beforeThing.includes(words[at + size]) || Object.hasOwn(objects.pronouns, words[at + size]))))) return undefined;
    const isDoing = verb.endsWith("ing"), isOver = isPastForm(verb) || sameInPast.includes(verb) || ["am", "is", "are", "be"].includes(verb);
    const said = (wasDone(verb) ? passive[helper] : undefined) ?? (helper ? (isDoing ? doing : plain)[helper] : isDoing ? undefined : [isOver ? "past" : "present-future"]);
    if (!said) return undefined;
    const kept = said.filter((tag) => !["past", "present-future", "past-habitual"].includes(tag)), isDenial = isDenied(words, at) && !kept.includes("negative");
    const lemma = conjugate(entry.stem, [...kept, ...(isDenial ? ["negative"] : []), "participle", said.includes("present-future") && !said.includes("progressive") ? "present-future" : "past"])[0];
    const name = isItself || isNoun ? "" : `${pronouns[words[start]] ?? ""} `;
    return lemma && { said: { ...inWords(`${name}${given ? `${given} ` : ""}${lemma}`.trim(), asSaid(words.slice(isNoun || isBare ? link + 1 + (isNoun ? start - link : 0) : link, at + size + (given ? 1 : 0)))), pos: "adjective", stem: entry.stem }, isItself, more: given ? 1 : 0 };
  }

  /**
   * A verb as its subject says it: "I went" is باردىم and "she is sleeping" ئۇخلاۋاتىدۇ. The verb begins at this word; nounEnd is where
   * a noun that may be its subject ended. Without a sure subject and tense there is no answer. "When he came" is ئۇ كەلگەندە, and drops
   * its "when".
   */
  const pointsTo = (word) => ["a", "an", "it"].includes(word) || grammar.english.objects.pointers.includes(word) || Object.hasOwn(grammar.english.owners, word);
  /** The words with those before a new sentence left empty: "the door opened" in "when I came the door opened". */
  function anew(words, nounFrom, teller = { end: 0 }) {
    const { beforeThing, told: { clauses, notAfter }, objects } = grammar.english, from = beforeThing.includes(words[nounFrom - 1]) ? nounFrom - 1 : nounFrom;
    if (teller.end > from || !beforeThing.includes(words[from])) return undefined;
    // "She cried when the dog died" has a clause of its own.
    const opening = words[from - 1], isInner = from - 1 > 0 && teller.end < from && Object.hasOwn(clauses, opening);
    const led = words.slice(teller.end, from), isClause = words[0] === "if" || Object.hasOwn(clauses, words[0]);
    const begins = led.length && ["and", "but", "because"].includes(led.at(-1)) ? true : isInner || isClause && (led.length > 0 || !objects.verbs.includes(teller.stem) || words[teller.end - 1].endsWith("ing")) && !led.some((word) => ["that", "who", "which", "or", "and", "to"].includes(word) || notAfter.includes(word));
    return begins ? words.map((word, i) => (i < (isInner ? from - 1 : from) ? "" : word)) : undefined;
  }

  function told(entry, words, at, size, nounEnd, hadVerb, clauseEnd = 0, teller = undefined, nounFrom = 0) {
    const { persons, plain, doing, between, adverbs, asking, askingDone, notAfter, sameInPast, clauses, pronouns, passive, toSomeone, states, notDoing, feelings, seeming } = grammar.english.told, verb = words[at], isDoing = verb.endsWith("ing") && !notDoing.includes(verb);
    // In "the man who has no car died" he did die.
    let denied = isDenied(words.map((word, i) => (i < clauseEnd ? "" : word)), at);
    // The verb of "nobody came" is negative, though "came" is not.
    const spoken = (from) => { const part = words.slice(from, at + size); return asSaid(part) + (denied && !part.some((word) => ["never", "not", "t", "cannot"].includes(word)) ? " (negative)" : ""); };
    const deny = (tags) => (denied && tags && !tags.includes("negative") ? [...tags.slice(0, -1), "negative", ...tags.slice(-1)] : tags);
    const { reported, mayI, allowed } = grammar.english.told;
    const clauseOf = (at) => (at >= 0 && Object.hasOwn(clauses, words[at]) ? clauses[words[at]] : undefined);
    const inClause = ({ tags, word, words: ofWhom, lead, person, keeps, owned, also }, from, before, who, subject) => {
      const all = [...(denied && !before.includes("negative") && !tags.includes("negative") ? [...before, "negative"] : before).filter((tag) => !["present-future", "past", "past-habitual"].includes(tag) && !tags.includes(tag)), ...tags];
      const lemma = conjugateAs(entry, who ?? "3", (one) => (person ? [...all, owned ? reported.owners[one] : one, ...(also ? ["also-or-question"] : [])] : all)), name = person ? undefined : pronouns[subject];
      return lemma && { said: { ...inWords([lead, name, lemma, word ?? ofWhom?.[who ?? "3"]].filter(Boolean).join(" "), spoken(from)), pos: "verb", stem: entry.stem }, drops: keeps ? undefined : words[from] };
    };
    // "After eating" has no subject.
    if (isDoing && clauseOf(at - 1) && !clauseOf(at - 1).person) return inClause(clauseOf(at - 1), at - 1, []);
    let start = at - 1, isAsked = false;
    while (start >= 0 && (between.includes(words[start]) || adverbs.includes(words[start]))) start--;
    let helper = words.slice(start + 1, at).filter((word) => !adverbs.includes(word)).join(" ");
    // "He is about to come".
    if (/^(m|s|re|am|is|are|was|were)$/.test(words[start - 1]) && words[start] === "about" && helper === "to") [helper, start] = [`${words[start - 1]} about to`, start - 2];
    // "Who else came" and "which of them came" are about one person or more.
    if (words[start] === "else" && words[start - 1] === "who") start--;
    const isWhich = start === 2 && words[0] === "which" && words[1] === "of" && Object.hasOwn(grammar.english.objects.pronouns, words[2]);
    // "Did you not eat" asks as "did you eat" does.
    const isAskedNot = helper === "not" && words.slice(0, start).some((word) => Object.hasOwn(asking, word) || askingDone.includes(word));
    if (isAskedNot) [helper, denied] = ["", true];
    const isNoun = nounEnd === start + 1 && start >= 0, subject = words[start], isPast = isPastForm(verb);
    // "I know that he came" and "I think my father came" tell of something else that is done.
    const { doneAlike, nowToo } = grammar.english.told, led = teller && start >= 0 ? words.slice(teller.end, isNoun ? nounFrom : start) : [];
    // "I know what he did" and "tell me where he lives".
    const isAbout = led.some((word) => reported.asks.includes(word)), isToSomeone = reported.toSomeone.includes(teller?.stem);
    const isTold = teller && start >= 0 && led.every((word, i) => word === "that" || word === "the" || grammar.english.beforeThing.includes(word) || reported.asks.includes(word) || (i === 0 && isToSomeone && Object.hasOwn(grammar.english.objects.pronouns, word)));
    // "I am happy that he came" is ئۇنىڭ كەلگىنىدىن.
    const whoAt = !isNoun ? start : grammar.english.beforeThing.includes(words[nounFrom - 1]) ? nounFrom - 1 : nounFrom;
    const isFelt = words[whoAt - 1] === "that" && feelings.includes(words[whoAt - 2]);
    // "It seems that he came" is كەلگەندەك كۆرۈنىدۇ.
    const isSeen = seeming.includes(words[whoAt - (words[whoAt - 1] === "that" ? 2 : 1)]);
    const kind = isSeen ? "seen" : isFelt ? "felt" : !isTold || teller.end > start ? undefined : reported.facts.includes(teller.stem) || (isAbout && [...reported.asked, ...reported.words].includes(teller.stem)) ? "fact" : isAbout ? undefined : reported.thoughts.includes(teller.stem) ? "thought" : reported.words.includes(teller.stem) ? "word" : undefined;
    if (hadVerb && !kind && (isNoun || ((subject === "you" || subject === "it") && !["and", "so", "then", "so_much_more="].includes(words[start - 1]) && !(words[start - 2] === "and" && words[start - 1] === words[0]) && !clauseOf(start - 1)))) return undefined;
    const person = isNoun || isWhich || subject === "who" || (subject === "what" && start === 0 && (isPast || verb.endsWith("s"))) ? "3" : !hadVerb && isUs(words, start, nounEnd) ? "1pl" : start >= 0 && Object.hasOwn(persons, subject) ? persons[subject] : undefined;
    if (!person || words[start - 1] === "t") return undefined;
    // "I have a fever" is how I am, not what I do: I caught one.
    const isIll = size === 3 && grammar.english.told.ill.includes(words[at + 2]);
    if (["have", "has"].includes(verb) && ["a", "an"].includes(words[at + 1]) && size < 3) return undefined;
    // "Did you see" and "where does your brother live": the helper stands before the subject.
    const asks = helper || isFelt || isSeen ? -1 : isNoun ? words.slice(0, Math.min(start, askedWithin(words))).findIndex((word) => Object.hasOwn(asking, word)) : start > 0 && Object.hasOwn(asking, words[start - 1]) ? start - 1 : -1;
    // "Have you eaten" and "has my father come".
    const isAskedDone = asks < 0 && !helper && askingDone.includes(words[0]) && (isNoun || start === 1) && (isPast || sameInPast.includes(verb) || doneAlike.includes(verb));
    if (asks >= 0) [helper, isAsked] = [asking[words[asks]], asks === 0 || (words[asks - 1] === "and" && words[asks] === words[0])];
    if (isAskedDone) [helper, isAsked] = [words[0], true];
    // "May I go" is كەتسەم بولامدۇ.
    if (helper === "" && !isNoun && ["1sg", "1pl"].includes(person) && start === 1 && mayI.includes(words[0]) && !denied && !isPast && !isDoing) {
      const lemma = conjugateAs(entry, person, (one) => ["conditional", one]);
      return lemma && { said: { ...inWords(`${lemma} ${allowed}`, spoken(0)), pos: "verb", stem: entry.stem } };
    }
    const { toldTo } = grammar.english.told, whom = isNoun || size > 1 ? undefined : toldTo.verbs.includes(verb) ? toldTo.whom[subject] : toldTo.asked.includes(verb) ? toldTo.from[subject] : undefined;
    if (whom && passive[helper] && !(asks < 0 && notAfter.includes(words[start - 1]))) {
      const lemma = conjugate(entry.stem, [...deny(passive[helper]), "3", ...(isAsked ? ["also-or-question"] : [])])[0];
      return lemma && { said: { ...inWords(`${whom} ${lemma}`, spoken(asks >= 0 ? asks : start)), pos: "verb", stem: entry.stem }, isDone: true };
    }
    const done = wasDone(verb) && (isNoun || ["it", "="].includes(subject) || !toSomeone.includes(verb)) ? passive[helper] : undefined;
    if (asks < 0 && !isWhich) {
      // "Which bus goes there" is a question of its own.
      const from = isNoun ? words.slice(0, start).findLastIndex((word, i) => i >= clauseEnd && notAfter.includes(word) && !(i === 0 && ["which", "whose"].includes(word))) : notAfter.includes(words[start - 1]) ? start - 1 : -1;
      if (from >= 0 && !kind) {
        const before = done ?? (helper ? (isDoing ? doing : plain)[helper] : isDoing ? undefined : []);
        if (!clauseOf(from) || !before || (["am", "is", "are", "was", "were", "be"].includes(verb) && !wasDone(words[at + 1])) ) return undefined;
        return inClause(clauseOf(from), from, before, person, isNoun ? undefined : subject);
      }
    }
    let tags;
    const isBuilt = !done && person === "3" && size === 1 && (wasDone(verb) || states.includes(verb)) && words[at + 1] !== "to" && /^(is|are|isn|aren)( not| t)?$/.test(helper) && (isNoun || !toSomeone.includes(verb)) && grammar.english.objects.verbs.includes(entry.stem);
    // "He is afraid" is a state, and so is "not afraid".
    const state = size > 1 && ["am", "is", "are"].includes(verb) ? words[at + 1] : entry.meanings.some((meaning) => ` ${bare(meaning)}`.includes(`be ${verb}`)) || (states.includes(verb) && !grammar.english.objects.verbs.includes(entry.stem)) || verb === "gone" ? verb : undefined;
    const isState = state && (state !== verb || /^(am|is|are|was|were|m|s|re|isn|aren|wasn|weren)( not| t)?$/.test(helper));
    if (isState) {
      const isOver = helper.startsWith("w") || !states.includes(state), isNot = /t$/.test(helper);
      // "She is happy" is no more than خۇشال.
      if (entry.stem.endsWith(" بول") && !helper.startsWith("w")) {
        if (person !== "3" || isAsked || isNot || denied) return undefined;
        return { said: { ...inWords(entry.stem.slice(0, -4), spoken(isNoun ? start + 1 : start)), pos: "adjective", stem: entry.stem.slice(0, -4) } };
      }
      tags = [...(isNot ? ["negative"] : []), isOver ? "past" : "present-future"];
    } else if (done) tags = done;
    // "The house is built" is قۇرۇلغان, but "tea is sold here" is what happens.
    else if (isBuilt) tags = ["passive", ...(helper.endsWith("t") ? ["negative"] : []), states.includes(verb) ? "present-future" : "past-perfect"];
    else if (isDoing || helper) tags = (isDoing ? doing : plain)[helper];
    // "I put the book there" is over, but "I put on shoes" may be what I do.
    else if (sameInPast.includes(verb.replace(/^(re|mis)(?=[a-z]{3})/, ""))) tags = (person === "3" && subject !== "they") || (subject !== "you" && pointsTo(words[at + 1] ?? "") && !words.some((word) => ["every", "always", "usually", "often"].includes(word))) ? ["past"] : nowToo.includes(verb) ? ["present-future"] : undefined;
    // "Traitor, rebel" are two nouns: after one thing, a verb has its -s, but not after "my father and my mother".
    else if (isNoun && !isPast && !words.slice(Math.max(0, nounFrom - 2), nounFrom).includes("and") && !verb.endsWith("s") && !words.slice(nounFrom, start + 1).some((word) => (word.endsWith("s") && word !== "this") || grammar.english.plurals.includes(word))) return undefined;
    else if (!["am", "is", "are", "be"].includes(verb)) tags = [isPast ? "past" : "present-future"];
    if (isIll && tags?.at(-1) === "present-future" && !/will|ll|going/.test(helper)) tags = [...tags.slice(0, -1), "past"];
    tags = deny(tags);
    if (!tags) return undefined;
    if (kind === "seen") {
      const lemma = conjugateAs(entry, person, () => [...tags.slice(0, -1), "participle", tags.at(-1) === "present-future" ? "present-future" : "past", "like"]);
      return lemma && { said: { ...inWords([isNoun ? "" : pronouns[subject], lemma].filter(Boolean).join(" "), spoken(isNoun ? start + 1 : start)), pos: "verb", stem: entry.stem }, isDone: Boolean(done) };
    }
    if (kind === "fact" || kind === "felt") {
      const [before, last] = [tags.slice(0, -1), tags.at(-1)], isNow = last === "present-future" && !before.includes("progressive");
      const lemma = conjugateAs(entry, person, (person) => [...before, "participle", isNow ? "present-future" : "past", ...(kind === "felt" ? [] : ["having-or-being"]), reported.owners[person], kind === "felt" ? "ablative" : "accusative"]);
      const from = words[(isNoun ? nounFrom : start) - 1] === "that" && !isNoun ? start - 1 : isNoun ? start + 1 : start;
      return lemma && { said: { ...inWords([isNoun ? "" : reported.whose[subject], lemma].filter(Boolean).join(" "), spoken(from)), pos: "verb", stem: entry.stem }, isDone: Boolean(done), isOwned: isNoun };
    }
    const ask = !isAsked ? [] : [tags.at(-1) === "present-future" ? "question" : "also-or-question"];
    const lemma = conjugateAs(entry, person, (person) => (ask[0] === "question" ? [...tags, ...ask, person] : [...tags, person, ...ask]));
    return lemma && { said: { ...inWords(kind === "thought" ? `${lemma} ${reported.as}` : lemma, spoken(isNoun ? start + 1 : isAskedDone || isWhich ? 0 : asks >= 0 ? asks : start)), pos: "verb", stem: entry.stem }, isDone: Boolean(done) || isBuilt || (size > 1 && ["was", "were"].includes(verb) && Boolean(wasDone(words[at + 1]))) };
  }

  /** In ئاچچىقى كەلمەك, to get angry, the noun would have to agree with the subject as well. */
  /** In بېشى ئاغرىماق, to have a headache, the noun agrees with the person: بېشىم ئاغرىيدۇ. */
  function conjugateAs(entry, person, tagsFor) {
    if (person === "3" || !isOwnNoun(entry)) return conjugate(entry.stem, tagsFor(person))[0];
    // "To make (someone) angry" is about the anger of another.
    if (entry.meanings.some((meaning) => meaning.includes("someone"))) return undefined;
    const theirs = "his-her-its-their", words = entry.stem.split(" "), at = words.findIndex((word) => analyze(word)[0]?.tags.includes(theirs)), [{ stem, tags }] = analyze(words[at]);
    const own = decline(stem, tags.map((tag) => (tag === theirs ? grammar.english.told.reported.owners[person] : tag)))[0], lemma = conjugate(entry.stem, tagsFor(tags.at(-1) === theirs ? "3" : person))[0];
    return own && lemma && lemma.split(" ").map((word, i) => (i === at ? own : word)).join(" ");
  }
  /** How far into a question its "do" may stand: "what time does the train leave". */
  /** The words up to a verb that is a noun too: "in the shop" of "the man in the shop works here". */
  function upToVerb(all, at, nounFrom) {
    const { nounToo, skip, plurals, told: { asking } } = grammar.english;
    const isMany = all.slice(nounFrom, at).some((word) => word.endsWith("s") || plurals.includes(word)) || all.slice(0, nounFrom).some((word) => Object.hasOwn(asking, word));
    const end = all.findIndex((word, i) => i > at + 1 && nounToo.includes(word.replace(/s$/, "")) && (word.endsWith("s") || isMany) && !skip.includes(all[i - 1]) && !["of", "s", "and"].includes(all[i + 1]));
    return end < 0 ? all : all.slice(0, end);
  }
  const askedWithin = (words) => (grammar.english.told.reported.asks.includes(words[0]) ? 6 : 2);
  const isOwnNoun = (entry) => entry.stem.split(" ").slice(0, -1).some((word) => analyze(word)[0]?.tags.includes("his-her-its-their"));

  /** The first answer to each part of a sentence: the longest expressions that the dictionary has, then single words. */
  /** An answer with one more ending: ئاتام, my father, and ئاتامنىڭ. In ئۇلارنىڭ بىرى the last word has it. */
  function withEnding(entry, tag) {
    if (entry.pos === "numeral" && entry.lemma.includes(" ")) return endedLast(entry.lemma, tag);
    if (entry.pos === "pronoun" && entry.lemma.includes(" ") && entry.lemma !== entry.stem) {
      const names = entry.lemma.split(" "), last = withEnding({ lemma: names.pop(), stem: entry.stem.split(" ").at(-1) }, tag);
      return last && [...names, last].join(" ");
    }
    const had = entry.lemma === entry.stem ? [] : analyze(entry.lemma).find((reading) => reading.stem === entry.stem)?.tags;
    return had && decline(entry.stem, [...had, tag])[0];
  }

  /** Whether what comes next has nothing of "her" in it: "I saw her there" and "I saw her last year", but not "her last book". */
  const saysWhen = (after, next) => grammar.english.times.includes(after) || ["there", "here", "again", "often"].includes(after) || (["every", "last", "next"].includes(after) && grammar.english.spans.includes(next));

  /** Whether these three words do something to a thing: "opened the letter" is no "open letter". */
  function isVerbTheThing(part, found) {
    return part.length === 3 && ["the", "a", "an"].includes(part[1]) && found.pos === "noun" && !found.meanings.some((meaning) => meaning.includes(` ${part[1]} `))
      && formsOf(part[0]).some((form) => searchPhrase(`to ${form}`, form)[0]?.pos === "verb");
  }
  /** Whether the last small word of a verb belongs to what comes next: "he came in winter", "I went on Monday", "we waited for a long time", "I went with my sister". */
  function belongsToNext(all, at, size) {
    const { smallWord: apart, spans, days, timed, saysWhat, objects, owners, aged } = grammar.english, last = all[at + size - 1], next = all[at + size], then = all[at + size + 1] ?? "";
    if (size < 2 || !next) return false;
    if (apart.in.includes(last)) return saysWhat.seasons.includes(next) || days.names.includes(next) || Object.hasOwn(timed.months, next) || /^[12][0-9]{3}$/.test(next);
    if (last === "for") return (["a", "an"].includes(next) && (spans.includes(then) || (then === "long" && all[at + size + 2] === "time"))) || (count(next) > 1 && spans.includes(then));
    if (last === "after") return apart.after.includes(next);
    if (size !== 2) return false;
    if (last === "near") return apart.comes.includes(all[at]);
    return last === "with" && apart.goes.includes(all[at]) && ((Object.hasOwn(objects.pronouns, next) && !["it", "this", "that"].includes(next) && !aged.people.includes(then)) || ((Object.hasOwn(owners, next) || ["the", "a", "an"].includes(next)) && (aged.people.includes(then) || ["friend", "friends", "family"].includes(then))));
  }
  /** Whether the rest is only a thing or a person, as after "I know" in "I know him" and "I know the man", but not in "I know he came". */
  function isObjectOnly(all, at) {
    const { objects, owners, pointers, none } = grammar.english, left = all.length - at;
    if (left < 1) return false;
    if (Object.hasOwn(objects.pronouns, all[at]) && (left === 1 || !["you", "it", "her"].includes(all[at]) || saysWhen(all[at + 1], all[at + 2]))) return true;
    if (left === 1 && (Object.hasOwn(none.any, all[at]) || none.subjects.includes(all[at]) || (objects.pointers.includes(all[at]) && all[at] !== "the"))) return true;
    if (partAt(all, at)) return ended(all, at)?.size === left;
    const start = at + (["a", "an", "the"].includes(all[at]) || pointers.includes(all[at]) || Object.hasOwn(owners, all[at]) ? 1 : 0);
    // "I know the man in the shop" is about him too.
    const isOwned = (end) => end > at && all[end] === "s" && end + 1 < all.length && end + 1 + (nounAt(all, end + 1, true)?.size ?? 0) === all.length;
    const isEnd = (end) => end === all.length || isOwned(end) || (end > at && ["in", "on", "at", "near", "behind"].includes(all[end]) && ended(all, end)?.size === all.length - end);
    return [start, start + 1].some((from) => from < all.length && isEnd(from + (nounAt(all, from, true)?.size ?? -from)) && (from === start || searchPhrase(all[start], all[start])[0]?.pos === "adjective"));
  }

  /** "I disagree" as "I don't agree", and "is unable to" as "is not able to". */
  /** Whether this begins as "I wish I could", "I wish you were" and "if only I had" do. */
  function isWish(words) {
    const { wish: { opens, past }, told: { persons }, beforeThing, split } = grammar.english, from = !opens.includes(words.slice(0, 2).join(" ")) ? 0 : words[2] === "that" ? 3 : 2;
    const isPerson = Object.hasOwn(persons, words[from] ?? "");
    if (!from || !(isPerson || beforeThing.includes(words[from]) || split.whose.includes(words[from]))) return false;
    return words.slice(from + 1, from + (isPerson ? 2 : 4)).some((word) => past.includes(word) || isPastForm(word));
  }
  /** "I almost fell" is چۈشكىلى تاس قالدىم, "almost always" دائىم دېگۈدەك and "I have almost finished" ئاساسەن تۈگەتتىم. */
  function almostDid(parts, words) {
    const { persons } = grammar.english.told, at = words.findIndex((word, i) => i + 1 < words.length && ["almost", "nearly"].includes(word)), who = words[at - 1];
    const place = parts.findIndex((part, i) => part?.pos === "adverb" && part.stem === "تاس" && parts[i + 1]), next = parts[place + 1];
    if (at < 0 || place < 0) return;
    const almost = (stem) => ({ ...inWords(stem, words[at]), pos: "adverb", stem });
    // "Almost all of the students": ئوقۇغۇچىلارنىڭ ھەممىسى دېگۈدەك.
    const size = next.lemma.endsWith("نىڭ") && parts[place + 2] ? 2 : 1;
    if (!["verb", "adjective"].includes(next.pos)) parts.splice(place, size + 1, ...parts.slice(place + 1, place + 1 + size), almost("دېگۈدەك"));
    else if (at > 0 && next.pos === "verb" && isPastForm(words[at + 1]) && (Object.hasOwn(persons, who) || !grammar.english.skip.includes(who))) {
      const doing = conjugate(next.stem, ["converb", "in-order-to"])[0], failed = conjugate("تاس قال", ["past", persons[who] ?? "3"])[0];
      if (doing && failed) parts.splice(place, 2, { ...inWords(`${doing} ${failed}`, next.meanings[0]), pos: "verb", stem: next.stem });
    } else parts[place] = almost("ئاساسەن");
  }
  /** What was read as another word is said as it was typed: "he is standing", not "he is staying". */
  function keepTyped(parts, words) {
    for (const [typed, read] of [["standing", "staying"], ["left", "went away"]]) {
      if (!words.includes(typed) || words.includes(read.split(" ")[0])) continue;
      parts.forEach((part, i) => {
        if (part?.pos === "verb" && part.meanings.some((meaning) => meaning.includes(read))) parts[i] = { ...part, meanings: part.meanings.map((meaning) => meaning.replace(read, typed)) };
      });
    }
  }
  /** "I have never seen the sea" is كۆرۈپ باقمىغانمەن, and "have you ever eaten it" يەپ باققانمۇسىز. */
  function neverDid(parts, words) {
    const isAsked = ["have", "has"].includes(words[0]) && words.includes("ever"), never = words.findIndex((word, i) => i > 1 && ((word === "never" && ["have", "has", "ve"].includes(words[i - 1])) || (word === "ever" && words[i - 1] === "t" && ["haven", "hasn"].includes(words[i - 2]))));
    const verbs = parts.filter((part) => part?.pos === "verb");
    if ((!isAsked && never < 0) || verbs.length !== 1) return;
    const [verb] = verbs, doing = conjugate(verb.stem, ["converb", "and-then"])[0], who = isAsked ? words[1] : words[never - (words[never] === "ever" ? 3 : 2)];
    if (!doing) return;
    parts[parts.indexOf(verb)] = { ...inWords(`${doing} ${isAsked ? "باققانمۇ" : "باقمىغان"}${ownProp({ i: "مەن", you: "سىز", we: "مىز" }, who) ?? ""}`, verb.meanings[0]), pos: "verb", stem: verb.stem };
    const adverb = parts.findIndex((part) => part?.stem === "ھەرگىز");
    if (adverb >= 0) parts.splice(adverb, 1);
  }
  /** "Try to sleep" tells somebody to: ئۇخلاشقا ئۇرۇنۇڭ. "Remember to come" is "don't forget to come", كېلىشنى ئۇنتۇماڭ. */
  function toldToDo(words, english) {
    if (/^ *to /i.test(english)) return words;
    const at = words[0] === "please" ? 1 : 0;
    if (words[at] === "remember" && words[at + 1] === "to" && at + 2 < words.length) return ["do", "not", "forget", ...words.slice(at + 1)];
    const isMore = (words[at + 1] === "to" && at + 2 < words.length) || (/^[a-z]{2,}ing$/.test(words[at + 1] ?? "") && !["something", "anything", "everything", "nothing"].includes(words[at + 1]));
    // "Close the door because it is cold"
    const why = words.findIndex((word) => ["because", "if"].includes(word));
    if (at === 0 && why > 1 && why + 2 < words.length && grammar.english.plainly.orders.includes(words[0])) return ["please", ...words];
    // "Drink a lot of water" and "eat two apples"
    if (at === 0 && words.length > 2 && grammar.english.plainly.orders.includes(words[0]) && (count(words[1]) > 0 || ["some", "more", "less"].includes(words[1]) || (words[1] === "a" && ["lot", "glass", "cup", "bottle", "piece", "little"].includes(words[2])))) return ["please", ...words];
    return at === 0 && ["start", "stop", "begin", "try", "forget", "finish"].includes(words[0]) && isMore ? ["please", ...words] : words;
  }
  /** "Afraid of the dark" is قاراڭغۇلۇقتىن, and "I heard him singing" as "I heard him sing". */
  function sensing(all) {
    // "I have been ill since Monday" says that I am.
    const is = ownProp({ i: "am", he: "is", she: "is", it: "is", you: "are", we: "are", they: "are" }, all[0]);
    if (is && ["have", "has", "ve"].includes(all[1]) && all[2] === "been" && all[4] === "since" && all.length > 5 && all[3] !== "to" && !all[3].endsWith("ing")) all.splice(1, 2, is);
    // "It depends on the price" is باھاغا باغلىق.
    for (let i = 1; i + 2 < all.length; i++) {
      if (all[i - 1] === "i" && ["agree", "agreed"].includes(all[i]) && all[i + 1] === "with") all.splice(i, 2, ...(all[i] === "agreed" ? ["did"] : []), "agree=", "to");
      if (["depends", "depended"].includes(all[i]) && all[i + 1] === "on") all.splice(i, 2, all[i] === "depends" ? "is" : "was", "connected=", "to");
    }
    // "My sister is younger than me" is about a younger sister, and "my Uyghur is good" about the language.
    for (let i = 0; i + 1 < all.length; i++) {
      if (all[i] === "younger" && ["sister", "brother", "sisters", "brothers"].includes(all[i + 1])) all[i] = "little";
      if (["sister", "brother"].includes(all[i]) && ["is", "was", "s"].includes(all[i + 1]) && all[i + 2] === "younger" && !["little", "younger", "older", "elder", "big"].includes(all[i - 1])) all.splice(i, 0, "little");
      if (grammar.english.split.whose.includes(all[i - 1]) && ["uyghur", "english", "chinese", "russian", "turkish"].includes(all[i]) && ["is", "was"].includes(all[i + 1])) all[i] += "_tongue=";
    }
    for (let i = 0; i < all.length; i++) {
      // "There is no water in the glass" is about one to drink from.
      if (all[i] === "glass" && all[i - 1] === "the" && ["in", "into", "from"].includes(all[i - 2])) all[i] = "glass=";
      // "The difference between these words" is theirs.
      if (all[i] === "difference" && all[i + 1] === "between" && ["these", "those", "the"].includes(all[i + 2]) && i + 4 === all.length) all[i + 1] = "of";
    }
    const until = [...grammar.english.days.names, "morning", "noon", "evening", "night", "midnight", "today", "tomorrow"];
    for (let i = 0; i < all.length; i++) {
      // "An hour late" is "late one hour", and "sick for a week" ill.
      if (all[i] === "late" && i > 2 && /^(second|minute|hour|day|week|month|year)s?$/.test(all[i - 1]) && ["am", "m", "is", "s", "are", "re", "was", "were", "be", "been"].includes(all[i - 3])) all.splice(i - 2, 3, "late", ["a", "an"].includes(all[i - 2]) ? "one" : all[i - 2], all[i - 1]);
      if (all[i] === "late" && i > 1 && ["a", "an"].includes(all[i - 2]) && ["minute", "hour", "day", "week"].includes(all[i - 1])) all[i - 2] = "one";
      if (all[i] === "sick" && ["been", "am", "m", "are", "re"].includes(all[i - 1]) && ["for", "since"].includes(all[i + 1])) all[i] = "ill";
      // "From morning to night" is ئەتىگەندىن كەچكىچە.
      if (all[i] === "from" && all[i + 2] === "to" && until.includes(all[i + 1]) && until.includes(all[i + 3])) {
        all[i + 2] = "until";
        if (all[i + 1] === "morning" && all[i + 3] === "night") all[i + 3] = "evening";
      }
    }
    for (let i = 1; i < all.length; i++) {
      if (all[i] === "dark" && all[i - 1] === "the" && i > 1 && (i + 1 === all.length || ["and", "or", "but", "with", "when", "because"].includes(all[i + 1]))) all[i] = "darkness";
      if (!["saw", "see", "heard", "hear"].includes(all[i - 1]) || !["me", "you", "him", "us", "them"].includes(all[i]) || !/^[a-z]{2,}ing$/.test(all[i + 1] ?? "")) continue;
      const plain = formsOf(all[i + 1]).slice(1).find((form) => searchPhrase(`to ${form}`, form)[0]?.pos === "verb");
      if (plain) all[i + 1] = plain;
    }
  }
  /** "The bill please" is "give me the bill", and "I feel tired" "I am tired". */
  function simplerWords(all) {
    const { served, times, states, colours, ones } = grammar.english.plainly, thing = all.at(-2);
    if (all.at(-1) === "please" && all.length > 1 && all.length < 5) {
      const isCounted = all.length > 2 && count(all[0]) > 0 && !times.includes(thing) && searchPhrase(thing, thing)[0]?.pos === "noun";
      if (isCounted || served.includes(thing) || (thing === "check" && all.length === 2)) {
        all.pop();
        if (thing === "check") all[0] = "bill";
        all.unshift("please", "give", "me", ...(["bill", "menu"].includes(all[0]) ? ["the"] : []));
      }
    }
    // "How do you spell it" is how it is written.
    if (all[0] === "how" && all.length > 3) for (let i = 2; i < all.length; i++) if (["spell", "spelled", "spelt"].includes(all[i])) all[i] = all[i] === "spell" ? "write" : "written";
    // "Do you have this in red"
    if (all.length === 6 && all[1] === "you" && all[2] === "have" && ones.includes(all[3]) && all[4] === "in" && colours.includes(all[5])) all.splice(3, 3, "a", all[5], "one");
    const be = (who, isPast) => who === "i" ? (isPast ? "was" : "am") : ["he", "she", "it"].includes(who) ? (isPast ? "was" : "is") : isPast ? "were" : "are";
    for (let i = 1; i + 1 < all.length; i++) {
      const who = ["i", "you", "he", "she", "it", "we", "they"], isPast = all[i] === "felt" || all[i - 2] === "did";
      if (["feel", "feels", "felt"].includes(all[i]) && states.includes(all[i + 1]) && !(isPast && all[i + 1] === "better")) {
        if (i === 2 && ["do", "does", "did"].includes(all[0]) && who.includes(all[1])) all.splice(0, 3, be(all[1], isPast), all[1]);
        else if (i > 2 && all[i - 1] === "not" && ["do", "does", "did"].includes(all[i - 2]) && who.includes(all[i - 3]) && all[i + 1] !== "well") all.splice(i - 2, 3, be(all[i - 3], isPast), "not");
        else if (who.includes(all[i - 1])) all[i] = be(all[i - 1], isPast);
      }
      if (all[i] === "feeling" && states.includes(all[i + 1]) && [all[i - 1], all[i - 2]].some((word) => ["am", "is", "are", "m", "s", "re"].includes(word))) all.splice(i, 1);
      // "I am used to it" is "I got used to it", but "it is used to cut" is not.
      if (all[i] === "used" && all[i + 1] === "to" && ones.includes(all[i + 2])) {
        if (all[i + 2] === "the" && ["cold", "heat"].includes(all[i + 3])) all[i + 3] += "=";
        if (["am", "m", "is", "s", "are", "re"].includes(all[i - 1])) all[i - 1] = "got";
        else if (i > 1 && all[i - 1] === "not" && ["am", "m", "is", "s", "are", "re"].includes(all[i - 2])) all.splice(i - 2, 2, "did", "not", "get");
      }
      // "I remember seeing him" is "I remember that I saw him".
      if (["remember", "remembers", "remembered"].includes(all[i]) && who.includes(all[i - 1]) && /^[a-z]{2,}ing$/.test(all[i + 1])) {
        const plain = formsOf(all[i + 1]).slice(1).find((form) => searchPhrase(`to ${form}`, form)[0]?.pos === "verb");
        if (plain) all.splice(i + 1, 1, "that", all[i - 1], "did", plain);
      }
      // "It is used to cut bread" and "used for cutting" say what for.
      if (all[i] === "used" && ["is", "are", "was", "were", "s", "be"].includes(all[i - 1]) && i + 2 < all.length && !["i", "you", "he", "she", "we"].includes(all[i - 2])) {
        const isVerb = (form) => searchPhrase(`to ${form}`, form)[0]?.pos === "verb", doing = all[i + 2];
        const plain = all[i + 1] === "to" ? (!ones.includes(doing) && isVerb(doing) ? doing : undefined) : all[i + 1] === "for" && /^[a-z]{2,}ing$/.test(doing) ? formsOf(doing).slice(1).find(isVerb) : undefined;
        if (plain) all.splice(i + 1, 2, "in", "order", "to", plain);
      }
      if (all[i] === "made" && all[i + 1] === "of" && ["is", "are", "was", "were", "s"].includes(all[i - 1])) all[i + 1] = "from";
      // "The man who left" went away.
      if (all[i + 1] === "left" && i + 2 === all.length && all[i] === "who") all.splice(i + 1, 1, "went", "away");
    }
  }
  /** "Which door did he come from" is قايسى ئىشىكتىن, and "which city are you from" سىز قايسى شەھەردىن. */
  function whichFrom(parts, words) {
    if (!["which", "what"].includes(words[0]) || words.at(-1) !== "from" || words.length < 5) return;
    const thing = searchPhrase(words[1], words[1])[0], from = thing?.pos === "noun" && decline(thing.stem, ["ablative"])[0];
    if (!from) return;
    const at = parts.findIndex((part) => part?.lemma === "قەيەردىن"), who = ownProp({ you: "سىز", he: "ئۇ", she: "ئۇ", it: "ئۇ", they: "ئۇلار" }, words[3]);
    if (at >= 0) parts[at] = { ...inWords(`قايسى ${from}`, `which ${words[1]}`), pos: "pronoun", stem: thing.stem };
    else if (words.length === 5 && ["is", "are"].includes(words[2]) && who) parts.splice(0, parts.length, { ...inWords(`${who} قايسى ${from}`, words.join(" ")), pos: "noun", stem: thing.stem });
  }
  /** "He is not only rich but also kind" is باي بولۇپلا قالماستىن، بەلكى مېھرىبان. */
  function notOnly(parts, wanted) {
    const at = parts.findIndex((part, i) => part?.lemma === "ئەمەس" && parts[i + 1]?.lemma === "پەقەت"), but = parts.findIndex((part) => part?.lemma === "لېكىن");
    if (at < 0 || but < at + 3 || !/ not only .* but also /.test(` ${wanted}`) || !parts[but - 1] || parts[but - 1].pos === "verb") return;
    const one = parts[but - 1], also = parts[but + 1]?.lemma === "ھەم" ? 2 : 1;
    parts.splice(but - 1, also + 1, { ...inWords(`${one.lemma} بولۇپلا قالماستىن`, `not only ${one.meanings[0]}`), pos: one.pos, stem: one.stem }, { ...inWords("بەلكى", "but also"), pos: "conjunction" });
    parts.splice(at, 2);
  }
  /** "The difference between a cat and a dog" is مۈشۈك بىلەن ئىتنىڭ پەرقى. */
  function differing(parts, wanted) {
    const at = parts.findIndex((part) => part?.lemma === "پەرق"), rest = parts.slice(at + 1), last = rest.at(-1);
    if (at < 0 || !wanted.includes("difference between ") || !last || rest.some((part) => !part || part.pos === "verb")) return;
    const difference = { ...inWords("پەرقى", parts[at].meanings[0]), pos: "noun", stem: "پەرق" };
    // "These two words"
    if (last.lemma.endsWith("نىڭ ئارىسىدا")) parts.splice(at, parts.length, ...rest.slice(0, -1), { ...inWords(last.lemma.slice(0, -9), last.meanings[0]), pos: last.pos, stem: last.stem }, difference);
    else if (rest.length === 3 && rest[0].lemma === "ئارىسىدا" && rest[1].pos === "noun" && last.pos === "noun") {
      const whose = withEnding(last, "genitive");
      if (whose) parts.splice(at, parts.length, { ...inWords(`${rest[1].lemma} بىلەن`, rest[1].meanings[0]), pos: "noun", stem: rest[1].stem }, { ...inWords(whose, last.meanings[0]), pos: "noun", stem: last.stem }, difference);
    }
  }
  /** "The way to the station" is بېكەتكە بارىدىغان يول. */
  function wayTo(parts, words) {
    const at = parts.findIndex((part, i) => part?.pos === "noun" && part.stem === "يول" && parts[i + 1]?.pos === "noun" && /[غقگك][اە]$/.test(parts[i + 1].lemma));
    if (at < 0 || !words.some((word, i) => word === "way" && words[i + 1] === "to")) return;
    // "Is this the way to the market" is بۇ بازارغا بارىدىغان يولمۇ.
    const [place] = parts.splice(at + 1, 1), way = parts[at], opens = way.lemma.startsWith("بۇ ") ? "بۇ " : "";
    if (opens) parts[at] = { ...inWords(way.lemma.slice(3), way.meanings[0]), pos: way.pos, stem: way.stem };
    parts.splice(at, 0, { ...inWords(`${opens}${place.lemma} بارىدىغان`, place.meanings[0]), pos: "adjective", stem: "بار" });
  }
  /** "How do you say this in Uyghur" is بۇنى ئۇيغۇرچە قانداق دەيسىز. */
  function inTongue(parts, words) {
    const tongue = parts.at(-1), what = ownProp({ this: "بۇنى", that: "ئۇنى" }, words.at(-3));
    if (!what || words.at(-2) !== "in" || !parts.some((part) => part?.pos === "verb") || !/چ(ە|ىنى)$| تىلىدا$/.test(tongue?.lemma ?? "")) return;
    parts.splice(-1, 1, { ...inWords(what, words.at(-3)), pos: "pronoun" }, { ...inWords(tongue.lemma.replace(/ىنى$/, "ە"), tongue.meanings[0]), pos: tongue.pos, stem: tongue.stem });
  }
  /** "We know each other" is بىر-بىرىمىزنى. */
  function eachOther(parts, words) {
    const at = parts.findIndex((part) => ["بىر-بىرى", "بىر-بىرىگە"].includes(part?.lemma)), verb = parts.find((part) => part?.pos === "verb");
    if (at < 0 || !verb || !words.includes("each")) return;
    const { lemma, pos, stem, meanings } = parts[at], isObject = lemma === "بىر-بىرى";
    if (isObject && !grammar.english.objects.verbs.includes(verb.stem)) return;
    const own = words[0] === "we" || (words.includes("we") && !words.includes("they")) ? "مىز" : "";
    parts[at] = { ...inWords(`بىر-بىرى${own}${isObject ? "نى" : "گە"}`, meanings[0]), pos, stem };
  }
  /** "I saw the children playing" is بالىلارنىڭ ئوينىغىنىنى, and "I helped my mother cook" ئانامغا پىشۇرۇشقا. */
  function seenDoing(parts) {
    for (let i = 0; i + 2 < parts.length; i++) {
      const [does, who, doing] = parts.slice(i, i + 3);
      if (does?.pos !== "verb" || who?.pos !== "noun" || doing?.pos !== "verb" || !/م[اە][قك]$/.test(doing.lemma)) continue;
      const isSeen = ["كۆر", "ئاڭلا"].includes(does.stem) && who.lemma.endsWith("نى"), isHelped = ["ياردەم بەر", "ياردەم قىل"].includes(does.stem) && /[غقگك][اە]$/.test(who.lemma);
      if (!isSeen && !isHelped) continue;
      const lemma = conjugate(doing.stem, isSeen ? ["participle", "past", "his-her-its-their", "accusative"] : ["verbal-noun", "dative"])[0];
      if (!lemma) continue;
      parts[i + 2] = { ...inWords(lemma, doing.meanings[0]), pos: "verb", stem: doing.stem };
      if (isSeen) parts[i + 1] = { ...inWords(`${who.lemma.slice(0, -2)}نىڭ`, who.meanings[0]), pos: who.pos, stem: who.stem };
    }
  }
  /** "I have worked here since May" goes on, "I will have to go" is "I have to go", and "have you eaten yet" "have you eaten". */
  function stillSo(all) {
    const isWho = (word) => ["i", "you", "he", "she", "it", "we", "they"].includes(word), isOne = (word) => ["he", "she", "it"].includes(word), still = grammar.english.stillSo;
    if (["have", "has", "did", "is", "are"].includes(all[0]) && isWho(all[1]) && all.at(-1) === "yet" && !all.includes("not")) all.pop();
    for (let i = 1; i + 3 < all.length; i++) {
      if (isWho(all[i - 1]) && all[i] === "will" && all[i + 1] === "have" && all[i + 2] === "to") all.splice(i, 2, isOne(all[i - 1]) ? "has" : "have");
    }
    if (all[0] === "how" && all[1] === "long" && ["have", "has"].includes(all[2]) && isWho(all[3]) && all.length > 5) {
      const who = all[3], plain = Object.hasOwn(still, all[4]) ? still[all[4]] : undefined;
      if (plain) all.splice(2, 3, isOne(who) ? "does" : "do", who, plain);
      else if (all[4] === "been") all.splice(2, 3, who, who === "i" ? "am" : isOne(who) ? "is" : "are");
      return;
    }
    if (!isWho(all[0]) || !["have", "has", "ve"].includes(all[1]) || !Object.hasOwn(still, all[2] ?? "")) return;
    const long = all.length - 3, isLong = all.slice(-4).join(" ") === "for a long time" || all.indexOf("since") > 2;
    const isSpan = long > 2 && all[long] === "for" && (["a", "an"].includes(all[long + 1]) || count(all[long + 1]) > 0) && grammar.english.spans.includes(all[long + 2]);
    if (!isLong && !isSpan) return;
    if (isSpan && !isLong) all.splice(long, 2, "since", count(all[long + 1]) > 0 ? all[long + 1] : "one");
    const plain = still[all[2]];
    all.splice(1, 2, isOne(all[0]) ? `${plain}s` : plain);
  }
  /** "In an hour" is after one, but "I finished it in an hour" within one, and "by Friday" until then. */
  function timing(all) {
    const span = /^(minute|hour|day|week|month|year)$/, spans = /^(minute|hour|day|week|month|year)s$/, isOne = (word) => ["a", "an", "one"].includes(word);
    const until = [...grammar.english.days.names, "noon", "evening", "midnight", "tomorrow", "then"];
    // "There are seven days in a week" and "twice in a day" say how many.
    const isMany = all.some((word) => ["are", "is", "there", "many", "much", "once", "twice", "times"].includes(word));
    for (let i = 0; i + 1 < all.length; i++) {
      const isPast = all.slice(0, i).some((word) => word === "read" || isPastForm(word)) && !all.includes("will"), after = isPast ? "within" : "after";
      if (["in", "within", "after"].includes(all[i]) && isOne(all[i + 1]) && span.test(all[i + 2] ?? "") && all[i + 3] !== "of" && !(all[i] === "in" && isMany)) {
        all[i + 1] = "one";
        if (all[i] === "in") all[i] = after;
      } else if (all[i] === "in" && all[i + 1] === "half" && isOne(all[i + 2]) && span.test(all[i + 3] ?? "")) all[i] = after;
      else if (all[i] === "in" && isPast && count(all[i + 1]) > 1 && spans.test(all[i + 2] ?? "")) all[i] = "within";
      else if (["in", "after", "within", "for"].includes(all[i]) && all[i + 1] === "a" && all[i + 2] === "few" && spans.test(all[i + 3] ?? "")) all.splice(i, 1);
      else if (isOne(all[i]) && span.test(all[i + 1]) && ["ago", "later"].includes(all[i + 2])) all[i] = "one";
      else if (all[i] === "by" && i + 2 === all.length && until.includes(all[i + 1])) all[i] = "until";
    }
  }
  /** "After a few days" is بىر نەچچە كۈندىن كېيىن, and "within half an hour" يېرىم سائەت ئىچىدە. */
  function inTime(parts, wanted) {
    const [, before, doing] = /^(.*?)\b(in|after|within|for) a few (?:minute|hour|day|week|month|year)s\b/.exec(wanted) ?? [];
    for (let i = 0; i + 1 < parts.length; i++) {
      const [one, two] = [parts[i], parts[i + 1]];
      if (doing && one?.lemma === "بىر نەچچە" && two?.pos === "noun") {
        const isWithin = doing === "within" || (doing === "in" && !before.includes("will ") && before.split(" ").some((word) => word === "read" || isPastForm(word)));
        const lemma = doing === "for" ? two.stem : isWithin ? `${two.stem} ئىچىدە` : `${decline(two.stem, ["ablative"])[0]} كېيىن`;
        parts.splice(i, 2, { ...inWords(`بىر نەچچە ${lemma}`, `${doing} a few ${two.meanings[0]}`), pos: "adverb", stem: two.stem });
      } else if (one?.lemma === "ئىچ" && two?.pos === "noun" && /\b(within|in half) /.test(wanted)) parts.splice(i, 2, { ...inWords(`${two.lemma} ئىچىدە`, `within ${two.meanings[0]}`), pos: "noun", stem: two.stem });
      else if (one?.lemma === "ئاخىرقى" && two?.lemma === "يىلدىن بېرى") parts.splice(i, 2, { ...inWords("بۇلتۇردىن بېرى", "since last year"), pos: "adverb", stem: "بۇلتۇر" });
    }
  }
  /** "Both you and I" is "you and I", "I do not have money or time" "I have neither", and "he neither eats nor drinks" "he does not eat and does not drink". */
  function pairing(all) {
    const isWho = (word) => ["i", "you", "he", "she", "we", "they"].includes(word), isVerb = (form) => searchPhrase(`to ${form}`, form)[0]?.pos === "verb";
    if (all[0] === "both" && isWho(all[1]) && all[2] === "and") all.shift();
    if (all[0] === "we" && all[1] === "both" && all.length > 2) all.splice(1, 1);
    for (let i = 1; i + 1 < all.length; i++) if (all[i - 1] === "and" && all[i] === "i" && all[i + 1] === "know") all[i + 1] = "know=";
    if (!isWho(all[0])) return;
    const isNot = ["do", "does", "did"].includes(all[1]) && all[2] === "not", or = all.lastIndexOf("or");
    if (isNot && all[1] !== "did" && all[3] === "have" && or > 4 && or + 1 < all.length && all.length < 10) {
      all[or] = "nor=";
      all.splice(1, 3, ["he", "she"].includes(all[0]) ? "has" : "have", "neither");
    } else if (isNot && all.length === 6 && or === 4 && isVerb(all[3]) && isVerb(all[5])) all.splice(4, 1, "and", all[0], all[1], "not");
    else if (all.length === 5 && all[1] === "neither" && all[3] === "nor=") {
      const [one, two] = [all[2], all[4]].map((word) => formsOf(word).findLast(isVerb)), help = one === all[2] ? "do" : all[2].endsWith("s") ? "does" : "did";
      if (one && two) all.splice(1, 4, help, "not", one, "and", all[0], help, "not", two);
    }
  }
  /** "My father and I went" is ئاتام بىلەن مەن, "two and a half hours" ئىككى يېرىم سائەت, and "I have neither money nor time" نە پۇلۇم نە ۋاقتىم يوق. */
  function besides(parts, wanted) {
    const me = /^(?:both )?((?:[a-z]+ )?[a-z]+) and i(?: |$)/.exec(wanted)?.[1], who = ownProp({ you: "سىز", he: "ئۇ", she: "ئۇ", they: "ئۇلار" }, me);
    const isNoun = !who && /^(my|your|his|her|our|their|the) /.test(me ?? "") && parts[0]?.pos === "noun", from = isNoun ? 1 : 0;
    const does = me ? parts.findIndex((part, i) => i >= from && /(ۇق|ۈق|مىز)$/.test(part?.lemma ?? "")) : -1;
    if ((who || isNoun) && (does >= 0 || parts.length === from)) {
      if (does >= 0) parts[does] = { ...parts[does], meanings: parts[does].meanings.map((one) => one.replace(/^I /, "we ")) };
      parts.splice(0, from, { ...inWords(`${who ?? parts[0].lemma} بىلەن مەن`, `${who ? me : parts[0].meanings[0]} and I`), pos: "pronoun", stem: isNoun ? parts[0].stem : "مەن" });
    }
    if (/^we both /.test(wanted) && parts.length) parts.unshift({ ...inWords("ئىككىمىز", "both of us"), pos: "pronoun" });
    for (let i = 0; i + 1 < parts.length; i++) {
      if (parts[i]?.pos !== "numeral" || parts[i].lemma.includes(" ") || parts[i + 1]?.lemma !== "بىر يېرىم") continue;
      const span = parts[i + 2]?.pos === "noun" ? parts[i + 2] : undefined;
      parts.splice(i, span ? 3 : 2, { ...inWords([parts[i].lemma, "يېرىم", span?.lemma].filter(Boolean).join(" "), [parts[i].meanings[0], "and a half", span?.meanings[0]].filter(Boolean).join(" ")), pos: "numeral" });
    }
    const owner = ownProp({ i: "my", you: "your-polite", he: "his-her-its-their", she: "his-her-its-their", they: "his-her-its-their", we: "our" }, wanted.split(" ")[0]);
    const [no] = parts, things = parts.filter((part) => part && part.lemma !== "نە");
    if (!owner || !/ (have|has|had) /.test(wanted) || things.length !== 2 || no?.lemma !== "نە" || things.some((part) => part.pos !== "noun")) return;
    const [one, two] = things.map((part) => decline(part.stem, [owner])[0]);
    if (!one || !two) return;
    const none = wanted.includes(" had ") ? "يوق ئىدى" : "يوق";
    parts.splice(0, parts.length, { ...inWords(`نە ${one}`, `neither ${things[0].meanings[0]}`), pos: "noun", stem: things[0].stem }, { ...inWords(`نە ${two} ${none}`, `nor ${things[1].meanings[0]}`), pos: "noun", stem: things[1].stem });
  }
  /** "In order to learn" is ئۆگىنىش ئۈچۈن, and "I know something you said" سىز دېگەن نەرسىنى. */
  function whatFor(parts) {
    for (let i = 0; i + 1 < parts.length; i++) {
      const [link, does] = [parts[i], parts[i + 1]];
      if (link?.lemma !== "ئۈچۈن" || link.meanings[0] !== "in order to" || does?.pos !== "verb" || !/م[اە][قك]$/.test(does.lemma)) continue;
      const doing = conjugate(does.stem, ["verbal-noun"])[0];
      if (doing) parts.splice(i, 2, { ...inWords(`${doing} ئۈچۈن`, `in order ${does.meanings[0]}`), pos: "verb", stem: does.stem });
    }
    const [knows, said, thing] = parts;
    if (knows?.lemma !== "مەن بىلىمەن" || said?.pos !== "adjective" || !/[غقگك][اە]ن$/.test(said.lemma) || thing?.lemma !== "نەرسە") return;
    parts[2] = { ...inWords("نەرسىنى", thing.meanings[0]), pos: "noun", stem: thing.stem };
  }
  /** "Everything he said", "the food my mother cooks" and "the best film I have ever seen" say of a thing what "that" would open. */
  function describing(all) {
    const isWho = (word) => ["i", "you", "he", "she", "we", "they"].includes(word), { skip, beforeThing, being } = grammar.english;
    // "Someone you know" is a person that you know, and "what is it used for" asks نېمىگە.
    for (let i = 1; i + 2 < all.length; i++) if (["someone", "somebody"].includes(all[i]) && isWho(all[i + 1]) && !["met", "meet"].includes(all[i - 1])) all.splice(i, 1, "the", "person");
    if (all[0] === "what" && ["is", "are"].includes(all[1]) && all.length > 4 && all.length < 7 && all.at(-2) === "used" && all.at(-1) === "for") all.splice(0, all.length, ...(all.length === 5 && ["this", "that", "these", "those"].includes(all[2]) ? [all[1] === "is" ? "it" : "they"] : all.slice(2, -2)), all[1], "used", "what_to=");
    if (all[0] === "all" && isWho(all[1]) && all.length > 2) all[0] = "everything";
    // A "the" that opened the whole has gone by now.
    const isThe = (at) => at < 0 || all[at] === "the", isThing = (word) => Boolean(word) && !skip.includes(word);
    const isNoun = (word) => isThing(word) && !grammar.english.times.includes(word) && (word.endsWith("=") || searchPhrase(word, word)[0]?.pos === "noun");
    for (let i = 0; i + 2 < all.length; i++) {
      // "The only friend" and "the first person" that somebody met.
      const isMet = isWho(all[i + 2]) || ["who", "that"].includes(all[i + 2]);
      if (all[i] === "only" && isThe(i - 1) && all[i + 1] === "one" && ["who", "that"].includes(all[i + 2])) all[i + 1] = "person";
      if (all[i] === "only" && isThe(i - 1) && !["one", "ones", "people"].includes(all[i + 1]) && isThing(all[i + 1]) && (i > 0 || isMet)) all[i] = "only=";
      if (["first", "last", "only="].includes(all[i]) && all[i + 1] === "person" && isMet) all[i + 1] = "person=";
      // "The best film I have ever seen"
      if (all[i + 2] === "ever" && ["have", "ve", "has", "had"].includes(all[i + 1]) && isWho(all[i]) && all.slice(0, i).some((word) => /^(best|worst|most|first|only=)$|est$/.test(word))) all.splice(i + 2, 1);
      // "The food my mother cooks"
      if (isThe(i - 1) && isNoun(all[i]) && all[i + 1] !== "a" && all[i + 1] !== "an" && all[i + 1] !== "the" && beforeThing.includes(all[i + 1]) && isThing(all[i + 2]) && isThing(all[i + 3]) && /[a-z]s$/.test(all[i + 3]) && !being.includes(all[i + 3]) && searchPhrase(`to ${all[i + 3]}`, all[i + 3])[0]?.pos === "verb") all.splice(i + 1, 0, "that");
      const after = all[i + 1] === "that" ? i + 2 : i + 1;
      if (!isWho(all[after]) || after + 1 >= all.length) continue;
      const isAny = ["everything", "something", "anything"].includes(all[i]) && !["t", "not"].includes(all[i - 1]) && !being.includes(all[after + 1]) && !["need", "needs", "have", "has", "had"].includes(all[after + 1]);
      if (isAny) all[i] += "=";
      // "I know" is no phrase in "the people I know".
      const at = ["don", "doesn", "didn"].includes(all[after + 1]) ? after + 3 : after + 1;
      const isKnowing = ["know", "knows", "knew"].includes(all[at]) && isNoun(all[i]) && (isAny || isThe(i - 1) || (isThe(i - 2) && isThing(all[i - 1])));
      if (isKnowing) all[at] += "=";
      if ((isAny || isKnowing) && after === i + 1) all.splice(i + 1, 0, "that");
    }
  }

  /** "He thinks I will come" is مېنى كېلىدۇ دەپ: with كېلىمەن it would be himself. */
  function thoughtOfMe(parts, words) {
    const thinks = words.findIndex((word) => /^(think|thinks|thought|believes?|believed|hopes?|hoped)$/.test(word)), who = words.findIndex((word) => word === "i" || word === "we");
    const told = parts.findIndex((part) => grammar.english.told.reported.thoughts.includes(part?.stem)), at = parts.findIndex((part, i) => i > told && part?.pos === "verb" && part.lemma.endsWith(" دەپ"));
    if (thinks < 1 || who < thinks || told < 0 || at < 0) return;
    const lemma = parts[at].lemma.replace(/([دت])(ىم|[ۇۈ]ق) دەپ$/, "$1ى دەپ").replace(/(ى|ي)(مەن|مىز) دەپ$/, "$1دۇ دەپ").replace(/ان(مەن|مىز) دەپ$/, "ان دەپ");
    const mine = lemma.startsWith("قورسىقىم ");
    if (lemma === parts[at].lemma && !mine) return;
    const whom = words[who] === "i" ? "me" : "us";
    parts[at] = { ...inWords(mine ? lemma.replace("قورسىقىم ", "مېنىڭ قورسىقىمنى ") : lemma, parts[at].meanings[0]), pos: "verb", stem: parts[at].stem };
    if (!mine) parts.splice(told + 1, 0, { ...inWords(grammar.english.objects.pronouns[whom], whom), pos: "pronoun" });
  }
  /** "I know that he is ill": what he is said to be gets its ending. */
  function saidToBe(parts, words) {
    const { saidToBe: rules, told: { persons, reported }, beforeThing, split } = grammar.english;
    // "He told me that she is ill" names who heard it first.
    const opens = words.findIndex((word) => rules.openers.includes(word)), isTelling = (part) => part && (reported.facts.includes(part.stem) || reported.asked.includes(part.stem));
    // "Tell me what happened" is نېمە بولغانلىقىنى.
    if (words.at(-1) === "happened" && parts.at(-1)?.lemma === rules.happened[0] && parts.slice(0, -1).some(isTelling)) {
      parts[parts.length - 1] = { ...parts.at(-1), ...inWords(rules.happened[1], "what happened"), pos: "pronoun", stem: parts.at(-1).stem };
      return;
    }
    const tells = words.findIndex((word) => rules.openers.includes(word) || rules.asking.includes(word)), opener = tells >= 0 && Object.hasOwn(grammar.english.objects.pronouns, words[tells + 1] ?? "") ? tells + 1 : tells, asked = words[opener + 1];
    // "I know where he is" is ئۇنىڭ قەيەردە ئىكەنلىكىنى.
    if (opener >= 0 && ["where", "who", "what"].includes(asked) && opener + 3 < words.length && ["am", "is", "are", "was", "were"].includes(words.at(-1)) && (words.length === opener + 4 ? Object.hasOwn(persons, words[opener + 2]) : words.length <= opener + 6 && (beforeThing.includes(words[opener + 2]) || split.whose.includes(words[opener + 2])))) {
      const told = parts.findIndex(isTelling), where = told + 1 + opener - tells, who = words[opener + 2], isOne = words.length === opener + 4, last = parts.at(-1);
      if (told < 0 || parts.includes(undefined) || parts[where]?.pos !== "pronoun" || parts.length < where + (isOne ? 1 : 2)) return;
      const fact = `${parts[where].lemma} ${rules.fact}${rules.facts[isOne ? persons[who] : "3"] ?? rules.facts["3"]}`;
      const theirs = isOne ? undefined : withEnding(last, "genitive"), meaning = asSaid(words.slice(opener + 1));
      if (isOne) parts.splice(where, parts.length, { ...inWords([reported.whose[who], fact].filter(Boolean).join(" "), meaning), pos: "pronoun", stem: parts[where].stem });
      else if (theirs) parts.splice(where, parts.length, ...parts.slice(where + 1, -1), { ...inWords(theirs, last.meanings[0]), pos: last.pos, stem: last.stem }, { ...inWords(fact, `${asked} … ${words.at(-1)}`), pos: "pronoun", stem: parts[where].stem });
      return;
    }
    const whom = words[opens + 2] === "that" && Object.hasOwn(grammar.english.objects.pronouns, words[opens + 1]) ? 1 : 0;
    const start = opens + whom + (words[opens + whom + 1] === "that" ? 2 : 1), subject = words[start];
    if (opens < 1 || !(Object.hasOwn(persons, subject ?? "") || beforeThing.includes(subject) || split.whose.includes(subject) || ["this", "that", "these", "those"].includes(subject))) return;
    const is = words.findIndex((word, i) => i > start && rules.is.includes(word)), told = parts.findIndex((part) => part && (reported.facts.includes(part.stem) || reported.thoughts.includes(part.stem)));
    if (is < 0 || is > start + 3 || is + 1 === words.length || told < 0 || told + whom + 1 >= parts.length || parts.slice(told + 1).includes(undefined)) return;
    // "I saw my brother's book" says whose it is, not what he is.
    if (words[is] === "s" && !words.slice(is + 1).some((word) => rules.is.includes(word)) && parts.some((part) => part?.lemma.endsWith("نىڭ") && part.meanings[0]?.endsWith("'s"))) return;
    // "That he is not ill" has a word of its own for "not".
    const denied = parts.findIndex((part, i) => i > told + whom && i + 1 < parts.length && part.lemma === rules.not.trim());
    if (denied >= 0) parts.splice(denied, 1);
    const last = parts.at(-1), isFact = reported.facts.includes(parts[told].stem), wasSo = last.lemma.endsWith(rules.was), isNot = denied >= 0 || last.lemma.endsWith(rules.not);
    if (!rules.kinds.includes(last.pos) && !wasSo && !isNot) return;
    // Without its ending بۇ يەردىسىز is بۇ يەردە again.
    const bare = (lemma, ending) => (ending && lemma.endsWith(ending) ? lemma.slice(0, -ending.length).replace(/([دت])ى$/, "$1ە") : lemma);
    // "He thinks that I am rich" is مېنى باي دەپ: with مەن it would be himself.
    const isOther = !isFact && ["i", "we"].includes(subject) && !words.slice(0, opens).some((word) => word === "i" || word === "we");
    const plain = isFact ? bare(bare(bare(last.lemma, rules.was), rules.endings[subject]), rules.not) : (isOther ? bare(last.lemma, rules.endings[subject]) : last.lemma) + (denied >= 0 ? rules.not : "");
    const fact = () => (isNot ? rules.not.trim() : rules.fact) + (rules.facts[persons[subject]] ?? rules.facts["3"]);
    const set = (at, lemma, meaning) => { parts[at] = { ...inWords(lemma, meaning), pos: parts[at].pos, stem: parts[at].stem }; };
    // One answer for all of it means all of it.
    set(parts.length - 1, `${plain} ${isFact ? fact() : reported.as}`, told + whom + 2 === parts.length ? asSaid(["that", ...words.slice(start)]) : last.meanings[0]);
    if (isOther) set(told + whom + 1, `${grammar.english.objects.pronouns[subject === "i" ? "me" : "us"]} ${parts[told + whom + 1].lemma}`, parts[told + whom + 1].meanings[0]);
    if (isFact && reported.whose[subject]) set(told + whom + 1, `${reported.whose[subject]} ${parts[told + whom + 1].lemma}`, parts[told + whom + 1].meanings[0]);
    // "That my mother is here" is ئانامنىڭ بۇ يەردە ئىكەنلىكى.
    const who = parts[told + whom + 1], theirs = isFact && !Object.hasOwn(persons, subject) && parts.length === told + whom + 3 && who.pos === "noun" && withEnding(who, "genitive");
    if (theirs) set(told + whom + 1, theirs, who.meanings[0]);
  }

  /** "More than ten" is ئوندىن ئارتۇق, "more than ten years" ئون يىلدىن ئارتۇق. */
  function beyondAt(all, at) {
    const { roughly, spans } = grammar.english, size = all[at] === "over" ? 1 : 2, word = roughly.beyond[all.slice(at, at + size).join(" ")], number = all[at + size];
    if (!word || number === undefined || count(number) < 2 || (size === 1 && at > 0 && !roughly.after.includes(all[at - 1]))) return undefined;
    const numeral = searchPhrase(number, number)[0];
    if (numeral?.pos !== "numeral") return undefined;
    const span = spans.includes(all[at + size + 1]) ? nounAt(all, at + size + 1, true) : undefined, end = at + size + 1 + (span?.size ?? 0);
    const endWord = span
      ? decline(grammar.numbers.counted[all[at + size + 1]] ?? span.entry.stem, ["ablative"])[0]
      : decline(numeral.stem.split(" ").at(-1), ["ablative"])[0];
    if (!endWord) return undefined;
    const lemma = span ? `${numeral.lemma} ${endWord}` : [...numeral.lemma.split(" ").slice(0, -1), endWord].join(" ");
    return { size: end - at, entry: { ...inWords(`${lemma} ${word}`, all.slice(at, end).join(" ")), pos: "numeral", stem: numeral.stem } };
  }

  function plainly(words, isThing = false) {
    const { opposite: { verbs, helpers, asked, cost, costNot, makes, notGot, tongues, tongueVerbs, takes, moves, movesTo, goings, asks, gets, breaks, machines, named, notFull, notSkilled, oldThings }, objects, being, skip, split, beforeThing, spans, wish, told: { persons, reported, clauses, sameInPast } } = grammar.english, all = [...words];
    const joinsClause = Object.keys(clauses).filter((name) => name.includes("_"));
    // "Didn't you eat" is "did you not eat".
    const start = reported.asks.includes(all[0]) ? 1 : 0;
    if (all.length > start + 3 && all[start + 1] === "t" && Object.hasOwn(asked, all[start])) {
      const isThis = ["this", "that"].includes(all[start + 2]) && searchPhrase(all[start + 3], all[start + 3])[0]?.pos !== "noun";
      const from = start + 2 + (split.whose.includes(all[start + 2]) || ["this", "that", "these", "those"].includes(all[start + 2]) ? 1 : 0), end = isThis || Object.hasOwn(persons, all[start + 2]) ? start + 3 : from < all.length && !skip.includes(all[from]) && (from > start + 2 || searchPhrase(`to ${all[from]}`, all[from])[0]?.pos !== "verb") ? from + (nounAt(all, from, true)?.size ?? all.length) : all.length;
      if (end < all.length) all.splice(start, end - start, asked[all[start]], ...all.slice(start + 2, end), "not");
    }
    // "I wish I could go" and "if only I could go" are كاشكى كېتەلىسەم, if I could go.
    if (isWish(all)) all.splice(0, all[2] === "that" ? 3 : 2, "if");
    // "What is the weather like" is "how is the weather".
    if (all.length > 3 && all[0] === "what" && ["is", "was", "are", "were"].includes(all[1]) && all.at(-1) === "like") all.splice(0, all.length, "how", ...all.slice(1, -1));
    const { whomWith, whomDone, metWith, metOnly } = grammar.english, asksWhom = ["who", "whom", "what"].includes(all[0]) && (grammar.english.whom.asks.includes(all[1]) || (being.includes(all[1]) && all.at(-2)?.endsWith("ing")));
    // "Who did you go with" is about كىم بىلەن, and so is "who did you meet".
    if (asksWhom && all.length > 4) {
      const last = all.at(-1), asked = all[0] === "whom" ? "who" : all[0], isDone = Object.hasOwn(whomDone, last) && whomDone[last].includes(all.at(-2));
      const said = isDone ? (asked === "who" ? "whom=" : "what=") : `${asked}_${last}=`;
      if (Object.hasOwn(whomWith, said)) all.splice(0, all.length, said, ...all.slice(1, isDone ? undefined : -1));
      if (all.at(-1) === "living") all[all.length - 1] = "dwelling";
    }
    if (asksWhom && all.length === 4 && all[0] !== "what" && metWith.includes(all[3]) && !metOnly.includes(all[3])) all[0] = "who_with=";
    // "The more you read the more you learn" is قانچە ئوقۇسىڭىز شۇنچە ئۆگىنىسىز.
    const more = isThing && all[0] === "more" && (Object.hasOwn(persons, all[1] ?? "") || beforeThing.includes(all[1])) ? all.findIndex((word, i) => i > 2 && word === "the" && (all[i + 1] === "better" ? i + 2 === all.length : all[i + 1] === "more" && (Object.hasOwn(persons, all[i + 2] ?? "") || beforeThing.includes(all[i + 2])))) : -1;
    if (more > 0) {
      all.splice(more, 2, "so_much_more=", ...(all[more + 1] === "better" ? ["good"] : []));
      all.splice(0, 1, "how_much_more=", "if=");
    }
    // "If you read you learn" has two parts.
    if (["if", "when", "whenever"].includes(all[0]) && all[1] === "you") {
      const next = all.findIndex((word, i) => i > 2 && word === "you" && i + 1 < all.length);
      if (next > 0 && !["so", "then", "and", "or", "but", "that"].includes(all[next - 1])) all.splice(next, 0, "so");
    }
    // "Go there" is "go to there", ئۇ يەرگە بار.
    for (let i = 0; i + 1 < all.length; i++) if (["go", "goes", "going", "went", "gone"].includes(all[i]) && all[i + 1] === "there") all.splice(i + 1, 0, "to");
    // "Keep talking" is گەپ قىلىۋېرىڭ, and "he kept talking" گەپ قىلىۋەردى, one verb.
    const orders = all[0] === "please" ? 1 : 0;
    if (all[orders] === "keep" && all.at(orders + (all[orders + 1] === "on" ? 2 : 1))?.endsWith("ing")) all.splice(orders, all[orders + 1] === "on" ? 2 : 1, "do_keep");
    for (let i = 1; i + 1 < all.length; i++) {
      if (!["keep", "keeps", "kept"].includes(all[i])) continue;
      const doing = all[i + 1] === "on" ? i + 2 : i + 1;
      if (all[doing]?.endsWith("ing") && !grammar.english.told.notDoing.includes(all[doing])) all.splice(i, doing - i, `${all[i]}_doing`);
    }
    // "Who is it for" is about it being for whom.
    if (all.length > 3 && ["who", "whom"].includes(all[0]) && ["is", "are", "was", "were"].includes(all[1]) && all.at(-1) === "for") all.splice(0, all.length, ...all.slice(2, -1), all[1], "who_for=");
    // "I am allergic to nuts" has an allergy.
    for (let i = 1; i < all.length; i++) if (all[i] === "allergic" && ["am", "is", "are", "m", "s", "re"].includes(all[i - 1])) all.splice(i - 1, 2, ["is", "s"].includes(all[i - 1]) ? "has" : "have", "an", "allergy");
    // "Two more books" are يەنە ئىككى كىتاب.
    for (let i = 0; i + 1 < all.length; i++) if (all[i + 1] === "more" && all[i + 2] !== "than" && (Object.hasOwn(grammar.numbers.english, all[i]) || /^[0-9]+$/.test(all[i]))) all.splice(i, 2, "yet_more=", all[i]);
    // "Would you have come" asks كەلگەن بولاتتىڭىزمۇ, and "what would you have done" has a word that asks.
    const would = all.indexOf("would");
    if (would >= 0 && would < 3 && Object.hasOwn(persons, all[would + 1] ?? "") && all[would + 2] === "have" && all[would + 3]) all.splice(would, 2, all[would + 1], would ? "would" : "would_it");
    // "If he had come" is ئەگەر ئۇ كەلگەن بولسا, and "if he had not come" كەلمىگەن بولسا.
    for (let i = 0; i + 3 < all.length; i++) {
      if (all[i] !== "if" || !Object.hasOwn(persons, all[i + 1]) || all[i + 2] !== "had") continue;
      const isNot = all[i + 3] === "not", done = all[i + (isNot ? 4 : 3)];
      if (done && (isPastForm(done) || sameInPast.includes(done) || ["come", "become", "run"].includes(done)) && done !== "had") all.splice(i, 3, "if_had", all[i + 1], ...(isNot ? ["did"] : []));
    }
    // "You are tired, aren't you" asks شۇنداقمۇ at its end.
    if (all.length > 4 && all.at(-2) === "t" && Object.hasOwn(persons, all.at(-1)) && Object.hasOwn(asked, all.at(-3))) all.splice(-3, 3, "is_that_so=");
    // "Neither he nor I" is نە ئۇ نە مەن.
    if (all.includes("neither")) for (let i = 1; i < all.length; i++) {
      if (all[i] !== "nor") continue;
      all[i] = "nor=";
      // "Neither you nor I know" is what we don't know.
      const two = [all[i - 1], all[i + 1]];
      if (i + 2 < all.length && !["or", "nor"].includes(all[i + 2]) && two.every((word) => Object.hasOwn(persons, word))) all.splice(i + 2, 0, two.some((word) => ["i", "we"].includes(word)) ? "we" : "he");
    }
    // "On the other side of the street" is across it.
    for (let i = 0; i + 5 < all.length; i++) if (all.slice(i, i + 5).join(" ") === "on the other side of") all.splice(i, 5, "across");
    const { homeward, lessons } = grammar.english;
    for (let i = 0; i + 1 < all.length; i++) {
      // "I am living here" is about where one lives, not about being alive.
      if (all[i] === "living" && i && ["in", "with", "at", "here", "there", "near", "alone"].includes(all[i + 1])) all[i] = "dwelling";
      // "Walk home" and "take me home" are about the way there: ئۆيگە.
      if (all[i + 1] === "home" && i && Object.hasOwn(objects.pronouns, all[i]) && !being.includes(all[i - 1])) all.splice(i + 1, 0, "to");
      else if (all[i + 1] === "home" && homeward.includes(all[i]) && !all[i].startsWith("go") && all[i] !== "went") all.splice(i + 1, 0, "to");
      // "He met my friend" is "he met with my friend", دوستۇم بىلەن.
      else if (metWith.includes(all[i]) && !being.includes(all[i - 1] ?? "") && (Object.hasOwn(objects.pronouns, all[i + 1] === "with" ? all[i + 2] : all[i + 1]) || split.whose.includes(all[i + 1] === "with" ? all[i + 2] : all[i + 1])) && (all[i + 1] === "with" || !metOnly.includes(all[i]))) {
        all.splice(i + 1, all[i + 1] === "with" ? 1 : 0, "with=");
        if (all[i] === "talk" && (!i || (i === 1 && all[0] === "to"))) all[i] = "talk=";
      }
      // "He taught my son English" is "he taught English to my son".
      else if (["teach", "teaches", "taught", "teaching"].includes(all[i]) && split.whose.includes(all[i + 1]) && grammar.english.aged.people.includes(all[i + 2]) && i + 4 === all.length && Object.hasOwn(tongues, all[i + 3])) all.splice(i + 1, 3, all[i + 3], "to", all[i + 1], all[i + 2]);
      // "He taught my son" is "he taught to my son", ئوغلۇمغا.
      else if (["teach", "teaches", "taught", "teaching", "tell", "tells", "told"].includes(all[i]) && split.whose.includes(all[i + 1]) && grammar.english.aged.people.includes(all[i + 2]) && ([undefined, "to"].includes(all[i + 3]) || (all[i + 3] === "not" && all[i + 4] === "to"))) all.splice(i + 1, 0, "to");
      // "Class starts at eight" is about a lesson.
      else if (all[i] === "class" && lessons.includes(all[i + 1])) all[i] = "lesson";
      // "Eight hours a day" is so many every day.
      else if (/^(hour|minute|day|week|month)s?$/.test(all[i]) && all[i + 1] === "a" && ["day", "week", "month", "year"].includes(all[i + 2])) all[i + 1] = "every";
      // "He just left" was only now: ئەمدىلا.
      else if (all[i] === "just" && i && (["have", "has", "had", "ve", "s"].includes(all[i - 1]) || Object.hasOwn(persons, all[i - 1])) && (isPastForm(all[i + 1]) || all[i + 1] === "come")) all[i] = "just=";
    }
    // "I waited for an hour" is about one of them.
    for (let i = 0; i + 2 < all.length; i++) if (all[i] === "for" && ["a", "an"].includes(all[i + 1]) && wish.lasting.includes(all[i + 2])) all[i + 1] = "one";
    const isSubject = (word) => word === "the" || Object.hasOwn(persons, word ?? "") || beforeThing.includes(word) || split.whose.includes(word);
    // "About ten people" is roughly so many.
    const { roughly } = grammar.english;
    for (let i = 0; i + 1 < all.length; i++) if (roughly.words.includes(all[i]) && count(all[i + 1]) > 1 && (i === 0 || roughly.always.includes(all[i]) || roughly.after.includes(all[i - 1]))) {
      if (all[i - 1] === "at") all.splice(i - 1, 2, roughly.said, "at");
      else all[i] = roughly.said;
    }
    // "Even though" and "though" are "although".
    for (let i = 0; i + 2 < all.length; i++) {
      if (all[i] === "even" && all[i + 1] === "though") all.splice(i, 2, "although");
      else if (all[i] === "though" && isSubject(all[i + 1])) all[i] = "although";
    }
    // "I got a letter" is about taking it.
    for (let i = 1; i + 2 < all.length; i++) if ((all[i] === "got" ? Object.hasOwn(persons, all[i - 1]) : all[i] === "get" && (all[i - 1] === "t" || helpers.includes(all[i - 1]) || (helpers.includes(all[i - 2]) && Object.hasOwn(persons, all[i - 1])))) && (["a", "an", "the"].includes(all[i + 1]) || split.whose.includes(all[i + 1]) || count(all[i + 1])) && !notGot.includes(all[i + 2])) all.splice(i++, 1, ...(all[i - 1] === "got" ? ["did"] : []), "get=");
    // "I speak Uyghur" is about the language: ئۇيغۇرچە.
    for (let i = 1; i < all.length; i++) {
      const by = all[i - 1] === "little" && all[i - 2] === "a" ? i - 3 : Object.hasOwn(objects.pronouns, all[i - 1]) ? i - 2 : i - 1, isLast = i + 1 === all.length || skip.includes(all[i + 1]);
      if (Object.hasOwn(tongues, all[i]) && tongueVerbs.includes(all[by]) && (isLast || !["noun", "name"].includes(searchPhrase(all[i + 1], all[i + 1])[0]?.pos))) {
        all[i] += "=";
        if (by === i - 3) all.splice(i - 2, 2, "a_little=");
      }
    }
    // "I am going to sleep" is ئۇخلايمەن, not "I am falling asleep".
    const going = all.indexOf("going"), next = all[going + 2];
    // "I am not going to eat" is "I will not eat", but "I am not going to school" is about the way there.
    if (going > 1 && next && all[going + 1] === "to" && goings.not.includes(all.slice(going - 2, going).join(" "))) {
      if (goings.to.includes(next)) all.splice(going - 2, 3, "will", "not", "go");
      else if (["be", "have"].includes(next) || (!skip.includes(next) && !isKnown(`go to ${next}`) && searchPhrase(`to ${next}`, next)[0]?.pos === "verb")) all.splice(going - 2, 4, "will", "not");
    } else if (going > 0 && all[going + 1] === "to" && goings.to.includes(all[going + 2]) && all.slice(0, going).some((word) => goings.is.includes(word))) all[going + 2] += "=";
    // "I was going to eat" is about meaning to, but "I was going to school" about the way there.
    const isMeant = next && all[going + 1] === "to" && (["be", "have", "sleep"].includes(next) || (!skip.includes(next) && !isKnown(`go to ${next}`) && searchPhrase(`to ${next}`, next)[0]?.pos === "verb"));
    if (isMeant && going > 2 && goings.wasNot.includes(all.slice(going - 2, going).join(" "))) all.splice(going - 2, 3, "did", "not", "intend");
    else if (isMeant && going > 1 && goings.was.includes(all[going - 1])) ["be", "have"].includes(next) ? all.splice(going - 1, 2, "intended") : (all[going] = "about");
    else if (isMeant && going === 2 && goings.was.includes(all[0]) && Object.hasOwn(persons, all[1])) all.splice(0, 3, "did", all[1], "intend");
    for (let i = 0; i < all.length; i++) {
      // "He got me a book" is ئېلىپ بەردى, got it for me.
      if (typeof gets[all[i]] === "string" && all[i] !== "about" && all[i + 1] !== "it" && Object.hasOwn(objects.pronouns, all[i + 1] ?? "") && ["a", "an", "some"].includes(all[i + 2]) && all[i + 3]) all.splice(i, 1, ...(gets[all[i]] ? [gets[all[i]]] : []), "get==");
      // "Somewhere else" is one place, باشقا يەر.
      if (i > 0 && all[i] === "somewhere" && all[i + 1] === "else") all.splice(i, 2, "elsewhere=");
      // "A light bag" and "it is very light" are about weight, and "two open doors" about how they are.
      const { howItIs } = grammar.english;
      if (howItIs.words.includes(all[i])) {
        const before = all[i - 1] === "t" ? all[i - 2] : all[i - 1], after = all[i + 1], isLast = after === undefined || howItIs.then.includes(after);
        const isBefore = !isLast && (i ? beforeThing.includes(before) || count(before) > 1 : isThing || all[i] === "light") && !isKnown(`${all[i]} ${after}`) && nounAt(all, i + 1, true);
        if (isBefore || (isLast && howItIs.after.includes(before) && !all.includes("there") && (before !== "not" || being.includes(all[i - 2])))) all[i] += "=";
      }
      // "This well is deep" is about water, "he works well" is not.
      const isWell = (at) => (at ? howItIs.well.includes(all[at - 1]) : isThing);
      if (all[i] === "well" && (i + 1 === all.length || all[i + 1] === "s" || skip.includes(all[i + 1]) || being.includes(all[i + 1])) && (isWell(i) || (i && isWell(i - 1) && searchPhrase(all[i - 1], all[i - 1])[0]?.pos === "adjective"))) all[i] = "well==";
      // Eyes that are closed are يۇمۇق, a door is يېپىق.
      if (["closed", "shut"].includes(all[i]) && all.slice(0, i).some((word) => grammar.english.right.eyes.includes(word))) all[i] += "=";
      // "They won" is no "won't", and "she grew flowers" is about growing them.
      const { acting } = grammar.english, thing = i + (Object.hasOwn(objects.pronouns, all[i + 1] ?? "") ? 2 : 1), named2 = thing + (["the", "some", "a", "these", "those", "this", "that"].includes(all[thing]) || split.whose.includes(all[thing]) ? 1 : 0);
      if (Array.isArray(acting[all[i]]) && all[i] !== "passing" && (all[i] === "won" ? all[i + 1] !== "t" : all[i].startsWith("pass") ? acting.passing.includes(all[named2]) : named2 < all.length && !skip.includes(all[named2]) && nounAt(all, named2, true))) all.splice(i, 1, ...acting[all[i]]);
      // "Two glasses of water" are not for the eyes.
      if (i > 0 && ["glass", "glasses"].includes(all[i]) && all[i + 1] === "of" && count(all[i - 1])) all.splice(i++, 0, "drinking");
      // "My phone is broken" is بۇزۇلدى, though a window is چېقىلدى.
      if (i > 0 && all[i + 1] === "broken" && i + 2 === all.length && typeof breaks[all[i]] === "string" && machines.includes(all[i - 1])) all.splice(i, 2, breaks[all[i]], "broken", "down");
      // "A man named Ali" has that name, ئىسىملىك.
      if (i > 0 && named.words.includes(all[i]) && (i > 1 ? ["a", "an"].includes(all[i - 2]) : named.things.includes(all[0])) && all[i + 1] && !skip.includes(all[i + 1]) && (all[i] === "named" || searchPhrase(all[i + 1], all[i + 1])[0]?.pos === "name" || /^[A-Z]/.test(searchPhrase(all[i + 1], all[i + 1])[0]?.meanings[0] ?? ""))) all.splice(i, 1, "having", "the", "name");
    }
    // "What is the name of this village" asks for a name, not "what is your name".
    if (all[0] === "what" && ["is", "s", "was"].includes(all[1]) && all[2] === "the" && all[3] === "name" && all[4] === "of" && all[5]) all.push(...all.splice(0, 2).slice(0, 1));
    // "Let's go to school" is بارايلى, though "let's go" alone is قېنى ماڭايلى.
    for (let i = 2; i + 1 < all.length; i++) if (all[i] === "go" && ["to", "there"].includes(all[i + 1]) && all[i - 2] === "let" && ["s", "us"].includes(all[i - 1]) && (all[i + 1] === "there" || all.length > i + 2)) all[i] = "go=";
    // "He asked me to come" is ئۆتۈندى, but "he asked me" and "he asked the way" سورىدى.
    for (let i = 0; i + 3 < all.length; i++) {
      const next = Object.hasOwn(objects.pronouns, all[i + 1]) ? i + 2 : i + 3, to = all[next] === "not" ? next + 1 : next;
      if (typeof asks[all[i]] !== "string" || all[i] === "about" || all[to] !== "to" || !all[to + 1] || (next === i + 3 && skip.includes(all[i + 2])) || searchPhrase(`to ${all[to + 1]}`, all[to + 1])[0]?.pos !== "verb") continue;
      all.splice(i, 1, ...(asks[all[i]] ? [asks[all[i]]] : []), "ask=");
      break;
    }
    // "It takes two hours" is كېتىدۇ, and "he moved here" كۆچتى.
    for (let i = 1; i < all.length; i++) {
      const isIt = all.slice(0, i).includes("it"), isTaking = Object.hasOwn(takes, all[i]) && (isIt || !(Object.hasOwn(persons, all[i - 1]) || skip.includes(all[i - 1]) || all.includes("off"))), by = Object.hasOwn(objects.pronouns, all[i + 1]) ? i + 2 : i + 1;
      const isLong = isTaking && ((all[0] === "how" && all[1] === "long") || (isIt && all[by] === "time") || [2, 3].some((size) => spans.includes(all[by + size - 1]) && (["a", "an"].includes(all[by]) || count(all.slice(by, by + size - 1).join(" ")))));
      if (!isLong && !(Object.hasOwn(moves, all[i]) && movesTo.includes(all[i + 1]))) continue;
      if (isLong && ["a", "an"].includes(all[by])) all[by] = "one";
      const helper = (isLong ? takes : moves)[all[i]];
      all.splice(i, isLong ? by - i : 1, ...(helper ? [helper] : []), isLong ? "take=" : "move=");
      break;
    }
    // "He made me laugh" is كۈلدۈردى, a verb of its own.
    for (let i = 0; i + 2 < all.length; i++) {
      if (!Object.hasOwn(makes, all[i])) continue;
      const isWhom = Object.hasOwn(objects.pronouns, all[i + 1]), next = all[i + 1] === "the" || split.whose.includes(all[i + 1]) ? i + 2 : i + 1;
      const end = isWhom ? i + 2 : skip.includes(all[next]) ? all.length : next + (nounAt(all, next, true)?.size ?? all.length), verb = all[end];
      if (end >= all.length || skip.includes(verb)) continue;
      const found = searchPhrase(`to ${verb}`, verb)[0];
      if (found?.pos !== "verb" || (objects.verbs.includes(found.stem) && !(isWhom && end + 1 === all.length && ["eat", "drink", "read", "write", "wait"].includes(verb))) || found.stem.includes(" ") || (end + 1 < all.length && !skip.includes(all[end + 1])) || searchPhrase(verb, verb)[0]?.pos === "adjective") continue;
      all.splice(i, end - i + 1, ...(makes[all[i]] ? [makes[all[i]]] : []), `make_${verb}`, ...all.slice(i + 1, end));
      break;
    }
    // "As soon as he came" and "every time he comes" begin as "when he came" does.
    for (const opening of joinsClause) {
      const size = opening.split("_").length, at = all.findIndex((_, i) => all.slice(i, i + size).join("_") === opening), next = at + size;
      if (at < 0 || next + 1 >= all.length || !isSubject(all[next])) continue;
      all.splice(at, size, opening);
      if (opening === "so_that" && ["can", "could", "may", "might", "will", "would"].includes(all[at + 2])) all.splice(at + 2, 1);
    }
    // "I have never been there" is about going.
    const been = all.indexOf("been");
    const hasGone = all[been + 1] === "there" && !["for", "since"].includes(all[been + 2]) && all.slice(0, Math.max(been, 0)).some((word) => ["have", "has", "had", "ve", "s"].includes(word));
    if (been > 0 && (hasGone || (["there", "here"].includes(all[been + 1]) && Object.hasOwn(persons, all[0]) && all.includes("never")))) all.splice(been + 1, 0, "to");
    // "Have you ever seen it" asks as "have you seen it" does: only "never" is ھەرگىز.
    const ever = all.indexOf("ever"), isAsking = ["do", "does", "did", "have", "has", "had"].includes(all[0]);
    if (ever > 1 && ever + 1 < all.length && isAsking && all[ever - 1] !== "hardly") all.splice(ever, 1);
    // "Does it matter" is "is it important", and "it costs a lot" is "it is expensive".
    const asksOf = { does: "is", did: "was" }, says = { matters: "is", mattered: "was", costs: "is", cost: "was" }, price = all.findIndex((word, i) => i && (word === "cost" || word === "costs"));
    const isDear = price > 0 && ["much", "a lot", "a lot of money"].includes(all.slice(price + 1).join(" "));
    if (all.length === 3 && Object.hasOwn(asksOf, all[0]) && ["it", "this", "that"].includes(all[1]) && all[2] === "matter") all.splice(0, 3, asksOf[all[0]], all[1], "important");
    else if (all.length === 2 && ["it", "this", "that"].includes(all[0]) && ["matters", "mattered"].includes(all[1])) all.splice(1, 1, says[all[1]], "important");
    else if (isDear && price > 1 && Object.hasOwn(asksOf, all[0])) all.splice(0, all.length, asksOf[all[0]], ...all.slice(1, price), "expensive");
    else if (isDear && all.at(-1) !== "much" && !helpers.includes(all[0]) && !helpers.includes(all[price - 1]) && !["not", "t", "to"].includes(all[price - 1])) all.splice(price, all.length, says[all[price]], "expensive");
    // "The bus is full" is لىق تولغان, though a person or the moon is not.
    if (all.length > 2 && all.at(-1) === "full" && (being.includes(all.at(-2)) || (being.includes(all[0]) && all.length > 3)) && !all.some((word) => notFull.includes(word) || (word !== "it" && Object.hasOwn(persons, word)))) all[all.length - 1] = "packed";
    // "Good at chess" is شاھماتقا ماھىر, skilful to it.
    const good = all.findIndex((word, i) => word === "good" && all[i + 1] === "at" && i + 2 < all.length);
    if (good >= 0 && !skip.includes(all[good + 2]) && !notSkilled.includes(all[good + 2]) && !isKnown(`good at ${all[good + 2]}`)) all.splice(good, 2, "skillful", "to");
    // "How much does this book cost" is "how much is this book", and "it costs ten dollars" is about its price.
    if (cost.includes(all.at(-1)) && all[0] === "how" && all[1] === "much" && ["do", "does", "did", "will"].includes(all[2])) all.splice(2, 1, "is") && all.pop();
    // "How old is your house" asks how many years it has been for it: ئۆيىڭىزگە نەچچە يىل بولدى.
    if (all[0] === "how" && all[1] === "old" && ["is", "are"].includes(all[2]) && all.length > 4 && oldThings.includes(all.at(-1)) && isObjectOnly(all, 3)) all.splice(0, all.length, "to", ...all.slice(3), "how", "many", "years", "has", "it", "been");
    // "How much is this book" asks of the book: بۇ كىتاب قانچە پۇل.
    if (all[0] === "how" && all[1] === "much" && ["is", "are"].includes(all[2]) && all.length > 4 && isObjectOnly(all, 3)) all.splice(0, all.length, ...all.slice(3), "how", "much", "is", "it");
    // "He no longer works" is "he does not work anymore".
    const longer = all.findIndex((word, i) => i && word === "no" && all[i + 1] === "longer" && i + 2 < all.length);
    if (longer > 0) {
      const isBeing = being.includes(all[longer - 1]) || helpers.includes(all[longer - 1]), verb = all[longer + 2];
      const plain = isBeing ? undefined : formsOf(verb).slice(1).find((form) => searchPhrase(`to ${form}`, form)[0]?.pos === "verb");
      if (isBeing) all.splice(longer, 2, "not");
      else all.splice(longer, 3, plain ? (verb.endsWith("s") ? "doesn" : "didn") : "don", "t", plain ?? verb);
      all.push("anymore");
    }
    const costs = all.findIndex((word, i) => i && cost.includes(word));
    // "It cost me ten dollars" is about its price too.
    if (costs > 0 && costs + 1 < all.length && (!costNot.includes(all[costs + 1]) || (all[costs + 1] !== "of" && count(all[costs + 2] ?? ""))) && (all[costs - 1] === "it" || (!skip.includes(all[costs - 1]) && ["noun", "name"].includes(searchPhrase(`a ${all[costs - 1]}`, all[costs - 1])[0]?.pos)))) {
      if (all[costs - 1] === "it") all.splice(costs - 1, 2, "its", "price");
      else all.splice(costs, 1, "s", "price");
    }
    for (let i = 0; i < all.length; i++) {
      if (all[i] === "unable" && all[i + 1] === "to" && being.includes(all[i - 1])) all.splice(i++, 1, "not", "able");
      const base = [all[i], ...formsOf(all[i]).slice(1)].find((form) => Object.hasOwn(verbs, form));
      if (!base) continue;
      const verb = verbs[base], before = all[i - 1];
      if (all[i] === base && (i === 0 || (before === "to" && i === 1) || (i === 2 && all[0] === "don" && before === "t"))) {
        // "Don't disobey" is "obey".
        if (i === 2) all.splice(0, 3, verb);
      }
      // "He didn't disagree" is "he did agree".
      else if (all[i] === base && before === "not") all.splice(--i, 2, verb);
      else if (all[i] === base && before === "t" && ["don", "doesn", "didn"].includes(all[i - 2])) all.splice(i -= 2, 3, all[i].slice(0, -1), verb);
      else if (all[i] === base && before === "to") all.splice(i - 1, 2, "not", "to", verb);
      else if (all[i] === base && (helpers.includes(before) || (helpers.includes(all[0]) && i === 2 && Object.hasOwn(persons, before)))) all.splice(i++, 1, "not", verb);
      else if (all[i].endsWith("ing") || before === "t") continue;
      else {
        all.splice(i, 1, ...(all[i] !== base && !all[i].endsWith("s") ? ["didn", "t"] : all[i].endsWith("s") ? ["doesn", "t"] : ["don", "t"]), verb);
        i += 2;
      }
    }
    return all;
  }

  /** "Right" with a mark where it is about what is said or done, and "erred" for a person who was wrong. */
  function rightOf(words) {
    const { right: { words: ones, modes, after, between: adverbs }, aged: { between }, skip, being, told: { persons } } = grammar.english, all = [...words];
    for (let i = 1; i < all.length; i++) {
      if (!ones.includes(all[i]) || (i + 1 < all.length && (!skip.includes(all[i + 1]) || after.includes(all[i + 1])))) continue;
      let start = i;
      while (start && (between.includes(all[start - 1]) || modes.includes(all[start - 1]) || adverbs.includes(all[start - 1])) && all[start - 1] !== "the") start--;
      const isAsked = start === i && being.includes(all[0]), has = all.slice(start, i);
      if (!isAsked && !has.some((word) => being.includes(word) || word === "be")) continue;
      const who = all[start - 1], isPerson = who !== undefined && Object.hasOwn(persons, who) && !["it", "they", "="].includes(who);
      if (isPerson && all[i] === "wrong" && !isAsked && has.length === 1 && has[0] !== "been") all.splice(start, 2, "erred");
      else if (isPerson && all[i] === "wrong" && has.length === 2 && modes.includes(has[0]) && has[1] === "be") all.splice(i - 1, 2, "err");
      else all[i] += isPerson && all[i] !== "wrong" ? "==" : "=";
    }
    return all;
  }

  /** "Old" with a mark where it is about a person: "old=" in "he is old" and "old==" in "as old as me". */
  function agedOf(words) {
    const { aged: { people, former, between }, skip, objects, being, told: { persons } } = grammar.english;
    const isPerson = (word) => people.includes(word) || (Object.hasOwn(persons, word) && !["it", "they", "="].includes(word));
    return words.map((word, i) => {
      if (word !== "old" && word !== "oldest") return word;
      const next = words[i + 1], mark = word === "old" ? "=" : "";
      if (word === "old" && words[i - 1] === "as" && next === "as")
        return words.slice(i + 2, i + 4).some((one) => isPerson(one) || (one !== "it" && one !== "them" && Object.hasOwn(objects.pronouns, one))) ? "old==" : word;
      const isNamed = people.includes(next) && !isExact(`${word} ${next}`) && !(mark && former.includes(next));
      let subject = i - 1;
      while (subject >= 0 && between.includes(words[subject])) subject--;
      const isSaid = subject >= 0 && (subject < i - 1 || being.includes(words[0])) && isPerson(words[subject]) && (!next || (skip.includes(next) && next !== "as"));
      return isNamed || isSaid ? (mark ? "old=" : "oldest=") : word;
    });
  }

  /** "Twice as" before "big" and "three times" before "bigger": ئىككى ھەسسە. "Three times more" is ئۈچ ھەسسە كۆپ. */
  function manyTimes(all, at) {
    const { fold } = grammar.english, size = all[at] === "twice" ? 1 : [5, 4, 3, 2].find((size) => all[at + size - 1] === "times" && count(all.slice(at, at + size - 1).join(" ")) > 1);
    if (!size) return undefined;
    const isAs = all[at + size] === "as", next = at + size + (isAs ? 1 : 0), isMore = isAs ? fold.much.includes(all[next]) && all[next] !== "more" : all[next] === "more" && (next + 1 >= all.length || searchPhrase(all[next + 1], all[next + 1])[0]?.pos !== "adjective");
    if (!isMore && !(isAs ? next < all.length && searchPhrase(all[next], all[next])[0]?.pos === "adjective" : next < all.length && compared(all, next))) return undefined;
    const number = size === 1 ? 2 : count(all.slice(at, at + size - 1).join(" ")), end = next + (isMore ? 1 : 0);
    return { size: end - at, isAs, entry: { ...inWords([spell(number), fold.word, isMore && fold.more].filter(Boolean).join(" "), asSaid(all.slice(at, end))), pos: "adverb" } };
  }

  /** An entry with the meaning that was asked for first: ئوچۇق is "clear" and "open", but in "the door is open" it is open. */
  function askedFirst(entry, phrase) {
    if (entry.meanings.length < 2) return entry;
    const said = entry.meanings.map((meaning) => meaning.replace(/\([^)]*\)/g, "").split(/[,;]/).map((part) => part.trim().replace(/^to /, "")));
    for (const form of formsOf(phrase)) {
      const at = said.findIndex((parts) => parts.includes(form));
      if (at >= 0) return at === 0 ? entry : { ...entry, meanings: [entry.meanings[at], ...entry.meanings.filter((_, i) => i !== at)] };
    }
    return entry;
  }

  function partsKnown(words, began) {
    // "The bill please" is "please give me the bill" by now.
    if (words[0] === "please") began = undefined;
    const followsThe = began === "to" ? undefined : began;
    const { skip, helpers, commands, notBefore, modes, subjects, being, wishes, beforeAdjective, beforeDoing, beforeThing, afterAction, degrees, first, definite, spans, notWhole } = grammar.english, answers = [], ands = [];
    // "She looks very tired" is how she seems, not what she looks at. And "too" is "also" but for "too salty".
    const all = words.map((word, i) => {
      if (Object.hasOwn(beforeDoing, word) && words[i + 1]?.endsWith("ing") && !isKnown(`${word} ${words[i + 1]}`)) return beforeDoing[word];
      if (!Object.hasOwn(beforeAdjective, word) || i + 1 === words.length || isKnown(`${word} ${words[i + 1]}`)) return word;
      const next = degrees.includes(words[i + 1]) && words[i + 2] || words[i + 1];
      return grammar.english.alsoHow.includes(next) || searchPhrase(next, next)[0]?.pos === "adjective" ? beforeAdjective[word] : word;
    });
    const articles = ["a", "an", "the"];
    let wasDone = false; // whether a passive came before, so that "by" says who did it
    const { objects } = grammar.english;
    // "Close the window" and "please sit" are orders, but "wash clothes" may only name what is done.
    let wasOrder = false;
    const pointsAt = (at) => at < all.length && (objects.pointers.includes(all[at]) || Object.hasOwn(grammar.english.owners, all[at]) || Object.hasOwn(objects.pronouns, all[at]));
    /** Whether a person comes next, and no clause about one: "him", "my father" and "the man who came", but not "the man came". */
    const isSomeoneAt = (at) => {
      const { whom, owners, pointers, aged: { people } } = grammar.english, isLast = (at) => at >= all.length || whom.after.includes(all[at]);
      if (at >= all.length) return false;
      if (Object.hasOwn(objects.pronouns, all[at])) return all[at] !== "it" && isLast(at + 1);
      // "We know each other"
      if (all[at] === "each" && all[at + 1] === "other") return true;
      const first = at + (articles.includes(all[at]) || pointers.includes(all[at]) || Object.hasOwn(owners, all[at]) ? 1 : 0);
      // "My brother's friend"
      const from = first + (all[first + 1] === "s" ? 2 : 0);
      return from < all.length && isLast(from + 1) && (people.includes(all[from]) || (!skip.includes(all[from]) && searchPhrase(all[from], all[from])[0]?.pos === "name"));
    };
    /** Whether the verb here has a "who" before it as its object: "who did you see" and "I know who to ask". */
    const hasWho = (at) => (at + 1 === all.length || grammar.english.times.includes(all[at + 1])) && ((["who", "whom"].includes(all[0]) && grammar.english.whom.asks.includes(all[1])) || (["who", "whom"].includes(all[at - 2]) && all[at - 1] === "to"));
    /** "He opened the door" is ئاچتى, but "the door opened" ئېچىلدى: the verb of the two that fits. */
    const turned = (entry, at) => {
      const { turns: { pairs, noObject, being: still }, objects, times, beforeThing, told: { between, adverbs, sameInPast } } = grammar.english, next = all[at + 1];
      const [done, itself] = Object.entries(pairs).find((pair) => pair.includes(entry.stem)) ?? [];
      if (!done || next === "to") return entry;
      const isObject = next && !noObject.includes(next) && !times.includes(next) && !next.endsWith("ing")
        && (beforeThing.includes(next) || Object.hasOwn(objects.pronouns, next) || objects.pointers.includes(next) || (!skip.includes(next) && Boolean(nounAt(all, at + 1, true))));
      let start = at - 1;
      while (start >= 0 && (between.includes(all[start]) || adverbs.includes(all[start]))) start--;
      const isPast = isPastForm(all[at]) || sameInPast.includes(all[at]);
      // "The door is open" and "is the door open" are about ئوچۇق.
      const isStill = !isPast && !all[at].endsWith("ing") && (all.slice(start + 1, at).some((word) => still.includes(word)) || (at > 0 && still.includes(all[0]) && (nounEnd === at || (at === 2 && isPerson(1)))));
      if (isStill) return searchPhrase(all[at], all[at]).find((other) => other.pos === "adjective") ?? entry;
      // "The door was opened", and "the door that he opened".
      const isPassive = being.includes(all[at - 1]) && isPast, isOfIt = relative && at > relative.at + 1;
      const isItself = !isObject && !isPassive && !isOfIt && start >= 0 && (nounEnd === start + 1 || ["it", "="].includes(all[start]) || relative || grammar.english.turns.oneself.includes(itself));
      const stem = isObject || isPassive || isOfIt ? done : isItself ? itself : entry.stem;
      return stem === entry.stem ? entry : searchPhrase(`to ${all[at]}`, all[at]).find((other) => other.stem === stem) ?? { ...lookup(conjugate(stem, ["infinitive"])[0]).find((other) => other.stem === stem) };
    };
    const isOrdered = (at, size) => {
      const next = at + size, { withEnding, relations, none } = grammar.english;
      if (began === "to" || followsThe || isPastForm(all[at]) || /([aeiouy].*ing|[^s]s|ation)$/.test(all[at])) return false;
      if (wasOrder && ["and", "or"].includes(all[at - 1])) return true;
      if (!all.slice(0, at).every((word) => word === "please")) return false;
      // "Sit down and eat", though "to sit and eat" is no command.
      if (all[next] === "and" && all[next + 1] && !skip.includes(all[next + 1]) && searchPhrase(`to ${all[next + 1]}`, all[next + 1])[0]?.pos === "verb") return true;
      // "Stop here" and "come tomorrow".
      return at > 0 || all.at(-1) === "please" || (all[at] !== "out" && grammar.english.orderedAt.includes(all[next])) || pointsAt(next) || none.words.includes(all[next]) || (size > 1 && pointsAt(next - 1)) || ((Object.hasOwn(withEnding, all[next] ?? "") || Object.hasOwn(relations, all[next] ?? "")) && pointsAt(next + 1));
    };
    let ruler; // the verb before, and where it ended: "want" in "want to go", with "him" in "want him to go"
    /** "I want my son to come" is about his coming: ئوغلۇمنىڭ كېلىشىنى. */
    const ownerOf = (entry, from, end) => {
      if (!ruler || (ruler.end !== from && !(ruler.end === from - 1 && all[from - 1] === "the")) || all[all[end] === "not" ? end + 1 : end] !== "to" || !entry || !["wishes", "others"].some((kind) => grammar.english.ruled[kind].includes(ruler.stem))) return undefined;
      const lemma = grammar.english.ruled.others.includes(ruler.stem) ? entry.lemma : withEnding(entry, "genitive");
      return lemma && { stem: ruler.stem, end, who: "him", owner: { ...inWords(lemma, entry.meanings[0]), meanings: entry.meanings, pos: entry.pos, stem: entry.stem } };
    };
    let teller; // the last verb and where it ended: "know" in "I know that he came"
    let isOwned = false; // whether a "whose" came before
    let joined; // the ending of the object before an "and": "sell the house and the car" sells both
    let clauseEnd = 0; // where the last of those ended
    let relative; // the clause that began last, as in "the man who": where, and the place of its noun among the answers
    let helpFrom = 0, helpTo = 0; // where the last helper stands
    let takes, gives = false, isPointed = false, takesAny = false; // the ending that the verb before this gives its object, whether it can give, and whether a "the" came after it
    /** "I saw the man" is about him; in "I know the man came", he came. */
    // "I bought a car this year" says when.
    const isThisYear = (at) => all[at] === "this" && grammar.english.spans.includes(all[at + 1]);
    const endsHere = (at) => at >= all.length || isThisYear(at) || !(being.includes(all[at]) || (all[at] !== "to" && !(all[at] === "not" && all[at + 1] === "to") && grammar.english.told.between.includes(all[at])) || Object.hasOwn(grammar.english.irregular, all[at]) || /(ed|s)$/.test(all[at]));
    /** "Show me the book" and "I gave my brother a book" name first who gets it. */
    // Something more is given in "give the man that book", but not in "the car that my father bought".
    /** "Everything" that a clause describes, in "tell me everything he said". */
    const isAnything = (at) => /^(every|some|any)thing=$/.test(all[at] ?? "");
    const opensClause = (at) => all[at] === "that" && at + 1 < all.length && (isAnything(at - 1) || !all.slice(0, at).some((word) => word.startsWith("show") || grammar.english.relative.notAfter.includes(word))) && (Object.hasOwn(grammar.english.told.persons, all[at + 1]) || Object.hasOwn(grammar.english.owners, all[at + 1]));
    const isGiven = (at) => at < all.length && !opensClause(at) && !isThisYear(at) && (articles.includes(all[at]) || ["some", "everything", "everything=", "something="].includes(all[at]) || objects.pointers.includes(all[at]) || Object.hasOwn(grammar.english.owners, all[at]));
    const asObject = (entry, end) => { const lemma = withEnding(entry, isGiven(end) && takes !== "ablative" ? "dative" : takes); return lemma ? { ...inWords(lemma, entry.meanings[0]), meanings: entry.meanings, pos: entry.pos, stem: entry.stem } : entry; };
    let isDefinite = followsThe === "the"; // whether a "the" came before, perhaps with an adjective between
    let clausePlace = -1; // where the answer for a "when" or "after" stands
    const { persons, asking, clauses, askingDone } = grammar.english.told, isPerson = (at) => at >= 0 && Object.hasOwn(persons, all[at]);
    let nounEnd = -1, nounFrom = 0; // where a noun that may be a subject ended and began
    let mode, place; // what a "not", "can" or "must" before this does to the next verb, and where it stood
    /** "Going to sleep" is about to do so, but "going to school" and "going to the city" go there. */
    const isGoingToDo = (at) => at < all.length && (all[at] === "have" || (all[at] === "get" && isKnown(`get ${all[at + 1]}`)) || (!skip.includes(all[at]) && !isKnown(`go to ${all[at]}`) && searchPhrase(`to ${all[at]}`, all[at])[0]?.pos === "verb"));
    /** Whether a verb in -ed comes right after its subject, as in "I cooked". */
    const hasCooked = (at) => all[at].endsWith("ed") && (isPerson(at - 1) || (relative && nounEnd === at)) && !Object.hasOwn(grammar.english.irregular, all[at]);
    /** Whether "have a headache" or "have breakfast" is one verb. */
    const hasDone = (at) => [4, 3, 2].some((size) => at + size <= all.length && isKnown(all.slice(at, at + size).join(" ")) && searchPhrase(`to ${all.slice(at, at + size).join(" ")}`, all.slice(at, at + size).join(" "))[0]?.pos === "verb");
    /** "Been there" is about going, which "have been" is not. */
    /** Whether a word that is also a verb is a thing here: "every watch", "this saw", "a big fly" and "I like watches". */
    const isThingHere = (at, takes) => {
      const { always, atEnd, unlessPast } = grammar.english.thingAfter, before = all[at - 1], last = answers.at(-1);
      const isEnd = at + 1 === all.length || being.includes(all[at + 1]) || (skip.includes(all[at + 1]) && !Object.hasOwn(objects.pronouns, all[at + 1]));
      if (all[at].endsWith("ing")) return false;
      return always.includes(before) || (isEnd && !mode && (atEnd.includes(before) || (unlessPast.includes(before) && nounEnd !== at - 1 && !isPastForm(all[at])) || (last?.pos === "adjective" && !being.includes(all[at - 2])))) || (takes === "accusative" && last?.pos === "verb" && all[at].endsWith("s") && !all[at].endsWith("ss"));
    };
    const isDoneAt = (at) => at < all.length && (isPastForm(all[at]) || grammar.english.told.sameInPast.includes(all[at]) || ["come", "become", "run"].includes(all[at])) && !(all[at] === "been" && ["there", "here"].includes(all[at + 1]));
    const helperAt = (start) => [4, 3, 2, 1].filter((words) => start + words <= all.length)
      .map((words) => all.slice(start, start + words).join(" ")).find((words) => Object.hasOwn(helpers, words) && (!words.endsWith("going to") || isGoingToDo(start + words.split(" ").length)) && (/^(will|ll|won|would|would_it|wouldn|d|must|may|might) /.test(words) || !(words.endsWith(" have") && hasDone(start + words.split(" ").length - 1)))
        // "He must have come", but "you must have a ticket".
        && (!/^(will|ll|won|would|would_it|wouldn|d|must|may|might)( not| t)? (have|ve)$/.test(words) || isDoneAt(start + words.split(" ").length))
        // "In May" and "the might" are things.
        && (!["may", "might"].includes(words) || (start + 1 < all.length && (isPerson(start - 1) || nounEnd === start))));
    /** Whether a helper that begins in this part goes on after it, as "need to" does after "I need". */
    const cutsHelper = (from, to) => all.slice(from, to).some((_, i) => from + i + (helperAt(from + i)?.split(" ").length ?? 0) > to);
    /** Whether a "does it" asks of a verb: "does it hurt". */
    const asksOfIt = (at) => at + 2 < all.length && all[at + 1] === "it" && ["do", "does", "did"].includes(all[at]) && !skip.includes(all[at + 2]) && searchPhrase(`to ${all[at + 2]}`, all[at + 2])[0]?.pos === "verb";
    /** Whether a "do" is a verb, as in "he did it" and "what do you do". */
    const isDone = (at) => {
      const { didIt: doing, reported } = grammar.english.told, before = all[at - 1], next = all[at + 1];
      if (!doing.words.includes(all[at])) return false;
      if (at === 0) return (next === "it" && !asksOfIt(at)) || (all.length === 2 && ["this", "that"].includes(next));
      if (before === "who" && at + 2 === all.length && ["it", "this", "that"].includes(next)) return true;
      if (!(isPerson(at - 1) || nounEnd === at || mode || doing.after.includes(before))) return false;
      // "What did you do yesterday" and "who did this".
      if (all[at] === "do" && all.slice(0, at).some((word) => reported.asks.includes(word)) && (mode || all.slice(0, at).some((word) => doing.words.includes(word) || (word !== "to" && doing.after.includes(word))))) return true;
      // "What kind of books does your father read" asks about reading.
      if (next !== undefined && next !== "it" && all.slice(0, at).some((word) => reported.asks.includes(word))) return false;
      if (next === undefined) return Boolean(mode) || all.some((word) => reported.asks.includes(word));
      return doing.before.includes(next) || Object.hasOwn(grammar.english.owners, next) || (!skip.includes(next) && !isPerson(at + 1) && ["noun", "pronoun"].includes(searchPhrase(`to ${next}`, next)[0]?.pos));
    };
    const standsAlone = () => {
      const { alone } = modes[mode];
      if (alone !== undefined) answers.splice(place, 0, alone ? searchPhrase(alone, alone)[0] : undefined);
    };
    for (let at = 0, size; at < all.length; at += size) {
      let found;
      const beyond = beyondAt(all, at);
      if (beyond) {
        ({ size } = beyond);
        answers.push(beyond.entry);
        continue;
      }
      // "Neither he nor I" names both.
      if (at && (isPerson(at) || Object.hasOwn(objects.pronouns, all[at])) && (["neither", "nor=", "either"].includes(all[at - 1]) || (all[at - 1] === "or" && all.includes("either"))) && (at + 1 === all.length || ["or", "nor="].includes(all[at + 1]) || (all[at - 1] === "nor=" && isPerson(at + 1)))) {
        size = 1;
        answers.push(searchPhrase(all[at], all[at])[0]);
        continue;
      }
      // "I told my father that he came" tells what "I told him that he came" does.
      if (teller && !isAnything(at - 1) && (all[at] === "that" || grammar.english.told.reported.asks.includes(all[at])) && nounEnd === at && nounFrom >= teller.end && grammar.english.told.reported.toSomeone.includes(teller.stem) && all.slice(teller.end, nounFrom).every((word) => beforeThing.includes(word))) teller = { ...teller, end: at };
      const { words: links, notAfter: tellers } = grammar.english.relative;
      if (["noun", "name", "pronoun"].includes(answers.at(-1)?.pos) && (isAnything(at - 1) || !all.slice(0, at).some((word) => tellers.includes(word)))) {
        const isLink = links.includes(all[at]) && at + 1 < all.length && !skip.includes(all[at - 1]);
        // "The book I bought", but not "the day he came".
        const isBare = !isLink && nounEnd === at && isPerson(at) && !spans.includes(all[at - 1]) && ((followsThe === "the" && nounFrom === 0) || all[nounFrom] === "the" || all[nounFrom - 1] === "the" || (answers.at(-2)?.pos === "adjective" && (nounFrom > 1 ? all[nounFrom - 2] === "the" : nounFrom === 1 && followsThe === "the")));
        if (isLink || isBare) relative = { at: isLink ? at : at - 1, place: answers.length - 1, from: nounFrom, isBare };
        if (isLink) {
          size = 1;
          continue;
        }
      }
      // "The man who has a car" is ماشىنىسى بار ئادەم.
      const owns = relative && !relative.isBare && at === relative.at + 1 && ["have", "has", "had"].includes(all[at]) ? hasThing(["they", "have", ...all.slice(at + 1)], 0) : undefined;
      if (owns) {
        size = owns.size - 1;
        const { lemma, stem } = owns.entry;
        answers.splice(relative.place, 0, { ...inWords(lemma, asSaid(all.slice(at - 1, at + size))), pos: "adjective", stem });
        [nounFrom, nounEnd, clauseEnd, relative, takes, gives] = [relative.from, at + size, at + size, undefined, undefined, false];
        continue;
      }
      const when = dated(all, at) ?? timed(all, at) ?? likened(all, at);
      if (when) {
        size = when.size;
        answers.push(...when.entries);
        [nounEnd, clausePlace, takes, gives] = [-1, -1, undefined, false];
        continue;
      }
      const { mine } = grammar.english;
      const folds = manyTimes(all, at);
      if (folds) {
        ({ size } = folds);
        answers.push(folds.entry);
        // "Twice as big as this" is twice bigger than it.
        const as = folds.isAs ? all.indexOf("as", at + size) : -1;
        if (as >= 0 && as <= at + size + 2) all[as] = "than";
        [takes, gives] = [undefined, false];
        continue;
      }
      // "It is mine" is مېنىڭكى and "a friend of mine" دوستۇم, but "the gold mine" is a thing.
      const isMine = Object.hasOwn(mine.words, all[at]) && (at ? !articles.includes(all[at - 1]) && (skip.includes(all[at - 1]) || answers.at(-1)?.pos === "verb") && (at + 1 === all.length || (all[at] !== "his" && skip.includes(all[at + 1]))) : being.includes(all[1]) && !followsThe);
      if (isMine) {
        size = 1;
        const owned = all[at - 1] === "of" && answers.at(-1)?.pos === "noun" ? answers.at(-1) : undefined, tags = nounAt(all, at - 2, true)?.isPlural ? ["plural"] : [];
        const lemma = owned && decline(owned.stem, [...tags, mine.owners[all[at]]])[0], word = mine.words[all[at]] + mine.ending;
        if (lemma) answers[answers.length - 1] = { ...inWords(lemma, `${all[at - 2]} of ${all[at]}`), pos: "noun", stem: owned.stem };
        else answers.push({ ...inWords(word + (mine.endings[takes] ?? (being.includes(all[0]) && at + 1 === all.length ? mine.asks : "")), all[at]), pos: "pronoun", stem: word });
        [nounFrom, nounEnd, takes, gives] = [at, at + 1, undefined, false];
        continue;
      }
      const has = mode ? undefined : (nounEnd === at ? afterNoun(anew(words, nounFrom, teller) ?? words, at) : undefined) ?? hasThing(words, at) ?? isThing(words, at);
      if (has) {
        const owner = answers.at(-1), isNeed = words.slice(at, at + has.size).some((word) => word.startsWith("need")), whose = has.hasIt && owner && withEnding(owner, isNeed ? "dative" : "genitive");
        // "My father needs a car" is ئاتامغا ماشىنا كېرەك.
        if (whose) answers[answers.length - 1] = { ...inWords(whose, isNeed ? asSaid(words.slice(nounFrom, at)) : `${asSaid(words.slice(nounFrom, at))}'s`.replace(/s's$/, "s'")), pos: owner.pos, stem: owner.stem };
        size = has.size;
        if ((has.drops || all[at - 1] === "even_if") && clausePlace >= 0) answers.splice(clausePlace, 1);
        answers.push(has.entry);
        [nounEnd, clausePlace] = [-1, -1];
        continue;
      }
      if (all[at] === "about" && all[at + 1] === "to" && at && being.includes(all[at - 1]) && at + 2 < all.length && !skip.includes(all[at + 2])) {
        size = 2;
        continue;
      }
      // "He works", "is cooking" and "can work" ask for a verb.
      const isDoing = all[at].endsWith("ing") && (mode === "be" ? !articles.includes(all[at - 1]) : being.includes(all[at - 1]) || Object.hasOwn(beforeDoing, all[at - 1] ?? "") || (Object.hasOwn(grammar.english.gerunds.after, all[at - 1] ?? "") && grammar.english.gerunds.words.includes(all[at - 2])) || (all[at - 1] === "s" && isPerson(at - 2)) || (Object.hasOwn(clauses, all[at - 1] ?? "") && !clauses[all[at - 1]].person));
      // "Does your father work" asks for a verb after the noun.
      const isAsked = nounEnd === at && (askingDone.includes(all[0]) || all.slice(0, askedWithin(all)).some((word) => Object.hasOwn(asking, word) && !being.includes(word)));
      const isBeing = all[at] === "being" && being.includes(all[at - 1]) && at + 1 < all.length;
      const denied = all[at - 2] === "not" ? at - 2 : at - 1; // where "to" or "not to" begins
      const isWished = all[at - 1] === "to" && (wishes.includes(all[at - 2]) || (Object.hasOwn(grammar.english.objects.pronouns, all[denied - 1] ?? "") && grammar.english.opposite.asksTo.includes(all[denied - 2])) || Boolean(ruler?.owner && ruler.end === denied));
      // "The woman left" and "she had already left" are no "left hand".
      const { timed: { gone, goneAfter, leaving, places, whole } } = grammar.english, isGone = all[at] === gone && (nounEnd === at || goneAfter.includes(all[at - 1]));
      // "It will work" is about working, not about work.
      let will = at - 1;
      while (will > 0 && grammar.english.told.adverbs.includes(all[will])) will--;
      const isToCome = ["will", "would", "ll"].includes(all[will]) && (isPerson(will - 1) || nounEnd === will || nounEnd === at);
      const isActed = isActedOn(all, at), onWhom = grammar.english.actedOn.whom.includes(all[at + 1]);
      // "Too hot to drink" and "ready to work" are about doing so.
      const { leads } = grammar.english, isLed = all[at - 1] === "to" && answers.at(-1)?.pos === "adjective" && ((words.includes("too") && answers.at(-2)?.lemma === leads.very) || words.includes("enough") || [...leads.plain, ...leads.dative, ...leads.moved].includes(answers.at(-1).stem));
      const asked = isLed || isActed || isDoing || isWished || isAsked || isGone || isToCome || (all[at - 1] === "not" && isPerson(at - 2) && Object.hasOwn(grammar.english.told.asking, all[at - 3]) && !being.includes(all[at - 3])) || (mode ? !["be", "have"].includes(mode) : (subjects.includes(all[at - 1]) && !(grammar.english.told.adverbs.includes(all[at]) && at + 1 < all.length)) || (subjects.includes(all[at - 2]) && grammar.english.told.adverbs.includes(all[at - 1]))) ? "to " : "";
      for (size = Math.min(6, all.length - at); size > 1; size--) {
        const part = all.slice(at, at + size), phrase = part.join(" ");
        if ((part.every((word) => skip.includes(word)) && !formsOf(phrase).some((form) => Object.hasOwn(first, form))) || Object.hasOwn(helpers, phrase) || (phrase === "got to" && isGoingToDo(at + 2)) || cutsHelper(at + 1, at + size) || hidesCompared(all, at + size - 1, phrase)) continue;
        // "You speak very well" is no "very well, I will".
        if (answers.at(-1)?.pos === "verb" && grammar.english.apart.includes(phrase)) continue;
        // "I know him" is about knowing him, though "I know" is a phrase.
        if (notWhole.some((opening) => `${phrase} `.startsWith(`${opening} `) && isObjectOnly(all, at + opening.split(" ").length))) continue;
        // "Write it" is no "write it down for me", and "I have stopped it" no "stop it!"
        if (onWhom && ((size === 2 && !isExact(phrase) && !skip.includes(all[at]) && searchPhrase(`to ${all[at]}`, all[at])[0]?.pos === "verb") || (isActed && at))) continue;
        // "He came here" and "I look at you" are no orders: "come here!"
        const { opposite: { helpers: auxiliaries, requests } } = grammar.english;
        // "He often comes here" is no greeting.
        const isOften = at > 1 && isPerson(at - 2) && grammar.english.told.adverbs.includes(all[at - 1]);
        if (at && (isPerson(at - 1) || isOften || nounEnd === at || ["to", "t", "not"].includes(all[at - 1]) || auxiliaries.includes(all[at - 1])) && !(all[at - 1] === "you" && requests.includes(all[at - 2])) && searchPhrase(phrase, phrase)[0]?.pos === "interjection" && (searchPhrase(`to ${all[at]}`, all[at])[0]?.pos === "verb" || isPastForm(all[at]))) continue;
        // "Does it hurt" is about hurting, though "he did it" is about doing.
        if (size === 2 && asksOfIt(at)) continue;
        // "After drinking water" is about doing so.
        if (size === 2 && Object.hasOwn(clauses, all[at - 1] ?? "") && part[0].endsWith("ing") && searchPhrase(phrase, phrase)[0]?.pos === "noun" && doneVerb(part[0], 1)) continue;
        // "Without eating" is no "without eating or drinking".
        if (size === 2 && isUndoing(part) && !searchPhrase(phrase, phrase)[0]?.meanings.includes(phrase)) continue;
        // "Who is that man" asks of the man.
        if (whole.includes(phrase) && at + size < all.length && !skip.includes(all[at + size]) && !grammar.english.times.includes(all[at + size])) continue;
        // "Come in two days" is no "come in".
        if (part.at(-1) === "in" && at + size + 1 < all.length && count(all[at + size]) && spans.includes(all[at + size + 1])) continue;
        // "Where to buy bread" is about a place, not about where it goes.
        if (phrase === "where to" && at + size < all.length) continue;
        // "I know nobody" is no "I know".
        if (isPerson(at) && isDenied(all, at) && !isExact(all.join(" ")) && !part.some((word) => grammar.english.none.words.includes(word))) continue;
        // Nor is "is being built" about being.
        if (part[1] === "being" && being.includes(part[0])) continue;
        // "Who lives here is" is no "here is".
        if (((at && part[0] === "here") || (part[0] === "where" && size < all.length)) && being.includes(part[1])) continue;
        // "He was given" is about him, not about giving.
        if (size === 2 && isPerson(at - 1) && ["was", "were"].includes(part[0]) && Object.hasOwn(grammar.english.told.toldTo.whom, all[at - 1]) && grammar.english.told.toldTo.verbs.includes(part[1])) continue;
        // "The king's son" is not about "king's".
        if (part.at(-1) === "s" && at + size < all.length && !isExact(phrase)) continue;
        // "The man's name" is no name, though "a man's name" is said of many.
        if (size === 3 && part[1] === "s" && (at ? all[at - 1] : followsThe) === "the" && searchPhrase(phrase, phrase)[0]?.pos === "name") continue;
        // "Was reading" is no form of "to be read", nor is there "you see" in "did you see".
        if ((being.includes(part[0]) && part[1].endsWith("ing") && !isExact(phrase)) || (at && (Object.hasOwn(asking, all[at - 1]) || (at === 1 && askingDone.includes(all[0]))) && isPerson(at))) continue;
        // "Talk about it" is about "it".
        if (part.at(-1) === "about" && at + size < all.length && Object.hasOwn(objects.pronouns, all[at + size])) continue;
        // "He is about to come" is said in one word.
        if (part.at(-1) === "to" && part.at(-2) === "about" && at + size < all.length && !skip.includes(all[at + size])) continue;
        // "If you see it" is no "you see".
        if (size === 2 && isPerson(at) && Object.hasOwn(clauses, all[at - 1] ?? "") && !["verb", undefined].includes(searchPhrase(phrase, phrase)[0]?.pos)) continue;
        // "I have been ill for three days" is no "I fell ill": ئاغرىپ قالدىم.
        if (all[at] === "i" && all[at + 1] === "am" && all.includes("since") && searchPhrase(phrase, phrase)[0]?.pos === "interjection") continue;
        // "He thinks I am ill" is not what I say either.
        if (at > 0 && all[at] === "i" && all[at + 1] === "am" && ["think", "thinks", "thought", "believe", "believes"].includes(all[all[at - 1] === "that" ? at - 2 : at - 1]) && !all.slice(0, at).includes("i") && searchPhrase(phrase, phrase)[0]?.pos === "interjection") continue;
        // "She cooked rice" is not about cooked rice.
        if (hasCooked(at) && searchPhrase(phrase, phrase)[0]?.pos === "noun") continue;
        // "He likes this song" and "I really like this song" are about liking it.
        if (grammar.english.pointers.includes(part[1]) && (grammar.english.likings.includes(part[0]) || (part[0] === "like" && grammar.english.beforeLike.includes(all[at - 1]) && isPerson(at - 2)))) continue;
        // "I like this song" is not about songs like this.
        if (part[0] === "like" && (isPerson(at - 1) || nounEnd === at || (["not", "t"].includes(all[at - 1]) && Object.hasOwn(asking, all[at - 2].replace(/n$/, "")) && !being.includes(all[at - 2]))) && grammar.english.pointers.includes(part[1]) && (at + 2 === all.length || !skip.includes(all[at + 2]))) continue;
        found = isKnown(phrase) ? searchPhrase(asked + phrase, phrase)[0]
          : searchNumber(phrase)[0] ?? (all[at - 1] === "from" ? undefined : searchAmount(phrase)[0]) ?? searchCounted(phrase);
        // "It will rain" is about raining.
        found ??= part.some((word, i) => isPerson(at + i - 1) && ["will", "would"].includes(word)) || without.has(part[0]) || without.has(part.at(-1)) ? undefined : searchLoosely(phrase)[0];
        // "He is calling the police" is no "call the police!"
        if (at && size > 1 && found?.pos === "interjection" && (part[0].endsWith("ing") || (!skip.includes(part[0]) && (/(ed|[^s]s)$/.test(part[0]) || isPastForm(part[0])))) && !found.meanings.some((meaning) => meaning.toLowerCase().startsWith(`${part[0]} `))) found = undefined;
        // "I want a clean house" is not about cleaning it.
        if (size === 2 && found?.pos === "verb" && isTooSo(all, at)) found = undefined;
        if (size === 2 && found?.pos === "verb" && (at ? beforeThing.includes(all[at - 1]) || count(all[at - 1]) > 1 : followsThe) && isSoAt(all, at)) found = undefined;
        // "Whose name is this" is no "my name is".
        if (size === 2 && found?.pos === "interjection" && being.includes(part[1]) && !isExact(phrase) && nounAt(all, at, true)?.size === 1) found = undefined;
        // "I have filled it" is no "have one's fill".
        if (found && isActedOn(all, at + 1) === "had" && found.meanings.some((meaning) => /\bto have\b/.test(meaning))) found = undefined;
        // "She opened the letter" is about opening it, no "open letter".
        if (found && isVerbTheThing(part, found)) found = undefined;
        if (found?.pos === "verb" && belongsToNext(all, at, size)) found = undefined;
        if (found) break;
      }
      // "In my house" is one answer, but "in the morning" and "at last" have their own.
      // "Go to the city" leaves its "to" to the city: شەھەرگە.
      if (found?.pos === "verb" && size > 1 && ["to", "from"].includes(all[at + size - 1]) && at + size < all.length && ended(all, at + size - 1)) size--;
      const { any, subjects: someone, people } = grammar.english.none;
      if (Object.hasOwn(any, all[at]) && !(found && size > 1)) {
        const isQuestion = Object.hasOwn(grammar.english.told.asking, all[0]) && !isDenied(all, at, true);
        if (isQuestion || isDenied(all, at, true)) {
          const lemma = any[all[at]][isQuestion ? 1 : 0];
          [found, size] = [{ ...inWords(lemma, all[at]), pos: "pronoun" }, 1];
        }
      }
      if (all[at] === "no" && !(found && size > 1) && at + 1 < all.length && nounAt(all, at + 1, false)) {
        answers.push({ ...inWords(grammar.english.none.no, "no"), pos: "determiner" });
        size = 1;
        continue;
      }
      const { withEnding: small, relations } = grammar.english, after = all[at + 1];
      // "I saw her there" and "I saw her yesterday" have no word of hers.
      const isAlone = saysWhen(after, all[at + 2]);
      const pronoun = (takes || gives) && !(found && size > 1) && Object.hasOwn(objects.pronouns, all[at]) && (all[at] !== "her" || after === undefined || isAlone || !nounAt(all, at + 1, true))
        && (!["you", "it", "her"].includes(all[at]) || after === undefined || after === "and" || isGiven(at + 1) || Object.hasOwn(small, after) || Object.hasOwn(relations, after) || Object.hasOwn(clauses, after) || isAlone || (teller && grammar.english.told.reported.asks.includes(after)));
      // "I saw this" is بۇنى كۆردۈم.
      const isThis = ((teller?.end === at && answers.at(-1)?.pos === "verb" && !being.includes(all[at - 2])) || (takes && Object.hasOwn(objects.pronouns, all[at - 1]))) && objects.pointers.includes(all[at]) && all[at] !== "the" && (after === undefined || ["and", "or", "but", "because"].includes(after));
      if (isThis) {
        const lemma = grammar.english.whom[all[at]][takes ?? "accusative"];
        answers.push({ ...inWords(lemma, all[at]), pos: "pronoun" });
        [size, takes, gives, nounEnd] = [1, undefined, false, -1];
        continue;
      }
      if (pronoun) {
        // "Show me what you bought" shows it to me.
        const { reported } = grammar.english.told, isShown = (reported.toSomeone.includes(teller?.stem) && reported.asks.includes(all[at + 1])) || (teller?.stem === "كۆرسەت" && all[at + 1] !== "to");
        const isGoal = takes === "dative" || ((gives || isShown || isGiven(at + 1)) && all[at] !== "it"), lemma = (takes === "ablative" ? objects.sources : isGoal ? objects.goals : objects.pronouns)[all[at]], [reading] = analyze(lemma);
        answers.push({ ...inWords(lemma, all[at]), pos: "pronoun", stem: reading?.stem ?? lemma });
        joined = takes && all[at + 1] === "and" ? takes : undefined;
        ruler = ruler?.end === at ? { ...ruler, end: at + 1, who: all[at], place: answers.length - 1 } : undefined;
        [size, takes, gives, nounEnd] = [1, isGiven(at + 1) ? "accusative" : undefined, false, -1];
        continue;
      }
      const isOfNoun = at > 0 && nounEnd === at && nounFrom <= askedWithin(all) && !answers.some((answer) => answer?.pos === "verb");
      const things = ended(isOfNoun ? upToVerb(all, at, nounFrom) : all, at, all[at] !== "by" ? undefined : grammar.english.means.includes(all[at + 1]) ? { ending: "locative" } : wasDone ? grammar.english.doneBy : undefined);
      // "I want to drink tea" is about drinking, not about a thing one goes to.
      const { accusative: wanted, dative: begun } = grammar.english.ruled;
      const isToDo = all[at] === "to" && ruler?.end === at && (wanted.includes(ruler.stem) || begun.includes(ruler.stem)) && at + 1 < all.length && searchPhrase(`to ${all[at + 1]}`, all[at + 1])[0]?.pos === "verb";
      if (things && !isToDo && (!found || (things.size >= size && (size <= things.over || !isKnown(all.slice(at, at + size).join(" ")))))) {
        size = things.size;
        const whoever = things.isPlain || all[at] === "to" ? ownerOf(things.entries.at(-1), at, at + size) : undefined;
        if (whoever) ruler = { ...whoever, place: answers.length + things.entries.length - 1 };
        joined = takes && things.isPlain && all[at + size] === "and" ? takes : undefined;
        if ((takes || (gives && isGiven(at + size))) && things.isPlain && things.entries.at(-1) && endsHere(at + size)) things.entries.push(asObject(things.entries.pop(), at + size));
        [takes, gives] = [(takes || gives) && isGiven(at + size) ? "accusative" : undefined, false];
        answers.push(...things.entries);
        // "The man who works in the city knows": the man does.
        if (!things.isPlain && at && clauseEnd === at) nounEnd = clauseEnd = at + size;
        // "The man in the car laughed": the man did.
        else if (!things.isPlain && isOfNoun) nounEnd = at + size;
        else [nounFrom, nounEnd] = [at, things.isPlain ? at + size : -1];
        continue;
      }
      // "Next Monday" is كېلەر دۈشەنبە.
      const { days } = grammar.english;
      if (Object.hasOwn(days.which, all[at]) && days.names.includes(all[at + 1])) {
        size = 2;
        answers.push({ ...inWords(`${days.which[all[at]]} ${searchPhrase(all[at + 1], all[at + 1])[0].lemma}`, `${all[at]} ${all[at + 1]}`), pos: "noun" });
        [nounEnd, takes, gives] = [-1, undefined, false];
        continue;
      }
      const amount = amountAt(all, at, at === 0 && followsThe === "a");
      if (amount && (!found || size <= amount.size) && !(all[at] === "more" && (answers.at(-1)?.pos === "numeral" || ["no", "any"].includes(all[at - 1])))) {
        if (definite.includes(all[at]) || amount.isMany) isDefinite = true;
        isOwned = amount.isOwner;
        if (objects.pointers.includes(all[at])) isPointed = true;
        ({ size } = amount);
        answers.push(amount.entry);
        continue;
      }
      const more = compared(all, at);
      // "The biggest city" is more than a big city, which is one word.
      if (more && (!found || size <= more.size || (/(est|er)$/.test(all[at]) && !found.meanings.some((meaning) => meaning.includes(all[at]))))) ({ size, entry: found } = more);
      // "The red one" is قىزىلى.
      if (["one", "ones"].includes(all[at]) && size === 1 && all[at + 1] !== "of" && answers.at(-1)?.pos === "adjective" && at && !skip.includes(all[at - 1])) {
        const quality = answers.at(-1), endings = [...(all[at] === "ones" ? ["plural"] : []), "his-her-its-their", ...(takes ? [takes] : [])];
        const lemma = endings.reduce((lemma, tag) => lemma && withEnding({ ...quality, lemma }, tag), quality.lemma);
        if (lemma) {
          answers[answers.length - 1] = { ...inWords(lemma, `${all[at - 1]} ${all[at]}`), pos: "adjective", stem: quality.stem };
          [nounEnd, takes, gives] = [at + 1, undefined, false];
          continue;
        }
      }
      // "He wants to be a doctor" is دوختۇر بولۇشنى, "please be strong" كۈچلۈك بولۇڭ and "be strong" كۈچلۈك بولماق.
      if (all[at] === "be" && found?.pos !== "verb" && at + 1 < all.length) {
        const { become } = grammar.english.saysWhat, opens = all.slice(0, at).every((word) => word === "please");
        const wished = ruler && ruled({ stem: become }, all, at, 1, ruler), tags = ["don't", "let's", "let's not"].includes(mode) ? modes[mode].tags : !opens || mode ? undefined : at ? modes.please.tags : ["infinitive"];
        const form = wished ? wished.said.lemma : tags && conjugate(become, tags)[0], what = form && isThing([...all.slice(0, at), "it", "is", ...all.slice(at + 1)], at, false, form);
        if (what) {
          size = what.size - 1;
          const whose = wished?.owner && ruler.place !== undefined ? answers[ruler.place] : undefined;
          if (whose) answers[ruler.place] = ruler.owner ?? { ...inWords(wished.owner, ruler.who), pos: whose.pos, stem: whose.stem };
          answers.push({ ...inWords(what.entry.lemma, asSaid(all.slice(wished ? at - 1 : mode ? helpFrom : at, at + size))), pos: what.entry.pos, stem: what.entry.stem });
          [mode, ruler, nounEnd, clausePlace, takes, gives] = [undefined, undefined, -1, -1, undefined, false];
          continue;
        }
      }
      if (!found && isDone(at)) found = searchPhrase(grammar.english.told.didIt.verb, "do")[0];
      if (!found) {
        // "A can" is no helper.
        const helper = articles.includes(all[at - 1]) ? undefined : helperAt(at);
        if (helper) {
          if (mode) standsAlone();
          [place, size] = [answers.length, helper.split(" ").length];
          [helpFrom, helpTo] = [at, at + size];
          const isOrder = (all.slice(0, at).every((word) => word === "please") || (all[at - 1] === "and" && all[at] === all[0])) && !notBefore.includes(all[at + size]);
          mode = (isOrder && commands[helper]) || helpers[helper];
          continue;
        }
        if (definite.includes(all[at])) isDefinite = true;
        if (objects.pointers.includes(all[at])) isPointed = true;
        else if (skip.includes(all[at]) && !articles.includes(all[at]) && !(takes === "ablative" && all[at] === "of")) [takes, gives] = [all[at] === "and" ? joined : undefined, false];
        if (ruler?.end === at && Object.hasOwn(grammar.english.ruled.owners, all[at]) && (all[at + 1] === "to" || (grammar.english.ruled.seen.includes(ruler.stem) && at + 1 < all.length && !skip.includes(all[at + 1])))) ruler = { ...ruler, end: at + 1, who: all[at] };
        if (all[at] === "and" && answers.at(-1) && !Object.hasOwn(grammar.english.told.persons, all[at + 1] ?? "")) ands.push(answers.at(-1));
        if (skip.includes(all[at]) || isBeing) continue;
        found = searchPhrase(asked + all[at], all[at].endsWith("=") ? all[at] : bare(all[at]))[0];
        // In "the train leaves" and "the men help me", the first verb after a noun is no noun.
        const isMany = nounEnd === at && isObjectAt(all, at + 1) && all.slice(nounFrom, at).some((word) => (word.endsWith("s") && word !== "this") || grammar.english.plurals.includes(word));
        const isAfterNoun = found?.pos === "noun" && (answers.at(-1)?.pos === "noun" || (nounEnd === at && answers.at(-1)?.pos === "pronoun")) && !answers.some((answer) => answer?.pos === "verb")
          && !skip.includes(all[at - 1]) && (isMany || (!Object.hasOwn(first, all[at]) && formsOf(all[at])[1])) && !being.includes(all[at + 1]);
        // "Feed the cat" and "to book a room" begin with a verb; "the lift" and "my walk" are things.
        const isAction = ((at === 0 && !followsThe) || ["to", "please"].includes(all[at - 1])) && afterAction.includes(all[at + 1])
          || (wasOrder && all[at - 1] === "and" && answers.at(-1)?.pos === "verb");
        if (found?.pos === "verb" && !asked && (at ? beforeThing.includes(all[at - 1]) || isThingHere(at, takes) : followsThe)) {
          const thing = searchPhrase(`the ${all[at]}`, all[at])[0];
          if (thing?.pos === "noun") found = thing;
        }
        // "The official said" and "I saw the general" are about people, "the official letter" is not.
        if (found?.pos === "adjective" && !asked && isThingToo(all[at]) && (at ? beforeThing.includes(all[at - 1]) : followsThe)
          && (at + 1 === all.length || skip.includes(all[at + 1]) || being.includes(all[at + 1]) || isPastForm(all[at + 1]))) found = searchPhrase(`the ${all[at]}`, all[at])[0] ?? found;
        // "The shop closed" is no closed shop.
        const hasClosed = found?.pos === "adjective" && nounEnd === at && all[at].endsWith("ed") && (relative || !answers.some((answer) => answer?.pos === "verb")) && !grammar.english.told.states.includes(all[at]);
        if (((asked || isAfterNoun || isAction) && found?.pos === "noun") || (asked && (mode || isGone || isPerson(at - 1)) && found?.pos === "adjective" && (Object.hasOwn(grammar.english.irregular, all[at]) || hasCooked(at))) || hasClosed)
          found = (found.pos === "adjective" && !hasCooked(at) && !hasClosed ? [spelt(grammar.english.irregular[all[at]])] : formsOf(all[at]).slice(asked || isAction || isMany ? 0 : 1)).map((form) => searchPhrase(`to ${form}`, form)[0]).find((entry) => entry?.pos === "verb") ?? found;
      }
      // "I have written it" is about writing, and "she is covering it" and "are you following me" about doing so.
      const isAskedDoing = at > 0 && all[at]?.endsWith("ing") && (being.includes(all[0]) || being.includes(all[1])) && !articles.includes(all[at - 1]) && (isPerson(at - 1) || nounEnd === at);
      if (size === 1 && at < all.length && (isActed === "had" || (found?.pos !== "verb" && (isActed || (relative && !relative.isBare && at === relative.at + 1 && all[at].endsWith("ed") && isObjectAt(all, at + 1)) || ((isDoing || isAskedDoing) && (isObjectAt(all, at + 1) || grammar.english.alwaysDoing.includes(all[at]))))))) found = doneVerb(all[at]) ?? found;
      // "Dry your hands" is what to do with them.
      if ((at === 0 ? !followsThe : (wasOrder && all[at - 1] === "and") || all[at - 1] === "please") && size === 1 && found?.pos === "adjective" && afterAction.includes(all[at + 1])) found = searchPhrase(`to ${all[at]}`, all[at]).find((entry) => entry.pos === "verb" && objects.verbs.includes(entry.stem)) ?? found;
      // "Very patient" and "so light" tell how something is.
      if (size === 1 && found?.pos === "noun" && grammar.english.asQuality.includes(all[at]) && degrees.includes(all[at - 1])) found = searchPhrase(all[at], all[at]).find((entry) => entry.pos === "adjective") ?? found;
      // "Please dance" asks for it to be done, and "he is worrying" is no worrying thing.
      if (size === 1 && at + 1 === all.length && ["noun", "adjective"].includes(found?.pos) && ((at === 1 && all[0] === "please") || (grammar.english.justDoing.includes(all[at]) && (all[at - 1] === "s" || being.includes(all[at - 1])) && ["i", "you", "he", "she", "we", "they"].includes(all[at - 2])))) found = doneVerb(all[at]) ?? found;
      if (size === 1 && found?.pos === "verb") found = turned(found, at);
      // "I know him" is about being acquainted.
      const { whom } = grammar.english;
      if (size === 1 && found?.pos === "verb" && Object.hasOwn(whom.know, found.stem) && (isSomeoneAt(at + 1) || hasWho(at))) {
        const [infinitive] = conjugate(whom.know[found.stem], ["infinitive"]);
        found = { ...lookup(infinitive).find((other) => other.pos === "verb") };
      }
      const hadVerb = answers.some((answer) => answer?.pos === "verb"), need = mode && found && needed(found, all, at, size, mode, helpFrom, helpTo, nounEnd, hadVerb), clause = !need && relative && found?.pos === "verb" && related(found, words, at, size, nounEnd, relative.at, relative.isBare);
      const fresh = nounEnd > nounFrom ? anew(words, nounFrom, teller) : undefined;
      const saying = !need && !clause && found?.pos === "verb" && (told(found, words, at, size, nounEnd, hadVerb, clauseEnd, teller, nounFrom) || (fresh && told(found, fresh, at, size, nounEnd, false, 0, undefined, nounFrom)));
      // The clause goes before its noun, with all that is in it.
      const isState = relative && found?.pos === "adjective" && at > relative.at + 1 && all.slice(relative.at + 1, at).every((word) => being.includes(word));
      if (clause || isState) {
        const { place: before, from } = relative, within = answers.splice(before + 1), { verbs, goalVerbs } = objects;
        answers.splice(before, 0, ...within, isState ? found : clause.said);
        size += clause?.more ?? 0;
        takes = !clause?.isItself ? undefined : verbs.includes(found.stem) ? "accusative" : goalVerbs.includes(found.stem) ? "dative" : undefined;
        [mode, relative, gives, isDefinite, isPointed, nounFrom, nounEnd, clauseEnd] = [undefined, undefined, false, false, false, from, at + size, at + size];
        continue;
      }
      const isOrder = !need && !saying && !mode && found?.pos === "verb" && isOrdered(at, size);
      if (need) [found, mode] = [need, undefined];
      else if (saying) {
        [found, mode, wasDone] = [saying.said, undefined, saying.isDone];
        if (saying.drops && clausePlace >= 0) answers.splice(clausePlace, 1);
        clausePlace = -1;
        // "I know my father came" is about his coming: ئاتامنىڭ كەلگەنلىكىنى.
        const owner = saying.isOwned && answers.at(-1), lemma = owner && withEnding(owner, "genitive");
        if (lemma) answers.push({ ...inWords(lemma, ""), pos: owner.pos, stem: owner.stem, meanings: answers.pop().meanings });
      }
      else if ((mode || isOrder || (found?.pos === "verb" && all[at - 1] !== "to" && isDenied(all, at))) && found?.pos !== "adverb") {
        // "Never forget" is ئۇنتۇماڭ.
        mode ??= isDenied(all, at) ? (isOrder || (at === 1 && all[0] === "never") ? "don't" : "do") : "please";
        wasOrder ||= isOrder;
        const verb = found && helped(found, modes[mode], all.slice(at, at + size).join(" "));
        if (!verb) standsAlone();
        [found, mode] = [verb ?? found, undefined];
      }
      const next = ruler && !need && !saying && !isOrder && found?.pos === "verb" && ruled(found, all, at, size, ruler);
      if (next) {
        found = next.said;
        mode = undefined;
        if (next.owner && ruler.place !== undefined) {
          const { pos, stem } = answers[ruler.place];
          answers[ruler.place] = ruler.owner ?? { ...inWords(next.owner, ruler.who), pos, stem };
        }
      }
      // "What to do" is نېمە قىلىش, and "I know what to do" نېمە قىلىشنى بىلىمەن.
      if (!next && !need && !saying && !isOrder && found?.pos === "verb") found = askedHow(found, all, at, size, teller) ?? led(found, all, at, size, answers, Boolean(teller) || began === "to", words.includes("too")) ?? found;
      const phrase = all.slice(at, at + size).join(" "), isSomeone = people.includes(phrase) || ["everything", "everything=", "something="].includes(phrase);
      // "The children" are بالىلار, but "apples", any apples, just ئالما.
      if (definite.includes(all[at])) isDefinite = true;
      const start = definite.includes(all[at]) ? at + 1 : at, many = isDefinite && found?.pos === "noun" && nounAt(all, start, true);
      if (many && many.isPlural && start + many.size === at + size && many.entry.stem === found.stem) {
        const lemma = decline(found.stem, ["plural"])[0];
        if (lemma) found = { ...inWords(lemma, asSaid(all.slice(at, at + size))), pos: "noun", stem: found.stem };
      }
      if (isOwned && found?.pos === "noun") {
        const lemma = decline(found.stem, ["his-her-its-their"])[0];
        if (lemma) found = { ...inWords(lemma, asSaid(all.slice(at, at + size))), pos: "noun", stem: found.stem };
        isOwned = false;
      }
      const isWhen = isThisYear(at) && answers.length > 0 && answers.at(-1)?.pos !== "verb";
      if (objects.pointers.includes(all[at]) && !isWhen) isPointed = true;
      const whoever = found?.pos === "name" || (found?.pos === "noun" && all[at - 1] === "the") ? ownerOf(found, at, at + size) : undefined;
      ruler = whoever ? { ...whoever, place: answers.length } : ["verb", "interjection"].includes(found?.pos) && !/م[اە][قك]$/.test(found.lemma) ? { stem: found.stem, end: at + size } : undefined;
      if (found?.pos === "verb" || (found && ruler)) teller = { stem: found.stem, end: at + size };
      if (found) found = askedFirst(found, phrase);
      const had = takes;
      let isObject = false;
      // "Compare the two books" is ئىككى كىتابنى.
      if (found?.pos === "numeral" && !answers.includes(found)) found = pointed(found, all[at - 1]);
      const isCounted = found?.pos === "numeral" && found.lemma.includes(" ") && objects.pointers.includes(all[at - 1]);
      // "I like tea and coffee" is چاي ۋە قەھۋەنى: the ending waits for the last of them, as it does in "Japanese food".
      const isAnyThing = takesAny && takes === "accusative" && !isPointed && ["noun", "name"].includes(found?.pos), waits = !isAnyThing ? undefined : all[at + size] === "and" ? (nounAt(all, at + size + 1, true) ? "and" : undefined) : at + size < all.length && nounAt(all, at + size, true) ? "thing" : undefined;
      if (!waits && (takes || (gives && isGiven(at + size))) && (isCounted || (found?.pos === "numeral" && found.lemma.includes(" ") && takes && takes !== "accusative") || ((isPointed || (takes && (takes !== "accusative" || (takesAny && phrase !== "each other")))) && found?.pos === "noun") || found?.pos === "name" || isSomeone) && endsHere(at + size)) {
        found = asObject(found, at + size);
        isObject = true;
      }
      const isWhich = size === 1 && Object.hasOwn(grammar.english.whichOnes, all[at]) && Boolean(takes || gives) && !isObject && at + 1 < all.length;
      if (isWhich) isPointed ||= grammar.english.wholeOnes.includes(all[at]);
      if (found && found.pos !== "adjective" && !isWhich) {
        // "Killed the" may have been found as one.
        const last = size > 1 ? all[at + size - 1] : "";
        [isDefinite, isPointed] = [definite.includes(last), objects.pointers.includes(last)];
        // "She was afraid of the dog" is ئىتتىن قورقتى.
        const isTired = all[at + size] === "of" && objects.tiredOf.includes(found.stem), isMoved = isTired || (all[at + size] === "of" && objects.sourceVerbs.includes(found.stem));
        const acts = (found.pos === "verb" || (found.pos === "interjection" && objects.verbs.includes(found.stem))) && (!saying?.isDone || isMoved);
        takes = !acts ? ((takes || gives) && isGiven(at + size) ? "accusative" : undefined) : objects.verbs.includes(withoutBefore(found.stem)) ? "accusative" : objects.goalVerbs.includes(found.stem) ? "dative" : objects.sourceVerbs.includes(found.stem) ? "ablative"
          // "They prevented the war" is ئۇرۇشنىڭ ئالدىنى ئالدى.
          : objects.ownerVerbs.includes(found.stem) && !["me", "you", "us"].includes(all[at + size]) ? "genitive" : undefined;
        gives = acts && objects.givers.includes(found.stem);
        // "I like cats" is مۈشۈكنى ياخشى كۆرىمەن, any cats at all.
        takesAny = Boolean(waits) || (acts && objects.anyObject.includes(found.stem));
        if (waits === "thing") takes = "accusative";
        if (acts && isTired) takes = "ablative";
        if (acts && whom.ask.includes(found.stem)) takes = isSomeoneAt(at + size) || hasWho(at) ? "ablative" : "accusative";
        // "He made me beg" is done to me.
        if (acts && !takes && all[at]?.startsWith("make_")) takes = "accusative";
        const who = acts && hasWho(at) && (takes || gives) ? answers.findLastIndex((answer) => answer?.lemma === whom.who.nominative) : -1;
        if (who >= 0) answers[who] = { ...inWords(whom.who[takes ?? "dative"], ["who", "whom"].includes(all[0]) ? all[0] : all[at - 2]), pos: "pronoun", stem: answers[who].stem };
        // "He left the room" and "he came out of the room" are ئۆيدىن.
        const target = all.slice(at + size).findIndex((word) => !beforeThing.includes(word));
        if (acts && ((leaving.includes(all[at + size - 1]) && target >= 0 && places.includes(all[at + size + target])) || (all[at + size - 1] === "out" && all[at + size] === "of"))) takes = "ablative";
      }
      joined = (isObject && all[at + size] === "and") || waits === "and" ? had : undefined;
      if (["noun", "name"].includes(found?.pos) || someone.includes(phrase)) [nounFrom, nounEnd] = [at, at + size];
      if (size === 1 && Object.hasOwn(clauses, all[at])) clausePlace = answers.length;
      answers.push(found);
    }
    if (mode) standsAlone();
    // "Bread and cheese" are نان ۋە پىشلاق. "I read a book and my father slept" joins no things.
    const kind = (entry) => (!entry || /(^| )(بار|يوق|بارمۇ|يوقمۇ|ئىدى|كېرەك|بىلەن|ئۈچۈن)$/.test(entry.lemma) ? undefined : ["noun", "name", "pronoun"].includes(entry.pos) ? "thing" : entry.pos === "adjective" ? "adjective" : undefined);
    for (const before of ands) {
      const place = answers.indexOf(before), isVerb = (entry) => entry?.pos === "verb";
      if (place < 0 || all.includes("between") || !kind(before) || before.lemma === answers[place + 1]?.lemma || kind(before) !== kind(answers[place + 1]) || (answers.slice(0, place).some(isVerb) && answers.slice(place + 2).some(isVerb))) continue;
      answers.splice(place + 1, 0, { ...inWords("ۋە", "and"), pos: "conjunction", stem: "ۋە" });
    }
    return answers;
  }

  /**
   * What a word may be a form of, itself first: "cities" of "city", "went" of "go".
   * In a phrase the first word may change as well: "made mistakes" is "make mistake".
   */
  function formsOf(wanted) {
    const { irregular } = grammar.english;
    const simpler = (text) => [...(Object.hasOwn(irregular, text) ? [spelt(irregular[text])] : []),
      ...englishEndings.map(([find, put]) => spelt(text.replace(find, put))).filter((term) => term.length > 1)];
    const forms = [wanted, ...simpler(wanted)], space = wanted.indexOf(" ");
    if (space > 0) for (const start of new Set(simpler(wanted.slice(0, space)))) {
      const phrase = start + wanted.slice(space);
      forms.push(phrase, ...simpler(phrase));
    }
    return [...new Set(forms)];
  }

  const without = new Set(grammar.english.between);
  /** A phrase without the small words inside it: "wash the dishes" is "wash dishes". */
  const loosened = (phrase) => phrase.split(" ").filter((word) => !without.has(word)).join(" ");
  let loosePlaces; // the entries that have each loosened phrase, made by the first search that needs it

  /** Entries that mean a phrase but for its small words and the form of its first word. */
  function searchLoosely(wanted) {
    if (!loosePlaces) {
      loosePlaces = new Map();
      meaningParts.forEach(({ parts }, at) => {
        for (const key of new Set(parts.filter((part) => part.includes(" ")).map(loosened))) {
          if (!key.includes(" ")) continue;
          if (!loosePlaces.has(key)) loosePlaces.set(key, []);
          loosePlaces.get(key).push(at);
        }
      });
    }
    const places = formsOf(loosened(wanted)).map((form) => loosePlaces.get(form)).find(Boolean) ?? [];
    const found = places.map((at) => meaningParts[at].word).sort((a, b) => (b.common ?? 0) - (a.common ?? 0)).map(entryOf);
    // "Read her book" is no "read a book".
    const isOwned = /\b(my|your|his|her|our|their) [a-z]+$/.test(wanted), { verbs } = grammar.english.owned;
    return found.filter((a, i) => found.findIndex((b) => b.lemma === a.lemma) === i && !(isOwned && verbs.includes(a.stem)));
  }

  // One sentence asks for the same words many times over. Forgotten when there are many.
  const phrases = new Map();
  function searchPhrase(english, wanted) {
    const asked = `${english}\n${wanted}`, known = phrases.get(asked);
    if (known) return [...known];
    const found = phraseAnew(english, wanted);
    if (phrases.size > 5000) phrases.clear();
    phrases.set(asked, found);
    return [...found];
  }

  function phraseAnew(english, wanted) {
    if (!meaningParts) readMeanings();
    const { irregular, aged, right, opposite } = grammar.english, marked = wanted.endsWith("=") ? aged.says[wanted] ?? right.says[wanted] : undefined;
    // "Make laugh" is كۈلدۈر, built on كۈل.
    const made = english.match(/^(?:to )?make_([a-z]+)$/)?.[1];
    if (made) {
      const plain = searchPhrase(`to ${made}`, made).find((one) => one.pos === "verb"), { made: makes } = grammar.english.owned, lemma = Object.hasOwn(makes, made) ? conjugate(makes[made], ["infinitive"])[0] : plain && conjugate(plain.stem, ["causative", "infinitive"])[0];
      return lemma ? [{ ...inWords(lemma, `to make ${made}`), pos: "verb", stem: lemma.replace(/مەك$|ماق$/, "") }] : [];
    }
    if (Object.hasOwn(grammar.english.whomWith, wanted)) {
      const [lemma, pos = "pronoun"] = grammar.english.whomWith[wanted].split("|").reverse();
      return [{ ...inWords(lemma, unmarked(wanted)), pos, stem: lemma }];
    }
    if (wanted.endsWith("=") && Object.hasOwn(opposite.tongues, wanted.slice(0, -1))) return lookup(opposite.tongues[wanted.slice(0, -1)]).filter((one) => one.pos === (wanted === "just=" ? "adverb" : "noun"));
    if (Object.hasOwn(opposite.says, wanted)) return lookup(conjugate(opposite.says[wanted], ["infinitive"])[0]).filter((one) => one.pos === "verb").map((one) => ({ ...one, meanings: [`to ${unmarked(wanted)}`, ...one.meanings] }));
    if (marked) {
      const known = lookup(marked), entry = known.find((one) => one.pos === "adjective") ?? known[0];
      return [{ ...entry, pos: "adjective", meanings: [unmarked(wanted), ...entry.meanings] }];
    }
    const terms = formsOf(wanted);
    const { first } = grammar.english;
    // "Flowers" is first of all "flower"; the pair that means just "flowers" comes after.
    const known = terms.filter((t) => Object.hasOwn(first, t) || whole.has(t) || paired.has(t));
    const isPlain = (t) => !t.endsWith("s") || Object.hasOwn(first, t) || whole.has(t);
    const term = known.find(isPlain) ?? known[0] ?? wanted;
    // Words that mean it, then words that mention it. Within each, common words
    // first; a word's later meanings count less.
    // Before both, the answers chosen by hand for common English words.
    // A word that is also a form of another, as felt is of feel, gets the answers
    // to that one too, before the words that only mention it.
    const base = term === wanted && Object.hasOwn(irregular, wanted) ? spelt(irregular[wanted]) : paired.has(wanted) ? wanted : term;
    // "Hated" and "to hate" ask for a verb, "a hope" and "the hope" for a noun: those come first.
    // "A lot" is an expression, not a kind of lot.
    const [, before] = (Object.hasOwn(first, wanted) && wanted.startsWith("a ") ? "" : english).match(/^ *(to|an?|the) /i) ?? [];
    const asked = before ? (/to/i.test(before) ? "verb" : "noun") : term !== wanted && /(ed|ing)$/.test(wanted) ? "verb"
      : term !== wanted && wanted.endsWith("s") && isThingToo(term) ? "noun" : null; // "officials" are people
    // The kind asked for, chosen or not; then chosen, mean it, chosen for the base, mean the base, mention it.
    const groups = [[], [], [], [], [], [], []];
    for (const sought of new Set([term, base])) {
      const own = sought === term, best = Object.hasOwn(first, sought) ? first[sought] : [];
      const entries = new Set([sought.split(" ")[0], ...best].flatMap((key) => mentions.get(key) ?? []));
      for (const { word, parts } of [...entries].sort((a, b) => a - b).map((at) => meaningParts[at])) {
        const at = parts.indexOf(sought), common = word.common ?? 0, place = best.indexOf(`${word.pos}|${word.stem}`);
        const from = word.pos === asked ? 0 : 2;
        if (place >= 0) groups[own ? from : 4].push({ word, common, score: -place });
        else if (at >= 0) groups[own ? from + 1 : 5].push({ word, common, score: common - 2 * at - (isPaired(word) ? 3 : 0) });
        else if (own && parts.some((part) => ` ${part} `.includes(` ${sought} `))) groups[6].push({ word, common, score: common });
      }
    }
    const numbers = searchNumber(english);
    if (!numbers.length) numbers.push(...searchAmount(english));
    const found = groups.flatMap((group) => group.sort((a, b) => b.score - a.score || b.common - a.common));
    // A word that is both adjective and noun, as white is, is listed once.
    const byLemma = new Map(numbers.map((entry) => [entry.lemma, entry]));
    for (const { word } of found) {
      const entry = entryOf(word);
      if (!byLemma.has(entry.lemma)) byLemma.set(entry.lemma, entry);
    }
    if (!byLemma.size) {
      const entry = derived(wanted);
      if (entry) return [entry];
    }
    return [...byLemma.values()];
  }

  /** A word that no entry means, made of one that an entry does: "drinkable", "unpaid", "treeless", "reread". */
  function derived(wanted) {
    const { derived: rules, objects, fold } = grammar.english;
    const folds = wanted.endsWith("fold") ? count(wanted.slice(0, -4)) : 0;
    if (folds > 1) return { ...inWords(`${spell(folds)} ${fold.word}`, wanted), pos: "adverb" };
    const [, un, able, less, before, again] = wanted.match(/^(?:(un)?([a-z]{2,})[ai]ble|([a-z]{3,})less|(un|re|mis)([a-z]{3,}))$/) ?? [];
    if (!(able || less || again) || rules.never.includes(wanted)) return undefined;
    const verbOf = (form) => { const found = isExact(form) || (again && /(ed|ing|s)$/.test(form) && isKnown(form)) || (again && Object.hasOwn(grammar.english.irregular, form)) ? searchPhrase(`to ${form}`, form).slice(0, again && before !== "un" ? 1 : 3).filter((entry) => entry.pos === "verb") : []; return (again && before !== "un" ? undefined : found.find((entry) => objects.verbs.includes(entry.stem))) ?? found[0]; };
    const made = (lemma, pos, stem = lemma) => lemma && { ...inWords(lemma, wanted), pos, stem };
    if (able) {
      const verb = [able, `${able}e`, able.replace(/(.)\1$/, "$1"), able.replace(/i$/, "y")].map(verbOf).find((entry) => entry && objects.verbs.includes(entry.stem));
      const lemma = verb && conjugate(verb.stem, ["converb", "in-order-to"])[0];
      return lemma && made(`${lemma} ${un ? rules.unable : rules.able}`, "adjective");
    }
    if (less) {
      const thing = isExact(less) ? searchPhrase(`the ${less}`, less)[0] : undefined;
      return thing?.pos === "noun" ? made(decline(thing.stem, ["without"])[0], "adjective") : undefined;
    }
    const verb = verbOf(again);
    if (before !== "un") return verb && ((entry) => ({ ...entry, meanings: [`to ${before}${formsOf(again).find(isExact) ?? again}`] }))(made(`${rules.before[before]} ${verb.lemma}`, "verb", `${rules.before[before]} ${verb.stem}`));
    if (verb && wasDone(again) && objects.verbs.includes(verb.stem)) return made(conjugate(verb.stem, ["passive", "negative", "past-perfect", "3"])[0], "adjective");
    const quality = isExact(again) ? searchPhrase(again, again)[0] : undefined;
    return quality?.pos === "adjective" ? made(`${quality.lemma} ${rules.not}`, "adjective") : undefined;
  }

  /**
   * What it costs to turn one English word into another: 2 for a letter too many or
   * a wrong one, but 1 for the usual slips: a letter left out, a doubled letter, a vowel for
   * another, two letters in the wrong order. Stops once it must be over the limit.
   */
  function misspelling(typed, known, limit) {
    const isVowel = (ch) => "aeiouy".includes(ch);
    const rows = [Array.from({ length: known.length + 1 }, (_, j) => j)];
    for (let i = 1; i <= typed.length; i++) {
      const a = typed[i - 1], before = typed[i - 2], row = [2 * i];
      for (let j = 1; j <= known.length; j++) {
        const b = known[j - 1], last = known[j - 2];
        row[j] = Math.min(rows[i - 1][j] + (a === before ? 1 : 2), row[j - 1] + 1,
          rows[i - 1][j - 1] + (a === b ? 0 : isVowel(a) && isVowel(b) ? 1 : 2),
          i > 1 && j > 1 && a === last && before === b ? rows[i - 2][j - 2] + 1 : Infinity);
      }
      if (Math.min(...row) > limit && Math.min(...rows[i - 1]) > limit) return limit + 1;
      rows.push(row);
    }
    return rows[typed.length][known.length];
  }

  let vocabulary; // the English words of all meanings, with how many meanings have them
  let usedDaily; // those of them that are the whole meaning of a common Uyghur word

  /**
   * Known English words for a misspelt one, likeliest first: receive for recieve.
   * Nothing for a word that can be found, or for several words.
   */
  function suggestEnglish(english, most = 5) {
    most = Math.max(0, most);
    const typed = bare(english);
    if (!most || !/^[a-z]{3,40}$/.test(typed) || search(english).length) return [];
    if (!vocabulary) {
      vocabulary = new Map(), usedDaily = new Set();
      for (const { word: entry, parts } of meaningParts) for (const part of parts) for (const word of part.split(" "))
        if (/^[a-z]{3,}$/.test(word)) {
          vocabulary.set(word, (vocabulary.get(word) ?? 0) + 1);
          if (part === word && entry.common) usedDaily.add(word);
        }
      for (const [form, word] of Object.entries(grammar.english.irregular))
        if (vocabulary.has(word)) {
          if (!vocabulary.has(form)) vocabulary.set(form, 1);
          if (usedDaily.has(word)) usedDaily.add(form);
        }
      // Those with an answer chosen by hand are the everyday ones.
      for (const word of [...Object.keys(grammar.english.first), ...grammar.english.skip])
        if (vocabulary.has(word)) {
          vocabulary.set(word, vocabulary.get(word) + 20);
          usedDaily.add(word);
        }
    }
    const limit = typed.length < 4 ? 1 : typed.length < 7 ? 2 : 4, found = [];
    const add = (word, count, slips) => found.push({ word, count, cost: 2 * slips + (word[0] === typed[0] ? 0 : 1) });
    for (const [word, count] of vocabulary) {
      if (Math.abs(word.length - typed.length) > limit) continue;
      const cost = misspelling(typed, word, limit);
      if (cost <= limit) add(word, count, cost);
    }
    // "Arrrived" is "arrived", though only "arrive" is listed.
    const [, start, ending] = /^(.{3,}?)(ied|ies|ing|ed|s)$/.exec(typed) ?? [];
    if (start) {
      const stem = ending.startsWith("ie") ? `${start}y` : start;
      for (const [word, count] of vocabulary) {
        const base = ending === "s" ? word : word.replace(/(?<!e)e$/, "");
        if ((ending === "s" ? word.endsWith("s") : word.length < 4) || Math.abs(base.length - stem.length) > 1) continue;
        const cost = misspelling(stem, base, 2), form = (ending.startsWith("ie") ? base.replace(/y$/, "") : base) + ending;
        if (cost <= Math.min(2, limit) && !vocabulary.has(form) && form !== typed && (ending === "s" ? search(word)[0]?.pos !== "adjective" && !word.endsWith("ed") : search(`to ${word}`)[0]?.pos === "verb") && search(form).length) add(form, 1, cost);
      }
    }
    return found.sort((a, b) => a.cost - b.cost || b.count - a.count || (a.word < b.word ? -1 : 1)).map(({ word }) => word).filter((word, i, all) => all.indexOf(word) === i).slice(0, most);
  }

  /**
   * An English sentence with its slips put right: "where is my broter" is "where is my brother".
   * Only a word that nothing is found for is changed, and only for an everyday one that is a letter or
   * two away and begins alike. What is written with a capital inside a sentence is a name, and stays.
   */
  function correctEnglish(english) {
    return english.replace(/(?<![a-z'’])[a-z]{4,40}(?![a-z'’])/gi, (word, at, all) => {
      if (/[A-Z]/.test(word.slice(1)) || (/^[A-Z]/.test(word) && /[a-z0-9,;:] *$/i.test(all.slice(0, at)))) return word;
      const typed = word.toLowerCase();
      if (["cannot", "borne"].includes(typed) || /^(ca|do|does|did|is|are|was|were|wo|would|could|should|have|has|had)nt$/.test(typed)) return word;
      // "Wanna" is understood as it is.
      if (!inFull(`i ${typed} go`).includes(typed)) return word;
      const likely = suggestEnglish(typed, 1)[0];
      if (!likely || likely[0] !== typed[0] || formsOf(typed).some((form) => vocabulary.has(form)) || misspelling(typed, likely, 2) > 2) return word;
      // A rare word is no better than what was typed: "kevin" is no "kelvin".
      if (!formsOf(likely).some((form) => usedDaily.has(form))) return word;
      return word[0] === typed[0] ? likely : likely[0].toUpperCase() + likely.slice(1);
    });
  }

  /**
   * Rewrites a text in another script. The script it is in is worked out from its
   * letters unless you name it; words that do not fit are left alone. Where the
   * letters fit several Latin alphabets, the one that gives the most known words
   * is taken: yahxi is ياخشى, not ياھخى. A word that is none by its letters, but is
   * one when typed on another keyboard, is written as that: bolgan is بولغان. Not
   * so in a text that has special letters of its alphabet, such as ö or қ.
   */
  function convert(text, to, from) {
    if (from) return rewrite(text, to, from);
    const isSure = (r) => r.meanings.length && !r.before && !r.tags.includes("old-spelling");
    const spelt = new Map(), hasSpecial = SPECIAL_LETTER.test(text.toLowerCase());
    const spell = (word, script) => {
      if (hasSpecial) return null;
      if (!spelt.has(word)) {
        const byLetters = analyze(rewrite(word, "arabic", script)).some((r) => r.meanings.length && !r.tags.includes("old-spelling"));
        spelt.set(word, byLetters ? null : analyze(word).find(isSure)?.steps.at(-1) ?? null);
      }
      return spelt.get(word);
    };
    if (latinOf(text) !== "latin") return rewrite(text, to, undefined, spell);
    const words = (text.match(LATIN_WORD) ?? []).slice(0, 40);
    let best, most = 0;
    for (const script of ["latin", "yengi", "turkish"]) {
      const known = words.filter((word) => {
        const arabic = rewrite(word, "arabic", script);
        return arabic !== word && analyze(arabic).some((r) => r.meanings.length && !r.tags.includes("old-spelling"));
      }).length;
      if (known > most) [best, most] = [script, known];
    }
    return rewrite(text, to, best === "latin" ? undefined : best, spell);
  }

  return { analyze, analyzeText, guess, suggest, suggestEnglish, correctEnglish, inFull, lookup, search, browse, conjugate, decline, convert, size: words.length };
}
