# Writes docs/units.md: every unit that Osumium knows, what it is worth, and its
# names in the seven languages. From the top of the repository:
#
#   osumium language/make_units.os
#
# The names come from the tables in runtime/units.os.
import "../runtime/units"

needs files.write "./docs"

let TARGET = "docs/units.md"
# The kinds of units, in the order of the page: their names, and the unit that
# the others are counted in.
let KINDS = [
  ["length", "長さ", "Length", "m"],
  ["area", "面積", "Area", "m²"],
  ["volume", "体積", "Volume", "m³"],
  ["mass", "重さ", "Mass", "kg"],
  ["time", "時間", "Time", "s"],
  ["speed", "速さ", "Speed", "m/s"],
  ["energy", "エネルギー", "Energy", "J"],
  ["power", "仕事率（電力）", "Power", "W"],
  ["electric current", "電流", "Electric current", "A"],
  ["electric charge", "電気量", "Electric charge", "A·s"],
  ["voltage", "電圧", "Voltage", "V"],
  ["frequency", "周波数", "Frequency", "Hz"],
  ["pressure", "圧力", "Pressure", "Pa"],
  ["data size", "データ量", "Data size", "bit"],
  ["data rate", "通信速度", "Data rate", "bit/s"],
  ["angle", "角度", "Angle", "°"]
]
let TITLES = "| English | 日本語 | 中文 | 한국어 | Español | Français | Português |"
let INTRODUCTION = [
  "# 単位 / Units",
  "",
  "<!-- language/make_units.os が runtime/units.os から作ります。直接編集せず、`osumium language/make_units.os` で作り直してください。 -->",
  "<!-- Written by language/make_units.os from runtime/units.os: do not edit by hand; run `osumium language/make_units.os`. -->",
  "",
  "数のすぐ後に書ける単位の一覧です。どの名前も、どの言語のプログラムでも使えて、同じ意味になります。ここに無い言葉は、そのプログラムだけの単位になります（`3 りんご`）。規則は[仕様](spec.ja.md#単位)にあります。",
  "",
  "The units that can follow a number. Every name works in every program, whatever its language, and means the same there. A word that is not here is a unit of the program's own: `3 apples`. The rules are in the [specification](spec.en.md#units).",
  "",
  "`km²` と `km2`、`m³` と `m3` のようにも、`km/h` や `円/kWh` のように組み合わせても書けます。",
  "",
  "`km²` or `km2` and `m³` or `m3` work too, and so do combinations such as `km/h` and `$/kWh`."
]

fn heading(ja, en) {
  return ["", "## {ja} / {en}", ""]
}

# A row for one unit: what it is worth and its names. A column of the table
# can end early.
fn row(worth, names) {
  columns = split(names, "|")
  cells = [worth]
  for i in 1..8 {
    here = split(get(columns, i, ""))
    push(cells, join(map(here, name => "`{name}`"), " "))
  }
  return "| " + join(cells, " | ") + " |"
}

fn table(worth, rows) {
  return ["| {worth} | 記号 / Signs {TITLES}", "|" + repeat_text("---|", 9)] + rows
}

fn repeat_text(text, times) {
  out = ""
  repeat times {
    out += text
  }
  return out
}

# 1000, 0.01, 10/33: exact, also when the decimals never end.
fn exact(x) {
  written = str(x)
  if written[-1] != "…" {
    return written
  }
  # Its continued fraction ends, because x is one number divided by another.
  before = [0, 1]
  now = [1, 0]
  while true {
    whole = floor(x)
    next = [whole * now[1] + before[1], whole * now[2] + before[2]]
    before = now
    now = next
    if x == whole {
      return "{now[1]}/{now[2]}"
    }
    x = 1 / (x - whole)
  }
}

lines = [] + INTRODUCTION
for kind in KINDS {
  rows = []
  for unit in units.MEASURES {
    if unit[1] == kind[1] {
      push(rows, row("{exact(unit[2])} {kind[4]}", unit[3]))
    }
  }
  lines += heading(kind[2], kind[3]) + table("大きさ / Worth", rows)
}

rows = map(units.TEMPERATURES, t => row("({t[2]} + x) × {exact(t[1])} K", t[3]))
lines += heading("温度", "Temperature") + table("絶対温度では / In kelvins", rows)
lines += [
  "",
  "温度は目盛りの上の点です。`20°C + 5°C` は 25°C で、別の目盛りとは足せません。",
  "",
  "A temperature is a point on its scale: `20 °C + 5 °C` is 25 °C, and one of another scale cannot be added."
]

rows = map(units.PARTS, p => row(str(p[1]), p[2]))
lines += heading("割合", "Parts of a whole") + table("大きさ / Worth", rows)

rows = map(units.MONEY, m => row(m[1], m[2]))
rows = [rows[1], row("0.01 JPY", "| | 銭")] + rows[2..len(rows)]
lines += heading("お金", "Money") + table("通貨 / Currency", rows)
lines += [
  "",
  "ほかに / Also: " + join(map(split(units.OTHER_MONEY), m => "`{m}`"), " "),
  "",
  "通貨どうしは換算しません（為替レートは変わるからです）。レートを知っているプログラムは `$5 * 150円/$` のように書けます。",
  "",
  "Osumium converts no currencies, because rates change. A program that has a rate can write `$5 * 150円/$`."
]

rows = map(units.NUMBERS, n => row(str(n[1]), n[2]))
lines += heading("数を表す言葉", "Words for numbers") + table("値 / Value", rows)
lines += [
  "",
  "1 の行は、何を数えたかを示すだけの言葉です。`3個` は 3 です。ほかの行の言葉は、単位の前にも書けます: `3万円`、`$2.5 million`。",
  "",
  "The words in the row of 1 only say what is counted: `3 pieces` is 3. Those in the other rows can stand before a unit in Japanese, Chinese and Korean (`3万円`), and after an amount of money (`$2.5 million`).",
  "",
  "## 載せていない言葉 / Words that are left out",
  "",
  "言語によって意味の違う言葉は、間違いのもとになるので単位にしていません。`mil`（スペイン語とポルトガル語では 1000、英語では 100 万や 1000 分の 1 インチ）、`billón`（10¹² だが 10⁹ の意味でも使われる）、`libra`・`livre`（重さとお金）、`once`（フランス語のオンス、スペイン語の 11）、`pie`（スペイン語のフィート、英語のパイ）などです。",
  "",
  "Words that mean something else in another language are no units, because they would lead to mistakes: `mil` (1000 in Spanish and Portuguese, a million or a thousandth of an inch in English), `billón` (10¹², but also used for 10⁹), `libra` and `livre` (weight and money), `once` (an ounce in French, eleven in Spanish), `pie` (a foot in Spanish) and others."
]

write_text(TARGET, join(lines, "\n") + "\n")
print("wrote {TARGET}")
