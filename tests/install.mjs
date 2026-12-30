#!/usr/bin/env node
// Tests the installers: install.sh (macOS, Linux) and install.ps1 (Windows).
//
//   sh bootstrap/build.sh build
//   node tests/install.mjs [--from FOLDER] [--write]
//
//   --from FOLDER   where build.sh has put osumium and osumium.wasm (build)
//   --write         copies the messages of install.sh to install.ps1
//
// install.sh has the messages in every language, and install.ps1 a copy of
// them in plain ASCII. On Linux install.sh is also run, with archives of
// bootstrap/pack.mjs. A server on this computer stands in for GitHub, and a
// uname that says what it is told for other computers. install.ps1 is run by
// .github/workflows/release.yml, on Windows.

import { execFile, execFileSync } from "node:child_process";
import {
  copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, renameSync, rmSync,
  writeFileSync,
} from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const words = process.argv.slice(2);
const from = words.includes("--from") ? words[words.indexOf("--from") + 1] : join(root, "build");
const work = realpathSync(mkdtempSync(join(tmpdir(), "osumium-install-")));

let passed = 0;
let failed = 0;

async function test(name, check) {
  try {
    await check();
    passed += 1;
    console.log(`ok   ${name}`);
  } catch (e) {
    failed += 1;
    console.log(`FAIL ${name}\n     ${e.message.replaceAll("\n", "\n     ")}`);
  }
}

function want(is, what) {
  if (!is) throw new Error(what);
}

// ---------------------------------------------------------- the messages

const LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"];
const inShell = readFileSync(join(root, "install.sh"), "utf8");
const inPowerShell = readFileSync(join(root, "install.ps1"), "utf8").replaceAll("\r\n", "\n");

// downloading.en) t='Downloading Osumium for %s…' ;;
const messages = [...inShell.matchAll(/^ *(\w+)\.(\w\w)\) t='(.*)' ;;$/gm)]
  .map(([, key, language, text]) => ({ key, language, text }));
const keys = [...new Set(messages.map((m) => m.key))];
const holes = (text) => text.split("%s").length - 1;

