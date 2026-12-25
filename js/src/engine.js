// Uyghur verb engine. All grammar lives in data/grammar.json; this file only
// knows how to join a suffix to a stem. Ports must pass tests/cases.json.

const VOWELS = new Set("aeouöüéi");
const VOICELESS = new Set("ptcxsšfqkh");
const isVowel = (ch) => VOWELS.has(ch);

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

/** Stems such as سېتىۋال end in an old one-syllable verb, which keeps its own vowel rules. */
const COMPOUND = /[aeiuüé]w(al|et|er)$|^'ekel$/;

export function stemState(stem, harmony, fixed = false) {
  return { text: stem, harmony, fixed, single: vowelCount(stem) === 1 || COMPOUND.test(stem) };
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
  const pattern = pickForm(state, arc);
  const back = state.harmony === "back";
  let text = arc.drop ? state.text.slice(0, -arc.drop.length) : state.text;

  if (pattern && !arc.drop && !state.fixed) {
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
    else if (symbol === "D") out = VOICELESS.has(prev) ? "t" : "d";
    else if (symbol === "G") {
      const hard = VOICELESS.has(prev) || prev === "ğ" || prev === "g";
      out = hard ? (back ? "q" : "k") : back ? "ğ" : "g";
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
    single: pattern ? Boolean(arc.compound) : state.single,
  };
}

/** Passive is -n when the stem's last consonant is l, as in ئال → ئېلىن. */
function allowed(state, arc) {
  if (arc.drop) return state.text.endsWith(arc.drop);
  if (!arc.only && !arc.unless) return true;
  const consonant = [...state.text].reverse().find((ch) => !isVowel(ch));
  return arc.only ? consonant === arc.only : consonant !== arc.unless;
}

/** extraMeanings maps a stem to English meanings, used where the lexicon has none. */
export function createDictionary(grammar, lexicon, extraMeanings = {}) {
  const toCode = grammar.alphabet;
  const toArabic = Object.fromEntries(Object.entries(toCode).map(([a, c]) => [c, a]));

  const encode = (word) => {
    const clean = word
      .replace(/[\u200b-\u200f\u202a-\u202e\u2066-\u2069\u0640\ufeff]/g, "")
      .replace(/\u064a\u0654/g, "\u0626")
      .replace(/[\u06a9\ufb50-\ufefe]/g, (ch) => grammar.normalize[ch] ?? ch)
      .trim();
    let out = "";
    for (const ch of clean) {
      if (!(ch in toCode)) return null;
      out += toCode[ch];
    }
    return out;
  };
  const decode = (code) => [...code].map((ch) => toArabic[ch]).join("");
  const latin = (code) => [...code].map((ch) => grammar.latin[ch] ?? ch).join("");

  // Expand "use" links once, so walking the grammar is a plain loop.
  const arcs = {};
  const expand = (name) =>
    (arcs[name] ??= grammar.states[name].flatMap((arc) => (arc.use ? expand(arc.use) : [arc])));
  Object.keys(grammar.states).forEach(expand);

  const verbs = lexicon.verbs.map((verb) => ({
    ...verb,
    meanings: verb.meanings ?? extraMeanings[verb.stem],
    code: encode(verb.stem),
  }));
  const byStart = new Map();
  for (const verb of verbs) {
    const key = stablePart(verb.code);
    if (!byStart.has(key)) byStart.set(key, []);
    byStart.get(key).push(verb);
  }

  const citation = (verb) =>
    attach(stemState(verb.code, verb.harmony, verb.fixed), { form: grammar.citation }).text;

  function* walk(state, name, tags, parts, keep) {
    for (const arc of arcs[name]) {
      if (!allowed(state, arc)) continue;
      const next = attach(state, arc);
      const nextTags = [...tags, ...arc.tags, ...(arc.add ?? [])];
      if (!keep(next.text, nextTags)) continue;
      const nextParts = arc.form === "" ? parts : [...parts, next.text];
      if (arc.final) yield { text: next.text, tags: nextTags, steps: nextParts };
      else yield* walk(next, arc.to, nextTags, nextParts, keep);
    }
  }

  const describe = (verb) => {
    const code = citation(verb);
    return {
      lemma: decode(code),
      latin: latin(code),
      stem: verb.stem,
      meanings: verb.meanings ?? [],
      // Reached through a Turkish translation, so only a hint.
      approximateMeanings: verb.approx ?? [],
      turkish: verb.turkish ?? null,
    };
  };

  /** Where the harmony of a stem is only a guess, try both; a final a/e follows it. */
  const harmonyOptions = (verb) => {
    if (!verb.harmonyGuessed) return [verb];
    return ["front", "back"].map((harmony) => {
      const code = verb.code.replace(/[ae]$/, harmony === "back" ? "a" : "e");
      return { ...verb, harmony, code, stem: decode(code) };
    });
  };

  /** Every reading of a conjugated verb, simplest first. */
  function analyze(word) {
    const target = encode(word);
    if (!target) return [];
    const found = new Map();
    const keep = (text) => target.startsWith(stablePart(text));
    for (let end = 1; end <= target.length; end++) {
      for (const verb of byStart.get(target.slice(0, end)) ?? []) {
        for (const option of harmonyOptions(verb)) {
          const start = stemState(option.code, option.harmony, option.fixed);
          for (const hit of walk(start, grammar.start, [], [option.code], keep)) {
            if (hit.text !== target) continue;
            const key = `${option.stem}|${hit.tags.join(" ")}`;
            if (found.has(key)) continue;
            found.set(key, {
              ...describe(option),
              tags: hit.tags,
              steps: hit.steps.map(decode),
            });
          }
        }
      }
    }
    return [...found.values()].sort(
      (a, b) => a.steps.length - b.steps.length || b.meanings.length - a.meanings.length,
    );
  }

  function find(word) {
    const code = encode(word);
    if (!code) return [];
    return verbs.filter((verb) => verb.code === code || citation(verb) === code);
  }

  /** Dictionary entries for a stem or an infinitive. */
  const lookup = (word) => find(word).map(describe);

  /** The form of a verb carrying exactly these tags, e.g. conjugate("كەلمەك", ["past", "1sg"]). */
  function conjugate(word, tags) {
    const wanted = [...tags].sort().join(" ");
    // The grammar has loops, so only follow suffixes that were asked for.
    const count = (list, tag) => list.filter((t) => t === tag).length;
    const asked = (_, used) => used.every((t) => count(used, t) <= count(tags, t));
    const forms = new Set();
    for (const verb of find(word)) {
      for (const hit of walk(stemState(verb.code, verb.harmony, verb.fixed), grammar.start, [], [], asked)) {
        if ([...hit.tags].sort().join(" ") === wanted) forms.add(decode(hit.text));
      }
    }
    return [...forms];
  }

  return { analyze, lookup, conjugate, size: verbs.length };
}
