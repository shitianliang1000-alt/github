# Osumium

**誰でも読めて、中身を確かめてから動かせるプログラミング言語**

[English](README.en.md) ・ [ガイド](docs/guide.ja.md) ・ [AI に書いてもらう](docs/ai.ja.md) ・ [関数とキーワードの一覧](docs/reference.md) ・ [設計の考え方](docs/design.ja.md)

Osumium（オスミウム）は、お金・単位・日付の計算や CSV の集計のような、毎日の小さなプログラムのための言語です。自分で書いたプログラムも、AI に書いてもらったプログラムも、**読んで、確かめて、自分のコンピューターで動かせます**。

- **自分の言葉で書ける** — 日本語・English・中文・한국어・Español・Français・Português で書けます。`osumium translate` でほかの言葉に訳せて、エラーメッセージもこの 7 つの言葉で出ます。
- **計算が正確** — `0.1 + 0.2` はきちんと `0.3` になります。お金の計算が 1 円もずれません。
- **単位と日付がわかる** — `W × h` は電力量に、`km ÷ h` は速さになります。`5 km + 3 kg` のような間違いはエラーになります。
- **動かす前に確かめられる** — どのファイルを読み書きするプログラムなのかを、動かす前に `osumium explain` で見られます。使えるフォルダを決めておくこともできます。ネットワークには一切つながりません。

## はじめに⚠️

本プログラムの多くがAIによって作られているため、脆弱性があったり、不具合が多く発生したり、本来期待するような動作をしない場合があることを十分ご留意ください。また、不自然な日本語、英語が含まれていると思われます。最後に拡張機能や新しい機能など作っていただき、Pull requestしてくださると嬉しいです。

## なぜいま、新しい言語なのか

**1. プログラムを書くのが、人から AI に移りつつあります。**
GitHub の年次レポート Octoverse 2026 によると、AI エージェントが作ったプルリクエストは 1 億 1000 万件にのぼり、2026 年 9 月にはプルリクエスト全体の 40% を超えました。これから大切なのは、速く書けることより、**書かれたものを人が読んで確かめ、安心して実行できること** です。Osumium は、読みやすい書き方と、実行する前に「このプログラムは何をするのか」が分かるしくみを、言語の中心に置いています。

**2. プログラムを書く人の多くは、英語が母語ではありません。**
GitHub の開発者は 2 億 2500 万人を超えました。それでも、ほとんどのプログラミング言語のキーワードとエラーメッセージは英語だけです。Osumium では自分の言葉で書けて、ほかの国の人とは `osumium translate` で同じプログラムを共有できます。

**3. 毎日の計算には、お金と単位がつきものです。**
電気代、割り勘、家計簿、レシピ、旅行の予算。それなのに表計算ソフトは単位を知りませんし、多くのプログラミング言語は `0.1 + 0.2` を `0.30000000000000004` と答えます。Osumium は数を正確に扱い、単位を理解します。

