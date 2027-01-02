#!/usr/bin/env node
// Puts together what people download to use Osumium: an archive for each kind of
// computer, and files that install it when they are opened, each with its
// SHA-256 checksum beside it. install.sh and install.ps1 fetch the archive
// that they need, check it and put it in place.
//
//   sh bootstrap/build.sh build
//   node web/build.mjs
//   node bootstrap/pack.mjs dist                    all of them
//   node bootstrap/pack.mjs dist linux-x64 any      or only these
//
//   --from FOLDER   where build.sh has put osumium and osumium.wasm (build)
//   --page FILE     the playground (web/dist/index.html)
//
// An archive has the command in bin/, and what it needs in lib/osumium/:
//
//   linux-x64       bin/osumium is an executable file that the compiler has made
//   linux-arm64, macos-arm64, macos-x64
//                   bin/osumium runs the module osumium.wasm with the Node.js that is
//                   in the archive too, so that nobody has to install anything
//   windows-x64, windows-arm64
//                   bin/osumium.exe is Node.js with a few lines inside that run
//                   the module
//   any             bin/osumium runs the module with the Node.js of the computer
//
// To open and install (packages/), with the playground as an application:
//
//   page            osumium-playground.html, the page alone: it works in every
//                   browser, with nothing installed
//   deb             osumium-linux-x64.deb, for Debian, Ubuntu and their like
//   exe             osumium-windows-x64.exe; needs makensis (the package nsis)
//
// The disk image for macOS can only be made on a Mac, out of two archives and
// the page: packages/macos/pack.sh.
//
// What is for Windows is signed if there is something to sign with
// (packages/sign.mjs). OUT then has the file signed-windows.txt as well, which
// says so to release.yml and is not for anyone to download.
//
// This runs on Linux. Node.js comes from nodejs.org: its version and the
// checksums of its files are below. For new ones look into SHASUMS256.txt
// there. To make osumium.exe, this has to run with the same version.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  chmodSync, copyFileSync, cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, renameSync,
  rmSync, statSync, writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync } from "node:zlib";
import { bmp, ico } from "./packages/icon.mjs";
import { prepare, sign } from "./packages/sign.mjs";

const NODE = "26.15.1";
const SYSTEMS = {
  "linux-arm64": ["linux-arm64.tar.xz", "47740c479c839dec174bfffccda8207540211c4d33031759fa168472f2fa6420"],
  "macos-arm64": ["darwin-arm64.tar.xz", "6c0bb15defe2f5ce840456c1fbb47a9e53a5783ae6a6da0014b73bb81f0d2d20"],
  "macos-x64": ["darwin-x64.tar.xz", "ebe87985d5839d0a8e44eadaab59b7beb8c06e5f76edd492c3f00c4859311fc9"],
  "windows-x64": ["win-x64.zip", "d2547f11d5f9b9d227c73ae32ce7c47ea9acfdf1fe77421268909c5e0c37de1e"],
  "windows-arm64": ["win-arm64.zip", "41319cc1ed09ff2ec785fcc23343867d03e9479c5ebed3546a7fa50fb220729a"],
};
const PACKAGES = { page: packPage, deb: packDebian, exe: packWindows };
const TARGETS = ["linux-x64", ...Object.keys(SYSTEMS), "any", ...Object.keys(PACKAGES)];

// bin/osumium where the command is a module. It may be called by way of a link.
const LAUNCHER = `#!/bin/sh
# The osumium command: a module that Node.js runs. Both are in lib/osumium.
file=$0
while [ -L "$file" ]; do
  to=$(readlink "$file")
  case $to in
    /*) file=$to ;;
    *) file=$(dirname "$file")/$to ;;
  esac
done
lib=$(dirname "$file")/../lib/osumium
node=$lib/node
[ -x "$node" ] || node=node
exec "$node" "$lib/start.cjs" "$@"
`;

// What is inside osumium.exe.
const INSIDE = `const { realpathSync } = require("node:fs");
const { createRequire } = require("node:module");
const { dirname, join } = require("node:path");

const osumium = realpathSync(process.execPath);
createRequire(osumium)(join(dirname(osumium), "..", "lib", "osumium", "start.cjs"));
`;

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const version = /^let VERSION = "(.*)"$/m.exec(readFileSync(join(root, "compiler/usage.os"), "utf8"))[1];
const words = process.argv.slice(2);
const option = (name, usual) => {
  const at = words.indexOf(name);
  return resolve(at < 0 ? join(root, usual) : words.splice(at, 2)[1]);
};
const built = option("--from", "build");
const page = option("--page", "web/dist/index.html");
const [out, ...wanted] = words;
const unknown = wanted.filter((target) => !TARGETS.includes(target));
if (!out || unknown.length > 0) {
  console.error(`usage: node bootstrap/pack.mjs [--from FOLDER] [--page FILE] OUT [${TARGETS.join(" | ")} …]`);
  process.exit(2);
}

