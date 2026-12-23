//! Built-in functions. Every name has translations (see
//! `keywords::BUILTIN_NAMES`): `print` = `表示` = `打印` = `출력` …

use crate::diag::{ErrorKind, KError, Span};
use crate::interp::{norm_index, At, Ctrl, Interp, R};
use crate::messages::singular;
use crate::num::{Int, Num, NumError, Ratio};
use crate::ops;
use crate::units::{self, Resolved, Unit};
use crate::value::*;
use crate::{csv, json, time};
use std::cmp::Ordering;
use std::collections::HashSet;
use std::rc::Rc;

/// Largest list a range may produce.
const MAX_ITEMS: i64 = 50_000_000;

fn terr(message: String) -> KError {
    KError::new(ErrorKind::Type, None, message)
}

fn io_err(path: &str, e: std::io::Error) -> KError {
    let why = match e.kind() {
        std::io::ErrorKind::NotFound => t!("not found"),
        std::io::ErrorKind::PermissionDenied => t!("permission denied"),
        _ => e.to_string(),
    };
    KError::new(ErrorKind::Io, None, t!("file '{}': {}", path, why))
}

/// A text file's contents, in whichever common encoding it was saved:
/// UTF-8 (with or without a BOM), UTF-16 or Shift_JIS.
fn read_text_file(full: &std::path::Path, path: &str) -> Result<String, KError> {
    let bytes = std::fs::read(full).map_err(|e| io_err(path, e))?;
    match crate::encoding::decode(&bytes) {
        Some((text, _)) => Ok(text),
        None => Err(KError::new(
            ErrorKind::Io,
            None,
            t!("file '{}' cannot be read as text", path),
        )
        .hint(t!(
            "Lang reads UTF-8, Shift_JIS and UTF-16 text; in Excel, save it again as CSV UTF-8"
        ))),
    }
}

/// Order words accepted by sort/sorted.
fn is_desc(s: &str) -> Option<bool> {
    match s {
        "desc" | "descending" | "降順" | "大きい順" | "降序" | "내림차순" | "descendente"
        | "décroissant" | "decroissant" | "decrescente" => Some(true),
        "asc" | "ascending" | "昇順" | "小さい順" | "升序" | "오름차순" | "ascendente"
        | "croissant" | "crescente" => Some(false),
        _ => None,
    }
}

/// The order words a program in `lang` would write: (smallest first,
/// largest first).
fn order_words(lang: &str) -> (&'static str, &'static str) {
    match lang {
        "ja" => ("昇順", "降順"),
        "zh" => ("升序", "降序"),
        "ko" => ("오름차순", "내림차순"),
        "es" => ("ascendente", "descendente"),
        "fr" => ("croissant", "décroissant"),
        "pt" => ("crescente", "decrescente"),
        _ => ("asc", "desc"),
    }
}

/// `1234567.5` → `1,234,567.5` (leaves exponents and markers alone).
pub fn group_digits(s: &str) -> String {
    let (sign, rest) = match s.strip_prefix('-') {
        Some(r) => ("-", r),
        None => ("", s),
    };
    if rest.contains('e') {
        return s.to_string();
    }
    let end = rest
        .find(|c: char| !c.is_ascii_digit())
        .unwrap_or(rest.len());
    let (int, tail) = rest.split_at(end);
    let mut out = String::new();
    for (i, c) in int.chars().enumerate() {
        if i > 0 && (int.len() - i) % 3 == 0 {
            out.push(',');
        }
        out.push(c);
    }
    format!("{}{}{}", sign, out, tail)
}

/// Whether the commas in the digits before a decimal point are where people
/// put them: `1,234,567`, but not `1,23`, which may well mean 1.23.
fn is_grouped(digits: &str) -> bool {
    let mut groups = digits.split(',');
    let first = groups.next().map_or(0, str::len);
    let mut more = groups.map(str::len).peekable();
    more.peek().is_none() || ((1..=3).contains(&first) && more.all(|n| n == 3))
}

/// Parse text such as `"1,500"`, `"1500円"`, `"$12.50"`, `"25%"`, `"3万円"`.
/// Only known units are accepted. `None` if it is not a number.
pub fn parse_number_text(s: &str) -> Option<Value> {
    let t: String = s.trim().chars().map(crate::lexer::normalize).collect();
    let t = t.trim();
    // The minus of -1時間30分 and -$5 is for the whole amount.
    match t.strip_prefix('-') {
        Some(rest) => match parse_amount(rest)? {
            Value::Num(n) if !n.is_negative() => Some(Value::Num(n.neg())),
            Value::Qty(n, u) if !n.is_negative() => Some(Value::Qty(n.neg(), u)),
            _ => None,
        },
        None => parse_amount(t.strip_prefix('+').unwrap_or(t)),
    }
}

fn parse_amount(t: &str) -> Option<Value> {
    let mut signs = crate::lexer::MONEY_SIGNS.into_iter();
    let (prefix, rest) = match signs.find(|sign| t.starts_with(sign)) {
        Some(sign) => (Some(sign.to_string()), t[sign.len()..].trim_start()),
        None => (None, t),
    };
    let bytes: Vec<char> = rest.chars().collect();
    let mut end = 0usize; // in chars
    let mut seen_digit = false;
    let mut point = None;
    let mut i = 0usize;
    while i < bytes.len() {
        let c = bytes[i];
        if c.is_ascii_digit() {
            seen_digit = true;
        } else if (c == '-' && i == 0 && prefix.is_some())
            || (c == '.' && point.is_none())
            || ((c == ',' || c == '_') && seen_digit && point.is_none())
        {
            // part of the number
            if c == '.' {
                point = Some(i);
            }
        } else if (c == 'e' || c == 'E') && seen_digit && i + 1 < bytes.len() {
            let n = bytes[i + 1];
            let n2 = bytes.get(i + 2).copied().unwrap_or(' ');
            if !(n.is_ascii_digit() || ((n == '-' || n == '+') && n2.is_ascii_digit())) {
                break;
            }
            if n == '-' || n == '+' {
                i += 1;
            }
        } else {
            break;
        }
        i += 1;
        end = i;
    }
    let whole: String = bytes[..point.unwrap_or(end)]
        .iter()
        .take_while(|c| **c != 'e' && **c != 'E')
        .filter(|c| c.is_ascii_digit() || **c == ',')
        .collect();
    if !seen_digit || !is_grouped(&whole) {
        return None;
    }
    let num_text: String = bytes[..end]
        .iter()
        .filter(|c| **c != ',' && **c != '_')
        .collect();
    let n = Num::E(Ratio::parse_decimal(&num_text)?);
    let unit_text: String = bytes[end..].iter().collect();
    let unit_text = unit_text.trim();
    if unit_text.contains(['/', '*', '^', '·']) {
        return combined_amount(&prefix.unwrap_or_default(), &num_text, unit_text);
    }
    if let (None, Some(more)) = (&prefix, units::parts_of(unit_text)) {
        // 1時間30分, 3万5000円
        let mut parts = Vec::new();
        for (number, word) in more {
            let number = match number.as_str() {
                "" => n.clone(),
                text => Num::E(Ratio::parse_decimal(text)?),
            };
            parts.push((number, word));
        }
        let (value, unit, count) = units::amount(&parts);
        return match unit {
            _ if count < parts.len() => None,
            Some(term) => Some(Value::qty(value, units::Unit { terms: vec![term] })),
            None => Some(Value::Num(value)),
        };
    }
    match (prefix, unit_text) {
        (None, "") => Some(Value::Num(n)),
        (None, "%") => Some(Value::Qty(n, Rc::new(units::percent()))),
        (Some(sym), "") => match units::resolve(&sym) {
            Resolved::Unit(_, def, p) => Some(Value::qty(
                n,
                Unit {
                    terms: vec![(def, p)],
                },
            )),
            Resolved::Factor(_) => None,
        },
        (Some(_), _) => None,
        (None, u) => match units::resolve(u) {
            Resolved::Factor(f) => Some(Value::Num(n.mul_ratio(&f))),
            Resolved::Unit(f, def, p) => {
                if def.kind == units::Kind::Custom {
                    return None;
                }
                if f != Ratio::one() && p == 1 && def.kind != units::Kind::Temperature {
                    Some(Value::qty(n, Unit::single(units::scaled(u, &f, &def))))
                } else {
                    Some(Value::qty(
                        n.mul_ratio(&f),
                        Unit {
                            terms: vec![(def, p)],
                        },
                    ))
                }
            }
        },
    }
}

