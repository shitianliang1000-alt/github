# Reading a program written in C: its tokens, and the lines that start with #
# (the preprocessor).
#
# A token is a map:
#   k     its kind: id, num, str, chr, op or eof; `read` turns the names that
#         belong to the language into kw
#   v     its text; for str and chr what is between the quotes
#   loc   where it is: file * 2^36 + line * 2^12 + column, each from 1
#   sp    whether there is a space before it
#   bol   whether it is the first one of a line
#   hide  the macros that it came from: they are not expanded in it again
#   next  the token after it
#
# The state `s` is shared by all parts of the C compiler:
#   files     {path, lines, system} for each file that was read
#   macros    by name: {name, body, params (nil without parentheses), rest
#             (the name for the arguments that are left), is (built in)}
#   problems  what is wrong: {loc, kind, id, args, size}

import "messages"

let LINE = 4096
let FILE = 68719476736
# The words of the language, and other ways to write some of them.
let KEYWORDS = {
  auto: "auto", "break": "break", "case": "case", char: "char",
  const: "const", "continue": "continue", default: "default", do: "do",
  double: "double", "else": "else", enum: "enum", extern: "extern",
  float: "float", "for": "for", goto: "goto", "if": "if", inline: "inline",
  int: "int", long: "long", register: "register", restrict: "restrict",
  "return": "return", short: "short", signed: "signed", sizeof: "sizeof",
  static: "static", struct: "struct", switch: "switch", typedef: "typedef",
  union: "union", unsigned: "unsigned", void: "void", volatile: "volatile",
  "while": "while", _Bool: "_Bool", _Alignas: "_Alignas",
  _Alignof: "_Alignof", _Noreturn: "_Noreturn",
  _Static_assert: "_Static_assert", _Generic: "_Generic",
  _Thread_local: "_Thread_local", _Atomic: "_Atomic", _Complex: "_Complex",
  typeof: "typeof", __attribute__: "__attribute__",
  __extension__: "__extension__", asm: "asm", __inline: "inline",
  __inline__: "inline", __restrict: "restrict", __restrict__: "restrict",
  __const: "const", __const__: "const", __volatile__: "volatile",
  __volatile: "volatile", __signed__: "signed", __signed: "signed",
  __typeof__: "typeof", __typeof: "typeof", __asm__: "asm", __asm: "asm",
  __alignof__: "_Alignof", __alignof: "_Alignof",
  __attribute: "__attribute__", __thread: "_Thread_local",
  __complex__: "_Complex", __complex: "_Complex", __label__: "__label__"
}
# The operators of three and two characters.
let LONG_OPS = {
  "<<=": true, ">>=": true, "...": true, "==": true, "!=": true, "<=": true,
  ">=": true, "->": true, "+=": true, "-=": true, "*=": true, "/=": true,
  "++": true, "--": true, "%=": true, "&=": true, "|=": true, "^=": true,
  "&&": true, "||": true, "<<": true, ">>": true, "##": true
}
let OPS = "()[]\{},;:?~+-*/%<>=!&|^.#"

fn new_state(system_dir) {
  return {
    files: [], macros: {}, problems: [], system: system_dir, once: {}, kept: {},
    # How many errors there are, the includes that this is inside of, and
    # the #if that are open.
    errors: 0, depth: 0, open: [], counter: 0, included: {},
    # The function that a problem is in, for the line before it.
    inside: nil,
    # The language of the explanations, and what writes the messages.
    speak: "en", tell: print
  }
}

fn file_of(loc) {
  return shift_right(loc, 36)
}

fn line_of(loc) {
  return bit_and(shift_right(loc, 12), 16777215)
}

fn column_of(loc) {
  return bit_and(loc, 4095)
}

# ---------------------------------------------------------------- problems

fn problem(s, kind, loc, id, items, size) {
  if kind == "error" {
    s.errors += 1
  }
  push(s.problems, {
    kind: kind, loc: loc, id: id, items: items, size: size, inside: s.inside
  })
  if kind == "error" and s.errors >= 20 {
    stop(s)
  }
}

# Something is wrong at this token.
fn wrong(s, tok, id, items) {
  problem(s, "error", tok.loc, id, items, width_of(tok))
}

fn width_of(tok) {
  if tok.k == "str" or tok.k == "chr" {
    return len(tok.v) + 2
  }
  return len(tok.v)
}

fn warn(s, tok, id, items) {
  problem(s, "warning", tok.loc, id, items, width_of(tok))
}

fn note(s, tok, id, items) {
  problem(s, "note", tok.loc, id, items, len(tok.v))
}

# Shows the problems, and ends if there is an error.
fn stop(s) {
  messages.show(s)
  exit(1)
}

fn fatal(s, tok, id, items) {
  wrong(s, tok, id, items)
  s.problems[len(s.problems)].kind = "fatal error"
  stop(s)
}

# ---------------------------------------------------------------- tokens

fn new_token(k, v, loc) {
  return {k: k, v: v, loc: loc, sp: false, bol: false, hide: nil, next: nil}
}

fn copy(t) {
  return {k: t.k, v: t.v, loc: t.loc, sp: t.sp, bol: t.bol, hide: t.hide, next: t.next}
}

fn is_digit(c) {
  return c >= 48 and c <= 57
}

# A letter of a name: also those of other languages, but not their signs.
fn is_letter(c) {
  if c < 128 {
    return c >= 97 and c <= 122 or c >= 65 and c <= 90 or c == 95 or c == 36
  }
  if c < 0xC0 or c == 0xD7 or c == 0xF7 or c >= 0x2000 and c < 0x2C00 {
    return false
  }
  if c >= 0x3000 and c < 0x3041 {
    return c >= 0x3005 and c <= 0x3007
  }
  return c < 0xFF00 or c >= 0xFF66 and c < 0xFFE0 or c >= 0x10000 and c < 0x1F000
}

# The tokens of a file, the last one of kind eof.
fn tokens(s, path, text, is_system) {
  lines = split(text, "\n")
  push(s.files, {path: path, lines: lines, system: is_system})
  return lex(s, text, len(s.files) * FILE + LINE + 1)
}

