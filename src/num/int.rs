//! Integers that stay fast while small and grow without limit when needed.

use super::bigint::{BigInt, BigUint};
use std::cmp::Ordering;

#[derive(Clone, Debug)]
pub enum Int {
    /// Fits in an i64.
    S(i64),
    /// Does not fit in an i64 (invariant maintained by `from_big`).
    B(BigInt),
}

use Int::{B, S};

impl Int {
    pub fn zero() -> Int {
        S(0)
    }

    pub fn one() -> Int {
        S(1)
    }

    pub fn from_big(b: BigInt) -> Int {
        match b.to_i64() {
            Some(v) => S(v),
            None => B(b),
        }
    }

    pub fn from_biguint(m: BigUint) -> Int {
        Int::from_big(BigInt::new(false, m))
    }

    pub fn from_i128(v: i128) -> Int {
        if v >= i64::MIN as i128 && v <= i64::MAX as i128 {
            S(v as i64)
        } else {
            B(BigInt::from_i128(v))
        }
    }

    pub fn to_big(&self) -> BigInt {
        match self {
            S(v) => BigInt::from_i64(*v),
            B(b) => b.clone(),
        }
    }

    pub fn magnitude(&self) -> BigUint {
        match self {
            S(v) => BigUint::from_u64(v.unsigned_abs()),
            B(b) => b.mag().clone(),
        }
    }

    pub fn to_i64(&self) -> Option<i64> {
        match self {
            S(v) => Some(*v),
            B(_) => None,
        }
    }

    pub fn is_zero(&self) -> bool {
        matches!(self, S(0))
    }

    pub fn is_one(&self) -> bool {
        matches!(self, S(1))
    }

    pub fn is_negative(&self) -> bool {
        match self {
            S(v) => *v < 0,
            B(b) => b.is_neg(),
        }
    }

    pub fn signum(&self) -> i32 {
        match self {
            S(v) => v.signum() as i32,
            B(b) => {
                if b.is_neg() {
                    -1
                } else {
                    1
                }
            }
        }
    }

    pub fn is_even(&self) -> bool {
        match self {
            S(v) => v % 2 == 0,
            B(b) => b.mag().is_even(),
        }
    }

    pub fn bits(&self) -> u64 {
        match self {
            S(v) => 64 - v.unsigned_abs().leading_zeros() as u64,
            B(b) => b.mag().bits(),
        }
    }

    pub fn neg(&self) -> Int {
        match self {
            S(v) => match v.checked_neg() {
                Some(r) => S(r),
                None => Int::from_big(BigInt::from_i64(*v).neg()),
            },
            B(b) => Int::from_big(b.neg()),
        }
    }

    pub fn abs(&self) -> Int {
        if self.is_negative() {
            self.neg()
        } else {
            self.clone()
        }
    }

    pub fn add(&self, o: &Int) -> Int {
        if let (S(a), S(b)) = (self, o) {
            if let Some(r) = a.checked_add(*b) {
                return S(r);
            }
        }
        Int::from_big(self.to_big().add(&o.to_big()))
    }

    pub fn sub(&self, o: &Int) -> Int {
        if let (S(a), S(b)) = (self, o) {
            if let Some(r) = a.checked_sub(*b) {
                return S(r);
            }
        }
        Int::from_big(self.to_big().sub(&o.to_big()))
    }

    pub fn mul(&self, o: &Int) -> Int {
        if let (S(a), S(b)) = (self, o) {
            if let Some(r) = a.checked_mul(*b) {
                return S(r);
            }
            return Int::from_i128(*a as i128 * *b as i128);
        }
        Int::from_big(self.to_big().mul(&o.to_big()))
    }

    /// Truncating division. `o` must be non-zero.
    pub fn divrem_trunc(&self, o: &Int) -> (Int, Int) {
        if let (S(a), S(b)) = (self, o) {
            if let (Some(q), Some(r)) = (a.checked_div(*b), a.checked_rem(*b)) {
                return (S(q), S(r));
            }
        }
        let (q, r) = self.to_big().divrem_trunc(&o.to_big());
        (Int::from_big(q), Int::from_big(r))
    }

    /// Floor division and the matching (non-negative for positive divisor) modulo.
    pub fn divmod_floor(&self, o: &Int) -> (Int, Int) {
        let (q, r) = self.divrem_trunc(o);
        if !r.is_zero() && (r.is_negative() != o.is_negative()) {
            (q.sub(&Int::one()), r.add(o))
        } else {
            (q, r)
        }
    }