const work = mkdtempSync(join(tmpdir(), "osumium-pack-"));
let signer = null;
try {
  mkdirSync(out, { recursive: true });
  rmSync(resolve(out, "signed-windows.txt"), { force: true });
  if (wanted.length === 0 || wanted.some((target) => target === "exe" || target.startsWith("windows"))) {
    signer = prepare(work);
    console.log({ real: "Signing for Windows", trial: "Signing for Windows, as a trial" }[signer] ?? "Not signing for Windows");
    if (signer) writeFileSync(resolve(out, "signed-windows.txt"), `${signer}\n`);
  }
  for (const target of wanted.length > 0 ? wanted : TARGETS) (PACKAGES[target] ?? pack)(target);
} finally {
  rmSync(work, { recursive: true });
}

// An archive.
function pack(target) {
  const name = `osumium-${target}`;
  fill(target, join(work, name));
  const file = target.startsWith("windows") ? `${name}.zip` : `${name}.tar.gz`;
  const archive = resolve(out, file);
  rmSync(archive, { force: true });
  if (file.endsWith(".zip")) {
    execFileSync("zip", ["-q", "-r", "-X", archive, name], { cwd: work });
  } else {
    const nobody = ["--sort=name", "--owner=0", "--group=0", "--numeric-owner"];
    execFileSync("tar", [...nobody, "-czf", archive, name], { cwd: work });
  }
  finish(file);
}

// Puts the command for a kind of computer, and what it needs, into bin/ and
// lib/osumium/ of a folder.
function fill(target, folder) {
  if (existsSync(folder)) return;
  const bin = join(folder, "bin");
  const lib = join(folder, "lib/osumium");
  mkdirSync(bin, { recursive: true });
  for (const part of ["runtime", "host", "LICENSE-MIT", "LICENSE-APACHE"]) {
    cpSync(join(root, part), join(lib, part), { recursive: true });
  }
  if (target === "linux-x64") {
    cpSync(join(built, "osumium"), join(bin, "osumium"));
  } else {
    cpSync(join(built, "osumium.wasm"), join(lib, "osumium.wasm"));
    cpSync(join(root, "bootstrap/start.cjs"), join(lib, "start.cjs"));
    const node = target === "any" ? null : fetchNode(target);
    if (node) renameSync(join(node, "LICENSE"), join(lib, "LICENSE-NODE"));
    if (target.startsWith("windows")) {
      putInside(join(node, "node.exe"), join(bin, "osumium.exe"));
    } else {
      if (node) renameSync(join(node, "bin/node"), join(lib, "node"));
      writeFileSync(join(bin, "osumium"), LAUNCHER, { mode: 0o755 });
    }
  }
}

// Writes the checksum of a file that is ready.
function finish(file) {
  const bytes = readFileSync(resolve(out, file));
  writeFileSync(resolve(out, `${file}.sha256`), `${sha256(bytes)}  ${file}\n`);
  console.log(`${file}: ${(bytes.length / 1e6).toFixed(1)} MB`);
}

function packPage() {
  copyFileSync(thePage(), resolve(out, "osumium-playground.html"));
  finish("osumium-playground.html");
}

function thePage() {
  if (!existsSync(page)) throw new Error(`${page} is missing; node web/build.mjs makes it`);
  return page;
}

