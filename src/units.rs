//! Units of measure: `5 km`, `3万円`, `1500 W * 3 h -> kWh`, `25°C -> °F`.
//!
//! A quantity is a number plus a [`Unit`]. Units carry a *dimension*
//! (length, money in JPY, energy, …) and an exact scale factor to the
//! dimension's base unit, so conversions never lose precision.
//! Adding quantities of different dimensions is an error — the kind of
//! mistake that costs real money (and, famously, spacecraft).

use crate::num::{Num, Ratio};
use std::collections::HashMap;
use std::rc::Rc;

/// A product of base dimensions with integer powers, e.g. L·T⁻¹ for speed.
#[derive(Clone, Debug, PartialEq, Eq, Default, Hash)]
pub struct Dim(Vec<(Rc<str>, i32)>);

impl Dim {
    pub fn none() -> Dim {
        Dim(Vec::new())
    }

    pub fn base(key: &str) -> Dim {
        Dim(vec![(Rc::from(key), 1)])
    }

    fn of(parts: &[(&str, i32)]) -> Dim {
        let mut d = Dim::none();
        for (k, p) in parts {
            d = d.mul(&Dim::base(k).pow(*p));
        }
        d
    }

    pub fn is_none(&self) -> bool {
        self.0.is_empty()
    }

    pub fn mul(&self, o: &Dim) -> Dim {
        let mut v = self.0.clone();
        for (k, p) in &o.0 {
            match v.iter_mut().find(|(k2, _)| k2 == k) {
                Some(e) => e.1 += p,
                None => v.push((k.clone(), *p)),
            }
        }
        v.retain(|(_, p)| *p != 0);
        v.sort_by(|a, b| a.0.cmp(&b.0));
        Dim(v)
    }

    pub fn pow(&self, p: i32) -> Dim {
        let mut v: Vec<_> = self.0.iter().map(|(k, q)| (k.clone(), q * p)).collect();
        v.retain(|(_, p)| *p != 0);
        Dim(v)
    }