fn lex(s, text, loc) {
  # The characters' numbers, and a few more so that looking ahead is easy.
  cs = []
  for ch in text {
    push(cs, code_point(ch))
  }
  size = len(cs)
  repeat 3 {
    push(cs, 0)
  }
  head = new_token("op", "", loc)
  last = head
  i = 1
  # Where the line starts, for the column.
  base = 0
  bol = true
  sp = false
  while i <= size {
    c = cs[i]
    if c == 10 {
      loc += LINE
      i += 1
      base = i - 1
      bol = true
      sp = false
      continue
    }
    if c == 32 or c == 9 or c == 13 or c == 12 or c == 11 or c == 0xFEFF {
      i += 1
      sp = true
      continue
    }
    if c == 92 {
      # A line that goes on in the next one.
      j = i + 1
      while cs[j] == 32 or cs[j] == 9 or cs[j] == 13 {
        j += 1
      }
      if cs[j] == 10 {
        loc += LINE
        i = j + 1
        base = i - 1
        sp = true
        continue
      }
    }
    if c == 47 and cs[i + 1] == 47 {
      while i <= size and cs[i] != 10 {
        i += 1
      }
      continue
    }
    here = loc + i - base - 1
    if c == 47 and cs[i + 1] == 42 {
      i += 2
      while i <= size and not (cs[i] == 42 and cs[i + 1] == 47) {
        if cs[i] == 10 {
          loc += LINE
          base = i
        }
        i += 1
      }
      if i > size {
        fatal(s, new_token("op", "/*", here), "comment", [])
      }
      i += 2
      sp = true
      continue
    }
    start = i
    kind = "op"
    if is_letter(c) {
      while is_letter(cs[i]) or is_digit(cs[i]) {
        i += 1
      }
      kind = "id"
      if (cs[i] == 34 or cs[i] == 39) and text[start..i - 1] in ["L", "u", "U", "u8"] {
        kind = "str"
      }
    } else if is_digit(c) or c == 46 and is_digit(cs[i + 1]) {
      while is_letter(cs[i]) and cs[i] < 128 or is_digit(cs[i]) or cs[i] == 46 {
        if (cs[i + 1] == 43 or cs[i + 1] == 45) and cs[i] in [101, 69, 112, 80] {
          # The sign of an exponent; 0xE+1 is a sum.
          if cs[i] in [112, 80] or not (cs[start] == 48 and cs[start + 1] in [120, 88]) {
            i += 1
          }
        }
        i += 1
      }
      kind = "num"
    } else if c == 34 or c == 39 {
      kind = "str"
    }
    if kind == "str" {
      # The quotes, after what may come before them.
      quote = cs[i]
      open = i
      i += 1
      while cs[i] != quote and cs[i] != 10 and i <= size {
        if cs[i] == 92 {
          i += 1
          if cs[i] == 13 and cs[i + 1] == 10 {
            i += 1
          }
          if cs[i] == 10 {
            loc += LINE
            base = i
          }
        }
        i += 1
      }
      sign = "\""
      if quote == 39 {
        kind = "chr"
        sign = "'"
      }
      if cs[i] != quote or i > size {
        t = new_token("op", text[start..i - 1], here)
        wrong(s, t, "quote", [sign])
        # The rest of the line belongs to it.
        t.k = kind
        t.v = text[open + 1..i - 1]
      } else {
        t = new_token(kind, text[open + 1..i - 1], here)
        i += 1
      }
      if open > start {
        t.prefix = text[start..open - 1]
      }
    } else if kind == "op" {
      n = 1
      if get(LONG_OPS, text[i..least(i + 2, size)], false) {
        n = 3
      } else if get(LONG_OPS, text[i..least(i + 1, size)], false) {
        n = 2
      }
      t = new_token("op", text[i..i + n - 1], here)
      if n == 1 and (c > 127 or not contains(OPS, t.v)) {
        wrong(s, t, "stray", [t.v])
        i += 1
        sp = true
        continue
      }
      i += n
    } else {
      t = new_token(kind, text[start..i - 1], here)
    }
    t.sp = sp
    t.bol = bol
    sp = false
    bol = false
    last.next = t
    last = t
  }
  last.next = new_token("eof", "", loc + size - base)
  last.next.bol = true
  return head.next
}

fn least(a, b) {
  if a < b {
    return a
  }
  return b
}

# ---------------------------------------------------------------- the preprocessor

# The tokens of the program with its files put in and its macros expanded.
fn read(s, path, text) {
  define_built_in(s)
  t = expand_all(s, tokens(s, path, text, false))
  if len(s.open) > 0 {
    wrong(s, s.open[len(s.open)].tok, "unterminated", [s.open[len(s.open)].tok.v])
  }
  return with_words(t)
}

# The tokens of a standard header that the program did not include.
fn header(s, name) {
  path = s.system + "/" + name
  s.included[name] = true
  return with_words(expand_all(s, tokens(s, path, read_text(path), true)))
}

# The tokens of a standard header read by itself: nothing that the program
# has defined or included counts there, and the other way round.
fn apart(s, name) {
  keep = {macros: s.macros, included: s.included, once: s.once}
  s.macros = {}
  s.included = {}
  s.once = {}
  define_built_in(s)
  path = s.system + "/" + name
  t = with_words(expand_all(s, tokens(s, path, read_text(path), true)))
  s.macros = keep.macros
  s.included = keep.included
  s.once = keep.once
  return t
}

# Tells the words of the language from other names.
fn with_words(t) {
  x = t
  while x.k != "eof" {
    if x.k == "id" and has(KEYWORDS, x.v) {
      x.k = "kw"
      x.v = KEYWORDS[x.v]
    }
    x = x.next
  }
  return t
}

fn define_built_in(s) {
  for name in ["__LINE__", "__FILE__", "__COUNTER__"] {
    s.macros[name] = {name: name, body: nil, params: nil, rest: nil, is: name}
  }
}

