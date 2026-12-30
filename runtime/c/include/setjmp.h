#pragma once

typedef struct { long __place[8]; } jmp_buf[1];
typedef jmp_buf sigjmp_buf;

int setjmp(jmp_buf __at);
void longjmp(jmp_buf __at, int __value) __attribute__((noreturn));
