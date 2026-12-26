#pragma once

struct lconv {
  char *decimal_point;
  char *thousands_sep;
  char *grouping;
  char *currency_symbol;
};

#define NULL ((void *)0)
#define LC_CTYPE 0
#define LC_NUMERIC 1
#define LC_TIME 2
#define LC_COLLATE 3
#define LC_MONETARY 4
#define LC_MESSAGES 5
#define LC_ALL 6

char *setlocale(int __category, const char *__name);
struct lconv *localeconv(void);
