// Settles from printed books how nouns change, by counting their forms.
//   node tools/count-vowels.mjs <counts.json> [...]
// A counts file holds [[word, count], ...]. Updates tools/book-vowels.json:
//   keeps, weakens: nouns seen only with the last a or e kept (ئىلھامى), or only
//                   weakened (خەۋىرى)
//   mostlyKeeps, mostlyWeakens: nouns that books write both ways (ناھىيەسى, ناھىيىسى)
//   nouns:          harmony of nouns whose own vowels do not show it (ئىشىككە)
// Nouns that these books do not settle stay as they were. Run the build tools after it.
import { readFileSync, writeFileSync } from "node:fs";
import { encode, root } from "./sources.mjs";

const counts = new Map();
for (const file of process.argv.slice(2))
  for (const [word, n] of JSON.parse(readFileSync(file, "utf8"))) {
    const code = encode(word.replace(/ی(?=$|[^اەوۇۆۈې])/g, "ى"));
    if (code) counts.set(code, (counts.get(code) ?? 0) + n);
  }
const total = (forms) => forms.reduce((n, form) => n + (counts.get(form) ?? 0), 0);
const isVowel = (ch) => "aeouöüéi".includes(ch);
const { nouns } = JSON.parse(readFileSync(new URL("data/nouns.json", root)));
const codes = new Map(nouns.map((noun) => [encode(noun.stem), noun.stem]).filter(([code]) => code));
const { functionWords } = JSON.parse(readFileSync(new URL("data/function-words.json", root)));
const listed = new Set([...codes.keys(), ...functionWords.map((word) => encode(word.stem))]);

const lists = { keeps: [], weakens: [], mostlyKeeps: [], mostlyWeakens: [] }, harmony = { back: [], front: [] };
for (const [code, stem] of codes) {
  if (![..."aoueöü"].some((vowel) => code.includes(vowel))) {
    const score = (a, g, q) => total([`l${a}r`, `l${a}rni`, `l${a}rniñ`, `l${a}ri`, `l${a}rd${a}`, `${g}${a}`, `${q}${a}`, `d${a}`, `t${a}`,
      `i${g}${a}`, `id${a}`, `im${g}${a}`, `imd${a}`, `si${g}${a}`, `sid${a}`].map((end) => code + end));
    const back = score("a", "ğ", "q"), front = score("e", "g", "k");
    if (back + front >= 2 && Math.max(back, front) >= 0.7 * (back + front)) harmony[back > front ? "back" : "front"].push(stem);
  }
  const open = isVowel(code.at(-1)), at = open ? code.length - 1 : code.length - 2;
  if (!"ae".includes(code[at])) continue;
  const single = [...code].filter(isVowel).length === 1;
  const weak = code.slice(0, at) + (single ? "é" : "i") + code.slice(at + 1);
  // Every word keeps its vowel in بالام, so that says nothing about بالا.
  const link = open ? ["si", "lar", "ler", "lari", "leri", ""] : ["i"];
  const own = open ? [] : ["im", "iñ", "imiz", "um", "uñ", "üm", "üñ"];
  // Only a possessive that another word does not explain: ئالمى is not from ئالم.
  const forms = (body) => [...link, ...own].flatMap((end) => ["", "ni", "niñ", "ğa", "ge", "da", "de", "din"].map((last) => body + end + last))
    .filter((form) => form !== body && !listed.has(form));
  if (listed.has(weak)) continue; // ئادىمى may be from ئادەم or ئادىم
  const kept = total(forms(code)), changed = total(forms(weak)), all = kept + changed;
  if (all < 3) continue;
  const sure = Math.min(kept, changed) < Math.max(2, 0.05 * all);
  lists[(sure ? ["weakens", "keeps"] : ["mostlyWeakens", "mostlyKeeps"])[Number(kept > changed)]].push(stem);
}
const path = new URL("tools/book-vowels.json", root);
const old = JSON.parse(readFileSync(path));
const settled = new Set(Object.values(lists).flat());
const news = Object.fromEntries(Object.entries(lists).map(([name, list]) => [name, list.length]));
for (const name in lists) lists[name].push(...(old[name] ?? []).filter((stem) => !settled.has(stem)));
for (const list of [...Object.values(lists), harmony.back, harmony.front]) list.sort();
writeFileSync(path, JSON.stringify({ verbs: old.verbs, nouns: harmony, ...lists }) + "\n");
console.log({ settledNow: news, back: harmony.back.length, front: harmony.front.length });