    /// A description in the current message language, such as "length",
    /// "長さ" or "money (USD)".
    pub fn describe(&self) -> String {
        let named: &[(&[(&str, i32)], fn() -> String)] = &[
            (&[("L", 1)], || t!("length")),
            (&[("M", 1)], || t!("mass")),
            (&[("T", 1)], || t!("time")),
            (&[("I", 1)], || t!("data size")),
            (&[("Θ", 1)], || t!("temperature")),
            (&[("A", 1)], || t!("electric current")),
            (&[("∠", 1)], || t!("angle")),
            (&[("L", 2)], || t!("area")),
            (&[("L", 3)], || t!("volume")),
            (&[("L", 1), ("T", -1)], || t!("speed")),
            (&[("L", 1), ("T", -2)], || t!("acceleration")),
            (&[("M", 1), ("L", 2), ("T", -2)], || t!("energy")),
            (&[("M", 1), ("L", 2), ("T", -3)], || t!("power")),
            (&[("I", 1), ("T", -1)], || t!("data rate")),
            (&[("T", -1)], || t!("frequency")),
            (&[("M", 1), ("L", -1), ("T", -2)], || t!("pressure")),
            (&[("A", 1), ("T", 1)], || t!("electric charge")),
            (&[("M", 1), ("L", 2), ("T", -3), ("A", -1)], || {
                t!("voltage")
            }),
        ];
        if self.is_none() {
            return t!("plain number");
        }
        for (parts, name) in named {
            if *self == Dim::of(parts) {
                return name();
            }
        }
        if self.0.len() == 1 && self.0[0].1 == 1 {
            let k = &self.0[0].0;
            if let Some(code) = k.strip_prefix('¤') {
                return t!("money ({})", code);
            }
            if let Some(name) = k.strip_prefix('#') {
                return name.to_string();
            }
        }
        // Fall back to base-unit notation.
        let base_name = |k: &str| -> String {
            match k {
                "L" => "m".into(),
                "M" => "kg".into(),
                "T" => "s".into(),
                "I" => "bit".into(),
                "Θ" => "K".into(),
                "A" => "A".into(),
                other => other.trim_start_matches(['¤', '#']).to_string(),
            }
        };
        let mut num = Vec::new();
        let mut den = Vec::new();
        for (k, p) in &self.0 {
            let s = format!(
                "{}{}",
                base_name(k),
                if p.abs() > 1 {
                    superscript(p.abs())
                } else {
                    String::new()
                }
            );
            if *p > 0 {
                num.push(s)
            } else {
                den.push(s)
            }
        }
        let n = if num.is_empty() {
            "1".to_string()
        } else {
            num.join("·")
        };
        if den.is_empty() {
            n
        } else {
            format!("{}/{}", n, den.join("·"))
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Normal,
    Percent,
    Temperature,
    Currency,
    Custom,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Style {
    /// `5 km`
    Spaced,
    /// `5円`, `25°C`, `10%`
    Tight,
    /// `$5`
    Prefix,
}

#[derive(Debug)]
pub struct UnitDef {
    /// The name exactly as the program wrote it (used for display).
    pub name: Rc<str>,
    pub dim: Dim,
    /// value_in_base = (value + offset) * scale
    pub scale: Ratio,
    pub offset: Ratio,
    pub kind: Kind,
    pub style: Style,
}

/// A (possibly compound) unit such as `km/h` or `円/kWh`.
#[derive(Clone, Debug)]
pub struct Unit {
    pub terms: Vec<(Rc<UnitDef>, i32)>,
}

pub fn superscript(p: i32) -> String {
    const SUP: [char; 10] = ['⁰', '¹', '²', '³', '⁴', '⁵', '⁶', '⁷', '⁸', '⁹'];
    let mut s = String::new();
    if p < 0 {
        s.push('⁻');
    }
    for c in p.abs().to_string().chars() {
        s.push(SUP[c.to_digit(10).unwrap() as usize]);
    }
    s
}

fn is_tight_char(c: char) -> bool {
    matches!(c, '%' | '°' | '℃' | '℉' | '‰')
        || ('\u{3040}'..='\u{30FF}').contains(&c)
        || ('\u{3400}'..='\u{9FFF}').contains(&c)
        || ('\u{AC00}'..='\u{D7AF}').contains(&c)
        || ('\u{F900}'..='\u{FAFF}').contains(&c)
}

/// The money that has no cents, or none that anybody uses.
const NO_CENTS: [&str; 4] = ["¤JPY", "¤KRW", "¤VND", "¤CLP"];

fn is_prefix_symbol(name: &str) -> bool {
    crate::lexer::MONEY_SIGNS.contains(&name)
}

fn auto_style(name: &str) -> Style {
    if is_prefix_symbol(name) {
        Style::Prefix
    } else if name.chars().next().is_some_and(is_tight_char) {
        Style::Tight
    } else {
        Style::Spaced
    }
}

impl Unit {
    pub fn single(def: Rc<UnitDef>) -> Unit {
        Unit {
            terms: vec![(def, 1)],
        }
    }

    pub fn dim(&self) -> Dim {
        let mut d = Dim::none();
        for (def, p) in &self.terms {
            d = d.mul(&def.dim.pow(*p));
        }
        d
    }

    pub fn scale(&self) -> Ratio {
        let mut s = Ratio::one();
        for (def, p) in &self.terms {
            s = s.mul(&def.scale.pow(*p as i64).expect("unit scale power"));
        }
        s
    }

    pub fn is_percent(&self) -> bool {
        self.terms.len() == 1 && self.terms[0].1 == 1 && self.terms[0].0.kind == Kind::Percent
    }

    pub fn is_temperature(&self) -> bool {
        self.terms.len() == 1 && self.terms[0].1 == 1 && self.terms[0].0.kind == Kind::Temperature
    }

    pub fn same_dim(&self, o: &Unit) -> bool {
        self.dim() == o.dim()
    }

    pub fn pow(&self, p: i32) -> Unit {
        Unit {
            terms: self
                .terms
                .iter()
                .map(|(d, q)| (d.clone(), q * p))
                .filter(|(_, q)| *q != 0)
                .collect(),
        }
    }

    /// The money in an amount of money, or in a price such as `$0.17/kWh`:
    /// the only unit that is not divided by.
    fn money(&self) -> Option<&UnitDef> {
        let mut above = self.terms.iter().filter(|(_, p)| *p > 0);
        match (above.next(), above.next()) {
            (Some((d, 1)), None) if d.kind == Kind::Currency => Some(d),
            _ => None,
        }
    }

    pub fn is_tight(&self) -> bool {
        let first = self
            .terms
            .iter()
            .find(|(_, p)| *p > 0)
            .or_else(|| self.terms.first());
        match first {
            Some((d, p)) => *p > 0 && d.name.chars().next().is_some_and(is_tight_char),
            None => false,
        }
    }

    pub fn display(&self) -> String {
        let term = |d: &UnitDef, p: i32| -> String {
            if p > 1 {
                format!("{}{}", d.name, superscript(p))
            } else {
                d.name.to_string()
            }
        };
        let mut num = Vec::new();
        let mut den = Vec::new();
        for (d, p) in &self.terms {
            if *p > 0 {
                num.push(term(d, *p));
            } else if *p < 0 {
                den.push(term(d, -*p));
            }
        }
        let n = if num.is_empty() {
            "1".to_string()
        } else {
            num.join("·")
        };
        match den.len() {
            0 => n,
            1 => format!("{}/{}", n, den[0]),
            _ => format!("{}/({})", n, den.join("·")),
        }
    }

    /// Format a value in this unit: `5 km`, `300円`, `$12.5`, `-$3`.
    pub fn format_value(&self, v: &Num) -> String {
        self.format_with(v, &|n| n.to_string())
    }

    /// The same with a number that other programs can read.
    pub fn format_for_files(&self, v: &Num) -> String {
        self.format_with(v, &|n| n.for_files())
    }

    fn format_with(&self, v: &Num, number: &dyn Fn(&Num) -> String) -> String {
        if let Some((base, value)) = self.unscaled(v) {
            return base.format_with(&value, number);
        }
        let mut s = number(v);
        // Money is written with cents: $86.40, not $86.4 (yen and won have
        // no cents, and 3.5万円 is not an amount with cents either).
        if let Some(money) = self.money() {
            let first = money.name.chars().next();
            let scaled = first.is_some_and(|c| CJK_SCALES.iter().any(|(s, _)| *s == c));
            let no_cents = scaled || NO_CENTS.iter().any(|m| money.dim == Dim::base(m));
            if !no_cents && s.find('.').is_some_and(|d| s.len() - d == 2) {
                s.push('0');
            }
        }
        self.attach(&s)
    }

    /// `0.75万円` reads badly: amounts that are not a tidy number of 万/億
    /// are shown in the plain unit instead (`7500円`).
    fn unscaled(&self, v: &Num) -> Option<(Unit, Num)> {
        if self.terms.len() != 1 || self.terms[0].1 != 1 {
            return None;
        }
        let name = &*self.terms[0].0.name;
        let is_scale = |c: char| CJK_SCALES.iter().any(|(s, _)| *s == c);
        if !name.chars().next().is_some_and(is_scale) {
            return None;
        }
        let tidy = v.to_f64().abs() >= 1.0 && v.mul(&Num::int(10)).is_integer();
        if tidy {
            return None;
        }
        let rest = name.trim_start_matches(is_scale);
        if rest.is_empty() {
            return None;
        }
        let base = unit_named(rest);
        let value = convert(v, self, &base)?;
        Some((base, value))
    }

    /// Attach this unit to an already formatted number.
    pub fn attach(&self, s: &str) -> String {
        if let Some(money) = self.money().filter(|d| d.style == Style::Prefix) {
            // -$5 and $0.17/kWh: the sign first, the rest of the unit last.
            let unit = self.display();
            let (minus, s) = match s.strip_prefix('-') {
                Some(rest) => ("-", rest),
                None => ("", s),
            };
            return format!("{}{}{}{}", minus, money.name, s, &unit[money.name.len()..]);
        }
        if self.is_tight() {
            format!("{}{}", s, self.display())
        } else {
            format!("{} {}", s, self.display())
        }
    }
}

/// Convert a value expressed in `from` into `to` (dimensions must match).
pub fn convert(v: &Num, from: &Unit, to: &Unit) -> Option<Num> {
    if from.dim() != to.dim() {
        return None;
    }
    if from.is_temperature() && to.is_temperature() {
        let f = &from.terms[0].0;
        let t = &to.terms[0].0;
        let base = v.add(&Num::E(f.offset.clone())).mul_ratio(&f.scale);
        return Some(
            base.mul_ratio(&t.scale.recip()?)
                .sub(&Num::E(t.offset.clone())),
        );
    }
    let factor = from.scale().div(&to.scale())?;
    Some(v.mul_ratio(&factor))
}

/// Multiply (`sign = 1`) or divide (`sign = -1`) units.
/// Returns the resulting unit (`None` = plain number) and a factor the
/// numeric value must be multiplied by.
pub fn combine(a: &Unit, b: &Unit, sign: i32) -> (Option<Unit>, Ratio) {
    let mut terms: Vec<(Rc<UnitDef>, i32)> = a.terms.clone();
    let mut factor = Ratio::one();
    for (def, p) in &b.terms {
        let p = p * sign;
        if let Some(t) = terms.iter_mut().find(|t| t.0.name == def.name) {
            t.1 += p;
            continue;
        }
        if def.kind != Kind::Temperature {
            if let Some(t) = terms
                .iter_mut()
                .find(|t| t.0.dim == def.dim && t.0.kind != Kind::Temperature && t.1 != 0)
            {
                // def^p  ==  t^p * (def.scale / t.scale)^p
                let ratio = def.scale.div(&t.0.scale).unwrap();
                factor = factor.mul(&ratio.pow(p as i64).unwrap());
                t.1 += p;
                continue;
            }
        }
        terms.push((def.clone(), p));
    }
    terms.retain(|t| t.1 != 0);
    let unit = Unit { terms };
    if unit.is_percent() {
        return (Some(unit), factor); // 3割 stays a ratio, not 0.3
    }
    let dim = unit.dim();
    if dim.is_none() {
        return (None, factor.mul(&unit.scale()));
    }
    if unit.terms.len() > 1 {
        if let Some(t) = unit.terms.iter().find(|t| t.1 == 1 && t.0.dim == dim) {
            let f = unit.scale().div(&t.0.scale).unwrap();
            let single = Unit::single(t.0.clone());
            return (Some(single), factor.mul(&f));
        }
    }
    (Some(unit), factor)
}

/// What a name written after a number means.
pub enum Resolved {
    /// A unit raised to a power, with an extra numeric factor (e.g. 万円 = 10000 × 円).
    Unit(Ratio, Rc<UnitDef>, i32),
    /// A pure number word: 万, dozen, 個 (counters are factor 1).
    Factor(Ratio),
}

enum Entry {
    Unit(Rc<UnitDef>),
    Factor(Ratio),
}

thread_local! {
    static TABLE: HashMap<String, Entry> = build_table();
}

/// Is this a known (non-custom) unit or number word?
pub fn is_known(name: &str) -> bool {
    TABLE.with(|t| t.contains_key(name))
}

/// Whether a word after a number only says what is counted: 3階, 5人.
pub fn only_counts(name: &str) -> bool {
    matches!(lookup(name), Some(Resolved::Factor(f)) if f == Ratio::one())
}

/// All known unit names (for `:units` in the REPL and documentation).
pub fn known_names() -> Vec<String> {
    TABLE.with(|t| {
        let mut v: Vec<String> = t.keys().cloned().collect();
        v.sort();
        v
    })
}

/// The known unit that a name differs from only by its capital letters:
/// `KM` → `km`.
pub fn in_other_case(name: &str) -> Option<String> {
    let lower = name.to_lowercase();
    known_names()
        .into_iter()
        .find(|k| k != name && k.to_lowercase() == lower)
}

/// The known unit that a name may be a slip for: `KM` → `km`, `metrs` →
/// `metre`, `時` → `時間`. People rarely get the first letter wrong, and
/// `files` are not `miles`.
pub fn near(name: &str) -> Option<String> {
    if !name.is_ascii() {
        let more = name.chars().count() + 1;
        let known = known_names();
        let longer = known
            .iter()
            .find(|k| k.starts_with(name) && k.chars().count() == more);
        if longer.is_some() {
            return longer.cloned();
        }
    }
    let most = match name.chars().count() {
        0..=3 => 0,
        4..=6 => 1,
        _ => 2,
    };
    in_other_case(name).or_else(|| {
        let known = known_names();
        let first = name.chars().next();
        let alike = known.iter().filter(|k| k.chars().next() == first);
        crate::diag::suggest(name, alike.map(String::as_str))
            .filter(|k| crate::diag::edit_distance(name, k) <= most)
    })
}

fn lookup(name: &str) -> Option<Resolved> {
    TABLE.with(|t| {
        t.get(name).map(|e| match e {
            Entry::Unit(d) => Resolved::Unit(Ratio::one(), d.clone(), 1),
            Entry::Factor(f) => Resolved::Factor(f.clone()),
        })
    })
}

fn sup_value(c: char) -> Option<i32> {
    match c {
        '¹' => Some(1),
        '²' => Some(2),
        '³' => Some(3),
        '⁴' => Some(4),
        _ => None,
    }
}

const CJK_SCALES: &[(char, i64)] = &[
    ('十', 10),
    ('百', 100),
    ('千', 1000),
    ('万', 10_000),
    ('萬', 10_000),
    ('億', 100_000_000),
    ('亿', 100_000_000),
    ('兆', 1_000_000_000_000),
    ('京', 10_000_000_000_000_000),
    ('백', 100),
    ('천', 1000),
    ('만', 10_000),
    ('억', 100_000_000),
];

/// Resolve a unit name. Unknown names become *custom units*: `3 apples`
/// can be added to `2 apples`, but not to `2 oranges`.
pub fn resolve(name: &str) -> Resolved {
    if let Some(r) = lookup(name) {
        return r;
    }
    // Power suffix: m², km³
    if let Some(last) = name.chars().last() {
        if let Some(p) = sup_value(last) {
            let stem = &name[..name.len() - last.len_utf8()];
            if !stem.is_empty() {
                if let Resolved::Unit(f, d, q) = resolve(stem) {
                    return Resolved::Unit(f.pow(p as i64).unwrap(), d, q * p);
                }
            }
        }
    }
    // m2, cm3, s2: powers as people type them
    if let Some(p) = name.chars().last().and_then(|c| c.to_digit(10)) {
        if let Some(Resolved::Unit(f, d, 1)) = lookup(&name[..name.len() - 1]) {
            if (p == 2 || p == 3) && (d.dim == Dim::base("L") || &*d.name == "s") {
                return Resolved::Unit(f, d, p as i32);
            }
        }
    }
    // Number-word prefixes: 万円, 千万円, 3億, 만원
    let mut chars = name.chars();
    if let Some(first) = chars.next() {
        if let Some((_, s)) = CJK_SCALES.iter().find(|(c, _)| *c == first) {
            let rest = chars.as_str();
            if !rest.is_empty() {
                let scale = Ratio::from_i64(*s);
                return match resolve(rest) {
                    Resolved::Unit(f, d, p) => Resolved::Unit(f.mul(&scale), d, p),
                    Resolved::Factor(f) => Resolved::Factor(f.mul(&scale)),
                };
            }
        }
    }
    Resolved::Unit(Ratio::one(), custom(name), 1)
}

/// Whether a word after a number is a unit that only the program knows.
pub fn is_custom(name: &str) -> bool {
    matches!(resolve(name), Resolved::Unit(_, d, _) if d.kind == Kind::Custom)
}

/// What follows the first number of an amount that is written in parts, as
/// in `1時間30分` or `3万5000円`: every word, with the number before it (none
/// for the first word). Nothing if it is no such row of known words. Only
/// the last one may be the program's own: `3万5000票`.
pub fn parts_of(text: &str) -> Option<Vec<(String, String)>> {
    let mut parts = Vec::new();
    let mut number = String::new();
    let mut rest = text.trim();
    loop {
        let word: &str = &rest[..rest
            .find(|c: char| c.is_ascii_digit() || c.is_whitespace())
            .unwrap_or(rest.len())];
        if word.is_empty() && (parts.is_empty() || !rest.is_empty()) {
            return None;
        }
        // 2024年1月5日 is a day, and no 2024 years.
        if !parts.is_empty() && word == "月" {
            return None;
        }
        if !word.is_empty() && is_custom(word) {
            let after: Option<&(String, String)> = parts.last();
            let counted = after.is_some_and(|(_, w)| matches!(resolve(w), Resolved::Factor(_)));
            if word.len() < rest.len() || !counted {
                return None;
            }
        }
        parts.push((std::mem::take(&mut number), word.to_string()));
        rest = rest[word.len()..].trim_start();
        if rest.is_empty() {
            break;
        }
        let end = rest
            .find(|c: char| !c.is_ascii_digit() && c != '.')
            .unwrap_or(rest.len());
        if end == 0 {
            // 3万 円: a word after a word.
            return None;
        }
        number = rest[..end].to_string();
        rest = rest[end..].trim_start();
    }
    let power = |n: &str| n == "2" || n == "3";
    match parts.as_slice() {
        [_] => None,
        // m2 is one word, and so is A4.
        [(_, a), (n, b)] if b.is_empty() && power(n) && !is_custom(&format!("{}{}", a, n)) => None,
        [(_, a), (_, b)] if b.is_empty() && a.len() == 1 && *a == a.to_ascii_uppercase() => None,
        _ => Some(parts),
    }
}

/// Whether a word after a number has numbers inside, but is no amount:
/// `時30分` in `12時30分`. As a unit it would make 1時30分 of 12時30分 -
/// 11時30分. The value is a unit that may be meant: `時間` for `時`.
/// Words such as `x86` are units like any others.
pub fn is_no_amount(text: &str) -> Option<Option<String>> {
    let inside = |c: char| c.is_ascii_digit() || c == '.' || c.is_whitespace();
    let mut words = text.split(inside).filter(|w| !w.is_empty());
    let first = words.next().filter(|w| w.len() < text.trim().len())?;
    if !is_custom(text) || (first.is_ascii() && is_custom(first)) {
        return None;
    }
    let unknown = std::iter::once(first).chain(words).find(|w| is_custom(w));
    Some(unknown.and_then(near))
}

/// `m` next to other units of time is a minute: 1h30m, 5m20s.
fn as_minute<'a>(word: &'a str, other: &str) -> &'a str {
    match resolve(other) {
        Resolved::Unit(_, d, 1) if word == "m" && d.dim == Dim::base("T") => "min",
        _ => word,
    }
}

/// Whether a number with `next` after it (or with no word) goes on with the
/// amount that ended with `word`: the parts get smaller.
fn goes_on(word: &str, next: &str) -> bool {
    let (word, next) = (as_minute(word, next), as_minute(next, word));
    let one = Ratio::one();
    let smaller = |a: &Ratio, b: &Ratio| a.cmp(b) == std::cmp::Ordering::Less;
    match (resolve(word), resolve(next)) {
        (Resolved::Factor(f), _) if next.is_empty() => f != one,
        (Resolved::Factor(f), Resolved::Factor(g)) => smaller(&g, &f),
        (Resolved::Factor(f), Resolved::Unit(g, d, _)) => {
            smaller(&g, &f) && !matches!(d.kind, Kind::Percent | Kind::Temperature)
        }
        (Resolved::Unit(f, a, 1), Resolved::Unit(g, b, 1)) => {
            let plain = f == one && g == one && matches!(a.kind, Kind::Normal | Kind::Currency);
            plain && next != "月" && a.dim == b.dim && smaller(&b.scale, &a.scale)
        }
        _ => false,
    }
}

/// The amount that numbers with a word after each add up to: `1時間30分` is
/// `1時間 + 30分`, and `3万5000円` is `3万円 + 5000円`. How many of the parts
/// belong to it is the last value; the others do not fit.
pub fn amount(parts: &[(Num, String)]) -> (Num, Option<(Rc<UnitDef>, i32)>, usize) {
    let count = 1 + parts
        .windows(2)
        .take_while(|two| goes_on(&two[0].1, &two[1].1))
        .count();
    let mut total = Num::zero();
    let mut unit: Option<(Rc<UnitDef>, i32)> = None;
    for (i, (number, word)) in parts[..count].iter().enumerate() {
        let other = if i == 0 {
            parts.get(1)
        } else {
            parts.get(i - 1)
        };
        let word = other.map_or(word.as_str(), |(_, w)| as_minute(word, w));
        match resolve(word) {
            _ if word.is_empty() => total = total.add(number),
            Resolved::Factor(f) => total = total.add(&number.mul_ratio(&f)),
            Resolved::Unit(f, def, p) => {
                let (first, _) = unit.get_or_insert((def.clone(), p));
                let scale = def.scale.div(&first.scale).unwrap();
                total = total.add(&number.mul_ratio(&f.mul(&scale)));
            }
        }
    }
    // 3万5000円 is an amount in 万円, as 3万円 is.
    let first = &parts[0].1;
    let is_scale = |c: char| CJK_SCALES.iter().any(|(s, _)| *s == c);
    if let (Some((def, 1)), Resolved::Factor(f)) = (&unit, resolve(first)) {
        if first.chars().all(is_scale) {
            let name = format!("{}{}", first, def.name);
            let total = total.mul_ratio(&f.recip().unwrap());
            return (total, Some((scaled(&name, &f, def), 1)), count);
        }
    }
    (total, unit, count)
}

pub fn custom(name: &str) -> Rc<UnitDef> {
    Rc::new(UnitDef {
        name: Rc::from(name),
        dim: Dim::base(&format!("#{}", name)),
        scale: Ratio::one(),
        offset: Ratio::zero(),
        kind: Kind::Custom,
        style: auto_style(name),
    })
}

/// A unit name with a number-word prefix, kept as its own display unit:
/// `万円` = 10000 × 円, so `25万円 * 12` shows as `300万円`.
pub fn scaled(name: &str, factor: &Ratio, def: &Rc<UnitDef>) -> Rc<UnitDef> {
    Rc::new(UnitDef {
        name: Rc::from(name),
        dim: def.dim.clone(),
        scale: def.scale.mul(factor),
        offset: def.offset.clone(),
        kind: def.kind,
        style: if def.style == Style::Prefix {
            Style::Tight
        } else {
            auto_style(name)
        },
    })
}

/// The unit used for `%` (also the conversion target `-> %`).
pub fn percent() -> Unit {
    match lookup("%") {
        Some(Resolved::Unit(_, d, _)) => Unit::single(d),
        _ => unreachable!("percent unit missing"),
    }
}

/// A unit by name (custom if unknown, factors ignored) — used by builtins.
pub fn unit_named(name: &str) -> Unit {
    match resolve(name) {
        Resolved::Unit(_, d, p) => Unit {
            terms: vec![(d, p)],
        },
        Resolved::Factor(_) => Unit { terms: vec![] },
    }
}

struct Builder {
    map: HashMap<String, Entry>,
}

impl Builder {
    fn unit(&mut self, names: &[&str], dim: &Dim, scale: Ratio, kind: Kind) {
        self.unit_off(names, dim, scale, Ratio::zero(), kind);
    }