/// An amount whose unit is made of several, read as the language reads it:
/// `60 km/h`, `$0.17/kWh`, `29円80銭/kWh`. Nothing if it is anything else, or
/// if one of the units is not known.
fn combined_amount(sign: &str, number: &str, unit: &str) -> Option<Value> {
    let allowed = |c: char| c.is_alphanumeric() || " /*^·-°℃℉%$¥€£₩₹".contains(c);
    let starts = |c: char| c.is_alphabetic() || (c == '/') != sign.is_empty();
    if !unit.starts_with(starts) || !unit.chars().all(allowed) {
        return None;
    }
    let digits = number.trim_start_matches('-');
    let space = if sign.is_empty() { " " } else { "" };
    let (n, unit) = amount_in(&format!("{}{}{}{}", sign, digits, space, unit))?;
    if unit
        .terms
        .iter()
        .any(|(d, _)| d.kind == units::Kind::Custom)
    {
        return None;
    }
    let n = if number.starts_with('-') { n.neg() } else { n };
    Some(match unit.terms.is_empty() {
        true => Value::Num(n),
        false => Value::qty(n, unit),
    })
}

/// Whether a CSV cell is digits that are no number: `007`, the telephone
/// number `+819012345678`, or `1E5` (programs that write numbers put a sign
/// after the E). As a number it would lose something.
fn is_code(cell: &str) -> bool {
    let digits = |s: &str| !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit());
    if let Some(rest) = cell.strip_prefix('+') {
        return rest.len() >= 7 && digits(rest);
    }
    match cell.split_once(['e', 'E']) {
        Some((a, b)) => digits(a) && digits(b),
        None => cell.len() > 1 && cell.starts_with('0') && digits(cell),
    }
}

/// A CSV cell: numbers and amounts like `1,500円` become numbers, everything
/// else stays text, also what would lose a word: `3階` is not 3.
fn parse_cell(s: &str) -> Value {
    let t = s.trim();
    let zero_first = t.starts_with('0') && t.chars().nth(1).is_some_and(|c| c.is_ascii_digit());
    if t.is_empty() {
        return Value::str("");
    }
    let mut words = t.split(|c: char| !c.is_alphabetic());
    if zero_first || is_code(t) || words.any(units::only_counts) {
        return Value::str(s);
    }
    parse_number_text(t).unwrap_or_else(|| Value::str(s))
}

/// The names of the columns in a CSV file. A column without a name gets its
/// number, and the second one of a name a number behind it, so that no
/// column is lost.
fn column_names(first: Vec<String>) -> Vec<Rc<str>> {
    let mut names: Vec<String> = first.iter().map(|s| s.trim().to_string()).collect();
    for i in 0..names.len() {
        let base = names[i].clone();
        let taken = |name: &str| {
            names
                .iter()
                .take(i)
                .chain(names.iter().skip(i + 1))
                .any(|n| n == name)
        };
        if base.is_empty() {
            names[i] = (i + 1).to_string();
        } else if names[..i].contains(&base) {
            let free = (2..).map(|k| format!("{}{}", base, k)).find(|n| !taken(n));
            names[i] = free.unwrap();
        }
    }
    names.iter().map(|n| Rc::from(n.as_str())).collect()
}

/// The rows of a CSV file as maps. A column in which a cell is a code stays
/// text as a whole: 100 next to 007 is a code as well. An empty cell is an
/// empty text, but nil in a column with numbers: there "" would turn a sum
/// into a text.
fn table_of(text: &str, path: &str) -> Result<Vec<Value>, KError> {
    let (rows, comma) = csv::parse_rows(text);
    let mut rows = rows.into_iter();
    let names = match rows.next() {
        Some((_, first)) => column_names(first),
        None => return Ok(vec![]),
    };
    let rows: Vec<(usize, Vec<String>)> = rows.collect();
    for (line, row) in &rows {
        if row
            .iter()
            .skip(names.len())
            .any(|cell| !cell.trim().is_empty())
        {
            let e = KError::new(
                ErrorKind::Io,
                None,
                t!(
                    "line {} of '{}' has {} cells, but there are only {} columns",
                    line,
                    path,
                    row.len(),
                    names.len()
                ),
            );
            return Err(if comma {
                e.hint(t!(
                    "a cell that has a comma in it needs quotes: {}",
                    "\"1,500\""
                ))
            } else {
                e
            });
        }
    }
    let mut table: Vec<MapData> = rows.iter().map(|_| MapData::new()).collect();
    for (i, name) in names.iter().enumerate() {
        let texts = rows.iter().map(|(_, row)| row.get(i).map_or("", |s| s));
        let mut cells: Vec<Value> = if texts.clone().any(|s| is_code(s.trim())) {
            texts.map(|s| Value::str(s.trim())).collect()
        } else {
            texts.map(parse_cell).collect()
        };
        if cells.iter().any(|v| !matches!(v, Value::Str(_))) {
            for v in &mut cells {
                if matches!(v, Value::Str(s) if s.is_empty()) {
                    *v = Value::Nil;
                }
            }
        }
        for (row, v) in table.iter_mut().zip(cells) {
            row.set(name.clone(), v);
        }
    }
    Ok(table.into_iter().map(Value::map).collect())
}

/// A unit written as text, e.g. `"km/h"`, using the real parser.
pub fn unit_from_text(s: &str) -> Option<Unit> {
    if s.trim() == "%" {
        return Some(units::percent());
    }
    let (n, unit) = amount_in(&format!("1 {}", s.trim()))?;
    (!unit.terms.is_empty() && n.num_eq(&Num::one())).then_some(unit)
}

/// The amount that a text is, when it is one and nothing else.
fn amount_in(src: &str) -> Option<(Num, Unit)> {
    let file = crate::diag::add_source("<unit>", src);
    let prog = crate::parser::parse_program(src, file);
    crate::diag::forget_source(file);
    match prog.ok()?.stmts.as_slice() {
        [only] => match &only.kind {
            crate::ast::StmtKind::Expr(e) => match &e.kind {
                crate::ast::ExprKind::Qty(n, u) => Some((n.clone(), (**u).clone())),
                crate::ast::ExprKind::Num(n) => Some((n.clone(), Unit { terms: vec![] })),
                _ => None,
            },
            _ => None,
        },
        _ => None,
    }
}

impl Interp {
    fn arity(&self, name: &str, args: &[Value], min: usize, max: usize) -> Result<(), KError> {
        if args.len() >= min && args.len() <= max {
            return Ok(());
        }
        let n = self.bname(name);
        let given = args.len();
        Err(terr(if min == max && singular(min) {
            t!("{} takes {} argument ({} given)", n, min, given)
        } else if min == max {
            t!("{} takes {} arguments ({} given)", n, min, given)
        } else if max == usize::MAX && singular(min) {
            t!("{} takes at least {} argument ({} given)", n, min, given)
        } else if max == usize::MAX {
            t!("{} takes at least {} arguments ({} given)", n, min, given)
        } else {
            t!("{} takes {} to {} arguments ({} given)", n, min, max, given)
        }))
    }

    fn wrong(&self, name: &str, i: usize, want: &str, got: &Value) -> KError {
        let e = terr(t!(
            "argument {} of {} must be {} (got {})",
            i + 1,
            self.bname(name),
            want,
            got.type_name()
        ));
        let numbers = [
            t!("a number"),
            t!("a whole number"),
            t!("an angle or a number"),
        ];
        if matches!(got, Value::Nil) || numbers.iter().any(|n| n == want) {
            return ops::no_number(e, &[got]);
        }
        e
    }

    fn arg_str(&self, name: &str, args: &[Value], i: usize) -> Result<Rc<str>, KError> {
        match &args[i] {
            Value::Str(s) => Ok(s.clone()),
            other => Err(self.wrong(name, i, &t!("a string"), other)),
        }
    }

    fn arg_num(&self, name: &str, args: &[Value], i: usize) -> Result<Num, KError> {
        match &args[i] {
            Value::Num(n) => Ok(n.clone()),
            other => Err(self.wrong(name, i, &t!("a number"), other)),
        }
    }

    fn arg_int(&self, name: &str, args: &[Value], i: usize) -> Result<i64, KError> {
        match &args[i] {
            Value::Num(n) if n.is_integer() => n
                .to_i64()
                .ok_or_else(|| self.wrong(name, i, &t!("a whole number"), &args[i])),
            other => Err(self.wrong(name, i, &t!("a whole number"), other)),
        }
    }

