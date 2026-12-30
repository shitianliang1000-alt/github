# Osumium の速さ

[English](speed.en.md) ・ [README](../README.md)

実行ファイルにした Osumium のプログラムを、同じように書いた Python のプログラムと比べました（起動から終了まで。Linux、Intel Xeon 2.3 GHz のプロセッサ 4 つ、Python 3.13）。

| プログラム | 内容 | Osumium | Python | |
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

| プログラム | 内容 | Osumium | NumPy | Python だけ |
|---|---|---:|---:|---:|
| `attention` | 言語モデルの中の計算（Transformer 6 層） | 309 ms | 648 ms | |
| `neural` | 小さなニューラルネットワークの学習 | 37 ms | 130 ms | 2,021 ms |
| `vectors` | 100 万個の数の関数計算、20 回 | 63 ms | 410 ms | 4,925 ms |
| `product` | 1000 × 1000 の行列の積、20 回 | 152 ms | 285 ms | |

1 つずつの計算では差が小さくなり、NumPy のほうが速いものもあります（[くわしい比較](matrices.ja.md#速さ)）。コンパイルには、各プログラム 0.05〜0.1 秒が別にかかります。再現: `node bench/run.mjs build/stage3.wasm`（出力が Python 版と一致することも確認します）。

`osumium ファイル` も、プログラムを同じようにコンパイルしてから動かします。できたものは取っておくので、コンパイルを待つのは最初の 1 回と、書き換えたあとだけです（[くわしく](guide.ja.md#2-回目からはすぐ始まる)）。
