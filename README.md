# Lang

**誰でも読めて、安心して実行できるプログラミング言語**

[English](README.en.md) ・ [ガイド](docs/guide.ja.md) ・ [関数とキーワードの一覧](docs/reference.md) ・ [設計の考え方](docs/design.ja.md)

```lang file=電気代.lang
# 1か月の電気代
単価 = 31円/kWh
エアコン = 1200 W * 8 h
冷蔵庫 = 150 W * 24 h
毎日 = エアコン + 冷蔵庫

表示("1日に使う電気:", 毎日 -> kWh)
表示("1か月の電気代:", 毎日 * 30 * 単価)
```

```text
1日に使う電気: 13.2 kWh
1か月の電気代: 12276円
```

Lang は、プログラマーだけでなく **だれもが** 使えることを目指した、新しいプログラミング言語です。

- **自分の言葉で書ける** — 日本語・English・中文・한국어・Español・Français・Português で書けます。`lang translate` でほかの言葉に訳せて、エラーメッセージもこの 7 つの言葉で出ます。`表示(…)` だけでなく、`「こんにちは」を表示する` や `見せる(…)` のような、ふだんの言い方でも書けます。
- **計算が正確** — `0.1 + 0.2` はきちんと `0.3` になります。お金の計算が 1 円もずれません。
- **単位がわかる** — `W × h` は電力量に、`km ÷ h` は速さになります。`5 km + 3 kg` のような間違いはエラーになります。
- **安心して実行できる** — ファイルの読み書きなどの権限は、プログラムの先頭で宣言します。宣言していないことはできません。何をするプログラムなのかは、実行する前に `lang explain` で確かめられます。ネットワークには一切つながりません。

`lang` コマンドは、Lang 自身で書かれています。コンパイラは自分自身をコンパイルでき、プログラムを WebAssembly か Linux の実行ファイルにします（[くわしく](bootstrap/README.ja.md)）。はじめは Rust で書いていました。その版は、どちらでも同じ結果になることを確かめるために残してあります。

## 入門