    fn unit_off(&mut self, names: &[&str], dim: &Dim, scale: Ratio, offset: Ratio, kind: Kind) {
        for n in names {
            let def = UnitDef {
                name: Rc::from(*n),
                dim: dim.clone(),
                scale: scale.clone(),
                offset: offset.clone(),
                kind,
                style: auto_style(n),
            };
            self.map.insert(n.to_string(), Entry::Unit(Rc::new(def)));
        }
    }

    fn factor(&mut self, names: &[&str], f: Ratio) {
        for n in names {
            self.map.insert(n.to_string(), Entry::Factor(f.clone()));
        }
    }
}

fn dec(s: &str) -> Ratio {
    Ratio::parse_decimal(s).expect("valid decimal")
}

fn build_table() -> HashMap<String, Entry> {
    let mut b = Builder {
        map: HashMap::new(),
    };
    let n = Kind::Normal;
    let length = Dim::base("L");
    let area = Dim::of(&[("L", 2)]);
    let volume = Dim::of(&[("L", 3)]);
    let mass = Dim::base("M");
    let time = Dim::base("T");
    let data = Dim::base("I");
    let temp = Dim::base("Θ");
    let current = Dim::base("A");
    let energy = Dim::of(&[("M", 1), ("L", 2), ("T", -2)]);
    let power = Dim::of(&[("M", 1), ("L", 2), ("T", -3)]);
    let speed = Dim::of(&[("L", 1), ("T", -1)]);
    let freq = Dim::of(&[("T", -1)]);
    let pressure = Dim::of(&[("M", 1), ("L", -1), ("T", -2)]);
    let rate = Dim::of(&[("I", 1), ("T", -1)]);
    let charge = Dim::of(&[("A", 1), ("T", 1)]);
    let voltage = Dim::of(&[("M", 1), ("L", 2), ("T", -3), ("A", -1)]);

    // Length (base: metre)
    b.unit(
        &[
            "m",
            "meter",
            "meters",
            "metre",
            "metres",
            "metro",
            "metros",
            "mètre",
            "mètres",
            "メートル",
            "米",
            "미터",
        ],
        &length,
        Ratio::one(),
        n,
    );
    b.unit(
        &[
            "km",
            "kilometer",
            "kilometers",
            "kilometre",
            "kilometres",
            "kilómetro",
            "kilómetros",
            "kilomètre",
            "kilomètres",
            "quilômetro",
            "quilômetros",
            "quilómetro",
            "quilómetros",
            "キロメートル",
            "公里",
            "킬로미터",
        ],
        &length,
        dec("1000"),
        n,
    );
    b.unit(
        &[
            "cm",
            "centimeter",
            "centimeters",
            "centimetre",
            "centimetres",
            "centímetro",
            "centímetros",
            "centimètre",
            "centimètres",
            "センチ",
            "センチメートル",
            "厘米",
            "센티미터",
        ],
        &length,
        dec("0.01"),
        n,
    );
    b.unit(
        &[
            "mm",
            "millimeter",
            "millimeters",
            "millimetre",
            "millimetres",
            "milímetro",
            "milímetros",
            "millimètre",
            "millimètres",
            "ミリ",
            "ミリメートル",
            "毫米",
            "밀리미터",
        ],
        &length,
        dec("0.001"),
        n,
    );
    b.unit(
        &["μm", "µm", "um", "micrometer", "マイクロメートル"],
        &length,
        dec("1e-6"),
        n,
    );
    b.unit(
        &["nm", "nanometer", "ナノメートル"],
        &length,
        dec("1e-9"),
        n,
    );
    b.unit(
        &[
            "inch",
            "inches",
            "pulgada",
            "pulgadas",
            "pouce",
            "pouces",
            "polegada",
            "polegadas",
            "インチ",
            "英寸",
            "인치",
        ],
        &length,
        dec("0.0254"),
        n,
    );
    b.unit(
        &[
            "ft",
            "foot",
            "feet",
            "pied",
            "pieds",
            "pé",
            "pés",
            "フィート",
            "英尺",
            "피트",
        ],
        &length,
        dec("0.3048"),
        n,
    );
    b.unit(
        &[
            "yd",
            "yard",
            "yards",
            "yarda",
            "yardas",
            "jarda",
            "jardas",
            "ヤード",
            "码",
            "야드",
        ],
        &length,
        dec("0.9144"),
        n,
    );
    b.unit(
        &[
            "mi",
            "mile",
            "miles",
            "milla",
            "millas",
            "milha",
            "milhas",
            "マイル",
            "英里",
            "마일",
        ],
        &length,
        dec("1609.344"),
        n,
    );
    b.unit(&["nmi", "海里"], &length, dec("1852"), n);
    b.unit(&["尺"], &length, Ratio::frac(10, 33), n);
    b.unit(&["寸"], &length, Ratio::frac(1, 33), n);

    // Area (base: m²)
    b.unit(
        &["平米", "平方メートル", "平方米", "제곱미터"],
        &area,
        Ratio::one(),
        n,
    );
    b.unit(
        &[
            "ha",
            "hectare",
            "hectares",
            "hectárea",
            "hectáreas",
            "ヘクタール",
            "公顷",
            "헥타르",
        ],
        &area,
        dec("10000"),
        n,
    );
    b.unit(
        &["acre", "acres", "エーカー", "英亩", "에이커"],
        &area,
        dec("4046.8564224"),
        n,
    );
    b.unit(&["坪", "평"], &area, Ratio::frac(400, 121), n);
    b.unit(&["畳"], &area, dec("1.62"), n);

    // Volume (base: m³)
    b.unit(
        &[
            "L",
            "l",
            "liter",
            "liters",
            "litre",
            "litres",
            "litro",
            "litros",
            "リットル",
            "公升",
            "리터",
        ],
        &volume,
        dec("0.001"),
        n,
    );
    b.unit(
        &[
            "mL",
            "ml",
            "milliliter",
            "milliliters",
            "millilitre",
            "millilitres",
            "mililitro",
            "mililitros",
            "ミリリットル",
            "cc",
            "毫升",
            "밀리리터",
        ],
        &volume,
        dec("1e-6"),
        n,
    );
    b.unit(&["dL", "dl", "デシリットル"], &volume, dec("1e-4"), n);
    b.unit(&["kL", "kl"], &volume, Ratio::one(), n);
    b.unit(
        &[
            "gal",
            "gallon",
            "gallons",
            "galón",
            "galones",
            "galão",
            "galões",
            "ガロン",
            "加仑",
            "갤런",
        ],
        &volume,
        dec("0.003785411784"),
        n,
    );
    b.unit(&["cup", "cups"], &volume, dec("0.0002365882365"), n);
    b.unit(
        &["tbsp", "tablespoon", "tablespoons"],
        &volume,
        dec("0.00001478676478125"),
        n,
    );
    b.unit(
        &["tsp", "teaspoon", "teaspoons"],
        &volume,
        dec("0.00000492892159375"),
        n,
    );
    b.unit(&["floz", "fl_oz"], &volume, dec("0.0000295735295625"), n);
    b.unit(&["カップ", "컵"], &volume, dec("0.0002"), n);
    b.unit(&["大さじ"], &volume, dec("0.000015"), n);
    b.unit(&["小さじ"], &volume, dec("0.000005"), n);
    // 1 升 = 2401/1331 L, 1 合 = 1/10 升
    b.unit(&["升"], &volume, Ratio::frac(2401, 1_331_000), n);
    b.unit(&["合"], &volume, Ratio::frac(2401, 13_310_000), n);

    // Mass (base: kg)
    b.unit(
        &[
            "kg",
            "kilogram",
            "kilograms",
            "kilo",
            "kilos",
            "kilogramo",
            "kilogramos",
            "kilogramme",
            "kilogrammes",
            "quilo",
            "quilos",
            "quilograma",
            "quilogramas",
            "キログラム",
            "公斤",
            "킬로그램",
        ],
        &mass,
        Ratio::one(),
        n,
    );
    b.unit(
        &[
            "g",
            "gram",
            "grams",
            "gramo",
            "gramos",
            "gramme",
            "grammes",
            "grama",
            "gramas",
            "グラム",
            "克",
            "그램",
        ],
        &mass,
        dec("0.001"),
        n,
    );
    b.unit(
        &[
            "mg",
            "milligram",
            "milligrams",
            "miligramo",
            "miligramos",
            "milligramme",
            "milligrammes",
            "miligrama",
            "miligramas",
            "ミリグラム",
            "毫克",
            "밀리그램",
        ],
        &mass,
        dec("1e-6"),
        n,
    );
    b.unit(&["μg", "µg", "ug", "microgram"], &mass, dec("1e-9"), n);
    b.unit(
        &[
            "t",
            "tonne",
            "tonnes",
            "tonelada",
            "toneladas",
            "トン",
            "吨",
            "톤",
        ],
        &mass,
        dec("1000"),
        n,
    );
    b.unit(
        &["lb", "lbs", "pound", "pounds"],
        &mass,
        dec("0.45359237"),
        n,
    );
    b.unit(
        &[
            "oz",
            "ounce",
            "ounces",
            "onza",
            "onzas",
            "onça",
            "onças",
            "オンス",
            "盎司",
            "온스",
        ],
        &mass,
        dec("0.028349523125"),
        n,
    );

    // Time (base: second)
    b.unit(
        &[
            "s", "sec", "secs", "second", "seconds", "segundo", "segundos", "seconde", "secondes",
            "秒", "초",
        ],
        &time,
        Ratio::one(),
        n,
    );
    b.unit(
        &[
            "ms",
            "millisecond",
            "milliseconds",
            "milisegundo",
            "milisegundos",
            "milliseconde",
            "millisecondes",
            "milissegundo",
            "milissegundos",
            "ミリ秒",
            "毫秒",
            "밀리초",
        ],
        &time,
        dec("0.001"),
        n,
    );
    b.unit(
        &["μs", "µs", "us", "microsecond", "microseconds"],
        &time,
        dec("1e-6"),
        n,
    );
    b.unit(&["ns", "nanosecond", "nanoseconds"], &time, dec("1e-9"), n);
    b.unit(
        &[
            "min", "mins", "minute", "minutes", "minuto", "minutos", "分", "分钟", "분",
        ],
        &time,
        dec("60"),
        n,
    );
    b.unit(
        &[
            "h", "hr", "hrs", "hour", "hours", "hora", "horas", "heure", "heures", "時間", "小时",
            "시간",
        ],
        &time,
        dec("3600"),
        n,
    );
    b.unit(
        &[
            "day", "days", "día", "días", "dia", "dias", "jour", "jours", "日", "日間", "天", "일",
        ],
        &time,
        dec("86400"),
        n,
    );
    b.unit(
        &[
            "week", "weeks", "semana", "semanas", "semaine", "semaines", "wk", "週", "週間", "周",
            "주",
        ],
        &time,
        dec("604800"),
        n,
    );
    b.unit(
        &[
            "month", "months", "mes", "meses", "mois", "mês", "ヶ月", "か月", "カ月", "ヵ月", "月",
            "个月", "개월", "달",
        ],
        &time,
        dec("2628000"),
        n,
    );
    b.unit(
        &[
            "year", "years", "yr", "yrs", "año", "años", "ano", "anos", "an", "ans", "année",
            "années", "年", "년",
        ],
        &time,
        dec("31536000"),
        n,
    );

    // Data (base: bit)
    b.unit(
        &["bit", "bits", "ビット", "比特", "비트"],
        &data,
        Ratio::one(),
        n,
    );
    b.unit(
        &[
            "B",
            "byte",
            "bytes",
            "octet",
            "octets",
            "バイト",
            "字节",
            "바이트",
        ],
        &data,
        dec("8"),
        n,
    );
    b.unit(&["kB", "KB"], &data, dec("8e3"), n);
    b.unit(&["MB"], &data, dec("8e6"), n);
    b.unit(&["GB"], &data, dec("8e9"), n);
    b.unit(&["TB"], &data, dec("8e12"), n);
    b.unit(&["PB"], &data, dec("8e15"), n);
    b.unit(&["KiB"], &data, dec("8192"), n);
    b.unit(&["MiB"], &data, dec("8388608"), n);
    b.unit(&["GiB"], &data, dec("8589934592"), n);
    b.unit(&["TiB"], &data, dec("8796093022208"), n);
    b.unit(&["kbit"], &data, dec("1e3"), n);
    b.unit(&["Mbit"], &data, dec("1e6"), n);
    b.unit(&["Gbit"], &data, dec("1e9"), n);
    b.unit(&["bps"], &rate, Ratio::one(), n);
    b.unit(&["kbps"], &rate, dec("1e3"), n);
    b.unit(&["Mbps"], &rate, dec("1e6"), n);
    b.unit(&["Gbps"], &rate, dec("1e9"), n);

    // Energy (base: joule)
    b.unit(
        &["J", "joule", "joules", "ジュール", "焦耳", "줄"],
        &energy,
        Ratio::one(),
        n,
    );
    b.unit(&["kJ"], &energy, dec("1e3"), n);
    b.unit(&["MJ"], &energy, dec("1e6"), n);
    b.unit(
        &["cal", "calorie", "calories", "カロリー", "卡", "칼로리"],
        &energy,
        dec("4.184"),
        n,
    );
    b.unit(
        &["kcal", "キロカロリー", "千卡", "킬로칼로리"],
        &energy,
        dec("4184"),
        n,
    );
    b.unit(&["Wh"], &energy, dec("3600"), n);
    b.unit(
        &["kWh", "キロワット時", "度电", "킬로와트시"],
        &energy,
        dec("3.6e6"),
        n,
    );
    b.unit(&["MWh"], &energy, dec("3.6e9"), n);
    b.unit(&["GWh"], &energy, dec("3.6e12"), n);

    // Power (base: watt)
    b.unit(
        &[
            "W",
            "watt",
            "watts",
            "vatio",
            "vatios",
            "ワット",
            "瓦",
            "와트",
        ],
        &power,
        Ratio::one(),
        n,
    );
    b.unit(&["mW"], &power, dec("0.001"), n);
    b.unit(
        &[
            "kW",
            "kilowatt",
            "kilowatts",
            "kilovatio",
            "kilovatios",
            "quilowatt",
            "quilowatts",
            "キロワット",
            "千瓦",
            "킬로와트",
        ],
        &power,
        dec("1e3"),
        n,
    );
    b.unit(&["MW"], &power, dec("1e6"), n);
    b.unit(&["GW"], &power, dec("1e9"), n);

    // Electricity
    b.unit(
        &[
            "A",
            "amp",
            "amps",
            "ampere",
            "amperes",
            "amperio",
            "amperios",
            "ampère",
            "ampères",
            "アンペア",
            "安培",
            "암페어",
        ],
        &current,
        Ratio::one(),
        n,
    );
    b.unit(&["mA"], &current, dec("0.001"), n);
    b.unit(&["Ah"], &charge, dec("3600"), n);
    b.unit(&["mAh"], &charge, dec("3.6"), n);
    b.unit(
        &[
            "V",
            "volt",
            "volts",
            "voltio",
            "voltios",
            "ボルト",
            "伏特",
            "볼트",
        ],
        &voltage,
        Ratio::one(),
        n,
    );
    b.unit(&["mV"], &voltage, dec("0.001"), n);
    b.unit(&["kV"], &voltage, dec("1000"), n);

    // Speed, frequency, pressure
    b.unit(&["mph"], &speed, Ratio::frac(1_609_344, 3_600_000), n);
    b.unit(
        &["knot", "knots", "kn", "ノット", "节", "노트"],
        &speed,
        Ratio::frac(1852, 3600),
        n,
    );
    b.unit(
        &["Hz", "hertz", "ヘルツ", "赫兹", "헤르츠"],
        &freq,
        Ratio::one(),
        n,
    );
    b.unit(&["kHz"], &freq, dec("1e3"), n);
    b.unit(&["MHz"], &freq, dec("1e6"), n);
    b.unit(&["GHz"], &freq, dec("1e9"), n);
    b.unit(
        &["Pa", "pascal", "パスカル", "帕", "파스칼"],
        &pressure,
        Ratio::one(),
        n,
    );
    b.unit(
        &["hPa", "ヘクトパスカル", "百帕", "헥토파스칼"],
        &pressure,
        dec("100"),
        n,
    );
    b.unit(&["kPa"], &pressure, dec("1000"), n);
    b.unit(&["MPa"], &pressure, dec("1e6"), n);
    b.unit(&["atm", "気圧"], &pressure, dec("101325"), n);

    // Temperature (affine): K = (v + offset) * scale
    let t = Kind::Temperature;
    b.unit_off(
        &["K", "kelvin", "ケルビン"],
        &temp,
        Ratio::one(),
        Ratio::zero(),
        t,
    );
    b.unit_off(
        &["°C", "℃", "degC", "celsius", "摂氏", "摄氏度", "섭씨"],
        &temp,
        Ratio::one(),
        dec("273.15"),
        t,
    );
    b.unit_off(
        &["°F", "℉", "degF", "fahrenheit", "華氏", "华氏度", "화씨"],
        &temp,
        Ratio::frac(5, 9),
        dec("459.67"),
        t,
    );

    // Angles, in degrees. (Radians are not a unit here: one radian is
    // 180/π degrees, which no fraction can hold exactly. `radians(30°)`
    // gives the plain number instead.)
    b.unit(&["°", "deg"], &Dim::base("∠"), Ratio::one(), Kind::Normal);

    // Percent
    b.unit(
        &["%", "percent", "パーセント", "百分比", "퍼센트"],
        &Dim::none(),
        dec("0.01"),
        Kind::Percent,
    );
    // 割 (wari): tenths, as in 3割引 = 30% off.
    b.unit(&["割"], &Dim::none(), dec("0.1"), Kind::Percent);

    // Money: each currency is its own dimension (no hidden exchange rates).
    let c = Kind::Currency;
    let cur = |code: &str| Dim::base(&format!("¤{}", code));
    b.unit(
        &[
            "円", "¥", "JPY", "yen", "yens", "yenes", "iene", "ienes", "日元", "엔",
        ],
        &cur("JPY"),
        Ratio::one(),
        c,
    );
    // 銭 (sen) is only for prices such as 29円80銭/kWh.
    b.unit(&["銭"], &cur("JPY"), dec("0.01"), c);
    b.unit(
        &[
            "$", "USD", "dollar", "dollars", "dólar", "dólares", "US$", "ドル", "美元", "달러",
        ],
        &cur("USD"),
        Ratio::one(),
        c,
    );
    b.unit(
        &["€", "EUR", "euro", "euros", "ユーロ", "欧元", "유로"],
        &cur("EUR"),
        Ratio::one(),
        c,
    );
    b.unit(
        &["£", "GBP", "英镑", "파운드"],
        &cur("GBP"),
        Ratio::one(),
        c,
    );
    b.unit(
        &[
            "元",
            "CNY",
            "RMB",
            "yuan",
            "yuans",
            "yuanes",
            "人民元",
            "人民币",
            "위안",
        ],
        &cur("CNY"),
        Ratio::one(),
        c,
    );
    b.unit(
        &["₩", "KRW", "won", "wons", "wones", "ウォン", "韩元", "원"],
        &cur("KRW"),
        Ratio::one(),
        c,
    );
    b.unit(
        &["₹", "INR", "rupee", "rupees", "ルピー", "卢比", "루피"],
        &cur("INR"),
        Ratio::one(),
        c,
    );
    b.unit(
        &["R$", "BRL", "real", "reais", "reales"],
        &cur("BRL"),
        Ratio::one(),
        c,
    );
    for code in [
        "CHF", "CAD", "AUD", "NZD", "HKD", "SGD", "TWD", "THB", "VND", "PHP", "IDR", "MYR", "MXN",
        "SEK", "NOK", "DKK", "ZAR", "TRY", "SAR", "AED", "PLN", "CZK", "HUF", "ILS", "EGP", "NGN",
        "KES", "ARS", "CLP", "COP", "PEN", "PKR", "BDT", "LKR", "RUB", "UAH",
    ] {
        b.unit(&[code], &cur(code), Ratio::one(), c);
    }

    // Counters (助数詞): pure counts, dropped from the value.
    b.factor(
        &[
            "個", "人", "回", "本", "枚", "匹", "冊", "台", "件", "杯", "箱", "袋", "着", "足",
            "軒", "頭", "羽", "粒", "錠", "名", "点", "つ", "歳", "才", "階", "番", "倍", "個目",
            "回目", "times", "pcs", "pc", "piece", "pieces", "pieza", "piezas", "pièce", "pièces",
            "peça", "peças", "unidad", "unidades", "unité", "unités", "unidade", "vez", "veces",
            "vezes", "fois", "个", "次", "位", "개", "명", "번", "살",
        ],
        Ratio::one(),
    );
    // Number words
    b.factor(
        &[
            "dozen",
            "docena",
            "docenas",
            "douzaine",
            "douzaines",
            "dúzia",
            "dúzias",
            "ダース",
            "打",
        ],
        Ratio::from_i64(12),
    );
    b.factor(&["十"], Ratio::from_i64(10));
    b.factor(&["百", "hundred", "백"], Ratio::from_i64(100));
    b.factor(&["千", "thousand", "천"], Ratio::from_i64(1000));
    b.factor(&["万", "萬", "만"], Ratio::from_i64(10_000));
    b.factor(
        &[
            "million", "millions", "millón", "millones", "milhão", "milhões",
        ],
        Ratio::from_i64(1_000_000),
    );
    b.factor(&["億", "亿", "억"], Ratio::from_i64(100_000_000));
    b.factor(
        &["billion", "milliard", "milliards", "bilhão", "bilhões"],
        Ratio::from_i64(1_000_000_000),
    );
    b.factor(
        &["兆", "trillion", "trilhão", "trilhões"],
        Ratio::from_i64(1_000_000_000_000),
    );
    b.factor(&["京"], Ratio::from_i64(10_000_000_000_000_000));
    b.map
}

#[cfg(test)]
mod tests {
    use super::*;

