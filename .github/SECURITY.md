# 安全にかかわるまちがいを知らせる / Security policy

[日本語](#日本語) · [English](#english)

## 日本語

### 知らせかた

Issues には書かないでください。直す前にみんなに知られてしまいます。

このリポジトリの [Security → Report a vulnerability](https://github.com/shitianliang1000-alt/github/security/advisories/new) から知らせてください。書いたことは、開発している人だけが読めます。このボタンが出ないときは、「安全にかかわるまちがいを見つけた」とだけ書いた Issue を立ててください（くわしいことは書かないでください）。ほかの人に見えないやり取りの場所を用意します。

動かしたプログラムと、`lang --version` が出すもの、使ったコンピューターの種類があると、早く調べられます。

### どういうものが、安全にかかわるまちがいか

Lang は「プログラムは、先頭で宣言して許可されたことしかできない」と約束しています。これが破れるものは、すべてここに入ります。

- `needs` / `必要` で宣言していない、または許可していないファイルや環境変数に、`lang` コマンドで動かしたプログラムが触れる。
- `lang explain` が、プログラムにできることを隠したり、少なく書いたりする。
- `lang check`、`lang explain`、`lang translate`、VS Code の拡張機能が、プログラムを実行してしまう、またはファイルを書きかえてしまう。
- プレイグラウンドが、書いたプログラムを外に送る。
- インストーラーが、チェックサムの合わないものを入れる。

次のものは、いまは約束に入っていません。

- **Lang で書かれた新しいコンパイラが作ったもの。** 作った WebAssembly や実行ファイルは、まだ `needs` を確かめません（[くわしく](../docs/javascript.ja.md)）。信用できないプログラムは、`lang` コマンドかプレイグラウンドで動かしてください。
- 終わらない、またはメモリをたくさん使うだけのプログラム。

### 直すバージョン

いちばん新しいリリースと `main` ブランチを直します。

## English

### How to report

Please do not open an issue: everyone would know about it before it is mended.

Use [Security → Report a vulnerability](https://github.com/shitianliang1000-alt/github/security/advisories/new) in this repository. Only the people who develop Lang can read what you write there. If the button is not there, open an issue that says only that you have found a security problem, without any details, and we will make a private place to talk.

The program you ran, what `lang --version` says and the kind of computer help us find it soon.

### What counts

Lang promises that a program can do only what it declares at the top and what you then allow. Whatever breaks that belongs here:

- A program run with the `lang` command reaches files or environment variables that it did not declare with `needs`, or that were not allowed.
- `lang explain` hides or understates what a program can do.
- `lang check`, `lang explain`, `lang translate` or the VS Code extension runs a program, or changes a file, when it was only asked to read it.
- The playground sends a program anywhere.
- An installer installs a download that does not match its checksum.

These are not part of the promise so far:

- **What the new compiler, written in Lang, makes.** Its WebAssembly modules and executables do not check `needs` yet ([more](../docs/javascript.en.md)). Run a program that you do not trust with the `lang` command or in the playground.
- A program that only never ends, or uses a lot of memory.

### Versions that are mended

The latest release and the `main` branch.
