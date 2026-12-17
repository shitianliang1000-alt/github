//! Exact rational numbers: `0.1 + 0.2 == 0.3` really holds.

use super::bigint::BigUint;
use super::int::Int;
use std::cmp::Ordering;

/// A normalized fraction `n / d` with `d > 0` and `gcd(|n|, d) == 1`.
#[derive(Clone, Debug)]
pub struct Ratio {
    n: Int,
    d: Int,
}

/// Fractional digits shown for a repeating decimal (e.g. 1/3).
pub const REPEAT_DIGITS: usize = 12;

impl Ratio {
    pub fn from_int(n: Int) -> Ratio {
        Ratio { n, d: Int::one() }
    }

    pub fn from_i64(v: i64) -> Ratio {
        Ratio::from_int(Int::S(v))
    }

    pub fn zero() -> Ratio {
        Ratio::from_i64(0)
    }

    pub fn one() -> Ratio {
        Ratio::from_i64(1)
    }

    /// `n / d`, or `None` when `d` is zero.
    pub fn new(n: Int, d: Int) -> Option<Ratio> {
        if d.is_zero() {
            return None;
        }
        Some(Ratio::normalize(n, d))
    }

    /// Shorthand for small literals such as `Ratio::frac(400, 121)`.
    pub fn frac(n: i64, d: i64) -> Ratio {
        Ratio::new(Int::S(n), Int::S(d)).expect("non-zero denominator")
    }

    fn normalize(mut n: Int, mut d: Int) -> Ratio {
        if d.is_negative() {
            n = n.neg();
            d = d.neg();
        }
        if d.is_one() {
            return Ratio { n, d };
        }
        let g = n.gcd(&d);
        if !g.is_one() && !g.is_zero() {
            n = n.div_exact(&g);
            d = d.div_exact(&g);
        }
        if n.is_zero() {
            d = Int::one();
        }
        Ratio { n, d }
    }

    pub fn numer(&self) -> &Int {
        &self.n
    }

    pub fn denom(&self) -> &Int {
        &self.d
    }

    pub fn is_zero(&self) -> bool {
        self.n.is_zero()
    }

    pub fn is_integer(&self) -> bool {
        self.d.is_one()
    }

    pub fn is_negative(&self) -> bool {
        self.n.is_negative()
    }

    pub fn signum(&self) -> i32 {
        self.n.signum()
    }

    pub fn neg(&self) -> Ratio {
        Ratio {
            n: self.n.neg(),
            d: self.d.clone(),
        }
    }

    pub fn abs(&self) -> Ratio {
        Ratio {
            n: self.n.abs(),
            d: self.d.clone(),
        }
    }

    pub fn add(&self, o: &Ratio) -> Ratio {
        if self.d.is_one() && o.d.is_one() {
            return Ratio::from_int(self.n.add(&o.n));
        }
        if self.d == o.d {
            return Ratio::normalize(self.n.add(&o.n), self.d.clone());
        }
        let n = self.n.mul(&o.d).add(&o.n.mul(&self.d));
        Ratio::normalize(n, self.d.mul(&o.d))
    }

    pub fn sub(&self, o: &Ratio) -> Ratio {
        self.add(&o.neg())
    }

    pub fn mul(&self, o: &Ratio) -> Ratio {
        if self.d.is_one() && o.d.is_one() {
            return Ratio::from_int(self.n.mul(&o.n));
        }
        let g1 = self.n.gcd(&o.d);
        let g2 = o.n.gcd(&self.d);
        let (n1, d2) = if g1.is_zero() || g1.is_one() {
            (self.n.clone(), o.d.clone())
        } else {
            (self.n.div_exact(&g1), o.d.div_exact(&g1))
        };
        let (n2, d1) = if g2.is_zero() || g2.is_one() {
            (o.n.clone(), self.d.clone())
        } else {
            (o.n.div_exact(&g2), self.d.div_exact(&g2))
        };
        let n = n1.mul(&n2);
        let d = d1.mul(&d2);
        if n.is_zero() {
            return Ratio::zero();
        }
        Ratio { n, d }
    }

    pub fn recip(&self) -> Option<Ratio> {
        if self.n.is_zero() {
            return None;
        }
        Some(Ratio::normalize(self.d.clone(), self.n.clone()))
    }

