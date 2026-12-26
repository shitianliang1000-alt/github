#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
  int a, b; char word[20]; double d; char c;
  printf("two numbers: ");
  if (scanf("%d %d", &a, &b) != 2) return 1;
  printf("%d\n", a + b);
  scanf("%19s", word);
  scanf("%lf", &d);
  scanf(" %c", &c);
  printf("%s %g %c\n", word, d, c);
  int h, m;
  if (scanf("%d:%d", &h, &m) == 2) printf("%02d.%02d\n", h, m);
  char set[10];
  scanf(" %9[a-c]", set);
  printf("%s\n", set);
  getchar();
  char line[80];
  while (fgets(line, sizeof line, stdin)) {
    printf("<%s>", line);
  }
  printf("\n%d %d\n", feof(stdin) != 0, scanf("%d", &a));
  int x, y, n;
  int got = sscanf("12abc", "%d%n%d", &x, &n, &y);
  printf("%d %d %d\n", got, x, n);
  got = sscanf("0x1A 077 -5", "%i %i %i", &x, &y, &n);
  printf("%d %d %d %d\n", got, x, y, n);
  float f; long l; short s; unsigned u;
  got = sscanf("1.5 123456789012 -7 4000000000", "%f %ld %hd %u", &f, &l, &s, &u);
  printf("%d %f %ld %d %u\n", got, f, l, s, u);
  for (int i = 1; i < argc; i++) printf("arg %d: %s\n", i, argv[i]);
  fprintf(stderr, "to stderr\n");
  return 0;
}