    /// A whole number of any size: `gcd`, `factorial`, `hex` …
    fn arg_whole(&self, name: &str, args: &[Value], i: usize) -> Result<Int, KError> {
        match &args[i] {
            Value::Num(x) if x.is_integer() => match x.exact().to_ratio() {
                Some(r) => Ok(r.numer().clone()),
                None => Err(self.wrong(name, i, &t!("a whole number"), &args[i])),
            },
            other => Err(self.wrong(name, i, &t!("a whole number"), other)),
        }
    }

    /// An angle in degrees: `30°`, `0.5 turn`… or a plain number of degrees.
    fn degrees_of(&self, name: &str, args: &[Value]) -> Result<Num, KError> {
        match &args[0] {
            Value::Num(x) => Ok(x.clone()),
            Value::Qty(x, u) => units::convert(x, u, &units::unit_named("°"))
                .ok_or_else(|| self.wrong(name, 0, &t!("an angle or a number"), &args[0])),
            other => Err(self.wrong(name, 0, &t!("an angle or a number"), other)),
        }
    }

    /// `sin`, `cos`, `tan` of an angle (`30°`) or of a plain number of
    /// radians. Angles whose answer is a simple fraction give it exactly:
    /// sin(30°) is 1/2, so `sin(30°) == 0.5` is true.
    fn trig(&self, name: &str, args: &[Value]) -> Result<Num, KError> {
        let rad = match &args[0] {
            Value::Num(x) => x.to_f64(),
            Value::Qty(..) => {
                let d = self.degrees_of(name, args)?;
                if let Some(r) = d.to_ratio().filter(|r| d.is_exact() && r.is_integer()) {
                    if let Some(k) = r.numer().to_i64() {
                        if let Some(v) = exact_trig(name, k.rem_euclid(360))? {
                            return Ok(v);
                        }
                    }
                }
                d.to_f64().to_radians()
            }
            other => return Err(self.wrong(name, 0, &t!("an angle or a number"), other)),
        };
        let r = match name {
            "sin" => rad.sin(),
            "cos" => rad.cos(),
            _ => rad.tan(),
        };
        if !r.is_finite() {
            return Err(ops::num_err(NumError::Domain));
        }
        Ok(Num::A(r))
    }

    fn arg_list(&self, name: &str, args: &[Value], i: usize) -> Result<Vec<Value>, KError> {
        match &args[i] {
            Value::List(l) => Ok(l.borrow().clone()),
            Value::Range(a, b) => {
                if b - a >= MAX_ITEMS {
                    return Err(KError::new(
                        ErrorKind::Limit,
                        None,
                        t!("the range is too large to make a list"),
                    ));
                }
                Ok(args[i].as_list().unwrap())
            }
            other => Err(self.wrong(name, i, &t!("a list"), other)),
        }
    }

    fn arg_list_ref(
        &self,
        name: &str,
        args: &[Value],
        i: usize,
    ) -> Result<Rc<std::cell::RefCell<Vec<Value>>>, KError> {
        match &args[i] {
            Value::List(l) => Ok(l.clone()),
            other => Err(self.wrong(name, i, &t!("a list"), other)),
        }
    }

    fn arg_fn(&self, name: &str, args: &[Value], i: usize) -> Result<Value, KError> {
        match &args[i] {
            f if f.is_callable() => Ok(f.clone()),
            other => Err(self.wrong(name, i, &t!("a function"), other)),
        }
    }

    fn cwd(&self) -> std::path::PathBuf {
        std::env::current_dir().unwrap_or_else(|_| self.base_dir.clone())
    }

    fn next_u64(&mut self) -> u64 {
        // xorshift64*
        let mut x = self.rng;
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        self.rng = x;
        x.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }

    fn rand_below(&mut self, n: u64) -> u64 {
        if n <= 1 {
            return 0;
        }
        let zone = u64::MAX - (u64::MAX % n);
        loop {
            let r = self.next_u64();
            if r < zone {
                return r % n;
            }
        }
    }

    /// Items to iterate for map/filter/sum… (lists, ranges, strings).
    fn items(&self, name: &str, args: &[Value], i: usize) -> Result<Vec<Value>, KError> {
        match &args[i] {
            Value::Str(s) => Ok(s.chars().map(|c| Value::str(&c.to_string())).collect()),
            _ => self.arg_list(name, args, i),
        }
    }

    fn sort_values(
        &mut self,
        items: Vec<Value>,
        key: Option<&Value>,
        desc: bool,
        span: Span,
    ) -> R<Vec<Value>> {
        let keys: Vec<Value> = match key {
            Some(f) => {
                let mut ks = Vec::with_capacity(items.len());
                for it in &items {
                    ks.push(self.call_callback(f, vec![it.clone()], span)?);
                }
                ks
            }
            None => items.clone(),
        };
        let mut idx: Vec<usize> = (0..items.len()).collect();
        let mut error: Option<KError> = None;
        idx.sort_by(|&a, &b| match ops::order(&keys[a], &keys[b]) {
            Ok(o) => {
                if desc {
                    o.reverse()
                } else {
                    o
                }
            }
            Err(e) => {
                if error.is_none() {
                    error = Some(e);
                }
                Ordering::Equal
            }
        });
        if let Some(e) = error {
            return Err(e.into());
        }
        Ok(idx.into_iter().map(|i| items[i].clone()).collect())
    }

    /// (key function, descending) from the optional arguments of sort/sorted.
    fn sort_options(&self, name: &str, args: &[Value]) -> Result<(Option<Value>, bool), KError> {
        let mut key = None;
        let mut desc = false;
        for (i, a) in args.iter().enumerate().skip(1) {
            match a {
                f if f.is_callable() => key = Some(f.clone()),
                Value::Str(s) => {
                    desc = is_desc(s).ok_or_else(|| {
                        let (asc, desc) = order_words(self.lang);
                        terr(t!(
                            "order must be \"{}\" or \"{}\" (not \"{}\")",
                            asc,
                            desc,
                            s
                        ))
                    })?
                }
                Value::Bool(b) => desc = *b,
                other => return Err(self.wrong(name, i, &t!("a function or an order"), other)),
            }
        }
        Ok((key, desc))
    }

    /// `sum` and `avg` do not stick texts together: 100 + "" + 200 would
    /// look like a number.
    fn want_numbers(&self, name: &str, items: &[Value]) -> Result<(), KError> {
        let is_number = |v: &&Value| matches!(v, Value::Num(_) | Value::Qty(..));
        match items.iter().find(|v| !is_number(v)) {
            None => Ok(()),
            Some(v) => {
                let (name, shown) = (self.bname(name), v.repr());
                let message = t!("{} needs numbers, but one of the values is {}", name, shown);
                Err(ops::no_number(terr(message), &[v]))
            }
        }
    }

    fn sum_values(&self, items: &[Value]) -> Result<Value, KError> {
        let mut it = items.iter();
        let mut acc = match it.next() {
            Some(v) => v.clone(),
            None => return Ok(Value::int(0)),
        };
        for v in it {
            acc = ops::binary(crate::ast::BinOp::Add, &acc, v)?;
        }
        Ok(acc)
    }

    /// The values `sum`, `min`, `avg` … work on: a list argument, or all
    /// arguments, optionally mapped through a key function.
    fn collect_values(
        &mut self,
        name: &str,
        args: &[Value],
        span: Span,
    ) -> R<(Vec<Value>, Vec<Value>)> {
        self.arity(name, args, 1, usize::MAX).at(span)?;
        let single_list = matches!(args[0], Value::List(_) | Value::Range(..));
        if single_list && args.len() <= 2 {
            let items = self.arg_list(name, args, 0).at(span)?;
            if args.len() == 2 {
                let f = self.arg_fn(name, args, 1).at(span)?;
                let mut keys = Vec::with_capacity(items.len());
                for (k, it) in items.iter().enumerate() {
                    keys.push(self.call_callback(
                        &f,
                        vec![it.clone(), Value::int(k as i64 + 1)],
                        span,
                    )?);
                }
                return Ok((items, keys));
            }
            return Ok((items.clone(), items));
        }
        Ok((args.to_vec(), args.to_vec()))
    }

