# Running programs written in Python and C

[日本語](scripts.ja.md)

The `lang` command runs not only programs written in Lang, but also ones
written in Python (`.py`) and C (`.c`). Neither Python nor a C compiler has
to be installed.

```sh
build/lang prices.py
build/lang mean.c
```

When something is wrong, the error comes **in the words of that language**:
in Python's form for a program in Python, and in gcc's for one in C. Below
the errors of C there is an explanation. Its language follows the letters
that the program itself is written with, or `--lang en` says which one
(`en` `ja` `zh` `ko` `es` `fr` `pt`, or `none` for no explanations).

For now this works on Linux with an x86-64 processor (`build/lang`), and
wherever there is Node.js (`node host/run.mjs --allow build/lang.wasm prices.py`).
[`sh bootstrap/build.sh`](../bootstrap/README.md) makes `build/`. The VS
Code extension and the playground in the browser know only Lang so far.

## Errors in Python

```python
prices = {"apple": 120, "orange": 80}

def total(names):
    return sum(prices[name] for name in names)

print(total(["apple", "orange"]))
print(total(["apple", "grape"]))
```

```text
$ lang prices.py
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
$ lang --lang en apples.c
apples.c: In function 'main':
apples.c:5:5: error: expected ',' or ';' before 'printf'
    5 |     printf("%d apples\n", apples);
      |     ^~~~~~
      = help: a ; is missing at the end of the statement before this
```

What only turns out while it runs makes a program in C stop without a word,
or go on with a wrong value. Lang says where it is:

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
$ lang --lang en mean.c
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
build/lang build mean.c mean          # an executable for Linux on x86-64
build/lang build mean.c mean.wasm     # a WebAssembly module
build/lang check mean.c               # only look for mistakes
```

The files that `build` makes need nothing else.

## What works, and what does not yet

**Python** (following version 3.13)

- Functions, classes, exceptions, generators, comprehensions, `match`,
  `with`, decorators, f-strings, whole numbers of any size, complex numbers,
  `bytes`, sets, files, `input()`, and `import` of other `.py` files and
  folders.
- The modules `math`, `sys`, `time`, `string` and `random`. **Other
  standard modules are being added**; until then they end in a
  `ModuleNotFoundError`.
- Not yet: `async`, `except*`, `eval` and `exec`, and packages from pip
  such as NumPy.

**C** (C17 and much of what gcc adds to it)

- Structures, unions, bit-fields, pointers to functions, arrays of variable
  length, variable arguments, `goto`, the preprocessor, `_Generic`,
  statements in expressions, and many of `__attribute__` and `__builtin_`.
- From the library `stdio.h`, `stdlib.h`, `string.h`, `math.h`, `ctype.h`,
  `time.h`, `errno.h`, `signal.h`, `wchar.h`, `unistd.h`, `sys/stat.h` and
  others.
- Not yet: `asm` with instructions, `setjmp`, `_Complex`, functions inside
  functions, `__int128`, threads, libraries of your own (`-l`), and more
  than one `.c` file.

Some differences are good to know:

- As with python3 and programs made by gcc, nobody is asked before files are
  read or written. Run only programs that may do so.
- The last digit of calculations from `math` can differ from python3's.
- Memory that is no longer used is not given back yet, so programs that run
  for long and make very much are not for this version.
- Every run compiles the program first. It takes about 0.05 seconds for C
  and 0.2 seconds for Python until it starts.

## How this is checked

[`tests/scripts`](../tests/scripts) has small programs, and what python3 and
gcc make of them. `tests/scripts.mjs` runs them and compares the output, the
errors and the number that the program ends with. The examples on this page
are tested in the same way.

```sh
node tests/scripts.mjs build/lang
node tests/scripts.mjs build/lang.wasm
```

What reads Python and C, and everything that such programs need while they
run, is written in Lang ([the parts](../bootstrap/README.md#the-parts)).
