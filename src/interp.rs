//! The evaluator: walks the syntax tree and runs it.
//!
//! Scoping is per function (like Python): `if`/loop blocks do not create
//! scopes. `x = 1` changes an existing `x` it can see, or creates a new
//! variable in the current function. `let` makes a constant; `var`
//! always declares a fresh variable in the current function.

use crate::ast::*;
use crate::caps::{CapKind, Caps};
use crate::diag::{self, ErrorKind, KError, Span};
use crate::keywords::{self, Kw};
use crate::natural;
use crate::num::Num;
use crate::ops;
use crate::parser::parse_program;
use crate::value::*;
use std::cell::RefCell;
use std::cmp::Ordering;
use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::rc::Rc;

/// Non-local exits.
pub enum Ctrl {
    Err(Box<KError>),
    /// `throw value`
    Throw(Value, Span),
    /// `exit(code)`
    Exit(i32),
    /// `return`, `break` or `continue` inside a `match` that gives a value:
    /// it travels up to the statement the `match` is part of.
    Flow(Flow),
}

impl From<KError> for Ctrl {
    fn from(e: KError) -> Ctrl {
        Ctrl::Err(Box::new(e))
    }
}

pub type R<T> = Result<T, Ctrl>;

/// Arguments given by name (`name: value`), with where each was written.
pub type Named = Vec<(Rc<str>, Value, Span)>;

pub enum Flow {
    Next,
    Break,
    Continue,
    Return(Value),
}

/// Attach a location to errors that do not have one yet.
pub trait At<T> {
    fn at(self, span: Span) -> R<T>;
}

impl<T> At<T> for Result<T, KError> {
    fn at(self, span: Span) -> R<T> {
        self.map_err(|e| Ctrl::from(e.at(span)))
    }
}

/// Deepest allowed function-call nesting.
pub const MAX_DEPTH: usize = 10_000;

/// Where `print` writes.
#[derive(Clone)]
pub enum Out {
    Stdout,
    Capture(Rc<RefCell<String>>),
    Silent,
}

pub struct TestCase {
    pub name: Rc<str>,
    pub body: Vec<Stmt>,
    pub span: Span,
}

pub struct TestResult {
    pub name: Rc<str>,
    pub span: Span,
    pub error: Option<KError>,
}

pub struct Interp {
    pub globals: Env,
    pub caps: Caps,
    /// Folder used for relative file paths and imports.
    pub base_dir: PathBuf,
    pub out: Out,
    /// Collect `test` blocks while running (test mode).
    pub collect_tests: bool,
    pub tests: Vec<TestCase>,
    /// Main spoken language of the program (for names in messages).
    pub lang: &'static str,
    depth: usize,
    /// How deeply functions may call each other.
    pub max_depth: usize,
    /// How many more blocks (loop rounds, branches, function bodies) may
    /// run, or `None` for no limit. A web page sets one, so that a loop
    /// that never ends stops with a message instead of freezing the page.
    pub step_budget: Option<u64>,
    /// Lines that `input` reads instead of the keyboard, or `None` to read
    /// the keyboard. A web page fills them from a box on the page.
    pub given_input: Option<std::collections::VecDeque<String>>,
    /// What was written after the program's name on the command line
    /// (`lang run sum.lang 3 4`): `args()` gives it to the program.
    pub args: Vec<String>,
    pub(crate) rng: u64,
    loading: Vec<PathBuf>,
    modules: HashMap<PathBuf, Value>,
}

thread_local! {
    static BUILTINS: HashMap<&'static str, &'static str> = {
        let mut m = HashMap::new();
        for row in keywords::BUILTIN_NAMES {
            for name in row.iter() {
                if !name.is_empty() {
                    m.entry(*name).or_insert(row[0]);
                }
            }
        }
        m
    };
}

/// The canonical name of a built-in function, in any language.
pub fn builtin_canonical(name: &str) -> Option<&'static str> {
    BUILTINS.with(|m| m.get(name).copied())
}

/// Every built-in name in every language (for suggestions), sorted.
pub fn all_builtin_names() -> Vec<&'static str> {
    let mut v: Vec<&'static str> = BUILTINS.with(|m| m.keys().copied().collect());
    v.sort_unstable();
    v
}

fn constant(name: &str) -> Option<Value> {
    match name {
        "pi" | "PI" | "π" | "円周率" | "圆周率" | "원주율" => {
            Some(Value::Num(Num::A(std::f64::consts::PI)))
        }
        _ => None,
    }
}

pub fn is_constant_name(name: &str) -> bool {
    constant(name).is_some()
}

fn lookup_env(env: &Env, name: &str) -> Option<Value> {
    let mut cur = env.clone();
    loop {
        let parent = {
            let s = cur.borrow();
            if let Some(b) = s.vars.get(name) {
                return Some(b.value.clone());
            }
            s.parent.clone()
        };
        {
            let p = parent?;
            cur = p
        }
    }
}

fn set_local(env: &Env, name: &Rc<str>, value: Value) {
    env.borrow_mut().vars.insert(
        name.clone(),
        Binding {
            value,
            constant: false,
        },
    );
}

fn seed() -> u64 {
    if let Ok(s) = std::env::var("LANG_SEED") {
        if let Ok(n) = s.trim().parse::<u64>() {
            return n.max(1);
        }
    }
    let t = crate::host::entropy();
    let local = 0u8;
    (t ^ ((&local as *const u8 as u64).rotate_left(32))) | 1
}

/// What a thrown value says (for messages).
pub fn thrown_message(v: &Value) -> String {
    match v {
        Value::Str(s) => s.to_string(),
        Value::Map(m) => {
            let m = m.borrow();
            match m.get("message").or_else(|| m.get("メッセージ")) {
                Some(x) => x.display(),
                None => v.repr(),
            }
        }
        other => other.repr(),
    }
}

/// Turn a non-local exit into a reportable error (or an exit code).
pub fn ctrl_to_error(c: Ctrl) -> Result<KError, i32> {
    match c {
        Ctrl::Err(e) => Ok(*e),
        Ctrl::Throw(v, span) => {
            let m = thrown_message(&v);
            Ok(KError::new(ErrorKind::Thrown, Some(span), m))
        }
        Ctrl::Exit(code) => Err(code),
        Ctrl::Flow(_) => Ok(KError::new(
            ErrorKind::Syntax,
            None,
            t!(
                "{} can only be used inside a function",
                keywords::kw(Kw::Return)
            ),
        )),
    }
}

impl Interp {
    pub fn new(caps: Caps, base_dir: PathBuf) -> Interp {
        Interp {
            globals: new_env(None),
            caps,
            base_dir,
            out: Out::Stdout,
            collect_tests: false,
            tests: Vec::new(),
            lang: "en",
            depth: 0,
            max_depth: MAX_DEPTH,
            step_budget: None,
            given_input: None,
            args: Vec::new(),
            rng: seed(),
            loading: Vec::new(),
            modules: HashMap::new(),
        }
    }

    /// Name of a builtin in the program's language, for messages.
    pub fn bname(&self, canonical: &str) -> String {
        keywords::builtin_in(canonical, self.lang).to_string()
    }

    pub fn write_out(&mut self, text: &str) {
        match &self.out {
            Out::Stdout => crate::host::write_stdout(text),
            Out::Capture(buf) => buf.borrow_mut().push_str(text),
            Out::Silent => {}
        }
    }

    // ---------- programs ----------

