//! Arithmetic and comparison on runtime values, including the rules for
//! units of measure and percentages.
//!
//! * `X + 10%` means "X increased by 10 %" (and `X - 10%` decreased).
//! * `X * 10%` is 10 % of X, a value of the same kind as X: `1000 * 10%`
//!   is 100, `10% * 5000円` is 500円, `50% * 10%` is 5%.
//! * `30% / 3` is 10%; `50% / 25%` is 2.
//! * Quantities of the same dimension are converted before adding:
//!   `1 km + 500 m` is `1.5 km`.
//! * Adding a plain number to a quantity is an error, except 0
//!   (so `total = 0; total += 300円` works).
//! * What could not be added cannot be compared either, not even with `==`:
//!   a unit is missing or wrong.
//! * Temperatures are points on a scale, so two of them are added,
//!   subtracted and divided only when they are on the same one.

use crate::ast::{BinOp, CmpOp};
use crate::builtins::parse_number_text;
use crate::diag::{ErrorKind, KError};
use crate::keywords::{self, Kw};
use crate::num::{Num, NumError};
use crate::units::{self, Unit};
use crate::value::{compare, equal, Value};
use std::cmp::Ordering;
use std::rc::Rc;

pub type OpResult = Result<Value, KError>;

/// Longest string or list that `*` may build.
const MAX_REPEAT: usize = 100_000_000;

fn err(kind: ErrorKind, message: String) -> KError {
    KError::new(kind, None, message)
}

pub fn num_err(e: NumError) -> KError {
    match e {
        NumError::DivByZero => err(ErrorKind::Math, t!("division by zero")),
        NumError::TooLarge => err(ErrorKind::Math, t!("the number became too large")),
        NumError::Domain => err(
            ErrorKind::Math,
            t!("this calculation has no defined result (e.g. square root of a negative number)"),
        ),
    }
}

/// Temperatures of several scales as temperatures of the first one's, for
/// their average. Other values stay as they are.
pub fn on_one_scale(mut values: Vec<Value>) -> Vec<Value> {
    let first = match values.first() {
        Some(Value::Qty(_, u)) if u.is_temperature() => u.clone(),
        _ => return values,
    };
    for v in values.iter_mut() {
        if let Value::Qty(x, u) = v {
            if let Some(y) = units::convert(x, u, &first) {
                *v = Value::Qty(y, first.clone());
            }
        }
    }
    values
}

/// The plain number a percentage stands for: 25% → 0.25, 3割 → 0.3.
pub fn percent_plain(p: &Num, u: &Unit) -> Num {
    p.mul_ratio(&u.terms[0].0.scale)
}

fn is_numeric(v: &Value) -> bool {
    matches!(v, Value::Num(_) | Value::Qty(..))
}

fn scale(v: &Value, f: &Num) -> Value {
    match v {
        Value::Num(x) => Value::Num(x.mul(f)),
        Value::Qty(x, u) => Value::Qty(x.mul(f), u.clone()),
        other => other.clone(),
    }
}

fn dim_name(u: &Unit) -> String {
    u.dim().describe()
}

/// What helps when a calculation meets one of these values: nil, since a
/// table may have empty cells, or a text with a number in it.
pub fn no_number(e: KError, values: &[&Value]) -> KError {
    for v in values {
        match v {
            Value::Nil => {
                return e.hint(t!(
                    "nil means that there is no value, as in an empty cell of a table; check with x != {} first",
                    keywords::kw(Kw::Nil)
                ))
            }
            Value::Str(s) if parse_number_text(s).is_some() => {
                let shown = v.repr();
                let call = format!("{}({})", keywords::builtin("num"), shown);
                return e.hint(t!("{} is text; {} makes a number of it", shown, call));
            }
            _ => {}
        }
    }
    e
}

