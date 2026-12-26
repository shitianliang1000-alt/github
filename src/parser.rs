//! Tokens → syntax tree.
//!
//! Besides the usual keyword-first statements (`if cond { … }`), Japanese
//! word order is accepted where it reads naturally:
//!
//! ```text
//! 点数 >= 80 なら { … }            # if
//! 残り > 0 の間 { … }               # while
//! 3回 繰り返す { … }                # repeat
//! それぞれ 品 を 買い物 から { … }    # for … in
//! 合計 を 返す                       # return
//! ```

use crate::ast::*;
use crate::diag::{ErrorKind, KError, KResult, Span};
use crate::keywords::{self, KeywordSet, Kw};
use crate::lexer::{lex, StrPiece, Tok, Token};
use crate::natural::{self, Piece, Role};
use crate::num::{Num, Ratio};
use crate::units::{self, Kind, Resolved, Unit, UnitDef};
use std::collections::HashSet;
use std::rc::Rc;

pub struct Parser<'a> {
    toks: Vec<Token>,
    pos: usize,
    file: u32,
    kw: &'a KeywordSet,
    pub info: SourceInfo,
    fn_depth: usize,
    loop_depth: usize,
    block_depth: usize,
    /// Inside the body of a class method (where `self` may be used).
    method_depth: usize,
    /// Reading the patterns of a `match`, where `x =>` starts a result,
    /// not a function, and a range may leave an end open (`..<15 °C`).
    in_pattern: bool,
    /// The names the program defines, as far as its words show
    /// (`scan_names`): to take apart words written without spaces.
    own: Rc<HashSet<String>>,
}

/// Parse a whole source file.
pub fn parse_program(src: &str, file: u32) -> KResult<Program> {
    let lang = crate::check::main_language(src);
    if let Some(l) = lang {
        crate::diag::set_code_lang(l);
    }
    let kw = KeywordSet::for_source(src);
    let toks = lex(src, file, 0, &kw)?;
    let own = Rc::new(scan_names(&toks));
    let toks = split_wo(toks, &own, &kw);
    let mut p = Parser::new(toks, file, &kw);
    p.own = own;
    let stmts = p.program()?;
    Ok(Program {
        stmts,
        file,
        info: p.info,
        langs: kw.langs.clone(),
        lang,
    })
}

/// The particle を never belongs to a word the program does not define:
/// `合計を返す` and `「こんにちは」を表示する` read as `合計 を 返す` and
/// `… を 表示する`.
pub fn split_wo(toks: Vec<Token>, own: &HashSet<String>, kw: &KeywordSet) -> Vec<Token> {
    if !kw.langs.contains(&"ja") {
        return toks;
    }
    let mut out = Vec::with_capacity(toks.len());
    for t in toks {
        let Tok::Ident(w) = &t.tok else {
            out.push(t);
            continue;
        };
        if w == "を" || !w.contains('を') || own.contains(w) || is_quoted(t.span) {
            out.push(t);
            continue;
        }
        // Where each letter starts in the source: a full-width letter
        // takes more bytes there than in the word.
        let (start, end) = (t.span.start as usize, t.span.end as usize);
        let offs: Vec<usize> = match crate::diag::source(t.span.file) {
            Some((_, text)) => match text.get(start..end) {
                Some(raw) if raw.chars().count() == w.chars().count() => {
                    raw.char_indices().map(|(i, _)| start + i).collect()
                }
                _ => w.char_indices().map(|(i, _)| start + i).collect(),
            },
            None => w.char_indices().map(|(i, _)| start + i).collect(),
        };
        let at = |k: usize| offs.get(k).copied().unwrap_or(end);
        let mut spaced = t.spaced;
        let mut piece = String::new();
        let mut piece_start = 0;
        let mut push = |tok: Tok, a: usize, b: usize, out: &mut Vec<Token>| {
            out.push(Token {
                tok,
                span: Span::new(t.span.file, a, b),
                spaced,
            });
            spaced = false;
        };
        let word = |s: String| match kw.get(&s) {
            Some(k) => Tok::Kw(k),
            None => Tok::Ident(s),
        };
        for (k, ch) in w.chars().enumerate() {
            if ch == 'を' {
                if !piece.is_empty() {
                    push(
                        word(std::mem::take(&mut piece)),
                        at(piece_start),
                        at(k),
                        &mut out,
                    );
                }
                push(Tok::Kw(Kw::Wo), at(k), at(k + 1), &mut out);
                piece_start = k + 1;
            } else {
                piece.push(ch);
            }
        }
        if !piece.is_empty() {
            push(word(piece), at(piece_start), end, &mut out);
        }
    }
    out
}

/// Is this a name in backticks (`` `si` ``)? It is never taken apart, nor
/// read as natural wording.
fn is_quoted(span: Span) -> bool {
    crate::diag::snippet(span).is_some_and(|s| s.starts_with(['`', '\u{FF40}']))
}

fn syntax(span: Span, message: String) -> KError {
    KError::new(ErrorKind::Syntax, Some(span), message)
}

/// The names a program defines, read from its words: what is assigned
/// (`x = …`), declared (`定数 x`, `関数 f`, `クラス C`), looped over,
/// caught, imported as, the parameters of functions, the fields of classes
/// and the keys of maps. Enough to take apart words written without
/// spaces, like `リストに5` (`リスト`, `に`, `5`).
pub fn scan_names(toks: &[Token]) -> HashSet<String> {
    let mut names = HashSet::new();
    let ident = |i: usize| match toks.get(i).map(|t| &t.tok) {
        Some(Tok::Ident(n)) => Some(n.clone()),
        _ => None,
    };
    let tok = |i: usize| toks.get(i).map(|t| &t.tok);
    let mut class_depth: Vec<usize> = Vec::new();
    let mut depth = 0usize;
    for (i, t) in toks.iter().enumerate() {
        match &t.tok {
            Tok::Ident(n) => {
                let next = tok(i + 1);
                if matches!(next, Some(Tok::Assign | Tok::Colon | Tok::FatArrow)) {
                    names.insert(n.clone());
                }
                // Fields: クラス 口座 { 持ち主, 残高 = 0 }
                if class_depth.last() == Some(&depth)
                    && matches!(
                        i.checked_sub(1).and_then(tok),
                        Some(Tok::LBrace | Tok::Newline | Tok::Comma | Tok::Kw(Kw::Let | Kw::Var))
                    )
                {
                    names.insert(n.clone());
                }
            }
            Tok::Kw(Kw::Let | Kw::Var | Kw::Fn | Kw::For | Kw::Catch | Kw::As) => {
                if let Some(n) = ident(i + 1) {
                    names.insert(n);
                }
                if matches!(t.tok, Tok::Kw(Kw::For)) && tok(i + 2) == Some(&Tok::Comma) {
                    if let Some(n) = ident(i + 3) {
                        names.insert(n);
                    }
                }
            }
            Tok::Kw(Kw::Class) => {
                if let Some(n) = ident(i + 1) {
                    names.insert(n);
                }
                class_depth.push(depth + 1);
            }
            Tok::LParen => {
                // Parameters: 関数 f(a, b) and (a, b) => …
                let fn_params = i >= 1
                    && (matches!(tok(i - 1), Some(Tok::Kw(Kw::Fn)))
                        || (i >= 2
                            && matches!(tok(i - 1), Some(Tok::Ident(_)))
                            && matches!(tok(i - 2), Some(Tok::Kw(Kw::Fn)))));
                let mut j = i + 1;
                let mut level = 0usize;
                let mut inside = Vec::new();
                while let Some(t) = tok(j) {
                    match t {
                        Tok::LParen | Tok::LBracket | Tok::LBrace => level += 1,
                        Tok::RParen if level == 0 => break,
                        Tok::RParen | Tok::RBracket | Tok::RBrace => {
                            level = level.saturating_sub(1)
                        }
                        Tok::Ident(n)
                            if level == 0
                                && matches!(tok(j - 1), Some(Tok::LParen | Tok::Comma)) =>
                        {
                            inside.push(n.clone())
                        }
                        _ => {}
                    }
                    j += 1;
                }
                if fn_params || tok(j + 1) == Some(&Tok::FatArrow) {
                    names.extend(inside);
                }
            }
            Tok::LBrace => depth += 1,
            Tok::RBrace => {
                if class_depth.last() == Some(&depth) {
                    class_depth.pop();
                }
                depth = depth.saturating_sub(1);
            }
            _ => {}
        }
    }
    names
}

/// A part of a sentence-style call, as it is read.
enum SentenceItem {
    Arg(Expr),
    Particle(Role),
}