await test("every message is there in every language", () => {
  want(keys.length >= 10, "install.sh: no messages found");
  for (const key of keys) {
    const all = messages.filter((m) => m.key === key);
    want(`${all.map((m) => m.language)}` === `${LANGUAGES}`, `the languages of '${key}'`);
    for (const { language, text } of all) {
      want(holes(text) === holes(all[0].text), `'${key}' in ${language} has another number of values`);
      want(!/[{}\\%']/.test(text.replaceAll("%s", "")),
        `'${key}' in ${language} has a character that the installers read as code`);
    }
  }
});

await test("the installers use the messages that there are", () => {
  const used = new Set([
    ...[...inShell.matchAll(/\b(?:say|fail) ([a-z_]+)/g)].map((m) => m[1]),
    ...[...inPowerShell.matchAll(/\bSay '([a-z_]+)'/g)].map((m) => m[1]),
  ]);
  for (const key of used) want(keys.includes(key), `there is no message '${key}'`);
  for (const key of keys) want(used.has(key), `the message '${key}' is not used`);
});

await test("install.ps1 has the messages of install.sh, in plain ASCII", () => {
  const lines = messages.map(({ key, language, text }) => {
    let n = 0;
    const value = text.replaceAll("'", "''").replace(/%s/g, () => `{${n++}}`)
      .replace(/[^\x00-\x7f]/g, (c) => `\\u${c.charCodeAt(0).toString(16).padStart(4, "0")}`);
    return `        '${key}.${language}' = '${value}'\n`;
  });
  const block = `    $text = @{\n${lines.join("")}    }\n`;
  const [, before, is, after] = inPowerShell
    .match(/^([^]*# BEGIN MESSAGES.*\n)([^]*?)( *# END MESSAGES[^]*)$/);
  if (is !== block && words.includes("--write")) {
    writeFileSync(join(root, "install.ps1"), before + block + after);
  } else {
    want(is === block, "they are different: run  node tests/install.mjs --write");
  }
  const at = (before + after).split("\n").findIndex((line) => /[^\x00-\x7f]/.test(line));
  want(at < 0, `not plain ASCII: ${(before + after).split("\n")[at]}`);
});

// ------------------------------------------------------------ install.sh

const files = join(work, "files");
const server = createServer((request, answer) => {
  const file = join(files, request.url);
  if (existsSync(file)) answer.end(readFileSync(file));
  else answer.writeHead(404).end();
});

// A folder for somebody who has just got their computer.
function newHome(name) {
  const home = join(work, name);
  mkdirSync(home);
  return home;
}

// Runs install.sh with nothing else in the environment.
function install(home, more = {}, base = "") {
  const env = {
    PATH: process.env.PATH, HOME: home, SHELL: "/bin/zsh", LANG: "C", TMPDIR: work,
    OSUMIUM_DOWNLOAD_BASE: `http://127.0.0.1:${server.address().port}${base}`, ...more,
  };
  return new Promise((done) => {
    execFile("sh", [join(root, "install.sh")], { env }, (e, out, err) => {
      done({ code: e ? e.code : 0, out, err, all: out + err });
    });
  });
}

// PATH with commands before the others that say what they are told.
function commands(name, says) {
  const folder = join(work, name);
  mkdirSync(folder);
  for (const [command, script] of Object.entries(says)) {
    writeFileSync(join(folder, command), `#!/bin/sh\n${script}\n`, { mode: 0o755 });
  }
  return `${folder}:${process.env.PATH}`;
}

const uname = (system, machine, kind = system) =>
  `case "$1" in -m) echo ${machine} ;; -o) echo ${kind} ;; *) echo ${system} ;; esac`;

// What the installed command says.
const osumium = (command, ...args) => execFileSync(command, args, {
  encoding: "utf8", cwd: work, env: { PATH: process.env.PATH, LANG: "C" },
}).trim();

const LINE = 'export PATH="$HOME/.osumium/bin:$PATH"';
const count = (file) => readFileSync(file, "utf8").split(LINE).length - 1;

async function testShell() {
  mkdirSync(files);
  execFileSync(process.execPath, [
    join(root, "bootstrap/pack.mjs"), "--from", resolve(from), files, "linux-x64", "any",
  ]);
  // The module with the Node.js of this computer stands in for a Mac's.
  execFileSync("tar", ["-xzf", join(files, "osumium-any.tar.gz")], { cwd: work });
  renameSync(join(work, "osumium-any"), join(work, "osumium-macos-arm64"));
  execFileSync("sh", ["-c", `
    tar -czf files/osumium-macos-arm64.tar.gz osumium-macos-arm64 && cd files &&
    sha256sum osumium-macos-arm64.tar.gz >osumium-macos-arm64.tar.gz.sha256`], { cwd: work });
  await new Promise((ready) => server.listen(0, "127.0.0.1", ready));

  const linux = { PATH: commands("on-linux", { uname: uname("Linux", "x86_64") }) };

  await test("it installs osumium, and new terminals find it", async () => {
    const home = newHome("home");
    const first = await install(home, linux);
    want(first.code === 0, first.all);
    want(first.out.includes("Downloading Osumium for linux-x64…"), first.all);
    want(first.out.includes(`Installed Osumium 0.1.0 in ${home}/.osumium/bin`), first.all);
    want(first.out.includes("Try it:"), first.all);
    want(osumium(join(home, ".osumium/bin/osumium"), "eval", "1500 W * 3 h -> kWh") === "4.5 kWh", "4.5 kWh");
    want(count(join(home, ".zshrc")) === 1, "one line in .zshrc");

    // Again, in Japanese: the files are replaced, and there is no second line.
    const runtime = join(home, ".osumium/lib/osumium/runtime");
    writeFileSync(join(runtime, "of-an-old-version.os"), "");
    const second = await install(home, { ...linux, LANG: "ja_JP.UTF-8" });
    want(second.code === 0, second.all);
    want(second.out.includes("にインストールしました") && second.out.includes("試してみましょう:"), second.all);
    want(count(join(home, ".zshrc")) === 1, "still one line in .zshrc");
    want(!existsSync(join(runtime, "of-an-old-version.os")), "files of an old version are gone");
    want(osumium(join(home, ".osumium/bin/osumium"), "eval", "1/3 + 1/6") === "0.5", "it still runs");
  });

  await test("it can install elsewhere, and leave the shell alone", async () => {
    const home = newHome("elsewhere");
    const more = { OSUMIUM_NO_MODIFY_PATH: "1", OSUMIUM_INSTALL_DIR: join(home, "tools/bin") };
    const { code, out, all } = await install(home, { ...linux, ...more });
    want(code === 0, all);
    want(!existsSync(join(home, ".zshrc")), "no .zshrc");
    want(out.includes('export PATH="$HOME/tools/bin:$PATH"'), all);
    want(osumium(join(home, "tools/bin/osumium"), "eval", "2 + 3") === "5", "it runs");
  });

  await test("what is in the way stays", async () => {
    const home = newHome("in-the-way");
    mkdirSync(join(home, ".osumium/lib/osumium"), { recursive: true });
    writeFileSync(join(home, ".osumium/lib/osumium/diary.txt"), "mine");
    const { code, all } = await install(home, linux);
    want(code === 1 && all.includes(`There is something else in ${home}/.osumium/lib/osumium`), all);
    want(existsSync(join(home, ".osumium/lib/osumium/diary.txt")), "the file is still there");
    want(!existsSync(join(home, ".osumium/bin/osumium")), "nothing was installed");
  });

  await test("on a Mac, bash gets the line without losing its profile", async () => {
    const mac = { SHELL: "/bin/bash", PATH: commands("on-a-mac", { uname: uname("Darwin", "arm64") }) };
    // With a .profile only, a new .bash_profile would stop bash from reading it.
    const one = newHome("with-profile");
    writeFileSync(join(one, ".profile"), "export EDITOR=vi\n");
    const first = await install(one, mac);
    want(first.code === 0 && first.out.includes("for macos-arm64…"), first.all);
    want(readFileSync(join(one, ".profile"), "utf8").startsWith("export EDITOR=vi\n"), "the .profile stays");
    want(count(join(one, ".profile")) === 1, "one line in .profile");
    want(!existsSync(join(one, ".bash_profile")), "no .bash_profile");
    // A .bash_profile that is there is the one that bash reads.
    const other = newHome("with-bash-profile");
    writeFileSync(join(other, ".bash_profile"), "");
    const second = await install(other, mac);
    want(second.code === 0, second.all);
    want(count(join(other, ".bash_profile")) === 1, "one line in .bash_profile");
    want(!existsSync(join(other, ".profile")), "no .profile");
  });

  await test("a module runs from every folder, and by way of links", async () => {
    const home = newHome("links");
    const path = commands("on-a-new-mac", {
      uname: uname("Darwin", "x86_64"), sysctl: "echo 1",   // Rosetta, on Apple silicon
    });
    const { code, out, all } = await install(home, { PATH: path });
    want(code === 0 && out.includes("for macos-arm64…"), all);
    execFileSync("ln", ["-s", ".osumium/bin/osumium", join(home, "one")]);
    execFileSync("ln", ["-s", join(home, "one"), join(home, "two words")]);
    writeFileSync(join(work, "names.os"), 'print(args(), "ラーメン")\n');
    want(osumium(join(home, "two words"), "names.os", "a b", "--help") === '["a b", "--help"] ラーメン',
      "the words after the program are its own");
  });

  await test("a download that does not match its checksum is not installed", async () => {
    const home = newHome("bad");
    mkdirSync(join(files, "bad"));
    copyFileSync(join(files, "osumium-linux-x64.tar.gz"), join(files, "bad/osumium-linux-x64.tar.gz"));
    writeFileSync(join(files, "bad/osumium-linux-x64.tar.gz.sha256"), `${"0".repeat(64)}  osumium-linux-x64.tar.gz\n`);
    const { code, all } = await install(home, linux, "/bad");
    want(code === 1 && all.includes("does not match its checksum, so nothing was installed"), all);
    want(!existsSync(join(home, ".osumium")), "nothing was installed");
  });

  await test("it says when there is nothing to download", async () => {
    const { code, all } = await install(newHome("nothing"), linux, "/nothing");
    want(code === 1 && /Could not download http.*\/nothing\/osumium-linux-x64\.tar\.gz/.test(all), all);
  });

  await test("other computers use the Node.js that they have", async () => {
    const computers = {
      riscv: { uname: uname("Linux", "riscv64") },
      bsd: { uname: uname("FreeBSD", "amd64") },
      alpine: { uname: uname("Linux", "aarch64"), ldd: "echo 'musl libc (aarch64)' >&2; exit 1" },
      phone: { uname: uname("Linux", "aarch64", "Android") },
    };
    for (const [name, says] of Object.entries(computers)) {
      const home = newHome(name);
      const { code, out, all } = await install(home, { PATH: commands(`on-${name}`, says) });
      want(code === 0 && out.includes("for any…"), `${name}: ${all}`);
      want(osumium(join(home, ".osumium/bin/osumium"), "eval", "2 + 3") === "5", `${name}: it runs`);
    }
    for (const [name, node] of Object.entries({ "no-node": "exit 127", "old-node": "echo false" })) {
      const home = newHome(name);
      const path = commands(`on-${name}`, { uname: uname("Linux", "riscv64"), node });
      const { code, all } = await install(home, { PATH: path, OSUMIUM_MESSAGES: "fr" });
      want(code === 1 && all.includes("Linux riscv64") && all.includes("Node.js 22 ou plus récent"), all);
      want(!existsSync(join(home, ".osumium")), "nothing was installed");
    }
  });
}

try {
  if (process.platform === "linux") await testShell();
} finally {
  server.close();
  rmSync(work, { recursive: true });
}
console.log(`${basename(import.meta.url, ".mjs")}: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