fn type_error(op: BinOp, x: &Value, y: &Value) -> KError {
    let (a, b) = (x.type_name(), y.type_name());
    let e = err(
        ErrorKind::Type,
        match op {
            BinOp::Add => t!("{} and {} cannot be added", a, b),
            BinOp::Sub => t!("{} and {} cannot be subtracted", a, b),
            BinOp::Mul => t!("{} and {} cannot be multiplied", a, b),
            BinOp::Div => t!("{} and {} cannot be divided", a, b),
            BinOp::Mod => t!("{} and {} cannot be used with mod", a, b),
            BinOp::Pow => t!("{} and {} cannot be raised to a power", a, b),
        },
    );
    no_number(e, &[x, y])
}

fn dim_mismatch(op: BinOp, a: &Value, u: &Unit, b: &Value, v: &Unit) -> KError {
    let (x, xd, y, yd) = (a.display(), dim_name(u), b.display(), dim_name(v));
    let message = match op {
        BinOp::Add => t!(
            "units do not match: {} ({}) and {} ({}) cannot be added",
            x,
            xd,
            y,
            yd
        ),
        BinOp::Sub => t!(
            "units do not match: {} ({}) and {} ({}) cannot be subtracted",
            x,
            xd,
            y,
            yd
        ),
        BinOp::Mul => t!(
            "units do not match: {} ({}) and {} ({}) cannot be multiplied",
            x,
            xd,
            y,
            yd
        ),
        BinOp::Div => t!(
            "units do not match: {} ({}) and {} ({}) cannot be divided",
            x,
            xd,
            y,
            yd
        ),
        BinOp::Mod => t!(
            "units do not match: {} ({}) and {} ({}) cannot be used with mod",
            x,
            xd,
            y,
            yd
        ),
        BinOp::Pow => t!(
            "units do not match: {} ({}) and {} ({}) cannot be raised to a power",
            x,
            xd,
            y,
            yd
        ),
    };
    unknown_unit(err(ErrorKind::Unit, message), u, v)
}

/// Why units do not go together, if that is not plain to see: they are two
/// currencies, or one of them is no unit that Lang knows.
fn unknown_unit(e: KError, u: &Unit, v: &Unit) -> KError {
    let of_kind = |u: &Unit, kind: units::Kind| {
        let defs = u.terms.iter().map(|(d, _)| d);
        defs.clone().find(|d| d.kind == kind).cloned()
    };
    let money = |u: &Unit| of_kind(u, units::Kind::Currency).is_some();
    if let Some(def) = of_kind(u, units::Kind::Custom).or(of_kind(v, units::Kind::Custom)) {
        return e.hint(match units::near(&def.name) {
            Some(known) => t!("did you mean '{}'?", known),
            None => t!(
                "'{}' is not a unit that Lang knows, so it goes only with itself",
                def.name
            ),
        });
    }
    if money(u) && money(v) {
        return e.hint(t!(
            "different currencies: multiply by an exchange rate (e.g. $5 * 150円/$)"
        ));
    }
    e
}

/// `10% + 1000`: 10 percent more than what?
fn percent_first(op: BinOp, e: KError, p: &Value, x: &Value) -> KError {
    let sign = if op == BinOp::Add { "+" } else { "-" };
    let example = format!("{} {} {}", x.display(), sign, p.display());
    let e = KError { hint: None, ..e };
    e.hint(t!("the percentage comes after the amount: {}", example))
}

/// `20 °C + 68 °F`: is 68 °F a temperature, or how much warmer it gets?
fn check_scales(a: &Value, u: &Unit, b: &Value, v: &Unit) -> Result<(), KError> {
    if !u.is_temperature() || !v.is_temperature() || u.terms[0].0.offset == v.terms[0].0.offset {
        return Ok(());
    }
    let message = t!(
        "{} and {} are on different temperature scales",
        a.display(),
        b.display()
    );
    let target = format!("{} -> {}", b.display(), u.display());
    Err(err(ErrorKind::Unit, message).hint(t!("convert one of them first: ({})", target)))
}

