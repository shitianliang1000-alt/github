//! Static checks and analysis, run before a program starts:
//!
//! * names that are never defined (typos) — with "did you mean …?"
//! * built-in functions that need a permission the program did not declare
//! * what each function *does* (reads files, prints, uses randomness …),
//!   for `lang explain`

use crate::ast::*;
use crate::caps::{builtin_cap, collect_needs, needs_line, CapKind, Need};
use crate::diag::{self, ErrorKind, KError, Lang, Span};
use crate::interp::{all_builtin_names, builtin_canonical, is_constant_name};
use crate::keywords;
use crate::lexer::Tok;
use crate::natural::{self, Reading, Target};
use crate::num::Num;
use crate::ops::percent_plain;
use crate::units;
use std::collections::{BTreeSet, HashMap, HashSet};

#[derive(Clone, Copy)]
pub enum Node<'a> {
    Stmt(&'a Stmt),
    Expr(&'a Expr),
}

/// Visit every statement and expression. With `skip_fn_bodies`, the
/// bodies of named `fn` declarations are not entered.
pub fn walk<'a>(stmts: &'a [Stmt], skip_fn_bodies: bool, f: &mut dyn FnMut(Node<'a>)) {
    for s in stmts {
        walk_stmt(s, skip_fn_bodies, f);
    }
}

fn walk_stmt<'a>(s: &'a Stmt, skip: bool, f: &mut dyn FnMut(Node<'a>)) {
    f(Node::Stmt(s));
    match &s.kind {
        StmtKind::Let { value, .. } => walk_expr(value, f),
        StmtKind::Assign { target, value, .. } => {
            walk_expr(target, f);
            walk_expr(value, f);
        }
        StmtKind::Expr(e) | StmtKind::Expect(e) | StmtKind::Throw(e) => walk_expr(e, f),
        StmtKind::Fn(def) => {
            walk_defaults(def, f);
            if !skip {
                walk(&def.body, skip, f);
            }
        }
        StmtKind::Return(e) => {
            if let Some(e) = e {
                walk_expr(e, f);
            }
        }
        StmtKind::If { cond, then, els } => {
            walk_expr(cond, f);
            walk(then, skip, f);
            if let Some(els) = els {
                walk(els, skip, f);
            }
        }
        StmtKind::While { cond, body } => {
            walk_expr(cond, f);
            walk(body, skip, f);
        }
        StmtKind::Repeat { count, body } => {
            if let Some(c) = count {
                walk_expr(c, f);
            }
            walk(body, skip, f);
        }
        StmtKind::For { iter, body, .. } => {
            walk_expr(iter, f);
            walk(body, skip, f);
        }
        StmtKind::Test { body, .. } | StmtKind::Block(body) => walk(body, skip, f),
        StmtKind::Try {
            body,
            handler,
            finally,
            ..
        } => {
            walk(body, skip, f);
            for b in [handler, finally].into_iter().flatten() {
                walk(b, skip, f);
            }
        }
        StmtKind::Class(def) => {
            if let Some(p) = &def.parent {
                walk_expr(p, f);
            }
            for field in &def.fields {
                if let Some(d) = &field.default {
                    walk_expr(d, f);
                }
            }
            for m in &def.methods {
                walk_defaults(m, f);
                if !skip {
                    walk(&m.body, skip, f);
                }
            }
        }
        StmtKind::Break | StmtKind::Continue | StmtKind::Needs { .. } | StmtKind::Import { .. } => {
        }
    }
}

fn walk_defaults<'a>(def: &'a FnDef, f: &mut dyn FnMut(Node<'a>)) {
    for d in def.defaults.iter().flatten() {
        walk_expr(d, f);
    }
}

fn walk_expr<'a>(e: &'a Expr, f: &mut dyn FnMut(Node<'a>)) {
    f(Node::Expr(e));
    match &e.kind {
        ExprKind::Interp(parts) => {
            for p in parts {
                if let Part::Expr(x) = p {
                    walk_expr(x, f);
                }
            }
        }
        ExprKind::List(items) => items.iter().for_each(|x| walk_expr(x, f)),
        ExprKind::Map(pairs) => pairs.iter().for_each(|(_, x)| walk_expr(x, f)),
        ExprKind::Neg(x)
        | ExprKind::Not(x)
        | ExprKind::Percent(x)
        | ExprKind::Convert(x, _)
        | ExprKind::Field(x, _) => walk_expr(x, f),
        ExprKind::Bin(_, a, b)
        | ExprKind::And(a, b)
        | ExprKind::Or(a, b)
        | ExprKind::Range(a, b, _)
        | ExprKind::Index(a, b) => {
            walk_expr(a, f);
            walk_expr(b, f);
        }
        ExprKind::Cmp(first, rest) => {
            walk_expr(first, f);
            rest.iter().for_each(|(_, x)| walk_expr(x, f));
        }
        ExprKind::Call(callee, args) => {
            walk_expr(callee, f);
            args.iter().for_each(|x| walk_expr(x, f));
        }
        ExprKind::Method(obj, _, args) => {
            walk_expr(obj, f);
            args.iter().for_each(|x| walk_expr(x, f));
        }
        ExprKind::Lambda(def) => {
            walk_defaults(def, f);
            walk(&def.body, false, f)
        }
        ExprKind::Named(_, x) => walk_expr(x, f),
        ExprKind::Match(subject, arms) => {
            walk_expr(subject, f);
            for arm in arms {
                arm.patterns.iter().for_each(|p| walk_expr(p, f));
                walk(&arm.body, false, f);
            }
        }
        ExprKind::Num(_)
        | ExprKind::Qty(..)
        | ExprKind::Str(_)
        | ExprKind::Bool(_)
        | ExprKind::Nil
        | ExprKind::SelfRef
        | ExprKind::Ident(_) => {}
    }
}

pub fn import_name(path: &str, alias: &Option<std::rc::Rc<str>>) -> String {
    match alias {
        Some(a) => a.to_string(),
        None => std::path::Path::new(path)
            .file_stem()
            .map(|s| s.to_string_lossy().to_string())
            .unwrap_or_else(|| path.to_string()),
    }
}

/// Every name the program defines anywhere (variables, functions,
/// parameters, loop variables, imports).
pub fn defined_names(stmts: &[Stmt]) -> HashSet<String> {
    let mut names = HashSet::new();
    walk(stmts, false, &mut |n| {
        names.extend(names_defined_by(n));
        for def in functions_of(n) {
            names.extend(def.params.iter().map(|p| p.to_string()));
        }
    });
    names
}

/// The names that a statement gives to things, without parameters.
fn names_defined_by(n: Node) -> Vec<String> {
    let Node::Stmt(s) = n else { return Vec::new() };
    match &s.kind {
        StmtKind::Let { name, .. } => vec![name.to_string()],
        // `x = …` creates x; `x += …` needs an x that already exists.
        StmtKind::Assign {
            target, op: None, ..
        } => match &target.kind {
            ExprKind::Ident(name) => vec![name.to_string()],
            _ => Vec::new(),
        },
        StmtKind::Fn(def) => def.name.iter().map(|n| n.to_string()).collect(),
        StmtKind::For { var, var2, .. } => {
            let more = var2.iter().map(|v| v.to_string());
            std::iter::once(var.to_string()).chain(more).collect()
        }
        StmtKind::Try { var: Some(v), .. } => vec![v.to_string()],
        StmtKind::Import { path, alias } => vec![import_name(path, alias)],
        StmtKind::Class(def) => vec![def.name.to_string()],
        _ => Vec::new(),
    }
}

/// The functions that a statement or an expression is made of.
fn functions_of(n: Node<'_>) -> Vec<&FnDef> {
    match n {
        Node::Stmt(s) => match &s.kind {
            StmtKind::Fn(def) => vec![&**def],
            StmtKind::Class(def) => def.methods.iter().map(|m| &**m).collect(),
            _ => Vec::new(),
        },
        Node::Expr(e) => match &e.kind {
            ExprKind::Lambda(def) => vec![&**def],
            _ => Vec::new(),
        },
    }
}

/// Where each name can be used: in the function at a place, or everywhere.
fn places_of_names(
    stmts: &[Stmt],
    place: Option<Span>,
    places: &mut HashMap<String, Vec<Option<Span>>>,
) {
    let mut function: Option<Span> = None;
    walk(stmts, true, &mut |n| {
        let span = match n {
            Node::Stmt(s) => s.span,
            Node::Expr(e) => e.span,
        };
        if function.is_some_and(|f| f.start <= span.start && span.end <= f.end) {
            return;
        }
        for name in names_defined_by(n) {
            places.entry(name).or_default().push(place);
        }
        for def in functions_of(n) {
            function = Some(span);
            for p in &def.params {
                places.entry(p.to_string()).or_default().push(Some(span));
            }
            places_of_names(&def.body, Some(span), places);
        }
    });
}

/// Is this method name one the language gives a meaning to (`str`, `init`)?
pub fn is_special_method(name: &str) -> bool {
    keywords::is_init_name(name) || builtin_canonical(name) == Some("str")
}

/// The fields and methods of every class (reached with a dot: `a.owner`),
/// except the special methods.
pub fn member_names(stmts: &[Stmt]) -> HashSet<String> {
    let mut names = HashSet::new();
    for s in stmts {
        if let StmtKind::Class(def) = &s.kind {
            names.extend(def.fields.iter().map(|f| f.name.to_string()));
            for m in &def.methods {
                if let Some(n) = &m.name {
                    if !is_special_method(n) {
                        names.insert(n.to_string());
                    }
                }
            }
        }
    }
    names
}

/// The names that the program gives to parts of its own maps: `env` in
/// `{env: "test"}` and in `config.env = "live"`.
fn key_names(stmts: &[Stmt]) -> HashSet<String> {
    let mut names = HashSet::new();
    walk(stmts, false, &mut |n| match n {
        Node::Expr(e) => {
            if let ExprKind::Map(pairs) = &e.kind {
                names.extend(pairs.iter().map(|(k, _)| k.to_string()));
            }
        }
        Node::Stmt(s) => {
            if let StmtKind::Assign { target, .. } = &s.kind {
                if let ExprKind::Field(_, name) = &target.kind {
                    names.insert(name.to_string());
                }
            }
        }
    });
    names
}

/// The canonical builtin a name refers to, unless the program redefines it.
fn builtin_use(name: &str, defined: &HashSet<String>) -> Option<&'static str> {
    if defined.contains(name) {
        return None;
    }
    builtin_canonical(name)
}