# The names that every program finds defined, as gcc has them. Each one is
# defined when the program names it.
let KNOWN = {
  __STDC__: " 1", __STDC_VERSION__: " 201710L", __STDC_HOSTED__: " 1",
  __STDC_UTF_16__: " 1", __STDC_UTF_32__: " 1",
  __STDC_NO_ATOMICS__: " 1", __STDC_NO_THREADS__: " 1",
  __STDC_NO_COMPLEX__: " 1",
  __OSUMIUM__: " 1", __GNUC__: " 13", __GNUC_MINOR__: " 3",
  __GNUC_PATCHLEVEL__: " 0", __GNUC_STDC_INLINE__: " 1",
  __VERSION__: " \"13.3.0\"",
  __DATE__: " \"Jan  1 2026\"", __TIME__: " \"00:00:00\"",
  __x86_64__: " 1", __x86_64: " 1", __amd64__: " 1", __amd64: " 1",
  __LP64__: " 1", _LP64: " 1", __linux__: " 1", __linux: " 1", linux: " 1",
  __unix__: " 1", __unix: " 1", unix: " 1", __gnu_linux__: " 1",
  __ELF__: " 1",
  __ORDER_LITTLE_ENDIAN__: " 1234", __ORDER_BIG_ENDIAN__: " 4321",
  __ORDER_PDP_ENDIAN__: " 3412", __BYTE_ORDER__: " 1234",
  __FLOAT_WORD_ORDER__: " 1234", __BIGGEST_ALIGNMENT__: " 16",
  __CHAR_BIT__: " 8", __SCHAR_MAX__: " 0x7f", __SHRT_MAX__: " 0x7fff",
  __INT_MAX__: " 0x7fffffff", __LONG_MAX__: " 0x7fffffffffffffffL",
  __LONG_LONG_MAX__: " 0x7fffffffffffffffLL", __WCHAR_MAX__: " 0x7fffffff",
  __WCHAR_MIN__: " (-0x7fffffff - 1)", __WINT_MAX__: " 0xffffffffU",
  __WINT_MIN__: " 0U", __PTRDIFF_MAX__: " 0x7fffffffffffffffL",
  __SIZE_MAX__: " 0xffffffffffffffffUL",
  __INTMAX_MAX__: " 0x7fffffffffffffffL",
  __UINTMAX_MAX__: " 0xffffffffffffffffUL",
  __INTPTR_MAX__: " 0x7fffffffffffffffL",
  __UINTPTR_MAX__: " 0xffffffffffffffffUL",
  __INT8_MAX__: " 0x7f", __INT16_MAX__: " 0x7fff",
  __INT32_MAX__: " 0x7fffffff", __INT64_MAX__: " 0x7fffffffffffffffL",
  __UINT8_MAX__: " 0xff", __UINT16_MAX__: " 0xffff",
  __UINT32_MAX__: " 0xffffffffU", __UINT64_MAX__: " 0xffffffffffffffffUL",
  __SCHAR_WIDTH__: " 8", __SHRT_WIDTH__: " 16", __INT_WIDTH__: " 32",
  __LONG_WIDTH__: " 64", __LONG_LONG_WIDTH__: " 64", __SIZE_WIDTH__: " 64",
  __PTRDIFF_WIDTH__: " 64", __INTPTR_WIDTH__: " 64", __INTMAX_WIDTH__: " 64",
  __WCHAR_WIDTH__: " 32",
  __SIZEOF_SHORT__: " 2", __SIZEOF_INT__: " 4", __SIZEOF_LONG__: " 8",
  __SIZEOF_LONG_LONG__: " 8", __SIZEOF_POINTER__: " 8",
  __SIZEOF_SIZE_T__: " 8", __SIZEOF_PTRDIFF_T__: " 8",
  __SIZEOF_WCHAR_T__: " 4", __SIZEOF_WINT_T__: " 4", __SIZEOF_FLOAT__: " 4",
  __SIZEOF_DOUBLE__: " 8", __SIZEOF_LONG_DOUBLE__: " 16",
  __SIZE_TYPE__: " long unsigned int", __PTRDIFF_TYPE__: " long int",
  __WCHAR_TYPE__: " int", __WINT_TYPE__: " unsigned int",
  __CHAR16_TYPE__: " short unsigned int", __CHAR32_TYPE__: " unsigned int",
  __INTMAX_TYPE__: " long int", __UINTMAX_TYPE__: " long unsigned int",
  __INTPTR_TYPE__: " long int", __UINTPTR_TYPE__: " long unsigned int",
  __INT8_TYPE__: " signed char", __INT16_TYPE__: " short int",
  __INT32_TYPE__: " int", __INT64_TYPE__: " long int",
  __UINT8_TYPE__: " unsigned char", __UINT16_TYPE__: " short unsigned int",
  __UINT32_TYPE__: " unsigned int", __UINT64_TYPE__: " long unsigned int",
  __INT_LEAST8_TYPE__: " signed char", __INT_LEAST16_TYPE__: " short int",
  __INT_LEAST32_TYPE__: " int", __INT_LEAST64_TYPE__: " long int",
  __UINT_LEAST8_TYPE__: " unsigned char",
  __UINT_LEAST16_TYPE__: " short unsigned int",
  __UINT_LEAST32_TYPE__: " unsigned int",
  __UINT_LEAST64_TYPE__: " long unsigned int",
  __INT_FAST8_TYPE__: " signed char", __INT_FAST16_TYPE__: " long int",
  __INT_FAST32_TYPE__: " long int", __INT_FAST64_TYPE__: " long int",
  __UINT_FAST8_TYPE__: " unsigned char",
  __UINT_FAST16_TYPE__: " long unsigned int",
  __UINT_FAST32_TYPE__: " long unsigned int",
  __UINT_FAST64_TYPE__: " long unsigned int",
  __INT8_C: "(c) c", __INT16_C: "(c) c", __INT32_C: "(c) c",
  __INT64_C: "(c) c ## L", __UINT8_C: "(c) c", __UINT16_C: "(c) c",
  __UINT32_C: "(c) c ## U", __UINT64_C: "(c) c ## UL",
  __INTMAX_C: "(c) c ## L", __UINTMAX_C: "(c) c ## UL",
  __FLT_RADIX__: " 2", __FLT_EVAL_METHOD__: " 0", __DECIMAL_DIG__: " 17",
  __FLT_MANT_DIG__: " 24", __FLT_DIG__: " 6", __FLT_DECIMAL_DIG__: " 9",
  __FLT_MIN_EXP__: " (-125)", __FLT_MAX_EXP__: " 128",
  __FLT_MIN_10_EXP__: " (-37)", __FLT_MAX_10_EXP__: " 38",
  __FLT_MAX__: " 3.40282346638528859811704183484516925e+38F",
  __FLT_MIN__: " 1.17549435082228750796873653722224568e-38F",
  __FLT_EPSILON__: " 1.19209289550781250000000000000000000e-7F",
  __FLT_DENORM_MIN__: " 1.40129846432481707092372958328991613e-45F",
  __FLT_HAS_DENORM__: " 1", __FLT_HAS_INFINITY__: " 1",
  __FLT_HAS_QUIET_NAN__: " 1",
  __DBL_MANT_DIG__: " 53", __DBL_DIG__: " 15", __DBL_DECIMAL_DIG__: " 17",
  __DBL_MIN_EXP__: " (-1021)", __DBL_MAX_EXP__: " 1024",
  __DBL_MIN_10_EXP__: " (-307)", __DBL_MAX_10_EXP__: " 308",
  __DBL_MAX__: " 1.79769313486231570814527423731704357e+308",
  __DBL_MIN__: " 2.22507385850720138309023271733240406e-308",
  __DBL_EPSILON__: " 2.22044604925031308084726333618164062e-16",
  __DBL_DENORM_MIN__: " 4.94065645841246544176568792868221372e-324",
  __DBL_HAS_DENORM__: " 1", __DBL_HAS_INFINITY__: " 1",
  __DBL_HAS_QUIET_NAN__: " 1",
  __LDBL_MANT_DIG__: " 53", __LDBL_DIG__: " 15",
  __LDBL_DECIMAL_DIG__: " 17", __LDBL_MIN_EXP__: " (-1021)",
  __LDBL_MAX_EXP__: " 1024", __LDBL_MIN_10_EXP__: " (-307)",
  __LDBL_MAX_10_EXP__: " 308",
  __LDBL_MAX__: " 1.79769313486231570814527423731704357e+308L",
  __LDBL_MIN__: " 2.22507385850720138309023271733240406e-308L",
  __LDBL_EPSILON__: " 2.22044604925031308084726333618164062e-16L",
  __LDBL_DENORM_MIN__: " 4.94065645841246544176568792868221372e-324L",
  __LDBL_HAS_DENORM__: " 1", __LDBL_HAS_INFINITY__: " 1",
  __LDBL_HAS_QUIET_NAN__: " 1",
  __builtin_isless: "(x, y) ((x) < (y))",
  __builtin_islessequal: "(x, y) ((x) <= (y))",
  __builtin_isgreater: "(x, y) ((x) > (y))",
  __builtin_isgreaterequal: "(x, y) ((x) >= (y))",
  __builtin_islessgreater: "(x, y) (\{ __typeof__(x) __x = (x); __typeof__(y) __y = (y); __x < __y || __x > __y; })",
  __builtin_isunordered: "(x, y) (\{ __typeof__(x) __x = (x); __typeof__(y) __y = (y); __x != __x || __y != __y; })",
  __fp_kind: "(x) (sizeof(x) == 4 ? __builtin___fpclassifyf(x) : __builtin___fpclassify(x))",
  __builtin_isnormal: "(x) (__fp_kind(x) == 4)",
  __builtin_fpclassify: "(n, i, m, s, z, x) (\{ int __k = __fp_kind(x); __k == 0 ? (n) : __k == 1 ? (i) : __k == 4 ? (m) : __k == 3 ? (s) : (z); })"
}

