//! What the playground's editor asks while someone types (see web/):
//!
//! * [`colors`]: which words are keywords, built-in functions, numbers,
//!   units, text or comments, also in a program that is half written;
//! * [`problems`]: what `lang check` finds, with the changes that mend
//!   each problem;
//! * [`complete`]: the words that can be written where the cursor is, in
//!   the language the program is written in, and outlines of `if`, `for`
//!   and the other blocks;
//! * [`help`]: what the word under the cursor is;
//! * [`mend`]: the program with every problem mended that `lang fix`
//!   can mend.
//!
//! Every answer is JSON. Places in the text count UTF-16 code units, the
//! way JavaScript counts the characters of a string.

use crate::check;
use crate::diag::{self, KError, Lang};
use crate::keywords::{self, KeywordSet, Kw, ALL_KWS, BUILTIN_NAMES, LANGS};
use crate::lexer::{self, StrPiece, Tok, Token};
use crate::natural::{self, Target};
use crate::parser;
use crate::playground;
use crate::reference;
use crate::units::{self, Resolved};
use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::fmt::Write;

// ---------- places ----------

/// The UTF-16 offset of each byte offset of a text.
struct Places(Vec<u32>);

impl Places {
    fn new(src: &str) -> Places {
        let mut v = vec![0u32; src.len() + 1];
        let mut u = 0u32;
        for (i, c) in src.char_indices() {
            for slot in &mut v[i..i + c.len_utf8()] {
                *slot = u;
            }
            u += c.len_utf16() as u32;
        }
        v[src.len()] = u;
        Places(v)
    }

    fn of(&self, byte: usize) -> u32 {
        self.0[byte.min(self.0.len() - 1)]
    }
}

/// The byte offset of a UTF-16 offset (the end of the text when it is
/// past the end).
pub fn byte_offset(src: &str, utf16: usize) -> usize {
    let mut u = 0;
    for (i, c) in src.char_indices() {
        if u >= utf16 {
            return i;
        }
        u += c.len_utf16();
    }
    src.len()
}

fn utf16_len(s: &str) -> usize {
    s.chars().map(char::len_utf16).sum()
}

/// The first character boundary at or after `i`.
fn ceil_char(src: &str, i: usize) -> usize {
    let mut i = i.min(src.len());
    while !src.is_char_boundary(i) {
        i += 1;
    }
    i
}

/// The last character boundary at or before `i`.
fn floor_char(src: &str, i: usize) -> usize {
    let mut i = i.min(src.len());
    while !src.is_char_boundary(i) {
        i -= 1;
    }
    i
}

/// A text as a JSON string.
fn quote(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => {
                let _ = write!(out, "\\u{:04x}", c as u32);
            }
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

// ---------- reading a program that is still being written ----------

fn is_quote(c: char) -> bool {
    matches!(lexer::normalize(c), '"' | '\'' | '「' | '『' | '“' | '‘')
}

fn closing(open: char) -> char {
    match open {
        '「' => '」',
        '『' => '』',
        '“' => '”',
        '‘' => '’',
        c => c,
    }
}

/// Where a text that starts at `start` ends: after its closing quote when
/// that is on the same line, otherwise at the end of the line.
fn text_end(src: &str, start: usize, line_end: usize) -> usize {
    let mut chars = src[start..line_end].char_indices();
    let Some((_, open)) = chars.next() else {
        return line_end;
    };
    let close = closing(open);
    let mut depth = 0usize;
    while let Some((i, c)) = chars.next() {
        if c == '\\' {
            chars.next();
        } else if open != close && c == open {
            depth += 1;
        } else if c == close {
            if depth == 0 {
                return start + i + c.len_utf8();
            }
            depth -= 1;
        }
    }
    line_end
}

/// Read the tokens of `src[from..to]`, going on after each mistake: a text
/// that is not finished is taken to end with its line, and a character
/// Lang does not read is skipped. The parts that could not be read go
/// in `broken`, colored as text or as wrong.
fn read(
    src: &str,
    from: usize,
    to: usize,
    ks: &KeywordSet,
    tokens: &mut Vec<Token>,
    broken: &mut Vec<Paint>,
) {
    let mut at = from;
    while at < to {
        let (got, failed) = lexer::lex_partial(&src[at..to], 0, at, ks);
        tokens.extend(got.into_iter().filter(|t| t.tok != Tok::Eof));
        let Some((e, start)) = failed else { break };
        let start = floor_char(src, start.clamp(at, to));
        let Some(first) = src[start..to].chars().next() else {
            break;
        };
        let line_end = src[start..to].find('\n').map_or(to, |i| start + i);
        let (end, color) = if is_quote(first) {
            (text_end(src, start, line_end), Color::Text)
        } else {
            let wrong_end = e.span.map_or(0, |s| s.end as usize);
            (
                ceil_char(src, wrong_end.max(start + first.len_utf8())).min(to),
                Color::Wrong,
            )
        };
        let end = end.max(start + first.len_utf8());
        broken.push(Paint { start, end, color });
        at = end;
    }
}

/// A program as it is being written: its tokens, read past its mistakes,
/// and the names it defines.
struct Draft<'a> {
    src: &'a str,
    ks: KeywordSet,
    tokens: Vec<Token>,
    broken: Vec<Paint>,
    own: HashSet<String>,
    functions: HashSet<String>,
    classes: HashSet<String>,
}

impl<'a> Draft<'a> {
    fn new(src: &'a str) -> Draft<'a> {
        let ks = KeywordSet::for_source(src);
        let mut tokens = Vec::new();
        let mut broken = Vec::new();
        read(src, 0, src.len(), &ks, &mut tokens, &mut broken);
        let own = parser::scan_names(&tokens);
        let mut functions = HashSet::new();
        let mut classes = HashSet::new();
        for w in tokens.windows(2) {
            match (&w[0].tok, &w[1].tok) {
                (Tok::Kw(Kw::Fn), Tok::Ident(n)) => {
                    functions.insert(n.clone());
                }
                (Tok::Kw(Kw::Class), Tok::Ident(n)) => {
                    classes.insert(n.clone());
                }
                _ => {}
            }
        }
        Draft {
            src,
            ks,
            tokens,
            broken,
            own,
            functions,
            classes,
        }
    }

    fn is_own(&self, name: &str) -> bool {
        self.own.contains(name) || self.functions.contains(name) || self.classes.contains(name)
    }

    /// The tokens around a place: those of the program, or of the `{…}` in
    /// a text when the place is inside one.
    fn tokens_at(&self, at: usize) -> Vec<Token> {
        let mut toks = self.tokens.clone();
        loop {
            let inside = toks.iter().find_map(|t| match &t.tok {
                Tok::Str(pieces) => pieces.iter().find_map(|p| match p {
                    StrPiece::Code(code, from) if *from <= at && at <= from + code.len() => {
                        Some((*from, from + code.len()))
                    }
                    _ => None,
                }),
                _ => None,
            });
            match inside {
                Some((from, to)) => {
                    let mut inner = Vec::new();
                    read(self.src, from, to, &self.ks, &mut inner, &mut Vec::new());
                    toks = inner;
                }
                None => return toks,
            }
        }
    }
}

// ---------- colors ----------

/// What a part of a program is, for its color.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Color {
    Keyword,
    /// `true`, `false`, `nil` and constants such as `pi`.
    Constant,
    Number,
    Unit,
    /// Text in quotes.
    Text,
    /// The braces of `{…}` in a text.
    Brace,
    Comment,
    Builtin,
    /// A function or method of the program's own.
    Function,
    /// A class of the program's own.
    Class,
    /// A character Lang does not read.
    Wrong,
}

