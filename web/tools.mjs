// What building the playground (build.mjs) and the VS Code extension
// (editors/vscode/build.mjs) have in common.

import { readFileSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const root = dirname(dirname(fileURLToPath(import.meta.url)));

// Puts a module and all that it imports into one script. Every module becomes
// a function that gives what the module exports. This knows the few forms of
// import and export that the sources use. `last` gets the name of the module
// that all begins with, and gives the end of the script.
export function bundle(main, last = () => "") {
  const done = new Map();
  const parts = [];
  function add(file) {
    if (done.has(file)) return done.get(file);
    const name = `module${done.size + 1}`;
    done.set(file, name);
    const text = readFileSync(file, "utf8");
    if (file.endsWith(".json")) {
      parts.push(`const ${name} = { default: ${JSON.stringify(JSON.parse(text))} };`);
      return name;
    }
    const given = [];
    const code = text
      .replace(/^import \* as (\w+) from "vscode";$/gm, 'const $1 = require("vscode");')
      .replace(/^import (?:\* as )?(\w+|\{[^}]*\}) from "(node:\w+)";$/gm,
        (_, names, from) => `const ${names} = fromNode("${from}");`)
      .replace(/^import (\w+) from "(\..*)" with \{ type: "json" \};$/gm,
        (_, local, from) => `const { default: ${local} } = ${add(resolve(dirname(file), from))};`)
      .replace(/^import (\{[^}]*\}) from "(\..*)";$/gm,
        (_, names, from) => `const ${names.replace(/ as /g, ": ")} = ${add(resolve(dirname(file), from))};`)
      .replace(/^export ((?:async )?function|const|let|class) (\w+)/gm, (_, kind, exported) => {
        given.push(exported);
        return `${kind} ${exported}`;
      });
    const left = code.match(/^(import|export)\b.*$/m);
    if (left) throw new Error(`${file}: the bundle does not know this form: ${left[0]}`);
    parts.push(`// ${relative(root, file).replaceAll("\\", "/")}\n`
      + `const ${name} = (() => {\n${code}\nreturn { ${given.join(", ")} };\n})();`);
    return name;
  }
  const first = add(resolve(main));
  // A script that also runs in a web page asks for no parts of Node.js there.
  const fromNode = parts.some((part) => part.includes("fromNode("))
    ? 'const fromNode = (name) => (typeof require === "function" ? require(name) : {});\n\n' : "";
  return `"use strict";\n${fromNode}${parts.join("\n\n")}\n${last(first)}`;
}

// A file of the page with windows (runtime/page/).
export const pageFile = (name) => readFileSync(join(root, "runtime/page", name), "utf8");