/// How a word used as a function is read when it is not a name: another
/// word for a built-in (`show`, `見せる`), or a verb with an ending
/// (`表示して`, `挨拶する` for the program's own `挨拶`).
pub fn callee_reading(name: &str, defined: &HashSet<String>) -> Option<Reading> {
    if defined.contains(name) || builtin_canonical(name).is_some() || is_constant_name(name) {
        return None;
    }
    natural::resolve(name, &|n| defined.contains(n))
}

/// The built-in a function name stands for, read as `callee_reading` does.
fn callee_builtin(name: &str, defined: &HashSet<String>) -> Option<&'static str> {
    builtin_use(name, defined).or_else(|| match callee_reading(name, defined)?.target {
        Target::Builtin(c) => Some(c),
        Target::Own(_) => None,
    })
}

/// The spans of the names that are called (`f` in `f(x)`), as (start, end).
fn callee_spans(stmts: &[Stmt]) -> HashSet<(u32, u32)> {
    let mut spans = HashSet::new();
    walk(stmts, false, &mut |n| {
        if let Node::Expr(e) = n {
            if let ExprKind::Call(callee, _) = &e.kind {
                if let ExprKind::Ident(_) = &callee.kind {
                    spans.insert((callee.span.start, callee.span.end));
                }
            }
        }
    });
    spans
}

