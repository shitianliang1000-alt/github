# Python と C のプログラムを動かす

[English](scripts.en.md)

`osumium` コマンドは、Osumium のプログラムだけでなく、Python（`.py`）と C（`.c`）で書いたプログラムも
そのまま動かします。Python も C のコンパイラも入れておく必要はありません。

```sh
osumium prices.py
osumium mean.c
```

間違いがあったときは、**その言語のことば**でエラーを出します。Python のプログラムなら
Python の、C のプログラムなら gcc の形です。C では、その下に説明が付きます。説明は
プログラムに書いてある文字から言葉を選び、`--lang ja` のように指定することもできます
（`en` `ja` `zh` `ko` `es` `fr` `pt`、いらないときは `none`）。

VS Code の拡張機能とブラウザのプレイグラウンドが動かすのは、まだ Osumium だけです。

## Python のエラー

```python
prices = {"りんご": 120, "みかん": 80}

def total(names):
    return sum(prices[name] for name in names)

print(total(["りんご", "みかん"]))
print(total(["りんご", "ぶどう"]))
```

```text
$ osumium prices.py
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

python3 で動かしたときと同じ文字です。書き方の間違い（`SyntaxError`）も同じ形で、動かす前に
全部を調べます。

## C のエラー

動かす前に見つかる間違いは、gcc と同じ形で出ます。

```c
#include <stdio.h>

int main(void) {
    int apples = 3
    printf("りんごは %d 個\n", apples);
    return 0;
}
```

```text
$ osumium apples.c
apples.c: In function 'main':
apples.c:5:5: error: expected ',' or ';' before 'printf'
    5 |     printf("りんごは %d 個\n", apples);
      |     ^~~~~~
      = 説明: この直前の文の終わりに「;」がありません。「;」を付けてください
```

動かしてから分かる間違いは、C では何も言わずに止まったり、おかしな値のまま進んだりします。
Osumium は場所を教えます。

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
$ osumium --lang ja mean.c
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
osumium build mean.c mean          # x86-64 の Linux で動く実行ファイル
osumium build mean.c mean.wasm     # WebAssembly のモジュール
osumium check mean.c               # まちがいを調べるだけ
```

`build` で作ったファイルには、ほかに何もいりません。

## どこまで約束するか

| | Python（`.py`） | C（`.c`） |
|---|---|---|
| 手本 | python3 3.13 | Linux の gcc 13（x86-64、C17） |
| 正しく書いたプログラムの出力と、終わりの番号 | 手本と同じ | 手本と同じ |
| 動かす前に見つかる間違い | 文も場所も手本と同じ | 文と場所は手本と同じで、下に説明が付く。警告は、よくあるものだけ |
| 動かしているときの間違い | 例外の文も、たどった場所も手本と同じ | C では決まっていないので、手本とは違う。0 での割り算、大きさの分かる配列の外、2 回の `free` などは、場所を教えて止まる。見つけられないものもある |
| まだできないもの | そこに来たときにエラー。`NotImplementedError` か `AttributeError` か、「Osumium does not have this module of Python yet」の付いた `ModuleNotFoundError` | 動かす前に、「not supported by Osumium yet」か「Osumium does not have …」のエラー |
| 約束しないもの | 速さ、使うメモリ、`id()` の値、文字列の集合の並び順、`math` の最後の 1 桁 | 速さ、使うメモリ、アドレス、値を入れていない変数の中身 |

