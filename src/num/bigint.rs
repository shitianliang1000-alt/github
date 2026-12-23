//! 任意精度の整数 / Arbitrary-precision integers.
//!
//! `BigUint` stores a magnitude as little-endian base-2^32 limbs with no
//! trailing zero limbs (zero is the empty vector). Division uses Knuth's
//! Algorithm D (TAOCP Vol. 2, §4.3.1), following the formulation in
//! Hacker's Delight (`divmnu64`).

use std::cmp::Ordering;

#[derive(Clone, Debug, PartialEq, Eq, Hash, Default)]
pub struct BigUint {
    limbs: Vec<u32>,
}

fn trim(v: &mut Vec<u32>) {
    while let Some(&0) = v.last() {
        v.pop();
    }
}

impl BigUint {
    pub fn zero() -> Self {
        BigUint { limbs: Vec::new() }
    }

    pub fn one() -> Self {
        BigUint { limbs: vec![1] }
    }

    pub fn from_u64(v: u64) -> Self {
        let mut limbs = vec![v as u32, (v >> 32) as u32];
        trim(&mut limbs);
        BigUint { limbs }
    }

    pub fn from_u128(v: u128) -> Self {
        let mut limbs = vec![
            v as u32,
            (v >> 32) as u32,
            (v >> 64) as u32,
            (v >> 96) as u32,
        ];
        trim(&mut limbs);
        BigUint { limbs }
    }

    pub fn is_zero(&self) -> bool {
        self.limbs.is_empty()
    }

    pub fn is_one(&self) -> bool {
        self.limbs.len() == 1 && self.limbs[0] == 1
    }

    pub fn is_even(&self) -> bool {
        self.limbs.first().map_or(true, |l| l & 1 == 0)
    }

    pub fn to_u64(&self) -> Option<u64> {
        match self.limbs.len() {
            0 => Some(0),
            1 => Some(self.limbs[0] as u64),
            2 => Some(self.limbs[0] as u64 | ((self.limbs[1] as u64) << 32)),
            _ => None,
        }
    }

    pub fn to_u128(&self) -> Option<u128> {
        if self.limbs.len() > 4 {
            return None;
        }
        let mut r: u128 = 0;
        for (i, &l) in self.limbs.iter().enumerate() {
            r |= (l as u128) << (32 * i);
        }
        Some(r)
    }

    /// Number of significant bits.
    pub fn bits(&self) -> u64 {
        match self.limbs.last() {
            None => 0,
            Some(&top) => (self.limbs.len() as u64 - 1) * 32 + (32 - top.leading_zeros() as u64),
        }
    }

    /// Number of trailing zero bits (0 for zero).
    pub fn trailing_zeros(&self) -> u64 {
        for (i, &l) in self.limbs.iter().enumerate() {
            if l != 0 {
                return i as u64 * 32 + l.trailing_zeros() as u64;
            }
        }
        0
    }

    pub fn cmp_mag(&self, other: &Self) -> Ordering {
        if self.limbs.len() != other.limbs.len() {
            return self.limbs.len().cmp(&other.limbs.len());
        }
        for i in (0..self.limbs.len()).rev() {
            match self.limbs[i].cmp(&other.limbs[i]) {
                Ordering::Equal => continue,
                o => return o,
            }
        }
        Ordering::Equal
    }

    pub fn add(&self, other: &Self) -> Self {
        let (a, b) = if self.limbs.len() >= other.limbs.len() {
            (self, other)
        } else {
            (other, self)
        };
        let mut out = Vec::with_capacity(a.limbs.len() + 1);
        let mut carry = 0u64;
        for (i, &x) in a.limbs.iter().enumerate() {
            let s = x as u64 + b.limbs.get(i).copied().unwrap_or(0) as u64 + carry;
            out.push(s as u32);
            carry = s >> 32;
        }
        if carry > 0 {
            out.push(carry as u32);
        }
        BigUint { limbs: out }
    }

