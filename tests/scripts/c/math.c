#include <stdio.h>
#include <math.h>
#include <errno.h>
int main(void) {
  double v[] = {0.0, -0.0, 0.5, -0.5, 1.5, 2.5, -2.5, 1e10, -3.7, 3.2, 1e300, 1e-300, 0.1};
  for (int i = 0; i < 13; i++) {
    double x = v[i];
    printf("%g: %g %g %g %g %g %.15g\n", x, floor(x), ceil(x), trunc(x), round(x), rint(x), fabs(x));
  }
  for (int i = 0; i < 13; i++) {
    double x = v[i];
    printf("%g: %.14g %.14g %.14g %.14g %.14g\n", x, sqrt(fabs(x)), cbrt(x), sin(x), cos(x), atan(x));
  }
  printf("%.12g %.12g %.12g\n", pow(2, 10), pow(2, 0.5), pow(-2, 3));
  printf("%.12g %.12g %.12g %.12g\n", exp(1), log(10), log10(1000), log2(8));
  printf("%.12g %.12g %.12g\n", sinh(1), cosh(1), tanh(1));
  printf("%.12g %.12g %.12g\n", asinh(1), acosh(2), atanh(0.5));
  printf("%.12g %.12g %.12g\n", asin(0.5), acos(0.5), atan2(1, -1));
  printf("%.12g %.12g %.12g\n", hypot(3, 4), fmod(10, 3), fmod(-7.5, 2));
  printf("%.12g %.12g\n", remainder(10, 4), remainder(7, 4));
  printf("%.12g %.12g %.12g %.12g\n", erf(0.5), erfc(0.5), erf(2.5), erfc(5));
  printf("%.12g %.12g %.10g %.10g\n", tgamma(5), tgamma(0.5), lgamma(10), lgamma(100.5));
  printf("%.12g %.12g\n", expm1(1e-10), log1p(1e-10));
  int e; double m = frexp(100, &e); printf("%g %d %g\n", m, e, ldexp(0.75, 4));
  double w, f = modf(-3.75, &w); printf("%g %g\n", w, f);
  printf("%g %g %g\n", fmin(1, 2), fmax(1, 2), copysign(3, -1));
  printf("%ld %lld %ld\n", lround(2.5), llround(-2.5), lrint(2.5));
  printf("%f %f %f\n", sqrtf(2), sinf(1), powf(2, 0.5f));
  printf("%f %f %f\n", INFINITY, -INFINITY, NAN);
  printf("%d %d %d %d\n", isnan(NAN) != 0, isinf(INFINITY) != 0, isfinite(1.0) != 0, signbit(-1.0) != 0);
  errno = 0; double r = sqrt(-1); printf("%d %d\n", errno == EDOM, isnan(r) != 0);
  errno = 0; r = log(0); printf("%d %f\n", errno == ERANGE, r);
  errno = 0; r = exp(1000); printf("%d %f\n", errno == ERANGE, r);
  errno = 0; r = acos(2); printf("%d %d\n", errno == EDOM, isnan(r) != 0);
  printf("%.17g %.17g\n", nextafter(1, 2), fma(0.1, 10, -1));
  return 0;
}