    /// Run a whole program; returns the value of the last expression
    /// statement (shown by the REPL).
    pub fn run_program(&mut self, prog: &Program) -> R<Value> {
        if let Some(l) = prog.lang {
            self.lang = l;
            diag::set_code_lang(l);
        }
        let env = self.globals.clone();
        self.hoist(&prog.stmts, &env);
        let mut last = Value::Nil;
        for s in &prog.stmts {
            last = Value::Nil;
            match &s.kind {
                StmtKind::Expr(e) => last = self.eval(e, &env)?,
                _ => {
                    self.exec(s, &env)?;
                }
            }
        }
        Ok(last)
    }

    /// Run the collected `test` blocks.
    pub fn run_tests(&mut self) -> Vec<TestResult> {
        let tests = std::mem::take(&mut self.tests);
        tests.into_iter().map(|t| self.run_test(t)).collect()
    }

    /// Run one `test` block in a fresh scope (globals stay visible).
    pub fn run_test(&mut self, t: TestCase) -> TestResult {
        let env = new_env(Some(self.globals.clone()));
        self.hoist(&t.body, &env);
        let error = match self.exec_block(&t.body, &env) {
            Ok(_) => None,
            Err(c) => match ctrl_to_error(c) {
                Ok(e) => Some(e),
                Err(code) => Some(KError::new(
                    ErrorKind::Test,
                    Some(t.span),
                    t!(
                        "{}({}) was called during the test",
                        self.bname("exit"),
                        code
                    ),
                )),
            },
        };
        TestResult {
            name: t.name,
            span: t.span,
            error,
        }
    }

    fn hoist(&mut self, stmts: &[Stmt], env: &Env) {
        for s in stmts {
            match &s.kind {
                StmtKind::Fn(def) => self.define_fn(def, env),
                // A class whose parent is already known is ready before the
                // program starts, like a function; the others are made when
                // their definition runs.
                StmtKind::Class(def) => {
                    let parent = match def.parent.as_ref().map(|p| &p.kind) {
                        None => Some(None),
                        Some(ExprKind::Ident(n)) => match lookup_env(env, n) {
                            Some(Value::Class(c)) => Some(Some(c)),
                            _ => None,
                        },
                        Some(_) => None,
                    };
                    if let Some(parent) = parent {
                        if let Ok(c) = make_class(def, env, parent) {
                            set_local(env, &def.name, c);
                        }
                    }
                }
                _ => {}
            }
        }
    }

    /// Run a class definition (unless it was made in advance).
    fn exec_class(&mut self, def: &Rc<ClassDef>, env: &Env) -> R<()> {
        let existing = env.borrow().vars.get(&def.name).map(|b| b.value.clone());
        if let Some(Value::Class(c)) = existing {
            if Rc::ptr_eq(&c.def, def) {
                return Ok(());
            }
        }
        let parent = match &def.parent {
            None => None,
            Some(p) => match self.eval(p, env)? {
                Value::Class(c) => Some(c),
                other => {
                    return Err(KError::new(
                        ErrorKind::Type,
                        Some(p.span),
                        t!(
                            "the parent of a class must be a class ({} is a {})",
                            diag::snippet(p.span).unwrap_or_default(),
                            other.type_name()
                        ),
                    )
                    .into())
                }
            },
        };
        let c = make_class(def, env, parent).at(def.span)?;
        set_local(env, &def.name, c);
        Ok(())
    }

    fn define_fn(&mut self, def: &Rc<FnDef>, env: &Env) {
        if let Some(name) = &def.name {
            let f = Value::Func(Rc::new(Closure {
                def: def.clone(),
                env: env.clone(),
            }));
            set_local(env, name, f);
        }
    }

    // ---------- names ----------

    pub fn lookup(&self, name: &str, env: &Env) -> Option<Value> {
        if let Some(v) = lookup_env(env, name) {
            return Some(v);
        }
        if let Some(c) = builtin_canonical(name) {
            return Some(Value::Builtin(c));
        }
        constant(name)
    }

    /// Look up a name used as a function. A word that is not a name may
    /// still be one in other words or with a verb ending: `show` and
    /// `見せる` are `print`, `表示して` is `表示`, `挨拶する` is the
    /// program's own `挨拶`.
    pub fn lookup_fn(&self, name: &str, env: &Env) -> Option<Value> {
        if let Some(v) = self.lookup(name, env) {
            return Some(v);
        }
        let reading = natural::resolve(name, &|n| lookup_env(env, n).is_some())?;
        match reading.target {
            natural::Target::Builtin(c) => Some(Value::Builtin(c)),
            natural::Target::Own(n) => lookup_env(env, &n),
        }
    }

    fn visible_names(&self, env: &Env) -> Vec<String> {
        let mut names = Vec::new();
        let mut cur = Some(env.clone());
        while let Some(e) = cur {
            let s = e.borrow();
            names.extend(s.vars.keys().map(|k| k.to_string()));
            cur = s.parent.clone();
        }
        names.extend(all_builtin_names().into_iter().map(String::from));
        names
    }

    pub fn undefined(&self, name: &str, env: &Env, span: Span, as_fn: bool) -> KError {
        let message = if as_fn {
            t!("there is no function named '{}'", name)
        } else {
            t!("'{}' is not defined", name)
        };
        let e = KError::new(ErrorKind::Name, Some(span), message);
        let names = self.visible_names(env);
        if let Some(s) = diag::suggest(name, names.iter().map(|s| s.as_str())) {
            return e.hint(t!("did you mean '{}'?", s));
        }
        if let Some((kw, rest)) = keyword_prefix(name) {
            return e.hint(t!(
                "maybe a space is missing between '{}' and '{}'",
                kw,
                rest
            ));
        }
        if as_fn {
            e
        } else {
            e.hint(t!("give it a value first (e.g. {} = 0)", name))
        }
    }

    fn assign(&mut self, name: &Rc<str>, value: Value, env: &Env, span: Span) -> R<()> {
        let mut cur = env.clone();
        loop {
            let parent = {
                let mut s = cur.borrow_mut();
                if let Some(b) = s.vars.get_mut(name) {
                    if b.constant {
                        return Err(constant_error(name, span).into());
                    }
                    b.value = value;
                    return Ok(());
                }
                s.parent.clone()
            };
            match parent {
                Some(p) => cur = p,
                None => break,
            }
        }
        set_local(env, name, value);
        Ok(())
    }

    // ---------- statements ----------

    /// Count one more block against the step budget, if there is one.
    fn tick(&mut self, stmts: &[Stmt]) -> R<()> {
        if let Some(left) = self.step_budget.as_mut() {
            if *left == 0 {
                return Err(KError::new(
                    ErrorKind::Limit,
                    stmts.first().map(|s| s.span),
                    t!("stopped here: the program was taking too long"),
                )
                .hint(t!(
                    "is there a loop that never ends? check the condition that stops it"
                ))
                .into());
            }
            *left -= 1;
        }
        Ok(())
    }

    pub fn exec_block(&mut self, stmts: &[Stmt], env: &Env) -> R<Flow> {
        self.tick(stmts)?;
        for s in stmts {
            match self.exec(s, env)? {
                Flow::Next => {}
                f => return Ok(f),
            }
        }
        Ok(Flow::Next)
    }

    /// Run a function body: the last expression is the return value.
    fn exec_body(&mut self, body: &[Stmt], env: &Env) -> R<Value> {
        self.tick(body)?;
        let n = body.len();
        for (i, s) in body.iter().enumerate() {
            if i + 1 == n {
                return self.exec_tail(s, env);
            }
            match self.exec(s, env)? {
                Flow::Next => {}
                Flow::Return(v) => return Ok(v),
                Flow::Break | Flow::Continue => return Ok(Value::Nil),
            }
        }
        Ok(Value::Nil)
    }

