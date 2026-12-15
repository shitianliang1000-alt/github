//! The evaluator: walks the syntax tree and runs it.
//!
//! Scoping is per function (like Python): `if`/loop blocks do not create
//! scopes. `x = 1` changes an existing `x` it can see, or creates a new
//! variable in the current function. `let` makes a constant; `var`
//! always declares a fresh variable in the current function.

use crate::ast::*;
use crate::caps::{CapKind, Caps};
use crate::diag::{self, tr, ErrorKind, KError, Span};
use crate::keywords::{self, Kw};
use crate::num::Num;
use crate::ops;
use crate::parser::parse_program;
use crate::value::*;
use std::cell::RefCell;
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
}

impl From<KError> for Ctrl {
    fn from(e: KError) -> Ctrl {
        Ctrl::Err(Box::new(e))
    }
}

pub type R<T> = Result<T, Ctrl>;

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
        "pi" | "π" | "円周率" | "圆周率" | "원주율" => {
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
    if let Ok(s) = std::env::var("KOTOBA_SEED") {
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
            Ok(KError::new(ErrorKind::Thrown, Some(span), m.clone(), m))
        }
        Ctrl::Exit(code) => Err(code),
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
            Out::Stdout => {
                use std::io::Write;
                let stdout = std::io::stdout();
                let mut lock = stdout.lock();
                let _ = lock.write_all(text.as_bytes());
            }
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
                    format!("テストの途中で exit({}) が呼ばれました", code),
                    format!("exit({}) was called during the test", code),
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
            if let StmtKind::Fn(def) = &s.kind {
                self.define_fn(def, env);
            }
        }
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
        let (ja, en) = if as_fn {
            (
                format!("「{}」という関数は見つかりません", name),
                format!("there is no function named '{}'", name),
            )
        } else {
            (
                format!("「{}」という名前は見つかりません", name),
                format!("'{}' is not defined", name),
            )
        };
        let e = KError::new(ErrorKind::Name, Some(span), ja, en);
        let names = self.visible_names(env);
        if let Some(s) = diag::suggest(name, names.iter().map(|s| s.as_str())) {
            return e.hint(
                format!("もしかして: {}", s),
                format!("did you mean '{}'?", s),
            );
        }
        if let Some((kw, rest)) = keyword_prefix(name) {
            return e.hint(
                format!("「{}」と「{}」の間に空白が必要かもしれません", kw, rest),
                format!("maybe a space is missing between '{}' and '{}'", kw, rest),
            );
        }
        if as_fn {
            e
        } else {
            e.hint(
                format!("使う前に値を入れます（例: {} = 0）", name),
                format!("give it a value first (e.g. {} = 0)", name),
            )
        }
    }

    fn assign(&mut self, name: &Rc<str>, value: Value, env: &Env, span: Span) -> R<()> {
        let mut cur = env.clone();
        loop {
            let parent = {
                let mut s = cur.borrow_mut();
                if let Some(b) = s.vars.get_mut(name) {
                    if b.constant {
                        return Err(KError::new(
                            ErrorKind::Name,
                            Some(span),
                            match keywords::kw(Kw::Let) {
                                "定数" => format!("「{}」は定数なので変更できません", name),
                                w => format!("「{}」は定数（{}）なので変更できません", name, w),
                            },
                            format!(
                                "'{}' is a constant ({}) and cannot be changed",
                                name,
                                keywords::kw(Kw::Let)
                            ),
                        )
                        .hint(
                            format!(
                                "変更したいなら {} {} = … で宣言します",
                                keywords::kw(Kw::Var),
                                name
                            ),
                            format!(
                                "declare it with {} {} = … to allow changes",
                                keywords::kw(Kw::Var),
                                name
                            ),
                        )
                        .into());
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
                    "時間がかかりすぎるため、ここで止めました",
                    "stopped here: the program was taking too long",
                )
                .hint(
                    "終わらない繰り返しになっていませんか？ 止まる条件を確認してください",
                    "is there a loop that never ends? check the condition that stops it",
                )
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
            StmtKind::Expr(e) => self.eval(e, env),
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

    fn cond(&mut self, e: &Expr, env: &Env) -> R<bool> {
        let v = self.eval(e, env)?;
        ops::truthy(&v).at(e.span)
    }

    pub fn exec(&mut self, s: &Stmt, env: &Env) -> R<Flow> {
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
                            format!("繰り返す回数は 0 以上の整数にします（{} でした）", v.repr()),
                            format!(
                                "the repeat count must be a whole number ≥ 0 (got {})",
                                v.repr()
                            ),
                        );
                        if matches!(v, Value::Bool(_)) {
                            e.hint(
                                "条件が成り立つ間くり返すには「条件 の間 { … }」と書きます",
                                "to repeat while a condition holds, write while condition { … }",
                            )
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
            StmtKind::Try { body, var, handler } => {
                let caught = match self.exec_block(body, env) {
                    Ok(f) => return Ok(f),
                    Err(Ctrl::Exit(c)) => return Err(Ctrl::Exit(c)),
                    Err(Ctrl::Throw(v, _)) => v,
                    Err(Ctrl::Err(e)) => Value::str(e.message()),
                };
                if let Some(name) = var {
                    set_local(env, name, caught);
                }
                return self.exec_block(handler, env);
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
                    format!("数 {} そのものは繰り返せません", n),
                    format!("cannot loop over the number {}", n),
                )
                .hint(
                    format!("1..{} のように範囲を書きます", n),
                    format!("write a range such as 1..{}", n),
                )
                .into())
            }
            other => {
                return Err(KError::new(
                    ErrorKind::Type,
                    Some(iter.span),
                    format!(
                        "{} は繰り返しに使えません（リスト・範囲・辞書・文字列が使えます）",
                        other.type_name()
                    ),
                    format!(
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
                    format!(
                        "確認に失敗しました: {}\n    左: {}\n    右: {}",
                        src,
                        a.repr(),
                        b.repr()
                    ),
                    format!(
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
            format!("確認に失敗しました: {}", src),
            format!("expectation failed: {}", src),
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
                    other => Err(KError::new(
                        ErrorKind::Type,
                        Some(target.span),
                        format!(
                            "項目（.{}）を設定できるのは辞書だけです（{} には設定できません）",
                            name,
                            other.type_name()
                        ),
                        format!(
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
                "ここには代入できません",
                "cannot assign to this",
            )
            .into()),
        }
    }

    fn import(&mut self, path: &str, span: Span) -> R<Value> {
        let mut p = self.base_dir.join(path);
        if p.extension().is_none() {
            p.set_extension("ktb");
        }
        if p.extension().and_then(|e| e.to_str()) != Some("ktb") {
            return Err(KError::new(
                ErrorKind::Io,
                Some(span),
                format!("読み込めるのは .ktb ファイルだけです（{}）", path),
                format!("only .ktb files can be imported ({})", path),
            )
            .hint(
                format!(
                    "データファイルは {} を宣言して {} などで読みます",
                    crate::caps::needs_line(CapKind::FilesRead, self.lang),
                    self.bname("read_text")
                ),
                format!(
                    "read data files with {} and friends after declaring {}",
                    self.bname("read_text"),
                    crate::caps::needs_line(CapKind::FilesRead, self.lang)
                ),
            )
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
                format!("読み込みが循環しています（{}）", path),
                format!("circular import ({})", path),
            )
            .into());
        }
        let bytes = std::fs::read(&p).map_err(|e| {
            KError::new(
                ErrorKind::Io,
                Some(span),
                format!("「{}」を読み込めません: {}", p.display(), e),
                format!("cannot import '{}': {}", p.display(), e),
            )
        })?;
        let text = match crate::encoding::decode(&bytes) {
            Some((text, _)) => text,
            None => {
                return Err(KError::new(
                    ErrorKind::Io,
                    Some(span),
                    format!("「{}」はテキストとして読めません", p.display()),
                    format!("'{}' cannot be read as text", p.display()),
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
                        Part::Expr(x) => s.push_str(&self.eval(x, env)?.display()),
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
                                format!("範囲（..）の端は整数にします（{} は使えません）", n),
                                format!("range ends must be whole numbers (not {})", n),
                            )
                            .into()
                        }),
                        other => Err(KError::new(
                            ErrorKind::Type,
                            Some(sp),
                            format!(
                                "範囲（..）の端は整数にします（{} は使えません）",
                                other.repr()
                            ),
                            format!("range ends must be whole numbers (not {})", other.repr()),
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
                    ExprKind::Ident(name) => match self.lookup(name, env) {
                        Some(f) => f,
                        None => return Err(self.undefined(name, env, callee.span, true).into()),
                    },
                    _ => self.eval(callee, env)?,
                };
                let argv = self.eval_args(args, env)?;
                self.call_value(&f, argv, e.span)
            }
            ExprKind::Index(obj, idx) => {
                let c = self.eval(obj, env)?;
                let i = self.eval(idx, env)?;
                index_value(&c, &i).at(e.span)
            }
            ExprKind::Field(obj, name) => {
                let recv = self.eval(obj, env)?;
                if let Value::Map(m) = &recv {
                    if let Some(v) = m.borrow().get(name) {
                        return Ok(v.clone());
                    }
                }
                match self.lookup(name, env) {
                    Some(f) if f.is_callable() => self.call_value(&f, vec![recv], e.span),
                    _ => Err(match &recv {
                        Value::Map(m) => missing_key(&m.borrow(), name).at(e.span),
                        other => KError::new(
                            ErrorKind::Name,
                            Some(e.span),
                            format!(
                                "{} には「{}」という項目も関数もありません",
                                other.type_name(),
                                name
                            ),
                            format!(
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
                if let Value::Map(m) = &recv {
                    let f = m.borrow().get(name).cloned();
                    if let Some(f) = f {
                        let argv = self.eval_args(args, env)?;
                        return self.call_value(&f, argv, e.span);
                    }
                }
                match self.lookup(name, env) {
                    Some(f) if f.is_callable() => {
                        let mut argv = Vec::with_capacity(args.len() + 1);
                        argv.push(recv);
                        argv.extend(self.eval_args(args, env)?);
                        self.call_value(&f, argv, e.span)
                    }
                    _ => Err(self.undefined(name, env, e.span, true).into()),
                }
            }
            ExprKind::Lambda(def) => Ok(Value::Func(Rc::new(Closure {
                def: def.clone(),
                env: env.clone(),
            }))),
        }
    }

    fn eval_args(&mut self, args: &[Expr], env: &Env) -> R<Vec<Value>> {
        let mut v = Vec::with_capacity(args.len());
        for a in args {
            v.push(self.eval(a, env)?);
        }
        Ok(v)
    }

    // ---------- calls ----------

    pub fn call_value(&mut self, f: &Value, args: Vec<Value>, span: Span) -> R<Value> {
        match f {
            Value::Func(c) => self.call_closure(c, args, span),
            Value::Builtin(name) => self.call_builtin(name, args, span),
            other => Err(KError::new(
                ErrorKind::Type,
                Some(span),
                format!(
                    "{}（{}）は関数ではないので呼び出せません",
                    other.repr(),
                    other.type_name()
                ),
                format!(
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

    pub fn call_closure(&mut self, c: &Rc<Closure>, args: Vec<Value>, span: Span) -> R<Value> {
        let def = &c.def;
        let fname = def
            .name
            .as_deref()
            .unwrap_or(tr("無名関数", "anonymous function"))
            .to_string();
        if args.len() != def.params.len() {
            let sig = format!("{}({})", fname, def.params.join(", "));
            return Err(KError::new(
                ErrorKind::Type,
                Some(span),
                format!(
                    "{} には引数が {} 個必要ですが、{} 個渡されました",
                    sig,
                    def.params.len(),
                    args.len()
                ),
                format!(
                    "{} takes {} argument(s) but {} were given",
                    sig,
                    def.params.len(),
                    args.len()
                ),
            )
            .into());
        }
        if self.depth >= self.max_depth {
            return Err(KError::new(
                ErrorKind::Limit,
                Some(span),
                format!(
                    "関数の呼び出しが深くなりすぎました（{} 段）",
                    self.max_depth
                ),
                format!(
                    "function calls nested too deeply ({} levels)",
                    self.max_depth
                ),
            )
            .hint(
                "終わらない再帰になっていませんか？ 止まる条件を確認してください",
                "is there a recursion that never stops? check the stopping condition",
            )
            .into());
        }
        let local = new_env(Some(c.env.clone()));
        {
            let mut s = local.borrow_mut();
            for (p, a) in def.params.iter().zip(args) {
                s.vars.insert(
                    p.clone(),
                    Binding {
                        value: a,
                        constant: false,
                    },
                );
            }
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

fn missing_key(m: &MapData, key: &str) -> KError {
    let e = KError::new(
        ErrorKind::Name,
        None,
        format!("辞書に「{}」という項目はありません", key),
        format!("the map has no key '{}'", key),
    );
    match diag::suggest(key, m.keys().iter().map(|k| &**k)) {
        Some(s) => e.hint(
            format!("もしかして: {}", s),
            format!("did you mean '{}'?", s),
        ),
        None => e.hint(
            format!(
                "無いかもしれない項目は {}(辞書, \"キー\", 既定値) で取り出せます",
                keywords::builtin("get")
            ),
            format!(
                "use {}(map, \"key\", default) for keys that may be missing",
                keywords::builtin("get")
            ),
        ),
    }
}

fn map_key(i: &Value) -> Result<Rc<str>, KError> {
    match i {
        Value::Str(s) => Ok(s.clone()),
        Value::Num(n) => Ok(Rc::from(n.to_string())),
        other => Err(KError::new(
            ErrorKind::Type,
            None,
            format!(
                "辞書のキーには文字列を使います（{} は使えません）",
                other.type_name()
            ),
            format!("map keys must be strings (not a {})", other.type_name()),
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
            format!("位置は整数で指定します（{} は使えません）", i.repr()),
            format!("positions must be whole numbers (not {})", i.repr()),
        )
    })?;
    if k == 0 {
        return Err(KError::new(
            ErrorKind::Index,
            None,
            "位置は 1 から数えます（[0] はありません）",
            "positions start at 1 (there is no [0])",
        )
        .hint(
            "最初は [1]、最後は [-1] です",
            "the first item is [1] and the last is [-1]",
        ));
    }
    let n = len as i64;
    let idx = if k > 0 { k - 1 } else { n + k };
    if idx < 0 || idx >= n {
        return Err(if n == 0 {
            KError::new(
                ErrorKind::Index,
                None,
                format!("空なので位置 {} はありません", k),
                format!("it is empty, so there is no position {}", k),
            )
        } else {
            KError::new(
                ErrorKind::Index,
                None,
                format!("位置 {} は範囲外です（要素は {} 個）", k, n),
                format!("position {} is out of range (there are {} items)", k, n),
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
            format!("{} には [ ] で位置を指定できません", other.type_name()),
            format!("cannot index a {} with [ ]", other.type_name()),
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
            "文字列の一部は書き換えられません",
            "strings cannot be changed in place",
        )
        .hint(
            "replace(文字列, \"古い\", \"新しい\") で新しい文字列を作ります",
            "make a new string with replace(s, old, new)",
        )),
        other => Err(KError::new(
            ErrorKind::Type,
            None,
            format!("{} には [ ] で代入できません", other.type_name()),
            format!("cannot assign into a {} with [ ]", other.type_name()),
        )),
    }
}
