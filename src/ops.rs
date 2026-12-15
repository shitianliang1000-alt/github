//! Arithmetic and comparison on runtime values, including the rules for
//! units of measure and percentages.
//!
//! * `X + 10%` means "X increased by 10 %" (and `X - 10%` decreased).
//! * `20% * 5000円` is 1000円; `30% / 3` is 10%; `50% / 25%` is 2.
//! * Quantities of the same dimension are converted before adding:
//!   `1 km + 500 m` is `1.5 km`.
//! * Adding a plain number to a quantity is an error, except 0
//!   (so `total = 0; total += 300円` works).

use crate::ast::{BinOp, CmpOp};
use crate::diag::{is_ja, ErrorKind, KError};
use crate::keywords::{self, Kw};
use crate::num::{Num, NumError};
use crate::units::{self, Unit};
use crate::value::{compare, equal, Value};
use std::cmp::Ordering;
use std::rc::Rc;

pub type OpResult = Result<Value, KError>;

/// Longest string or list that `*` may build.
const MAX_REPEAT: usize = 100_000_000;

fn err(kind: ErrorKind, ja: impl Into<String>, en: impl Into<String>) -> KError {
    KError::new(kind, None, ja, en)
}

pub fn num_err(e: NumError) -> KError {
    match e {
        NumError::DivByZero => err(
            ErrorKind::Math,
            "0 で割ることはできません",
            "division by zero",
        ),
        NumError::TooLarge => err(
            ErrorKind::Math,
            "数が大きくなりすぎました",
            "the number became too large",
        ),
        NumError::Domain => err(
            ErrorKind::Math,
            "この計算は答えが定義されていません（例: 負の数の平方根）",
            "this calculation has no defined result (e.g. square root of a negative number)",
        ),
    }
}

/// The plain number a percentage stands for: 25% → 0.25, 3割 → 0.3.
fn percent_plain(p: &Num, u: &Unit) -> Num {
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
    u.dim().describe(is_ja())
}

fn op_word(op: BinOp) -> (&'static str, &'static str) {
    match op {
        BinOp::Add => ("足せません", "be added"),
        BinOp::Sub => ("引けません", "be subtracted"),
        BinOp::Mul => ("掛けられません", "be multiplied"),
        BinOp::Div => ("割れません", "be divided"),
        BinOp::Mod => ("余りを計算できません", "be used with mod"),
        BinOp::Pow => ("累乗できません", "be raised to a power"),
    }
}

fn type_error(op: BinOp, a: &Value, b: &Value) -> KError {
    let (ja, en) = op_word(op);
    err(
        ErrorKind::Type,
        format!("{} と {} は{}", a.type_name(), b.type_name(), ja),
        format!("{} and {} cannot {}", a.type_name(), b.type_name(), en),
    )
}

fn dim_mismatch(op: BinOp, a: &Value, u: &Unit, b: &Value, v: &Unit) -> KError {
    let (ja, en) = op_word(op);
    let e = err(
        ErrorKind::Unit,
        format!(
            "単位が合いません: {}（{}）と {}（{}）は{}",
            a.display(),
            dim_name(u),
            b.display(),
            dim_name(v),
            ja
        ),
        format!(
            "units do not match: {} ({}) and {} ({}) cannot {}",
            a.display(),
            dim_name(u),
            b.display(),
            dim_name(v),
            en
        ),
    );
    let money = |x: &Unit| x.terms.iter().any(|(d, _)| d.kind == units::Kind::Currency);
    if money(u) && money(v) {
        e.hint(
            "通貨が違います。為替レートを掛けて換算します（例: $5 * 150円/$）",
            "different currencies: multiply by an exchange rate (e.g. $5 * 150円/$)",
        )
    } else {
        e
    }
}

