//! End-to-end tests: run the `lang` command the way people do.

use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Output, Stdio};

const LANGS: [&str; 7] = ["ja", "en", "zh", "ko", "es", "fr", "pt"];

fn lang() -> Command {
    let mut c = Command::new(env!("CARGO_BIN_EXE_lang"));
    c.env("NO_COLOR", "1")
        .env_remove("LANG_MESSAGES")
        .env("LANG", "C");
    c
}

fn examples_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("examples")
}

fn examples() -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = std::fs::read_dir(examples_dir())
        .unwrap()
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| p.extension().is_some_and(|e| e == "lang"))
        .collect();
    v.sort();
    assert!(v.len() >= 5, "examples are missing");
    v
}

fn run_in(dir: &Path, args: &[&str], stdin: Option<&str>) -> Output {
    let mut c = lang();
    c.current_dir(dir).args(args);
    c.stdin(if stdin.is_some() {
        Stdio::piped()
    } else {
        Stdio::null()
    });
    c.stdout(Stdio::piped()).stderr(Stdio::piped());
    let mut child = c.spawn().expect("lang runs");
    if let Some(text) = stdin {
        child
            .stdin
            .take()
            .unwrap()
            .write_all(text.as_bytes())
            .unwrap();
    }
    child.wait_with_output().unwrap()
}

fn text(b: &[u8]) -> String {
    String::from_utf8_lossy(b).replace("\r\n", "\n")
}

fn expected(example: &Path) -> String {
    std::fs::read_to_string(example.with_extension("out"))
        .unwrap()
        .replace("\r\n", "\n")
}

/// docs/units.md lists every unit, and a program in Lang checks that each is
/// worth what the page says.
#[test]
fn units_are_worth_what_their_page_says() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR"));
    let page = std::fs::read_to_string(root.join("docs/units.md")).unwrap();
    for name in lang::units::known_names() {
        assert!(page.contains(&format!("`{}`", name)), "{} is missing", name);
    }
    let out = run_in(root, &["--allow", "tests/units.lang"], None);
    assert!(out.status.success(), "{}", text(&out.stderr));
}

#[test]
fn examples_print_what_they_should() {
    for ex in examples() {
        let name = ex.file_name().unwrap().to_str().unwrap();
        let out = run_in(&examples_dir(), &["--allow", name], None);
        assert!(
            out.status.success(),
            "{} failed:\n{}",
            name,
            text(&out.stderr)
        );
        assert_eq!(text(&out.stdout), expected(&ex), "output of {}", name);
    }
}

#[test]
fn example_tests_pass_and_check_is_clean() {
    for ex in examples() {
        let name = ex.file_name().unwrap().to_str().unwrap();
        let out = run_in(&examples_dir(), &["test", "--allow", name], None);
        assert!(
            out.status.success(),
            "tests in {} failed:\n{}",
            name,
            text(&out.stdout)
        );
        let out = run_in(&examples_dir(), &["check", name], None);
        assert!(
            out.status.success(),
            "check {}:\n{}",
            name,
            text(&out.stderr)
        );
    }
}

/// Every example, translated into every language, still prints the same thing.
#[test]
fn translations_behave_identically() {
    for ex in examples() {
        let name = ex.file_name().unwrap().to_str().unwrap();
        for lang in LANGS {
            let tr = run_in(&examples_dir(), &["translate", name, "--to", lang], None);
            assert!(
                tr.status.success(),
                "translate {} to {}: {}",
                name,
                lang,
                text(&tr.stderr)
            );
            let program = text(&tr.stdout);
            let out = run_in(&examples_dir(), &["--allow"], Some(&program));
            assert!(
                out.status.success(),
                "{} in {} failed:\n{}\n--- program ---\n{}",
                name,
                lang,
                text(&out.stderr),
                program
            );
            assert_eq!(
                text(&out.stdout),
                expected(&ex),
                "{} translated to {}:\n{}",
                name,
                lang,
                program
            );
        }
    }
}

fn scratch(name: &str) -> PathBuf {
    let d = std::env::temp_dir().join(format!("lang-cli-{}-{}", std::process::id(), name));
    let _ = std::fs::remove_dir_all(&d);
    std::fs::create_dir_all(&d).unwrap();
    d
}

