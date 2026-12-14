//! Interactive mode: type a line, see the result.

use crate::{approve, explicit_lang, Opts, VERSION};
use kotoba::caps::{self, Caps};
use kotoba::diag::{self, tr, Lang};
use kotoba::interp::{self, Interp};
use kotoba::keywords;
use kotoba::parser::parse_program;
use kotoba::value::Value;
use std::io::{self, BufRead, Write};

/// Is the input unfinished (open brackets or an open string)?
fn needs_more(src: &str) -> bool {
    let mut depth = 0i32;
    let mut chars = src.chars().peekable();
    let mut close: Option<char> = None;
    let mut nest = 0;
    while let Some(c) = chars.next() {
        match close {
            Some(end) => {
                if c == '\\' {
                    chars.next();
                } else if (end == '」' && c == '「') || (end == '』' && c == '『') {
                    nest += 1;
                } else if c == end {
                    if nest > 0 {
                        nest -= 1;
                    } else {
                        close = None;
                    }
                }
            }
            None => match c {
                '"' => close = Some('"'),
                '\'' => close = Some('\''),
                '「' => close = Some('」'),
                '『' => close = Some('』'),
                '#' => {
                    while let Some(&d) = chars.peek() {
                        if d == '\n' {
                            break;
                        }
                        chars.next();
                    }
                }
                '(' | '[' | '{' | '（' | '［' | '｛' => depth += 1,
                ')' | ']' | '}' | '）' | '］' | '｝' => depth -= 1,
                _ => {}
            },
        }
    }
    depth > 0 || close.is_some()
}

fn help() {
    println!(
        "{}",
        tr(
            r#"式や文を入力すると、すぐに結果が表示されます。例:
  0.1 + 0.2                    → 0.3（小数も正確）
  1500 W * 3 h -> kWh          → 4.5 kWh（単位つきの計算）
  1000円 + 10%                  → 1100円
  xs = [3, 1, 2]
  sorted(xs)                   → [1, 2, 3]
  関数 倍(x) { x * 2 を 返す }   （複数行も書けます）

コマンド:
  :help          このヘルプ
  :help 名前     関数やキーワードの説明（例: :help 表示）
  :units         使える単位の例
  :lang ja|en    メッセージの言語
  :reset         変数をすべて消す
  :quit          終了（Ctrl+D でも終わります）"#,
            r#"Type an expression or a statement and see the result. For example:
  0.1 + 0.2                    → 0.3 (decimals are exact)
  1500 W * 3 h -> kWh          → 4.5 kWh (units)
  $20 + 15%                    → $23
  xs = [3, 1, 2]
  sorted(xs)                   → [1, 2, 3]
  fn double(x) { x * 2 }       (blocks can span lines)

Commands:
  :help          this help
  :help NAME     about a function or keyword (e.g. :help sort)
  :units         examples of units
  :lang ja|en    message language
  :reset         forget all variables
  :quit          leave (or press Ctrl+D)"#
        )
    );
}

fn units_help() {
    println!(
        "{}",
        tr(
            r#"単位の例（数のすぐ後に書きます。-> または 換算 で変換）:
  長さ   mm cm m km in ft yd mi  ミリ センチ メートル キロメートル
  重さ   mg g kg t lb oz  グラム キログラム トン
  時間   ms s min h day week  秒 分 時間 日 週
  体積   mL L  cc  合 升 カップ 大さじ 小さじ
  面積   m² km² ha a  坪 畳
  速さ   km/h m/s mph ノット
  温度   °C °F K
  エネルギー・電力  J kJ cal kcal Wh kWh W kW
  データ  B KB MB GB TB（1000倍）KiB MiB GiB（1024倍）
  お金   円 $ € £ ¥ 元 ウォン（通貨どうしは自動では換算しません）
  割合   % 割（3割 = 30%）
  数の単語  千 万 億 兆（3万円 = 30000円）
  助数詞   個 人 回 本 枚 …（数えるだけ。値は変わりません）
知らない単語も単位になります: 3 りんご + 2 りんご = 5 りんご"#,
            r#"Examples of units (write them right after a number; convert with -> or to):
  length   mm cm m km in ft yd mi
  mass     mg g kg t lb oz
  time     ms s min h day week
  volume   mL L cup tbsp tsp gal
  area     m² km² ha acre
  speed    km/h m/s mph knot
  temp.    °C °F K
  energy   J kJ cal kcal Wh kWh, power W kW
  data     B KB MB GB TB (×1000), KiB MiB GiB (×1024)
  money    $ € £ ¥ 円 (currencies are never converted automatically)
  ratio    %
Any other word works as a unit too: 3 apples + 2 apples = 5 apples"#
        )
    );
}