    fn exec_tail(&mut self, s: &Stmt, env: &Env) -> R<Value> {
        match &s.kind {
            StmtKind::Expr(e) => match self.eval(e, env) {
                Err(Ctrl::Flow(Flow::Return(v))) => Ok(v),
                Err(Ctrl::Flow(_)) => Ok(Value::Nil),
                other => other,
            },
            StmtKind::If { cond, then, els } => {
                if self.cond(cond, env)? {
                    self.exec_body(then, env)
                } else if let Some(els) = els {
                    self.exec_body(els, env)
                } else {
                    Ok(Value::Nil)
                }
            }
            StmtKind::Block(b) => self.exec_body(b, env),
            _ => match self.exec(s, env)? {
                Flow::Return(v) => Ok(v),
                _ => Ok(Value::Nil),
            },
        }
    }

    /// The value of a `match`: the result of the first case that fits,
    /// or nothing when none does.
    fn eval_match(&mut self, subject: &Expr, arms: &[MatchArm], env: &Env) -> R<Value> {
        let v = self.eval(subject, env)?;
        for arm in arms {
            let mut fits = arm.patterns.is_empty();
            for p in &arm.patterns {
                if self.pattern_fits(&v, p, env)? {
                    fits = true;
                    break;
                }
            }
            if fits {
                return self.exec_arm(&arm.body, env);
            }
        }
        Ok(Value::Nil)
    }

    /// Does `v` fit the pattern `p`? A range holds the values between its
    /// ends (an open end, `..<15 °C`, holds all on that side), a class its
    /// objects, a function says yes or no itself, and anything else must
    /// be equal.
    fn pattern_fits(&mut self, v: &Value, p: &Expr, env: &Env) -> R<bool> {
        if let ExprKind::Range(lo, hi, inclusive) = &p.kind {
            let lo = self.eval(lo, env)?;
            let hi = self.eval(hi, env)?;
            // `80点` fits `60..100`: a plain end compares the number only.
            let side = |end: &Value| match (v, end) {
                (Value::Qty(x, _), Value::Num(_)) => Value::Num(x.clone()),
                _ => v.clone(),
            };
            let above = match lo {
                Value::Nil => Ok(true),
                _ => ops::order(&side(&lo), &lo).map(|o| o != Ordering::Less),
            };
            let below = match hi {
                Value::Nil => Ok(true),
                _ => ops::order(&side(&hi), &hi).map(|o| match o {
                    Ordering::Less => true,
                    Ordering::Equal => *inclusive,
                    Ordering::Greater => false,
                }),
            };
            return Ok(matches!((above, below), (Ok(true), Ok(true))));
        }
        let pv = self.eval(p, env)?;
        match &pv {
            Value::Class(c) => Ok(matches!(v, Value::Object(o) if o.borrow().class.is_a(c))),
            Value::Func(_) | Value::Builtin(_) => {
                let r = self.call_value(&pv, vec![v.clone()], p.span)?;
                ops::truthy(&r).at(p.span)
            }
            _ => Ok(equal(v, &pv)),
        }
    }

    /// Run the body of a `match` case: its last expression is its value.
    /// `return`, `break` and `continue` travel up as `Ctrl::Flow`.
    fn exec_arm(&mut self, body: &[Stmt], env: &Env) -> R<Value> {
        self.tick(body)?;
        let n = body.len();
        for (i, s) in body.iter().enumerate() {
            if i + 1 == n {
                match &s.kind {
                    StmtKind::Expr(e) => return self.eval(e, env),
                    StmtKind::If { cond, then, els } => {
                        return if self.cond(cond, env)? {
                            self.exec_arm(then, env)
                        } else if let Some(els) = els {
                            self.exec_arm(els, env)
                        } else {
                            Ok(Value::Nil)
                        };
                    }
                    StmtKind::Block(b) => return self.exec_arm(b, env),
                    _ => {}
                }
            }
            match self.exec(s, env)? {
                Flow::Next => {}
                f => return Err(Ctrl::Flow(f)),
            }
        }
        Ok(Value::Nil)
    }

    fn cond(&mut self, e: &Expr, env: &Env) -> R<bool> {
        let v = self.eval(e, env)?;
        ops::truthy(&v).at(e.span)
    }

    pub fn exec(&mut self, s: &Stmt, env: &Env) -> R<Flow> {
        match self.exec_stmt(s, env) {
            Err(Ctrl::Flow(f)) => Ok(f),
            other => other,
        }
    }

    fn exec_stmt(&mut self, s: &Stmt, env: &Env) -> R<Flow> {
        match &s.kind {
            StmtKind::Expr(e) => {
                self.eval(e, env)?;
            }
            StmtKind::Let {
                name,
                value,
                constant,
            } => {
                let v = self.eval(value, env)?;
                env.borrow_mut().vars.insert(
                    name.clone(),
                    Binding {
                        value: v,
                        constant: *constant,
                    },
                );
            }
            StmtKind::Assign { target, op, value } => {
                self.assign_stmt(target, *op, value, env, s.span)?
            }
            StmtKind::Fn(def) => self.define_fn(def, env),
            StmtKind::Return(e) => {
                let v = match e {
                    Some(e) => self.eval(e, env)?,
                    None => Value::Nil,
                };
                return Ok(Flow::Return(v));
            }
            StmtKind::If { cond, then, els } => {
                return if self.cond(cond, env)? {
                    self.exec_block(then, env)
                } else if let Some(els) = els {
                    self.exec_block(els, env)
                } else {
                    Ok(Flow::Next)
                };
            }
            StmtKind::While { cond, body } => {
                while self.cond(cond, env)? {
                    match self.exec_block(body, env)? {
                        Flow::Break => break,
                        Flow::Return(v) => return Ok(Flow::Return(v)),
                        _ => {}
                    }
                }
            }
            StmtKind::Repeat { count, body } => match count {
                None => loop {
                    match self.exec_block(body, env)? {
                        Flow::Break => break,
                        Flow::Return(v) => return Ok(Flow::Return(v)),
                        _ => {}
                    }
                },
                Some(c) => {
                    let v = self.eval(c, env)?;
                    let n = match &v {
                        Value::Num(n) => n.to_i64().filter(|k| *k >= 0),
                        _ => None,
                    };
                    let n = n.ok_or_else(|| {
                        let e = KError::new(
                            ErrorKind::Type,
                            Some(c.span),
                            t!(
                                "the repeat count must be a whole number ≥ 0 (got {})",
                                v.repr()
                            ),
                        );
                        if matches!(v, Value::Bool(_)) {
                            e.hint(t!(
                                "to repeat while a condition holds, write {}",
                                keywords::while_example(&t!("condition"))
                            ))
                        } else {
                            e
                        }
                    })?;
                    for _ in 0..n {
                        match self.exec_block(body, env)? {
                            Flow::Break => break,
                            Flow::Return(v) => return Ok(Flow::Return(v)),
                            _ => {}
                        }
                    }
                }
            },
            StmtKind::For {
                var,
                var2,
                iter,
                body,
            } => return self.exec_for(var, var2.as_ref(), iter, body, env),
            StmtKind::Break => return Ok(Flow::Break),
            StmtKind::Continue => return Ok(Flow::Continue),
            StmtKind::Test { name, body } => {
                if self.collect_tests {
                    self.tests.push(TestCase {
                        name: name.clone(),
                        body: body.clone(),
                        span: s.span,
                    });
                }
            }
            StmtKind::Expect(e) => self.expect(e, env, s.span)?,
            StmtKind::Needs { .. } => {}
            StmtKind::Try {
                body,
                var,
                handler,
                finally,
            } => {
                let mut result = self.exec_block(body, env);
                if let Some(handler) = handler {
                    let caught = match &result {
                        Err(Ctrl::Throw(v, _)) => Some(v.clone()),
                        Err(Ctrl::Err(e)) => Some(Value::str(e.message())),
                        _ => None,
                    };
                    if let Some(v) = caught {
                        if let Some(name) = var {
                            set_local(env, name, v);
                        }
                        result = self.exec_block(handler, env);
                    }
                }
                if let Some(finally) = finally {
                    // What `finally` does wins over what happened before it.
                    match self.exec_block(finally, env)? {
                        Flow::Next => {}
                        f => return Ok(f),
                    }
                }
                return result;
            }
            StmtKind::Throw(e) => {
                let v = self.eval(e, env)?;
                return Err(Ctrl::Throw(v, s.span));
            }
            StmtKind::Import { path, alias } => {
                let module = self.import(path, s.span)?;
                let name: Rc<str> = match alias {
                    Some(a) => a.clone(),
                    None => {
                        let stem = Path::new(&**path)
                            .file_stem()
                            .map(|s| s.to_string_lossy().to_string())
                            .unwrap_or_else(|| path.to_string());
                        Rc::from(stem.as_str())
                    }
                };
                set_local(env, &name, module);
            }
            StmtKind::Block(b) => return self.exec_block(b, env),
            StmtKind::Class(def) => self.exec_class(def, env)?,
        }
        Ok(Flow::Next)
    }

