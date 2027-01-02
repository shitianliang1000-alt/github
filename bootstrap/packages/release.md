Osumium は、だれでも読めるプログラミング言語です。お金・単位・日付・CSV ファイルの計算を自分の言葉で書いて、間違いに気づきながら動かせます。

Osumium is a programming language that everyone can read. You write calculations with money, units, dates and CSV files in your own words, and mistakes are noticed before they do harm.

## 0.1.1 で新しいこと · New in 0.1.1

- **ふつうの日本語にもっと近い文で書けます。** `点が60以上なら`、`点数を並べ替えて表示する`、`支出を多い順に並べて表にする`、`時刻を表示する` などが、そのまま動きます（[書き方](https://github.com/@REPO@/blob/@TAG@/docs/guide.ja.md#文の書き方)）。
- **ふつうの言葉からプログラムを作れます（試験的）。** `osumium write "7 の段の九九を見せてほしい"` と頼むと、自分のコンピューターの中で動く AI がプログラムを書きます。AI は、はじめて使うときに自動でダウンロードされます（約 3 GB）。Osumium をインストールしただけでは、ダウンロードされません。AI の答えはまちがうことがあるので、動かす前にプログラムを見せてたずねます。Intel の Mac で動く AI は、まだありません（[くわしく](https://github.com/@REPO@/blob/@TAG@/docs/ai.ja.md#自分のコンピューターの-ai)）。

- **Japanese closer to how people write it.** Sentences such as `点が60以上なら` (if the points are 60 or more) and `点数を並べ替えて表示する` (sort the points and show them) run as they are.
- **A program from ordinary words (experimental).** Ask `osumium write "show me the times table for 7"`, and an AI on your own computer writes the program. The AI is downloaded by itself the first time that you use it (about 3 GB), not when you install Osumium. It can be wrong, so you see the program and are asked before it runs. There is no AI for Macs with Intel yet ([more](https://github.com/@REPO@/blob/@TAG@/docs/ai.en.md#an-ai-on-your-own-computer)).

## ダウンロード · Download

| | ファイル · File | 入れかた · How to install |
|---|---|---|
| **Windows** 10, 11 (x64) | [osumium-windows-x64.exe](https://github.com/@REPO@/releases/download/@TAG@/osumium-windows-x64.exe) | 開いて、画面のとおりに進みます。<br>Open it and follow the pages. |
| **macOS** 13.5+ (Apple silicon, Intel) | [osumium-macos.dmg](https://github.com/@REPO@/releases/download/@TAG@/osumium-macos.dmg) | 開いて、Osumium を Applications に入れ、入れた Osumium を開きます。<br>Open it, put Osumium into Applications, and open it there. |
| **Debian, Ubuntu** (x64) | [osumium-linux-x64.deb](https://github.com/@REPO@/releases/download/@TAG@/osumium-linux-x64.deb) | `sudo apt install ./osumium-linux-x64.deb` |

ほかに入れておくものはありません。「Osumium」を開くと、書くそばから動くページ「プレイグラウンド」がブラウザに出ます。ネットにつながっていなくても動きます。ターミナルでは `osumium` コマンドが使えます。何も入れずに試すなら、[osumium-playground.html](https://github.com/@REPO@/releases/download/@TAG@/osumium-playground.html) をダウンロードして、ブラウザで開いてください。

Nothing else has to be installed. “Osumium” opens the playground, a page in your browser where programs run while you write them, also without the internet. In a terminal there is the `osumium` command. To try it without installing anything, download [osumium-playground.html](https://github.com/@REPO@/releases/download/@TAG@/osumium-playground.html) and open it in a browser.

### はじめて開くとき · Opening it for the first time

@windows-unsigned@ - **Windows:** 開発元の署名がまだないので、止めて確かめます。「Windows によって PC が保護されました」と出たら、「詳細情報」を押し、「実行」を押します。
@windows-signed@ - **Windows:** 開発元の署名があります。新しい版が出てしばらくは、それでも「Windows によって PC が保護されました」と出ることがあります。「詳細情報」を押し、「発行元」に名前が出ているのを確かめてから、「実行」を押します。
@macos-unsigned@ - **macOS:** 開発元の署名がまだないので、止めて確かめます。「完了」を押してから、「システム設定」の「プライバシーとセキュリティ」を開き、下の方の「このまま開く」を押します。
@macos-signed@ - **macOS:** 開発元の署名があり、Apple の確認も済んでいます。インターネットからダウンロードしたものだと出たら、「開く」を押します。

@windows-unsigned@ - **Windows:** there is no developer's signature yet, so Windows stops to ask. At “Windows protected your PC”, press “More info”, then “Run anyway”.
@windows-signed@ - **Windows:** the developer has signed it. For some time after a new version Windows may still say “Windows protected your PC”. Press “More info”, see that “Publisher” has a name, then press “Run anyway”.
@macos-unsigned@ - **macOS:** there is no developer's signature yet, so macOS stops to ask. Press “Done”, open Privacy & Security in System Settings, and press “Open Anyway” further down.
@macos-signed@ - **macOS:** the developer has signed it and Apple has checked it. When macOS says that it was downloaded from the internet, press “Open”.

### ターミナルから · From a terminal

macOS, Linux:

```sh
curl -fsSL https://raw.githubusercontent.com/@REPO@/main/install.sh | sh
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/@REPO@/main/install.ps1 | iex
```

VS Code (osumium.vsix, 下にあります · below):

```sh
code --install-extension osumium.vsix
```

## できること · What it does

- 日本語・英語・中国語・韓国語・スペイン語・フランス語・ポルトガル語で書けます。どの言葉かは自動で見分け、訳しても同じ動きをします。
- 数は正確です。`0.1 + 0.2` は `0.3`、`1500 W * 3 h` は `4.5 kWh`、`1000円 + 10%` は `1100円` になります。
- ファイルは、そのまま読み書きできます。人からもらったプログラムは、先に `osumium explain` で、どのファイルを使うのかを確かめてください。
- 間違いは、場所と直し方を教えます。`osumium fix` で直せるものもあります。
- 画面のあるプログラムを数行で作れます。見た目は、開いた端末の標準のデザインになります。
- Python と C で書いた小さなプログラムも、そのまま動きます（[できること、まだできないこと](https://github.com/@REPO@/blob/@TAG@/docs/scripts.ja.md#できることまだできないこと)）。

くわしくは[新しいこと](https://github.com/@REPO@/blob/@TAG@/docs/whatsnew.ja.md)にあります。1.0.0 より前は、意味が変わることがあります。

- You write in Japanese, English, Chinese, Korean, Spanish, French or Portuguese. Osumium finds out which it is, and a translated program does the same.
- Numbers are exact: `0.1 + 0.2` is `0.3`, `1500 W * 3 h` is `4.5 kWh`, and `$100 + 10%` is `$110`.
- Files can be read and written as they are. Look at a program from somebody else with `osumium explain` first: it says which files the program uses.
- A mistake is shown where it is, with the way to mend it. `osumium fix` can mend many of them.
- A few lines make a program with a window, in the standard design of the device that it is opened on.
- Small programs written in Python and C run too ([what works, and what does not yet](https://github.com/@REPO@/blob/@TAG@/docs/scripts.en.md#what-works-and-what-does-not-yet)).

[What's new](https://github.com/@REPO@/blob/@TAG@/docs/whatsnew.en.md) has more. Before 1.0.0, meanings may still change.

## ほかのファイル · The other files

`.tar.gz` と `.zip` は、上の 1 行のコマンドが、コンピューターに合わせて選んで使うものです。`.sha256` は、ダウンロードしたものを確かめるための番号です。

The one-line commands above choose among the `.tar.gz` and `.zip` files for you. A `.sha256` file has the checksum of the file that it is named after.
