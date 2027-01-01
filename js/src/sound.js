// Sound rules for joining an ending to a word. Everything works on one-letter codes.
//
// How "form" is written in endings.json. Small letters stand for themselves.
//   A  a or e, by harmony          U  u or ü, by harmony
//   I  i, but u or ü after a rounded vowel
//   Q  q or k, by harmony          D  d, but t after a voiceless consonant
//   G  ğ or g by harmony, but q or k after a voiceless consonant, ğ or g
//   H  ğ, but q after a voiceless consonant (never g or k)
//   Y  i after a consonant, y after a vowel        (kél-i-du, oyna-y-du)
//   Z  A after a consonant, y after a vowel        (kél-e-tti, oyna-y-tti)
//   (x) at the start: a vowel used only after a consonant, or a consonant used
//       only after a vowel: (I)p, (s)i, (y)AlA
//
// Other fields of an arc:
//   poss     a possessive ending: takes the short stem, and y after u, o, ü, ö
//   long     after de- "say" and ye- "eat" a linking vowel stays: dé-yi-š
//   keep     "open": a last a/e stays (oyna-wat); "closed": the a/e before a last
//            consonant stays (barğan-idi)
//   raise    a last a/e becomes i even before two consonants (yetti-nci)
//   root     an auxiliary verb starts at the first w and counts as a new word
//   drop     the l of kel-, al- and a few other verbs is lost (kep-tu)
//   hold     from here on the last a/e stays; only for words in -iye
//   harmony  "front" or "back" for the endings that follow
//   voice    n, l, t, dur, ur or guz: which stems take this passive or causative

const VOWELS = new Set("aeouöüéi");
const ROUNDED = "ouöü";
const VOICELESS = "ptkqcšsxfhbd"; // b and d are said p and t at the end of a syllable
const LOSES_L = ["kel", "qal", "'al", "bol", "qil", "wal", "sal"];

const isVowel = (ch) => VOWELS.has(ch);
const lastOf = (text) => text.charAt(text.length - 1);
const beforeLast = (text) => text.charAt(text.length - 2);

function countVowels(text) {
  let n = 0;
  for (const ch of text) if (isVowel(ch)) n++;
  return n;
}

function lastVowel(text) {
  for (let i = text.length - 1; i >= 0; i--) if (isVowel(text[i])) return text[i];
  return "";
}

const rootOf = (state) => state.text.slice(state.root);
const isShort = (state) => countVowels(rootOf(state)) === 1;
/** de- "say" and ye- "eat", which the lexicon may write with e or é. */
const isSayOrEat = (state) => state.pos === "verb" && isShort(state) && "eé".includes(lastOf(state.text));
/** su "water" becomes süy- before a possessive. */
const isWater = (state) => state.pos === "noun" && isShort(state) && lastOf(state.text) === "u";

export function stemState(code, harmony, fixed = false, shortCode = null, pos = "verb", root = 0) {
  return {
    text: code, front: harmony === "front", fixed: Boolean(fixed), short: shortCode, pos,
    root: Math.max(root, code.lastIndexOf(" ") + 1),
  };
}

/** One letter of a form as it sounds after the text so far. */
function soundOf(ch, before, front) {
  const last = lastOf(before);
  const voiceless = last !== "" && VOICELESS.includes(last);
  switch (ch) {
    case "A": return front ? "e" : "a";
    case "U": return front ? "ü" : "u";
    case "I": {
      const vowel = lastVowel(before);
      if (vowel === "" || !ROUNDED.includes(vowel)) return "i";
      return front ? "ü" : "u";
    }
    case "Q": return front ? "k" : "q";
    case "D": return voiceless ? "t" : "d";
    case "H": return voiceless ? "q" : "ğ";
    case "G":
      if (voiceless || last === "ğ" || last === "g") return front && last !== "q" ? "k" : "q";
      return front ? "g" : "ğ";
    case "Y": return isVowel(last) ? "y" : "i";
    case "Z": return isVowel(last) ? "y" : front ? "e" : "a";
    default: return ch;
  }
}

