# decimal with statistics, fractions, json.
import statistics as s, random
from decimal import *
from fractions import Fraction
D = Decimal
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
R = random.Random(5)
for i in range(25):
    xs = [D(str(round(R.uniform(-50, 500), R.randrange(0, 5)))) for _ in range(R.randrange(1, 9))]
    ys = [abs(x) + 1 for x in xs]
    print([str(x) for x in xs])
    for f in (s.mean, s.median, s.median_low, s.mode, s.pvariance, s.variance, s.pstdev, s.stdev, s.multimode): print("  ", f.__name__, t(f, xs))
    print("  ", t(s.harmonic_mean, ys), t(s.quantiles, xs, n=4), t(s.fmean, xs), t(s.geometric_mean, ys), t(s.mean, xs + [1, 2]), t(s.fmean, xs, ys))
for x in ["1.25", "3", "-0.1", "1E+3", "NaN", "Infinity"]:
    d = D(x); print(x, t(Fraction, d), t(lambda: Fraction(1, 2) + d), t(lambda: d * Fraction(1, 2)), t(lambda: Fraction(1, 2) == d), t(lambda: d < Fraction(7, 3)), t(lambda: Fraction(7, 3) >= d), t(Fraction.from_decimal, d), t(lambda: Fraction(5, 4) == d))
print(format(Fraction(22, 7), ".10f"), f"{Fraction(1, 3):.3e} {Fraction(200, 3):,.2f} {Fraction(1, 8):%}", Fraction("0.1") + 1, Fraction(0.1).limit_denominator(100))
print(R.choice([D(1), D(2)]), t(R.uniform, D(1), D(2)), t(lambda: 1.5 * D(2)), t(lambda: D(2) * 1.5), t(lambda: D(1) + True), t(lambda: D(3) & 1), t(lambda: round(D("2.675"), 2)), t(D, "1", 5), t(D(1).sqrt, 5), t(D, "x", Context(traps=[])))
import json, datetime
print(t(json.dumps, {"a": D(1)}), json.loads("[1.10, 2]", parse_float=D), json.dumps({"a": D("1.10")}, default=str), t(lambda: datetime.timedelta(days=D(1))))
