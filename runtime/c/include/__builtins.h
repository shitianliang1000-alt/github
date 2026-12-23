/* What gcc knows without a header: __builtin_clz and so on. */
#pragma once

int __clz(unsigned int __x);
int __clzl(unsigned long __x);
int __clzll(unsigned long long __x);
int __ctz(unsigned int __x);
int __ctzl(unsigned long __x);
int __ctzll(unsigned long long __x);
int __clrsb(int __x);
int __clrsbl(long __x);
int __clrsbll(long long __x);
int __popcount(unsigned int __x);
int __popcountl(unsigned long __x);
int __popcountll(unsigned long long __x);
int __parity(unsigned int __x);
int __parityl(unsigned long __x);
int __parityll(unsigned long long __x);
unsigned short __bswap16(unsigned short __x);
unsigned int __bswap32(unsigned int __x);
unsigned long __bswap64(unsigned long __x);
int __overflow(int __operation, unsigned long __a, unsigned long __b, void *__into);
