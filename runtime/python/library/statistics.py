"""Averages, medians, and how far numbers are from each other.

Sums are exact: whole numbers above a common denominator, whatever the numbers
are. So a result is rounded once, at its end."""

import math

__all__ = ["NormalDist", "StatisticsError", "correlation", "covariance",
           "fmean", "geometric_mean", "harmonic_mean", "linear_regression",
           "mean", "median", "median_grouped", "median_high", "median_low",
           "mode", "multimode", "pstdev", "pvariance", "quantiles", "stdev",
           "variance"]


class StatisticsError(ValueError):
    pass


# ---------------------------------------------------------------- exact sums

# The type of the result for numbers of two types.
def _coerce(a, b):
    if a is b or b is int or b is bool:
        return a
    if a is int:
        return b
    if issubclass(b, a):
        return b
    if issubclass(a, b):
        return a
    if issubclass(a, int):
        return b
    if issubclass(b, int):
        return a
    for x, y in ((a, b), (b, a)):
        if issubclass(x, float) and hasattr(y, "limit_denominator"):
            return x
    raise TypeError(f"don't know how to coerce {a.__name__} and {b.__name__}")


# A number as numerator and denominator; the denominator is None for infinite
# numbers and those that are none.
def _ratio(x):
    try:
        return x.as_integer_ratio()
    except AttributeError:
        pass
    except (OverflowError, ValueError):
        return x, None
    try:
        return x.numerator, x.denominator
    except AttributeError:
        raise TypeError(f"can't convert type '{type(x).__name__}' to "
                        "numerator/denominator") from None