    fn extreme(&mut self, name: &str, args: &[Value], want: Ordering, span: Span) -> R<Value> {
        let (items, keys) = self.collect_values(name, args, span)?;
        if items.is_empty() {
            return Err(KError::new(
                ErrorKind::Index,
                Some(span),
                if want == Ordering::Less {
                    t!("cannot take the minimum of an empty list")
                } else {
                    t!("cannot take the maximum of an empty list")
                },
            )
            .into());
        }
        let mut best = 0;
        for i in 1..items.len() {
            if ops::order(&keys[i], &keys[best]).at(span)? == want {
                best = i;
            }
        }
        Ok(items[best].clone())
    }

    fn check_read(&self, path: &str) -> Result<std::path::PathBuf, KError> {
        self.caps.check_read(path, &self.cwd())
    }

    /// A path the program may write to. Its folder is made if it is not
    /// there yet: the program declared it, so it is not an error.
    fn check_write(&self, path: &str) -> Result<std::path::PathBuf, KError> {
        let full = self.caps.check_write(path, &self.cwd())?;
        if let Some(folder) = full.parent() {
            if !folder.exists() {
                std::fs::create_dir_all(folder).map_err(|e| io_err(path, e))?;
            }
        }
        Ok(full)
    }

    pub fn call_builtin(&mut self, name: &'static str, args: Vec<Value>, span: Span) -> R<Value> {
        self.builtin(name, args, span).map_err(|c| match c {
            Ctrl::Err(e) => Ctrl::Err(Box::new(e.at(span))),
            other => other,
        })
    }

