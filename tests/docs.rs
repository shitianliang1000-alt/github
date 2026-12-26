//! docs/reference.md matches src/reference.rs, and every example in it works.

use lang::caps::Caps;
use lang::diag;
use lang::interp::{Interp, Out};
use lang::parser::parse_program;
use lang::reference;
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
        for lang in lang::keywords::LANGS {
            let file = diag::add_source("<example>", e.example);
            let t = lang::translate::translate(e.example, file, lang)
                .unwrap_or_else(|err| panic!("{}\n{}", e.example, diag::render(&err)));
            assert_eq!(
                run(&t),
                e.result,
                "the example {} in {}:\n{}",
                e.example,
                lang,
                t
            );
        }
    }
}

/// A fenced block in a Markdown file.
struct Fence {
    info: String,
    body: String,
    /// Line numbers (1-based) of the opening and closing fences.
    open: usize,
    close: usize,
}

fn fences(markdown: &str) -> Vec<Fence> {
    let lines: Vec<&str> = markdown.lines().collect();
    let mut out = Vec::new();
    let mut i = 0;
    while i < lines.len() {
        if let Some(info) = lines[i].strip_prefix("```") {
            let mut end = i + 1;
            while end < lines.len() && !lines[end].starts_with("```") {
                end += 1;
            }
            out.push(Fence {
                info: info.trim().to_string(),
                body: lines[i + 1..end.min(lines.len())].join("\n"),
                open: i + 1,
                close: end + 1,
            });
            i = end + 1;
        } else {
            i += 1;
        }
    }
    out
}

/// Runs lang and gives its exit code and everything it printed. Its
/// output and its messages go to one file, so they come in the order a
/// terminal shows them.
fn lang_in(dir: &std::path::Path, args: &[&str]) -> (i32, String) {
    static RUNS: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
    let n = RUNS.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let log = std::env::temp_dir().join(format!("lang-doc-out-{}-{}", std::process::id(), n));
    let file = std::fs::File::create(&log).unwrap();
    let status = std::process::Command::new(env!("CARGO_BIN_EXE_lang"))
        .args(args)
        .current_dir(dir)
        .env("NO_COLOR", "1")
        .env("LANG", "C")
        .env_remove("LANG_MESSAGES")
        .stdin(std::process::Stdio::null())
        .stdout(file.try_clone().unwrap())
        .stderr(file)
        .status()
        .unwrap();
    let text = String::from_utf8_lossy(&std::fs::read(&log).unwrap()).to_string();
    let _ = std::fs::remove_file(&log);
    (status.code().unwrap_or(-1), text)
}

/// Shows the scratch folder as /home/you/project, as the docs do.
fn as_if_in_home(text: &str, dir: &std::path::Path) -> String {
    let mut out = text.to_string();
    let mut dirs = vec![dir.display().to_string()];
    if let Ok(real) = dir.canonicalize() {
        // Windows writes a real path as \\?\C:\…, and the question whether
        // a program may run shows it without that.
        let real = real.display().to_string();
        if let Some(plain) = real.strip_prefix(r"\\?\") {
            dirs.insert(0, plain.to_string());
        }
        dirs.insert(0, real);
    }
    for d in dirs {
        out = out.replace(&d, "/home/you/project");
    }
    // Windows separators, only inside the folder names just replaced.
    out.lines()
        .map(|l| match l.find("/home/you/project") {
            Some(i) => format!("{}{}", &l[..i], l[i..].replace('\\', "/")),
            None => l.to_string(),
        })
        .collect::<Vec<_>>()
        .join("\n")
}

/// Test summaries end with how long the tests took, which changes from
/// run to run: compare them as if they took no time.
fn without_timing(text: &str) -> String {
    text.lines()
        .map(|l| {
            let summary = l.contains("件成功") || l.contains(" passed, ");
            match l.rfind(['（', '(']) {
                Some(i) if summary && l.ends_with("秒）") => format!("{}（0.00 秒）", &l[..i]),
                Some(i) if summary && l.ends_with("s)") => format!("{}(0.00s)", &l[..i]),
                _ => l.to_string(),
            }
        })
        .collect::<Vec<_>>()
        .join("\n")
}

