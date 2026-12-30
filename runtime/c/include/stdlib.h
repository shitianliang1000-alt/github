#pragma once

typedef unsigned long size_t;
typedef int wchar_t;
typedef struct { int quot; int rem; } div_t;
typedef struct { long quot; long rem; } ldiv_t;
typedef struct { long long quot; long long rem; } lldiv_t;

#define NULL ((void *)0)
#define EXIT_SUCCESS 0
#define EXIT_FAILURE 1
#define RAND_MAX 2147483647
#define MB_CUR_MAX 1

void *malloc(size_t __size);
void *calloc(size_t __count, size_t __size);
void *realloc(void *__p, size_t __size);
void *reallocarray(void *__p, size_t __count, size_t __size);
void free(void *__p);
void *aligned_alloc(size_t __alignment, size_t __size);
int posix_memalign(void **__p, size_t __alignment, size_t __size);

int atoi(const char *__text);
long atol(const char *__text);
long long atoll(const char *__text);
double atof(const char *__text);
long strtol(const char *__text, char **__end, int __base);
unsigned long strtoul(const char *__text, char **__end, int __base);
long long strtoll(const char *__text, char **__end, int __base);
unsigned long long strtoull(const char *__text, char **__end, int __base);
double strtod(const char *__text, char **__end);
float strtof(const char *__text, char **__end);
long double strtold(const char *__text, char **__end);
int abs(int __n);
long labs(long __n);
long long llabs(long long __n);
div_t div(int __a, int __b);
ldiv_t ldiv(long __a, long __b);
lldiv_t lldiv(long long __a, long long __b);

int rand(void);
void srand(unsigned int __seed);
int rand_r(unsigned int *__seed);
long random(void);
void srandom(unsigned int __seed);
double drand48(void);
long lrand48(void);
void srand48(long __seed);

void qsort(void *__base, size_t __count, size_t __size, int (*__compare)(const void *, const void *));
void qsort_r(void *__base, size_t __count, size_t __size, int (*__compare)(const void *, const void *, void *), void *__more);
void *bsearch(const void *__key, const void *__base, size_t __count, size_t __size, int (*__compare)(const void *, const void *));

void exit(int __code) __attribute__((noreturn));
void _Exit(int __code) __attribute__((noreturn));
void quick_exit(int __code) __attribute__((noreturn));
void abort(void) __attribute__((noreturn));
int atexit(void (*__f)(void));
int at_quick_exit(void (*__f)(void));
char *getenv(const char *__name);
int setenv(const char *__name, const char *__value, int __replace);
int unsetenv(const char *__name);
int putenv(char *__text);
int system(const char *__command);

int mblen(const char *__text, size_t __n);
int mbtowc(wchar_t *__into, const char *__text, size_t __n);
int wctomb(char *__into, wchar_t __c);
size_t mbstowcs(wchar_t *__into, const char *__text, size_t __n);
size_t wcstombs(char *__into, const wchar_t *__text, size_t __n);

#define alloca(size) __builtin_alloca(size)
