"""Numbers with as many decimal digits as one wants, for money and the like:
0.1 is exactly 0.1. After the General Decimal Arithmetic Specification."""

__all__ = [
    "Decimal", "Context", "DecimalTuple", "DefaultContext", "BasicContext",
    "ExtendedContext", "DecimalException", "Clamped", "InvalidOperation",
    "DivisionByZero", "Inexact", "Rounded", "Subnormal", "Overflow",
    "Underflow", "FloatOperation", "DivisionImpossible", "InvalidContext",
    "ConversionSyntax", "DivisionUndefined", "ROUND_DOWN", "ROUND_HALF_UP",
    "ROUND_HALF_EVEN", "ROUND_CEILING", "ROUND_FLOOR", "ROUND_UP",
    "ROUND_HALF_DOWN", "ROUND_05UP", "setcontext", "getcontext",
    "localcontext", "MAX_PREC", "MAX_EMAX", "MIN_EMIN", "MIN_ETINY",
    "HAVE_THREADS", "HAVE_CONTEXTVAR",
]

__version__ = "1.70"
__libmpdec_version__ = "2.5.1"

ROUND_DOWN = "ROUND_DOWN"
ROUND_HALF_UP = "ROUND_HALF_UP"
ROUND_HALF_EVEN = "ROUND_HALF_EVEN"
ROUND_CEILING = "ROUND_CEILING"
ROUND_FLOOR = "ROUND_FLOOR"
ROUND_UP = "ROUND_UP"
ROUND_HALF_DOWN = "ROUND_HALF_DOWN"
ROUND_05UP = "ROUND_05UP"

HAVE_THREADS = True
HAVE_CONTEXTVAR = True
MAX_PREC = 999999999999999999
MAX_EMAX = 999999999999999999
MIN_EMIN = -999999999999999999
MIN_ETINY = MIN_EMIN - (MAX_PREC - 1)


# ---------------------------------------------------------------- what can happen

class DecimalException(ArithmeticError):
    pass


class Clamped(DecimalException):
    pass


class InvalidOperation(DecimalException):
    pass


class ConversionSyntax(InvalidOperation):
    pass


class DivisionByZero(DecimalException, ZeroDivisionError):
    pass


class DivisionImpossible(InvalidOperation):
    pass


class DivisionUndefined(InvalidOperation, ZeroDivisionError):
    pass


class Inexact(DecimalException):
    pass


class InvalidContext(InvalidOperation):
    pass


class Rounded(DecimalException):
    pass


class Subnormal(DecimalException):
    pass


class Overflow(Inexact, Rounded):
    pass


class Underflow(Inexact, Rounded, Subnormal):
    pass


class FloatOperation(DecimalException, TypeError):
    pass


# One bit for each; those from _SYNTAX on are kinds of _INVALID, and count
# as it.
_INVALID = 1
_FLOAT = 2
_BY_ZERO = 4
_OVERFLOW = 8
_UNDERFLOW = 16
_SUBNORMAL = 32
_INEXACT = 64
_ROUNDED = 128
_CLAMPED = 256
_SYNTAX = 512
_IMPOSSIBLE = 1024
_UNDEFINED = 2048
_CONTEXT = 4096
_ANY_INVALID = _INVALID | _SYNTAX | _IMPOSSIBLE | _UNDEFINED | _CONTEXT
_SIGNALS = ((_INVALID, InvalidOperation), (_FLOAT, FloatOperation),
            (_BY_ZERO, DivisionByZero), (_OVERFLOW, Overflow),
            (_UNDERFLOW, Underflow), (_SUBNORMAL, Subnormal),
            (_INEXACT, Inexact), (_ROUNDED, Rounded), (_CLAMPED, Clamped))
_REASONS = ((_SYNTAX, ConversionSyntax), (_IMPOSSIBLE, DivisionImpossible),
            (_UNDEFINED, DivisionUndefined), (_CONTEXT, InvalidContext))


def _bit_of(signal):
    if signal is InvalidOperation:
        return _ANY_INVALID
    for bit, x in _SIGNALS:
        if x is signal:
            return bit
    raise KeyError("invalid error flag")


def _tell(ctx, bits):
    """Notes what has happened, and raises an exception if the context says
    so."""
    ctx._flags |= bits
    trapped = bits & ctx._traps
    if trapped:
        listed = [x for bit, x in _REASONS if trapped & bit]
        if listed:
            listed += [x for bit, x in _SIGNALS if trapped & bit]
            raise InvalidOperation(listed)
        listed = [x for bit, x in _SIGNALS if trapped & bit]
        raise listed[0](listed)


# ---------------------------------------------------------------- whole numbers

_TENS = [10 ** i for i in range(80)]


def _ten(n):
    return _TENS[n] if n < 80 else 10 ** n


def _size(n):
    """How many digits a number has; 1 for 0."""
    if n < 10:
        return 1
    found = n.bit_length() * 30103 // 100000
    while _ten(found) <= n:
        found += 1
    while _ten(found - 1) > n:
        found -= 1
    return found


def _digits(n):
    """The digits as a text, also of numbers for which str() refuses."""
    size = _size(n)
    if size < 4000:
        return str(n)
    half = size // 2
    a, b = divmod(n, _ten(half))
    return _digits(a) + _digits(b).rjust(half, "0")


def _number(text):
    if len(text) < 4000:
        return int(text)
    half = len(text) // 2
    return _number(text[:-half]) * _ten(half) + _number(text[-half:])


def _rounded(s, n, drop, rounding):
    """n without its last digits, and whether they were something."""
    if drop <= 0:
        return n, False
    if drop > 80 and drop > _size(n) + 1:
        # Only whether there is something is of interest.
        n = 1 if n else 0
        drop = 2
    unit = _ten(drop)
    n, rest = divmod(n, unit)
    if not rest:
        return n, False
    if rounding == ROUND_HALF_EVEN:
        rest *= 2
        up = rest > unit or rest == unit and n & 1
    elif rounding == ROUND_HALF_UP:
        up = rest * 2 >= unit
    elif rounding == ROUND_DOWN:
        up = False
    elif rounding == ROUND_HALF_DOWN:
        up = rest * 2 > unit
    elif rounding == ROUND_UP:
        up = True
    elif rounding == ROUND_CEILING:
        up = not s
    elif rounding == ROUND_FLOOR:
        up = s
    else:
        up = n % 5 == 0
    return n + 1 if up else n, True


# ---------------------------------------------------------------- numbers that are too long

def _new(s, n, e):
    x = object.__new__(Decimal)
    x._s = s
    x._n = n
    x._e = e
    x._k = 0
    return x


def _other_kind(k, s=0, n=0):
    """An infinite number (1), no number (2), or one that tells so at once
    (3)."""
    x = object.__new__(Decimal)
    x._s = s
    x._n = n
    x._e = 0
    x._k = k
    return x


def _invalid(ctx, why=_INVALID):
    _tell(ctx, why)
    return _other_kind(2)


def _fixed(s, n, e, ctx, bits=0):
    """The number as the context wants it. The bits have happened before."""
    if n < ctx._limit and -99999 < e < 99999 and ctx._wide:
        if bits:
            _tell(ctx, bits)
        return _new(s, n, e)
    prec = ctx.prec
    top = ctx.Emax
    tiny = ctx.Emin - prec + 1
    if not n:
        most = top - prec + 1 if ctx.clamp else top
        if e < tiny or e > most:
            e = tiny if e < tiny else most
            bits |= _CLAMPED
        if bits:
            _tell(ctx, bits)
        return _new(s, 0, e)
    size = _size(n)
    first = size + e - 1
    if first > top:
        return _too_large(s, ctx)
    least = e
    if size > prec:
        least = e + size - prec
    small = first < ctx.Emin
    if small:
        bits |= _SUBNORMAL
        if least < tiny:
            least = tiny
    if least > e:
        n, changed = _rounded(s, n, least - e, ctx.rounding)
        bits |= _ROUNDED
        if changed:
            bits |= _INEXACT
            if small:
                bits |= _UNDERFLOW
        e = least
        if n >= ctx._limit:
            n //= 10
            e += 1
            if n and _size(n) + e - 1 > top:
                return _too_large(s, ctx)
        if not n:
            bits |= _CLAMPED
    if ctx.clamp and n:
        most = top - prec + 1
        if e > most:
            n *= _ten(e - most)
            e = most
            bits |= _CLAMPED
    if bits:
        _tell(ctx, bits)
    return _new(s, n, e)


def _too_large(s, ctx, rounding=None):
    _tell(ctx, _OVERFLOW | _INEXACT | _ROUNDED)
    rounding = rounding or ctx.rounding
    if (rounding in (ROUND_HALF_EVEN, ROUND_HALF_UP, ROUND_HALF_DOWN,
                     ROUND_UP) or
            rounding == ROUND_CEILING and not s or
            rounding == ROUND_FLOOR and s):
        return _other_kind(1, s)
    return _new(s, ctx._limit - 1, ctx.Emax - ctx.prec + 1)


def _fixed_nan(x, ctx):
    """No number: with as many digits as the context allows."""
    most = ctx.prec - ctx.clamp
    n = x._n
    if n and _size(n) > most:
        n %= _ten(most)
    return _other_kind(2, x._s, n)


def _nan_of(ctx, *numbers):
    """The answer when one of them is no number, else None."""
    for x in numbers:
        if x._k == 3:
            _tell(ctx, _INVALID)
            return _fixed_nan(x, ctx)
    for x in numbers:
        if x._k == 2:
            return _fixed_nan(x, ctx)
    return None


def _taken(x):
    """A number for an operation, or None."""
    if isinstance(x, Decimal):
        return x
    if isinstance(x, int):
        return _new(1, -int(x), 0) if x < 0 else _new(0, int(x), 0)
    return None


def _given(context):
    if context is None:
        return _current
    if not isinstance(context, Context):
        raise TypeError("optional argument must be a context")
    return context


def _wanted(x):
    found = _taken(x)
    if found is None:
        raise TypeError("conversion from " + type(x).__name__ +
                        " to Decimal is not supported")
    return found


# ---------------------------------------------------------------- arithmetic

