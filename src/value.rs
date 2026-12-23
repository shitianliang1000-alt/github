//! Runtime values.

use crate::ast::{ClassDef, FieldDef, FnDef};
use crate::num::Num;
use crate::ops::percent_plain;
use crate::units::{self, Unit};
use std::cell::RefCell;
use std::cmp::Ordering;
use std::collections::HashMap;
use std::rc::Rc;

pub type Env = Rc<RefCell<Scope>>;

#[derive(Default)]
pub struct Scope {
    pub vars: HashMap<Rc<str>, Binding>,
    pub parent: Option<Env>,
}

#[derive(Clone)]
pub struct Binding {
    pub value: Value,
    pub constant: bool,
}

pub fn new_env(parent: Option<Env>) -> Env {
    Rc::new(RefCell::new(Scope {
        vars: HashMap::new(),
        parent,
    }))
}

pub struct Closure {
    pub def: Rc<FnDef>,
    pub env: Env,
}

/// A class, made when its definition runs.
pub struct ClassVal {
    pub def: Rc<ClassDef>,
    pub parent: Option<Rc<ClassVal>>,
    /// Every field, the parent's first, with the scope its default value
    /// is worked out in.
    pub fields: Vec<(FieldDef, Env)>,
    /// Every method, the parent's first; a method of the same name
    /// replaces the parent's.
    pub methods: Vec<Rc<Closure>>,
}

impl ClassVal {
    pub fn name(&self) -> &Rc<str> {
        &self.def.name
    }

    pub fn field_index(&self, name: &str) -> Option<usize> {
        self.fields.iter().position(|(f, _)| &*f.name == name)
    }

    pub fn method(&self, name: &str) -> Option<Rc<Closure>> {
        self.methods
            .iter()
            .find(|m| m.def.name.as_deref() == Some(name))
            .cloned()
    }

    /// Is this class `other`, or made from it?
    pub fn is_a(self: &Rc<ClassVal>, other: &Rc<ClassVal>) -> bool {
        let mut cur = Some(self.clone());
        while let Some(c) = cur {
            if Rc::ptr_eq(&c, other) {
                return true;
            }
            cur = c.parent.clone();
        }
        false
    }

    /// How to make one: `Account(owner, balance = 0円)`.
    pub fn signature(&self) -> String {
        let fields: Vec<String> = self
            .fields
            .iter()
            .map(|(f, _)| match &f.default {
                Some(d) => match crate::diag::snippet(d.span) {
                    Some(text) => format!("{} = {}", f.name, text),
                    None => format!("{} = …", f.name),
                },
                None => f.name.to_string(),
            })
            .collect();
        format!("{}({})", self.def.name, fields.join(", "))
    }

    /// Names of the fields and methods, for suggestions.
    pub fn member_names(&self) -> Vec<String> {
        let mut names: Vec<String> = self
            .fields
            .iter()
            .map(|(f, _)| f.name.to_string())
            .collect();
        for m in &self.methods {
            if let Some(n) = &m.def.name {
                names.push(n.to_string());
            }
        }
        names
    }
}

/// An object: the values of its class's fields, in the same order.
pub struct ObjData {
    pub class: Rc<ClassVal>,
    pub values: Vec<Value>,
}

/// An insertion-ordered string-keyed map.
#[derive(Clone, Default)]
pub struct MapData {
    keys: Vec<Rc<str>>,
    vals: Vec<Value>,
    index: HashMap<Rc<str>, usize>,
    /// What other names give where there is no such key: 年 and año in the
    /// map of `now()`, whose key is `year` in a program of any language.
    others: Option<Rc<Vec<(&'static str, Value)>>>,
}

impl MapData {
    pub fn new() -> MapData {
        MapData::default()
    }

    /// The map with more names to find things under.
    pub fn with_other_names(self, others: Vec<(&'static str, Value)>) -> MapData {
        MapData {
            others: Some(Rc::new(others)),
            ..self
        }
    }

    pub fn get(&self, k: &str) -> Option<&Value> {
        match self.index.get(k) {
            Some(&i) => Some(&self.vals[i]),
            None => self.other(k),
        }
    }

    fn other(&self, k: &str) -> Option<&Value> {
        let mut others = self.others.as_ref()?.iter();
        others.find(|(name, _)| *name == k).map(|(_, v)| v)
    }

    pub fn set(&mut self, k: Rc<str>, v: Value) {
        match self.index.get(&k) {
            Some(&i) => self.vals[i] = v,
            None => {
                self.index.insert(k.clone(), self.keys.len());
                self.keys.push(k);
                self.vals.push(v);
            }
        }
    }

    pub fn remove(&mut self, k: &str) -> Option<Value> {
        let i = self.index.remove(k)?;
        self.keys.remove(i);
        let v = self.vals.remove(i);
        for (j, key) in self.keys.iter().enumerate().skip(i) {
            self.index.insert(key.clone(), j);
        }
        Some(v)
    }

    pub fn len(&self) -> usize {
        self.keys.len()
    }

    pub fn is_empty(&self) -> bool {
        self.keys.is_empty()
    }

    pub fn contains(&self, k: &str) -> bool {
        self.index.contains_key(k) || self.other(k).is_some()
    }

    pub fn iter(&self) -> impl Iterator<Item = (&Rc<str>, &Value)> {
        self.keys.iter().zip(self.vals.iter())
    }

    pub fn keys(&self) -> &[Rc<str>] {
        &self.keys
    }
}

#[derive(Clone)]
pub enum Value {
    Nil,
    Bool(bool),
    Num(Num),
    /// A number with a unit.
    Qty(Num, Rc<Unit>),
    Str(Rc<str>),
    List(Rc<RefCell<Vec<Value>>>),
    Map(Rc<RefCell<MapData>>),
    /// Integer range, both ends inclusive (`1..3` is 1, 2, 3).
    Range(i64, i64),
    Func(Rc<Closure>),
    Builtin(&'static str),
    Class(Rc<ClassVal>),
    Object(Rc<RefCell<ObjData>>),
}

impl Value {
    pub fn str(s: &str) -> Value {
        Value::Str(Rc::from(s))
    }

