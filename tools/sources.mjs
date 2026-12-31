// Readers shared by the lexicon builders.
import { readFileSync, readdirSync } from "node:fs";

export const root = new URL("..", import.meta.url);
export const grammar = JSON.parse(readFileSync(new URL("data/grammar.json", root)));
const toArabic = Object.fromEntries(Object.entries(grammar.alphabet).map(([a, c]) => [c, a]));

export const decode = (code) => [...code].map((ch) => toArabic[ch]).join("");
export function encode(word) {
  const clean = word.normalize("NFKC").replace(/[\u200b-\u200f]/g, "").replace(/ک/g, "ك");
  let out = "";
  for (const ch of clean) {
    if (ch === " " || !(ch in grammar.alphabet)) return null;
    out += grammar.alphabet[ch];
  }
  return out;
}
/**
 * Some source words lack the ئ that goes before a vowel (تەبىەت for تەبىئەت).
 * Gives the right spelling, or null when that word is already listed. Chinese
 * names and words such as يۈەن are really written without it.
 */
export function repair(code, isListed) {
  const fixed = code.replace(/^(?=[aeouöüéi])|(?<=[aeouöüéi])(?=[aeouöüéi])/g, "'");
  if (fixed === code) return code;
  if (isListed(fixed)) return null;
  return /^[^aeouöüéi].*(?:[uü]e|ua|ao)/.test(code) ? code : fixed;
}
/** Plain verb forms that the sources also list as nouns or small words. */
export const verbForms = new Set(JSON.parse(readFileSync(new URL("tools/extra-nouns.json", root))).verbForms);
const { misspelt, inflected } = JSON.parse(readFileSync(new URL("tools/extra-nouns.json", root)));
/**
 * Entries that would hide a common word: ones with no meaning that are only that
 * word misspelt (كوپ for كۆپ), and nouns that are only a form of it (كىشىلەر).
 */
export const hidesAWord = (pos, entry) => (!entry.meanings && misspelt.includes(`${pos}|${entry.stem}`))
  || (pos !== "verb" && inflected.includes(entry.stem));
/** Meanings written by hand for common words the sources leave out. Unchecked by a speaker. */
export const handMeanings = JSON.parse(readFileSync(new URL("tools/hand-meanings.json", root)));
/** The meanings of an entry, with those that the sources missed added by hand, or put right by hand ("instead"). */
/**
 * Shorter meanings: names without their Arabic origin, no full stop, and no long
 * explanation in brackets: "pearl (rounded shelly concretion produced by …)". A place
 * keeps the first words of its explanation.
 */
