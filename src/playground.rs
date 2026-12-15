//! Kotoba inside a web page: what the playground's buttons do (see web/).
//!
//! A page has no files, no environment variables and no keyboard to wait
//! on. So a program there gets no permissions, `input` reads the lines
//! typed into a box on the page, and a program that runs too long is
//! stopped with a message instead of freezing the page.
//!
//! Everything here also works natively, so it is tested with the rest.

use crate::ast::StmtKind;
use crate::caps::{self, Caps};
use crate::check;
use crate::diag::{self, tr, Lang};
use crate::explain::{self, Place};
use crate::interp::{self, Interp, Out};
use crate::parser::parse_program;
use crate::translate;
use std::cell::RefCell;
use std::collections::HashSet;
use std::path::PathBuf;
use std::rc::Rc;

/// How many blocks (loop rounds, branches, function bodies) one button
/// press may run. Ordinary programs use far fewer; a loop that never
/// ends reaches it in a few seconds.
pub const STEP_BUDGET: u64 = 5_000_000;

/// How deeply functions may call each other. A browser gives a page about
/// 1 MB of stack, against the terminal's 1 GB; each level of a Kotoba
/// call takes 1 to 3 KB of it.
pub const MAX_DEPTH: usize = 300;

/// What the page shows after a button press.
#[derive(Debug, Default)]
pub struct Outcome {
    /// The program's output, a report, or translated code.
    pub text: String,
    /// Notes to show with it, such as names a translation changed.
    pub notes: String,
    /// False when the program stopped with an error or a test failed.
    pub ok: bool,
}

impl Outcome {
    fn failed(text: String) -> Outcome {
        Outcome {
            text,
            notes: String::new(),
            ok: false,
        }
    }
}

/// Set up messages for one button press and register the program.
fn begin(src: &str, page: Lang) -> u32 {
    diag::set_color(false);
    diag::clear_sources();
    // As in the terminal: Japanese code gets Japanese messages; otherwise
    // the page's language decides.
    diag::set_lang(check::message_lang(src).unwrap_or(page));
    diag::add_source(tr("プログラム", "program"), src)
}

/// Parse and check a program, or say why it cannot run in a page.
fn prepare(src: &str, file: u32) -> Result<crate::ast::Program, String> {
    let prog = parse_program(src, file).map_err(|e| diag::render(&e))?;
    let report = check::check(&prog, &HashSet::new());
    if !report.errors.is_empty() {
        let mut text: String = report.errors.iter().map(diag::render).collect();
        text.push_str(&check::not_run_message(report.errors.len()));
        text.push('\n');
        return Err(text);
    }
    let needs = caps::collect_needs(&prog).unwrap_or_default();
    if !needs.is_empty() {
        let mut text = String::from(tr(
            "このプログラムは次の権限を求めています:\n",
            "This program asks for permission to:\n",
        ));
        for n in &needs {
            text.push_str(&format!("  • {}\n", n.describe()));
        }
        text.push_str(tr(
            "\nこのページの中では、ファイルや環境変数は使えません。\n\
             自分のパソコンに kotoba を入れて実行してください（README を参照）。\n",
            "\nPrograms in this page cannot use files or environment variables.\n\
             Install kotoba on your computer to run it (see the README).\n",
        ));
        return Err(text);
    }
    Ok(prog)
}

/// An interpreter for a page: no permissions, output kept, limits set.
fn interp_for(src: &str, out: Rc<RefCell<String>>) -> Interp {
    let mut it = Interp::new(
        Caps::none().for_lang(check::main_language(src).unwrap_or("en")),
        PathBuf::from("."),
    );
    it.out = Out::Capture(out);
    it.step_budget = Some(STEP_BUDGET);
    it.max_depth = MAX_DEPTH;
    it.given_input = Some(std::collections::VecDeque::new());
    it
}

fn add_line(text: &mut String, line: &str) {
    if !text.is_empty() && !text.ends_with('\n') {
        text.push('\n');
    }
    text.push_str(line);
}

/// The Run button. `input` holds the lines `input` reads, one per line.
pub fn run(src: &str, page: Lang, input: &str) -> Outcome {
    let file = begin(src, page);
    let prog = match prepare(src, file) {
        Ok(p) => p,
        Err(text) => return Outcome::failed(text),
    };
    let out = Rc::new(RefCell::new(String::new()));
    let mut it = interp_for(src, out.clone());
    it.given_input = Some(input.lines().map(String::from).collect());
    let result = it.run_program(&prog);
    let mut text = out.borrow().clone();
    let ok = match result {
        Ok(_) => true,
        Err(c) => match interp::ctrl_to_error(c) {
            Ok(e) => {
                add_line(&mut text, &diag::render(&e));
                false
            }
            Err(code) => code == 0,
        },
    };
    Outcome {
        text,
        notes: String::new(),
        ok,
    }
}