pub struct Report {
    pub errors: Vec<KError>,
    pub warnings: Vec<KError>,
    /// Changes that would mend some of the errors, for `lang fix`.
    pub fixes: Vec<Fix>,
}

/// A change that mends a problem: the text in `span` becomes `text` (a
/// span that covers nothing is an insertion).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Fix {
    pub span: Span,
    pub text: String,
    /// The error it mends: its place in `Report::errors`.
    pub error: usize,
}

/// Where a `needs` line goes: after a first line that starts the file
/// (`#!…`) or picks its language (`# lang: …`).
fn needs_insert_at(src: &str) -> usize {
    let mut at = 0;
    for line in src.split_inclusive('\n') {
        let t = line.trim();
        if t.starts_with("#!") || keywords::pragma_langs(t).is_some() {
            at += line.len();
        } else {
            break;
        }
    }
    at
}

/// Check a program. `extra` are names known from earlier input (REPL).
pub fn check(prog: &Program, extra: &HashSet<String>) -> Report {
    let mut errors = Vec::new();
    let mut warnings = Vec::new();
    let mut fixes = Vec::new();
    let source = diag::source(prog.file).map(|(_, text)| text);
    let program_lang = source.as_deref().and_then(main_language).unwrap_or("en");
    let needs_at = source.as_deref().map(needs_insert_at).unwrap_or(0);
    // The fix found for each misspelled name, for its other places, and
    // the error that reports the name.
    let mut name_fixes: HashMap<String, (Option<String>, usize)> = HashMap::new();
    let mut defined = defined_names(&prog.stmts);
    defined.extend(extra.iter().cloned());
    // Fields of a class, to point out `balance` written for `self.balance`.
    let mut fields: HashSet<String> = HashSet::new();
    for s in &prog.stmts {
        if let StmtKind::Class(def) = &s.kind {
            fields.extend(def.fields.iter().map(|f| f.name.to_string()));
        }
    }
    // A method `obj.save()` is the class's own, not the built-in `save`, and
    // `config.env` is what the program calls env in its maps. If it is the
    // function after all, the program stops there for want of permission.
    let mut members = member_names(&prog.stmts);
    members.extend(key_names(&prog.stmts));

    let needs = match collect_needs(prog) {
        Ok(n) => n,
        Err(e) => {
            errors.push(e);
            Vec::new()
        }
    };
    let declared: HashSet<CapKind> = needs.iter().map(|n| n.kind).collect();
    let mut used_caps: HashSet<CapKind> = HashSet::new();
    let mut reported: HashSet<String> = HashSet::new();
    // Suggest built-ins only in the languages this program is written in.
    let mut builtin_names: Vec<&'static str> = Vec::new();
    for name in all_builtin_names() {
        if let Some(c) = builtin_canonical(name) {
            let in_lang = prog
                .langs
                .iter()
                .chain(std::iter::once(&"en"))
                .chain(prog.lang.iter())
                .any(|l| keywords::builtin_in(c, l) == name);
            if in_lang {
                builtin_names.push(name);
            }
        }
    }

    // Names that imported files are reached through (道具 in 道具.税込み).
    let modules: Vec<String> = prog
        .stmts
        .iter()
        .filter_map(|s| match &s.kind {
            StmtKind::Import { path, alias } => Some(import_name(path, alias)),
            _ => None,
        })
        .collect();

    // The folder each kind of file access first uses, read from a literal
    // path (read_text("./notes/a.txt") → ./notes), to suggest a needs line.
    let mut folders: HashMap<CapKind, String> = HashMap::new();
    walk(&prog.stmts, false, &mut |n| {
        let Node::Expr(e) = n else { return };
        let ExprKind::Call(callee, args) = &e.kind else {
            return;
        };
        let (ExprKind::Ident(name), Some(first)) = (&callee.kind, args.first()) else {
            return;
        };
        let ExprKind::Str(path) = &first.kind else {
            return;
        };
        let Some(c) = callee_builtin(name, &defined) else {
            return;
        };
        if let Some(cap) = builtin_cap(c) {
            let folder = if c == "list_files" {
                path.to_string()
            } else {
                match std::path::Path::new(&**path).parent() {
                    Some(p) if !p.as_os_str().is_empty() => p.display().to_string(),
                    _ => ".".to_string(),
                }
            };
            folders.entry(cap).or_insert(folder);
        }
    });

    let callees = callee_spans(&prog.stmts);
    walk(&prog.stmts, false, &mut |n| {
        let (name, span, is_call_name) = match n {
            Node::Expr(e) => match &e.kind {
                ExprKind::Ident(name) => (name.clone(), e.span, false),
                ExprKind::Method(_, name, _) | ExprKind::Field(_, name) => {
                    if members.contains(&**name) {
                        return;
                    }
                    (name.clone(), e.span, true)
                }
                _ => return,
            },
            _ => return,
        };
        // A called word that is not a name may be one in other words.
        let called = is_call_name || callees.contains(&(span.start, span.end));
        let reading = if called {
            callee_reading(&name, &defined)
        } else {
            None
        };
        let builtin = builtin_use(&name, &defined).or(match &reading {
            Some(Reading {
                target: Target::Builtin(c),
                ..
            }) => Some(*c),
            _ => None,
        });
        if let Some(c) = builtin {
            if let Some(cap) = builtin_cap(c) {
                used_caps.insert(cap);
                if !declared.contains(&cap) && reported.insert(format!("cap:{}", cap.canonical())) {
                    let line = needs_line(cap, program_lang);
                    let example = match cap {
                        CapKind::Env => line,
                        _ => format!(
                            "{} \"{}\"",
                            line,
                            folders.get(&cap).map(String::as_str).unwrap_or("./data")
                        ),
                    };
                    fixes.push(Fix {
                        span: Span::new(prog.file, needs_at, needs_at),
                        text: format!("{}\n", example),
                        error: errors.len(),
                    });
                    errors.push(
                        KError::new(
                            ErrorKind::Capability,
                            Some(span),
                            t!(
                                "using {} requires declaring a permission ({})",
                                name,
                                cap.describe()
                            ),
                        )
                        .hint(t!("add at the top of the file: {}", example)),
                    );
                }
            }
            return;
        }
        if is_call_name || reading.is_some() || defined.contains(&*name) || is_constant_name(&name)
        {
            return;
        }
        if !reported.insert(format!("name:{}", name)) {
            if let Some((Some(text), error)) = name_fixes.get(&*name) {
                fixes.push(Fix {
                    span,
                    text: text.clone(),
                    error: *error,
                });
            }
            return;
        }
        let candidates = defined
            .iter()
            .map(|s| s.as_str())
            .chain(builtin_names.iter().copied());
        let mut e = KError::new(
            ErrorKind::Name,
            Some(span),
            t!("'{}' is never defined", name),
        );
        let suggestion = diag::suggest(&name, candidates);
        let own_name = suggestion.as_ref().is_some_and(|s| defined.contains(s));
        let mut fix = None;
        // もしx: a keyword run together with a name.
        let split = keywords::all_spellings()
            .into_iter()
            .filter(|k| {
                !k.is_ascii()
                    && k.chars().count() >= 2
                    && name.len() > k.len()
                    && name.starts_with(*k)
            })
            .max_by_key(|k| k.len())
            .map(|k| (k, &name[k.len()..]));
        let split_known = split.is_some_and(|(_, rest)| {
            defined.contains(rest)
                || builtin_canonical(rest).is_some()
                || rest.parse::<f64>().is_ok()
        });
        if fields.contains(&*name) {
            e = e.hint(t!(
                "to use the field of the object, write {}.{}",
                keywords::kw(keywords::Kw::SelfRef),
                name
            ));
        } else if crate::units::is_known(&name) {
            e = e.hint(t!(
                "to use it as a unit, write it right after a number (e.g. 5 {0}, €1.65/{0})",
                name
            ));
        } else if let (Some(m), false) = (modules.first(), own_name) {
            e = e.hint(t!(
                "if it comes from an imported file, write {}.{}",
                m,
                name
            ));
        } else if let (Some((kw, rest)), true) = (split, split_known) {
            e = e.hint(t!(
                "maybe a space is missing between '{}' and '{}'",
                kw,
                rest
            ));
            fix = Some(format!("{} {}", kw, rest));
        } else if let Some(s) = suggestion {
            e = e.hint(t!("did you mean '{}'?", s));
            fix = Some(s);
        } else if let Some((kw, rest)) = split {
            e = e.hint(t!(
                "maybe a space is missing between '{}' and '{}'",
                kw,
                rest
            ));
            fix = Some(format!("{} {}", kw, rest));
        }
        if let Some(text) = &fix {
            fixes.push(Fix {
                span,
                text: text.clone(),
                error: errors.len(),
            });
        }
        name_fixes.insert(name.to_string(), (fix, errors.len()));
        errors.push(e);
    });

    let mut unknown: HashSet<String> = HashSet::new();
    let own_units = things_with_their_unit(&prog.stmts);
    let mut places = HashMap::new();
    places_of_names(&prog.stmts, None, &mut places);
    let is_variable = |name: &str, at: Span| {
        let inside = |p: &Option<Span>| match p {
            Some(f) => f.start <= at.start && at.end <= f.end,
            None => true,
        };
        extra.contains(name) || places.get(name).is_some_and(|p| p.iter().any(inside))
    };
    walk(&prog.stmts, false, &mut |n| match n {
        Node::Expr(Expr {
            kind: ExprKind::Bin(BinOp::Mul, a, b),
            span,
        }) => warnings.extend(times_everything(a, b, *span)),
        Node::Expr(Expr {
            kind: ExprKind::Qty(_, unit) | ExprKind::Convert(_, unit),
            span,
        }) => {
            for (def, _) in &unit.terms {
                let name = &*def.name;
                let (divides, meant) = with_the_variable(*span, name);
                let own = def.kind == units::Kind::Custom;
                let hint = |e: KError, meant: Option<String>| match meant {
                    Some(text) => e.hint(t!("to calculate with the variable, write {}", text)),
                    None => e,
                };
                if !is_variable(name, *span) {
                    // A unit, and nothing else.
                } else if own && (divides || !(extra.contains(name) || own_units.contains(name))) {
                    let e = KError::new(
                        ErrorKind::Unit,
                        Some(*span),
                        t!(
                            "'{}' is a variable of this program, so it cannot be a unit",
                            name
                        ),
                    );
                    fixes.extend(meant.clone().map(|text| Fix {
                        span: *span,
                        text,
                        error: errors.len(),
                    }));
                    errors.push(hint(e, meant));
                    continue;
                } else if divides {
                    let e = KError::new(
                        ErrorKind::Unit,
                        Some(*span),
                        t!("'{}' is the unit here, not the variable", name),
                    );
                    warnings.push(hint(e, meant));
                }
                let several = def.name.chars().count() > 1;
                let known = units::in_other_case(&def.name)
                    .filter(|_| def.kind == units::Kind::Custom && several);
                if let Some(known) = known {
                    if unknown.insert(def.name.to_string()) {
                        let e = KError::new(
                            ErrorKind::Unit,
                            Some(*span),
                            t!("'{}' is not a unit that Lang knows", def.name),
                        );
                        warnings.push(e.hint(t!("did you mean '{}'?", known)));
                    }
                }
            }
        }
        _ => {}
    });

    for n in &needs {
        if !used_caps.contains(&n.kind) {
            warnings.push(KError::new(
                ErrorKind::Capability,
                Some(n.span),
                t!(
                    "the declared permission '{}' is never used",
                    n.kind.canonical()
                ),
            ));
        }
    }
    Report {
        errors,
        warnings,
        fixes,
    }
}

