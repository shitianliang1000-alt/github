# Lang プレイグラウンド / playground

[日本語](#日本語) · [English](#english)

## 日本語

Lang をまるごと WebAssembly にして、ブラウザの中で動かすページです。例を選ぶか自分で書いて、「実行」「テスト」「説明」「翻訳」を押します。プログラムはどこにも送られません。

ページの文は 7 つの言語（日本語・英語・中国語・韓国語・スペイン語・フランス語・ポルトガル語）で表示できます。ブラウザの言語で開き、最初の例もその言語で書いたものです。ページの上の地球のマークの横で切り替えられ、選んだ言語は次に開いたときも使われます。例の一覧は、書かれている言語ごとに分かれています。

### 作りかた

Rust（WebAssembly 用のターゲット付き）と Node.js 18 以降を入れてから、リポジトリの一番上で:

```bash
rustup target add wasm32-unknown-unknown
node web/build.mjs
```

`web/dist/index.html` ができます。約 1 MB の 1 つのファイルで、ネットにつながっていなくても動きます。ブラウザで開くか、そのままウェブサーバーに置いてください。

`node web/build.mjs --check` は、ページと同じやり方でモジュールを読み込み、`examples/` のすべての例が `.out` ファイルとまったく同じ出力になること（7 つの言語に訳しても同じこと）、ページの制限が働くこと、ページの文（`text.json`）がすべての言語にそろっていることを確かめます（`web/test.mjs`）。

### ページの中でのきまり

- 権限はありません。ファイルや環境変数は使えません（`needs` の中身は「説明」で見られます）。
- `入力()` / `input()` は、「入力」欄を 1 行ずつ読みます。
- 500 万ステップを超えるか、関数の呼び出しが 300 段を超えると、メッセージを出して止まります（ブラウザのスタックは約 1 MB です）。途中で「止める」も押せます。
- `待つ()` / `sleep()` は待ちません。出力はプログラムが終わったときにまとめて出るからです。

## English

The whole Lang language compiled to WebAssembly, running in a web page. Pick an example or write a program, then press Run, Test, Explain or Translate. Nothing is sent anywhere.

The page's own text comes in all seven languages: English, Japanese, Chinese, Korean, Spanish, French and Portuguese. It opens in the browser's language, with a first example written in that language; the menu by the globe at the top switches it, and the page remembers the choice. Examples are listed by the language their code is written in.

### Build

With Rust (and its WebAssembly target) and Node.js 18 or later, from the top of the repository:

```bash
rustup target add wasm32-unknown-unknown
node web/build.mjs
```

This writes `web/dist/index.html`: one self-contained file of about 1 MB that works offline. Open it in a browser, or put it on any web server.

`node web/build.mjs --check` also runs `web/test.mjs`, which loads the module the way the page does and checks that every example in `examples/` prints exactly its `.out` file (also after translation into all seven languages), that the page's limits hold, and that `text.json` has every word of the page in all seven languages.

### Inside the page

- Programs get no permissions: no files, no environment variables (Explain still shows what a program asks for with `needs`).
- `input()` reads the Input box, one line at a time.
- A program stops with a message after 5 million steps, or when functions nest more than 300 deep (a browser gives a page about 1 MB of stack). Stop ends it sooner.
- `sleep()` does not wait, since the output shows when the program ends.

### Files

- `lib.rs` — the functions the page calls, over `src/playground.rs` in the lang library.
- `engine.js` — loads the module and passes text in and out.
- `page.html` — the page. The engine runs in a Web Worker, so a long program never freezes the page.
- `text.json` — the page's own words, each in all seven languages. To change a word, change it here.
- `build.mjs`, `module.mjs`, `test.mjs` — build the page; build the module, which the [VS Code extension](../editors/vscode) uses too; test it in Node.
