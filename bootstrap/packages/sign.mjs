#!/usr/bin/env node
// Signs programs for Windows, so that Windows can say who has made them.
//
//   node bootstrap/packages/sign.mjs FILE.exe …
//
// bootstrap/pack.mjs does it with osumium.exe and the installer, and NSIS with
// the uninstaller (windows.nsi). Who signs is in environment variables, which
// release.yml takes from the secrets on GitHub:
//
//   WINDOWS_SIGN_STORETYPE   the service that has the key, as Jsign calls it:
//                            CERTUMCLOUD, TRUSTEDSIGNING (Azure), ESIGNER …
//   WINDOWS_SIGN_STOREPASS   what lets us in there
//   WINDOWS_SIGN_KEYSTORE, WINDOWS_SIGN_ALIAS, WINDOWS_SIGN_KEYPASS
//                            only where the service needs them
//
// What goes into them is in bootstrap/SIGNING.ja.md. With none of them nothing
// is signed, and everything else works as it does otherwise. With only some of
// them, or when signing fails, this stops: a release is never unsigned by
// accident.
//
// OSUMIUM_SIGN_TRIAL=1 signs with a certificate that is made on the spot and
// that nobody trusts. It tries all of this without a key.
//
// Jsign (https://ebourg.github.io/jsign/) does the work. It needs Java, and
// runs on Linux too.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const JSIGN = "7.7";
const JSIGN_SHA256 = "61045bff112a523422fc0a8aa90b45c3606666608ad07b180809adc25dea4db1";

// Who says when it was signed, so that a signature is good for longer than its
// certificate.
const CLOCKS = {
  CERTUMCLOUD: "http://time.certum.pl",
  TRUSTEDSIGNING: "http://timestamp.acs.microsoft.com",
  ESIGNER: "http://ts.ssl.com",
};
const OTHER_CLOCK = "http://timestamp.digicert.com";

const NAMES = ["STORETYPE", "STOREPASS", "KEYSTORE", "ALIAS", "KEYPASS"].map((name) => `WINDOWS_SIGN_${name}`);

// What signs: "real", "trial", or null for nothing. Files that are needed go
// into the folder `work`.
export function prepare(work) {
  const given = NAMES.filter((name) => process.env[name]);
  const trial = process.env.OSUMIUM_SIGN_TRIAL === "1";
  if (given.length === 0 && !trial) return null;
  if (given.length > 0) {
    const missing = NAMES.slice(0, 2).filter((name) => !given.includes(name));
    if (missing.length > 0) throw new Error(`to sign for Windows, ${missing.join(" and ")} must be set too`);
  }
  const jar = join(work, "jsign.jar");
  if (!existsSync(jar)) {
    const url = `https://github.com/ebourg/jsign/releases/download/${JSIGN}/jsign-${JSIGN}.jar`;
    execFileSync("curl", ["-fsSL", "--retry", "3", "-o", `${jar}.part`, url]);
    if (createHash("sha256").update(readFileSync(`${jar}.part`)).digest("hex") !== JSIGN_SHA256) {
      throw new Error(`${url} does not have the checksum that is written here`);
    }
    renameSync(`${jar}.part`, jar);
  }
  process.env.OSUMIUM_JSIGN = jar;
  if (given.length > 0) {
    delete process.env.OSUMIUM_SIGN_TRIAL;
    return "real";
  }

  const [settings, key, certificate, store] = ["trial.cnf", "trial.key", "trial.crt", "trial.p12"].map((name) => join(work, name));
  const quiet = { stdio: ["ignore", "ignore", "pipe"] };
  // Windows takes no signature from a certificate that can make others, which
  // is what openssl makes when it is not told.
  writeFileSync(settings, `[req]
distinguished_name = name
x509_extensions = use
prompt = no
[name]
CN = Osumium trial
[use]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
`);
  execFileSync("openssl", [
    "req", "-x509", "-newkey", "rsa:3072", "-nodes", "-days", "2", "-config", settings, "-keyout", key, "-out", certificate,
  ], quiet);
  execFileSync("openssl", ["pkcs12", "-export", "-inkey", key, "-in", certificate, "-out", store, "-passout", "pass:trial"], quiet);
  Object.assign(process.env, {
    WINDOWS_SIGN_STORETYPE: "PKCS12", WINDOWS_SIGN_KEYSTORE: store, WINDOWS_SIGN_STOREPASS: "trial",
  });
  return "trial";
}

// Signs a file, after prepare.
export function sign(file) {
  const env = process.env;
  const kind = env.WINDOWS_SIGN_STORETYPE;
  const args = ["-jar", env.OSUMIUM_JSIGN, "--storetype", kind, "--alg", "SHA-256", "--name", "Osumium",
    "--url", "https://github.com/shitianliang1000-alt/osumium"];
  // Jsign reads the secrets itself: a command line is there for everyone to see.
  args.push("--storepass", "env:WINDOWS_SIGN_STOREPASS");
  if (env.WINDOWS_SIGN_KEYPASS) args.push("--keypass", "env:WINDOWS_SIGN_KEYPASS");
  if (env.WINDOWS_SIGN_KEYSTORE) args.push("--keystore", env.WINDOWS_SIGN_KEYSTORE);
  if (env.WINDOWS_SIGN_ALIAS) args.push("--alias", env.WINDOWS_SIGN_ALIAS);
  const trial = env.OSUMIUM_SIGN_TRIAL === "1";
  if (!trial) args.push("--tsaurl", CLOCKS[kind] ?? OTHER_CLOCK, "--tsmode", "RFC3161", "--tsretries", "5", "--tsretrywait", "10");
  for (let left = trial ? 0 : 2; ; left -= 1) {
    try {
      execFileSync("java", [...args, resolve(file)], { stdio: ["ignore", "inherit", "inherit"] });
      return;
    } catch {
      // (Not the error itself: it repeats the command.)
      if (left === 0) throw new Error(`${file} could not be signed`);
    }
    // Certum takes each one-time password once, and they change every 30
    // seconds.
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 35_000);
  }
}

// By itself it signs what it is given, for NSIS: pack.mjs has prepared it.
if (resolve(process.argv[1] ?? "") === fileURLToPath(import.meta.url)) {
  if (!process.env.OSUMIUM_JSIGN) {
    console.error("bootstrap/pack.mjs runs this, when there is something to sign with");
    process.exit(2);
  }
  try {
    for (const file of process.argv.slice(2)) sign(file);
  } catch (error) {
    console.error(error.message);
    process.exit(1);
  }
}