/// The names that the program uses for a thing and for its unit:
/// `apples = 5 apples`.
fn things_with_their_unit(stmts: &[Stmt]) -> HashSet<String> {
    let mut names = HashSet::new();
    walk(stmts, false, &mut |n| {
        let Node::Stmt(s) = n else { return };
        let (name, value) = match &s.kind {
            StmtKind::Let { name, value, .. } => (name, value),
            StmtKind::Assign { target, value, .. } => match &target.kind {
                ExprKind::Ident(name) => (name, value),
                _ => return,
            },
            _ => return,
        };
        walk_expr(value, &mut |n| {
            if let Node::Expr(e) = n {
                if let ExprKind::Qty(_, unit) = &e.kind {
                    if unit.terms.iter().any(|(def, _)| def.name == *name) {
                        names.insert(name.to_string());
                    }
                }
            }
        });
    });
    names
}

/// How the amount at `span` is written if a name in it is meant to be the
/// variable: `1000円 / 人数` for `1000円/人数`, and `2 * x` for `2x`; and
/// whether the name stands after / or *.
fn with_the_variable(span: Span, name: &str) -> (bool, Option<String>) {
    let text = diag::source(span.file)
        .and_then(|(_, text)| {
            Some(
                text.get(span.start as usize..span.end as usize)?
                    .to_string(),
            )
        })
        .unwrap_or_default();
    for (at, _) in text.match_indices(name) {
        let (before, rest) = text.split_at(at);
        if let Some(sign) = before.chars().last().filter(|c| "/*·".contains(*c)) {
            let amount = &before[..before.len() - sign.len_utf8()];
            let sign = if sign == '/' { '/' } else { '*' };
            return (true, Some(format!("{} {} {}", amount, sign, rest)));
        }
        let number = before.trim_end();
        let is_plain = |c: char| c.is_ascii_digit() || c == '.' || c == '_';
        if !number.is_empty() && number.chars().all(is_plain) {
            return (false, Some(format!("{} * {}", number, rest)));
        }
    }
    (false, None)
}

