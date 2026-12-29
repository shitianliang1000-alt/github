# decimal: numbers and contexts made at random.
import decimal, random, sys, os
from fractions import Fraction
R = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 1)
def num():
    r = R.random()
    if r < .04: return R.choice(["NaN", "sNaN", "NaN123", "-NaN5", "sNaN12345678901234567890", "Infinity", "-Infinity", "inf"])
    if r < .1: return R.choice(["0", "-0", "0.00", "0E+5", "-0E-9", "0E-400"])
    s = R.choice(["", "", "-"])
    d = "".join(R.choice("0123456789") for _ in range(R.choice([1, 1, 2, 3, 5, 9, 10, 20, 28, 30, 45])))
    if R.random() < .15: d = R.choice(["5", "10", "100", "1", "999", "9999999999", "25", "50000", "4999", "1001", "11", "2"])
    if R.random() < .6 and len(d) > 1: k = R.randrange(len(d)); d = d[:k] + "." + d[k:]
    if R.random() < .3: d += "E" + str(R.choice([R.randint(-5, 5), R.randint(-40, 40), R.randint(-400, 400)]))
    return s + d
CTX = [dict(prec=28), dict(prec=9), dict(prec=5, Emin=-20, Emax=20), dict(prec=3, Emin=-9, Emax=9, clamp=1), dict(prec=16, Emin=-383, Emax=384, clamp=1), dict(prec=1), dict(prec=50), dict(prec=28, capitals=0)]
ONE = ["__neg__", "__pos__", "__abs__", "sqrt", "exp", "ln", "log10", "logb", "normalize", "to_integral_value", "to_integral_exact", "next_minus", "next_plus", "number_class", "to_eng_string", "__str__", "__repr__", "as_tuple", "adjusted", "is_normal", "is_subnormal", "is_zero", "is_signed", "copy_abs", "copy_negate", "logical_invert", "__int__", "__float__", "__round__", "__floor__", "__ceil__", "__bool__", "as_integer_ratio", "radix", "is_nan", "__hash__", "canonical"]
TWO = ["__add__", "__sub__", "__mul__", "__truediv__", "__floordiv__", "__mod__", "__divmod__", "__pow__", "compare", "compare_signal", "compare_total", "compare_total_mag", "max", "min", "max_mag", "min_mag", "quantize", "remainder_near", "scaleb", "shift", "rotate", "next_toward", "same_quantum", "copy_sign", "logical_and", "logical_or", "logical_xor", "__eq__", "__lt__", "__ge__", "__ne__", "__add__", "__mul__", "__truediv__", "quantize", "__pow__", "__gt__", "__le__", "__radd__", "__rsub__", "__rtruediv__", "__rpow__"]
SPECS = ["", ".2f", ",.2f", "10.3f", "<12", ">12", "^12", "=+12.1f", "012.2f", "012,.2f", "e", ".3e", "E", ".0f", ".0e", "g", ".3g", ".10g", "%", ".1%", "+", " ", "_", "_.3f", "*>15,.3f", "n", ".5n", "#", "x", "z.1f", "-", "0>8", ",", "015,", ".20f", "+.1e", ".0%", "é^9", "d", ",e", "G", ".2G", "08,.1%", "020,.3f", ".", "1.", "z", "z.0e"]
def show(v):
    if isinstance(v, tuple) and type(v) is tuple: return tuple(map(show, v))
    t = repr(v) + " " + type(v).__name__
    return t
def run(m, job):
    kw, trap, how, args, rounding = job
    kw = dict(kw)
    base = dict(prec=28, rounding=rounding, Emin=-999999, Emax=999999, capitals=1, clamp=0, flags=[], traps=[getattr(m, t) for t in trap]); base.update(kw)
    c = m.Context(**base); m.setcontext(c)
    try:
        xs = [m.Decimal(a) for a in args[0]]
        if how == "format": r = format(xs[0], args[1])
        elif how == "fma": r = xs[0].fma(xs[1], xs[2])
        elif how == "create": r = c.create_decimal(args[1])
        elif how == "qr": r = xs[0].quantize(xs[1], args[1])
        elif how == "mixed": r = getattr(xs[0], args[2])(args[1])
        elif how == "powmod": r = c.power(xs[0], xs[1], xs[2])
        elif how == "round": r = round(xs[0], args[1])
        else: r = getattr(xs[0], how)(*xs[1:])
        if how == "__hash__" and xs[0].is_nan(): r = "nan"
        r = show(r)
    except Exception as e: r = type(e).__name__ + ": " + str(e)
    return r, str(c).split("flags")[1]
total = int(sys.argv[1]) if len(sys.argv) > 1 else 1500
for i in range(total):
    kw = R.choice([CTX[0]] * 3 + CTX); trap = R.choice([["InvalidOperation", "DivisionByZero", "Overflow"], [], [], ["Inexact"], ["Rounded", "Clamped", "Subnormal", "Underflow", "Inexact"], ["FloatOperation"]])
    rounding = R.choice(["ROUND_HALF_EVEN"] * 3 + ["ROUND_HALF_UP", "ROUND_DOWN", "ROUND_UP", "ROUND_CEILING", "ROUND_FLOOR", "ROUND_HALF_DOWN", "ROUND_05UP"])
    r = R.random()
    if r < .3: how = R.choice(ONE); args = ([num()],)
    elif r < .7: how = R.choice(TWO); args = ([num(), num()],)
    elif r < .8: how = "format"; args = ([num()], R.choice(SPECS))
    elif r < .83: how = "fma"; args = ([num(), num(), num()],)
    elif r < .86: how = "create"; args = ([], R.choice([num(), num(), 5, 1.5, "abc", " 1", "1_000", "1e", "--1", "", "1e5.0", "٣", "Inf", "snan5"]))
    elif r < .9: how = "qr"; args = ([num(), num()], R.choice(["ROUND_HALF_UP", "ROUND_UP", None, "ROUND_05UP", "x"]))
    elif r < .95: how = "mixed"; args = ([num()], R.choice([1, 0, -3, 2.5, 0.1, Fraction(1, 3), "a", None, 10**30, True, float("nan"), float("inf")]), R.choice(["__add__", "__eq__", "__lt__", "__mul__", "__rsub__", "__ne__", "__ge__", "compare", "max", "quantize", "__truediv__"]))
    elif r < .97: how = "powmod"; args = ([str(R.randint(-50, 50)), str(R.randint(-3, 60)), str(R.randint(-9, 99))],)
    elif r < .98: how = "round"; args = ([num()], R.choice([0, 1, 2, -1, 5, None]))
    else: how = R.choice(["__pow__", "exp", "ln", "log10", "__pow__"]); args = ([R.choice(["2", "1.05", "0.99", "10", "1.0000001", "3", "0.5", "4", "9", "1E+3", "2.50", "8", "27"])] + ([R.choice(["0.5", "2", "30", "-1", "-3", "365", "0.25", "1.5", "1000", "-0.5", "12.0", "3E+1", "0.3333"])] if how == "__pow__" else []),)
    job = kw, trap, how, args, rounding
    print(i, how, *run(decimal, job))
