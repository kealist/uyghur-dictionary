import grammar from "../../data/grammar.json" with { type: "json" };
import lexicon from "../../data/verbs.json" with { type: "json" };
import { createDictionary } from "./engine.js";

export { createDictionary };

/** The same dictionary with your own meanings added: { stem: ["to ..."] }. */
export const withMeanings = (extra) => createDictionary(grammar, lexicon, extra);

export const { analyze, lookup, conjugate, size } = createDictionary(grammar, lexicon);
