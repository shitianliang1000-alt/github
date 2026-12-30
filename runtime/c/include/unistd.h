#pragma once
#include <sys/types.h>

#define NULL ((void *)0)
#define STDIN_FILENO 0
#define STDOUT_FILENO 1
#define STDERR_FILENO 2
#define F_OK 0
#define X_OK 1
#define W_OK 2
#define R_OK 4
#define SEEK_SET 0
#define SEEK_CUR 1
#define SEEK_END 2
#define _SC_PAGESIZE 30
#define _SC_NPROCESSORS_CONF 83
#define _SC_NPROCESSORS_ONLN 84

unsigned int sleep(unsigned int __seconds);
int usleep(unsigned int __microseconds);
pid_t getpid(void);
pid_t getppid(void);
uid_t getuid(void);
uid_t geteuid(void);
gid_t getgid(void);
ssize_t read(int __fd, void *__into, size_t __size);
ssize_t write(int __fd, const void *__from, size_t __size);
int close(int __fd);
off_t lseek(int __fd, off_t __offset, int __from);
int unlink(const char *__path);
int rmdir(const char *__path);
int access(const char *__path, int __mode);
int isatty(int __fd);
char *getcwd(char *__into, size_t __size);
int chdir(const char *__path);
void _exit(int __code) __attribute__((noreturn));
long sysconf(int __name);
int gethostname(char *__into, size_t __size);