#[test]
fn permissions_are_asked_for_and_enforced() {
    let d = scratch("perm");
    std::fs::create_dir_all(d.join("data")).unwrap();
    std::fs::write(d.join("data/a.txt"), "secret-free text").unwrap();
    std::fs::write(d.join("outside.txt"), "do not read").unwrap();
    std::fs::write(
        d.join("ok.lang"),
        "needs files.read \"./data\"\nprint(read_text(\"data/a.txt\"))\n",
    )
    .unwrap();
    std::fs::write(
        d.join("escape.lang"),
        "needs files.read \"./data\"\nprint(read_text(\"data/../outside.txt\"))\n",
    )
    .unwrap();
    std::fs::write(
        d.join("undeclared.lang"),
        "print(read_text(\"outside.txt\"))\n",
    )
    .unwrap();

    // Not interactive and no --allow: refuse, run nothing.
    let out = run_in(&d, &["ok.lang"], None);
    assert_eq!(out.status.code(), Some(3));
    assert!(text(&out.stdout).is_empty());
    assert!(text(&out.stderr).contains("--allow"));

    let out = run_in(&d, &["--allow", "ok.lang"], None);
    assert!(out.status.success());
    assert_eq!(text(&out.stdout), "secret-free text\n");

    // `..` cannot leave the declared folder.
    let out = run_in(&d, &["--allow", "escape.lang"], None);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        text(&out.stderr).contains("outside the folders"),
        "{}",
        text(&out.stderr)
    );
    assert!(!text(&out.stdout).contains("do not read"));

    // Using a file function without declaring it is caught before running.
    let out = run_in(&d, &["--allow", "undeclared.lang"], None);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        text(&out.stderr).contains("needs files.read"),
        "{}",
        text(&out.stderr)
    );
}

#[test]
fn eval_exit_codes_and_usage() {
    let d = examples_dir();
    let out = run_in(&d, &["eval", "1500 W * 3 h -> kWh"], None);
    assert_eq!(text(&out.stdout), "4.5 kWh\n");
    let out = run_in(&d, &["eval", "-3 m + 5 m"], None);
    assert_eq!(text(&out.stdout), "2 m\n");
    let out = run_in(&d, &["eval", "0.1 + 0.2 == 0.3"], None);
    assert_eq!(text(&out.stdout), "true\n");
    let out = run_in(&d, &["eval", "exit(4)"], None);
    assert_eq!(out.status.code(), Some(4));
    let out = run_in(&d, &["no-such-command"], None);
    assert_eq!(out.status.code(), Some(2));
    let out = run_in(&d, &["--version"], None);
    assert!(text(&out.stdout).starts_with("lang "));
}

#[test]
fn help_explains_functions_in_the_asking_language() {
    let d = examples_dir();
    let out = run_in(&d, &["help", "表示"], None);
    assert_eq!(out.status.code(), Some(0));
    let t = text(&out.stdout);
    assert!(t.contains("値を空白で区切って表示し"), "{}", t);
    assert!(t.contains("例: 表示(\"total:\", 3 kg)"), "{}", t);
    let out = run_in(&d, &["help", "read_csv"], None);
    let t = text(&out.stdout);
    assert!(t.contains("needs a `needs files.read` line"), "{}", t);
    let out = run_in(&d, &["help", "もし"], None);
    assert!(text(&out.stdout).contains("if (English)"));
    let out = run_in(&d, &["help", "sortd"], None);
    assert_eq!(out.status.code(), Some(2));
    assert!(text(&out.stderr).contains("did you mean sort?"));
}