/// `3 m + 20`: the hint shows the plain number with the unit (`20 m`).
fn plain_with_unit(op: BinOp, q: &Value, plain: &Num, u: &Unit) -> KError {
    let q = q.display();
    err(
        ErrorKind::Unit,
        match op {
            BinOp::Add => t!("a quantity ({}) and a plain number cannot be added", q),
            BinOp::Sub => t!("a quantity ({}) and a plain number cannot be subtracted", q),
            BinOp::Mul => t!("a quantity ({}) and a plain number cannot be multiplied", q),
            BinOp::Div => t!("a quantity ({}) and a plain number cannot be divided", q),
            BinOp::Mod => t!(
                "a quantity ({}) and a plain number cannot be used with mod",
                q
            ),
            BinOp::Pow => t!(
                "a quantity ({}) and a plain number cannot be raised to a power",
                q
            ),
        },
    )
    .hint(t!(
        "give the number a unit too (e.g. {})",
        u.format_value(plain)
    ))
}

fn unit_example(u: &Unit) -> String {
    let s = u.attach("");
    s.trim().to_string()
}

pub fn binary(op: BinOp, a: &Value, b: &Value) -> OpResult {
    match op {
        BinOp::Add => add_sub(a, b, 1),
        BinOp::Sub => add_sub(a, b, -1),
        BinOp::Mul => mul(a, b),
        BinOp::Div => div(a, b),
        BinOp::Mod => modulo(a, b),
        BinOp::Pow => pow(a, b),
    }
}

fn add_sub(a: &Value, b: &Value, sign: i32) -> OpResult {
    let op = if sign > 0 { BinOp::Add } else { BinOp::Sub };
    let combine = |x: &Num, y: &Num| if sign > 0 { x.add(y) } else { x.sub(y) };
    match (a, b) {
        (Value::Num(x), Value::Num(y)) => Ok(Value::Num(combine(x, y))),
        (Value::Str(x), _) if sign > 0 => Ok(Value::Str(Rc::from(format!("{}{}", x, b.display())))),
        (_, Value::Str(y)) if sign > 0 => Ok(Value::Str(Rc::from(format!("{}{}", a.display(), y)))),
        (Value::List(_) | Value::Range(..), Value::List(_) | Value::Range(..)) if sign > 0 => {
            let mut v = a.as_list().unwrap();
            v.extend(b.as_list().unwrap());
            Ok(Value::list(v))
        }
        (Value::Map(x), Value::Map(y)) if sign > 0 => {
            let mut m = x.borrow().clone();
            for (k, v) in y.borrow().iter() {
                m.set(k.clone(), v.clone());
            }
            Ok(Value::map(m))
        }
        // X ± p%  →  X × (1 ± p/100)
        (_, Value::Qty(p, u)) if u.is_percent() && !a.is_percent() && is_numeric(a) => {
            let f = combine(&Num::one(), &percent_plain(p, u));
            Ok(scale(a, &f))
        }
        (Value::Qty(x, u), Value::Qty(y, v)) => {
            check_scales(a, u, b, v)?;
            match units::convert(y, v, u) {
                Some(y2) => Ok(Value::Qty(combine(x, &y2), u.clone())),
                None => {
                    let e = dim_mismatch(op, a, u, b, v);
                    Err(if u.is_percent() {
                        percent_first(op, e, a, b)
                    } else {
                        e
                    })
                }
            }
        }
        (Value::Qty(..), Value::Num(y)) if y.is_zero() => Ok(a.clone()),
        (Value::Num(x), Value::Qty(y, u)) if x.is_zero() => Ok(if sign > 0 {
            b.clone()
        } else {
            Value::Qty(y.neg(), u.clone())
        }),
        (Value::Qty(_, u), Value::Num(n)) => {
            let e = plain_with_unit(op, a, n, u);
            Err(if u.is_percent() {
                percent_first(op, e, a, b)
            } else {
                e
            })
        }
        (Value::Num(n), Value::Qty(_, u)) => Err(plain_with_unit(op, b, n, u)),
        _ => Err(type_error(op, a, b)),
    }
}