impl Color {
    fn code(self) -> &'static str {
        match self {
            Color::Keyword => "k",
            Color::Constant => "l",
            Color::Number => "n",
            Color::Unit => "u",
            Color::Text => "s",
            Color::Brace => "i",
            Color::Comment => "c",
            Color::Builtin => "b",
            Color::Function => "f",
            Color::Class => "t",
            Color::Wrong => "e",
        }
    }
}

/// A colored part of a program, by byte offsets.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Paint {
    pub start: usize,
    pub end: usize,
    pub color: Color,
}

fn is_number(t: &Token) -> bool {
    matches!(t.tok, Tok::Num(_) | Tok::CurNum(..))
}

/// Does a word right after a number belong to it as its unit? The
/// parser's own rule (`unit_follows`), told from the tokens alone.
fn unit_after_number(word: &str, next: Option<&Token>) -> bool {
    if natural::particle(word).is_some() || natural::HELPERS.contains(&word) {
        return false;
    }
    if !units::is_known(word)
        && (natural::trailing_particle(word).is_some() || natural::leading_particle(word).is_some())
    {
        return false;
    }
    !matches!(
        next.map(|t| &t.tok),
        Some(
            Tok::LParen
                | Tok::Assign
                | Tok::FatArrow
                | Tok::Colon
                | Tok::PlusAssign
                | Tok::MinusAssign
        )
    )
}

struct Painter<'d, 'a> {
    draft: &'d Draft<'a>,
    /// The colors of each word, relative to its start, as found once.
    words: RefCell<HashMap<(String, bool), Vec<(usize, usize, Color)>>>,
}

impl<'d, 'a> Painter<'d, 'a> {
    fn new(draft: &'d Draft<'a>) -> Painter<'d, 'a> {
        Painter {
            draft,
            words: RefCell::new(HashMap::new()),
        }
    }

    /// Color `src[from..to]`, whose tokens and broken parts are given.
    fn paint(
        &self,
        from: usize,
        to: usize,
        toks: &[Token],
        broken: &[Paint],
        out: &mut Vec<Paint>,
    ) {
        self.tokens(toks, out);
        out.extend_from_slice(broken);
        // Comments are in the gaps between the tokens.
        let mut taken: Vec<(usize, usize)> = toks
            .iter()
            .map(|t| (t.span.start as usize, t.span.end as usize))
            .chain(broken.iter().map(|p| (p.start, p.end)))
            .collect();
        taken.sort_unstable();
        let mut at = from;
        for (s, e) in taken.into_iter().chain(std::iter::once((to, to))) {
            if s > at {
                self.comments(at, s.min(to), out);
            }
            at = at.max(e);
        }
    }

    fn comments(&self, from: usize, to: usize, out: &mut Vec<Paint>) {
        let src = self.draft.src;
        let mut at = from;
        while at < to {
            let Some(i) = src[at..to].find(['#', '＃']) else {
                return;
            };
            let start = at + i;
            let end = src[start..to].find('\n').map_or(to, |j| start + j);
            out.push(Paint {
                start,
                end,
                color: Color::Comment,
            });
            at = end;
        }
    }

    fn tokens(&self, toks: &[Token], out: &mut Vec<Paint>) {
        // In `5 km -> min/km`, the words after `->` are units.
        let mut target = false;
        let mut last_unit: Option<usize> = None;
        for (i, t) in toks.iter().enumerate() {
            let (start, end) = (t.span.start as usize, t.span.end as usize);
            let prev = i.checked_sub(1).map(|j| &toks[j]);
            let next = toks.get(i + 1);
            let mut push = |color| {
                out.push(Paint { start, end, color });
            };
            let mut still_target = false;
            match &t.tok {
                Tok::Num(_) | Tok::CurNum(..) => {
                    push(Color::Number);
                    still_target = target && matches!(prev.map(|p| &p.tok), Some(Tok::Caret));
                }
                Tok::Str(pieces) => self.text(t, pieces, out),
                // The name of a field or key: node.then, {then: 1}
                Tok::Kw(_) if prev.is_some_and(|p| p.tok == Tok::Dot) => {
                    if next.is_some_and(|n| n.tok == Tok::LParen) {
                        push(Color::Function);
                    }
                }
                Tok::Kw(_) if next.is_some_and(|n| n.tok == Tok::Colon) => {}
                Tok::Kw(Kw::True | Kw::False | Kw::Nil) => push(Color::Constant),
                Tok::Kw(Kw::To) => {
                    push(Color::Keyword);
                    still_target = true;
                }
                Tok::Kw(_) => push(Color::Keyword),
                Tok::Arrow => still_target = true,
                Tok::Slash | Tok::Star | Tok::Caret => still_target = target,
                Tok::Percent if prev.is_some_and(is_number) && !t.spaced => push(Color::Unit),
                Tok::Ident(w) => {
                    let after_unit = last_unit.is_some_and(|u| u + 2 == i)
                        && matches!(prev.map(|p| &p.tok), Some(Tok::Slash | Tok::Star))
                        && !prev.is_some_and(|p| p.spaced)
                        && !t.spaced;
                    let unit = (prev.is_some_and(is_number) && unit_after_number(w, next))
                        || (target
                            && matches!(
                                prev.map(|p| &p.tok),
                                Some(Tok::Arrow | Tok::Kw(Kw::To) | Tok::Slash | Tok::Star)
                            ))
                        || after_unit;
                    if unit {
                        push(Color::Unit);
                        last_unit = Some(i);
                        still_target = target;
                    } else if matches!(prev.map(|p| &p.tok), Some(Tok::Dot)) {
                        // A method or field: obj.save(), obj.name
                        if matches!(next.map(|n| &n.tok), Some(Tok::LParen)) {
                            push(Color::Function);
                        }
                    } else {
                        let called = matches!(next.map(|n| &n.tok), Some(Tok::LParen));
                        if self.draft.src[start..].starts_with(['`', '\u{FF40}']) {
                            // `si`: a name as it is, never natural wording
                            if let Some(Some(color)) = self.known(w, called) {
                                push(color);
                            }
                            still_target = false;
                            target = still_target;
                            continue;
                        }
                        for (a, b, color) in self.word(w, called) {
                            out.push(Paint {
                                start: start + a,
                                end: start + b,
                                color,
                            });
                        }
                    }
                }
                _ => {}
            }
            target = still_target;
        }
    }

    /// The colors in a text: the text itself, and the code in its `{…}`.
    fn text(&self, t: &Token, pieces: &[StrPiece], out: &mut Vec<Paint>) {
        let (start, end) = (t.span.start as usize, t.span.end as usize);
        let mut at = start;
        for p in pieces {
            let StrPiece::Code(code, from) = p else {
                continue;
            };
            let (from, to) = (*from, from + code.len());
            if from < 1 || from - 1 < at || to >= end {
                continue;
            }
            out.push(Paint {
                start: at,
                end: from - 1,
                color: Color::Text,
            });
            out.push(Paint {
                start: from - 1,
                end: from,
                color: Color::Brace,
            });
            let mut toks = Vec::new();
            let mut broken = Vec::new();
            read(
                self.draft.src,
                from,
                to,
                &self.draft.ks,
                &mut toks,
                &mut broken,
            );
            self.paint(from, to, &toks, &broken, out);
            out.push(Paint {
                start: to,
                end: to + 1,
                color: Color::Brace,
            });
            at = to + 1;
        }
        out.push(Paint {
            start: at,
            end,
            color: Color::Text,
        });
    }