    fn exec_for(
        &mut self,
        var: &Rc<str>,
        var2: Option<&Rc<str>>,
        iter: &Expr,
        body: &[Stmt],
        env: &Env,
    ) -> R<Flow> {
        let it = self.eval(iter, env)?;
        // Bind (index-or-key, value) or just the item.
        macro_rules! step {
            ($first:expr, $second:expr, $single:expr) => {{
                match var2 {
                    Some(v2) => {
                        set_local(env, var, $first);
                        set_local(env, v2, $second);
                    }
                    None => set_local(env, var, $single),
                }
                match self.exec_block(body, env)? {
                    Flow::Break => break,
                    Flow::Return(v) => return Ok(Flow::Return(v)),
                    _ => {}
                }
            }};
        }
        match &it {
            Value::Range(a, b) => {
                let (mut i, mut idx) = (*a, 1i64);
                while i <= *b {
                    step!(Value::int(idx), Value::int(i), Value::int(i));
                    i += 1;
                    idx += 1;
                }
            }
            Value::List(l) => {
                let items = l.borrow().clone();
                for (k, item) in items.into_iter().enumerate() {
                    step!(Value::int(k as i64 + 1), item.clone(), item);
                }
            }
            Value::Map(m) => {
                let pairs: Vec<(Rc<str>, Value)> = m
                    .borrow()
                    .iter()
                    .map(|(k, v)| (k.clone(), v.clone()))
                    .collect();
                for (k, v) in pairs {
                    step!(Value::Str(k.clone()), v, Value::Str(k));
                }
            }
            Value::Str(s) => {
                let chars: Vec<char> = s.chars().collect();
                for (k, c) in chars.into_iter().enumerate() {
                    let cs = Value::str(&c.to_string());
                    step!(Value::int(k as i64 + 1), cs.clone(), cs);
                }
            }
            Value::Num(n) => {
                return Err(KError::new(
                    ErrorKind::Type,
                    Some(iter.span),
                    t!("cannot loop over the number {}", n),
                )
                .hint(t!("write a range such as 1..{}", n))
                .into())
            }
            other => {
                return Err(KError::new(
                    ErrorKind::Type,
                    Some(iter.span),
                    t!(
                        "cannot loop over a {} (use a list, range, map or string)",
                        other.type_name()
                    ),
                )
                .into())
            }
        }
        Ok(Flow::Next)
    }

    fn expect(&mut self, e: &Expr, env: &Env, span: Span) -> R<()> {
        let src = diag::snippet(e.span).unwrap_or_default();
        if let ExprKind::Cmp(first, rest) = &e.kind {
            if rest.len() == 1 {
                let (op, second) = &rest[0];
                let a = self.eval(first, env)?;
                let b = self.eval(second, env)?;
                if ops::compare_op(*op, &a, &b).at(e.span)? {
                    return Ok(());
                }
                return Err(KError::new(
                    ErrorKind::Test,
                    Some(span),
                    t!(
                        "expectation failed: {}\n    left:  {}\n    right: {}",
                        src,
                        a.repr(),
                        b.repr()
                    ),
                )
                .into());
            }
        }
        let v = self.eval(e, env)?;
        if ops::truthy(&v).at(e.span)? {
            return Ok(());
        }
        Err(KError::new(
            ErrorKind::Test,
            Some(span),
            t!("expectation failed: {}", src),
        )
        .into())
    }

    fn assign_stmt(
        &mut self,
        target: &Expr,
        op: Option<BinOp>,
        value: &Expr,
        env: &Env,
        span: Span,
    ) -> R<()> {
        match &target.kind {
            ExprKind::Ident(name) => {
                let v = self.eval(value, env)?;
                let v = match op {
                    Some(op) => {
                        let cur = lookup_env(env, name)
                            .ok_or_else(|| self.undefined(name, env, target.span, false))?;
                        ops::binary(op, &cur, &v).at(span)?
                    }
                    None => v,
                };
                self.assign(name, v, env, target.span)
            }
            ExprKind::Index(obj, idx) => {
                let container = self.eval(obj, env)?;
                let i = self.eval(idx, env)?;
                let v = self.eval(value, env)?;
                let v = match op {
                    Some(op) => {
                        let cur = index_value(&container, &i).at(target.span)?;
                        ops::binary(op, &cur, &v).at(span)?
                    }
                    None => v,
                };
                set_index(&container, &i, v).at(target.span)
            }
            ExprKind::Field(obj, name) => {
                let container = self.eval(obj, env)?;
                let v = self.eval(value, env)?;
                match &container {
                    Value::Map(m) => {
                        let v = match op {
                            Some(op) => {
                                let cur = m.borrow().get(name).cloned();
                                let cur = cur
                                    .ok_or_else(|| missing_key(&m.borrow(), name))
                                    .at(target.span)?;
                                ops::binary(op, &cur, &v).at(span)?
                            }
                            None => v,
                        };
                        m.borrow_mut().set(name.clone(), v);
                        Ok(())
                    }
                    Value::Object(o) => {
                        let slot = {
                            let o = o.borrow();
                            o.class
                                .field_index(name)
                                .map(|i| (i, o.values[i].clone(), o.class.fields[i].0.constant))
                        };
                        match slot {
                            None => Err(no_field(&o.borrow().class, name).at(target.span).into()),
                            Some((_, _, true)) => Err(constant_error(name, target.span).into()),
                            Some((i, cur, false)) => {
                                let v = match op {
                                    Some(op) => ops::binary(op, &cur, &v).at(span)?,
                                    None => v,
                                };
                                o.borrow_mut().values[i] = v;
                                Ok(())
                            }
                        }
                    }
                    other => Err(KError::new(
                        ErrorKind::Type,
                        Some(target.span),
                        t!(
                            "only maps have fields to set (.{} on a {})",
                            name,
                            other.type_name()
                        ),
                    )
                    .into()),
                }
            }
            _ => Err(KError::new(
                ErrorKind::Syntax,
                Some(target.span),
                t!("cannot assign to this"),
            )
            .into()),
        }
    }

