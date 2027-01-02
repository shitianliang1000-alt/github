# Osumium を作る

[English](README.md)

Osumium は Osumium 自身で書いてあります。[`compiler/`](../compiler) のコンパイラは
Osumium のプログラムで、Osumium のプログラムを WebAssembly のモジュールか、Linux がそのまま動かせる
実行ファイルに変えます。モジュールは [`host/run.mjs`](../host/run.mjs) が Node.js で動かします。
コンパイラは自分自身をコンパイルします。

残る問題は1つです。まだ WebAssembly のコンパイラがないうちに、最初の1回をどう動かすか。その答えが
[`osumium0.py`](osumium0.py) です。Osumium core（コンパイラを書くのに使っている Osumium の部分）を Python に
翻訳する小さなプログラムで、Python の標準ライブラリしか使いません。Python がコンパイラを1回だけ
動かし、あとはコンパイラが自分を作ります。

```sh
sh bootstrap/build.sh          # できたものは build/ に入ります
```

| 段 | コマンド | できるもの |
|---|---|---|
| 1 | `python3 bootstrap/osumium0.py compiler/core.os compiler/core.os build/stage1.wasm` | osumium0 がコンパイラに自分自身をコンパイルさせる |
| 2 | `node host/run.mjs --allow build/stage1.wasm compiler/core.os build/stage2.wasm` | WebAssembly になったコンパイラが自分をコンパイルする |
| 3 | `node host/run.mjs --allow build/stage2.wasm compiler/core.os build/stage3.wasm` | もう1回 |
| 4 | `node host/run.mjs --allow build/stage3.wasm compiler/main.os build/osumium.wasm` | `osumium` コマンド。[Python と C](../docs/scripts.ja.md) で書いたプログラムも動かします |

`stage1.wasm`・`stage2.wasm`・`stage3.wasm` は1バイトも違いません。WebAssembly で動くコンパイラは、
Python が動かしたときとまったく同じことをします。コンパイラのどの部分の意味についても、2つが一致している
ということです。CI が変更のたびにこれを確かめます。

x86-64 プロセッサの Linux では、このあとコンパイラを実行ファイルにして、自分自身と `stage3.wasm` を
1バイトも違わずに作り直せることを確かめます。さらに `osumium` コマンドの実行ファイル `build/osumium` を作り、
これが作る実行ファイルでもテストをもう1回動かします。

続けて、Osumium の意味を決めているテスト（[`tests/`](../tests)）を、`osumium.wasm` でコンパイルした
プログラムで動かします。

| フォルダ | 中身 |
|---|---|
| `tests/core` | Osumium core だけで書いた、ひとまとまりのプログラム。osumium0 でも動かします |
| `tests/cases` | 話題ごとの小さなプログラム 450 個あまり（名前、関数、引数、ループ、モジュール、エラーの行、CSV、行列など） |
| `tests/calls` | 式 1600 個あまりと、それぞれの結果（または、止まるときのエラー）。どれも、そのままと関数の中の2通りで動かします |
| `tests/scripts` | Python と C で書いたプログラムと、python3 と gcc での結果（`tests/scripts.mjs` が動かします） |

`tests/run.mjs` は、モジュールでも実行ファイルでもテストを動かせます。`--with` を付けると、Osumium の
プログラムを動かすほかのコマンドも試せます。

```sh
node tests/run.mjs build/osumium.wasm
node tests/run.mjs --native build/osumium
node tests/run.mjs --with "python3 bootstrap/osumium0.py" core
node tests/page.mjs build/osumium.wasm build/osumium   # 画面のあるプログラム。ChromeかChromiumで試します
node web/build.mjs && node tests/playground.mjs   # ブラウザで試すページ。これもブラウザで試します
```

## プログラムをコンパイルする

```sh
node host/run.mjs --allow build/osumium.wasm build hello.os hello.wasm
node host/run.mjs hello.wasm
```

モジュールが必要とするのは、いくつかの関数（画面への出力、終了、引数、ファイルの読み書き）を
渡してくれるホストだけです。`host/run.mjs` は Node.js 用のホストで、ブラウザのページも別のホストに
なれます。

x86-64 の Linux では、`build/osumium` でそのまま動かすことも、実行ファイルを作ることもできます。

```sh
build/osumium hello.os
build/osumium build hello.os hello
./hello
```

できたファイルには、ほかに何もいりません。Node.js も C のライブラリもリンカも使いません。
`print("Hello")` の実行ファイルは 43 KB で、約 0.25 ミリ秒で動き始めます。出力の名前が `.wasm` で
終わるときは、モジュールになります。

ほかの OS では、同じコマンドを Node.js で動かします。

```sh
node host/run.mjs --allow build/osumium.wasm hello.os
```

