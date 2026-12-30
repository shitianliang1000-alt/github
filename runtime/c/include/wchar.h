#pragma once
#include <stddef.h>
#include <stdio.h>

typedef unsigned int wint_t;

#define WEOF 0xffffffffu

size_t wcslen(const wchar_t *__text);
wchar_t *wcscpy(wchar_t *__into, const wchar_t *__from);
wchar_t *wcsncpy(wchar_t *__into, const wchar_t *__from, size_t __n);
wchar_t *wcscat(wchar_t *__into, const wchar_t *__from);
int wcscmp(const wchar_t *__a, const wchar_t *__b);
int wcsncmp(const wchar_t *__a, const wchar_t *__b, size_t __n);
wchar_t *wcschr(const wchar_t *__text, wchar_t __c);
int wprintf(const wchar_t *__format, ...);
int fwprintf(FILE *__stream, const wchar_t *__format, ...);
int swprintf(wchar_t *__into, size_t __size, const wchar_t *__format, ...);
wint_t putwchar(wchar_t __c);
int fputws(const wchar_t *__text, FILE *__stream);
wint_t btowc(int __c);
