//! `lang translate`: the same program, in another human language.
//!
//! Keywords, built-in function names and permission names are rewritten.
//! Everything you chose yourself — variable and function names, strings,
//! comments, units, layout — stays as it is, and the result means the same:
//! whatever could be a name of yours is left alone (every name of a built-in
//! function works in every program), and a name that is a keyword in the new
//! language is put in backticks (`` `si` ``). Japanese word order is handled
//! in both directions:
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
//! language, for `lang fix --standard`.

use crate::ast::{ExprKind, Part, Possessive, Program, Sentence, Stmt, StmtKind};
use crate::caps::{cap_kind, cap_name};
use crate::check::{defined_names, import_name, is_special_method, member_names, walk, Node};
use crate::diag::{self, KResult};
use crate::keywords::{self, builtin_canonical, builtin_in, lookup, spelling, KeywordSet, Kw};
use crate::lexer::{is_ident_continue, lex, StrPiece, Tok, Token};
use crate::natural::{self, Target};
use crate::num::Ratio;
use crate::parser::{parse_program, scan_names, split_wo};
use crate::units::{resolve, Resolved};
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};

/// The constant π in each language (same order as `keywords::LANGS`).
const PI: [&str; 7] = ["pi", "円周率", "圆周率", "원주율", "pi", "pi", "pi"];

struct Edit {
    start: usize,
    end: usize,
    text: String,
}

/// The names of a program that a translation must not touch, and must not
/// give to anything else.
#[derive(Default)]
struct Names {
    /// Variables, functions, parameters, classes, imported files, and the
    /// fields and methods of classes.
    defined: HashSet<String>,
    /// What `x.name()` may find in a map or an object: `defined`, keys of
    /// maps, fields, and all texts that could be keys (`m["name"] = f`).
    members: HashSet<String>,
    /// The words after a point.
    fields: HashSet<String>,
    /// The methods that Lang itself calls (`init`, `str`), as the classes of
    /// the program name them.
    special: HashSet<String>,
    /// What imported files are called in the program.
    modules: HashSet<String>,
    /// A file that the program imports cannot be read, so that nobody knows
    /// the methods of the things it makes.
    unknown: bool,
}

impl Names {
    fn of(prog: &Program, folder: &Path) -> Names {
        let mut names = Names::default();
        names.add(&prog.stmts);
        names.defined.extend(defined_names(&prog.stmts));
        names.defined.extend(member_names(&prog.stmts));
        for s in &prog.stmts {
            if let StmtKind::Import { path, alias } = &s.kind {
                names.modules.insert(import_name(path, alias));
            }
        }
        names.special = names.special_methods(&prog.stmts);
        names.add_imports(&prog.stmts, folder, &mut Vec::new());
        names.members.extend(names.defined.iter().cloned());
        names
    }

    fn special_methods(&mut self, stmts: &[Stmt]) -> HashSet<String> {
        let mut found = HashSet::new();
        for s in stmts {
            if let StmtKind::Class(def) = &s.kind {
                let names = def.methods.iter().filter_map(|m| m.name.as_ref());
                found.extend(
                    names
                        .filter(|n| is_special_method(n))
                        .map(|n| n.to_string()),
                );
            }
        }
        self.members.extend(found.iter().cloned());
        found
    }

    /// Everything in a program that may be the name of a part of something.
    fn add(&mut self, stmts: &[Stmt]) {
        walk(stmts, false, &mut |n| {
            let Node::Expr(e) = n else { return };
            match &e.kind {
                ExprKind::Str(text) => {
                    self.members.insert(text.to_string());
                }
                ExprKind::Interp(parts) => {
                    for part in parts {
                        if let Part::Lit(text) = part {
                            self.members.insert(text.to_string());
                        }
                    }
                }
                ExprKind::Map(pairs) => {
                    self.members
                        .extend(pairs.iter().map(|(k, _)| k.to_string()));
                }
                ExprKind::Field(_, name) => {
                    self.members.insert(name.to_string());
                    self.fields.insert(name.to_string());
                }
                ExprKind::Method(_, name, _) => {
                    self.fields.insert(name.to_string());
                }
                _ => {}
            }
        });
    }

