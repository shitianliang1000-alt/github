# Osumium

自分の言葉で書けるプログラミング言語 [Osumium](https://github.com/shitianliang1000-alt/osumium) を、VS Code で書いて実行するための拡張機能です。これだけで動き、ほかに入れるものはありません。

[日本語](#日本語) · [English](#english)

## 日本語

![書き間違えた「表し」に下線が引かれ、「もしかして: 表示」と出ている。下の「出力」には実行した結果がある](https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/editors/vscode/assets/problem-ja.png)

名前の最後が `.os` のファイルを開くか、「ファイル」→「新しいファイル…」で「Osumium プログラム」を選ぶと始められます。

- **実行** — 右上の ▷ か F5 で動きます。結果は下の「出力」に出ます。`入力()` を使うプログラムでは、答えを書く欄が開きます。
- **画面をその場で作る** — [画面のあるプログラム](https://github.com/shitianliang1000-alt/osumium/blob/main/docs/windows.ja.md)は、プログラムの隣に画面が開きます。プログラムを書き換えると、画面もすぐ変わります。入れた値は残ったままです。
- **部品や言葉を選んで入れる** — 右上の本のしるしを押すと、画面の部品、変えられる見た目、関数、単位、色が、説明つきで並びます。選ぶと、カーソルの場所に正しい形で入ります。「押す」「まるめる」のようなふだんの言葉でも、ひらがなのままでも探せます。
- **間違いを直す** — 書いているそばから、間違いに下線が引かれ、直し方が出ます。Ctrl+.（Mac では ⌘.）で直せます。直し方の分かるものを、まとめて直すこともできます。
- **使える言葉が分かる** — 書き始めると、続きに書ける言葉が説明つきで並びます。日本語のプログラムで `print` や `if` と打っても、`表示` や `もし` が出ます。
- **使い方を見る** — 言葉にマウスを重ねると説明が出ます。かっこの中では、次に書くものが分かります。
- **実行する前に確かめる** — ▷ の横のメニューから、そのプログラムが何をするのかを文章で読めます。
- **AI に書いてもらう** — コマンドパレットの「Osumium: AI に Osumium を教える文章をコピー」で、Osumium をまだ知らない AI に[渡す文章](https://github.com/shitianliang1000-alt/osumium/blob/main/docs/ai.ja.md)をコピーできます。その下に、ほしいものをふつうの言葉で書きます。
- **翻訳・テスト** — 同じメニューから、プログラムを 7 つの言葉（日本語・英語・中国語・韓国語・スペイン語・フランス語・ポルトガル語）に訳したり、`テスト` ブロックを実行したりできます。
- **色を選ぶ** — 画面の `色(「` まで打つと、色の名前が見本つきで並びます。書いた名前の横にもその色が見え、押すと色を作れます。
- **見た目を決める** — `ボタン(「追加」, ` まで書いて Ctrl+Space を押すと、背景・大きさ・角の丸み・影など、変えられる項目が説明つきで並びます。項目の名前にマウスを置くと、使い方が出ます。読めない色の組み合わせには、注意が出ます。
- **色分け** — Markdown の中の ` ```osumium ` にも色が付きます。アウトラインと「定義へ移動」（F12）も使えます。

![「並」と打つと、「並べ替え」と「並べ替えた」が説明つきで出る](https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/editors/vscode/assets/suggest-ja.png)

![左に割り勘のプログラム、右にその画面。会計に 15,000 と入れると、ひとり 3,800 円と出ている](https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/editors/vscode/assets/window-ja.png)

![割り勘のプログラムの上に開いた一覧。画面・見出し・文章・写真などの部品が、説明つきで並ぶ](https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/editors/vscode/assets/library-ja.png)

書いたプログラムは、このコンピューターの中だけで動きます。どこにも送られません。

### ファイルを使うプログラム

ファイルを読み書きするプログラムも、そのまま動きます。どのファイルを使うのかは、▷ の横のメニューの説明で先に見られます。プログラムに `必要 ファイル.…` の行があれば、そこに書いたフォルダだけを使えます。環境変数を読むプログラムは、動かす前にたずねます。画面のあるプログラムのうち、ファイルに書くものは、▷ を押したときだけ始まり、書き換えただけでは始まりません。

`osumium` コマンドが入っていると、この拡張機能が見つけて、画面のないプログラムをターミナルで実行します。[入れかた](https://github.com/shitianliang1000-alt/osumium#はじめかた)は 1 行です。

### 設定

| 設定 | 内容 |
|---|---|
| `osumium.language` | メッセージ・説明・候補の言語。ふつうは VS Code と同じ言語です。どれかの言語で書かれているプログラムでは、その言語になります。 |
| `osumium.path` | `osumium` コマンドの場所。空のときは自動で探します。 |

## English

An extension for writing and running [Osumium](https://github.com/shitianliang1000-alt/osumium), the programming language you write in your own words. It works by itself; there is nothing else to install.

![The misspelled prnt is underlined, with the hint "did you mean 'print'?"; the output of the program is below](https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/editors/vscode/assets/problem-en.png)

To begin, open a file whose name ends in `.os`, or choose File → New File… → Osumium Program.

- **Run** — press ▷ at the top right, or F5. The result appears in the Output panel. A program that calls `input()` gets a box to type the answer in.
- **Build a window while you look at it** — a [program with windows](https://github.com/shitianliang1000-alt/osumium/blob/main/docs/windows.en.md) opens them beside the program. Change the program, and the window changes with it; what you typed into it stays.
- **Choose parts and words** — the book at the top right lists the parts of windows, what a design can change, the functions, units and colors, with what they are. What you choose goes in where the cursor is, in the right form. Everyday words find them, such as “press” or “round”.
- **Mend mistakes** — mistakes are underlined while you type, with a way to mend them. Ctrl+. (⌘. on a Mac) makes the change, and one command makes all of them.
- **See what you can write** — begin a word, and the words that fit are listed with what they do.
- **Look things up** — hold the mouse over a word to read what it is. Inside brackets you see what comes next.
- **Know before you run** — the menu beside ▷ has an explanation, in sentences, of what the program does.
- **Let an AI write it** — the command “Osumium: Copy the Text That Teaches an AI Osumium” copies a [text for the AI](https://github.com/shitianliang1000-alt/osumium/blob/main/docs/ai.en.md), which does not know Osumium yet. Below it, write what you want in plain words.
- **Translate and test** — the same menu translates a program into any of the seven languages (English, Japanese, Chinese, Korean, Spanish, French and Portuguese) and runs its `test` blocks.
- **Choose a color** — type `color("` for a window, and the colors are listed with their names. Each one shows beside its name in the program; click it to mix another.
- **Design a window** — press Ctrl+Space after `button("Add", `, and everything that you can change is listed with what it does: background, size, corners, shadow and more. Rest the mouse on one of these names to see how to use it. Colors that cannot be read on each other get a warning.
- **Coloring** — also for ` ```osumium ` in Markdown. The outline and Go to Definition (F12) work too.

![After "so", the functions sort, sorted, sum and softmax are listed with what they do](https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/editors/vscode/assets/suggest-en.png)

![On the left a program that splits a bill, on the right its window: with a bill of $96, each person pays $36.80](https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/editors/vscode/assets/window-en.png)

![The library over the program that splits a bill: window, heading, text, photo and other parts, each with what it is](https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/editors/vscode/assets/library-en.png)

Your programs run on this computer only. Nothing is sent anywhere.

### Programs that use files

Programs can read and write files as they are. The explanation in the menu beside ▷ says which files these are, before you run it. With `needs files.…` lines, a program can use only the folders in them. Before a program reads environment variables, the extension asks. A program with windows that writes files starts when you press ▷, never just because you changed it.

If the `osumium` command is installed, the extension finds it, and runs programs without windows in a terminal. It [takes one line to install](https://github.com/shitianliang1000-alt/osumium/blob/main/README.en.md#getting-started).

### Settings

| setting | what it is |
|---|---|
| `osumium.language` | The language of messages, help and suggestions: that of VS Code, unless you choose another. A program that is written in one of the seven languages gets that one. |
| `osumium.path` | Where the `osumium` command is. When this is empty, the extension looks for it. |

### Building it

With Python 3 and Node.js 22, from the top of the repository:

```bash
sh bootstrap/build.sh
node editors/vscode/build.mjs
node editors/vscode/test.mjs
cd editors/vscode/dist && npx @vscode/vsce@4.1.1 package --no-dependencies -o ../osumium.vsix
```

What the extension knows about Osumium is written in Osumium: [language/](https://github.com/shitianliang1000-alt/osumium/tree/main/language) answers the editor's questions, and [grammar.os](https://github.com/shitianliang1000-alt/osumium/blob/main/editors/vscode/grammar.os) writes the coloring. The JavaScript in `src` only hands the answers to VS Code.
