"""Exact fractions."""

import _specs
import math

__all__ = ["Fraction"]


def _read(text):
    s = text.strip()
    sign = 1
    if s[:1] in ("+", "-"):
        sign = -1 if s[0] == "-" else 1
        s = s[1:]
    top, slash, bottom = s.partition("/")
    if slash:
        top, bottom = top.rstrip(), bottom.lstrip()
        if not _is_number(top) or not _is_number(bottom):
            return None
        return sign * int(top), int(bottom)
    s, e, power = s.replace("E", "e").partition("e")
    if e:
        if not _is_number(power.removeprefix("-").removeprefix("+")):
            return None
        power = int(power)
    else:
        power = 0
    whole, point, more = s.partition(".")
    if (whole or not more) and not _is_number(whole) \
            or more and not _is_number(more):
        return None
    more = more.replace("_", "")
    top = sign * int((whole or "0") + more)
    power -= len(more)
    if power >= 0:
        return top * 10 ** power, 1
    return top, 10 ** -power


def _is_number(s):
    return all(part.isdigit() for part in s.split("_"))


# Two whole numbers without a common factor, below above 0.
def _exact(top, bottom):
    x = object.__new__(Fraction)
    x._numerator = top
    x._denominator = bottom
    return x


def _reduced(top, bottom):
    g = math.gcd(top, bottom)
    if bottom < 0:
        g = -g
    return _exact(top // g, bottom // g)


def _formatted(top, bottom, spec):
    """top / bottom as format() shows it, or None for a wrong spec."""
    how = _specs.read(spec, "eEfFgG%")
    if how is None:
        return None
    if how.zeros and not how.width:
        # "0" is a width.
        how.zeros = False
    minus = top < 0
    top = abs(top)
    if not how.kind:
        if how.zeros or how.no_minus_zero or how.places is not None:
            return None
        whole = str(top)
        rest = ""
        if bottom > 1 or how.point:
            rest = "/" + (f"{bottom:{how.group}}" if how.group
                          else str(bottom))
    elif how.zeros and how.align:
        return None
    else:
        whole, rest = _digits(top, bottom, how)
        if how.no_minus_zero and not (whole + rest).strip("0.%"):
            minus = False
    sign = "-" if minus else "" if how.sign == "-" else how.sign
    return _specs.put_together(how, sign, whole, rest)


def _digits(top, bottom, how):
    """The digits before the point and what comes after them."""
    kind = how.kind
    places = 6 if how.places is None else how.places
    low = kind.lower()
    e = None
    if low == "f" or kind == "%":
        n = _nearest(top * 10 ** (places + 2 if kind == "%" else places),
                     bottom)
    else:
        size = max(places, 1) if low == "g" else places + 1
        n, e = _rounded(top, bottom, size)
        # e is the exponent of the first digit.
        if low == "e" or e >= size or e < -4:
            places = size - 1
        else:
            places = size - 1 - e
            e = None
    text = str(n).rjust(places + 1, "0")
    whole = text[:len(text) - places]
    part = text[len(text) - places:]
    if low == "g" and not how.point:
        part = part.rstrip("0")
    rest = "." + part if part or how.point else ""
    if e is not None:
        rest += ("E" if kind in "EG" else "e") + ("-" if e < 0 else "+") + \
            str(abs(e)).rjust(2, "0")
    return whole, rest + "%" if kind == "%" else rest


def _nearest(top, bottom):
    """The nearest whole number; of two equally near ones the even one."""
    n, rest = divmod(top, bottom)
    if 2 * rest + (n & 1) > bottom:
        n += 1
    return n


def _rounded(top, bottom, size):
    """That many digits, and the exponent of the first one."""
    if not top:
        return 0, 0
    e = len(str(top)) - len(str(bottom))
    if top * 10 ** max(-e, 0) < bottom * 10 ** max(e, 0):
        e -= 1
    drop = e - size + 1
    n = _nearest(top * 10 ** max(-drop, 0), bottom * 10 ** max(drop, 0))
    if n == 10 ** size:
        n //= 10
        e += 1
    return n, e


class Fraction:
    __slots__ = ("_numerator", "_denominator")

    def __new__(cls, numerator=0, denominator=None):
        self = object.__new__(cls)
        top = numerator
        if denominator is None:
            if type(top) is int:
                bottom = 1
            elif isinstance(top, (int, Fraction)):
                top, bottom = top.numerator, top.denominator
            elif isinstance(top, str):
                found = _read(top)
                if found is None:
                    raise ValueError(
                        f"Invalid literal for Fraction: {numerator!r}")
                top, bottom = found
            elif hasattr(top, "as_integer_ratio"):
                top, bottom = top.as_integer_ratio()
            elif hasattr(top, "numerator") and hasattr(top, "denominator"):
                top, bottom = top.numerator, top.denominator
            else:
                raise TypeError("argument should be a string or a "
                                "Rational instance")
        elif isinstance(top, (int, Fraction)) and \
                isinstance(denominator, (int, Fraction)):
            top, bottom = (top.numerator * denominator.denominator,
                           denominator.numerator * top.denominator)
        else:
            raise TypeError("both arguments should be Rational instances")
        if bottom == 0:
            raise ZeroDivisionError(f"Fraction({top}, 0)")
        g = math.gcd(top, bottom)
        if bottom < 0:
            g = -g
        self._numerator = top // g
        self._denominator = bottom // g
        return self

    numerator = property(lambda self: self._numerator)
    denominator = property(lambda self: self._denominator)

    @classmethod
    def from_float(cls, f):
        if not isinstance(f, (int, float)):
            raise TypeError(f"{cls.__name__}.from_float() only takes floats, "
                            f"not {f!r} ({type(f).__name__})")
        return cls(*f.as_integer_ratio())

    @classmethod
    def from_decimal(cls, dec):
        return cls(*dec.as_integer_ratio())

    def is_integer(self):
        return self._denominator == 1

    def as_integer_ratio(self):
        return self._numerator, self._denominator

    def limit_denominator(self, max_denominator=1000000):
        if max_denominator < 1:
            raise ValueError("max_denominator should be at least 1")
        if self._denominator <= max_denominator:
            return Fraction(self)
        p0, q0, p1, q1 = 0, 1, 1, 0
        n, d = self._numerator, self._denominator
        while True:
            a = n // d
            q2 = q0 + a * q1
            if q2 > max_denominator:
                break
            p0, q0, p1, q1 = p1, q1, p0 + a * p1, q2
            n, d = d, n - a * d
        k = (max_denominator - q0) // q1
        if 2 * d * (q0 + k * q1) <= self._denominator:
            return _exact(p1, q1)
        return _exact(p0 + k * p1, q0 + k * q1)

    def __repr__(self):
        return (f"{self.__class__.__name__}({self._numerator}, "
                f"{self._denominator})")

    def __str__(self):
        if self._denominator == 1:
            return str(self._numerator)
        return f"{self._numerator}/{self._denominator}"

    def __format__(self, format_spec, /):
        if not format_spec:
            return str(self)
        found = _formatted(self._numerator, self._denominator, format_spec)
        if found is None:
            raise ValueError(
                f"Invalid format specifier {format_spec!r} for object of "
                f"type {type(self).__name__!r}")
        return found

    def _add(self, other, sign=1):
        a, b = self._numerator, self._denominator
        c, d = other.numerator * sign, other.denominator
        if b == d:
            return _reduced(a + c, b)
        return _reduced(a * d + c * b, b * d)

    def __add__(self, other):
        if isinstance(other, (int, Fraction)):
            return self._add(other)
        if isinstance(other, (float, complex)):
            return float(self) + other
        return NotImplemented

    __radd__ = __add__

    def __sub__(self, other):
        if isinstance(other, (int, Fraction)):
            return self._add(other, -1)
        if isinstance(other, (float, complex)):
            return float(self) - other
        return NotImplemented

    def __rsub__(self, other):
        if isinstance(other, int):
            return (-self)._add(other)
        if isinstance(other, (float, complex)):
            return other - float(self)
        return NotImplemented

    def __mul__(self, other):
        if isinstance(other, (int, Fraction)):
            return _reduced(self._numerator * other.numerator,
                            self._denominator * other.denominator)
        if isinstance(other, (float, complex)):
            return float(self) * other
        return NotImplemented

    __rmul__ = __mul__

    def _divide(self, a, b, c, d):
        if c == 0:
            raise ZeroDivisionError(f"Fraction({a * d}, 0)")
        return _reduced(a * d, b * c)

    def __truediv__(self, other):
        if isinstance(other, (int, Fraction)):
            return self._divide(self._numerator, self._denominator,
                                other.numerator, other.denominator)
        if isinstance(other, (float, complex)):
            return float(self) / other
        return NotImplemented

    def __rtruediv__(self, other):
        if isinstance(other, int):
            return self._divide(other, 1, self._numerator, self._denominator)
        if isinstance(other, (float, complex)):
            return other / float(self)
        return NotImplemented

    def __floordiv__(self, other):
        if isinstance(other, (int, Fraction)):
            return (self._numerator * other.denominator
                    // (self._denominator * other.numerator))
        if isinstance(other, float):
            return float(self) // other
        return NotImplemented

    def __rfloordiv__(self, other):
        if isinstance(other, int):
            return other * self._denominator // self._numerator
        if isinstance(other, float):
            return other // float(self)
        return NotImplemented

    def __mod__(self, other):
        if isinstance(other, (int, Fraction)):
            return self - other * (self // other)
        if isinstance(other, float):
            return float(self) % other
        return NotImplemented

    def __rmod__(self, other):
        if isinstance(other, int):
            return other - self * (other // self)
        if isinstance(other, float):
            return other % float(self)
        return NotImplemented

    def __divmod__(self, other):
        if isinstance(other, (int, float, Fraction)):
            return self // other, self % other
        return NotImplemented

    def __rdivmod__(self, other):
        if isinstance(other, (int, float)):
            return other // self, other % self
        return NotImplemented

    def __pow__(self, other):
        if isinstance(other, (int, Fraction)):
            if other.denominator == 1:
                n = other.numerator
                a, b = self._numerator, self._denominator
                if n < 0:
                    if a == 0:
                        raise ZeroDivisionError(f"Fraction({b ** -n}, 0)")
                    a, b, n = b, a, -n
                    if b < 0:
                        a, b = -a, -b
                return _exact(a ** n, b ** n)
            return float(self) ** float(other)
        if isinstance(other, (float, complex)):
            return float(self) ** other
        return NotImplemented

    def __rpow__(self, other):
        if self._denominator == 1 and self._numerator >= 0:
            return other ** self._numerator
        if isinstance(other, int):
            return Fraction(other) ** self
        return other ** float(self)

    def __neg__(self):
        return _exact(-self._numerator, self._denominator)

    def __pos__(self):
        return _exact(self._numerator, self._denominator)

    def __abs__(self):
        return _exact(abs(self._numerator), self._denominator)

    def __bool__(self):
        return self._numerator != 0

    def __int__(self):
        if self._numerator < 0:
            return -(-self._numerator // self._denominator)
        return self._numerator // self._denominator

    __trunc__ = __int__

    def __float__(self):
        return self._numerator / self._denominator

    def __complex__(self):
        return complex(float(self))

    def __floor__(self):
        return self._numerator // self._denominator

    def __ceil__(self):
        return -(-self._numerator // self._denominator)

    def __round__(self, ndigits=None):
        if ndigits is None:
            q, r = divmod(self._numerator, self._denominator)
            r *= 2
            if r > self._denominator or r == self._denominator and q % 2:
                q += 1
            return q
        shift = 10 ** abs(ndigits)
        if ndigits > 0:
            return Fraction(round(self * shift), shift)
        return Fraction(round(self / shift) * shift)

    def __hash__(self):
        if self._denominator == 1:
            return hash(self._numerator)
        modulus = 2305843009213693951
        try:
            h = hash(hash(abs(self._numerator))
                     * pow(self._denominator, -1, modulus))
        except ValueError:
            h = 314159
        h = h if self._numerator >= 0 else -h
        return -2 if h == -1 else h

    def __eq__(self, other):
        if isinstance(other, (int, Fraction)):
            return (self._numerator == other.numerator
                    and self._denominator == other.denominator)
        if isinstance(other, float):
            if math.isnan(other) or math.isinf(other):
                return other == 0.0
            return self == Fraction(*other.as_integer_ratio())
        return NotImplemented

    def _compare(self, other):
        if isinstance(other, float):
            if math.isnan(other) or math.isinf(other):
                return -other
            other = Fraction(*other.as_integer_ratio())
        elif not isinstance(other, (int, Fraction)):
            return None
        return (self._numerator * other.denominator
                - other.numerator * self._denominator)

    def __lt__(self, other):
        x = self._compare(other)
        return NotImplemented if x is None else x < 0

    def __le__(self, other):
        x = self._compare(other)
        return NotImplemented if x is None else x <= 0

    def __gt__(self, other):
        x = self._compare(other)
        return NotImplemented if x is None else x > 0

    def __ge__(self, other):
        x = self._compare(other)
        return NotImplemented if x is None else x >= 0

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self
