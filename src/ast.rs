//! The syntax tree.

use crate::diag::Span;
use crate::keywords::Kw;
use crate::num::Num;
use crate::units::Unit;
use std::rc::Rc;

#[derive(Debug, Clone)]
pub struct Expr {
    pub kind: ExprKind,
    pub span: Span,
}

#[derive(Debug, Clone)]
pub enum ExprKind {
    Num(Num),
    /// A number with a unit: `5 km`, `3万円`, `$12`.
    Qty(Num, Rc<Unit>),
    Str(Rc<str>),
    /// `"合計 {x} 円"`
    Interp(Vec<Part>),
    Bool(bool),
    Nil,
    Ident(Rc<str>),
    List(Vec<Expr>),
    Map(Vec<(Rc<str>, Expr)>),
    Neg(Box<Expr>),
    Not(Box<Expr>),
    Bin(BinOp, Box<Expr>, Box<Expr>),
    /// Chained comparison: `0 <= x < 10`.
    Cmp(Box<Expr>, Vec<(CmpOp, Expr)>),
    And(Box<Expr>, Box<Expr>),
    Or(Box<Expr>, Box<Expr>),
    /// `a..b` (inclusive) or `a..<b` (exclusive).
    Range(Box<Expr>, Box<Expr>, bool),
    /// `x -> km`, `x to %`. An empty unit converts to a plain number.
    Convert(Box<Expr>, Rc<Unit>),
    /// `10%`
    Percent(Box<Expr>),
    Call(Box<Expr>, Vec<Expr>),
    Index(Box<Expr>, Box<Expr>),
    /// `a.name` — a map field, or `name(a)` when `a` has no such field.
    Field(Box<Expr>, Rc<str>),
    /// `a.f(x)` — a map's function field, or `f(a, x)`.
    Method(Box<Expr>, Rc<str>, Vec<Expr>),
    Lambda(Rc<FnDef>),
}

#[derive(Debug, Clone)]
pub enum Part {
    Lit(Rc<str>),
    Expr(Expr),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BinOp {
    Add,
    Sub,
    Mul,
    Div,
    Mod,
    Pow,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CmpOp {
    Eq,
    Ne,
    Lt,
    Le,
    Gt,
    Ge,
    In,
}

impl CmpOp {
    pub fn symbol(self) -> &'static str {
        match self {
            CmpOp::Eq => "==",
            CmpOp::Ne => "!=",
            CmpOp::Lt => "<",
            CmpOp::Le => "<=",
            CmpOp::Gt => ">",
            CmpOp::Ge => ">=",
            CmpOp::In => "in",
        }
    }
}

#[derive(Debug)]
pub struct FnDef {
    pub name: Option<Rc<str>>,
    pub params: Vec<Rc<str>>,
    pub body: Vec<Stmt>,
    pub span: Span,
}

#[derive(Debug, Clone)]
pub struct Stmt {
    pub kind: StmtKind,
    pub span: Span,
}

#[derive(Debug, Clone)]
pub enum StmtKind {
    /// `let x = …` (constant) or `var x = …`.
    Let {
        name: Rc<str>,
        value: Expr,
        constant: bool,
    },
    /// `x = …`, `x += …`, `a[i] = …`, `m.k = …`
    Assign {
        target: Expr,
        op: Option<BinOp>,
        value: Expr,
    },
    Expr(Expr),
    Fn(Rc<FnDef>),
    Return(Option<Expr>),
    If {
        cond: Expr,
        then: Vec<Stmt>,
        els: Option<Vec<Stmt>>,
    },
    While {
        cond: Expr,
        body: Vec<Stmt>,
    },
    /// `repeat 3 { }`, `repeat { }` (forever), or `repeat cond { }` (while).
    Repeat {
        count: Option<Expr>,
        body: Vec<Stmt>,
    },
    For {
        var: Rc<str>,
        var2: Option<Rc<str>>,
        iter: Expr,
        body: Vec<Stmt>,
    },
    Break,
    Continue,
    Test {
        name: Rc<str>,
        body: Vec<Stmt>,
    },
    Expect(Expr),
    /// `needs files.read "./data"`
    Needs {
        cap: Rc<str>,
        arg: Option<Rc<str>>,
    },
    Try {
        body: Vec<Stmt>,
        var: Option<Rc<str>>,
        handler: Vec<Stmt>,
    },
    Throw(Expr),
    Import {
        path: Rc<str>,
        alias: Option<Rc<str>>,
    },
    Block(Vec<Stmt>),
}

/// Information the translator needs to re-order Japanese-style
/// (keyword-last) statements into keyword-first form.
#[derive(Debug, Clone)]
pub struct Postfix {
    /// Keyword to put in front.
    pub kw: Kw,
    /// Byte offset where it goes.
    pub insert_at: usize,
    /// Tokens to delete (fillers and the trailing keyword).
    pub remove: Vec<Span>,
}

#[derive(Debug, Clone, Default)]
pub struct SourceInfo {
    pub postfix: Vec<Postfix>,
    /// Keyword tokens that mean something else here (e.g. 繰り返す … の間 = while), by start offset.
    pub kw_override: Vec<(u32, Kw)>,
    /// Keyword-first `if` / `while` / `repeat` / `for` statements:
    /// (keyword start offset, offset of the body's `{`).
    pub bodies: Vec<(u32, usize)>,
    /// `return value`: (keyword start offset, end offset of the value).
    pub returns: Vec<(u32, usize)>,
    /// Unit names used in literals and conversions.
    pub units: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct Program {
    pub stmts: Vec<Stmt>,
    pub file: u32,
    pub info: SourceInfo,
    pub langs: Vec<&'static str>,
    /// The language most of its keywords and built-in names are in
    /// (None when it uses none, like `x = 1 + 2`).
    pub lang: Option<&'static str>,
}
