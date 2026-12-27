# Matrices and vectors

[日本語](matrices.ja.md)

Statistics, pictures, simulations and neural networks do the same thing to
many numbers at once. Lang has matrices and vectors for that. They are part
of the language, so there is nothing to install or import.

They work in the [playground](../web/README.md) and in the
[extension for VS Code](../editors/vscode/README.md) just like that. The
`lang` command written in Rust does not know them yet. This is how to compile
a program with the compiler written in Lang, and run it
([more about the compiler](../bootstrap/README.md)):

```sh
sh bootstrap/build.sh                # once; needs Python and Node.js
build/lang build first.lang first    # on Linux with an x86-64 processor
./first
```

On other systems, compile to WebAssembly and run it with Node.js:

```sh
node host/run.mjs --allow build/lang.wasm build first.lang first.wasm
node host/run.mjs first.wasm
```

## First steps

A vector is a row of numbers. A matrix is a table of numbers, given row by
row.

```lang
let v = vector([10, 20])
let m = matrix([[1, 2], [3, 4]])
print(v * 1.5)
print(m + 1)
print(m + v)
print(m @ v)
```

```text
[15, 30]
[[2, 3], [4, 5]]
[[11, 22], [13, 24]]
[50, 110]
```

`+ - * / ^` and `mod` work number by number. `@` is the product of matrices
that you know from school or university: rows times columns.

Unlike other numbers in Lang, the numbers in a matrix are approximate (64
bits each, about 16 digits). Exact fractions would be far too slow here.

## Making them

| Write | You get |
|---|---|
| `vector([1, 2, 3])`, `vector(1..100)` | a vector from a list or a range |
| `matrix([[1, 2], [3, 4]])` | a matrix from its rows |
| `zeros(3)`, `zeros(2, 3)`, `ones(2, 3)` | only zeros, or only ones: a vector of 3, or 2 rows and 3 columns |
| `identity(3)` | 3 × 3, with ones from the top left to the bottom right |
| `random_matrix(2, 3)` | chance numbers from 0 up to 1 |
| `normal_matrix(2, 3)` | chance numbers around 0 that are normally distributed |
| `reshape(v, 2, 3)` | the same numbers in 2 rows and 3 columns |
| `transpose(m)` | rows and columns swapped; of a vector, a matrix with one column |

The numbers of `random_matrix` and `normal_matrix` are the same in every
run. A third argument, such as `random_matrix(2, 3, 7)`, starts somewhere
else.

## Which sizes fit together

Number by number, these can be combined:

- a matrix or a vector with a single number: `m * 2`
- two of the same size
- a matrix with a vector as long as its rows. The vector is used for every
  row: `m + v`
- a matrix with a matrix of one column. It is used for every column:
  `m / transpose(row_sums(m))`

For `@`, the left side needs as many columns as the right side has rows. A
vector stands for one row on the left and for one column on the right, and
two vectors give a single number.

```lang
let sales = matrix([[3, 5, 2], [4, 1, 6]])
let prices = vector([120, 80, 200])
print("income of each shop:", sales @ prices)
print("share of each product:", sales / transpose(row_sums(sales)))
print(prices @ prices)
```

```text
income of each shop: [1160, 1760]
share of each product: [[0.3, 0.5, 0.2], [0.363636363636, 0.0909090909091, 0.545454545455]]
60800
```

When the sizes do not fit, the program says so:

```lang
print(zeros(2, 3) @ zeros(2, 3))
```

```text
error[type]: for @ the left side must have as many columns as the right side has rows (3 and 2)
  --> first.lang:1
```

## Functions

| Write | You get |
|---|---|
| `sqrt` `exp` `log` `sin` `cos` `abs` | the function of every number |
| `tanh` `sigmoid` `relu` | the same, for neural networks |
| `softmax(m)` | every row turned into shares that add up to 1 |
| `sum` `avg` `min` `max` | one number for all of them |
| `max(m, 0)`, `min(a, b)` | the larger or smaller one, number by number |
| `row_sums(m)`, `column_sums(m)` | a vector with the sum of every row or column |
| `index_of_max(m)` | where the largest number of every row is, from 1 on |
| `dot(a, b)` | the product of two vectors, like `a @ b` |
| `shape(m)`, `len(m)` | rows and columns; how many rows |

## Rows, columns and single numbers

As in lists, positions start at 1. In a loop and in functions such as `map`,
a matrix is the list of its rows.

```lang
var m = matrix([[1, 2, 3], [4, 5, 6]])
print(m[2], m[2][1], column(m, 3))
m[1][1] = 100
for row in m {
  print(sum(row))
}
```

```text
[4, 5, 6] 4 [3, 6]
105
15
```

`m[2]` is not a copy: whoever changes `m[2][1]` changes the matrix. A part
such as `m[1..2]` is a copy.

## Learning from examples

This program finds the line that fits some points best. It starts with a
wrong line and goes downhill in small steps. Neural networks learn in the
same way, only with more numbers.