/// `x * 100%` is x. People who write it want to see x as a percentage.
fn times_everything(a: &Expr, b: &Expr, span: Span) -> Option<KError> {
    let everything = |e: &Expr| match &e.kind {
        ExprKind::Percent(x) => matches!(&x.kind, ExprKind::Num(n) if *n == Num::int(100)),
        ExprKind::Qty(n, u) => u.is_percent() && percent_plain(n, u) == Num::int(1),
        _ => false,
    };
    let x = match (everything(a), everything(b)) {
        (true, false) => b,
        (false, true) => a,
        _ => return None,
    };
    let (_, text) = diag::source(x.span.file)?;
    let x = text.get(x.span.start as usize..x.span.end as usize)?;
    let e = KError::new(
        ErrorKind::Unit,
        Some(span),
        t!("100% of a number is the number itself"),
    );
    Some(e.hint(t!("to show it as a percentage, write {} -> %", x)))
}

// ---------- effects (for `explain`) ----------

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Effects {
    pub read: bool,
    pub write: bool,
    pub env: bool,
    pub output: bool,
    pub input: bool,
    pub random: bool,
    pub time: bool,
    pub exit: bool,
}

impl Effects {
    fn add_builtin(&mut self, canonical: &str) {
        match canonical {
            "print" => self.output = true,
            "input" => self.input = true,
            "random" | "random_int" | "choice" | "shuffle" => self.random = true,
            "now" | "today" | "sleep" => self.time = true,
            "exit" => self.exit = true,
            other => match builtin_cap(other) {
                Some(CapKind::FilesRead) => self.read = true,
                Some(CapKind::FilesWrite) => self.write = true,
                Some(CapKind::Env) => self.env = true,
                None => {}
            },
        }
    }