このコマンドは `runtime` フォルダを、自分の隣と1つ外のフォルダで探します。別の場所にあるときは
`--runtime フォルダ` で指定します。

`node bootstrap/pack.mjs dist` で、配るものができます。コンピューターの種類ごとのまとまりで、
[install.sh](../install.sh) と [install.ps1](../install.ps1) が、合うものをダウンロードします。x86-64 の
Linux 用には `build/osumium` とそれに必要なものが、ほかの種類には `build/osumium.wasm` とそれを動かす Node.js が
入っています。開いて入れるファイルもできます。Windows の `.exe`（NSIS が要ります。`apt install nsis`）、
Debian と Ubuntu の `.deb`、プレイグラウンドです。プレイグラウンドは、先に `node web/build.mjs` で作っておきます。
`node bootstrap/pack.mjs dist deb` のように書くと、名前を書いたものだけを作ります。macOS の `.dmg` は、
`dist` の中のものを使って Mac で作ります。

```sh
sh bootstrap/packages/macos/pack.sh dist
```

Windows と macOS のファイルには、鍵があれば署名します。鍵の用意のしかたは [SIGNING.ja.md](SIGNING.ja.md) にあります。

## 中身

| ファイル | すること |
|---|---|
| `compiler/lexer.os` | 文字列を字句（トークン）に分ける |
| `compiler/parser.os` | 字句を構文木（`{k: "if", cond: …}` のような辞書）にする |
| `compiler/names.os` | それぞれの名前がどの変数を指すか、どの変数を関数どうしで共有するか |
| `compiler/classes.os` | それぞれのクラスの中身：項目、メソッド、親から受け継ぐもの |
| `compiler/tables.os` | 組み込み関数、演算子、ホストがプログラムに渡すもの |
| `compiler/gen.os` | 構文木を WebAssembly の命令にし、モジュールにまとめる |
| `compiler/frames.os` | モジュールで、不要なメモリを取り戻す前に、待っている関数が何をメモリに書いておくか |
| `compiler/wasm.os` | WebAssembly ファイルでの数・名前・セクションの書き方 |
| `compiler/floats.os` | 0.1 のような数にいちばん近い 64 ビット |
| `compiler/native.os` | 同じ命令をプロセッサ自身の命令にし、実行ファイルにまとめる |
| `compiler/trace.os` | 関数と呼び出しの表。エラーのときに読む（`= 関数の中: …`） |
| `compiler/x64.os` | x86-64 プロセッサの命令の書き方 |
| `compiler/core.os` | コンパイラだけを取り出したもの。読めるのは、コンパイラ自身を書くのに使っている、やさしい英語のプログラムです。1〜3段目で作ります |
| `compiler/main.os` | `osumium` コマンド |
| `compiler/common.os` | コマンドどうしで共有するもの：対象のファイルと、メッセージの言葉 |
| `compiler/checking.os` | `osumium check` と `osumium fix`（`language/` を使う） |
| `compiler/diff.os` | ファイルの新旧で違うところ |
| `compiler/testing.os` | `osumium test`。テストのあるファイルごとに、コマンドをもう一度始める |
| `compiler/asking.os` | `osumium fix --ai` と `osumium write`。どの AI に何を聞き、答えをどう扱うか |
| `compiler/engine.os` | このコンピューターの中で動く AI。はじめて使うときにダウンロードして、確かめる |
| `compiler/session.os` | 対話モード。入力ごとにコマンドをもう一度始めて、それまでの入力を知っている（でも、もう一度は動かさない）プログラムにする |
| `compiler/usage.os` | `osumium --help` と、使い方が間違っているときの言葉 |
| `compiler/scripts.os` | `osumium` コマンドで動かす Python と C のプログラム |
| `compiler/reader.os` | `osumium` コマンドのために、7つの言葉で書かれたプログラムを `language/` で読む |
| `compiler/problems.os` | 間違いを、その行といっしょに見せる |
| `compiler/python/`、`compiler/c/` | Python と C で書いたプログラムを読んで、同じ形のコードにする |
| `runtime/core.os` | メモリ、文字列、リスト、辞書、値の表示、エラー、ファイル、組み込み関数 |
| `runtime/big.os` | どれだけ大きくてもよい整数 |
| `runtime/numbers.os` | 分数と、およその数（近似値） |
| `runtime/math.os` | べき乗、対数、角度の計算 |
| `runtime/heap.os` | プログラムがもう使えない値のメモリを取り戻す |
| `runtime/linux.os` | 実行ファイルが Linux に頼むこと：メモリ、スタック、出力、ファイル、スレッド |
| `runtime/prelude.os` | 普通の Osumium で書いた組み込み関数（`sort`、`map`、`num` など） |
| `runtime/units.os`、`runtime/amounts.os` | どんな単位があるかと、お金・重さ・時間・パーセントの計算 |
| `runtime/grid.os`、`runtime/widths.os` | 列をそろえた表と、端末で 1 文字が取る幅 |
| `runtime/tidy.os`、`runtime/marks.os` | 同じ文字を同じ形にそろえる（全角と半角、2 つに分けて書かれた文字） |
| `runtime/encodings.os` | UTF-8・UTF-16・Shift_JIS のファイルを文字列にする |
| `runtime/csv.os`、`runtime/json.os` | 表と JSON の読み書き |
| `runtime/calendar.os`、`runtime/dates.os` | その土地の時刻と、日付の各部分の 7 つの言語での名前 |
| `runtime/world.os` | 動いている間に外から来るもの：打ち込まれた行、乱数、待つこと、フォルダの中の名前 |
| `runtime/keeping.os`、`runtime/slots.os` | 対話モードで、変数の値を次の入力に渡す |
| `runtime/tests.os` | プログラムのテストを順に動かして、間違いを見せる |
| `runtime/trace.os` | エラーが起きたとき、そこまでに呼ばれた関数をスタックから調べる |
| `runtime/matrix.os` | 行列とベクトル：作る、組み合わせる、表示する、スレッドで分担する |
| `runtime/vectors.os` | たくさんの数の計算を、2個・4個・8個ずつ行う部分 |
| `runtime/matrices.os` | 行列も使うプログラムのための `sum`、`max` など |
| `runtime/windows.os`、`runtime/fields.os` | 画面：何が並んでいるか、入力欄に打たれたもの、ボタンが押されたときにすること |
| `runtime/page.os`、`runtime/server.os` | 画面のページとのやりとりと、実行ファイルがページを出すための小さなサーバー |
| `runtime/page/` | ページそのもの：端末ごとの見た目（`devices.css`）、どの端末でも同じ見た目（`window.css`）と、部品を並べる JavaScript |
| `compiler/page.os`、`compiler/packing.os` | 画面のあるプログラムを 1 つの HTML ファイルにし、要るファイルも中に入れる |
| `runtime/python/`、`runtime/c/` | Python のオブジェクト・関数・モジュールと、C のライブラリ・ヘッダファイル |
| `runtime/command.os`、`runtime/host.os` | できたばかりのプログラムを動かす部分と、モジュールがホストに頼むこと |
| `host/osumium.mjs` | モジュールが外から必要とするもの（Node.js とブラウザで共通） |
| `host/run.mjs`、`host/node.mjs`、`host/system.mjs`、`host/serve.mjs` | Node.js でモジュールを動かし、画面をブラウザに出す |
| `bench/` | 速さを測るために、Osumium・Python・NumPy で書いたプログラム |
| [`language/`](../language) | 7つの言葉で書かれたプログラムを読んで、エディタに答える：色分け、間違い、候補、説明 |
| [`editors/vscode/`](../editors/vscode) | その答えを VS Code に渡す拡張機能 |

