// Uyghur word engine. All grammar lives in data/grammar.json; this file only
// knows how to join a suffix to a stem. Ports must pass tests/cases.json.

import { createScripts, trim } from "./scripts.js";

const VOWELS = new Set("aeouöüéi");
// Final b and d are said as p and t, so they harden a suffix too: كىتابقا.
const HARD = new Set("ptcxsšfqkhbd");
const isVowel = (ch) => VOWELS.has(ch);
/** A word in running text: with hyphens, apostrophes, and numbers such as 1,5. */
const IN_TEXT = /[\p{L}\p{M}\p{N}\u200b-\u200f]+(?:(?:['’ʼ‘`\-‐‑–]|(?<=\p{N})[.,](?=\p{N}))[\p{L}\p{M}\p{N}\u200b-\u200f]+)*/gu;

function vowelCount(s) {
  let n = 0;
  for (const ch of s) if (isVowel(ch)) n++;
  return n;
}

function lastVowelIndex(s) {
  for (let i = s.length - 1; i >= 0; i--) if (isVowel(s[i])) return i;
  return -1;
}

/** The part of a surface form that no later suffix can change. */
function stablePart(s) {
  const i = lastVowelIndex(s);
  if (i >= s.length - 2 && (s[i] === "a" || s[i] === "e")) return s.slice(0, i);
  return s.endsWith("l") ? s.slice(0, -1) : s; // بول loses its l in بوپتۇ
}

/** The start that a stem shares with all of its forms. */
function stableStart(state) {
  const stable = stablePart(state.text);
  if (!state.short) return stable;
  let i = 0;
  while (i < stable.length && stable[i] === state.short[i]) i++;
  return stable.slice(0, i);
}

/** Stems such as سېتىۋال end in an old one-syllable verb, which keeps its own vowel rules. */
const COMPOUND = /[aeiuüé]w(al|et|er)$|^'ekel$/;

/**
 * fixed: the last vowel never weakens (ئاۋازى).
 * short: the stem used before a possessive vowel (ئورۇن → ئورن, سۇ → سۈي).
 */
export function stemState(stem, harmony, fixed = false, short = null, pos = "verb") {
  const last = stem.slice(stem.lastIndexOf(" ") + 1); // of two words, as in ياردەم بەر
  return { text: stem, harmony, fixed, short, single: vowelCount(last) === 1 || (pos === "verb" && COMPOUND.test(last)) };
}

function pickForm(state, arc) {
  const { form } = arc;
  if (typeof form === "string") return form;
  const last = state.text.at(-1);
  if (!isVowel(last)) return form.c;
  if (state.single && (last === "u" || last === "ü") && form.v1r) return form.v1r;
  if (state.single && form.v1) return form.v1;
  return form.v;
}

/** Join one suffix to a word, applying harmony, assimilation and vowel weakening. */
export function attach(state, arc) {
  const shortened = state.short && /^[iU]/.test(arc.form.c ?? "");
  const pattern = shortened ? arc.form.c : pickForm(state, arc);
  const back = state.harmony === "back";
  let text = shortened ? state.short : state.text;
  if (arc.drop) text = text.slice(0, -arc.drop.length);

  if (pattern && !arc.drop && !state.fixed && !shortened) {
    const at = lastVowelIndex(text);
    const vowel = text[at];
    const endsInVowel = at === text.length - 1;
    const startsWithVowel = /^[aeouöüéiıAUW]/.test(pattern);
    const opens = endsInVowel
      ? !startsWithVowel && /^.[aeouöüéiıAUW]/.test(pattern)
      : at === text.length - 2 && startsWithVowel;
    if (opens && !(arc.keep && endsInVowel) && (vowel === "a" || vowel === "e")) {
      let weak = "i";
      if (state.single) {
        const raises = vowel === "e" || /^[iU]/.test(pattern);
        weak = raises ? "é" : vowel;
      }
      text = text.slice(0, at) + weak + text.slice(at + 1);
    }
  }

  for (const symbol of pattern) {
    const prev = text.at(-1);
    let out = symbol;
    if (symbol === "A") out = back ? "a" : "e";
    else if (symbol === "W") out = back ? "u" : "ü";
    else if (symbol === "K") out = back ? "q" : "k";
    else if (symbol === "ı") out = "i";
    else if (symbol === "D") out = HARD.has(prev) ? "t" : "d";
    else if (symbol === "G") {
      const hard = HARD.has(prev) || prev === "ğ" || prev === "g";
      out = hard ? (back || prev === "q" ? "q" : "k") : back ? "ğ" : "g";
    } else if (symbol === "U") {
      const v = text[lastVowelIndex(text)];
      out = v === "o" || v === "u" ? "u" : v === "ö" || v === "ü" ? "ü" : "i";
    }
    text += out;
  }

  return {
    text,
    harmony: arc.harmony ?? state.harmony,
    fixed: pattern ? false : state.fixed,
    short: pattern ? null : state.short,
    single: pattern ? Boolean(arc.compound) : state.single,
  };
}

/**
 * Some suffixes join only certain stems. "after" looks at the last letter
 * ("vowel", "consonant" or one letter), "only" and "unless" at the last consonant:
 * the passive is -n when that is l, as in ئال → ئېلىن.
 */
function allowed(state, arc) {
  if (arc.after) {
    const last = state.text.at(-1);
    return arc.after.length === 1 ? last === arc.after : isVowel(last) === (arc.after === "vowel");
  }
  if (arc.drop) return state.text.endsWith(arc.drop);
  if (!arc.only && !arc.unless) return true;
  const consonant = [...state.text].reverse().find((ch) => !isVowel(ch));
  return arc.only ? consonant === arc.only : consonant !== arc.unless;
}

/** extraMeanings maps a verb stem to English meanings, used where the lexicon has none. */
export function createDictionary(grammar, lexicon, extraMeanings = {}) {
  const { encode, decode, candidates, isPlain, readLoosely, write, convert } = createScripts(grammar);

  // Expand "use" links once, so walking the grammar is a plain loop.
  const arcs = {};
  const expand = (name) =>
    (arcs[name] ??= grammar.states[name].flatMap((arc) => (arc.use ? expand(arc.use) : [arc])));
  Object.keys(grammar.states).forEach(expand);

  const words = [
    ...lexicon.verbs.map((verb) => ({
      ...verb, pos: "verb", meanings: verb.meanings ?? extraMeanings[verb.stem],
    })),
    ...lexicon.nouns,
    ...lexicon.functionWords,
  ].map((word) => ({ ...word, code: encode(word.stem), shortCode: word.short ? encode(word.short) : null }));
  const startOf = (word) => stemState(word.code, word.harmony, word.fixed, word.shortCode, word.pos);
  const stateOf = (word) => word.start ?? grammar.start[word.pos];
  const byStart = new Map();
  for (const word of words) {
    const key = stableStart(startOf(word));
    if (!byStart.has(key)) byStart.set(key, []);
    byStart.get(key).push(word);
  }

  /** Verbs are listed as infinitives, irregular forms (ماڭا) under their word (مەن). */
  const citation = (word) =>
    word.lemma ? encode(word.lemma) : word.pos === "verb" ? attach(startOf(word), { form: grammar.citation }).text : word.code;

  function* walk(state, name, tags, parts, keep) {
    for (const arc of arcs[name]) {
      if (!allowed(state, arc)) continue;
      const next = attach(state, arc);
      const nextTags = [...tags, ...arc.tags, ...(arc.add ?? [])];
      if (!keep(next, nextTags)) continue;
      const nextParts = arc.form === "" ? parts : [...parts, next.text];
      if (arc.final) yield { text: next.text, tags: nextTags, steps: nextParts };
      else yield* walk(next, arc.to, nextTags, nextParts, keep);
    }
  }

  const describe = (verb) => {
    const code = citation(verb);
    return {
      pos: verb.pos,
      lemma: decode(code),
      latin: write(code, "latin"),
      ipa: write(code, "ipa"),
      stem: verb.stem,
      meanings: verb.meanings ?? [],
      // Reached through a Turkish translation, so only a hint.
      approximateMeanings: verb.approx ?? [],
      turkish: verb.turkish ?? null,
      // True when the sources do not settle how this word changes, so forms
      // made from it may be wrong.
      uncertain: Boolean(verb.harmonyGuessed || verb.fixedGuessed),
    };
  };

  /** Where the lexicon only guesses, try both; a final a/e follows harmony. */
  const optionsFor = (word) => {
    let options = [word];
    if (word.harmonyGuessed) {
      options = ["front", "back"].map((harmony) => {
        const code = word.code.replace(/[ae]$/, harmony === "back" ? "a" : "e");
        return { ...word, harmony, code, stem: decode(code) };
      });
    }
    if (word.fixedGuessed) return options.flatMap((o) => [o, { ...o, fixed: true }]);
    // Some writers keep the vowel that others drop: تەرىپى beside تەرپى.
    const dropped = word.shortCode && !isVowel(word.code.at(-1));
    return dropped ? options.flatMap((o) => [o, { ...o, short: undefined, shortCode: null }]) : options;
  };

  /**
   * The readings of each spelling in turn. A word typed without accents has up to
   * 256 of them, sharing most stems and endings, so all are followed in one walk.
   */
  function readingsOf(targets) {
    const found = new Map(targets.map((target) => [target, new Map()]));
    const starts = new Set([""]);
    const longest = Math.max(0, ...targets.map((target) => target.length));
    for (let end = 1; end <= longest; end++) {
      for (const target of targets) if (end <= target.length) starts.add(target.slice(0, end));
    }
    const keep = (state) => starts.has(stableStart(state));
    for (const start of starts) {
      for (const verb of byStart.get(start) ?? []) {
        for (const option of optionsFor(verb)) {
          for (const hit of walk(startOf(option), stateOf(option), option.tags ?? [], [option.code], keep)) {
            const readings = found.get(hit.text);
            if (!readings) continue;
            const key = `${option.pos}|${option.stem}|${verb.short ?? ""}|${hit.tags.join(" ")}`;
            if (readings.has(key)) continue;
            readings.set(key, {
              ...describe(option),
              tags: hit.tags,
              steps: hit.steps.map(decode),
            });
          }
        }
      }
    }
    return targets.flatMap((target) => [...found.get(target).values()]);
  }

  // A word with no meaning counts as one step further: such entries are often
  // plain forms of a better one, like a noun قالدى beside قالماق "to remain".
  // So does a bare command: ياغ is more often "fat" than "rain!".
  // A rare word that looks like a form of a common one counts as two steps further:
  // ئېلىپ is more often "taking" than "alif".
  const rare = new Set(grammar.ranking.rare), nounEndings = new Set(grammar.ranking.nounEndings);
  const distance = (r) => r.steps.length + (rare.has(`${r.pos}|${r.stem}`) ? 2 : 0) + (r.meanings.length || r.approximateMeanings.length ? 0 : 1)
    + (r.steps.length === 1 && r.tags[0] === "imperative" ? 1 : 0);
  // With a noun ending, a word that is both is the noun: بالىلار is "children", not "immature".
  function simplestFirst(readings) {
    const nouns = new Set(readings.filter((r) => r.pos === "noun" && r.meanings.length).map((r) => r.stem));
    const oddly = (r) =>
      Number(r.pos === "adjective" && nouns.has(r.stem) && r.tags.some((tag) => nounEndings.has(tag)));
    return readings.sort((a, b) =>
      distance(a) - distance(b) || oddly(a) - oddly(b) || b.meanings.length - a.meanings.length);
  }

  /**
   * Every reading of a conjugated or declined word in any script, simplest first.
   * In a word such as ئاتا-ئانىسى the last part carries the endings, so that is
   * the part described; "before" holds the rest (ئاتا).
   */
  function analyze(word) {
    const parts = trim(word).split(/[-‐‑–—]+/);
    const last = parts.pop();
    if (!parts.every((part) => /^\p{N}+$/u.test(part) || readWord(part).length)) return [];
    const before = parts.map((part) => convert(part, "arabic")).join("-");
    const readings = (/^[0-9]/.test(last) ? readNumber(last) : readWord(last))
      .map((r) => ({ ...r, before: [before, r.before].filter(Boolean).join("-") }));
    // After a hyphen دە is the particle (چۈشتى-دە), not "say!".
    const particle = (r) => parts.length > 0 && r.pos === "particle";
    return [...readings.filter(particle), ...readings.filter((r) => !particle(r))];
  }

  const firstOfTwo = new Set(words.filter((w) => w.code.includes(" ")).map((w) => w.code.split(" ")[0]));

  /**
   * The words of a text in order, each with its place and its readings. Two words
   * that are one entry, such as ياردەم بەردى, come as one.
   */
  function analyzeText(text) {
    const found = [...text.matchAll(IN_TEXT)].map((m) => ({ start: m.index, end: m.index + m[0].length }));
    const out = [];
    for (let i = 0; i < found.length; i++) {
      const { start, end } = found[i], next = found[i + 1];
      const word = text.slice(start, end);
      if (next && !text.slice(end, next.start).trim() && [...candidates(word)].flat().some((code) => firstOfTwo.has(code))) {
        const both = text.slice(start, next.end), readings = analyze(both);
        if (readings.length) {
          out.push({ text: both, start, readings });
          i++;
          continue;
        }
      }
      out.push({ text: word, start, readings: analyze(word) });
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

  /** A number in digits with an ending (40تىن) or stuck to a word (1934يىلى). */
  function readNumber(word) {
    const [, number, rest] = word.match(/^([0-9]+(?:[.,][0-9]+)*)(.*)$/su);
    const { ones, tens } = grammar.numbers;
    const ending = convert(rest, "arabic").replace(/^ئ/, "");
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

  // Each stage adds its rules to those of the stages before it.
  const spellingStages = grammar.oldSpellings.map((_, i) =>
    grammar.oldSpellings.slice(0, i + 1).flat().map(([find, put]) => [new RegExp(find, "gu"), put]));

  /**
   * Older books write باشلىغى and بولۇب for باشلىقى and بولۇپ. If that does not
   * explain a word, then spellings by ear: بولۇدۇغان, كىلىدۇ, بولمايتى, سورۇدۇم.
   */
  function readOldSpelling(word) {
    for (const spellings of spellingStages) for (const codes of candidates(word)) {
      const modern = codes.map((code) => spellings.reduce((text, [find, put]) => text.replace(find, put), code));
      const found = readingsOf(modern.filter((code, i) => code !== codes[i]));
      if (found.length) return simplestFirst(found).map((r) => ({ ...r, tags: ["old-spelling", ...r.tags] }));
    }
    return [];
  }

  function readWord(word) {
    for (const codes of candidates(word)) {
      const found = readingsOf(codes);
      if (!found.length) continue;
      // Typed without accents, "kordum" may also be kördüm: list those after.
      const others = isPlain(word) ? readLoosely(word).filter((code) => !codes.includes(code)) : [];
      return [...simplestFirst(found), ...simplestFirst(readingsOf(others))];
    }
    return readOldSpelling(word);
  }

  function find(word) {
    for (const codes of candidates(word)) {
      const found = words.filter((w) => codes.includes(w.code) || codes.includes(citation(w)));
      if (found.length) return found;
    }
    return [];
  }

  /** Dictionary entries for a word, verb stem or infinitive. */
  const lookup = (word) => {
    const all = find(word), main = all.filter((w) => !w.lemma);
    return (main.length ? main : all).map(describe);
  };

  function inflect(entries, tags) {
    const wanted = [...tags].sort().join(" ");
    // The grammar has loops, so only follow suffixes that were asked for.
    const count = (list, tag) => list.filter((t) => t === tag).length;
    const asked = (_, used) => used.every((t) => count(used, t) <= count(tags, t));
    const forms = new Set();
    for (const entry of entries) {
      for (const hit of walk(startOf(entry), stateOf(entry), entry.tags ?? [], [], asked)) {
        if ([...hit.tags].sort().join(" ") === wanted) forms.add(decode(hit.text));
      }
    }
    return [...forms];
  }

  /** The forms of a verb carrying exactly these tags, e.g. conjugate("كەلمەك", ["past", "1sg"]). */
  const conjugate = (word, tags) => inflect(find(word).filter((w) => w.pos === "verb"), tags);

  /** The same for everything that is not a verb, e.g. decline("بالا", ["plural", "dative"]). */
  const decline = (word, tags) => inflect(find(word).filter((w) => w.pos !== "verb"), tags);

  /** "To go" and "a house" are found as "go" and "house". */
  const bare = (english) =>
    english.replaceAll("İ", "i").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim().replace(/^(to|a|an|the) /, "");

  const englishEndings = grammar.english.endings.map(([find, put]) => [new RegExp(find, "u"), put]);
  const partsOf = (meanings) =>
    (meanings ?? []).flatMap((m) => m.replace(/\([^)]*\)/g, " ").split(/[,;/]/)).map(bare);
  let meaningParts; // made by the first search

  /**
   * Entries with an English word or phrase among their meanings. First those that
   * mean just that, main meanings before later ones; then those that mention it,
   * and last those that only have it as an approximate meaning. A form such as
   * "went" or "cities" is looked up as "go" or "city" if nothing means just that.
   */
  function search(english) {
    const wanted = bare(english);
    if (!wanted) return [];
    meaningParts ??= words.filter((w) => !w.lemma && (w.meanings || w.approx))
      .map((word) => ({ word, parts: partsOf(word.meanings), hints: partsOf(word.approx) }));
    const { irregular } = grammar.english;
    const terms = [wanted, ...(Object.hasOwn(irregular, wanted) ? [irregular[wanted]] : []),
      ...englishEndings.map(([find, put]) => wanted.replace(find, put)).filter((term) => term.length > 1)];
    const term = terms.find((t) => meaningParts.some(({ parts }) => parts.includes(t))) ?? wanted;
    // Words that mean it, then words that mention it, then words with only a
    // hint. Within each, common words first; a word's later meanings count less.
    const mean = [], mention = [], hinted = [];
    for (const { word, parts, hints } of meaningParts) {
      const at = parts.indexOf(term), common = word.common ?? 0;
      if (at >= 0) mean.push({ word, common, score: common - 2 * at });
      else if (parts.some((part) => ` ${part} `.includes(` ${term} `))) mention.push({ word, common, score: common });
      else if (hints.includes(term)) hinted.push({ word, common, score: common });
    }
    return [mean, mention, hinted]
      .flatMap((found) => found.sort((a, b) => b.score - a.score || b.common - a.common))
      .map(({ word }) => describe(word));
  }

  return { analyze, analyzeText, lookup, search, conjugate, decline, convert, size: words.length };
}
