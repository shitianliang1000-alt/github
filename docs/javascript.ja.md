# JavaScript から Lang を使う

[English](javascript.en.md)

ウェブページや Node.js のプログラムから Lang を動かす方法は 2 つあります。

| | プログラムの文字列を渡す | コンパイルしておいたものを動かす |
|---|---|---|
| 向いていること | 使う人が書いたプログラムを動かす | 自分で書いた計算を組み込む |
| 使えるもの | Lang のすべて（単位、7 つの言語、テスト、説明、翻訳） | [コンパイラができること](../bootstrap/README.ja.md#コンパイラがまだできないこと)まで |
| 速さ | 1 行ずつ読んで動かす | 機械の命令になって動くので、ずっと速い |
| 必要なファイル | `engine.js` と `lang_web.wasm`（約 940 KB） | `lang.mjs` と、自分のプログラムの `.wasm`（34 KB から） |

どちらも、Lang からネットワークやファイルには触れません。触れてよいものは、JavaScript の側から渡します。

## プログラムの文字列を渡す

[プレイグラウンド](../web/README.md)が使っているのと同じしくみです。まず、Rust（WebAssembly 用のターゲット付き）と
Node.js で `lang_web.wasm` を作ります。

```sh
rustup target add wasm32-unknown-unknown
node web/build.mjs
```

できあがった `web/target/wasm32-unknown-unknown/release/lang_web.wasm` と [web/engine.js](../web/engine.js) を、
自分のプロジェクトにコピーします。

ウェブページでは、こう書きます。

```js
import { langEngine } from "./engine.js";

const response = await fetch("lang_web.wasm");
const call = await langEngine(await response.arrayBuffer());

const result = await call("run", ["表示(0.1 + 0.2)", ""], 1);
console.log(result.text); // 0.3
```

Node.js では、`fetch` の代わりにファイルから読みます。

```js
import { readFile } from "node:fs/promises";

const call = await langEngine(await readFile("lang_web.wasm"));
```

`call` に渡せるものは 4 つです。

| 呼び方 | すること |
|---|---|
| `call("run", [プログラム, 入力], 言語)` | 動かす。`入力` は `入力()` が 1 行ずつ読む文字列で、なければ `""` |
| `call("test", [プログラム], 言語)` | `テスト` を動かす |
| `call("explain", [プログラム], 言語)` | 何をするプログラムかを説明する |
| `call("translate", [プログラム, "en"], 言語)` | ほかの言語に訳す（`en` `ja` `zh` `ko` `es` `fr` `pt`） |

最後の数は、メッセージの言語です。0 から順に、英語、日本語、中国語、韓国語、スペイン語、フランス語、ポルトガル語です。

返ってくるのは `{ ok, text, notes }` です。`ok` は、最後まで動いたか（テストなら全部通ったか）。`text` は、出力とエラーメッセージ。
`notes` は、プログラムについての注意で、なければ `""` です。

動かすプログラムには、次のきまりがあります。

- 権限はありません。ファイルや環境変数を使おうとすると、エラーになります。
- 500 万ステップを超えるか、関数の呼び出しが 300 段を超えると、メッセージを出して止まります。
- `待つ()` は待ちません。出力は、プログラムが終わったときにまとめて返るからです。

## コンパイルしておいたものを動かす

Lang で書いたプログラムを、Lang のコンパイラで WebAssembly のモジュールにします。必要なのは Python 3 だけです。

```sh
python3 bootstrap/lang0.py compiler/core.lang hello.lang hello.wasm
```

（`sh bootstrap/build.sh` で作ったコンパイラなら、もっと速く終わります。[Lang を Lang で作る](../bootstrap/README.ja.md)を見てください。）

たとえば、`hello.lang` がこうだとします。

```lang
needs files.read "."
needs files.write "."

for name in args() {
  print("Hello, {name}!")
}
write_text("out.txt", "written by Lang")
print(read_text("in.txt"))
```

ウェブページでは、できた `hello.wasm` と [host/lang.mjs](../host/lang.mjs) を使って、こう動かします。

```js
import { inMemory, run } from "./lang.mjs";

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
本物のファイルを使うなら、モジュールをそのまま動かす [host/run.mjs](../host/run.mjs) があります。プログラムが
どのフォルダを使うのかを見せて、`--allow` を付けたときだけ実行します
（`node host/run.mjs --allow hello.wasm Hanako`）。

`run` に渡すものは次のとおりです。返ってくるのは終了コードで、0 なら成功です。

| 名前 | 中身 |
|---|---|
| `args` | `args()` で受け取る文字列のリスト |
| `write(fd, bytes)` | 出力。`fd` は 1 が普通の出力、2 がエラーメッセージ。`bytes` は UTF-8 |
| `files` | `{ read, write, exists }`。それぞれファイルの名前を受け取ります。`inMemory({名前: 中身})` は、メモリの中だけのファイルです。何も渡さなければ、ファイルは 1 つもありません。`exists` が数を返すと（ないときは 0、変わるたびに別の数）、画面はファイルが変わったときだけ画像を出しなおします |
| `byLine` | `true` にすると、1 行ごとにすぐ `write` を呼びます。実行を見ている人がいるとき用です。ふつうは速くするために、たくさんの行をまとめて渡します |

### できることを限る

モジュールが使えるのは、`run` に渡したものだけです。信用できないプログラムには、見せてよいファイルだけを
`inMemory` で渡してください。渡したファイルのうち使えるのは、プログラムが `needs` で宣言したフォルダの中のものだけです。
それ以外は、`lang` コマンドで動かしたときと同じエラーになります。

- `notes(module).needs`（`notes` も `lang.mjs` にあります）は、プログラムが宣言した権限です。
  `[["files.read", "."]]` のような形なので、実行する前に人に見せられます。ただし、これはモジュールを作った人が
  書いたものです。大事なファイルを渡す前に、中身を見てください。
- `run` は、フォルダと名前を文字として比べます。リンクなどで名前が別の場所を指すことがあるファイルを自分で渡すときは、
  `within(folders, name)` も渡してください。使ってよい名前か、どのフォルダの中でもなければ `null` を返す関数です。
  ディスクのファイルについては、[host/node.mjs](../host/node.mjs) がそうしています。

長く動き続けるプログラムは、Worker の中で動かして、外から止めます。

```js
// worker.js
import { inMemory, run } from "./lang.mjs";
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

メモリは必要なだけ増えて、WebAssembly の上限の 4 GB で止まります。

### モジュールが必要とする関数

`lang.mjs` を使わずに、ほかの環境で動かすこともできます。モジュールは `lang` という名前で次の関数を受け取り、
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
なければ -2、システムが許さなければ -13）か、プログラムがそのフォルダを宣言していなければ -10000 です。
宣言していないものを渡さないのは、この関数たちの役目です。プログラムが宣言した権限は、モジュールのカスタムセクション
`lang` に、`{"deep": false, "needs": [["files.read", "."], ["env"]]}` のような JSON で入っています
（`deep` は、関数を何段も深く呼ぶかもしれないので、大きなスタックが要るという印です）。