ランタイムのファイルは、`prelude.os`・`units.os`・`amounts.os`・`dates.os`・`matrices.os`・`fields.os`・
`windows.os` のほかは `# raw` で始まります。raw モードでは、どの値もただの 64 ビットの数で、`+ - * / mod` と比較は機械の命令そのもの、
`load` と `store` でメモリを読み書きします。こうしてランタイムも Osumium で書いてあり、下に C も Rust もアセンブリもありません。
`# raw vectors` のファイルでは、小数点のある数と、それを並べたベクトルも使えます。

コンパイルしたプログラムでは、どの値も1つの 64 ビットの数です。整数 `n` は `2n + 1` なので必ず奇数、
`nil`・`false`・`true` は 0・2・4、それ以外はメモリ上のオブジェクトの番地です。収まらない数は自動で
大きな整数になるので、Osumium のほかの部分と同じく `2 ^ 100` も `fact(25)` も正確です。分数も同じで、
`0.1 + 0.2` は `0.3`、`1 / 3 * 3` は `1` です。`sqrt(2)` のような近似値は、ほかの種類の値が使わない
ビットの並びを使って、値そのものの中に入れます。

## 速さ

`bench/` には、Osumium と Python で同じように書いた小さなプログラムが入っています。`bench/run.mjs` は
その時間を測り、同じものを表示するかも確かめます。4つのプロセッサがある仮想マシン（Intel Xeon
2.3 GHz）、Node.js 22、Python 3.13 で、動かし始めてから終わるまでの時間（ミリ秒）は次のとおりです。
最後の列は、実行ファイルと Python の比較です。