fn indent(s: &str) -> String {
    s.lines().map(|l| format!("    {}\n", l)).collect()
}

/// The Test button: runs the program's `test` blocks, as `kotoba test` does.
pub fn test(src: &str, page: Lang) -> Outcome {
    let file = begin(src, page);
    let prog = match prepare(src, file) {
        Ok(p) => p,
        Err(text) => return Outcome::failed(text),
    };
    if !prog
        .stmts
        .iter()
        .any(|s| matches!(s.kind, StmtKind::Test { .. }))
    {
        return Outcome {
            text: tr(
                "このプログラムにはテストがありません。\n",
                "This program has no tests.\n",
            )
            .to_string(),
            notes: String::new(),
            ok: true,
        };
    }
    let setup = Rc::new(RefCell::new(String::new()));
    let mut it = interp_for(src, setup);
    it.collect_tests = true;
    let mut text = String::new();
    if let Err(c) = it.run_program(&prog) {
        text.push_str(&format!(
            "  ✗ {}\n",
            tr(
                "テスト前の準備（プログラム本体）で失敗しました",
                "the program itself failed before the tests"
            )
        ));
        match interp::ctrl_to_error(c) {
            Ok(e) => text.push_str(&indent(&diag::render(&e))),
            Err(code) => text.push_str(&format!("    exit({})\n", code)),
        }
        return Outcome::failed(text);
    }
    let (mut passed, mut failed) = (0usize, 0usize);
    for t in std::mem::take(&mut it.tests) {
        let buf = Rc::new(RefCell::new(String::new()));
        it.out = Out::Capture(buf.clone());
        // Each test gets the whole budget, so one slow test does not fail the rest.
        it.step_budget = Some(STEP_BUDGET);
        let r = it.run_test(t);
        match r.error {
            None => {
                passed += 1;
                text.push_str(&format!("  ✓ {}\n", r.name));
            }
            Some(e) => {
                failed += 1;
                text.push_str(&format!("  ✗ {}\n", r.name));
                text.push_str(&indent(&diag::render(&e)));
                let out = buf.borrow();
                if !out.is_empty() {
                    text.push_str(&format!(
                        "    {}\n",
                        tr("--- このテストの出力 ---", "--- output of this test ---")
                    ));
                    text.push_str(&indent(&out));
                }
            }
        }
    }
    text.push_str(&if diag::is_ja() {
        format!("\n結果: {} 件成功、{} 件失敗\n", passed, failed)
    } else {
        format!("\n{} passed, {} failed\n", passed, failed)
    });
    Outcome {
        text,
        notes: String::new(),
        ok: failed == 0,
    }
}

/// The Explain button: what the program would do, before it runs.
pub fn explain(src: &str, page: Lang) -> Outcome {
    let file = begin(src, page);
    match parse_program(src, file) {
        Ok(prog) => Outcome {
            text: explain::report(&prog, src, file, &Place::Page),
            notes: String::new(),
            ok: true,
        },
        Err(e) => Outcome::failed(diag::render(&e)),
    }
}