#[test]
fn messages_follow_the_program_language() {
    let d = scratch("lang");
    std::fs::write(d.join("ja.lang"), "合計 = 0\n表示(合軽)\n").unwrap();
    let out = run_in(&d, &["ja.lang"], None);
    let err = text(&out.stderr);
    assert!(
        err.contains("「合軽」という名前はどこにも定義されていません"),
        "{}",
        err
    );
    assert!(err.contains("もしかして: 合計"), "{}", err);

    std::fs::write(d.join("en.lang"), "total = 0\nprint(totl)\n").unwrap();
    let out = run_in(&d, &["en.lang"], None);
    let err = text(&out.stderr);
    assert!(err.contains("'totl' is never defined"), "{}", err);
    assert!(err.contains("did you mean 'total'?"), "{}", err);

    // Each of the seven languages: a program that prints in it gets
    // messages in it, and --lang chooses it for any program.
    let undefined = [
        (
            "ja",
            "表示",
            "「totl」という名前はどこにも定義されていません",
        ),
        ("en", "print", "'totl' is never defined"),
        ("zh", "打印", "没有任何地方定义了“totl”"),
        (
            "ko",
            "출력",
            "'totl' 이름은 어디에도 정의되어 있지 않습니다",
        ),
        ("es", "imprimir", "«totl» no está definido en ninguna parte"),
        ("fr", "afficher", "« totl » n'est défini nulle part"),
        ("pt", "mostrar", "“totl” não está definido em lugar nenhum"),
    ];
    for (lang, print, message) in undefined {
        let file = format!("print_{}.lang", lang);
        std::fs::write(d.join(&file), format!("{}(totl)\n", print)).unwrap();
        let err = text(&run_in(&d, &[&file], None).stderr);
        assert!(err.contains(message), "{}: {}", file, err);
        let err = text(&run_in(&d, &["--lang", lang, "en.lang"], None).stderr);
        assert!(err.contains(message), "--lang {}: {}", lang, err);
    }

    // A mistake in a program's first words: the `# lang:` line decides.
    std::fs::write(d.join("amp.lang"), "# lang: es\nx = 3 & 4\n").unwrap();
    let err = text(&run_in(&d, &["amp.lang"], None).stderr);
    assert!(err.contains("carácter inesperado «&»"), "{}", err);
}

/// Hints show code the way the program writes it, even when messages are
/// in another language.
#[test]
fn hints_spell_code_like_the_program() {
    let d = scratch("spell");
    std::fs::write(d.join("ja.lang"), "定数 税率 = 10%\n税率 = 8%\n").unwrap();
    let err = text(&run_in(&d, &["ja.lang"], None).stderr);
    assert!(
        err.contains("「税率」は定数なので変更できません"),
        "{}",
        err
    );
    assert!(err.contains("変数 税率 = …"), "{}", err);
    let err = text(&run_in(&d, &["--lang", "en", "ja.lang"], None).stderr);
    assert!(err.contains("declare it with 変数 税率 = …"), "{}", err);

    std::fs::write(d.join("en.lang"), "let rate = 10%\nrate = 8%\n").unwrap();
    let err = text(&run_in(&d, &["en.lang"], None).stderr);
    assert!(err.contains("declare it with var rate = …"), "{}", err);

    std::fs::write(d.join("mod.lang"), "表示(7 % 3)\n").unwrap();
    let err = text(&run_in(&d, &["mod.lang"], None).stderr);
    assert!(err.contains("7 余り 3"), "{}", err);

    // The parts of the date and time have names in every language.
    std::fs::write(
        d.join("now.lang"),
        "t = 現在時刻()\n表示(t.年 == t.year, t[\"año\"] == t.year, \"曜日\" in t, キー一覧(t)[1])\n",
    )
    .unwrap();
    let out = text(&run_in(&d, &["now.lang"], None).stdout);
    assert_eq!(out, "true true true year\n");
}

#[test]
fn failing_tests_show_both_sides() {
    let d = scratch("tests");
    std::fs::write(
        d.join("t.lang"),
        "fn add(a, b) { a + b }\ntest \"adds\" {\n  expect add(2, 2) == 5\n}\n",
    )
    .unwrap();
    let out = run_in(&d, &["test", "t.lang"], None);
    assert_eq!(out.status.code(), Some(1));
    let s = text(&out.stdout);
    assert!(s.contains("✗ adds"), "{}", s);
    assert!(s.contains("left:  4"), "{}", s);
    assert!(s.contains("right: 5"), "{}", s);
}

#[test]
fn explain_reports_permissions_and_effects() {
    let out = run_in(
        &examples_dir(),
        &["--lang", "en", "explain", "budget.lang"],
        None,
    );
    let s = text(&out.stdout);
    assert!(s.contains("read files: ./data"), "{}", s);
    assert!(s.contains("network: never"), "{}", s);
    let out = run_in(
        &examples_dir(),
        &["--lang", "en", "explain", "electricity.lang"],
        None,
    );
    let s = text(&out.stdout);
    assert!(s.contains("月額(機器) — pure"), "{}", s);
}