# __sync_fetch_and_add and __atomic_add_fetch: programs here have one
# thread, so nothing can come between.
let CHANGED = {add: "+", sub: "-", or: "|", and: "&", xor: "^", nand: "&"}
let ATOMIC = {
  __sync_synchronize: "() ((void)0)",
  __sync_lock_test_and_set: "(p, v) (\{ __typeof__(p) __p = (p); __typeof__(*__p) __o = *__p; *__p = (v); __o; })",
  __sync_lock_release: "(p) ((void)(*(p) = 0))",
  __sync_bool_compare_and_swap: "(p, o, n) (\{ __typeof__(p) __p = (p); __typeof__(*__p) __o = (o), __n = (n); _Bool __is = *__p == __o; if (__is) *__p = __n; __is; })",
  __sync_val_compare_and_swap: "(p, o, n) (\{ __typeof__(p) __p = (p); __typeof__(*__p) __o = (o), __n = (n), __was = *__p; if (__was == __o) *__p = __n; __was; })",
  __atomic_load_n: "(p, m) (*(p))",
  __atomic_store_n: "(p, v, m) ((void)(*(p) = (v)))",
  __atomic_exchange_n: "(p, v, m) (\{ __typeof__(p) __p = (p); __typeof__(*__p) __o = *__p; *__p = (v); __o; })",
  __atomic_compare_exchange_n: "(p, e, n, w, a, b) (\{ __typeof__(p) __p = (p); __typeof__(p) __e = (__typeof__(p))(e); __typeof__(*__p) __n = (n); _Bool __is = *__p == *__e; if (__is) *__p = __n; else *__e = *__p; __is; })",
  __atomic_load: "(p, r, m) ((void)(*(r) = *(p)))",
  __atomic_store: "(p, v, m) ((void)(*(p) = *(v)))",
  __atomic_exchange: "(p, v, r, m) (\{ __typeof__(p) __p = (p); __typeof__(*__p) __o = *__p; *__p = *(v); *(r) = __o; (void)0; })",
  __atomic_compare_exchange: "(p, e, n, w, a, b) __atomic_compare_exchange_n(p, e, *(n), w, a, b)",
  __atomic_test_and_set: "(p, m) (\{ char *__p = (char *)(p); _Bool __o = *__p; *__p = 1; __o; })",
  __atomic_clear: "(p, m) ((void)(*(char *)(p) = 0))",
  __atomic_thread_fence: "(m) ((void)0)",
  __atomic_signal_fence: "(m) ((void)0)",
  __atomic_always_lock_free: "(n, p) ((n) <= 8)",
  __atomic_is_lock_free: "(n, p) ((n) <= 8)",
  __ATOMIC_RELAXED: " 0", __ATOMIC_CONSUME: " 1", __ATOMIC_ACQUIRE: " 2",
  __ATOMIC_RELEASE: " 3", __ATOMIC_ACQ_REL: " 4", __ATOMIC_SEQ_CST: " 5"
}

# What a name stands for that begins with __sync_ or __atomic_, or nil.
fn atomic(name) {
  if has(ATOMIC, name) {
    return ATOMIC[name]
  }
  words = split(name, "_")
  n = len(words)
  if n < 5 or n > 6 {
    return nil
  }
  # The new value or the one before?
  last = "__o"
  operator = words[n]
  params = "(p, v)"
  if words[3] == "atomic" {
    params = "(p, v, m)"
  }
  if words[n] == "fetch" {
    last = "*__p"
    operator = words[4]
  } else if words[4] != "fetch" {
    return nil
  }
  if not has(CHANGED, operator) {
    return nil
  }
  value = "__o {CHANGED[operator]} (v)"
  if operator == "nand" {
    value = "~({value})"
  }
  return params + " (\{ __typeof__(p) __p = (p); __typeof__(*__p) __o = *__p; *__p = {value}; {last}; })"
}

fn is_op(t, v) {
  return t.k == "op" and t.v == v
}

fn is_id(t, v) {
  return t.k == "id" and t.v == v
}

fn is_hash(t) {
  return t.bol and is_op(t, "#")
}

# The tokens up to the end of the line, as a list of its own; `s.rest` is
# what comes after it.
fn take_line(s, t) {
  head = new_token("op", "", t.loc)
  last = head
  while not t.bol {
    last.next = copy(t)
    last = last.next
    t = t.next
  }
  last.next = new_token("eof", "", last.loc + len(last.v))
  s.rest = t
  return head.next
}

fn skip_line(s, t) {
  if not t.bol {
    warn(s, t, "extra", [])
    while not t.bol {
      t = t.next
    }
  }
  return t
}

# The first list and then the second one.
fn append(a, b) {
  if a == nil or a.k == "eof" {
    return b
  }
  head = new_token("op", "", 0)
  last = head
  while a.k != "eof" {
    last.next = copy(a)
    last = last.next
    a = a.next
  }
  last.next = b
  return head.next
}

fn expand_all(s, t) {
  head = new_token("op", "", 0)
  last = head
  while t.k != "eof" {
    more = expand(s, t)
    if more != nil {
      t = more
      continue
    }
    if not is_hash(t) {
      last.next = t
      last = t
      t = t.next
      continue
    }
    start = t
    t = t.next
    if t.bol {
      # A # by itself.
      continue
    }
    t = directive(s, start, t)
  }
  last.next = t
  return head.next
}

