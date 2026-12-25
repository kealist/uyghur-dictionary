import grammar from "../../data/grammar.json" with { type: "json" };
import lexicon from "../../data/verbs.json" with { type: "json" };
import { createDictionary } from "./engine.js";

export { createDictionary };
export const { analyze, lookup, conjugate, size } = createDictionary(grammar, lexicon);