まだできないものを、黙って飛ばしたり、違う結果で動かしたりはしません。もしそうなったら、
Osumium の間違いです。[教えてください](https://github.com/shitianliang1000-alt/osumium/issues)。

[互換性の約束](compatibility.ja.md)に入るのは、`.os` のプログラムだけです。Python と C の
プログラムの動きは、手本に近づけるために、どのバージョンでも変わることがあります。
[使えるフォルダを決める行](spec.ja.md#ファイルと環境変数)も、`.os` のプログラムだけのものです。

## できること、まだできないこと

**Python**

- 関数、クラス、例外、ジェネレータ、内包表記、`match`、`with`、デコレータ、f文字列、大きな整数、
  複素数、`bytes`、集合、ファイル、`input()`、`async` と `await`、ほかの `.py` ファイルやフォルダの
  `import`。
- 数、文字列、リスト、タプル、辞書、集合、`bytes` のメソッドは、全部あります。
- モジュールは、次のものなどがあります。

  | 使いみち | モジュール |
  |---|---|
  | データとファイル | `csv` `json` `configparser` `os` `os.path` `pathlib` `shutil` `glob` `fnmatch` `tempfile` `io` `struct` `base64` `binascii` `codecs` `zlib` |
  | 数 | `math` `statistics` `decimal` `fractions` `random` `secrets` `numbers` |
  | 日付と時刻 | `datetime` `calendar` `zoneinfo` `time` `timeit` |
  | 文字列 | `re` `string` `textwrap` `difflib` `unicodedata` `html` `shlex` `pprint` `reprlib` `urllib.parse` |
  | プログラムの部品 | `collections` `itertools` `functools` `operator` `heapq` `bisect` `copy` `enum` `dataclasses` `typing` `types` `abc` `contextlib` `weakref` `inspect` `ast` |
  | 同時に動かす、ほかのプログラムを動かす | `asyncio` `threading` `queue` `concurrent.futures` `contextvars` `subprocess` `signal` |
  | コマンドとテスト | `argparse` `getopt` `getpass` `logging` `warnings` `traceback` `unittest` `unittest.mock` `platform` `sys` `atexit` |
  | チェックサム | `hashlib` `hmac` `uuid` |

- まだできないもの: `gzip` `zipfile` `xml` `html.parser` `pickle` `tomllib` `locale` `sqlite3`
  `multiprocessing` `tkinter` と、`socket` や `urllib.request` のようにネットワークを使うモジュール。
  `except*`、文の `exec` と `eval`（式はできます）、`breakpoint` と `help`、
  pip で入れるパッケージ（NumPy など）。

**C**（C17 と、gcc の書き方の多く）

- 構造体、共用体、ビットフィールド、関数ポインタ、可変長配列、可変個の引数、`goto`、
  プリプロセッサ、`_Generic`、文の式、`__attribute__` と `__builtin_` の多く。
- ライブラリは `stdio.h` `stdlib.h` `string.h` `math.h` `ctype.h` `time.h` `errno.h`
  `signal.h` `wchar.h` `locale.h` `unistd.h` `sys/stat.h` など。そこに書いてある関数は、
  `setjmp` と `longjmp` のほかは全部使えます。
- まだできないもの: 命令を書いた `asm`、`setjmp`、`_Complex`、関数の中の関数、`__int128`、
  スレッド、`stdatomic.h`、自分のライブラリ（`-l`）、2つ以上の `.c` ファイル。

知っておくとよい違いもあります。

- `python3` や gcc で作ったプログラムと同じく、どのファイルでも読み書きでき、ほかのプログラムも動かせます。
  信用できるプログラムだけを動かしてください。
- `math` の計算は、最後の1桁が python3 と違うことがあります。
- Python と同じく、スレッドは一度に 1 つずつ動きます。macOS・Windows・ARM64 では Node.js が
  スクリプトを動かすので、スレッドには Node.js 25 以降が要ります。ダウンロードした Osumium には
  入っています。
- `asyncio` でネットワークは使えません。
- `__del__` は呼ばれません。使わなくなったジェネレータも閉じないので、その中の `finally` は
  動きません。ファイルは `with` で開くのが安心です。
- `encoding=` を書かないファイルは、どのコンピューターでも UTF-8 です。`"cp932"` のような
  ほかの文字コードは、スクリプトに名前を書けば使えます。
- エラーの「Traceback」では、Python に付いているモジュールの中の行を省きます。
- 最初の 1 回と、書き換えたあとは、コンパイルするので、始まるまでに C で約 0.03 秒、Python で約 0.2 秒、モジュールをたくさん使うスクリプトでは 1 秒ほどかかります。[2 回目からはすぐ始まります](guide.ja.md#2-回目からはすぐ始まる)。

## どう確かめているか

[`tests/scripts`](../tests/scripts) に、小さなプログラムと、python3 と gcc での結果があります。
`tests/scripts.mjs` がそれを動かして、画面への出力、エラー、終了の番号が同じかを確かめます。
このページの例も、同じようにテストしています。まだできないものがどんなエラーになるかは、
`missing.txt` にあります。多くのモジュールは、でたらめに作ったプログラムやデータでも、
python3 と比べました。

```sh
node tests/scripts.mjs build/osumium
node tests/scripts.mjs build/osumium.wasm
```

Python と C を読む部分も、動かすのに必要な部品も、すべて Osumium で書いてあります
（[中身](../bootstrap/README.ja.md#中身)）。
