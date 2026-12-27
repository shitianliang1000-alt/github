# プログラムを読む部分

[English](README.en.md)

7つの言葉で書かれたプログラムを読み、入力中にエディタが知りたいことに答えるフォルダです。すべて Lang で書かれていて、[`compiler/`](../compiler) のコンパイラで、エディタ用の WebAssembly にも実行ファイルにもなります。[VS Code 拡張機能](../editors/vscode)がこれを使っています。

```sh
node host/run.mjs --allow build/stage3.wasm language/main.lang build/language.wasm
node host/run.mjs build/language.wasm problems ja 0 '表じ("こんにちは")'
```

（`build/stage3.wasm` は `sh bootstrap/build.sh` で作れます。Python と Node.js が必要です。）

## 質問と答え

引数は、質問、読む人の言語（`en` `ja` `zh` `ko` `es` `fr` `pt`）、カーソルの位置、プログラムの文字列です。答えは1行の JSON です。位置は JavaScript の文字列と同じ数え方です。

| 質問 | 答え |
|---|---|
| `colors` | プログラムの各部分が何か（色分け用） |
| `problems` | まちがいと、分かるときは直し方 |
| `mend` | それらをすべて直したプログラム |
| `complete` | カーソルの位置に書ける言葉（よく合う順） |
| `help` | カーソルの位置の言葉の説明 |
| `signature` | カーソルの位置の引数を受け取る関数の呼び出し方 |
| `definition` | カーソルの位置の言葉が定義されている場所 |
| `symbols` | プログラムが定義しているもの |
| `needs` | 実行に必要なもの（入力・権限・ほかのファイル・コンパイラ） |
| `explain` | プログラムが何をするかを言葉で |

答えの細かい形は [`editor.lang`](editor.lang) に書いてあります。どの質問も、書きかけのプログラムや、まちがいのあるプログラムで使えます。

## ファイル

| ファイル | 役割 |
|---|---|
| [`words.lang`](words.lang) | 7言語のキーワード・関数名・メッセージ（[`make_words.lang`](make_words.lang) が作ります） |
| [`matrices.lang`](matrices.lang) | 行列の関数。まだコンパイルしたプログラムだけで使えます |
| [`languages.lang`](languages.lang) [`detect.lang`](detect.lang) | どの言語で書かれたプログラムか |
| [`letters.lang`](letters.lang) [`lexer.lang`](lexer.lang) | 文字から単語と記号へ |
| [`natural.lang`](natural.lang) | 関数のほかの言い方、動詞の活用、助詞 |
| [`../runtime/units.lang`](../runtime/units.lang) | 単位と「万」「億」などの数の言葉（[`make_units.lang`](make_units.lang) が[一覧のページ](../docs/units.md)を作ります） |
| [`parser.lang`](parser.lang) [`tree.lang`](tree.lang) | 単語からプログラムの木へ |
| [`rewrite.lang`](rewrite.lang) | `lang translate`：プログラムをほかの言語に訳す |
| [`meaning.lang`](meaning.lang) | プログラムの意味（訳しても変わらないことを確かめるため） |
| [`check.lang`](check.lang) [`permissions.lang`](permissions.lang) [`spelling.lang`](spelling.lang) [`mend.lang`](mend.lang) | まちがい探しと、その直し方 |
| [`explain.lang`](explain.lang) [`effects.lang`](effects.lang) [`unseen.lang`](unseen.lang) | `lang explain`：プログラムと関数が何をするかを、動かす前に説明する |
| [`draft.lang`](draft.lang) [`colors.lang`](colors.lang) [`complete.lang`](complete.lang) [`outlines.lang`](outlines.lang) [`help.lang`](help.lang) [`signature.lang`](signature.lang) [`symbols.lang`](symbols.lang) [`running.lang`](running.lang) | 書きかけのプログラムのための部分 |
| [`editor.lang`](editor.lang) [`main.lang`](main.lang) | エディタからの質問 |

コンパイラには今のところ、英語のキーワードだけを読む別の部分があります。いずれこちらに置き換える予定です。

## テスト

[`tests/editor`](../tests/editor) に、質問と答えが人の読める形で入っています。`node tests/language.mjs build/stage3.wasm` で、答えと、表が最新かどうかを確かめられます。
