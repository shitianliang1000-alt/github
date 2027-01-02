# Running programs written in Python and C

[日本語](scripts.ja.md)

The `osumium` command runs not only programs written in Osumium, but also ones
written in Python (`.py`) and C (`.c`). Neither Python nor a C compiler has
to be installed.

```sh
osumium prices.py
osumium mean.c
```

When something is wrong, the error comes **in the words of that language**:
in Python's form for a program in Python, and in gcc's for one in C. Below
the errors of C there is an explanation. Its language follows the letters
that the program itself is written with, or `--lang en` says which one
(`en` `ja` `zh` `ko` `es` `fr` `pt`, or `none` for no explanations).

The VS Code extension and the playground in the browser run only Osumium so far.

## Errors in Python

```python
prices = {"apple": 120, "orange": 80}

def total(names):
    return sum(prices[name] for name in names)

print(total(["apple", "orange"]))
print(total(["apple", "grape"]))
```

```text
$ osumium prices.py
200
Traceback (most recent call last):
  File "/home/hanako/prices.py", line 7, in <module>
    print(total(["apple", "grape"]))
          ~~~~~^^^^^^^^^^^^^^^^^^^^
  File "/home/hanako/prices.py", line 4, in total
    return sum(prices[name] for name in names)
  File "/home/hanako/prices.py", line 4, in <genexpr>
    return sum(prices[name] for name in names)
               ~~~~~~^^^^^^
KeyError: 'grape'
```

These are the same characters that python3 shows. Mistakes in how the
program is written (`SyntaxError`) look the same too, and the whole program
is checked before it starts.

## Errors in C

What is wrong before the program runs is shown the way gcc does it:

```c
#include <stdio.h>

int main(void) {
    int apples = 3
    printf("%d apples\n", apples);
    return 0;
}
```

```text
$ osumium --lang en apples.c
apples.c: In function 'main':
apples.c:5:5: error: expected ',' or ';' before 'printf'
    5 |     printf("%d apples\n", apples);
      |     ^~~~~~
      = help: a ; is missing at the end of the statement before this
```

What only turns out while it runs makes a program in C stop without a word,
or go on with a wrong value. Osumium says where it is:

```c
#include <stdio.h>

int mean(int sum, int count) {
    return sum / count;
}

int main(void) {
    printf("%d\n", mean(300, 4));
    printf("%d\n", mean(300, 0));
    return 0;
}
```

```text
$ osumium --lang en mean.c
75
mean.c:4:16: runtime error: division by zero
    4 |     return sum / count;
      |                ^
      = help: a whole number cannot be divided by 0. Check the number first, for example: if (b != 0)
```

The same goes for reading or writing outside of an array whose size is
known, for memory given to `free` twice, and for functions that call each
other until the stack is full.

## Making an executable or a module

```sh
osumium build mean.c mean          # an executable for Linux on x86-64
osumium build mean.c mean.wasm     # a WebAssembly module
osumium check mean.c               # only look for mistakes
```

The files that `build` makes need nothing else.

## What Osumium promises

| | Python (`.py`) | C (`.c`) |
|---|---|---|
| The model | python3 3.13 | gcc 13 on Linux (x86-64, C17) |
| What a correct program prints, and the number it ends with | the same as the model | the same as the model |
| Mistakes that are found before the program starts | the same words at the same place | the same words at the same place, and an explanation below them. Of the warnings only the usual ones |
| Mistakes while it runs | the same exceptions and tracebacks | C leaves open what happens, so this is not the same: a division by 0, a place outside of an array whose size is known or a second `free` stop the program and are shown. Others may go unnoticed |
| What is not there yet | an error when the program comes to it: a `NotImplementedError`, an `AttributeError`, or a `ModuleNotFoundError` with "Osumium does not have this module of Python yet" | an error before the program starts: "not supported by Osumium yet" or "Osumium does not have …" |
| What is not promised | speed, memory, the value of `id()`, the order of a set of texts, the last digit of `math` | speed, memory, addresses, what is in a variable that was never set |

