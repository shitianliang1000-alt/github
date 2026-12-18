//! `kotoba translate`: the same program, in another human language.
//!
//! Keywords, built-in function names and permission names are rewritten.
//! Everything you chose yourself — variable and function names, strings,
//! comments, units, layout — stays as it is. Japanese word order is
//! handled in both directions:
//!
//! ```text
//! if score >= 60 { … }     ⇄  もし score >= 60 なら { … }   (or: score >= 60 なら { … })
//! return x * 2             ⇄  x * 2 を 返す
//! while n < 10 { … }       ⇄  n < 10 の間 { … }
//! repeat 3 { … }           ⇄  3回 繰り返す { … }
//! for x in xs { … }        ⇄  それぞれ x を xs から { … }
//! ```
//!
//! Natural wording is written the usual way in the target language:
//! `「こんにちは」を表示する` becomes `print(「こんにちは」)`, and
//! `show(x)` becomes `表示(x)`. `standardize` does the same within one
//! language, for `kotoba fix --standard`.

use crate::ast::{ExprKind, Possessive, Sentence};
use crate::caps::{cap_kind, cap_name};
use crate::check::{defined_names, member_names, walk, Node};
use crate::diag::KResult;
use crate::keywords::{
    self, builtin_canonical, builtin_in, lookup, spelling, words, KeywordSet, Kw,
};
use crate::lexer::{lex, StrPiece, Tok, Token};
use crate::natural::{self, Target};
use crate::num::Ratio;
use crate::parser::{parse_program, scan_names, split_wo};
use crate::units::{resolve, Resolved};
use std::collections::{HashMap, HashSet};

pub struct Translation {
    pub text: String,
    /// Your names that had to change because they are words in the target language.
    pub renamed: Vec<(String, String)>,
}

/// Keys of the map `now()` returns, in English and Japanese.
const DATE_KEYS: &[(&str, &str)] = &[
    ("year", "年"),
    ("month", "月"),
    ("day", "日"),
    ("hour", "時"),
    ("minute", "分"),
    ("second", "秒"),
    ("weekday", "曜日"),
    ("text", "文字列"),
];

/// The constant π in each language (same order as `keywords::LANGS`).
const PI: [&str; 7] = ["pi", "円周率", "圆周率", "원주율", "pi", "pi", "pi"];

struct Edit {
    start: usize,
    end: usize,
    text: String,
}

struct Tr<'a> {
    src: &'a str,
    file: u32,
    kw: KeywordSet,
    to: &'static str,
    defined: HashSet<String>,
    /// Fields and methods of the program's classes.
    members: HashSet<String>,
    renames: HashMap<String, String>,
    map_keys: HashSet<String>,
    overrides: HashMap<u32, Kw>,
    bodies: HashMap<u32, usize>,
    returns: HashMap<u32, usize>,
    /// Tokens (by start offset) already handled or never to be touched.
    skip: HashSet<u32>,
    /// Names called without parentheses (`print "hi"`), by start offset.
    commands: HashSet<u32>,
    edits: Vec<Edit>,
}

fn lang_index(lang: &str) -> usize {
    keywords::LANGS.iter().position(|l| *l == lang).unwrap_or(0)
}

fn is_counter(name: &str) -> bool {
    matches!(resolve(name), Resolved::Factor(f) if f == Ratio::one())
}

/// Split the program into token runs: the main text and the code inside
/// every `{…}` of every string.
fn runs(
    file: u32,
    kw: &KeywordSet,
    own: &HashSet<String>,
    toks: Vec<Token>,
    out: &mut Vec<Vec<Token>>,
) -> KResult<()> {
    let mut inner = Vec::new();
    for t in &toks {
        if let Tok::Str(pieces) = &t.tok {
            for p in pieces {
                if let StrPiece::Code(code, off) = p {
                    inner.push(split_wo(lex(code, file, *off, kw)?, own, kw));
                }
            }
        }
    }
    out.push(toks);
    for t in inner {
        runs(file, kw, own, t, out)?;
    }
    Ok(())
}

