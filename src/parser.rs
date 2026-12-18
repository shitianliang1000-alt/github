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
use crate::num::{Num, Ratio};
use crate::units::{self, Kind, Resolved, Unit, UnitDef};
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
    /// not a function.
    no_lambda: bool,
}

/// Parse a whole source file.
pub fn parse_program(src: &str, file: u32) -> KResult<Program> {
    let lang = crate::check::main_language(src);
    if let Some(l) = lang {
        crate::diag::set_code_lang(l);
    }
    let kw = KeywordSet::for_source(src);
    let toks = lex(src, file, 0, &kw)?;
    let mut p = Parser::new(toks, file, &kw);
    let stmts = p.program()?;
    Ok(Program {
        stmts,
        file,
        info: p.info,
        langs: kw.langs.clone(),
        lang,
    })
}

fn syntax(span: Span, message: String) -> KError {
    KError::new(ErrorKind::Syntax, Some(span), message)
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
            no_lambda: false,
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
                let saved = self.no_lambda;
                self.no_lambda = true;
                let mut ps = Vec::new();
                let r = loop {
                    match self.expr() {
                        Ok(p) => ps.push(p),
                        Err(e) => break Err(e),
                    }
                    if !self.eat(&Tok::Comma) {
                        break Ok(());
                    }
                    self.skip_newlines();
                };
                self.no_lambda = saved;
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
                let e = self.expr()?;
                let span = e.span;
                vec![Stmt {
                    kind: StmtKind::Expr(e),
                    span,
                }]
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
            other => {
                let d = self.source_text(t.span).unwrap_or_else(|| other.describe());
                syntax(t.span, t!("unexpected '{}' (expected {})", d, expected))
            }
        }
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
                Err(syntax(
                    sp,
                    t!("'{}' is a keyword and cannot be used as a name", word),
                )
                .hint(t!("choose a different name")))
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
        self.advance();
        let right = self.add_expr()?;
        let span = left.span.to(right.span);
        Ok(Expr {
            kind: ExprKind::Range(Box::new(left), Box::new(right), inclusive),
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
            self.advance();
            self.skip_newlines();
            let right = self.unary()?;
            let span = left.span.to(right.span);
            left = Expr {
                kind: ExprKind::Bin(op, Box::new(left), Box::new(right)),
                span,
            };
        }
        Ok(left)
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
            self.advance();
            let exp = self.unary()?;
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
            self.skip_newlines();
        }
        self.skip_newlines();
        let what = if close == Tok::RParen { ")" } else { "]" };
        self.expect(close, what)?;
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
            Tok::Ident(name) => {
                self.advance();
                if self.at(&Tok::FatArrow) && !self.no_lambda {
                    return self.lambda(start, vec![Rc::from(name.as_str())], vec![None]);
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
                if !self.no_lambda && self.looks_like_lambda_params() {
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
                Tok::Num(s) => Rc::from(s.as_str()),
                Tok::Str(p) => Rc::from(plain_string(&p).as_str()),
                Tok::Kw(_) => Rc::from(self.source_text(self.span()).unwrap_or_default().as_str()),
                _ => return Err(self.unexpected(&t!("a key"))),
            };
            self.advance();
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
                    let toks = lex(&code, self.file, off, self.kw)?;
                    let mut sub = Parser::new(toks, self.file, self.kw);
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
                    self.info.postfix.extend(sub.info.postfix);
                    self.info.kw_override.extend(sub.info.kw_override);
                    self.info.bodies.extend(sub.info.bodies);
                    self.info.returns.extend(sub.info.returns);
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
                self.advance();
                s
            }
            _ => return Err(self.unexpected(&t!("a unit"))),
        };
        let mut power = 1i32;
        if self.at(&Tok::Caret) && !self.token_at(0).spaced {
            self.advance();
            let neg = self.eat(&Tok::Minus);
            match self.peek().clone() {
                Tok::Num(n) => {
                    self.advance();
                    power = n.parse().map_err(|_| {
                        syntax(self.prev_span(), t!("unit powers must be integers"))
                    })?;
                    if neg {
                        power = -power;
                    }
                }
                _ => return Err(self.unexpected(&t!("an exponent"))),
            }
        }
        self.note_unit(&name);
        Ok(match units::resolve(&name) {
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
            Tok::Ident(_) if self.no_lambda && matches!(self.peek_at(1), Tok::FatArrow) => true,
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

    fn number_literal(&mut self, text: &str, prefix: Option<String>, start: Span) -> KResult<Expr> {
        let value = Num::parse_literal(text)
            .ok_or_else(|| syntax(start, t!("'{}' is not a valid number", text)))?;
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
                    self.advance();
                }
                Some((f, unit))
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