What is not there yet is never passed over in silence, and nothing runs with
another result because of it. If that happens, it is a mistake in Osumium:
[please tell us](https://github.com/shitianliang1000-alt/osumium/issues).

The [compatibility policy](compatibility.en.md) is only about programs in
`.os` files. What Python and C programs do can change with every version, to
come closer to the model. The lines that [settle the folders](spec.en.md#files-and-environment-variables)
are only for `.os` files, too.

## What works, and what does not yet

**Python**

- Functions, classes, exceptions, generators, comprehensions, `match`,
  `with`, decorators, f-strings, whole numbers of any size, complex numbers,
  `bytes`, sets, files, `input()`, `async` and `await`, and `import` of other
  `.py` files and folders.
- All methods of numbers, texts, lists, tuples, dictionaries, sets and
  `bytes`.
- These modules, among others:

  | For | Modules |
  |---|---|
  | data and files | `csv` `json` `configparser` `os` `os.path` `pathlib` `shutil` `glob` `fnmatch` `tempfile` `io` `struct` `base64` `binascii` `codecs` `zlib` |
  | numbers | `math` `statistics` `decimal` `fractions` `random` `secrets` `numbers` |
  | dates and times | `datetime` `calendar` `zoneinfo` `time` `timeit` |
  | texts | `re` `string` `textwrap` `difflib` `unicodedata` `html` `shlex` `pprint` `reprlib` `urllib.parse` |
  | parts of programs | `collections` `itertools` `functools` `operator` `heapq` `bisect` `copy` `enum` `dataclasses` `typing` `types` `abc` `contextlib` `weakref` `inspect` `ast` |
  | several things at once, and other programs | `asyncio` `threading` `queue` `concurrent.futures` `contextvars` `subprocess` `signal` |
  | commands and tests | `argparse` `getopt` `getpass` `logging` `warnings` `traceback` `unittest` `unittest.mock` `platform` `sys` `atexit` |
  | checksums | `hashlib` `hmac` `uuid` |

- Not yet: the modules `gzip`, `zipfile`, `xml`, `html.parser`, `pickle`,
  `tomllib`, `locale`, `sqlite3`, `multiprocessing`, `tkinter` and all that
  need a network, such as `socket` and `urllib.request`; `except*`; `exec`
  and `eval` of statements (expressions work); `breakpoint` and `help`; and
  packages from pip such as NumPy.

**C** (C17 and much of what gcc adds to it)

- Structures, unions, bit-fields, pointers to functions, arrays of variable
  length, variable arguments, `goto`, the preprocessor, `_Generic`,
  statements in expressions, and many of `__attribute__` and `__builtin_`.
- From the library `stdio.h`, `stdlib.h`, `string.h`, `math.h`, `ctype.h`,
  `time.h`, `errno.h`, `signal.h`, `wchar.h`, `locale.h`, `unistd.h`,
  `sys/stat.h` and others, with every function that they declare except
  `setjmp` and `longjmp`.
- Not yet: `asm` with instructions, `setjmp`, `_Complex`, functions inside
  functions, `__int128`, threads, `stdatomic.h`, libraries of your own
  (`-l`), and more than one `.c` file.

Some differences are good to know:

- As with python3 and programs made by gcc, nobody is asked before files are
  read or written. Run only programs that may do so.
- The last digit of calculations from `math` can differ from python3's.
- As in Python, only one thread runs at a time. On macOS, Windows and ARM64,
  where Node.js runs the script, threads need Node.js 25 or newer; the Osumium
  that you download has it.
- `asyncio` has no network.
- `__del__` is never called, and a generator that nobody uses any more is not
  closed: what stands in its `finally` does not run. Files are best closed
  with `with`.
- Files without `encoding=` are UTF-8 on every computer. Other encodings,
  such as `"cp932"`, work when the script writes their name.
- In a traceback, the lines inside of Python's own modules are left out.
- The first time, and after a change, the program is compiled. It takes about
  0.03 seconds for C and 0.2 seconds for Python until it starts, and up to a
  second for scripts that use many modules. [The second time starts at
  once](guide.en.md#the-second-time-starts-at-once).

## How this is checked

[`tests/scripts`](../tests/scripts) has small programs, and what python3 and
gcc make of them. `tests/scripts.mjs` runs them and compares the output, the
errors and the number that the program ends with. The examples on this page
are tested in the same way. `missing.txt` shows the errors for what is not
there yet. Many modules were also compared with python3 on programs, patterns
and data made at random.

```sh
node tests/scripts.mjs build/osumium
node tests/scripts.mjs build/osumium.wasm
```

What reads Python and C, and everything that such programs need while they
run, is written in Osumium ([the parts](../bootstrap/README.md#the-parts)).
