# Compatibility

[日本語](compatibility.ja.md)

A program that works today should work the same with a newer Lang. This page is the promise that keeps it so. While Lang is being rewritten in Lang, it also says what the new version is measured against.

## What is kept

None of these changes without the steps below.

- **What programs mean**: what the [specification](spec.en.md) says a program calculates, prints, and stops at.
- **The words**: the keywords and functions in all seven languages of the [reference](reference.md), the names of [units](units.md), and the `# lang:` line. A program and its [translations](spec.en.md#translating) mean the same.
- **The promise about permissions**: a program can do only what it declares and what is then allowed.
- **The `lang` command**: the names of its commands and options, and its exit codes (0, 1, 2 and 3).
- **The use from JavaScript**: the functions [on that page](javascript.en.md) and what they take.

## What may change

These can change in any version. A program should not depend on them.

- The wording of messages and explanations. They are often rewritten to be clearer.
- How much time and memory something takes, and how deep function calls can be nested.
- The digits of approximate results, such as those of `sin` and `sqrt`, beyond the ones that are shown.
- What programs written in Python and C do. They come closer to python3 and gcc ([what Lang promises](scripts.en.md#what-lang-promises)).
- The JSON that `language/` gives to editors, the functions inside `runtime/`, and the insides of the files that the compiler makes.

## When a meaning has to change

A version has three numbers, such as `0.1.0`. The third grows when only mistakes are mended. The second grows when there is something new.

- **Before 1.0.0 (now)**: a meaning can change when the second number grows. [What's new](whatsnew.en.md) lists every such change, with what to write instead.
- **From 1.0.0 on**: as long as the first number stays, programs that worked keep working. If a meaning has to change after all, it happens like this:
  1. An issue explains why, and people say what they think.
  2. In the next version, `lang check` notices what is going to change and tells the new way to write it. `lang fix` mends what it can.
  3. The change comes at least a year and two versions later.

Two things may change at once: a mistake that touches safety, and behaviour that differs from this specification where the specification is right. [What's new](whatsnew.en.md) lists these too.

A new keyword would break a program that uses the word as a name, so new keywords take the same steps. New functions do not: a program that defines the same name keeps using its own.

## How it is checked

What Lang means is written down not only in words but in tests. [tests/cases](../tests/cases) and [tests/calls](../tests/calls) hold small programs, with what each prints or the error it stops with. `tests/run.mjs` runs them with any version of Lang.

```bash
node tests/run.mjs --with "target/release/lang --allow"
node tests/run.mjs build/lang.wasm
```

The first is today's `lang` command, written in Rust; the second is the new compiler, written in Lang. CI runs both for every change. The examples in the specification are checked the same way.

The new compiler takes the place of the `lang` command when it passes all the tests and every program in `examples/` prints the same with it. What it cannot do yet is listed in [bootstrap/README.md](../bootstrap/README.md).