/// The Translate button: the same program with keywords and built-in
/// names in another language (`to` is a code such as "en" or "ja").
pub fn translate(src: &str, to: &str, page: Lang) -> Outcome {
    let file = begin(src, page);
    let to = match crate::keywords::LANGS.iter().find(|l| **l == to) {
        Some(l) => *l,
        None => {
            return Outcome::failed(format!(
                "{} {}\n",
                tr("翻訳先の言語がわかりません:", "unknown target language:"),
                to
            ))
        }
    };
    match translate::translate(src, file, to) {
        Ok(t) => {
            let mut notes = String::new();
            for (old, new) in &t.renamed {
                notes.push_str(&if diag::is_ja() {
                    format!(
                        "注意: 「{}」は翻訳先の言語の単語と重なるため「{}」に変えました\n",
                        old, new
                    )
                } else {
                    format!(
                        "note: renamed '{}' to '{}' (it is a word in the target language)\n",
                        old, new
                    )
                });
            }
            Outcome {
                text: t.text,
                notes,
                ok: true,
            }
        }
        Err(e) => Outcome::failed(diag::render(&e)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn output_is_kept_for_the_page() {
        let o = run("表示(0.1 + 0.2)\n表示(1500 W * 3 h -> kWh)", Lang::En, "");
        assert!(o.ok, "{}", o.text);
        assert_eq!(o.text, "0.3\n4.5 kWh\n");
    }

    #[test]
    fn input_reads_the_lines_from_the_page() {
        let src = "name = input(\"Name? \")\nage = input(\"Age? \")\nprint(\"Hi {name} ({age})\")\nprint(input())";
        let o = run(src, Lang::En, "Ana\n30\n");
        assert!(o.ok, "{}", o.text);
        // Each line shows after its question, as if typed; then input runs out.
        assert_eq!(o.text, "Name? Ana\nAge? 30\nHi Ana (30)\nnil\n");
    }

    #[test]
    fn a_loop_that_never_ends_is_stopped() {
        let o = run("n = 0\nwhile true {\n  n = n + 1\n}\n", Lang::En, "");
        assert!(!o.ok);
        assert!(
            o.text
                .contains("stopped here: the program was taking too long"),
            "{}",
            o.text
        );
        // It points into the loop.
        assert!(o.text.contains("--> program:3:3"), "{}", o.text);
        let o = run("繰り返す {\n  x = 1\n}\n", Lang::En, "");
        assert!(o.text.contains("時間がかかりすぎる"), "{}", o.text);
    }

    #[test]
    fn deep_recursion_is_stopped_cleanly() {
        // The page gives programs a large stack (web/build.rs); so does this test.
        let o = std::thread::Builder::new()
            .stack_size(256 << 20)
            .spawn(|| run("fn f(n) {\n  return f(n + 1)\n}\nf(0)\n", Lang::En, ""))
            .unwrap()
            .join()
            .unwrap();
        assert!(!o.ok);
        assert!(
            o.text.contains(&format!("({} levels)", MAX_DEPTH)),
            "{}",
            o.text
        );
    }

    #[test]
    fn programs_that_need_files_are_not_run() {
        let o = run(
            "needs files.read \"./data\"\nprint(read_text(\"data/a.txt\"))\n",
            Lang::En,
            "",
        );
        assert!(!o.ok);
        assert!(
            o.text
                .starts_with("This program asks for permission to:\n  • read files: ./data\n"),
            "{}",
            o.text
        );
        assert!(o.text.contains("Install kotoba"), "{}", o.text);
        // Even without `needs`, a page grants nothing.
        let o = run("print(read_text(\"a.txt\"))\n", Lang::En, "");
        assert!(!o.ok);
    }

    #[test]
    fn problems_stop_the_program_before_it_runs() {
        let o = run("print(\"start\")\nprint(nmae)\n", Lang::En, "");
        assert!(!o.ok);
        assert!(!o.text.contains("start"), "{}", o.text);
        assert!(
            o.text.ends_with("not run: 1 problem found.\n"),
            "{}",
            o.text
        );
    }

    #[test]
    fn tests_run_from_the_page() {
        let src = "fn double(x) {\n  return x * 2\n}\ntest \"doubles\" {\n  expect double(21) == 42\n}\ntest \"wrong\" {\n  print(\"checking\")\n  expect double(2) == 5\n}\n";
        let o = test(src, Lang::En);
        assert!(!o.ok);
        assert!(o.text.starts_with("  ✓ doubles\n  ✗ wrong\n"), "{}", o.text);
        assert!(
            o.text
                .contains("    --- output of this test ---\n    checking\n"),
            "{}",
            o.text
        );
        assert!(o.text.ends_with("\n1 passed, 1 failed\n"), "{}", o.text);
        let o = test("print(1)\n", Lang::Ja);
        assert!(o.ok);
        assert_eq!(o.text, "このプログラムにはテストがありません。\n");
    }

    #[test]
    fn explain_names_the_page_not_a_file() {
        let o = explain("needs env\nprint(env(\"HOME\"))\n", Lang::En);
        assert!(o.ok);
        assert!(
            o.text
                .starts_with("This program (2 lines, written in English)\n"),
            "{}",
            o.text
        );
        assert!(
            o.text.contains("  • read environment variables\n"),
            "{}",
            o.text
        );
        assert!(
            o.text.contains("(run them with the Test button)"),
            "{}",
            o.text
        );
        // Japanese code gets Japanese messages, and the problems are listed.
        let o = explain("表示(なまえ)\n", Lang::En);
        assert!(
            o.text
                .contains("⚠ 問題 1 件、警告 0 件があります\n\nエラー["),
            "{}",
            o.text
        );
    }

    #[test]
    fn translate_gives_code_and_notes() {
        let o = translate("print(\"hi\")\n", "ja", Lang::En);
        assert!(o.ok);
        assert_eq!(o.text, "表示(\"hi\")\n");
        let o = translate("print(1)\n", "xx", Lang::En);
        assert!(!o.ok);
    }
}