fn repeat_count(n: &Num) -> Result<usize, KError> {
    match n.to_i64() {
        Some(k) if k >= 0 => Ok(k as usize),
        _ => Err(err(
            ErrorKind::Type,
            t!("the repeat count must be a whole number ≥ 0 (not {})", n),
        )),
    }
}

fn mul(a: &Value, b: &Value) -> OpResult {
    match (a, b) {
        (Value::Num(x), Value::Num(y)) => Ok(Value::Num(x.mul(y))),
        // 10% of x is a value like x.
        (Value::Qty(p, u), _) if u.is_percent() && is_numeric(b) => {
            Ok(scale(b, &percent_plain(p, u)))
        }
        (_, Value::Qty(p, u)) if u.is_percent() && is_numeric(a) => {
            Ok(scale(a, &percent_plain(p, u)))
        }
        (Value::Num(x), Value::Qty(y, v)) => Ok(Value::Qty(x.mul(y), v.clone())),
        (Value::Qty(x, u), Value::Num(y)) => Ok(Value::Qty(x.mul(y), u.clone())),
        (Value::Qty(x, u), Value::Qty(y, v)) => {
            let (unit, f) = units::combine(u, v, 1);
            let n = x.mul(y).mul_ratio(&f);
            Ok(match unit {
                Some(u) => Value::qty(n, u),
                None => Value::Num(n),
            })
        }
        (Value::Str(s), Value::Num(n)) | (Value::Num(n), Value::Str(s)) => {
            let k = repeat_count(n)?;
            if s.len().saturating_mul(k) > MAX_REPEAT {
                return Err(err(ErrorKind::Limit, t!("the string would be too long")));
            }
            Ok(Value::Str(Rc::from(s.repeat(k))))
        }
        (Value::List(_) | Value::Range(..), Value::Num(n)) => {
            let k = repeat_count(n)?;
            let items = a.as_list().unwrap();
            if items.len().saturating_mul(k) > MAX_REPEAT {
                return Err(err(ErrorKind::Limit, t!("the list would be too long")));
            }
            let mut v = Vec::with_capacity(items.len() * k);
            for _ in 0..k {
                v.extend(items.iter().cloned());
            }
            Ok(Value::list(v))
        }
        _ => Err(type_error(BinOp::Mul, a, b)),
    }
}

fn div(a: &Value, b: &Value) -> OpResult {
    match (a, b) {
        (Value::Num(x), Value::Num(y)) => x.div(y).map(Value::Num).map_err(num_err),
        (Value::Qty(x, u), Value::Num(y)) => Ok(Value::Qty(x.div(y).map_err(num_err)?, u.clone())),
        (Value::Num(x), Value::Qty(y, v)) => {
            if v.is_percent() {
                return x.div(&percent_plain(y, v)).map(Value::Num).map_err(num_err);
            }
            Ok(Value::qty(x.div(y).map_err(num_err)?, v.pow(-1)))
        }
        (Value::Qty(x, u), Value::Qty(y, v)) => {
            if u.is_percent() && v.is_percent() {
                return percent_plain(x, u)
                    .div(&percent_plain(y, v))
                    .map(Value::Num)
                    .map_err(num_err);
            }
            if u.is_percent() {
                return div(&Value::Num(percent_plain(x, u)), b);
            }
            if v.is_percent() {
                return div(a, &Value::Num(percent_plain(y, v)));
            }
            check_scales(a, u, b, v)?;
            let (unit, f) = units::combine(u, v, -1);
            let n = x.div(y).map_err(num_err)?.mul_ratio(&f);
            Ok(match unit {
                Some(u) => Value::qty(n, u),
                None => Value::Num(n),
            })
        }
        _ => Err(type_error(BinOp::Div, a, b)),
    }
}

