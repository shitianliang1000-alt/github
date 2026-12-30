# 安全にかかわるまちがいを知らせる / Security policy

[日本語](#日本語) · [English](#english)

## 日本語

### 知らせかた

Issues には書かないでください。直す前にみんなに知られてしまいます。

このリポジトリの [Security → Report a vulnerability](https://github.com/shitianliang1000-alt/osumium/security/advisories/new) から知らせてください。書いたことは、開発している人だけが読めます。このボタンが出ないときは、「安全にかかわるまちがいを見つけた」とだけ書いた Issue を立ててください（くわしいことは書かないでください）。ほかの人に見えないやり取りの場所を用意します。

動かしたプログラムと、`osumium --version` が出すもの、使ったコンピューターの種類があると、早く調べられます。

### どういうものが、安全にかかわるまちがいか

Osumium は「プログラムは、先頭で宣言して許可されたことしかできない」と約束しています。これが破れるものは、すべてここに入ります。

- `needs` / `必要` で宣言していない、または許可していないファイルや環境変数に、`osumium` コマンドで動かしたプログラムが触れる。Osumium で書かれたコンパイラが作った実行ファイルや、`host/run.mjs` で動かした WebAssembly のモジュールも、同じです。
- `osumium explain` が、プログラムにできることを隠したり、少なく書いたりする。
- `osumium check`、`osumium explain`、`osumium translate`、VS Code の拡張機能が、プログラムを実行してしまう、またはファイルを書きかえてしまう。
- プレイグラウンドが、書いたプログラムを外に送る。
- インストーラーが、チェックサムの合わないものを入れる。

次のものは、約束に入っていません（[だれが権限を守らせるか](../docs/spec.ja.md#権限を守らせるのはだれか)）。

- **人からもらった実行ファイルやモジュール。** 中に書いてある宣言は、作った人が書いたものです。信用できないプログラムは、`.os` のファイルを `osumium` コマンドかプレイグラウンドで動かしてください。
- **Python と C で書いたプログラム。** python3 や gcc で動かすときと同じで、あなたにできることは何でもできます。
- 終わらない、またはメモリをたくさん使うだけのプログラム。

### 直すバージョン

いちばん新しいリリースと `main` ブランチを直します。

## English

### How to report

Please do not open an issue: everyone would know about it before it is mended.

Use [Security → Report a vulnerability](https://github.com/shitianliang1000-alt/osumium/security/advisories/new) in this repository. Only the people who develop Osumium can read what you write there. If the button is not there, open an issue that says only that you have found a security problem, without any details, and we will make a private place to talk.

The program you ran, what `osumium --version` says and the kind of computer help us find it soon.

### What counts

Osumium promises that a program can do only what it declares at the top and what you then allow. Whatever breaks that belongs here:

- A program run with the `osumium` command reaches files or environment variables that it did not declare with `needs`, or that were not allowed. So does an executable made by the compiler that is written in Osumium, or a WebAssembly module run with `host/run.mjs`.
- `osumium explain` hides or understates what a program can do.
- `osumium check`, `osumium explain`, `osumium translate` or the VS Code extension runs a program, or changes a file, when it was only asked to read it.
- The playground sends a program anywhere.
- An installer installs a download that does not match its checksum.

These are not part of the promise ([who keeps a program to its permissions](../docs/spec.en.md#who-keeps-a-program-to-its-permissions)):

- **An executable or a module that somebody gives you.** What it says it declares was written by whoever made it. If you do not trust a program, run its `.os` file with the `osumium` command or in the playground.
- **Programs written in Python and C.** As with python3 and gcc, they can do all that you can.
- A program that only never ends, or uses a lot of memory.

### Versions that are mended

The latest release and the `main` branch.
