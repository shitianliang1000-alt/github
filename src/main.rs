//! The `kotoba` command.

mod repl;

use kotoba::ast::{Program, StmtKind};
use kotoba::caps::{self, Caps, Need};
use kotoba::check;
use kotoba::diag::{self, KError, Lang};
use kotoba::explain::{self, describe_need, Place};
use kotoba::interp::{self, Ctrl, Interp, Out};
use kotoba::keywords;
use kotoba::messages::{list, singular};
use kotoba::parser::parse_program;
use kotoba::reference;
use kotoba::t;
use kotoba::translate;
use kotoba::value::Value;
use std::cell::RefCell;
use std::collections::HashSet;
use std::io::{self, BufRead, IsTerminal, Read, Write};
use std::path::{Path, PathBuf};
use std::rc::Rc;
use std::time::Instant;

pub const VERSION: &str = env!("CARGO_PKG_VERSION");

pub const EXIT_ERROR: i32 = 1;
pub const EXIT_USAGE: i32 = 2;
pub const EXIT_DENIED: i32 = 3;

#[derive(Default)]
pub struct Opts {
    /// Message language chosen on the command line.
    pub lang: Option<Lang>,
    /// Grant the permissions a program declares without asking.
    pub allow: bool,
    pub to: Option<String>,
    pub output: Option<String>,
}

fn main() {
    std::panic::set_hook(Box::new(|info| {
        eprintln!(
            "{}",
            t!("internal error in kotoba (not a problem in your program). Please report it:")
        );
        eprintln!("  {}", info);
    }));
    // Deep recursion in Kotoba programs needs a deep native stack.
    let mut code = None;
    for size in [1usize << 30, 256 << 20, 64 << 20] {
        if let Ok(h) = std::thread::Builder::new()
            .name("kotoba".into())
            .stack_size(size)
            .spawn(real_main)
        {
            code = Some(h.join().unwrap_or(101));
            break;
        }
    }
    std::process::exit(code.unwrap_or_else(real_main));
}

/// A message language from a code, a name or a locale: "es", "español",
/// "日本語", "pt_BR.UTF-8", "zh-TW", "C" …
fn parse_lang(s: &str) -> Option<Lang> {
    let s = s.to_lowercase();
    if s == "c" || s == "posix" || s.starts_with("c.") {
        return Some(Lang::En);
    }
    let code = target_lang(&s).or_else(|| s.get(..2).and_then(target_lang))?;
    Lang::from_code(code)
}

/// The system's message language (KOTOBA_LANG, then the locale).
pub fn env_lang() -> Lang {
    if let Some(l) = std::env::var("KOTOBA_LANG")
        .ok()
        .and_then(|v| parse_lang(&v))
    {
        return l;
    }
    system_lang()
}

fn system_lang() -> Lang {
    for v in ["LC_ALL", "LC_MESSAGES", "LANG", "LANGUAGE"] {
        if let Ok(s) = std::env::var(v) {
            if !s.is_empty() {
                return parse_lang(&s).unwrap_or(Lang::En);
            }
        }
    }
    Lang::En
}

/// Messages follow the program: code in Spanish gets Spanish messages.
pub fn explicit_lang(opts: &Opts) -> Option<Lang> {
    opts.lang.or_else(|| {
        std::env::var("KOTOBA_LANG")
            .ok()
            .and_then(|v| parse_lang(&v))
    })
}

fn lang_for_source(opts: &Opts, src: &str) -> Lang {
    explicit_lang(opts)
        .or_else(|| check::message_lang(src))
        .unwrap_or_else(system_lang)
}

fn target_lang(s: &str) -> Option<&'static str> {
    let s = s.to_lowercase();
    let code = match s.as_str() {
        "ja" | "jp" | "japanese" | "日本語" | "nihongo" => "ja",
        "en" | "english" | "英語" => "en",
        "zh" | "cn" | "chinese" | "中文" | "中国語" | "汉语" | "漢語" => "zh",
        "ko" | "kr" | "korean" | "한국어" | "韓国語" => "ko",
        "es" | "spanish" | "español" | "espanol" | "スペイン語" => "es",
        "fr" | "french" | "français" | "francais" | "フランス語" => "fr",
        "pt" | "portuguese" | "português" | "portugues" | "ポルトガル語" => "pt",
        _ => return None,
    };
    keywords::LANGS.iter().copied().find(|l| *l == code)
}

