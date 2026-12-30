# The library of C: which file of runtime/c has the code of each function,
# and which header a program has to include for it.

let FILES = {
  print: [
    "stdio.h",
    "printf fprintf sprintf snprintf vprintf vfprintf vsprintf vsnprintf dprintf puts putchar putc fputc fputs perror asprintf vasprintf putchar_unlocked"
  ],
  scan: [
    "stdio.h",
    "scanf fscanf sscanf vscanf vfscanf vsscanf getchar getc fgetc ungetc fgets gets getline getdelim getchar_unlocked"
  ],
  files: [
    "stdio.h",
    "fopen freopen fdopen fclose fflush fread fwrite fseek ftell rewind fseeko ftello fgetpos fsetpos feof ferror clearerr fileno remove rename tmpfile tmpnam setvbuf setbuf"
  ],
  memory: ["stdlib.h", "malloc calloc realloc free aligned_alloc posix_memalign reallocarray malloc_usable_size"],
  number: [
    "stdlib.h",
    "atoi atol atoll atof strtol strtoul strtoll strtoull strtod strtof strtold abs labs llabs div ldiv lldiv rand srand rand_r random srandom drand48 lrand48 srand48"
  ],
  ends: ["stdlib.h", "exit _Exit quick_exit abort atexit at_quick_exit getenv setenv unsetenv putenv system"],
  sort: ["stdlib.h", "qsort bsearch qsort_r"],
  text: [
    "string.h",
    "strlen strnlen strcpy strncpy stpcpy stpncpy strcat strncat strcmp strncmp strcoll strxfrm strchr strrchr strchrnul strstr strspn strcspn strpbrk strtok strtok_r strsep strdup strndup strerror strerror_r strlcpy strlcat strcasestr memcpy memmove mempcpy memset memcmp memchr memrchr memmem"
  ],
  bytes: ["strings.h", "strcasecmp strncasecmp bzero bcopy bcmp index rindex ffs ffsl ffsll"],
  kinds: [
    "ctype.h",
    "isalpha isdigit isalnum isspace isupper islower ispunct isprint isgraph iscntrl isxdigit isblank isascii toupper tolower toascii"
  ],
  math: [
    "math.h",
    "sqrt sqrtf sqrtl cbrt cbrtf cbrtl pow powf powl exp expf expl exp2 exp2f exp2l expm1 expm1f expm1l log logf logl log2 log2f log2l log10 log10f log10l log1p log1pf log1pl logb logbf logbl ilogb ilogbf ilogbl sin sinf sinl cos cosf cosl tan tanf tanl asin asinf asinl acos acosf acosl atan atanf atanl atan2 atan2f atan2l sinh sinhf sinhl cosh coshf coshl tanh tanhf tanhl asinh asinhf asinhl acosh acoshf acoshl atanh atanhf atanhl hypot hypotf hypotl fabs fabsf fabsl floor floorf floorl ceil ceilf ceill round roundf roundl trunc truncf truncl rint rintf rintl nearbyint nearbyintf nearbyintl lround lroundf lroundl llround llroundf llroundl lrint lrintf lrintl llrint llrintf llrintl fmod fmodf fmodl remainder remainderf remainderl fmin fminf fminl fmax fmaxf fmaxl fdim fdimf fdiml fma fmaf fmal modf modff modfl frexp frexpf frexpl ldexp ldexpf ldexpl scalbn scalbnf scalbnl scalbln copysign copysignf copysignl nextafter nextafterf nextafterl nan nanf nanl erf erff erfl erfc erfcf erfcl tgamma tgammaf tgammal lgamma lgammaf lgammal sincos __fpclassify __fpclassifyf __isnan __isinf __isfinite __signbit"
  ],
  time: [
    "time.h",
    "time clock difftime mktime timegm localtime localtime_r gmtime gmtime_r asctime asctime_r ctime ctime_r strftime clock_gettime clock_getres nanosleep tzset"
  ],
  system: [
    "unistd.h",
    "sleep usleep getpid getppid getuid geteuid getgid read write close lseek unlink rmdir access isatty getcwd chdir _exit sysconf gethostname"
  ],
  clock: ["sys/time.h", "gettimeofday"],
  folder: ["sys/stat.h", "mkdir stat fstat chmod"],
  signals: ["signal.h", "signal raise kill strsignal"],
  errors: ["errno.h", "__errno_location"],
  asserts: ["assert.h", "__assert_fail"],
  locale: ["locale.h", "setlocale localeconv"],
  wide: [
    "wchar.h",
    "wcslen wcscpy wcsncpy wcscat wcscmp wcsncmp wcschr wprintf fwprintf swprintf putwchar fputws btowc mbtowc wctomb mbstowcs wcstombs mblen iswalpha iswdigit iswspace iswupper iswlower iswalnum iswpunct towupper towlower"
  ],

  bits: [
    "__builtins.h",
    "__clz __clzl __clzll __ctz __ctzl __ctzll __clrsb __clrsbl __clrsbll __popcount __popcountl __popcountll __parity __parityl __parityll __bswap16 __bswap32 __bswap64 __overflow"
  ]
}

# These are one or two instructions of the processor.
let HERE = {
  sqrt: "root", sqrtf: "root", sqrtl: "root", fabs: "size", fabsf: "size",
  fabsl: "size"
}

# Functions that never return, and those that the compiler knows by heart.
var OF_NAME = {}

fn find(name) {
  if len(OF_NAME) == 0 {
    for file, about in FILES {
      for word in split(about[2], " ") {
        OF_NAME[word] = [file, about[1]]
      }
    }
  }
  return get(OF_NAME, name)
}

# The file of runtime/c with the function, or nil.
fn file_of(name) {
  x = find(name)
  if x == nil {
    return nil
  }
  return x[1]
}

# The header that declares it, or nil.
fn header_of(name) {
  x = find(name)
  if x == nil or starts_with(name, "__") {
    return nil
  }
  return x[2]
}
