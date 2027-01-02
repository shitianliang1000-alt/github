# AI に Osumium のプログラムを書いてもらう

[English](ai.en.md) ・ [ガイド](guide.ja.md)

いまの AI は、Osumium という言語をまだ知りません。そこで、頼むときに[下の文章](#ai-に渡す文章)をいっしょに渡します。Osumium の書き方を、AI に教えるための文章です。

AI に頼むのは、答えではなくプログラムです。計算はそのプログラムを使って自分のコンピューターでするので、家計簿や明細を AI に渡す必要はありません。

## 頼みかた

1. [下の文章](#ai-に渡す文章)を全部コピーして、AI の入力欄に貼り付けます。`osumium help ai` でも同じ文章が出ます。
2. そのあとに、ほしいものをふつうの言葉で書いて、送ります。CSV ファイルを使うときは、見出しの行と、作りものの 2〜3 行を見せます。
3. 返ってきたプログラムを、`家計簿.os` のような名前のファイルに貼り付けて保存します。説明の文章が混ざっていても、`osumium fix 家計簿.os --write` がプログラムだけを残します。
4. 読んで、[確かめて](#動かす前に見るところ)、動かします。

プレイグラウンドなら、「例」の「AI に書いてもらう…」で文章をコピーして、答えをそこに貼り付けます。プログラムだけが残り、読む CSV ファイルは、出てきたボタンで選べます。VS Code では、コマンドパレットの「Osumium: AI に Osumium を教える文章をコピー」で同じ文章をコピーできます。

エラーになったら、出てきたメッセージをそのまま AI に貼り付けて、直してもらいます。名前の書き間違いや、足りないかっこのような小さな間違いは、`osumium fix` で直せます。

### フォルダの中で働く AI なら

自分でファイルを書いてコマンドを動かす AI（コーディングエージェント）には、文章を貼り付けなくても構いません。その AI が最初に読む文章に、こう書いておきます。

```text
Programs here are written in Osumium (files named *.os).
Run `osumium help ai` before you write one, and `osumium check FILE` after that.
```

## 自分のコンピューターの AI

試験的な機能です。使いかたも、使う AI も、これから変わることがあります。

コピーも貼り付けもしない方法もあります。`osumium write` のあとに、してほしいことをふつうの言葉で書きます。

```sh
osumium write "7 の段の九九を見せてほしい"
```

AI がプログラムを書き、Osumium が確かめて、こう見せます（プログラムは、ここに載せるために書いた例です）。

```text
このコンピューターの AI に聞いています（Qwen3.5-4B）。何分かかかることがあります…
AI が書いたプログラムです。動かす前に読んでください:

# 7 の段の九九
数を1から9まで1ずつ増やしながら、次を繰り返す {
    「7 × {数} = {7 * 数}」と表示する
}

<AI>（4 行、書かれている言語: 日本語）

■ 使うファイルなど
  なし — ファイルや環境変数は使いません。

■ 全体として
  • 画面に表示する
  ネットワーク: 使えません（Osumium にはネットワーク機能がありません）

■ テスト
  0

動かしますか？ [y/N]
```

AI の答えは、小さなモデルならとくに、間違っていることがあります。そこで Osumium は、次のようにします。

- 読める文だけなら、AI には聞きません。`「こんにちは」と表示する` のような[文の書き方](guide.ja.md#文の書き方)は、AI がなくても動きます。
- 答えに間違いがあれば、どこが間違いかを AI に伝えて、3 回まで書かせます。それでも残れば、使いません。
- 動かす前に、プログラムと、それにできることを必ず見せて、たずねます。`--allow` を付けても、これは省けません。
- `-o 九九.os` を付けると、プログラムを保存します。次からは `osumium 九九.os` で、AI なしで、いつも同じように動きます。

長い頼みは、ファイルに書いて `osumium write 頼み.txt` とします。CSV ファイルを使うときは、ファイルの場所と、見出しの行も書いてください。Osumium が AI に渡すのは、あなたが書いた言葉と[下の文章](#ai-に渡す文章)だけで、CSV ファイルの中身は渡しません。

### はじめての 1 回

用意は必要ありません。はじめて `osumium write` を使ったときに、AI が自動でダウンロードされます。約 3 GB あるので、Wi-Fi のような、量を気にしなくてよいネットワークで始めてください。

```text
このコンピューターの中で動く AI を使います。はじめに 1 回だけ、ダウンロードします（3.1 GB）。
/home/you/.osumium/ai に置きます。途中で止めても、次は続きから始まります。
```

- **ダウンロードするもの**: モデルを動かすプログラム [llama.cpp](https://github.com/ggml-org/llama.cpp)（MIT、約 20 MB）と、モデル [Qwen3.5-4B](https://huggingface.co/ggml-org/Qwen3.5-4B-GGUF)（Apache-2.0、約 3 GB）です。どちらも決まった版だけを受け取り、SHA-256 が違えば捨てます。
- **2 回目から**: ダウンロードはなく、ネットにつながっていなくても使えます。書いた言葉は、このコンピューターの外に出ません。
- **置き場所**: `~/.osumium/ai`、Windows では `%LOCALAPPDATA%\osumium\ai` です。使わなくなったら、このフォルダを消します。別の場所にするには、環境変数 `OSUMIUM_AI_FOLDER` にフォルダを書きます。
- **速さ**: はじめの 1 回は、AI が Osumium の書き方を読むので、数分かかります。読んだことは覚えておくので（同じフォルダに約 260 MB）、次からは、長くても 1 分ほどで書けることがほとんどです。空いているメモリが 5 GB ほどあると安心です。

ネットワークにつながるのは `osumium` コマンドだけで、つなぐのはこのダウンロードのときだけです。Osumium で書いたプログラムは、これからもネットワークにつながりません。

動くのは、Windows、Linux（x64 と ARM64）、Apple シリコンの Mac です。

- **Intel の Mac** で動く AI は、まだ用意していません。下のように、ほかの AI を使ってください。
- **Linux** では、Ubuntu 22.04 や Debian 12 か、それより新しいものが必要です。「始まりません」と出たら、`sudo apt install libgomp1 libssl3` のように、足りないものを入れます。
- **Windows** で「始まりません」と出たら、Microsoft の [Visual C++ 再頒布可能パッケージ](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist)を入れます。

ほかの AI を使うときは、質問を読んで答えを書き出すコマンドを、環境変数 `OSUMIUM_AI` に書きます。そちらが先に使われ、ダウンロードはしません。たとえば [Ollama](https://ollama.com) のモデルなら `ollama run --think=false モデルの名前` です。`claude -p` のようにインターネットの向こうで動く AI を選ぶと、書いた言葉はそこへ送られます。

## 例

たとえば、こう頼みます。

```text
家計簿を月ごと・費目ごとに合計して、月ごとの合計も出してください。
ファイルは data/家計簿.csv で、始まりはこうです。

日付,店,費目,金額
2026-11-28,スーパー,食費,"3,280円"
2026-12-02,バス,交通費,840円
2026-12-05,スーパー,食費,"4,115円"
```

答えは、たとえばこうなります（ここに載せるために書いた例です）。

```csv file=data/家計簿.csv
日付,店,費目,金額
2026-11-28,スーパー,食費,"3,280円"
2026-12-02,バス,交通費,840円
2026-12-05,スーパー,食費,"4,115円"
```

```osumium file=家計簿.os
# 家計簿を、月ごと・費目ごとに合計する
家計簿の明細 = 「data/家計簿.csv」から読み込む

月ごとの明細 = グループ分け(家計簿の明細, 行 => 行.日付.年月)
月ごとの明細から月と明細を1つずつ取り出して、次を繰り返す {
    「{月}の合計: {明細すべての金額を合計する}」と表示する
    費目ごとの支出 = 明細を費目ごとに分け、金額を合計する
    費目ごとの支出を表で表示する
}
```

```text
$ osumium 家計簿.os
2026-11の合計: 3280円
食費  3,280円
2026-12の合計: 4955円
交通費    840円
食費    4,115円
```

## 動かす前に見るところ

- **使うファイル。** `osumium explain 家計簿.os` は、プログラムがどのファイルを読み、どのファイルに書くのかを、動かさずに説明します。知らないファイルに書き込んでいたら、動かさないでください。`必要 環境変数` の行があれば、なぜ必要なのかを確かめます。
- **初めに書いてある数。** 単価や税率などの、AI が知っているつもりで書いた数があれば、自分で調べた数に直します。
- **合計。** 分けたものを足すと、全部の合計になるはずです。気になったら `「{明細すべての金額を合計する}」と表示する` を足して、比べます。
- **境目。** 割り切れないとき、1 件もないとき、月の終わりは、間違いが隠れやすいところです。`「…」のテスト { … }` を書いてもらえば、`osumium test 家計簿.os` で確かめられます（[テスト](guide.ja.md#テスト)）。
- **`osumium check 家計簿.os`。** 動かさなくても分かる間違いを探します。`osumium 家計簿.os` も、動かす前に同じことを調べます。

単位の合わない計算や、数のはずのところに文字があるときは、Osumium が止まって知らせます。けれども、AI が頼みを取りちがえたことまでは分かりません。結果がおかしくないか、手で計算できる小さな例で見てください。

## AI に渡す文章

日本語で書くプログラムのための文章です。ほかの言葉のものは、`osumium --lang en help ai` で出ます（`en`、`zh`、`ko`、`es`、`fr`、`pt`）。文章そのものは、どれも英語です。その中のプログラムと言葉が、その言語で書いてあります。

右上のしるしを押すと、全部コピーできます。

````text
# Writing programs in Osumium

Osumium is a small programming language for calculations with money, units and dates, for CSV files, and for small windows. It is neither Python nor JavaScript, and you have probably never seen it: use only what this page shows. The person who asks you will read the program, check it and run it on their own computer, often without being a programmer.

In the examples, `# →` tells what a line prints. Do not write that in your programs.

## Your answer

- Give the whole program in one ```osumium block, with a few sentences around it at most.
- Write names, texts, comments and your sentences in the language of the person. The words of Osumium are the ones in the examples on this page.
- Begin with a comment that says what the program does. Then come the numbers that somebody may want to change, then the calculation, then what the program shows.
- Do one step in each line, and give its result a name that says what it is.
- Do not invent prices, rates or taxes. Put such a number at the top with the comment `# 確かめてください`, and say so below the program.
- A program may read and write files without asking. Write only to files that the person named, or to new ones in `./out`, and never over a file that the program reads.
- There are no packages, and no program can reach the network. Use no function that is not on this page.
- When the person sends you an error message of Osumium, correct the program and give the whole of it again.

## Japanese sentences

Write the program in Japanese sentences where this page has one, and with functions where it has none. Both can stand in one program.

```osumium
# クラスの点数を、合格と不合格に分ける
クラスの点数 = [72, 45, 90]

クラスの点数から点数を1つずつ取り出して、次を繰り返す {
    点数が60以上なら {
        「{点数}点は合格です」と表示する
    } そうでなければ {
        「{点数}点は不合格です」と表示する
    }
}
合格した点数 = クラスの点数から、60以上のものだけを取り出す
クラスの合計点 = クラスの点数を合計する
「合格は{合格した点数の件数}人、合計は{クラスの合計点}点、平均は{クラスの点数の平均}点です」と表示する
```

```text
72点は合格です
45点は不合格です
90点は合格です
合格は2人、合計は207点、平均は69点です
```

- Use the sentences as they stand here, and change only the names, the numbers and the texts in them. Other wording may not be understood.
- A text stands in `「…」`, and `{…}` in it shows a value. A name stands in a sentence as it is, without `{…}`.
- Give names that say what they are, such as `今月の支出合計`. They can have `の` in them, but no `を` and no `、`. A name never begins with a digit: `あとの日付 = 今日 + 100日`, and not `100日後の日付 = …`.
- Calculate with signs and not with words: `合計 / 人数`, `単価 * 個数`, `値段 - 20%`, `開始日 + 100日`.
- `{ … }` holds what is repeated or done on a condition, each step in a line of its own.
- After `点数で場合分けする {` come lines such as `80以上なら「優」`, `60以上80未満なら「良」`, `100なら「満点」` and, as the last one, `それ以外なら「不可」`.

These are the sentences:

- print: `「こんにちは」と表示する`, `点数を表示する`
- input: `名前 = 「お名前は？」と聞く`
- if: `点数が60以上なら { … } そうでなければ { … }`
- then: `料金 = 年齢が12未満なら500円、そうでなければ1000円`
- match: `点数で場合分けする { … }`
- while: `残りが0より大きい間、次を繰り返す { … }`
- repeat: `次を3回繰り返す { … }`
- for: `一覧から果物を1つずつ取り出して、次を繰り返す { … }`, `番号を1から5まで1ずつ増やしながら、次を繰り返す { … }`
- break: `繰り返しを終える`
- continue: `次の回に進む`
- return: `金額を返す`
- throw: `「残高が足りません」というエラーを出す`
- try: `次を試す { … } 失敗したら、理由を受け取る { … }`
- test: `「足し算」のテスト { … }`
- expect: `合計が267になることを確かめる`
- import: `「道具.os」を使う`
- let: `税率はいつも10%`
- and: `年齢が18以上で、しかも会員なら { … }`
- or: `年齢が60以上か、会員なら { … }`
- not: `会員でなければ { … }`
- mod: `点数を7で割った余り`
- sum: `点数を合計する`, `明細すべての金額を合計する`
- avg: `点数の平均を求める`
- len: `明細の件数`, `文章の文字数`, `一覧が空なら { … }`
- sorted: `点数を大きい順に並べる`, `明細を、金額が大きい順に並べる`
- filter: `明細から、費目が「食費」の行だけを取り出す`, `点数から、60以上のものだけを取り出す`
- map: `点数のそれぞれに5を足す`
- group: `明細を費目ごとに分け、金額を合計する`, `明細を費目ごとに分け、件数を数える`
- table: `明細を表で表示する`, `支出を、金額が大きい順に表で表示する`
- push: `一覧に「もも」を追加する`
- remove: `一覧の2番目を消す`
- contains: `一覧に「もも」があれば { … }`, `一覧に「もも」がなければ { … }`
- any: `点数に90以上のものがあれば { … }`
- all: `点数がすべて40以上なら { … }`
- first: `一覧から最初の3つを取り出す`
- last: `一覧から最後の3つを取り出す`
- reverse: `一覧を逆の順番に並べる`
- unique: `一覧から、重複を取り除く`
- index_of: `「みかん」が一覧の何番目かを調べる`
- keys: `値段から、名前をすべて取り出す`
- get: `値段の「もも」、なければ0円`
- split: `文章を「、」で区切る`
- join: `一覧を、間に「、」を入れてつなぐ`
- replace: `文章の「雨」を「晴れ」に置き換える`
- trim: `文章の前後の空白を取り除く`
- normalize: `文章の全角と半角をそろえる`
- split_lines: `文章を1行ずつに分ける`
- chars: `文章を1文字ずつに分ける`
- starts_with: `番号が「A」で始まるなら { … }`
- ends_with: `番号が「29」で終わるなら { … }`
- num: `「12」を数に直す`
- str: `点数を文字に直す`
- round: `長さを小数第2位まで四捨五入する`
- ceil: `代金を100円単位で切り上げる`
- floor: `代金を100円単位で切り捨てる`
- choice: `一覧から、ランダムに1つ選ぶ`
- shuffle: `一覧の順番をランダムに入れ替える`
- random_int: `1から6までの整数から、ランダムに1つ選ぶ`
- sleep: `1秒待つ`
- read_csv: `「data/家計簿.csv」から読み込む`
- write_csv: `明細を「out/食費.csv」に保存する`
- read_text: `「日記.txt」から読み込む`
- write_text: `文章を「日記.txt」に保存する`
- append_text: `文章を「日記.txt」の最後に書き足す`
- file_exists: `「日記.txt」というファイルがあれば { … }`
- window: `「やること」の画面を作る { … }`
- button: `「追加」ボタンが押されたら { … }`

## Adding up a CSV file

`data/支出.csv` begins like this:

```csv
日付,品名,費目,金額
2026-12-01,パン,食費,1200円
2026-12-02,バス,交通費,3000円
2026-12-05,米,食費,2400円
```

```osumium
# 費目ごとの支出を、多い順に表で表示する
今月の明細 = 「data/支出.csv」から読み込む

費目ごとの支出 = 今月の明細を費目ごとに分け、金額を合計する
今月の支出合計 = 今月の明細すべての金額を合計する

費目ごとの支出を、金額が大きい順に表で表示する
「合計: {今月の支出合計}」と表示する
```

It shows:

```text
食費    3,600円
交通費  3,000円
合計: 6600円
```

- A row is a map whose keys are the names in the first line: `行.金額`, or `行["単価（円）"]` where a name has more than letters and digits. `記録.金額` is the whole column.
- A cell such as `1200円` becomes a number with its unit, `2026-12-01` a date, `1,500` a number, and an empty cell `なし`. Files that write `3,20 €` and `1.250,00 €` are read as well; where the file does not show whether `1.250` is 1250 or 1.25, it is an error, and `CSV読込(path, ",")` says that the comma stands before the decimals. `絞り込み(記録, 行 => 行.金額 != なし)` leaves out the rows with an empty cell.
- `グループ分け` puts the rows together for which the first function gives the same, and makes a map: from this value to what the second function makes of these rows. By month: `行 => 行.日付.年月`.
- `CSV書込("./out/費目ごと.csv", 記録)` writes a list of maps.

## Numbers, units and money

```osumium
ヒーター = 1500 W
使う時間 = 4時間
単価 = 30円/kWh
電力量 = ヒーター * 使う時間 -> kWh
表示(電力量, 電力量 * 単価)  # → 6 kWh 180円
表示(5000円 + 8%, 5000円 - 20%, 5000円 * 8%)  # → 5400円 4000円 400円
表示(7 / 2, 7 余り 2, 2 ^ 10, 2 / 3 * 3)  # → 3.5 1 1024 2
表示(四捨五入(2 / 3, 2), 切り捨て(3.7), 切り上げ(3.2))  # → 0.67 3 4
表示(100 km / (1時間 + 15分), 5 km / 500 m)  # → 80 km/時間 10
```

- A unit follows its number: `5 km`, `3 h`, `20 °C`, `250 g`, `1200円`, `30円/kWh`. Units are calculated with, and `->` converts. What does not fit together, such as `5 km + 3 kg` or `500円 + 3`, is an error. A plain count has no unit: `3 * 1200円`.
- Numbers are exact: `0.1 + 0.2 == 0.3` is true. `書式(1234.5, 2)` is the text `1,234.50`, and `書式(1234.5, 2, ",")` is `1.234,50`. In a program a point always stands before the decimals.
- `%` is percent. The remainder of a division is `余り`.
- `切り上げ(単価 / 500円) * 500円` rounds up to steps of `500円`. `値(5 km)` is the number without its unit.

## Dates and times of day

```osumium
開始日 = 2026-12-29
print(開始日 + 90日, 開始日 + 1か月, 開始日.曜日)  # → 2027-03-29 2027-01-29 火
表示(2027-04-01 - 開始日, 開始日 < 2027-04-01)  # → 93日 true
表示(書式(開始日, "yyyy年m月d日"))  # → 2026年12月29日
働いた時間 = 時刻("17:30") - 時刻("9:00") - 45分
表示(働いた時間, 働いた時間 * 1200円/時間)  # → 7.75時間 9300円
```

- `今日()` is the date of today, and `現在時刻()` has the time too. The parts of a date are `開始日.年`, `開始日.月`, `開始日.日`, `開始日.曜日` and `開始日.年月`.
- `日付("3/4/2026", "m/d/y")` reads a date that is written in another way.

## Texts

```osumium
名前 = "花子"
表示("こんにちは, {名前}! 2 * 3 = {2 * 3}")  # → こんにちは, 花子! 2 * 3 = 6
表示(大文字("abc"), 長さ("abc"), 分割("a,b", ","))  # → ABC 3 ["a", "b"]
表示(結合(["a", "b"], " + "), 置換("a-b", "-", "+"))  # → a + b a+b
表示(数値("12") + 1, "12" + "1")  # → 13 121
```

- An expression in a text stands in `{…}`. A brace itself is written `\{`.

## Lists and maps

```osumium
数 = [30, 10, 20]
表示(数[1], 数[-1], 数[2..3], 長さ(数))  # → 30 20 [10, 20] 3
追加(数, 40)
表示(並べ替えた(数), 並べ替えた(数, x => x, "降順"))  # → [10, 20, 30, 40] [40, 30, 20, 10]
表示(変換(数, x => x * 2), 絞り込み(数, x => x > 15))  # → [60, 20, 40, 80] [30, 20, 40]
表示(合計(数), 平均(数), 最大(数), 10 in 数)  # → 100 25 40 true

値段 = {お茶: 300円, 米: 900円}
値段.牛乳 = 200円
表示(値段.お茶, 取得(値段, "魚", 0円))  # → 300円 0円
表示(キー一覧(値段), 合計(値段))  # → ["お茶", "米", "牛乳"] 1400円
```

- **Positions start at 1.** The first item is `数[1]` and the last `数[-1]`. `数[0]` is an error.
- `追加`, `挿入` and `並べ替え` change the list that they get, and give nothing back. `並べ替えた` gives a new list.
- The functions for lists take maps too. A function that you give them gets the value, and the key as the second one.

## Conditions and loops

```osumium
値段 = {お茶: 300円, 米: 900円}
それぞれ 名前, 単価 を 値段 から {
    もし 単価 > 500円 なら {
        表示(名前, "高い")
    } そうでなければ {
        表示(名前, "安い")
    }
}
それぞれ 順位, 名前 を ["花子", "太郎"] から {
    表示("{順位}. {名前}")
}
総数 = 0
それぞれ 番号 を 1..4 から {
    総数 += 番号
}
言葉 = もし 総数 > 5 なら { "多い" } そうでなければ { "少ない" }
答え = 場合分け 総数 { 0 => "ありません", 1..5 => "少ない", そうでなければ => "多い" }
表示(総数, 言葉, 答え)
```

```text
お茶 安い
米 高い
1. 花子
2. 太郎
10 多い 多い
```

- `=` makes a variable and also changes it. `定数` makes a constant. A name never begins with a digit.
- A condition is true or false: write `x != 0`, `名前 != ""` or `長さ(数) > 0`, and combine conditions with `かつ`, `または` and `否`. `1 < x <= 5` and `x in 数` work too.
- One line for each number, as in a times table: `それぞれ 番号 を 1..9 から { 表示("3 × {番号} = {3 * 番号}") }`.
- There are also `総数 > 0 の間 { … }`, `3回 繰り返す { … }`, `抜ける` and `次へ`.

## Functions, errors and tests

```osumium
# 重さで決まる送料
関数 送料(重さ) {
    もし 重さ <= 100 g なら { 200円 を 返す }
    もし 重さ <= 1 kg なら { 500円 を 返す }
    エラー("重すぎます: {重さ}")
}

表示(送料(250 g))  # → 500円
試す {
    表示(送料(3 kg))
} 失敗したら 問題 {
    表示(問題)  # → 重すぎます: 3 kg
}

テスト "境目" {
    確認 送料(100 g) == 200円
    確認 送料(101 g) == 500円
}
```

- For a rule with limits (tiers, discounts, rounding), always add a `テスト` with the values at the limits.
- The parameters of a function can have values: `関数 送料(重さ, 速達 = いいえ) { … }`, called `送料(250 g, 速達: はい)`.

## Windows

Make a window when the person wants to type or choose something, and only then.

```osumium
画面 "割り勘" {
    会計 = 入力("会計", 9600円)
    人数 = スライダー("人数", 1..12, 4)
    もし チェック("サービス料 10%") なら {
        会計 = 会計 + 10%
    }
    大きく表示("ひとり", 切り上げ(会計 / 人数))
}
```

The block runs again whenever something changes, so the calculation is written once. What has to be remembered stands before the window, and what happens at a press stands in the block of a button:

```osumium
一覧 = []
画面 "やること" {
    用事 = 入力("次の用事")
    ボタン "追加" {
        追加(一覧, 用事)
        リセット("次の用事")
    }
    それぞれ 一つ を 一覧 から {
        表示(一つ)
    }
}
```

- The first value of `入力` says what the field takes: a number, money, a date or a text. Other fields are `スライダー("人数", 1..12, 4)`, `選択("サイズ", ["S", "M", "L"])` and `チェック("サービス料 10%")`.
- Things are shown with `表示(…)`, `大きく表示("ひとり", 2400円)`, `見出し("会計")`, `表(記録)`, `グラフ({お茶: 12, 米: 30})`, `折れ線グラフ(…)` and `画像("photo.jpg")`. `横並び { … }` puts things side by side, `カード "会計" { … }` into a frame, and `色 "緑"` sets the main colour.

## What is written differently in Osumium

| Other languages | Osumium |
|---|---|
| `def f(x):`, `function f(x) {` | `関数 f(x) {` |
| `for i in range(1, 4):`, `for (let i = 1; i <= 3; i++) {` | `それぞれ i を 1..3 から {` |
| `for i, x in enumerate(xs):` | `それぞれ i, x を xs から {`, and i counts from 1 |
| `xs[0]`, `xs[len(xs) - 1]` | `xs[1]`, `xs[-1]` |
| `xs.append(x)` | `追加(xs, x)` |
| `[x * 2 for x in xs if x > 1]` | `変換(絞り込み(xs, x => x > 1), x => x * 2)` |
| `sorted(xs, key=lambda x: x.price, reverse=True)` | `並べ替えた(xs, x => x.price, "降順")` |
| `x % 2`, `x ** 2`, `x // 2` | `x 余り 2`, `x ^ 2`, `切り捨て(x / 2)` |
| `elif` | `そうでなければ もし` |
| `a if c else b`, `c ? a : b` | `もし c なら { a } そうでなければ { b }` |
| `&&`, `\|\|`, `!c` | `かつ`, `または`, `否 c` |
| `None`, `null`, `undefined` | `なし` |
| `f"{x}"`, `"Total: " + str(x)` | `"{x}"`, `"Total: {x}"` |
| `f"{x:,.2f}"`, `x.toFixed(2)` | `書式(x, 2)` |
| `if name:`, `if (xs.length) {` | `もし name != "" なら {`, `もし 長さ(xs) > 0 なら {` |
| `let x = 1; x += 1` | `x = 1`, `x += 1`: `定数` would make a constant |
| `int(input("Age? "))` | `数値(入力("Age? "))` |
| `console.log(x)` | `表示(x)` |
| `csv`, `pandas`, `open(path)` | `CSV読込(path)` |
| `datetime.now()`, `new Date()` | `今日()`, `現在時刻()` |
| `import …`, `requests.get(…)`, `fetch(…)` | does not exist |

## The functions

- `表示(a, b, …)`: shows values separated by spaces, then starts a new line
- `表(rows)`: shows a list of maps, such as a CSV file that was read, as a table: a part of the window in a window, and text with straight columns elsewhere
- `入力(prompt?)`: reads one line from the keyboard (nil when the input has ended)
- `エラー(value)`: raises an error, which try … catch can handle
- `終了(code?)`: stops the program (exit code 0 unless given)
- `長さ(x)`: the number of characters or items
- `型(x)`: the kind of value: number, quantity, percent, date, string, list, map, bool, nil, function
- `文字列(x)`: turns a value into text
- `数値(text, decimal?)`: reads a number from text ("1,500", "$12.50", "25%" and "1 h 30 min" work; anything that is no number is an error). For "1.500,50 €", with a comma before the decimals, give it ","
- `単位(x)`: the unit, as text
- `値(x, unit?)`: the number without its unit (converted to unit first, if given)
- `書式(x, digits?, decimal?)`: text with thousands separators (digits: places after the point). With "," as the last argument it is "1.234,50", with a comma before the decimals. For a date it takes how to write it, "yyyy/mm/dd", and for hours "h:mm". With "000", 7 is 007
- `絶対値(x)`: the absolute value
- `四捨五入(x, digits?)`: rounds to the nearest (halves away from zero); digits counts places after the point
- `切り捨て(x, digits?)`: rounds down (negative digits round to tens, hundreds, …)
- `切り上げ(x, digits?)`: rounds up
- `平方根(x)`: the square root (m² gives m)
- `整数乱数(a, b)`: a random whole number from a to b
- `選ぶ(list)`: picks one item at random
- `混ぜる(list)`: shuffles a list in place
- `追加(list, x, …)`: adds items to the end
- `取り出す(list, i?)`: removes and returns the last item (or the i-th)
- `挿入(list, i, x)`: puts x at position i
- `削除(list, i) / 削除(map, key)`: removes and returns the i-th item (or a map's key)
- `並べ替え(list, f?, order?)`: sorts in place; f gives the value to compare, and "desc" puts the largest first (in any language: "降順", "descendente", "décroissant", …)
- `並べ替えた(list, f?, order?)`: a sorted copy; for a map a new map, in the order of its keys or of f(value, key)
- `逆順(x)`: a reversed copy (works on text too)
- `変換(list, f)`: applies f to every item
- `絞り込み(list, f)`: keeps the items for which f is true
- `畳み込み(list, f, start?)`: combines the items with f(result so far, item)
- `合計(list, f?)`: the total (quantities with units work; a text or nil among the values is an error)
- `平均(list, f?)`: the average (of numbers only, like sum)
- `中央値(list, f?)`: the median: what is in the middle when they are in order, or halfway between the two there
- `最小(list, f?) / 最小(a, b, …)`: the smallest (compared by f, if given)
- `最大(list, f?) / 最大(a, b, …)`: the largest
- `数える(list, x?) / 数える(text, part)`: counts the items (equal to x, or for which f is true)
- `どれか(list, f?)`: whether any item (or f(item)) is true
- `すべて(list, f?)`: whether every item (or f(item)) is true
- `最初(list, n?)`: the first item (or the first n; of a map, a map with its first n)
- `最後(list, n?)`: the last item (or the last n; of a map, a map with its last n)
- `含む(x, value)`: whether x contains value (lists, text, map keys)
- `位置(x, value)`: the position of value, counting from 1 (nil if absent)
- `重複なし(list)`: drops repeated items, keeping the order
- `グループ分け(list, f, g?)`: puts the items with the same f(item) together: a map from what f gives to the list of these items. With g, it has g(list) in place of each list
- `複製(x)`: a copy of a list, a map or an object: changing it leaves the first one as it is (what is in them is the same)
- `組にする(a, b, …)`: pairs up the items at the same position
- `刻み(a, b, step)`: the numbers from a to b in steps (for steps of 1, write a..b)
- `キー一覧(map)`: the list of keys
- `値一覧(map)`: the list of values
- `持つ(map, key)`: whether the key is there
- `取得(map, key, default?)`: the value for key (default, or nil, if it is missing)
- `大文字(text)`: to capital letters
- `小文字(text)`: to small letters
- `空白除去(text)`: removes spaces at both ends
- `分割(text, sep?)`: splits at sep (at spaces if omitted)
- `行分割(text)`: splits into lines
- `結合(list, sep?)`: joins the items into one text
- `置換(text, old, new)`: replaces every old with new
- `で始まる(text, start)`: whether text starts with start
- `で終わる(text, end)`: whether text ends with end
- `そろえる(x, width, side?)`: adds spaces until x is that wide on the screen, where 日本 takes 4. The side is "left", "center" or "right"; without it, numbers stand at the right and everything else at the left
- `今日()`: today's date
- `現在時刻()`: the current date and time: a map with year, month, day, hour, minute, second, weekday and text, which also answers to their names in the other languages (año, 年)
- `日付(text, order?)`: makes a date of a text: 2026-12-29, 2026/12/29 or 2026年12月29日. For one that does not start with the year, the second argument says the order ("d/m/y"). Numbers do as well: `date(2026, 12, 29)`
- `時刻(text)`: makes hours of a time of day or a length of time: 17:45 or 5:45 pm
- `経過年数(a, b)`: how many whole years lie between two dates, such as an age
- `経過月数(a, b)`: how many whole months lie between two dates
- `CSV読込(path, decimal?)`: reads CSV as a list of maps keyed by the header row. Numbers and amounts become numbers, 2026-12-29 and 2026/12/29 become dates, codes such as 007 stay text, and an empty cell among numbers is nil; Shift_JIS files from Excel or a bank work as they are, and so do files with a comma before the decimals. Where nobody can tell how a number is meant, give it the sign before the decimals, "," or "."
- `CSV書込(path, rows, decimal?)`: writes a list of maps (or lists) as CSV (nil becomes an empty cell). With "," the decimals have a comma and the cells are separated by semicolons, as Excel wants it in much of Europe and in Brazil
- `ファイル読込(path)`: reads a whole file as text (UTF-8, Shift_JIS or UTF-16)
- `行読込(path)`: reads a file as a list of lines
- `ファイル書込(path, text)`: writes text to a file (replacing what was there)
- `ファイル追記(path, text)`: adds text to the end of a file
- `ファイルがある(path)`: whether the file exists
- `ファイル一覧(folder?)`: the names in a folder, in order

These exist too, and do what their names say: `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `角度`, `ラジアン`, `対数`, `exp`, `最大公約数`, `最小公倍数`, `階乗`, `hex`, `bin`, `oct`, `乱数`, `和集合`, `共通部分`, `差集合`, `文字一覧`, `文字コード`, `コードの文字`, `正規化`, `JSON読込`, `JSON文字列`, `バイト読込`, `バイト書込`, `環境変数`, `コマンド引数`, `待つ`, `近似`, `正確`, `bit_and`, `bit_or`, `bit_xor`, `bit_not`, `shift_left`, `shift_right`.

`環境変数` also needs the line `必要 環境変数` at the top of the program.

## What the person wants
````
