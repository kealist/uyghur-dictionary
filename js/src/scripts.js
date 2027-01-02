// Reads and writes Uyghur in its different scripts. The letter tables are in
// data/grammar.json under "scripts"; everything goes through the internal code.

const INVISIBLE = /[\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069\u00ad\u0640\ufeff]/g;
const WORD = /[\p{L}\p{M}]+(?:['’ʼ‘`][\p{L}\p{M}]+)*/gu;
/** Persian keyboards have one letter for ي and ى: beside a vowel it is ي. */
const PERSIAN_YEH = /(?<=[اەېىوۇۆۈ])\u06cc|\u06cc(?=[اەېىوۇۆۈ])/gu;
const EDGES = /^[^\p{L}\p{M}\p{N}]+|[^\p{L}\p{M}\p{N}]+$/gu;
/** Drops quotation marks and other punctuation around a word. */
export const trim = (word) => word.replace(EDGES, "");
const VOWELS = new Set("aeouöüéi");
const isVowel = (ch) => VOWELS.has(ch);

export function createScripts(grammar) {
  const toCode = grammar.alphabet;
  const toArabic = Object.fromEntries(Object.entries(toCode).map(([a, c]) => [c, a]));
  const { scripts, yengiLetters, loose, typed } = grammar;

  /** Letter by letter; null if something in the word is not a plain letter or a single space. */
  function encodePlain(word) {
    let out = "";
    for (const ch of word) {
      if (!Object.hasOwn(toCode, ch) || (ch === " " && (out === "" || out.endsWith(" ")))) return null;
      out += toCode[ch];
    }
    return out.endsWith(" ") ? null : out;
  }

  /** Arabic script to code, or null if a letter is not Uyghur. */
  function encode(word) {
    const plain = encodePlain(word);
    if (plain !== null) return plain;
    const clean = word
      .replace(INVISIBLE, "")
      .replace(/\u064a\u0654/g, "\u0626")
      .replace(/['’ʼ‘`](?=\u0626)/g, "") // رە‘ئىسى
      .replace(PERSIAN_YEH, "ي")
      .replaceAll("\u06cc", "ى")
      .replace(/[\u06a7\u06a9\ufb50-\ufefe]/g, (ch) => grammar.normalize[ch] ?? ch)
      .replace(/\s+/g, " ")
      .trim();
    return encodePlain(clean);
  }
  const decode = (code) => [...code].map((ch) => toArabic[ch]).join("");

  /** Replaces the longest listed run at each point; null if something is not listed. */
  function translate(text, table) {
    let out = "";
    for (let at = 0; at < text.length; ) {
      let size = Math.min(3, text.length - at);
      while (size && !Object.hasOwn(table, text.slice(at, at + size))) size--;
      if (!size) return null;
      out += table[text.slice(at, at + size)];
      at += size;
    }
    return out;
  }
  const lower = (word) => word.replace(INVISIBLE, "").replaceAll("İ", "i").toLowerCase().replace(/\s+/g, " ").trim();

  /** What a Latin or Cyrillic spelling can stand for, likeliest first. */
  function read(word, script) {
    let code = translate(word, scripts[script].read);
    if (!code) return [];
    // Arabic script writes ئ before a vowel that starts a word; elsewhere the
    // apostrophe only counts before a vowel (sa'et), not when it splits n'g.
    code = [...code].filter((ch, i) => ch !== "'" || isVowel(code[i + 1] ?? "")).join("");
    if (isVowel(code[0])) code = `'${code}`;
    const split = [...code].map((ch, i) => (i && isVowel(ch) && (code[i - 1] === " " || isVowel(code[i - 1])) ? `'${ch}` : ch)).join("");
    return split === code ? [code] : [split, code];
  }

  /** The same with some letters also standing for others; nothing if that makes more than `most` spellings. */
  function readWith(word, script, others, most) {
    return read(word, script).flatMap((code) => {
      let all = [""];
      for (const ch of code) {
        const choices = others[ch] ?? [ch];
        all = all.flatMap((start) => choices.map((c) => start + c));
        if (all.length > most) return [];
      }
      return all;
    });
  }

  /** With o, u and e also standing for ö, ü and é, as typed without accents. */
  const readLoosely = (word) => readWith(word, "latin", loose, 256);

  /**
   * Groups of codes for a word typed on a keyboard that lacks some letters of its
   * alphabet: bolgan for bolghan, kandak for ⱪandaⱪ, кандак for қандақ.
   */
  function* asTyped(text) {
    const word = lower(trim(text));
    if (/[\u0600-\u06ff\ufb50-\ufefe]/.test(word)) return;
    const cyrillic = /[\u0400-\u052f]/.test(word);
    for (const script of Object.keys(typed)) if ((script === "cyrillic") === cyrillic) yield readWith(word, script, typed[script], 1024);
  }

  const isYengi = (text) => [...text].some((ch) => yengiLetters.includes(ch));

  /**
   * Which Latin alphabet a text is in. One ə settles it for every word, also those
   * that would mean something else alone: qong is چوڭ beside mən. So does a c that
   * is not ch in a text with ş, ç or ğ: there can is جان.
   */
  function latinOf(text) {
    const small = text.toLowerCase();
    return isYengi(small) ? "yengi" : /[çşğ]/.test(small) && /c(?!h)/.test(small) ? "turkish" : "latin";
  }

  /** Spellings that leave out the apostrophe of mes'ul or düshmen'ge. */
  const withApostrophe = (codes) => codes.flatMap((code) => [...code].flatMap((ch, i) => {
    const start = code.slice(0, i), end = code.slice(i + 1);
    if (ch === "ñ" && isVowel(end[0] ?? "")) return [`${start}ng${end}`];
    return i && isVowel(ch) && !isVowel(code[i - 1]) && !"' ".includes(code[i - 1]) ? [`${start}'${ch}${end}`] : [];
  }));

  /** Whether a word is Latin without any accent, so o, u and e may be ö, ü and é. */
  const isPlain = (word) => /^[a-z'’ʼ‘` ]+$/.test(lower(trim(word)));

  /** The same, or Cyrillic with only the letters of a Russian keyboard. */
  const isBare = (word) => isPlain(word) || /^[а-яё ]+$/.test(lower(trim(word)));

  /** Groups of possible codes for a word in any script; try each group in turn. */
  function* candidates(text) {
    const word = trim(text);
    if (/[\u0600-\u06ff\ufb50-\ufefe]/.test(word)) {
      const code = encode(word);
      if (code) yield [code];
      return;
    }
    const plain = lower(word);
    if (/[\u0400-\u052f]/.test(plain)) {
      yield read(plain, "cyrillic");
      yield withApostrophe(read(plain, "cyrillic"));
      return;
    }
    if (isYengi(plain)) yield read(plain, "yengi");
    yield read(plain, "latin");
    yield read(plain, "turkish");
    yield read(plain, "common");
    if (!isYengi(plain)) yield read(plain, "yengi");
    yield readLoosely(plain);
    yield withApostrophe(read(plain, "latin"));
  }

  // A b, d or g that ends a word is said p, t or k: كىتاب is /kitɑp/.
  const spoken = (code) => code.replace(/[bdg](?= |$)/g, (ch) => ({ b: "p", d: "t", g: "k" })[ch]);

  /** Code to a script: arabic, latin, yengi, turkish, cyrillic or ipa. Only ipa shows a hamza that starts a word. */
  const write = (code, script) =>
    script === "arabic" ? decode(code)
    : translate(script === "ipa" ? spoken(code) : code.replace(/(^| )'/g, "$1"), scripts[script].write);

  /**
   * Rewrites a text in another script. The script it is in is worked out from
   * its letters unless you name it; words that do not fit are left alone.
   * `spell` may give the Arabic spelling of a word, or null to go by its letters.
   */
  function convert(text, to, from, spell) {
    if (to !== "arabic" && !scripts[to]?.write) throw new Error(`unknown script: ${to}`);
    if (from && from !== "arabic" && !scripts[from]?.read) throw new Error(`unknown script: ${from}`);
    const latin = latinOf(text);
    const out = text.replace(WORD, (word) => {
      const script = from ??
        (/[\u0600-\u06ff\ufb50-\ufefe]/.test(word) ? "arabic" : /[\u0400-\u052f]/.test(word) ? "cyrillic" : latin);
      const spelt = script === "arabic" ? null : spell?.(word, script);
      const code = script === "arabic" || spelt ? encode(spelt ?? word) : read(lower(word), script)[0];
      const written = code && write(code, to);
      if (!written) return word;
      const first = word[0];
      return to === "ipa" || first === first.toLowerCase() ? written : written[0].toUpperCase() + written.slice(1);
    });
    return to === "arabic"
      ? out.replace(/[,;?](?!\d)/g, (ch) => ({ ",": "،", ";": "؛", "?": "؟" })[ch])
      : out.replace(/[،؛؟]/g, (ch) => ({ "،": ",", "؛": ";", "؟": "?" })[ch]);
  }

  return { encode, decode, candidates, asTyped, latinOf, isPlain, isBare, readLoosely: (word) => readLoosely(lower(trim(word))), write, convert };
}