    fn import(&mut self, path: &str, span: Span) -> R<Value> {
        let mut p = self.base_dir.join(path);
        if p.extension().is_none() {
            p.set_extension("lang");
            // A program from the days when Lang was called Kotoba.
            if !p.exists() && p.with_extension("ktb").exists() {
                p.set_extension("ktb");
            }
        }
        if !matches!(p.extension().and_then(|e| e.to_str()), Some("lang" | "ktb")) {
            return Err(KError::new(
                ErrorKind::Io,
                Some(span),
                t!("only .lang files can be imported ({})", path),
            )
            .hint(t!(
                "read data files with {} and friends after declaring {}",
                self.bname("read_text"),
                crate::caps::needs_line(CapKind::FilesRead, self.lang)
            ))
            .into());
        }
        let key = p.canonicalize().unwrap_or_else(|_| p.clone());
        if let Some(m) = self.modules.get(&key) {
            return Ok(m.clone());
        }
        if self.loading.contains(&key) {
            return Err(KError::new(
                ErrorKind::Name,
                Some(span),
                t!("circular import ({})", path),
            )
            .into());
        }
        let bytes = std::fs::read(&p).map_err(|e| {
            KError::new(
                ErrorKind::Io,
                Some(span),
                t!("cannot import '{}': {}", p.display(), e),
            )
        })?;
        let text = match crate::encoding::decode(&bytes) {
            Some((text, _)) => text,
            None => {
                return Err(KError::new(
                    ErrorKind::Io,
                    Some(span),
                    t!("'{}' cannot be read as text", p.display()),
                )
                .into())
            }
        };
        let file = diag::add_source(&p.display().to_string(), &text);
        // Messages about the imported file spell words the way it does.
        let saved_code_lang = diag::code_lang();
        let parsed = parse_program(&text, file);
        if parsed.is_err() {
            diag::set_code_lang(saved_code_lang);
        }
        let prog = parsed?;
        self.loading.push(key.clone());
        let saved_dir = std::mem::replace(
            &mut self.base_dir,
            p.parent().map(Path::to_path_buf).unwrap_or_default(),
        );
        let saved_tests = self.collect_tests;
        let saved_lang = self.lang;
        if let Some(l) = prog.lang {
            self.lang = l;
            diag::set_code_lang(l);
        }
        self.collect_tests = false;
        let env = new_env(None);
        self.hoist(&prog.stmts, &env);
        let mut result = Ok(());
        for s in &prog.stmts {
            if let Err(e) = self.exec(s, &env) {
                result = Err(e);
                break;
            }
        }
        self.collect_tests = saved_tests;
        self.base_dir = saved_dir;
        self.lang = saved_lang;
        diag::set_code_lang(saved_code_lang);
        self.loading.pop();
        result?;
        let mut names: Vec<(Rc<str>, Value)> = env
            .borrow()
            .vars
            .iter()
            .map(|(k, b)| (k.clone(), b.value.clone()))
            .collect();
        names.sort_by(|a, b| a.0.cmp(&b.0));
        let mut m = MapData::new();
        for (k, v) in names {
            m.set(k, v);
        }
        let module = Value::map(m);
        self.modules.insert(key, module.clone());
        Ok(module)
    }

    // ---------- expressions ----------

