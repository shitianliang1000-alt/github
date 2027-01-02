# JavaScript から Osumium を使う

[English](javascript.en.md)

ウェブページや Node.js のプログラムから Osumium を動かす方法は 2 つあります。

| | プログラムの文字列を渡す | コンパイルしておいたものを動かす |
|---|---|---|
| 向いていること | 使う人が書いたプログラムを動かす | 自分で書いた計算を組み込む |
| できること | `osumium` コマンドのすべて（実行、テスト、説明、翻訳、間違いの直し） | プログラムの実行 |
| 速さ | 先にコンパイルするので、約 0.1 秒かかる | すぐに始まる |
| 必要なファイル | `command.mjs`、`osumium.mjs`、`osumium.wasm`（3.2 MB）、`runtime.json`（0.6 MB） | `osumium.mjs` と、自分のプログラムの `.wasm`（34 KB から） |

どちらも、Osumium からネットワークやファイルには触れません。触れてよいものは、JavaScript の側から渡します。

## プログラムの文字列を渡す

[プレイグラウンド](../web/README.md)が使っているのと同じしくみで、Osumium で書いた `osumium` コマンドを丸ごと動かします。
Python 3 と Node.js で作ります。

```sh
sh bootstrap/build.sh
node web/build.mjs
```

`web/dist` の `osumium.wasm` と `runtime.json`、`host` の [command.mjs](../host/command.mjs) と
[osumium.mjs](../host/osumium.mjs) を、自分のプロジェクトにコピーします。

ウェブページでは、こう書きます。

```js
import { osumiumCommand } from "./command.mjs";

const module = await WebAssembly.compileStreaming(fetch("osumium.wasm"));
const runtime = await (await fetch("runtime.json")).json();
const osumium = osumiumCommand(module, runtime);

const files = { "計算.os": "表示(0.1 + 0.2)" };
const { code, output } = osumium(["計算.os"], { files });
console.log(output); // 0.3
```

Node.js では、`fetch` の代わりにファイルから読みます。

```js
import { readFile } from "node:fs/promises";

const module = await WebAssembly.compile(await readFile("osumium.wasm"));
const runtime = JSON.parse(await readFile("runtime.json", "utf8"));
```

リストには、コマンドラインで `osumium` のあとに書くものを並べます。

| 呼び方 | すること |
|---|---|
| `osumium(["計算.os"], { files })` | 動かす |
| `osumium(["test", "計算.os"], { files })` | `テスト` を動かす |
| `osumium(["check", "計算.os"], { files })` | 動かさずに、間違いを探す |
| `osumium(["explain", "計算.os"], { files })` | 何をするプログラムかを説明する |
| `osumium(["translate", "計算.os", "--to", "en"], { files })` | ほかの言語に訳す（`en` `ja` `zh` `ko` `es` `fr` `pt`） |

リストのあとには、次のものを渡せます。どれも省けます。

| 名前 | 中身 |
|---|---|
| `files` | あるファイルを、名前をキーにして。中身は文字列かバイト列 |
| `input` | `入力()` が受け取る行を順に: `["花子", "36"]` |
| `language` | プログラムからわからないときの、メッセージの言語。`"ja"` など。省くと英語です |
| `colors` | `true` なら、ターミナルのようにエラーに色が付きます |
| `write(fd, bytes)` | 1 行ごとにすぐ受け取ります。`fd` は、ふつうの出力なら 1、エラーメッセージなら 2 |

返ってくるのは `{ code, output, files }` です。`code` は、うまくいけば 0、エラーや通らなかったテストがあれば 1、環境変数を使ってよいという答えが必要なら 3。
`output` は表示したものすべて、`files` はプログラムが書いたファイルです（名前をキーにしたバイト列）。

動かすプログラムには、次のきまりがあります。

- 使えるのは、渡したファイルだけです。プログラムに `必要 ファイル.…` の行があれば、そのうち、書いてあるフォルダのものだけです。
  `必要 環境変数` のあるプログラムは、`osumium(["--allow", "計算.os"], { files })` のように `--allow` を付けるまで動きません。