    /// The colors of a word, relative to its start.
    fn word(&self, w: &str, called: bool) -> Vec<(usize, usize, Color)> {
        let key = (w.to_string(), called);
        if let Some(found) = self.words.borrow().get(&key) {
            return found.clone();
        }
        let mut found = Vec::new();
        self.word_parts(w, 0, called, &mut found);
        self.words.borrow_mut().insert(key, found.clone());
        found
    }

    /// The color of a name of the program's own or of Lang, if it has one;
    /// None when the word is no such name.
    fn known(&self, w: &str, called: bool) -> Option<Option<Color>> {
        let d = self.draft;
        Some(if d.classes.contains(w) {
            Some(Color::Class)
        } else if d.functions.contains(w) {
            Some(Color::Function)
        } else if d.own.contains(w) {
            called.then_some(Color::Function)
        } else if keywords::builtin_canonical(w).is_some() {
            Some(Color::Builtin)
        } else if crate::interp::is_constant_name(w) {
            Some(Color::Constant)
        } else {
            return None;
        })
    }

    fn word_parts(&self, w: &str, at: usize, called: bool, out: &mut Vec<(usize, usize, Color)>) {
        let d = self.draft;
        let whole = |color| (at, at + w.len(), color);
        if let Some(color) = self.known(w, called) {
            return out.extend(color.map(whole));
        }
        if natural::particle(w).is_some() || natural::HELPERS.contains(&w) {
            return out.push(whole(Color::Keyword));
        }
        let own = |n: &str| d.is_own(n);
        // Other words for functions, and verbs with endings: 表示する, show
        if let Some(r) = natural::resolve(w, &own) {
            return out.push(whole(match r.target {
                Target::Builtin(_) => Color::Builtin,
                Target::Own(_) => Color::Function,
            }));
        }
        // を表示する: a particle written together with what follows
        if let Some((p, _, rest)) = natural::leading_particle(w) {
            out.push((at, at + p.len(), Color::Keyword));
            return self.word_parts(rest, at + p.len(), called, out);
        }
        // リストに5: names, numbers and particles written together
        if let Some(pieces) = natural::split_glued(w, &own) {
            for (a, b, piece) in pieces {
                let color = match piece {
                    natural::Piece::Number => Some(Color::Number),
                    natural::Piece::Particle(_) => Some(Color::Keyword),
                    natural::Piece::Name => {
                        let part = &w[a..b];
                        if d.functions.contains(part) {
                            Some(Color::Function)
                        } else if d.classes.contains(part) {
                            Some(Color::Class)
                        } else {
                            None
                        }
                    }
                };
                if let Some(c) = color {
                    out.push((at + a, at + b, c));
                }
            }
            return;
        }
        // 변수를: a name with its particle
        if let Some((rest, _, _)) = natural::trailing_particle(w) {
            if d.is_own(rest) || keywords::builtin_canonical(rest).is_some() {
                self.word_parts(rest, at, called, out);
                out.push((at + rest.len(), at + w.len(), Color::Keyword));
            }
        }
    }
}

/// The colors of a program, in order (byte offsets).
pub fn paint(src: &str) -> Vec<Paint> {
    let d = Draft::new(src);
    let painter = Painter::new(&d);
    let mut out = Vec::new();
    painter.paint(0, src.len(), &d.tokens, &d.broken, &mut out);
    out.retain(|p| p.start < p.end);
    out.sort_by_key(|p| (p.start, p.end));
    out
}

/// The colors of a program: `[[from, to, color], …]`, where color is one
/// of k (keyword), l (constant), n (number), u (unit), s (text), i (the
/// braces of `{…}` in a text), c (comment), b (built-in function),
/// f (function of the program's own), t (class) and e (wrong character).
pub fn colors(src: &str) -> String {
    let places = Places::new(src);
    let mut out = String::from("[");
    for (i, p) in paint(src).iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        let _ = write!(
            out,
            "[{},{},\"{}\"]",
            places.of(p.start),
            places.of(p.end),
            p.color.code()
        );
    }
    out.push(']');
    out
}

// ---------- problems ----------

/// A change that mends a problem: `start..end` becomes `text`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Change {
    pub start: usize,
    pub end: usize,
    pub text: String,
}

/// A problem in a program, as the editor shows it.
#[derive(Clone, Debug)]
pub struct Problem {
    pub start: usize,
    pub end: usize,
    pub warning: bool,
    /// What kind of problem it is (`name`, `syntax` …), in the message
    /// language.
    pub kind: String,
    pub message: String,
    pub hint: Option<String>,
    /// The changes that mend it (all at once).
    pub fixes: Vec<Change>,
}

fn problem(src: &str, e: &KError, warning: bool, fixes: Vec<Change>) -> Problem {
    let (start, end) = match e.span {
        Some(s) => (s.start as usize, s.end as usize),
        None => (src.len(), src.len()),
    };
    let mut start = floor_char(src, start);
    let mut end = ceil_char(src, end.max(start));
    // Show at least one character.
    if start == end {
        match src[start..].chars().next() {
            Some(c) if c != '\n' => end = start + c.len_utf8(),
            _ if start > 0 => start = floor_char(src, start - 1),
            _ => {}
        }
    }
    Problem {
        start,
        end,
        warning,
        kind: e.kind.label(),
        message: e.message.clone(),
        hint: e.hint.clone(),
        fixes,
    }
}

/// The problems `lang check` finds in a program, with their fixes.
/// Messages are in the language the playground's Run button would use.
pub fn find_problems(src: &str, page: Lang) -> Vec<Problem> {
    let file = playground::begin(src, page);
    match parser::parse_program(src, file) {
        Err(e) => vec![problem(src, &e, false, Vec::new())],
        Ok(prog) => {
            let report = check::check(&prog, &HashSet::new());
            let mut out: Vec<Problem> = report
                .errors
                .iter()
                .enumerate()
                .map(|(i, e)| {
                    let mut fixes: Vec<Change> = report
                        .fixes
                        .iter()
                        .filter(|f| f.error == i)
                        .map(|f| Change {
                            start: f.span.start as usize,
                            end: f.span.end as usize,
                            text: f.text.clone(),
                        })
                        .collect();
                    fixes.sort_by_key(|c| (c.start, c.end));
                    fixes.dedup();
                    problem(src, e, false, fixes)
                })
                .collect();
            out.extend(
                report
                    .warnings
                    .iter()
                    .map(|w| problem(src, w, true, Vec::new())),
            );
            out
        }
    }
}

/// The problems as JSON: `[{"from", "to", "line", "col", "level",
/// "kind", "message", "hint", "fixes": [{"from", "to", "text"}]}]`, with
/// level "error" or "warning" and line and col counted from 1.
pub fn problems(src: &str, page: Lang) -> String {
    let places = Places::new(src);
    let mut out = String::from("[");
    for (i, p) in find_problems(src, page).iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        let (line, _, line_start) = diag::line_of(src, p.start);
        let col = src[line_start..p.start].chars().count() + 1;
        let fixes: Vec<String> = p
            .fixes
            .iter()
            .map(|c| {
                format!(
                    "{{\"from\":{},\"to\":{},\"text\":{}}}",
                    places.of(c.start),
                    places.of(c.end),
                    quote(&c.text)
                )
            })
            .collect();
        let _ = write!(
            out,
            "{{\"from\":{},\"to\":{},\"line\":{},\"col\":{},\"level\":\"{}\",\"kind\":{},\"message\":{},\"hint\":{},\"fixes\":[{}]}}",
            places.of(p.start),
            places.of(p.end),
            line,
            col,
            if p.warning { "warning" } else { "error" },
            quote(&p.kind),
            quote(&p.message),
            p.hint.as_deref().map_or("null".to_string(), quote),
            fixes.join(",")
        );
    }
    out.push(']');
    out
}