fn parse_args(args: Vec<String>) -> Result<(Opts, Vec<String>), String> {
    let mut o = Opts::default();
    let mut pos = Vec::new();
    let mut it = args.into_iter();
    let value = |it: &mut std::vec::IntoIter<String>, flag: &str| {
        it.next().ok_or_else(|| t!("{} needs a value", flag))
    };
    while let Some(a) = it.next() {
        let (flag, inline) = match a.split_once('=') {
            Some((f, v)) if f.starts_with("--") => (f.to_string(), Some(v.to_string())),
            _ => (a.clone(), None),
        };
        match flag.as_str() {
            "--lang" | "-l" => {
                let v = match inline {
                    Some(v) => v,
                    None => value(&mut it, &flag)?,
                };
                o.lang = Some(parse_lang(&v).ok_or_else(|| {
                    t!(
                        "the message language must be one of ja en zh ko es fr pt (not {})",
                        v
                    )
                })?);
            }
            "--allow" | "--yes" | "-y" => o.allow = true,
            "--to" | "-t" => {
                o.to = Some(match inline {
                    Some(v) => v,
                    None => value(&mut it, &flag)?,
                })
            }
            "--output" | "-o" => {
                o.output = Some(match inline {
                    Some(v) => v,
                    None => value(&mut it, &flag)?,
                })
            }
            "--no-color" => diag::set_color(false),
            "--help" | "-h" => pos.insert(0, "help".to_string()),
            "--version" | "-V" => pos.insert(0, "version".to_string()),
            "-e" => pos.push("eval".to_string()),
            "--" => pos.extend(it.by_ref()),
            // After the program's file, other words belong to the program:
            // `kotoba run sum.ktb --verbose` gives it "--verbose".
            _ if program_named(&pos) => pos.push(a),
            f if f.starts_with('-') && f.len() > 1 && f.parse::<f64>().is_err() => {
                return Err(t!("unknown option: {}", f));
            }
            _ => pos.push(a),
        }
    }
    Ok((o, pos))
}

/// Has the command line named a program to run yet?
fn program_named(pos: &[String]) -> bool {
    match pos.first().map(|s| s.as_str()) {
        Some("run" | "実行") => pos.len() >= 2,
        Some(f) => f.ends_with(".ktb"),
        None => false,
    }
}

fn real_main() -> i32 {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if io::stderr().is_terminal() && std::env::var_os("NO_COLOR").is_none() {
        diag::set_color(true);
    }
    // Problems with the command line are told in the system's language.
    diag::set_lang(env_lang());
    let (opts, pos) = match parse_args(args) {
        Ok(x) => x,
        Err(message) => {
            eprintln!("kotoba: {}", message);
            eprintln!("{}", t!("usage: kotoba help"));
            return EXIT_USAGE;
        }
    };
    diag::set_lang(opts.lang.unwrap_or_else(env_lang));
    let rest = if pos.is_empty() { &pos[..] } else { &pos[1..] };
    match pos.first().map(|s| s.as_str()) {
        None => {
            if io::stdin().is_terminal() {
                repl::run(&opts)
            } else {
                let mut src = String::new();
                if io::stdin().read_to_string(&mut src).is_err() {
                    return EXIT_ERROR;
                }
                run_source("<stdin>", src, None, &opts, &[])
            }
        }
        Some("help" | "ヘルプ") => match rest.first() {
            None => {
                print_help();
                0
            }
            Some(name) => help_topic(name, explicit_lang(&opts).is_some()),
        },
        Some("version" | "バージョン") => {
            println!("kotoba {}", VERSION);
            0
        }
        Some("run" | "実行") => match rest.first() {
            Some(f) => run_file(f, &opts, &rest[1..]),
            None => usage(&t!("run needs a file to run")),
        },
        Some("test" | "テスト") => test_cmd(rest, &opts),
        Some("check" | "チェック" | "確認") => check_cmd(rest, &opts),
        Some("explain" | "説明") => match rest.first() {
            Some(f) => explain_cmd(f, &opts),
            None => usage(&t!("explain needs a file")),
        },
        Some("translate" | "翻訳") => match rest.first() {
            Some(f) => translate_cmd(f, &opts),
            None => usage(&t!("translate needs a file")),
        },
        Some("eval" | "計算") => {
            if rest.is_empty() {
                return usage(&t!("eval needs code, e.g. kotoba eval \"1 + 2\""));
            }
            run_source(
                "<eval>",
                rest.join(" "),
                None,
                &Opts {
                    allow: opts.allow,
                    lang: opts.lang,
                    ..Opts::default()
                },
                &[],
            )
        }
        Some(f) if Path::new(f).is_file() || f.ends_with(".ktb") => run_file(f, &opts, rest),
        Some(other) => usage(&t!("unknown command '{}'", other)),
    }
}