    fn builtin(&mut self, name: &'static str, args: Vec<Value>, span: Span) -> R<Value> {
        let a = &args;
        let n = name;
        macro_rules! arity {
            ($min:expr, $max:expr) => {
                self.arity(n, a, $min, $max)?
            };
        }
        let nil = Ok(Value::Nil);
        match name {
            // ----- input / output -----
            "print" => {
                let mut line: Vec<String> = Vec::with_capacity(a.len());
                for v in a {
                    line.push(self.show(v, span)?);
                }
                let mut s = line.join(" ");
                s.push('\n');
                self.write_out(&s);
                nil
            }
            "input" => {
                arity!(0, 1);
                if let Some(p) = a.first() {
                    let p = p.display();
                    self.write_out(&p);
                }
                if let Some(lines) = self.given_input.as_mut() {
                    // Show the line as if it had been typed.
                    let line = lines.pop_front();
                    return match line {
                        Some(line) => {
                            self.write_out(&format!("{}\n", line));
                            Ok(Value::str(&line))
                        }
                        None => nil,
                    };
                }
                use std::io::Write;
                let _ = std::io::stdout().flush();
                let mut s = String::new();
                match std::io::stdin().read_line(&mut s) {
                    Ok(0) | Err(_) => nil,
                    Ok(_) => Ok(Value::str(s.trim_end_matches(['\n', '\r']))),
                }
            }
            "exit" => {
                arity!(0, 1);
                let code = if a.is_empty() {
                    0
                } else {
                    self.arg_int(n, a, 0)?
                };
                Err(Ctrl::Exit(code as i32))
            }
            "sleep" => {
                arity!(1, 1);
                let secs = match &a[0] {
                    Value::Num(x) => x.to_f64(),
                    Value::Qty(x, u) => match units::convert(x, u, &units::unit_named("s")) {
                        Some(s) => s.to_f64(),
                        None => return Err(self.wrong(n, 0, &t!("a duration"), &a[0]).into()),
                    },
                    other => return Err(self.wrong(n, 0, &t!("a duration"), other).into()),
                };
                // A web page shows the output only when the program ends,
                // so waiting there would only hold the page up.
                if secs > 0.0 && secs.is_finite() && !crate::host::IN_WEB_PAGE {
                    std::thread::sleep(std::time::Duration::from_secs_f64(secs.min(86_400.0)));
                }
                nil
            }
            "error" => {
                arity!(1, 1);
                Err(Ctrl::Throw(a[0].clone(), span))
            }

            // ----- types and conversion -----
            "len" => {
                arity!(1, 1);
                Ok(Value::int(match &a[0] {
                    Value::Str(s) => s.chars().count() as i64,
                    Value::List(l) => l.borrow().len() as i64,
                    Value::Map(m) => m.borrow().len() as i64,
                    Value::Range(x, y) => (y - x + 1).max(0),
                    other => {
                        return Err(self.wrong(n, 0, &t!("a string, list or map"), other).into())
                    }
                }))
            }
            "type" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Object(o) => Ok(Value::Str(o.borrow().class.name().clone())),
                    other => Ok(Value::str(other.type_id())),
                }
            }
            "str" => {
                arity!(1, 1);
                Ok(Value::str(&self.show(&a[0], span)?))
            }
            "num" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Num(_) | Value::Qty(..) => Ok(a[0].clone()),
                    Value::Str(s) => parse_number_text(s)
                        .ok_or_else(|| terr(t!("'{}' is not a number", s)).into()),
                    Value::Bool(b) => Ok(Value::int(*b as i64)),
                    other => Err(self.wrong(n, 0, &t!("a string"), other).into()),
                }
            }
            "unit" => {
                arity!(1, 1);
                Ok(Value::str(&match &a[0] {
                    Value::Qty(_, u) => u.display(),
                    Value::Num(_) => String::new(),
                    other => return Err(self.wrong(n, 0, &t!("a number"), other).into()),
                }))
            }
            "value" => {
                arity!(1, 2);
                let v = if a.len() == 2 {
                    let us = self.arg_str(n, a, 1)?;
                    let u =
                        unit_from_text(&us).ok_or_else(|| terr(t!("'{}' is not a unit", us)))?;
                    ops::convert(&a[0], &u)?
                } else {
                    a[0].clone()
                };
                match v {
                    Value::Num(x) | Value::Qty(x, _) => Ok(Value::Num(x)),
                    other => Err(self.wrong(n, 0, &t!("a number"), &other).into()),
                }
            }

            // ----- numbers -----
            "abs" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Num(x) => Ok(Value::Num(x.abs())),
                    Value::Qty(x, u) => Ok(Value::Qty(x.abs(), u.clone())),
                    other => Err(self.wrong(n, 0, &t!("a number"), other).into()),
                }
            }
            "round" | "floor" | "ceil" => {
                arity!(1, 2);
                let digits = if a.len() == 2 {
                    self.arg_int(n, a, 1)?
                } else {
                    0
                };
                let f = |x: &Num| match name {
                    "round" => x.round_to(digits),
                    "floor" => x.floor_to(digits),
                    _ => x.ceil_to(digits),
                };
                match &a[0] {
                    Value::Num(x) => Ok(Value::Num(f(x))),
                    Value::Qty(x, u) => Ok(Value::Qty(f(x), u.clone())),
                    other => Err(self.wrong(n, 0, &t!("a number"), other).into()),
                }
            }
            "sqrt" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Num(x) => Ok(Value::Num(x.sqrt().map_err(ops::num_err)?)),
                    Value::Qty(x, u) if u.is_percent() => {
                        let x = ops::percent_plain(x, u);
                        Ok(Value::Num(x.sqrt().map_err(ops::num_err)?))
                    }
                    Value::Qty(x, u) => {
                        if u.terms.iter().any(|(_, p)| p % 2 != 0) {
                            return Err(KError::new(
                                ErrorKind::Unit,
                                None,
                                t!("the square root of {} has no unit", a[0].display()),
                            )
                            .into());
                        }
                        let half = Unit {
                            terms: u.terms.iter().map(|(d, p)| (d.clone(), p / 2)).collect(),
                        };
                        Ok(Value::qty(x.sqrt().map_err(ops::num_err)?, half))
                    }
                    other => Err(self.wrong(n, 0, &t!("a number"), other).into()),
                }
            }
            "sin" | "cos" | "tan" => {
                arity!(1, 1);
                Ok(Value::Num(self.trig(n, a)?))
            }
            "asin" | "acos" | "atan" => {
                arity!(1, 1);
                let x = self.arg_num(n, a, 0)?.to_f64();
                if name != "atan" && !(-1.0..=1.0).contains(&x) {
                    return Err(ops::num_err(NumError::Domain).into());
                }
                Ok(Value::Num(Num::A(match name {
                    "asin" => x.asin(),
                    "acos" => x.acos(),
                    _ => x.atan(),
                })))
            }
            "atan2" => {
                arity!(2, 2);
                let y = self.arg_num(n, a, 0)?.to_f64();
                let x = self.arg_num(n, a, 1)?.to_f64();
                Ok(Value::Num(Num::A(y.atan2(x))))
            }
            "degrees" => {
                arity!(1, 1);
                let deg = units::unit_named("°");
                match &a[0] {
                    Value::Num(x) => Ok(Value::qty(Num::A(x.to_f64().to_degrees()), deg)),
                    Value::Qty(x, u) => match units::convert(x, u, &deg) {
                        Some(d) => Ok(Value::qty(d, deg)),
                        None => Err(self.wrong(n, 0, &t!("an angle or a number"), &a[0]).into()),
                    },
                    other => Err(self.wrong(n, 0, &t!("an angle or a number"), other).into()),
                }
            }
            "radians" => {
                arity!(1, 1);
                let d = self.degrees_of(n, a)?;
                Ok(Value::Num(Num::A(d.to_f64().to_radians())))
            }
            "log" => {
                arity!(1, 2);
                let x = self.arg_num(n, a, 0)?;
                let base = if a.len() == 2 {
                    Some(self.arg_num(n, a, 1)?)
                } else {
                    None
                };
                Ok(Value::Num(log(&x, base.as_ref()).map_err(ops::num_err)?))
            }
            "exp" => {
                arity!(1, 1);
                let x = self.arg_num(n, a, 0)?;
                if x.is_zero() {
                    return Ok(Value::Num(Num::one()));
                }
                let r = x.to_f64().exp();
                if !r.is_finite() {
                    return Err(ops::num_err(NumError::TooLarge).into());
                }
                Ok(Value::Num(Num::A(r)))
            }
            "gcd" | "lcm" => {
                arity!(1, usize::MAX);
                let mut acc = self.arg_whole(n, a, 0)?.abs();
                for i in 1..a.len() {
                    let b = self.arg_whole(n, a, i)?.abs();
                    acc = if name == "gcd" {
                        acc.gcd(&b)
                    } else if acc.is_zero() || b.is_zero() {
                        Int::zero()
                    } else {
                        acc.div_exact(&acc.gcd(&b)).mul(&b)
                    };
                }
                Ok(Value::Num(Num::E(Ratio::from_int(acc))))
            }
            "factorial" => {
                arity!(1, 1);
                let k = self.arg_int(n, a, 0)?;
                if k < 0 {
                    return Err(ops::num_err(NumError::Domain).into());
                }
                if k > 10_000 {
                    return Err(ops::num_err(NumError::TooLarge).into());
                }
                let mut acc = Int::one();
                for i in 2..=k {
                    acc = acc.mul(&Int::from_i128(i as i128));
                }
                Ok(Value::Num(Num::E(Ratio::from_int(acc))))
            }
            "hex" | "bin" | "oct" => {
                arity!(1, 1);
                let v = self.arg_whole(n, a, 0)?;
                let (radix, prefix) = match name {
                    "hex" => (16, "0x"),
                    "oct" => (8, "0o"),
                    _ => (2, "0b"),
                };
                let mut digits = Vec::new();
                let mut m = v.magnitude();
                while !m.is_zero() {
                    let (q, r) = m.divrem_small(radix);
                    digits.push(std::char::from_digit(r, radix).unwrap_or('0'));
                    m = q;
                }
                if digits.is_empty() {
                    digits.push('0');
                }
                let sign = if v.is_negative() { "-" } else { "" };
                let body: String = digits.iter().rev().collect();
                Ok(Value::str(&format!("{}{}{}", sign, prefix, body)))
            }
            "bit_and" | "bit_or" | "bit_xor" => {
                arity!(2, 2);
                let x = self.arg_int(n, a, 0)?;
                let y = self.arg_int(n, a, 1)?;
                Ok(Value::int(match name {
                    "bit_and" => x & y,
                    "bit_or" => x | y,
                    _ => x ^ y,
                }))
            }
            "bit_not" => {
                arity!(1, 1);
                Ok(Value::int(!self.arg_int(n, a, 0)?))
            }
            "shift_left" | "shift_right" => {
                arity!(2, 2);
                let x = self.arg_whole(n, a, 0)?;
                let k = self.arg_int(n, a, 1)?;
                if k < 0 {
                    return Err(self.wrong(n, 1, &t!("a whole number"), &a[1]).into());
                }
                if k > 100_000 {
                    return Err(ops::num_err(NumError::TooLarge).into());
                }
                let p = Int::from_i128(2).pow(k as u32);
                let r = if name == "shift_left" {
                    x.mul(&p)
                } else {
                    x.divmod_floor(&p).0
                };
                Ok(Value::Num(Num::E(Ratio::from_int(r))))
            }
            "approx" | "exact" => {
                arity!(1, 1);
                let f = |x: &Num| {
                    if name == "approx" {
                        x.approx()
                    } else {
                        x.exact()
                    }
                };
                match &a[0] {
                    Value::Num(x) => Ok(Value::Num(f(x))),
                    Value::Qty(x, u) => Ok(Value::Qty(f(x), u.clone())),
                    other => Err(self.wrong(n, 0, &t!("a number"), other).into()),
                }
            }
            "format" => {
                arity!(1, 2);
                let digits = if a.len() == 2 {
                    Some(self.arg_int(n, a, 1)?.clamp(0, 100) as usize)
                } else {
                    None
                };
                let fmt = |x: &Num| match digits {
                    Some(d) => group_digits(&x.to_fixed(d)),
                    None => group_digits(&x.to_string()),
                };
                match &a[0] {
                    Value::Num(x) => Ok(Value::str(&fmt(x))),
                    Value::Qty(x, u) => Ok(Value::str(&u.attach(&fmt(x)))),
                    other => Ok(Value::str(&other.display())),
                }
            }
            "random" => {
                arity!(0, 0);
                let f = (self.next_u64() >> 11) as f64 / (1u64 << 53) as f64;
                Ok(Value::Num(Num::A(f)))
            }
            "random_int" => {
                arity!(2, 2);
                let (lo, hi) = (self.arg_int(n, a, 0)?, self.arg_int(n, a, 1)?);
                if hi < lo {
                    return Err(terr(t!(
                        "the range of {} is reversed ({} > {})",
                        self.bname("random_int"),
                        lo,
                        hi
                    ))
                    .into());
                }
                let span_len = (hi - lo) as u64 + 1;
                Ok(Value::int(lo + self.rand_below(span_len) as i64))
            }
            "choice" => {
                arity!(1, 1);
                let items = self.items(n, a, 0)?;
                if items.is_empty() {
                    return Err(KError::new(
                        ErrorKind::Index,
                        None,
                        t!("cannot choose from an empty list"),
                    )
                    .into());
                }
                let k = self.rand_below(items.len() as u64) as usize;
                Ok(items[k].clone())
            }
            "shuffle" => {
                arity!(1, 1);
                let l = self.arg_list_ref(n, a, 0)?;
                let len = l.borrow().len();
                for i in (1..len).rev() {
                    let j = self.rand_below(i as u64 + 1) as usize;
                    l.borrow_mut().swap(i, j);
                }
                nil
            }

            // ----- lists -----
            "push" => {
                arity!(2, usize::MAX);
                let l = self.arg_list_ref(n, a, 0)?;
                l.borrow_mut().extend(a[1..].iter().cloned());
                nil
            }
            "pop" => {
                arity!(1, 2);
                let l = self.arg_list_ref(n, a, 0)?;
                let len = l.borrow().len();
                if len == 0 {
                    return Err(KError::new(
                        ErrorKind::Index,
                        None,
                        t!("cannot pop from an empty list"),
                    )
                    .into());
                }
                let k = if a.len() == 2 {
                    norm_index(&a[1], len)?
                } else {
                    len - 1
                };
                let v = l.borrow_mut().remove(k);
                Ok(v)
            }
            "insert" => {
                arity!(3, 3);
                let l = self.arg_list_ref(n, a, 0)?;
                let len = l.borrow().len();
                let k = self.arg_int(n, a, 1)?;
                if k < 1 || k as usize > len + 1 {
                    return Err(KError::new(
                        ErrorKind::Index,
                        None,
                        t!("cannot insert at position {} (1 to {})", k, len + 1),
                    )
                    .into());
                }
                l.borrow_mut().insert(k as usize - 1, a[2].clone());
                nil
            }
            "remove" => {
                arity!(2, 2);
                match &a[0] {
                    Value::List(l) => {
                        let len = l.borrow().len();
                        let k = norm_index(&a[1], len)?;
                        let v = l.borrow_mut().remove(k);
                        Ok(v)
                    }
                    Value::Map(m) => {
                        let key = match &a[1] {
                            // As in m[2], a number stands for its text.
                            Value::Num(k) => k.to_string().into(),
                            _ => self.arg_str(n, a, 1)?,
                        };
                        Ok(m.borrow_mut().remove(&key).unwrap_or(Value::Nil))
                    }
                    other => Err(self.wrong(n, 0, &t!("a list or map"), other).into()),
                }
            }
            "sort" => {
                arity!(1, 3);
                let l = self.arg_list_ref(n, a, 0)?;
                let (key, desc) = self.sort_options(n, a)?;
                let items = l.borrow().clone();
                let sorted = self.sort_values(items, key.as_ref(), desc, span)?;
                *l.borrow_mut() = sorted;
                nil
            }
            "sorted" => {
                arity!(1, 3);
                let items = match &a[0] {
                    Value::Map(m) => m
                        .borrow()
                        .keys()
                        .iter()
                        .map(|k| Value::Str(k.clone()))
                        .collect(),
                    _ => self.items(n, a, 0)?,
                };
                let (key, desc) = self.sort_options(n, a)?;
                Ok(Value::list(self.sort_values(
                    items,
                    key.as_ref(),
                    desc,
                    span,
                )?))
            }
            "reverse" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Str(s) => Ok(Value::str(&s.chars().rev().collect::<String>())),
                    _ => {
                        let mut v = self.arg_list(n, a, 0)?;
                        v.reverse();
                        Ok(Value::list(v))
                    }
                }
            }
            "map" => {
                arity!(2, 2);
                let f = self.arg_fn(n, a, 1)?;
                if let Value::Map(m) = &a[0] {
                    let pairs: Vec<(Rc<str>, Value)> = m
                        .borrow()
                        .iter()
                        .map(|(k, v)| (k.clone(), v.clone()))
                        .collect();
                    let mut out = MapData::new();
                    for (k, v) in pairs {
                        let r = self.call_callback(&f, vec![v, Value::Str(k.clone())], span)?;
                        out.set(k, r);
                    }
                    return Ok(Value::map(out));
                }
                let items = self.items(n, a, 0)?;
                let mut out = Vec::with_capacity(items.len());
                for (k, it) in items.into_iter().enumerate() {
                    out.push(self.call_callback(&f, vec![it, Value::int(k as i64 + 1)], span)?);
                }
                Ok(Value::list(out))
            }
            "filter" => {
                arity!(2, 2);
                let f = self.arg_fn(n, a, 1)?;
                if let Value::Map(m) = &a[0] {
                    let pairs: Vec<(Rc<str>, Value)> = m
                        .borrow()
                        .iter()
                        .map(|(k, v)| (k.clone(), v.clone()))
                        .collect();
                    let mut out = MapData::new();
                    for (k, v) in pairs {
                        let r =
                            self.call_callback(&f, vec![v.clone(), Value::Str(k.clone())], span)?;
                        if ops::truthy(&r)? {
                            out.set(k, v);
                        }
                    }
                    return Ok(Value::map(out));
                }
                let items = self.items(n, a, 0)?;
                let mut out = Vec::new();
                for (k, it) in items.into_iter().enumerate() {
                    let r =
                        self.call_callback(&f, vec![it.clone(), Value::int(k as i64 + 1)], span)?;
                    if ops::truthy(&r)? {
                        out.push(it);
                    }
                }
                Ok(Value::list(out))
            }
            "reduce" => {
                arity!(2, 3);
                let items = self.items(n, a, 0)?;
                let f = self.arg_fn(n, a, 1)?;
                let mut it = items.into_iter();
                let mut acc = match a.get(2) {
                    Some(init) => init.clone(),
                    None => it.next().ok_or_else(|| {
                        KError::new(
                            ErrorKind::Index,
                            None,
                            t!("cannot reduce an empty list without a start value"),
                        )
                    })?,
                };
                for x in it {
                    acc = self.call_value(&f, vec![acc, x], span)?;
                }
                Ok(acc)
            }
            "sum" => {
                let (_, keys) = self.collect_values(n, a, span)?;
                self.want_numbers(n, &keys)?;
                Ok(self.sum_values(&keys)?)
            }
            "avg" => {
                let (_, keys) = self.collect_values(n, a, span)?;
                if keys.is_empty() {
                    return Err(KError::new(
                        ErrorKind::Math,
                        None,
                        t!("cannot average an empty list"),
                    )
                    .into());
                }
                self.want_numbers(n, &keys)?;
                let total = self.sum_values(&ops::on_one_scale(keys.clone()))?;
                Ok(ops::binary(
                    crate::ast::BinOp::Div,
                    &total,
                    &Value::int(keys.len() as i64),
                )?)
            }
            "min" => self.extreme(n, a, Ordering::Less, span),
            "max" => self.extreme(n, a, Ordering::Greater, span),
            "count" => {
                arity!(1, 2);
                if let (Value::Str(s), Some(Value::Str(sub))) = (&a[0], a.get(1)) {
                    if sub.is_empty() {
                        return Ok(Value::int(0));
                    }
                    return Ok(Value::int(s.matches(&**sub).count() as i64));
                }
                let items = self.items(n, a, 0)?;
                match a.get(1) {
                    None => Ok(Value::int(items.len() as i64)),
                    Some(f) if f.is_callable() => {
                        let mut c = 0;
                        for it in items {
                            if ops::truthy(&self.call_callback(f, vec![it], span)?)? {
                                c += 1;
                            }
                        }
                        Ok(Value::int(c))
                    }
                    Some(x) => Ok(Value::int(
                        items.iter().filter(|it| equal(it, x)).count() as i64
                    )),
                }
            }
            "any" | "all" => {
                arity!(1, 2);
                let items = self.items(n, a, 0)?;
                let want_any = name == "any";
                for it in items {
                    let b = if a.len() == 2 {
                        let f = self.arg_fn(n, a, 1)?;
                        ops::truthy(&self.call_callback(&f, vec![it], span)?)?
                    } else {
                        ops::truthy(&it)?
                    };
                    if b == want_any {
                        return Ok(Value::Bool(want_any));
                    }
                }
                Ok(Value::Bool(!want_any))
            }
            "first" | "last" => {
                arity!(1, 2);
                let items = self.items(n, a, 0)?;
                if a.len() == 2 {
                    let k = self.arg_int(n, a, 1)?.max(0) as usize;
                    let k = k.min(items.len());
                    let part = if name == "first" {
                        items[..k].to_vec()
                    } else {
                        items[items.len() - k..].to_vec()
                    };
                    return Ok(if let Value::Str(_) = &a[0] {
                        Value::str(&part.iter().map(|v| v.display()).collect::<String>())
                    } else {
                        Value::list(part)
                    });
                }
                Ok(if name == "first" {
                    items.first()
                } else {
                    items.last()
                }
                .cloned()
                .unwrap_or(Value::Nil))
            }
            "contains" | "has" => {
                arity!(2, 2);
                Ok(Value::Bool(ops::contains(&a[0], &a[1])?))
            }
            "index_of" => {
                arity!(2, 2);
                match (&a[0], &a[1]) {
                    (Value::Str(s), Value::Str(sub)) => Ok(match s.find(&**sub) {
                        Some(byte) => Value::int(s[..byte].chars().count() as i64 + 1),
                        None => Value::Nil,
                    }),
                    _ => {
                        let items = self.arg_list(n, a, 0)?;
                        Ok(match items.iter().position(|x| equal(x, &a[1])) {
                            Some(k) => Value::int(k as i64 + 1),
                            None => Value::Nil,
                        })
                    }
                }
            }
            "union" | "intersection" | "difference" => {
                arity!(2, 2);
                let xs = self.arg_list(n, a, 0)?;
                let ys = self.arg_list(n, a, 1)?;
                let mut out: Vec<Value> = Vec::new();
                let has = |list: &[Value], v: &Value| list.iter().any(|x| equal(x, v));
                for x in &xs {
                    let keep = match name {
                        "union" => true,
                        "intersection" => has(&ys, x),
                        _ => !has(&ys, x),
                    };
                    if keep && !has(&out, x) {
                        out.push(x.clone());
                    }
                }
                if name == "union" {
                    for y in &ys {
                        if !has(&out, y) {
                            out.push(y.clone());
                        }
                    }
                }
                Ok(Value::list(out))
            }
            "args" => {
                arity!(0, 0);
                Ok(Value::list(
                    self.args.iter().map(|x| Value::str(x)).collect(),
                ))
            }
            "unique" => {
                arity!(1, 1);
                let items = self.items(n, a, 0)?;
                let mut seen: HashSet<String> = HashSet::new();
                let mut out: Vec<Value> = Vec::new();
                for it in items {
                    let simple = matches!(
                        it,
                        Value::Num(_) | Value::Str(_) | Value::Bool(_) | Value::Nil
                    );
                    if simple {
                        let key = format!("{}:{}", it.type_id(), it.repr());
                        if seen.insert(key) {
                            out.push(it);
                        }
                    } else if !out.iter().any(|o| equal(o, &it)) {
                        out.push(it);
                    }
                }
                Ok(Value::list(out))
            }
            "zip" => {
                arity!(2, usize::MAX);
                let lists: Vec<Vec<Value>> = (0..a.len())
                    .map(|i| self.items(n, a, i))
                    .collect::<Result<_, _>>()?;
                let len = lists.iter().map(|l| l.len()).min().unwrap_or(0);
                Ok(Value::list(
                    (0..len)
                        .map(|i| Value::list(lists.iter().map(|l| l[i].clone()).collect()))
                        .collect(),
                ))
            }
            "range" => {
                arity!(1, 3);
                if a.len() == 1 {
                    return Ok(Value::Range(1, self.arg_int(n, a, 0)?));
                }
                if a.len() == 2 {
                    return Ok(Value::Range(self.arg_int(n, a, 0)?, self.arg_int(n, a, 1)?));
                }
                let (lo, hi, step) = (
                    self.arg_num(n, a, 0)?,
                    self.arg_num(n, a, 1)?,
                    self.arg_num(n, a, 2)?,
                );
                if step.is_zero() {
                    return Err(terr(t!("the step of {} cannot be 0", self.bname("range"))).into());
                }
                let mut out = Vec::new();
                let mut x = lo;
                let up = !step.is_negative();
                while if up {
                    x.cmp(&hi) != Ordering::Greater
                } else {
                    x.cmp(&hi) != Ordering::Less
                } {
                    out.push(Value::Num(x.clone()));
                    if out.len() as i64 > MAX_ITEMS {
                        return Err(KError::new(
                            ErrorKind::Limit,
                            None,
                            t!("the range is too large"),
                        )
                        .into());
                    }
                    x = x.add(&step);
                }
                Ok(Value::list(out))
            }

            // ----- maps -----
            "keys" | "values" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Map(m) => {
                        let m = m.borrow();
                        Ok(Value::list(if name == "keys" {
                            m.keys().iter().map(|k| Value::Str(k.clone())).collect()
                        } else {
                            m.iter().map(|(_, v)| v.clone()).collect()
                        }))
                    }
                    other => Err(self.wrong(n, 0, &t!("a map"), other).into()),
                }
            }
            "get" => {
                arity!(2, 3);
                let default = a.get(2).cloned().unwrap_or(Value::Nil);
                match &a[0] {
                    Value::Map(m) => {
                        let key = match &a[1] {
                            Value::Str(s) => s.clone(),
                            Value::Num(x) => Rc::from(x.to_string()),
                            other => return Err(self.wrong(n, 1, &t!("a string"), other).into()),
                        };
                        Ok(m.borrow().get(&key).cloned().unwrap_or(default))
                    }
                    Value::List(_) | Value::Range(..) | Value::Str(_) => {
                        Ok(crate::interp::index_value(&a[0], &a[1]).unwrap_or(default))
                    }
                    other => Err(self.wrong(n, 0, &t!("a map or list"), other).into()),
                }
            }

            // ----- text -----
            "upper" | "lower" | "trim" => {
                arity!(1, 1);
                let s = self.arg_str(n, a, 0)?;
                Ok(Value::str(&match name {
                    "upper" => s.to_uppercase(),
                    "lower" => s.to_lowercase(),
                    _ => s.trim().to_string(),
                }))
            }
            "split" => {
                arity!(1, 2);
                let s = self.arg_str(n, a, 0)?;
                let parts: Vec<Value> = if a.len() == 1 {
                    s.split_whitespace().map(Value::str).collect()
                } else {
                    let sep = self.arg_str(n, a, 1)?;
                    if sep.is_empty() {
                        s.chars().map(|c| Value::str(&c.to_string())).collect()
                    } else {
                        s.split(&*sep).map(Value::str).collect()
                    }
                };
                Ok(Value::list(parts))
            }
            "split_lines" => {
                arity!(1, 1);
                let s = self.arg_str(n, a, 0)?;
                Ok(Value::list(s.lines().map(Value::str).collect()))
            }
            "join" => {
                arity!(1, 2);
                let items = self.arg_list(n, a, 0)?;
                let sep = if a.len() == 2 {
                    self.arg_str(n, a, 1)?.to_string()
                } else {
                    String::new()
                };
                let mut parts = Vec::with_capacity(items.len());
                for v in &items {
                    parts.push(self.show(v, span)?);
                }
                Ok(Value::str(&parts.join(&sep)))
            }
            "replace" => {
                arity!(3, 3);
                let s = self.arg_str(n, a, 0)?;
                let from = self.arg_str(n, a, 1)?;
                let to = a[2].display();
                if from.is_empty() {
                    return Ok(Value::Str(s));
                }
                Ok(Value::str(&s.replace(&*from, &to)))
            }
            "starts_with" | "ends_with" => {
                arity!(2, 2);
                let s = self.arg_str(n, a, 0)?;
                let p = self.arg_str(n, a, 1)?;
                Ok(Value::Bool(if name == "starts_with" {
                    s.starts_with(&*p)
                } else {
                    s.ends_with(&*p)
                }))
            }
            "chars" => {
                arity!(1, 1);
                let s = self.arg_str(n, a, 0)?;
                Ok(Value::list(
                    s.chars().map(|c| Value::str(&c.to_string())).collect(),
                ))
            }
            "code_point" => {
                arity!(1, 1);
                let s = self.arg_str(n, a, 0)?;
                let mut it = s.chars();
                match (it.next(), it.next()) {
                    (Some(c), None) => Ok(Value::int(c as i64)),
                    _ => Err(self.wrong(n, 0, &t!("a single character"), &a[0]).into()),
                }
            }
            "from_code_point" => {
                arity!(1, 1);
                let k = self.arg_int(n, a, 0)?;
                match u32::try_from(k).ok().and_then(char::from_u32) {
                    Some(c) => Ok(Value::str(&c.to_string())),
                    None => Err(KError::new(
                        ErrorKind::Math,
                        None,
                        t!("{} is not the number of a character", k),
                    )
                    .hint(t!(
                        "characters are numbered from 0 to 1114111 (0x10FFFF), except 55296 to 57343"
                    ))
                    .into()),
                }
            }

            // ----- time -----
            "now" => {
                arity!(0, 0);
                let t = time::now_local();
                let days = time::WEEKDAYS[t.weekday as usize];
                let vals = [
                    Value::int(t.year),
                    Value::int(t.month as i64),
                    Value::int(t.day as i64),
                    Value::int(t.hour as i64),
                    Value::int(t.minute as i64),
                    Value::int(t.second as i64),
                    Value::str(days[0]),
                    Value::str(&t.text()),
                ];
                let mut m = MapData::new();
                let mut others = Vec::new();
                for (names, v) in time::PARTS.iter().zip(vals) {
                    for (name, day) in names.iter().zip(days).skip(1) {
                        let same = match names[0] {
                            "weekday" => Value::str(day),
                            _ => v.clone(),
                        };
                        others.push((*name, same));
                    }
                    m.set(Rc::from(names[0]), v);
                }
                Ok(Value::map(m.with_other_names(others)))
            }
            "today" => {
                arity!(0, 0);
                Ok(Value::str(&time::now_local().date_text()))
            }

            // ----- data formats -----
            "json_parse" => {
                arity!(1, 1);
                let s = self.arg_str(n, a, 0)?;
                Ok(json::parse(&s)?)
            }
            "json_text" => {
                arity!(1, 2);
                let indent = match a.get(1) {
                    None | Some(Value::Bool(false)) => None,
                    Some(Value::Bool(true)) => Some(2),
                    Some(_) => Some(self.arg_int(n, a, 1)?.clamp(0, 16) as usize),
                };
                Ok(Value::str(&json::to_text(&a[0], indent)?))
            }

            // ----- files (need permission) -----
            "read_text" | "read_lines" | "read_csv" => {
                arity!(1, 1);
                let path = self.arg_str(n, a, 0)?;
                let full = self.check_read(&path)?;
                let text = read_text_file(&full, &path)?;
                Ok(match name {
                    "read_text" => Value::str(&text),
                    "read_lines" => Value::list(text.lines().map(Value::str).collect()),
                    _ => Value::list(table_of(&text, &path)?),
                })
            }
            "write_text" | "append_text" => {
                arity!(2, 2);
                let path = self.arg_str(n, a, 0)?;
                let full = self.check_write(&path)?;
                let text = a[1].display();
                let r = if name == "write_text" {
                    std::fs::write(&full, text.as_bytes())
                } else {
                    use std::io::Write;
                    std::fs::OpenOptions::new()
                        .create(true)
                        .append(true)
                        .open(&full)
                        .and_then(|mut f| f.write_all(text.as_bytes()))
                };
                r.map_err(|e| io_err(&path, e))?;
                nil
            }
            "read_bytes" => {
                arity!(1, 1);
                let path = self.arg_str(n, a, 0)?;
                let full = self.check_read(&path)?;
                let bytes = std::fs::read(&full).map_err(|e| io_err(&path, e))?;
                if bytes.len() as i64 > MAX_ITEMS {
                    return Err(KError::new(
                        ErrorKind::Limit,
                        None,
                        t!("file '{}' is too large to read as a list", path),
                    )
                    .into());
                }
                Ok(Value::list(
                    bytes.into_iter().map(|b| Value::int(b as i64)).collect(),
                ))
            }
            "write_bytes" => {
                arity!(2, 2);
                let path = self.arg_str(n, a, 0)?;
                let full = self.check_write(&path)?;
                let what = t!("a list of numbers from 0 to 255");
                let mut bytes = Vec::new();
                match &a[1] {
                    Value::List(items) => {
                        let items = items.borrow();
                        bytes.reserve(items.len());
                        for v in items.iter() {
                            let b = match v {
                                Value::Num(x) if x.is_integer() => x.to_i64(),
                                _ => None,
                            };
                            match b {
                                Some(b @ 0..=255) => bytes.push(b as u8),
                                _ => return Err(self.wrong(n, 1, &what, &a[1]).into()),
                            }
                        }
                    }
                    other => return Err(self.wrong(n, 1, &what, other).into()),
                }
                std::fs::write(&full, &bytes).map_err(|e| io_err(&path, e))?;
                nil
            }
            "write_csv" => {
                arity!(2, 2);
                let path = self.arg_str(n, a, 0)?;
                let full = self.check_write(&path)?;
                let rows = self.arg_list(n, a, 1)?;
                let cell = |v: &Value| match v {
                    Value::Nil => String::new(),
                    Value::Num(n) => n.for_files(),
                    Value::Qty(n, u) => u.format_for_files(n),
                    other => other.display(),
                };
                let mut out: Vec<Vec<String>> = Vec::new();
                if rows.iter().all(|r| matches!(r, Value::Map(_))) && !rows.is_empty() {
                    let mut header: Vec<Rc<str>> = Vec::new();
                    for r in &rows {
                        if let Value::Map(m) = r {
                            for k in m.borrow().keys() {
                                if !header.contains(k) {
                                    header.push(k.clone());
                                }
                            }
                        }
                    }
                    out.push(header.iter().map(|h| h.to_string()).collect());
                    for r in &rows {
                        if let Value::Map(m) = r {
                            let m = m.borrow();
                            out.push(
                                header
                                    .iter()
                                    .map(|h| m.get(h).map(cell).unwrap_or_default())
                                    .collect(),
                            );
                        }
                    }
                } else {
                    for r in &rows {
                        match r.as_list() {
                            Some(cells) => out.push(cells.iter().map(cell).collect()),
                            None => out.push(vec![cell(r)]),
                        }
                    }
                }
                std::fs::write(&full, csv::write_rows(&out)).map_err(|e| io_err(&path, e))?;
                nil
            }
            "file_exists" => {
                arity!(1, 1);
                let path = self.arg_str(n, a, 0)?;
                let full = self.check_read(&path)?;
                Ok(Value::Bool(full.exists()))
            }
            "list_files" => {
                arity!(0, 1);
                let path: Rc<str> = if a.is_empty() {
                    Rc::from(".")
                } else {
                    self.arg_str(n, a, 0)?
                };
                let full = self.check_read(&path)?;
                let mut names: Vec<String> = std::fs::read_dir(&full)
                    .map_err(|e| io_err(&path, e))?
                    .filter_map(|e| e.ok())
                    .map(|e| e.file_name().to_string_lossy().to_string())
                    .collect();
                names.sort();
                Ok(Value::list(names.iter().map(|s| Value::str(s)).collect()))
            }
            "env" => {
                arity!(1, 1);
                let key = self.arg_str(n, a, 0)?;
                self.caps.check_env()?;
                Ok(match std::env::var(&*key) {
                    Ok(v) => Value::str(&v),
                    Err(_) => Value::Nil,
                })
            }
            _ => Err(KError::new(
                ErrorKind::Name,
                None,
                t!("built-in function {} is not available", name),
            )
            .into()),
        }
    }
}