出典: [GitHub Blog — Octoverse 2026](https://github.blog/news-insights/octoverse/octoverse-commits-pushes-reach-new-highs-in-2026-as-developers-build-with-agents/) ・ [@IT](https://atmarkit.itmedia.co.jp/ait/articles/2610/31/news006.html) ・ [Visual Studio Magazine](https://visualstudiomagazine.com/articles/2026/10/29/github-octoverse-agents-started-more-than-40-percent-of-september-pull-requests.aspx)


## はじめから終わりまで: 家計簿

例として`examples/data/家計簿.csv` に、料金の明細があります。これを使用します

```csv file=data/家計簿.csv
日付,店,費目,金額
2026-12-01,スーパー,食費,"3,280円"
2026-12-02,バス,交通費,840円
2026-12-05,スーパー,食費,"4,115円"
2026-12-08,映画館,娯楽,"1,900円"
2026-12-12,パン屋,食費,640円
```

**1. プログラムを書くor作ってもらう** 
[これ](docs/ai.ja.md)を参考にAIなどに頼みます。もちろん、自分で書いても構いません。自分で書く場合は[これ](docs/guide.ja.md)を参考にしてください

**2. 読む。** 
AIで作られたコードでもある程度母国語で理解できるのがこの言語の特徴です。もしAIによってバックドアなどが仕込まれていた場合でも自分で確認することができます。例えば先ほどの料金明細の例でのプログラムです。

```osumium file=家計簿.os
# 今月の支出を費目ごとに合計して、多い順に並べる
今月の明細 = 「data/家計簿.csv」から読み込む

費目ごとの支出 = 今月の明細を費目ごとに分け、金額を合計する
今月の支出合計 = 今月の明細すべての金額を合計する

費目ごとの支出を、金額が大きい順に表で表示する
「今月の支出は合計で{今月の支出合計}です」と表示する

食費の明細 = 今月の明細から、費目が「食費」の行だけを取り出す
食費の明細を「out/食費.csv」に保存する
「食費の明細は{食費の明細の件数}件です」と表示する
```

**3. 確かめる。** どのファイルを読み書きするのかなど、プログラムがすることを、動かす前に見られます。

```text
$ osumium explain 家計簿.os
家計簿.os（12 行、書かれている言語: 日本語）

■ 使うファイルなど
  • ファイルの読み取り: data/家計簿.csv
  • ファイルの書き込み: out/食費.csv

■ 全体として
  • ファイルを読む
  • ファイルに書き込む
  • 画面に表示する
  ネットワーク: 使えません（Osumium にはネットワーク機能がありません）

■ テスト
  0 件（osumium test 家計簿.os で実行）
```

**4. 動かす。**

```text
$ osumium 家計簿.os
食費    8,035円
娯楽    1,900円
交通費    840円
今月の支出は合計で10775円です
食費の明細は3件です
```

ファイルを読み書きするときも、許可を書く行や、動かす前の確認はありません。人からもらったプログラムは、先に `osumium explain` で確かめてください。使えるフォルダを決めておく書き方もあります（[ガイド](docs/guide.ja.md#使えるフォルダを決める)）。

## はじめかた

入れかたは 2 つあります。どちらも、ほかに入れておくものはありません。

### ファイルを開いて入れる

| コンピューター | ダウンロード | 入れかた |
|---|---|---|
| Windows 10・11（x64） | [osumium-windows-x64.exe](https://github.com/shitianliang1000-alt/osumium/releases/latest/download/osumium-windows-x64.exe) | 開いて、画面のとおりに進みます |
| macOS 13.5 以降（Apple Mシリーズ・Intel） | [osumium-macos.dmg](https://github.com/shitianliang1000-alt/osumium/releases/latest/download/osumium-macos.dmg) | 開いて、Osumium を Applications に入れ、入れた Osumium を開きます |
| Linux(Debian系)（x64） | [osumium-linux-x64.deb](https://github.com/shitianliang1000-alt/osumium/releases/latest/download/osumium-linux-x64.deb) | `sudo apt install ./osumium-linux-x64.deb` |

「Osumium」を開くと、書くそばから動くページ「[プレイグラウンド](#ブラウザで試す)」がブラウザに出ます。ターミナルでは `osumium` コマンドが使えます。macOS では、はじめて開いたときに、コマンドも入れるかどうかを聞きます。

ファイルには、まだ開発元の署名がありません。そのため Windows と macOS は、はじめて開くときに止めて確かめます。

- **Windows:** 「Windows によって PC が保護されました」と出たら、「詳細情報」を押し、「実行」を押します。
- **macOS:** 「完了」を押してから、「システム設定」の「プライバシーとセキュリティ」を開き、下の方の「このまま開く」を押します（[Apple の説明](https://support.apple.com/ja-jp/guide/mac-help/mh40616/mac)）。

### ターミナルに 1 行貼り付けて入れる

macOS・Linux:

```bash
curl -fsSL https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/install.sh | sh
```

Windows（PowerShell）:

```powershell
irm https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/install.ps1 | iex
```

このコンピューター用にできあがっている osumium を GitHub のリリースからダウンロードし、SHA-256 のチェックサムで確かめてから `~/.osumium`（Windows では `%LOCALAPPDATA%\osumium`）に置いて、PATH に加えます。Linux と Windows は x64 と ARM64、macOS は Apple シリコンと Intel のどちらでも使えます。x64 の Linux では 2 MB ほどです。ほかでは、osumium を動かす Node.js も一緒に入るので、50 MB ほどになります。メッセージはコンピューターの言語で出ます。[install.sh](install.sh) と [install.ps1](install.ps1) は短いので、実行する前に中身を読めます。消し方も先頭に書いてあります。

### 使ってみる

```bash
osumium
```

で対話モードが始まります。1 行ずつ試せて、`:help 表示` のように関数の説明も読めます。ソースから作ることもできます。Python 3 と Node.js があれば、クローンしたフォルダで `sh bootstrap/build.sh` とすると、`build/osumium`（x64 の Linux 用）と `build/osumium.wasm` ができます（[くわしく](bootstrap/README.ja.md)）。

| コマンド | すること |
|---|---|
| `osumium ファイル.os` | プログラムを実行する |
| `osumium test` | `「…」のテスト` を動かす（フォルダの中のすべてのファイル） |
| `osumium check ファイル.os` | 動かさずに間違いを探す（名前の書き間違い、単位の間違いなど） |
| `osumium explain ファイル.os` | 何をするプログラムかを説明する（使うファイル・画面・単位・テスト） |
| `osumium fix ファイル.os` | 間違いを直す（名前の書き間違い、かっこの書き忘れなど。`--ai` で AI にも頼める） |
| `osumium write "してほしいこと"` | ふつうの言葉を、手元の AI でプログラムにする（試験的。はじめの 1 回だけ、AI を約 3 GB ダウンロードする。[くわしく](docs/ai.ja.md#自分のコンピューターの-ai)） |
| `osumium translate ファイル.os --to en` | ほかの言葉に訳す（ja, en, zh, ko, es, fr, pt） |
| `osumium eval "1500 W * 3 h -> kWh"` | 式をすぐに計算する |
| `osumium help 表示` | 関数や言葉の説明を見る |
| `osumium help ai` | AI に Osumium を教える文章を出す（[使い方](docs/ai.ja.md)） |

終了コード: 0 は成功、1 はエラーかテストの失敗、2 は使い方の間違い、3 は環境変数を使ってよいと答えなかったとき。

### ブラウザで試す

[web/](web/README.md) のプレイグラウンドは、ブラウザの中だけで動くページです。左にプログラムを書くと、右の結果が書いているそばから変わります。画面のあるプログラムも同じです。何が書けるか分からないときは、「部品」から絵で選べば、カーソルの場所に入ります。「例」の「AI に書いてもらう…」では、AI に渡す文章をコピーして、答えを貼り付けられます。言葉の候補や間違いの直し方が出て、どの言葉で書いたプログラムかは自動で見分けます。プログラムはどこにも送られません。ページの文も 7 つの言語で表示でき、見る人のブラウザの言語で、その言語で書いた例とともに開きます。全体が 1 つの HTML ファイルなので、[osumium-playground.html](https://github.com/shitianliang1000-alt/osumium/releases/latest/download/osumium-playground.html) をダウンロードして開くだけで、何も入れずに使えます。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/playground-ja-dark.png">
  <img src="docs/images/playground-ja.png" alt="プレイグラウンド。左に貯金の計画のプログラムと、その下に部品の一覧。右には動いている画面があり、毎月 5,000円で 12か月と大きく出ている">
</picture>

### VS Code で書く

[VS Code の拡張機能](editors/vscode/README.md)を入れると、書ける言葉が候補に出て、間違いにはその場で直し方が付き、▷ を押すだけで実行できます。部品と言葉の一覧は、右上の本のしるしから開きます。画面のあるプログラムは隣に開き、書き換えるとすぐ変わります。`osumium` コマンドがなくても動きます。リリースにある `osumium.vsix` をダウンロードして、拡張機能の画面の「…」から「VSIX からのインストール…」で選ぶか、次の 1 行で入れます。

```bash
code --install-extension osumium.vsix
```

## 30 秒で分かる Osumium

### 自分の言葉で書いて、ほかの言葉に訳せる

```osumium file=合格者.os
クラスの点数 = [72, 95, 58, 81]
合格した点数 = クラスの点数から、60以上のものだけを取り出す
合格した点数を大きい順に並べて表示する
```

```text
$ osumium 合格者.os
[95, 81, 72]
$ osumium translate 合格者.os --to en
クラスの点数 = [72, 95, 58, 81]
合格した点数 = filter(クラスの点数, その値 => その値 >= 60)
print(sorted(合格した点数, その値 => その値, "降順"))
```

文と関数の名前が訳され、あなたが付けた名前（クラスの点数・合格した点数）はそのまま残ります。訳したプログラムは元のプログラムとまったく同じように動きます（7 つの言葉すべてで、テストで確かめています）。

同じことを、いくつもの言い方で書けます。`絞り込み(クラスの点数, 点 => 点 >= 60)` のような、記号と関数の形でも書けます（[文の書き方](docs/guide.ja.md#文の書き方)）。

### 計算が正確

```osumium
0.1 + 0.2 を表示する
1 / 3 * 3 を表示する
2 ^ 100 を表示する
```

```text
0.3
1
1267650600228229401496703205376
```

### 単位がわかる

```osumium file=電気代.os
# 1か月の電気代
電気の単価 = 31円/kWh
エアコンの電力量 = 1200 W * 8 h
冷蔵庫の電力量 = 150 W * 24 h
毎日の電力量 = エアコンの電力量 + 冷蔵庫の電力量

「1日に使う電気: {毎日の電力量をkWhに直す}」と表示する
「1か月の電気代: {毎日の電力量 * 30 * 電気の単価}」と表示する
表示(42.195 km / (2 h + 30 min), 25 °C -> °F, 6 畳 -> m², 1980円 - 2割)
```

```text
1日に使う電気: 13.2 kWh
1か月の電気代: 12276円
16.878 km/h 77°F 9.72 m² 1584円
```

単位の合わない計算は、そこで止まります。

```osumium
表示(5 km + 3 kg)
```

```text
エラー[単位]: 単位が合いません: 5 km（長さ）と 3 kg（重さ）は足せません
  --> example.os:1:4
  |
1 | 表示(5 km + 3 kg)
  |      ^^^^^^^^^^^
```

### 画面も数行で

```osumium windows
「割り勘」の画面を作る {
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

「割り勘」は、上のプログラムで全部です。打っているそばから答えが変わり、並べ方は Osumium が整えます。ボタンやスライダーは、iPhone でも Windows でも Android でも、[画面を開いた端末の標準のデザイン](docs/windows.ja.md#端末の標準の見た目)になります（上の絵は iPhone です）。写真や図も 1 行で入ります。色を `「#24504b」` のような番号で決めたり、書体・大きさ・角の丸み・余白を変えたりと、[見た目は自由に作れます](docs/windows.ja.md#デザイン)（[電卓の例](examples/windows/calculator_ja.os)）。もう 1 つの画面は[ホットケーキのレシピ](examples/windows/pancakes_ja.os)で、人数を変えると材料の量が変わります。ブラウザで開くほか、1 つの HTML ファイルにして人に渡せます（[画面のあるプログラム](docs/windows.ja.md)）。

### 動かす前に確かめられる

`osumium explain` は、プログラムがどのファイルを読み書きするのかを、動かす前に教えます。ネットワークにつながる機能はないので、プログラムが中身をどこかに送ることはありません。

使えるフォルダを決めておきたいときは、先頭に `必要` の行を書きます。書いたフォルダの外のファイルを使おうとすると、そこで止まります。

```osumium file=日記.os
必要 ファイル.読む 「./日記」
秘密の文 = 「../秘密.txt」から読み込む
```

```text
$ osumium 日記.os
エラー[権限]: 「../秘密.txt」は、「必要」の行に書いたフォルダの中にありません（ファイルの読み取り）
  --> 日記.os:2:8
  |
2 | 秘密の文 = 「../秘密.txt」から読み込む
  |            ^^^^^^^^^^^^^^^^^^^^^^^^^^^
  = ヒント: 使えるのは ./日記 の中だけです。別のフォルダを使うなら 必要 ファイル.読む "フォルダ" を書き足します
```

計算の間違いを見つけるテストも、プログラムの中に書けます（[ガイド](docs/guide.ja.md#テスト)）。


## もっと知る

- [ガイド](docs/guide.ja.md) — 数・単位・文字・リスト・条件と場合分け・繰り返し・関数・クラス・エラー・テスト・ファイル・翻訳・文の書き方・`osumium fix`
- [文の書き方の一覧](docs/sentences.ja.md) — したいことごとに、通じる書き方を並べた表
- [AI に書いてもらう](docs/ai.ja.md) — AI に Osumium を教える文章と、動かす前に見るところ
- [関数とキーワードの一覧](docs/reference.md) — 7 つの言葉での名前と、動作を確かめた例
- [単位の一覧](docs/units.md) — 記号と、7 つの言葉での名前
- [新しいこと](docs/whatsnew.ja.md) — バージョンごとに、できるようになったこと
- [仕様](docs/spec.ja.md) — プログラムの正確な意味
- [互換性の方針](docs/compatibility.ja.md) — これからも変えないものと、変えるときの決まり
- [設計の考え方](docs/design.ja.md) — なぜこのような言語にしたのか
- [画面のあるプログラム](docs/windows.ja.md) — 入力欄、ボタン、表、グラフ、写真や図、色とデザイン
- [行列とベクトル](docs/matrices.ja.md) — 統計や AI の計算
- [速さ](docs/speed.ja.md) — Python や NumPy と比べた結果
- [Python と C のプログラムを動かす](docs/scripts.ja.md) — `osumium prices.py` のように。エラーもその言語のことばで出ます
- [JavaScript から使う](docs/javascript.ja.md) — ウェブページや Node.js のプログラムから Osumium を動かす 2 つの方法
- [Osumium を Osumium で作る](bootstrap/README.ja.md) — `osumium` コマンドは Osumium 自身で書かれています。Python から始めて自分自身をコンパイルするしくみ
- [examples/](examples) — 電気代、割り勘、運賃と定期券、家計簿、レシピ、旅行の予算、図書館の貸し出し（クラス）、自然な書き方、7 つの言語それぞれで書いた入門、[画面のある](examples/windows)割り勘・電気代・やることリスト・家計簿

このページのコード例はすべて、テスト（`node tests/docs.mjs build/osumium`）で実際に動かして、書いてある結果になることを確かめています。


## ライセンス

[MIT](LICENSE-MIT) または [Apache-2.0](LICENSE-APACHE) のどちらか好きな方で使えます。