impl<'a> Tr<'a> {
    fn text(&self, t: &Token) -> &'a str {
        &self.src[t.span.start as usize..t.span.end as usize]
    }

    fn set(&mut self, start: usize, end: usize, text: &str) {
        self.edits.push(Edit {
            start,
            end,
            text: text.to_string(),
        });
    }

    fn insert(&mut self, at: usize, text: &str) {
        self.set(at, at, text);
    }

    /// Remove a word that starts a phrase, with the spaces after it.
    fn delete_leading(&mut self, start: usize, end: usize) {
        let b = self.src.as_bytes();
        let mut e = end;
        while e < b.len() && (b[e] == b' ' || b[e] == b'\t') {
            e += 1;
        }
        self.set(start, e, "");
    }

    /// Remove a word that ends a phrase, with the spaces before it.
    fn delete_trailing(&mut self, start: usize, end: usize) {
        let b = self.src.as_bytes();
        let mut s = start;
        while s > 0 && (b[s - 1] == b' ' || b[s - 1] == b'\t') {
            s -= 1;
        }
        if s == 0 || b[s - 1] == b'\n' {
            // Nothing before it on the line: take the spaces after instead.
            self.delete_leading(start, end);
        } else {
            self.set(s, end, "");
        }
    }

    /// Put a word just before a block's `{`.
    fn before_brace(&mut self, brace: usize, word: &str) {
        let spaced = brace > 0 && matches!(self.src.as_bytes()[brace - 1], b' ' | b'\t');
        let text = if spaced {
            format!("{} ", word)
        } else {
            format!(" {} ", word)
        };
        self.insert(brace, &text);
    }

    fn kw_text(&self, k: Kw) -> &'static str {
        spelling(k, self.to)
            .or_else(|| spelling(k, "en"))
            .unwrap_or("")
    }

    /// Mark the unit names that follow a number or a `->` so they are left alone.
    fn mark_units(&mut self, seq: &[Token]) {
        let tok = |j: usize| seq.get(j).map(|t| &t.tok);
        let mut i = 0;
        while i < seq.len() {
            let start_units = match &seq[i].tok {
                Tok::Num(_) | Tok::CurNum(..) => {
                    matches!(tok(i + 1), Some(Tok::Ident(_)))
                        && !matches!(
                            tok(i + 2),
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
                Tok::Arrow | Tok::Kw(Kw::To) => matches!(tok(i + 1), Some(Tok::Ident(_))),
                _ => false,
            };
            let after_arrow = matches!(seq[i].tok, Tok::Arrow | Tok::Kw(Kw::To));
            if !start_units {
                i += 1;
                continue;
            }
            let number = i;
            let mut j = i + 1;
            loop {
                // j is a unit name
                let t = &seq[j];
                if !after_arrow
                    && j == number + 1
                    && !t.spaced
                    && matches!(seq[number].tok, Tok::Num(_))
                {
                    if let Tok::Ident(name) = &t.tok {
                        if matches!(self.to, "en" | "es" | "fr" | "pt") && is_counter(name) {
                            // 3回 → 3 : counters only say what is being counted.
                            self.set(t.span.start as usize, t.span.end as usize, "");
                        }
                    }
                }
                self.skip.insert(t.span.start);
                j += 1;
                if matches!(tok(j), Some(Tok::Caret)) {
                    j += 1;
                    if matches!(tok(j), Some(Tok::Minus)) {
                        j += 1;
                    }
                    j += 1;
                }
                let more = match tok(j) {
                    Some(Tok::Slash | Tok::Star) => {
                        matches!(tok(j + 1), Some(Tok::Ident(_)))
                            && (after_arrow || (!seq[j].spaced && !seq[j + 1].spaced))
                            && !matches!(tok(j + 2), Some(Tok::LParen))
                    }
                    _ => false,
                };
                if !more {
                    break;
                }
                j += 1;
            }
            i = j;
        }
    }

    fn process(&mut self, seq: &[Token]) {
        self.mark_units(seq);
        for i in 0..seq.len() {
            let t = &seq[i];
            if self.skip.contains(&t.span.start) {
                continue;
            }
            match &t.tok {
                Tok::Kw(k) => {
                    let k = self.overrides.get(&t.span.start).copied().unwrap_or(*k);
                    if k == Kw::Needs {
                        self.needs(seq, i);
                    }
                    self.keyword(seq, i, k);
                }
                Tok::Ident(name) => self.ident(seq, i, name),
                _ => {}
            }
        }
    }

    /// `needs files.read "…"`: translate the permission name.
    fn needs(&mut self, seq: &[Token], i: usize) {
        let mut j = i + 1;
        let mut name = String::new();
        let first = match seq.get(j) {
            Some(t) if matches!(t.tok, Tok::Ident(_)) => t.span.start,
            _ => return,
        };
        let mut last = first;
        while let Some(Tok::Ident(part)) = seq.get(j).map(|t| &t.tok) {
            name.push_str(part);
            last = seq[j].span.end;
            self.skip.insert(seq[j].span.start);
            if matches!(seq.get(j + 1).map(|t| &t.tok), Some(Tok::Dot)) {
                name.push('.');
                j += 2;
            } else {
                break;
            }
        }
        if let Some(kind) = cap_kind(&name) {
            let new = cap_name(kind, self.to);
            if new != name {
                self.set(first as usize, last as usize, new);
            }
        }
    }

    fn keyword(&mut self, seq: &[Token], i: usize, k: Kw) {
        let t = &seq[i];
        let (s, e) = (t.span.start as usize, t.span.end as usize);
        let text = self.text(t);
        if lookup(text, self.to) == Some(k) {
            return; // already in the target language
        }
        if self.to == "ja" {
            let body = self.bodies.get(&t.span.start).copied();
            match (k, body) {
                (Kw::If, Some(b)) => {
                    self.set(s, e, "もし");
                    self.before_brace(b, "なら");
                    return;
                }
                (Kw::While, Some(b)) => {
                    self.delete_leading(s, e);
                    self.before_brace(b, "の間");
                    return;
                }
                (Kw::Repeat, Some(b)) => {
                    let inside: Vec<&Token> = seq[i + 1..]
                        .iter()
                        .take_while(|x| (x.span.start as usize) < b)
                        .collect();
                    self.delete_leading(s, e);
                    if inside.len() == 1 && matches!(inside[0].tok, Tok::Num(_)) {
                        self.insert(inside[0].span.end as usize, "回");
                    }
                    self.before_brace(b, "繰り返す");
                    return;
                }
                (Kw::For, Some(b)) => {
                    self.set(s, e, "それぞれ");
                    if let Some(j) = (i + 1..seq.len()).find(|&j| seq[j].tok == Tok::Kw(Kw::In)) {
                        let it = &seq[j];
                        self.set(it.span.start as usize, it.span.end as usize, "を");
                        self.skip.insert(it.span.start);
                    }
                    self.before_brace(b, "から");
                    return;
                }
                (Kw::Return, _) => {
                    if let Some(&end) = self.returns.get(&t.span.start) {
                        self.delete_leading(s, e);
                        self.insert(end, " を 返す");
                        return;
                    }
                }
                _ => {}
            }
        }
        if k.is_filler() {
            match spelling(k, self.to) {
                Some(w) => self.set(s, e, w),
                None => self.delete_trailing(s, e),
            }
            return;
        }
        let new = self.kw_text(k);
        self.set(s, e, new);
    }

    fn ident(&mut self, seq: &[Token], i: usize, name: &str) {
        let t = &seq[i];
        let (s, e) = (t.span.start as usize, t.span.end as usize);
        let prev_dot = i > 0 && matches!(seq[i - 1].tok, Tok::Dot);
        let next = seq.get(i + 1).map(|t| &t.tok);
        let call = matches!(next, Some(Tok::LParen));
        if prev_dot {
            if self.members.contains(name) {
                if let Some(r) = self.renames.get(name) {
                    let r = r.clone();
                    self.set(s, e, &r);
                }
                return;
            }
            if call && !self.defined.contains(name) {
                if let Some(new) = self.function_name(name) {
                    if new != name {
                        self.set(s, e, &new);
                    }
                }
            } else if !self.map_keys.contains(name) {
                let ja = self.to == "ja";
                if let Some((en_k, ja_k)) = DATE_KEYS.iter().find(|(a, b)| *a == name || *b == name)
                {
                    let new = if ja { ja_k } else { en_k };
                    if *new != name {
                        self.set(s, e, new);
                    }
                }
            }
            return;
        }
        if matches!(next, Some(Tok::Colon)) {
            // A key in a map literal ({ name: … }) stays; an argument given
            // by name (f(name: …)) follows its parameter or field.
            if in_parens(seq, i) {
                if let Some(r) = self.renames.get(name) {
                    let r = r.clone();
                    self.set(s, e, &r);
                }
            }
            return;
        }
        if self.defined.contains(name) {
            if let Some(r) = self.renames.get(name) {
                let r = r.clone();
                self.set(s, e, &r);
            }
            return;
        }
        if let Some(c) = builtin_canonical(name) {
            let new = builtin_in(c, self.to);
            if new != name {
                self.set(s, e, new);
            }
        } else if call || self.commands.contains(&t.span.start) {
            // show(x), 表示して(x): written the usual way.
            if let Some(new) = self.function_name(name) {
                if new != name {
                    self.set(s, e, &new);
                }
            }
        } else if PI.contains(&name) {
            let new = PI[lang_index(self.to)];
            if new != name {
                self.set(s, e, new);
            }
        } else if keywords::is_init_name(name) {
            let new = keywords::INIT_NAMES[lang_index(self.to)];
            if new != name {
                self.set(s, e, new);
            }
        }
    }

    /// How a function's name is written in the target language: a
    /// built-in in its name there, other words and verb forms of a
    /// function (`show`, `表示して`, `挨拶する`) as the usual name.
    fn function_name(&self, word: &str) -> Option<String> {
        if self.defined.contains(word) {
            return Some(
                self.renames
                    .get(word)
                    .cloned()
                    .unwrap_or_else(|| word.to_string()),
            );
        }
        if let Some(c) = builtin_canonical(word) {
            return Some(builtin_in(c, self.to).to_string());
        }
        let reading = natural::resolve(word, &|n| self.defined.contains(n))?;
        Some(match reading.target {
            Target::Builtin(c) => builtin_in(c, self.to).to_string(),
            Target::Own(n) => self.renames.get(&n).cloned().unwrap_or(n),
        })
    }

    /// The language a sentence's particles are in: Korean or Japanese.
    fn sentence_lang(&self, st: &Sentence) -> &'static str {
        let mut pos = st.start;
        let mut args: Vec<_> = st.args.iter().collect();
        args.sort_by_key(|a| a.start);
        let mut frame = String::new();
        for a in args {
            if (a.start as usize) > pos {
                frame.push_str(self.src.get(pos..a.start as usize).unwrap_or(""));
            }
            pos = pos.max(a.end as usize);
        }
        frame.push_str(self.src.get(pos..st.end).unwrap_or(""));
        if frame
            .chars()
            .any(|c| ('\u{AC00}'..='\u{D7AF}').contains(&c))
        {
            "ko"
        } else {
            "ja"
        }
    }

    /// The text from `start` to `end` with the edits made inside it.
    fn edited(&self, start: usize, end: usize) -> String {
        let mut inside: Vec<&Edit> = self
            .edits
            .iter()
            .filter(|e| e.start >= start && e.end <= end && !(e.start == e.end && e.start == end))
            .collect();
        inside.sort_by_key(|e| (e.start, e.end));
        let mut out = String::new();
        let mut pos = start;
        for e in inside {
            if e.start < pos {
                continue;
            }
            out.push_str(&self.src[pos..e.start]);
            out.push_str(&e.text);
            pos = e.end;
        }
        out.push_str(&self.src[pos..end]);
        out
    }

    /// Write a sentence the usual way: `5 を リスト に 追加する` →
    /// `push(リスト, 5)`.
    fn rewrite_sentence(&mut self, st: &Sentence) {
        let verb = &self.src[st.verb.start as usize..st.verb.end as usize];
        let name = self.function_name(verb).unwrap_or_else(|| verb.to_string());
        let args: Vec<String> = st
            .args
            .iter()
            .map(|a| self.edited(a.start as usize, a.end as usize))
            .collect();
        let text = format!("{}({})", name, args.join(", "));
        self.edits
            .retain(|e| !(e.start >= st.start && e.end <= st.end && e.start != e.end));
        self.edits
            .retain(|e| !(e.start == e.end && e.start > st.start && e.start < st.end));
        self.set(st.start, st.end, &text);
    }

    /// Write `人の名前` as `人.名前` and `リストの長さ` as `リスト.長さ`,
    /// as the parser reads them. A map's own key comes first there (a row
    /// of a table may have a column 長さ), so the function is not named
    /// outright: `長さ(リスト)` could mean something else.
    fn rewrite_possessive(&mut self, p: &Possessive) {
        let member = &self.src[p.member.start as usize..p.member.end as usize];
        let left = self.edited(p.left.start as usize, p.left.end as usize);
        let name = self
            .renames
            .get(member)
            .map(String::as_str)
            .unwrap_or(member);
        let text = format!("{}.{}", left, name);
        self.edits
            .retain(|e| !(e.start >= p.start && e.end <= p.end && e.start != e.end));
        self.edits
            .retain(|e| !(e.start == e.end && e.start > p.start && e.start < p.end));
        self.set(p.start, p.end, &text);
    }

    /// The builtin names the program uses, as they will be written in the target language.
    fn used_builtins(&self, all: &[Vec<Token>]) -> HashSet<&'static str> {
        let mut used = HashSet::new();
        for seq in all {
            for (i, t) in seq.iter().enumerate() {
                if let Tok::Ident(name) = &t.tok {
                    let prev_dot = i > 0 && matches!(seq[i - 1].tok, Tok::Dot);
                    let call = matches!(seq.get(i + 1).map(|t| &t.tok), Some(Tok::LParen));
                    if (prev_dot && !call) || self.defined.contains(name) {
                        continue;
                    }
                    if let Some(c) = builtin_canonical(name) {
                        used.insert(builtin_in(c, self.to));
                    }
                }
            }
        }
        used
    }
}

