//! The programs in tests/core show what Lang core does. The Rust version,
//! lang0 (bootstrap/lang0.py) and programs compiled by compiler/main.lang
//! must all print what the .out file next to each program says;
//! bootstrap/build.sh checks the other two.

use std::path::Path;
use std::process::Command;

#[test]
fn core_programs_print_what_they_should() {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/core");
    let mut programs: Vec<_> = std::fs::read_dir(&dir)
        .unwrap()
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| p.extension().is_some_and(|e| e == "lang"))
        .collect();
    programs.sort();
    assert!(programs.len() >= 8, "tests/core is missing programs");
    for program in programs {
        let name = program.file_stem().unwrap().to_string_lossy().to_string();
        // Each runs in a folder of its own, where it may write files.
        let work = std::env::temp_dir().join(format!("lang-core-{}-{}", std::process::id(), name));
        let _ = std::fs::remove_dir_all(&work);
        std::fs::create_dir_all(&work).unwrap();
        let out = Command::new(env!("CARGO_BIN_EXE_lang"))
            .current_dir(&work)
            .env("NO_COLOR", "1")
            .env_remove("LANG_MESSAGES")
            .env("LANG", "C")
            .arg("--allow")
            .arg(&program)
            .output()
            .unwrap();
        let _ = std::fs::remove_dir_all(&work);
        let got = String::from_utf8_lossy(&out.stdout).replace("\r\n", "\n");
        let want = std::fs::read_to_string(program.with_extension("out"))
            .unwrap()
            .replace("\r\n", "\n");
        assert_eq!(
            got,
            want,
            "{name}.lang printed something else; it said:\n{}",
            String::from_utf8_lossy(&out.stderr)
        );
        assert!(out.status.success(), "{name}.lang failed");
    }
}
