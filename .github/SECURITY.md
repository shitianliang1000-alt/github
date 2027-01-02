# 安全にかかわる間違いを知らせる / Security policy

[日本語](#日本語) · [English](#english)

## 日本語

### 知らせかた

Issues には書かないでください。直す前にみんなに知られてしまいます。

このリポジトリの [Security → Report a vulnerability](https://github.com/shitianliang1000-alt/osumium/security/advisories/new) から知らせてください。書いたことは、開発している人だけが読めます。このボタンが出ないときは、「安全にかかわる間違いを見つけた」とだけ書いた Issue を立ててください（くわしいことは書かないでください）。ほかの人に見えないやり取りの場所を用意します。

動かしたプログラムと、`osumium --version` が出すもの、使ったコンピューターの種類があると、早く調べられます。

### どういうものが、安全にかかわる間違いか

Osumium のプログラムは、ファイルをそのまま読み書きできます。そのうえで、次のことを約束しています。これが破れるものは、すべてここに入ります。

- `needs files.…` / `必要 ファイル.…` の行があるプログラムが、書いてあるフォルダの外のファイルに触れる。`needs env` / `必要 環境変数` の行がないか、よいと答えていないのに、プログラムが環境変数を読む。Osumium で書かれたコンパイラが作った実行ファイルや、`host/run.mjs` で動かした WebAssembly のモジュールも、同じです。
- プログラムが、ネットワークを使うか、ほかのプログラムを動かす。
- `osumium explain` が、プログラムのすること（使うファイルなど）を隠したり、少なく書いたりする。
- `osumium write` が、AI の書いたプログラムを、見せてたずねる前に動かす。
- `osumium check`、`osumium explain`、`osumium translate`、VS Code の拡張機能が、プログラムを実行してしまう、またはファイルを書き換えてしまう。
- プレイグラウンドが、書いたプログラムを外に送る。
- インストーラーが、チェックサムの合わないものを入れる。

次のものは、約束に入っていません（[だれが決まりを守らせるか](../docs/spec.ja.md#決まりを守らせるのはだれか)）。

- **`必要 ファイル.…` の行がないプログラムが、あなたのファイルを読み書きすること。** 人からもらったプログラムは、`.os` のファイルを `osumium explain` で確かめてから動かしてください。プレイグラウンドで動かせば、あなたのファイルには触れられません。
- **人からもらった実行ファイルやモジュール。** 中に書いてある行は、作った人が書いたものです。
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

An Osumium program can read and write files as it is. Beyond that, Osumium makes the promises below, and whatever breaks one belongs here:

- A program with `needs files.…` lines reaches files outside of the folders in them. A program reads environment variables without the line `needs env`, or when nobody has said yes. So does an executable made by the compiler that is written in Osumium, or a WebAssembly module run with `host/run.mjs`.
- A program uses the network, or starts another program.
- `osumium explain` hides or understates what a program does, such as which files it uses.
- `osumium write` runs what the AI wrote before it has shown it and asked.
- `osumium check`, `osumium explain`, `osumium translate` or the VS Code extension runs a program, or changes a file, when it was only asked to read it.
- The playground sends a program anywhere.
- An installer installs a download that does not match its checksum.

These are not part of the promise ([who sees to it](../docs/spec.en.md#who-sees-to-it)):

- **A program without `needs files.…` lines that reads or writes your files.** Look at a program from somebody else with `osumium explain` before you run its `.os` file. In the playground it cannot reach your files.
- **An executable or a module that somebody gives you.** The lines in it were written by whoever made it.
- **Programs written in Python and C.** As with python3 and gcc, they can do all that you can.
- A program that only never ends, or uses a lot of memory.

### Versions that are mended

The latest release and the `main` branch.