def _plus(a, b, ctx, minus=0):
    """a + b, or a - b."""
    sign = b._s ^ minus
    if a._k or b._k:
        found = _nan_of(ctx, a, b)
        if found is not None:
            return found
        if a._k:
            if b._k and a._s != sign:
                return _invalid(ctx)
            return _other_kind(1, a._s)
        return _other_kind(1, sign)
    x = a._n
    y = b._n
    e = a._e
    far = e - b._e
    if far:
        if far > 60 or far < -60:
            x, y, e = _aligned(a, b, ctx.prec)
        elif far > 0:
            x *= _TENS[far]
            e = b._e
        else:
            y *= _TENS[-far]
    if a._s == sign:
        return _fixed(sign, x + y, e, ctx)
    if x > y:
        return _fixed(a._s, x - y, e, ctx)
    if y > x:
        return _fixed(sign, y - x, e, ctx)
    return _fixed(1 if ctx.rounding == ROUND_FLOOR else 0, 0, e, ctx)


def _aligned(a, b, prec):
    """The digits of both with the same exponent. A number that is far too
    small to change the result only says that it is there."""
    x = a._n
    y = b._n
    if not x or not y:
        e = min(a._e, b._e)
        if x:
            most = _size(x) + a._e - prec - 2
            e = max(e, min(most, a._e))
            return x * _ten(a._e - e), 0, e
        if y:
            most = _size(y) + b._e - prec - 2
            e = max(e, min(most, b._e))
            return 0, y * _ten(b._e - e), e
        return 0, 0, e
    if a._e > b._e:
        y, x, e = _aligned_down(b, a, prec)
        return x, y, e
    return _aligned_down(a, b, prec)


def _aligned_down(low, high, prec):
    n = high._n
    e = high._e
    least = e + min(-1, _size(n) - prec - 2)
    if _size(low._n) + low._e - 1 < least:
        return 1, n * _ten(e - least), least
    return low._n, n * _ten(e - low._e), low._e


def _times(a, b, ctx):
    s = a._s ^ b._s
    if a._k or b._k:
        found = _nan_of(ctx, a, b)
        if found is not None:
            return found
        if not a._k and not a._n or not b._k and not b._n:
            return _invalid(ctx)
        return _other_kind(1, s)
    return _fixed(s, a._n * b._n, a._e + b._e, ctx)


def _over(a, b, ctx):
    s = a._s ^ b._s
    if a._k or b._k:
        found = _nan_of(ctx, a, b)
        if found is not None:
            return found
        if a._k:
            if b._k:
                return _invalid(ctx)
            return _other_kind(1, s)
        _tell(ctx, _CLAMPED)
        return _new(s, 0, ctx.Emin - ctx.prec + 1)
    x = a._n
    y = b._n
    if not y:
        if not x:
            return _invalid(ctx, _UNDEFINED)
        _tell(ctx, _BY_ZERO)
        return _other_kind(1, s)
    ideal = a._e - b._e
    if not x:
        return _fixed(s, 0, ideal, ctx)
    more = _size(y) - _size(x) + ctx.prec + 1
    e = ideal - more
    if more >= 0:
        q, rest = divmod(x * _ten(more), y)
    else:
        q, rest = divmod(x, y * _ten(-more))
    if rest:
        # A last digit that says that there is more.
        if q % 5 == 0:
            q += 1
    elif e < ideal:
        q, e = _shortened(q, e, ideal)
    return _fixed(s, q, e, ctx)


def _shortened(n, e, ideal):
    """Without zeros at the end, up to the exponent."""
    for step in (64, 16, 4, 1):
        unit = _ten(step)
        while e + step <= ideal:
            q, rest = divmod(n, unit)
            if rest:
                break
            n = q
            e += step
    return n, e


def _parts(a, b, ctx):
    """a // b and the digits and exponent of a % b for usual numbers, or None
    when the first one has more digits than the context allows."""
    e = min(a._e, b._e)
    if not a._n:
        return _new(a._s ^ b._s, 0, 0), 0, e
    far = _size(a._n) + a._e - _size(b._n) - b._e
    if far < -1:
        return _new(a._s ^ b._s, 0, 0), *_moved(a, e)
    if far > ctx.prec + 1:
        return None
    x = a._n
    y = b._n
    if a._e >= b._e:
        x *= _ten(a._e - b._e)
    else:
        y *= _ten(b._e - a._e)
    q, rest = divmod(x, y)
    if q >= ctx._limit:
        return None
    return _new(a._s ^ b._s, q, 0), rest, e


def _moved(a, e):
    """The digits of a with a lower exponent, if that is not too far."""
    if a._e - e < 100000:
        return a._n * _ten(a._e - e), e
    return a._n, a._e


def _quotient(a, b, ctx):
    if a._k or b._k:
        found = _nan_of(ctx, a, b)
        if found is not None:
            return found
        if a._k:
            if b._k:
                return _invalid(ctx)
            return _other_kind(1, a._s ^ b._s)
        return _new(a._s ^ b._s, 0, 0)
    if not b._n:
        if a._n:
            _tell(ctx, _BY_ZERO)
            return _other_kind(1, a._s ^ b._s)
        return _invalid(ctx, _UNDEFINED)
    found = _parts(a, b, ctx)
    if found is None:
        return _invalid(ctx, _IMPOSSIBLE)
    return found[0]


def _rest(a, b, ctx):
    if a._k or b._k:
        found = _nan_of(ctx, a, b)
        if found is not None:
            return found
        if a._k:
            return _invalid(ctx)
        return _fixed(a._s, a._n, a._e, ctx)
    if not b._n:
        if a._n:
            return _invalid(ctx)
        return _invalid(ctx, _UNDEFINED)
    found = _parts(a, b, ctx)
    if found is None:
        return _invalid(ctx, _IMPOSSIBLE)
    return _fixed(a._s, found[1], found[2], ctx)


def _both(a, b, ctx):
    if a._k or b._k:
        found = _nan_of(ctx, a, b)
        if found is not None:
            return found, found
        if a._k:
            if b._k:
                x = _invalid(ctx)
                return x, x
            _tell(ctx, _INVALID)
            return _other_kind(1, a._s ^ b._s), _other_kind(2)
        return _new(a._s ^ b._s, 0, 0), _fixed(a._s, a._n, a._e, ctx)
    if not b._n:
        if not a._n:
            x = _invalid(ctx, _UNDEFINED)
            return x, x
        _tell(ctx, _BY_ZERO | _INVALID)
        return _other_kind(1, a._s ^ b._s), _other_kind(2)
    found = _parts(a, b, ctx)
    if found is None:
        x = _invalid(ctx, _IMPOSSIBLE)
        return x, x
    return found[0], _fixed(a._s, found[1], found[2], ctx)


def _order(a, b):
    """-1, 0 or 1 for two numbers, none of which is no number."""
    if a._k or b._k:
        x = (-1 if a._s else 1) if a._k else 0
        y = (-1 if b._s else 1) if b._k else 0
        return (x > y) - (x < y)
    x = a._n
    y = b._n
    if not x or not y:
        if x:
            return -1 if a._s else 1
        if y:
            return 1 if b._s else -1
        return 0
    if a._s != b._s:
        return -1 if a._s else 1
    far = a._e - b._e
    if far:
        if far > 40 or far < -40:
            i = _size(x) + a._e
            j = _size(y) + b._e
            if i != j:
                return (1 if i > j else -1) * (-1 if a._s else 1)
        if far > 0:
            x *= _ten(far)
        else:
            y *= _ten(-far)
    found = (x > y) - (x < y)
    return -found if a._s else found


# ---------------------------------------------------------------- logarithms and powers
#
# With whole numbers that stand for a number times 2 ** bits.

_LOG_2 = [0, 0]
_LOG_10 = [0, 0]


def _series(x, y, bits):
    """2 atanh(x / y): the logarithm of (y + x) / (y - x)."""
    term = (x << bits + 1) // y
    square = x * x
    under = y * y
    total = term
    i = 1
    while term:
        term = term * square // under
        i += 2
        total += term // i
    return total


def _log_2(bits):
    if _LOG_2[0] < bits:
        n = bits + 32
        # log 2 = 18 atanh(1/26) - 2 atanh(1/4801) + 8 atanh(1/8749)
        _LOG_2[1] = (9 * _series(1, 26, n) - _series(1, 4801, n) +
                     4 * _series(1, 8749, n)) >> 16
        _LOG_2[0] = bits + 16
    return _LOG_2[1] >> _LOG_2[0] - bits


def _log_10(bits):
    if _LOG_10[0] < bits:
        n = bits + 16
        # 10 = 8 * 5 / 4
        _LOG_10[1] = 3 * _log_2(n) + _series(1, 9, n)
        _LOG_10[0] = n
    return _LOG_10[1] >> _LOG_10[0] - bits


