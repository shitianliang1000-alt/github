//! Every message Kotoba shows, in the seven languages programs can be
//! written in.
//!
//! The messages live in `messages.txt`, one block per message: an `en:`
//! line, which is also how the code names the message, then one line for
//! each other language. Anyone who can read the file can fix a message or
//! add a language without touching the code.
//!
//! In a message, `{}` stands for the next value and `{0}`, `{1}` … for a
//! given one, so a translation can put the values in another order;
//! `{{` and `}}` are braces.

use crate::diag::{self, Lang};
use std::collections::HashMap;
use std::fmt::{Display, Write};
use std::sync::OnceLock;

/// The messages, as people edit them.
pub const SOURCE: &str = include_str!("messages.txt");

/// Translate a message into the current message language and fill in its
/// values. The `t!` macro calls this.
pub fn text(key: &str, args: &[&dyn Display]) -> String {
    fill(template(key, diag::lang()), args)
}

/// A message in the given language, before its values are filled in.
/// Unknown messages are shown as they are, in English.
pub fn template(key: &str, lang: Lang) -> &str {
    if lang == Lang::En {
        return key;
    }
    // A message not yet translated into a language is shown in English.
    match table()
        .get(key)
        .and_then(|texts| texts.get(lang as usize - 1))
    {
        Some(text) => text,
        None => key,
    }
}

/// Whether a count takes the singular form in the current language.
/// French counts zero as one: « 0 problème ».
pub fn singular(n: usize) -> bool {
    match diag::lang() {
        Lang::Fr => n < 2,
        _ => n == 1,
    }
}

/// Join items the way the current language lists them: "a, b" or 「a、b」.
pub fn list(items: &[String]) -> String {
    let sep = match diag::lang() {
        Lang::Ja | Lang::Zh => "、",
        _ => ", ",
    };
    items.join(sep)
}

/// English message → its Japanese, Chinese, Korean, Spanish, French and
/// Portuguese texts.
fn table() -> &'static HashMap<String, Vec<String>> {
    static TABLE: OnceLock<HashMap<String, Vec<String>>> = OnceLock::new();
    TABLE.get_or_init(|| {
        parse(SOURCE)
            .into_iter()
            .map(|e| (e.key, e.texts))
            .collect()
    })
}

/// One message as written in `messages.txt`.
#[derive(Debug)]
pub struct Entry {
    pub key: String,
    /// The other languages, in the order of `Lang::ALL`.
    pub texts: Vec<String>,
    /// Line of the `en:` line, for problems found by the tests.
    pub line: usize,
    /// Problems with the block, such as a missing language.
    pub problems: Vec<String>,
}

/// Read `messages.txt`. Lines starting with `#` are comments; a blank
/// line ends a message. `\n` in a text is a line break and `\\` a
/// backslash.
pub fn parse(src: &str) -> Vec<Entry> {
    let mut out: Vec<Entry> = Vec::new();
    let mut open = false;
    for (i, line) in src.lines().enumerate() {
        let line = line.trim_end_matches('\r');
        if line.trim().is_empty() {
            open = false;
            continue;
        }
        if line.starts_with('#') {
            continue;
        }
        let (code, text) = match line.split_once(':') {
            Some((c, t)) => (c, unescape(t.strip_prefix(' ').unwrap_or(t))),
            None => ("", String::new()),
        };
        let lang = Lang::from_code(code);
        if lang == Some(Lang::En) {
            out.push(Entry {
                key: text,
                texts: Vec::new(),
                line: i + 1,
                problems: Vec::new(),
            });
            open = true;
            continue;
        }
        let Some(entry) = out.last_mut() else {
            continue;
        };
        if !open {
            entry.problems.push(format!(
                "line {}: belongs to no message (a message starts with an en: line)",
                i + 1
            ));
            continue;
        }
        match lang {
            Some(l) if l as usize == entry.texts.len() + 1 => entry.texts.push(text),
            Some(l) => entry.problems.push(format!(
                "line {}: \"{}\" is out of order (the order is en ja zh ko es fr pt)",
                i + 1,
                l.code()
            )),
            None => entry
                .problems
                .push(format!("line {}: expected a language code and ':'", i + 1)),
        }
    }
    for e in &mut out {
        if e.texts.len() != Lang::ALL.len() - 1 {
            let missing: Vec<&str> = Lang::ALL[e.texts.len() + 1..]
                .iter()
                .map(|l| l.code())
                .collect();
            e.problems.push(format!("missing {}", missing.join(" ")));
        }
    }
    out
}

fn unescape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars();
    while let Some(c) = chars.next() {
        if c == '\\' {
            match chars.next() {
                Some('n') => out.push('\n'),
                Some(other) => out.push(other),
                None => out.push('\\'),
            }
        } else {
            out.push(c);
        }
    }
    out
}