/// The commands an output block shows: lines starting with `$ lang`
/// each run a command whose output follows; without them the block is
/// what running the file prints.
fn commands(output: &str, file: &str) -> Vec<(Vec<String>, String)> {
    if !output.starts_with("$ lang") {
        return vec![(vec![file.to_string()], output.to_string())];
    }
    let mut out: Vec<(Vec<String>, String)> = Vec::new();
    for line in output.lines() {
        if let Some(cmd) = line.strip_prefix("$ lang") {
            out.push((
                cmd.split_whitespace().map(String::from).collect(),
                String::new(),
            ));
        } else if let Some((_, text)) = out.last_mut() {
            text.push_str(line);
            text.push('\n');
        }
    }
    out
}

/// Runs the commands an output block shows and compares what they print.
fn shown_output_matches(dir: &std::path::Path, output: &str, file: &str, place: &str) {
    for (args, want) in commands(output, file) {
        let args: Vec<&str> = args.iter().map(String::as_str).collect();
        let (_, got) = lang_in(dir, &args);
        assert_eq!(
            without_timing(&as_if_in_home(&got, dir)).trim_end(),
            without_timing(&want).trim_end(),
            "{}: lang {} printed something else",
            place,
            args.join(" ")
        );
    }
}

/// Every ```lang block in the README and the guides works:
///
/// - a ```text block right after it holds what running it prints, or,
///   with `$ lang …` lines, what those commands print;
/// - without one (or marked `no-run`) it must pass `lang check`.
///
/// `file=NAME` names the file the code is saved as (example.lang if not
/// given). Other blocks with `file=NAME`, such as a CSV, are saved too, so
/// the programs can read them.
///
/// A ```text block of `$ lang …` lines elsewhere is run where it stands,
/// with the files shown so far, and a block marked `from=NAME` must match
/// the file NAME that the programs so far have written.
#[test]
fn code_in_the_docs_works() {
    let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
    let mut checked = 0;
    for doc in [
        "README.md",
        "README.en.md",
        "docs/guide.ja.md",
        "docs/guide.en.md",
    ] {
        let dir = std::env::temp_dir().join(format!(
            "lang-doc-{}-{}",
            doc.replace('/', "-"),
            std::process::id()
        ));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let markdown = std::fs::read_to_string(root.join(doc)).unwrap();
        let lines: Vec<&str> = markdown.lines().collect();
        let all = fences(&markdown);
        // Blocks already compared as the output of the code before them.
        let mut outputs = std::collections::HashSet::new();
        for (k, f) in all.iter().enumerate() {
            let words: Vec<&str> = f.info.split_whitespace().collect();
            let file = words.iter().find_map(|w| w.strip_prefix("file="));
            let place = format!("{}:{}", doc, f.open);
            if words.contains(&"compiled-only") {
                // Only the compiler can do this: tests/windows.mjs has it.
                continue;
            }
            if words.first() != Some(&"lang") {
                if let Some(path) = file {
                    let target = dir.join(path);
                    std::fs::create_dir_all(target.parent().unwrap()).unwrap();
                    std::fs::write(target, format!("{}\n", f.body)).unwrap();
                } else if let Some(path) = words.iter().find_map(|w| w.strip_prefix("from=")) {
                    let have = std::fs::read_to_string(dir.join(path))
                        .unwrap_or_else(|e| panic!("{}: cannot read {}: {}", place, path, e));
                    assert_eq!(
                        have.trim_start_matches('\u{feff}')
                            .replace("\r\n", "\n")
                            .trim_end(),
                        f.body.trim_end(),
                        "{}: {} holds something else",
                        place,
                        path
                    );
                    checked += 1;
                } else if f.info == "text" && f.body.starts_with("$ lang") && !outputs.contains(&k)
                {
                    shown_output_matches(&dir, &f.body, "example.lang", &place);
                    checked += 1;
                }
                continue;
            }
            let name = file.unwrap_or("example.lang");
            std::fs::write(dir.join(name), format!("{}\n", f.body)).unwrap();
            let output = all.get(k + 1).filter(|next| {
                next.info == "text"
                    && lines[f.close..next.open - 1]
                        .iter()
                        .all(|l| l.trim().is_empty())
            });
            if output.is_some() {
                outputs.insert(k + 1);
            }
            match output {
                Some(out) if !words.contains(&"no-run") => {
                    shown_output_matches(&dir, &out.body, name, &place);
                }
                _ => {
                    let (code, got) = lang_in(&dir, &["check", name]);
                    assert_eq!(code, 0, "{}: lang check failed:\n{}", place, got);
                }
            }
            checked += 1;
        }
        let _ = std::fs::remove_dir_all(&dir);
    }
    assert!(checked >= 90, "only {} code blocks were checked", checked);
}