    /// Evaluate an expression of the program being run (this is the
    /// interpreter's own evaluator, not a string `eval`; what a program
    /// may touch is limited by its declared capabilities).
    pub fn eval(&mut self, e: &Expr, env: &Env) -> R<Value> {
        match &e.kind {
            ExprKind::Num(n) => Ok(Value::Num(n.clone())),
            ExprKind::Qty(n, u) => Ok(Value::Qty(n.clone(), u.clone())),
            ExprKind::Str(s) => Ok(Value::Str(s.clone())),
            ExprKind::Interp(parts) => {
                let mut s = String::new();
                for p in parts {
                    match p {
                        Part::Lit(l) => s.push_str(l),
                        Part::Expr(x) => {
                            let v = self.eval(x, env)?;
                            s.push_str(&self.show(&v, x.span)?)
                        }
                    }
                }
                Ok(Value::Str(Rc::from(s)))
            }
            ExprKind::Bool(b) => Ok(Value::Bool(*b)),
            ExprKind::Nil => Ok(Value::Nil),
            ExprKind::Ident(name) => match self.lookup(name, env) {
                Some(v) => Ok(v),
                None => Err(self.undefined(name, env, e.span, false).into()),
            },
            ExprKind::List(items) => {
                let mut v = Vec::with_capacity(items.len());
                for it in items {
                    v.push(self.eval(it, env)?);
                }
                Ok(Value::list(v))
            }
            ExprKind::Map(pairs) => {
                let mut m = MapData::new();
                for (k, x) in pairs {
                    let v = self.eval(x, env)?;
                    m.set(k.clone(), v);
                }
                Ok(Value::map(m))
            }
            ExprKind::Neg(x) => {
                let v = self.eval(x, env)?;
                ops::negate(&v).at(e.span)
            }
            ExprKind::Not(x) => {
                let b = self.cond(x, env)?;
                Ok(Value::Bool(!b))
            }
            ExprKind::Bin(op, a, b) => {
                let x = self.eval(a, env)?;
                let y = self.eval(b, env)?;
                ops::binary(*op, &x, &y).at(e.span)
            }
            ExprKind::Cmp(first, rest) => {
                let mut left = self.eval(first, env)?;
                for (op, rhs) in rest {
                    let right = self.eval(rhs, env)?;
                    if !ops::compare_op(*op, &left, &right).at(e.span)? {
                        return Ok(Value::Bool(false));
                    }
                    left = right;
                }
                Ok(Value::Bool(true))
            }
            ExprKind::And(a, b) => {
                if !self.cond(a, env)? {
                    return Ok(Value::Bool(false));
                }
                Ok(Value::Bool(self.cond(b, env)?))
            }
            ExprKind::Or(a, b) => {
                if self.cond(a, env)? {
                    return Ok(Value::Bool(true));
                }
                Ok(Value::Bool(self.cond(b, env)?))
            }
            ExprKind::Range(a, b, inclusive) => {
                let lo = self.eval(a, env)?;
                let hi = self.eval(b, env)?;
                let as_int = |v: &Value, sp: Span| -> R<i64> {
                    match v {
                        Value::Num(n) => n.to_i64().ok_or_else(|| {
                            KError::new(
                                ErrorKind::Type,
                                Some(sp),
                                t!("range ends must be whole numbers (not {})", n),
                            )
                            .into()
                        }),
                        other => Err(KError::new(
                            ErrorKind::Type,
                            Some(sp),
                            t!("range ends must be whole numbers (not {})", other.repr()),
                        )
                        .into()),
                    }
                };
                let lo = as_int(&lo, a.span)?;
                let hi = as_int(&hi, b.span)?;
                Ok(Value::Range(lo, if *inclusive { hi } else { hi - 1 }))
            }
            ExprKind::Convert(x, u) => {
                let v = self.eval(x, env)?;
                ops::convert(&v, u).at(e.span)
            }
            ExprKind::Percent(x) => {
                let v = self.eval(x, env)?;
                ops::percent(&v).at(e.span)
            }
            ExprKind::Call(callee, args) => {
                let f = match &callee.kind {
                    ExprKind::Ident(name) => match self.lookup_fn(name, env) {
                        Some(f) => f,
                        None => return Err(self.undefined(name, env, callee.span, true).into()),
                    },
                    _ => self.eval(callee, env)?,
                };
                let (argv, named) = self.eval_call_args(args, env)?;
                self.call_full(&f, argv, named, e.span)
            }
            ExprKind::Index(obj, idx) => {
                let c = self.eval(obj, env)?;
                let i = self.eval(idx, env)?;
                index_value(&c, &i).at(e.span)
            }
            ExprKind::Field(obj, name) => {
                let recv = self.eval(obj, env)?;
                match &recv {
                    Value::Map(m) => {
                        if let Some(v) = m.borrow().get(name) {
                            return Ok(v.clone());
                        }
                    }
                    Value::Object(o) => {
                        let (field, method) = {
                            let o = o.borrow();
                            let field = o.class.field_index(name).map(|i| o.values[i].clone());
                            (field, o.class.method(name))
                        };
                        if let Some(v) = field {
                            return Ok(v);
                        }
                        if let Some(m) = method {
                            return self.call_method(
                                &m,
                                recv.clone(),
                                Vec::new(),
                                Vec::new(),
                                e.span,
                            );
                        }
                    }
                    _ => {}
                }
                match self.lookup_fn(name, env) {
                    Some(f) if f.is_callable() => self.call_value(&f, vec![recv], e.span),
                    _ => Err(match &recv {
                        Value::Map(m) => missing_key(&m.borrow(), name).at(e.span),
                        Value::Object(o) => no_member(&o.borrow().class, name).at(e.span),
                        other => KError::new(
                            ErrorKind::Name,
                            Some(e.span),
                            t!(
                                "a {} has no field or function named '{}'",
                                other.type_name(),
                                name
                            ),
                        ),
                    }
                    .into()),
                }
            }
            ExprKind::Method(obj, name, args) => {
                let recv = self.eval(obj, env)?;
                match &recv {
                    Value::Map(m) => {
                        let f = m.borrow().get(name).cloned();
                        if let Some(f) = f {
                            let (argv, named) = self.eval_call_args(args, env)?;
                            return self.call_full(&f, argv, named, e.span);
                        }
                    }
                    Value::Object(o) => {
                        let (method, field) = {
                            let o = o.borrow();
                            let field = o.class.field_index(name).map(|i| o.values[i].clone());
                            (o.class.method(name), field)
                        };
                        if let Some(m) = method {
                            let (argv, named) = self.eval_call_args(args, env)?;
                            return self.call_method(&m, recv.clone(), argv, named, e.span);
                        }
                        if let Some(f) = field {
                            let (argv, named) = self.eval_call_args(args, env)?;
                            return self.call_full(&f, argv, named, e.span);
                        }
                    }
                    // `Parent.method(self, …)`: the parent's version of a method.
                    Value::Class(c) => {
                        if let Some(m) = c.method(name) {
                            let (mut argv, named) = self.eval_call_args(args, env)?;
                            let ok = matches!(argv.first(),
                                Some(Value::Object(o)) if o.borrow().class.is_a(c));
                            if !ok {
                                return Err(KError::new(
                                    ErrorKind::Type,
                                    Some(e.span),
                                    t!(
                                        "{}.{} is a method: call it on an object of the class {}",
                                        c.name(),
                                        name,
                                        c.name()
                                    ),
                                )
                                .into());
                            }
                            let this = argv.remove(0);
                            return self.call_method(&m, this, argv, named, e.span);
                        }
                    }
                    _ => {}
                }
                match self.lookup_fn(name, env) {
                    Some(f) if f.is_callable() => {
                        let (rest, named) = self.eval_call_args(args, env)?;
                        let mut argv = Vec::with_capacity(rest.len() + 1);
                        argv.push(recv);
                        argv.extend(rest);
                        self.call_full(&f, argv, named, e.span)
                    }
                    _ => Err(match &recv {
                        Value::Object(o) => no_member(&o.borrow().class, name).at(e.span),
                        _ => self.undefined(name, env, e.span, true),
                    }
                    .into()),
                }
            }
            ExprKind::Lambda(def) => Ok(Value::Func(Rc::new(Closure {
                def: def.clone(),
                env: env.clone(),
            }))),
            ExprKind::Match(subject, arms) => self.eval_match(subject, arms, env),
            ExprKind::SelfRef => lookup_env(env, "self").ok_or_else(|| {
                KError::new(
                    ErrorKind::Name,
                    Some(e.span),
                    t!(
                        "'{}' can only be used inside a method of a class",
                        keywords::kw(Kw::SelfRef)
                    ),
                )
                .into()
            }),
            ExprKind::Named(_, x) => self.eval(x, env),
        }
    }

    /// Evaluate the arguments of a call: those given in order, and those
    /// given by name.
    fn eval_call_args(&mut self, args: &[Expr], env: &Env) -> R<(Vec<Value>, Named)> {
        let mut pos = Vec::with_capacity(args.len());
        let mut named = Vec::new();
        for a in args {
            match &a.kind {
                ExprKind::Named(n, x) => {
                    let v = self.eval(x, env)?;
                    named.push((n.clone(), v, a.span));
                }
                _ => pos.push(self.eval(a, env)?),
            }
        }
        Ok((pos, named))
    }

    /// How `print`, `str` and `"{…}"` show a value: an object whose class
    /// has a `str` method is shown the way that method says.
    pub fn show(&mut self, v: &Value, span: Span) -> R<String> {
        if let Value::Object(o) = v {
            let m = o
                .borrow()
                .class
                .methods
                .iter()
                .find(|m| m.def.name.as_deref().and_then(builtin_canonical) == Some("str"))
                .cloned();
            if let Some(m) = m {
                let r = self.call_method(&m, v.clone(), Vec::new(), Vec::new(), span)?;
                return Ok(r.display());
            }
        }
        Ok(v.display())
    }

    // ---------- calls ----------

    pub fn call_value(&mut self, f: &Value, args: Vec<Value>, span: Span) -> R<Value> {
        self.call_full(f, args, Vec::new(), span)
    }

    /// Call anything that can be called, with arguments in order and by name.
    pub fn call_full(&mut self, f: &Value, args: Vec<Value>, named: Named, span: Span) -> R<Value> {
        match f {
            Value::Func(c) => self.call_closure_full(c, args, named, None, span),
            Value::Builtin(name) => {
                if let Some((n, _, sp)) = named.first() {
                    return Err(KError::new(
                        ErrorKind::Type,
                        Some(*sp),
                        t!(
                            "{} does not take arguments by name ({}: …)",
                            self.bname(name),
                            n
                        ),
                    )
                    .hint(t!("give them in order, without names"))
                    .into());
                }
                self.call_builtin(name, args, span)
            }
            Value::Class(c) => self.construct(c, args, named, span),
            other => Err(KError::new(
                ErrorKind::Type,
                Some(span),
                t!(
                    "{} ({}) is not a function and cannot be called",
                    other.repr(),
                    other.type_name()
                ),
            )
            .into()),
        }
    }

    /// Call a function given as an argument (map, filter, sort …):
    /// extra arguments are dropped if the function takes fewer.
    pub fn call_callback(&mut self, f: &Value, mut args: Vec<Value>, span: Span) -> R<Value> {
        match f {
            Value::Func(c) => {
                let n = c.def.params.len();
                if args.len() > n {
                    args.truncate(n);
                }
                self.call_closure(c, args, span)
            }
            Value::Builtin(_) => {
                args.truncate(1);
                self.call_value(f, args, span)
            }
            _ => self.call_value(f, args, span),
        }
    }