    fn merge(&mut self, o: &Effects) -> bool {
        let before = self.clone();
        self.read |= o.read;
        self.write |= o.write;
        self.env |= o.env;
        self.output |= o.output;
        self.input |= o.input;
        self.random |= o.random;
        self.time |= o.time;
        self.exit |= o.exit;
        *self != before
    }

    pub fn is_pure(&self) -> bool {
        *self == Effects::default()
    }

    /// Short descriptions in the current message language.
    pub fn describe(&self) -> Vec<String> {
        let mut v = Vec::new();
        if self.read {
            v.push(t!("reads files"));
        }
        if self.write {
            v.push(t!("writes files"));
        }
        if self.env {
            v.push(t!("reads environment variables"));
        }
        if self.input {
            v.push(t!("reads keyboard input"));
        }
        if self.output {
            v.push(t!("prints to the screen"));
        }
        if self.random {
            v.push(t!("uses randomness"));
        }
        if self.time {
            v.push(t!("uses the clock"));
        }
        if self.exit {
            v.push(t!("may stop the program"));
        }
        v
    }
}

pub struct FnInfo {
    pub name: String,
    pub params: Vec<String>,
    pub span: Span,
    pub effects: Effects,
    /// Variables outside the function that it changes.
    pub outer_writes: Vec<String>,
}

pub struct Analysis {
    pub needs: Vec<Need>,
    pub functions: Vec<FnInfo>,
    pub top: Effects,
    pub units: Vec<String>,
    pub tests: usize,
    pub imports: Vec<String>,
    pub langs: Vec<&'static str>,
}

struct Direct {
    effects: Effects,
    calls: BTreeSet<String>,
}

fn direct(
    stmts: &[Stmt],
    skip: bool,
    defined: &HashSet<String>,
    fn_names: &HashSet<String>,
) -> Direct {
    let mut d = Direct {
        effects: Effects::default(),
        calls: BTreeSet::new(),
    };
    walk(stmts, skip, &mut |n| {
        if let Node::Expr(e) = n {
            let name = match &e.kind {
                ExprKind::Ident(name) | ExprKind::Method(_, name, _) | ExprKind::Field(_, name) => {
                    name
                }
                _ => return,
            };
            if fn_names.contains(&**name) {
                d.calls.insert(name.to_string());
            } else if let Some(c) = builtin_use(name, defined) {
                d.effects.add_builtin(c);
            } else if let Some(r) = callee_reading(name, defined) {
                // 表示して, 挨拶する: other words for a function.
                match r.target {
                    Target::Builtin(c) => d.effects.add_builtin(c),
                    Target::Own(n) if fn_names.contains(&n) => {
                        d.calls.insert(n);
                    }
                    Target::Own(_) => {}
                }
            }
        }
    });
    d
}

/// Names a function body declares for itself.
fn locals(def: &FnDef) -> HashSet<String> {
    let mut l: HashSet<String> = def.params.iter().map(|p| p.to_string()).collect();
    walk(&def.body, false, &mut |n| {
        if let Node::Stmt(s) = n {
            match &s.kind {
                StmtKind::Let { name, .. } => {
                    l.insert(name.to_string());
                }
                StmtKind::For { var, var2, .. } => {
                    l.insert(var.to_string());
                    if let Some(v) = var2 {
                        l.insert(v.to_string());
                    }
                }
                StmtKind::Try { var: Some(v), .. } => {
                    l.insert(v.to_string());
                }
                _ => {}
            }
        }
    });
    l
}