/** The ending as it sounds after text. */
function spell(form, text, front, arc, sayOrEat) {
  let out = "", at = 0;
  if (form[0] === "(") {
    const link = form[1], afterVowel = isVowel(lastOf(text));
    at = 3;
    if ("AIUi".includes(link)) {
      const last = lastOf(text);
      const roundPossessive = arc.poss && last !== "" && ROUNDED.includes(last);
      if (!afterVowel) out = soundOf(link, text, front);
      else if (roundPossessive || (arc.long && sayOrEat)) out = "y" + soundOf(link, text, front);
    } else if (afterVowel) out = link;
  }
  for (; at < form.length; at++) out += soundOf(form[at], text + out, front);
  return out;
}

export function attach(state, arc) {
  const form = arc.form;
  if (form === "") return arc.hold ? { ...state, fixed: true } : state;

  let { text, front, fixed } = state;
  if (arc.poss && state.short) {
    text = state.short;
    front = front || text.includes("ü") || text.includes("ö");
  } else if (arc.poss && isWater(state)) {
    text = text.slice(0, -1) + "üy";
    front = true;
  }
  if (arc.drop) text = text.slice(0, -1);

  const sayOrEat = isSayOrEat(state);
  const ending = spell(form, text, front, arc, sayOrEat);
  text = weaken(text, ending, state, arc, fixed, sayOrEat);

  return {
    text: text + ending,
    front: arc.harmony ? arc.harmony === "front" : front,
    // Only the last a/e of the stem itself is protected, not that of an ending.
    fixed: fixed && countVowels(ending) === 0,
    short: null,
    pos: state.pos,
    root: arc.root ? text.length + ending.indexOf("w") : state.root,
  };
}

/** a and e weaken when the ending leaves them in an open syllable: bala → bali-lar, baš → béš-i. */
function weaken(text, ending, state, arc, fixed, sayOrEat) {
  const last = lastOf(text), first = ending.charAt(0);
  const opens = !isVowel(first) && isVowel(ending.charAt(1));
  if (sayOrEat) return text.slice(0, -1) + (opens && arc.keep !== "open" ? "é" : "e");
  if (fixed || arc.drop) return text;

  const short = countVowels(text.slice(state.root)) === 1;
  if (last === "a" || last === "e") {
    if (short || arc.keep === "open" || !(opens || arc.raise)) return text;
    return text.slice(0, -1) + "i";
  }
  const vowel = beforeLast(text);
  if (isVowel(last) || !(vowel === "a" || vowel === "e") || !isVowel(first) || arc.keep === "closed") return text;
  if (!short) return text.slice(0, -2) + "i" + last;
  // In a short word e always weakens, a only before i, and not in the present: bar-idu.
  if (vowel === "e" || (first === "i" && arc.form[0] !== "Y")) return text.slice(0, -2) + "é" + last;
  return text;
}

export function allowed(state, arc) {
  if (arc.drop && !LOSES_L.includes(rootOf(state))) return false;
  if (arc.hold && (state.fixed || !state.text.endsWith("iye"))) return false;
  const last = lastOf(state.text), afterVowel = isVowel(last);
  if (arc.after === "C" && afterVowel) return false;
  if (arc.after === "V" && !afterVowel) return false;
  if (arc.after?.length > 1 && !state.text.endsWith(arc.after)) return false;
  if (!arc.voice) return true;

  const short = isShort(state);
  // -n- after l (él-in, bašla-n), -l- after the rest (yéz-il, oqu-l).
  const nearL = last === "l" || (afterVowel && beforeLast(state.text) === "l");
  const takesT = afterVowel ? !isSayOrEat(state) : !short && (last === "r" || last === "y");
  switch (arc.voice) {
    case "n": return nearL;
    case "l": return !nearL;
    case "t": return takesT;
    case "dur": return !afterVowel && !takesT;
    case "ur": return short && (last === "c" || last === "š");
    case "guz": return isSayOrEat(state) || (!afterVowel && (short || last === "t" || last === "r")); // qarat-quz, qaytur-ğuz
    default: return false;
  }
}

