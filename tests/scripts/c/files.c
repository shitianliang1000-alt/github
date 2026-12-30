#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <time.h>
#include <sys/stat.h>
#include <unistd.h>
#include <wchar.h>
#include <locale.h>
#include <signal.h>
#include <stdarg.h>
#include <limits.h>
#include <float.h>
#include <stdint.h>
#include <inttypes.h>

static void bye(void) { printf("bye\n"); }
static void on_signal(int n) { printf("signal %d\n", n); }
static int sum(int n, ...) {
  va_list list; va_start(list, n);
  int s = 0;
  for (int i = 0; i < n; i++) s += va_arg(list, int);
  va_end(list);
  return s;
}
static void say(const char *format, ...) {
  va_list list; va_start(list, format);
  vprintf(format, list);
  va_end(list);
}
int main(void) {
  atexit(bye);
  FILE *f = fopen("f1.txt", "w");
  if (!f) { perror("f1.txt"); return 1; }
  fprintf(f, "line %d\n", 1);
  fputs("line 2\n", f);
  fputc('x', f);
  fwrite("abcdef\n", 1, 7, f);
  printf("%ld\n", ftell(f));
  fclose(f);
  f = fopen("f1.txt", "r");
  char line[100];
  while (fgets(line, sizeof line, f)) printf("%s", line);
  rewind(f);
  int c, n = 0;
  while ((c = fgetc(f)) != EOF) n += c;
  printf("%d\n", n);
  fseek(f, 5, SEEK_SET);
  printf("%c %ld\n", fgetc(f), ftell(f));
  ungetc('Z', f);
  printf("%c\n", fgetc(f));
  fclose(f);
  f = fopen("f1.txt", "a+");
  fprintf(f, "more\n");
  fseek(f, 0, SEEK_END);
  printf("size %ld\n", ftell(f));
  fclose(f);
  struct stat st;
  int found = stat("f1.txt", &st);
  printf("%d %ld\n", found, (long)st.st_size);
  printf("%d\n", remove("f1.txt"));
  f = fopen("no/such/file", "r");
  printf("%p %d %s\n", (void *)f, errno, strerror(errno));
  time_t t = 1700000000;
  struct tm *tm = gmtime(&t);
  char text[100];
  strftime(text, sizeof text, "%Y-%m-%d %H:%M:%S %a %A %b %B %j %U %W %V %G %y %I %p %e", tm);
  puts(text);
  printf("%s", asctime(tm));
  tm->tm_mon += 14; tm->tm_mday = 35;
  time_t u = timegm(tm);
  printf("%ld %d-%d-%d\n", (long)u, tm->tm_year + 1900, tm->tm_mon + 1, tm->tm_mday);
  tm = localtime(&t);
  strftime(text, sizeof text, "%c %z %Z", tm);
  puts(text);
  printf("%d %d\n", sum(3, 1, 2, 3), sum(0));
  say("%s %d %.1f\n", "va", 7, 2.5);
  signal(SIGUSR1, on_signal);
  raise(SIGUSR1);
  printf("%d %d %ld %lu\n", INT_MAX, INT_MIN, LONG_MAX, ULONG_MAX);
  printf("%g %g %d\n", DBL_MAX, FLT_EPSILON, DBL_DIG);
  int64_t big = INT64_C(9007199254740993);
  printf("%" PRId64 " %" PRIu32 " %" PRIx64 "\n", big, UINT32_MAX, (uint64_t)255);
  wchar_t *w = L"wide";
  printf("%zu %ls\n", wcslen(w), w);
  fflush(stdout);
  printf("%s\n", strerror(9999));
  char *line2 = NULL; size_t size = 0;
  printf("%zd\n", getline(&line2, &size, stdin));
  printf("%s|\n", line2);
  free(line2);
  exit(7);
}