1. [ブラウザで試す](#ブラウザで試す) — 例を選んで「実行」を押すだけ
2. [ガイド](docs/guide.ja.md) — 数・単位・リスト・関数・クラス・テスト・権限まで順に
3. [examples/](examples) — 電気代、割り勘、家計簿、レシピ、旅行の予算
4. [関数とキーワードの一覧](docs/reference.md) — 7 つの言葉での名前

## 速さ

新しいコンパイラで実行ファイルにした Lang のプログラムを、同じように書いた Python のプログラムと比べました（起動から終了まで。Linux、Intel Xeon 2.3 GHz のプロセッサ 4 つ、Python 3.13）。

| プログラム | 内容 | Lang | Python | |
|---|---|---:|---:|---:|
| `calls` | 関数を約 1,100 万回呼ぶ | 15 ms | 307 ms | 21 倍 |
| `loops` | 整数のループ約 3,600 万周 | 108 ms | 1,916 ms | 18 倍 |
| `records` | 200 万件の支払い | 52 ms | 895 ms | 17 倍 |
| `start` | 1 語を表示して終了 | 1.2 ms | 12 ms | 9.9 倍 |
| `lists` | 500 万の篩で素数 | 57 ms | 562 ms | 9.8 倍 |
| `digits` | 数千桁の整数 | 4.8 ms | 21 ms | 4.4 倍 |
| `functions` | map / filter / sorted 100 万件 | 132 ms | 399 ms | 3.0 倍 |
| `words` | 20 万語を数える | 44 ms | 110 ms | 2.5 倍 |

AI に使う行列の計算は、NumPy（2.5.3）とも比べました。

| プログラム | 内容 | Lang | NumPy | Python だけ |
|---|---|---:|---:|---:|
| `attention` | 言語モデルの中の計算（Transformer 6 層） | 309 ms | 648 ms | |
| `neural` | 小さなニューラルネットワークの学習 | 37 ms | 130 ms | 2,021 ms |
| `vectors` | 100 万個の数の関数計算、20 回 | 63 ms | 410 ms | 4,925 ms |
| `product` | 1000 × 1000 の行列の積、20 回 | 152 ms | 285 ms | |

1 つずつの計算では差が小さくなり、NumPy のほうが速いものもあります（[くわしい比較](docs/matrices.ja.md#速さ)）。コンパイルには、各プログラム 0.05〜0.1 秒が別にかかります。再現: `node bench/run.mjs build/stage3.wasm`（出力が Python 版と一致することも確認します）。

`lang` コマンドはプログラムを 1 行ずつ実行するので、これより遅く、ループの多いプログラムでは Python よりも遅くなります。新しいコンパイラが `lang` コマンドと同じことをすべてできるようになったら、置き換えます。

## なぜいま、新しい言語なのか

**1. プログラムを書くのが、人から AI に移りつつあります。**
GitHub の年次レポート Octoverse 2026 によると、AI エージェントが作ったプルリクエストは 1 億 1000 万件にのぼり、2026 年 9 月にはプルリクエスト全体の 40% を超えました。これから大切なのは、速く書けることより、**書かれたものを人が読んで確かめ、安心して実行できること** です。Lang は、読みやすい書き方と、実行する前に「このプログラムは何をするのか」が分かるしくみを、言語の中心に置いています。

**2. プログラムを書く人の多くは、英語が母語ではありません。**
GitHub の開発者は 2 億 2500 万人を超えました。それでも、ほとんどのプログラミング言語のキーワードとエラーメッセージは英語だけです。Lang では自分の言葉で書けて、ほかの国の人とは `lang translate` で同じプログラムを共有できます。

**3. 毎日の計算には、お金と単位がつきものです。**
電気代、割り勘、家計簿、レシピ、旅行の予算。それなのに表計算ソフトは単位を知りませんし、多くのプログラミング言語は `0.1 + 0.2` を `0.30000000000000004` と答えます。Lang は数を正確に扱い、単位を理解します。

出典: [GitHub Blog — Octoverse 2026](https://github.blog/news-insights/octoverse/octoverse-commits-pushes-reach-new-highs-in-2026-as-developers-build-with-agents/) ・ [@IT](https://atmarkit.itmedia.co.jp/ait/articles/2610/31/news006.html) ・ [Visual Studio Magazine](https://visualstudiomagazine.com/articles/2026/10/29/github-octoverse-agents-started-more-than-40-percent-of-september-pull-requests.aspx)

## 30 秒で分かる Lang

### 自分の言葉で書いて、ほかの言葉に訳せる

```lang file=合格者.lang
点数 = [72, 95, 58, 81]
合格 = 絞り込み(点数, 点 => 点 >= 60)
表示("合格したのは{長さ(合格)}人")
```

```text
$ lang 合格者.lang
合格したのは3人
$ lang translate 合格者.lang --to en
点数 = [72, 95, 58, 81]
合格 = filter(点数, 点 => 点 >= 60)
print("合格したのは{len(合格)}人")
```

キーワードと関数の名前が訳され、あなたが付けた名前（点数・合格）はそのまま残ります。訳したプログラムは元のプログラムとまったく同じように動きます（7 つの言葉すべてで、テストで確かめています）。

### 計算が正確

```lang
表示(0.1 + 0.2)
表示(0.1 + 0.2 == 0.3)
表示(1 / 3 * 3)
表示(2 ^ 100)
```

```text
0.3
true
1
1267650600228229401496703205376
```

### 単位がわかる

```lang
表示(42.195 km / (2 h + 30 min))
表示(25 °C -> °F)
表示(6 畳 -> m²)
表示(1980円 - 2割)
```

```text
16.878 km/h
77°F
9.72 m²
1584円
```

単位の合わない計算は、そこで止まります。

```lang
表示(5 km + 3 kg)
```

```text
エラー[単位]: 単位が合いません: 5 km（長さ）と 3 kg（重さ）は足せません
  --> example.lang:1:4
  |
1 | 表示(5 km + 3 kg)
  |      ^^^^^^^^^^^
```

### 画面も数行で

```lang compiled-only
画面 「割り勘」 {
  会計 = 入力(「会計」, 12800円)
  人数 = スライダー(「人数」, 1..20, 4)
  単位 = 選択(「切り上げる単位」, [1円, 10円, 100円, 500円], 100円)

  ひとり = 切り上げ(会計 / 人数 / 単位) * 単位
  大きく表示(「ひとり」, ひとり)
  大きく表示(「余り」, ひとり * 人数 - 会計)
}
```

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-share-dark.png">
  <img src="docs/images/window-share.png" width="400" align="top" alt="「割り勘」の画面。会計は 12,800円、人数は 4、切り上げる単位は 100円で、ひとり 3,200円、余り 0円と大きく出ている">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-pancakes-ja-dark.png">
  <img src="docs/images/window-pancakes-ja.png" width="400" align="top" alt="「ホットケーキ」の画面。バターとベリーをのせたホットケーキの絵の下に、人数のスライダー、材料の表、作り方が並んでいる">
</picture>

「割り勘」は、上のプログラムで全部です。打っているそばから答えが変わり、並べ方は Lang が整えます。ボタンやスライダーは、iPhone でも Windows でも Android でも、[画面を開いた端末の標準のデザイン](docs/windows.ja.md#端末の標準の見た目)になります（上の絵は iPhone です）。写真や図も 1 行で入ります。色を `「#24504b」` のような番号で決めたり、書体・大きさ・角の丸み・余白を変えたりと、[見た目は自由に作れます](docs/windows.ja.md#デザイン)（[電卓の例](examples/windows/calculator_ja.lang)）。もう 1 つの画面は[ホットケーキのレシピ](examples/windows/pancakes_ja.lang)で、人数を変えると材料の量が変わります。ブラウザで開くほか、1 つの HTML ファイルにして人に渡せます（[画面のあるプログラム](docs/windows.ja.md)）。いまは[新しいコンパイラ](bootstrap/README.ja.md)だけでできることで、`lang` コマンドが置き換わると、そのまま使えるようになります。

### 安心して実行できる

ファイルを読むプログラムは、どのフォルダを読むのかを先頭で宣言します。たとえば `data/家計簿.csv` が

```csv file=data/家計簿.csv
日付,品目,金額
2026-12-01,食費,3200円
2026-12-02,交通費,840円
2026-12-03,食費,1500円
```

のとき、次のプログラムは `./data` を読む権限だけを求めます。

```lang file=家計簿.lang
必要 ファイル.読む "./data"

記録 = CSV読込("./data/家計簿.csv")
表示("今月の支出:", 合計(記録, 行 => 行.金額))
```

```text
$ lang explain 家計簿.lang
家計簿.lang（4 行、書かれている言語: 日本語）

■ 権限（必要）
  • ファイルの読み取り: ./data  (/home/you/project/data)

■ 全体として
  • ファイルを読む
  • 画面に表示する
  ネットワーク: 使えません（Lang にはネットワーク機能がありません）

■ テスト
  0 件（lang test 家計簿.lang で実行）
$ lang --allow 家計簿.lang
今月の支出: 5540円
```

端末で `lang 家計簿.lang` と実行すると、求めている権限を表示して「許可しますか？」と聞きます（自動で実行するときは `--allow` を付けます）。`../` で外のフォルダに出ようとしたり、宣言していないファイルに書き込もうとしたりすると、そこで止まります。権限の宣言を忘れたプログラムは、実行する前に見つかります。

```lang file=日記.lang
表示(ファイル読込("./日記.txt"))
```

```text
$ lang 日記.lang
エラー[権限]: ファイル読込 を使うには権限の宣言が必要です（ファイルの読み取り）
  --> 日記.lang:1:4
  |
1 | 表示(ファイル読込("./日記.txt"))
  |      ^^^^^^^^^^^^
  = ヒント: ファイルの先頭に書きます: 必要 ファイル.読む "."
1 件の問題があるため実行しませんでした。
```

AI に書いてもらったプログラムでも、`lang explain` を読めば、どのファイルに触れるのかが実行前に分かります。

## はじめかた

ターミナルに 1 行貼り付けるだけで入ります。ほかに入れておくものはありません。

macOS・Linux:

```bash
curl -fsSL https://raw.githubusercontent.com/shitianliang1000-alt/github/main/install.sh | sh
```

Windows（PowerShell）:

```powershell
irm https://raw.githubusercontent.com/shitianliang1000-alt/github/main/install.ps1 | iex
```

このコンピューター用にできあがっている lang を GitHub のリリースからダウンロードし、SHA-256 のチェックサムで確かめてから `~/.lang`（Windows では `%LOCALAPPDATA%\lang`）に置いて、PATH に加えます。Linux と Windows は x64 と ARM64、macOS は Apple シリコンと Intel のどちらでも使えます。x64 の Linux では 2 MB ほどです。ほかでは、lang を動かす Node.js も一緒に入るので、50 MB ほどになります。メッセージはコンピューターの言語で出ます。[install.sh](install.sh) と [install.ps1](install.ps1) は短いので、実行する前に中身を読めます。消し方も先頭に書いてあります。

ソースから作ることもできます。Python 3 と Node.js があれば、クローンしたフォルダで `sh bootstrap/build.sh` とすると、`build/lang`（x64 の Linux 用）と `build/lang.wasm` ができます（[くわしく](bootstrap/README.ja.md)）。

```bash
lang
```

で対話モードが始まります。1 行ずつ試せて、`:help 表示` のように関数の説明も読めます。

| コマンド | すること |
|---|---|
| `lang ファイル.lang` | プログラムを実行する |
| `lang test` | `テスト` ブロックを実行する（フォルダの中のすべてのファイル） |
| `lang check ファイル.lang` | 実行せずに間違いを探す（定義されていない名前、権限の宣言漏れなど） |
| `lang explain ファイル.lang` | 何をするプログラムかを説明する（権限・作用・単位・テスト） |
| `lang fix ファイル.lang` | 間違いを直す（名前の書き間違い、権限の宣言漏れなど。`--ai` で AI にも頼める） |
| `lang translate ファイル.lang --to en` | ほかの言葉に訳す（ja, en, zh, ko, es, fr, pt） |
| `lang eval "1500 W * 3 h -> kWh"` | 式をすぐに計算する |
| `lang help 表示` | 関数やキーワードの説明を見る |

終了コード: 0 は成功、1 はエラーかテストの失敗、2 は使い方の間違い、3 は権限が許可されなかったとき。

### ブラウザで試す

[web/](web/README.md) のプレイグラウンドは、ブラウザの中だけで動くページです。左にプログラムを書くと、右の結果が書いているそばから変わります。画面のあるプログラムも同じです。何が書けるか分からないときは、「部品」から絵で選べば、カーソルの場所に入ります。言葉の候補やまちがいの直し方が出て、どの言葉で書いたプログラムかは自動で見分けます。プログラムはどこにも送られません。ページの文も 7 つの言語で表示でき、見る人のブラウザの言語で、その言語で書いた例とともに開きます。`sh bootstrap/build.sh` でコンパイラを作ったあと、`node web/build.mjs` で、そのまま配れる 1 つの HTML ファイルができます。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/playground-ja-dark.png">
  <img src="docs/images/playground-ja.png" alt="プレイグラウンド。左に貯金の計画のプログラムと、その下に部品の一覧。右には動いている画面があり、毎月 5,000円で 12か月と大きく出ている">
</picture>

### VS Code で書く

[VS Code の拡張機能](editors/vscode/README.md)を入れると、書ける言葉が候補に出て、まちがいにはその場で直し方が付き、▷ を押すだけで実行できます。部品と言葉の一覧は、右上の本のしるしから開きます。画面のあるプログラムは隣に開き、書き換えるとすぐ変わります。`lang` コマンドがなくても動きます。リリースにある `lang.vsix` をダウンロードして、拡張機能の画面の「…」から「VSIX からのインストール…」で選ぶか、次の 1 行で入れます。

```bash
code --install-extension lang.vsix
```

## もっと知る

- [ガイド](docs/guide.ja.md) — 数・単位・文字列・リスト・条件と場合分け・繰り返し・関数・クラス・エラー・テスト・ファイルと権限・翻訳・自然な書き方・`lang fix`
- [関数とキーワードの一覧](docs/reference.md) — 7 つの言葉での名前と、動作を確かめた例
- [単位の一覧](docs/units.md) — 記号と、7 つの言葉での名前
- [新しいこと](docs/whatsnew.ja.md) — バージョンごとに、できるようになったこと
- [仕様](docs/spec.ja.md) — プログラムの正確な意味
- [互換性の方針](docs/compatibility.ja.md) — これからも変えないものと、変えるときの決まり
- [設計の考え方](docs/design.ja.md) — なぜこのような言語にしたのか
- [画面のあるプログラム](docs/windows.ja.md) — 入力欄、ボタン、表、グラフ、写真や図、色とデザイン
- [行列とベクトル](docs/matrices.ja.md) — 統計や AI の計算
- [Python と C のプログラムを動かす](docs/scripts.ja.md) — `lang prices.py` のように。エラーもその言語のことばで出ます
- [JavaScript から使う](docs/javascript.ja.md) — ウェブページや Node.js のプログラムから Lang を動かす 2 つの方法
- [Lang を Lang で作る](bootstrap/README.ja.md) — Rust を使わず、Python から始めて Lang が自分自身をコンパイルするしくみ
- [examples/](examples) — 電気代、割り勘、運賃と定期券、家計簿、レシピ、旅行の予算、図書館の貸し出し（クラス）、自然な書き方、7 つの言語それぞれで書いた入門、[画面のある](examples/windows)割り勘・電気代・やることリスト・家計簿

このページのコード例はすべて、テスト（`node tests/docs.mjs build/lang`）で実際に動かして、書いてある結果になることを確かめています。

## 参加する

まちがいの報告、こうなったらいいという提案、おかしな言い回しの直し。どれも歓迎します。プログラムを書かない人にもできることがあります。[参加のしかた](.github/CONTRIBUTING.md)を見てください。安全にかかわるまちがいは、[この方法](.github/SECURITY.md)で知らせてください。

## ライセンス

[MIT](LICENSE-MIT) または [Apache-2.0](LICENSE-APACHE) のどちらか好きな方で使えます。