// The command is /usr/bin/osumium, and what it needs is in /usr/lib/osumium. The
// page is with the documents, because that is a place outside of a person's
// own folder that a browser from the Snap Store may read.
function packDebian() {
  const folder = join(work, "deb");
  fill("linux-x64", join(folder, "usr"));
  const put = (from, to) => {
    mkdirSync(dirname(join(folder, to)), { recursive: true });
    if (typeof from === "string") copyFileSync(from, join(folder, to));
    else writeFileSync(join(folder, to), from);
  };
  put(thePage(), "usr/share/doc/osumium/playground.html");
  put(join(root, "bootstrap/packages/osumium.desktop"), "usr/share/applications/osumium.desktop");
  put(join(root, "editors/vscode/assets/icon.svg"), "usr/share/icons/hicolor/scalable/apps/osumium.svg");
  const about = "https://github.com/shitianliang1000-alt/osumium";
  const people = "The Osumium contributors <shitianliang1000-alt@users.noreply.github.com>";
  const mit = readFileSync(join(root, "LICENSE-MIT"), "utf8").trim();
  put(Buffer.from(`Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: Osumium
Source: ${about}

Files: *
Copyright: The Osumium contributors
License: MIT or Apache-2.0

License: MIT
${mit.split("\n").map((line) => ` ${line.trim() || "."}`).join("\n")}

License: Apache-2.0
 On Debian systems, the full text of this license is in
 /usr/share/common-licenses/Apache-2.0.
`), "usr/share/doc/osumium/copyright");
  const day = execFileSync("date", ["-R", "-u"], { encoding: "utf8", env: { ...process.env, LC_ALL: "C" } }).trim();
  put(gzipSync(`osumium (${version}) stable; urgency=medium

  * What is new is in docs/whatsnew.en.md of this version:
    ${about}

 -- ${people}  ${day}
`, { level: 9 }), "usr/share/doc/osumium/changelog.gz");

  // Everybody may read all of it, and only the command is a program.
  let size = 0;
  const sums = [];
  const walk = (place) => {
    for (const { name } of readdirSync(join(folder, place), { withFileTypes: true }).sort((a, b) => a.name < b.name ? -1 : 1)) {
      const path = `${place}/${name}`;
      const { size: bytes } = statSync(join(folder, path));
      if (statSync(join(folder, path)).isDirectory()) {
        walk(path);
      } else {
        chmodSync(join(folder, path), path === "usr/bin/osumium" ? 0o755 : 0o644);
        size += Math.ceil(bytes / 1024);
        sums.push(`${createHash("md5").update(readFileSync(join(folder, path))).digest("hex")}  ${path}\n`);
      }
    }
    chmodSync(join(folder, place), 0o755);
  };
  walk("usr");
  chmodSync(folder, 0o755);
  put(Buffer.from(sums.join("")), "DEBIAN/md5sums");
  put(Buffer.from(`Package: osumium
Version: ${version}
Architecture: amd64
Maintainer: ${people}
Installed-Size: ${size}
Recommends: xdg-utils
Section: interpreters
Priority: optional
Homepage: ${about}
Description: programming language that everyone can read
 Programs in Osumium are written in one's own words, in Japanese, English,
 Chinese, Korean, Spanish, French or Portuguese, and compute with money,
 units, dates and CSV files. A program says which files it needs, and gets
 only those that are allowed.
 .
 The package has the command osumium, which also runs scripts written in Python
 and C, and a page for the browser in which programs run while they are
 written.
`), "DEBIAN/control");
  chmodSync(join(folder, "DEBIAN"), 0o755);
  const file = "osumium-linux-x64.deb";
  // xz, which the dpkg of every Debian in use can read.
  execFileSync("dpkg-deb", ["--root-owner-group", "-Zxz", "--build", folder, resolve(out, file)], { stdio: ["ignore", "ignore", "inherit"] });
  finish(file);
}

function packWindows() {
  const folder = join(work, "osumium-windows-x64");
  fill("windows-x64", folder);
  const icon = join(work, "osumium.ico");
  const side = join(work, "side.bmp");
  writeFileSync(icon, ico());
  // Twice as large as it is shown at first, for screens with small points.
  writeFileSync(side, bmp(2 * 164, 2 * 314));
  const file = "osumium-windows-x64.exe";
  execFileSync("makensis", [
    "-V2", "-WX", `-DVERSION=${version}`, `-DOUT=${resolve(out, file)}`, `-DFROM=${folder}`, `-DPAGE=${thePage()}`,
    `-DICON=${icon}`, `-DSIDE=${side}`,
    // NSIS signs the uninstaller on the way, before it goes into the installer.
    ...(signer ? [`-DSIGN="${process.execPath}" "${join(root, "bootstrap/packages/sign.mjs")}"`] : []),
    join(root, "bootstrap/packages/windows.nsi"),
  ], { stdio: ["ignore", "inherit", "inherit"] });
  if (signer) sign(resolve(out, file));
  finish(file);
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
    throw new Error(`osumium.exe can only be made with Node.js ${NODE}, and this is ${process.versions.node}`);
  }
  takeSignatureOff(node);
  const main = join(work, "inside.cjs");
  const settings = join(work, "inside.json");
  writeFileSync(main, INSIDE);
  writeFileSync(settings, JSON.stringify({
    main, executable: node, output, disableExperimentalSEAWarning: true, useSnapshot: false, useCodeCache: false,
  }));
  execFileSync(process.execPath, ["--build-sea", settings], { stdio: ["ignore", "ignore", "inherit"] });
  if (signer) sign(output);
}

// Node.js is signed by those who make it. That signature is not good any more
// once something else is inside, and being in the middle of the file by then, it
// keeps ours out. It is the last thing in the file, and the header has its
// place and its size: https://learn.microsoft.com/windows/win32/debug/pe-format
function takeSignatureOff(file) {
  const bytes = readFileSync(file);
  const header = bytes.readUInt32LE(0x3c) + 24;
  if (bytes.readUInt16LE(header) !== 0x20b) throw new Error(`${file} is not a 64-bit program for Windows`);
  const entry = header + 112 + 4 * 8;
  const start = bytes.readUInt32LE(entry);
  const size = bytes.readUInt32LE(entry + 4);
  if (size === 0) return;
  if (start + size !== bytes.length) throw new Error(`the signature of ${file} is not at its end`);
  bytes.fill(0, entry, entry + 8);
  writeFileSync(file, bytes.subarray(0, start));
}
