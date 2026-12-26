#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <strings.h>

static int by_value(const void *a, const void *b) {
  int x = *(const int *)a, y = *(const int *)b;
  return (x > y) - (x < y);
}
static int by_text(const void *a, const void *b) {
  return strcmp(*(char *const *)a, *(char *const *)b);
}
struct person { char name[20]; int age; double height; };
static int by_age(const void *a, const void *b) {
  return ((const struct person *)a)->age - ((const struct person *)b)->age;
}

int main(void) {
  char buffer[100] = "Hello";
  strcat(buffer, ", ");
  strncat(buffer, "worldly things", 5);
  printf("%s %zu\n", buffer, strlen(buffer));
  printf("%d %d %d\n", strcmp("abc", "abd") < 0, strcmp("b", "a") > 0, strcmp("x", "x"));
  printf("%s|%s|%s\n", strchr(buffer, 'w'), strrchr(buffer, 'l'), strstr(buffer, "lo"));
  printf("%zu %zu\n", strspn("112233abc", "123"), strcspn("abc,def", ",;"));
  char text[] = "a,b;;c d";
  for (char *t = strtok(text, ",; "); t != NULL; t = strtok(NULL, ",; ")) printf("[%s]", t);
  printf("\n");
  int numbers[] = {5, 3, 9, 1, 7, 3, 0, -4};
  int n = sizeof numbers / sizeof numbers[0];
  qsort(numbers, n, sizeof numbers[0], by_value);
  for (int i = 0; i < n; i++) printf("%d ", numbers[i]);
  printf("\n");
  int key = 7;
  int *found = bsearch(&key, numbers, n, sizeof(int), by_value);
  printf("found at %ld\n", (long)(found - numbers));
  const char *words[] = {"pear", "apple", "fig", "banana"};
  qsort(words, 4, sizeof words[0], by_text);
  for (int i = 0; i < 4; i++) printf("%s ", words[i]);
  printf("\n");
  struct person people[] = {{"Ann", 31, 1.7}, {"Bob", 25, 1.82}, {"Cid", 40, 1.65}};
  qsort(people, 3, sizeof people[0], by_age);
  for (int i = 0; i < 3; i++) printf("%-5s %d %.2f\n", people[i].name, people[i].age, people[i].height);
  printf("%d %ld %lld %f\n", atoi("  42abc"), atol("-123456789012"), atoll("99"), atof("3.25e2"));
  char *end;
  long l1 = strtol("0x1fz", &end, 16);
  printf("%ld %s\n", l1, end);
  l1 = strtol("0777 rest", &end, 0);
  printf("%ld %s\n", l1, end);
  printf("%lu\n", strtoul("4294967295", NULL, 10));
  double d1 = strtod("1.5e3xyz", &end);
  printf("%g %s\n", d1, end);
  printf("%d %d %d\n", isalpha('a') != 0, isdigit('x') != 0, toupper('q'));
  int *p = malloc(10 * sizeof *p);
  for (int i = 0; i < 10; i++) p[i] = i * i;
  p = realloc(p, 20 * sizeof *p);
  for (int i = 10; i < 20; i++) p[i] = -i;
  int s = 0;
  for (int i = 0; i < 20; i++) s += p[i];
  printf("%d\n", s);
  free(p);
  char *copy = strdup("copied");
  memset(copy, 'x', 2);
  puts(copy);
  free(copy);
  srand(42);
  printf("%d %d %d\n", rand(), rand() % 100, rand() % 6 + 1);
  div_t d = div(17, 5);
  printf("%d %d %d %ld\n", d.quot, d.rem, abs(-5), labs(-7L));
  printf("%d\n", strcasecmp("HeLLo", "hEllO"));
  int c = 'A';
  switch (c) { case 'A': printf("A\n"); /* falls */ case 'B': printf("B\n"); break; default: printf("?\n"); }
  char line[32];
  snprintf(line, sizeof line, "%d-%02d-%02d", 2026, 3, 7);
  puts(line);
  printf("%s\n", getenv("NO_SUCH_VARIABLE") ? "set" : "not set");
  return 3;
}
