# Lang に参加する / Contributing to Lang

[日本語](#日本語) · [English](#english)

## 日本語

Lang をよくしようと思ってくださって、ありがとうございます。プログラムを書かない人にもできることがあります。

### まちがいを知らせる、提案する

[Issues](https://github.com/shitianliang1000-alt/github/issues) に書いてください。日本語・English・中文・한국어・Español・Français・Português のどれでもかまいません。同じ内容がもう出ていないかを、先に検索してもらえると助かります。

- **まちがい** — 動かしたプログラム、出たもの、出てほしかったものがあれば、すぐ調べられます。
- **安全にかかわるまちがい**（宣言していないファイルに触れるなど）— Issues には書かず、[SECURITY.md](SECURITY.md) の方法で知らせてください。
- **提案** — 困っていることから書いてください。どう書けたらうれしいかの例があると、よく伝わります。

### 言葉を直す

キーワードやメッセージのおかしな言い方を直すのは、はじめての参加にちょうどよい仕事です。言葉がある場所は 1 か所ずつです。

| 直すもの | ファイル |
|---|---|
| キーワードと関数の名前 | [src/keywords.rs](../src/keywords.rs)、[src/builtins.rs](../src/builtins.rs) |
| 単位 | [runtime/units.lang](../runtime/units.lang) と [src/units.rs](../src/units.rs)（同じものを両方に） |
| メッセージ | [src/messages.txt](../src/messages.txt) |
| プレイグラウンドの文 | [web/text.json](../web/text.json) |
| VS Code 拡張機能の文 | [editors/vscode/text.json](../editors/vscode/text.json) |

キーワード・関数・単位・メッセージを直したら、ここから作られるファイルも作り直します。

```bash
UPDATE_DOCS=1 cargo test --test docs
cargo run --release -- --allow language/make_words.lang
cargo run --release -- --allow language/make_units.lang
cargo run --release -- --allow editors/vscode/grammar.lang
```

どの文も 7 つの言語でそろえます。分からない言語は、その文だけ英語のままにして、プルリクエストにそう書いてください。

### プログラムを直す

大きな変更は、先に Issue で相談してください。書いたものがむだになりません。

1. 変更したところのテストを足します。[tests/cases](../tests/cases) と [tests/calls](../tests/calls) が「Lang ではこう動く」を決めていて、Rust 版にも、Lang で書かれたコンパイラにも、同じテストを使います。`lang` コマンドが画面に出すもの（質問、エラーの場所やヒントまで）は [tests/command](../tests/command) が決めています。
2. 関係するものを確かめます。

   | 変えたところ | 確かめる方法 |
   |---|---|
   | `src/`（いまの `lang` コマンド） | `cargo test`、`cargo clippy --all-targets -- -D warnings`、`cargo fmt --all --check` |
   | `compiler/` `runtime/` `language/`（Lang で書かれた部分） | `sh bootstrap/build.sh`（Python 3 と Node.js 22 で約 1 分） |
   | `web/`（プレイグラウンド） | `sh bootstrap/build.sh` のあとで、`node web/build.mjs` と `node tests/playground.mjs`（Chrome か Chromium が要ります） |
   | `editors/vscode/` | `node editors/vscode/build.mjs`、`node editors/vscode/test.mjs` |

3. 使う人が気づく変更なら、[新しいこと](../docs/whatsnew.ja.md)（日本語と英語）に 1 行書きます。
4. プルリクエストを出します。同じことを GitHub Actions が Linux・macOS・Windows で確かめます。

少ない人数でしているので、見るまでに時間がかかることがあります。

### 考え方

- **新しい機能は Lang で書きます。** Lang は Lang 自身で書き直している途中です。`src/` の Rust 版は置き換えるまでの間のもので、直すのはまちがいだけです。しくみは [bootstrap/README.ja.md](../bootstrap/README.ja.md) にあります。
- **動いているプログラムを壊しません。** 意味を変えるときの決まりは [docs/compatibility.ja.md](../docs/compatibility.ja.md) にあります。
- **読む人のために書きます。** 名前は略さず、メッセージはふだんの言葉で、直し方まで書きます。
- **ほかのライブラリは使いません。** 入れるものが少ないほど、だれでも使えて、安心できます。

### ライセンス

送ってくださったものは、Lang と同じ [MIT](../LICENSE-MIT) と [Apache-2.0](../LICENSE-APACHE) の両方で公開されます。だれに対しても思いやりを持って接してください（[行動のきまり](CODE_OF_CONDUCT.md)）。

## English

Thank you for wanting to make Lang better. There is something to do for people who do not program, too.

### Report a mistake, or suggest something

Open an [issue](https://github.com/shitianliang1000-alt/github/issues), in English or any other of Lang's seven languages. Please search first whether it is already there.

- **A mistake**: the program you ran, what came out, and what you expected.
- **A mistake that touches safety**, such as a program reaching files it did not declare: do not open an issue; see [SECURITY.md](SECURITY.md).
- **A suggestion**: begin with what you are trying to do. An example of how you would like to write it helps most.

### Mend the words

Making a keyword or a message sound right in your language is a good first contribution. Each kind of word is kept in one place.

| what | file |
|---|---|
| keywords and the names of functions | [src/keywords.rs](../src/keywords.rs), [src/builtins.rs](../src/builtins.rs) |
| units | [runtime/units.lang](../runtime/units.lang) and [src/units.rs](../src/units.rs), the same in both |
| messages | [src/messages.txt](../src/messages.txt) |
| the playground's own text | [web/text.json](../web/text.json) |
| the VS Code extension's own text | [editors/vscode/text.json](../editors/vscode/text.json) |

After changing keywords, functions, units or messages, make the files that come from them again:

```bash
UPDATE_DOCS=1 cargo test --test docs
cargo run --release -- --allow language/make_words.lang
cargo run --release -- --allow language/make_units.lang
cargo run --release -- --allow editors/vscode/grammar.lang
```

Every text comes in all seven languages. If you do not know one of them, leave the English there and say so in the pull request.

### Change the code

For anything large, open an issue first, so that no work is lost.

1. Add tests for what you change. [tests/cases](../tests/cases) and [tests/calls](../tests/calls) say what Lang means; the Rust version and the compiler written in Lang run the same ones. What the `lang` command shows, down to its questions and the places and hints of errors, is in [tests/command](../tests/command).
2. Check the parts you touched.

   | what you changed | how to check it |
   |---|---|
   | `src/` (today's `lang` command) | `cargo test`, `cargo clippy --all-targets -- -D warnings`, `cargo fmt --all --check` |
   | `compiler/`, `runtime/`, `language/` (written in Lang) | `sh bootstrap/build.sh` (about a minute, with Python 3 and Node.js 22) |
   | `web/` (the playground) | after `sh bootstrap/build.sh`: `node web/build.mjs` and `node tests/playground.mjs` (they need Chrome or Chromium) |
   | `editors/vscode/` | `node editors/vscode/build.mjs`, `node editors/vscode/test.mjs` |

3. If people who use Lang will notice the change, add a line to [What's new](../docs/whatsnew.en.md), in English and Japanese.
4. Open a pull request. GitHub Actions checks the same on Linux, macOS and Windows.

Few people look after Lang, so an answer can take a while.

### How we decide

- **New features are written in Lang.** Lang is being rewritten in itself. The Rust version in `src/` is there until it can be replaced, and only its mistakes are mended. [bootstrap/README.md](../bootstrap/README.md) explains how this works.
- **Programs that work keep working.** [docs/compatibility.en.md](../docs/compatibility.en.md) says when a meaning may change.
- **We write for the reader.** Names are not shortened, and a message uses everyday words and says what to do.
- **No other libraries.** The less there is to install, the more people can use Lang and trust it.

### License

What you send is published under both [MIT](../LICENSE-MIT) and [Apache-2.0](../LICENSE-APACHE), like the rest of Lang. Please be kind to everyone here: see the [code of conduct](CODE_OF_CONDUCT.md).