    pub fn div(&self, o: &Ratio) -> Option<Ratio> {
        Some(self.mul(&o.recip()?))
    }

    pub fn cmp(&self, o: &Ratio) -> Ordering {
        if self.d == o.d {
            return self.n.cmp(&o.n);
        }
        self.n.mul(&o.d).cmp(&o.n.mul(&self.d))
    }

    pub fn floor(&self) -> Int {
        self.n.divmod_floor(&self.d).0
    }

    pub fn ceil(&self) -> Int {
        self.neg().floor().neg()
    }

    pub fn trunc(&self) -> Int {
        self.n.divrem_trunc(&self.d).0
    }

    /// Round half away from zero (四捨五入): 2.5 → 3, -2.5 → -3.
    pub fn round_half_away(&self) -> Int {
        let a = self.n.abs();
        let (q, r) = a.divrem_trunc(&self.d);
        let twice = r.mul(&Int::S(2));
        let q = if twice.cmp(&self.d) != Ordering::Less {
            q.add(&Int::one())
        } else {
            q
        };
        if self.n.is_negative() {
            q.neg()
        } else {
            q
        }
    }

    fn scale10(digits: i64) -> Ratio {
        let p = Int::S(10).pow(digits.unsigned_abs().min(100_000) as u32);
        if digits >= 0 {
            Ratio::from_int(p)
        } else {
            Ratio::normalize(Int::one(), p)
        }
    }

    /// Round to `digits` decimal places (negative digits round to tens, hundreds, ...).
    pub fn round_to(&self, digits: i64) -> Ratio {
        let s = Ratio::scale10(digits);
        let scaled = self.mul(&s);
        Ratio::from_int(scaled.round_half_away()).div(&s).unwrap()
    }

    pub fn floor_to(&self, digits: i64) -> Ratio {
        let s = Ratio::scale10(digits);
        Ratio::from_int(self.mul(&s).floor()).div(&s).unwrap()
    }

    pub fn ceil_to(&self, digits: i64) -> Ratio {
        let s = Ratio::scale10(digits);
        Ratio::from_int(self.mul(&s).ceil()).div(&s).unwrap()
    }

    /// Integer power. Returns `None` if the result would be absurdly large
    /// or if `0` is raised to a negative power.
    pub fn pow(&self, e: i64) -> Option<Ratio> {
        if e == 0 {
            return Some(Ratio::one());
        }
        if self.n.is_zero() {
            return if e > 0 { Some(Ratio::zero()) } else { None };
        }
        let ue = e.unsigned_abs();
        let bits = self.n.bits().max(self.d.bits());
        if bits > 1 && (bits as u128) * (ue as u128) > 8_000_000 {
            return None;
        }
        if ue > u32::MAX as u64 {
            // Only ±1 can survive here.
            let n = if self.n.is_negative() && ue % 2 == 1 {
                Int::S(-1)
            } else {
                Int::one()
            };
            return Some(Ratio::from_int(n));
        }
        let r = Ratio {
            n: self.n.pow(ue as u32),
            d: self.d.pow(ue as u32),
        };
        if e < 0 {
            r.recip()
        } else {
            Some(r)
        }
    }

    /// Exact k-th root if both numerator and denominator are perfect powers.
    pub fn exact_root(&self, k: u32) -> Option<Ratio> {
        let n = self.n.exact_root(k)?;
        let d = self.d.exact_root(k)?;
        Some(Ratio::normalize(n, d))
    }

    pub fn to_f64(&self) -> f64 {
        const LIM: i64 = 1 << 53;
        if let (Some(n), Some(d)) = (self.n.to_i64(), self.d.to_i64()) {
            if n.abs() < LIM && d < LIM {
                return n as f64 / d as f64;
            }
        }
        let neg = self.n.is_negative();
        let nm = self.n.magnitude();
        let dm = self.d.magnitude();
        let shift = 64 + dm.bits() as i64 - nm.bits() as i64;
        let q: BigUint = if shift >= 0 {
            nm.shl_bits(shift as u64).divrem(&dm).0
        } else {
            nm.divrem(&dm.shl_bits((-shift) as u64)).0
        };
        let mut f = q.to_f64();
        // f * 2^-shift, done in steps to avoid intermediate overflow/underflow.
        let mut s = -shift;
        while s > 1000 {
            f *= 2f64.powi(1000);
            s -= 1000;
        }
        while s < -1000 {
            f *= 2f64.powi(-1000);
            s += 1000;
        }
        f *= 2f64.powi(s as i32);
        if neg {
            -f
        } else {
            f
        }
    }