pub fn analyze(prog: &Program) -> Analysis {
    let defined = defined_names(&prog.stmts);
    // (shown name, name it is called by, definition)
    let mut fns: Vec<(String, String, std::rc::Rc<FnDef>)> = Vec::new();
    walk(&prog.stmts, false, &mut |n| {
        if let Node::Stmt(s) = n {
            match &s.kind {
                StmtKind::Fn(def) => {
                    if let Some(name) = &def.name {
                        fns.push((name.to_string(), name.to_string(), def.clone()));
                    }
                }
                StmtKind::Class(c) => {
                    for m in &c.methods {
                        if let Some(name) = &m.name {
                            // Making an object runs its init method.
                            let called = if keywords::is_init_name(name) {
                                c.name.to_string()
                            } else {
                                name.to_string()
                            };
                            fns.push((format!("{}.{}", c.name, name), called, m.clone()));
                        }
                    }
                }
                _ => {}
            }
        }
    });
    let fn_names: HashSet<String> = fns.iter().map(|f| f.1.clone()).collect();

    // Top-level variable names (candidates for "changes an outer variable").
    let mut globals: HashSet<String> = HashSet::new();
    for s in &prog.stmts {
        match &s.kind {
            StmtKind::Let { name, .. } => {
                globals.insert(name.to_string());
            }
            StmtKind::Assign { target, .. } => {
                if let ExprKind::Ident(n) = &target.kind {
                    globals.insert(n.to_string());
                }
            }
            _ => {}
        }
    }

    let mut infos: Vec<(FnInfo, BTreeSet<String>)> = Vec::new();
    for (name, _, def) in &fns {
        let name = name.clone();
        let d = direct(&def.body, false, &defined, &fn_names);
        let local = locals(def);
        let mut outer = BTreeSet::new();
        walk(&def.body, false, &mut |n| {
            if let Node::Stmt(s) = n {
                if let StmtKind::Assign { target, .. } = &s.kind {
                    if let ExprKind::Ident(v) = &target.kind {
                        if !local.contains(&**v) && globals.contains(&**v) {
                            outer.insert(v.to_string());
                        }
                    }
                }
            }
        });
        infos.push((
            FnInfo {
                name,
                params: def.params.iter().map(|p| p.to_string()).collect(),
                span: def.span,
                effects: d.effects,
                outer_writes: outer.into_iter().collect(),
            },
            d.calls,
        ));
    }
    // Propagate effects along calls until nothing changes. A method name
    // stands for every method of that name (which one runs depends on
    // the object).
    let mut index: HashMap<String, Vec<usize>> = HashMap::new();
    for (i, f) in fns.iter().enumerate() {
        index.entry(f.1.clone()).or_default().push(i);
    }
    loop {
        let mut changed = false;
        for i in 0..infos.len() {
            let callees: Vec<usize> = infos[i]
                .1
                .iter()
                .filter_map(|c| index.get(c))
                .flatten()
                .copied()
                .collect();
            for j in callees {
                let e = infos[j].0.effects.clone();
                changed |= infos[i].0.effects.merge(&e);
            }
        }
        if !changed {
            break;
        }
    }
    let top_direct = direct(&prog.stmts, true, &defined, &fn_names);
    let mut top = top_direct.effects;
    for c in &top_direct.calls {
        for &j in index.get(c).into_iter().flatten() {
            let e = infos[j].0.effects.clone();
            top.merge(&e);
        }
    }

    let mut tests = 0;
    let mut imports = Vec::new();
    for s in &prog.stmts {
        match &s.kind {
            StmtKind::Test { .. } => tests += 1,
            StmtKind::Import { path, .. } if !imports.iter().any(|p| p == &**path) => {
                imports.push(path.to_string());
            }
            _ => {}
        }
    }
    let mut units: Vec<String> = Vec::new();
    for u in &prog.info.units {
        if !units.contains(u) {
            units.push(u.clone());
        }
    }
    Analysis {
        needs: collect_needs(prog).unwrap_or_default(),
        functions: infos.into_iter().map(|(f, _)| f).collect(),
        top,
        units,
        tests,
        imports,
        langs: prog.langs.clone(),
    }
}

