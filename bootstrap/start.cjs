// Runs the osumium command where it is a module (osumium.wasm), with the words that
// were typed after its name. bootstrap/pack.mjs puts this, the module and the
// host beside each other, in lib/osumium of an archive. bin/osumium starts it.

const { existsSync } = require("node:fs");
const { join } = require("node:path");

const words = process.argv.slice(2);
let command = join(__dirname, "osumium.wasm");

if (process.platform === "win32") {
  // Osumium has / between the folders of a path. Windows understands that as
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
