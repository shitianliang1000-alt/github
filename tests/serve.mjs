#!/usr/bin/env node
// Serves a folder on this computer, for tests of what is downloaded:
//
//   node tests/serve.mjs FOLDER PORT

import { createReadStream, statSync } from "node:fs";
import { createServer } from "node:http";
import { join, normalize } from "node:path";

const [folder, port] = process.argv.slice(2);
if (!port) {
  console.error("usage: node tests/serve.mjs FOLDER PORT");
  process.exit(2);
}

createServer(({ url }, response) => {
  const path = join(folder, normalize(decodeURIComponent(new URL(url, "http://here").pathname)));
  const file = statSync(path, { throwIfNoEntry: false });
  console.log(`${file?.isFile() ? "there" : "not there"}: ${url}`);
  if (!file?.isFile()) {
    response.writeHead(404).end();
    return;
  }
  // As raw.githubusercontent.com does it for the installers.
  const type = /\.(sh|ps1)$/.test(path) ? "text/plain; charset=utf-8" : "application/octet-stream";
  response.writeHead(200, { "Content-Type": type, "Content-Length": file.size });
  createReadStream(path).pipe(response);
}).listen(Number(port), "127.0.0.1");