    /// `self - other`. Requires `self >= other`.
    pub fn sub(&self, other: &Self) -> Self {
        debug_assert!(self.cmp_mag(other) != Ordering::Less);
        let mut out = Vec::with_capacity(self.limbs.len());
        let mut borrow = 0i64;
        for (i, &x) in self.limbs.iter().enumerate() {
            let mut d = x as i64 - other.limbs.get(i).copied().unwrap_or(0) as i64 - borrow;
            if d < 0 {
                d += 1i64 << 32;
                borrow = 1;
            } else {
                borrow = 0;
            }
            out.push(d as u32);
        }
        trim(&mut out);
        BigUint { limbs: out }
    }

    pub fn mul(&self, other: &Self) -> Self {
        if self.is_zero() || other.is_zero() {
            return Self::zero();
        }
        let mut out = vec![0u32; self.limbs.len() + other.limbs.len()];
        for (i, &a) in self.limbs.iter().enumerate() {
            if a == 0 {
                continue;
            }
            let mut carry = 0u64;
            for (j, &b) in other.limbs.iter().enumerate() {
                let t = a as u64 * b as u64 + out[i + j] as u64 + carry;
                out[i + j] = t as u32;
                carry = t >> 32;
            }
            let mut k = i + other.limbs.len();
            while carry > 0 {
                let t = out[k] as u64 + carry;
                out[k] = t as u32;
                carry = t >> 32;
                k += 1;
            }
        }
        trim(&mut out);
        BigUint { limbs: out }
    }

    pub fn mul_small(&self, m: u32) -> Self {
        if m == 0 || self.is_zero() {
            return Self::zero();
        }
        let mut out = Vec::with_capacity(self.limbs.len() + 1);
        let mut carry = 0u64;
        for &l in &self.limbs {
            let t = l as u64 * m as u64 + carry;
            out.push(t as u32);
            carry = t >> 32;
        }
        if carry > 0 {
            out.push(carry as u32);
        }
        BigUint { limbs: out }
    }

    pub fn add_small(&self, a: u32) -> Self {
        self.add(&BigUint::from_u64(a as u64))
    }

    pub fn divrem_small(&self, m: u32) -> (Self, u32) {
        assert!(m != 0, "division by zero");
        let mut q = vec![0u32; self.limbs.len()];
        let mut r = 0u64;
        for i in (0..self.limbs.len()).rev() {
            let cur = (r << 32) | self.limbs[i] as u64;
            q[i] = (cur / m as u64) as u32;
            r = cur % m as u64;
        }
        trim(&mut q);
        (BigUint { limbs: q }, r as u32)
    }

    /// Quotient and remainder. Panics on division by zero (callers check).
    pub fn divrem(&self, other: &Self) -> (Self, Self) {
        assert!(!other.is_zero(), "division by zero");
        if self.cmp_mag(other) == Ordering::Less {
            return (Self::zero(), self.clone());
        }
        if other.limbs.len() == 1 {
            let (q, r) = self.divrem_small(other.limbs[0]);
            return (q, BigUint::from_u64(r as u64));
        }
        knuth_d(&self.limbs, &other.limbs)
    }

    pub fn shl_bits(&self, n: u64) -> Self {
        if self.is_zero() {
            return Self::zero();
        }
        let limb_shift = (n / 32) as usize;
        let bit_shift = (n % 32) as u32;
        let mut out = vec![0u32; limb_shift];
        if bit_shift == 0 {
            out.extend_from_slice(&self.limbs);
        } else {
            let mut carry = 0u32;
            for &l in &self.limbs {
                out.push((l << bit_shift) | carry);
                carry = l >> (32 - bit_shift);
            }
            if carry > 0 {
                out.push(carry);
            }
        }
        trim(&mut out);
        BigUint { limbs: out }
    }

    pub fn shr_bits(&self, n: u64) -> Self {
        let limb_shift = (n / 32) as usize;
        if limb_shift >= self.limbs.len() {
            return Self::zero();
        }
        let bit_shift = (n % 32) as u32;
        let src = &self.limbs[limb_shift..];
        let mut out = Vec::with_capacity(src.len());
        if bit_shift == 0 {
            out.extend_from_slice(src);
        } else {
            for i in 0..src.len() {
                let hi = if i + 1 < src.len() {
                    src[i + 1] << (32 - bit_shift)
                } else {
                    0
                };
                out.push((src[i] >> bit_shift) | hi);
            }
        }
        trim(&mut out);
        BigUint { limbs: out }
    }

