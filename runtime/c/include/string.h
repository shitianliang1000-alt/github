#pragma once
#include <strings.h>

#define NULL ((void *)0)

size_t strlen(const char *__text);
size_t strnlen(const char *__text, size_t __most);
char *strcpy(char *__into, const char *__from);
char *strncpy(char *__into, const char *__from, size_t __n);
char *stpcpy(char *__into, const char *__from);
char *stpncpy(char *__into, const char *__from, size_t __n);
char *strcat(char *__into, const char *__from);
char *strncat(char *__into, const char *__from, size_t __n);
size_t strlcpy(char *__into, const char *__from, size_t __size);
size_t strlcat(char *__into, const char *__from, size_t __size);
int strcmp(const char *__a, const char *__b);
int strncmp(const char *__a, const char *__b, size_t __n);
int strcoll(const char *__a, const char *__b);
size_t strxfrm(char *__into, const char *__from, size_t __n);
char *strchr(const char *__text, int __c);
char *strrchr(const char *__text, int __c);
char *strchrnul(const char *__text, int __c);
char *strstr(const char *__text, const char *__part);
char *strcasestr(const char *__text, const char *__part);
size_t strspn(const char *__text, const char *__set);
size_t strcspn(const char *__text, const char *__set);
char *strpbrk(const char *__text, const char *__set);
char *strtok(char *__text, const char *__set);
char *strtok_r(char *__text, const char *__set, char **__rest);
char *strsep(char **__text, const char *__set);
char *strdup(const char *__text);
char *strndup(const char *__text, size_t __n);
char *strerror(int __number);
char *strerror_r(int __number, char *__into, size_t __size);
char *strsignal(int __number);
void *memcpy(void *__into, const void *__from, size_t __n);
void *memmove(void *__into, const void *__from, size_t __n);
void *mempcpy(void *__into, const void *__from, size_t __n);
void *memset(void *__into, int __byte, size_t __n);
int memcmp(const void *__a, const void *__b, size_t __n);
void *memchr(const void *__from, int __byte, size_t __n);
void *memrchr(const void *__from, int __byte, size_t __n);
void *memmem(const void *__from, size_t __n, const void *__part, size_t __size);
