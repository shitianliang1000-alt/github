//! Built-in functions. Every name has translations (see
//! `keywords::BUILTIN_NAMES`): `print` = `表示` = `打印` = `출력` …

use crate::diag::{ErrorKind, KError, Span};
use crate::interp::{norm_index, At, Ctrl, Interp, R};
use crate::num::{Num, Ratio};
use crate::ops;
use crate::units::{self, Resolved, Unit};
use crate::value::*;
use crate::{csv, json, time};
use std::cmp::Ordering;
use std::collections::HashSet;
use std::rc::Rc;

/// Largest list a range may produce.
const MAX_ITEMS: i64 = 50_000_000;

fn terr(ja: impl Into<String>, en: impl Into<String>) -> KError {
    KError::new(ErrorKind::Type, None, ja, en)
}

fn io_err(path: &str, e: std::io::Error) -> KError {
    let (ja, en) = match e.kind() {
        std::io::ErrorKind::NotFound => ("見つかりません".to_string(), "not found".to_string()),
        std::io::ErrorKind::PermissionDenied => (
            "アクセスが拒否されました".to_string(),
            "permission denied".to_string(),
        ),
        _ => (e.to_string(), e.to_string()),
    };
    KError::new(
        ErrorKind::Io,
        None,
        format!("ファイル「{}」: {}", path, ja),
        format!("file '{}': {}", path, en),
    )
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
            format!("ファイル「{}」はテキストとして読めません", path),
            format!("file '{}' cannot be read as text", path),
        )
        .hint(
            "読めるのは UTF-8・Shift_JIS・UTF-16 のテキストです。Excel なら「CSV UTF-8」で保存し直します",
            "Kotoba reads UTF-8, Shift_JIS and UTF-16 text; in Excel, save it again as CSV UTF-8",
        )),
    }
}

