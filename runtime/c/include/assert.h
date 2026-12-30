/* This one can be included again, with or without NDEBUG. */
#undef assert
#ifdef NDEBUG
#define assert(condition) ((void)0)
#else
#define assert(condition) \
  ((condition) ? (void)0 : __assert_fail(#condition, __FILE__, __LINE__, __func__))
#endif
#ifndef static_assert
#define static_assert _Static_assert
#endif
void __assert_fail(const char *__text, const char *__file, unsigned int __line, const char *__function) __attribute__((noreturn));
