# Python と C のプログラムを動かす

[English](scripts.en.md)

`lang` コマンドは、Lang のプログラムだけでなく、Python（`.py`）と C（`.c`）で書いたプログラムも
そのまま動かします。Python も C のコンパイラも入れておく必要はありません。

```sh
build/lang prices.py
build/lang mean.c
```

まちがいがあったときは、**その言語のことば**でエラーを出します。Python のプログラムなら
Python の、C のプログラムなら gcc の形です。C では、その下に説明が付きます。説明は
プログラムに書いてある文字から言葉を選び、`--lang ja` のように指定することもできます
（`en` `ja` `zh` `ko` `es` `fr` `pt`、いらないときは `none`）。

いま動くのは、x86-64 の Linux（`build/lang`）と、Node.js のあるところ
（`node host/run.mjs --allow build/lang.wasm prices.py`）です。`build/` は
[`sh bootstrap/build.sh`](../bootstrap/README.ja.md) で作ります。VS Code の拡張機能と
ブラウザのプレイグラウンドは、まだ Lang だけです。

## Python のエラー

```python
prices = {"りんご": 120, "みかん": 80}

def total(names):
    return sum(prices[name] for name in names)

print(total(["りんご", "みかん"]))
print(total(["りんご", "ぶどう"]))
```

```text
$ lang prices.py
200
Traceback (most recent call last):
  File "/home/hanako/prices.py", line 7, in <module>
    print(total(["りんご", "ぶどう"]))
          ~~~~~^^^^^^^^^^^^^^^^^^^^^^
  File "/home/hanako/prices.py", line 4, in total
    return sum(prices[name] for name in names)
  File "/home/hanako/prices.py", line 4, in <genexpr>
    return sum(prices[name] for name in names)
               ~~~~~~^^^^^^
KeyError: 'ぶどう'
```

python3 で動かしたときと同じ文字です。書き方のまちがい（`SyntaxError`）も同じ形で、動かす前に
全部を調べます。

## C のエラー

動かす前に見つかるまちがいは、gcc と同じ形で出ます。

```c
#include <stdio.h>

int main(void) {
    int apples = 3
    printf("りんごは %d 個\n", apples);
    return 0;
}
```

```text
$ lang apples.c
apples.c: In function 'main':
apples.c:5:5: error: expected ',' or ';' before 'printf'
    5 |     printf("りんごは %d 個\n", apples);
      |     ^~~~~~
      = 説明: この直前の文の終わりに「;」がありません。「;」を付けてください
```

動かしてから分かるまちがいは、C では何も言わずに止まったり、おかしな値のまま進んだりします。
Lang は場所を教えます。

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
$ lang --lang ja mean.c
75
mean.c:4:16: runtime error: division by zero
    4 |     return sum / count;
      |                ^
      = 説明: 整数を 0 で割ることはできません。割る前に「if (b != 0)」のように確かめてください
```

配列の外を読み書きしたとき（大きさの分かる配列）、`free` を2回したとき、関数を呼びすぎてスタックが
足りなくなったときも同じように知らせます。

## 実行ファイルやモジュールにする

```sh
build/lang build mean.c mean          # x86-64 の Linux で動く実行ファイル
build/lang build mean.c mean.wasm     # WebAssembly のモジュール
build/lang check mean.c               # まちがいを調べるだけ
```

`build` で作ったファイルには、ほかに何もいりません。

## できること、まだできないこと

**Python**（3.13 の決まりに合わせています）

- 関数、クラス、例外、ジェネレータ、内包表記、`match`、`with`、デコレータ、f文字列、大きな整数、
  複素数、`bytes`、集合、ファイル、`input()`、ほかの `.py` ファイルやフォルダの `import`。
- モジュールは `math` `sys` `time` `string` `random`。**ほかの標準モジュールは、これから
  増やします**（いまは `ModuleNotFoundError` になります）。
- まだできないもの: `async`、`except*`、`eval` と `exec`、pip で入れるパッケージ（NumPy など）。

**C**（C17 と、gcc の書き方の多く）

- 構造体、共用体、ビットフィールド、関数ポインタ、可変長配列、可変個の引数、`goto`、
  プリプロセッサ、`_Generic`、文の式、`__attribute__` と `__builtin_` の多く。
- ライブラリは `stdio.h` `stdlib.h` `string.h` `math.h` `ctype.h` `time.h` `errno.h`
  `signal.h` `wchar.h` `unistd.h` `sys/stat.h` など。
- まだできないもの: 命令を書いた `asm`、`setjmp`、`_Complex`、関数の中の関数、`__int128`、
  スレッド、自分のライブラリ（`-l`）、2つ以上の `.c` ファイル。

知っておくとよい違いもあります。

- `python3` や gcc で作ったプログラムと同じく、ファイルの読み書きに許可を求めません。
  動かしてよいプログラムだけを動かしてください。
- `math` の計算は、最後の1桁が python3 と違うことがあります。
- 使い終わったメモリは、まだ返しません。長く動かして大量に作るプログラムには向きません。
- 動かすたびにコンパイルするので、始まるまでに C で約 0.05 秒、Python で約 0.2 秒かかります。

## どう確かめているか

[`tests/scripts`](../tests/scripts) に、小さなプログラムと、python3 と gcc での結果があります。
`tests/scripts.mjs` がそれを動かして、画面への出力、エラー、終了の番号が同じかを確かめます。
このページの例も、同じようにテストしています。

```sh
node tests/scripts.mjs build/lang
node tests/scripts.mjs build/lang.wasm
```

Python と C を読む部分も、動かすのに必要な部品も、すべて Lang で書いてあります
（[中身](../bootstrap/README.ja.md#中身)）。