fn modulo(a: &Value, b: &Value) -> OpResult {
    match (a, b) {
        (Value::Num(x), Value::Num(y)) => x.modulo(y).map(Value::Num).map_err(num_err),
        (Value::Qty(x, u), Value::Num(y)) => {
            Ok(Value::Qty(x.modulo(y).map_err(num_err)?, u.clone()))
        }
        (Value::Qty(x, u), Value::Qty(y, v)) => {
            check_scales(a, u, b, v)?;
            match units::convert(y, v, u) {
                Some(y2) => Ok(Value::Qty(x.modulo(&y2).map_err(num_err)?, u.clone())),
                None => Err(dim_mismatch(BinOp::Mod, a, u, b, v)),
            }
        }
        _ => Err(type_error(BinOp::Mod, a, b)),
    }
}

fn pow(a: &Value, b: &Value) -> OpResult {
    match (a, b) {
        (Value::Num(x), Value::Num(y)) => x.pow(y).map(Value::Num).map_err(num_err),
        (Value::Qty(x, u), Value::Num(y)) => {
            if u.is_percent() {
                return pow(&Value::Num(percent_plain(x, u)), b);
            }
            match y.to_i64() {
                Some(k) if k.abs() <= 64 => {
                    let n = x.pow(y).map_err(num_err)?;
                    Ok(Value::qty(n, u.pow(k as i32)))
                }
                _ => Err(err(
                    ErrorKind::Unit,
                    t!("a quantity can only be raised to a whole-number power (e.g. (3 m)^2)"),
                )),
            }
        }
        (_, Value::Qty(..)) => Err(err(
            ErrorKind::Unit,
            t!("an exponent (right of ^) cannot have a unit"),
        )),
        _ => Err(type_error(BinOp::Pow, a, b)),
    }
}

pub fn negate(v: &Value) -> OpResult {
    match v {
        Value::Num(x) => Ok(Value::Num(x.neg())),
        Value::Qty(x, u) => Ok(Value::Qty(x.neg(), u.clone())),
        _ => {
            let e = err(ErrorKind::Type, t!("cannot negate a {}", v.type_name()));
            Err(no_number(e, &[v]))
        }
    }
}

/// `v -> unit`. An empty unit means "plain number".
pub fn convert(v: &Value, target: &Unit) -> OpResult {
    let empty = Unit { terms: Vec::new() };
    let (x, u): (&Num, &Unit) = match v {
        Value::Num(x) => (x, &empty),
        Value::Qty(x, u) => (x, u),
        _ => {
            return Err(err(
                ErrorKind::Type,
                t!("a {} cannot be converted to a unit", v.type_name()),
            ))
        }
    };
    match units::convert(x, u, target) {
        Some(n) => Ok(Value::qty(n, target.clone())),
        // 0 is 0 in any unit: a sum that has nothing in it is 0 km too.
        None if u.terms.is_empty() && x.is_zero() => Ok(Value::qty(x.clone(), target.clone())),
        None => {
            let to = if target.terms.is_empty() {
                t!("a plain number")
            } else {
                target.display()
            };
            let e = err(
                ErrorKind::Unit,
                t!(
                    "{} ({}) cannot be converted to {} ({})",
                    v.display(),
                    dim_name(u),
                    to,
                    dim_name(target)
                ),
            );
            Err(if u.terms.is_empty() {
                e.hint(
                    t!("give the number a unit first (e.g. 5 km -> m); to attach a unit write {} * 1{}", x, unit_example(target)),
                )
            } else if target.terms.is_empty() {
                e.hint(t!(
                    "use {}(x) to get just the number",
                    keywords::builtin("value")
                ))
            } else {
                unknown_unit(e, u, target)
            })
        }
    }
}

/// `x%`
pub fn percent(v: &Value) -> OpResult {
    match v {
        Value::Num(x) => Ok(Value::Qty(x.clone(), Rc::new(units::percent()))),
        _ => Err(err(
            ErrorKind::Type,
            t!("% can only follow a number (not a {})", v.type_name()),
        )
        .hint(t!("for the remainder write 10 {} 3", keywords::kw(Kw::Mod)))),
    }
}

