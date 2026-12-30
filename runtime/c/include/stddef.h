/* The standard headers for C programs that Osumium runs. The functions are
   written in Osumium: see the files in runtime/c. */
#pragma once

typedef unsigned long size_t;
typedef long ptrdiff_t;
typedef int wchar_t;
typedef struct { long long __ll; long double __ld; } max_align_t;

#define NULL ((void *)0)
#define offsetof(type, member) __builtin_offsetof(type, member)
