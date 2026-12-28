#!/usr/bin/env node
// Puts together what people download to use Lang: an archive for each kind of
// computer, with its SHA-256 checksum beside it. install.sh and install.ps1
// fetch the one that they need, check it and put it in place.
//
//   sh bootstrap/build.sh build
//   node bootstrap/pack.mjs dist                    all of them
//   node bootstrap/pack.mjs dist linux-x64 any      or only these
//
//   --from FOLDER   where build.sh has put lang and lang.wasm (build)
//
// An archive has the command in bin/, and what it needs in lib/lang/:
//
//   linux-x64       bin/lang is an executable file that the compiler has made
//   linux-arm64, macos-arm64, macos-x64
//                   bin/lang runs the module lang.wasm with the Node.js that is
//                   in the archive too, so that nobody has to install anything
//   windows-x64, windows-arm64
//                   bin/lang.exe is Node.js with a few lines inside that run
//                   the module
//   any             bin/lang runs the module with the Node.js of the computer
//
// This runs on Linux. Node.js comes from nodejs.org: its version and the
// checksums of its files are below. For new ones look into SHASUMS256.txt
// there. To make lang.exe, this has to run with the same version.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  cpSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const NODE = "26.15.1";
const SYSTEMS = {
  "linux-arm64": ["linux-arm64.tar.xz", "47740c479c839dec174bfffccda8207540211c4d33031759fa168472f2fa6420"],
  "macos-arm64": ["darwin-arm64.tar.xz", "6c0bb15defe2f5ce840456c1fbb47a9e53a5783ae6a6da0014b73bb81f0d2d20"],
  "macos-x64": ["darwin-x64.tar.xz", "ebe87985d5839d0a8e44eadaab59b7beb8c06e5f76edd492c3f00c4859311fc9"],
  "windows-x64": ["win-x64.zip", "d2547f11d5f9b9d227c73ae32ce7c47ea9acfdf1fe77421268909c5e0c37de1e"],
  "windows-arm64": ["win-arm64.zip", "41319cc1ed09ff2ec785fcc23343867d03e9479c5ebed3546a7fa50fb220729a"],
};
const TARGETS = ["linux-x64", ...Object.keys(SYSTEMS), "any"];

// bin/lang where the command is a module. It may be called by way of a link.
const LAUNCHER = `#!/bin/sh
# The lang command: a module that Node.js runs. Both are in lib/lang.
file=$0
while [ -L "$file" ]; do
  to=$(readlink "$file")
  case $to in
    /*) file=$to ;;
    *) file=$(dirname "$file")/$to ;;
  esac
done
lib=$(dirname "$file")/../lib/lang
node=$lib/node
[ -x "$node" ] || node=node
exec "$node" "$lib/start.cjs" "$@"
`;

// What is inside lang.exe.
const INSIDE = `const { realpathSync } = require("node:fs");
const { createRequire } = require("node:module");
const { dirname, join } = require("node:path");

const lang = realpathSync(process.execPath);
createRequire(lang)(join(dirname(lang), "..", "lib", "lang", "start.cjs"));
`;

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const words = process.argv.slice(2);
const given = words.indexOf("--from");
const [, from] = given < 0 ? [] : words.splice(given, 2);
const built = resolve(from ?? join(root, "build"));
const [out, ...wanted] = words;
const unknown = wanted.filter((target) => !TARGETS.includes(target));
if (!out || unknown.length > 0) {
  console.error(`usage: node bootstrap/pack.mjs [--from FOLDER] OUT [${TARGETS.join(" | ")} …]`);
  process.exit(2);
}

const work = mkdtempSync(join(tmpdir(), "lang-pack-"));
try {
  mkdirSync(out, { recursive: true });
  for (const target of wanted.length > 0 ? wanted : TARGETS) pack(target);
} finally {
  rmSync(work, { recursive: true });
}

function pack(target) {
  const name = `lang-${target}`;
  const bin = join(work, name, "bin");
  const lib = join(work, name, "lib/lang");
  mkdirSync(bin, { recursive: true });
  for (const part of ["runtime", "host", "LICENSE-MIT", "LICENSE-APACHE"]) {
    cpSync(join(root, part), join(lib, part), { recursive: true });
  }
  if (target === "linux-x64") {
    cpSync(join(built, "lang"), join(bin, "lang"));
  } else {
    cpSync(join(built, "lang.wasm"), join(lib, "lang.wasm"));
    cpSync(join(root, "bootstrap/start.cjs"), join(lib, "start.cjs"));
    const node = target === "any" ? null : fetchNode(target);
    if (node) renameSync(join(node, "LICENSE"), join(lib, "LICENSE-NODE"));
    if (target.startsWith("windows")) {
      putInside(join(node, "node.exe"), join(bin, "lang.exe"));
    } else {
      if (node) renameSync(join(node, "bin/node"), join(lib, "node"));
      writeFileSync(join(bin, "lang"), LAUNCHER, { mode: 0o755 });
    }
  }

  const file = target.startsWith("windows") ? `${name}.zip` : `${name}.tar.gz`;
  const archive = resolve(out, file);
  rmSync(archive, { force: true });
  if (file.endsWith(".zip")) {
    execFileSync("zip", ["-q", "-r", "-X", archive, name], { cwd: work });
  } else {
    const nobody = ["--sort=name", "--owner=0", "--group=0", "--numeric-owner"];
    execFileSync("tar", [...nobody, "-czf", archive, name], { cwd: work });
  }
  const bytes = readFileSync(archive);
  writeFileSync(`${archive}.sha256`, `${sha256(bytes)}  ${file}\n`);
  console.log(`${file}: ${(bytes.length / 1e6).toFixed(1)} MB`);
}

function sha256(bytes) {
  return createHash("sha256").update(bytes).digest("hex");
}

// The folder with the files of Node.js for a kind of computer.
function fetchNode(target) {
  const [ending, checksum] = SYSTEMS[target];
  const file = `node-v${NODE}-${ending}`;
  const url = `https://nodejs.org/dist/v${NODE}/${file}`;
  execFileSync("curl", ["-fsSL", "--retry", "3", "-o", join(work, file), url]);
  if (sha256(readFileSync(join(work, file))) !== checksum) {
    throw new Error(`${url} does not have the checksum that is written here`);
  }
  const [folder, kind] = file.split(/\.(tar\.xz|zip)$/);
  const parts = kind === "zip" ? ["node.exe", "LICENSE"] : ["bin/node", "LICENSE"];
  const paths = parts.map((part) => `${folder}/${part}`);
  const [command, args] = kind === "zip" ? ["unzip", ["-q", file]] : ["tar", ["-xf", file]];
  execFileSync(command, [...args, ...paths], { cwd: work });
  return join(work, folder);
}

// Makes a copy of Node.js that runs INSIDE when it starts:
// https://nodejs.org/api/single-executable-applications.html
function putInside(node, output) {
  if (process.versions.node !== NODE) {
    throw new Error(`lang.exe can only be made with Node.js ${NODE}, and this is ${process.versions.node}`);
  }
  const main = join(work, "inside.cjs");
  const settings = join(work, "inside.json");
  writeFileSync(main, INSIDE);
  writeFileSync(settings, JSON.stringify({
    main, executable: node, output, disableExperimentalSEAWarning: true, useSnapshot: false, useCodeCache: false,
  }));
  execFileSync(process.execPath, ["--build-sea", settings], { stdio: ["ignore", "ignore", "inherit"] });
}