    pub fn pow(&self, mut e: u32) -> Self {
        let mut base = self.clone();
        let mut acc = BigUint::one();
        while e > 0 {
            if e & 1 == 1 {
                acc = acc.mul(&base);
            }
            e >>= 1;
            if e > 0 {
                base = base.mul(&base);
            }
        }
        acc
    }

    pub fn gcd(a: &Self, b: &Self) -> Self {
        let mut a = a.clone();
        let mut b = b.clone();
        while !b.is_zero() {
            let (_, r) = a.divrem(&b);
            a = b;
            b = r;
        }
        a
    }

    /// Floor of the k-th root (k >= 1).
    pub fn nth_root_floor(&self, k: u32) -> Self {
        if self.is_zero() || k == 1 {
            return self.clone();
        }
        // Newton iteration from an over-estimate.
        let bits = self.bits();
        let mut x = BigUint::one().shl_bits(bits / k as u64 + 1);
        loop {
            // y = ((k-1)*x + n / x^(k-1)) / k
            let xk1 = x.pow(k - 1);
            let (t, _) = self.divrem(&xk1);
            let y = x.mul_small(k - 1).add(&t).divrem_small(k).0;
            if y.cmp_mag(&x) != Ordering::Less {
                return x;
            }
            x = y;
        }
    }

    pub fn to_f64(&self) -> f64 {
        match self.to_u64() {
            Some(v) => v as f64,
            None => self.over(&BigUint::from_u64(1)),
        }
    }

    /// The approximate number closest to self / d; from the middle, the one
    /// whose last bit is 0.
    pub fn over(&self, d: &BigUint) -> f64 {
        // q = self / d * 2^k has 62 or 63 bits, and its last bit also says
        // whether anything is left after them.
        let k = 62 + d.bits() as i64 - self.bits() as i64;
        let (q, rest) = if k >= 0 {
            self.shl_bits(k as u64).divrem(d)
        } else {
            self.divrem(&d.shl_bits(k.unsigned_abs()))
        };
        let mut m = q.to_u64().unwrap() | u64::from(!rest.is_zero());
        let mut e = -k;
        let drop = (11 - i64::from(m.leading_zeros())).max(-1074 - e);
        if drop > 63 {
            return 0.0;
        }
        if drop > 0 {
            let half = 1u64 << (drop - 1);
            let rest = m & (2 * half - 1);
            m >>= drop;
            m += u64::from(rest > half || (rest == half && m & 1 == 1));
            e += drop;
        }
        // In two steps, for 2^-1074 is no power that powi can make.
        let half = (e / 2).clamp(-1000, 1000) as i32;
        m as f64 * 2f64.powi(half) * 2f64.powi((e - i64::from(half)).min(1100) as i32)
    }

    pub fn to_decimal(&self) -> String {
        if self.is_zero() {
            return "0".to_string();
        }
        const CHUNK: u32 = 1_000_000_000;
        let mut chunks = Vec::new();
        let mut cur = self.clone();
        while !cur.is_zero() {
            let (q, r) = cur.divrem_small(CHUNK);
            chunks.push(r);
            cur = q;
        }
        let mut s = chunks.last().unwrap().to_string();
        for c in chunks.iter().rev().skip(1) {
            s.push_str(&format!("{:09}", c));
        }
        s
    }

    /// Parse a string of ASCII digits (no sign, no separators).
    pub fn parse_decimal(s: &str) -> Option<Self> {
        if s.is_empty() || !s.bytes().all(|b| b.is_ascii_digit()) {
            return None;
        }
        let mut acc = BigUint::zero();
        let bytes = s.as_bytes();
        let mut i = 0;
        // Leading chunk so the rest are exactly 9 digits.
        let first = bytes.len() % 9;
        if first > 0 {
            let v: u32 = s[..first].parse().ok()?;
            acc = BigUint::from_u64(v as u64);
            i = first;
        }
        while i < bytes.len() {
            let v: u32 = s[i..i + 9].parse().ok()?;
            acc = acc.mul_small(1_000_000_000).add_small(v);
            i += 9;
        }
        Some(acc)
    }
}