/// The program with everything mended that `lang fix` mends:
/// `{"text": …, "changes": n}`.
pub fn mend(src: &str, page: Lang) -> String {
    playground::begin(src, page);
    let (text, changes) = crate::fix::mend(&t!("program"), src);
    format!(
        "{{\"text\":{},\"changes\":{}}}",
        quote(&text),
        changes.len()
    )
}

// ---------- completion ----------

/// What a suggestion is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum ItemKind {
    Keyword,
    /// An outline of a block: `if condition { … }`.
    Outline,
    Builtin,
    Function,
    Class,
    /// A name of the program's own.
    Name,
    Constant,
    Unit,
}

impl ItemKind {
    fn code(self) -> &'static str {
        match self {
            ItemKind::Keyword => "keyword",
            ItemKind::Outline => "outline",
            ItemKind::Builtin => "builtin",
            ItemKind::Function => "function",
            ItemKind::Class => "class",
            ItemKind::Name => "name",
            ItemKind::Constant => "constant",
            ItemKind::Unit => "unit",
        }
    }
}

/// A word that can be written where the cursor is.
#[derive(Clone, Debug)]
pub struct Item {
    /// What the list shows.
    pub label: String,
    pub kind: ItemKind,
    /// What is written in place of the word being typed.
    pub insert: String,
    /// What to select in `insert` once it is written (byte offsets in
    /// `insert`); when empty, the cursor goes there.
    pub select: (usize, usize),
    /// A signature, an outline's shape, or the English word.
    pub detail: String,
    /// What it does.
    pub doc: String,
    /// A line to put at the top of the program too: `# lang: es`, which
    /// Spanish, French and Portuguese keywords need.
    pub head: String,
}

/// The suggestions for a place: they replace `start..end`.
#[derive(Clone, Debug)]
pub struct Completion {
    pub start: usize,
    pub end: usize,
    pub items: Vec<Item>,
}

/// A suggestion before it is ranked.
struct Candidate {
    item: Item,
    /// Other words it is found by: its English name, other words for it.
    aliases: Vec<String>,
    /// Shown only when its own label starts with what was typed: words
    /// in another language than the program's, other spellings.
    shy: bool,
    rank: u8,
}

/// How well a suggestion fits what was typed (lower is better).
fn fit(label: &str, aliases: &[String], typed: &str, shy: bool) -> Option<u8> {
    if typed.is_empty() {
        return if shy { None } else { Some(1) };
    }
    let t = typed.to_lowercase();
    let l = label.to_lowercase();
    if l == t {
        return Some(0);
    }
    if l.starts_with(&t) {
        return Some(if shy { 2 } else { 1 });
    }
    if shy {
        return None;
    }
    if aliases.iter().any(|a| a.to_lowercase().starts_with(&t)) {
        return Some(2);
    }
    // The letters typed, in order: rdt → read_text
    let mut want = t.chars().peekable();
    let mut first = true;
    for c in l.chars() {
        match want.peek() {
            Some(&w) if w == c => {
                want.next();
            }
            _ if first => return None,
            _ => {}
        }
        first = false;
    }
    want.peek().is_none().then_some(3)
}

/// Words a placeholder in an outline becomes in each language (the order
/// of `LANGS`).
const PLACEHOLDERS: &[[&str; 7]] = &[
    [
        "condition",
        "条件",
        "条件",
        "조건",
        "condición",
        "condition",
        "condição",
    ],
    [
        "item",
        "要素",
        "元素",
        "항목",
        "elemento",
        "élément",
        "elemento",
    ],
    [
        "items",
        "リスト",
        "列表",
        "목록",
        "elementos",
        "éléments",
        "elementos",
    ],
    ["name", "名前", "名字", "이름", "nombre", "nom", "nome"],
    ["Name", "名前", "名字", "이름", "Nombre", "Nom", "Nome"],
    ["field", "項目", "字段", "필드", "campo", "champ", "campo"],
    [
        "method",
        "処理",
        "方法",
        "메서드",
        "método",
        "méthode",
        "método",
    ],
    [
        "problem",
        "問題",
        "问题",
        "문제",
        "problema",
        "problème",
        "problema",
    ],
];

/// Outlines of blocks, written in English: the keyword they are found by,
/// the outline, and the word to select once it is written. `translate`
/// writes them in the other languages.
const OUTLINES: &[(Kw, &str, &str)] = &[
    (Kw::If, "if condition {\n  \n}", "condition"),
    (Kw::If, "if condition {\n  \n} else {\n  \n}", "condition"),
    (Kw::For, "for item in items {\n  \n}", "item"),
    (Kw::While, "while condition {\n  \n}", "condition"),
    (Kw::Repeat, "repeat 3 {\n  \n}", "3"),
    (Kw::Fn, "fn name(x) {\n  return x\n}", "name"),
    (
        Kw::Class,
        "class Name {\n  field = 0\n\n  fn method() {\n    return self.field\n  }\n}",
        "Name",
    ),
    (
        Kw::Try,
        "try {\n  \n} catch problem {\n  print(problem)\n}",
        "",
    ),
    (
        Kw::Match,
        "match x {\n  1 => print(1)\n  else => print(2)\n}",
        "x",
    ),
    (Kw::Test, "test \"name\" {\n  expect 1 + 1 == 2\n}", "name"),
];

/// An outline in a language.
#[derive(Clone, Debug)]
struct Outline {
    kw: Kw,
    text: String,
    select: (usize, usize),
}

thread_local! {
    static OUTLINES_IN: RefCell<HashMap<&'static str, Vec<Outline>>> = RefCell::new(HashMap::new());
}

/// The word a placeholder becomes in a language.
fn placeholder(word: &str, lang: &str) -> Option<&'static str> {
    let i = LANGS.iter().position(|l| *l == lang)?;
    PLACEHOLDERS
        .iter()
        .find(|row| row[0] == word)
        .map(|row| row[i])
}

/// The outlines written in a language.
fn outlines(lang: &'static str) -> Vec<Outline> {
    if let Some(found) = OUTLINES_IN.with(|o| o.borrow().get(lang).cloned()) {
        return found;
    }
    let code_lang = diag::code_lang();
    let made: Vec<Outline> = OUTLINES
        .iter()
        .filter_map(|(kw, english, select)| outline(*kw, english, select, lang))
        .collect();
    diag::set_code_lang(code_lang);
    OUTLINES_IN.with(|o| o.borrow_mut().insert(lang, made.clone()));
    made
}

fn outline(kw: Kw, english: &str, select: &str, lang: &'static str) -> Option<Outline> {
    let text = if lang == "en" {
        english.to_string()
    } else {
        let file = diag::add_source("<outline>", english);
        crate::translate::translate(english, file, lang).ok()?
    };
    // translate starts Spanish, French and Portuguese with `# lang: xx`:
    // the program the outline goes into says that already, or gets the
    // line as the item's `head`.
    let text: String = text
        .lines()
        .filter(|l| keywords::pragma_langs(l).is_none())
        .collect::<Vec<_>>()
        .join("\n");
    // Put the language's own words in place of the English placeholders.
    let ks = KeywordSet::new(&[lang]);
    let toks = lexer::lex(&text, 0, 0, &ks).ok()?;
    let mut out = String::with_capacity(text.len());
    let mut at = 0;
    let mut chosen = None;
    for t in &toks {
        let (start, end) = (t.span.start as usize, t.span.end as usize);
        let (word, from, to) = match &t.tok {
            Tok::Ident(w) => (w.as_str(), start, end),
            Tok::Num(n) => (n.as_str(), start, end),
            Tok::Str(pieces) => match pieces.as_slice() {
                [StrPiece::Lit(w)] => (w.as_str(), start + 1, end - 1),
                _ => continue,
            },
            _ => continue,
        };
        let new = placeholder(word, lang).unwrap_or(word);
        out.push_str(&text[at..from]);
        let place = out.len();
        out.push_str(new);
        if chosen.is_none() && !select.is_empty() && word == select {
            chosen = Some((place, out.len()));
        }
        at = to;
    }
    out.push_str(&text[at..]);
    let select = chosen.unwrap_or_else(|| {
        // The cursor goes in the first block.
        let p = out.find("{\n").map_or(out.len(), |i| i + 2);
        let p = p + out[p..].len() - out[p..].trim_start_matches(' ').len();
        (p, p)
    });
    Some(Outline {
        kw,
        text: out,
        select,
    })
}