    /// Exact division where `o` is known to divide `self`.
    pub fn div_exact(&self, o: &Int) -> Int {
        self.divrem_trunc(o).0
    }

    pub fn gcd(&self, o: &Int) -> Int {
        if let (S(a), S(b)) = (self, o) {
            let mut x = a.unsigned_abs();
            let mut y = b.unsigned_abs();
            while y != 0 {
                let t = x % y;
                x = y;
                y = t;
            }
            return Int::from_biguint(BigUint::from_u64(x));
        }
        Int::from_biguint(BigUint::gcd(&self.magnitude(), &o.magnitude()))
    }

    pub fn pow(&self, e: u32) -> Int {
        if let S(a) = self {
            if let Some(r) = a.checked_pow(e) {
                return S(r);
            }
        }
        let m = self.magnitude().pow(e);
        let neg = self.is_negative() && e % 2 == 1;
        Int::from_big(BigInt::new(neg, m))
    }

    pub fn cmp(&self, o: &Int) -> Ordering {
        match (self, o) {
            (S(a), S(b)) => a.cmp(b),
            _ => self.to_big().cmp(&o.to_big()),
        }
    }

    pub fn to_f64(&self) -> f64 {
        match self {
            S(v) => *v as f64,
            B(b) => b.to_f64(),
        }
    }

    /// Parse optional sign + ASCII digits.
    pub fn parse(s: &str) -> Option<Int> {
        let (neg, digits) = match s.strip_prefix('-') {
            Some(rest) => (true, rest),
            None => (false, s),
        };
        if digits.is_empty() || !digits.bytes().all(|b| b.is_ascii_digit()) {
            return None;
        }
        if digits.len() <= 18 {
            let v: i64 = digits.parse().ok()?;
            return Some(S(if neg { -v } else { v }));
        }
        let m = BigUint::parse_decimal(digits)?;
        Some(Int::from_big(BigInt::new(neg, m)))
    }

    pub fn to_decimal(&self) -> String {
        match self {
            S(v) => v.to_string(),
            B(b) => b.to_decimal(),
        }
    }

    /// Integer k-th root if `self` is a perfect k-th power (sign handled for odd k).
    pub fn exact_root(&self, k: u32) -> Option<Int> {
        if k == 0 {
            return None;
        }
        if self.is_negative() && k % 2 == 0 {
            return None;
        }
        let m = self.magnitude();
        let r = m.nth_root_floor(k);
        if r.pow(k) == m {
            let r = Int::from_biguint(r);
            Some(if self.is_negative() { r.neg() } else { r })
        } else {
            None
        }
    }
}

impl PartialEq for Int {
    fn eq(&self, other: &Self) -> bool {
        Int::cmp(self, other) == Ordering::Equal
    }
}
impl Eq for Int {}

impl PartialOrd for Int {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(Ord::cmp(self, other))
    }
}
impl Ord for Int {
    fn cmp(&self, other: &Self) -> Ordering {
        Int::cmp(self, other)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn promotes_on_overflow() {
        let a = Int::S(i64::MAX);
        let b = a.add(&Int::one());
        assert!(matches!(b, Int::B(_)));
        assert_eq!(b.to_decimal(), "9223372036854775808");
        assert_eq!(b.sub(&Int::one()), Int::S(i64::MAX));
        assert!(matches!(b.sub(&Int::one()), Int::S(_)));
        assert_eq!(Int::S(i64::MIN).neg().to_decimal(), "9223372036854775808");
    }

    #[test]
    fn floor_mod() {
        let (q, r) = Int::S(-7).divmod_floor(&Int::S(3));
        assert_eq!((q, r), (Int::S(-3), Int::S(2)));
        let (q, r) = Int::S(7).divmod_floor(&Int::S(-3));
        assert_eq!((q, r), (Int::S(-3), Int::S(-2)));
    }

    #[test]
    fn big_pow_and_gcd() {
        let p = Int::S(2).pow(100);
        assert_eq!(p.to_decimal(), "1267650600228229401496703205376");
        assert_eq!(p.gcd(&Int::S(96)), Int::S(32));
        assert_eq!(
            Int::parse("-1267650600228229401496703205376").unwrap(),
            p.neg()
        );
        assert_eq!(p.exact_root(2).unwrap(), Int::S(2).pow(50));
    }
}
