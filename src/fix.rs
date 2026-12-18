//! `kotoba fix`: mend a program before it runs.
//!
//! Kotoba already reads many ways of writing the same thing (other words
//! for a function, verb endings, sentences with particles; see
//! `natural.rs`). What it cannot read, `fix` mends:
//!
//! * names spelled a little wrong, when one name is clearly meant
//!   (`prnt` → `print`)
//! * a space missing after a keyword (`もしx` → `もし x`)
//! * permissions the program uses but does not declare (`needs` lines)
//!
//! With `--standard` it also writes natural wording the usual way, and
//! with `--ai` it asks an AI of your choosing to mend the rest. Every
//! answer from the AI is checked by Kotoba itself before it is offered.

use crate::caps::collect_needs;
use crate::check::{self, Fix};
use crate::diag::{self, KError, Lang};
use crate::keywords::{self, ALL_KWS, BUILTIN_NAMES};
use crate::parser::parse_program;
use std::collections::HashSet;

/// One change `fix` made, for the summary.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Change {
    /// The line it is on (1-based, in the text before the change).
    pub line: usize,
    /// The text that was there (empty for an insertion).
    pub before: String,
    pub after: String,
}

/// Apply fixes to a program's text. Fixes that overlap one already taken
/// are left out.
pub fn apply(src: &str, fixes: &[Fix]) -> (String, Vec<Change>) {
    let mut fixes: Vec<&Fix> = fixes.iter().collect();
    fixes.sort_by_key(|f| (f.span.start, f.span.end));
    fixes.dedup();
    let mut out = String::with_capacity(src.len() + 64);
    let mut changes = Vec::new();
    let mut pos = 0usize;
    for f in fixes {
        let (a, b) = (f.span.start as usize, f.span.end as usize);
        if a < pos || b > src.len() || !src.is_char_boundary(a) || !src.is_char_boundary(b) {
            continue;
        }
        out.push_str(&src[pos..a]);
        out.push_str(&f.text);
        changes.push(Change {
            line: src[..a].matches('\n').count() + 1,
            before: src[a..b].to_string(),
            after: f.text.trim_end_matches('\n').to_string(),
        });
        pos = b;
    }
    out.push_str(&src[pos..]);
    (out, changes)
}

/// What checking a program's text finds.
pub struct Checked {
    pub errors: Vec<KError>,
    pub warnings: Vec<KError>,
    pub fixes: Vec<Fix>,
}

impl Checked {
    pub fn ok(&self) -> bool {
        self.errors.is_empty()
    }
}

/// Parse and check a program's text, as `name`.
pub fn check_text(name: &str, src: &str) -> Checked {
    let file = diag::add_source(name, src);
    match parse_program(src, file) {
        Ok(prog) => {
            let r = check::check(&prog, &HashSet::new());
            Checked {
                errors: r.errors,
                warnings: r.warnings,
                fixes: r.fixes,
            }
        }
        Err(e) => Checked {
            errors: vec![e],
            warnings: Vec::new(),
            fixes: Vec::new(),
        },
    }
}

/// Mend what the checker knows how to mend, again and again while that
/// helps (a fixed name can show the next problem).
pub fn mend(name: &str, src: &str) -> (String, Vec<Change>) {
    let mut text = src.to_string();
    let mut changes = Vec::new();
    for _ in 0..4 {
        let c = check_text(name, &text);
        if c.fixes.is_empty() {
            break;
        }
        let (next, mut made) = apply(&text, &c.fixes);
        if next == text {
            break;
        }
        changes.append(&mut made);
        text = next;
    }
    (text, changes)
}

// ---------- showing the difference ----------

