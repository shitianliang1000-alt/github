#pragma once

typedef unsigned long size_t;
typedef long time_t;
typedef long clock_t;
typedef int clockid_t;

struct tm {
  int tm_sec;
  int tm_min;
  int tm_hour;
  int tm_mday;
  int tm_mon;
  int tm_year;
  int tm_wday;
  int tm_yday;
  int tm_isdst;
  long tm_gmtoff;
  const char *tm_zone;
};

struct timespec {
  time_t tv_sec;
  long tv_nsec;
};

#define NULL ((void *)0)
#define CLOCKS_PER_SEC ((clock_t)1000000)
#define CLOCK_REALTIME 0
#define CLOCK_MONOTONIC 1
#define CLOCK_PROCESS_CPUTIME_ID 2
#define CLOCK_THREAD_CPUTIME_ID 3
#define CLOCK_MONOTONIC_RAW 4
#define TIME_UTC 1

time_t time(time_t *__into);
clock_t clock(void);
double difftime(time_t __a, time_t __b);
time_t mktime(struct tm *__t);
time_t timegm(struct tm *__t);
struct tm *localtime(const time_t *__t);
struct tm *localtime_r(const time_t *__t, struct tm *__into);
struct tm *gmtime(const time_t *__t);
struct tm *gmtime_r(const time_t *__t, struct tm *__into);
char *asctime(const struct tm *__t);
char *asctime_r(const struct tm *__t, char *__into);
char *ctime(const time_t *__t);
char *ctime_r(const time_t *__t, char *__into);
size_t strftime(char *__into, size_t __size, const char *__format, const struct tm *__t);
int clock_gettime(clockid_t __which, struct timespec *__into);
int clock_getres(clockid_t __which, struct timespec *__into);
int nanosleep(const struct timespec *__t, struct timespec *__rest);
void tzset(void);