/// An outline in one line, for the list: `if condition { … }`.
fn outline_shape(text: &str) -> String {
    text.lines()
        .filter(|l| !l.starts_with(' ') && !l.is_empty())
        .collect::<Vec<_>>()
        .join(" … ")
}

/// The word an outline is found by in a language: `while` is `の間` in
/// Japanese, which writes it after the condition.
fn outline_word(kw: Kw, lang: &str) -> Option<&'static str> {
    keywords::spelling(kw, lang).or(match kw {
        Kw::While => keywords::spelling(Kw::During, lang),
        _ => None,
    })
}

/// A function's name as it is written to call it, and the place for the
/// cursor: inside the parentheses when it takes arguments.
fn call(name: &str, takes_arguments: bool, parens: bool) -> (String, (usize, usize)) {
    if !parens {
        return (name.to_string(), (name.len(), name.len()));
    }
    let at = name.len() + if takes_arguments { 1 } else { 2 };
    (format!("{}()", name), (at, at))
}

/// The parameters of each function the program defines, and the comment
/// lines right above its definition.
fn function_info(d: &Draft, name: &str) -> Option<(Vec<String>, String, usize)> {
    let toks = &d.tokens;
    let i = toks.windows(2).position(|w| {
        matches!(w[0].tok, Tok::Kw(Kw::Fn | Kw::Class))
            && matches!(&w[1].tok, Tok::Ident(n) if n == name)
    })?;
    let mut params = Vec::new();
    if matches!(toks.get(i + 2).map(|t| &t.tok), Some(Tok::LParen)) {
        let mut depth = 0usize;
        for (j, t) in toks.iter().enumerate().skip(i + 3) {
            match &t.tok {
                Tok::RParen if depth == 0 => break,
                Tok::LParen | Tok::LBracket | Tok::LBrace => depth += 1,
                Tok::RParen | Tok::RBracket | Tok::RBrace => depth -= 1,
                Tok::Ident(p)
                    if depth == 0 && matches!(toks[j - 1].tok, Tok::LParen | Tok::Comma) =>
                {
                    params.push(p.clone())
                }
                _ => {}
            }
        }
    }
    let at = toks[i].span.start as usize;
    let (line, _, line_start) = diag::line_of(d.src, at);
    // The comments just above: what the function is for.
    let mut doc: Vec<&str> = Vec::new();
    for l in d.src[..line_start].lines().rev() {
        let t = l.trim();
        match t.strip_prefix('#').or_else(|| t.strip_prefix('＃')) {
            Some(c) if keywords::pragma_langs(t).is_none() && !t.starts_with("#!") => {
                doc.push(c.trim())
            }
            _ => break,
        }
    }
    doc.reverse();
    Some((params, doc.join("\n"), line))
}