/// `kotoba help NAME`: a built-in function or a keyword, in any language.
/// A Japanese name is answered in Japanese unless a language was chosen.
pub fn help_topic(name: &str, lang_chosen: bool) -> i32 {
    let japanese_word = keywords::detect_langs(name).first() == Some(&"ja")
        || keywords::lookup(name, "ja").is_some()
        || keywords::builtin_canonical(name).map(|c| keywords::builtin_in(c, "ja")) == Some(name);
    if japanese_word && !lang_chosen {
        diag::set_lang(Lang::Ja);
    }
    if let Some(e) = reference::find(name) {
        print!("{}", reference::describe(e, diag::is_ja()));
        return 0;
    }
    for lang in keywords::LANGS {
        if let Some(kw) = keywords::lookup(name, lang) {
            let names: Vec<String> = keywords::LANGS
                .iter()
                .filter_map(|l| {
                    let s = keywords::spellings(kw, l);
                    (!s.is_empty())
                        .then(|| format!("{} ({})", s.join(" / "), keywords::lang_name(l)))
                })
                .collect();
            println!("{}", t!("'{}' is a keyword: {}", name, names.join(", ")));
            println!(
                "{}",
                t!("See docs/guide.en.md and docs/reference.md for how to use it.")
            );
            return 0;
        }
    }
    let message = match diag::suggest(name, interp::all_builtin_names()) {
        Some(s) => t!(
            "there is no function or keyword called '{}' (did you mean {}?)",
            name,
            s
        ),
        None => t!("there is no function or keyword called '{}'", name),
    };
    eprintln!("kotoba: {}", message);
    EXIT_USAGE
}

fn usage(message: &str) -> i32 {
    eprintln!("kotoba: {}", message);
    eprintln!("{}", t!("usage: kotoba help"));
    EXIT_USAGE
}