/// `3 m + 20`: the hint shows the plain number with the unit (`20 m`).
fn plain_with_unit(op: BinOp, q: &Value, plain: &Num, u: &Unit) -> KError {
    let (ja, en) = op_word(op);
    err(
        ErrorKind::Unit,
        format!("単位のある数（{}）と単位のない数は{}", q.display(), ja),
        format!(
            "a quantity ({}) and a plain number cannot {}",
            q.display(),
            en
        ),
    )
    .hint(
        format!("数にも単位をつけます（例: {}）", u.format_value(plain)),
        format!(
            "give the number a unit too (e.g. {})",
            u.format_value(plain)
        ),
    )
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
        (Value::Qty(p, u), Value::Num(y)) if u.is_percent() => {
            if y.is_zero() {
                Ok(a.clone())
            } else {
                Ok(Value::Num(combine(&percent_plain(p, u), y)))
            }
        }
        (Value::Qty(x, u), Value::Qty(y, v)) => {
            if u.is_temperature() && v.is_temperature() {
                // a + b: b is a temperature *difference*; a - b: difference of two temperatures.
                let y2 = if sign > 0 {
                    let f = v.terms[0].0.scale.div(&u.terms[0].0.scale).unwrap();
                    y.mul_ratio(&f)
                } else {
                    units::convert(y, v, u).unwrap()
                };
                return Ok(Value::Qty(combine(x, &y2), u.clone()));
            }
            match units::convert(y, v, u) {
                Some(y2) => Ok(Value::Qty(combine(x, &y2), u.clone())),
                None => Err(dim_mismatch(op, a, u, b, v)),
            }
        }
        (Value::Qty(..), Value::Num(y)) if y.is_zero() => Ok(a.clone()),
        (Value::Num(x), Value::Qty(y, u)) if x.is_zero() => Ok(if sign > 0 {
            b.clone()
        } else {
            Value::Qty(y.neg(), u.clone())
        }),
        (Value::Qty(_, u), Value::Num(n)) => Err(plain_with_unit(op, a, n, u)),
        (Value::Num(n), Value::Qty(_, u)) => Err(plain_with_unit(op, b, n, u)),
        _ => Err(type_error(op, a, b)),
    }
}

fn repeat_count(n: &Num) -> Result<usize, KError> {
    match n.to_i64() {
        Some(k) if k >= 0 => Ok(k as usize),
        _ => Err(err(
            ErrorKind::Type,
            format!("繰り返す回数は 0 以上の整数にします（{} は使えません）", n),
            format!("the repeat count must be a whole number ≥ 0 (not {})", n),
        )),
    }
}

fn mul(a: &Value, b: &Value) -> OpResult {
    match (a, b) {
        (Value::Num(x), Value::Num(y)) => Ok(Value::Num(x.mul(y))),
        (Value::Num(x), Value::Qty(y, v)) => Ok(Value::Qty(x.mul(y), v.clone())),
        (Value::Qty(x, u), Value::Num(y)) => Ok(Value::Qty(x.mul(y), u.clone())),
        (Value::Qty(x, u), Value::Qty(y, v)) => {
            if u.is_percent() {
                return mul(&Value::Num(percent_plain(x, u)), b);
            }
            if v.is_percent() {
                return mul(a, &Value::Num(percent_plain(y, v)));
            }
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
                return Err(err(
                    ErrorKind::Limit,
                    "文字列が長くなりすぎます",
                    "the string would be too long",
                ));
            }
            Ok(Value::Str(Rc::from(s.repeat(k))))
        }
        (Value::List(_) | Value::Range(..), Value::Num(n)) => {
            let k = repeat_count(n)?;
            let items = a.as_list().unwrap();
            if items.len().saturating_mul(k) > MAX_REPEAT {
                return Err(err(
                    ErrorKind::Limit,
                    "リストが長くなりすぎます",
                    "the list would be too long",
                ));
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
        (Value::Qty(x, u), Value::Qty(y, v)) => match units::convert(y, v, u) {
            Some(y2) => Ok(Value::Qty(x.modulo(&y2).map_err(num_err)?, u.clone())),
            None => Err(dim_mismatch(BinOp::Mod, a, u, b, v)),
        },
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
                    "単位のある数は整数乗だけできます（例: (3 m)^2）",
                    "a quantity can only be raised to a whole-number power (e.g. (3 m)^2)",
                )),
            }
        }
        (_, Value::Qty(..)) => Err(err(
            ErrorKind::Unit,
            "指数（^ の右側）には単位をつけられません",
            "an exponent (right of ^) cannot have a unit",
        )),
        _ => Err(type_error(BinOp::Pow, a, b)),
    }
}

pub fn negate(v: &Value) -> OpResult {
    match v {
        Value::Num(x) => Ok(Value::Num(x.neg())),
        Value::Qty(x, u) => Ok(Value::Qty(x.neg(), u.clone())),
        _ => Err(err(
            ErrorKind::Type,
            format!("{} にはマイナスをつけられません", v.type_name()),
            format!("cannot negate a {}", v.type_name()),
        )),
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
                format!("{} は単位を換算できません", v.type_name()),
                format!("a {} cannot be converted to a unit", v.type_name()),
            ))
        }
    };
    match units::convert(x, u, target) {
        Some(n) => Ok(Value::qty(n, target.clone())),
        None => {
            let to = if target.terms.is_empty() {
                (crate::diag::tr("単位のない数", "a plain number")).to_string()
            } else {
                target.display()
            };
            let e = err(
                ErrorKind::Unit,
                format!(
                    "{}（{}）は {}（{}）に換算できません",
                    v.display(),
                    dim_name(u),
                    to,
                    dim_name(target)
                ),
                format!(
                    "{} ({}) cannot be converted to {} ({})",
                    v.display(),
                    dim_name(u),
                    to,
                    dim_name(target)
                ),
            );
            Err(if u.terms.is_empty() {
                e.hint(
                    format!("数に単位をつけてから換算します（例: 5 km -> m）。単位をつけるだけなら {} * 1{} と書きます", x, unit_example(target)),
                    format!("give the number a unit first (e.g. 5 km -> m); to attach a unit write {} * 1{}", x, unit_example(target)),
                )
            } else if target.terms.is_empty() {
                e.hint(
                    format!(
                        "数の部分だけ取り出すには {}(x) を使います",
                        keywords::builtin("value")
                    ),
                    format!(
                        "use {}(x) to get just the number",
                        keywords::builtin("value")
                    ),
                )
            } else {
                e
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
            format!(
                "% は数にだけつけられます（{} には使えません）",
                v.type_name()
            ),
            format!("% can only follow a number (not a {})", v.type_name()),
        )
        .hint(
            format!(
                "余りを求めるときは 10 {} 3 のように書きます",
                keywords::kw(Kw::Mod)
            ),
            format!("for the remainder write 10 {} 3", keywords::kw(Kw::Mod)),
        )),
    }
}

