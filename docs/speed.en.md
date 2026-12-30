# The speed of Osumium

[日本語](speed.ja.md) · [README](../README.en.md)

These are programs in Osumium that the compiler made into executable files, and the same programs in Python (start to finish; Linux, four processors of an Intel Xeon at 2.3 GHz, Python 3.13).

| program | what it does | Osumium | Python | |
|---|---|---:|---:|---:|
| `calls` | a function called about 11 million times | 15 ms | 307 ms | 21 × |
| `loops` | a loop over whole numbers, about 36 million rounds | 108 ms | 1,916 ms | 18 × |
| `records` | 2 million payments between maps | 52 ms | 895 ms | 17 × |
| `start` | prints one word | 1.2 ms | 12 ms | 9.9 × |
| `lists` | primes with a sieve of 5 million items | 57 ms | 562 ms | 9.8 × |
| `digits` | numbers with thousands of digits | 4.8 ms | 21 ms | 4.4 × |
| `functions` | map, filter and sorted with a million numbers | 132 ms | 399 ms | 3.0 × |
| `words` | counting 200,000 words | 44 ms | 110 ms | 2.5 × |

Calculations with matrices, the kind that AI needs, are compared with NumPy (2.5.3) as well.

| program | what it does | Osumium | NumPy | Python alone |
|---|---|---:|---:|---:|
| `attention` | the calculation inside a language model (6 layers of a Transformer) | 309 ms | 648 ms | |
| `neural` | training a small neural network | 37 ms | 130 ms | 2,021 ms |
| `vectors` | functions of a million numbers, 20 times | 63 ms | 410 ms | 4,925 ms |
| `product` | products of 1000 × 1000 matrices, 20 times | 152 ms | 285 ms | |

Single operations are closer, and NumPy is faster at some of them ([in detail](matrices.en.md#how-fast-it-is)). Compiling takes 0.05 to 0.1 s per program on top of that. Reproduce: `node bench/run.mjs build/stage3.wasm` (it also checks that the output matches the Python versions).

`osumium FILE` compiles a program in the same way and then runs it. It keeps what it has made, so you wait for the compiler only the first time, and after a change ([more](guide.en.md#the-second-time-starts-at-once)).