fn knuth_d(u: &[u32], v: &[u32]) -> (BigUint, BigUint) {
    let n = v.len();
    let m = u.len();
    debug_assert!(n >= 2 && m >= n);
    let s = v[n - 1].leading_zeros();
    let mut vn = vec![0u32; n];
    for i in (1..n).rev() {
        vn[i] = if s == 0 {
            v[i]
        } else {
            (v[i] << s) | (v[i - 1] >> (32 - s))
        };
    }
    vn[0] = v[0] << s;
    let mut un = vec![0u32; m + 1];
    un[m] = if s == 0 { 0 } else { u[m - 1] >> (32 - s) };
    for i in (1..m).rev() {
        un[i] = if s == 0 {
            u[i]
        } else {
            (u[i] << s) | (u[i - 1] >> (32 - s))
        };
    }
    un[0] = u[0] << s;

    let mut q = vec![0u32; m - n + 1];
    let b: u64 = 1 << 32;
    for j in (0..=(m - n)).rev() {
        let num = ((un[j + n] as u64) << 32) | un[j + n - 1] as u64;
        let mut qhat = num / vn[n - 1] as u64;
        let mut rhat = num % vn[n - 1] as u64;
        while qhat >= b
            || (qhat as u128) * (vn[n - 2] as u128) > ((rhat as u128) << 32) + un[j + n - 2] as u128
        {
            qhat -= 1;
            rhat += vn[n - 1] as u64;
            if rhat >= b {
                break;
            }
        }
        // Multiply and subtract.
        let mut k: i64 = 0;
        for i in 0..n {
            let p = qhat * vn[i] as u64;
            let t = un[i + j] as i64 - k - (p & 0xFFFF_FFFF) as i64;
            un[i + j] = t as u32;
            k = (p >> 32) as i64 - (t >> 32);
        }
        let t = un[j + n] as i64 - k;
        un[j + n] = t as u32;
        if t < 0 {
            // Add back.
            qhat -= 1;
            let mut c: u64 = 0;
            for i in 0..n {
                let t2 = un[i + j] as u64 + vn[i] as u64 + c;
                un[i + j] = t2 as u32;
                c = t2 >> 32;
            }
            un[j + n] = un[j + n].wrapping_add(c as u32);
        }
        q[j] = qhat as u32;
    }
    let mut r = vec![0u32; n];
    for i in 0..n {
        r[i] = if s == 0 {
            un[i]
        } else {
            (un[i] >> s) | (un[i + 1] << (32 - s))
        };
    }
    trim(&mut q);
    trim(&mut r);
    (BigUint { limbs: q }, BigUint { limbs: r })
}

/// Signed arbitrary-precision integer. Zero is never negative.
#[derive(Clone, Debug, PartialEq, Eq, Hash, Default)]
pub struct BigInt {
    neg: bool,
    mag: BigUint,
}

impl BigInt {
    pub fn new(neg: bool, mag: BigUint) -> Self {
        let neg = neg && !mag.is_zero();
        BigInt { neg, mag }
    }

    pub fn from_i64(v: i64) -> Self {
        BigInt::new(v < 0, BigUint::from_u64(v.unsigned_abs()))
    }

    pub fn from_i128(v: i128) -> Self {
        BigInt::new(v < 0, BigUint::from_u128(v.unsigned_abs()))
    }

    pub fn is_neg(&self) -> bool {
        self.neg
    }

    pub fn mag(&self) -> &BigUint {
        &self.mag
    }

    pub fn is_zero(&self) -> bool {
        self.mag.is_zero()
    }

    pub fn to_i64(&self) -> Option<i64> {
        let m = self.mag.to_u64()?;
        if self.neg {
            if m <= 1u64 << 63 {
                Some((m as i128).wrapping_neg() as i64)
            } else {
                None
            }
        } else if m <= i64::MAX as u64 {
            Some(m as i64)
        } else {
            None
        }
    }