| プログラム | すること | 実行ファイル | WebAssembly | Python | |
|---|---|---:|---:|---:|---:|
| `calls` | 自分を約 1100 万回呼ぶ関数 | 15 | 81 | 307 | 21 倍 |
| `loops` | 整数のループを約 3600 万回 | 108 | 233 | 1916 | 18 倍 |
| `records` | 辞書どうしの 200 万回の支払い | 52 | 106 | 895 | 17 倍 |
| `matrix` | 2つの表の積を3重のループで。約 1600 万回 | 77 | 212 | 1301 | 17 倍 |
| `start` | 1語を表示するだけ | 1.2 | 24 | 12 | 9.9 倍 |
| `lists` | 500 万個のリストで素数を探し、表どうしを掛ける | 57 | 165 | 562 | 9.8 倍 |
| `digits` | 何千桁もある数 | 4.8 | 28 | 21 | 4.4 倍 |
| `functions` | 100 万個の数に `map`・`filter`・`sorted` | 132 | 283 | 399 | 3.0 倍 |
| `words` | 20 万語を数える | 44 | 94 | 110 | 2.5 倍 |

コンパイルはその前に済ませます。実行ファイルのコンパイラなら、どのプログラムも約 0.05 秒（Node.js では
0.12 秒）、コンパイラ自身で 0.28 秒です。WebAssembly のモジュールは、先に Node.js が立ち上がるぶん
Python より動き始めるのが遅く、`start` と `digits` で Python より速いのは実行ファイルだけです。
`start` の 1.2 ミリ秒のほとんどは、どんなプログラムでも起動にかかる時間です。

```sh
node bench/run.mjs build/stage3.wasm
```

同じフォルダには、ニューラルネットワークなど、行列をまるごと計算するプログラムもあります。
NumPy との比較は[行列とベクトル](../docs/matrices.ja.md#速さ)にあります。

速さの理由は次のとおりです。

- 小さな整数の計算は、その場で機械の命令で行います。先に1ビットとあふれを確かめ、収まらない数だけが
  ランタイムの遅い関数を通ります。
- 呼ぶ関数が決まっている呼び出しは、WebAssembly やプロセッサの呼び出しそのものです。ほかの関数が
  使わない変数は関数の中だけの変数になり、実行ファイルではたいていレジスタに入ります。
- リストの要素の読み書きと、リストや範囲の `for` ループは、ランタイムを呼ばずにその場に書き出します。
  ランタイムの短い関数も、呼ぶ場所にそのまま入れます。
- キーが8個までの辞書には索引を作らず、キーを順に見比べます。プログラムの中の同じ名前はどこに書いても
  同じ1つの文字列なので、たいていは番地を比べるだけで済みます。
- WebAssembly は、ブラウザや Node.js がプロセッサの命令に変えます。実行ファイルでは、それを
  コンパイラ自身がします。それぞれの値がいつまで必要かを調べ、よく使う値をレジスタに置き、めったに
  動かない部分（収まらない数の計算など）をほかの部分のじゃまにならない場所に移します。
- 行列の計算には、プロセッサの、いくつもの数を1度に計算する命令を使います。実行ファイルには2個・4個・
  8個用の3通りが入っていて、使えるものを動き始めるときに調べます。大きな積はプロセッサのキャッシュに
  入る大きさに分けて計算し、長い計算はいくつかのスレッドで分担します。

## 先に WebAssembly を選んだ理由と、アセンブリで書かない理由

アセンブリは1種類のプロセッサ向けに書くものです。Osumium をアセンブリで書くと、x86-64 と ARM で別々の
プログラムになり、OS ごとにアセンブラとリンカが必要になります。それは使う人が入れなければならない
道具で、Osumium がなくしたいものです。WebAssembly は1つの形式で、Windows・macOS・Linux・
スマートフォン・どのブラウザでも同じように動きます。動かす前に検査されるので、バグがあっても自分の
メモリの外には届きません。そして、ブラウザと Node.js には、それを機械の命令に変える速いコンパイラが
最初から入っています。

ただし、ブラウザか Node.js がないと動き始められません。そこで、同じ WebAssembly の命令を実行ファイルに
する部分も作りました。まずは x86-64 の Linux 用です。これも Osumium で書いてあり、プロセッサの命令と
ファイルのバイトを自分で書き出すので、アセンブラもリンカも使いません。コンパイラとランタイムの残りは
すべて共通で、どのテストも両方の形で動かすため、2つの動きがずれることはありません。ほかのプロセッサや
OS も同じ方法で足していけます。それまでは、WebAssembly のモジュールが動きます。

## コンパイラがまだできないこと

- 実行ファイルを作れるのは、x86-64 の Linux だけです。ほかでは WebAssembly のモジュールとして、
  Node.js かブラウザで動きます。
- Python で書いたプログラムは、Osumium で書いたものと違って、動いている間にメモリを取り戻しません。