    /// Make an object: `Account("Hanako")`, `Account(owner: "Hanako")`.
    fn construct(
        &mut self,
        c: &Rc<ClassVal>,
        args: Vec<Value>,
        named: Named,
        span: Span,
    ) -> R<Value> {
        let names: Vec<Rc<str>> = c.fields.iter().map(|(f, _)| f.name.clone()).collect();
        let defaults: Vec<bool> = c.fields.iter().map(|(f, _)| f.default.is_some()).collect();
        let slots = bind_args(
            &names,
            &defaults,
            &|| c.signature(),
            &|n| no_field(c, n),
            args,
            named,
            span,
        )?;
        let mut values = Vec::with_capacity(slots.len());
        for (i, slot) in slots.into_iter().enumerate() {
            values.push(match slot {
                Some(v) => v,
                None => match &c.fields[i].0.default {
                    Some(d) => {
                        let env = c.fields[i].1.clone();
                        self.eval(d, &env)?
                    }
                    None => Value::Nil,
                },
            });
        }
        let obj = Value::Object(Rc::new(RefCell::new(ObjData {
            class: c.clone(),
            values,
        })));
        let init = c
            .methods
            .iter()
            .find(|m| m.def.name.as_deref().is_some_and(keywords::is_init_name))
            .cloned();
        if let Some(init) = init {
            self.call_method(&init, obj.clone(), Vec::new(), Vec::new(), span)?;
        }
        Ok(obj)
    }

    /// Call a method of `this`.
    pub fn call_method(
        &mut self,
        m: &Rc<Closure>,
        this: Value,
        args: Vec<Value>,
        named: Named,
        span: Span,
    ) -> R<Value> {
        self.call_closure_full(m, args, named, Some(this), span)
    }

    pub fn call_closure(&mut self, c: &Rc<Closure>, args: Vec<Value>, span: Span) -> R<Value> {
        self.call_closure_full(c, args, Vec::new(), None, span)
    }

    fn call_closure_full(
        &mut self,
        c: &Rc<Closure>,
        args: Vec<Value>,
        named: Named,
        this: Option<Value>,
        span: Span,
    ) -> R<Value> {
        let def = &c.def;
        let fname = match (def.name.as_deref(), &this) {
            (Some(n), Some(Value::Object(o))) => format!("{}.{}", o.borrow().class.name(), n),
            (Some(n), _) => n.to_string(),
            (None, _) => t!("anonymous function"),
        };
        let defaults: Vec<bool> = def.defaults.iter().map(|d| d.is_some()).collect();
        let sig = || def.signature(&fname);
        let slots = bind_args(
            &def.params,
            &defaults,
            &sig,
            &|n| {
                KError::new(
                    ErrorKind::Name,
                    None,
                    t!("{} has no parameter named '{}'", sig(), n),
                )
            },
            args,
            named,
            span,
        )?;
        if self.depth >= self.max_depth {
            return Err(KError::new(
                ErrorKind::Limit,
                Some(span),
                t!(
                    "function calls nested too deeply ({} levels)",
                    self.max_depth
                ),
            )
            .hint(t!(
                "is there a recursion that never stops? check the stopping condition"
            ))
            .into());
        }
        let local = new_env(Some(c.env.clone()));
        if let Some(this) = this {
            local.borrow_mut().vars.insert(
                Rc::from("self"),
                Binding {
                    value: this,
                    constant: true,
                },
            );
        }
        for (i, slot) in slots.into_iter().enumerate() {
            // A default value is worked out at each call, after the
            // parameters before it: `fn f(a, b = a * 2)`.
            let value = match slot {
                Some(v) => v,
                None => match &def.defaults[i] {
                    Some(d) => self.eval(d, &local)?,
                    None => Value::Nil,
                },
            };
            local.borrow_mut().vars.insert(
                def.params[i].clone(),
                Binding {
                    value,
                    constant: false,
                },
            );
        }
        self.hoist(&def.body, &local);
        self.depth += 1;
        let r = self.exec_body(&def.body, &local);
        self.depth -= 1;
        match r {
            Err(Ctrl::Err(mut e)) => {
                e.trace.push((fname, span));
                Err(Ctrl::Err(e))
            }
            other => other,
        }
    }
}

/// Is `name` a keyword glued to another word, such as `もし残高`?
fn keyword_prefix(name: &str) -> Option<(&'static str, String)> {
    let mut best: Option<&'static str> = None;
    for kw in keywords::all_spellings() {
        if kw.is_ascii() || kw.chars().count() < 2 {
            continue;
        }
        if name.len() > kw.len()
            && name.starts_with(kw)
            && best.map_or(true, |b| kw.len() > b.len())
        {
            best = Some(kw);
        }
    }
    best.map(|kw| (kw, name[kw.len()..].to_string()))
}

/// Match the arguments of a call to the names it takes: `Some` for each
/// one given, `None` for one left to its default value.
fn bind_args(
    names: &[Rc<str>],
    defaults: &[bool],
    sig: &dyn Fn() -> String,
    unknown: &dyn Fn(&str) -> KError,
    args: Vec<Value>,
    named: Named,
    span: Span,
) -> R<Vec<Option<Value>>> {
    let n = names.len();
    let min = defaults.iter().filter(|d| !**d).count();
    let count_error = |given: usize| -> Ctrl {
        let sig = sig();
        let message = if min == n {
            if crate::messages::singular(n) {
                t!("{} takes {} argument ({} given)", sig, n, given)
            } else {
                t!("{} takes {} arguments ({} given)", sig, n, given)
            }
        } else {
            t!("{} takes {} to {} arguments ({} given)", sig, min, n, given)
        };
        KError::new(ErrorKind::Type, Some(span), message).into()
    };
    if args.len() > n {
        return Err(count_error(args.len()));
    }
    let given = args.len() + named.len();
    let in_order = named.is_empty();
    let mut slots: Vec<Option<Value>> = args.into_iter().map(Some).collect();
    slots.resize(n, None);
    for (name, v, sp) in named {
        match names.iter().position(|p| *p == name) {
            Some(i) if slots[i].is_some() => {
                return Err(
                    KError::new(ErrorKind::Type, Some(sp), t!("'{}' is given twice", name)).into(),
                )
            }
            Some(i) => slots[i] = Some(v),
            None => {
                let mut e = unknown(&name).at(sp);
                if let Some(s) = diag::suggest(&name, names.iter().map(|s| &**s)) {
                    e = e.hint(t!("did you mean '{}'?", s));
                }
                return Err(e.into());
            }
        }
    }
    for i in 0..n {
        if slots[i].is_none() && !defaults[i] {
            // Arguments given in order, to a function whose defaults come
            // last: say how many it takes.
            if in_order && defaults[..min].iter().all(|d| !*d) {
                return Err(count_error(given));
            }
            return Err(KError::new(
                ErrorKind::Type,
                Some(span),
                t!("{} needs a value for '{}'", sig(), names[i]),
            )
            .into());
        }
    }
    Ok(slots)
}

