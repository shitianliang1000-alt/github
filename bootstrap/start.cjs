// Runs the lang command where it is a module (lang.wasm), with the words that
// were typed after its name. bootstrap/pack.mjs puts this, the module and the
// host beside each other, in lib/lang of an archive. bin/lang starts it.

const { existsSync } = require("node:fs");
const { join } = require("node:path");

const words = process.argv.slice(2);
let command = join(__dirname, "lang.wasm");

if (process.platform === "win32") {
  // Lang has / between the folders of a path. Windows understands that as
  // well, so the names of files change, but not what a program gets after its
  // own name.
  const slashes = (path) => path.replaceAll("\\", "/");
  command = slashes(command);
  const first = words.findIndex((word) => !word.startsWith("-"));
  const runs = first >= 0 && existsSync(words[first]);
  for (let i = 0; i < (runs ? first + 1 : words.length); i += 1) {
    if (words[i].includes("\\") && existsSync(words[i])) words[i] = slashes(words[i]);
  }
  // Other systems say in the environment which language somebody reads.
  const { LC_ALL, LC_MESSAGES, LANG } = process.env;
  if (!LC_ALL && !LC_MESSAGES && !LANG) {
    const { locale } = Intl.DateTimeFormat().resolvedOptions();
    process.env.LANG = `${locale.replaceAll("-", "_")}.UTF-8`;
  }
}

// The command itself may use files: it asks before a program does.
process.argv.splice(2, words.length, "--allow", command, ...words);
import("./host/run.mjs");