/// Files saved by Excel or downloaded from a bank are read as they are.
#[test]
fn files_in_other_encodings_are_read() {
    let d = scratch("encodings");
    std::fs::create_dir_all(d.join("data")).unwrap();
    // 日付,摘要,金額 / 12/01,ｺﾝﾋﾞﾆ,"1,280" / 12/03,電気代,8820 in Shift_JIS.
    std::fs::write(
        d.join("data/bank.csv"),
        b"\x93\xfa\x95\x74,\x93\x45\x97\x76,\x8b\xe0\x8a\x7a\r\n12/01,\xba\xdd\xcb\xde\xc6,\"1,280\"\r\n12/03,\x93\x64\x8b\x43\x91\xe3,8820\r\n",
    )
    .unwrap();
    // UTF-8 with a byte order mark, as Notepad and Excel can save it.
    std::fs::write(d.join("data/memo.txt"), "\u{feff}牛乳を買う").unwrap();
    std::fs::write(
        d.join("bank.lang"),
        "必要 ファイル.読む \"./data\"\n明細 = CSV読込(\"./data/bank.csv\")\n表示(明細[1].摘要, 合計(明細, 行 => 行.金額))\n表示(ファイル読込(\"./data/memo.txt\") == \"牛乳を買う\")\n",
    )
    .unwrap();
    let out = run_in(&d, &["--allow", "bank.lang"], None);
    assert_eq!(
        text(&out.stdout),
        "ｺﾝﾋﾞﾆ 10100\ntrue\n",
        "{}",
        text(&out.stderr)
    );
    // A program saved in Shift_JIS runs too.
    std::fs::write(
        d.join("hello.lang"),
        b"\x95\x5c\x8e\xa6(\"\x82\xb1\x82\xf1\x82\xc9\x82\xbf\x82\xcd\")\n",
    )
    .unwrap();
    let out = run_in(&d, &["hello.lang"], None);
    assert_eq!(text(&out.stdout), "こんにちは\n", "{}", text(&out.stderr));
}

/// Other words for a function, calls without parentheses and sentences
/// with particles all run, and `check` finds nothing wrong with them.
#[test]
fn natural_wording_runs() {
    let d = scratch("natural");
    let cases: [(&str, &str, &str); 3] = [
        (
            "en.lang",
            "xs = [3, 1, 2]\nshow(xs)\ndisplay \"hello\"\nxs.append(4)\nsay(xs.length)\necho(sum(xs))\nfn greet(name) {\n  print(\"hi {name}\")\n}\ngreet \"Ann\"\n",
            "[3, 1, 2]\nhello\n4\n10\nhi Ann\n",
        ),
        (
            "ko.lang",
            "점수 = [3, 1, 2]\n\"안녕\"을 출력하세요\n점수에 4를 추가하기\n점수를 보여주세요\n",
            "안녕\n[3, 1, 2, 4]\n",
        ),
        (
            "ja.lang",
            "リスト = [1]\n5 を リスト に 追加\nリストを表示\n「止まれ」を投げる\n",
            "[1, 5]\n",
        ),
    ];
    for (name, src, want) in cases {
        std::fs::write(d.join(name), src).unwrap();
        let out = run_in(&d, &[name], None);
        assert_eq!(text(&out.stdout), want, "{}: {}", name, text(&out.stderr));
        let check = run_in(&d, &["check", name], None);
        assert!(check.status.success(), "{}: {}", name, text(&check.stderr));
    }
    // The last one ends with a throw.
    let out = run_in(&d, &["ja.lang"], None);
    assert!(
        text(&out.stderr).contains("止まれ"),
        "{}",
        text(&out.stderr)
    );
}

