#pragma once

typedef double double_t;
typedef float float_t;

#define HUGE_VAL (__builtin_huge_val())
#define HUGE_VALF (__builtin_huge_valf())
#define HUGE_VALL (__builtin_huge_val())
#define INFINITY (__builtin_inff())
#define NAN (__builtin_nanf(""))

#define M_E 2.7182818284590452354
#define M_LOG2E 1.4426950408890736399
#define M_LOG10E 0.43429448190325182765
#define M_LN2 0.69314718055994530942
#define M_LN10 2.30258509299404568402
#define M_PI 3.14159265358979323846
#define M_PI_2 1.57079632679489661923
#define M_PI_4 0.78539816339744830962
#define M_1_PI 0.31830988618379067154
#define M_2_PI 0.63661977236758134308
#define M_2_SQRTPI 1.12837916709551257390
#define M_SQRT2 1.41421356237309504880
#define M_SQRT1_2 0.70710678118654752440

#define FP_NAN 0
#define FP_INFINITE 1
#define FP_ZERO 2
#define FP_SUBNORMAL 3
#define FP_NORMAL 4
#define FP_ILOGB0 (-2147483647 - 1)
#define FP_ILOGBNAN (-2147483647 - 1)
#define MATH_ERRNO 1
#define MATH_ERREXCEPT 2
#define math_errhandling 1

int __fpclassify(double __x);
int __fpclassifyf(float __x);
int __isnan(double __x);
int __isinf(double __x);
int __isfinite(double __x);
int __signbit(double __x);
#define fpclassify(x) (sizeof(x) == 4 ? __fpclassifyf(x) : __fpclassify(x))
#define isnan(x) __isnan(x)
#define isinf(x) __isinf(x)
#define isfinite(x) __isfinite(x)
#define isnormal(x) (fpclassify(x) == FP_NORMAL)
#define signbit(x) __signbit(x)
#define isgreater(x, y) ((x) > (y))
#define isgreaterequal(x, y) ((x) >= (y))
#define isless(x, y) ((x) < (y))
#define islessequal(x, y) ((x) <= (y))
#define islessgreater(x, y) ((x) < (y) || (x) > (y))
#define isunordered(x, y) (__isnan(x) || __isnan(y))

#define __ONE(name) \
  double name(double __x); float name##f(float __x); \
  long double name##l(long double __x);
#define __TWO(name) \
  double name(double __x, double __y); float name##f(float __x, float __y); \
  long double name##l(long double __x, long double __y);
#define __WHOLE(type, name) \
  type name(double __x); type name##f(float __x); \
  type name##l(long double __x);

__ONE(sqrt) __ONE(cbrt) __ONE(exp) __ONE(exp2) __ONE(expm1) __ONE(log)
__ONE(log2) __ONE(log10) __ONE(log1p) __ONE(logb) __ONE(sin) __ONE(cos)
__ONE(tan) __ONE(asin) __ONE(acos) __ONE(atan) __ONE(sinh) __ONE(cosh)
__ONE(tanh) __ONE(asinh) __ONE(acosh) __ONE(atanh) __ONE(fabs) __ONE(floor)
__ONE(ceil) __ONE(round) __ONE(trunc) __ONE(rint) __ONE(nearbyint) __ONE(erf)
__ONE(erfc) __ONE(tgamma) __ONE(lgamma)
__TWO(pow) __TWO(atan2) __TWO(hypot) __TWO(fmod) __TWO(remainder) __TWO(fmin)
__TWO(fmax) __TWO(fdim) __TWO(copysign) __TWO(nextafter)
__WHOLE(int, ilogb) __WHOLE(long, lround) __WHOLE(long long, llround)
__WHOLE(long, lrint) __WHOLE(long long, llrint)

double fma(double __x, double __y, double __z);
float fmaf(float __x, float __y, float __z);
long double fmal(long double __x, long double __y, long double __z);
double modf(double __x, double *__whole);
float modff(float __x, float *__whole);
long double modfl(long double __x, long double *__whole);
double frexp(double __x, int *__exponent);
float frexpf(float __x, int *__exponent);
long double frexpl(long double __x, int *__exponent);
double ldexp(double __x, int __n);
float ldexpf(float __x, int __n);
long double ldexpl(long double __x, int __n);
double scalbn(double __x, int __n);
float scalbnf(float __x, int __n);
long double scalbnl(long double __x, int __n);
double scalbln(double __x, long __n);
double nan(const char *__text);
float nanf(const char *__text);
void sincos(double __x, double *__sine, double *__cosine);

#undef __ONE
#undef __TWO
#undef __WHOLE