impl<'a> Parser<'a> {
    pub fn new(toks: Vec<Token>, file: u32, kw: &'a KeywordSet) -> Parser<'a> {
        Parser {
            toks,
            pos: 0,
            file,
            kw,
            info: SourceInfo::default(),
            fn_depth: 0,
            loop_depth: 0,
            block_depth: 0,
            method_depth: 0,
            in_pattern: false,
            own: Rc::new(HashSet::new()),
        }
    }

    // ---------- token helpers ----------

    fn peek(&self) -> &Tok {
        &self.toks[self.pos].tok
    }

    fn peek_at(&self, k: usize) -> &Tok {
        let i = (self.pos + k).min(self.toks.len() - 1);
        &self.toks[i].tok
    }

    fn token_at(&self, k: usize) -> &Token {
        let i = (self.pos + k).min(self.toks.len() - 1);
        &self.toks[i]
    }

    fn span(&self) -> Span {
        self.toks[self.pos].span
    }

    fn prev_span(&self) -> Span {
        self.toks[self.pos.saturating_sub(1)].span
    }

    fn prev_tok(&self) -> &Tok {
        &self.toks[self.pos.saturating_sub(1)].tok
    }

    fn advance(&mut self) -> Token {
        let t = self.toks[self.pos].clone();
        if self.pos < self.toks.len() - 1 {
            self.pos += 1;
        }
        t
    }

    fn at(&self, t: &Tok) -> bool {
        self.peek() == t
    }

    fn at_kw(&self, k: Kw) -> bool {
        matches!(self.peek(), Tok::Kw(x) if *x == k)
    }

    fn eat(&mut self, t: &Tok) -> bool {
        if self.at(t) {
            self.advance();
            true
        } else {
            false
        }
    }

    fn eat_kw(&mut self, k: Kw) -> Option<Span> {
        if self.at_kw(k) {
            Some(self.advance().span)
        } else {
            None
        }
    }

    fn skip_newlines(&mut self) {
        while self.at(&Tok::Newline) {
            self.advance();
        }
    }

    /// Is the next token, after any line breaks, this keyword?
    fn next_is_kw(&self, k: Kw) -> bool {
        let mut i = 0;
        while matches!(self.peek_at(i), Tok::Newline) {
            i += 1;
        }
        matches!(self.peek_at(i), Tok::Kw(x) if *x == k)
    }

    /// After `match`: `x { 1, 2 => a \n 3..9 => { … } \n else => b }`.
    fn match_rest(&mut self, start: Span) -> KResult<Expr> {
        let subject = self.expr()?;
        self.skip_newlines();
        if !self.at(&Tok::LBrace) {
            return Err(self.unexpected("{"));
        }
        let open = self.advance().span;
        let mut arms: Vec<MatchArm> = Vec::new();
        let mut else_span: Option<Span> = None;
        loop {
            while self.at(&Tok::Newline) || self.at(&Tok::Comma) {
                self.advance();
            }
            if self.at(&Tok::RBrace) {
                break;
            }
            if self.at(&Tok::Eof) {
                return Err(syntax(open, t!("this {{ is never closed"))
                    .hint(t!("add a }} to end the block")));
            }
            let arm_start = self.span();
            if let Some(sp) = else_span {
                return Err(syntax(
                    sp,
                    t!("the {} case must come last", keywords::kw(Kw::Else)),
                ));
            }
            let is_wild = matches!(self.peek(), Tok::Ident(n) if n == "_")
                && matches!(self.peek_at(1), Tok::FatArrow);
            let patterns = if self.eat_kw(Kw::Else).is_some() || is_wild {
                if is_wild {
                    self.advance();
                }
                else_span = Some(arm_start);
                Vec::new()
            } else {
                let saved = self.in_pattern;
                self.in_pattern = true;
                let mut ps = Vec::new();
                let r = loop {
                    let p = if matches!(self.peek(), Tok::DotDot | Tok::DotDotLt) {
                        self.open_range()
                    } else {
                        self.expr()
                    };
                    match p {
                        Ok(p) => ps.push(p),
                        Err(e) => break Err(e),
                    }
                    if !self.eat(&Tok::Comma) {
                        break Ok(());
                    }
                    self.skip_newlines();
                };
                self.in_pattern = saved;
                r?;
                ps
            };
            if !self.at(&Tok::FatArrow) {
                return Err(self
                    .unexpected("=>")
                    .hint(t!("write each case as: pattern => result")));
            }
            self.advance();
            self.skip_newlines();
            let body = if self.at(&Tok::LBrace) && !self.looks_like_map() {
                self.block()?
            } else {
                // One statement: a value (`=> "休み"`), or something to do
                // (`=> 「休み」を返す`, `=> return "weekend"`, `=> 表示(x)`).
                self.block_depth += 1;
                let s = self.statement();
                self.block_depth -= 1;
                vec![s?]
            };
            arms.push(MatchArm {
                patterns,
                body,
                span: arm_start.to(self.prev_span()),
            });
            if !matches!(self.peek(), Tok::Newline | Tok::Comma | Tok::RBrace) {
                return Err(self
                    .unexpected(&t!("end of line"))
                    .hint(t!("write each case as: pattern => result")));
            }
        }
        self.advance();
        Ok(Expr {
            kind: ExprKind::Match(Box::new(subject), arms),
            span: start.to(self.prev_span()),
        })
    }

    fn unexpected(&self, expected: &str) -> KError {
        let t = &self.toks[self.pos];
        match &t.tok {
            Tok::Eof => syntax(
                t.span,
                t!("unexpected end of program (expected {})", expected),
            ),
            Tok::Newline => syntax(t.span, t!("unexpected end of line (expected {})", expected)),
            // x = 1,500 and {x: 1,500}
            Tok::Comma if self.comma_in_number(self.pos).is_some() => {
                self.comma_in_number(self.pos).unwrap()
            }
            Tok::Num(_) if self.pos > 0 && self.comma_in_number(self.pos - 1).is_some() => {
                self.comma_in_number(self.pos - 1).unwrap()
            }
            other => {
                let d = self.source_text(t.span).unwrap_or_else(|| other.describe());
                syntax(t.span, t!("unexpected '{}' (expected {})", d, expected))
            }
        }
    }

    /// The mistake `1,500`, for a comma between two numbers without spaces.
    fn comma_in_number(&self, comma: usize) -> Option<KError> {
        let (a, b) = (
            self.toks.get(comma.wrapping_sub(1))?,
            self.toks.get(comma + 1)?,
        );
        let comma = &self.toks[comma];
        let (first, second) = match (&a.tok, &comma.tok, &b.tok) {
            (Tok::Num(x), Tok::Comma, Tok::Num(y)) if !comma.spaced && !b.spaced => (x, y),
            _ => return None,
        };
        let digits = |s: &str| s.bytes().all(|b| b.is_ascii_digit());
        if !digits(first) || !digits(second) {
            return None;
        }
        let meant = if first.len() <= 3 && second.len() == 3 {
            format!("{}{}", first, second)
        } else {
            format!("{}.{}", first, second)
        };
        Some(crate::lexer::comma_in_number(a.span.to(b.span), &meant))
    }

    /// `[1,500, 2,300]`: the spaces say that 1,500 is meant as one number.
    fn check_commas(&self, commas: &[usize]) -> KResult<()> {
        if !commas.iter().any(|&c| self.toks[c + 1].spaced) {
            return Ok(());
        }
        for &comma in commas {
            let number = |i: usize| match &self.toks[i].tok {
                Tok::Num(s) => s.len(),
                _ => 0,
            };
            if (1..=3).contains(&number(comma - 1)) && number(comma + 1) == 3 {
                if let Some(e) = self.comma_in_number(comma) {
                    return Err(e);
                }
            }
        }
        Ok(())
    }

    fn source_text(&self, span: Span) -> Option<String> {
        let (_, text) = crate::diag::source(span.file)?;
        text.get(span.start as usize..span.end as usize)
            .map(|s| s.to_string())
    }

    /// `what` is the token as written, such as ")".
    fn expect(&mut self, t: Tok, what: &str) -> KResult<Span> {
        if self.at(&t) {
            Ok(self.advance().span)
        } else {
            Err(self.unexpected(what))
        }
    }

    /// `what` describes the name expected; it is only made when the name
    /// is missing.
    fn ident(&mut self, what: fn() -> String) -> KResult<(Rc<str>, Span)> {
        match self.peek().clone() {
            Tok::Ident(s) => {
                let sp = self.advance().span;
                Ok((Rc::from(s.as_str()), sp))
            }
            Tok::Kw(_) => {
                let sp = self.span();
                let word = self.source_text(sp).unwrap_or_default();
                let quoted = format!("`{}`", word);
                Err(syntax(
                    sp,
                    t!("'{}' is a keyword and cannot be used as a name", word),
                )
                .hint(t!("choose a different name, or write {}", quoted)))
            }
            _ => Err(self.unexpected(&what())),
        }
    }

    // ---------- statements ----------

    pub fn program(&mut self) -> KResult<Vec<Stmt>> {
        let mut stmts = Vec::new();
        self.skip_newlines();
        while !self.at(&Tok::Eof) {
            stmts.push(self.statement()?);
            self.end_statement()?;
            self.skip_newlines();
        }
        Ok(stmts)
    }

    fn end_statement(&mut self) -> KResult<()> {
        match self.peek() {
            Tok::Newline => {
                self.advance();
                Ok(())
            }
            Tok::Eof | Tok::RBrace => Ok(()),
            Tok::Percent => Err(syntax(self.span(), t!("% means percent here")).hint(t!(
                "for the remainder of a division write 10 {} 3",
                keywords::kw(Kw::Mod)
            ))),
            Tok::Ident(_)
                if self.pos > 0
                    && !self.toks[self.pos].spaced
                    && matches!(self.toks[self.pos - 1].tok, Tok::Num(_)) =>
            {
                let span = self.prev_span().to(self.span());
                let text = self.source_text(span).unwrap_or_default();
                Err(syntax(span, t!("'{}' cannot be a name", text))
                    .hint(t!("names cannot start with a digit (e.g. day1, first_day)")))
            }
            Tok::Str(_) | Tok::Num(_) | Tok::Ident(_)
                if self.pos > 0 && matches!(self.toks[self.pos - 1].tok, Tok::Ident(_)) =>
            {
                let name = self.source_text(self.prev_span()).unwrap_or_default();
                Err(self
                    .unexpected(&t!("end of line"))
                    .hint(t!("to call a function, use parentheses: {}(…)", name)))
            }
            _ => Err(self.unexpected(&t!("end of line"))),
        }
    }

    pub fn block(&mut self) -> KResult<Vec<Stmt>> {
        let open = self.span();
        if !self.at(&Tok::LBrace) {
            return Err(self.unexpected("{"));
        }
        self.advance();
        self.block_depth += 1;
        let mut stmts = Vec::new();
        self.skip_newlines();
        while !self.at(&Tok::RBrace) {
            if self.at(&Tok::Eof) {
                return Err(syntax(open, t!("this {{ is never closed"))
                    .hint(t!("add a }} to end the block")));
            }
            stmts.push(self.statement()?);
            if !self.at(&Tok::RBrace) {
                self.end_statement()?;
            }
            self.skip_newlines();
        }
        self.advance();
        self.block_depth -= 1;
        Ok(stmts)
    }

    fn loop_block(&mut self) -> KResult<Vec<Stmt>> {
        self.loop_depth += 1;
        let b = self.block();
        self.loop_depth -= 1;
        b
    }

    fn statement(&mut self) -> KResult<Stmt> {
        let start = self.span();
        // test = 3: a keyword where a name is meant.
        let own = matches!(
            self.peek(),
            Tok::Kw(Kw::True | Kw::False | Kw::Nil | Kw::SelfRef | Kw::Let | Kw::Var)
        );
        let assigned = matches!(
            self.peek_at(1),
            Tok::Assign | Tok::PlusAssign | Tok::MinusAssign | Tok::StarAssign | Tok::SlashAssign
        );
        if matches!(self.peek(), Tok::Kw(_)) && assigned && !own {
            self.ident(|| t!("a name"))?;
        }
        let kind = match self.peek().clone() {
            Tok::Kw(Kw::Let) | Tok::Kw(Kw::Var) => {
                let constant = self.at_kw(Kw::Let);
                self.advance();
                let (name, _) = self.ident(|| t!("a name"))?;
                if !self.eat(&Tok::Assign) {
                    return Err(self.unexpected("=").hint(t!("for example: {} = 10", name)));
                }
                self.skip_newlines();
                let value = self.expr()?;
                let value = self.sentence_or(value)?;
                StmtKind::Let {
                    name,
                    value,
                    constant,
                }
            }
            Tok::Kw(Kw::Fn) if matches!(self.peek_at(1), Tok::Ident(_)) => {
                self.advance();
                let (name, _) = self.ident(|| t!("a function name"))?;
                let (params, defaults) = self.params()?;
                let body = self.fn_body()?;
                StmtKind::Fn(Rc::new(FnDef {
                    name: Some(name),
                    params,
                    defaults,
                    body,
                    span: start.to(self.prev_span()),
                }))
            }
            Tok::Kw(Kw::Return) => {
                let kw = self.advance().span;
                self.check_in_fn(start)?;
                if matches!(self.peek(), Tok::Newline | Tok::Eof | Tok::RBrace) {
                    StmtKind::Return(None)
                } else {
                    let e = self.expr()?;
                    self.info
                        .returns
                        .push((kw.start, self.prev_span().end as usize));
                    StmtKind::Return(Some(e))
                }
            }
            Tok::Kw(Kw::If) => {
                self.advance();
                return self.if_rest(start);
            }
            Tok::Kw(Kw::While) => {
                let kw = self.advance().span;
                let cond = self.expr()?;
                self.eat_kw(Kw::During);
                self.info
                    .bodies
                    .push((kw.start, self.span().start as usize));
                let body = self.loop_block()?;
                StmtKind::While { cond, body }
            }
            Tok::Kw(Kw::Repeat) => {
                let kw = self.advance().span;
                if self.at(&Tok::LBrace) {
                    let body = self.loop_block()?;
                    StmtKind::Repeat { count: None, body }
                } else {
                    let e = self.expr()?;
                    if self.eat_kw(Kw::During).is_some() {
                        self.info.kw_override.push((kw.start, Kw::While));
                        let body = self.loop_block()?;
                        StmtKind::While { cond: e, body }
                    } else {
                        self.info
                            .bodies
                            .push((kw.start, self.span().start as usize));
                        let body = self.loop_block()?;
                        StmtKind::Repeat {
                            count: Some(e),
                            body,
                        }
                    }
                }
            }
            Tok::Kw(Kw::For) => {
                let for_kw = self.advance().span;
                let (var, _) = self.ident(|| t!("a loop variable"))?;
                let var2 = if self.eat(&Tok::Comma) {
                    Some(self.ident(|| t!("a second loop variable"))?.0)
                } else {
                    None
                };
                let wo = self.eat_kw(Kw::Wo);
                let iter = if self.eat_kw(Kw::In).is_some() {
                    let e = self.expr()?;
                    self.info
                        .bodies
                        .push((for_kw.start, self.span().start as usize));
                    e
                } else {
                    // Japanese order: それぞれ x を リスト から { … }
                    let iter_start = self.span().start as usize;
                    let e = self.expr()?;
                    match self.eat_kw(Kw::In) {
                        Some(in_span) => {
                            let mut remove = vec![in_span];
                            remove.extend(wo);
                            self.info.postfix.push(Postfix {
                                kw: Kw::In,
                                insert_at: iter_start,
                                remove,
                            });
                            e
                        }
                        None => {
                            return Err(self
                                .unexpected(keywords::kw(Kw::In))
                                .hint(t!("for example: {}", keywords::for_example(&t!("items")))))
                        }
                    }
                };
                let body = self.loop_block()?;
                StmtKind::For {
                    var,
                    var2,
                    iter,
                    body,
                }
            }
            Tok::Kw(Kw::Break) => {
                self.advance();
                self.check_in_loop(start)?;
                StmtKind::Break
            }
            Tok::Kw(Kw::Continue) => {
                self.advance();
                self.check_in_loop(start)?;
                StmtKind::Continue
            }
            Tok::Kw(Kw::Test) => {
                self.advance();
                if self.fn_depth > 0 || self.block_depth > 0 {
                    return Err(syntax(
                        start,
                        t!("{} blocks must be at the top level", keywords::kw(Kw::Test)),
                    ));
                }
                let name = match self.peek().clone() {
                    Tok::Str(pieces) => {
                        self.advance();
                        Rc::from(plain_string(&pieces).as_str())
                    }
                    _ => return Err(self.unexpected(&t!("a test name (string)"))),
                };
                let body = self.block()?;
                StmtKind::Test { name, body }
            }
            Tok::Kw(Kw::Expect) => {
                self.advance();
                StmtKind::Expect(self.expr()?)
            }
            Tok::Kw(Kw::Needs) => {
                self.advance();
                if self.fn_depth > 0 || self.block_depth > 0 {
                    return Err(syntax(
                        start,
                        t!(
                            "{} must be written at the top level of the file",
                            keywords::kw(Kw::Needs)
                        ),
                    ));
                }
                let (first, _) = self.ident(|| t!("a permission (e.g. files.read)"))?;
                let mut cap = first.to_string();
                while self.eat(&Tok::Dot) {
                    let (part, _) = self.ident(|| t!("a permission name"))?;
                    cap.push('.');
                    cap.push_str(&part);
                }
                let arg = match self.peek().clone() {
                    Tok::Str(pieces) => {
                        self.advance();
                        Some(Rc::from(plain_string(&pieces).as_str()))
                    }
                    _ => None,
                };
                StmtKind::Needs {
                    cap: Rc::from(cap.as_str()),
                    arg,
                }
            }
            Tok::Kw(Kw::Try) => {
                self.advance();
                let body = self.block()?;
                self.skip_newlines();
                let (var, handler) = if self.eat_kw(Kw::Catch).is_some() {
                    let var = match self.peek().clone() {
                        Tok::Ident(s) => {
                            self.advance();
                            Some(Rc::from(s.as_str()))
                        }
                        _ => None,
                    };
                    (var, Some(self.block()?))
                } else if self.at_kw(Kw::Finally) {
                    (None, None)
                } else {
                    return Err(self.unexpected(&format!(
                        "{} / {}",
                        keywords::kw(Kw::Catch),
                        keywords::kw(Kw::Finally)
                    )));
                };
                // `finally` may follow on the next line.
                let finally = if handler.is_none() || self.next_is_kw(Kw::Finally) {
                    self.skip_newlines();
                    self.eat_kw(Kw::Finally);
                    Some(self.block()?)
                } else {
                    None
                };
                StmtKind::Try {
                    body,
                    var,
                    handler,
                    finally,
                }
            }
            Tok::Kw(Kw::Throw) => {
                self.advance();
                StmtKind::Throw(self.expr()?)
            }
            Tok::Kw(Kw::Import) => {
                self.advance();
                let path = match self.peek().clone() {
                    Tok::Str(pieces) => {
                        self.advance();
                        Rc::from(plain_string(&pieces).as_str())
                    }
                    _ => return Err(self.unexpected(&t!("a file name (string)"))),
                };
                let alias = if self.eat_kw(Kw::As).is_some() {
                    Some(self.ident(|| t!("a name"))?.0)
                } else {
                    None
                };
                StmtKind::Import { path, alias }
            }
            Tok::Kw(Kw::Class) => self.class_def(start)?,
            Tok::LBrace if !self.looks_like_map() => StmtKind::Block(self.block()?),
            _ => return self.expr_statement(start),
        };
        Ok(Stmt {
            kind,
            span: start.to(self.prev_span()),
        })
    }

    fn check_in_fn(&self, span: Span) -> KResult<()> {
        if self.fn_depth == 0 {
            return Err(syntax(
                span,
                t!(
                    "{} can only be used inside a function",
                    keywords::kw(Kw::Return)
                ),
            ));
        }
        Ok(())
    }

    fn check_in_loop(&self, span: Span) -> KResult<()> {
        if self.loop_depth == 0 {
            return Err(syntax(
                span,
                t!(
                    "{} / {} can only be used inside a loop",
                    keywords::kw(Kw::Break),
                    keywords::kw(Kw::Continue)
                ),
            ));
        }
        Ok(())
    }

    fn if_rest(&mut self, start: Span) -> KResult<Stmt> {
        let cond = self.expr()?;
        if self.eat_kw(Kw::Then).is_none() {
            self.info
                .bodies
                .push((start.start, self.span().start as usize));
        }
        let then = self.block()?;
        let els = self.else_part()?;
        Ok(Stmt {
            kind: StmtKind::If { cond, then, els },
            span: start.to(self.prev_span()),
        })
    }

    fn else_part(&mut self) -> KResult<Option<Vec<Stmt>>> {
        let save = self.pos;
        self.skip_newlines();
        if self.eat_kw(Kw::Else).is_none() {
            self.pos = save;
            return Ok(None);
        }
        let start = self.span();
        if self.eat_kw(Kw::If).is_some() {
            return Ok(Some(vec![self.if_rest(start)?]));
        }
        if self.at(&Tok::LBrace) {
            return Ok(Some(self.block()?));
        }
        // でなければ 点数 >= 60 なら { … }
        let cond_start = self.span().start as usize;
        let cond = self.expr()?;
        let then_span = match self.eat_kw(Kw::Then) {
            Some(s) => s,
            None => return Err(self.unexpected(&t!("{{ or {}", keywords::kw(Kw::Then)))),
        };
        self.info.postfix.push(Postfix {
            kw: Kw::If,
            insert_at: cond_start,
            remove: vec![then_span],
        });
        let then = self.block()?;
        let els = self.else_part()?;
        Ok(Some(vec![Stmt {
            kind: StmtKind::If { cond, then, els },
            span: start.to(self.prev_span()),
        }]))
    }

    fn expr_statement(&mut self, start: Span) -> KResult<Stmt> {
        let e = self.expr()?;
        let op = match self.peek() {
            Tok::Assign => Some(None),
            Tok::PlusAssign => Some(Some(BinOp::Add)),
            Tok::MinusAssign => Some(Some(BinOp::Sub)),
            Tok::StarAssign => Some(Some(BinOp::Mul)),
            Tok::SlashAssign => Some(Some(BinOp::Div)),
            _ => None,
        };
        if let Some(op) = op {
            if !matches!(
                e.kind,
                ExprKind::Ident(_) | ExprKind::Index(..) | ExprKind::Field(..)
            ) {
                return Err(syntax(e.span, t!("cannot assign to this")).hint(
                    t!("the left side must be a name, an element (xs[1]) or a field (person.name); to compare use =="),
                ));
            }
            self.advance();
            self.skip_newlines();
            let value = self.expr()?;
            let value = self.sentence_or(value)?;
            return Ok(Stmt {
                kind: StmtKind::Assign {
                    target: e,
                    op,
                    value,
                },
                span: start.to(self.prev_span()),
            });
        }
        let estart = e.span.start as usize;
        let kind = match self.peek().clone() {
            Tok::Kw(Kw::Then) => {
                let sp = self.advance().span;
                self.info.postfix.push(Postfix {
                    kw: Kw::If,
                    insert_at: estart,
                    remove: vec![sp],
                });
                let then = self.block()?;
                let els = self.else_part()?;
                StmtKind::If { cond: e, then, els }
            }
            Tok::Kw(Kw::During) => {
                let mut remove = vec![self.advance().span];
                if let Some(r) = self.eat_kw(Kw::Repeat) {
                    remove.push(r);
                }
                self.info.postfix.push(Postfix {
                    kw: Kw::While,
                    insert_at: estart,
                    remove,
                });
                let body = self.loop_block()?;
                StmtKind::While { cond: e, body }
            }
            Tok::Kw(Kw::Repeat) => {
                let sp = self.advance().span;
                self.info.postfix.push(Postfix {
                    kw: Kw::Repeat,
                    insert_at: estart,
                    remove: vec![sp],
                });
                let body = self.loop_block()?;
                StmtKind::Repeat {
                    count: Some(e),
                    body,
                }
            }
            Tok::Kw(Kw::Wo) if matches!(self.peek_at(1), Tok::Kw(Kw::Throw)) => {
                // 「エラー」を 投げる
                let remove = vec![self.advance().span, self.advance().span];
                self.info.postfix.push(Postfix {
                    kw: Kw::Throw,
                    insert_at: estart,
                    remove,
                });
                StmtKind::Throw(e)
            }
            Tok::Kw(Kw::Wo) if !matches!(self.peek_at(1), Tok::Kw(Kw::Return)) => {
                StmtKind::Expr(self.sentence(e)?)
            }
            _ if self.sentence_follows(&e) => StmtKind::Expr(self.sentence(e)?),
            _ if matches!(e.kind, ExprKind::Ident(_)) && self.command_arg_follows() => {
                StmtKind::Expr(self.command(e)?)
            }
            Tok::Kw(Kw::Wo) | Tok::Kw(Kw::Return) => {
                let mut remove = Vec::new();
                if let Some(w) = self.eat_kw(Kw::Wo) {
                    remove.push(w);
                }
                match self.eat_kw(Kw::Return) {
                    Some(r) => remove.push(r),
                    None => return Err(self.unexpected(keywords::kw(Kw::Return))),
                }
                self.check_in_fn(start)?;
                self.info.postfix.push(Postfix {
                    kw: Kw::Return,
                    insert_at: estart,
                    remove,
                });
                StmtKind::Return(Some(e))
            }
            _ => StmtKind::Expr(e),
        };
        Ok(Stmt {
            kind,
            span: start.to(self.prev_span()),
        })
    }

    // ---------- natural wording (see natural.rs) ----------

    /// Does the program define this name, as far as its words show?
    fn is_own(&self, name: &str) -> bool {
        self.own.contains(name)
    }

    /// Is this word a name already: the program's, a built-in or a constant?
    fn is_name(&self, word: &str) -> bool {
        self.is_own(word)
            || keywords::builtin_canonical(word).is_some()
            || crate::interp::is_constant_name(word)
    }

    /// Could this word name a function: a name, or another word or verb
    /// form of one (見せる, 表示する)?
    fn is_callable_word(&self, word: &str) -> bool {
        let own = |n: &str| self.own.contains(n);
        self.is_name(word) || natural::resolve(word, &own).is_some()
    }

    /// The part of a token from byte `a` to byte `b` of its word. The word
    /// may be shorter than its source text (full-width letters), so count
    /// letters, not bytes.
    fn sub_span(&self, span: Span, word: &str, a: usize, b: usize) -> Span {
        let Some(src) = self.source_text(span) else {
            return Span::new(span.file, span.start as usize + a, span.start as usize + b);
        };
        let offs: Vec<usize> = src
            .char_indices()
            .map(|(i, _)| i)
            .chain(std::iter::once(src.len()))
            .collect();
        let at = |byte: usize| {
            let k = word[..byte].chars().count();
            span.start as usize + offs.get(k).copied().unwrap_or(src.len())
        };
        Span::new(span.file, at(a), at(b))
    }

    /// After `k` tokens: helper words (する, 하세요), then the end of the
    /// statement?
    fn ends_after(&self, mut k: usize) -> bool {
        while let Tok::Ident(w) = self.peek_at(k) {
            if !natural::HELPERS.contains(&w.as_str()) {
                break;
            }
            k += 1;
        }
        matches!(self.peek_at(k), Tok::Newline | Tok::Eof | Tok::RBrace)
    }

    /// The particle `k` tokens ahead: its role, and the verb written right
    /// after it (`と表示する` → と and 表示する), if any.
    fn particle_at(&self, k: usize) -> Option<(Role, Option<String>)> {
        let t = self.token_at(k);
        match &t.tok {
            Tok::Kw(Kw::Wo) => Some((Role::Object, None)),
            // から, 에서
            Tok::Kw(Kw::In) => natural::particle(&self.source_text(t.span)?).map(|r| (r, None)),
            Tok::Ident(w) => {
                if let Some(r) = natural::particle(w) {
                    return (!is_quoted(t.span)).then_some((r, None));
                }
                if self.is_name(w) || units::is_known(w) {
                    return None;
                }
                let (_, role, rest) = natural::leading_particle(w)?;
                if self.is_callable_word(rest) && self.ends_after(k + 1) && !is_quoted(t.span) {
                    Some((role, Some(rest.to_string())))
                } else {
                    None
                }
            }
            _ => None,
        }
    }

    /// Is the token `k` ahead the verb that ends a sentence?
    fn verb_at(&self, k: usize) -> bool {
        match self.peek_at(k) {
            Tok::Ident(w) => natural::particle(w).is_none() && self.ends_after(k + 1),
            _ => false,
        }
    }

    /// Take apart a word that is not a name but runs names, numbers and
    /// particles together (`リストに5`, `변수를`): its parts go to `items`.
    /// Anything else goes there whole.
    fn push_glued(&self, e: Expr, items: &mut Vec<SentenceItem>) {
        if let ExprKind::Ident(word) = &e.kind {
            if !self.is_name(word) && !units::is_known(word) && !is_quoted(e.span) {
                let own = |n: &str| self.own.contains(n);
                if let Some(pieces) = natural::split_glued(word, &own) {
                    for (a, b, piece) in pieces {
                        let span = self.sub_span(e.span, word, a, b);
                        let text = &word[a..b];
                        items.push(match piece {
                            Piece::Name => SentenceItem::Arg(Expr {
                                kind: ExprKind::Ident(Rc::from(text)),
                                span,
                            }),
                            Piece::Number => SentenceItem::Arg(Expr {
                                kind: ExprKind::Num(
                                    Num::parse_literal(text).unwrap_or_else(Num::zero),
                                ),
                                span,
                            }),
                            Piece::Particle(r) => SentenceItem::Particle(r),
                        });
                    }
                    return;
                }
            }
        }
        items.push(SentenceItem::Arg(e));
    }

    /// Does a sentence start after `e`: a particle next (`x を …`), or a
    /// word like `リストに` that ends with one?
    fn sentence_follows(&self, e: &Expr) -> bool {
        // x を 返す, 「エラー」を 投げる: return and throw, not a call.
        if matches!(self.peek(), Tok::Kw(Kw::Wo))
            && matches!(self.peek_at(1), Tok::Kw(Kw::Return | Kw::Throw))
        {
            return false;
        }
        if self.particle_at(0).is_some() {
            return true;
        }
        if matches!(self.peek(), Tok::Newline | Tok::Eof | Tok::RBrace) {
            return false;
        }
        let mut items = Vec::new();
        self.push_glued(e.clone(), &mut items);
        items.len() > 1 && matches!(items.last(), Some(SentenceItem::Particle(_)))
    }

    /// `e`, or the sentence it starts: `「こんにちは」を表示する`,
    /// `リスト に 5 を 追加する`, `"안녕"을 출력하세요`.
    fn sentence_or(&mut self, e: Expr) -> KResult<Expr> {
        if self.sentence_follows(&e) {
            self.sentence(e)
        } else {
            Ok(e)
        }
    }

    /// Read a sentence-style call whose first thing, `first`, is read.
    fn sentence(&mut self, first: Expr) -> KResult<Expr> {
        let start = first.span;
        let mut items: Vec<SentenceItem> = Vec::new();
        self.push_glued(first, &mut items);
        let (verb, verb_span) = loop {
            if !matches!(items.last(), Some(SentenceItem::Particle(_))) {
                match self.particle_at(0) {
                    Some((role, None)) => {
                        self.advance();
                        items.push(SentenceItem::Particle(role));
                    }
                    Some((role, Some(rest))) => {
                        let t = self.advance();
                        let Tok::Ident(w) = &t.tok else {
                            unreachable!()
                        };
                        let cut = w.len() - rest.len();
                        items.push(SentenceItem::Particle(role));
                        break (rest, self.sub_span(t.span, w, cut, w.len()));
                    }
                    None => {
                        return Err(self.unexpected(&t!(
                            "a particle (を, に, と, 을/를 …) or the end of the line"
                        )))
                    }
                }
            }
            if self.verb_at(0) {
                let t = self.advance();
                let Tok::Ident(w) = t.tok else { unreachable!() };
                break (w, t.span);
            }
            if matches!(self.peek(), Tok::Newline | Tok::Eof | Tok::RBrace) {
                let last = self.prev_span();
                let (lang, particle) = match crate::diag::code_lang() {
                    "ko" => ("ko", "를"),
                    _ => ("ja", "を"),
                };
                let example = format!("x {} {}", particle, keywords::builtin_in("print", lang));
                return Err(
                    syntax(last, t!("the function to call is missing at the end"))
                        .hint(t!("for example: {}", example)),
                );
            }
            let e = self.expr()?;
            self.push_glued(e, &mut items);
        };
        let mut end = verb_span;
        while let Tok::Ident(w) = self.peek() {
            if !natural::HELPERS.contains(&w.as_str()) {
                break;
            }
            end = self.advance().span;
        }
        // Arguments and their particles: thing particle thing particle … verb.
        let mut args: Vec<Expr> = Vec::new();
        let mut roles: Vec<Role> = Vec::new();
        let mut want_arg = true;
        for item in items {
            match (item, want_arg) {
                (SentenceItem::Arg(e), true) => {
                    args.push(e);
                    want_arg = false;
                }
                (SentenceItem::Particle(r), false) => {
                    roles.push(r);
                    want_arg = true;
                }
                (SentenceItem::Arg(e), false) => {
                    return Err(syntax(
                        e.span,
                        t!("a particle (を, に, と, 을/를 …) is missing before this"),
                    ))
                }
                (SentenceItem::Particle(_), true) => {
                    return Err(syntax(start, t!("two particles in a row")))
                }
            }
        }
        // Built-ins whose arguments have roles take them in their own order:
        // 5 を リスト に 追加する → push(リスト, 5).
        let own = |n: &str| self.own.contains(n);
        let canonical = if self.is_own(&verb) {
            None
        } else {
            keywords::builtin_canonical(&verb).or_else(|| match natural::resolve(&verb, &own) {
                Some(natural::Reading {
                    target: natural::Target::Builtin(c),
                    ..
                }) => Some(c),
                _ => None,
            })
        };
        if let Some(order) = canonical.and_then(|c| natural::arrange(c, &roles)) {
            let mut taken: Vec<Option<Expr>> = args.into_iter().map(Some).collect();
            args = order.iter().map(|&i| taken[i].take().unwrap()).collect();
        }
        self.info.sentences.push(Sentence {
            start: start.start as usize,
            end: end.end as usize,
            verb: verb_span,
            args: args.iter().map(|a| a.span).collect(),
        });
        let span = start.to(end);
        Ok(Expr {
            kind: ExprKind::Call(
                Box::new(Expr {
                    kind: ExprKind::Ident(Rc::from(verb.as_str())),
                    span: verb_span,
                }),
                args,
            ),
            span,
        })
    }

    /// Can the next token start the argument of a call written without
    /// parentheses (`print "hi"`, `表示 x`)?
    fn command_arg_follows(&self) -> bool {
        match self.peek() {
            Tok::Str(_) | Tok::Num(_) | Tok::CurNum(..) | Tok::LBracket => true,
            Tok::Kw(Kw::True | Kw::False | Kw::Nil | Kw::SelfRef | Kw::Not) => true,
            Tok::Ident(w) => {
                natural::particle(w).is_none()
                    && !natural::HELPERS.contains(&w.as_str())
                    && self.particle_at(0).is_none()
            }
            _ => false,
        }
    }

    /// `print "hi", x`: a call written without parentheses, as in many
    /// languages (Ruby, Perl, the shell). `callee` is read.
    fn command(&mut self, callee: Expr) -> KResult<Expr> {
        let first = self.span();
        let mut args = Vec::new();
        loop {
            if matches!(self.peek(), Tok::Ident(_)) && matches!(self.peek_at(1), Tok::Colon) {
                let start = self.span();
                let (name, _) = self.ident(|| t!("a name"))?;
                self.advance();
                let value = self.expr()?;
                args.push(Expr {
                    kind: ExprKind::Named(name, Box::new(value)),
                    span: start.to(self.prev_span()),
                });
            } else {
                args.push(self.expr()?);
            }
            if !self.eat(&Tok::Comma) {
                break;
            }
            self.skip_newlines();
        }
        let last = self.prev_span();
        self.info.commands.push((
            callee.span.end as usize,
            first.start as usize,
            last.end as usize,
        ));
        let span = callee.span.to(last);
        Ok(Expr {
            kind: ExprKind::Call(Box::new(callee), args),
            span,
        })
    }

    /// `人の名前`, `リストの長さ`: a word that is not a name but joins one
    /// of the program's names to a field or a function with の. It reads
    /// as `人.名前`, `リスト.長さ`.
    fn possessive(&mut self, word: &str, span: Span) -> Option<Expr> {
        let own = |n: &str| self.own.contains(n);
        let member = |n: &str| natural::is_member_word(n, &own);
        let cuts = natural::split_no(word, &own, &member)?;
        let first = cuts[0];
        let mut e = Expr {
            kind: ExprKind::Ident(Rc::from(&word[..first])),
            span: self.sub_span(span, word, 0, first),
        };
        let no = "の".len();
        for (k, &cut) in cuts.iter().enumerate() {
            let end = cuts.get(k + 1).copied().unwrap_or(word.len());
            let name = &word[cut + no..end];
            let whole = self.sub_span(span, word, 0, end);
            self.info.possessives.push(Possessive {
                start: whole.start as usize,
                end: whole.end as usize,
                left: e.span,
                member: self.sub_span(span, word, cut + no, end),
            });
            e = Expr {
                kind: ExprKind::Field(Box::new(e), Rc::from(name)),
                span: whole,
            };
        }
        Some(e)
    }

    /// `(a, b, c = 1)`: the names, and the default value of each (if any).
    fn params(&mut self) -> KResult<(Vec<Rc<str>>, Vec<Option<Expr>>)> {
        self.expect(Tok::LParen, "(")?;
        let mut params = Vec::new();
        let mut defaults: Vec<Option<Expr>> = Vec::new();
        self.skip_newlines();
        while !self.at(&Tok::RParen) {
            let (p, sp) = self.ident(|| t!("a parameter name"))?;
            if params.contains(&p) {
                return Err(syntax(sp, t!("duplicate parameter {}", p)));
            }
            let default = if self.eat(&Tok::Assign) {
                Some(self.expr()?)
            } else {
                if defaults.iter().any(|d| d.is_some()) {
                    return Err(syntax(
                        sp,
                        t!("parameters with a default value must come after the others"),
                    ));
                }
                None
            };
            params.push(p);
            defaults.push(default);
            self.skip_newlines();
            if !self.eat(&Tok::Comma) {
                break;
            }
            self.skip_newlines();
        }
        self.expect(Tok::RParen, ")")?;
        Ok((params, defaults))
    }

    /// `class Name(Parent) { fields and methods }`
    fn class_def(&mut self, start: Span) -> KResult<StmtKind> {
        self.advance();
        if self.fn_depth > 0 || self.block_depth > 0 {
            return Err(syntax(
                start,
                t!(
                    "{} definitions must be at the top level",
                    keywords::kw(Kw::Class)
                ),
            ));
        }
        let (name, _) = self.ident(|| t!("a class name"))?;
        let parent = if self.eat(&Tok::LParen) {
            self.skip_newlines();
            let p = self.expr()?;
            self.skip_newlines();
            if !self.at(&Tok::RParen) {
                return Err(self.unexpected(")").hint(t!(
                    "the parent class goes in ( ) and the fields inside {{ }}: {} {} {{ x, y }}",
                    keywords::kw(Kw::Class),
                    name
                )));
            }
            self.advance();
            Some(p)
        } else {
            None
        };
        let open = self.span();
        if !self.at(&Tok::LBrace) {
            return Err(self.unexpected("{"));
        }
        self.advance();
        let mut fields: Vec<FieldDef> = Vec::new();
        let mut methods: Vec<Rc<FnDef>> = Vec::new();
        let mut names: Vec<Rc<str>> = Vec::new();
        let check = |names: &mut Vec<Rc<str>>, n: &Rc<str>, sp: Span| {
            if names.contains(n) {
                return Err(syntax(sp, t!("'{}' is already defined in this class", n)));
            }
            names.push(n.clone());
            Ok(())
        };
        self.skip_newlines();
        while !self.at(&Tok::RBrace) {
            if self.at(&Tok::Eof) {
                return Err(syntax(open, t!("this {{ is never closed"))
                    .hint(t!("add a }} to end the block")));
            }
            let mstart = self.span();
            if self.eat_kw(Kw::Fn).is_some() {
                let (mname, msp) = self.ident(|| t!("a method name"))?;
                check(&mut names, &mname, msp)?;
                let (params, defaults) = self.params()?;
                self.method_depth += 1;
                let body = self.fn_body();
                self.method_depth -= 1;
                methods.push(Rc::new(FnDef {
                    name: Some(mname),
                    params,
                    defaults,
                    body: body?,
                    span: mstart.to(self.prev_span()),
                }));
            } else {
                loop {
                    let fstart = self.span();
                    let constant = self.eat_kw(Kw::Let).is_some();
                    if !constant {
                        self.eat_kw(Kw::Var);
                    }
                    let (fname, fsp) = self.ident(|| t!("a field name, or a method"))?;
                    check(&mut names, &fname, fsp)?;
                    let default = if self.eat(&Tok::Assign) {
                        self.skip_newlines();
                        Some(self.expr()?)
                    } else {
                        None
                    };
                    fields.push(FieldDef {
                        name: fname,
                        default,
                        constant,
                        span: fstart.to(self.prev_span()),
                    });
                    if !self.eat(&Tok::Comma) {
                        break;
                    }
                    self.skip_newlines();
                }
            }
            match self.peek() {
                Tok::Newline => self.skip_newlines(),
                Tok::RBrace => {}
                _ => {
                    return Err(self
                        .unexpected(&t!("end of line"))
                        .hint(t!("put each field and method on its own line")))
                }
            }
        }
        self.advance();
        Ok(StmtKind::Class(Rc::new(ClassDef {
            name,
            parent,
            fields,
            methods,
            span: start.to(self.prev_span()),
        })))
    }

    fn fn_body(&mut self) -> KResult<Vec<Stmt>> {
        let (saved_loop, saved_block) = (self.loop_depth, self.block_depth);
        self.fn_depth += 1;
        self.loop_depth = 0;
        let r = if self.at(&Tok::FatArrow) {
            self.advance();
            self.skip_newlines();
            if self.at(&Tok::LBrace) && !self.looks_like_map() {
                self.block()
            } else {
                let e = self.expr()?;
                let span = e.span;
                Ok(vec![Stmt {
                    kind: StmtKind::Expr(e),
                    span,
                }])
            }
        } else {
            self.block()
        };
        self.fn_depth -= 1;
        self.loop_depth = saved_loop;
        self.block_depth = saved_block;
        r
    }

    /// `{` followed by `key:` (or `}`) starts a map literal, not a block.
    fn looks_like_map(&self) -> bool {
        let mut k = 1;
        while matches!(self.peek_at(k), Tok::Newline) {
            k += 1;
        }
        match self.peek_at(k) {
            Tok::RBrace => true,
            Tok::Ident(_) | Tok::Str(_) | Tok::Num(_) | Tok::Kw(_) => {
                matches!(self.peek_at(k + 1), Tok::Colon)
            }
            _ => false,
        }
    }

    // ---------- expressions ----------

    pub fn expr(&mut self) -> KResult<Expr> {
        self.or_expr()
    }

    fn or_expr(&mut self) -> KResult<Expr> {
        let mut left = self.and_expr()?;
        while self.at_kw(Kw::Or) || self.at(&Tok::OrOr) {
            self.advance();
            self.skip_newlines();
            let right = self.and_expr()?;
            let span = left.span.to(right.span);
            left = Expr {
                kind: ExprKind::Or(Box::new(left), Box::new(right)),
                span,
            };
        }
        Ok(left)
    }

    fn and_expr(&mut self) -> KResult<Expr> {
        let mut left = self.not_expr()?;
        while self.at_kw(Kw::And) || self.at(&Tok::AndAnd) {
            self.advance();
            self.skip_newlines();
            let right = self.not_expr()?;
            let span = left.span.to(right.span);
            left = Expr {
                kind: ExprKind::And(Box::new(left), Box::new(right)),
                span,
            };
        }
        Ok(left)
    }

    fn not_expr(&mut self) -> KResult<Expr> {
        if self.at_kw(Kw::Not) || self.at(&Tok::Bang) {
            let start = self.advance().span;
            let inner = self.not_expr()?;
            let span = start.to(inner.span);
            return Ok(Expr {
                kind: ExprKind::Not(Box::new(inner)),
                span,
            });
        }
        self.cmp_expr()
    }

    fn cmp_op(&self) -> Option<CmpOp> {
        match self.peek() {
            Tok::Eq => Some(CmpOp::Eq),
            Tok::Ne => Some(CmpOp::Ne),
            Tok::Lt => Some(CmpOp::Lt),
            Tok::Le => Some(CmpOp::Le),
            Tok::Gt => Some(CmpOp::Gt),
            Tok::Ge => Some(CmpOp::Ge),
            Tok::Kw(Kw::In) => {
                // Japanese から only closes a loop header: それぞれ x を xs から { … }
                match self.source_text(self.span()) {
                    Some(t) if crate::keywords::lookup(&t, "ja") == Some(Kw::In) => None,
                    _ => Some(CmpOp::In),
                }
            }
            _ => None,
        }
    }

    fn cmp_expr(&mut self) -> KResult<Expr> {
        let first = self.conv_expr()?;
        let mut rest = Vec::new();
        while let Some(op) = self.cmp_op() {
            // `for x in xs` handles its own `in`; here `in` is membership.
            self.advance();
            self.skip_newlines();
            rest.push((op, self.conv_expr()?));
        }
        if rest.is_empty() {
            return Ok(first);
        }
        let span = first.span.to(rest.last().unwrap().1.span);
        Ok(Expr {
            kind: ExprKind::Cmp(Box::new(first), rest),
            span,
        })
    }

    fn conv_expr(&mut self) -> KResult<Expr> {
        let mut e = self.range_expr()?;
        while self.at(&Tok::Arrow) || self.at_kw(Kw::To) {
            self.advance();
            let target = self.unit_target()?;
            let span = e.span.to(self.prev_span());
            e = Expr {
                kind: ExprKind::Convert(Box::new(e), target),
                span,
            };
        }
        Ok(e)
    }

    fn range_expr(&mut self) -> KResult<Expr> {
        let left = self.add_expr()?;
        let inclusive = match self.peek() {
            Tok::DotDot => true,
            Tok::DotDotLt => false,
            _ => return Ok(left),
        };
        let op = self.advance().span;
        // `25 °C.. =>`: in a pattern, a range may have no upper end.
        let right = if self.in_pattern && matches!(self.peek(), Tok::FatArrow | Tok::Comma) {
            Expr {
                kind: ExprKind::Nil,
                span: op,
            }
        } else {
            self.add_expr()?
        };
        let span = left.span.to(right.span);
        Ok(Expr {
            kind: ExprKind::Range(Box::new(left), Box::new(right), inclusive),
            span,
        })
    }

    /// `..<15 °C`, `..100`: in a pattern, a range with no lower end.
    fn open_range(&mut self) -> KResult<Expr> {
        let op = self.advance();
        let inclusive = matches!(op.tok, Tok::DotDot);
        let right = self.add_expr()?;
        let span = op.span.to(right.span);
        Ok(Expr {
            kind: ExprKind::Range(
                Box::new(Expr {
                    kind: ExprKind::Nil,
                    span: op.span,
                }),
                Box::new(right),
                inclusive,
            ),
            span,
        })
    }

    fn add_expr(&mut self) -> KResult<Expr> {
        let mut left = self.mul_expr()?;
        loop {
            let op = match self.peek() {
                Tok::Plus => BinOp::Add,
                Tok::Minus => BinOp::Sub,
                _ => break,
            };
            self.advance();
            self.skip_newlines();
            let right = self.mul_expr()?;
            let span = left.span.to(right.span);
            left = Expr {
                kind: ExprKind::Bin(op, Box::new(left), Box::new(right)),
                span,
            };
        }
        Ok(left)
    }

    fn mul_expr(&mut self) -> KResult<Expr> {
        let mut left = self.unary()?;
        loop {
            let op = match self.peek() {
                Tok::Star => BinOp::Mul,
                Tok::Slash => BinOp::Div,
                Tok::Kw(Kw::Mod) => BinOp::Mod,
                _ => break,
            };
            let fraction = match (op, self.prev_tok(), self.peek_at(1)) {
                (BinOp::Div, Tok::Num(_), Tok::Num(below))
                    if !self.token_at(0).spaced && !self.token_at(1).spaced =>
                {
                    Some((self.prev_span(), below.clone(), self.token_at(1).span))
                }
                _ => None,
            };
            self.advance();
            self.skip_newlines();
            let right = self.unary()?;
            if let Some((above, below, place)) = fraction {
                self.no_unit_after(above, &below, place, &right)?;
            }
            let span = left.span.to(right.span);
            left = Expr {
                kind: ExprKind::Bin(op, Box::new(left), Box::new(right)),
                span,
            };
        }
        Ok(left)
    }

    /// `1/2 h` is half an hour to most people, and 1 / (2 h) by the rules of
    /// calculation, so it has to be written in another way.
    fn no_unit_after(&self, above: Span, below: &str, place: Span, e: &Expr) -> KResult<()> {
        let with_unit = match &e.kind {
            ExprKind::Qty(..) | ExprKind::Percent(_) => true,
            ExprKind::Num(n) => Num::parse_literal(below).is_some_and(|b| b != *n),
            _ => false,
        };
        if !with_unit {
            return Ok(());
        }
        let text = |span| self.source_text(span).unwrap_or_default();
        let unit = text(Span::new(
            place.file,
            place.end as usize,
            e.span.end as usize,
        ));
        let (a, b) = (text(above), text(place));
        let mistake = syntax(
            above.to(e.span),
            t!("'{}' can be read in two ways", text(above.to(e.span))),
        );
        Err(mistake.hint(t!(
            "write {} or {}",
            format!("{}{} / {}", a, unit, b),
            format!("{} / ({}{})", a, b, unit)
        )))
    }

    fn unary(&mut self) -> KResult<Expr> {
        match self.peek() {
            Tok::Minus => {
                let start = self.advance().span;
                let inner = self.unary()?;
                let span = start.to(inner.span);
                Ok(Expr {
                    kind: ExprKind::Neg(Box::new(inner)),
                    span,
                })
            }
            Tok::Plus => {
                self.advance();
                self.unary()
            }
            _ => self.power(),
        }
    }

    fn power(&mut self) -> KResult<Expr> {
        let base = self.postfix()?;
        if self.at(&Tok::Caret) {
            let after_unit = matches!(base.kind, ExprKind::Qty(..))
                && !matches!(self.prev_tok(), Tok::RParen | Tok::CurNum(..));
            self.advance();
            let exp = self.unary()?;
            if after_unit {
                // 3 m ^ x and 3 m² ^ 2
                let text = |span| self.source_text(span).unwrap_or_default();
                let all = base.span.to(exp.span);
                let meant = format!("({}) ^ {}", text(base.span), text(exp.span));
                let mistake = syntax(all, t!("'{}' can be read in two ways", text(all)));
                return Err(mistake.hint(t!("did you mean '{}'?", meant)));
            }
            let span = base.span.to(exp.span);
            return Ok(Expr {
                kind: ExprKind::Bin(BinOp::Pow, Box::new(base), Box::new(exp)),
                span,
            });
        }
        Ok(base)
    }

    fn postfix(&mut self) -> KResult<Expr> {
        let mut e = self.primary()?;
        loop {
            match self.peek() {
                Tok::LParen => {
                    self.advance();
                    let args = self.args(Tok::RParen)?;
                    let span = e.span.to(self.prev_span());
                    e = Expr {
                        kind: ExprKind::Call(Box::new(e), args),
                        span,
                    };
                }
                Tok::LBracket => {
                    self.advance();
                    let idx = self.expr()?;
                    self.expect(Tok::RBracket, "]")?;
                    let span = e.span.to(self.prev_span());
                    e = Expr {
                        kind: ExprKind::Index(Box::new(e), Box::new(idx)),
                        span,
                    };
                }
                Tok::Dot => {
                    self.advance();
                    let name: Rc<str> = match self.peek().clone() {
                        Tok::Ident(s) => {
                            self.advance();
                            Rc::from(s.as_str())
                        }
                        Tok::Kw(_) => {
                            let sp = self.advance().span;
                            Rc::from(self.source_text(sp).unwrap_or_default().as_str())
                        }
                        _ => return Err(self.unexpected(&t!("a name"))),
                    };
                    if self.at(&Tok::LParen) {
                        self.advance();
                        let args = self.args(Tok::RParen)?;
                        let span = e.span.to(self.prev_span());
                        e = Expr {
                            kind: ExprKind::Method(Box::new(e), name, args),
                            span,
                        };
                    } else {
                        let span = e.span.to(self.prev_span());
                        e = Expr {
                            kind: ExprKind::Field(Box::new(e), name),
                            span,
                        };
                    }
                }
                // 人 の 名前, リスト の 長さ: the same as 人.名前, リスト.長さ
                Tok::Ident(w)
                    if w == "の"
                        && matches!(self.peek_at(1), Tok::Ident(_))
                        && !matches!(self.peek_at(2), Tok::LParen) =>
                {
                    self.advance();
                    let (name, member) = self.ident(|| t!("a name"))?;
                    let span = e.span.to(self.prev_span());
                    self.info.possessives.push(Possessive {
                        start: span.start as usize,
                        end: span.end as usize,
                        left: e.span,
                        member,
                    });
                    e = Expr {
                        kind: ExprKind::Field(Box::new(e), name),
                        span,
                    };
                }
                Tok::Percent => {
                    let pct = self.advance();
                    // `7 % 3` (remainder in other languages) would silently mean 7% then 3.
                    let next = self.token_at(0);
                    if next.spaced && matches!(next.tok, Tok::Num(_) | Tok::Ident(_) | Tok::LParen)
                    {
                        return Err(syntax(pct.span, t!("% means percent here")).hint(t!(
                            "for the remainder of a division write 7 {} 3 (which is 1)",
                            keywords::kw(Kw::Mod)
                        )));
                    }
                    let span = e.span.to(self.prev_span());
                    self.note_unit("%");
                    e = Expr {
                        kind: ExprKind::Percent(Box::new(e)),
                        span,
                    };
                }
                Tok::Newline => {
                    // Method chains may continue on the next line: `xs\n  .map(f)`
                    let mut k = 0;
                    while matches!(self.peek_at(k), Tok::Newline) {
                        k += 1;
                    }
                    if matches!(self.peek_at(k), Tok::Dot) {
                        self.skip_newlines();
                        continue;
                    }
                    break;
                }
                _ => break,
            }
        }
        Ok(e)
    }

    fn args(&mut self, close: Tok) -> KResult<Vec<Expr>> {
        let mut args = Vec::new();
        let mut named: Vec<Rc<str>> = Vec::new();
        let mut commas = Vec::new();
        self.skip_newlines();
        while !self.at(&close) {
            // `name: value` passes an argument by its name (calls only).
            if close == Tok::RParen
                && matches!(self.peek(), Tok::Ident(_))
                && matches!(self.peek_at(1), Tok::Colon)
            {
                let start = self.span();
                let (name, sp) = self.ident(|| t!("a name"))?;
                self.advance();
                self.skip_newlines();
                let value = self.expr()?;
                if named.contains(&name) {
                    return Err(syntax(sp, t!("'{}' is given twice", name)));
                }
                named.push(name.clone());
                args.push(Expr {
                    kind: ExprKind::Named(name, Box::new(value)),
                    span: start.to(self.prev_span()),
                });
            } else {
                let e = self.expr()?;
                if !named.is_empty() {
                    return Err(syntax(
                        e.span,
                        t!("arguments given by name (name: value) must come last"),
                    ));
                }
                args.push(e);
            }
            self.skip_newlines();
            if !self.eat(&Tok::Comma) {
                break;
            }
            commas.push(self.pos - 1);
            self.skip_newlines();
        }
        self.skip_newlines();
        let what = if close == Tok::RParen { ")" } else { "]" };
        self.expect(close, what)?;
        self.check_commas(&commas)?;
        Ok(args)
    }

    fn looks_like_lambda_params(&self) -> bool {
        // At `(`: find the matching `)` and check for `=>` after it.
        let mut depth = 0usize;
        let mut k = 0;
        loop {
            match self.peek_at(k) {
                Tok::LParen => depth += 1,
                Tok::RParen => {
                    depth -= 1;
                    if depth == 0 {
                        return matches!(self.peek_at(k + 1), Tok::FatArrow);
                    }
                }
                Tok::Eof => return false,
                _ => {}
            }
            k += 1;
        }
    }

    fn lambda(
        &mut self,
        start: Span,
        params: Vec<Rc<str>>,
        defaults: Vec<Option<Expr>>,
    ) -> KResult<Expr> {
        let body = self.fn_body()?;
        let span = start.to(self.prev_span());
        Ok(Expr {
            kind: ExprKind::Lambda(Rc::new(FnDef {
                name: None,
                params,
                defaults,
                body,
                span,
            })),
            span,
        })
    }

    /// `$-5` and `$x`: a money sign stands before the digits of a number.
    fn no_number_after(&self, sign: &str) -> KError {
        let mistake = self.unexpected(&t!("a number"));
        let meant = match (self.peek(), self.peek_at(1)) {
            (Tok::Minus, Tok::Num(n)) => format!("-{}{}", sign, n),
            (Tok::Ident(x), _) => format!("{} * {}1", x, sign),
            _ => return mistake,
        };
        mistake.hint(t!("did you mean '{}'?", meant))
    }

    fn primary(&mut self) -> KResult<Expr> {
        let start = self.span();
        match self.peek().clone() {
            Tok::Num(text) => {
                self.advance();
                self.number_literal(&text, None, start)
            }
            Tok::CurNum(sym, text) => {
                self.advance();
                self.number_literal(&text, Some(sym), start)
            }
            Tok::Str(pieces) => {
                self.advance();
                self.string_literal(pieces, start)
            }
            Tok::Ident(sign) if crate::lexer::MONEY_SIGNS.contains(&sign.as_str()) => {
                self.advance();
                Err(self.no_number_after(&sign))
            }
            Tok::Ident(name) => {
                self.advance();
                if self.at(&Tok::FatArrow) && !self.in_pattern {
                    return self.lambda(start, vec![Rc::from(name.as_str())], vec![None]);
                }
                if name.contains('の') && !self.is_name(&name) && !is_quoted(start) {
                    if let Some(e) = self.possessive(&name, start) {
                        return Ok(e);
                    }
                }
                Ok(Expr {
                    kind: ExprKind::Ident(Rc::from(name.as_str())),
                    span: start,
                })
            }
            Tok::Kw(Kw::True) => {
                self.advance();
                Ok(Expr {
                    kind: ExprKind::Bool(true),
                    span: start,
                })
            }
            Tok::Kw(Kw::False) => {
                self.advance();
                Ok(Expr {
                    kind: ExprKind::Bool(false),
                    span: start,
                })
            }
            Tok::Kw(Kw::Nil) => {
                self.advance();
                Ok(Expr {
                    kind: ExprKind::Nil,
                    span: start,
                })
            }
            Tok::Kw(Kw::Fn) => {
                self.advance();
                let (params, defaults) = self.params()?;
                self.lambda(start, params, defaults)
            }
            Tok::Kw(Kw::SelfRef) => {
                self.advance();
                if self.method_depth == 0 {
                    let word = self.source_text(start).unwrap_or_default();
                    return Err(syntax(
                        start,
                        t!("'{}' can only be used inside a method of a class", word),
                    ));
                }
                Ok(Expr {
                    kind: ExprKind::SelfRef,
                    span: start,
                })
            }
            Tok::Kw(Kw::Match) => {
                self.advance();
                self.match_rest(start)
            }
            Tok::LParen => {
                if !self.in_pattern && self.looks_like_lambda_params() {
                    let (params, defaults) = self.params()?;
                    return self.lambda(start, params, defaults);
                }
                self.advance();
                self.skip_newlines();
                let mut e = self.expr()?;
                self.skip_newlines();
                self.expect(Tok::RParen, ")")?;
                e.span = start.to(self.prev_span());
                Ok(e)
            }
            Tok::LBracket => {
                self.advance();
                let items = self.args(Tok::RBracket)?;
                Ok(Expr {
                    kind: ExprKind::List(items),
                    span: start.to(self.prev_span()),
                })
            }
            Tok::LBrace => self.map_literal(),
            _ => Err(self.unexpected(&t!("a value (number, string, name, …)"))),
        }
    }

    fn map_literal(&mut self) -> KResult<Expr> {
        let start = self.span();
        self.advance();
        let mut entries: Vec<(Rc<str>, Expr)> = Vec::new();
        self.skip_newlines();
        while !self.at(&Tok::RBrace) {
            let key: Rc<str> = match self.peek().clone() {
                Tok::Ident(s) => Rc::from(s.as_str()),
                // As with m[0x10], a number stands for its text: "16".
                Tok::Num(s) => match Num::parse_literal(&s) {
                    Some(n) => Rc::from(n.to_string()),
                    None => {
                        let message = t!("'{}' is not a valid number", s);
                        return Err(syntax(self.span(), message));
                    }
                },
                Tok::Str(p) => Rc::from(plain_string(&p).as_str()),
                Tok::Kw(_) => Rc::from(self.source_text(self.span()).unwrap_or_default().as_str()),
                _ => return Err(self.unexpected(&t!("a key"))),
            };
            self.advance();
            // {price: 1,500}
            if !self.at(&Tok::Colon) && self.pos > 1 {
                if let Some(e) = self.comma_in_number(self.pos - 2) {
                    return Err(e);
                }
            }
            self.expect(Tok::Colon, ":")?;
            self.skip_newlines();
            let v = self.expr()?;
            entries.push((key, v));
            self.skip_newlines();
            if !self.eat(&Tok::Comma) {
                break;
            }
            self.skip_newlines();
        }
        self.skip_newlines();
        self.expect(Tok::RBrace, "}")?;
        Ok(Expr {
            kind: ExprKind::Map(entries),
            span: start.to(self.prev_span()),
        })
    }

    fn string_literal(&mut self, pieces: Vec<StrPiece>, span: Span) -> KResult<Expr> {
        if pieces.iter().all(|p| matches!(p, StrPiece::Lit(_))) {
            return Ok(Expr {
                kind: ExprKind::Str(Rc::from(plain_string(&pieces).as_str())),
                span,
            });
        }
        let mut parts = Vec::new();
        for p in pieces {
            match p {
                StrPiece::Lit(s) => parts.push(Part::Lit(Rc::from(s.as_str()))),
                StrPiece::Code(code, off) => {
                    if code.trim().is_empty() {
                        return Err(syntax(
                            Span::new(self.file, off - 1, off + 1),
                            t!("empty {{ }} in a string"),
                        )
                        .hint(t!("to write a literal {{, use \\{{")));
                    }
                    // `"{" + "}"` reads as one string whose { } holds `" + "`:
                    // when the code starts with a quote and is not a real
                    // expression, the { was most likely meant literally.
                    let quoted = code.trim_start().starts_with(['"', '\'', '「', '『']);
                    let toks = split_wo(lex(&code, self.file, off, self.kw)?, &self.own, self.kw);
                    let mut sub = Parser::new(toks, self.file, self.kw);
                    sub.own = self.own.clone();
                    sub.fn_depth = self.fn_depth;
                    sub.method_depth = self.method_depth;
                    sub.skip_newlines();
                    let e = match sub.expr() {
                        Ok(e) => e,
                        Err(_) if quoted => return Err(self.literal_brace(off)),
                        Err(err) => return Err(err),
                    };
                    sub.skip_newlines();
                    if !sub.at(&Tok::Eof) {
                        if quoted {
                            return Err(self.literal_brace(off));
                        }
                        return Err(sub.unexpected("}"));
                    }
                    if quoted && matches!(e.kind, ExprKind::Str(_)) {
                        return Err(self.literal_brace(off));
                    }
                    self.info.units.extend(sub.info.units);
                    self.info.unit_words.extend(sub.info.unit_words);
                    self.info.postfix.extend(sub.info.postfix);
                    self.info.kw_override.extend(sub.info.kw_override);
                    self.info.bodies.extend(sub.info.bodies);
                    self.info.returns.extend(sub.info.returns);
                    self.info.sentences.extend(sub.info.sentences);
                    self.info.commands.extend(sub.info.commands);
                    self.info.possessives.extend(sub.info.possessives);
                    parts.push(Part::Expr(e));
                }
            }
        }
        Ok(Expr {
            kind: ExprKind::Interp(parts),
            span,
        })
    }

    /// The error for a `{` in a string that was surely meant as a character.
    fn literal_brace(&self, off: usize) -> KError {
        syntax(
            Span::new(self.file, off - 1, off),
            t!("a {{ inside a string starts an expression"),
        )
        .hint(t!("to write a literal {{, use \\{{ or {{{{"))
    }

    fn note_unit(&mut self, name: &str) {
        if !self.info.units.iter().any(|u| u == name) {
            self.info.units.push(name.to_string());
        }
    }

    /// One unit name (+ optional `^n`) → (factor for the value, unit term).
    fn unit_atom(&mut self) -> KResult<(Ratio, Option<(Rc<UnitDef>, i32)>)> {
        let name = match self.peek().clone() {
            Tok::Ident(s) => {
                let place = self.advance().span.start;
                self.info.unit_words.push(place);
                s
            }
            Tok::Kw(Kw::In) => {
                let e = self.unexpected(&t!("a unit"));
                return Err(e.hint(t!("for inches write {}", "inch")));
            }
            _ => return Err(self.unexpected(&t!("a unit"))),
        };
        let found = units::resolve(&name);
        let mut power = 1i32;
        // The ^ of 3 m^2 belongs to the unit, whatever the spaces around it. A
        // number word is no unit (3万^2), and m² has its power already.
        let minus = usize::from(*self.peek_at(1) == Tok::Minus);
        if let (Tok::Caret, Tok::Num(n), Resolved::Unit(_, _, 1)) =
            (self.peek(), self.peek_at(1 + minus).clone(), &found)
        {
            self.pos += 2 + minus;
            power = n
                .parse()
                .map_err(|_| syntax(self.prev_span(), t!("unit powers must be integers")))?;
            if minus > 0 {
                power = -power;
            }
        }
        self.note_unit(&name);
        Ok(match found {
            Resolved::Factor(f) => (f.pow(power as i64).unwrap_or_else(Ratio::one), None),
            Resolved::Unit(f, def, p) => {
                if f != Ratio::one() {
                    if p == 1 && power == 1 && def.kind != Kind::Temperature {
                        (Ratio::one(), Some((units::scaled(&name, &f, &def), 1)))
                    } else {
                        (
                            f.pow(power as i64).unwrap_or_else(Ratio::one),
                            Some((def, p * power)),
                        )
                    }
                } else {
                    (Ratio::one(), Some((def, p * power)))
                }
            }
        })
    }

    /// Is the next token a unit name that belongs to the number just read?
    fn unit_follows(&self) -> bool {
        match self.peek() {
            // In the patterns of a `match`, `10℃ =>` ends with a unit.
            Tok::Ident(_) if self.in_pattern && matches!(self.peek_at(1), Tok::FatArrow) => true,
            // 5 と 表示する, 3 に: particles, not units
            Tok::Ident(w)
                if (natural::particle(w).is_some() || natural::HELPERS.contains(&w.as_str()))
                    && !is_quoted(self.span()) =>
            {
                false
            }
            Tok::Ident(w) if !units::is_known(w) && self.particle_at(0).is_some() => false,
            Tok::Ident(_) => !matches!(
                self.peek_at(1),
                Tok::LParen
                    | Tok::Assign
                    | Tok::FatArrow
                    | Tok::Colon
                    | Tok::PlusAssign
                    | Tok::MinusAssign
            ),
            _ => false,
        }
    }

    fn adjacent_unit_op(&self) -> Option<i32> {
        let sign = match self.peek() {
            Tok::Slash => -1,
            Tok::Star => 1,
            _ => return None,
        };
        let op = self.token_at(0);
        let next = self.token_at(1);
        if !op.spaced && !next.spaced && matches!(next.tok, Tok::Ident(_)) {
            Some(sign)
        } else {
            None
        }
    }

    fn build_unit(
        &mut self,
        first: Option<(Ratio, Option<(Rc<UnitDef>, i32)>)>,
    ) -> KResult<(Ratio, Option<Unit>)> {
        let mut factor = Ratio::one();
        let mut acc = Unit { terms: Vec::new() };
        let add = |acc: &mut Unit,
                   factor: &mut Ratio,
                   (f, term): (Ratio, Option<(Rc<UnitDef>, i32)>),
                   sign: i32| {
            *factor = if sign > 0 {
                factor.mul(&f)
            } else {
                factor.div(&f).unwrap()
            };
            if let Some((def, p)) = term {
                let (u, k) = units::combine(
                    acc,
                    &Unit {
                        terms: vec![(def, p)],
                    },
                    sign,
                );
                *factor = factor.mul(&k);
                *acc = u.unwrap_or(Unit { terms: Vec::new() });
            }
        };
        if let Some(a) = first {
            add(&mut acc, &mut factor, a, 1);
        }
        while let Some(sign) = self.adjacent_unit_op() {
            self.advance();
            let a = self.unit_atom()?;
            add(&mut acc, &mut factor, a, sign);
        }
        Ok((
            factor,
            if acc.terms.is_empty() {
                None
            } else {
                Some(acc)
            },
        ))
    }

    /// `1時間30分`, `3万5000円`, `1 h 30 min`: an amount in several parts.
    fn amount_in_parts(&mut self, first: &str) -> Option<(Num, Option<(Rc<UnitDef>, i32)>)> {
        let is_plain = |c: char| c.is_ascii_digit() || c == '.' || c == '_';
        let read = |text: &str| Num::parse_literal(text).filter(|_| text.chars().all(is_plain));
        let here = self.pos;
        let mut parts: Vec<(Num, String)> = Vec::new();
        let mut places = Vec::new();
        let mut ends = vec![here];
        let mut number = read(first)?;
        loop {
            let word = match self.peek().clone() {
                Tok::Ident(w) if self.unit_follows() => w,
                _ => String::new(),
            };
            let last = word.is_empty();
            if !last {
                places.push(self.advance().span.start);
            }
            parts.push((number, word));
            ends.push(self.pos);
            let (end, next) = (self.prev_span(), self.span());
            let gap = Span::new(end.file, end.end as usize, next.start as usize);
            let on_line = self.source_text(gap).is_some_and(|s| !s.contains('\n'));
            number = match self.peek().clone() {
                Tok::Num(text) if on_line && !last => match read(&text) {
                    Some(n) => n,
                    None => break,
                },
                _ => break,
            };
            self.advance();
        }
        let (value, unit, count) = units::amount(&parts);
        if count == 1 {
            self.pos = here;
            return None;
        }
        self.pos = ends[count];
        for ((_, word), place) in parts[..count].iter().zip(places) {
            if !word.is_empty() {
                self.note_unit(word);
                self.info.unit_words.push(place);
            }
        }
        Some((value, unit))
    }

    fn number_literal(&mut self, text: &str, prefix: Option<String>, start: Span) -> KResult<Expr> {
        let mut value = Num::parse_literal(text)
            .ok_or_else(|| syntax(start, t!("'{}' is not a valid number", text)))?;
        let mut amount = None;
        if prefix.is_none() && self.unit_follows() {
            amount = self.amount_in_parts(text);
        }
        let first = match prefix {
            Some(sym) => {
                self.note_unit(&sym);
                let (mut f, unit) = match units::resolve(&sym) {
                    Resolved::Unit(_, def, p) => (Ratio::one(), Some((def, p))),
                    Resolved::Factor(f) => (f, None),
                };
                // `$2.5 million`: a scale word after an amount of money.
                while let Tok::Ident(w) = self.peek().clone() {
                    if !matches!(
                        w.as_str(),
                        "hundred" | "thousand" | "million" | "billion" | "trillion"
                    ) {
                        break;
                    }
                    if let Resolved::Factor(k) = units::resolve(&w) {
                        f = f.mul(&k);
                    }
                    let place = self.advance().span.start;
                    self.info.unit_words.push(place);
                }
                Some((f, unit))
            }
            None if amount.is_some() => {
                let (total, unit) = amount.unwrap();
                value = total;
                Some((Ratio::one(), unit))
            }
            None if self.unit_follows() => Some(self.unit_atom()?),
            None => None,
        };
        if first.is_none() {
            return Ok(Expr {
                kind: ExprKind::Num(value),
                span: start,
            });
        }
        let (factor, unit) = self.build_unit(first)?;
        let value = value.mul_ratio(&factor);
        let span = start.to(self.prev_span());
        Ok(match unit {
            Some(u) => Expr {
                kind: ExprKind::Qty(value, Rc::new(u)),
                span,
            },
            None => Expr {
                kind: ExprKind::Num(value),
                span,
            },
        })
    }

    fn unit_target(&mut self) -> KResult<Rc<Unit>> {
        if self.eat(&Tok::Percent) {
            self.note_unit("%");
            return Ok(Rc::new(units::percent()));
        }
        let start = self.span();
        let mut factor = Ratio::one();
        let mut acc = Unit { terms: Vec::new() };
        let mut sign = 1;
        loop {
            let (f, term) = self.unit_atom()?;
            factor = if sign > 0 {
                factor.mul(&f)
            } else {
                factor.div(&f).unwrap()
            };
            if let Some((def, p)) = term {
                let (u, k) = units::combine(
                    &acc,
                    &Unit {
                        terms: vec![(def, p)],
                    },
                    sign,
                );
                factor = factor.mul(&k);
                acc = u.unwrap_or(Unit { terms: Vec::new() });
            }
            sign = match self.peek() {
                Tok::Slash => -1,
                Tok::Star => 1,
                _ => break,
            };
            self.advance();
        }
        if factor != Ratio::one() {
            return Err(syntax(
                start.to(self.prev_span()),
                t!("convert to a unit (a number word alone is not a unit)"),
            ));
        }
        Ok(Rc::new(acc))
    }
}

/// Join literal pieces of a string token (interpolations become empty).
pub fn plain_string(pieces: &[StrPiece]) -> String {
    let mut s = String::new();
    for p in pieces {
        if let StrPiece::Lit(l) = p {
            s.push_str(l);
        }
    }
    s
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(src: &str) -> Program {
        let f = crate::diag::add_source("test", src);
        parse_program(src, f).unwrap_or_else(|e| panic!("{}", crate::diag::render(&e)))
    }

    #[test]
    fn statements_parse() {
        let p = parse("x = 1\nlet y = x + 2 * 3\nfn f(a, b) { return a + b }\nprint(f(x, y))");
        assert_eq!(p.stmts.len(), 4);
    }

    #[test]
    fn japanese_postfix_forms() {
        let p = parse("関数 f(x) {\n  x * 2 を 返す\n}\n点 = 80\n点 >= 60 なら { 表示(「合格」) } でなければ { 表示(「残念」) }\n3回 繰り返す { 表示(1) }\n点 > 0 の間 { 点 -= 50 }");
        assert!(matches!(p.stmts[2].kind, StmtKind::If { .. }));
        assert!(matches!(p.stmts[3].kind, StmtKind::Repeat { .. }));
        assert!(matches!(p.stmts[4].kind, StmtKind::While { .. }));
        assert_eq!(p.info.postfix.len(), 4);
    }

    #[test]
    fn habits_from_other_languages_are_explained() {
        for (src, needle) in [
            ("x = 7 % 3", "mod"),
            ("x = 7 // 2", "floor"),
            ("// a comment", "#"),
            ("1日 = 5", "start with a digit"),
            ("x = \"{\" + \"}\"", "\\{ or {{"),
            ("x = \"{\" + \"a\" + \"}\"", "\\{ or {{"),
        ] {
            let f = crate::diag::add_source("test", src);
            let e = parse_program(src, f).expect_err(src);
            let text = crate::diag::render(&e);
            assert!(text.contains(needle), "{}: {}", src, text);
        }
        // A scale word after an amount of money.
        match &parse("x = $2.5 million").stmts[0].kind {
            StmtKind::Assign { value, .. } => match &value.kind {
                ExprKind::Qty(n, u) => {
                    assert_eq!(n.to_string(), "2500000");
                    assert_eq!(u.display(), "$");
                }
                k => panic!("{:?}", k),
            },
            _ => panic!(),
        }
        // A percent sign followed by an operator is still a percentage.
        parse("x = 20% * 3\ny = 5% + 1%");
    }

    #[test]
    fn units_in_literals() {
        let p = parse("a = 31円/kWh\nb = 3万円\nc = 100 km/h -> m/s");
        match &p.stmts[0].kind {
            StmtKind::Assign { value, .. } => match &value.kind {
                ExprKind::Qty(n, u) => {
                    assert_eq!(n.to_string(), "31");
                    assert_eq!(u.display(), "円/kWh");
                }
                k => panic!("{:?}", k),
            },
            _ => panic!(),
        }
        match &p.stmts[1].kind {
            StmtKind::Assign { value, .. } => match &value.kind {
                ExprKind::Qty(n, u) => {
                    assert_eq!(n.to_string(), "3");
                    assert_eq!(u.display(), "万円");
                }
                k => panic!("{:?}", k),
            },
            _ => panic!(),
        }
    }
}