fn directive(s, start, t) {
  name = t.v
  if name == "include" {
    return include(s, t, t.next)
  }
  if name == "define" {
    return define(s, t.next)
  }
  if name == "undef" {
    t = t.next
    if t.k != "id" or t.bol {
      wrong(s, t, "macro_name", [])
      return skip_rest(t)
    }
    remove_macro(s, t.v)
    return skip_line(s, t.next)
  }
  if name == "if" or name == "ifdef" or name == "ifndef" {
    yes = false
    if name == "if" {
      yes = condition(s, t)
      rest = s.rest
    } else {
      yes = has_macro(s, t.next.v) == (name == "ifdef")
      rest = skip_line(s, t.next.next)
    }
    push(s.open, {tok: t, taken: yes, last: false})
    if yes {
      return rest
    }
    return skip_part(s, rest)
  }
  if name == "elif" or name == "else" {
    if len(s.open) == 0 {
      wrong(s, t, "without_if", [name])
      return skip_rest(t)
    }
    o = s.open[len(s.open)]
    if o.last {
      wrong(s, t, "after_else", [name])
    }
    if name == "else" {
      o.last = true
      rest = skip_line(s, t.next)
      if o.taken {
        return skip_part(s, rest)
      }
      o.taken = true
      return rest
    }
    if not o.taken and condition(s, t) {
      o.taken = true
      return s.rest
    }
    return skip_part(s, skip_rest(t.next))
  }
  if name == "endif" {
    if len(s.open) == 0 {
      wrong(s, t, "without_if", [name])
    } else {
      pop(s.open)
    }
    return skip_line(s, t.next)
  }
  if name == "error" {
    line = take_line(s, t.next)
    fatal(s, t, "user_error", [spelled(line)])
  }
  if name == "warning" {
    line = take_line(s, t.next)
    warn(s, t, "user_error", [spelled(line)])
    return s.rest
  }
  if name == "pragma" {
    x = t.next
    if is_id(x, "once") {
      s.once[s.files[file_of(t.loc)].path] = true
    } else if (is_id(x, "push_macro") or is_id(x, "pop_macro")) and is_op(x.next, "(") and x.next.next.k == "str" {
      keep_macro(s, x.next.next.v, x.v == "push_macro")
    }
    return skip_rest(x)
  }
  if name == "line" or t.k == "num" {
    return skip_rest(t)
  }
  wrong(s, t, "directive", [name])
  return skip_rest(t)
}

# #pragma push_macro("name") keeps what a macro stands for, and pop_macro
# brings it back.
fn keep_macro(s, name, keep) {
  if not has(s.kept, name) {
    s.kept[name] = []
  }
  if keep {
    m = nil
    if has_macro(s, name) {
      m = s.macros[name]
    }
    push(s.kept[name], m)
  } else if len(s.kept[name]) > 0 {
    s.macros[name] = pop(s.kept[name])
  }
}

fn skip_rest(t) {
  while not t.bol {
    t = t.next
  }
  return t
}

# Skips to the #elif, #else or #endif that ends this part.
fn skip_part(s, t) {
  depth = 0
  while t.k != "eof" {
    if is_hash(t) and not t.next.bol {
      name = t.next.v
      if name == "if" or name == "ifdef" or name == "ifndef" {
        depth += 1
      } else if name == "endif" and depth > 0 {
        depth -= 1
      } else if depth == 0 and (name == "elif" or name == "else" or name == "endif") {
        return t
      }
    }
    t = t.next
  }
  return t
}

# ---------------------------------------------------------------- files

fn include(s, start, t) {
  name = nil
  is_system = false
  loc = t
  if t.k != "str" and not is_op(t, "<") and not t.bol {
    # A macro that stands for the name.
    line = take_line(s, t)
    t = append(expand_all(s, line), s.rest)
  }
  if t.k == "str" {
    name = t.v
    t = skip_line(s, t.next)
  } else if is_op(t, "<") {
    is_system = true
    name = ""
    loc = copy(t)
    t = t.next
    while not t.bol and not is_op(t, ">") {
      name += t.v
      t = t.next
    }
    loc.v = "<" + name + ">"
    if t.bol {
      wrong(s, loc, "include_name", [])
      return t
    }
    t = skip_line(s, t.next)
  } else {
    wrong(s, loc, "include_name", [])
    return skip_rest(t)
  }
  path = nil
  if not is_system {
    path = join_path(folder_of(s.files[file_of(start.loc)].path), name)
    if not file_exists(path) {
      path = nil
    }
  }
  if path == nil {
    path = s.system + "/" + name
    if contains(name, "..") or not file_exists(path) {
      if is_standard(name) {
        fatal(s, loc, "no_header", [name])
      }
      fatal(s, loc, "no_file", [name])
    }
    is_system = true
    s.included[name] = true
  }
  if has(s.once, path) {
    return t
  }
  if s.depth >= 200 {
    fatal(s, loc, "nested_includes", [])
  }
  # Everything after this line comes after the file.
  s.depth += 1
  added = tokens(s, path, read_text(path), is_system)
  done = append_to(added, t)
  return done
}

# Puts `rest` after the last token of a list that nothing else uses.
fn append_to(a, rest) {
  if a.k == "eof" {
    return rest
  }
  t = a
  while t.next.k != "eof" {
    t = t.next
  }
  t.next = rest
  return a
}

fn join_path(dir, file) {
  if dir == "" or starts_with(file, "/") {
    return file
  }
  return dir + "/" + file
}

fn folder_of(path) {
  i = len(path)
  while i >= 1 {
    if path[i] == "/" or path[i] == "\\" {
      return path[1..i - 1]
    }
    i -= 1
  }
  return ""
}

# ---------------------------------------------------------------- macros

fn has_macro(s, name) {
  if has(s.macros, name) {
    return s.macros[name] != nil
  }
  if name[1] != "_" and not has(KNOWN, name) {
    return false
  }
  text = get(KNOWN, name)
  if text == nil and (starts_with(name, "__sync_") or starts_with(name, "__atomic_") or starts_with(name, "__ATOMIC_")) {
    text = atomic(name)
  }
  if text == nil {
    return false
  }
  t = lex(s, name + text, 0)
  t.bol = false
  define(s, t)
  return true
}

fn remove_macro(s, name) {
  if has(s.macros, name) or has(KNOWN, name) {
    s.macros[name] = nil
  }
}

fn define(s, t) {
  if t.k != "id" or t.bol {
    wrong(s, t, "macro_name", [])
    return skip_rest(t)
  }
  m = {name: t.v, body: nil, params: nil, rest: nil, is: nil}
  t = t.next
  if is_op(t, "(") and not t.sp and not t.bol {
    m.params = []
    t = t.next
    while not is_op(t, ")") {
      if t.bol {
        wrong(s, t, "macro_params", [])
        return t
      }
      if is_op(t, "...") {
        m.rest = "__VA_ARGS__"
        t = t.next
      } else if t.k != "id" {
        wrong(s, t, "macro_params", [])
        return skip_rest(t)
      } else if is_op(t.next, "...") {
        m.rest = t.v
        t = t.next.next
      } else {
        push(m.params, t.v)
        t = t.next
      }
      if is_op(t, ",") {
        t = t.next
      }
    }
    t = t.next
  }
  m.body = take_line(s, t)
  s.macros[m.name] = m
  return s.rest
}

fn is_hidden(t, name) {
  return t.hide != nil and has(t.hide, name)
}

fn both_hidden(a, b) {
  both = {}
  if a != nil and b != nil {
    for name in keys(a) {
      if has(b, name) {
        both[name] = true
      }
    }
  }
  return both
}