# The sum of some pairs {denominator: numerator}.
def _total(parts):
    if None in parts:
        return parts[None], None
    if len(parts) == 1:
        [(d, n)] = parts.items()
        return n, d
    common = 1
    for d in parts:
        common = math.lcm(common, d)
    return sum([n * (common // d) for d, n in parts.items()]), common


# (type, numerator, denominator, how many) of some numbers.
def _sum(data):
    kind = int
    count = 0
    parts = {}
    for x in data:
        if type(x) is not kind:
            kind = _coerce(kind, type(x))
        n, d = _ratio(x)
        parts[d] = parts.get(d, 0) + n
        count += 1
    if not parts:
        return int, 0, 1, 0
    return (kind, *_total(parts), count)


# The same, and the sum of the squares of what each is away from the mean.
def _squares(data, center=None):
    if center is not None:
        kind, n, d, count = _sum([(x - center) ** 2 for x in data])
        return kind, n, d, count, center
    kind = int
    count = 0
    first = {}
    second = {}
    for x in data:
        if type(x) is not kind:
            kind = _coerce(kind, type(x))
        n, d = _ratio(x)
        first[d] = first.get(d, 0) + n
        if d is not None:
            second[d * d] = second.get(d * d, 0) + n * n
        count += 1
    if count == 0:
        return int, 0, 1, 0, None
    n, d = _total(first)
    if d is None:
        return kind, n, None, count, n
    n2, d2 = _total(second)
    # sum(x * x) - sum(x) ** 2 / count
    top = n2 * count * d * d - n * n * d2
    bottom = d2 * count * d * d
    return kind, top, bottom, count, _convert(n, d * count, kind)


def _reduced(n, d):
    g = math.gcd(n, d)
    if d < 0:
        g = -g
    return n // g, d // g


# n / d as a number of a type.
def _convert(n, d, kind):
    if d is None:
        return n
    if kind is float:
        return n / d
    n, d = _reduced(n, d)
    if issubclass(kind, int) and d != 1:
        kind = float
    if d == 1:
        return kind(n)
    if issubclass(kind, float):
        return kind(n / d)
    if hasattr(kind, "quantize"):
        # Decimal
        return kind(n) / d
    try:
        return kind(n, d)
    except TypeError:
        return kind(n) / d


# The square root of n / d, rounded once.
def _root(n, d):
    if n == 0:
        return 0.0
    # As a whole number with 109 bits or more; its last bit says whether
    # something is missing.
    q = (n.bit_length() - d.bit_length() - 109) // 2
    if q >= 0:
        d <<= 2 * q
    else:
        n <<= -2 * q
    k = n // d
    r = math.isqrt(k)
    if r * r * d != n:
        r |= 1
    return (r << q) / 1 if q >= 0 else r / 2 ** -q


def _root_of(n, d, kind):
    if d is None:
        raise ValueError("inf or nan encountered in data")
    if kind is not float and hasattr(kind, "sqrt"):
        return _decimal_root(n, d, kind) if n else kind("0.0")
    return _root(n, d)


# The same for Decimal, with as many digits as it has now. n / d is rounded
# too, so that the root may be one step beside the nearest number.
def _decimal_root(n, d, kind):
    root = (kind(n) / kind(d)).sqrt()
    a, b = root.as_integer_ratio()
    for near in (root.next_plus(), root.next_minus()):
        x, y = near.as_integer_ratio()
        # The number in the middle of both is middle / (2 * b * y).
        middle = a * y + x * b
        far = 4 * n * (b * y) ** 2 - d * middle * middle
        if far > 0 if near > root else far < 0:
            return near
    return root


def _fail_negative(values, message):
    for x in values:
        if x < 0:
            raise StatisticsError(message)
        yield x


# ---------------------------------------------------------------- averages

def mean(data):
    kind, n, d, count = _sum(data)
    if count < 1:
        raise StatisticsError("mean requires at least one data point")
    if d is None:
        return n / count if math.isfinite(n) else n
    return _convert(n, d * count, kind)


def fmean(data, weights=None):
    if weights is None:
        if not hasattr(data, "__len__"):
            data = list(data)
        if not len(data):
            raise StatisticsError("fmean requires at least one data point")
        return math.fsum(data) / len(data)
    if not isinstance(weights, (list, tuple)):
        weights = list(weights)
    if not isinstance(data, (list, tuple)):
        data = list(data)
    if len(data) != len(weights):
        raise StatisticsError("data and weights must be the same length")
    total = math.fsum(weights)
    if not total:
        raise StatisticsError("sum of weights must be non-zero")
    return math.sumprod(data, weights) / total


def geometric_mean(data):
    n = 0
    zero = False
    logs = []
    for n, x in enumerate(data, 1):
        if x > 0.0 or math.isnan(x):
            logs.append(math.log(x))
        elif x == 0.0:
            zero = True
        else:
            raise StatisticsError("No negative inputs allowed", x)
    if not n:
        raise StatisticsError("Must have a non-empty dataset")
    total = math.fsum(logs)
    if math.isnan(total):
        return math.nan
    if zero:
        return math.nan if total == math.inf else 0.0
    return math.exp(total / n)


def harmonic_mean(data, weights=None):
    if iter(data) is data:
        data = list(data)
    message = "harmonic mean does not support negative values"
    n = len(data)
    if n < 1:
        raise StatisticsError("harmonic_mean requires at least one data point")
    if n == 1 and weights is None:
        x = data[0]
        if not hasattr(x, "as_integer_ratio") and not hasattr(x, "numerator"):
            raise TypeError("unsupported type")
        if x < 0:
            raise StatisticsError(message)
        return x
    if weights is None:
        weights = [1] * n
        n, d = n, 1
    else:
        if iter(weights) is weights:
            weights = list(weights)
        if len(weights) != n:
            raise StatisticsError("Number of weights does not match data size")
        _, n, d, _ = _sum(_fail_negative(weights, message))
    try:
        kind, n2, d2, _ = _sum(
            [w / x if w else 0
             for w, x in zip(weights, _fail_negative(data, message))])
    except ZeroDivisionError:
        return 0
    if n2 <= 0:
        raise StatisticsError("Weighted sum must be positive")
    if d is None or d2 is None:
        return (n if d is None else n / d) / (n2 if d2 is None else n2 / d2)
    return _convert(n * d2, d * n2, kind)


# ---------------------------------------------------------------- the middle

def median(data):
    data = sorted(data)
    n = len(data)
    if n == 0:
        raise StatisticsError("no median for empty data")
    if n % 2 == 1:
        return data[n // 2]
    return (data[n // 2 - 1] + data[n // 2]) / 2


def median_low(data):
    data = sorted(data)
    if not data:
        raise StatisticsError("no median for empty data")
    return data[(len(data) - 1) // 2]


def median_high(data):
    data = sorted(data)
    if not data:
        raise StatisticsError("no median for empty data")
    return data[len(data) // 2]


def median_grouped(data, interval=1.0):
    data = sorted(data)
    n = len(data)
    if not n:
        raise StatisticsError("no median for empty data")
    x = data[n // 2]
    first = 0
    while data[first] < x:
        first += 1
    last = n // 2
    while last < n and data[last] == x:
        last += 1
    try:
        interval = float(interval)
        x = float(x)
    except ValueError:
        raise TypeError("Value cannot be converted to a float")
    return x - interval / 2.0 + interval * (n / 2 - first) / (last - first)


def _counted(data):
    counts = {}
    for x in data:
        counts[x] = counts.get(x, 0) + 1
    return counts


def mode(data):
    counts = _counted(data)
    if not counts:
        raise StatisticsError("no mode for empty data")
    return max(counts, key=counts.get)


def multimode(data):
    counts = _counted(data)
    most = max(counts.values(), default=0)
    return [x for x, n in counts.items() if n == most]


def quantiles(data, *, n=4, method="exclusive"):
    if n < 1:
        raise StatisticsError("n must be at least 1")
    data = sorted(data)
    size = len(data)
    if size < 2:
        if size == 1:
            return data * (n - 1)
        raise StatisticsError("must have at least one data point")
    result = []
    if method == "inclusive":
        for i in range(1, n):
            j, rest = divmod(i * (size - 1), n)
            result.append((data[j] * (n - rest) + data[j + 1] * rest) / n)
        return result
    if method == "exclusive":
        for i in range(1, n):
            j = min(max(i * (size + 1) // n, 1), size - 1)
            rest = i * (size + 1) - j * n
            result.append((data[j - 1] * (n - rest) + data[j] * rest) / n)
        return result
    raise ValueError(f"Unknown method: {method!r}")


# ---------------------------------------------------------------- the spread

def variance(data, xbar=None):
    kind, n, d, count, _ = _squares(data, xbar)
    if count < 2:
        raise StatisticsError("variance requires at least two data points")
    if d is None:
        return n / (count - 1)
    return _convert(n, d * (count - 1), kind)


def pvariance(data, mu=None):
    kind, n, d, count, _ = _squares(data, mu)
    if count < 1:
        raise StatisticsError("pvariance requires at least one data point")
    return n / count if d is None else _convert(n, d * count, kind)


def stdev(data, xbar=None):
    kind, n, d, count, _ = _squares(data, xbar)
    if count < 2:
        raise StatisticsError("stdev requires at least two data points")
    return _root_of(n, d and d * (count - 1), kind)


def pstdev(data, mu=None):
    kind, n, d, count, _ = _squares(data, mu)
    if count < 1:
        raise StatisticsError("pstdev requires at least one data point")
    return _root_of(n, d and d * count, kind)


# ---------------------------------------------------------------- two things

def covariance(x, y, /):
    n = len(x)
    if len(y) != n:
        raise StatisticsError("covariance requires that both inputs have same "
                              "number of data points")
    if n < 2:
        raise StatisticsError("covariance requires at least two data points")
    xbar = math.fsum(x) / n
    ybar = math.fsum(y) / n
    return math.sumprod([a - xbar for a in x], [b - ybar for b in y]) / (n - 1)


# The place of each number when they are sorted, from 1 on; the same for those
# that are the same.
def _ranks(data, start=1.0):
    pairs = sorted(zip(data, range(len(data))))
    result = [0] * len(pairs)
    i = 0
    while i < len(pairs):
        j = i
        while j < len(pairs) and pairs[j][0] == pairs[i][0]:
            j += 1
        for k in range(i, j):
            result[pairs[k][1]] = start + (i + j - 1) / 2
        i = j
    return result


def correlation(x, y, /, *, method="linear"):
    n = len(x)
    if len(y) != n:
        raise StatisticsError("correlation requires that both inputs have same "
                              "number of data points")
    if n < 2:
        raise StatisticsError("correlation requires at least two data points")
    if method not in {"linear", "ranked"}:
        raise ValueError(f"Unknown method: {method!r}")
    if method == "ranked":
        start = (n - 1) / -2
        x = _ranks(x, start)
        y = _ranks(y, start)
    else:
        xbar = math.fsum(x) / n
        ybar = math.fsum(y) / n
        x = [a - xbar for a in x]
        y = [b - ybar for b in y]
    both = math.sumprod(x, y)
    try:
        return both / _root_of_product(math.sumprod(x, x), math.sumprod(y, y))
    except ZeroDivisionError:
        raise StatisticsError("at least one of the inputs is constant") \
            from None


# sqrt(a * b) for two numbers with a point.
def _root_of_product(a, b):
    if not a * b:
        return math.sqrt(a * b)
    if not math.isfinite(a * b):
        return math.sqrt(a) * math.sqrt(b)
    c, d = a.as_integer_ratio()
    e, f = b.as_integer_ratio()
    return _root(c * e, d * f)


_line = None


def linear_regression(x, y, /, *, proportional=False):
    global _line
    n = len(x)
    if len(y) != n:
        raise StatisticsError("linear regression requires that both inputs "
                              "have same number of data points")
    if n < 2:
        raise StatisticsError("linear regression requires at least two data "
                              "points")
    if not proportional:
        xbar = math.fsum(x) / n
        ybar = math.fsum(y) / n
        x = [a - xbar for a in x]
        y = [b - ybar for b in y]
    both = math.sumprod(x, y) + 0.0
    alone = math.sumprod(x, x)
    try:
        slope = both / alone
    except ZeroDivisionError:
        raise StatisticsError("x is constant")
    intercept = 0.0 if proportional else ybar - slope * xbar
    if _line is None:
        from collections import namedtuple
        _line = namedtuple("LinearRegression", ("slope", "intercept"))
    return _line(slope=slope, intercept=intercept)


# ---------------------------------------------------------------- the bell curve

# Michael J. Wichura: The Percentage Points of the Normal Distribution,
# algorithm AS 241 (Applied Statistics 37, 1988), PPND16.
_MIDDLE = ((2.5090809287301226727e+3, 3.3430575583588128105e+4,
            6.7265770927008700853e+4, 4.5921953931549871457e+4,
            1.3731693765509461125e+4, 1.9715909503065514427e+3,
            1.3314166789178437745e+2, 3.3871328727963666080e+0),
           (5.2264952788528545610e+3, 2.8729085735721942674e+4,
            3.9307895800092710610e+4, 2.1213794301586595867e+4,
            5.3941960214247511077e+3, 6.8718700749205790830e+2,
            4.2313330701600911252e+1, 1.0))
_NEAR = ((7.74545014278341407640e-4, 2.27238449892691845833e-2,
          2.41780725177450611770e-1, 1.27045825245236838258e+0,
          3.64784832476320460504e+0, 5.76949722146069140550e+0,
          4.63033784615654529590e+0, 1.42343711074968357734e+0),
         (1.05075007164441684324e-9, 5.47593808499534494600e-4,
          1.51986665636164571966e-2, 1.48103976427480074590e-1,
          6.89767334985100004550e-1, 1.67638483018380384940e+0,
          2.05319162663775882187e+0, 1.0))
_FAR = ((2.01033439929228813265e-7, 2.71155556874348757815e-5,
         1.24266094738807843860e-3, 2.65321895265761230930e-2,
         2.96560571828504891230e-1, 1.78482653991729133580e+0,
         5.46378491116411436990e+0, 6.65790464350110377720e+0),
        (2.04426310338993978564e-15, 1.42151175831644588870e-7,
         1.84631831751005468180e-5, 7.86869131145613259100e-4,
         1.48753612908506148525e-2, 1.36929880922735805310e-1,
         5.99832206555887937690e-1, 1.0))


def _polynomial(numbers, x):
    r = numbers[0]
    for c in numbers[1:]:
        r = r * x + c
    return r


def _inverse(p, mu, sigma):
    q = p - 0.5
    if math.fabs(q) <= 0.425:
        r = 0.180625 - q * q
        x = _polynomial(_MIDDLE[0], r) * q / _polynomial(_MIDDLE[1], r)
        return mu + x * sigma
    r = math.sqrt(-math.log(p if q <= 0.0 else 1.0 - p))
    if r <= 5.0:
        r -= 1.6
        x = _polynomial(_NEAR[0], r) / _polynomial(_NEAR[1], r)
    else:
        r -= 5.0
        x = _polynomial(_FAR[0], r) / _polynomial(_FAR[1], r)
    if q < 0.0:
        x = -x
    return mu + x * sigma


class NormalDist:
    """Numbers around a mean, most of them near it."""

    __slots__ = ("_mu", "_sigma")

    def __init__(self, mu=0.0, sigma=1.0):
        if sigma < 0.0:
            raise StatisticsError("sigma must be non-negative")
        self._mu = float(mu)
        self._sigma = float(sigma)

    @classmethod
    def from_samples(cls, data):
        kind, n, d, count, middle = _squares(data)
        if count < 2:
            raise StatisticsError("stdev requires at least two data points")
        return cls(float(middle), float(_root_of(n, d and d * (count - 1),
                                                 float)))

    def samples(self, n, *, seed=None):
        import random
        source = random.random if seed is None else random.Random(seed).random
        return [_inverse(source(), self._mu, self._sigma) for _ in range(n)]

    def pdf(self, x):
        square = self._sigma * self._sigma
        if not square:
            raise StatisticsError("pdf() not defined when sigma is zero")
        away = x - self._mu
        return math.exp(away * away / (-2.0 * square)) \
            / math.sqrt(math.tau * square)

    def cdf(self, x):
        if not self._sigma:
            raise StatisticsError("cdf() not defined when sigma is zero")
        return 0.5 * (1.0 + math.erf((x - self._mu)
                                     / (self._sigma * 1.4142135623730951)))

    def inv_cdf(self, p):
        if p <= 0.0 or p >= 1.0:
            raise StatisticsError("p must be in the range 0.0 < p < 1.0")
        return _inverse(p, self._mu, self._sigma)

    def quantiles(self, n=4):
        return [self.inv_cdf(i / n) for i in range(1, n)]

    def overlap(self, other):
        if not isinstance(other, NormalDist):
            raise TypeError("Expected another NormalDist instance")
        x, y = self, other
        if (y._sigma, y._mu) < (x._sigma, x._mu):
            x, y = y, x
        a, b = x.variance, y.variance
        if not a or not b:
            raise StatisticsError("overlap() not defined when sigma is zero")
        dv = b - a
        dm = math.fabs(y._mu - x._mu)
        if not dv:
            return math.erfc(dm / (2.0 * x._sigma * 1.4142135623730951))
        s = x._mu * b - y._mu * a
        t = x._sigma * y._sigma * math.sqrt(dm * dm + dv * math.log(b / a))
        x1 = (s + t) / dv
        x2 = (s - t) / dv
        return 1.0 - (math.fabs(y.cdf(x1) - x.cdf(x1))
                      + math.fabs(y.cdf(x2) - x.cdf(x2)))

    def zscore(self, x):
        if not self._sigma:
            raise StatisticsError("zscore() not defined when sigma is zero")
        return (x - self._mu) / self._sigma

    @property
    def mean(self):
        return self._mu

    @property
    def median(self):
        return self._mu

    @property
    def mode(self):
        return self._mu

    @property
    def stdev(self):
        return self._sigma

    @property
    def variance(self):
        return self._sigma * self._sigma

    def __add__(self, other):
        if isinstance(other, NormalDist):
            return NormalDist(self._mu + other._mu,
                              math.hypot(self._sigma, other._sigma))
        return NormalDist(self._mu + other, self._sigma)

    def __sub__(self, other):
        if isinstance(other, NormalDist):
            return NormalDist(self._mu - other._mu,
                              math.hypot(self._sigma, other._sigma))
        return NormalDist(self._mu - other, self._sigma)

    def __mul__(self, other):
        return NormalDist(self._mu * other, self._sigma * math.fabs(other))

    def __truediv__(self, other):
        return NormalDist(self._mu / other, self._sigma / math.fabs(other))

    def __pos__(self):
        return NormalDist(self._mu, self._sigma)

    def __neg__(self):
        return NormalDist(-self._mu, self._sigma)

    __radd__ = __add__

    def __rsub__(self, other):
        return -(self - other)

    __rmul__ = __mul__

    def __eq__(self, other):
        if not isinstance(other, NormalDist):
            return NotImplemented
        return self._mu == other._mu and self._sigma == other._sigma

    def __hash__(self):
        return hash((self._mu, self._sigma))

    def __repr__(self):
        return f"{type(self).__name__}(mu={self._mu!r}, sigma={self._sigma!r})"