/// Put the values into a message: `{}` takes the next one, `{0}` … a
/// given one, and `{{` / `}}` are braces.
pub fn fill(template: &str, args: &[&dyn Display]) -> String {
    let mut out = String::with_capacity(template.len() + 16);
    let mut next = 0;
    let mut rest = template;
    while let Some(i) = rest.find(['{', '}']) {
        out.push_str(&rest[..i]);
        let r = &rest[i..];
        if r.starts_with("{{") || r.starts_with("}}") {
            out.push_str(&r[..1]);
            rest = &r[2..];
            continue;
        }
        if let (true, Some(j)) = (r.starts_with('{'), r.find('}')) {
            let inner = &r[1..j];
            let n = if inner.is_empty() {
                next += 1;
                Some(next - 1)
            } else {
                inner.parse::<usize>().ok()
            };
            if let Some(n) = n {
                if let Some(a) = args.get(n) {
                    let _ = write!(out, "{}", a);
                }
                rest = &r[j + 1..];
                continue;
            }
        }
        out.push_str(&r[..1]);
        rest = &r[1..];
    }
    out.push_str(rest);
    out
}

/// The values a message uses, by number, or a description of what is
/// wrong with its braces.
pub fn placeholders(template: &str) -> Result<Vec<usize>, String> {
    let mut used = Vec::new();
    let mut next = 0;
    let mut rest = template;
    while let Some(i) = rest.find(['{', '}']) {
        let r = &rest[i..];
        if r.starts_with("{{") || r.starts_with("}}") {
            rest = &r[2..];
            continue;
        }
        if r.starts_with('}') {
            return Err("a lone '}' (write '}}' for a brace)".into());
        }
        let j = r.find('}').ok_or("a '{' that is never closed")?;
        let inner = &r[1..j];
        let n = if inner.is_empty() {
            next += 1;
            next - 1
        } else {
            inner
                .parse::<usize>()
                .map_err(|_| format!("'{{{}}}' is not {{}} or {{0}}, {{1}} …", inner))?
        };
        used.push(n);
        rest = &r[j + 1..];
    }
    used.sort_unstable();
    used.dedup();
    Ok(used)
}

