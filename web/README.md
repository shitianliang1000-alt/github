# Osumium プレイグラウンド / playground

[日本語](#日本語) · [English](#english)

## 日本語

ブラウザの中だけで Osumium を動かすページです。1 つの HTML ファイルに、Osumium で書いた `osumium` コマンドが丸ごと入っています。ネットにつながっていなくても動き、プログラムはどこにも送られません。

- 書いているそばから動きます。画面のあるプログラムは、入れた値を残したまま変わります。結果の右下の「見た目」で、iPhone や Windows など、ほかの端末で開いたところも見られます。
- 「部品」を開くと、入力欄・ボタン・グラフなどの部品と、変えられる見た目が、絵で並びます。選ぶとカーソルの場所に入り、はじめに書き換えるところが選ばれています。写真は、選んだファイルがそのまま入ります。
- 「言葉」には、関数・書き方・単位・色が、説明と例つきで並びます。「押す」「まるめる」のようなふだんの言葉でも、7 つのどの言葉でも探せます。
- 「例」の「AI に書いてもらう…」で、Osumium を教える文章をコピーして、いつもの AI に頼めます。答えを貼り付けると、プログラムだけが残ります。
- 使える言葉の候補、間違いとその直し方、関数の説明が出ます。ひらがなのまま「がめん」と打っても「画面」が出ます。
- どの言葉で書いたプログラムかを、自動で見分けます。その表示から別の言葉を選ぶと、翻訳できます。
- 「テスト」は、プログラムの中のテストを動かします。
- 写真や CSV などのファイルを足せます。プログラムが読むファイルが足りないときは、結果に出るボタンで選べます。プログラムが読み書きするのは、ページに足したファイルだけです。
- 「共有」はプログラムの入ったリンクを作ります。「保存」は `.os` のファイルか、どのブラウザでも開ける 1 つのページ（`.html`）を作ります。

ページの文は 7 つの言語（日本語・英語・中国語・韓国語・スペイン語・フランス語・ポルトガル語）で表示できます。ブラウザの言語で開き、最初の例もその言語で書いたものです。地球のマークのメニューで切り替えられます。選んだ言語と書きかけのプログラムは、次に開いたときも残っています。

### 作りかた

必要なのは Python 3 と Node.js 22 です。リポジトリの一番上で:

```bash
sh bootstrap/build.sh
node web/build.mjs
node tests/playground.mjs
```

1 行目がコンパイラを、2 行目がページを作ります。`web/dist/index.html`（約 2.8 MB）を、ブラウザで開くか、そのままウェブサーバーに置いてください。3 行目は、そのページを Chrome か Chromium で開いて確かめます。

### ページの中でのきまり

- プログラムが使えるファイルは、ページに足したものだけです。`必要 ファイル.…` の行があれば、そのうち、書いてあるフォルダのものだけになります。環境変数はありません。
- ファイルに書き込むプログラムは、「実行」を押すまで始まりません。
- 書いているそばから動かしたプログラムは、5 秒たっても終わらなければ止まります。「実行」を押したものは、「止める」を押すまで動き続けます。

## English

A page that runs Osumium inside the browser alone. One HTML file holds the whole `osumium` command, which is written in Osumium. It works offline, and programs are sent nowhere.

- A program runs while you write it. One with windows changes and keeps what you typed into them. “As on”, below the result, shows them as on another device, such as an iPhone or a computer with Windows.
- Parts opens a library with drawings of what a window can have, such as fields, buttons and charts, and of what a design can change. What you choose goes in where the cursor is, with what to write first selected. A photo comes with the file that you choose.
- Its Words are the functions, sentences, units and colors, with what they do and an example. Everyday words find them, such as “press” or “round”, in any of the seven languages.
- “Let an AI write it…” among the examples copies a text that teaches Osumium to the AI that you use. Paste its answer, and only the program stays.
- The page suggests words, shows mistakes and how to mend them, and says what a function does.
- It finds out by itself which language a program is in. Choose another one where it says so, and the program is translated.
- Test runs the tests in the program.
- You can add files, such as photos and CSV files. When a program misses a file that it reads, a button in the result lets you choose it. A program reads and writes only the files that you add to the page.
- Share makes a link that has the program inside. Save makes a `.os` file, or a page (`.html`) that any browser opens.

The page's own text comes in all seven languages: English, Japanese, Chinese, Korean, Spanish, French and Portuguese. It opens in the browser's language, with a first example written in it. The menu with the globe switches it. The page remembers that choice and the program you were writing.

### Build

With Python 3 and Node.js 22, from the top of the repository:

```bash
sh bootstrap/build.sh
node web/build.mjs
node tests/playground.mjs
```

The first line builds the compiler, the second the page: `web/dist/index.html`, about 2.8 MB. Open it in a browser, or put it on any web server. The third line tries the page out in Chrome or Chromium.

### Inside the page

- A program can use only files that were added to the page, and with `needs files.…` lines only those in the folders of these lines. There are no environment variables.
- One that writes files does not start until you press Run.
- One that runs while you write is stopped when it has not ended after 5 seconds. One that you started with Run goes on until you press Stop.

### Files

- `page.html` and `src/`: the page. Programs run in a Web Worker, so a long one never freezes the page. `src/engine.js` asks [language/](../language/README.md) what the editor shows, and `src/runner.js` runs programs with [host/worker.mjs](../host/worker.mjs).
- `text.json`: the page's own words, each in all seven languages. To change a word, change it here. The build stops when one is missing.
- `examples.mjs`: which of the [examples](../examples) the page has.
- `build.mjs`, `tools.mjs`: put everything into one file. The [VS Code extension](../editors/vscode) uses `tools.mjs` too.

To run Osumium in a page of your own, see [Using Osumium from JavaScript](../docs/javascript.en.md).