# What a macro stands for, followed by what comes after it; nil if this is
# no macro.
fn expand(s, t) {
  if t.k != "id" or not has_macro(s, t.v) or is_hidden(t, t.v) {
    return nil
  }
  m = s.macros[t.v]
  if m.is != nil {
    return append(built_in(s, m.is, t), t.next)
  }
  if m.params == nil {
    hide = {}
    if t.hide != nil {
      hide = both_hidden(t.hide, t.hide)
    }
    hide[m.name] = true
    return with_place(substitute(s, m, m.body, []), hide, t, t.next)
  }
  # Without its arguments it is a name like any other.
  if not is_op(t.next, "(") {
    return nil
  }
  args = arguments(s, m, t)
  if args == nil {
    return nil
  }
  close = s.rest
  hide = both_hidden(t.hide, close.hide)
  hide[m.name] = true
  return with_place(substitute(s, m, m.body, args), hide, t, close.next)
}

# Copies of the tokens at the place of the macro's name, followed by `rest`.
fn with_place(a, hide, name, rest) {
  first = true
  head = new_token("op", "", 0)
  last = head
  while a.k != "eof" {
    x = copy(a)
    if get(a, "prefix") != nil {
      x.prefix = a.prefix
    }
    # What came from the macro itself is where its name is.
    if not get(a, "given", false) {
      x.loc = name.loc
    }
    x.bol = false
    if a.hide == nil {
      x.hide = hide
    } else {
      x.hide = both_hidden(a.hide, a.hide)
      for h in keys(hide) {
        x.hide[h] = true
      }
    }
    if first {
      x.sp = name.sp
      x.bol = name.bol
      first = false
    }
    last.next = x
    last = x
    a = a.next
  }
  last.next = rest
  if first and name.bol and not rest.bol {
    # The macro stands for nothing: the next token starts the line.
    rest = copy(rest)
    last.next = rest
  }
  return head.next
}

fn built_in(s, name, t) {
  v = nil
  if name == "__LINE__" {
    v = new_token("num", str(line_of(t.loc)), t.loc)
  } else if name == "__FILE__" {
    v = new_token("str", s.files[file_of(t.loc)].path, t.loc)
  } else {
    v = new_token("num", str(s.counter), t.loc)
    s.counter += 1
  }
  v.sp = t.sp
  v.bol = t.bol
  v.next = new_token("eof", "", t.loc)
  return v
}

# The arguments of a macro: a list of token lists. s.rest is the ")".
fn arguments(s, m, name) {
  t = name.next.next
  args = []
  depth = 0
  head = new_token("op", "", t.loc)
  last = head
  while depth > 0 or not is_op(t, ")") {
    if t.k == "eof" {
      wrong(s, name, "macro_open", [m.name])
      return nil
    }
    if is_op(t, "(") {
      depth += 1
    } else if is_op(t, ")") {
      depth -= 1
    }
    if depth == 0 and is_op(t, ",") and (m.rest == nil or len(args) < len(m.params)) {
      last.next = new_token("eof", "", t.loc)
      push(args, head.next)
      head = new_token("op", "", t.loc)
      last = head
    } else {
      last.next = copy(t)
      last = last.next
      last.given = true
      if get(t, "prefix") != nil {
        last.prefix = t.prefix
      }
    }
    t = t.next
  }
  last.next = new_token("eof", "", t.loc)
  push(args, head.next)
  s.rest = t
  n = len(m.params)
  if n == 0 and m.rest == nil and len(args) == 1 and args[1].k == "eof" {
    return []
  }
  if m.rest != nil and len(args) == n {
    push(args, new_token("eof", "", t.loc))
  }
  wanted = n
  if m.rest != nil {
    wanted += 1
  }
  if len(args) != wanted {
    if len(args) > wanted {
      wrong(s, name, "macro_many", [m.name, len(args), n])
    } else {
      wrong(s, name, "macro_few", [m.name, n, len(args)])
    }
    while len(args) < wanted {
      push(args, new_token("eof", "", t.loc))
    }
  }
  return args
}

fn argument_of(m, args, t) {
  if t.k != "id" or m.params == nil {
    return nil
  }
  for i, name in m.params {
    if name == t.v {
      return args[i]
    }
  }
  if m.rest == t.v {
    return args[len(m.params) + 1]
  }
  return nil
}

# The body of a macro with its arguments put in.
fn substitute(s, m, t, args) {
  head = new_token("op", "", 0)
  last = head
  while t.k != "eof" {
    if is_op(t, "#") and m.params != nil {
      a = argument_of(m, args, t.next)
      if a == nil {
        wrong(s, t, "macro_text", [])
        t = t.next
        continue
      }
      last.next = new_token("str", quoted(spelled(a)), t.loc)
      last = last.next
      last.sp = t.sp
      t = t.next.next
      continue
    }
    if is_op(t, ",") and is_op(t.next, "##") and m.rest != nil and is_id(t.next.next, m.rest) {
      # GNU: the comma goes when nothing is left for the rest.
      a = args[len(m.params) + 1]
      if a.k == "eof" {
        t = t.next.next.next
      } else {
        last.next = copy(t)
        last = last.next
        t = t.next.next
      }
      continue
    }
    if is_op(t, "##") and last.v != "" or is_op(t, "##") and last.k == "str" {
      right = t.next
      a = argument_of(m, args, right)
      if a == nil {
        a = copy(right)
        a.next = new_token("eof", "", right.loc)
      }
      if a.k != "eof" {
        joined = joined_token(s, last, a)
        last.k = joined.k
        last.v = joined.v
        a = a.next
        while a.k != "eof" {
          last.next = copy(a)
          last = last.next
          a = a.next
        }
      }
      t = right.next
      continue
    }
    a = argument_of(m, args, t)
    if a != nil and is_op(t.next, "##") {
      # Not expanded there.
      if a.k == "eof" {
        # Nothing before ##: what is after it stands by itself.
        right = t.next.next
        b = argument_of(m, args, right)
        if b == nil {
          b = copy(right)
          b.next = new_token("eof", "", right.loc)
        }
        while b.k != "eof" {
          last.next = copy(b)
          last = last.next
          b = b.next
        }
        t = right.next
        continue
      }
      while a.k != "eof" {
        last.next = given_copy(a)
        last = last.next
        a = a.next
      }
      t = t.next
      continue
    }
    if a != nil {
      a = expand_all(s, append(a, new_token("eof", "", t.loc)))
      first = true
      while a.k != "eof" {
        last.next = given_copy(a)
        last = last.next
        if first {
          last.sp = t.sp
          first = false
        }
        a = a.next
      }
      t = t.next
      continue
    }
    if is_id(t, "__VA_OPT__") and m.rest != nil and is_op(t.next, "(") {
      depth = 0
      t = t.next.next
      inner = new_token("op", "", 0)
      end = inner
      while depth > 0 or not is_op(t, ")") {
        if is_op(t, "(") {
          depth += 1
        } else if is_op(t, ")") {
          depth -= 1
        }
        end.next = copy(t)
        end = end.next
        t = t.next
      }
      end.next = new_token("eof", "", t.loc)
      t = t.next
      if args[len(m.params) + 1].k != "eof" {
        a = substitute(s, m, inner.next, args)
        while a.k != "eof" {
          last.next = given_copy(a)
          last = last.next
          a = a.next
        }
      }
      continue
    }
    last.next = copy(t)
    last = last.next
    if get(t, "prefix") != nil {
      last.prefix = t.prefix
    }
    t = t.next
  }
  last.next = new_token("eof", "", 0)
  return head.next
}