    pub fn neg(&self) -> Self {
        BigInt::new(!self.neg, self.mag.clone())
    }

    pub fn abs(&self) -> Self {
        BigInt::new(false, self.mag.clone())
    }

    pub fn add(&self, o: &Self) -> Self {
        if self.neg == o.neg {
            return BigInt::new(self.neg, self.mag.add(&o.mag));
        }
        match self.mag.cmp_mag(&o.mag) {
            Ordering::Equal => BigInt::default(),
            Ordering::Greater => BigInt::new(self.neg, self.mag.sub(&o.mag)),
            Ordering::Less => BigInt::new(o.neg, o.mag.sub(&self.mag)),
        }
    }

    pub fn sub(&self, o: &Self) -> Self {
        self.add(&o.neg())
    }

    pub fn mul(&self, o: &Self) -> Self {
        BigInt::new(self.neg != o.neg, self.mag.mul(&o.mag))
    }

    /// Truncating division (quotient rounds toward zero; remainder has the sign of `self`).
    pub fn divrem_trunc(&self, o: &Self) -> (Self, Self) {
        let (q, r) = self.mag.divrem(&o.mag);
        (BigInt::new(self.neg != o.neg, q), BigInt::new(self.neg, r))
    }

    pub fn cmp(&self, o: &Self) -> Ordering {
        match (self.neg, o.neg) {
            (false, true) => Ordering::Greater,
            (true, false) => Ordering::Less,
            (false, false) => self.mag.cmp_mag(&o.mag),
            (true, true) => o.mag.cmp_mag(&self.mag),
        }
    }

    pub fn to_f64(&self) -> f64 {
        let f = self.mag.to_f64();
        if self.neg {
            -f
        } else {
            f
        }
    }

    pub fn to_decimal(&self) -> String {
        if self.neg {
            format!("-{}", self.mag.to_decimal())
        } else {
            self.mag.to_decimal()
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn big(s: &str) -> BigUint {
        BigUint::parse_decimal(s).unwrap()
    }

    #[test]
    fn roundtrip_decimal() {
        for s in [
            "0",
            "1",
            "4294967296",
            "18446744073709551616",
            "123456789012345678901234567890",
        ] {
            assert_eq!(big(s).to_decimal(), s);
        }
    }

    #[test]
    fn arithmetic() {
        let a = big("123456789012345678901234567890");
        let b = big("987654321098765432109876543210");
        assert_eq!(a.add(&b).to_decimal(), "1111111110111111111011111111100");
        assert_eq!(b.sub(&a).to_decimal(), "864197532086419753208641975320");
        assert_eq!(
            a.mul(&b).to_decimal(),
            "121932631137021795226185032733622923332237463801111263526900"
        );
    }

    #[test]
    fn division_matches_multiplication() {
        let a = big("121932631137021795226185032733622923332237463801111263526907");
        let b = big("987654321098765432109876543210");
        let (q, r) = a.divrem(&b);
        assert_eq!(q.to_decimal(), "123456789012345678901234567890");
        assert_eq!(r.to_decimal(), "7");
        // Stress: many shapes.
        let mut x = big("1");
        for i in 1..60u32 {
            x = x.mul_small(1_000_003).add_small(i);
            let d = big("4294967297").pow(i % 5 + 1).add_small(i);
            let (q, r) = x.divrem(&d);
            assert!(r.cmp_mag(&d) == Ordering::Less);
            assert_eq!(q.mul(&d).add(&r), x);
        }
    }

    #[test]
    fn roots_and_shifts() {
        assert_eq!(big("1000000").nth_root_floor(2).to_decimal(), "1000");
        assert_eq!(big("999999").nth_root_floor(2).to_decimal(), "999");
        assert_eq!(big("27").nth_root_floor(3).to_decimal(), "3");
        assert_eq!(big("1").shl_bits(100).shr_bits(99).to_decimal(), "2");
    }
}
