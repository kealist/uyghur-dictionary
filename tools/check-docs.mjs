#!/usr/bin/env node
// Runs every example in README.md and docs/ and compares it with the answer written after "// →".
import { execFile } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { analyze, browse, conjugate, decline } from "../js/src/index.js";

const root = fileURLToPath(new URL("..", import.meta.url));
const read = (path) => readFileSync(join(root, path), "utf8");
const dir = mkdtempSync(join(tmpdir(), "uyghur-docs-"));
// The built examples are only needed while this runs.
process.on("exit", () => rmSync(dir, { recursive: true, force: true }));

/** The guide's examples as one program: imports on top, then a print for each answer. */
function program(files, fence, print) {
  const blocks = [...[files].flat().map(read).join("\n").matchAll(/```(\w+)\n([\s\S]*?)```/g)]
    .filter(([, lang, code]) => lang === fence && !code.includes("package:flutter")).flatMap(([, , code]) => code.split("\n"));
  const isImport = (line) => /^(import|using) /.test(line);
  const expected = [];
  const body = blocks.filter((line) => !isImport(line)).map((line) => {
    const [, code, answer] = line.match(/^(.*); \/\/ → (.*)$/) ?? [];
    if (!code) return line;
    expected.push([code, answer]);
    return print(code);
  });
  return { imports: [...new Set(blocks.filter(isImport))].join("\n"), body: body.join("\n"), expected };
}

const run = promisify(execFile);
async function javascript(file) {
  const p = program(file, "js", (code) => `console.log(JSON.stringify(${code}));`);
  const path = join(dir, `${file.replace(/\W/g, "-")}.mjs`);
  writeFileSync(path, `${p.imports.replaceAll("uyghur-dictionary", new URL("../js/src/index.js", import.meta.url).href)}\n${p.body}`);
  return [p, await run("node", [path])];
}
const guides = {
  readme: () => javascript("README.md"),
  javascript: () => javascript("docs/javascript.md"),
  async dart() {
    const p = program(["docs/dart.md", "README.md"], "dart", (code) => `print(jsonEncode(${code}));`);
    const path = join(dir, "docs.dart");
    writeFileSync(path, `import 'dart:convert';\n${p.imports}\nvoid main() {\n${p.body}\n}\n`);
    return [p, await run("dart", [`--packages=${join(root, "dart/.dart_tool/package_config.json")}`, path])];
  },
  async csharp() {
    const p = program(["docs/csharp.md", "README.md"], "csharp", (code) => `Show(${code});`);
    writeFileSync(join(dir, "docs.csproj"), `<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><OutputType>Exe</OutputType><TargetFramework>net8.0</TargetFramework><RollForward>Major</RollForward><ImplicitUsings>enable</ImplicitUsings></PropertyGroup>
<ItemGroup><ProjectReference Include="${join(root, "dotnet/UyghurDictionary/UyghurDictionary.csproj")}" /></ItemGroup></Project>`);
    writeFileSync(join(dir, "Program.cs"), `using System.Text.Encodings.Web;\nusing System.Text.Json;\n${p.imports}
Console.OutputEncoding = System.Text.Encoding.UTF8;
void Show(object value) => Console.WriteLine(JsonSerializer.Serialize(value, new JsonSerializerOptions { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping }));
${p.body}`);
    return [p, await run("dotnet", ["run", "--project", dir])];
  },
};

let failed = 0;
const fail = (text) => { failed++; console.log(`✖ ${text}`); };
await Promise.all(Object.entries(guides).map(async ([name, guide]) => {
  try {
    const [{ expected }, { stdout }] = await guide();
    const answers = stdout.trim().split(/\r?\n/);
    if (!expected.length || answers.length !== expected.length) fail(`${name}: ${answers.length} answers for ${expected.length} examples`);
    expected.forEach(([code, answer], i) => { if (answers[i] !== answer) fail(`${name}: ${code} gives ${answers[i]}, not ${answer}`); });
    console.log(`${name}: ${expected.length} examples`);
  } catch (error) { fail(`${name}: ${error.stdout ?? ""}${error.message}`); }
}));

// Every label the data uses must be described, and every example in the table must be right.
const labels = read("docs/grammar-labels.md").split("\n").filter((line) => line.startsWith("| `")).map((line) => line.split("|").map((cell) => cell.trim()));
const described = new Set(labels.map((cells) => cells[1].replaceAll("`", "")));
const used = new Set(["grammar", "verbs", "nouns", "function-words"].flatMap((file) => {
  const found = [];
  JSON.parse(read(`data/${file}.json`), (key, value) => { if ((key === "tags" || key === "add") && Array.isArray(value)) found.push(...value); return value; });
  return found;
}));
for (const label of used) if (!described.has(label)) fail(`label ${label} is not described`);
const words = ["ئالىم", "كەلمەك", "يازماق", "بالا", "كىتاب", "ياخشى", "ئۈچ", "يۈز"];
for (const [, label, , tags, example] of labels.filter((cells) => cells.length > 5)) {
  const list = tags.replaceAll("`", "").split(" ");
  // A label that is in no table of endings, such as no-sooner, is only ever read.
  const holds = used.has(label) ? words.some((word) => [...conjugate(word, list), ...decline(word, list)].includes(example))
    : analyze(example).some((r) => r.tags.join(" ") === list.join(" "));
  if (!holds) fail(`${label}: ${example} is not a form with ${list}`);
}
const entries = browse({ count: 1e6 }).entries;
const [, bare, all] = read("README.md").match(/Some ([\d,]+) of the ([\d,]+) entries have no English/) ?? [];
for (const [said, count] of [[bare, entries.filter((e) => !e.meanings.length).length], [all, entries.length]]) {
  if (!said || Math.abs(Number(said.replace(",", "")) - count) > 500) fail(`README.md says ${said} entries, there are ${count}`);
}
if (!read("dart/LICENSE").endsWith(read("NOTICE.md")) || read("dart/LICENSE-DATA") !== read("LICENSE-DATA")) fail("run node tools/sync-data.mjs to update the licences in dart/");
const dartData = read("dart/lib/src/data.g.dart");
for (const file of ["grammar.json", "verbs.json", "nouns.json", "function-words.json"]) {
  if (!dartData.includes(`r'''\n${read(`data/${file}`)}'''`)) fail(`dart/lib/src/data.g.dart is out of sync with data/${file} (run node tools/sync-data.mjs)`);
}
console.log(`labels: ${described.size}`);
process.exitCode = failed ? 1 : 0;