pub fn truthy(v: &Value) -> Result<bool, KError> {
    match v {
        Value::Bool(b) => Ok(*b),
        Value::Nil => Ok(false),
        _ => Err(err(
            ErrorKind::Type,
            t!(
                "a condition must be true or false, but got {} ({})",
                v.repr(),
                v.type_name()
            ),
        )
        .hint(t!(
            "use a comparison (e.g. x != 0, {}(xs) > 0, name != \"\")",
            keywords::builtin("len")
        ))),
    }
}

/// Ordering for `<`, `>`, `min`, `max`, `sort`.
pub fn order(a: &Value, b: &Value) -> Result<Ordering, KError> {
    if let Some(o) = compare(a, b) {
        return Ok(o);
    }
    Err(match (a, b) {
        (Value::Qty(_, u), Value::Qty(_, v)) => {
            let e = err(
                ErrorKind::Unit,
                t!(
                    "cannot compare {} ({}) with {} ({})",
                    a.display(),
                    dim_name(u),
                    b.display(),
                    dim_name(v)
                ),
            );
            unknown_unit(e, u, v)
        }
        (Value::Qty(_, u), Value::Num(n)) | (Value::Num(n), Value::Qty(_, u)) => err(
            ErrorKind::Unit,
            t!(
                "cannot compare a quantity with a plain number: {} and {}",
                a.display(),
                b.display()
            ),
        )
        .hint(t!(
            "give the number a unit too (e.g. {})",
            u.format_value(n)
        )),
        _ => {
            let e = err(
                ErrorKind::Type,
                t!("cannot order a {} and a {}", a.type_name(), b.type_name()),
            );
            no_number(e, &[a, b])
        }
    })
}

pub fn contains(container: &Value, item: &Value) -> Result<bool, KError> {
    match container {
        Value::Range(lo, hi) => {
            let number = match item {
                Value::Num(n) => n.clone(),
                Value::Qty(n, u) if u.is_percent() => percent_plain(n, u),
                Value::Qty(n, _) => {
                    // 5 km in 1..10 is the same mistake as 5 km < 10.
                    let end = if *hi == 0 { *lo } else { *hi };
                    order(item, &Value::int(end))?;
                    n.clone()
                }
                _ => return Ok(false),
            };
            let whole = number.to_i64().filter(|_| number.is_integer());
            Ok(whole.is_some_and(|k| *lo <= k && k <= *hi))
        }
        Value::List(l) => Ok(l.borrow().iter().any(|x| equal(x, item))),
        Value::Map(m) => match item {
            Value::Str(k) => Ok(m.borrow().contains(k)),
            // As in m[2], a number stands for its text.
            Value::Num(n) => Ok(m.borrow().contains(&n.to_string())),
            _ => Ok(false),
        },
        Value::Str(s) => match item {
            Value::Str(sub) => Ok(s.contains(&**sub)),
            _ => Err(err(
                ErrorKind::Type,
                t!(
                    "can only look for a string inside a string (not a {})",
                    item.type_name()
                ),
            )),
        },
        _ => Err(err(
            ErrorKind::Type,
            t!(
                "cannot look inside a {} ('{}' works with lists, maps and strings)",
                container.type_name(),
                keywords::kw(Kw::In)
            ),
        )),
    }
}

/// `==`: numbers and quantities that could not be ordered are a mistake,
/// a missing or a wrong unit. All other values can be compared.
pub fn same(a: &Value, b: &Value) -> Result<bool, KError> {
    if is_numeric(a) && is_numeric(b) && compare(a, b).is_none() {
        order(a, b)?;
    }
    Ok(equal(a, b))
}

/// Whether `v` lies between two ends; one that is nil is open. Values of
/// another kind than the ends do not, but numbers and quantities that cannot
/// be compared are a mistake.
pub fn lies_between(v: &Value, lo: &Value, hi: &Value, with_hi: bool) -> Result<bool, KError> {
    let side = |end: &Value| match order(v, end) {
        Err(e) if is_numeric(v) && is_numeric(end) => Err(e),
        found => Ok(found.ok()),
    };
    let above =
        matches!(lo, Value::Nil) || matches!(side(lo)?, Some(Ordering::Greater | Ordering::Equal));
    let below = matches!(hi, Value::Nil)
        || match side(hi)? {
            Some(Ordering::Less) => true,
            Some(Ordering::Equal) => with_hi,
            _ => false,
        };
    Ok(above && below)
}