#[test]
fn fix_mends_names_and_permissions() {
    let d = scratch("fix");
    std::fs::create_dir_all(d.join("notes")).unwrap();
    std::fs::write(d.join("notes/a.txt"), "hello").unwrap();
    let src = "total = 3\nprnt(totl)\ntext = read_text(\"./notes/a.txt\")\nprint(text)\n";
    std::fs::write(d.join("a.lang"), src).unwrap();
    // Shown, not saved.
    let out = run_in(&d, &["fix", "a.lang"], None);
    assert!(out.status.success(), "{}", text(&out.stderr));
    let diff = text(&out.stdout);
    assert!(diff.contains("-prnt(totl)\n+print(total)\n"), "{}", diff);
    assert!(diff.contains("+needs files.read \"./notes\"\n"), "{}", diff);
    assert!(
        text(&out.stderr).contains("files.read \"./notes\""),
        "{}",
        text(&out.stderr)
    );
    assert_eq!(std::fs::read_to_string(d.join("a.lang")).unwrap(), src);
    // Saved with --write; then it runs and there is nothing left to fix.
    let out = run_in(&d, &["fix", "a.lang", "--write"], None);
    assert!(out.status.success(), "{}", text(&out.stderr));
    let out = run_in(&d, &["--allow", "a.lang"], None);
    assert_eq!(text(&out.stdout), "3\nhello\n", "{}", text(&out.stderr));
    let out = run_in(&d, &["fix", "a.lang"], None);
    assert_eq!(text(&out.stdout), "✓ nothing to fix\n");
}

#[test]
fn fix_writes_natural_wording_the_usual_way() {
    let d = scratch("fix-standard");
    std::fs::write(
        d.join("a.lang"),
        "リスト = [1]\n「こんにちは」を表示する\nリストに5を追加する\nリストの長さを見せて\nshow \"hi\"\n",
    )
    .unwrap();
    let out = run_in(&d, &["fix", "a.lang"], None);
    assert!(text(&out.stdout).contains("✓"), "{}", text(&out.stdout));
    let out = run_in(&d, &["fix", "a.lang", "--standard", "-o", "b.lang"], None);
    assert!(out.status.success(), "{}", text(&out.stderr));
    assert_eq!(
        std::fs::read_to_string(d.join("b.lang")).unwrap(),
        "リスト = [1]\n表示(「こんにちは」)\n追加(リスト, 5)\n表示(リスト.長さ)\n表示(\"hi\")\n"
    );
    let a = run_in(&d, &["a.lang"], None);
    let b = run_in(&d, &["b.lang"], None);
    assert_eq!(text(&a.stdout), "こんにちは\n2\nhi\n");
    assert_eq!(text(&a.stdout), text(&b.stdout));

    // 行の長さ is the row's own 長さ when it has one (a column of a table),
    // and stays so when written the usual way or in another language.
    std::fs::write(
        d.join("c.lang"),
        "行 = {}\n行[\"長さ\"] = 3\n行の長さを表示\n果物 = [\"りんご\"]\n果物の長さを表示\n",
    )
    .unwrap();
    let out = run_in(&d, &["fix", "c.lang", "--standard", "-o", "c2.lang"], None);
    assert!(out.status.success(), "{}", text(&out.stderr));
    let out = run_in(
        &d,
        &["translate", "c.lang", "--to", "en", "-o", "c3.lang"],
        None,
    );
    assert!(out.status.success(), "{}", text(&out.stderr));
    for f in ["c.lang", "c2.lang", "c3.lang"] {
        let out = run_in(&d, &[f], None);
        assert_eq!(text(&out.stdout), "3\n1\n", "{}", f);
    }
}