    /// The same for the files it imports, and for those that they import.
    fn add_imports(&mut self, stmts: &[Stmt], folder: &Path, seen: &mut Vec<PathBuf>) {
        for s in stmts {
            let StmtKind::Import { path, .. } = &s.kind else {
                continue;
            };
            let mut file = folder.join(&**path);
            if file.extension().is_none() {
                file.set_extension("lang");
            }
            if seen.contains(&file) {
                continue;
            }
            seen.push(file.clone());
            let text = std::fs::read(&file).ok();
            let text = text.and_then(|bytes| crate::encoding::decode(&bytes));
            let code_lang = diag::code_lang();
            let prog = text.and_then(|(text, _)| {
                let id = diag::add_source(&file.display().to_string(), &text);
                parse_program(&text, id).ok()
            });
            diag::set_code_lang(code_lang);
            match prog {
                Some(prog) => {
                    self.add(&prog.stmts);
                    self.members.extend(defined_names(&prog.stmts));
                    self.members.extend(member_names(&prog.stmts));
                    self.special_methods(&prog.stmts);
                    let folder = file.parent().unwrap_or(folder).to_path_buf();
                    self.add_imports(&prog.stmts, &folder, seen);
                }
                None => self.unknown = true,
            }
        }
    }
}

struct Tr<'a> {
    src: &'a str,
    to: &'static str,
    /// The names the words of the program show (`scan_names`).
    own: &'a HashSet<String>,
    names: &'a Names,
    /// The keywords of the result: a name that is one of them is quoted.
    keywords: KeywordSet,
    overrides: HashMap<u32, Kw>,
    bodies: HashMap<u32, usize>,
    returns: HashMap<u32, usize>,
    /// The words that are read as units, by start offset.
    units: HashSet<u32>,
    /// Tokens (by start offset) already handled or never to be touched.
    skip: HashSet<u32>,
    /// Names called without parentheses (`print "hi"`), by start offset.
    commands: HashSet<u32>,
    edits: Vec<Edit>,
}

fn lang_index(lang: &str) -> usize {
    keywords::LANGS.iter().position(|l| *l == lang).unwrap_or(0)
}

