//! `kotoba explain`: what a program would do, read from its code before
//! it runs. The `kotoba` command prints this report for a file; the web
//! page (see `playground`) shows it for the program in its editor.

use crate::ast::Program;
use crate::caps::{self, CapKind, Need};
use crate::check;
use crate::diag::{self, tr};
use crate::keywords;
use std::collections::HashSet;
use std::path::Path;

/// Where the program is. It decides how the report names the program,
/// shows the folders it asks for, and says how to run its tests.
pub enum Place<'a> {
    /// A file, and the folder its permissions are counted from.
    File { path: &'a str, base: &'a Path },
    /// The web page, which has no files.
    Page,
}

/// "1 error", "2 errors", "no errors".
pub fn count_en(n: usize, word: &str) -> String {
    match n {
        0 => format!("no {}s", word),
        1 => format!("1 {}", word),
        _ => format!("{} {}s", n, word),
    }
}

/// Describe one permission request with the folder it resolves to.
pub fn describe_need(n: &Need, base: &Path) -> String {
    match n.kind {
        CapKind::Env => n.kind.describe().to_string(),
        _ => {
            let p = n.path.as_deref().unwrap_or(".");
            format!(
                "{}: {}  ({})",
                n.kind.describe(),
                p,
                caps::normalize(base, Path::new(p)).display()
            )
        }
    }
}

/// The report. `file` is the source number the program was added under
/// (`diag::add_source`).
pub fn report(prog: &Program, src: &str, file: u32, place: &Place) -> String {
    let a = check::analyze(prog);
    let checked = check::check(prog, &HashSet::new());
    let ja = diag::is_ja();
    let lines = src.lines().count();
    let mut out = String::new();
    let langs: Vec<&str> = check::languages_used(src, file)
        .iter()
        .map(|c| keywords::lang_name(c))
        .collect();
    let name = match place {
        Place::File { path, .. } => path.to_string(),
        Place::Page => tr("このプログラム", "This program").to_string(),
    };
    if ja {
        out.push_str(&format!(
            "{}（{} 行、書かれている言語: {}）\n\n",
            name,
            lines,
            langs.join("・")
        ));
    } else {
        out.push_str(&format!(
            "{} ({} lines, written in {})\n\n",
            name,
            lines,
            langs.join(", ")
        ));
    }

    let needs_word = keywords::kw(keywords::Kw::Needs);
    out.push_str(&if ja {
        format!("■ 権限（{}）\n", needs_word)
    } else {
        format!("■ Permissions ({})\n", needs_word)
    });
    if a.needs.is_empty() {
        out.push_str(tr(
            "  なし — ファイルにも環境変数にも触れられません。\n",
            "  none — it cannot touch files or environment variables.\n",
        ));
    } else {
        for n in &a.needs {
            let shown = match place {
                Place::File { base, .. } => describe_need(n, base),
                Place::Page => n.describe(),
            };
            out.push_str(&format!("  • {}\n", shown));
        }
    }

    out.push_str(tr("\n■ 全体として\n", "\n■ When run\n"));
    let top = a.top.describe();
    if top.is_empty() {
        out.push_str(tr(
            "  計算するだけで、外には何もしません。\n",
            "  it only computes; it does nothing outside.\n",
        ));
    } else {
        for d in top {
            out.push_str(&format!("  • {}\n", d));
        }
    }
    out.push_str(tr(
        "  ネットワーク: 使えません（Kotoba にはネットワーク機能がありません）\n",
        "  network: never (Kotoba has no network access)\n",
    ));

    if !a.functions.is_empty() {
        out.push_str(tr("\n■ 関数\n", "\n■ Functions\n"));
        for f in &a.functions {
            let mut what: Vec<String> =
                f.effects.describe().iter().map(|s| s.to_string()).collect();
            if !f.outer_writes.is_empty() {
                what.push(if ja {
                    format!("外の変数 {} を変更する", f.outer_writes.join("・"))
                } else {
                    format!(
                        "changes outer variable{} {}",
                        if f.outer_writes.len() == 1 { "" } else { "s" },
                        f.outer_writes.join(", ")
                    )
                });
            }
            let desc = if what.is_empty() {
                tr(
                    "計算だけ（同じ入力なら必ず同じ結果）",
                    "pure: same input, same result",
                )
                .to_string()
            } else {
                what.join(if ja { "、" } else { ", " })
            };
            out.push_str(&format!(
                "  • {}({}) — {}\n",
                f.name,
                f.params.join(", "),
                desc
            ));
        }
    }
    if !a.units.is_empty() {
        out.push_str(tr("\n■ 使っている単位\n", "\n■ Units used\n"));
        out.push_str(&format!("  {}\n", a.units.join("  ")));
    }
    out.push_str(tr("\n■ テスト\n", "\n■ Tests\n"));
    out.push_str(&match place {
        Place::File { path, .. } => {
            if ja {
                format!("  {} 件（kotoba test {} で実行）\n", a.tests, path)
            } else {
                format!("  {} (run with: kotoba test {})\n", a.tests, path)
            }
        }
        Place::Page => {
            if ja {
                format!("  {} 件（「テスト」ボタンで実行）\n", a.tests)
            } else {
                format!("  {} (run them with the Test button)\n", a.tests)
            }
        }
    });
    if !a.imports.is_empty() {
        out.push_str(tr("\n■ 読み込むファイル\n", "\n■ Imports\n"));
        for i in &a.imports {
            out.push_str(&format!("  • {}\n", i));
        }
    }
    if !checked.errors.is_empty() || !checked.warnings.is_empty() {
        let (e, w) = (checked.errors.len(), checked.warnings.len());
        match place {
            Place::File { path, .. } => out.push_str(&if ja {
                format!(
                    "\n⚠ 問題 {} 件、警告 {} 件があります（kotoba check {} で確認）\n",
                    e, w, path
                )
            } else {
                format!(
                    "\n⚠ {} and {} (see: kotoba check {})\n",
                    count_en(e, "problem"),
                    count_en(w, "warning"),
                    path
                )
            }),
            // A page has no `kotoba check`, so the problems are shown here.
            Place::Page => {
                out.push_str(&if ja {
                    format!("\n⚠ 問題 {} 件、警告 {} 件があります\n\n", e, w)
                } else {
                    format!(
                        "\n⚠ {} and {}\n\n",
                        count_en(e, "problem"),
                        count_en(w, "warning")
                    )
                });
                for p in &checked.errors {
                    out.push_str(&diag::render(p));
                }
                for p in &checked.warnings {
                    out.push_str(&diag::render_warning(p));
                }
            }
        }
    }
    out
}
