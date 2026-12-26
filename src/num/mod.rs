//! Lang's numbers.
//!
//! Every number written in a program is *exact* (a rational number of
//! unlimited size). Only operations that cannot be exact — square roots of
//! non-squares, trigonometry, `random()` — produce an *approximate* number
//! (an IEEE double). Rounding an approximate number makes it exact again.

pub mod bigint;
pub mod int;
pub mod ratio;

pub use int::Int;
pub use ratio::Ratio;

use std::cmp::Ordering;
use std::fmt;

#[derive(Clone, Debug)]
pub enum Num {
    /// Exact rational.
    E(Ratio),
    /// Approximate (floating point).
    A(f64),
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum NumError {
    DivByZero,
    TooLarge,
    /// e.g. square root of a negative number.
    Domain,
}

/// The longest denominator of an exact number, in bits: about 1000 digits.
const LONGEST_DENOMINATOR: u64 = 3322;

/// The result of a calculation. A fraction whose denominator has grown past
/// that becomes approximate: such numbers come up only in long repeated
/// calculations, and keeping them exact would make those slower and slower.
fn settle(r: Ratio) -> Num {
    if r.denom().bits() > LONGEST_DENOMINATOR {
        let f = r.to_f64();
        if f.is_finite() && f != 0.0 {
            return Num::A(f);
        }
    }
    Num::E(r)
}

impl Num {
    pub fn int(v: i64) -> Num {
        Num::E(Ratio::from_i64(v))
    }

    pub fn zero() -> Num {
        Num::int(0)
    }

    pub fn one() -> Num {
        Num::int(1)
    }

    pub fn ratio(n: i64, d: i64) -> Num {
        Num::E(Ratio::frac(n, d))
    }

    pub fn from_f64(f: f64) -> Num {
        Num::A(f)
    }

    /// Parse a literal written in source code: `42`, `3.14`, `1_000`, `6.02e23`, `0xff`, `0b1010`.
    pub fn parse_literal(s: &str) -> Option<Num> {
        let clean: String = s.chars().filter(|&c| c != '_').collect();
        if let Some(hex) = clean
            .strip_prefix("0x")
            .or_else(|| clean.strip_prefix("0X"))
        {
            return Num::parse_radix(hex, 16);
        }
        if let Some(bin) = clean
            .strip_prefix("0b")
            .or_else(|| clean.strip_prefix("0B"))
        {
            return Num::parse_radix(bin, 2);
        }
        if let Some(oct) = clean
            .strip_prefix("0o")
            .or_else(|| clean.strip_prefix("0O"))
        {
            return Num::parse_radix(oct, 8);
        }
        Ratio::parse_decimal(&clean).map(Num::E)
    }

    fn parse_radix(s: &str, radix: u32) -> Option<Num> {
        if s.is_empty() {
            return None;
        }
        let mut acc = Int::zero();
        let r = Int::S(radix as i64);
        for c in s.chars() {
            let d = c.to_digit(radix)?;
            acc = acc.mul(&r).add(&Int::S(d as i64));
        }
        Some(Num::E(Ratio::from_int(acc)))
    }

    pub fn is_exact(&self) -> bool {
        matches!(self, Num::E(_))
    }

    pub fn is_zero(&self) -> bool {
        match self {
            Num::E(r) => r.is_zero(),
            Num::A(f) => *f == 0.0,
        }
    }

    pub fn is_integer(&self) -> bool {
        match self {
            Num::E(r) => r.is_integer(),
            Num::A(f) => f.is_finite() && f.fract() == 0.0,
        }
    }

    pub fn is_negative(&self) -> bool {
        match self {
            Num::E(r) => r.is_negative(),
            Num::A(f) => *f < 0.0,
        }
    }

    pub fn to_f64(&self) -> f64 {
        match self {
            Num::E(r) => r.to_f64(),
            Num::A(f) => *f,
        }
    }

    /// Integer value if this is a whole number that fits in i64.
    pub fn to_i64(&self) -> Option<i64> {
        match self {
            Num::E(r) if r.is_integer() => r.numer().to_i64(),
            Num::A(f) if f.is_finite() && f.fract() == 0.0 && f.abs() < 9.0e15 => Some(*f as i64),
            _ => None,
        }
    }

    /// Exact view: approximate values become the decimal a human sees.
    pub fn to_ratio(&self) -> Option<Ratio> {
        match self {
            Num::E(r) => Some(r.clone()),
            Num::A(f) => Ratio::from_f64_decimal(*f),
        }
    }

    pub fn exact(&self) -> Num {
        match self.to_ratio() {
            Some(r) => Num::E(r),
            None => self.clone(),
        }
    }

    pub fn approx(&self) -> Num {
        Num::A(self.to_f64())
    }

    fn check(f: f64) -> Result<Num, NumError> {
        if f.is_nan() {
            Err(NumError::Domain)
        } else if f.is_infinite() {
            Err(NumError::TooLarge)
        } else {
            Ok(Num::A(f))
        }
    }

