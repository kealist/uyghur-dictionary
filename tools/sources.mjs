// Readers shared by the lexicon builders.
import { createReadStream, readFileSync } from "node:fs";
import { createInterface } from "node:readline";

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
/** Meanings written by hand for common words the sources leave out. Unchecked by a speaker. */
export const handMeanings = JSON.parse(readFileSync(new URL("tools/hand-meanings.json", root)));
/** The meanings of an entry, with those that the sources missed added by hand. */
export const extended = (pos, stem, meanings) => [...new Set([...meanings, ...(handMeanings.also[`${pos}|${stem}`] ?? [])])];
/** Words that the Turkish route gives a wrong meaning: رەڭگى is "its colour". */
export const wrongHints = new Set(handMeanings.wrongHints);
/** Two-word entries of a class, made from the entry of their last word: ياردەم قىل from قىل. */
export const phrases = (pos, list) =>
  JSON.parse(readFileSync(new URL("phrases.json", import.meta.url)))[pos].map(([first, last, meanings]) => {
    const base = list.find((entry) => entry.stem === last && (entry.pos ?? "verb") === pos);
    if (!base) throw new Error(`no ${pos} ${last}`);
    const { turkish, approx, ...rest } = base;
    return { ...rest, stem: `${first} ${last}`, meanings };
  });
const common = JSON.parse(readFileSync(new URL("common.json", import.meta.url)));
/** Adds how common an entry is, from 1 to 8. Two-word entries are not counted, so they get a middling 4. */
export const withCommon = (entry, pos = entry.pos) => {
  const level = entry.stem.includes(" ") ? 4 : common[`${pos}|${entry.stem}`];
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

/** Turkish translations from the Apertium dictionary, by Uyghur word. */
export function turkishWords(path, tag) {
  const found = new Map();
  const pattern = new RegExp(
    `^\\s*<e[^>]*><p><l>([^<]+)<s n="${tag}"/>.*<r>((?:[^<]|<b/>)+)<s n="${tag}"/>`);
  for (const line of lines(path)) {
    const m = line.match(pattern);
    const code = m && encode(m[1]);
    if (code && !found.has(code)) found.set(code, m[2].replaceAll("<b/>", " "));
  }
  return found;
}

/** The first two English meanings of each wanted Turkish word. */
export async function turkishMeanings(path, wanted) {
  const meanings = new Map();
  for await (const line of createInterface({ input: createReadStream(path) })) {
    const word = line.match(/"word": ?"([^"]+)"/)?.[1];
    if (!wanted.has(word)) continue;
    const entry = JSON.parse(line);
    if (entry.word !== word || entry.lang_code !== "tr") continue;
    const list = meanings.get(word) ?? [];
    for (const sense of entry.senses) {
      const gloss = sense.glosses?.at(-1);
      if (gloss && !sense.form_of && !sense.alt_of && list.length < 2 && !list.includes(gloss)) list.push(gloss);
    }
    meanings.set(word, list);
  }
  return meanings;
}