    fn u(name: &str) -> Unit {
        match resolve(name) {
            Resolved::Unit(_, d, p) => Unit {
                terms: vec![(d, p)],
            },
            _ => panic!("not a unit"),
        }
    }

    fn n(s: &str) -> Num {
        Num::parse_literal(s).unwrap()
    }

    #[test]
    fn conversions_are_exact() {
        assert_eq!(
            convert(&n("1"), &u("mi"), &u("km")).unwrap().to_string(),
            "1.609344"
        );
        assert_eq!(
            convert(&n("100"), &u("°C"), &u("°F")).unwrap().to_string(),
            "212"
        );
        assert_eq!(
            convert(&n("36.5"), &u("℃"), &u("°F")).unwrap().to_string(),
            "97.7"
        );
        assert_eq!(
            convert(&n("1"), &u("升"), &u("合")).unwrap().to_string(),
            "10"
        );
        assert!(convert(&n("1"), &u("km"), &u("kg")).is_none());
    }

    #[test]
    fn combining_units() {
        // W * h → W·h, then × 円/kWh → 円 with factor 1/1000
        let (wh, f1) = combine(&u("W"), &u("h"), 1);
        let wh = wh.unwrap();
        assert_eq!(wh.display(), "W·h");
        assert_eq!(f1, Ratio::one());
        let per_kwh = combine(&u("円"), &u("kWh"), -1).0.unwrap();
        assert_eq!(per_kwh.display(), "円/kWh");
        let (yen, f2) = combine(&wh, &per_kwh, 1);
        assert_eq!(yen.unwrap().display(), "円");
        assert_eq!(f2, Ratio::frac(1, 1000));
        // km/h × min → km
        let kmh = combine(&u("km"), &u("h"), -1).0.unwrap();
        let (km, f3) = combine(&kmh, &u("min"), 1);
        assert_eq!(km.unwrap().display(), "km");
        assert_eq!(f3, Ratio::frac(1, 60));
        // m × m → m²
        assert_eq!(combine(&u("m"), &u("m"), 1).0.unwrap().display(), "m²");
        // km / m → plain number 1000
        let (none, f4) = combine(&u("km"), &u("m"), -1);
        assert!(none.is_none());
        assert_eq!(f4, Ratio::from_i64(1000));
    }

    #[test]
    fn names_and_display() {
        match resolve("万円") {
            Resolved::Unit(f, d, 1) => {
                assert_eq!(f, Ratio::from_i64(10_000));
                assert_eq!(&*d.name, "円");
            }
            _ => panic!(),
        }
        match resolve("千万") {
            Resolved::Factor(f) => assert_eq!(f, Ratio::from_i64(10_000_000)),
            _ => panic!(),
        }
        assert_eq!(u("m²").display(), "m²");
        assert_eq!(u("$").format_value(&n("-5")), "-$5");
        assert_eq!(u("円").format_value(&n("300")), "300円");
        assert_eq!(u("km").format_value(&n("5")), "5 km");
        crate::diag::set_lang(crate::diag::Lang::Ja);
        assert_eq!(u("km").dim().describe(), "長さ");
        crate::diag::set_lang(crate::diag::Lang::En);
        assert_eq!(u("apples").dim().describe(), "apples");
        assert_eq!(u("km").dim().describe(), "length");
    }
}