    pub fn add(&self, o: &Num) -> Num {
        match (self, o) {
            (Num::E(a), Num::E(b)) => settle(a.add(b)),
            _ => Num::A(self.to_f64() + o.to_f64()),
        }
    }

    pub fn sub(&self, o: &Num) -> Num {
        match (self, o) {
            (Num::E(a), Num::E(b)) => settle(a.sub(b)),
            _ => Num::A(self.to_f64() - o.to_f64()),
        }
    }

    pub fn mul(&self, o: &Num) -> Num {
        match (self, o) {
            (Num::E(a), Num::E(b)) => settle(a.mul(b)),
            _ => Num::A(self.to_f64() * o.to_f64()),
        }
    }

    pub fn mul_ratio(&self, r: &Ratio) -> Num {
        match self {
            Num::E(a) => settle(a.mul(r)),
            Num::A(f) => Num::A(f * r.to_f64()),
        }
    }

    pub fn div(&self, o: &Num) -> Result<Num, NumError> {
        if o.is_zero() {
            return Err(NumError::DivByZero);
        }
        match (self, o) {
            (Num::E(a), Num::E(b)) => Ok(settle(a.div(b).unwrap())),
            _ => Num::check(self.to_f64() / o.to_f64()),
        }
    }

    /// Floor modulo: the result has the sign of the divisor (-7 mod 3 = 2).
    pub fn modulo(&self, o: &Num) -> Result<Num, NumError> {
        if o.is_zero() {
            return Err(NumError::DivByZero);
        }
        match (self, o) {
            (Num::E(a), Num::E(b)) => {
                let q = a.div(b).unwrap().floor();
                Ok(settle(a.sub(&b.mul(&Ratio::from_int(q)))))
            }
            _ => {
                let (a, b) = (self.to_f64(), o.to_f64());
                Num::check(a - b * (a / b).floor())
            }
        }
    }

    pub fn neg(&self) -> Num {
        match self {
            Num::E(r) => Num::E(r.neg()),
            Num::A(f) => Num::A(-f),
        }
    }

    pub fn abs(&self) -> Num {
        match self {
            Num::E(r) => Num::E(r.abs()),
            Num::A(f) => Num::A(f.abs()),
        }
    }

    pub fn pow(&self, e: &Num) -> Result<Num, NumError> {
        if let (Num::E(b), Num::E(x)) = (self, e) {
            if x.is_integer() {
                return match x.numer().to_i64() {
                    Some(k) => match b.pow(k) {
                        Some(r) => Ok(settle(r)),
                        None if b.is_zero() => Err(NumError::DivByZero),
                        None => Err(NumError::TooLarge),
                    },
                    None => Err(NumError::TooLarge),
                };
            }
            // Rational exponent p/q: try an exact q-th root first.
            if let (Some(p), Some(q)) = (x.numer().to_i64(), x.denom().to_i64()) {
                if q <= 64 {
                    if b.is_negative() && q % 2 == 0 {
                        return Err(NumError::Domain);
                    }
                    if let Some(root) = b.exact_root(q as u32) {
                        return match root.pow(p) {
                            Some(r) => Ok(settle(r)),
                            None if root.is_zero() => Err(NumError::DivByZero),
                            None => Err(NumError::TooLarge),
                        };
                    }
                }
            }
        }
        let (b, x) = (self.to_f64(), e.to_f64());
        if b == 0.0 && x < 0.0 {
            return Err(NumError::DivByZero);
        }
        Num::check(b.powf(x))
    }

    pub fn sqrt(&self) -> Result<Num, NumError> {
        if self.is_negative() {
            return Err(NumError::Domain);
        }
        if let Num::E(r) = self {
            if let Some(root) = r.exact_root(2) {
                return Ok(Num::E(root));
            }
        }
        Num::check(self.to_f64().sqrt())
    }

    fn whole(f: f64) -> Num {
        match Ratio::from_f64_exact(f) {
            Some(r) => Num::E(r),
            None => Num::A(f),
        }
    }

    pub fn floor(&self) -> Num {
        match self {
            Num::E(r) => Num::E(Ratio::from_int(r.floor())),
            Num::A(f) => Num::whole(f.floor()),
        }
    }

    pub fn ceil(&self) -> Num {
        match self {
            Num::E(r) => Num::E(Ratio::from_int(r.ceil())),
            Num::A(f) => Num::whole(f.ceil()),
        }
    }

    pub fn trunc(&self) -> Num {
        match self {
            Num::E(r) => Num::E(Ratio::from_int(r.trunc())),
            Num::A(f) => Num::whole(f.trunc()),
        }
    }

    /// Round half away from zero to `digits` decimal places. Always exact.
    pub fn round_to(&self, digits: i64) -> Num {
        match self.to_ratio() {
            Some(r) => Num::E(r.round_to(digits)),
            None => self.clone(),
        }
    }

    pub fn floor_to(&self, digits: i64) -> Num {
        match self.to_ratio() {
            Some(r) => Num::E(r.floor_to(digits)),
            None => self.clone(),
        }
    }

