//! Errors with friendly messages in the language of the person reading
//! them: English, 日本語, 中文, 한국어, español, français or português.
//!
//! Messages come from `messages.txt` through the `t!` macro, in the
//! message language chosen when the error is made. Errors point at the
//! exact source location with a caret line and, where possible, a hint.

use std::cell::{Cell, RefCell};
use std::rc::Rc;

/// The languages messages can be shown in: the same seven that programs
/// can be written in.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Lang {
    En,
    Ja,
    Zh,
    Ko,
    Es,
    Fr,
    Pt,
}

impl Lang {
    /// Every language, in the order of `keywords::LANGS`.
    pub const ALL: [Lang; 7] = [
        Lang::En,
        Lang::Ja,
        Lang::Zh,
        Lang::Ko,
        Lang::Es,
        Lang::Fr,
        Lang::Pt,
    ];

    /// The two-letter code: "en", "ja", "zh", "ko", "es", "fr" or "pt".
    pub fn code(self) -> &'static str {
        match self {
            Lang::En => "en",
            Lang::Ja => "ja",
            Lang::Zh => "zh",
            Lang::Ko => "ko",
            Lang::Es => "es",
            Lang::Fr => "fr",
            Lang::Pt => "pt",
        }
    }

    pub fn from_code(code: &str) -> Option<Lang> {
        Lang::ALL.into_iter().find(|l| l.code() == code)
    }
}

// Each thread has its own settings: the `lang` command works in one
// thread, and tests running side by side do not change each other's.
thread_local! {
    static LANG: Cell<Lang> = const { Cell::new(Lang::En) };
    static COLOR: Cell<bool> = const { Cell::new(false) };
}

pub fn set_lang(l: Lang) {
    LANG.with(|c| c.set(l));
}

pub fn lang() -> Lang {
    LANG.with(|c| c.get())
}

pub fn is_ja() -> bool {
    lang() == Lang::Ja
}

thread_local! {
    static CODE_LANG: Cell<&'static str> = const { Cell::new("en") };
}

/// Set the language the program at hand is written in, so that messages
/// show keywords and names the way the program itself spells them.
pub fn set_code_lang(lang: &'static str) {
    CODE_LANG.with(|c| c.set(lang));
}

/// The language the program at hand is written in ("en" by default).
pub fn code_lang() -> &'static str {
    CODE_LANG.with(|c| c.get())
}

pub fn set_color(on: bool) {
    COLOR.with(|c| c.set(on));
}

/// Are messages painted in colour?
pub fn color() -> bool {
    COLOR.with(|c| c.get())
}