def _log(n, e, bits):
    """The logarithm of n * 10 ** e times 2 ** bits."""
    more = bits + 40 + abs(e).bit_length()
    # n = m * 2 ** k with m near 1
    k = n.bit_length()
    if 3 * n < 1 << k + 1:
        k -= 1
    if k <= more:
        m = n << more - k
    else:
        m = n >> k - more
    one = 1 << more
    # Roots bring it nearer to 1.
    from math import isqrt
    roots = 0
    if more > 400:
        roots = min(isqrt(more) // 4, 40)
        more += roots
        m <<= roots
        one = 1 << more
        for i in range(roots):
            m = isqrt(m << more)
    x = m - one
    y = m + one
    ratio = (x << more) // y
    square = ratio * ratio >> more
    term = ratio
    total = term
    i = 1
    while term and term != -1:
        term = term * square >> more
        i += 2
        total += term // i
    total <<= roots + 1
    if k:
        total += k * _log_2(more)
    if e:
        total += e * _log_10(more)
    return total >> more - bits


def _exp(x, bits):
    """e ** (x / 2 ** bits) as (a number, how many bits are after its
    point)."""
    more = bits + 32
    x <<= 32
    k = x // _log_2(more)
    x -= k * _log_2(more)
    # Halves bring it nearer to 0.
    from math import isqrt
    halves = isqrt(more) // 2
    more += 2 * halves
    x <<= halves
    term = one = 1 << more
    total = one
    i = 1
    while True:
        term = (term * x >> more) // i
        if not term:
            break
        total += term
        i += 1
    for i in range(halves):
        total = total * total >> more
    return total, more - k


def _sure(how, prec):
    """The digits of how(p) = (n, bits), which is n / 2 ** bits with about p
    digits: as many as are needed to know how it is rounded. The last one says
    that there is more."""
    more = 0
    while True:
        n, e = _decimal_of(*how(prec + more), prec + more)
        unit = _ten(_size(n) - 1 - prec)
        rest = n // 10 % unit * 2
        near = rest % unit
        if 4 < near < unit - 4 or more > 500:
            return n, e
        more = 4 * more + 8


def _decimal_of(n, bits, prec):
    """n / 2 ** bits with that many digits and some more, and a last digit
    that says that there is more."""
    size = (n.bit_length() - bits) * 30103 // 100000
    e = size - prec - 3
    if e < 0:
        n *= _ten(-e)
    if bits >= 0:
        n >>= bits
    else:
        n <<= -bits
    if e > 0:
        n //= _ten(e)
    return n * 10 + 1, e - 1


def _exact_fixed(s, n, e, ctx):
    """Rounds as these functions do it: to the nearest."""
    old = ctx.rounding
    ctx.rounding = ROUND_HALF_EVEN
    try:
        return _fixed(s, n, e, ctx)
    finally:
        ctx.rounding = old


def _bits_for(prec):
    return prec * 10 // 3 + 24


def _filled(n, e, ctx):
    """An exact result with as many digits as the context has."""
    more = ctx.prec - _size(n)
    if more > 0:
        n *= _ten(more)
        e -= more
    return n, e


def _whole_power(a, n, ctx):
    """a ** n for a whole number n > 0, as (digits, exponent): exact when it
    is short, else with enough digits."""
    x = a._n
    prec = ctx.prec + 5 + len(str(n))
    e = a._e * n
    if _size(x) * n <= 4 * prec:
        return x ** n, e
    limit = _ten(prec)
    base = x
    down = 0
    found = 1
    shift = 0
    lost = False
    while True:
        if n & 1:
            found *= base
            shift += down
            if found >= limit:
                drop = _size(found) - prec
                found, rest = divmod(found, _ten(drop))
                shift += drop
                lost = lost or rest != 0
        n >>= 1
        if not n:
            break
        base *= base
        down *= 2
        if base >= limit:
            drop = _size(base) - prec
            base, rest = divmod(base, _ten(drop))
            down += drop
            lost = lost or rest != 0
    if lost:
        return found * 10 + 1, e + shift - 1
    return found, e + shift


def _power(a, b, ctx):
    if a._k or b._k:
        found = _nan_of(ctx, a, b)
        if found is not None:
            return found
    # b as a whole number p, or a fraction p / q.
    p = q = 0
    whole = b._k == 0
    if whole:
        p, e = _shortened(b._n, b._e, max(b._e, 0))
        if e < 0:
            whole = False
            from math import gcd
            q = gcd(p, _ten(-e))
            p, q = p // q, _ten(-e) // q
    s = 0
    if whole and a._s and (e == 0 and p & 1):
        s = 1
    if not a._k and not a._n:
        if not b._k and not b._n:
            return _invalid(ctx)
        return _other_kind(1, s) if b._s else _new(s, 0, 0)
    if a._s and not whole:
        return _invalid(ctx)
    if not b._k and not b._n:
        return _new(0, 1, 0)
    if b._k:
        way = _order(a, _new(0, 1, 0))
        if way:
            if way > 0 and not b._s or way < 0 and b._s:
                return _other_kind(1, 0)
            return _new(0, 0, 0)
        _tell(ctx, _INEXACT | _ROUNDED)
        return _new(0, *_filled(1, 0, ctx))
    if a._k:
        return _new(s, 0, 0) if b._s else _other_kind(1, s)
    x, e = _shortened(a._n, a._e, a._e + _size(a._n))
    if x == 1 and e == 0:
        return _power_of_one(a, b, whole, s, ctx)
    above = _order(_new(0, a._n, a._e), _new(0, 1, 0)) > 0
    grows = above == (b._s == 0)
    if _is_far(a, b, ctx.Emax if grows else ctx.Emin - ctx.prec + 1):
        if grows:
            return _too_large(s, ctx)
        return _fixed(s, 1, ctx.Emin - ctx.prec, ctx)
    if whole:
        n = p * _ten(b._e) if b._e > 0 else p
        size = abs(_size(a._n) + a._e)
        if n.bit_length() < 60 and (n < 100000 or size < 2):
            return _power_whole(a, n, b._s, s, ctx)
    return _power_other(a, b, p, q, s, grows, ctx)


def _is_far(a, b, limit):
    """Whether a ** b surely has a larger exponent than the limit, or a
    smaller one."""
    first = _size(a._n) + a._e - 1
    if first > 0:
        log = len(str(first)) - 1
    elif first < -1:
        log = len(str(-first - 1)) - 1
    else:
        near = _plus(_new(0, a._n, a._e), _new(1, 1, 0),
                     _wide_context(_size(a._n) + 5))
        log = _size(near._n) + near._e - (2 if first else 3)
    return len(str(abs(limit))) < log + _size(b._n) + b._e - 1


def _power_of_one(a, b, whole, s, ctx):
    """1 ** b, or 1.00 ** b, which has more zeros."""
    if not whole:
        _tell(ctx, _INEXACT | _ROUNDED)
        return _new(0, *_filled(1, 0, ctx))
    if b._s:
        return _new(s, 1, 0)
    n = min(int(b), ctx.prec)
    least = max(a._e * n, 1 - ctx.prec)
    if a._e * n < least:
        _tell(ctx, _ROUNDED)
    return _new(s, _ten(-least), least)


def _power_whole(a, n, negative, s, ctx):
    """First with some digits more, then with those of the context."""
    work = ctx.copy()
    work._traps = 0
    work._flags = 0
    work.prec = ctx.prec + len(str(n)) + 2
    work.rounding = ROUND_HALF_EVEN
    work.clamp = 0
    if negative:
        work.prec += 1
        a = _over(_new(0, 1, 0), _new(0, a._n, a._e), work)
    found = _fixed(s, *_whole_power(a, n, work), work)
    if found._k:
        return _too_large(s, ctx)
    return _fixed(s, found._n, found._e, ctx, work._flags & ~_OVERFLOW)


def _power_other(a, b, p, q, s, grows, ctx):
    prec = ctx.prec
    if q:
        found = _exact_power(a, b, p, q, ctx)
        if found is not None:
            return found
    first = _size(a._n) + a._e
    more = _bits_for(prec) + 24 + 4 * max(_size(b._n) + b._e, 0) + \
        abs(first).bit_length()
    log = _log(a._n, a._e, more)
    if b._e >= 0:
        x = log * b._n * _ten(b._e)
    else:
        x = log * b._n // _ten(-b._e)
    if b._s:
        x = -x
    far = (abs(log).bit_length() - more) * 30103 // 100000 + _size(b._n) + \
        b._e
    if far < -max(prec, _size(a._n)) - 23:
        return _fixed(s, *_filled(1, 0, ctx), ctx, _INEXACT | _ROUNDED)
    if abs(x) * _ten(prec + 3) >> more == 0:
        # So near to 1 that only the last digit knows.
        unit = _ten(prec + 1)
        return _fixed(s, unit + 1 if grows else unit - 1, -prec - 1, ctx)
    # e ** x far outside of what the context has.
    size = x * 30103 // 69315 >> more
    if size > ctx.Emax + 2:
        return _too_large(s, ctx)
    if size < ctx.Emin - 2 * prec - 2:
        return _fixed(s, 1, ctx.Emin - 4 * prec, ctx)

    def near(p):
        bits = more + _bits_for(p) - _bits_for(prec)
        x = _log(a._n, a._e, bits) * b._n
        x = x * _ten(b._e) if b._e >= 0 else x // _ten(-b._e)
        return _exp(-x if b._s else x, bits)

    return _fixed(s, *_sure(near, prec), ctx)


def _exact_power(a, b, p, q, ctx):
    """a ** (p / q) when a has an exact root, else None."""
    n, e = _shortened(a._n, a._e, a._e + _size(a._n))
    if e % q:
        return None
    if n > 1:
        if q > n.bit_length():
            return None
        root = _root(n, q)
        if root ** q != n:
            return None
        n = root
    found = _new(0, n, e // q)
    if p.bit_length() > 50:
        return None
    work = _wide_context(ctx.prec + len(str(p)) + 6)
    if b._s:
        found = _over(_new(0, 1, 0), found, work)
    n, e = _whole_power(found, p, work)
    if _size(n) < ctx.prec:
        n, e = _filled(n, e, ctx)
    return _fixed(0, n, e, ctx, _INEXACT | _ROUNDED)


def _root(n, q):
    """The whole part of the q-th root."""
    x = 1 << -(-n.bit_length() // q)
    while True:
        y = ((q - 1) * x + n // x ** (q - 1)) // q
        if y >= x:
            return x
        x = y


def _wide_context(prec):
    return Context(prec=prec, rounding=ROUND_HALF_EVEN, Emin=MIN_EMIN,
                   Emax=MAX_EMAX, capitals=1, clamp=0, flags=[], traps=[])


# ---------------------------------------------------------------- texts

def _read(text, ctx=None):
    """The number that a text shows, or None."""
    text = text.strip().replace("_", "")
    s = 0
    at = text[:1]
    if at in ("+", "-"):
        s = 1 if at == "-" else 0
        text = text[1:]
        at = text[:1]
    if at.isdecimal() or at == ".":
        front, sign, e = text.partition("e")
        if not sign:
            front, sign, e = text.partition("E")
        if sign:
            digits = e[1:] if e[:1] in ("+", "-") else e
            if not digits.isdecimal():
                return None
            e = int(e)
        else:
            e = 0
        whole, sign, part = front.partition(".")
        if whole and not whole.isdecimal() or part and not part.isdecimal():
            return None
        digits = whole + part
        if not digits:
            return None
        return _new(s, _number(digits), e - len(part))
    low = text.lower()
    if low in ("inf", "infinity"):
        return _other_kind(1, s)
    k = 2
    if low[:1] == "s":
        k = 3
        low = low[1:]
    if low[:3] == "nan":
        digits = low[3:]
        if not digits or digits.isdecimal():
            return _other_kind(k, s, int(digits) if digits else 0)
    return None


def _shown(x, capitals=1, engineering=False):
    sign = "-" if x._s else ""
    if x._k:
        if x._k == 1:
            return sign + "Infinity"
        return (sign + ("sNaN" if x._k == 3 else "NaN") +
                (_digits(x._n) if x._n else ""))
    digits = _digits(x._n)
    e = x._e
    left = e + len(digits)
    if e <= 0 and left > -6:
        point = left
    elif not engineering:
        point = 1
    elif not x._n:
        point = (left + 1) % 3 - 1
    else:
        point = (left - 1) % 3 + 1
    if point <= 0:
        text = "0." + "0" * -point + digits
    elif point >= len(digits):
        text = digits + "0" * (point - len(digits))
    else:
        text = digits[:point] + "." + digits[point:]
    if left != point:
        far = left - point
        text += ("E" if capitals else "e") + ("+" if far >= 0 else "") + \
            str(far)
    return sign + text


def _of_float(x):
    """The exact value of a float."""
    if x != x:
        return _other_kind(2, 1 if str(x)[0] == "-" else 0)
    if x in (float("inf"), float("-inf")):
        return _other_kind(1, 1 if x < 0 else 0)
    n, under = abs(x).as_integer_ratio()
    k = under.bit_length() - 1
    s = 1 if x < 0 or x == 0 and str(x)[0] == "-" else 0
    return _new(s, n * 5 ** k, -k)


class DecimalTuple(tuple):
    """A number as (sign, digits, exponent)."""

    __slots__ = ()
    _fields = ("sign", "digits", "exponent")
    __match_args__ = _fields

    def __new__(cls, sign, digits, exponent):
        return tuple.__new__(cls, (sign, digits, exponent))

    sign = property(lambda self: self[0])
    digits = property(lambda self: self[1])
    exponent = property(lambda self: self[2])

    def __repr__(self):
        return ("DecimalTuple(sign=" + repr(self[0]) + ", digits=" +
                repr(self[1]) + ", exponent=" + repr(self[2]) + ")")

    def _asdict(self):
        return dict(zip(self._fields, self))

    def _replace(self, **kwargs):
        return DecimalTuple(**dict(self._asdict(), **kwargs))


def _of_tuple(value):
    if len(value) != 3:
        raise ValueError("argument must be a sequence of length 3")
    s, digits, e = value
    if s not in (0, 1) or not isinstance(s, int):
        raise ValueError("sign must be an integer with the value 0 or 1")
    n = 0
    if e != "F":
        for x in digits:
            if not isinstance(x, int) or not 0 <= x <= 9:
                raise ValueError("coefficient must be a tuple of digits")
            n = n * 10 + x
    if isinstance(e, str):
        if e == "F":
            return _other_kind(1, s)
        if e in ("n", "N"):
            return _other_kind(3 if e == "N" else 2, s, n)
        raise ValueError("string argument in the third position must be "
                         "'F', 'n' or 'N'")
    if not isinstance(e, int):
        raise ValueError("exponent must be an integer")
    return _new(s, n, e)


# ---------------------------------------------------------------- the numbers

class Decimal:
    """A number with decimal digits: Decimal("0.10")."""

    # The sign (0 or 1), all digits as a whole number, the exponent of the
    # last digit, and the kind: 0 a usual number, 1 infinite, 2 no number, 3
    # no number that tells so at once.
    __slots__ = ("_s", "_n", "_e", "_k")
    __c_name__ = "decimal.Decimal"

    def __new__(cls, value="0", context=None):
        if context is not None:
            _given(context)
        if isinstance(value, str):
            found = _read(value)
            if found is None:
                found = _invalid(_given(context), _SYNTAX)
        elif isinstance(value, Decimal):
            found = value
            if cls is Decimal and type(value) is Decimal:
                return value
        elif isinstance(value, int):
            found = _taken(value)
        elif isinstance(value, float):
            _tell(_given(context), _FLOAT)
            found = _of_float(value)
        elif isinstance(value, (tuple, list)):
            found = _of_tuple(value)
        else:
            raise TypeError("conversion from " + type(value).__name__ +
                            " to Decimal is not supported")
        if cls is Decimal:
            return found
        x = object.__new__(cls)
        x._s = found._s
        x._n = found._n
        x._e = found._e
        x._k = found._k
        return x

    @classmethod
    def from_float(cls, f):
        if isinstance(f, int):
            found = _taken(f)
        elif isinstance(f, float):
            found = _of_float(f)
        else:
            raise TypeError("argument must be int or float")
        return found if cls is Decimal else cls(found)

    @classmethod
    def from_number(cls, number):
        if isinstance(number, (int, Decimal, float)):
            return cls(number)
        raise TypeError("Cannot convert " + repr(number) + " to Decimal")

    # ---------------------------------------------- as something else

    def __repr__(self):
        return "Decimal('" + _shown(self, _current.capitals) + "')"

    def __str__(self):
        return _shown(self, _current.capitals)

    def to_eng_string(self, context=None):
        return _shown(self, _given(context).capitals, True)

    def as_tuple(self):
        if self._k:
            digits = (0,) if self._k == 1 else ()
            if self._n:
                digits = tuple([int(x) for x in _digits(self._n)])
            return DecimalTuple(self._s, digits, " FnN"[self._k])
        return DecimalTuple(self._s, tuple([int(x) for x in
                                            _digits(self._n)]), self._e)

    def as_integer_ratio(self):
        if self._k:
            if self._k == 1:
                raise OverflowError("cannot convert Infinity to integer "
                                    "ratio")
            raise ValueError("cannot convert NaN to integer ratio")
        n = -self._n if self._s else self._n
        if self._e >= 0:
            return n * _ten(self._e), 1
        from math import gcd
        under = _ten(-self._e)
        same = gcd(n, under)
        return n // same, under // same

    def __int__(self):
        if self._k:
            if self._k == 1:
                raise OverflowError("cannot convert Infinity to integer")
            raise ValueError("cannot convert NaN to integer")
        if self._e >= 0:
            n = self._n * _ten(self._e)
        elif -self._e > _size(self._n):
            n = 0
        else:
            n = self._n // _ten(-self._e)
        return -n if self._s else n

    __trunc__ = __int__

    def __float__(self):
        if self._k == 3:
            raise ValueError("cannot convert signaling NaN to float")
        if self._k:
            return float(("-" if self._s else "") +
                         ("inf" if self._k == 1 else "nan"))
        return float(_shown(self))

    def __complex__(self):
        return complex(float(self))

    def __bool__(self):
        return self._k != 0 or self._n != 0

    def __hash__(self):
        if self._k:
            if self._k == 3:
                raise TypeError("Cannot hash a signaling NaN value")
            if self._k == 2:
                return object.__hash__(self)
            return -314159 if self._s else 314159
        # The same as for whole numbers and floats.
        prime = 2305843009213693951
        if self._e >= 0:
            found = self._n * pow(10, self._e, prime) % prime
        else:
            found = self._n * pow(2075258708292324556, -self._e, prime) % \
                prime
        if self._s:
            found = -found
        return -2 if found == -1 else found

    def __format__(self, spec, context=None):
        return _formatted(self, spec, _given(context))

    def __reduce__(self):
        return type(self), (_shown(self),)

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

    # ---------------------------------------------- comparing

    def __eq__(self, other):
        return _compared(self, other, "==")

    def __ne__(self, other):
        found = _compared(self, other, "==")
        return found if found is NotImplemented else not found

    def __lt__(self, other):
        return _compared(self, other, "<")

    def __le__(self, other):
        return _compared(self, other, "<=")

    def __gt__(self, other):
        return _compared(self, other, ">")

    def __ge__(self, other):
        return _compared(self, other, ">=")

    def compare(self, other, context=None):
        ctx = _given(context)
        other = _wanted(other)
        found = _nan_of(ctx, self, other)
        if found is not None:
            return found
        n = _order(self, other)
        return _new(1 if n < 0 else 0, abs(n), 0)

    def compare_signal(self, other, context=None):
        ctx = _given(context)
        other = _wanted(other)
        if self._k > 1 or other._k > 1:
            _tell(ctx, _INVALID)
        return self.compare(other, ctx)

    def compare_total(self, other, context=None):
        other = _wanted(other)
        n = _total(self, other)
        return _new(1 if n < 0 else 0, abs(n), 0)

    def compare_total_mag(self, other, context=None):
        return self.copy_abs().compare_total(_wanted(other).copy_abs())

    # ---------------------------------------------- arithmetic

    def __add__(self, other):
        other = other if type(other) is Decimal else _taken(other)
        if other is None:
            return NotImplemented
        return _plus(self, other, _current)

    def __radd__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _plus(other, self, _current)

    def __sub__(self, other):
        other = other if type(other) is Decimal else _taken(other)
        if other is None:
            return NotImplemented
        return _plus(self, other, _current, 1)

    def __rsub__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _plus(other, self, _current, 1)

    def __mul__(self, other):
        other = other if type(other) is Decimal else _taken(other)
        if other is None:
            return NotImplemented
        return _times(self, other, _current)

    def __rmul__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _times(other, self, _current)

    def __truediv__(self, other):
        other = other if type(other) is Decimal else _taken(other)
        if other is None:
            return NotImplemented
        return _over(self, other, _current)

    def __rtruediv__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _over(other, self, _current)

    def __floordiv__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _quotient(self, other, _current)

    def __rfloordiv__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _quotient(other, self, _current)

    def __mod__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _rest(self, other, _current)

    def __rmod__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _rest(other, self, _current)

    def __divmod__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _both(self, other, _current)

    def __rdivmod__(self, other):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _both(other, self, _current)

    def __pow__(self, other, modulo=None):
        other = _taken(other)
        if other is None:
            return NotImplemented
        if modulo is not None:
            modulo = _taken(modulo)
            if modulo is None:
                return NotImplemented
            return _power_modulo(self, other, modulo, _current)
        return _power(self, other, _current)

    def __rpow__(self, other, modulo=None):
        other = _taken(other)
        if other is None:
            return NotImplemented
        return _power(other, self, _current)

    def __neg__(self):
        return _signed(self, 1, _current)

    def __pos__(self):
        return _signed(self, 0, _current)

    def __abs__(self):
        return _signed(self, self._s, _current)

    # ---------------------------------------------- whole numbers

    def __round__(self, n=None):
        if n is not None:
            if not isinstance(n, int):
                raise TypeError("optional arg must be an integer")
            return self.quantize(_new(0, 1, -n))
        return self._whole(ROUND_HALF_EVEN)

    def __floor__(self):
        return self._whole(ROUND_FLOOR)

    def __ceil__(self):
        return self._whole(ROUND_CEILING)

    def _whole(self, rounding):
        if self._k:
            if self._k == 1:
                raise OverflowError("cannot convert Infinity to integer")
            raise ValueError("cannot convert NaN to integer")
        if self._e >= 0:
            return int(self)
        n = _rounded(self._s, self._n, -self._e, rounding)[0]
        return -n if self._s else n

    def quantize(self, exp, rounding=None, context=None):
        """Rounded to the last digit that the other number has."""
        ctx = _given(context)
        exp = _wanted(exp)
        rounding = _rounding_of(rounding, ctx)
        if self._k or exp._k:
            found = _nan_of(ctx, self, exp)
            if found is not None:
                return found
            if self._k and exp._k:
                return _other_kind(1, self._s)
            return _invalid(ctx)
        e = exp._e
        if not ctx.Emin - ctx.prec + 1 <= e <= ctx.Emax:
            return _invalid(ctx)
        n = self._n
        if not n:
            return _fixed(self._s, 0, e, ctx)
        first = _size(n) + self._e - 1
        if first > ctx.Emax or first - e + 1 > ctx.prec:
            return _invalid(ctx)
        if e <= self._e:
            n *= _ten(self._e - e)
            changed = False
            bits = 0
        else:
            n, changed = _rounded(self._s, n, e - self._e, rounding)
            bits = _ROUNDED | (_INEXACT if changed else 0)
        if n >= ctx._limit or n and _size(n) + e - 1 > ctx.Emax:
            return _invalid(ctx)
        return _fixed(self._s, n, e, ctx, bits)

    def to_integral_value(self, rounding=None, context=None):
        ctx = _given(context)
        rounding = _rounding_of(rounding, ctx)
        if self._k:
            found = _nan_of(ctx, self)
            return found if found is not None else self
        if self._e >= 0:
            return _new(self._s, self._n, self._e)
        return _new(self._s, _rounded(self._s, self._n, -self._e,
                                      rounding)[0], 0)

    to_integral = to_integral_value

    def to_integral_exact(self, rounding=None, context=None):
        ctx = _given(context)
        rounding = _rounding_of(rounding, ctx)
        if self._k:
            found = _nan_of(ctx, self)
            return found if found is not None else self
        if self._e >= 0:
            return _new(self._s, self._n, self._e)
        n, changed = _rounded(self._s, self._n, -self._e, rounding)
        if self._n:
            _tell(ctx, _ROUNDED | (_INEXACT if changed else 0))
        return _new(self._s, n, 0)

    # ---------------------------------------------- functions

    def sqrt(self, context=None):
        ctx = _given(context)
        if self._k:
            found = _nan_of(ctx, self)
            if found is not None:
                return found
            if not self._s:
                return _other_kind(1)
            return _invalid(ctx)
        if not self._n:
            return _fixed(self._s, 0, self._e >> 1, ctx)
        if self._s:
            return _invalid(ctx)
        from math import isqrt
        ideal = self._e >> 1
        n = self._n
        if self._e & 1:
            n *= 10
        # Enough digits for one more than the context has.
        more = max(ctx.prec + 1 - (_size(n) + 1) // 2, 0)
        n *= _ten(2 * more)
        root = isqrt(n)
        e = ideal - more
        if root * root == n:
            root, e = _shortened(root, e, ideal)
        else:
            root = root * 10 + 1
            e -= 1
        return _exact_fixed(0, root, e, ctx)

    def exp(self, context=None):
        ctx = _given(context)
        if self._k:
            found = _nan_of(ctx, self)
            if found is not None:
                return found
            return _new(0, 0, 0) if self._s else _other_kind(1)
        if not self._n:
            return _new(0, 1, 0)
        prec = ctx.prec
        first = _size(self._n) + self._e
        if first < -prec - 2:
            # So near to 1 that only the last digit knows.
            unit = _ten(prec + 1)
            return _exact_fixed(0, unit - 1 if self._s else unit + 1,
                                -prec - 1, ctx)
        if first > 20:
            if self._s:
                return _exact_fixed(0, 1, ctx.Emin - 4 * prec, ctx)
            return _too_large(0, ctx, ROUND_HALF_EVEN)
        more = _bits_for(prec) + 4 * max(first, 0)
        x = _in_bits(self, more)
        size = x * 30103 // 69315 >> more
        if size > ctx.Emax + 2:
            return _too_large(0, ctx, ROUND_HALF_EVEN)
        if size < ctx.Emin - 2 * prec:
            return _exact_fixed(0, 1, ctx.Emin - 4 * prec, ctx)

        def near(p):
            bits = _bits_for(p) + 4 * max(first, 0)
            return _exp(_in_bits(self, bits), bits)

        return _exact_fixed(0, *_sure(near, prec), ctx)

    def ln(self, context=None):
        ctx = _given(context)
        found = self._log_special(ctx)
        if found is not None:
            return found
        n, e = _shortened(self._n, self._e, self._e + _size(self._n))
        if n == 1 and e == 0:
            return _new(0, 0, 0)

        def near(p):
            bits = _log_bits(self, p)
            return abs(_log(self._n, self._e, bits)), bits

        return _exact_fixed(self._below_one(), *_sure(near, ctx.prec), ctx)

    def log10(self, context=None):
        ctx = _given(context)
        found = self._log_special(ctx)
        if found is not None:
            return found
        n, e = _shortened(self._n, self._e, self._e + _size(self._n))
        if n == 1:
            return _exact_fixed(1 if e < 0 else 0, abs(e), 0, ctx)

        def near(p):
            bits = _log_bits(self, p)
            return ((abs(_log(self._n, self._e, bits)) << bits) //
                    _log_10(bits), bits)

        return _exact_fixed(self._below_one(), *_sure(near, ctx.prec), ctx)

    def _below_one(self):
        return 1 if _order(self, _new(0, 1, 0)) < 0 else 0

    def _log_special(self, ctx):
        if self._k:
            found = _nan_of(ctx, self)
            if found is not None:
                return found
            if not self._s:
                return _other_kind(1)
            return _invalid(ctx)
        if not self._n:
            return _other_kind(1, 1)
        if self._s:
            return _invalid(ctx)
        return None

    def fma(self, other, third, context=None):
        """self * other + third, rounded once."""
        ctx = _given(context)
        other = _wanted(other)
        third = _wanted(third)
        if self._k or other._k:
            if self._k == 3 or other._k == 3:
                return _nan_of(ctx, self, other)
            if third._k == 3:
                return _nan_of(ctx, third)
            found = _nan_of(ctx, self, other)
            if found is not None:
                return found
            if not self._k and not self._n or not other._k and not other._n:
                return _invalid(ctx)
            product = _other_kind(1, self._s ^ other._s)
        else:
            product = _new(self._s ^ other._s, self._n * other._n,
                           self._e + other._e)
        return _plus(product, third, ctx)

    def remainder_near(self, other, context=None):
        ctx = _given(context)
        other = _wanted(other)
        if self._k or other._k:
            found = _nan_of(ctx, self, other)
            if found is not None:
                return found
            if self._k:
                return _invalid(ctx)
            return _fixed(self._s, self._n, self._e, ctx)
        if not other._n:
            return _invalid(ctx, _INVALID if self._n else _UNDEFINED)
        e = min(self._e, other._e)
        if not self._n:
            return _fixed(self._s, 0, e, ctx)
        far = _size(self._n) + self._e - _size(other._n) - other._e
        if far >= ctx.prec + 1:
            return _invalid(ctx, _IMPOSSIBLE)
        if far <= -2:
            return _fixed(self._s, *_moved(self, e), ctx)
        x = self._n * _ten(self._e - e)
        y = other._n * _ten(other._e - e)
        q, rest = divmod(x, y)
        s = self._s
        if 2 * rest + (q & 1) > y:
            rest -= y
            q += 1
        if q >= ctx._limit:
            return _invalid(ctx, _IMPOSSIBLE)
        if rest < 0:
            s ^= 1
            rest = -rest
        return _fixed(s, rest, e, ctx)

    def normalize(self, context=None):
        """Without zeros at the end."""
        ctx = _given(context)
        if self._k:
            found = _nan_of(ctx, self)
            return found if found is not None else self
        x = _fixed(self._s, self._n, self._e, ctx)
        if x._k:
            return x
        if not x._n:
            return _new(x._s, 0, 0)
        most = ctx.Emax - ctx.prec + 1 if ctx.clamp else ctx.Emax
        return _new(x._s, *_shortened(x._n, x._e, most))

    def max(self, other, context=None):
        return _larger(self, _wanted(other), _given(context), 1, False)

    def min(self, other, context=None):
        return _larger(self, _wanted(other), _given(context), -1, False)

    def max_mag(self, other, context=None):
        return _larger(self, _wanted(other), _given(context), 1, True)

    def min_mag(self, other, context=None):
        return _larger(self, _wanted(other), _given(context), -1, True)

    def logb(self, context=None):
        ctx = _given(context)
        if self._k:
            found = _nan_of(ctx, self)
            return found if found is not None else _other_kind(1)
        if not self._n:
            _tell(ctx, _BY_ZERO)
            return _other_kind(1, 1)
        n = _size(self._n) + self._e - 1
        return _fixed(1 if n < 0 else 0, abs(n), 0, ctx)

    def scaleb(self, other, context=None):
        ctx = _given(context)
        other = _wanted(other)
        found = _nan_of(ctx, self, other)
        if found is not None:
            return found
        if other._k or other._e != 0:
            return _invalid(ctx)
        n = int(other)
        if abs(n) > 2 * (ctx.Emax + ctx.prec):
            return _invalid(ctx)
        if self._k:
            return self
        return _fixed(self._s, self._n, self._e + n, ctx)

    def next_minus(self, context=None):
        return _next(self, 1, _given(context))

    def next_plus(self, context=None):
        return _next(self, 0, _given(context))

    def next_toward(self, other, context=None):
        ctx = _given(context)
        other = _wanted(other)
        found = _nan_of(ctx, self, other)
        if found is not None:
            return found
        way = _order(self, other)
        if not way:
            return self.copy_sign(other)
        found = _next(self, 1 if way > 0 else 0, ctx)
        if found._k:
            _tell(ctx, _OVERFLOW | _INEXACT | _ROUNDED)
        elif _size(found._n) + found._e - 1 < ctx.Emin or not found._n:
            bits = _UNDERFLOW | _SUBNORMAL | _INEXACT | _ROUNDED
            _tell(ctx, bits if found._n else bits | _CLAMPED)
        return found

    def shift(self, other, context=None):
        ctx = _given(context)
        far = self._far(other, ctx)
        if not isinstance(far, int):
            return far
        if self._k:
            return self
        n = self._n % ctx._limit
        if far >= 0:
            n = n * _ten(far) % ctx._limit
        else:
            n //= _ten(-far)
        return _new(self._s, n, self._e)

    def rotate(self, other, context=None):
        ctx = _given(context)
        far = self._far(other, ctx)
        if not isinstance(far, int):
            return far
        if self._k:
            return self
        n = self._n % ctx._limit
        if far < 0:
            far += ctx.prec
        high, low = divmod(n, _ten(ctx.prec - far))
        return _new(self._s, low * _ten(far) + high, self._e)

    def _far(self, other, ctx):
        other = _wanted(other)
        found = _nan_of(ctx, self, other)
        if found is not None:
            return found
        if other._k or other._e != 0 or other._n > ctx.prec:
            return _invalid(ctx)
        return int(other)

    # ---------------------------------------------- 0 and 1 as yes and no

    def logical_and(self, other, context=None):
        return _bits(self, _wanted(other), _given(context),
                     lambda x, y: x & y)

    def logical_or(self, other, context=None):
        return _bits(self, _wanted(other), _given(context),
                     lambda x, y: x | y)

    def logical_xor(self, other, context=None):
        return _bits(self, _wanted(other), _given(context),
                     lambda x, y: x ^ y)

    def logical_invert(self, context=None):
        ctx = _given(context)
        return _bits(self, _new(0, ctx._limit // 9, 0), ctx,
                     lambda x, y: x ^ y)

    # ---------------------------------------------- questions

    def adjusted(self):
        if self._k:
            return 0
        return _size(self._n) + self._e - 1

    def canonical(self):
        return self

    def conjugate(self):
        return self

    @property
    def real(self):
        return self

    @property
    def imag(self):
        return _new(0, 0, 0)

    def copy_abs(self):
        return _with_sign(self, 0)

    def copy_negate(self):
        return _with_sign(self, self._s ^ 1)

    def copy_sign(self, other, context=None):
        return _with_sign(self, _wanted(other)._s)

    def is_canonical(self):
        return True

    def is_finite(self):
        return self._k == 0

    def is_infinite(self):
        return self._k == 1

    def is_nan(self):
        return self._k > 1

    def is_qnan(self):
        return self._k == 2

    def is_snan(self):
        return self._k == 3

    def is_signed(self):
        return self._s == 1

    def is_zero(self):
        return self._k == 0 and self._n == 0

    def is_normal(self, context=None):
        return (self._k == 0 and self._n != 0 and
                self.adjusted() >= _given(context).Emin)

    def is_subnormal(self, context=None):
        return (self._k == 0 and self._n != 0 and
                self.adjusted() < _given(context).Emin)

    def number_class(self, context=None):
        if self._k:
            if self._k == 1:
                return "-Infinity" if self._s else "+Infinity"
            return "sNaN" if self._k == 3 else "NaN"
        sign = "-" if self._s else "+"
        if not self._n:
            return sign + "Zero"
        if self.is_subnormal(context):
            return sign + "Subnormal"
        return sign + "Normal"

    def radix(self):
        return _new(0, 10, 0)

    def same_quantum(self, other, context=None):
        other = _wanted(other)
        if self._k or other._k:
            return (self._k == 1 and other._k == 1 or
                    self._k > 1 and other._k > 1)
        return self._e == other._e


def _in_bits(x, bits):
    """The number times 2 ** bits."""
    if x._e >= 0:
        n = x._n * _ten(x._e) << bits
    else:
        n = (x._n << bits) // _ten(-x._e)
    return -n if x._s else n


def _log_bits(x, prec):
    """How many bits a logarithm needs: more when the number is near 1."""
    far = _plus(x, _new(1, 1, 0), _wide_context(_size(x._n) +
                                                abs(x._e) + 5)
                if abs(x._e) < 5 * prec + 1000 else _wide_context(prec))
    near = max(0, -(_size(far._n) + far._e)) if far._n else 0
    return _bits_for(prec + near) + 8


def _rounding_of(rounding, ctx):
    if rounding is None:
        return ctx.rounding
    if rounding not in _ROUNDINGS:
        raise TypeError(_ROUNDING_TEXT)
    return rounding


def _signed(x, change, ctx):
    s = x._s ^ change
    if x._k:
        found = _nan_of(ctx, x)
        return found if found is not None else _other_kind(1, s)
    if not x._n and ctx.rounding != ROUND_FLOOR:
        s = 0
    return _fixed(s, x._n, x._e, ctx)


def _with_sign(x, s):
    if x._k:
        return _other_kind(x._k, s, x._n)
    return _new(s, x._n, x._e)


def _compared(a, b, sign):
    equal = sign == "=="
    if type(b) is not Decimal:
        other = _taken(b)
        if other is None:
            if isinstance(b, float):
                if equal:
                    _current._flags |= _FLOAT
                else:
                    _tell(_current, _FLOAT)
                other = _of_float(b)
            elif isinstance(b, complex) and equal and b.imag == 0:
                other = _of_float(b.real)
            elif hasattr(b, "numerator") and hasattr(b, "denominator"):
                # A fraction: a * under against the number above.
                work = _wide_context(_size(a._n) + 5 +
                                     _size(b.denominator))
                other = _taken(b.numerator)
                if not a._k:
                    a = _times(a, _taken(b.denominator), work)
            else:
                return NotImplemented
        b = other
    if a._k > 1 or b._k > 1:
        if not equal or a._k == 3 or b._k == 3:
            _tell(_current, _INVALID)
        return False
    n = _order(a, b)
    if equal:
        return n == 0
    if sign == "<":
        return n < 0
    if sign == "<=":
        return n <= 0
    if sign == ">":
        return n > 0
    return n >= 0


def _total(a, b):
    if a._s != b._s:
        return -1 if a._s else 1
    way = -1 if a._s else 1
    if a._k != b._k:
        # Numbers, infinite ones, those that tell, other ones that are none.
        places = (0, 1, 3, 2)
        return way if places[a._k] > places[b._k] else -way
    if a._k:
        return way * ((a._n > b._n) - (a._n < b._n))
    n = _order(a, b)
    if n:
        return n
    return way * ((a._e > b._e) - (a._e < b._e))


def _larger(a, b, ctx, way, size_only):
    if a._k > 1 or b._k > 1:
        if a._k == 3 or b._k == 3 or a._k == b._k:
            return _nan_of(ctx, a, b)
        found = b if a._k == 2 else a
        return _signed_as_it_is(found, ctx)
    n = _order(_with_sign(a, 0), _with_sign(b, 0)) if size_only else \
        _order(a, b)
    if not n:
        n = _total(a, b)
    return _signed_as_it_is(b if n * way < 0 else a, ctx)


def _signed_as_it_is(x, ctx):
    return x if x._k else _fixed(x._s, x._n, x._e, ctx)


def _next(x, down, ctx):
    """The next number above, or below."""
    if x._k:
        found = _nan_of(ctx, x)
        if found is not None:
            return found
        if x._s == down:
            return x
        return _new(x._s, ctx._limit - 1, ctx.Emax - ctx.prec + 1)
    work = ctx.copy()
    work._traps = 0
    work.rounding = ROUND_FLOOR if down else ROUND_CEILING
    found = _fixed(x._s, x._n, x._e, work)
    if found._k or _order(found, x):
        return found
    work.Emin = MIN_EMIN
    tiny = ctx.Emin - ctx.prec
    # A step that is far below the last digit.
    found = _plus(x, _new(down, 1, tiny - 1), _all_of(work, ctx))
    return found


def _all_of(work, ctx):
    work = work.copy()
    work.Emin = ctx.Emin
    return work


def _bits(a, b, ctx, how):
    found = []
    for x in (a, b):
        if x._k or x._s or x._e:
            return _invalid(ctx)
        digits = _digits(x._n)
        if digits.strip("01"):
            return _invalid(ctx)
        found.append(int(digits, 2))
    n = int(bin(how(*found))[2:])
    return _new(0, n % ctx._limit, 0)


def _power_modulo(a, b, m, ctx):
    found = _nan_of(ctx, a, b, m)
    if found is not None:
        return found
    if a._k or b._k or m._k:
        return _invalid(ctx)
    for x in (a, b, m):
        if x._e < 0 and _shortened(x._n, x._e, 0)[1] != 0:
            return _invalid(ctx)
    if b._s and b._n or not m._n or not a._n and not b._n:
        return _invalid(ctx)
    m = abs(int(m))
    if m >= ctx._limit:
        return _invalid(ctx)
    n = int(b)
    s = a._s and n & 1
    return _new(1 if s else 0, pow(abs(int(a)), n, m), 0)


# ---------------------------------------------------------------- format()

def _read_spec(spec):
    """What stands behind the : in {x:>10.2f}, or None."""
    found = {"fill": " ", "align": None, "sign": "-", "zero": False,
             "width": 0, "group": "", "places": None, "type": None,
             "z": False, "point": False}
    i = 0
    if spec[1:2] in ("<", ">", "=", "^") and spec[1:2]:
        found["fill"] = spec[0]
        found["align"] = spec[1]
        i = 2
    elif spec[:1] in ("<", ">", "=", "^") and spec:
        found["align"] = spec[0]
        i = 1
    if spec[i:i + 1] in ("+", "-", " ") and spec[i:]:
        found["sign"] = spec[i]
        i += 1
    if spec[i:i + 1] == "z":
        found["z"] = True
        i += 1
    if spec[i:i + 1] == "#":
        found["point"] = True
        i += 1
    if spec[i:i + 1] == "0":
        if found["align"] is None:
            found["zero"] = True
            found["fill"] = "0"
            found["align"] = "="
        i += 1
    start = i
    while spec[i:i + 1].isdecimal():
        i += 1
    if i > start:
        found["width"] = int(spec[start:i])
    if spec[i:i + 1] in (",", "_") and spec[i:]:
        found["group"] = spec[i]
        i += 1
    if spec[i:i + 1] == ".":
        i += 1
        start = i
        while spec[i:i + 1].isdecimal():
            i += 1
        if i == start:
            return None
        found["places"] = int(spec[start:i])
    kind = spec[i:]
    if kind:
        if kind not in ("e", "E", "f", "F", "g", "G", "n", "%"):
            return None
        found["type"] = kind
        if kind == "n" and found["group"]:
            return None
    return found


def _formatted(x, spec, ctx):
    if not isinstance(spec, str):
        raise TypeError("format arg must be str")
    how = _read_spec(spec)
    if how is None:
        raise ValueError("invalid format string")
    kind = how["type"]
    places = how["places"]
    group = how["group"]
    if kind == "n":
        kind = "g"
    if x._k:
        text = _shown(_with_sign(x, 0))
        if kind == "%":
            text += "%"
        if how["zero"]:
            # Zeros in front would make no sense.
            how["fill"] = " "
            how["align"] = ">"
        group = ""
        s = x._s
    else:
        s = x._s
        n = x._n
        e = x._e
        if kind == "%":
            e += 2
        if places is not None:
            if kind in ("e", "E"):
                size = _size(n)
                if n and size > places + 1:
                    drop = size - places - 1
                    n = _rounded(s, n, drop, ctx.rounding)[0]
                    e += drop
                    if _size(n) > places + 1:
                        n //= 10
                        e += 1
                elif n and size < places + 1:
                    n *= _ten(places + 1 - size)
                    e -= places + 1 - size
            elif kind in ("f", "F", "%"):
                if e > -places:
                    n *= _ten(e + places)
                else:
                    n = _rounded(s, n, -places - e, ctx.rounding)[0]
                e = -places
            else:
                most = places or 1
                size = _size(n)
                if size > most:
                    n = _rounded(s, n, size - most, ctx.rounding)[0]
                    e += size - most
                    if _size(n) > most:
                        n //= 10
                        e += 1
        digits = _digits(n)
        left = e + len(digits)
        if kind in ("e", "E"):
            if not n and places:
                # 0.00e+n
                digits = "0" * (places + 1)
                left = e + places + 1
            point = 1
        elif kind in ("f", "F", "%"):
            if not n and e > 0:
                digits = "0"
                left = 1
            point = left
        elif e <= 0 and left > -6:
            point = left
        else:
            point = 1
        if point < 0:
            digits = "0" * -point + digits
            whole = "0"
            part = digits
        elif point == 0:
            whole = "0"
            part = digits
        elif point > len(digits):
            whole = digits + "0" * (point - len(digits))
            part = ""
        else:
            whole = digits[:point]
            part = digits[point:]
        if how["z"] and s and not (whole + part).strip("0"):
            s = 0
        far = left - point
        text = "." + part if part or how["point"] else ""
        if far != 0 or kind in ("e", "E"):
            letter = "e" if kind in ("e", "g") else "E"
            if kind is None and not ctx.capitals:
                letter = "e"
            text += letter + ("-" if far < 0 else "+") + str(abs(far))
        if kind == "%":
            text += "%"
        if group:
            whole = _grouped(whole, group, how, len(text), s)
        text = whole + text
    sign = "-" if s else how["sign"] if how["sign"] in "+ " else ""
    missing = how["width"] - len(sign) - len(text)
    align = how["align"] or ">"
    fill = how["fill"]
    if missing > 0:
        if align == "=":
            return sign + fill * missing + text
        if align == "<":
            return sign + text + fill * missing
        if align == "^":
            half = missing // 2
            return fill * half + sign + text + fill * (missing - half)
        return fill * missing + sign + text
    return sign + text


def _grouped(whole, group, how, after, s):
    """1,234,567; zeros in front get their commas too."""
    if how["zero"]:
        room = how["width"] - after - (1 if s or how["sign"] != "-" else 0)
        while len(whole) + (len(whole) - 1) // 3 < room:
            whole = "0" + whole
    parts = []
    while len(whole) > 3:
        parts.append(whole[-3:])
        whole = whole[:-3]
    parts.append(whole)
    parts.reverse()
    return group.join(parts)


# ---------------------------------------------------------------- how it is counted

_ROUNDINGS = (ROUND_CEILING, ROUND_FLOOR, ROUND_UP, ROUND_DOWN,
              ROUND_HALF_UP, ROUND_HALF_DOWN, ROUND_HALF_EVEN, ROUND_05UP)
_ROUNDING_TEXT = ("valid values for rounding are:\n  [ROUND_CEILING, "
                  "ROUND_FLOOR, ROUND_UP, ROUND_DOWN,\n   ROUND_HALF_UP, "
                  "ROUND_HALF_DOWN, ROUND_HALF_EVEN,\n   ROUND_05UP]")


# In the order in which a context shows them.
_IN_ORDER = ((_CLAMPED, "Clamped"), (_SYNTAX, "InvalidOperation"),
             (_BY_ZERO, "DivisionByZero"), (_IMPOSSIBLE, "InvalidOperation"),
             (_UNDEFINED, "InvalidOperation"), (_INEXACT, "Inexact"),
             (_CONTEXT, "InvalidOperation"), (_INVALID, "InvalidOperation"),
             (_FLOAT, "FloatOperation"), (_OVERFLOW, "Overflow"),
             (_ROUNDED, "Rounded"), (_SUBNORMAL, "Subnormal"),
             (_UNDERFLOW, "Underflow"))


def _names(bits):
    found = []
    for bit, name in _IN_ORDER:
        if bits & bit and name not in found:
            found.append(name)
    return ", ".join(found)


_SIGNAL_TEXT = ("valid values for signals are:\n  [InvalidOperation, "
                "FloatOperation, DivisionByZero,\n   Overflow, Underflow, "
                "Subnormal, Inexact, Rounded,\n   Clamped]")


class _Signals:
    """The flags or traps of a context, as a dict from the classes."""

    __c_name__ = "decimal.SignalDict"

    def __init__(self, ctx, name):
        self._ctx = ctx
        self._name = name

    def _bits(self):
        return self._ctx._flags if self._name == "f" else self._ctx._traps

    def _bit(self, key):
        try:
            return _bit_of(key)
        except KeyError:
            raise KeyError(_SIGNAL_TEXT) from None

    def __getitem__(self, key):
        return self._bits() & self._bit(key) != 0

    def __setitem__(self, key, value):
        bit = self._bit(key)
        bits = self._bits() | bit if value else self._bits() & ~bit
        if self._name == "f":
            self._ctx._flags = bits
        else:
            self._ctx._traps = bits

    def __delitem__(self, key):
        raise ValueError("signal keys cannot be deleted")

    def __iter__(self):
        return iter([x for bit, x in _SIGNALS])

    def __len__(self):
        return len(_SIGNALS)

    def __contains__(self, key):
        return key in [x for bit, x in _SIGNALS]

    def keys(self):
        return [x for bit, x in _SIGNALS]

    def values(self):
        return [self[x] for x in self]

    def items(self):
        return [(x, self[x]) for x in self]

    def get(self, key, default=None):
        return self[key] if key in self else default

    def copy(self):
        return dict(self.items())

    def __eq__(self, other):
        if isinstance(other, _Signals):
            return self._bits() == other._bits()
        if isinstance(other, dict):
            return self.copy() == other
        return NotImplemented

    def __repr__(self):
        return "{" + ", ".join([repr(x) + ":" + repr(self[x])
                                for x in self]) + "}"


def _bits_from(given):
    """The bits for a list of classes, or a dict."""
    if given is None:
        return 0
    if isinstance(given, (dict, _Signals)):
        given = [x for x in given if given[x]]
    found = 0
    for x in given:
        try:
            found |= _bit_of(x)
        except KeyError:
            raise KeyError(_SIGNAL_TEXT) from None
    return found


class Context:
    """How many digits numbers have, how they are rounded, and what is an
    error."""

    __c_name__ = "decimal.Context"

    def __init__(self, prec=None, rounding=None, Emin=None, Emax=None,
                 capitals=None, clamp=None, flags=None, traps=None):
        usual = DefaultContext
        self._flags = 0 if flags is None else _bits_from(flags)
        self._traps = usual._traps if traps is None else _bits_from(traps)
        self.Emin = usual.Emin if Emin is None else Emin
        self.Emax = usual.Emax if Emax is None else Emax
        self.prec = usual.prec if prec is None else prec
        self.rounding = usual.rounding if rounding is None else rounding
        self.capitals = usual.capitals if capitals is None else capitals
        self.clamp = usual.clamp if clamp is None else clamp

    def __setattr__(self, name, value):
        if name in ("_flags", "_traps"):
            object.__setattr__(self, name, value)
            return
        if name == "flags" or name == "traps":
            object.__setattr__(self, "_" + name, _bits_from(value))
            return
        if name == "rounding":
            if value not in _ROUNDINGS:
                raise TypeError(_ROUNDING_TEXT)
            object.__setattr__(self, name, value)
            return
        limits = _LIMITS.get(name)
        if limits is None:
            raise AttributeError("'decimal.Context' object has no attribute "
                                 "'" + str(name) + "'")
        if not isinstance(value, int):
            raise TypeError("an integer is required")
        if not limits[0] <= value <= limits[1]:
            if not limits[2]:
                raise ValueError("valid values for " + name + " are 0 or 1")
            raise ValueError("valid range for " + name + " is " + limits[2])
        object.__setattr__(self, name, value)
        if name == "prec":
            object.__setattr__(self, "_limit", _ten(value))
        # Whether numbers with small exponents always fit.
        d = self.__dict__
        if "prec" in d:
            object.__setattr__(self, "_wide", d["prec"] < 90000 and
                               d["Emin"] <= -199998 and
                               d["Emax"] >= 299998)

    @property
    def flags(self):
        return _Signals(self, "f")

    @property
    def traps(self):
        return _Signals(self, "t")

    def __repr__(self):
        return ("Context(prec=" + str(self.prec) + ", rounding=" +
                self.rounding + ", Emin=" + str(self.Emin) + ", Emax=" +
                str(self.Emax) + ", capitals=" + str(self.capitals) +
                ", clamp=" + str(self.clamp) + ", flags=[" +
                _names(self._flags) + "], traps=[" + _names(self._traps) +
                "])")

    def copy(self):
        other = object.__new__(Context)
        other.__dict__.update(self.__dict__)
        return other

    __copy__ = copy

    def clear_flags(self):
        self._flags = 0

    def clear_traps(self):
        self._traps = 0

    def Etiny(self):
        return self.Emin - self.prec + 1

    def Etop(self):
        return self.Emax - self.prec + 1

    def radix(self):
        return _new(0, 10, 0)

    def create_decimal(self, num="0", /):
        """A number with the digits that this context allows."""
        if isinstance(num, float):
            _tell(self, _FLOAT)
        if isinstance(num, str):
            found = None
            if num == num.strip() and "_" not in num:
                found = _read(num)
            if found is None:
                return _invalid(self, _SYNTAX)
        else:
            found = Decimal(num, _QUIET)
        if found._k:
            if found._k > 1 and _size(found._n) > self.prec - self.clamp and \
                    found._n:
                return _invalid(self, _SYNTAX)
            return found
        return _fixed(found._s, found._n, found._e, self)

    def create_decimal_from_float(self, f, /):
        found = Decimal.from_float(f)
        return found if found._k else _fixed(found._s, found._n, found._e,
                                             self)

    # The operations of numbers, with this context.

    def abs(self, a, /):
        a = _wanted(a)
        return _signed(a, a._s, self)

    def add(self, a, b, /):
        return _plus(_wanted(a), _wanted(b), self)

    def canonical(self, a, /):
        if not isinstance(a, Decimal):
            raise TypeError("argument must be a Decimal")
        return a

    def compare(self, a, b, /):
        return _wanted(a).compare(b, self)

    def compare_signal(self, a, b, /):
        return _wanted(a).compare_signal(b, self)

    def compare_total(self, a, b, /):
        return _wanted(a).compare_total(b)

    def compare_total_mag(self, a, b, /):
        return _wanted(a).compare_total_mag(b)

    def copy_abs(self, a, /):
        return _wanted(a).copy_abs()

    def copy_decimal(self, a, /):
        return _wanted(a)

    def copy_negate(self, a, /):
        return _wanted(a).copy_negate()

    def copy_sign(self, a, b, /):
        return _wanted(a).copy_sign(b)

    def divide(self, a, b, /):
        return _over(_wanted(a), _wanted(b), self)

    def divide_int(self, a, b, /):
        return _quotient(_wanted(a), _wanted(b), self)

    def divmod(self, a, b, /):
        return _both(_wanted(a), _wanted(b), self)

    def exp(self, a, /):
        return _wanted(a).exp(self)

    def fma(self, a, b, c, /):
        return _wanted(a).fma(b, c, self)

    def is_canonical(self, a, /):
        return a.is_canonical()

    def is_finite(self, a, /):
        return _wanted(a).is_finite()

    def is_infinite(self, a, /):
        return _wanted(a).is_infinite()

    def is_nan(self, a, /):
        return _wanted(a).is_nan()

    def is_normal(self, a, /):
        return _wanted(a).is_normal(self)

    def is_qnan(self, a, /):
        return _wanted(a).is_qnan()

    def is_signed(self, a, /):
        return _wanted(a).is_signed()

    def is_snan(self, a, /):
        return _wanted(a).is_snan()

    def is_subnormal(self, a, /):
        return _wanted(a).is_subnormal(self)

    def is_zero(self, a, /):
        return _wanted(a).is_zero()

    def ln(self, a, /):
        return _wanted(a).ln(self)

    def log10(self, a, /):
        return _wanted(a).log10(self)

    def logb(self, a, /):
        return _wanted(a).logb(self)

    def logical_and(self, a, b, /):
        return _wanted(a).logical_and(b, self)

    def logical_invert(self, a, /):
        return _wanted(a).logical_invert(self)

    def logical_or(self, a, b, /):
        return _wanted(a).logical_or(b, self)

    def logical_xor(self, a, b, /):
        return _wanted(a).logical_xor(b, self)

    def max(self, a, b, /):
        return _wanted(a).max(b, self)

    def max_mag(self, a, b, /):
        return _wanted(a).max_mag(b, self)

    def min(self, a, b, /):
        return _wanted(a).min(b, self)

    def min_mag(self, a, b, /):
        return _wanted(a).min_mag(b, self)

    def minus(self, a, /):
        return _signed(_wanted(a), 1, self)

    def multiply(self, a, b, /):
        return _times(_wanted(a), _wanted(b), self)

    def next_minus(self, a, /):
        return _wanted(a).next_minus(self)

    def next_plus(self, a, /):
        return _wanted(a).next_plus(self)

    def next_toward(self, a, b, /):
        return _wanted(a).next_toward(b, self)

    def normalize(self, a, /):
        return _wanted(a).normalize(self)

    def number_class(self, a, /):
        return _wanted(a).number_class(self)

    def plus(self, a, /):
        return _signed(_wanted(a), 0, self)

    def power(self, a, b, modulo=None):
        if modulo is not None:
            return _power_modulo(_wanted(a), _wanted(b), _wanted(modulo),
                                 self)
        return _power(_wanted(a), _wanted(b), self)

    def quantize(self, a, b, /):
        return _wanted(a).quantize(b, None, self)

    def remainder(self, a, b, /):
        return _rest(_wanted(a), _wanted(b), self)

    def remainder_near(self, a, b, /):
        return _wanted(a).remainder_near(b, self)

    def rotate(self, a, b, /):
        return _wanted(a).rotate(b, self)

    def same_quantum(self, a, b, /):
        return _wanted(a).same_quantum(b)

    def scaleb(self, a, b, /):
        return _wanted(a).scaleb(b, self)

    def shift(self, a, b, /):
        return _wanted(a).shift(b, self)

    def sqrt(self, a, /):
        return _wanted(a).sqrt(self)

    def subtract(self, a, b, /):
        return _plus(_wanted(a), _wanted(b), self, 1)

    def to_eng_string(self, a, /):
        return _wanted(a).to_eng_string(self)

    def to_integral_exact(self, a, /):
        return _wanted(a).to_integral_exact(None, self)

    def to_integral_value(self, a, /):
        return _wanted(a).to_integral_value(None, self)

    to_integral = to_integral_value

    def to_sci_string(self, a, /):
        return _shown(_wanted(a), self.capitals)


_LIMITS = {
    "prec": (1, MAX_PREC, "[1, MAX_PREC]"),
    "Emin": (MIN_EMIN, 0, "[MIN_EMIN, 0]"),
    "Emax": (0, MAX_EMAX, "[0, MAX_EMAX]"),
    "capitals": (0, 1, ""), "clamp": (0, 1, ""),
}


def _first_context():
    ctx = object.__new__(Context)
    ctx._flags = 0
    ctx._traps = _ANY_INVALID | _BY_ZERO | _OVERFLOW
    ctx.Emin = -999999
    ctx.Emax = 999999
    ctx.prec = 28
    ctx.rounding = ROUND_HALF_EVEN
    ctx.capitals = 1
    ctx.clamp = 0
    return ctx


DefaultContext = _first_context()
_current = _first_context()
_QUIET = _first_context()
_QUIET._traps = 0


def __getattr__(name):
    if name == "BasicContext":
        return Context(9, ROUND_HALF_UP, flags=[], traps=[
            DivisionByZero, Overflow, InvalidOperation, Clamped, Underflow])
    if name == "ExtendedContext":
        return Context(9, ROUND_HALF_EVEN, flags=[], traps=[])
    raise AttributeError("module 'decimal' has no attribute " + repr(name))


def getcontext():
    """The context that counts at the moment."""
    return _current


def setcontext(context, /):
    global _current
    if not isinstance(context, Context):
        raise TypeError("argument must be a context")
    if context is DefaultContext:
        context = context.copy()
        context._flags = 0
    _current = context


class _LocalContext:
    __c_name__ = "decimal.ContextManager"

    def __init__(self, ctx):
        self._new = ctx

    def __enter__(self):
        self._old = _current
        setcontext(self._new)
        return self._new

    def __exit__(self, t, v, tb):
        setcontext(self._old)


def localcontext(ctx=None, *, prec=None, rounding=None, Emin=None, Emax=None,
                 capitals=None, clamp=None, flags=None, traps=None):
    """For `with`: another context for some lines."""
    ctx = (_current if ctx is None else ctx).copy()
    if prec is not None:
        ctx.prec = prec
    if rounding is not None:
        ctx.rounding = rounding
    if Emin is not None:
        ctx.Emin = Emin
    if Emax is not None:
        ctx.Emax = Emax
    if capitals is not None:
        ctx.capitals = capitals
    if clamp is not None:
        ctx.clamp = clamp
    if flags is not None:
        ctx.flags = flags
    if traps is not None:
        ctx.traps = traps
    return _LocalContext(ctx)