pub fn truthy(v: &Value) -> Result<bool, KError> {
    match v {
        Value::Bool(b) => Ok(*b),
        Value::Nil => Ok(false),
        _ => Err(err(
            ErrorKind::Type,
            format!(
                "条件には「真」か「偽」が必要ですが、{}（{}）でした",
                v.repr(),
                v.type_name()
            ),
            format!(
                "a condition must be true or false, but got {} ({})",
                v.repr(),
                v.type_name()
            ),
        )
        .hint(
            format!(
                "比べる式にします（例: x != 0、{}(xs) > 0、名前 != \"\"）",
                keywords::builtin("len")
            ),
            format!(
                "use a comparison (e.g. x != 0, {}(xs) > 0, name != \"\")",
                keywords::builtin("len")
            ),
        )),
    }
}

/// Ordering for `<`, `>`, `min`, `max`, `sort`.
pub fn order(a: &Value, b: &Value) -> Result<Ordering, KError> {
    if let Some(o) = compare(a, b) {
        return Ok(o);
    }
    Err(match (a, b) {
        (Value::Qty(_, u), Value::Qty(_, v)) => err(
            ErrorKind::Unit,
            format!(
                "単位が合わないので比べられません: {}（{}）と {}（{}）",
                a.display(),
                dim_name(u),
                b.display(),
                dim_name(v)
            ),
            format!(
                "cannot compare {} ({}) with {} ({})",
                a.display(),
                dim_name(u),
                b.display(),
                dim_name(v)
            ),
        ),
        (Value::Qty(_, u), Value::Num(n)) | (Value::Num(n), Value::Qty(_, u)) => err(
            ErrorKind::Unit,
            format!(
                "単位のある数と単位のない数は比べられません: {} と {}",
                a.display(),
                b.display()
            ),
            format!(
                "cannot compare a quantity with a plain number: {} and {}",
                a.display(),
                b.display()
            ),
        )
        .hint(
            format!("数にも単位をつけます（例: {}）", u.format_value(n)),
            format!("give the number a unit too (e.g. {})", u.format_value(n)),
        ),
        _ => err(
            ErrorKind::Type,
            format!(
                "{} と {} は大小を比べられません",
                a.type_name(),
                b.type_name()
            ),
            format!("cannot order a {} and a {}", a.type_name(), b.type_name()),
        ),
    })
}

pub fn contains(container: &Value, item: &Value) -> Result<bool, KError> {
    match container {
        Value::Range(lo, hi) => Ok(match item {
            Value::Num(n) => n.is_integer() && n.to_i64().is_some_and(|k| *lo <= k && k <= *hi),
            _ => false,
        }),
        Value::List(l) => Ok(l.borrow().iter().any(|x| equal(x, item))),
        Value::Map(m) => match item {
            Value::Str(k) => Ok(m.borrow().contains(k)),
            _ => Ok(false),
        },
        Value::Str(s) => match item {
            Value::Str(sub) => Ok(s.contains(&**sub)),
            _ => Err(err(
                ErrorKind::Type,
                format!(
                    "文字列の中は文字列でだけ探せます（{} は探せません）",
                    item.type_name()
                ),
                format!(
                    "can only look for a string inside a string (not a {})",
                    item.type_name()
                ),
            )),
        },
        _ => Err(err(
            ErrorKind::Type,
            format!(
                "{} の中は探せません（in はリスト・辞書・文字列に使います）",
                container.type_name()
            ),
            format!(
                "cannot look inside a {} (in works with lists, maps and strings)",
                container.type_name()
            ),
        )),
    }
}

pub fn compare_op(op: CmpOp, a: &Value, b: &Value) -> Result<bool, KError> {
    Ok(match op {
        CmpOp::Eq => equal(a, b),
        CmpOp::Ne => !equal(a, b),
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
