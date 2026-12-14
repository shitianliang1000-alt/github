//! docs/reference.md matches src/reference.rs, and every example in it works.

use kotoba::caps::Caps;
use kotoba::diag;
use kotoba::interp::{Interp, Out};
use kotoba::parser::parse_program;
use kotoba::reference;
use std::cell::RefCell;
use std::rc::Rc;

#[test]
fn reference_doc_is_up_to_date() {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/docs/reference.md");
    let want = reference::markdown();
    if std::env::var_os("UPDATE_DOCS").is_some() {
        std::fs::write(path, &want).unwrap();
        return;
    }
    let have = std::fs::read_to_string(path).unwrap_or_default();
    assert!(
        have == want,
        "docs/reference.md is out of date: run UPDATE_DOCS=1 cargo test --test docs"
    );
}

/// Runs code and gives what it printed, or else the REPL's view of its value.
fn run(src: &str) -> String {
    let file = diag::add_source("<example>", src);
    let prog =
        parse_program(src, file).unwrap_or_else(|err| panic!("{}\n{}", src, diag::render(&err)));
    let printed = Rc::new(RefCell::new(String::new()));
    let mut it = Interp::new(Caps::none(), std::env::temp_dir());
    it.out = Out::Capture(printed.clone());
    let value = match it.run_program(&prog) {
        Ok(v) => v,
        Err(_) => panic!("the example failed:\n{}", src),
    };
    let printed = printed.borrow().trim_end().to_string();
    if printed.is_empty() {
        value.repr()
    } else {
        printed
    }
}

#[test]
fn reference_examples_give_the_results_shown() {
    for e in reference::entries() {
        if e.example.is_empty() {
            continue;
        }
        if e.result.is_empty() {
            // Time, chance and files vary: the example only has to parse.
            let file = diag::add_source("<example>", e.example);
            if let Err(err) = parse_program(e.example, file) {
                panic!("{}\n{}", e.example, diag::render(&err));
            }
            continue;
        }
        assert_eq!(run(e.example), e.result, "the example {}", e.example);
    }
}

#[test]
fn reference_examples_work_in_every_language() {
    for e in reference::entries().filter(|e| !e.result.is_empty()) {
        for lang in kotoba::keywords::LANGS {
            let file = diag::add_source("<example>", e.example);
            let t = kotoba::translate::translate(e.example, file, lang)
                .unwrap_or_else(|err| panic!("{}\n{}", e.example, diag::render(&err)));
            assert_eq!(
                run(&t.text),
                e.result,
                "the example {} in {}:\n{}",
                e.example,
                lang,
                t.text
            );
        }
    }
}
