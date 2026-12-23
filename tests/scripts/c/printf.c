#include <stdio.h>
int main(void) {
  printf("Hello, world!\n");
  printf("%d %5d|%-5d|%05d %+d % d %x %X %#x %o %#o %u\n", 42, 42, 42, 42, 42, 42, 255, 255, 255, 8, 8, 4000000000u);
  printf("%ld %lld %lu %zu %hd %hhd\n", 1234567890123L, -5LL, 18446744073709551615UL, sizeof(int), (short)70000, (char)300);
  printf("%c%c%c %s %10s|%-10s|%.2s\n", 'a', 'b', 'c', "text", "right", "left", "cut");
  printf("%f %.2f %e %g %g %g %G\n", 3.14159, 2.5, 12345.678, 0.0001, 1e-5, 1e20, 1e-10);
  printf("%.0f %.0f %.0f %.1f %.3f\n", 0.5, 1.5, 2.5, 0.25, 1.0005);
  printf("%a %a %.3a\n", 1.0, 0.1, 3.14159);
  printf("%p %p\n", (void *)0, (void *)4096);
  printf("%%|%d%%|\n", 5);
  printf("%*d|%-*d|%.*f\n", 6, 1, 6, 2, 3, 1.23456);
  return 0;
}
