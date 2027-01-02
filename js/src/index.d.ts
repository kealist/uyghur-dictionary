export type Script = "arabic" | "latin" | "yengi" | "turkish" | "cyrillic";

/** The scripts, or a broad phonetic transcription (IPA), which can only be written. */
export type Target = Script | "ipa";

export type PartOfSpeech =
  | "verb" | "noun" | "name" | "adjective" | "pronoun" | "determiner" | "numeral"
  | "copula" | "conjunction" | "postposition" | "adverb" | "interjection" | "particle";

/** A dictionary entry. */
export interface Entry {
  pos: PartOfSpeech;
  /** The infinitive of a verb or the bare word, in Arabic script; a name that `search` does not know stays in Latin letters. */
  lemma: string;
  /** The same in Latin letters (ULY). */
  latin: string;
  /** A broad phonetic transcription (IPA), worked out from the spelling; empty for a number in digits. */
  ipa: string;
  /** The part endings join to. */
  stem: string;
  /** English meanings; often empty. */
  meanings: string[];
  /** True when the sources do not settle how this word changes, so its forms may be wrong. */
  uncertain: boolean;
}

/** One way to read a conjugated or declined word. */
export interface Reading extends Entry {
  /** What the endings mean, in order; see docs/grammar-labels.md. */
  tags: string[];
  /** The word as it grows, one ending at a time, from the stem. */
  steps: string[];
  /** What each step adds: the tags of its ending, with one list for every step. */
  stepTags: string[][];
  /** In a hyphenated word such as قەلەم-دەپتەرلىرى, the parts before the last (قەلەم). */
  before: string;
}

/** A word of a text, or two words that are one entry. */
export interface TextWord {
  /** The word as written in the text. */
  text: string;
  /** Where it starts in the text. */
  start: number;
  /** Likeliest first; empty if the word is not known. */
  readings: Reading[];
}

export interface Dictionary {
  /** Every reading of a conjugated or declined word in any script, likeliest first. */
  analyze(word: string): Reading[];
  /** The words of a text in order, each with its place and its readings. */
  analyzeText(text: string): TextWord[];
  /**
   * What a word that cannot be read would be if it were a name with endings:
   * كېپلېرنىڭ is "of كېپلېر". Null for a word that can be read, and when no ending is found.
   */
  guess(word: string): Reading | null;
  /**
   * Known words one letter away from a word that cannot be read, or its parts if they were
   * typed as one: ياردەم قىلدى for ياردەمقىلدى. Likeliest first, in Arabic script; at most five unless you say otherwise. Empty for a word that can be read.
   */
  suggest(word: string, most?: number): string[];
  /** Dictionary entries for a word, verb stem or infinitive. */
  lookup(word: string): Entry[];
  /** Entries with an English word or phrase among their meanings, closest first. */
  search(english: string): Entry[];
  /**
   * Known English words for a misspelt one, likeliest first: receive for recieve; at most
   * five unless you say otherwise. Empty for a word that can be found, or for several words.
   */
  suggestEnglish(english: string, most?: number): string[];
  /**
   * An English sentence with its slips put right: "where is my broter" is "where is my brother".
   * Words that are found, names and words that are like no everyday one stay as they are.
   */
  correctEnglish(english: string): string;
  /**
   * An English text as it is typed in a hurry, written in full: "im hungry" is "i am hungry".
   * Any other text is returned as it is. `search` does this by itself.
   */
  inFull(english: string): string;
  /**
   * The words in the order of the Uyghur alphabet, a page at a time: `count` of them
   * (100 unless you say otherwise), after the first `from`. With `pos`, one word class;
   * with `start`, words that begin with it; with `explained`, words that have a meaning;
   * with `common`, words at least that common in books, from 1 (seen now and then) to 8.
   */
  browse(options?: { pos?: PartOfSpeech; start?: string; explained?: boolean; common?: number; from?: number; count?: number }): { total: number; entries: Entry[] };
  /** The forms of a verb with exactly these labels, e.g. `["past", "1sg"]`. */
  conjugate(word: string, tags: readonly string[]): string[];
  /** The same for everything that is not a verb, e.g. `["plural", "dative"]`. */
  decline(word: string, tags: readonly string[]): string[];
  /** Rewrites a text in another script, or in IPA. Name the one it is in when Latin is ambiguous. */
  convert(text: string, to: Target, from?: Script): string;
  /** The number of words. */
  readonly size: number;
}

export const analyze: Dictionary["analyze"];
export const analyzeText: Dictionary["analyzeText"];
export const guess: Dictionary["guess"];
export const suggest: Dictionary["suggest"];
export const lookup: Dictionary["lookup"];
export const search: Dictionary["search"];
export const suggestEnglish: Dictionary["suggestEnglish"];
export const correctEnglish: Dictionary["correctEnglish"];
export const inFull: Dictionary["inFull"];
export const browse: Dictionary["browse"];
export const conjugate: Dictionary["conjugate"];
export const decline: Dictionary["decline"];
export const convert: Dictionary["convert"];
export const size: number;

/** The same dictionary with your own meanings added: `{ stem: ["to ..."] }`. */
export function withMeanings(extra: Readonly<Record<string, readonly string[]>>): Dictionary;

/** Builds a dictionary from other data in the format of this package's `data/` folder. */
export function createDictionary(
  grammar: object,
  lexicon: object,
  extraMeanings?: Readonly<Record<string, readonly string[]>>,
): Dictionary;