    pub fn int(n: i64) -> Value {
        Value::Num(Num::int(n))
    }

    pub fn list(v: Vec<Value>) -> Value {
        Value::List(Rc::new(RefCell::new(v)))
    }

    pub fn map(m: MapData) -> Value {
        Value::Map(Rc::new(RefCell::new(m)))
    }

    pub fn qty(n: Num, u: Unit) -> Value {
        if u.terms.is_empty() {
            Value::Num(n)
        } else {
            Value::Qty(n, Rc::new(u))
        }
    }

    pub fn percent(n: Num) -> Value {
        Value::Qty(n, Rc::new(units::percent()))
    }

    pub fn is_percent(&self) -> bool {
        matches!(self, Value::Qty(_, u) if u.is_percent())
    }

    /// Type name in the current message language.
    pub fn type_name(&self) -> String {
        match self {
            Value::Nil => t!("nil"),
            Value::Bool(_) => t!("bool"),
            Value::Num(_) => t!("number"),
            Value::Qty(_, u) if u.is_percent() => t!("percent"),
            Value::Qty(_, u) => format!("{} ({})", t!("quantity"), u.display()),
            Value::Str(_) => t!("string"),
            Value::List(_) | Value::Range(..) => t!("list"),
            Value::Map(_) => t!("map"),
            Value::Func(_) | Value::Builtin(_) => t!("function"),
            Value::Class(_) => crate::keywords::kw(crate::keywords::Kw::Class).to_string(),
            Value::Object(o) => o.borrow().class.name().to_string(),
        }
    }

    /// Stable English type name for the `type()` builtin.
    pub fn type_id(&self) -> &'static str {
        match self {
            Value::Nil => "nil",
            Value::Bool(_) => "bool",
            Value::Num(_) => "number",
            Value::Qty(_, u) if u.is_percent() => "percent",
            Value::Qty(..) => "quantity",
            Value::Str(_) => "string",
            Value::List(_) | Value::Range(..) => "list",
            Value::Map(_) => "map",
            Value::Func(_) | Value::Builtin(_) => "function",
            Value::Class(_) => "class",
            Value::Object(_) => "object",
        }
    }

    /// How `print` shows a value.
    pub fn display(&self) -> String {
        match self {
            Value::Str(s) => s.to_string(),
            _ => self.repr(),
        }
    }

    /// How a value is shown inside a list or map (strings quoted).
    pub fn repr(&self) -> String {
        self.repr_depth(0)
    }

    fn repr_depth(&self, depth: usize) -> String {
        if depth > 64 {
            return "…".into();
        }
        match self {
            Value::Nil => "nil".into(),
            Value::Bool(b) => if *b { "true" } else { "false" }.into(),
            Value::Num(n) => n.to_string(),
            Value::Qty(n, u) => u.format_value(n),
            Value::Str(s) => quote(s),
            Value::List(l) => {
                let items: Vec<String> =
                    l.borrow().iter().map(|v| v.repr_depth(depth + 1)).collect();
                format!("[{}]", items.join(", "))
            }
            Value::Map(m) => {
                let m = m.borrow();
                if m.is_empty() {
                    return "{}".into();
                }
                let items: Vec<String> = m
                    .iter()
                    .map(|(k, v)| format!("{}: {}", key_repr(k), v.repr_depth(depth + 1)))
                    .collect();
                format!("{{{}}}", items.join(", "))
            }
            Value::Range(a, b) => format!("{}..{}", a, b),
            Value::Func(c) => match &c.def.name {
                Some(n) => format!("<{} {}>", t!("fn"), n),
                None => format!("<{}>", t!("fn")),
            },
            Value::Builtin(n) => format!("<{} {}>", t!("builtin"), n),
            Value::Class(c) => format!(
                "<{} {}>",
                crate::keywords::kw(crate::keywords::Kw::Class),
                c.name()
            ),
            Value::Object(o) => {
                let o = o.borrow();
                let items: Vec<String> = o
                    .class
                    .fields
                    .iter()
                    .zip(o.values.iter())
                    .map(|((f, _), v)| format!("{}: {}", f.name, v.repr_depth(depth + 1)))
                    .collect();
                format!("{}({})", o.class.name(), items.join(", "))
            }
        }
    }