/// The human languages a program is actually written in, judged by the
/// keywords and built-in names it uses (English always counts as a base).
/// How many keywords and built-in names of each language a program uses,
/// in the order the languages first appear.
fn language_counts(src: &str, file: u32) -> Vec<(&'static str, usize)> {
    let kw = keywords::KeywordSet::for_source(src);
    // A program with a mistake still counts the words on the other lines, so
    // that the error about the mistake comes in the program's language.
    let toks = crate::lexer::lex_past_errors(src, file, &kw);
    let declared = keywords::pragma_langs(src).is_some();
    let mut counts: Vec<(&'static str, usize)> = Vec::new();
    // Names that more than one language uses ("ordenar" is Spanish and
    // Portuguese) wait until the other words have been counted.
    let mut shared: Vec<Vec<&'static str>> = Vec::new();
    for (i, t) in toks.iter().enumerate() {
        let text = match src.get(t.span.start as usize..t.span.end as usize) {
            Some(x) => x,
            None => continue,
        };
        match &t.tok {
            Tok::Kw(_) => {
                // A keyword that is also an English one (`test` in French)
                // counts for the program's own language.
                let mut langs = kw.langs.iter().filter(|l| **l != "en").chain(["en"].iter());
                if let Some(l) = langs.find(|l| keywords::lookup(text, l).is_some()) {
                    count(&mut counts, l);
                }
            }
            Tok::Ident(name) => {
                // A built-in name counts wherever it appears when its
                // language is one the keywords are in. Spanish, French and
                // Portuguese ones count where they are called, unless a
                // `# lang:` line names the languages: a variable called
                // `texto` does not make a program Spanish.
                let called = matches!(toks.get(i + 1), Some(next) if next.tok == Tok::LParen);
                // A unit after a number or a conversion (`35 min`,
                // `-> min/km`) is not the built-in of the same name.
                let unit = i > 0
                    && matches!(
                        toks[i - 1].tok,
                        Tok::Num(_) | Tok::Arrow | Tok::Kw(keywords::Kw::To)
                    );
                if unit && !called {
                    continue;
                }
                let langs: Vec<&'static str> = keywords::builtin_langs(name)
                    .into_iter()
                    .filter(|l| kw.langs.contains(l) || (called && !declared))
                    .collect();
                match langs[..] {
                    [] => {}
                    [l] => count(&mut counts, l),
                    _ => shared.push(langs),
                }
            }
            _ => {}
        }
    }
    // A shared name goes to the language the rest of the program uses
    // most (the first of them when none is used more).
    for langs in shared {
        let times = |l: &&'static str| counts.iter().find(|(x, _)| x == l).map_or(0, |c| c.1);
        if let Some(l) = langs.iter().min_by_key(|l| std::cmp::Reverse(times(l))) {
            count(&mut counts, l);
        }
    }
    counts
}

fn count(counts: &mut Vec<(&'static str, usize)>, lang: &'static str) {
    match counts.iter_mut().find(|(l, _)| *l == lang) {
        Some((_, n)) => *n += 1,
        None => counts.push((lang, 1)),
    }
}

/// The languages a program's keywords and built-in names are in.
pub fn languages_used(src: &str, file: u32) -> Vec<&'static str> {
    let mut used: Vec<&'static str> = language_counts(src, file)
        .into_iter()
        .map(|(l, _)| l)
        .collect();
    if used.is_empty() {
        used.push("en");
    }
    used
}

/// The language most of a program's keywords and built-in names are in,
/// so that hints can show code the way the program itself would spell it.
/// A program that uses none follows its `# lang:` line; None without one.
pub fn main_language(src: &str) -> Option<&'static str> {
    let mut best: Option<(&'static str, usize)> = None;
    for (l, n) in language_counts(src, 0) {
        if n > 0 && best.map_or(true, |(_, m)| n > m) {
            best = Some((l, n));
        }
    }
    best.map(|(l, _)| l)
        .or_else(|| keywords::pragma_langs(src).and_then(|v| v.first().copied()))
}

/// The language messages follow when nobody chose one: a program written
/// in Japanese, Chinese, Korean, Spanish, French or Portuguese gets its
/// messages in that language. A program in English words whose text is
/// Japanese or Korean gets Japanese or Korean messages: whoever wrote it
/// reads that language. `None` when the program does not decide.
pub fn message_lang(src: &str) -> Option<Lang> {
    if let Some(l) = main_language(src).filter(|l| *l != "en") {
        return Lang::from_code(l);
    }
    match keywords::letter_langs(src).first() {
        Some(&"ja") => Some(Lang::Ja),
        Some(&"ko") => Some(Lang::Ko),
        _ => None,
    }
}

/// The line shown when problems stop a program from running.
pub fn not_run_message(problems: usize) -> String {
    if crate::messages::singular(problems) {
        t!("not run: {} problem found.", problems)
    } else {
        t!("not run: {} problems found.", problems)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_main_language_is_the_one_most_words_are_in() {
        assert_eq!(main_language("表示(1)\nprint(2)\n表示(3)"), Some("ja"));
        // Text in strings does not count: only keywords and built-in names.
        assert_eq!(main_language("print(「こんにちは」)"), Some("en"));
        assert_eq!(main_language("x = 1 + 2"), None);
        // Spanish, French and Portuguese functions count where they are
        // called, and a name two languages share goes to the one the rest
        // of the program uses…
        assert_eq!(main_language("imprimir(1)"), Some("es"));
        assert_eq!(main_language("afficher(1)"), Some("fr"));
        assert_eq!(main_language("ordenar(xs)\nmostrar(xs)"), Some("pt"));
        assert_eq!(main_language("ordenar(xs)\nimprimir(xs)"), Some("es"));
        // …but a variable with a Spanish name is only a name.
        assert_eq!(main_language("texto = 1\nprint(texto)"), Some("en"));
        // A program with a mistake still counts the words on other lines…
        assert_eq!(main_language("表示(7 // 2)"), Some("ja"));
        assert_eq!(main_language("開始 = 9時15分\n表示(開始)"), Some("ja"));
        assert_eq!(main_language("x = 'a\ny = 5 & 3\nafficher(x)"), Some("fr"));
        // …and one that uses no words follows its `# lang:` line.
        assert_eq!(main_language("# lang: es\nx = 1 +"), Some("es"));
        assert_eq!(message_lang("# lang: fr\nx = 3 & 4"), Some(Lang::Fr));
        assert_eq!(message_lang("x = 3 & 4"), None);
        assert_eq!(
            languages_used("needs env\n表示(env(\"HOME\"))", 0),
            vec!["en", "ja"]
        );
        // `min` after a number or `->` is minutes, not the function min.
        assert_eq!(
            languages_used("打印(35 min)\n打印(5 km -> min/km)", 0),
            vec!["zh"]
        );
        assert_eq!(languages_used("打印(min(1, 2))", 0), vec!["zh", "en"]);
        // `test` is also the French word.
        assert_eq!(
            languages_used("# lang: fr\ntest \"un\" {\n  vérifier 1 == 1\n}", 0),
            vec!["fr"]
        );
    }
}