/// What can be written at `at` (a byte offset) in a program.
pub fn suggest(src: &str, at: usize, page: Lang) -> Completion {
    playground::begin(src, page);
    let at = ceil_char(src, at);
    let d = Draft::new(src);
    // The word being typed. A number written before it is not part of it:
    // in `3k` the unit is being typed.
    let mut start = at;
    for (i, c) in src[..at].char_indices().rev() {
        if lexer::is_ident_continue(lexer::normalize(c)) {
            start = i;
        } else {
            break;
        }
    }
    let digits = src[start..at]
        .char_indices()
        .find(|(_, c)| !c.is_ascii_digit() && *c != '_')
        .map_or(at - start, |(i, _)| i);
    let glued_number = digits > 0;
    start += digits;
    let typed: String = src[start..at].chars().map(lexer::normalize).collect();
    let nothing = Completion {
        start,
        end: at,
        items: Vec::new(),
    };
    // Nothing to suggest in a text or a comment.
    let painter = Painter::new(&d);
    let mut paints = Vec::new();
    painter.paint(0, src.len(), &d.tokens, &d.broken, &mut paints);
    let in_text = paints.iter().any(|p| match p.color {
        Color::Comment => p.start < at && at <= p.end,
        Color::Text => p.start < at && (at < p.end || (at == p.end && d.broken.contains(p))),
        _ => false,
    });
    if in_text {
        return nothing;
    }
    let toks = d.tokens_at(start);
    let prev = toks.iter().rev().find(|t| (t.span.end as usize) <= start);
    let prev_tok = prev.map(|t| &t.tok);
    let touching = prev.is_some_and(|t| t.span.end as usize == start);
    let after_dot = touching && matches!(prev_tok, Some(Tok::Dot));
    let after_number = glued_number || prev.is_some_and(is_number);
    let unit_target = matches!(prev_tok, Some(Tok::Arrow | Tok::Kw(Kw::To)))
        || (touching && matches!(prev_tok, Some(Tok::Slash | Tok::Star)) && {
            // km/ … : a unit is being written after a unit
            let before = toks
                .iter()
                .rev()
                .find(|t| (t.span.end as usize) <= prev.map_or(0, |p| p.span.start as usize));
            before.is_some_and(|b| matches!(b.tok, Tok::Ident(_)))
                && paints.iter().any(|p| {
                    p.color == Color::Unit
                        && before.is_some_and(|b| b.span.start as usize == p.start)
                })
        });
    // In a sentence (「やあ」を表示する), a function is written without
    // parentheses.
    let sentence = matches!(prev_tok, Some(Tok::Kw(Kw::Wo)))
        || matches!(prev_tok, Some(Tok::Ident(w)) if natural::particle(w).is_some());
    let parens = !sentence && !src[at..].starts_with('(');

    let lang: &'static str = check::main_language(src).unwrap_or(page.code());
    let head = if matches!(lang, "es" | "fr" | "pt") && !d.ks.langs.contains(&lang) {
        format!("# lang: {}\n", lang)
    } else {
        String::new()
    };
    let ja = diag::is_ja();
    let mut cands: Vec<Candidate> = Vec::new();
    let item = |label: &str, kind: ItemKind| Item {
        label: label.to_string(),
        kind,
        insert: label.to_string(),
        select: (label.len(), label.len()),
        detail: String::new(),
        doc: String::new(),
        head: String::new(),
    };

    if unit_target || after_number {
        for u in units::known_names() {
            cands.push(Candidate {
                item: item(&u, ItemKind::Unit),
                aliases: Vec::new(),
                shy: u.chars().count() > 1 && typed.is_empty() && !unit_target,
                rank: 0,
            });
        }
    }
    if !unit_target && !after_dot {
        // Keywords: in the program's language, and English ones (which
        // work in every program) when they are typed.
        for &k in ALL_KWS {
            let english = keywords::spellings(k, "en");
            for (n, s) in keywords::spellings(k, lang).iter().enumerate() {
                let mut it = item(s, ItemKind::Keyword);
                if lang != "en" {
                    it.detail = english.join(" / ");
                    it.head = head.clone();
                }
                cands.push(Candidate {
                    item: it,
                    aliases: english.iter().map(|e| e.to_string()).collect(),
                    shy: n > 0 || after_number,
                    rank: 1,
                });
            }
            if lang != "en" {
                for s in english {
                    cands.push(Candidate {
                        item: item(s, ItemKind::Keyword),
                        aliases: Vec::new(),
                        shy: true,
                        rank: 1,
                    });
                }
            }
        }
    }
    if !unit_target && !after_number && !after_dot {
        for o in outlines(lang) {
            let Some(word) = outline_word(o.kw, lang) else {
                continue;
            };
            let english = keywords::spelling(o.kw, "en").unwrap_or("");
            cands.push(Candidate {
                item: Item {
                    label: word.to_string(),
                    kind: ItemKind::Outline,
                    insert: o.text.clone(),
                    select: o.select,
                    detail: outline_shape(&o.text),
                    doc: String::new(),
                    head: head.clone(),
                },
                aliases: vec![english.to_string()],
                shy: false,
                rank: 2,
            });
        }
    }
    if !unit_target && !after_number {
        // The program's own names.
        let mut names: Vec<&String> = d.own.iter().chain(&d.functions).chain(&d.classes).collect();
        names.sort();
        names.dedup();
        for n in names {
            if n == &typed
                && d.tokens
                    .iter()
                    .filter(|t| matches!(&t.tok, Tok::Ident(w) if w == n))
                    .count()
                    < 2
            {
                // Only the word being typed.
                continue;
            }
            let (kind, mut it) = if d.classes.contains(n) {
                (ItemKind::Class, item(n, ItemKind::Class))
            } else if d.functions.contains(n) {
                (ItemKind::Function, item(n, ItemKind::Function))
            } else {
                (ItemKind::Name, item(n, ItemKind::Name))
            };
            if let Some((params, doc, _)) = function_info(&d, n) {
                if kind == ItemKind::Function {
                    let (insert, select) = call(n, !params.is_empty(), parens);
                    it.insert = insert;
                    it.select = select;
                    it.detail = format!("{}({})", n, params.join(", "));
                }
                it.doc = doc;
            }
            cands.push(Candidate {
                item: it,
                aliases: Vec::new(),
                shy: false,
                rank: 0,
            });
        }
        // Built-in functions, by their names in the program's language.
        for row in BUILTIN_NAMES {
            let c = row[0];
            let name = keywords::builtin_in(c, lang);
            if d.is_own(name) {
                continue;
            }
            let entry = reference::entries().find(|e| e.name == c);
            let takes = entry.map_or(true, |e| !e.sig.contains("()"));
            let make = |name: &str| {
                let (insert, select) = call(name, takes, parens);
                Item {
                    label: name.to_string(),
                    kind: ItemKind::Builtin,
                    insert,
                    select,
                    detail: entry.map_or(String::new(), |e| match e.sig.strip_prefix(c) {
                        Some(rest) => format!("{}{}", name, rest),
                        None => e.sig.to_string(),
                    }),
                    doc: entry.map_or(String::new(), |e| if ja { e.ja } else { e.en }.to_string()),
                    head: String::new(),
                }
            };
            let mut aliases = vec![c.to_string()];
            aliases.extend(natural::synonyms_of(c).iter().map(|s| s.to_string()));
            cands.push(Candidate {
                item: make(name),
                aliases,
                shy: false,
                rank: 3,
            });
            if name != c {
                cands.push(Candidate {
                    item: make(c),
                    aliases: Vec::new(),
                    shy: true,
                    rank: 3,
                });
            }
        }
        if !after_dot {
            let pi = match lang {
                "ja" => "円周率",
                "zh" => "圆周率",
                "ko" => "원주율",
                _ => "pi",
            };
            let mut it = item(pi, ItemKind::Constant);
            it.detail = "π = 3.14159…".to_string();
            cands.push(Candidate {
                item: it,
                aliases: vec!["pi".to_string()],
                shy: false,
                rank: 4,
            });
        }
    }

    let mut ranked: Vec<(u8, bool, u8, usize, Item)> = cands
        .into_iter()
        .filter_map(|c| {
            let f = fit(&c.item.label, &c.aliases, &typed, c.shy)?;
            let n = c.item.label.chars().count();
            Some((f, c.shy, c.rank, n, c.item))
        })
        .collect();
    ranked.sort_by(|a, b| {
        (a.0, a.1, a.2, a.3)
            .cmp(&(b.0, b.1, b.2, b.3))
            .then_with(|| a.4.label.cmp(&b.4.label))
    });
    let mut seen: HashSet<(String, ItemKind, String)> = HashSet::new();
    let items: Vec<Item> = ranked
        .into_iter()
        .map(|r| r.4)
        .filter(|i| seen.insert((i.label.clone(), i.kind, i.insert.clone())))
        .take(60)
        .collect();
    Completion {
        start,
        end: at,
        items,
    }
}

/// The suggestions for a place (a UTF-16 offset) as JSON: `{"from", "to",
/// "items": [{"label", "kind", "insert", "select": [from, to], "detail",
/// "doc", "head"}]}`. The items replace `from..to`; `select` is counted
/// in `insert`.
pub fn complete(src: &str, at: usize, page: Lang) -> String {
    let places = Places::new(src);
    let c = suggest(src, byte_offset(src, at), page);
    let items: Vec<String> = c
        .items
        .iter()
        .map(|i| {
            format!(
                "{{\"label\":{},\"kind\":\"{}\",\"insert\":{},\"select\":[{},{}],\"detail\":{},\"doc\":{},\"head\":{}}}",
                quote(&i.label),
                i.kind.code(),
                quote(&i.insert),
                utf16_len(&i.insert[..i.select.0]),
                utf16_len(&i.insert[..i.select.1]),
                quote(&i.detail),
                quote(&i.doc),
                quote(&i.head)
            )
        })
        .collect();
    format!(
        "{{\"from\":{},\"to\":{},\"items\":[{}]}}",
        places.of(c.start),
        places.of(c.end),
        items.join(",")
    )
}

// ---------- help ----------

/// What the word at `at` (a byte offset) is: its place and a description.
pub fn describe_at(src: &str, at: usize, page: Lang) -> Option<(usize, usize, String)> {
    playground::begin(src, page);
    if let Some(l) = check::main_language(src) {
        diag::set_code_lang(l);
    }
    let d = Draft::new(src);
    let toks = d.tokens_at(at);
    let word_token = |t: &&Token| matches!(t.tok, Tok::Ident(_) | Tok::Kw(_));
    let t = toks
        .iter()
        .filter(word_token)
        .find(|t| t.span.start as usize <= at && at < t.span.end as usize)
        .or_else(|| {
            toks.iter()
                .filter(word_token)
                .find(|t| t.span.end as usize == at)
        })?;
    let (start, end) = (t.span.start as usize, t.span.end as usize);
    let word = &src[start..end];
    let text = match &t.tok {
        Tok::Kw(k) => {
            let names: Vec<String> = LANGS
                .iter()
                .filter_map(|l| {
                    let s = keywords::spellings(*k, l);
                    (!s.is_empty())
                        .then(|| format!("{} ({})", s.join(" / "), keywords::lang_name(l)))
                })
                .collect();
            t!("'{}' is a keyword: {}", word, names.join(", "))
        }
        Tok::Ident(w) => {
            // As the editor colors it: a unit after a number, a built-in …
            let painter = Painter::new(&d);
            let mut paints = Vec::new();
            painter.tokens(&toks, &mut paints);
            let color = paints
                .iter()
                .find(|p| p.start <= at && at <= p.end && p.start >= start && p.end <= end)
                .map(|p| p.color);
            let lang = check::main_language(src).unwrap_or(page.code());
            describe_word(&d, w, color, lang)?
        }
        _ => return None,
    };
    Some((start, end, text))
}

