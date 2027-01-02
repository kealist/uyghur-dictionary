import grammar from "../../data/grammar.json" with { type: "json" };
import verbs from "../../data/verbs.json" with { type: "json" };
import functionWords from "../../data/function-words.json" with { type: "json" };
import nouns from "../../data/nouns.json" with { type: "json" };
import { createDictionary } from "./engine.js";

export { createDictionary };

const lexicon = { ...verbs, ...nouns, ...functionWords };

/** The same dictionary with your own meanings added: { stem: ["to ..."] }. */
export const withMeanings = (extra) => createDictionary(grammar, lexicon, extra);

export const { analyze, analyzeText, guess, suggest, suggestEnglish, correctEnglish, inFull, lookup, search, browse, conjugate, decline, convert, size } = createDictionary(grammar, lexicon);