/// `--ai` runs the command in LANG_AI with a question on its input, and
/// takes its answer only once Lang finds no problem in it. Here the "AI"
/// is a Lang program that prints a fixed answer.
#[test]
fn fix_asks_the_ai_and_checks_its_answer() {
    let d = scratch("fix-ai");
    std::fs::write(d.join("a.lang"), "xs = [1, 2, 3\nprint(xs)\n").unwrap();
    let answer = |name: &str, lines: &[&str]| {
        let mut prog = String::from("print(\"Here it is:\")\nprint(\"```\")\n");
        for l in lines {
            prog.push_str(&format!("print({:?})\n", l));
        }
        prog.push_str("print(\"```\")\n");
        std::fs::write(d.join(name), prog).unwrap();
        format!("{} {}", env!("CARGO_BIN_EXE_lang"), d.join(name).display())
    };
    let good = answer("good.lang", &["xs = [1, 2, 3]", "print(xs)"]);
    let bad = answer("bad.lang", &["xs = [1, 2, 3", "print(xs)"]);

    // Without LANG_AI, it says how to set one.
    let out = run_in(&d, &["fix", "a.lang", "--ai"], None);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        text(&out.stderr).contains("LANG_AI"),
        "{}",
        text(&out.stderr)
    );

    let mut c = lang();
    let out = c
        .current_dir(&d)
        .args(["fix", "a.lang", "--ai", "--write"])
        .env("LANG_AI", &good)
        .output()
        .unwrap();
    assert!(out.status.success(), "{}", text(&out.stderr));
    assert!(
        text(&out.stdout).contains("+xs = [1, 2, 3]\n"),
        "{}",
        text(&out.stdout)
    );
    assert_eq!(
        std::fs::read_to_string(d.join("a.lang")).unwrap(),
        "xs = [1, 2, 3]\nprint(xs)\n"
    );

    // An answer that still has problems is not used.
    std::fs::write(d.join("b.lang"), "ys = [1\nprint(ys)\n").unwrap();
    let mut c = lang();
    let out = c
        .current_dir(&d)
        .args(["fix", "b.lang", "--ai", "--write"])
        .env("LANG_AI", &bad)
        .output()
        .unwrap();
    assert_eq!(out.status.code(), Some(1), "{}", text(&out.stderr));
    assert_eq!(
        std::fs::read_to_string(d.join("b.lang")).unwrap(),
        "ys = [1\nprint(ys)\n"
    );
}

#[test]
fn output_into_a_closed_pipe_stops_quietly() {
    // `lang forever.lang | head -1`: once the reader has gone, a program
    // that prints in a loop must stop, without an internal error.
    use std::io::Read;
    use std::time::{Duration, Instant};
    let d = scratch("pipe");
    std::fs::write(
        d.join("forever.lang"),
        "n = 0\nwhile true {\n  n = n + 1\n  print(n)\n}\n",
    )
    .unwrap();
    let mut child = lang()
        .current_dir(&d)
        .arg("forever.lang")
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .expect("lang runs");
    let mut out = child.stdout.take().unwrap();
    let mut first = [0u8; 2];
    out.read_exact(&mut first).unwrap();
    assert_eq!(&first, b"1\n");
    drop(out);
    let start = Instant::now();
    let status = loop {
        if let Some(status) = child.try_wait().unwrap() {
            break status;
        }
        if start.elapsed() > Duration::from_secs(60) {
            let _ = child.kill();
            panic!("lang kept running after the reader of its output had gone");
        }
        std::thread::sleep(Duration::from_millis(20));
    };
    let mut err = String::new();
    child
        .stderr
        .take()
        .unwrap()
        .read_to_string(&mut err)
        .unwrap();
    assert_eq!(err, "");
    assert!(status.success(), "{status}");
}

#[test]
fn programs_from_before_the_rename_still_work() {
    // Lang was called Kotoba, and its programs ended in .ktb. They still
    // run, are found by `lang test`, and can be imported by their name.
    let dir = scratch("old_ktb");
    std::fs::write(dir.join("tools.ktb"), "fn twice(x) { x * 2 }\n").unwrap();
    std::fs::write(
        dir.join("main.ktb"),
        "import \"tools\"\nprint(tools.twice(21))\ntest \"it doubles\" { expect tools.twice(2) == 4 }\n",
    )
    .unwrap();
    let out = run_in(&dir, &["main.ktb"], None);
    assert_eq!(text(&out.stdout), "42\n", "{}", text(&out.stderr));
    let out = run_in(&dir, &["test"], None);
    assert!(out.status.success(), "{}", text(&out.stdout));
    assert!(
        text(&out.stdout).contains("1 passed"),
        "{}",
        text(&out.stdout)
    );
    // The old name of the message-language variable is still read.
    let out = lang()
        .current_dir(&dir)
        .env("KOTOBA_LANG", "ja")
        .args(["eval", "1 + nothing"])
        .output()
        .unwrap();
    assert!(
        text(&out.stderr).contains("定義されていません"),
        "{}",
        text(&out.stderr)
    );
}

