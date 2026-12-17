// Programs that call functions deeply need more stack than the 1 MiB a
// WebAssembly module gets by default.
fn main() {
    println!("cargo:rustc-link-arg-cdylib=-zstack-size=16777216");
}