fn print_help() {
    let text = if diag::is_ja() {
        r#"Kotoba（言葉）— 誰でも読めて、安心して実行できるプログラミング言語

使い方:
  kotoba                         対話モード（1行ずつ試せます）
  kotoba ファイル.ktb             プログラムを実行
  kotoba run ファイル.ktb         同上
  kotoba test [ファイル…]         test ブロックを実行（省略時はフォルダ内すべて）
  kotoba check ファイル.ktb       実行せずに間違いを探す（未定義の名前・権限の宣言漏れなど）
  kotoba explain ファイル.ktb     プログラムが何をするか（権限・作用・単位）を説明
  kotoba translate ファイル.ktb --to en
                                 キーワードと関数名を別の言語に書き換える
                                 （ja en zh ko es fr pt）
  kotoba eval "1500 W * 3 h -> kWh"
                                 式をその場で計算

オプション:
  --lang 言語      メッセージの言語: ja en zh ko es fr pt
                   （既定: KOTOBA_LANG、プログラムの言語、LANG の順）
  --allow, -y      プログラムが宣言した権限（needs）を確認なしで許可
  --to 言語        translate の翻訳先
  -o ファイル      translate の出力先
  --no-color       色を付けない

終了コード: 0 成功 / 1 エラー・テスト失敗 / 2 使い方の誤り / 3 権限が許可されなかった
詳しくは https://github.com/shitianliang1000-alt/github の README をご覧ください。"#
    } else {
        r#"Kotoba — a programming language anyone can read and safely run

Usage:
  kotoba                         interactive mode (try one line at a time)
  kotoba file.ktb                run a program
  kotoba run file.ktb            same
  kotoba test [files…]           run test blocks (default: every .ktb file here)
  kotoba check file.ktb          find mistakes without running (unknown names,
                                 undeclared permissions, …)
  kotoba explain file.ktb        explain what a program does: permissions,
                                 effects of each function, units
  kotoba translate file.ktb --to ja
                                 rewrite keywords and built-in names in another
                                 language (ja en zh ko es fr pt)
  kotoba eval "1500 W * 3 h -> kWh"
                                 evaluate an expression

Options:
  --lang LANG      message language: ja en zh ko es fr pt (default:
                   KOTOBA_LANG, then the program's language, then LANG)
  --allow, -y      grant the permissions a program declares (needs) without asking
  --to LANG        target language for translate
  -o FILE          output file for translate
  --no-color       plain output

Exit codes: 0 ok / 1 error or failed test / 2 bad usage / 3 permission refused
More: see the README at https://github.com/shitianliang1000-alt/github"#
    };
    println!("{}", text);
}

pub struct Loaded {
    pub prog: Program,
    pub src: String,
    pub dir: PathBuf,
}

fn read_file(path: &str) -> Result<String, i32> {
    match std::fs::read(path) {
        Ok(bytes) => match kotoba::encoding::decode(&bytes) {
            Some((s, _)) => Ok(s),
            None => {
                eprintln!(
                    "kotoba: {}",
                    t!(
                        "'{}' cannot be read as text (save it as UTF-8, Shift_JIS or UTF-16)",
                        path
                    )
                );
                Err(EXIT_ERROR)
            }
        },
        Err(e) => {
            eprintln!("kotoba: {}", t!("cannot open '{}': {}", path, e));
            Err(EXIT_ERROR)
        }
    }
}

/// Parse a program and set the message language from it.
fn load(name: &str, src: String, dir: PathBuf, opts: &Opts) -> Result<Loaded, i32> {
    diag::set_lang(lang_for_source(opts, &src));
    let file = diag::add_source(name, &src);
    match parse_program(&src, file) {
        Ok(prog) => Ok(Loaded { prog, src, dir }),
        Err(e) => {
            eprint!("{}", diag::render(&e));
            Err(EXIT_ERROR)
        }
    }
}

fn load_file(path: &str, opts: &Opts) -> Result<Loaded, i32> {
    let src = read_file(path)?;
    load(path, src, folder_of(path), opts)
}

fn folder_of(path: &str) -> PathBuf {
    let p = Path::new(path)
        .parent()
        .map(Path::to_path_buf)
        .unwrap_or_default();
    if p.as_os_str().is_empty() {
        PathBuf::from(".")
    } else {
        p
    }
}

fn cwd() -> PathBuf {
    std::env::current_dir().unwrap_or_else(|_| PathBuf::from("."))
}

fn print_errors(errors: &[KError]) {
    for e in errors {
        eprint!("{}", diag::render(e));
    }
}

/// Ask the person before a program may touch files or the environment.
pub fn approve(needs: &[Need], opts: &Opts, base: &Path, can_ask: bool) -> bool {
    if needs.is_empty() || opts.allow {
        return true;
    }
    eprintln!("{}", t!("This program asks for permission to:"));
    for n in needs {
        eprintln!("  • {}", describe_need(n, base));
    }
    let interactive = can_ask && io::stdin().is_terminal() && io::stderr().is_terminal();
    if !interactive {
        eprintln!("{}", t!("To allow this, run again with --allow."));
        return false;
    }
    eprint!("{} ", t!("Allow? [y/N]"));
    let _ = io::stderr().flush();
    let mut line = String::new();
    if io::stdin().lock().read_line(&mut line).is_err() {
        return false;
    }
    let a = line.trim().to_lowercase();
    let ok = matches!(
        a.as_str(),
        "y" | "yes"
            | "ok"
            | "ｙ"
            | "はい"
            | "許可"
            | "是"
            | "好"
            | "예"
            | "네"
            | "s"
            | "sí"
            | "si"
            | "o"
            | "oui"
            | "sim"
    );
    if !ok {
        eprintln!("{}", t!("Not allowed, so the program was not run."));
    }
    ok
}

fn report_ctrl(c: Ctrl) -> i32 {
    match interp::ctrl_to_error(c) {
        Ok(e) => {
            eprint!("{}", diag::render(&e));
            EXIT_ERROR
        }
        Err(code) => code,
    }
}

/// Static checks that must pass before a program runs.
fn precheck(l: &Loaded) -> Result<Vec<Need>, i32> {
    let report = check::check(&l.prog, &HashSet::new());
    if !report.errors.is_empty() {
        print_errors(&report.errors);
        eprintln!("{}", check::not_run_message(report.errors.len()));
        return Err(EXIT_ERROR);
    }
    Ok(caps::collect_needs(&l.prog).unwrap_or_default())
}

fn run_file(path: &str, opts: &Opts, args: &[String]) -> i32 {
    let src = match read_file(path) {
        Ok(s) => s,
        Err(c) => return c,
    };
    run_source(path, src, Some(folder_of(path)), opts, args)
}

/// Run a whole program. `dir` is the folder imports are relative to.
fn run_source(name: &str, src: String, dir: Option<PathBuf>, opts: &Opts, args: &[String]) -> i32 {
    let is_eval = name == "<eval>";
    let can_ask = name != "<stdin>";
    let l = match load(name, src, dir.unwrap_or_else(cwd), opts) {
        Ok(l) => l,
        Err(c) => return c,
    };
    let needs = match precheck(&l) {
        Ok(n) => n,
        Err(c) => return c,
    };
    let base = cwd();
    if !approve(&needs, opts, &base, can_ask) {
        return EXIT_DENIED;
    }
    let mut it = Interp::new(
        Caps::grant(&needs, &base).for_lang(check::main_language(&l.src).unwrap_or("en")),
        l.dir.clone(),
    );
    it.args = args.to_vec();
    match it.run_program(&l.prog) {
        Ok(v) => {
            if is_eval && !matches!(v, Value::Nil) {
                it.write_out(&format!("{}\n", v.display()));
            }
            0
        }
        Err(c) => report_ctrl(c),
    }
}

fn has_tests(prog: &Program) -> bool {
    prog.stmts
        .iter()
        .any(|s| matches!(s.kind, StmtKind::Test { .. }))
}

/// A file name the way people type it: `./a.ktb`, or `.\a.ktb` on Windows,
/// shows as `a.ktb`.
fn shown_name(path: &Path) -> String {
    path.strip_prefix(".").unwrap_or(path).display().to_string()
}

fn find_ktb(dir: &Path, out: &mut Vec<PathBuf>) {
    let mut entries: Vec<PathBuf> = match std::fs::read_dir(dir) {
        Ok(rd) => rd.filter_map(|e| e.ok().map(|e| e.path())).collect(),
        Err(_) => return,
    };
    entries.sort();
    for p in entries {
        let name = p
            .file_name()
            .map(|n| n.to_string_lossy().to_string())
            .unwrap_or_default();
        if p.is_dir() {
            if !name.starts_with('.') && name != "target" && name != "node_modules" {
                find_ktb(&p, out);
            }
        } else if name.ends_with(".ktb") {
            out.push(p);
        }
    }
}

fn test_cmd(args: &[String], opts: &Opts) -> i32 {
    let explicit = !args.is_empty();
    let mut files = Vec::new();
    if args.is_empty() {
        find_ktb(Path::new("."), &mut files);
    } else {
        for a in args {
            let p = PathBuf::from(a);
            if p.is_dir() {
                find_ktb(&p, &mut files);
            } else {
                files.push(p);
            }
        }
    }
    let start = Instant::now();
    let (mut passed, mut failed, mut files_run) = (0usize, 0usize, 0usize);
    let base = cwd();
    for path in &files {
        let shown = shown_name(path);
        let l = match load_file(&shown, opts) {
            Ok(l) => l,
            Err(_) => {
                failed += 1;
                continue;
            }
        };
        if !has_tests(&l.prog) {
            if explicit {
                println!("{}: {}", shown, t!("no tests"));
            }
            continue;
        }
        files_run += 1;
        println!("{}", shown);
        let needs = match precheck(&l) {
            Ok(n) => n,
            Err(_) => {
                failed += 1;
                continue;
            }
        };
        if !approve(&needs, opts, &base, true) {
            failed += 1;
            continue;
        }
        let mut it = Interp::new(
            Caps::grant(&needs, &base).for_lang(check::main_language(&l.src).unwrap_or("en")),
            l.dir.clone(),
        );
        it.collect_tests = true;
        let setup = Rc::new(RefCell::new(String::new()));
        it.out = Out::Capture(setup.clone());
        if let Err(c) = it.run_program(&l.prog) {
            println!("  ✗ {}", t!("the file itself failed before the tests"));
            match interp::ctrl_to_error(c) {
                Ok(e) => print!("{}", indent(&diag::render(&e))),
                Err(code) => println!("    exit({})", code),
            }
            failed += 1;
            continue;
        }
        let tests = std::mem::take(&mut it.tests);
        for t in tests {
            let buf = Rc::new(RefCell::new(String::new()));
            it.out = Out::Capture(buf.clone());
            let r = it.run_test(t);
            match r.error {
                None => {
                    passed += 1;
                    println!("  {} {}", paint_ok("✓"), r.name);
                }
                Some(e) => {
                    failed += 1;
                    println!("  {} {}", paint_bad("✗"), r.name);
                    print!("{}", indent(&diag::render(&e)));
                    let out = buf.borrow();
                    if !out.is_empty() {
                        println!("    {}", t!("--- output of this test ---"));
                        print!("{}", indent(&out));
                        if !out.ends_with('\n') {
                            println!();
                        }
                    }
                }
            }
        }
    }
    let secs = start.elapsed().as_secs_f64();
    if files_run == 0 && failed == 0 {
        println!("{}", t!("No tests found."));
        return 0;
    }
    let summary = t!(
        "{} passed, {} failed ({}s)",
        passed,
        failed,
        format!("{:.2}", secs)
    );
    println!(
        "\n{}",
        if failed == 0 {
            paint_ok(&summary)
        } else {
            paint_bad(&summary)
        }
    );
    if failed == 0 {
        0
    } else {
        EXIT_ERROR
    }
}

fn indent(s: &str) -> String {
    s.lines().map(|l| format!("    {}\n", l)).collect()
}

fn color_on() -> bool {
    io::stdout().is_terminal() && std::env::var_os("NO_COLOR").is_none()
}

fn paint_ok(s: &str) -> String {
    if color_on() {
        format!("\x1b[32m{}\x1b[0m", s)
    } else {
        s.to_string()
    }
}

fn paint_bad(s: &str) -> String {
    if color_on() {
        format!("\x1b[31m{}\x1b[0m", s)
    } else {
        s.to_string()
    }
}

fn check_cmd(args: &[String], opts: &Opts) -> i32 {
    let mut files = Vec::new();
    if args.is_empty() {
        find_ktb(Path::new("."), &mut files);
    } else {
        files.extend(args.iter().map(PathBuf::from));
    }
    let (mut errors, mut warnings) = (0usize, 0usize);
    for path in &files {
        let shown = shown_name(path);
        let l = match load_file(&shown, opts) {
            Ok(l) => l,
            Err(_) => {
                errors += 1;
                continue;
            }
        };
        let r = check::check(&l.prog, &HashSet::new());
        for e in &r.errors {
            eprint!("{}", diag::render(e));
        }
        for w in &r.warnings {
            eprint!("{}", diag::render_warning(w));
        }
        errors += r.errors.len();
        warnings += r.warnings.len();
    }
    let n = files.len();
    if errors == 0 && warnings == 0 {
        println!(
            "{}",
            paint_ok(&if singular(n) {
                t!("✓ no problems found ({} file)", n)
            } else {
                t!("✓ no problems found ({} files)", n)
            })
        );
    } else {
        eprintln!(
            "{}",
            list(&[explain::errors(errors), explain::warnings(warnings)])
        );
    }
    if errors > 0 {
        EXIT_ERROR
    } else {
        0
    }
}

fn explain_cmd(path: &str, opts: &Opts) -> i32 {
    let l = match load_file(path, opts) {
        Ok(l) => l,
        Err(c) => return c,
    };
    let file = diag::add_source(path, &l.src);
    let base = cwd();
    print!(
        "{}",
        explain::report(&l.prog, &l.src, file, &Place::File { path, base: &base })
    );
    0
}

fn translate_cmd(path: &str, opts: &Opts) -> i32 {
    let to = match opts.to.as_deref() {
        Some(t) => match target_lang(t) {
            Some(l) => l,
            None => return usage(&t!("unknown target language: {} (ja en zh ko es fr pt)", t)),
        },
        None => return usage(&t!("choose a target language with --to (e.g. --to ja)")),
    };
    let src = match read_file(path) {
        Ok(s) => s,
        Err(c) => return c,
    };
    diag::set_lang(lang_for_source(opts, &src));
    let file = diag::add_source(path, &src);
    let t = match translate::translate(&src, file, to) {
        Ok(t) => t,
        Err(e) => {
            eprint!("{}", diag::render(&e));
            return EXIT_ERROR;
        }
    };
    for (old, new) in &t.renamed {
        eprintln!(
            "{}",
            t!(
                "note: renamed '{}' to '{}' (it is a word in the target language)",
                old,
                new
            )
        );
    }
    match &opts.output {
        Some(out) => {
            if let Err(e) = std::fs::write(out, &t.text) {
                eprintln!("kotoba: {}", t!("cannot write '{}': {}", out, e));
                return EXIT_ERROR;
            }
            0
        }
        None => {
            print!("{}", t.text);
            0
        }
    }
}
