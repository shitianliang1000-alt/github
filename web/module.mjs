// Builds the playground's WebAssembly module and says where it is. It needs
// Rust with the wasm32-unknown-unknown target:
//   rustup target add wasm32-unknown-unknown
import { execFileSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));

export function buildModule() {
  execFileSync("cargo", ["build", "--release", "--target", "wasm32-unknown-unknown"], { cwd: here, stdio: "inherit" });
  // Cargo says where it built the module (CARGO_TARGET_DIR may move it).
  const meta = JSON.parse(
    execFileSync("cargo", ["metadata", "--format-version", "1", "--no-deps"], { cwd: here, encoding: "utf8" }),
  );
  return join(meta.target_directory, "wasm32-unknown-unknown/release/lang_web.wasm");
}