fn describe_word(d: &Draft, w: &str, color: Option<Color>, lang: &str) -> Option<String> {
    if color == Some(Color::Unit) {
        return Some(match units::resolve(w) {
            Resolved::Unit(_, def, p) => {
                if units::is_known(w) || def.kind != units::Kind::Custom {
                    let dim = def.dim.pow(p);
                    format!("{}: {}", w, t!("a unit of {}", dim.describe()))
                } else {
                    format!(
                        "{}: {}",
                        w,
                        t!("a unit of this program's own: it adds only to itself")
                    )
                }
            }
            Resolved::Factor(f) if f == crate::num::Ratio::one() => {
                format!(
                    "{}: {}",
                    w,
                    t!("a word for counting: it does not change the number")
                )
            }
            Resolved::Factor(f) => format!("{}: × {}", w, crate::num::Num::E(f)),
        });
    }
    if d.is_own(w) {
        let kw = if d.classes.contains(w) {
            Kw::Class
        } else {
            Kw::Fn
        };
        if let Some((params, doc, line)) = function_info(d, w) {
            let mut s = if kw == Kw::Class {
                format!("{} {}", keywords::kw(kw), w)
            } else {
                format!("{} {}({})", keywords::kw(kw), w, params.join(", "))
            };
            if !doc.is_empty() {
                s.push_str("\n  ");
                s.push_str(&doc.replace('\n', "\n  "));
            }
            s.push('\n');
            s.push_str(&t!("'{}' is defined on line {}", w, line));
            return Some(s);
        }
        // Where the name first gets a value.
        let first = d
            .tokens
            .iter()
            .position(|t| matches!(&t.tok, Tok::Ident(n) if n == w))?;
        let line = diag::line_of(d.src, d.tokens[first].span.start as usize).0;
        return Some(t!("'{}' is defined on line {}", w, line));
    }
    if crate::interp::is_constant_name(w) {
        return Some(format!("{} = π = 3.14159265358979…", w));
    }
    let e = reference::find(w)?;
    let text = reference::describe(e, diag::is_ja());
    // The signature, with the name the program uses.
    let name = keywords::builtin_in(e.name, lang);
    let text = match text.strip_prefix(e.name) {
        Some(rest) if !name.is_empty() => format!("{}{}", name, rest),
        _ => text,
    };
    Some(text.trim_end().to_string())
}

