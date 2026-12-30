// What the page has inside: the osumium command and the part of Osumium that answers
// editors (language/), both written in Osumium, and the files that they need.

import { inMemory, run } from "../../host/osumium.mjs";
import { readerNow } from "./words.js";

const decoder = new TextDecoder();

// Something that build.mjs has packed into the page.
async function unpacked(id) {
  const text = atob(document.getElementById(id).textContent);
  const bytes = Uint8Array.from(text, (c) => c.charCodeAt(0));
  const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

let language = null;

// What a worker needs to run the osumium command: see host/worker.mjs.
export const tools = { command: null, runtime: null };

export async function loadLanguage() {
  language = await WebAssembly.compile(await unpacked("language"));
}

export async function loadTools() {
  const [command, files] = await Promise.all([unpacked("command"), unpacked("files")]);
  tools.runtime = JSON.parse(decoder.decode(files));
  tools.command = await WebAssembly.compile(command);
}

// The answer to a question of language/editor.os about a program, for the
// place of the cursor when the question needs one. null if there is none.
export function ask(question, program, place = 0, ...more) {
  if (!language) return null;
  let said = "";
  const code = run(language, {
    args: [question, readerNow(), String(place), program, ...more],
    write(_, bytes) {
      said += decoder.decode(bytes, { stream: true });
    },
    files: inMemory(),
  });
  if (code === 0) return JSON.parse(said);
  console.error(`${question} at ${place}: ${said}`);
  return null;
}
