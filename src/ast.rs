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
    /// `name: value` among the arguments of a call: `Account(owner: "Ana")`.
    Named(Rc<str>, Box<Expr>),
    /// `self` inside a method: the object the method was called on.
    SelfRef,
    /// `match x { 1, 2 => "small", 3..9 => "medium", else => "large" }`
    Match(Box<Expr>, Vec<MatchArm>),
}

/// One arm of a `match`: the patterns before `=>` (none for `else`), and
/// what runs when one of them fits.
#[derive(Debug, Clone)]
pub struct MatchArm {
    pub patterns: Vec<Expr>,
    pub body: Vec<Stmt>,
    pub span: Span,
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
    /// The default value of each parameter (`fn f(a, b = 2)`): `None` for
    /// a parameter that must be given. Same length as `params`.
    pub defaults: Vec<Option<Expr>>,
    pub body: Vec<Stmt>,
    pub span: Span,
}

impl FnDef {
    /// `name(a, b = 2)`, the way the definition reads.
    pub fn signature(&self, name: &str) -> String {
        let params: Vec<String> = self
            .params
            .iter()
            .zip(&self.defaults)
            .map(|(p, d)| match d {
                Some(d) => match crate::diag::snippet(d.span) {
                    Some(text) => format!("{} = {}", p, text),
                    None => p.to_string(),
                },
                None => p.to_string(),
            })
            .collect();
        format!("{}({})", name, params.join(", "))
    }
}

/// One field of a class: `owner`, `balance = 0円`, or `let id` (fixed once made).
#[derive(Debug, Clone)]
pub struct FieldDef {
    pub name: Rc<str>,
    pub default: Option<Expr>,
    /// Declared with `let`: it cannot be changed after the object is made.
    pub constant: bool,
    pub span: Span,
}

/// `class Name(Parent) { fields and methods }`.
#[derive(Debug)]
pub struct ClassDef {
    pub name: Rc<str>,
    /// The class this one builds on, as written (`Account`, `tools.Account`).
    pub parent: Option<Expr>,
    pub fields: Vec<FieldDef>,
    pub methods: Vec<Rc<FnDef>>,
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
    /// `try { } catch e { } finally { }`: `catch` may be left out when
    /// `finally` is there.
    Try {
        body: Vec<Stmt>,
        var: Option<Rc<str>>,
        handler: Option<Vec<Stmt>>,
        finally: Option<Vec<Stmt>>,
    },
    Throw(Expr),
    Import {
        path: Rc<str>,
        alias: Option<Rc<str>>,
    },
    Block(Vec<Stmt>),
    Class(Rc<ClassDef>),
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
    /// The words that are read as units or number words, by start offset.
    pub unit_words: Vec<u32>,
    /// Sentence-style calls: `「こんにちは」を表示する`, `リスト に 5 を 追加する`.
    pub sentences: Vec<Sentence>,
    /// Calls written without parentheses (`print "hi"`): the end of the
    /// function's name, and the start and end of the arguments.
    pub commands: Vec<(usize, usize, usize)>,
    /// `人の名前`, `リスト の 長さ`: a thing and one of its fields or a
    /// function of it, joined with の.
    pub possessives: Vec<Possessive>,
}

/// `人の名前`, `リスト の 長さ`: the same as `人.名前`, `リスト.長さ`.
#[derive(Debug, Clone)]
pub struct Possessive {
    /// From the thing to the end of the member.
    pub start: usize,
    pub end: usize,
    /// The thing (`人`, or `人の名前` in `人の名前の長さ`).
    pub left: Span,
    /// The field or function (`名前`, `長さ`).
    pub member: Span,
}

/// A call written as a sentence: the things first, marked by particles,
/// and the function last.
#[derive(Debug, Clone)]
pub struct Sentence {
    /// From the first thing to the end of the verb and its helper words.
    pub start: usize,
    pub end: usize,
    /// The verb as written (`表示する`).
    pub verb: Span,
    /// The arguments, in the order the function takes them.
    pub args: Vec<Span>,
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