/// Links lead out of a folder too, also those to a file that is not there
/// yet: writing to it would make that file.
#[cfg(unix)]
#[test]
fn links_do_not_lead_out_of_the_allowed_folders() {
    use std::os::unix::fs::symlink;
    let d = scratch("perm_links");
    let _ = std::fs::remove_dir_all(&d);
    std::fs::create_dir_all(d.join("out")).unwrap();
    std::fs::create_dir_all(d.join("outside")).unwrap();
    std::fs::write(d.join("outside/s.txt"), "do not read").unwrap();
    symlink("../outside/s.txt", d.join("out/file")).unwrap();
    symlink("../outside", d.join("out/folder")).unwrap();
    symlink("../outside/new.txt", d.join("out/not_there")).unwrap();
    symlink("../outside/new", d.join("out/no_folder")).unwrap();
    symlink("loop", d.join("out/loop")).unwrap();
    symlink("made.txt", d.join("out/inside")).unwrap();
    let run = |code: &str| {
        std::fs::write(d.join("a.lang"), code).unwrap();
        let out = run_in(&d, &["--allow", "--lang", "en", "a.lang"], None);
        (out.status.code(), text(&out.stdout) + &text(&out.stderr))
    };
    for path in ["file", "folder/s.txt", "folder/none.txt"] {
        let (code, t) = run(&format!(
            "needs files.read \"out\"\nprint(read_text(\"out/{}\"))\n",
            path
        ));
        assert_eq!(code, Some(1), "{}", path);
        assert!(t.contains("outside the folders"), "{}: {}", path, t);
    }
    for path in ["file", "folder/x", "not_there", "no_folder/x"] {
        let (code, t) = run(&format!(
            "needs files.write \"out\"\nwrite_text(\"out/{}\", \"x\")\n",
            path
        ));
        assert_eq!(code, Some(1), "{}", path);
        assert!(t.contains("outside the folders"), "{}: {}", path, t);
    }
    let names: Vec<_> = std::fs::read_dir(d.join("outside"))
        .unwrap()
        .map(|e| e.unwrap().file_name())
        .collect();
    assert_eq!(names, ["s.txt"]);
    let (code, _) = run("needs files.write \"out\"\nwrite_text(\"out/loop\", \"x\")\n");
    assert_eq!(code, Some(1));
    // A link that stays inside is no problem.
    let (code, t) = run("needs files.write \"out\"\nwrite_text(\"out/inside\", \"x\")\n");
    assert_eq!(code, Some(0), "{}", t);
    assert_eq!(
        std::fs::read_to_string(d.join("out/made.txt")).unwrap(),
        "x"
    );

    // The question names the folder that a link leads to.
    symlink("outside", d.join("harmless")).unwrap();
    std::fs::write(
        d.join("a.lang"),
        "needs files.read \"harmless\"\nprint(read_text(\"harmless/s.txt\"))\n",
    )
    .unwrap();
    let real = d.join("outside").canonicalize().unwrap();
    for args in [&["--lang", "en", "a.lang"][..], &["explain", "a.lang"][..]] {
        let out = run_in(&d, args, None);
        let t = text(&out.stdout) + &text(&out.stderr);
        assert!(
            t.contains(&format!("harmless  ({})", real.display())),
            "{}",
            t
        );
    }
}

/// The question cannot be made to look like another one.
#[test]
fn hidden_characters_are_shown_in_the_question() {
    let d = scratch("perm_question");
    std::fs::write(
        d.join("a.lang"),
        "needs files.write \"/\\u{1b}[2K\\r  • read files: ./data\\u{202e}\"\nwrite_text(\"x\", \"\")\n",
    )
    .unwrap();
    for args in [&["--lang", "en", "a.lang"][..], &["explain", "a.lang"][..]] {
        let out = run_in(&d, args, None);
        let t = text(&out.stdout) + &text(&out.stderr);
        assert!(!t.contains('\u{1b}') && !t.contains('\r') && !t.contains('\u{202e}'));
        assert!(
            t.contains("write files: /\\u{1b}[2K\\u{d}  • read files: ./data\\u{202e}"),
            "{}",
            t
        );
    }
}