/// 回, 人, 点: a word that only says what is counted.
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

    /// `3回` → `3`: other languages do not need to say what is counted. What
    /// comes after it must not turn into a unit of the number.
    fn drop_counter(&mut self, seq: &[Token], i: usize, name: &str) -> bool {
        let t = &seq[i];
        let next = seq.get(i + 1).map(|t| &t.tok);
        let alone = !matches!(
            next,
            Some(
                Tok::Ident(_) | Tok::Num(_) | Tok::CurNum(..) | Tok::Slash | Tok::Star | Tok::Caret
            )
        );
        if !matches!(self.to, "en" | "es" | "fr" | "pt")
            || t.spaced
            || i == 0
            || !matches!(seq[i - 1].tok, Tok::Num(_))
            || !alone
            || !is_counter(name)
        {
            return false;
        }
        self.set(t.span.start as usize, t.span.end as usize, "");
        true
    }

    fn process(&mut self, seq: &[Token]) {
        for i in 0..seq.len() {
            let t = &seq[i];
            if self.skip.contains(&t.span.start) {
                continue;
            }
            match &t.tok {
                // node.then, {then: 1}: a keyword as the name of a part
                Tok::Kw(_) if is_part_name(seq, i) => {}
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
            if k == Kw::In {
                // x in xs: から only belongs to それぞれ x を xs から { … }
                return self.set(s, e, "in");
            }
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
        let unit = self.units.contains(&t.span.start);
        if unit && self.drop_counter(seq, i, name) {
            return;
        }
        let part = is_part_name(seq, i);
        let next = seq.get(i + 1).map(|t| &t.tok);
        let called = matches!(next, Some(Tok::LParen));
        let defined = i > 0 && seq[i - 1].tok == Tok::Kw(Kw::Fn);
        let new = if unit || matches!(next, Some(Tok::Colon)) {
            None
        } else if defined && self.names.special.contains(name) {
            self.special_name(name)
        } else if !part {
            self.name_for(name, called || self.commands.contains(&t.span.start))
        } else if called {
            let of = |k: usize| i.checked_sub(k).map(|j| &seq[j].tok);
            let module = matches!(of(2), Some(Tok::Ident(m)) if self.names.modules.contains(m))
                && !matches!(of(3), Some(Tok::Dot));
            self.method_for(name).filter(|_| !module)
        } else {
            None
        };
        self.write_name(t, new.as_deref().unwrap_or(name), part);
    }

    /// Write a name at the place of a token, in backticks where it would be
    /// read as a keyword or taken apart.
    fn write_name(&mut self, t: &Token, name: &str, part: bool) {
        let quoted = self.text(t).starts_with(['`', '\u{FF40}']);
        let text = if part && !self.is_split(name) {
            name.to_string()
        } else if quoted && self.is_wording(name) {
            format!("`{}`", name)
        } else {
            self.name_text(name)
        };
        let same = matches!(&t.tok, Tok::Ident(old) if old == name);
        if !same || quoted != text.starts_with('`') {
            self.set(t.span.start as usize, t.span.end as usize, &text);
        }
    }

    fn name_text(&self, name: &str) -> String {
        if self.keywords.get(name).is_some() || self.is_split(name) {
            format!("`{}`", name)
        } else {
            name.to_string()
        }
    }

    /// Would を take this word apart (see `split_wo`)?
    fn is_split(&self, name: &str) -> bool {
        name.contains('を') && self.keywords.langs.contains(&"ja") && !self.own.contains(name)
    }

    /// Could this word be read as natural wording without its backticks: a
    /// particle, a helper, or several words in one?
    fn is_wording(&self, name: &str) -> bool {
        let own = |n: &str| self.own.contains(n);
        natural::particle(name).is_some()
            || natural::HELPERS.contains(&name)
            || (!own(name)
                && (name.contains('の')
                    || natural::leading_particle(name).is_some()
                    || natural::split_glued(name, &own).is_some()))
    }

    /// The name in the target language of a function or constant of Lang, if
    /// that is what the word means and the program has no other use for it.
    fn name_for(&self, name: &str, called: bool) -> Option<String> {
        let free = |new: &str| !self.names.defined.contains(new);
        if !free(name) {
            return None;
        }
        let new = if let Some(c) = builtin_canonical(name) {
            builtin_in(c, self.to)
        } else if called {
            // show(x), 表示して(x): written the usual way.
            return self
                .function_name(name)
                .filter(|new| free(new) || !free(name));
        } else if PI.contains(&name) {
            PI[lang_index(self.to)]
        } else {
            return None;
        };
        free(new).then(|| new.to_string())
    }

    /// `fn init` and `fn str` in a class: Lang finds them under their names
    /// in any language, but `x.str()` only under the one they have.
    fn special_name(&self, name: &str) -> Option<String> {
        let names = if keywords::is_init_name(name) {
            keywords::INIT_NAMES.to_vec()
        } else {
            let langs = keywords::LANGS.iter();
            langs.map(|lang| builtin_in("str", lang)).collect()
        };
        let asked = names.iter().any(|n| self.names.fields.contains(*n));
        (!asked).then(|| names[lang_index(self.to)].to_string())
    }

    /// The same for `x.name()`, which first looks for a part of x.
    fn method_for(&self, name: &str) -> Option<String> {
        if self.names.unknown || self.names.members.contains(name) {
            return None;
        }
        self.function_name(name)
            .filter(|new| self.names.defined.contains(new) || !self.names.members.contains(new))
    }

    /// How a function's name is written in the target language: a
    /// built-in in its name there, other words and verb forms of a
    /// function (`show`, `表示して`, `挨拶する`) as the usual name.
    fn function_name(&self, word: &str) -> Option<String> {
        if self.names.defined.contains(word) {
            return Some(word.to_string());
        }
        if let Some(c) = builtin_canonical(word) {
            return Some(self.builtin_name(c).to_string());
        }
        let reading = natural::resolve(word, &|n| self.names.defined.contains(n))?;
        Some(match reading.target {
            Target::Builtin(c) => self.builtin_name(c).to_string(),
            Target::Own(n) => n,
        })
    }

    /// What a built-in function is called in the target language, or in
    /// another one if the program uses that name for something of its own.
    fn builtin_name(&self, c: &'static str) -> &'static str {
        std::iter::once(&self.to)
            .chain(keywords::LANGS)
            .map(|lang| builtin_in(c, lang))
            .find(|name| !self.names.defined.contains(*name))
            .unwrap_or(c)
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

    /// The text from `start` to `end` with the edits made inside it. What
    /// is inserted at either end belongs to the things around it.
    fn edited(&self, start: usize, end: usize) -> String {
        let mut inside: Vec<&Edit> = self
            .edits
            .iter()
            .filter(|e| e.start >= start && e.end <= end)
            .filter(|e| e.start != e.end || (e.start > start && e.start < end))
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
        let text = format!("{}({})", self.name_text(&name), args.join(", "));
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
        let text = format!("{}.{}", left, member);
        self.edits
            .retain(|e| !(e.start >= p.start && e.end <= p.end && e.start != e.end));
        self.edits
            .retain(|e| !(e.start == e.end && e.start > p.start && e.start < p.end));
        self.set(p.start, p.end, &text);
    }
}

/// Is this word the name of a part: `x.name`, or `name: 1` in a map? There
/// the parser takes any word, and never asks what it means.
fn is_part_name(seq: &[Token], i: usize) -> bool {
    let after = i > 0 && seq[i - 1].tok == Tok::Dot;
    let key = matches!(seq.get(i + 1).map(|t| &t.tok), Some(Tok::Colon));
    after || (key && !in_parens(seq, i))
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
pub fn translate(src: &str, file: u32, to: &'static str) -> KResult<String> {
    rewrite(src, file, to, false)
}

/// The same program in its own language, written the usual way:
/// sentences as calls (`「やあ」を表示する` → `表示(「やあ」)`), calls
/// with parentheses (`print "hi"` → `print("hi")`) and every function by
/// its usual name (`見せる` → `表示`, `show` → `print`).
pub fn standardize(src: &str, file: u32) -> KResult<String> {
    // A program of only natural words (表示する, 見せて) has no keyword
    // or built-in name to tell its language: its letters do.
    let to = crate::check::main_language(src)
        .filter(|l| *l != "en")
        .or_else(|| {
            keywords::letter_langs(src)
                .into_iter()
                .find(|l| matches!(*l, "ja" | "ko"))
        })
        .unwrap_or("en");
    rewrite(src, file, to, true)
}

fn rewrite(src: &str, file: u32, to: &'static str, standard: bool) -> KResult<String> {
    let prog = parse_program(src, file)?;
    let kw = KeywordSet::for_source(src);
    let toks = lex(src, file, 0, &kw)?;
    let own = scan_names(&toks);
    let toks = split_wo(toks, &own, &kw);
    let mut all = Vec::new();
    runs(file, &kw, &own, toks, &mut all)?;
    let path = diag::source(file).map(|(path, _)| PathBuf::from(path));
    let folder = path.as_deref().and_then(Path::parent);
    let names = Names::of(&prog, folder.unwrap_or(Path::new("")));

    // The words of the result decide which keywords it has, so names that
    // need backticks may show only in the result.
    let mut langs = vec![to];
    loop {
        let tr = Tr {
            src,
            to,
            own: &own,
            names: &names,
            keywords: KeywordSet::new(&langs),
            overrides: prog.info.kw_override.iter().copied().collect(),
            bodies: prog.info.bodies.iter().copied().collect(),
            returns: prog.info.returns.iter().copied().collect(),
            units: prog.info.unit_words.iter().copied().collect(),
            skip: HashSet::new(),
            commands: HashSet::new(),
            edits: Vec::new(),
        };
        let out = fix_pragma(&tr.write(&prog, &all, standard), to);
        let found = keywords::detect_langs(&out);
        if found.iter().all(|l| langs.contains(l)) {
            return Ok(out);
        }
        langs.extend(found);
    }
}

impl Tr<'_> {
    /// The program with all changes made.
    fn write(mut self, prog: &Program, all: &[Vec<Token>], standard: bool) -> String {
        // Names called without parentheses, by where they start.
        let command_ends: HashSet<usize> = prog.info.commands.iter().map(|c| c.0).collect();
        for t in all.iter().flatten() {
            if command_ends.contains(&(t.span.end as usize)) && matches!(t.tok, Tok::Ident(_)) {
                self.commands.insert(t.span.start);
            }
        }
        // Sentences to write as calls: all of them when standardizing, else
        // those whose language is not the target's. Their particles, verbs
        // and helper words are left to `rewrite_sentence`.
        let sentences: Vec<Sentence> = prog
            .info
            .sentences
            .iter()
            .filter(|st| standard || self.sentence_lang(st) != self.to)
            .cloned()
            .collect();
        for st in &sentences {
            for t in all.iter().flatten() {
                let (a, b) = (t.span.start as usize, t.span.end as usize);
                let inside = a >= st.start && b <= st.end;
                let in_arg = st
                    .args
                    .iter()
                    .any(|x| a >= x.start as usize && b <= x.end as usize);
                if inside && !in_arg {
                    self.skip.insert(t.span.start);
                }
            }
        }

        // Japanese keyword-last forms become keyword-first forms.
        if self.to != "ja" {
            for p in &prog.info.postfix {
                let word = self.kw_text(p.kw);
                self.insert(p.insert_at, &format!("{} ", word));
                for r in &p.remove {
                    self.delete_trailing(r.start as usize, r.end as usize);
                    self.skip.insert(r.start);
                }
            }
        }
        for seq in all {
            self.process(seq);
        }
        // Inner parts first, so an outer one takes their new text. の is
        // Japanese: it stays when translating into Japanese.
        enum Phrase<'p> {
            Sentence(&'p Sentence),
            Possessive(&'p Possessive),
        }
        let mut parts: Vec<(usize, Phrase)> = sentences
            .iter()
            .map(|st| (st.end - st.start, Phrase::Sentence(st)))
            .collect();
        if standard || self.to != "ja" {
            let possessives = prog.info.possessives.iter();
            parts.extend(possessives.map(|p| (p.end - p.start, Phrase::Possessive(p))));
        }
        parts.sort_by_key(|(len, _)| *len);
        for (_, part) in &parts {
            match part {
                Phrase::Sentence(st) => self.rewrite_sentence(st),
                Phrase::Possessive(p) => self.rewrite_possessive(p),
            }
        }
        if standard {
            // print "hi" → print("hi")
            for &(callee_end, args_start, args_end) in &prog.info.commands {
                self.set(callee_end, args_start, "(");
                self.insert(args_end, ")");
            }
        }
        self.apply()
    }

    /// Apply the edits (stable: insertions at the same place keep their order).
    fn apply(mut self) -> String {
        let src = self.src;
        self.edits.sort_by_key(|e| (e.start, e.end));
        let mut out = String::with_capacity(src.len() + 64);
        let mut pos = 0;
        for e in &self.edits {
            if e.start < pos {
                continue; // overlapping edit: keep the first
            }
            out.push_str(&src[pos..e.start]);
            // 点>60なら → si 点>60 entonces: a new word stays a word.
            let new = e.start < e.end && e.text.starts_with(is_ident_continue);
            if new && out.ends_with(is_ident_continue) {
                out.push(' ');
            }
            out.push_str(&e.text);
            pos = e.end;
            if new
                && e.text.ends_with(is_ident_continue)
                && src[pos..].starts_with(is_ident_continue)
            {
                out.push(' ');
            }
        }
        out.push_str(&src[pos..]);
        out
    }
}

/// Make sure the target language's keywords are switched on: with a
/// `# lang:` line where the words alone do not show the language (Spanish,
/// French and Portuguese use the Latin alphabet).
fn fix_pragma(text: &str, to: &str) -> String {
    let mut lines: Vec<&str> = text.split_inclusive('\n').collect();
    let old = lines
        .iter()
        .take(30)
        .position(|l| keywords::pragma_langs(l).is_some())
        .map(|i| (i, lines.remove(i)));
    let end = if lines.iter().any(|l| l.ends_with("\r\n")) {
        "\r\n"
    } else {
        "\n"
    };
    let needed = to != "en" && !keywords::detect_langs(&lines.concat()).contains(&to);
    let new = format!("# lang: {}{}", to, end);
    if needed {
        // The first line may say what runs the program: #!/usr/bin/env lang
        let first = usize::from(lines.first().is_some_and(|l| l.starts_with("#!")));
        lines.insert(old.map_or(first, |(i, _)| i), &new);
    }
    lines.concat()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tr(src: &str, to: &'static str) -> String {
        let f = crate::diag::add_source("t", src);
        translate(src, f, to).unwrap_or_else(|e| panic!("{}", crate::diag::render(&e)))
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
            out.starts_with("# lang: es\nnecesita archivos.leer \"./data\"\nt = 5 min\n`si` = 1\n"),
            "{}",
            out
        );
        assert!(
            out.contains("imprimir(\"if {`si` + 1}\", t -> s)"),
            "{}",
            out
        );
    }
}