    /// Materialize list-like values (lists and ranges).
    pub fn as_list(&self) -> Option<Vec<Value>> {
        match self {
            Value::List(l) => Some(l.borrow().clone()),
            Value::Range(a, b) => {
                if b < a {
                    Some(Vec::new())
                } else {
                    Some((*a..=*b).map(Value::int).collect())
                }
            }
            _ => None,
        }
    }

    pub fn is_callable(&self) -> bool {
        matches!(self, Value::Func(_) | Value::Builtin(_) | Value::Class(_))
    }
}

/// Map keys print bare when they look like names (`{名前: "太郎"}`).
fn key_repr(k: &str) -> String {
    let mut chars = k.chars();
    let ok = match chars.next() {
        Some(c) => {
            (c.is_alphabetic() || c == '_') && k.chars().all(|c| c.is_alphanumeric() || c == '_')
        }
        None => false,
    };
    if ok {
        k.to_string()
    } else {
        quote(k)
    }
}

pub fn quote(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\t' => out.push_str("\\t"),
            '{' => out.push_str("\\{"),
            '}' => out.push_str("\\}"),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

/// Structural equality (quantities compare by physical amount).
pub fn equal(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Nil, Value::Nil) => true,
        (Value::Bool(x), Value::Bool(y)) => x == y,
        (Value::Num(x), Value::Num(y)) => x.num_eq(y),
        (Value::Qty(x, u), Value::Qty(y, v)) => match units::convert(y, v, u) {
            Some(y2) => x.num_eq(&y2),
            None => false,
        },
        (Value::Qty(x, u), Value::Num(y)) | (Value::Num(y), Value::Qty(x, u)) if u.is_percent() => {
            percent_plain(x, u).num_eq(y)
        }
        (Value::Qty(x, _), Value::Num(y)) | (Value::Num(y), Value::Qty(x, _)) if y.is_zero() => {
            x.is_zero()
        }
        (Value::Str(x), Value::Str(y)) => x == y,
        (Value::List(_) | Value::Range(..), Value::List(_) | Value::Range(..)) => {
            if let (Value::Range(a1, b1), Value::Range(a2, b2)) = (a, b) {
                return a1 == a2 && b1 == b2;
            }
            let (x, y) = (a.as_list().unwrap(), b.as_list().unwrap());
            x.len() == y.len() && x.iter().zip(y.iter()).all(|(p, q)| equal(p, q))
        }
        (Value::Map(x), Value::Map(y)) => {
            let (x, y) = (x.borrow(), y.borrow());
            x.len() == y.len() && x.iter().all(|(k, v)| y.get(k).is_some_and(|w| equal(v, w)))
        }
        (Value::Func(x), Value::Func(y)) => Rc::ptr_eq(x, y),
        (Value::Builtin(x), Value::Builtin(y)) => x == y,
        (Value::Class(x), Value::Class(y)) => Rc::ptr_eq(x, y),
        (Value::Object(x), Value::Object(y)) => {
            if Rc::ptr_eq(x, y) {
                return true;
            }
            let (x, y) = (x.borrow(), y.borrow());
            Rc::ptr_eq(&x.class, &y.class)
                && x.values
                    .iter()
                    .zip(y.values.iter())
                    .all(|(p, q)| equal(p, q))
        }
        _ => false,
    }
}

/// Ordering for sorting and `<`; `None` when the values cannot be compared.
pub fn compare(a: &Value, b: &Value) -> Option<Ordering> {
    match (a, b) {
        (Value::Num(x), Value::Num(y)) => Some(x.cmp(y)),
        (Value::Qty(x, u), Value::Qty(y, v)) => units::convert(y, v, u).map(|y2| x.cmp(&y2)),
        (Value::Qty(x, u), Value::Num(y)) if u.is_percent() => Some(percent_plain(x, u).cmp(y)),
        (Value::Num(x), Value::Qty(y, u)) if u.is_percent() => Some(x.cmp(&percent_plain(y, u))),
        (Value::Qty(x, _), Value::Num(y)) if y.is_zero() => Some(x.cmp(y)),
        (Value::Num(x), Value::Qty(y, _)) if x.is_zero() => Some(x.cmp(y)),
        (Value::Str(x), Value::Str(y)) => Some(x.cmp(y)),
        (Value::Bool(x), Value::Bool(y)) => Some(x.cmp(y)),
        (Value::List(_) | Value::Range(..), Value::List(_) | Value::Range(..)) => {
            let (x, y) = (a.as_list().unwrap(), b.as_list().unwrap());
            for (p, q) in x.iter().zip(y.iter()) {
                match compare(p, q)? {
                    Ordering::Equal => continue,
                    o => return Some(o),
                }
            }
            Some(x.len().cmp(&y.len()))
        }
        _ => None,
    }
}
