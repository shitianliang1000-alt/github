#pragma once

typedef unsigned long size_t;
typedef long ssize_t;
typedef long off_t;
typedef long fpos_t;
typedef struct _IO_FILE FILE;

#define NULL ((void *)0)
#define EOF (-1)
#define BUFSIZ 8192
#define FILENAME_MAX 4096
#define FOPEN_MAX 16
#define L_tmpnam 20
#define TMP_MAX 238328
#define SEEK_SET 0
#define SEEK_CUR 1
#define SEEK_END 2
#define _IOFBF 0
#define _IOLBF 1
#define _IONBF 2
#define stdin ((FILE *)1)
#define stdout ((FILE *)2)
#define stderr ((FILE *)3)

int printf(const char *__format, ...);
int fprintf(FILE *__stream, const char *__format, ...);
int sprintf(char *__into, const char *__format, ...);
int snprintf(char *__into, size_t __size, const char *__format, ...);
int dprintf(int __fd, const char *__format, ...);
int asprintf(char **__into, const char *__format, ...);
int vprintf(const char *__format, __builtin_va_list __list);
int vfprintf(FILE *__stream, const char *__format, __builtin_va_list __list);
int vsprintf(char *__into, const char *__format, __builtin_va_list __list);
int vsnprintf(char *__into, size_t __size, const char *__format, __builtin_va_list __list);
int vasprintf(char **__into, const char *__format, __builtin_va_list __list);
int scanf(const char *__format, ...);
int fscanf(FILE *__stream, const char *__format, ...);
int sscanf(const char *__from, const char *__format, ...);
int vscanf(const char *__format, __builtin_va_list __list);
int vfscanf(FILE *__stream, const char *__format, __builtin_va_list __list);
int vsscanf(const char *__from, const char *__format, __builtin_va_list __list);

int puts(const char *__text);
int fputs(const char *__text, FILE *__stream);
int putchar(int __c);
int putc(int __c, FILE *__stream);
int fputc(int __c, FILE *__stream);
int putchar_unlocked(int __c);
int getchar(void);
int getc(FILE *__stream);
int fgetc(FILE *__stream);
int getchar_unlocked(void);
int ungetc(int __c, FILE *__stream);
char *fgets(char *__into, int __size, FILE *__stream);
char *gets(char *__into);
ssize_t getline(char **__line, size_t *__size, FILE *__stream);
ssize_t getdelim(char **__line, size_t *__size, int __end, FILE *__stream);

FILE *fopen(const char *__path, const char *__mode);
FILE *freopen(const char *__path, const char *__mode, FILE *__stream);
FILE *fdopen(int __fd, const char *__mode);
int fclose(FILE *__stream);
int fflush(FILE *__stream);
size_t fread(void *__into, size_t __size, size_t __count, FILE *__stream);
size_t fwrite(const void *__from, size_t __size, size_t __count, FILE *__stream);
int fseek(FILE *__stream, long __offset, int __from);
long ftell(FILE *__stream);
void rewind(FILE *__stream);
int fseeko(FILE *__stream, off_t __offset, int __from);
off_t ftello(FILE *__stream);
int fgetpos(FILE *__stream, fpos_t *__position);
int fsetpos(FILE *__stream, const fpos_t *__position);
int feof(FILE *__stream);
int ferror(FILE *__stream);
void clearerr(FILE *__stream);
int fileno(FILE *__stream);
void perror(const char *__text);
int remove(const char *__path);
int rename(const char *__from, const char *__to);
FILE *tmpfile(void);
char *tmpnam(char *__into);
int setvbuf(FILE *__stream, char *__buffer, int __mode, size_t __size);
void setbuf(FILE *__stream, char *__buffer);