export function tidy(pos, meaning) {
  let text = meaning.trim()
    .replace(/ from Arabic(?: [^,(]*(?:\([^)]*\))?)?(?=,|$)/, "")
    .replace(/,$/, "")
    .replace(/^(an? (?:fe)?male given name), equivalent to English (\p{L}+).*$/u, "$1 ($2)")
    .replace(/(?<!etc)\.$/, "");
  if (text.length <= 60) return text;
  if (pos === "name") return text.replace(/ \(([^(),;]*)[,;(].*$/, " ($1)");
  const short = text.replace(/ ?\([^()]*(?:\([^()]*\)[^()]*)*\)/g, "").trim();
  return short.length > 2 ? short : text;
}
export const extended = (pos, stem, meanings) => saidOnce([...(handMeanings.instead[`${pos}|${stem}`] ?? meanings.map((m) => tidy(pos, m))), ...(handMeanings.also[`${pos}|${stem}`] ?? [])]);
/** Leaves out what an earlier meaning says already: "car, automobile" and "car, vehicle" give "car, automobile" and "vehicle". */
export function saidOnce(meanings) {
  const said = new Set();
  return meanings.flatMap((meaning) => {
    const left = (meaning.includes("(") ? [meaning] : meaning.split(", ")).filter((part) => !said.has(part.toLowerCase()));
    for (const part of left) said.add(part.toLowerCase());
    if (meaning.startsWith("to ") && left.length && !left[0].startsWith("to ")) left[0] = `to ${left[0]}`;
    return left.length ? [left.join(", ")] : [];
  });
}
/** Pairs with a hyphen: ئاتا-ئانا. The last word decides the endings, unless it is no entry of that class. */
export const pairs = (list) =>
  JSON.parse(readFileSync(new URL("phrases.json", import.meta.url))).pair.map(([first, last, meanings, pos = "noun", harmony]) => {
    const { short, ...base } = list.find((entry) => entry.stem === last && entry.pos === pos)
      ?? { harmony: harmony ?? (/[ەۆۈ][^اوۇۆۈە]*$/.test(last) ? "front" : "back") };
    return { ...base, ...(short ? { short: `${first}-${short}` } : {}), stem: `${first}-${last}`, pos, meanings: byHand(pos, `${first}-${last}`, meanings) };
  });
/** The meanings of a phrase or pair, with those added or put right by hand. */
const byHand = (pos, stem, meanings) => {
  const key = `${pos}|${stem}`;
  return handMeanings.also[key] || handMeanings.instead[key] ? extended(pos, stem, meanings) : meanings;
};
/** Stops the build when a meaning written by hand belongs to no entry, so that none is lost unseen. */
export function checkHandMeanings(list, ...classes) {
  const known = new Set(list.map((entry) => `${entry.pos ?? "verb"}|${entry.stem}`));
  const lost = ["also", "instead"].flatMap((part) => Object.keys(handMeanings[part]))
    .filter((key) => classes.includes(key.split("|")[0]) && !known.has(key));
  if (lost.length) throw new Error(`No entry for these meanings in hand-meanings.json: ${lost.join(", ")}`);
}
/** Two-word entries of a class, made from the entry of their last word: ياردەم قىل from قىل. */
export const phrases = (pos, list) =>
  JSON.parse(readFileSync(new URL("phrases.json", import.meta.url)))[pos].map(([first, last, meanings, as = pos, harmony]) => {
    const base = list.find((entry) => entry.stem === last && (entry.pos ?? "verb") === as);
    // The last word of كالا گۆشى "beef" has its ending already, so it is no entry.
    if (!base && pos === "noun") return { stem: `${first} ${last}`, pos: as, harmony: harmony ?? (/[ەۆۈ][^اوۇۆۈە]*$/.test(last) ? "front" : "back"), meanings: byHand(as, `${first} ${last}`, meanings) };
    if (!base) throw new Error(`no ${pos} ${last}`);
    // بوش ۋاقىت keeps its first word when ۋاقىت loses a vowel: بوش ۋاقتى.
    const short = base.short && { short: `${first} ${base.short}` };
    return { ...base, ...short, stem: `${first} ${last}`, meanings: byHand(as, `${first} ${last}`, meanings) };
  });
const common = JSON.parse(readFileSync(new URL("common.json", import.meta.url)));
/** Where the counts mislead: of two words spelt alike they know only one. */
const commonByHand = JSON.parse(readFileSync(new URL("common-by-hand.json", import.meta.url)));
/** Somebody's name is common only in the novel about them. */
const isPerson = (entry) => entry.pos === "name" && /(?:personal|given|(?:wo)?man's|sur)(?: name|name)|^an? (?:wo)?man's name/.test(entry.meanings?.[0] ?? "");
/** Adds how common an entry is, from 1 to 8. Two-word entries are not counted, so they get a middling 4. */
export const withCommon = (entry, pos = entry.pos) => {
  const counted = /[ -]/.test(entry.stem) ? 4 : commonByHand[`${pos}|${entry.stem}`] ?? common[`${pos}|${entry.stem}`];
  const level = counted && isPerson({ ...entry, pos }) ? Math.min(counted, 4) : counted;
  return level && !entry.lemma ? { ...entry, common: level } : entry;
};
export const lines = (path) => readFileSync(path, "utf8").split("\n");

/** Words the treebank tags with one of these word classes. */
export function treebankWords(path, ...classes) {
  const seen = new Set();
  for (const line of lines(path)) {
    const cols = line.split("\t");
    if (classes.includes(cols[3])) seen.add(encode(cols[1]));
  }
  return seen;
}

/**
 * The words in the printed dictionaries' headword lists (CC BY 4.0,
 * https://github.com/UyghurReferenceTexts/uyghur-headword-lists).
 *   heads: code → how many of the 2009 and 2011 dictionaries list it
 *   stems: verb stems of the 2009 dictionary
 *   infinitives: every infinitive in any of the lists, older ones too
 *   modern: those of them that the 2009 dictionary lists
 */
export function headwords(folder) {
  const heads = new Map(), stems = new Set(), infinitives = new Set(), modern = new Set();
  const listedIn = new Map();
  for (const file of readdirSync(folder).filter((f) => f.endsWith("_headwords.tsv")).sort()) {
    const year = file.match(/\d{4}s?/)[0];
    for (const line of lines(`${folder}/${file}`).slice(1)) {
      const [, entry, type] = line.split("\t");
      const code = entry && encode(entry.trim().replace(/[¹²³⁴⁵]+$/, ""));
      if (!code) continue;
      if (/(maq|mek)$/.test(code)) infinitives.add(code);
      if (year === "1990s") continue; // older than today's spelling
      if (year === "2009" && type === "headword" && /(maq|mek)$/.test(code)) modern.add(code);
      if (type === "verb_stem") stems.add(code);
      if (type === "headword" && !/(maq|mek)$/.test(code)) listedIn.set(code, (listedIn.get(code) ?? new Set()).add(year));
    }
  }
  for (const [code, years] of listedIn) heads.set(code, years.size);
  return { heads, stems, infinitives, modern };
}

/** Word classes the treebank's TRAINING part gives each dictionary form. */
export function treebankClasses(path) {
  const found = new Map();
  for (const line of lines(path)) {
    const cols = line.split("\t");
    const code = cols[2] && cols[2] !== "_" && encode(cols[2]);
    if (!code) continue;
    const counts = found.get(code) ?? found.set(code, {}).get(code);
    counts[cols[3]] = (counts[cols[3]] ?? 0) + 1;
  }
  return found;
}