/// One line of a difference.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Line<'a> {
    Same(&'a str),
    Gone(&'a str),
    New(&'a str),
}

/// The lines of `old` and `new`, aligned: what stayed, went and came.
pub fn diff_lines<'a>(old: &'a str, new: &'a str) -> Vec<Line<'a>> {
    let a: Vec<&str> = old.lines().collect();
    let b: Vec<&str> = new.lines().collect();
    let pre = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    let post = a[pre..]
        .iter()
        .rev()
        .zip(b[pre..].iter().rev())
        .take_while(|(x, y)| x == y)
        .count();
    let (ma, mb) = (&a[pre..a.len() - post], &b[pre..b.len() - post]);
    let mut out: Vec<Line> = a[..pre].iter().map(|l| Line::Same(l)).collect();
    if ma.len().saturating_mul(mb.len()) > 4_000_000 {
        // Too long to align line by line: show the middle as replaced.
        out.extend(ma.iter().map(|l| Line::Gone(l)));
        out.extend(mb.iter().map(|l| Line::New(l)));
    } else {
        // Longest common subsequence of the middle lines.
        let (n, m) = (ma.len(), mb.len());
        let mut t = vec![0u32; (n + 1) * (m + 1)];
        for i in (0..n).rev() {
            for j in (0..m).rev() {
                t[i * (m + 1) + j] = if ma[i] == mb[j] {
                    t[(i + 1) * (m + 1) + j + 1] + 1
                } else {
                    t[(i + 1) * (m + 1) + j].max(t[i * (m + 1) + j + 1])
                };
            }
        }
        let (mut i, mut j) = (0, 0);
        while i < n || j < m {
            if i < n && j < m && ma[i] == mb[j] {
                out.push(Line::Same(ma[i]));
                i += 1;
                j += 1;
            } else if j < m && (i == n || t[i * (m + 1) + j + 1] > t[(i + 1) * (m + 1) + j]) {
                out.push(Line::New(mb[j]));
                j += 1;
            } else {
                out.push(Line::Gone(ma[i]));
                i += 1;
            }
        }
    }
    out.extend(a[a.len() - post..].iter().map(|l| Line::Same(l)));
    out
}

/// The difference between two versions of a file, in the unified format
/// (`---`, `+++`, `@@`), with `context` unchanged lines around changes.
/// Empty when they are the same.
pub fn unified_diff(name: &str, old: &str, new: &str, context: usize) -> String {
    let lines = diff_lines(old, new);
    if lines.iter().all(|l| matches!(l, Line::Same(_))) {
        return String::new();
    }
    let mut out = format!("--- {}\n+++ {}\n", name, name);
    // Group the changes into hunks with their context.
    let changed: Vec<usize> = lines
        .iter()
        .enumerate()
        .filter(|(_, l)| !matches!(l, Line::Same(_)))
        .map(|(i, _)| i)
        .collect();
    let mut k = 0;
    while k < changed.len() {
        let start = changed[k].saturating_sub(context);
        let mut end = changed[k];
        while k < changed.len() && changed[k] <= end + 2 * context + 1 {
            end = changed[k];
            k += 1;
        }
        let end = (end + context + 1).min(lines.len());
        // Line numbers where the hunk starts in each version.
        let before = &lines[..start];
        let old_start = before.iter().filter(|l| !matches!(l, Line::New(_))).count() + 1;
        let new_start = before
            .iter()
            .filter(|l| !matches!(l, Line::Gone(_)))
            .count()
            + 1;
        let hunk = &lines[start..end];
        let old_len = hunk.iter().filter(|l| !matches!(l, Line::New(_))).count();
        let new_len = hunk.iter().filter(|l| !matches!(l, Line::Gone(_))).count();
        out.push_str(&format!(
            "@@ -{},{} +{},{} @@\n",
            old_start, old_len, new_start, new_len
        ));
        for l in hunk {
            match l {
                Line::Same(s) => out.push_str(&format!(" {}\n", s)),
                Line::Gone(s) => out.push_str(&format!("-{}\n", s)),
                Line::New(s) => out.push_str(&format!("+{}\n", s)),
            }
        }
    }
    out
}

// ---------- asking an AI ----------

/// What an AI is told: how Kotoba is written, the program, and its
/// problems. It is asked for the whole mended program in a code block.
pub fn ai_prompt(src: &str, problems: &str) -> String {
    let lang = check::main_language(src).unwrap_or("en");
    let mut p = String::new();
    p.push_str(
        "Mend this program so that it runs. It is written in Kotoba, a programming \
         language whose keywords and built-in functions exist in English, Japanese, \
         Chinese, Korean, Spanish, French and Portuguese.\n\n",
    );
    p.push_str(&format!(
        "This program is written mostly in {} ({}).\n\n",
        keywords::lang_name(lang),
        lang
    ));
    p.push_str(
        "Rules:\n\
         - Make the smallest change that removes the problems listed below.\n\
         - Keep the program's human language, its names, strings, comments and layout.\n\
         - Do not add `needs` lines (permissions) unless a problem asks for one.\n\
         - Answer with the whole mended program in one ``` code block, and nothing else.\n\n",
    );
    p.push_str(
        "Kotoba in brief:\n\
         - `x = 1` makes or changes a variable; `let x = 1` makes a constant.\n\
         - `fn name(a, b = 2) { return a + b }` defines a function; `class Name { field = 0 }` a class.\n\
         - Calls use parentheses: `print(x)`; arguments can be named: `f(b: 3)`.\n\
         - Blocks: if/else, while, repeat N, for x in xs, match, try/catch/finally, test \"name\" { expect … }.\n\
         - Strings are \"…\" or 「…」 and may hold {expressions}. Lists [1, 2], maps {name: \"Ann\"}.\n\
         - Numbers are exact. A unit follows a number: `5 km`, `3 h`, `€1.65/kWh`; `->` converts.\n\
         - `%` is percent; the remainder of a division is `mod`.\n\
         - Files and environment variables need a `needs` line at the top: `needs files.read \"./data\"`.\n\
         - Japanese may put keywords last: `x を 返す` (return x), `条件 なら { … }` (if).\n",
    );
    if lang != "en" {
        p.push_str(&format!("\nKeywords in {}:\n", keywords::lang_name(lang)));
        let mut pairs = Vec::new();
        for &k in ALL_KWS {
            if let (Some(en), Some(here)) =
                (keywords::spelling(k, "en"), keywords::spelling(k, lang))
            {
                if en != here {
                    pairs.push(format!("{} = {}", en, here));
                }
            }
        }
        p.push_str(&pairs.join(", "));
        p.push('\n');
    }
    p.push_str(&format!(
        "\nBuilt-in functions in {}:\n",
        keywords::lang_name(lang)
    ));
    let i = keywords::LANGS.iter().position(|l| *l == lang).unwrap_or(0);
    let names: Vec<String> = BUILTIN_NAMES
        .iter()
        .filter(|row| !row[i].is_empty())
        .map(|row| {
            if i == 0 || row[i] == row[0] {
                row[0].to_string()
            } else {
                format!("{} ({})", row[i], row[0])
            }
        })
        .collect();
    p.push_str(&names.join(", "));
    p.push_str("\n\nProblems:\n");
    p.push_str(problems.trim_end());
    p.push_str("\n\nProgram:\n```\n");
    p.push_str(src);
    if !src.ends_with('\n') {
        p.push('\n');
    }
    p.push_str("```\n");
    p
}

/// The program in an AI's answer: the first ``` code block, or the whole
/// answer when it has none.
pub fn code_from_reply(reply: &str) -> String {
    let mut lines = reply.lines();
    let mut code = Vec::new();
    let mut found = false;
    for line in lines.by_ref() {
        if line.trim_start().starts_with("```") {
            found = true;
            break;
        }
    }
    if found {
        for line in lines {
            if line.trim_start().starts_with("```") {
                break;
            }
            code.push(line);
        }
        let mut s = code.join("\n");
        s.push('\n');
        return s;
    }
    let mut s = reply.trim().to_string();
    s.push('\n');
    s
}

/// Problems rendered in English without colour, for an AI to read.
pub fn problems_for_ai(errors: &[KError]) -> String {
    let lang = diag::lang();
    diag::set_lang(Lang::En);
    let color = diag::color();
    diag::set_color(false);
    let s: String = errors.iter().map(diag::render).collect();
    diag::set_color(color);
    diag::set_lang(lang);
    s
}

/// The permissions `new` declares that `old` does not: an AI's answer
/// should not quietly ask for more.
pub fn new_permissions(old: &str, new: &str) -> Vec<String> {
    let needs = |name: &str, src: &str| -> Vec<(String, Option<String>)> {
        let file = diag::add_source(name, src);
        match parse_program(src, file)
            .ok()
            .and_then(|p| collect_needs(&p).ok())
        {
            Some(n) => n
                .into_iter()
                .map(|n| (n.kind.canonical().to_string(), n.path))
                .collect(),
            None => Vec::new(),
        }
    };
    let before = needs("<before>", old);
    let lang = check::main_language(new).unwrap_or("en");
    needs("<after>", new)
        .into_iter()
        .filter(|n| !before.contains(n))
        .map(|(kind, path)| {
            let name = crate::caps::cap_kind(&kind)
                .map(|k| crate::caps::cap_name(k, lang).to_string())
                .unwrap_or(kind);
            match path {
                Some(p) => format!("{} \"{}\"", name, p),
                None => name,
            }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn misspelled_names_and_missing_needs_are_mended() {
        let src = "xs = [1, 2]\nprnt(xs)\nprnt(len(xs))\ntext = read_text(\"./notes/a.txt\")\n";
        let (out, changes) = mend("t", src);
        assert_eq!(
            out,
            "needs files.read \"./notes\"\nxs = [1, 2]\nprint(xs)\nprint(len(xs))\ntext = read_text(\"./notes/a.txt\")\n"
        );
        assert_eq!(changes.len(), 3, "{:?}", changes);
        assert!(check_text("t2", &out).ok());
    }

    #[test]
    fn a_missing_space_is_mended() {
        let (out, _) = mend("t", "x = 3\nもしx > 2 なら {\n  表示(x)\n}\n");
        assert_eq!(out, "x = 3\nもし x > 2 なら {\n  表示(x)\n}\n");
    }

    #[test]
    fn needs_goes_after_the_language_line() {
        let (out, _) = mend("t", "# lang: es\nx = leer_archivo(\"a.txt\")\n");
        assert!(out.starts_with("# lang: es\nnecesita "), "{}", out);
    }

    #[test]
    fn differences_are_shown_line_by_line() {
        let d = unified_diff("a.ktb", "a\nb\nc\n", "a\nB\nc\nd\n", 1);
        assert_eq!(
            d,
            "--- a.ktb\n+++ a.ktb\n@@ -1,3 +1,4 @@\n a\n-b\n+B\n c\n+d\n"
        );
        assert_eq!(unified_diff("a", "x\n", "x\n", 3), "");
    }

    #[test]
    fn the_program_is_taken_from_a_code_block() {
        let reply = "Here it is:\n```kotoba\nprint(1)\n```\nDone.";
        assert_eq!(code_from_reply(reply), "print(1)\n");
        assert_eq!(code_from_reply("print(2)\n"), "print(2)\n");
    }

    #[test]
    fn more_permissions_are_noticed() {
        let old = "needs files.read \"./a\"\nx = 1\n";
        let new = "needs files.read \"./a\"\nneeds files.write \"./b\"\nx = 1\n";
        assert_eq!(
            new_permissions(old, new),
            vec!["files.write \"./b\"".to_string()]
        );
        assert!(new_permissions(new, old).is_empty());
    }

    #[test]
    fn the_prompt_holds_the_program_and_its_problems() {
        let p = ai_prompt("表示(「こんにちは」\n", "error: missing )");
        assert!(p.contains("Japanese"));
        assert!(p.contains("表示 (print)"));
        assert!(p.contains("error: missing )"));
        assert!(p.ends_with("```\n表示(「こんにちは」\n```\n"));
    }
}