/// Order words accepted by sort/sorted.
fn is_desc(s: &str) -> Option<bool> {
    match s {
        "desc" | "descending" | "降順" | "大きい順" | "降序" | "내림차순" => Some(true),
        "asc" | "ascending" | "昇順" | "小さい順" | "升序" | "오름차순" => Some(false),
        _ => None,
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

/// Parse text such as `"1,500"`, `"1500円"`, `"$12.50"`, `"25%"`, `"3万円"`.
/// Only known units are accepted. `None` if it is not a number.
pub fn parse_number_text(s: &str) -> Option<Value> {
    let t: String = s.trim().chars().map(crate::lexer::normalize).collect();
    let t = t.trim();
    let (prefix, rest) = match t.chars().next() {
        Some(c) if crate::lexer::is_currency_symbol(c) => {
            (Some(c.to_string()), t[c.len_utf8()..].trim_start())
        }
        _ => (None, t),
    };
    let bytes: Vec<char> = rest.chars().collect();
    let mut end = 0usize; // in chars
    let mut seen_digit = false;
    let mut i = 0usize;
    while i < bytes.len() {
        let c = bytes[i];
        if c.is_ascii_digit() {
            seen_digit = true;
        } else if ((c == '-' || c == '+') && i == 0)
            || c == '.'
            || ((c == ',' || c == '_') && seen_digit)
        {
            // part of the number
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
    if !seen_digit {
        return None;
    }
    let num_text: String = bytes[..end]
        .iter()
        .filter(|c| **c != ',' && **c != '_')
        .collect();
    let n = Num::E(Ratio::parse_decimal(&num_text)?);
    let unit_text: String = bytes[end..].iter().collect();
    let unit_text = unit_text.trim();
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

/// A CSV cell: numbers (and amounts like `1,500円`) become numbers,
/// everything else stays text. Codes with leading zeros stay text.
fn parse_cell(s: &str) -> Value {
    let t = s.trim();
    let digits_after_zero =
        t.starts_with('0') && t.chars().nth(1).is_some_and(|c| c.is_ascii_digit());
    if t.is_empty() {
        return Value::str("");
    }
    if !digits_after_zero {
        if let Some(v) = parse_number_text(t) {
            return v;
        }
    }
    Value::str(s)
}

/// A unit written as text, e.g. `"km/h"`, using the real parser.
pub fn unit_from_text(s: &str) -> Option<Unit> {
    if s.trim() == "%" {
        return Some(units::percent());
    }
    let src = format!("1 {}", s.trim());
    let file = crate::diag::add_source("<unit>", &src);
    let prog = crate::parser::parse_program(&src, file).ok()?;
    match &prog.stmts.first()?.kind {
        crate::ast::StmtKind::Expr(e) => match &e.kind {
            crate::ast::ExprKind::Qty(n, u) if n.num_eq(&Num::one()) => Some((**u).clone()),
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
        let (want_ja, want_en) = if min == max {
            (format!("{}", min), format!("{}", min))
        } else if max == usize::MAX {
            (format!("{} 個以上", min), format!("at least {}", min))
        } else {
            (format!("{}〜{}", min, max), format!("{} to {}", min, max))
        };
        Err(terr(
            format!(
                "{} には引数が {} 個必要です（{} 個渡されました）",
                n,
                want_ja,
                args.len()
            ),
            format!("{} takes {} argument(s) ({} given)", n, want_en, args.len()),
        ))
    }

    fn wrong(&self, name: &str, i: usize, want_ja: &str, want_en: &str, got: &Value) -> KError {
        terr(
            format!(
                "{} の {} 番目の引数には{}が必要です（{} が渡されました）",
                self.bname(name),
                i + 1,
                want_ja,
                got.type_name()
            ),
            format!(
                "argument {} of {} must be {} (got {})",
                i + 1,
                self.bname(name),
                want_en,
                got.type_name()
            ),
        )
    }

    fn arg_str(&self, name: &str, args: &[Value], i: usize) -> Result<Rc<str>, KError> {
        match &args[i] {
            Value::Str(s) => Ok(s.clone()),
            other => Err(self.wrong(name, i, "文字列", "a string", other)),
        }
    }

    fn arg_num(&self, name: &str, args: &[Value], i: usize) -> Result<Num, KError> {
        match &args[i] {
            Value::Num(n) => Ok(n.clone()),
            other => Err(self.wrong(name, i, "数", "a number", other)),
        }
    }

    fn arg_int(&self, name: &str, args: &[Value], i: usize) -> Result<i64, KError> {
        match &args[i] {
            Value::Num(n) if n.is_integer() => n
                .to_i64()
                .ok_or_else(|| self.wrong(name, i, "整数", "a whole number", &args[i])),
            other => Err(self.wrong(name, i, "整数", "a whole number", other)),
        }
    }

    fn arg_list(&self, name: &str, args: &[Value], i: usize) -> Result<Vec<Value>, KError> {
        match &args[i] {
            Value::List(l) => Ok(l.borrow().clone()),
            Value::Range(a, b) => {
                if b - a >= MAX_ITEMS {
                    return Err(KError::new(
                        ErrorKind::Limit,
                        None,
                        "範囲が大きすぎてリストにできません",
                        "the range is too large to make a list",
                    ));
                }
                Ok(args[i].as_list().unwrap())
            }
            other => Err(self.wrong(name, i, "リスト", "a list", other)),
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
            other => Err(self.wrong(name, i, "リスト", "a list", other)),
        }
    }

    fn arg_fn(&self, name: &str, args: &[Value], i: usize) -> Result<Value, KError> {
        match &args[i] {
            f if f.is_callable() => Ok(f.clone()),
            other => Err(self.wrong(name, i, "関数", "a function", other)),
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
                        terr(
                            format!(
                                "並び順は \"昇順\" か \"降順\" で指定します（\"{}\" は使えません）",
                                s
                            ),
                            format!("order must be \"asc\" or \"desc\" (not \"{}\")", s),
                        )
                    })?
                }
                Value::Bool(b) => desc = *b,
                other => {
                    return Err(self.wrong(
                        name,
                        i,
                        "関数か並び順",
                        "a function or an order",
                        other,
                    ))
                }
            }
        }
        Ok((key, desc))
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
                format!(
                    "空のリストの{}は決められません",
                    if want == Ordering::Less {
                        "最小"
                    } else {
                        "最大"
                    }
                ),
                format!(
                    "cannot take the {} of an empty list",
                    if want == Ordering::Less {
                        "minimum"
                    } else {
                        "maximum"
                    }
                ),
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
                let line: Vec<String> = a.iter().map(|v| v.display()).collect();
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
                        None => return Err(self.wrong(n, 0, "時間", "a duration", &a[0]).into()),
                    },
                    other => return Err(self.wrong(n, 0, "時間", "a duration", other).into()),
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
                        return Err(self
                            .wrong(n, 0, "文字列・リスト・辞書", "a string, list or map", other)
                            .into())
                    }
                }))
            }
            "type" => {
                arity!(1, 1);
                Ok(Value::str(a[0].type_id()))
            }
            "str" => {
                arity!(1, 1);
                Ok(Value::str(&a[0].display()))
            }
            "num" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Num(_) | Value::Qty(..) => Ok(a[0].clone()),
                    Value::Str(s) => parse_number_text(s).ok_or_else(|| {
                        terr(
                            format!("「{}」は数として読めません", s),
                            format!("'{}' is not a number", s),
                        )
                        .into()
                    }),
                    Value::Bool(b) => Ok(Value::int(*b as i64)),
                    other => Err(self.wrong(n, 0, "文字列", "a string", other).into()),
                }
            }
            "unit" => {
                arity!(1, 1);
                Ok(Value::str(&match &a[0] {
                    Value::Qty(_, u) => u.display(),
                    Value::Num(_) => String::new(),
                    other => return Err(self.wrong(n, 0, "数", "a number", other).into()),
                }))
            }
            "value" => {
                arity!(1, 2);
                let v = if a.len() == 2 {
                    let us = self.arg_str(n, a, 1)?;
                    let u = unit_from_text(&us).ok_or_else(|| {
                        terr(
                            format!("「{}」は単位として読めません", us),
                            format!("'{}' is not a unit", us),
                        )
                    })?;
                    ops::convert(&a[0], &u)?
                } else {
                    a[0].clone()
                };
                match v {
                    Value::Num(x) | Value::Qty(x, _) => Ok(Value::Num(x)),
                    other => Err(self.wrong(n, 0, "数", "a number", &other).into()),
                }
            }

            // ----- numbers -----
            "abs" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Num(x) => Ok(Value::Num(x.abs())),
                    Value::Qty(x, u) => Ok(Value::Qty(x.abs(), u.clone())),
                    other => Err(self.wrong(n, 0, "数", "a number", other).into()),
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
                    other => Err(self.wrong(n, 0, "数", "a number", other).into()),
                }
            }
            "sqrt" => {
                arity!(1, 1);
                match &a[0] {
                    Value::Num(x) => Ok(Value::Num(x.sqrt().map_err(ops::num_err)?)),
                    Value::Qty(x, u) => {
                        if u.terms.iter().any(|(_, p)| p % 2 != 0) {
                            return Err(KError::new(
                                ErrorKind::Unit,
                                None,
                                format!("{} の平方根は単位で表せません", a[0].display()),
                                format!("the square root of {} has no unit", a[0].display()),
                            )
                            .into());
                        }
                        let half = Unit {
                            terms: u.terms.iter().map(|(d, p)| (d.clone(), p / 2)).collect(),
                        };
                        Ok(Value::qty(x.sqrt().map_err(ops::num_err)?, half))
                    }
                    other => Err(self.wrong(n, 0, "数", "a number", other).into()),
                }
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
                    other => Err(self.wrong(n, 0, "数", "a number", other).into()),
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
                    return Err(terr(
                        format!("random_int の範囲が逆です（{} > {}）", lo, hi),
                        format!("random_int range is reversed ({} > {})", lo, hi),
                    )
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
                        "空のリストからは選べません",
                        "cannot choose from an empty list",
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
                        "空のリストからは取り出せません",
                        "cannot pop from an empty list",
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
                        format!("位置 {} には挿入できません（1〜{}）", k, len + 1),
                        format!("cannot insert at position {} (1 to {})", k, len + 1),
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
                        let key = self.arg_str(n, a, 1)?;
                        Ok(m.borrow_mut().remove(&key).unwrap_or(Value::Nil))
                    }
                    other => Err(self
                        .wrong(n, 0, "リストか辞書", "a list or map", other)
                        .into()),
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
                            "空のリストは畳み込めません（初期値を渡します）",
                            "cannot reduce an empty list without a start value",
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
                Ok(self.sum_values(&keys)?)
            }
            "avg" => {
                let (_, keys) = self.collect_values(n, a, span)?;
                if keys.is_empty() {
                    return Err(KError::new(
                        ErrorKind::Math,
                        None,
                        "空のリストの平均は計算できません",
                        "cannot average an empty list",
                    )
                    .into());
                }
                let total = self.sum_values(&keys)?;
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
                    return Err(terr(
                        format!("{} の刻みに 0 は使えません", self.bname("range")),
                        format!("the step of {} cannot be 0", self.bname("range")),
                    )
                    .into());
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
                            "範囲が大きすぎます",
                            "the range is too large",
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
                    other => Err(self.wrong(n, 0, "辞書", "a map", other).into()),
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
                            other => {
                                return Err(self.wrong(n, 1, "文字列", "a string", other).into())
                            }
                        };
                        Ok(m.borrow().get(&key).cloned().unwrap_or(default))
                    }
                    Value::List(_) | Value::Range(..) | Value::Str(_) => {
                        Ok(crate::interp::index_value(&a[0], &a[1]).unwrap_or(default))
                    }
                    other => Err(self
                        .wrong(n, 0, "辞書かリスト", "a map or list", other)
                        .into()),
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
                Ok(Value::str(
                    &items
                        .iter()
                        .map(|v| v.display())
                        .collect::<Vec<_>>()
                        .join(&sep),
                ))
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

            // ----- time -----
            "now" => {
                arity!(0, 0);
                let t = time::now_local();
                let ja = self.lang == "ja";
                let wd_ja = ["日", "月", "火", "水", "木", "金", "土"];
                let wd_en = [
                    "Sunday",
                    "Monday",
                    "Tuesday",
                    "Wednesday",
                    "Thursday",
                    "Friday",
                    "Saturday",
                ];
                let mut m = MapData::new();
                let keys: [&str; 8] = if ja {
                    ["年", "月", "日", "時", "分", "秒", "曜日", "文字列"]
                } else {
                    [
                        "year", "month", "day", "hour", "minute", "second", "weekday", "text",
                    ]
                };
                let vals = [
                    Value::int(t.year),
                    Value::int(t.month as i64),
                    Value::int(t.day as i64),
                    Value::int(t.hour as i64),
                    Value::int(t.minute as i64),
                    Value::int(t.second as i64),
                    Value::str(if ja {
                        wd_ja[t.weekday as usize]
                    } else {
                        wd_en[t.weekday as usize]
                    }),
                    Value::str(&t.text()),
                ];
                for (k, v) in keys.iter().zip(vals) {
                    m.set(Rc::from(*k), v);
                }
                Ok(Value::map(m))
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
                    _ => {
                        let rows = csv::parse_rows(&text);
                        let mut it = rows.into_iter();
                        let header: Vec<Rc<str>> = match it.next() {
                            Some(h) => h.into_iter().map(|s| Rc::from(s.trim())).collect(),
                            None => return Ok(Value::list(vec![])),
                        };
                        let mut out = Vec::new();
                        for row in it {
                            let mut m = MapData::new();
                            for (i, h) in header.iter().enumerate() {
                                let cell = row.get(i).map(String::as_str).unwrap_or("");
                                m.set(h.clone(), parse_cell(cell));
                            }
                            out.push(Value::map(m));
                        }
                        Value::list(out)
                    }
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
            "write_csv" => {
                arity!(2, 2);
                let path = self.arg_str(n, a, 0)?;
                let full = self.check_write(&path)?;
                let rows = self.arg_list(n, a, 1)?;
                let cell = |v: &Value| match v {
                    Value::Nil => String::new(),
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
                format!("組み込み関数 {} はまだ使えません", name),
                format!("built-in function {} is not available", name),
            )
            .into()),
        }
    }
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