/// Make a class from its definition and its parent (if any).
fn make_class(
    def: &Rc<ClassDef>,
    env: &Env,
    parent: Option<Rc<ClassVal>>,
) -> Result<Value, KError> {
    let mut fields: Vec<(FieldDef, Env)> = parent
        .as_ref()
        .map(|p| p.fields.clone())
        .unwrap_or_default();
    let mut methods: Vec<Rc<Closure>> = parent
        .as_ref()
        .map(|p| p.methods.clone())
        .unwrap_or_default();
    let twice = |name: &str, span: Span| {
        KError::new(
            ErrorKind::Name,
            Some(span),
            t!("'{}' is already defined in this class", name),
        )
    };
    for f in &def.fields {
        if methods
            .iter()
            .any(|m| m.def.name.as_deref() == Some(&*f.name))
        {
            return Err(twice(&f.name, f.span));
        }
        // A field the parent has too gets the child's default value.
        match fields.iter().position(|(g, _)| g.name == f.name) {
            Some(i) => fields[i] = (f.clone(), env.clone()),
            None => fields.push((f.clone(), env.clone())),
        }
    }
    for m in &def.methods {
        let name = m.name.as_deref().unwrap_or_default();
        if fields.iter().any(|(g, _)| &*g.name == name) {
            return Err(twice(name, m.span));
        }
        let c = Rc::new(Closure {
            def: m.clone(),
            env: env.clone(),
        });
        match methods.iter().position(|x| x.def.name == m.name) {
            Some(i) => methods[i] = c,
            None => methods.push(c),
        }
    }
    Ok(Value::Class(Rc::new(ClassVal {
        def: def.clone(),
        parent,
        fields,
        methods,
    })))
}

/// `'x' is a constant (let) and cannot be changed`.
fn constant_error(name: &str, span: Span) -> KError {
    // Programs in the message language declare constants with that
    // language's word for "constant" (定数, constante …): no need to
    // repeat it.
    let word = keywords::kw(Kw::Let);
    let lang = diag::lang();
    let message =
        if lang != diag::Lang::En && keywords::spellings(Kw::Let, lang.code()).contains(&word) {
            t!("'{}' is a constant and cannot be changed", name)
        } else {
            t!("'{}' is a constant ({}) and cannot be changed", name, word)
        };
    KError::new(ErrorKind::Name, Some(span), message).hint(t!(
        "declare it with {} {} = … to allow changes",
        keywords::kw(Kw::Var),
        name
    ))
}

fn no_field(c: &ClassVal, name: &str) -> KError {
    let e = KError::new(
        ErrorKind::Name,
        None,
        t!("{} has no field named '{}'", c.name(), name),
    );
    let fields: Vec<&str> = c.fields.iter().map(|(f, _)| &*f.name).collect();
    match diag::suggest(name, fields.iter().copied()) {
        Some(s) => e.hint(t!("did you mean '{}'?", s)),
        None => e,
    }
}

fn no_member(c: &ClassVal, name: &str) -> KError {
    let e = KError::new(
        ErrorKind::Name,
        None,
        t!("{} has no field or method named '{}'", c.name(), name),
    );
    let names = c.member_names();
    match diag::suggest(name, names.iter().map(|s| s.as_str())) {
        Some(s) => e.hint(t!("did you mean '{}'?", s)),
        None => e,
    }
}

fn missing_key(m: &MapData, key: &str) -> KError {
    let e = KError::new(ErrorKind::Name, None, t!("the map has no key '{}'", key));
    match diag::suggest(key, m.keys().iter().map(|k| &**k)) {
        Some(s) => e.hint(t!("did you mean '{}'?", s)),
        None => e.hint(t!(
            "use {}(map, \"key\", default) for keys that may be missing",
            keywords::builtin("get")
        )),
    }
}

fn map_key(i: &Value) -> Result<Rc<str>, KError> {
    match i {
        Value::Str(s) => Ok(s.clone()),
        Value::Num(n) => Ok(Rc::from(n.to_string())),
        other => Err(KError::new(
            ErrorKind::Type,
            None,
            t!("map keys must be strings (not a {})", other.type_name()),
        )),
    }
}

/// 1-based index (negative counts from the end) → 0-based.
pub fn norm_index(i: &Value, len: usize) -> Result<usize, KError> {
    let k = match i {
        Value::Num(n) if n.is_integer() => n.to_i64(),
        _ => None,
    };
    let k = k.ok_or_else(|| {
        KError::new(
            ErrorKind::Type,
            None,
            t!("positions must be whole numbers (not {})", i.repr()),
        )
    })?;
    if k == 0 {
        return Err(KError::new(
            ErrorKind::Index,
            None,
            t!("positions start at 1 (there is no [0])"),
        )
        .hint(t!("the first item is [1] and the last is [-1]")));
    }
    let n = len as i64;
    let idx = if k > 0 { k - 1 } else { n + k };
    if idx < 0 || idx >= n {
        return Err(if n == 0 {
            KError::new(
                ErrorKind::Index,
                None,
                t!("it is empty, so there is no position {}", k),
            )
        } else {
            KError::new(
                ErrorKind::Index,
                None,
                if crate::messages::singular(n as usize) {
                    t!("position {} is out of range (there is {} item)", k, n)
                } else {
                    t!("position {} is out of range (there are {} items)", k, n)
                },
            )
        });
    }
    Ok(idx as usize)
}

/// Inclusive 1-based slice bounds (negatives count from the end) → half-open 0-based.
pub fn slice_bounds(a: i64, b: i64, len: usize) -> (usize, usize) {
    let n = len as i64;
    let conv = |k: i64| if k < 0 { n + k + 1 } else { k };
    let start = conv(a).max(1);
    let end = conv(b).min(n);
    if start > end {
        (0, 0)
    } else {
        ((start - 1) as usize, end as usize)
    }
}

pub fn index_value(c: &Value, i: &Value) -> Result<Value, KError> {
    match c {
        Value::List(l) => {
            let l = l.borrow();
            match i {
                Value::Range(a, b) => {
                    let (x, y) = slice_bounds(*a, *b, l.len());
                    Ok(Value::list(l[x..y].to_vec()))
                }
                _ => Ok(l[norm_index(i, l.len())?].clone()),
            }
        }
        Value::Range(lo, hi) => {
            let len = if hi < lo { 0 } else { (hi - lo + 1) as usize };
            match i {
                Value::Range(a, b) => {
                    let (x, y) = slice_bounds(*a, *b, len);
                    Ok(if x >= y {
                        Value::list(vec![])
                    } else {
                        Value::Range(lo + x as i64, lo + y as i64 - 1)
                    })
                }
                _ => Ok(Value::int(lo + norm_index(i, len)? as i64)),
            }
        }
        Value::Str(s) => {
            let chars: Vec<char> = s.chars().collect();
            match i {
                Value::Range(a, b) => {
                    let (x, y) = slice_bounds(*a, *b, chars.len());
                    Ok(Value::str(&chars[x..y].iter().collect::<String>()))
                }
                _ => Ok(Value::str(&chars[norm_index(i, chars.len())?].to_string())),
            }
        }
        Value::Map(m) => {
            let key = map_key(i)?;
            let m = m.borrow();
            match m.get(&key) {
                Some(v) => Ok(v.clone()),
                None => Err(missing_key(&m, &key)),
            }
        }
        other => Err(KError::new(
            ErrorKind::Type,
            None,
            t!("cannot index a {} with [ ]", other.type_name()),
        )),
    }
}

pub fn set_index(c: &Value, i: &Value, v: Value) -> Result<(), KError> {
    match c {
        Value::List(l) => {
            let mut l = l.borrow_mut();
            let k = norm_index(i, l.len())?;
            l[k] = v;
            Ok(())
        }
        Value::Map(m) => {
            let key = map_key(i)?;
            m.borrow_mut().set(key, v);
            Ok(())
        }
        Value::Str(_) => Err(KError::new(
            ErrorKind::Type,
            None,
            t!("strings cannot be changed in place"),
        )
        .hint(t!(
            "make a new string with {}(s, \"old\", \"new\")",
            keywords::builtin("replace")
        ))),
        other => Err(KError::new(
            ErrorKind::Type,
            None,
            t!("cannot assign into a {} with [ ]", other.type_name()),
        )),
    }
}
