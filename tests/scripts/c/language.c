/* Many things of the language. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <stdbool.h>
#include <stddef.h>

#define SQUARE(x) ((x) * (x))
#define SHOW(x) printf(#x " = %d\n", (x))
#define JOIN(a, b) a##b
#define MAX(a, b) ((a) > (b) ? (a) : (b))

typedef struct node { int value; struct node *next; } node;
typedef enum { RED, GREEN = 5, BLUE } color;
union mixed { int i; float f; unsigned char b[4]; };
struct bits { unsigned a : 3; unsigned b : 5; int c : 4; };
struct point { int x, y; };
struct line { struct point from, to; char name[8]; };

static node *push(node *list, int value) {
  node *n = malloc(sizeof *n);
  n->value = value; n->next = list;
  return n;
}
static struct point add(struct point a, struct point b) {
  struct point r = {a.x + b.x, a.y + b.y};
  return r;
}
static int apply(int (*f)(int, int), int a, int b) { return f(a, b); }
static int plus(int a, int b) { return a + b; }
static int minus(int a, int b) { return a - b; }
static int counter(void) { static int n = 10; return n++; }
static void swap(int *a, int *b) { int t = *a; *a = *b; *b = t; }
int global = 3, other[3] = {1, 2}, table[2][3] = {{1, 2, 3}, {4, 5, 6}};
const char *names[] = {"zero", "one", "two"};

int main(void) {
  node *list = NULL;
  for (int i = 0; i < 5; i++) list = push(list, i * i);
  for (node *n = list; n; n = n->next) printf("%d%s", n->value, n->next ? " -> " : "\n");
  while (list) { node *next = list->next; free(list); list = next; }
  color c = BLUE;
  printf("%d %d %d\n", RED, GREEN, c);
  union mixed m; m.f = 1.0f;
  printf("%x %d\n", m.i, m.b[3]);
  struct bits b = {5, 17, -3};
  b.a += 4;
  printf("%u %u %d %zu\n", b.a, b.b, b.c, sizeof b);
  struct point p = add((struct point){1, 2}, (struct point){.y = 5, .x = 3});
  printf("%d %d\n", p.x, p.y);
  struct line l = {{1, 2}, {3, 4}, "ab"}, copy = l;
  copy.to.x = 9;
  printf("%d %d %s %zu %zu\n", l.to.x, copy.to.x, copy.name, sizeof l, offsetof(struct line, to));
  printf("%d %d\n", apply(plus, 5, 3), apply(minus, 5, 3));
  int (*ops[2])(int, int) = {plus, minus};
  printf("%d\n", ops[1](10, 4));
  counter(); counter();
  printf("%d\n", counter());
  int a = 1, z = 2; swap(&a, &z); printf("%d %d\n", a, z);
  SHOW(SQUARE(4 + 1)); SHOW(MAX(3, 7));
  int JOIN(va, lue) = 12; SHOW(value);
  printf("%d %d %s\n", other[2], table[1][2], names[2]);
  int k = 5;
  k <<= 2; k |= 1; k ^= 8; k %= 7; printf("%d\n", k);
  unsigned u = 0; u--; printf("%u %d\n", u, u > 0);
  printf("%d %d %d\n", -7 / 2, -7 % 2, -7 >> 1);
  char ch = 200; unsigned char uc = 200; printf("%d %d\n", ch, uc);
  short s = 40000; printf("%d\n", s);
  long big = 1L << 40; int cut = (int)big; printf("%ld %d\n", big, cut);
  printf("%d %d\n", (int)3.99, (int)-3.99);
  printf("%f %f\n", 7 / 2 * 1.0, 7 / 2.0);
  for (int i = 0, j = 10; i < j; i++, j--) if (i == 3) { printf("%d %d\n", i, j); break; }
  int n = 0; do { n += 3; if (n == 6) continue; } while (n < 10); printf("%d\n", n);
  int total = 0;
  for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) { if (j == 1) goto next; total += i * j + 1; next:; }
  printf("%d\n", total);
  int vla[k + 3]; for (int i = 0; i < k + 3; i++) vla[i] = i; printf("%zu %d\n", sizeof vla / sizeof *vla, vla[k]);
  char *text = "a\tb\x41\101\n"; printf("%zu %s", strlen(text), text);
  printf("%s\n", "joined " "text");
  bool yes = 42; printf("%d %zu\n", yes, sizeof(bool));
  int arr[5] = {[2] = 7, 8}; printf("%d %d %d\n", arr[1], arr[2], arr[3]);
  int *q = arr + 4; printf("%ld %d\n", (long)(q - arr), *--q);
  printf("%d\n", ({ int t = 5; t * 2; }));
  printf("%s\n", _Generic(1.0f, int: "int", float: "float", default: "other"));
  switch (3) { case 1 ... 5: puts("range"); }
  int comma = (1, 2, 3); printf("%d\n", comma);
  printf("%d %d\n", 1 ? 2 : 3, !5);
  printf("%d\n", sizeof(char) + sizeof(short) == 3 && sizeof(long) == 8);
  global += table[0][1] * 2; printf("%d\n", global);
  printf("%.3f\n", (double)(float)0.1);
  return total;
}
