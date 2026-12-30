// A copy of the runtime with other numbers, for tests that make something
// happen all the time that seldom happens.

import { cpSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const runtime = join(dirname(dirname(fileURLToPath(import.meta.url))), "runtime");

// The folder of a copy in which constants have other values: a list of
// [file, constant, value].
export function runtimeWith(changes) {
  const copy = mkdtempSync(join(tmpdir(), "lang-runtime-"));
  cpSync(runtime, copy, { recursive: true });
  for (const [name, constant, value] of changes) {
    const file = join(copy, name);
    const text = readFileSync(file, "utf8");
    const line = new RegExp(`^let ${constant} = \\d+$`, "m");
    if (!line.test(text)) throw new Error(`${name} has no ${constant}`);
    writeFileSync(file, text.replace(line, `let ${constant} = ${value}`));
  }
  return copy;
}

// The changes with which memory is taken back at every `often`-th thing that
// a program makes (runtime/heap.lang), with little room for what is still to
// be looked at. The last two are the same for modules, whose map is small at
// first.
export const collecting = (often) => [
  ["core.lang", "ALWAYS", often],
  ["linux.lang", "TO_DO_SIZE", "256"],
  ["heap.lang", "TO_DO_SIZE", "256"],
  ["heap.lang", "FIRST_COVERED", "65536"],
];