fn given_copy(t) {
  x = copy(t)
  if get(t, "given", false) {
    x.given = true
  }
  if get(t, "prefix") != nil {
    x.prefix = t.prefix
  }
  return x
}

fn joined_token(s, a, b) {
  text = a.v + b.v
  t = lex(s, text, a.loc)
  if t.k == "eof" or t.next.k != "eof" {
    wrong(s, a, "paste", [a.v, b.v])
  }
  return t
}

# The text of these tokens, with one space where there was some.
fn spelled(t) {
  text = ""
  first = true
  while t.k != "eof" {
    if t.sp and not first {
      text += " "
    }
    text += shown(t)
    first = false
    t = t.next
  }
  return text
}

fn shown(t) {
  if t.k == "str" {
    return get(t, "prefix", "") + "\"" + t.v + "\""
  }
  if t.k == "chr" {
    return get(t, "prefix", "") + "'" + t.v + "'"
  }
  return t.v
}

fn quoted(text) {
  return replace(replace(text, "\\", "\\\\"), "\"", "\\\"")
}

# ---------------------------------------------------------------- the condition of #if

fn condition(s, start) {
  line = take_line(s, start.next)
  rest = s.rest
  if line.k == "eof" {
    wrong(s, start, "no_condition", [start.v])
    s.rest = rest
    return false
  }
  # `defined NAME` comes before the macros are expanded.
  head = new_token("op", "", 0)
  last = head
  t = line
  while t.k != "eof" {
    if is_id(t, "defined") {
      open = is_op(t.next, "(")
      name = t.next
      if open {
        name = name.next
      }
      if name.k != "id" {
        wrong(s, name, "macro_name", [])
        s.rest = rest
        return false
      }
      last.next = new_token("num", "0", t.loc)
      if has_macro(s, name.v) {
        last.next.v = "1"
      }
      last = last.next
      t = name.next
      if open {
        t = t.next
      }
      continue
    }
    last.next = t
    last = t
    t = t.next
  }
  last.next = t
  x = {s: s, t: expand_all(s, head.next)}
  value = choice(x)
  if x.t.k != "eof" {
    wrong(s, x.t, "condition", [x.t.v])
  }
  s.rest = rest
  return value != 0
}

# The levels of the operators, the loosest first.
let LEVELS = [
  ["||"], ["&&"], ["|"], ["^"], ["&"], ["==", "!="], ["<", "<=", ">", ">="],
  ["<<", ">>"], ["+", "-"], ["*", "/", "%"]
]

fn choice(x) {
  a = binary(x, 1)
  if is_op(x.t, "?") {
    x.t = x.t.next
    b = choice(x)
    if is_op(x.t, ":") {
      x.t = x.t.next
    }
    c = choice(x)
    if a != 0 {
      return b
    }
    return c
  }
  return a
}

fn binary(x, level) {
  if level > len(LEVELS) {
    return unary(x)
  }
  a = binary(x, level + 1)
  while x.t.k == "op" and x.t.v in LEVELS[level] {
    o = x.t.v
    at = x.t
    x.t = x.t.next
    b = binary(x, level + 1)
    if o == "||" {
      a = one_if(a != 0 or b != 0)
    } else if o == "&&" {
      a = one_if(a != 0 and b != 0)
    } else if o == "|" {
      a = bit_or(a, b)
    } else if o == "^" {
      a = bit_xor(a, b)
    } else if o == "&" {
      a = bit_and(a, b)
    } else if o == "==" {
      a = one_if(a == b)
    } else if o == "!=" {
      a = one_if(a != b)
    } else if o == "<" {
      a = one_if(a < b)
    } else if o == "<=" {
      a = one_if(a <= b)
    } else if o == ">" {
      a = one_if(a > b)
    } else if o == ">=" {
      a = one_if(a >= b)
    } else if o == "<<" {
      a = shift_left(a, bit_and(b, 63))
    } else if o == ">>" {
      a = shift_right(a, bit_and(b, 63))
    } else if o == "+" {
      a += b
    } else if o == "-" {
      a -= b
    } else if o == "*" {
      a *= b
    } else if b == 0 {
      wrong(x.s, at, "zero_condition", [])
      a = 0
    } else {
      # Towards zero.
      q = floor(abs(a) / abs(b))
      if (a < 0) != (b < 0) {
        q = -q
      }
      if o == "/" {
        a = q
      } else {
        a -= q * b
      }
    }
  }
  return a
}

fn one_if(yes) {
  if yes {
    return 1
  }
  return 0
}

fn unary(x) {
  t = x.t
  x.t = t.next
  if is_op(t, "!") {
    return one_if(unary(x) == 0)
  }
  if is_op(t, "-") {
    return -unary(x)
  }
  if is_op(t, "+") {
    return unary(x)
  }
  if is_op(t, "~") {
    return -unary(x) - 1
  }
  if is_op(t, "(") {
    v = choice(x)
    if is_op(x.t, ")") {
      x.t = x.t.next
    } else {
      wrong(x.s, x.t, "condition", [x.t.v])
    }
    return v
  }
  if t.k == "num" {
    return whole(x.s, t).v
  }
  if t.k == "chr" {
    return character(x.s, t)
  }
  if t.k == "id" {
    # A name that is no macro counts as 0.
    if is_op(x.t, "(") {
      wrong(x.s, x.t, "condition", [x.t.v])
      x.t = new_token("eof", "", t.loc)
    }
    return 0
  }
  if t.k == "eof" {
    x.t = t
  }
  wrong(x.s, t, "condition", [t.v])
  return 0
}

# ---------------------------------------------------------------- numbers and characters

# A whole number: {v, u (unsigned), l (how many L), base}. The value is nil
# when this is no whole number.
fn whole(s, t) {
  text = lower(t.v)
  base = 10
  i = 1
  if starts_with(text, "0x") {
    base = 16
    i = 3
  } else if starts_with(text, "0b") {
    base = 2
    i = 3
  } else if starts_with(text, "0") {
    base = 8
  }
  v = 0
  n = 0
  while i <= len(text) {
    d = digit_value(text[i])
    if d >= base {
      if base == 8 and (d == 8 or d == 9) {
        wrong(s, t, "octal", [text[i]])
        return {v: 0, u: false, l: 0, base: base}
      }
      break
    }
    v = v * base + d
    n += 1
    i += 1
  }
  end = ""
  if i <= len(text) {
    end = text[i..len(text)]
  }
  r = {v: v, u: contains(end, "u"), l: len(end) - len(replace(end, "l", "")), base: base}
  if not (end in ["", "u", "l", "ul", "lu", "ll", "ull", "llu"]) or n == 0 {
    wrong(s, t, "suffix", [t.v[len(t.v) - len(end) + 1..len(t.v)]])
  }
  return r
}