    /// Exact binary value of a finite double.
    pub fn from_f64_exact(f: f64) -> Option<Ratio> {
        if !f.is_finite() {
            return None;
        }
        if f == 0.0 {
            return Some(Ratio::zero());
        }
        let bits = f.to_bits();
        let neg = bits >> 63 == 1;
        let exp = ((bits >> 52) & 0x7ff) as i64;
        let frac = bits & ((1u64 << 52) - 1);
        let (mant, e) = if exp == 0 {
            (frac, -1074)
        } else {
            (frac | (1u64 << 52), exp - 1075)
        };
        let m = Int::S(mant as i64);
        let m = if neg { m.neg() } else { m };
        let two = Int::S(2);
        if e >= 0 {
            Some(Ratio::from_int(m.mul(&two.pow(e as u32))))
        } else {
            Some(Ratio::normalize(m, two.pow((-e) as u32)))
        }
    }

    /// The decimal a human sees for a double (shortest round-trip form),
    /// e.g. `0.1` becomes exactly 1/10 rather than its binary approximation.
    pub fn from_f64_decimal(f: f64) -> Option<Ratio> {
        if !f.is_finite() {
            return None;
        }
        Ratio::parse_decimal(&format!("{:e}", f))
    }

    /// Parse `123`, `-1.25`, `3.0e8`, `1E-3`, `.5`.
    pub fn parse_decimal(s: &str) -> Option<Ratio> {
        let s = s.trim();
        let (neg, s) = match s.strip_prefix('-') {
            Some(r) => (true, r),
            None => (false, s.strip_prefix('+').unwrap_or(s)),
        };
        let (mant, exp) = match s.find(['e', 'E']) {
            Some(i) => (&s[..i], s[i + 1..].parse::<i64>().ok()?),
            None => (s, 0),
        };
        let (ip, fp) = match mant.find('.') {
            Some(i) => (&mant[..i], &mant[i + 1..]),
            None => (mant, ""),
        };
        if ip.is_empty() && fp.is_empty() {
            return None;
        }
        if !ip.bytes().all(|b| b.is_ascii_digit()) || !fp.bytes().all(|b| b.is_ascii_digit()) {
            return None;
        }
        let digits = format!("{}{}", ip, fp);
        let digits = digits.trim_start_matches('0');
        let n = if digits.is_empty() {
            Int::zero()
        } else {
            Int::parse(digits)?
        };
        let e10 = exp.checked_sub(fp.len() as i64)?;
        if e10.abs() > 20_000 {
            return None;
        }
        let r = if e10 >= 0 {
            Ratio::from_int(n.mul(&Int::S(10).pow(e10 as u32)))
        } else {
            Ratio::normalize(n, Int::S(10).pow((-e10) as u32))
        };
        Some(if neg { r.neg() } else { r })
    }

    /// If the decimal expansion terminates, the number of fractional digits.
    pub fn terminating_digits(&self) -> Option<usize> {
        let mut d = self.d.magnitude();
        let mut twos = 0usize;
        let mut fives = 0usize;
        let tz = d.trailing_zeros();
        if tz > 0 {
            d = d.shr_bits(tz);
            twos = tz as usize;
        }
        loop {
            let (q, r) = d.divrem_small(5);
            if r != 0 || d.is_zero() {
                break;
            }
            d = q;
            fives += 1;
        }
        if d.is_one() {
            Some(twos.max(fives))
        } else {
            None
        }
    }