```lang
let hours = vector([1, 2, 3, 4, 5, 6])
let points = vector([52, 57, 66, 70, 74, 83])

slope = 0
start = 0
repeat 5000 {
  wrong = hours * slope + start - points
  slope -= 0.02 * avg(wrong * hours)
  start -= 0.02 * avg(wrong)
}
print("points = {round(slope, 2)} × hours + {round(start, 2)}")
print("after 8 hours: {round(slope * 8 + start)}")
```

```text
points = 6 × hours + 46
after 8 hours: 94
```

Two larger programs are in [`bench/`](../bench):

- [`neural.lang`](../bench/neural.lang) trains a network with two layers, in
  35 lines.
- [`attention.lang`](../bench/attention.lang) does the calculation inside a
  language model: 6 layers of a Transformer.

## How fast it is

[`bench/run.mjs`](../bench/run.mjs) times whole programs from start to end,
and checks that they print the same in Lang and in Python. These numbers are
milliseconds on a virtual machine with 4 processors (Intel Xeon, 2.3 GHz,
with AVX-512), with Python 3.13 and NumPy 2.5.3:

| program | what it does | Lang | NumPy | Python alone |
|---|---|---:|---:|---:|
| `attention` | reads 20 texts with 6 layers of a Transformer | 309 | 648 | |
| `neural` | trains a small neural network, 1000 steps | 37 | 130 | 2021 |
| `vectors` | functions of a million numbers, 20 times | 63 | 410 | 4925 |
| `product` | 20 products of 1000 × 1000 matrices | 152 | 285 | |

Lang is ahead here for three reasons. Nothing has to be read and carried out
step by step between the calculations, and loading NumPy alone takes 60 ms.
Long vectors are divided among the processors, which NumPy only does for
products. And what is only a step of a calculation gives its memory back at
once, so the next step finds it in the processor's cache.

Single operations are much closer ([`bench/parts.mjs`](../bench/parts.mjs)).
For products of n × n matrices, this many billion additions and
multiplications are done in a second:

| n | 32 | 64 | 100 | 200 | 500 | 1000 | 2000 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Lang, 1 thread | 70 | 81 | 71 | 80 | 72 | 76 | 77 |
| NumPy, 1 thread | 35 | 65 | 77 | 61 | 69 | 71 | 77 |
| Lang, 4 threads | 71 | 81 | 70 | 285 | 184 | 255 | 302 |
| NumPy, 4 threads | 33 | 65 | 77 | 173 | 249 | 282 | 291 |

And for vectors of three lengths, each number takes this many nanoseconds:

| | Lang, 1000 | NumPy | Lang, 30,000 | NumPy | Lang, 1,000,000 | NumPy |
|---|---:|---:|---:|---:|---:|---:|
| `x + y` | 0.20 | 0.50 | 0.26 | 0.40 | 0.26 | 0.86 |
| `x / y` | 0.61 | 0.90 | 0.60 | **0.54** | 0.27 | 0.86 |
| `sqrt` | 0.88 | 1.12 | 0.89 | **0.81** | 0.26 | 0.82 |
| `exp` | 0.81 | 1.03 | 0.82 | **0.64** | 0.24 | 0.70 |
| `log` | 0.91 | 1.24 | 0.91 | **0.85** | 0.39 | 1.00 |
| `y ^ 0.3` | 4.28 | **2.86** | 4.22 | **2.27** | 1.12 | 2.25 |
| `sin` | 1.80 | 4.36 | 1.78 | 4.00 | 0.52 | 4.10 |
| `tanh` | 1.06 | 1.69 | 1.03 | 1.34 | 0.36 | 1.45 |
| `sum` | 0.07 | 0.59 | 0.06 | 0.19 | 0.03 | 0.28 |
| dot product | 0.06 | 0.71 | 0.09 | 0.09 | 0.13 | 0.15 |

NumPy is faster where it is printed in bold, and for products of about
500 × 500 with several threads.

WebAssembly works on two numbers at once instead of up to eight, and with
one thread. There `attention` takes 4.0 s and `product` 2.8 s. For large
calculations, make an executable.

## What to know

- Matrices have at most two dimensions, and their numbers always have 64
  bits. Large language models are trained with shorter numbers on graphics
  processors, which Lang does not use. For that, take PyTorch or JAX.
- There is nothing yet that finds gradients by itself, solves equations or
  inverts a matrix.
- A program uses as many threads as there are processors when the work is
  large enough. `LANG_THREADS=1 ./program` keeps it to one. The results are
  the same with any number of threads.
- On another kind of processor, and in WebAssembly, the last digits of a
  result can differ, because more or fewer numbers are added at once.
- An executable takes back the memory of matrices that nothing uses any
  more. In WebAssembly only those that are steps of a calculation are taken
  back. What was in a variable stays, so a program that runs for long needs
  more and more memory there.