pub fn run(opts: &Opts) -> i32 {
    let mut explicit = explicit_lang(opts).is_some();
    println!(
        "Kotoba {} — {}",
        VERSION,
        tr(
            "日本語でも English でも書けます。:help でヘルプ、:quit で終了",
            "write in English, 日本語 or other languages. :help for help, :quit to leave"
        )
    );
    let base = std::env::current_dir().unwrap_or_default();
    let mut it = Interp::new(Caps::none(), base.clone());
    let stdin = io::stdin();
    let mut buf = String::new();
    loop {
        print!("{}", if buf.is_empty() { "> " } else { "… " });
        let _ = io::stdout().flush();
        let mut line = String::new();
        match stdin.lock().read_line(&mut line) {
            Ok(0) | Err(_) => {
                println!();
                return 0;
            }
            Ok(_) => {}
        }
        if buf.is_empty() {
            let t = line.trim();
            if t.is_empty() {
                continue;
            }
            if let Some(cmd) = t.strip_prefix(':').or_else(|| t.strip_prefix('：')) {
                let mut parts = cmd.split_whitespace();
                match parts.next().unwrap_or("") {
                    "q" | "quit" | "exit" | "終了" | "おわり" => return 0,
                    "h" | "help" | "ヘルプ" => match parts.next() {
                        Some(name) => {
                            crate::help_topic(name, explicit);
                        }
                        None => help(),
                    },
                    "units" | "単位" => units_help(),
                    "reset" | "リセット" => {
                        it = Interp::new(Caps::none(), base.clone());
                        println!(
                            "{}",
                            tr("すべての変数を消しました。", "All variables are gone.")
                        );
                    }
                    "lang" | "言語" => match parts.next().map(|s| s.to_lowercase()) {
                        Some(l) if l.starts_with("ja") || l == "日本語" => {
                            diag::set_lang(Lang::Ja);
                            explicit = true;
                            println!("メッセージを日本語にしました。");
                        }
                        Some(l) if l.starts_with("en") => {
                            diag::set_lang(Lang::En);
                            explicit = true;
                            println!("Messages are now in English.");
                        }
                        _ => println!(
                            "{}",
                            tr(
                                "使い方: :lang ja または :lang en",
                                "usage: :lang ja or :lang en"
                            )
                        ),
                    },
                    other => println!(
                        "{}",
                        tr(
                            &format!("「:{}」というコマンドはありません（:help を参照）", other),
                            &format!("no command ':{}' (see :help)", other)
                        )
                    ),
                }
                continue;
            }
        }
        buf.push_str(&line);
        if needs_more(&buf) {
            continue;
        }
        let src = std::mem::take(&mut buf);
        if !explicit && keywords::detect_langs(&src).first() == Some(&"ja") {
            diag::set_lang(Lang::Ja);
        }
        let file = diag::add_source(tr("<入力>", "<input>"), &src);
        let prog = match parse_program(&src, file) {
            Ok(p) => p,
            Err(e) => {
                eprint!("{}", diag::render(&e));
                continue;
            }
        };
        if let Some(l) = kotoba::check::main_language(&src) {
            it.caps.lang = l;
        }
        match caps::collect_needs(&prog) {
            Ok(needs) if !needs.is_empty() => {
                if !approve(&needs, opts, &base, true) {
                    continue;
                }
                let more = Caps::grant(&needs, &base);
                it.caps.read.extend(more.read);
                it.caps.write.extend(more.write);
                it.caps.env |= more.env;
            }
            Ok(_) => {}
            Err(e) => {
                eprint!("{}", diag::render(&e));
                continue;
            }
        }
        match it.run_program(&prog) {
            Ok(Value::Nil) => {}
            Ok(v) => println!("{}", v.repr()),
            Err(c) => match interp::ctrl_to_error(c) {
                Ok(e) => eprint!("{}", diag::render(&e)),
                Err(code) => return code,
            },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::needs_more;

    #[test]
    fn continuation() {
        assert!(needs_more("fn f(x) {\n"));
        assert!(!needs_more("fn f(x) { x }\n"));
        assert!(needs_more("print(「かっこ「入れ子」\n"));
        assert!(!needs_more("print(\"{\")  # {\n"));
    }
}