/// Is token `i` directly inside `( … )` (rather than `{ … }` or `[ … ]`)?
fn in_parens(seq: &[Token], i: usize) -> bool {
    let mut depth = 0i32;
    for t in seq[..i].iter().rev() {
        match t.tok {
            Tok::RParen | Tok::RBrace | Tok::RBracket => depth += 1,
            Tok::LParen | Tok::LBrace | Tok::LBracket if depth > 0 => depth -= 1,
            Tok::LParen => return true,
            Tok::LBrace | Tok::LBracket => return false,
            _ => {}
        }
    }
    false
}

/// Translate a program into `to` (one of `keywords::LANGS`).
pub fn translate(src: &str, file: u32, to: &'static str) -> KResult<Translation> {
    rewrite(src, file, to, false)
}

/// The same program in its own language, written the usual way:
/// sentences as calls (`「やあ」を表示する` → `表示(「やあ」)`), calls
/// with parentheses (`print "hi"` → `print("hi")`) and every function by
/// its usual name (`見せる` → `表示`, `show` → `print`).
pub fn standardize(src: &str, file: u32) -> KResult<Translation> {
    // A program of only natural words (表示する, 見せて) has no keyword
    // or built-in name to tell its language: its letters do.
    let to = crate::check::main_language(src)
        .filter(|l| *l != "en")
        .or_else(|| {
            keywords::detect_langs(src)
                .into_iter()
                .find(|l| matches!(*l, "ja" | "ko"))
        })
        .unwrap_or("en");
    rewrite(src, file, to, true)
}