fn digit_value(ch) {
  c = code_point(ch)
  if c >= 48 and c <= 57 {
    return c - 48
  }
  if c >= 97 and c <= 102 {
    return c - 87
  }
  if c >= 65 and c <= 70 {
    return c - 55
  }
  return 99
}

# Whether the text of a number is one with a point or an exponent.
fn has_point(text) {
  text = lower(text)
  if starts_with(text, "0x") {
    return contains(text, ".") or contains(text, "p")
  }
  return contains(text, ".") or contains(text, "e") or ends_with(text, "f") and not starts_with(text, "0b")
}

# A number with a point: {n, d, f (whether it ends with f)}, the number n / d.
fn with_point(s, t) {
  text = lower(t.v)
  base = 10
  i = 1
  if starts_with(text, "0x") {
    base = 16
    i = 3
  }
  n = 0
  below = 0
  point = false
  size = len(text)
  while i <= size {
    if text[i] == "." {
      if point {
        break
      }
      point = true
    } else {
      d = digit_value(text[i])
      if d >= base {
        break
      }
      n = n * base + d
      if point {
        below += 1
      }
    }
    i += 1
  }
  e = 0
  if i <= size and (text[i] == "e" or text[i] == "p") {
    i += 1
    minus = false
    if i <= size and (text[i] == "-" or text[i] == "+") {
      minus = text[i] == "-"
      i += 1
    }
    if i > size or digit_value(text[i]) > 9 {
      wrong(s, t, "exponent", [])
    }
    while i <= size and digit_value(text[i]) <= 9 {
      e = e * 10 + digit_value(text[i])
      i += 1
    }
    if minus {
      e = -e
    }
  }
  end = ""
  if i <= size {
    end = text[i..size]
  }
  if not (end in ["", "f", "l"]) {
    wrong(s, t, "suffix_point", [t.v[size - len(end) + 1..size]])
  }
  d = 1
  if base == 16 {
    e -= 4 * below
    base = 2
  } else {
    e -= below
  }
  if n == 0 {
    e = 0
  } else if e > 5000 {
    e = 5000
  } else if e < -5000 {
    e = -5000
  }
  if e >= 0 {
    n = n * base ^ e
  } else {
    d = base ^ -e
  }
  return {n: n, d: d, f: end == "f"}
}

let ESCAPES = {
  n: 10, t: 9, r: 13, a: 7, b: 8, f: 12, v: 11, e: 27, "\\": 92, "'": 39,
  "\"": 34, "?": 63
}

# The numbers of the characters between quotes: UTF-8 bytes, or code points
# when `wide`.
fn units(s, t, wide) {
  out = []
  text = t.v
  i = 1
  size = len(text)
  while i <= size {
    ch = text[i]
    i += 1
    if ch != "\\" {
      c = code_point(ch)
      if wide {
        push(out, c)
      } else {
        push_utf8(out, c)
      }
      continue
    }
    if i > size {
      break
    }
    ch = text[i]
    i += 1
    if has(ESCAPES, ch) {
      push(out, ESCAPES[ch])
    } else if ch == "x" {
      v = 0
      n = 0
      while i <= size and digit_value(text[i]) < 16 {
        v = v * 16 + digit_value(text[i])
        n += 1
        i += 1
      }
      if n == 0 {
        wrong(s, t, "hex_escape", [])
      }
      if not wide {
        v = bit_and(v, 255)
      }
      push(out, v)
    } else if digit_value(ch) < 8 {
      v = digit_value(ch)
      n = 1
      while i <= size and n < 3 and digit_value(text[i]) < 8 {
        v = v * 8 + digit_value(text[i])
        n += 1
        i += 1
      }
      push(out, v)
    } else if ch == "u" or ch == "U" {
      v = 0
      n = 4
      if ch == "U" {
        n = 8
      }
      while i <= size and n > 0 and digit_value(text[i]) < 16 {
        v = v * 16 + digit_value(text[i])
        n -= 1
        i += 1
      }
      if wide {
        push(out, v)
      } else {
        push_utf8(out, v)
      }
    } else if ch == "\r" or ch == "\n" {
      # The text goes on in the next line.
      if ch == "\r" and i <= size and text[i] == "\n" {
        i += 1
      }
    } else {
      warn(s, t, "escape", [ch])
      push_utf8(out, code_point(ch))
    }
  }
  return out
}

fn push_utf8(out, c) {
  if c < 128 {
    push(out, c)
  } else if c < 2048 {
    push(out, 192 + shift_right(c, 6))
    push(out, 128 + bit_and(c, 63))
  } else if c < 65536 {
    push(out, 224 + shift_right(c, 12))
    push(out, 128 + bit_and(shift_right(c, 6), 63))
    push(out, 128 + bit_and(c, 63))
  } else {
    push(out, 240 + shift_right(c, 18))
    push(out, 128 + bit_and(shift_right(c, 12), 63))
    push(out, 128 + bit_and(shift_right(c, 6), 63))
    push(out, 128 + bit_and(c, 63))
  }
}

# The value of 'a'.
fn character(s, t) {
  wide = get(t, "prefix") != nil and t.prefix != "u8"
  out = units(s, t, wide)
  if len(out) == 0 {
    wrong(s, t, "empty_character", [])
    return 0
  }
  if wide {
    return out[1]
  }
  if len(out) > 1 {
    warn(s, t, "long_character", [])
  }
  v = 0
  for b in out {
    v = bit_and(v * 256 + b, 4294967295)
  }
  if len(out) == 1 and v > 127 {
    v -= 256
  } else if v > 2147483647 {
    v -= 4294967296
  }
  return v
}

# The headers of C and of Unix that Osumium does not have yet: the message must
# not say that there is no such file.
let MISSING = [
  "aio.h", "arpa/inet.h", "complex.h", "cpio.h", "dirent.h", "dlfcn.h", "fcntl.h", "fenv.h",
  "fmtmsg.h", "fnmatch.h", "ftw.h", "getopt.h", "glob.h", "grp.h", "iconv.h", "langinfo.h",
  "libgen.h", "monetary.h", "mqueue.h", "ndbm.h", "net/if.h", "netdb.h", "netinet/in.h",
  "netinet/tcp.h", "nl_types.h", "poll.h", "pthread.h", "pwd.h", "regex.h", "sched.h", "search.h",
  "semaphore.h", "spawn.h", "stdatomic.h", "stropts.h", "sys/ipc.h", "sys/mman.h", "sys/msg.h",
  "sys/resource.h", "sys/select.h", "sys/sem.h", "sys/shm.h", "sys/socket.h", "sys/statvfs.h",
  "sys/times.h", "sys/uio.h", "sys/un.h", "sys/utsname.h", "sys/wait.h", "syslog.h",
  "tar.h", "termios.h", "tgmath.h", "threads.h", "uchar.h", "ulimit.h", "utime.h", "utmpx.h",
  "wordexp.h"
]

fn is_standard(name) {
  return name in MISSING
}
