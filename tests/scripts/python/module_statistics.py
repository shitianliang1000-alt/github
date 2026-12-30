# The module statistics.
import statistics as st
from statistics import *
from fractions import Fraction as F
import math, random
def t(f, *a, **k):
    try: print(f.__name__, repr(f(*a, **k)))
    except Exception as e: print(f.__name__, type(e).__name__, e)
random.seed(3)
sets = [[1, 2, 3, 4], [1, 2, 3], [1.5, 2.5, 2.5, 2.75, 3.25, 4.75], [2.5, 0.1, 0.2, 0.3], [F(1, 3), F(1, 6)], [1, F(1, 2)], [1.0, F(1, 2)], [True, False, True], [5], [], [1e308, 1e308, -1e308], [1e-320, 3e-320], [float("inf"), 1], [float("inf"), float("-inf")], [float("nan"), 1.0], [10**30, 1, 3], [random.gauss(100, 15) for i in range(50)], [random.random() * 10 ** random.randint(-5, 5) for i in range(40)], [0, 0, 0], [0.1] * 10, ["a", "b"], [-3, 7, 7, 1, -3], range(1, 11), [1e200, 2e200], [1e-200, 3e-200]]
for d in sets:
    print(str(d)[:60])
    for f in (mean, fmean, geometric_mean, harmonic_mean, median, median_low, median_high, median_grouped, mode, multimode, quantiles, variance, stdev, pvariance, pstdev): t(f, d)
t(mean, iter([1, 2, 4])); t(stdev, iter([1, 2, 4])); t(fmean, iter([1, 2, 4])); t(fmean, [85, 92, 83, 91], [0.20, 0.20, 0.30, 0.30]); t(fmean, [1, 2], [1]); t(fmean, [1, 2], [0, 0]); t(harmonic_mean, [40, 60], weights=[5, 30]); t(harmonic_mean, [40, 0]); t(harmonic_mean, [40, 60], weights=[0, 0]); t(harmonic_mean, [-1, 2]); t(harmonic_mean, [1, 2], weights=[1]); t(harmonic_mean, [2.5, 3, 10]); t(harmonic_mean, [F(1, 3), 2]); t(harmonic_mean, [float('inf'), 1]); t(harmonic_mean, [1, 2.5], weights=[F(1, 3), 2]); t(harmonic_mean, [1, float('nan')]); t(harmonic_mean, [1, 2], weights=[1, float('inf')])
t(mode, ["red", "blue", "blue"]); t(multimode, "aabbbbccddddeeffffgg"); t(mode, "aabb")
for n in (1, 2, 3, 4, 10, 0): t(quantiles, [105, 129, 87, 86, 111, 111, 89, 81, 108, 92, 110], n=n); t(quantiles, [105, 129, 87, 86, 111], n=n, method="inclusive")
t(quantiles, [1, 2], method="x"); t(variance, [1, 2, 4], 2); t(pvariance, [1, 2, 4], 7 / 3); t(stdev, [1, 2, 4], xbar=2.5); t(median_grouped, [1, 3, 3, 5, 7], 2); t(median_grouped, [52, 52, 53, 54])
x = [1, 2, 3, 4, 5, 6, 7, 8, 9]; y = [1, 2, 3, 1, 2, 3, 1, 2, 3.5]
t(covariance, x, y); t(correlation, x, y); t(correlation, x, y, method="ranked"); t(correlation, x, [1] * 9); t(correlation, [1], [1]); t(correlation, x, [1]); t(linear_regression, x, y); t(linear_regression, x, y, proportional=True); t(linear_regression, [1, 1], [2, 3]); t(correlation, x, y, method="x")
slope, intercept = linear_regression([1971, 1975, 1979, 1982, 1983], [1, 2, 3, 4, 5]); print(slope, intercept, linear_regression(x, y).slope)
n = NormalDist(100, 15); print(n, n.mean, n.stdev, n.variance, n.median, n.mode, hash(n) == hash(NormalDist(100, 15)), n == NormalDist(100, 15), n + 5, 5 - n, n * 2, n / 3, -n, +n, n + NormalDist(1, 2), n - NormalDist(1, 2))
for x in (0, 50, 99.5, 100, 130, 300): print(n.pdf(x), n.cdf(x), n.zscore(x))
for p in (1e-300, 1e-20, 0.001, 0.05, 0.2, 0.5, 0.7, 0.95, 0.99999): print(n.inv_cdf(p), NormalDist().inv_cdf(p))
t(n.inv_cdf, 0); t(NormalDist, 0, -1); t(NormalDist(1, 0).pdf, 1); t(n.quantiles, 5); t(n.overlap, NormalDist(110, 20)); t(n.overlap, NormalDist(110, 15)); t(n.overlap, 5); t(NormalDist.from_samples, [1, 2, 4.5]); t(n.samples, 3, seed=5); t(NormalDist.from_samples, [1])
print(StatisticsError.__mro__, sorted(st.__all__)[:3])