    /// Human-friendly decimal: exact when the decimal terminates,
    /// otherwise truncated with a trailing "…" (1/3 → 0.333333333333…).
    pub fn to_decimal_string(&self) -> String {
        if self.is_integer() {
            return self.n.to_decimal();
        }
        let neg = self.n.is_negative();
        let n = self.n.abs();
        let (ip, rem) = n.divrem_trunc(&self.d);
        let mut s = String::new();
        if neg {
            s.push('-');
        }
        s.push_str(&ip.to_decimal());
        s.push('.');
        if let Some(k) = self.terminating_digits() {
            if k <= 30 {
                let frac = rem.mul(&Int::S(10).pow(k as u32)).div_exact(&self.d);
                let fs = frac.to_decimal();
                let padded = format!("{}{}", "0".repeat(k.saturating_sub(fs.len())), fs);
                s.push_str(padded.trim_end_matches('0'));
                return s;
            }
        }
        let int_nonzero = !ip.is_zero();
        let ten = Int::S(10);
        let mut r = rem;
        let mut digits = String::new();
        let mut sig = 0usize;
        loop {
            r = r.mul(&ten);
            let (q, r2) = r.divrem_trunc(&self.d);
            r = r2;
            let dg = q.to_i64().unwrap_or(0) as u8;
            digits.push((b'0' + dg) as char);
            if sig > 0 || dg != 0 {
                sig += 1;
            }
            if r.is_zero() {
                break;
            }
            if int_nonzero && digits.len() >= REPEAT_DIGITS {
                break;
            }
            if !int_nonzero && sig >= REPEAT_DIGITS {
                break;
            }
            if digits.len() > 2000 {
                break;
            }
        }
        s.push_str(&digits);
        if !r.is_zero() {
            s.push('…');
        }
        s
    }

    /// Exactly `digits` fractional digits after rounding half away from zero.
    pub fn to_fixed(&self, digits: usize) -> String {
        let r = self.round_to(digits as i64);
        let scaled = r.mul(&Ratio::scale10(digits as i64)).round_half_away();
        let neg = scaled.is_negative();
        let mut s = scaled.abs().to_decimal();
        if digits > 0 {
            if s.len() <= digits {
                s = format!("{}{}", "0".repeat(digits + 1 - s.len()), s);
            }
            s.insert(s.len() - digits, '.');
        }
        if neg {
            s.insert(0, '-');
        }
        s
    }
}

impl PartialEq for Ratio {
    fn eq(&self, other: &Self) -> bool {
        self.n == other.n && self.d == other.d
    }
}
impl Eq for Ratio {}

#[cfg(test)]
mod tests {
    use super::*;

    fn r(s: &str) -> Ratio {
        Ratio::parse_decimal(s).unwrap()
    }

    #[test]
    fn exact_decimal_arithmetic() {
        assert_eq!(r("0.1").add(&r("0.2")), r("0.3"));
        assert_eq!(r("1.1").mul(&r("1.1")).to_decimal_string(), "1.21");
        assert_eq!(
            r("1").div(&r("3")).unwrap().to_decimal_string(),
            "0.333333333333…"
        );
        assert_eq!(r("10").div(&r("4")).unwrap().to_decimal_string(), "2.5");
        assert_eq!(r("-1").div(&r("8")).unwrap().to_decimal_string(), "-0.125");
        assert_eq!(
            r("1e-30").to_decimal_string(),
            "0.000000000000000000000000000001"
        );
        assert_eq!(r("3.0e3").to_decimal_string(), "3000");
    }

    #[test]
    fn rounding_is_half_away_from_zero() {
        assert_eq!(r("2.5").round_half_away(), Int::S(3));
        assert_eq!(r("-2.5").round_half_away(), Int::S(-3));
        assert_eq!(r("1.005").round_to(2), r("1.01"));
        assert_eq!(r("1234").round_to(-2), r("1200"));
        assert_eq!(r("2.675").to_fixed(2), "2.68");
        assert_eq!(r("-0.5").to_fixed(0), "-1");
        assert_eq!(r("0.05").to_fixed(3), "0.050");
        assert_eq!(r("-7.5").floor(), Int::S(-8));
        assert_eq!(r("-7.5").ceil(), Int::S(-7));
    }

    #[test]
    fn conversions() {
        assert_eq!(r("0.1").to_f64(), 0.1);
        assert_eq!(Ratio::from_f64_decimal(0.1).unwrap(), r("0.1"));
        assert_eq!(Ratio::from_f64_exact(0.5).unwrap(), r("0.5"));
        let big = Ratio::from_int(Int::S(10).pow(40)).div(&r("3")).unwrap();
        assert!((big.to_f64() - 3.333333333333333e39).abs() / 3.3e39 < 1e-12);
        assert_eq!(
            r("4")
                .div(&r("9"))
                .unwrap()
                .exact_root(2)
                .unwrap()
                .to_decimal_string(),
            "0.666666666666…"
        );
    }
}
