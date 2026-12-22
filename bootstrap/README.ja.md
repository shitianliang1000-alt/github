# Rust を使わずに Lang を作る

[English](README.md)

Lang は Lang 自身で書き直している途中です。[`compiler/`](../compiler) のコンパイラは
Lang のプログラムで、Lang のプログラムを WebAssembly のモジュールに変えます。そのモジュールは
[`host/run.mjs`](../host/run.mjs) が Node.js で動かします。コンパイラは自分自身をコンパイル
できるので、作るのに Rust はいりません。

残る問題は1つです。まだ WebAssembly のコンパイラがないうちに、最初の1回をどう動かすか。その答えが
[`lang0.py`](lang0.py) です。Lang core（コンパイラを書くのに使っている Lang の部分）を Python に
翻訳する小さなプログラムで、Python の標準ライブラリしか使いません。Python がコンパイラを1回だけ
動かし、あとはコンパイラが自分を作ります。

```sh
sh bootstrap/build.sh          # できたものは build/ に入ります
```

| 段 | コマンド | できるもの |
|---|---|---|
| 1 | `python3 bootstrap/lang0.py compiler/main.lang compiler/main.lang build/stage1.wasm` | lang0 がコンパイラに自分自身をコンパイルさせる |
| 2 | `node host/run.mjs build/stage1.wasm compiler/main.lang build/stage2.wasm` | WebAssembly になったコンパイラが自分をコンパイルする |
| 3 | `node host/run.mjs build/stage2.wasm compiler/main.lang build/stage3.wasm` | もう1回 |

`stage1.wasm`・`stage2.wasm`・`stage3.wasm` は1バイトも違いません。WebAssembly で動くコンパイラは、
Python が動かしたときとまったく同じことをします。Rust 版の Lang でコンパイラを動かしても同じバイト列に
なるので、3つの実装がコンパイラのどの部分の意味についても一致しています。CI が変更のたびにこれを
確かめます。

続けて、Lang の意味を決めているテスト（[`tests/`](../tests)）を、`stage3.wasm` でコンパイルした
プログラムで動かします。

| フォルダ | 中身 |
|---|---|
| `tests/core` | Lang core だけで書いた、ひとまとまりのプログラム。lang0 でも動かします |
| `tests/cases` | 話題ごとの小さなプログラム 230 個あまり（名前、関数、引数、ループ、モジュール、エラーの行など） |
| `tests/calls` | 式 360 個あまりと、それぞれの結果（または、止まるときのエラー） |

`tests/run.mjs` は、どの版の Lang でも動かせます。CI は同じテストを Rust 版でも動かすので、2つに
違いがあればすぐに分かります。

```sh
node tests/run.mjs build/stage3.wasm
node tests/run.mjs --with "target/release/lang --allow"
```

## プログラムをコンパイルする

```sh
node host/run.mjs build/stage3.wasm hello.lang hello.wasm
node host/run.mjs hello.wasm
```

使い方は `compiler/main.lang プログラム.lang [出力.wasm] [--runtime フォルダ]` です。ランタイムの
フォルダは、指定しなければ `runtime` です。モジュールが必要とするのは、いくつかの関数（画面への出力、
終了、引数、ファイルの読み書き）を渡してくれるホストだけです。`host/run.mjs` は Node.js 用のホストで、
ブラウザのページも別のホストになれます。

## 中身

| ファイル | すること |
|---|---|
| `compiler/lexer.lang` | 文字列を字句（トークン）に分ける |
| `compiler/parser.lang` | 字句を構文木（`{k: "if", cond: …}` のような辞書）にする |
| `compiler/names.lang` | それぞれの名前がどの変数を指すか、どの変数を関数どうしで共有するか |
| `compiler/tables.lang` | 組み込み関数、演算子、ホストがプログラムに渡すもの |
| `compiler/gen.lang` | 構文木を WebAssembly の命令にし、モジュールにまとめる |
| `compiler/wasm.lang` | WebAssembly ファイルでの数・名前・セクションの書き方 |
| `compiler/main.lang` | コマンドライン |
| `runtime/core.lang` | メモリ、文字列、リスト、辞書、値の表示、エラー、ファイル、組み込み関数 |
| `runtime/big.lang` | どれだけ大きくてもよい整数 |
| `runtime/prelude.lang` | 普通の Lang で書いた組み込み関数（`sort`、`map`、`num` など） |
| `host/lang.mjs` | モジュールが外から必要とするもの（Node.js とブラウザで共通） |
| `host/run.mjs` | Node.js でモジュールを動かす |

`core.lang` と `big.lang` は `# raw` で始まります。raw モードでは、どの値もただの 64 ビットの数で、
`+ - * / mod` と比較は機械の命令そのもの、`load` と `store` でメモリを読み書きします。こうして
ランタイムも Lang で書いてあり、下に C も Rust もアセンブリもありません。

コンパイルしたプログラムでは、どの値も1つの 64 ビットの数です。整数 `n` は `2n + 1` なので必ず奇数、
`nil`・`false`・`true` は 0・2・4、それ以外はメモリ上のオブジェクトの番地です。収まらない数は自動で
大きな整数になるので、Lang のほかの部分と同じく `2 ^ 100` も `fact(25)` も正確です。

## アセンブリではなく WebAssembly にした理由

アセンブリは1種類のプロセッサ向けに書くものです。アセンブリを出すコンパイラは、x86-64 と ARM で別々の
出力部を持ち、OS ごとにアセンブラとリンカが必要になります。それは使う人が入れなければならない道具で、
Lang がなくしたいものです。WebAssembly は1つの形式で、Windows・macOS・Linux・スマートフォン・
どのブラウザでも同じように動きます。動かす前に検査されるので、バグがあっても自分のメモリの外には
届きません。そして、ブラウザと Node.js には、それを機械の命令に変える速いコンパイラが最初から
入っています。

## コンパイラがまだできないこと

次のことには、まだ Rust 版の Lang が必要です。だいたいこの順で足していきます。

- 英語以外のキーワード（`lang translate file.lang --to en` で先に英語にできます）
- 分数・小数・単位（`7 / 2` は 3.5 にならず、エラーで止まります）
- クラス、`match`、`try … finally`
- 7 言語のメッセージと、その下に出るプログラムの行（いまは英語で、ファイル名と行番号つき）
- 組み込み関数の一部：`input`、日付、乱数、JSON、CSV、`sqrt` など分数が必要なもの
- `needs`：コンパイルしたプログラムは、許可されたことだけをしているかをまだ確かめません
- メモリを返すこと（ガーベジコレクタはまだありません。コンパイラが自分をコンパイルするときに
  使うのは約 60 MB です）