/// sin, cos and tan of a whole number of degrees (0–359) when the answer is
/// 0, ±1/2 or ±1; `None` when it is not a fraction.
fn exact_trig(name: &str, k: i64) -> Result<Option<Num>, KError> {
    let v = match name {
        "sin" => match k {
            0 | 180 => Some((0, 1)),
            30 | 150 => Some((1, 2)),
            90 => Some((1, 1)),
            210 | 330 => Some((-1, 2)),
            270 => Some((-1, 1)),
            _ => None,
        },
        "cos" => match k {
            0 => Some((1, 1)),
            60 | 300 => Some((1, 2)),
            90 | 270 => Some((0, 1)),
            120 | 240 => Some((-1, 2)),
            180 => Some((-1, 1)),
            _ => None,
        },
        _ => match k {
            0 | 180 => Some((0, 1)),
            45 | 225 => Some((1, 1)),
            135 | 315 => Some((-1, 1)),
            90 | 270 => return Err(ops::num_err(NumError::Domain)),
            _ => None,
        },
    };
    Ok(v.map(|(n, d)| Num::ratio(n, d)))
}

/// The logarithm of `x` (natural, or to `base`). Exact when `x` is a whole
/// power of a whole `base`: log(8, 2) is 3.
fn log(x: &Num, base: Option<&Num>) -> Result<Num, NumError> {
    if x.is_zero() || x.is_negative() {
        return Err(NumError::Domain);
    }
    if let Some(b) = base {
        if b.is_zero() || b.is_negative() || b.num_eq(&Num::one()) {
            return Err(NumError::Domain);
        }
        if x.is_exact() && b.is_exact() && b.is_integer() {
            if let (Some(xr), Some(br)) = (x.to_ratio(), b.to_ratio()) {
                // x = b^k or 1/b^k for a whole k.
                let (target, sign) = if xr.is_integer() {
                    (xr.clone(), 1)
                } else {
                    match xr.recip() {
                        Some(r) if r.is_integer() => (r, -1),
                        _ => (Ratio::zero(), 0),
                    }
                };
                if sign != 0 {
                    let mut p = Ratio::one();
                    let mut k = 0i64;
                    while p.cmp(&target) == std::cmp::Ordering::Less && k < 100_000 {
                        p = p.mul(&br);
                        k += 1;
                    }
                    if p.cmp(&target) == std::cmp::Ordering::Equal {
                        return Ok(Num::int(sign * k));
                    }
                }
            }
        }
        let r = x.to_f64().ln() / b.to_f64().ln();
        return Ok(Num::A(r));
    }
    if x.num_eq(&Num::one()) {
        return Ok(Num::zero());
    }
    Ok(Num::A(x.to_f64().ln()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn number_text() {
        assert_eq!(parse_number_text("1,500").unwrap().display(), "1500");
        assert_eq!(parse_number_text("1,500円").unwrap().display(), "1500円");
        assert_eq!(parse_number_text("$12.50").unwrap().display(), "$12.50");
        assert_eq!(parse_number_text("25%").unwrap().display(), "25%");
        assert_eq!(parse_number_text("3万円").unwrap().display(), "3万円");
        assert_eq!(parse_number_text("-2.5e3").unwrap().display(), "-2500");
        assert_eq!(parse_number_text("１２３").unwrap().display(), "123");
        assert!(parse_number_text("2026-12-14").is_none());
        assert!(parse_number_text("abc").is_none());
        assert!(parse_number_text("3 apples").is_none());
        assert_eq!(parse_cell("0123").display(), "0123");
        assert_eq!(group_digits("-1234567.891"), "-1,234,567.891");
    }
}
