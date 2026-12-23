//! Classes, `match`, default and named arguments, and `finally`, each tried
//! in small programs: what they print, how mistakes are explained, and
//! that a program prints the same in every language it is translated to.

use lang::diag::{self, Lang};
use lang::keywords::LANGS;
use lang::parser::parse_program;
use lang::playground;

/// What a program prints, then its error if it stopped with one.
fn run(src: &str) -> String {
    playground::run(src, Lang::En, "").text
}

/// What a program prints; it must not stop with an error.
fn prints(src: &str) -> String {
    let out = playground::run(src, Lang::En, "");
    assert!(out.ok, "the program failed:\n{}\n{}", src, out.text);
    out.text
}

/// The program prints `want`, and so does its translation into every
/// language.
fn prints_in_every_language(src: &str, want: &str) {
    assert_eq!(prints(src), want, "{}", src);
    for lang in LANGS {
        let t = playground::translate(src, lang, Lang::En);
        assert!(t.ok, "translating to {}:\n{}", lang, t.text);
        assert_eq!(
            prints(&t.text),
            want,
            "the program in {}:\n{}",
            lang,
            t.text
        );
    }
}

const ACCOUNT: &str = "クラス 口座 {
    名前
    残高 = 0円

    関数 預ける(金額) {
        自分.残高 += 金額
    }

    関数 引き出す(金額) {
        もし 金額 > 自分.残高 { エラー(\"残高が足りません\") }
        自分.残高 -= 金額
    }
}
";

#[test]
fn classes_hold_fields_and_methods() {
    let src = format!(
        "{}
花子 = 口座(\"花子\")
花子.預ける(1000円)
花子.引き出す(300円)
表示(花子.残高)
表示(花子)
表示(口座(名前: \"太郎\", 残高: 500円))
表示(口座(\"花子\", 700円) == 花子, 口座(\"花子\") == 花子)
表示(型(花子))
試す {{
    花子.引き出す(1万円)
}} 失敗したら e {{
    表示(e)
}}
",
        ACCOUNT
    );
    prints_in_every_language(
        &src,
        "700円\n口座(名前: \"花子\", 残高: 700円)\n口座(名前: \"太郎\", 残高: 500円)\ntrue false\n口座\n残高が足りません\n",
    );
}

#[test]
fn classes_inherit_and_set_themselves_up() {
    let src = format!(
        "{}
クラス 貯金(口座) {{
    利率 = 1%

    関数 初期化() {{
        表示(\"{{自分.名前}}さんの貯金を作りました\")
    }}

    関数 利息() {{
        自分.残高 * 自分.利率
    }}

    関数 文字列() {{
        \"{{自分.名前}}さんの貯金（{{自分.残高}}）\"
    }}
}}

太郎 = 貯金(\"太郎\", 5万円)
太郎.預ける(1万円)
表示(太郎.利息())
表示(太郎)
表示(\"{{太郎}}です\")
",
        ACCOUNT
    );
    prints_in_every_language(
        &src,
        "太郎さんの貯金を作りました\n600円\n太郎さんの貯金（6万円）\n太郎さんの貯金（6万円）です\n",
    );
}

#[test]
fn class_mistakes_are_explained() {
    let point = "class Point { x, y }\n";
    let out = run(&format!("{}Point(1)\n", point));
    assert!(
        out.contains("Point(x, y) takes 2 arguments (1 given)"),
        "{}",
        out
    );
    let out = run(&format!("{}Point(1, z: 2)\n", point));
    assert!(out.contains("Point has no field named 'z'"), "{}", out);
    let out = run("fn f() {\n  print(self)\n}\nf()\n");
    assert!(
        out.contains("'self' can only be used inside a method"),
        "{}",
        out
    );
    let out =
        run("class Point {\n  x, y\n  fn size() {\n    return 1\n  }\n}\nprint(Point.size())\n");
    assert!(
        out.contains("Point.size is a method: call it on an object"),
        "{}",
        out
    );
    let out = run("if true {\n  class A { x }\n}\n");
    assert!(out.contains("must be at the top level"), "{}", out);
}

#[test]
fn match_picks_the_first_case_that_fits() {
    let src = "関数 服装(気温) {
    場合分け 気温 {
        ..<15 °C => \"コート\"
        15 °C..<25 °C => \"上着\"
        25 °C.. => \"半そで\"
    }
}
表示(服装(-5 °C), 服装(15 °C), 服装(24.9 °C), 服装(25 °C))

関数 偶数(n) {
    n 余り 2 == 0
}
それぞれ n を [3, 4, 10] から {
    場合分け n {
        偶数 => 表示(n, \"は偶数\")
        でなければ => 表示(n, \"は奇数\")
    }
}

曜日 = \"土\"
種類 = 場合分け 曜日 {
    \"土\", \"日\" => \"休み\"
    でなければ => \"平日\"
}
表示(種類)
表示(場合分け 85点 { 90点..100点 => \"A\", 70点..<90点 => \"B\" })
表示(場合分け 5 { 1 => \"一\" })
";
    prints_in_every_language(
        src,
        "コート 上着 上着 半そで\n3 は奇数\n4 は偶数\n10 は偶数\n休み\nB\nnil\n",
    );
}

#[test]
fn match_cases_can_do_things() {
    let src = "関数 曜日の種類(曜日) {
    場合分け 曜日 {
        \"土\", \"日\" => 「休み」を返す
        でなければ => {
            表示(\"{曜日}曜日は平日です\")
            「平日」を返す
        }
    }
}
表示(曜日の種類(\"日\"))
表示(曜日の種類(\"水\"))
点 = 3
場合分け 点 {
    1..5 => 「小さい」を表示する
    でなければ => 「大きい」と表示
}
それぞれ i を 1..5 から {
    場合分け i {
        2 => 次へ
        4 => 抜ける
        でなければ => 表示(i)
    }
}
";
    prints_in_every_language(src, "休み\n水曜日は平日です\n平日\n小さい\n1\n3\n");
    let out = run("x = 1\nmatch x {\n  1 => test \"a\" { expect true }\n}\n");
    assert!(out.contains("top level"), "{}", out);
    let out = run("match 1 {\n  else => print(1)\n  2 => print(2)\n}\n");
    assert!(out.contains("must come last"), "{}", out);
}

#[test]
fn default_and_named_arguments() {
    let src = "関数 挨拶(名前, ことば = \"こんにちは\") {
    表示(\"{ことば}、{名前}さん\")
}
挨拶(\"花子\")
挨拶(\"太郎\", ことば: \"おはよう\")
挨拶(ことば: \"こんばんは\", 名前: \"次郎\")
関数 足す(a, b = a * 2) {
    a + b
}
表示(足す(1), 足す(1, 5), 足す(b: 1, a: 2))
";
    prints_in_every_language(
        src,
        "こんにちは、花子さん\nおはよう、太郎さん\nこんばんは、次郎さん\n3 6 3\n",
    );
    let out = run("fn f(a, b = 2) {\n  return a + b\n}\nf(1, a: 2)\n");
    assert!(out.contains("'a' is given twice"), "{}", out);
    let out = run("fn f(apple) {\n  return apple\n}\nf(aple: 1)\n");
    assert!(
        out.contains("f(apple) has no parameter named 'aple'")
            && out.contains("did you mean 'apple'?"),
        "{}",
        out
    );
}

#[test]
fn finally_always_runs() {
    let src = "関数 読む(名前) {
    試す {
        もし 名前 == \"\" { エラー(\"名前がありません\") }
        「{名前}を読みました」を返す
    } 最後に {
        表示(\"片付けました\")
    }
}
表示(読む(\"メモ\"))
試す {
    読む(\"\")
} 失敗したら e {
    表示(e)
} 最後に {
    表示(\"おわり\")
}
それぞれ i を 1..3 から {
    試す {
        もし i == 2 { 次へ }
        表示(i)
    } 最後に {
        表示(\"後\", i)
    }
}
";
    prints_in_every_language(
        src,
        "片付けました\nメモを読みました\n片付けました\n名前がありません\nおわり\n1\n後 1\n後 2\n3\n後 3\n",
    );
    // An error no one catches still stops the program, after finally.
    let out = run(
        "try {\n  error(\"boom\")\n} finally {\n  print(\"cleanup\")\n}\nprint(\"not reached\")\n",
    );
    assert!(
        out.starts_with("cleanup\n") && out.contains("boom") && !out.contains("not reached"),
        "{}",
        out
    );
}

/// How the mistake in the program is shown, if the program has one.
fn mistake(src: &str) -> Option<String> {
    let file = diag::add_source("broken.lang", src);
    parse_program(src, file).err().map(|e| diag::render(&e))
}

#[test]
fn mistakes_can_be_shown_at_every_character() {
    // Some of these characters take two, three or four bytes.
    for src in [
        "表示(「こんにちは)",
        "“hello",
        "x = 3 ㎡",
        "7 ／／ 2",
        "☃",
        "a = 😀",
        "「\\u{zz}」",
        "é = '",
    ] {
        let shown = mistake(src).unwrap_or_else(|| panic!("no mistake in {src}"));
        assert!(shown.contains("--> broken.lang:1:"), "{src}\n{shown}");
        assert!(shown.contains(&format!("1 | {src}")), "{src}\n{shown}");
    }
    // The examples, cut off at many places, or with a character put there
    // that does not belong.
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/examples");
    let mut mistakes = 0;
    for entry in std::fs::read_dir(dir).unwrap() {
        let path = entry.unwrap().path();
        if path.extension().is_some_and(|e| e == "lang") {
            let src = std::fs::read_to_string(path).unwrap();
            for (i, _) in src.char_indices().step_by(7) {
                let (start, rest) = src.split_at(i);
                mistakes += usize::from(mistake(start).is_some());
                mistakes += usize::from(mistake(&format!("{start}☃{rest}")).is_some());
            }
        }
    }
    assert!(mistakes > 1000, "only {mistakes} mistakes");
}