/// What the word at a place (a UTF-16 offset) is, as JSON: `{"from",
/// "to", "text"}`, or `null` when there is nothing to say.
pub fn help(src: &str, at: usize, page: Lang) -> String {
    let places = Places::new(src);
    match describe_at(src, byte_offset(src, at), page) {
        Some((start, end, text)) => format!(
            "{{\"from\":{},\"to\":{},\"text\":{}}}",
            places.of(start),
            places.of(end),
            quote(&text)
        ),
        None => "null".to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The colored words of a program: (text, color).
    fn colored(src: &str) -> Vec<(&str, Color)> {
        paint(src)
            .into_iter()
            .map(|p| (&src[p.start..p.end], p.color))
            .collect()
    }

    fn has(src: &str, word: &str, color: Color) -> bool {
        colored(src).contains(&(word, color))
    }

    #[test]
    fn colors_keywords_functions_numbers_units_and_comments() {
        let src = "# 電気代\nもし 使用量 > 300 kWh なら {\n  表示(「高い」)\n}\n";
        let c = colored(src);
        assert_eq!(c[0], ("# 電気代", Color::Comment));
        assert!(c.contains(&("もし", Color::Keyword)));
        assert!(c.contains(&("なら", Color::Keyword)));
        assert!(c.contains(&("300", Color::Number)));
        assert!(c.contains(&("kWh", Color::Unit)));
        assert!(c.contains(&("表示", Color::Builtin)));
        assert!(c.contains(&("「高い」", Color::Text)));
        // A variable keeps the plain color.
        assert!(!c.iter().any(|(w, _)| *w == "使用量"));
        assert!(has("x = 5 km -> min/km", "min", Color::Unit));
        assert!(has("x = 5 km -> min/km", "km", Color::Unit));
        assert!(has("print(3万円)", "万円", Color::Unit));
        assert!(has("print(true, pi)", "true", Color::Constant));
        assert!(has("print(true, pi)", "pi", Color::Constant));
        assert!(has("x = 20%", "%", Color::Unit));
    }

    #[test]
    fn colors_the_programs_own_functions_and_natural_wording() {
        let src = "関数 倍(x) {\n  x * 2 を 返す\n}\nクラス 口座 { 残高 = 0 }\n倍(3) を 表示する\n「やあ」を表示する\nshow(1)";
        let c = colored(src);
        assert!(c.contains(&("倍", Color::Function)));
        assert!(c.contains(&("口座", Color::Class)));
        assert!(c.contains(&("表示する", Color::Builtin)));
        assert!(c.contains(&("を", Color::Keyword)));
        assert!(c.contains(&("show", Color::Builtin)));
    }

    #[test]
    fn colors_a_program_that_is_still_being_written() {
        // An unfinished text ends with its line; the next line is read.
        let src = "print(\"hello\nif x > 1 { }";
        let c = colored(src);
        assert!(c.contains(&("\"hello", Color::Text)));
        assert!(c.contains(&("if", Color::Keyword)));
        // A character Lang does not read is marked, and reading goes on.
        let c = colored("x = 7 // 2\ny = 3 & 4 # and");
        assert!(c.contains(&("//", Color::Wrong)));
        assert!(c.contains(&("2", Color::Number)));
        assert!(c.contains(&("&", Color::Wrong)));
        assert!(c.contains(&("4", Color::Number)));
        assert!(c.contains(&("# and", Color::Comment)));
        // A { that is never closed in a text.
        let c = colored("print(\"total {x\")\nprint(1)");
        assert!(c.iter().any(|(_, k)| *k == Color::Text));
        assert!(c.contains(&("1", Color::Number)));
    }

    #[test]
    fn colors_the_code_inside_texts() {
        let src = "print(\"合計 {a + 長さ(xs)} 円\")";
        let c = colored(src);
        assert!(c.contains(&("\"合計 ", Color::Text)));
        assert!(c.contains(&("{", Color::Brace)));
        assert!(c.contains(&("長さ", Color::Builtin)));
        assert!(c.contains(&("}", Color::Brace)));
        assert!(c.contains(&(" 円\"", Color::Text)));
    }

    #[test]
    fn places_count_utf16_units() {
        // 😀 takes two UTF-16 units, 表 one.
        let src = "表示(\"😀\", 1)";
        let json = colors(src);
        assert_eq!(json, "[[0,2,\"b\"],[3,7,\"s\"],[9,10,\"n\"]]");
        assert_eq!(byte_offset(src, 4), 8);
        assert_eq!(byte_offset(src, 6), 12);
        assert_eq!(byte_offset(src, 100), src.len());
    }

    #[test]
    fn problems_come_with_their_fixes() {
        let src = "prnt(1)\nprnt(2)";
        let ps = find_problems(src, Lang::En);
        assert_eq!(ps.len(), 1);
        assert_eq!(&src[ps[0].start..ps[0].end], "prnt");
        // Both places are mended together.
        assert_eq!(
            ps[0].fixes,
            vec![
                Change {
                    start: 0,
                    end: 4,
                    text: "print".into()
                },
                Change {
                    start: 8,
                    end: 12,
                    text: "print".into()
                },
            ]
        );
        // A permission the program uses gets its needs line.
        let src = "print(read_text(\"data/a.txt\"))";
        let ps = find_problems(src, Lang::En);
        assert_eq!(ps[0].fixes[0].start, 0);
        assert!(ps[0].fixes[0].text.starts_with("needs files.read"));
        // A mistake in the writing has no fix, but a place.
        let src = "x = (1 + 2";
        let ps = find_problems(src, Lang::Ja);
        assert_eq!(ps.len(), 1);
        assert!(ps[0].start < ps[0].end);
        let json = problems(src, Lang::Ja);
        assert!(json.starts_with("[{\"from\":"), "{}", json);
        assert!(json.contains("\"level\":\"error\""));
        assert_eq!(problems("print(1)", Lang::En), "[]");
    }

    #[test]
    fn mend_mends_what_fix_can() {
        let json = mend("prnt(1)", Lang::En);
        assert_eq!(json, "{\"text\":\"print(1)\",\"changes\":1}");
    }

    fn labels(src: &str, page: Lang) -> Vec<String> {
        suggest(src, src.len(), page)
            .items
            .into_iter()
            .map(|i| i.label)
            .collect()
    }

    #[test]
    fn suggests_words_in_the_programs_language() {
        assert_eq!(labels("pri", Lang::En)[0], "print");
        // A Japanese program gets Japanese words, also by English name.
        let l = labels("表示(1)\npri", Lang::En);
        assert_eq!(l[0], "表示");
        assert!(l.contains(&"print".to_string()));
        let l = labels("表示(1)\n表", Lang::En);
        assert_eq!(l[0], "表示");
        // An English word typed in full stays first.
        let l = labels("表示(1)\nif", Lang::En);
        assert_eq!(l[0], "if");
        assert!(l.contains(&"もし".to_string()));
        // The program's own names come first.
        let l = labels("total = 1\ntot", Lang::En);
        assert_eq!(l[0], "total");
        // Letters in order: rdt → read_text
        assert!(labels("rdt", Lang::En).contains(&"read_text".to_string()));
    }

    #[test]
    fn suggests_calls_and_outlines() {
        let c = suggest("pri", 3, Lang::En);
        let print = c.items.iter().find(|i| i.label == "print").unwrap();
        assert_eq!(print.insert, "print()");
        assert_eq!(print.select, (6, 6));
        // No parentheses when they are there already, or in a sentence.
        let c = suggest("pri(1)", 3, Lang::En);
        assert_eq!(c.items[0].insert, "print");
        let c = suggest("「やあ」を 表", "「やあ」を 表".len(), Lang::Ja);
        assert_eq!(c.items[0].insert, "表示");
        // Outlines, in the program's language.
        let c = suggest("表示(1)\nそれ", "表示(1)\nそれ".len(), Lang::Ja);
        let o = c
            .items
            .iter()
            .find(|i| i.kind == ItemKind::Outline)
            .unwrap();
        assert_eq!(o.insert, "それぞれ 要素 を リスト から {\n  \n}");
        assert_eq!(&o.insert[o.select.0..o.select.1], "要素");
        let c = suggest("fo", 2, Lang::En);
        let o = c
            .items
            .iter()
            .find(|i| i.kind == ItemKind::Outline)
            .unwrap();
        assert_eq!(o.insert, "for item in items {\n  \n}");
        assert_eq!(o.detail, "for item in items { … }");
    }

    #[test]
    fn spanish_keywords_bring_their_lang_line() {
        let c = suggest("si", 2, Lang::Es);
        let si = c
            .items
            .iter()
            .find(|i| i.label == "si" && i.kind == ItemKind::Keyword)
            .unwrap();
        assert_eq!(si.head, "# lang: es\n");
        let c = suggest("# lang: es\nsi", 13, Lang::Es);
        let si = c.items.iter().find(|i| i.label == "si").unwrap();
        assert_eq!(si.head, "");
    }

    #[test]
    fn suggests_units_after_numbers_and_nothing_in_texts() {
        assert!(labels("x = 3 k", Lang::En).contains(&"kg".to_string()));
        assert!(labels("x = 3k", Lang::En).contains(&"kg".to_string()));
        assert!(labels("x = 5 km -> mi", Lang::En).contains(&"min".to_string()));
        assert!(labels("print(\"pri", Lang::En).is_empty());
        assert!(labels("# pri", Lang::En).is_empty());
        // In the code of a text, words are suggested.
        let src = "print(\"{pri}\")";
        assert!(suggest(src, 11, Lang::En)
            .items
            .iter()
            .any(|i| i.label == "print"));
    }

    #[test]
    fn json_counts_utf16_units() {
        let src = "😀 = 1\npri";
        let json = complete(src, utf16_len(src), Lang::En);
        assert!(json.starts_with("{\"from\":7,\"to\":10,"), "{}", json);
        assert!(json.contains("\"insert\":\"print()\",\"select\":[6,6]"));
    }

    #[test]
    fn describes_the_word_under_the_cursor() {
        let src = "# 2倍にします\n関数 倍(x) {\n  x * 2 を 返す\n}\n表示(倍(3 kg))";
        let at = |w: &str| src.rfind(w).unwrap() + 1;
        let (_, _, text) = describe_at(src, at("倍(3"), Lang::Ja).unwrap();
        assert_eq!(
            text,
            "関数 倍(x)\n  2倍にします\n'倍' は 2 行目で定義されています"
        );
        let (_, _, text) = describe_at(src, at("表示"), Lang::Ja).unwrap();
        assert!(
            text.starts_with("表示(a, b, …)\n  値を空白で区切って表示し"),
            "{}",
            text
        );
        let (_, _, text) = describe_at("print(1)", 1, Lang::En).unwrap();
        assert!(
            text.starts_with("print(a, b, …)\n  shows values"),
            "{}",
            text
        );
        let (_, _, text) = describe_at(src, at("kg"), Lang::Ja).unwrap();
        assert_eq!(text, "kg: 重さの単位");
        let (_, _, text) = describe_at(src, at("返す"), Lang::En).unwrap();
        assert!(
            text.starts_with("「返す」はキーワードです: return (English), 返す / 戻す (日本語)"),
            "{}",
            text
        );
        assert!(describe_at(src, 0, Lang::En).is_none());
        assert_eq!(help(src, 0, Lang::En), "null");
    }

    #[test]
    fn outlines_are_programs_in_every_language() {
        for lang in LANGS {
            let found = outlines(lang);
            assert_eq!(found.len(), OUTLINES.len(), "{}", lang);
            for o in found {
                let text = if matches!(*lang, "es" | "fr" | "pt") {
                    format!("# lang: {}\n{}", lang, o.text)
                } else {
                    o.text.clone()
                };
                let file = diag::add_source("<outline>", &text);
                if let Err(e) = parser::parse_program(&text, file) {
                    panic!("{}: {}\n{}", lang, diag::render(&e), text);
                }
                assert!(o.select.0 <= o.select.1 && o.select.1 <= o.text.len());
                assert!(outline_word(o.kw, lang).is_some(), "{} {:?}", lang, o.kw);
            }
        }
    }

    #[test]
    fn placeholders_are_plain_names() {
        for row in PLACEHOLDERS {
            for (word, lang) in row.iter().zip(LANGS) {
                assert!(keywords::lookup(word, lang).is_none(), "{} {}", word, lang);
                let builtin = keywords::builtin_canonical(word)
                    .is_some_and(|c| keywords::builtin_in(c, lang) == *word);
                assert!(!builtin, "{} is a built-in in {}", word, lang);
                assert!(!units::is_known(word), "{} is a unit", word);
            }
        }
    }
}