/// Translate a message, filling in values the way `format!` would:
/// `t!("unknown option: {}", arg)`. The message must be in `messages.txt`.
#[macro_export]
macro_rules! t {
    ($key:literal $(,)?) => {
        $crate::messages::text($key, &[])
    };
    ($key:literal, $($arg:expr),+ $(,)?) => {
        $crate::messages::text($key, &[$(&$arg as &dyn ::std::fmt::Display),+])
    };
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn values_go_where_the_message_says() {
        let a: &dyn Display = &"a";
        let b: &dyn Display = &2;
        assert_eq!(fill("{} and {}", &[a, b]), "a and 2");
        assert_eq!(fill("{1} は {0}", &[a, b]), "2 は a");
        assert_eq!(fill("{{ {} }}", &[a]), "{ a }");
        assert_eq!(fill("no values", &[]), "no values");
        assert_eq!(placeholders("{} {1} {{x}}"), Ok(vec![0, 1]));
        assert!(placeholders("{x}").is_err());
        assert!(placeholders("a } b").is_err());
    }

    /// One `t!` call in the code.
    struct Call {
        key: String,
        values: usize,
        place: String,
    }

    /// Every message is in every language with the same values, and every
    /// message the code shows is in `messages.txt`.
    #[test]
    fn every_message_is_in_every_language() {
        let mut problems = Vec::new();
        let entries = parse(SOURCE);
        let mut lines: HashMap<&str, usize> = HashMap::new();
        for e in &entries {
            let at = format!("messages.txt:{} ({:?})", e.line, e.key);
            for p in &e.problems {
                problems.push(format!("{}: {}", at, p));
            }
            if let Some(first) = lines.insert(&e.key, e.line) {
                problems.push(format!("{}: already on line {}", at, first));
            }
            let want = placeholders(&e.key);
            if let Err(why) = &want {
                problems.push(format!("{}: {}", at, why));
            }
            for (text, lang) in e.texts.iter().zip(&Lang::ALL[1..]) {
                let got = placeholders(text);
                if got != want {
                    problems.push(format!(
                        "{} {}: uses the values {:?}, the English {:?}",
                        at,
                        lang.code(),
                        got,
                        want
                    ));
                }
                let edges = |s: &str| {
                    (
                        s.starts_with(char::is_whitespace),
                        s.ends_with(char::is_whitespace),
                    )
                };
                if edges(text) != edges(&e.key) {
                    problems.push(format!(
                        "{} {}: begins or ends with a space or line break where the English does not, or the other way round",
                        at,
                        lang.code()
                    ));
                }
            }
        }

        let src = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("src");
        let mut calls = Vec::new();
        calls_in(&src, &mut calls, &mut problems);
        assert!(calls.len() > 100, "the t! calls were not found");
        for call in &calls {
            if !lines.contains_key(call.key.as_str()) {
                problems.push(format!(
                    "{}: {:?} is not in messages.txt",
                    call.place, call.key
                ));
                continue;
            }
            if let Ok(want) = placeholders(&call.key) {
                if want.iter().enumerate().any(|(i, n)| i != *n) {
                    problems.push(format!("{}: the message skips a value", call.place));
                } else if want.len() != call.values {
                    problems.push(format!(
                        "{}: the message shows {} values, the call gives {}",
                        call.place,
                        want.len(),
                        call.values
                    ));
                }
            }
        }
        for e in &entries {
            if !calls.iter().any(|c| c.key == e.key) {
                problems.push(format!(
                    "messages.txt:{}: {:?} is never shown (remove it)",
                    e.line, e.key
                ));
            }
        }
        assert!(problems.is_empty(), "\n{}\n", problems.join("\n"));
    }

    /// Find the `t!` calls in the code under `dir`.
    fn calls_in(dir: &std::path::Path, calls: &mut Vec<Call>, problems: &mut Vec<String>) {
        let mut paths: Vec<_> = std::fs::read_dir(dir)
            .unwrap()
            .map(|e| e.unwrap().path())
            .collect();
        paths.sort();
        for path in paths {
            if path.is_dir() {
                calls_in(&path, calls, problems);
            } else if path.extension().is_some_and(|e| e == "rs") {
                // A checkout may end lines with \r\n.
                let code = std::fs::read_to_string(&path)
                    .unwrap()
                    .replace("\r\n", "\n");
                let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
                let name = path.strip_prefix(root).unwrap_or(&path);
                scan(&code, &name.display().to_string(), calls, problems);
            }
        }
    }

    // Written in two pieces so that this file does not find itself.
    const CALL: &str = concat!("t", "!(");

    fn scan(code: &str, file: &str, calls: &mut Vec<Call>, problems: &mut Vec<String>) {
        let mut from = 0;
        while let Some(i) = code[from..].find(CALL).map(|i| i + from) {
            from = i + CALL.len();
            let line_start = code[..i].rfind('\n').map_or(0, |n| n + 1);
            let place = format!("{}:{}", file, code[..i].matches('\n').count() + 1);
            let word_before = code[..i]
                .chars()
                .next_back()
                .is_some_and(|c| c.is_alphanumeric() || c == '_');
            if word_before || code[line_start..i].trim_start().starts_with("//") {
                continue;
            }
            let call = code[from..].trim_start();
            let read = call
                .strip_prefix('"')
                .and_then(string_literal)
                .and_then(|(key, rest)| Some((key, count_values(rest)?)));
            match read {
                Some((key, values)) => calls.push(Call { key, values, place }),
                None => problems.push(format!(
                    "{}: write the message as a plain \"…\" string, so that this test can read it",
                    place
                )),
            }
        }
    }

    /// Read a string literal whose opening quote is gone: its text and the
    /// code after it.
    fn string_literal(s: &str) -> Option<(String, &str)> {
        let mut out = String::new();
        let mut chars = s.char_indices();
        while let Some((i, c)) = chars.next() {
            match c {
                '"' => return Some((out, &s[i + 1..])),
                '\\' => match chars.next()?.1 {
                    'n' => out.push('\n'),
                    't' => out.push('\t'),
                    'r' => out.push('\r'),
                    '0' => out.push('\0'),
                    // A line break after \ skips the next line's indentation.
                    '\n' => {
                        let rest = &s[i + 2..];
                        let skip = rest.len() - rest.trim_start().len();
                        for _ in rest[..skip].chars() {
                            chars.next();
                        }
                    }
                    'u' => {
                        let rest = &s[i + 2..];
                        let close = rest.find('}')?;
                        let code = u32::from_str_radix(rest.get(1..close)?, 16).ok()?;
                        out.push(char::from_u32(code)?);
                        chars.nth(close);
                    }
                    c => out.push(c),
                },
                c => out.push(c),
            }
        }
        None
    }

    /// How many values a call gives after its message: what stands
    /// between the commas, up to the closing parenthesis.
    fn count_values(rest: &str) -> Option<usize> {
        let mut depth = 0;
        let mut values = 0;
        // Whether the text since the last comma holds a value.
        let mut filled = false;
        let mut chars = rest.chars();
        while let Some(c) = chars.next() {
            match c {
                ',' if depth == 0 => {
                    values += filled as usize;
                    filled = false;
                    continue;
                }
                ')' if depth == 0 => return Some(values + filled as usize),
                '"' => chars = string_literal(chars.as_str())?.1.chars(),
                '\'' => {
                    // A character ('x', '\n') or a lifetime ('a).
                    let after = chars.as_str();
                    let len = if after.starts_with('\\') {
                        after.get(2..)?.find('\'')? + 3
                    } else {
                        let first = after.chars().next()?.len_utf8();
                        if after[first..].starts_with('\'') {
                            first + 1
                        } else {
                            0
                        }
                    };
                    chars = after[len..].chars();
                }
                '(' | '[' | '{' => depth += 1,
                ')' | ']' | '}' => depth -= 1,
                _ => {}
            }
            if !c.is_whitespace() {
                filled = true;
            }
        }
        None
    }

    #[test]
    fn counts_are_singular_the_way_each_language_says() {
        diag::set_lang(Lang::En);
        assert!(singular(1) && !singular(0) && !singular(2));
        diag::set_lang(Lang::Fr);
        assert!(singular(1) && singular(0) && !singular(2));
        diag::set_lang(Lang::En);
    }
}