    pub fn ceil_to(&self, digits: i64) -> Num {
        match self.to_ratio() {
            Some(r) => Num::E(r.ceil_to(digits)),
            None => self.clone(),
        }
    }

    pub fn cmp(&self, o: &Num) -> Ordering {
        match (self, o) {
            (Num::E(a), Num::E(b)) => a.cmp(b),
            _ => self
                .to_f64()
                .partial_cmp(&o.to_f64())
                .unwrap_or(Ordering::Equal),
        }
    }

    pub fn num_eq(&self, o: &Num) -> bool {
        self.cmp(o) == Ordering::Equal
    }

    /// Fixed number of decimals, e.g. `to_fixed(2)` → "3.10".
    pub fn to_fixed(&self, digits: usize) -> String {
        match self.to_ratio() {
            Some(r) => r.to_fixed(digits),
            None => format!("{:.*}", digits, self.to_f64()),
        }
    }
}

impl Num {
    /// The number as other programs read it, for files: all its digits if
    /// it ends after at most 30 decimal places, and otherwise as many as an
    /// approximate number needs to be read again as the same one.
    pub fn for_files(&self) -> String {
        match self {
            Num::E(r) if r.terminating_digits().is_some_and(|k| k <= 30) => r.to_decimal_string(),
            _ if self.to_f64().is_finite() => format!("{}", self.to_f64()),
            _ => self.to_string(),
        }
    }
}

/// Up to 12 significant digits, no exponent for "everyday" magnitudes.
pub fn format_f64(f: f64) -> String {
    if f.is_nan() {
        return "NaN".to_string();
    }
    if f.is_infinite() {
        return if f > 0.0 { "∞".into() } else { "-∞".into() };
    }
    if f == 0.0 {
        return "0".to_string();
    }
    let s = format!("{:.11e}", f);
    let (mant, exp) = s.split_once('e').unwrap();
    let exp: i32 = exp.parse().unwrap();
    let neg = mant.starts_with('-');
    let digits: String = mant.chars().filter(|c| c.is_ascii_digit()).collect();
    let digits = digits.trim_end_matches('0');
    let digits = if digits.is_empty() { "0" } else { digits };
    let mut out = String::new();
    if neg {
        out.push('-');
    }
    if !(-7..15).contains(&exp) {
        out.push_str(&digits[..1]);
        if digits.len() > 1 {
            out.push('.');
            out.push_str(&digits[1..]);
        }
        out.push_str(&format!("e{}", exp));
    } else if exp < 0 {
        out.push_str("0.");
        out.push_str(&"0".repeat((-exp - 1) as usize));
        out.push_str(digits);
    } else {
        let int_len = exp as usize + 1;
        if digits.len() <= int_len {
            out.push_str(digits);
            out.push_str(&"0".repeat(int_len - digits.len()));
        } else {
            out.push_str(&digits[..int_len]);
            out.push('.');
            out.push_str(&digits[int_len..]);
        }
    }
    out
}

impl fmt::Display for Num {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Num::E(r) => f.write_str(&r.to_decimal_string()),
            Num::A(x) => f.write_str(&format_f64(*x)),
        }
    }
}

impl PartialEq for Num {
    fn eq(&self, other: &Self) -> bool {
        self.num_eq(other)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn n(s: &str) -> Num {
        Num::parse_literal(s).unwrap()
    }

    #[test]
    fn literals() {
        assert_eq!(n("1_000_000").to_string(), "1000000");
        assert_eq!(n("0xff").to_string(), "255");
        assert_eq!(n("0b1010").to_string(), "10");
        assert_eq!(n("6.02e23").to_string(), "602000000000000000000000");
    }

    #[test]
    fn exactness() {
        assert!(n("0.1").add(&n("0.2")).num_eq(&n("0.3")));
        assert_eq!(n("2").sqrt().unwrap().to_string(), "1.41421356237");
        assert_eq!(n("2.25").sqrt().unwrap().to_string(), "1.5");
        assert_eq!(
            n("8")
                .pow(&n("1").div(&n("3")).unwrap())
                .unwrap()
                .to_string(),
            "2"
        );
        assert_eq!(n("2").pow(&n("-2")).unwrap().to_string(), "0.25");
        assert_eq!(n("-7").modulo(&n("3")).unwrap().to_string(), "2");
        assert_eq!(n("1").div(&n("0")).unwrap_err(), NumError::DivByZero);
    }

    #[test]
    fn float_display() {
        assert_eq!(format_f64(0.1 + 0.2), "0.3");
        assert_eq!(format_f64(1e20), "1e20");
        assert_eq!(format_f64(123456.789), "123456.789");
        assert_eq!(format_f64(-0.000123), "-0.000123");
        assert_eq!(format_f64(2.0), "2");
        assert_eq!(Num::A(2.7).round_to(0).to_string(), "3");
        assert!(Num::A(2.7).floor().is_exact());
    }
}