fn paint(code: &str, s: &str) -> String {
    if COLOR.with(|c| c.get()) {
        format!("\x1b[{}m{}\x1b[0m", code, s)
    } else {
        s.to_string()
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub struct Span {
    pub file: u32,
    pub start: u32,
    pub end: u32,
}

impl Span {
    pub fn new(file: u32, start: usize, end: usize) -> Span {
        Span {
            file,
            start: start as u32,
            end: end as u32,
        }
    }

    pub fn to(self, other: Span) -> Span {
        Span {
            file: self.file,
            start: self.start.min(other.start),
            end: self.end.max(other.end),
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ErrorKind {
    Syntax,
    Name,
    Type,
    Unit,
    Math,
    Index,
    Capability,
    Io,
    Test,
    Thrown,
    Limit,
}

impl ErrorKind {
    pub fn label(self) -> String {
        match self {
            ErrorKind::Syntax => t!("syntax"),
            ErrorKind::Name => t!("name"),
            ErrorKind::Type => t!("type"),
            ErrorKind::Unit => t!("unit"),
            ErrorKind::Math => t!("math"),
            ErrorKind::Index => t!("index"),
            ErrorKind::Capability => t!("permission"),
            ErrorKind::Io => t!("file"),
            ErrorKind::Test => t!("test"),
            ErrorKind::Thrown => t!("thrown"),
            ErrorKind::Limit => t!("limit"),
        }
    }
}

#[derive(Clone, Debug)]
pub struct KError {
    pub kind: ErrorKind,
    /// The message, in the message language of the moment it was made.
    pub message: String,
    pub hint: Option<String>,
    pub span: Option<Span>,
    /// Function calls active when a runtime error happened (innermost first).
    pub trace: Vec<(String, Span)>,
}

impl KError {
    pub fn new(kind: ErrorKind, span: Option<Span>, message: impl Into<String>) -> KError {
        KError {
            kind,
            message: message.into(),
            hint: None,
            span,
            trace: Vec::new(),
        }
    }

    pub fn hint(mut self, hint: impl Into<String>) -> KError {
        self.hint = Some(hint.into());
        self
    }

    /// Attach a location if the error does not have one yet.
    pub fn at(mut self, span: Span) -> KError {
        if self.span.is_none() {
            self.span = Some(span);
        }
        self
    }

    pub fn message(&self) -> &str {
        &self.message
    }

    pub fn hint_text(&self) -> Option<&str> {
        self.hint.as_deref()
    }
}

pub type KResult<T> = Result<T, KError>;

thread_local! {
    static SOURCES: RefCell<Vec<(String, Rc<str>)>> = const { RefCell::new(Vec::new()) };
}

/// Register a source text for error reporting; returns its file id.
pub fn add_source(name: &str, text: &str) -> u32 {
    SOURCES.with(|s| {
        let mut s = s.borrow_mut();
        s.push((name.to_string(), Rc::from(text)));
        (s.len() - 1) as u32
    })
}

/// Forget the source that was registered last, a text that a program read.
pub fn forget_source(file: u32) {
    SOURCES.with(|s| s.borrow_mut().truncate(file as usize));
}

/// Forget every registered source. The web page does this before each
/// button press, so that a page left open for a day does not keep every
/// version of the program it ran.
pub fn clear_sources() {
    SOURCES.with(|s| s.borrow_mut().clear());
}

pub fn source(file: u32) -> Option<(String, Rc<str>)> {
    SOURCES.with(|s| s.borrow().get(file as usize).cloned())
}

/// The source text a span covers.
pub fn snippet(span: Span) -> Option<String> {
    let (_, text) = source(span.file)?;
    text.get(span.start as usize..span.end as usize)
        .map(|s| s.to_string())
}

/// Terminal display width of a character (CJK = 2 columns).
pub fn char_width(c: char) -> usize {
    let u = c as u32;
    let wide = (0x1100..=0x115F).contains(&u)
        || (0x2E80..=0xA4CF).contains(&u)
        || (0xAC00..=0xD7A3).contains(&u)
        || (0xF900..=0xFAFF).contains(&u)
        || (0xFE30..=0xFE4F).contains(&u)
        || (0xFF00..=0xFF60).contains(&u)
        || (0xFFE0..=0xFFE6).contains(&u)
        || (0x1F300..=0x1FAFF).contains(&u)
        || (0x20000..=0x3FFFD).contains(&u);
    if c == '\t' {
        4
    } else if wide {
        2
    } else {
        1
    }
}

pub fn str_width(s: &str) -> usize {
    s.chars().map(char_width).sum()
}

/// (1-based line number, line text, byte offset of line start)
pub fn line_of(text: &str, offset: usize) -> (usize, &str, usize) {
    let offset = offset.min(text.len());
    let start = text[..offset].rfind('\n').map(|i| i + 1).unwrap_or(0);
    let end = text[start..]
        .find('\n')
        .map(|i| start + i)
        .unwrap_or(text.len());
    let line_no = text[..start].matches('\n').count() + 1;
    (line_no, text[start..end].trim_end_matches('\r'), start)
}

/// `file:line` for a span (used in stack traces and `explain`).
pub fn location(span: Span) -> String {
    match source(span.file) {
        Some((name, text)) => {
            let (line, _, _) = line_of(&text, span.start as usize);
            format!("{}:{}", name, line)
        }
        None => String::from("?"),
    }
}

pub fn line_number(span: Span) -> usize {
    match source(span.file) {
        Some((_, text)) => line_of(&text, span.start as usize).0,
        None => 0,
    }
}

/// Render an error with its source excerpt, caret and hint.
pub fn render(e: &KError) -> String {
    render_with(e, false)
}

/// Render a problem that does not stop the program.
pub fn render_warning(e: &KError) -> String {
    render_with(e, true)
}

fn render_with(e: &KError, warning: bool) -> String {
    let mut out = String::new();
    let head = if warning {
        format!("{}[{}]", t!("warning"), e.kind.label())
    } else {
        format!("{}[{}]", t!("error"), e.kind.label())
    };
    out.push_str(&paint(if warning { "1;33" } else { "1;31" }, &head));
    out.push_str(&paint("1", &format!(": {}", e.message())));
    out.push('\n');
    if let Some(span) = e.span {
        if let Some((name, text)) = source(span.file) {
            let (line_no, line, line_start) = line_of(&text, span.start as usize);
            let col_bytes = span.start as usize - line_start;
            let before = &line[..col_bytes.min(line.len())];
            // The caret lines up on screen (CJK characters are two columns
            // wide), but the location counts characters, as editors do.
            let col = str_width(before);
            let gutter = line_no.to_string().len();
            out.push_str(&format!(
                "{}{} {}:{}:{}\n",
                " ".repeat(gutter + 1),
                paint("34", "-->"),
                name,
                line_no,
                before.chars().count() + 1
            ));
            out.push_str(&format!("{} {}\n", " ".repeat(gutter), paint("34", "|")));
            let shown = line.replace('\t', "    ");
            out.push_str(&format!(
                "{} {} {}\n",
                paint("34", &line_no.to_string()),
                paint("34", "|"),
                shown
            ));
            let end = (span.end as usize)
                .min(line_start + line.len())
                .max(span.start as usize);
            let width =
                str_width(&line[col_bytes.min(line.len())..(end - line_start).min(line.len())])
                    .max(1);
            out.push_str(&format!(
                "{} {} {}{}\n",
                " ".repeat(gutter),
                paint("34", "|"),
                " ".repeat(col),
                paint(if warning { "1;33" } else { "1;31" }, &"^".repeat(width))
            ));
        }
    }
    if let Some(h) = e.hint_text() {
        out.push_str(&format!("  = {}: {}\n", paint("1;36", &t!("hint")), h));
    }
    // Innermost call first: "inside f, which was called at file:12".
    // Repeated frames (recursion) are shown once with a count.
    let mut groups: Vec<(&str, String, usize)> = Vec::new();
    for (name, span) in &e.trace {
        let loc = location(*span);
        match groups.last_mut() {
            Some((n, l, count)) if *n == name.as_str() && *l == loc => *count += 1,
            _ => groups.push((name.as_str(), loc, 1)),
        }
    }
    for (name, loc, count) in groups.iter().take(8) {
        let times = if *count > 1 {
            format!(" ×{}", count)
        } else {
            String::new()
        };
        out.push_str(&format!(
            "  = {}: {} ({} {}){}\n",
            t!("in function"),
            name,
            t!("called at"),
            loc,
            times
        ));
    }
    if groups.len() > 8 {
        let rest: usize = groups[8..].iter().map(|g| g.2).sum();
        let more = if crate::messages::singular(rest) {
            t!("{} more call", rest)
        } else {
            t!("{} more calls", rest)
        };
        out.push_str(&format!("  = … {}\n", more));
    }
    out
}

/// Levenshtein distance, for "did you mean …?" suggestions.
pub fn edit_distance(a: &str, b: &str) -> usize {
    let a: Vec<char> = a.chars().collect();
    let b: Vec<char> = b.chars().collect();
    let mut prev: Vec<usize> = (0..=b.len()).collect();
    for i in 1..=a.len() {
        let mut cur = vec![i; b.len() + 1];
        for j in 1..=b.len() {
            let cost = if a[i - 1] == b[j - 1] { 0 } else { 1 };
            cur[j] = (prev[j] + 1).min(cur[j - 1] + 1).min(prev[j - 1] + cost);
        }
        prev = cur;
    }
    prev[b.len()]
}

/// The closest candidate within a sensible distance. Ties go to the
/// candidate closest in length, then to the first in alphabetical order,
/// so the same mistake always gets the same suggestion.
pub fn suggest<'a, I: IntoIterator<Item = &'a str>>(name: &str, candidates: I) -> Option<String> {
    let max = match name.chars().count() {
        0..=2 => 1,
        3..=5 => 2,
        _ => 3,
    };
    let short = name.chars().count() <= 2;
    let len = name.chars().count();
    let mut best: Option<(usize, usize, &str)> = None;
    for c in candidates {
        if c == name {
            continue;
        }
        // For one- or two-letter names any other short name is "close";
        // only suggest one that shares a letter (x → xs, i → ix).
        if short && !c.chars().any(|ch| name.contains(ch)) {
            continue;
        }
        let d = edit_distance(name, c);
        let key = (d, c.chars().count().abs_diff(len), c);
        if d <= max && best.map_or(true, |b| key < b) {
            best = Some(key);
        }
    }
    best.map(|(_, _, c)| c.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn suggestions_do_not_depend_on_order() {
        assert_eq!(
            suggest("sortd", ["sorted", "sort"]).as_deref(),
            Some("sort")
        );
        assert_eq!(
            suggest("sortd", ["sort", "sorted"]).as_deref(),
            Some("sort")
        );
        assert_eq!(suggest("totl", ["total", "tot"]).as_deref(), Some("tot"));
        assert_eq!(suggest("x", ["y", "xs"]).as_deref(), Some("xs"));
        assert_eq!(suggest("qqqq", ["total"]), None);
    }
}