fn rewrite(src: &str, file: u32, to: &'static str, standard: bool) -> KResult<Translation> {
    let prog = parse_program(src, file)?;
    let kw = KeywordSet::for_source(src);
    let toks = lex(src, file, 0, &kw)?;
    let own = scan_names(&toks);
    let toks = split_wo(toks, &own, &kw);
    let mut all = Vec::new();
    runs(file, &kw, &own, toks, &mut all)?;

    let members = member_names(&prog.stmts);
    let mut defined = defined_names(&prog.stmts);
    defined.extend(members.iter().cloned());
    let mut map_keys = HashSet::new();
    walk(&prog.stmts, false, &mut |n| {
        if let Node::Expr(e) = n {
            if let ExprKind::Map(pairs) = &e.kind {
                for (k, _) in pairs {
                    map_keys.insert(k.to_string());
                }
            }
        }
    });

    let mut tr = Tr {
        src,
        file,
        kw,
        to,
        defined,
        members,
        renames: HashMap::new(),
        map_keys,
        overrides: prog.info.kw_override.iter().copied().collect(),
        bodies: prog.info.bodies.iter().copied().collect(),
        returns: prog.info.returns.iter().copied().collect(),
        skip: HashSet::new(),
        commands: HashSet::new(),
        edits: Vec::new(),
    };
    let _ = (tr.file, &tr.kw);

    // Names called without parentheses, by where they start.
    let command_ends: HashSet<usize> = prog.info.commands.iter().map(|c| c.0).collect();
    for seq in &all {
        for t in seq {
            if command_ends.contains(&(t.span.end as usize)) && matches!(t.tok, Tok::Ident(_)) {
                tr.commands.insert(t.span.start);
            }
        }
    }
    // Sentences to write as calls: all of them when standardizing, else
    // those whose language is not the target's. Their particles, verbs
    // and helper words are left to `rewrite_sentence`.
    let sentences: Vec<Sentence> = prog
        .info
        .sentences
        .iter()
        .filter(|st| standard || tr.sentence_lang(st) != to)
        .cloned()
        .collect();
    for st in &sentences {
        for seq in &all {
            for t in seq {
                let (a, b) = (t.span.start as usize, t.span.end as usize);
                let inside = a >= st.start && b <= st.end;
                let in_arg = st
                    .args
                    .iter()
                    .any(|x| a >= x.start as usize && b <= x.end as usize);
                if inside && !in_arg {
                    tr.skip.insert(t.span.start);
                }
            }
        }
    }

    // Your names that would turn into keywords (or hide a built-in)
    // in the target language get a trailing "_".
    let mut taken: HashSet<String> = words(to).iter().map(|w| w.to_string()).collect();
    taken.extend(tr.used_builtins(&all).iter().map(|w| w.to_string()));
    let mut renamed = Vec::new();
    let mut names: Vec<&String> = tr.defined.iter().collect();
    names.sort();
    let mut renames = HashMap::new();
    for name in names {
        if taken.contains(name.as_str()) {
            let mut new = format!("{}_", name);
            while tr.defined.contains(&new) || taken.contains(&new) {
                new.push('_');
            }
            renames.insert(name.clone(), new.clone());
            renamed.push((name.clone(), new));
        }
    }
    tr.renames = renames;

    // Japanese keyword-last forms become keyword-first forms.
    if to != "ja" {
        for p in &prog.info.postfix {
            let word = tr.kw_text(p.kw);
            tr.insert(p.insert_at, &format!("{} ", word));
            for r in &p.remove {
                tr.delete_trailing(r.start as usize, r.end as usize);
                tr.skip.insert(r.start);
            }
        }
    }
    for seq in &all {
        tr.process(seq);
    }
    // Inner parts first, so an outer one takes their new text. の is
    // Japanese: it stays when translating into Japanese.
    enum Part<'p> {
        Sentence(&'p Sentence),
        Possessive(&'p Possessive),
    }
    let mut parts: Vec<(usize, Part)> = sentences
        .iter()
        .map(|st| (st.end - st.start, Part::Sentence(st)))
        .collect();
    if standard || to != "ja" {
        parts.extend(
            prog.info
                .possessives
                .iter()
                .map(|p| (p.end - p.start, Part::Possessive(p))),
        );
    }
    parts.sort_by_key(|(len, _)| *len);
    for (_, part) in &parts {
        match part {
            Part::Sentence(st) => tr.rewrite_sentence(st),
            Part::Possessive(p) => tr.rewrite_possessive(p),
        }
    }
    if standard {
        // print "hi" → print("hi")
        for &(callee_end, args_start, args_end) in &prog.info.commands {
            tr.set(callee_end, args_start, "(");
            tr.insert(args_end, ")");
        }
    }

    // Apply the edits (stable: insertions at the same place keep their order).
    let mut edits = std::mem::take(&mut tr.edits);
    edits.sort_by_key(|e| (e.start, e.end));
    let mut out = String::with_capacity(src.len() + 64);
    let mut pos = 0;
    for e in &edits {
        if e.start < pos {
            continue; // overlapping edit: keep the first
        }
        out.push_str(&src[pos..e.start]);
        out.push_str(&e.text);
        pos = e.end;
    }
    out.push_str(&src[pos..]);

    Ok(Translation {
        text: fix_pragma(&out, to),
        renamed,
    })
}

/// Make sure the target language's keywords are switched on.
fn fix_pragma(text: &str, to: &str) -> String {
    let mut lines: Vec<String> = text.lines().map(|l| l.to_string()).collect();
    let pragma_line = lines
        .iter()
        .take(30)
        .position(|l| keywords::pragma_langs(l).is_some());
    let without: String = lines
        .iter()
        .enumerate()
        .filter(|(i, _)| Some(*i) != pragma_line)
        .map(|(_, l)| l.as_str())
        .collect::<Vec<_>>()
        .join("\n");
    let detected = keywords::detect_langs(&without);
    // Keep a `# lang:` line only where the words alone do not show the
    // language (Spanish, French and Portuguese use the Latin alphabet).
    let needed = to != "en" && !detected.contains(&to);
    match (pragma_line, needed) {
        (Some(i), true) => lines[i] = format!("# lang: {}", to),
        (Some(i), false) => {
            lines.remove(i);
        }
        (None, true) => lines.insert(0, format!("# lang: {}", to)),
        (None, false) => {}
    }
    let mut s = lines.join("\n");
    if text.ends_with('\n') {
        s.push('\n');
    }
    s
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tr(src: &str, to: &'static str) -> String {
        let f = crate::diag::add_source("t", src);
        translate(src, f, to)
            .unwrap_or_else(|e| panic!("{}", crate::diag::render(&e)))
            .text
    }

    #[test]
    fn japanese_to_english() {
        let src = "関数 倍(x) {\n  x * 2 を 返す\n}\n点 = 80点\n点 >= 60 なら {\n  表示(「合格」)\n} でなければ {\n  表示(「残念」)\n}\n3回 繰り返す { 表示(倍(2)) }\nそれぞれ n を [1, 2] から { 表示(n) }\n";
        let out = tr(src, "en");
        assert_eq!(
            out,
            "fn 倍(x) {\n  return x * 2\n}\n点 = 80\nif 点 >= 60 {\n  print(「合格」)\n} else {\n  print(「残念」)\n}\nrepeat 3 { print(倍(2)) }\nfor n in [1, 2] { print(n) }\n"
        );
    }

    #[test]
    fn english_to_japanese() {
        let src = "fn double(x) {\n  return x * 2\n}\nif total > 100 {\n  print(\"big\")\n}\nwhile n < 3 { n += 1 }\nrepeat 2 { print(len(xs)) }\nfor x in xs { print(x.upper()) }\n";
        let out = tr(src, "ja");
        assert_eq!(
            out,
            "関数 double(x) {\n  x * 2 を 返す\n}\nもし total > 100 なら {\n  表示(\"big\")\n}\nn < 3 の間 { n += 1 }\n2回 繰り返す { 表示(長さ(xs)) }\nそれぞれ x を xs から { 表示(x.大文字()) }\n"
        );
    }

    #[test]
    fn units_strings_and_names_are_kept() {
        let src =
            "needs files.read \"./data\"\nt = 5 min\nsi = 1\nprint(\"if {si + 1}\", t -> s)\n";
        let out = tr(src, "es");
        assert!(
            out.starts_with("# lang: es\nnecesita archivos.leer \"./data\"\nt = 5 min\nsi_ = 1\n"),
            "{}",
            out
        );
        assert!(
            out.contains("imprimir(\"if {si_ + 1}\", t -> s)"),
            "{}",
            out
        );
    }
}