/** What each symbol can begin with. An a or e may still weaken to i or é. */
const SOUNDS = { A: "aeié", a: "aeié", e: "aeié", U: "uü", I: "iuü", Q: "qk", D: "dt", H: "ğq", G: "ğgqk" };

/** The letters a form can begin with after a consonant and after a vowel; null if it may add nothing. */
export function firstLetters(form) {
  const after = (vowel) => {
    let at = 0, first = "";
    if (form[0] === "(") {
      const linksVowels = "AIUi".includes(form[1]);
      if (linksVowels !== vowel) return SOUNDS[form[1]] ?? form[1];
      if (linksVowels) first = "y"; // dé-yi-š, su-yu-m
      at = 3;
    }
    const ch = form[at];
    if (ch === undefined) return null;
    if (ch === "Y") return first + (vowel ? "y" : "i");
    if (ch === "Z") return first + (vowel ? "y" : SOUNDS.A);
    return first + (SOUNDS[ch] ?? ch);
  };
  return { consonant: after(false), vowel: after(true) };
}

/** The letters that each place of a form can hold, after a linking letter if it has one. */
const placesOf = (form) => [...form].map((ch) => SOUNDS[ch] ?? { Y: "yi", Z: "yaeié" }[ch] ?? ch);

/** The same for a whole ending, after a consonant and after a vowel. */
export function allLetters(form, root) {
  const places = (vowel) => {
    if (form[0] !== "(") return placesOf(form);
    const linksVowels = "AIUi".includes(form[1]);
    return placesOf(linksVowels !== vowel ? form[1] + form.slice(3) : form.slice(3));
  };
  // The l of -wal- is lost in some forms.
  const kept = (all) => (root && all.at(-1) === "l" ? all.slice(0, -1) : all);
  return { consonant: kept(places(false)), vowel: kept(places(true)), linked: form[0] === "(" && "AIUi".includes(form[1]) };
}

/** As mayFollow, but for every letter of the ending: can it stand at the start of one of these? */
export function mayFit(state, arc, rests) {
  const last = lastOf(state.text);
  if (arc.drop || (arc.poss && (state.short || last === "u"))) return true;
  const vowel = isVowel(last), places = vowel ? arc.letters.vowel : arc.letters.consonant;
  const fits = (rest) => {
    if (vowel && arc.letters.linked && rest[0] === "y") return true; // dé-yi-š
    if (rest.length < places.length) return false;
    for (let i = 0; i < places.length; i++) if (!places[i].includes(rest[i])) return false;
    return true;
  };
  return rests.some(fits);
}

/**
 * A quick look before joining: can the ending begin with a letter that the words being
 * read have next? The passive -l is taken as never lost, unlike the l of kel-: qa-l- does not give qa-ptu.
 */
export function mayFollow(state, arc, next) {
  const { text } = state, last = lastOf(text);
  // These change the length of the stem, so the ending starts somewhere else.
  if (arc.drop || (arc.poss && (state.short || last === "u"))) return true;
  const first = isVowel(last) ? arc.first.vowel : arc.first.consonant;
  if (first === null) return true;
  for (const ch of next) if (first.includes(ch)) return true;
  return false;
}

export function stableStart(state) {
  const { text } = state;
  let end = text.length;
  if (state.short) {
    let same = 0;
    while (same < end && same < state.short.length && text[same] === state.short[same]) same++;
    end = same;
  }
  if (isSayOrEat(state) || isWater(state)) end = Math.min(end, text.length - 1);
  if (!state.fixed) {
    const last = lastOf(text), vowel = beforeLast(text);
    if (last === "a" || last === "e") end = Math.min(end, text.length - 1);
    else if (!isVowel(last) && (vowel === "a" || vowel === "e")) end = Math.min(end, text.length - 2);
  }
  if (state.pos === "verb" && LOSES_L.includes(rootOf(state))) end = Math.min(end, text.length - 1);
  return text.slice(0, end);
}