pub fn compare_op(op: CmpOp, a: &Value, b: &Value) -> Result<bool, KError> {
    Ok(match op {
        CmpOp::Eq => same(a, b)?,
        CmpOp::Ne => !same(a, b)?,
        CmpOp::In => contains(b, a)?,
        CmpOp::Lt => order(a, b)? == Ordering::Less,
        CmpOp::Le => order(a, b)? != Ordering::Greater,
        CmpOp::Gt => order(a, b)? == Ordering::Greater,
        CmpOp::Ge => order(a, b)? != Ordering::Less,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::units::unit_named;

    fn q(n: &str, u: &str) -> Value {
        Value::Qty(Num::parse_literal(n).unwrap(), Rc::new(unit_named(u)))
    }

    fn n(s: &str) -> Value {
        Value::Num(Num::parse_literal(s).unwrap())
    }

    fn pct(s: &str) -> Value {
        percent(&n(s)).unwrap()
    }

    #[test]
    fn percent_rules() {
        assert_eq!(
            binary(BinOp::Add, &q("1000", "円"), &pct("10"))
                .unwrap()
                .display(),
            "1100円"
        );
        assert_eq!(
            binary(BinOp::Sub, &n("200"), &pct("25")).unwrap().display(),
            "150"
        );
        assert_eq!(
            binary(BinOp::Mul, &pct("20"), &q("5000", "円"))
                .unwrap()
                .display(),
            "1000円"
        );
        assert_eq!(
            binary(BinOp::Div, &pct("30"), &n("3")).unwrap().display(),
            "10%"
        );
        assert_eq!(
            binary(BinOp::Div, &pct("50"), &pct("25"))
                .unwrap()
                .display(),
            "2"
        );
        assert_eq!(
            binary(BinOp::Add, &pct("10"), &pct("5")).unwrap().display(),
            "15%"
        );
        assert_eq!(
            convert(&n("0.25"), &units::percent()).unwrap().display(),
            "25%"
        );
    }

    #[test]
    fn unit_rules() {
        assert_eq!(
            binary(BinOp::Add, &q("1", "km"), &q("500", "m"))
                .unwrap()
                .display(),
            "1.5 km"
        );
        assert!(binary(BinOp::Add, &q("1", "km"), &q("1", "kg")).is_err());
        assert!(binary(BinOp::Add, &q("1", "km"), &n("1")).is_err());
        assert_eq!(
            binary(BinOp::Add, &n("0"), &q("300", "円"))
                .unwrap()
                .display(),
            "300円"
        );
        assert_eq!(
            binary(BinOp::Add, &q("20", "°C"), &q("5", "°C"))
                .unwrap()
                .display(),
            "25°C"
        );
        assert_eq!(
            binary(BinOp::Div, &q("100", "km"), &q("2", "h"))
                .unwrap()
                .display(),
            "50 km/h"
        );
        assert!(compare_op(CmpOp::Gt, &q("2", "km"), &q("1500", "m")).unwrap());
        assert!(compare_op(CmpOp::Gt, &q("2", "円"), &n("0")).unwrap());
        assert!(compare_op(CmpOp::Gt, &q("2", "円"), &n("1")).is_err());
        assert!(equal(&q("1", "km"), &q("1000", "m")));
        // 万円 amounts have no cents.
        let yen = unit_named("円").terms[0].0.clone();
        let man = crate::units::scaled("万円", &crate::num::Ratio::from_i64(10_000), &yen);
        let three_man = Value::Qty(
            Num::parse_literal("3").unwrap(),
            Rc::new(crate::units::Unit::single(man)),
        );
        assert_eq!(
            binary(BinOp::Add, &three_man, &q("5000", "円"))
                .unwrap()
                .display(),
            "3.5万円"
        );
    }
}