- `待つ()` は待ちません。出力は、プログラムが終わったときにまとめて返るからです。
- プログラムは、終わるまで動き続けます。終わらないかもしれないものは、[下のように](#できることを限る)
  Worker で動かして、外から止めてください。

## コンパイルしておいたものを動かす

Osumium で書いたプログラムを、Osumium のコンパイラで WebAssembly のモジュールにします。必要なのは Python 3 だけです。

```sh
python3 bootstrap/osumium0.py compiler/core.os hello.os hello.wasm
```

（`sh bootstrap/build.sh` で作ったコンパイラなら、もっと速く終わります。[Osumium を Osumium で作る](../bootstrap/README.ja.md)を見てください。）

たとえば、`hello.os` がこうだとします。

```osumium
for name in args() {
  print("Hello, {name}!")
}
write_text("out.txt", "written by Osumium")
print(read_text("in.txt"))
```

ウェブページでは、できた `hello.wasm` と [host/osumium.mjs](../host/osumium.mjs) を使って、こう動かします。

```js
import { inMemory, run } from "./osumium.mjs";

const module = await WebAssembly.compileStreaming(fetch("hello.wasm"));
const decoder = new TextDecoder();
let output = "";
const files = inMemory({ "in.txt": "from JavaScript" });

const code = run(module, {
  args: ["Hanako"],
  write: (fd, bytes) => { output += decoder.decode(bytes, { stream: true }); },
  files,
});
// output は "Hello, Hanako!\nfrom JavaScript\n"、code は 0
// files.contents["out.txt"] は、プログラムが書いた内容（バイト列）
```

Node.js でも同じです。モジュールだけ、`WebAssembly.compile(await readFile("hello.wasm"))` で読みます。
本物のファイルを使うなら、モジュールをそのまま動かす [host/run.mjs](../host/run.mjs) があります
（`node host/run.mjs hello.wasm Hanako`）。

`run` に渡すものは次のとおりです。返ってくるのは終了コードで、0 なら成功です。

| 名前 | 中身 |
|---|---|
| `args` | `args()` で受け取る文字列のリスト |
| `write(fd, bytes)` | 出力。`fd` は 1 が普通の出力、2 がエラーメッセージ。`bytes` は UTF-8 |
| `files` | `{ read, write, exists }`。それぞれファイルの名前を受け取ります。`inMemory({名前: 中身})` は、メモリの中だけのファイルです。何も渡さなければ、ファイルは 1 つもありません。`exists` が数を返すと（ないときは 0、変わるたびに別の数）、画面はファイルが変わったときだけ画像を出しなおします |
| `byLine` | `true` にすると、1 行ごとにすぐ `write` を呼びます。実行を見ている人がいるとき用です。ふつうは速くするために、たくさんの行をまとめて渡します |

### できることを限る

モジュールが使えるのは、`run` に渡したものだけです。信用できないプログラムには、見せてよいファイルだけを
`inMemory` で渡してください。プログラムに `needs files.…` の行があれば、渡したファイルのうち使えるのは、書いてあるフォルダの中のものだけです。
それ以外は、`osumium` コマンドで動かしたときと同じエラーになります。

- `notes(module).needs`（`notes` も `osumium.mjs` にあります）は、プログラムが使うものです。
  `[["files.read", "data"]]` のような形で、どのファイルでも使えるなら `[["files.read", "/"]]` です。実行する前に人に見せられます。ただし、これはモジュールを作った人が
  書いたものです。大事なファイルを渡す前に、中身を見てください。
- `run` は、フォルダと名前を文字として比べます。リンクなどで名前が別の場所を指すことがあるファイルを自分で渡すときは、
  `within(folders, name)` も渡してください。使ってよい名前か、どのフォルダの中でもなければ `null` を返す関数です。
  ディスクのファイルについては、[host/node.mjs](../host/node.mjs) がそうしています。

長く動き続けるプログラムは、Worker の中で動かして、外から止めます。

```js
// worker.js
import { inMemory, run } from "./osumium.mjs";
self.onmessage = async ({ data }) => {
  const module = await WebAssembly.compileStreaming(fetch(data.url));
  const decoder = new TextDecoder();
  let output = "";
  const write = (fd, bytes) => { output += decoder.decode(bytes, { stream: true }); };
  const code = run(module, { args: data.args, write, files: inMemory(data.files) });
  self.postMessage({ code, output });
};
```

```js
// ページの側。ms ミリ秒たっても終わらなければ止めます。
function runForAtMost(ms, job) {
  const worker = new Worker("worker.js", { type: "module" });
  return new Promise((done) => {
    const timer = setTimeout(() => { worker.terminate(); done(null); }, ms);
    worker.onmessage = ({ data }) => { clearTimeout(timer); worker.terminate(); done(data); };
    worker.postMessage(job);
  });
}
const result = await runForAtMost(1000, { url: "hello.wasm", args: [], files: { "in.txt": "" } });
```

メモリは必要なだけ増えて、WebAssembly の上限の 4 GB で止まります。いらなくなった分は
[使い回します](spec.ja.md#メモリ)。モジュールのメモリを小さくする方法は WebAssembly にはないので、
JavaScript に返るのは、モジュールをだれも持っていなくなったとき、ここではワーカーが終わったときです。

### モジュールが必要とする関数

`osumium.mjs` を使わずに、ほかの環境で動かすこともできます。モジュールは `osumium` という名前で次の関数を受け取り、
`memory`、始めるための `_start`、スタックがあふれたときに呼ぶ `too_deep` を渡します。`_start` の前に `by_line`
を呼ぶと、1 行ごとにすぐ出力します。数はどれも 32 ビット、名前や出力は、モジュールのメモリの中の
UTF-8（場所と長さ）です。

| 関数 | すること |
|---|---|
| `write(fd, 場所, 長さ)` | 出力する。0 を返す |
| `exit(コード)` | プログラムを止める。戻ってはいけません |
| `arg_count()`、`arg_size(i)`、`arg_copy(i, 場所)` | 引数がいくつあるか、i 番目（0 から）の長さ、それをメモリに写す |
| `file_size(名前, 長さ)` | ファイルの大きさ |
| `file_read(名前, 長さ, 場所, 大きさ)` | 読んだバイト数。`大きさ` は、直前の `file_size` が返した数です |
| `file_write(名前, 長さ, 場所, 大きさ)` | 書けたら 0 |
| `file_exists(名前, 長さ)` | あれば 1、なければ 0 |

最後の 4 つは、できなかったときに 0 より小さい数を返します。Linux のエラー番号にマイナスを付けたもの（ファイルが
なければ -2、システムが許さなければ -13）か、そのフォルダを使えないプログラムなら -10000 です。
使えないものを渡さないのは、この関数たちの役目です。プログラムが使えるものは、モジュールのカスタムセクション
`osumium` に、`{"deep": false, "needs": [["files.read", "."], ["env"]]}` のような JSON で入っています。
フォルダが `"/"` なら、どのファイルでも使えます（`deep` は、関数を何段も深く呼ぶかもしれないので、大きなスタックが要るという印です）。
