# The phrasebook: Japanese sentences, and the code that each stands for.
#
#   {say: ["<A>を<B>で区切る", …], code: "@split(<A>, <B>)"}
#
# Of the sentences of a row, which mean the same, the first is the usual one:
# the one that documents use and `osumium fix --standard` writes. 、 and
# spaces can stand anywhere between words; 、 is written here where the usual
# sentence has it.
#
# In a sentence:
#   [a|b|]   one of these, or nothing
#   <A> <B> <D> <E>   a value
#   <n> <m>  a number, or a name; <歩> is a number that is not 1
#   <T>      a text in quotes
#   <c> <d>  the name of a column, which the program need not define
#   <v> <w>  a new name
#   <u>      a unit
#   <K>      a condition, <C> the same with なら or たら at its end
#   <R>      all that follows, a value or something to do
#   <以上> and the other names in WORDS   one of the words there
#   =        at the start: parser.os reads this sentence too, and it is left to it
#            unless another part of it is from here
#
# A row with `words` is none where the program has one of them as a name.
# `osumium fix --standard` leaves sentences of a row with `keep` as they are.
#
# In the code @name is a built-in function, $name a parameter that the program
# has no name like, and the rest is Osumium in English. <以上~> is the sign
# turned around.
#
# `sentences.os` reads programs with this.

# ------------------------------------------------- words that take turns

let WORDS = {
  "以上": {
    "以上": ">=", "以下": "<=", "未満": "<", "以降": ">=", "以前": "<=", "より大きい": ">",
    "より小さい": "<", "より多い": ">", "より少ない": "<", "より高い": ">", "より低い": "<",
    "より長い": ">", "より短い": "<", "より重い": ">", "より軽い": "<", "より新しい": ">",
    "より古い": "<", "より後": ">", "より前": "<", "を超える": ">", "を超えた": ">", "を下回る": "<"
  },
  "順": {
    "大きい順": "降順", "多い順": "降順", "高い順": "降順", "長い順": "降順", "重い順": "降順",
    "新しい順": "降順", "小さい順": "昇順", "少ない順": "昇順", "低い順": "昇順", "安い順": "昇順",
    "短い順": "昇順", "軽い順": "昇順", "古い順": "昇順", "早い順": "昇順"
  },
  "切り捨てる": {"切り捨てる": "floor", "切り上げる": "ceil", "四捨五入する": "round"},
  "切り捨てて": {
    "切り捨てて": "floor", "切り上げて": "ceil", "四捨五入して": "round", "四捨五入し": "round"
  },
  "16進数": {"16進数": "hex", "2進数": "bin", "8進数": "oct"},
  "合計": {"合計": "sum", "平均": "avg"},
  "つ": {
    "つ": "", "個": "", "人": "", "行": "", "件": "", "枚": "", "日": "", "本": "", "冊": "", "組": "",
    "文字": "", "台": "", "匹": "", "回": ""
  }
}
# <未満> is another word like <以上>, in the same sentence.
WORDS["未満"] = WORDS["以上"]
let TURNED = {">=": "<=", "<=": ">=", ">": "<", "<": ">"}

# --------------------------------------------------------------- conditions

# A condition is {say, verbs, code, no}: what is said before its verb, the
# verbs in their plain form, the code, and the verbs that say the opposite.
# Without verbs it ends in a noun: 点が60以上.
let THERE = ["ある", "いる", "入っている", "含まれている"]
let NOT_THERE = ["ない", "いない", "入っていない", "含まれていない"]
let CONDITIONS = [
  {say: ["=<A>[が|は]<B><以上>[である|]"], code: "<A> <以上> <B>"},
  {say: ["=<A>[が|は]<B><以上>[で|]<D><未満>"], code: "<B> <以上~> <A> <未満> <D>"},
  {say: ["<A>[が|は]<B><以上>"], verbs: ["でない", "ではない", "じゃない"], code: "not (<A> <以上> <B>)"},
  {say: ["<A>[が|は]<B><以上>[で|]<D><未満>"], verbs: ["でない", "ではない", "じゃない"],
    code: "not (<B> <以上~> <A> <未満> <D>)"},
  {say: ["=<A>[が|は]<B>", "=<A>[が|は]<B>と同じ"], code: "<A> == <B>"},
  {say: ["<A>[が|は]<B>以外"], code: "<A> != <B>"},
  {say: ["=<A>[が|は]<B>"], verbs: ["でない", "ではない", "じゃない"], code: "<A> != <B>"},
  {say: ["=<A>[が|は]<B>と"], verbs: ["違う", "異なる"], code: "<A> != <B>"},
  {say: ["<A>[が|は]空[っぽ|]"], code: "@len(<A>) == 0"},
  {say: ["<A>[が|は]空[っぽ|]"], verbs: ["でない", "ではない", "じゃない"], code: "@len(<A>) > 0"},
  {say: ["<A>[の中|]に[は|]何も"], verbs: ["ない", "入っていない"], code: "@len(<A>) == 0"},
  {say: ["<A>[の中|]に[は|]<B>が"], verbs: THERE, code: "@contains(<A>, <B>)", no: NOT_THERE},
  {say: ["<A>[が|は]<B>で"], verbs: ["始まる", "始まっている"], code: "@starts_with(<A>, <B>)",
    no: ["始まらない", "始まっていない"]},
  {say: ["<A>[が|は]<B>で"], verbs: ["終わる", "終わっている"], code: "@ends_with(<A>, <B>)",
    no: ["終わらない", "終わっていない"]},
  {say: ["<A>[の中|]に<B><以上>の[もの|人|行|件|日]が[1つでも|1人でも|1件でも|]"], verbs: ["ある", "いる"],
    code: "@any(<A>, $値 => $値 <以上> <B>)", keep: true, no: ["ない", "いない"]},
  {say: ["<A>[が|は][すべて|全部|どれも|全員|みんな]<B><以上>"],
    code: "@all(<A>, $値 => $値 <以上> <B>)", keep: true},
  {say: ["<T>というファイルが", "<T>が"], verbs: ["ある"], code: "@file_exists(<T>)", no: ["ない"]},
  {say: ["<A>"], code: "<A>"},
  {say: ["<A>"], verbs: ["でない", "ではない", "じゃない"], code: "not <A>"}
]
# What joins two conditions.
let JOINS = [
  {say: ["でしかも", "でかつ", "かつ", "しかも", "でなおかつ"], code: "and"},
  {say: ["または", "か", "かまたは"], code: "or"}
]
# What makes a condition of なら, after a noun and after a verb.
let IF_NOUN = [
  "なら", "ならば", "の場合", "の場合は", "の場合には", "のとき", "のときは", "のときには", "だったら",
  "であれば", "であるなら"
]
let IF_VERB = ["なら", "場合", "場合は", "場合には", "とき", "ときは", "ときには"]
# 点が60でなければ, 会員でないなら: かれ is the end of ない in なければ.
let ELSE = [
  "そうでなければ", "そうでないなら", "そうでない場合", "そうでない場合は", "そうでなくて", "違うなら",
  "それ以外なら", "それ以外の場合", "それ以外の場合は", "それ以外は", "それ以外"
]

# ---------------------------------------------------------------- sentences

# What is a value and can be a part of another one: it starts with a value or
# a number, and ends in a noun.
let NOUNS = [
  {say: ["<A>の<n>[番目|つ目|個目|人目|行目|件目|枚目]"], code: "<A>[<n>]"},
  {say: ["<A>の最初の<n><つ>"], code: "@first(<A>, <n>)"},
  {say: ["<A>の最後の<n><つ>"], code: "@last(<A>, <n>)"},
  {say: ["<A>を<B>で割った[ときの|]余り"], code: "<A> mod <B>"},
  {say: ["<A>を<B>で割った[数|金額|値|答え]"], code: "<A> / <B>"},
  {say: ["<A>に<B>を足した[数|金額|値|長さ|重さ|時間]", "<A>と<B>を足した[数|金額|値|長さ|重さ|時間]"],
    code: "<A> + <B>"},
  {say: ["<A>から<B>を引いた[数|金額|値|長さ|重さ|時間|残り]"], code: "<A> - <B>"},
  {say: ["<A>に<B>をかけた[数|金額|値]", "<A>と<B>をかけた[数|金額|値]"], code: "<A> * <B>"},
  {say: ["<A>の<n>倍"], code: "<A> * <n>"},
  {say: ["<A>すべての<c>"], code: "<A>.<c>"},
  {say: ["<A>の<T>"], code: "<A>[<T>]"},
  {say: ["<A>の<T>、なければ<D>"], code: "@get(<A>, <T>, <D>)"},
  {say: ["<A>の中の<B>の数"], code: "@count(<A>, <B>)"},
  {say: ["<A>と<B>の両方にあるもの", "<A>にも<B>にもあるもの"], code: "@intersection(<A>, <B>)"},
  {say: ["<A>と<B>の少なくとも片方にあるもの"], code: "@union(<A>, <B>)"},
  {say: ["<A>にあって<B>にないもの"], code: "@difference(<A>, <B>)"},
  {say: ["<A>の入力欄", "<A>を入力する欄"], code: "@input(<A>)"},
  {say: ["<n>から<m>までの[数の|]合計"], code: "@sum(<n>..<m>)"}
]

# What gives a value, and ends in a verb. With `label` the value has numbers
# by name, and these are the numbers of that column.
let VALUES = [
  {say: ["=<A>と聞く", "<A>と聞いた答え"], code: "@input(<A>)"},
  {say: ["<C><D>、そうでなければ<E>", "<C><D>それ以外なら<E>", "<C><D>でなければ<E>"],
    code: "if <C> then <D> else <E>"},
  {say: ["<A>を[求める|計算する|調べる|数える|取り出す]"], code: "<A>", made: "A"},
  {say: ["<A>を<u>に直す", "<A>を<u>で表す", "<A>を<u>に換算する"], code: "<A> -> <u>"},
  {say: ["<A>を<B>単位で<切り捨てる>", "<A>の<B>未満を<切り捨てる>"],
    code: "<切り捨てる>(<A> / <B>) * <B>"},
  {say: ["<A>を<B>で割り、<D>単位で<切り捨てる>", "<A>を<B>で割って<D>単位で<切り捨てる>"],
    code: "<切り捨てる>(<A> / <B> / <D>) * <D>"},
  {say: ["<A>を<切り捨てて>、小数第<n>位まで求める"], code: "<切り捨てて>(<A>, <n>)"},
  {say: ["<A>を小数第<n>位まで<切り捨てる>"],
    code: "<切り捨てる>(<A>, <n>)"},
  {say: ["<A>を小数第<n>位で<切り捨てる>"], code: "<切り捨てる>(<A>, <n>)", unclear: true},
  {say: ["<n>から<m>までの数を合計する", "<n>から<m>までを合計する"], code: "@sum(<n>..<m>)"},
  {say: ["<n>から<m>までの整数から、ランダムに1つ選ぶ", "<n>から<m>までの整数をランダムに1つ選ぶ"],
    code: "@random_int(<n>, <m>)"},
  {say: ["<A>の[近似値|およその値]を求める"], code: "@approx(<A>)"},
  {say: ["<A>を<16進数>に直す", "<A>を<16進数>で表す"], code: "<16進数>(<A>)"},

  {say: ["<A>を<B>で区切る", "<A>を<B>[のところ|]で分ける"], code: "@split(<A>, <B>)"},
  {say: ["<A>を、間に<B>を入れてつなぐ", "<A>を<B>で[つなぐ|つなげる]"], code: "@join(<A>, <B>)"},
  {say: ["<A>の<B>を<D>に置き換える", "<A>の<B>をすべて<D>に[置き換える|変える]", "<A>の<B>を<D>に変える"],
    code: "@replace(<A>, <B>, <D>)"},
  {say: ["<A>の前後の空白を取り除く", "<A>の前後の空白を消す"], code: "@trim(<A>)"},
  {say: ["<A>の全角と半角をそろえる"], code: "@normalize(<A>)"},
  {say: ["<A>を1行ずつに分ける", "<A>を行ごとに分ける"], code: "@split_lines(<A>)"},
  {say: ["<A>を1文字ずつに分ける", "<A>を1文字ごとに分ける"], code: "@chars(<A>)"},
  {say: ["<A>を数に直す", "<A>を数に変える"], code: "@num(<A>)"},
  {say: ["<A>を文字に直す", "<A>を文字に変える"], code: "@str(<A>)"},
  {say: ["<A>を大文字に直す", "<A>を大文字に変える"], code: "@upper(<A>)"},
  {say: ["<A>を小文字に直す", "<A>を小文字に変える"], code: "@lower(<A>)"},

  {say: ["<A>から<n>[番目|つ目]を取り出す"], code: "<A>[<n>]"},
  {say: ["<B>が<A>の何番目かを調べる", "<A>の中で<B>が何番目かを調べる"], code: "@index_of(<A>, <B>)"},
  {say: ["<A>から最初の<n><つ>を取り出す"], code: "@first(<A>, <n>)"},
  {say: ["<A>から最後の<n><つ>を取り出す"], code: "@last(<A>, <n>)"},
  {say: ["=<A>を合計する", "<A>をすべて足す"], code: "@sum(<A>)"},
  {say: ["<A>すべての<c>を<合計>する"], code: "<合計>(<A>.<c>)"},
  {say: ["<A>の<合計>を求める"], code: "<合計>(<A>)"},
  {say: ["=<A>を<順>に並べる", "=<A>を<順>に並べ替える"], code: "@sorted(<A>, $値 => $値, <順>)"},
  {say: ["<A>を、<c>が<順>に並べる", "<A>を<c>[が|の]<順>に[並べる|並べ替える]"],
    code: "@sorted(<A>, $行 => $行.<c>, <順>)", labelled: "@sorted(<A>, $値 => $値, <順>)"},
  {say: ["<A>を逆の順番に並べる", "=<A>を逆順に並べる", "<A>を逆の順番に並べ替える"],
    code: "@reverse(<A>)"},
  {say: ["<A>から、重複を取り除く", "<A>の重複を[なくす|取り除く]", "<A>の同じものを1つにまとめる"],
    code: "@unique(<A>)"},
  {say: ["<A>と<B>の両方にあるものを取り出す", "<A>にも<B>にもあるものを取り出す"],
    code: "@intersection(<A>, <B>)"},
  {say: ["<A>と<B>を合わせ、重複を取り除く", "<A>と<B>を合わせて重複を[取り除く|なくす]",
    "<A>と<B>の少なくとも片方にあるものを取り出す"], code: "@union(<A>, <B>)"},
  {say: ["<A>から、<B>にあるものを取り除く", "<A>にあって<B>にないものを取り出す"],
    code: "@difference(<A>, <B>)"},
  {say: ["<A>から、<B><以上>のものだけを取り出す", "<A>から<B><以上>の[もの|人|行|件|日][だけを|だけ|を]取り出す"],
    code: "@filter(<A>, $値 => $値 <以上> <B>)", keep: true},
  {say: ["<A>から<B><以上>[で|]<D><未満>の[もの|人|行|件|日][だけを|だけ|を]取り出す"],
    code: "@filter(<A>, $値 => <B> <以上~> $値 <未満> <D>)", keep: true},
  {say: ["<A>から、<c>が<B>の行だけを取り出す", "<A>から<c>が<B>の[もの|人|行|件|日][だけを|だけ|を]取り出す"],
    code: "@filter(<A>, $行 => $行.<c> == <B>)", keep: true},
  {say: ["<A>から、<c>が<B>以外の行だけを取り出す",
    "<A>から<c>が<B>[以外の|でない|ではない][もの|人|行|件|日][だけを|だけ|を]取り出す"],
    code: "@filter(<A>, $行 => $行.<c> != <B>)", keep: true},
  {say: ["<A>から、<c>が<B><以上>の行だけを取り出す",
    "<A>から<c>が<B><以上>の[もの|人|行|件|日][だけを|だけ|を]取り出す"],
    code: "@filter(<A>, $行 => $行.<c> <以上> <B>)", keep: true},
  {say: ["<A>から<c>が<B><以上>[で|]<D><未満>の[もの|人|行|件|日][だけを|だけ|を]取り出す"],
    code: "@filter(<A>, $行 => <B> <以上~> $行.<c> <未満> <D>)", keep: true},
  {say: ["<A>から、<c>していないものだけを取り出す",
    "<A>から[まだ|]<c>していない[もの|人|行|件][だけを|だけ|を]取り出す"],
    code: "@filter(<A>, $行 => not $行.<c>)", keep: true},
  {say: ["<A>から、<c>したものだけを取り出す", "<A>から<c>[した|している|済みの][もの|人|行|件][だけを|だけ|を]取り出す"],
    code: "@filter(<A>, $行 => $行.<c>)", keep: true},
  {say: ["<A>の[それぞれ|すべて|1つ1つ]に<B>を足す"], code: "@map(<A>, $値 => $値 + <B>)"},
  {say: ["<A>の[それぞれ|すべて|1つ1つ]から<B>を引く"], code: "@map(<A>, $値 => $値 - <B>)"},
  {say: ["<A>の[それぞれ|すべて|1つ1つ]に<B>をかける"], code: "@map(<A>, $値 => $値 * <B>)"},
  {say: ["<A>の[それぞれ|すべて|1つ1つ]を<B>で割る"], code: "@map(<A>, $値 => $値 / <B>)"},
  {say: ["<A>を<c>ごとに分け、<d>を<合計>する", "<A>を<c>[ごと|別|毎]に分け[て|]<d>を<合計>する",
    "<A>の<d>を<c>[ごと|別|毎]に<合計>する"],
    code: "@group(<A>, $行 => $行.<c>, $仲間 => <合計>($仲間.<d>))", label: "d"},
  {say: ["<A>を<c>ごとに分け、件数を数える", "<A>を<c>[ごと|別|毎]に分け[て|][件数|人数]を数える",
    "<A>の[件数|人数]を<c>[ごと|別|毎]に数える"],
    code: "@group(<A>, $行 => $行.<c>, $仲間 => @len($仲間))", label: "件数"},
  {say: ["<A>から、ランダムに1つ選ぶ", "<A>から1つをランダムに選ぶ"], code: "@choice(<A>)"},
  {say: ["<A>から<T>を取り出す"], code: "<A>[<T>]"},
  {say: ["<A>から<T>を取り出しなければ<D>[にする|]"], code: "@get(<A>, <T>, <D>)"},
  {say: ["<A>から、名前をすべて取り出す", "<A>の名前をすべて取り出す"], code: "@keys(<A>)"},
  {say: ["<A>から、値をすべて取り出す", "<A>の値をすべて取り出す"], code: "@values(<A>)"},
  {say: ["<A>から読み込む", "<A>[の中身|]を読み込む"], code: "<A>", file: "read"}
]

# What is done. With `open`, a { … } comes after it.
let DOING = [
  {say: ["<T>と表示する", "=<T>を表示する", "<T>[を|と]画面に表示する"], code: "@print(<T>)"},
  {say: ["=<A>を表示する", "=<A>と表示する", "<A>[を|と]画面に表示する"], code: "@print(<A>)"},
  {say: ["=今の時刻を表示する", "=時刻を表示する", "今の時間を表示する", "今何時かを表示する"],
    code: "@print(今の時刻)", words: ["今の時刻", "時刻", "今の時間"]},
  {say: ["=今日の日付を表示する", "=今日を表示する", "=日付を表示する"], code: "@print(今日の日付)",
    words: ["今日の日付", "今日", "日付"]},
  {say: ["<v>はいつも<B>", "<v>は常に<B>"], code: "let <v> = <B>"},
  {say: ["<A>を<B>にする"], code: "<A> = <B>", place: "A"},
  {say: ["<A>を<B>増やす", "<A>に<B>[を|]足す"], code: "<A> += <B>", place: "A"},
  {say: ["<A>を<B>減らす", "<A>から<B>[を|]引く"], code: "<A> -= <B>", place: "A"},
  {say: ["<A>と聞き、答えを<v>に入れる", "<A>と聞いて答えを<v>に入れる"], code: "<v> = @input(<A>)"},

  {say: ["<C>", "もし<C>"], code: "if <C>", open: true, is_if: true},
  {say: ["そうでなければ、<C>", "[そうでなくて|そうでないなら|それ以外で]<C>"], code: "else if <C>", open: true},
  {say: ["そうでなければ", "[そうでないなら|そうでない場合|そうでない場合は|違うなら|それ以外なら|それ以外の場合|それ以外の場合は]"],
    code: "else", open: true},
  {say: ["<A>で場合分けする", "<A>[で|によって|による]場合分け[する|]"], code: "match <A>", open: true},

  {say: ["<A>から<v>を1<つ>ずつ取り出して、次を繰り返す", "<A>から<v>を1<つ>ずつ取り出し[て|][次を|]繰り返す"],
    code: "for <v> in <A>", open: true},
  {say: ["<A>から<v>と<w>を1<つ>ずつ取り出して、次を繰り返す", "<A>から<v>と<w>を1<つ>ずつ取り出し[て|][次を|]繰り返す"],
    code: "for <v>, <w> in <A>", open: true},
  {say: ["<v>を<B>から<D>まで1ずつ増やしながら、次を繰り返す",
    "<v>を<B>から<D>まで[1ずつ|]増や[しながら|して|し][次を|]繰り返す"], code: "for <v> in <B>..<D>", open: true},
  {say: ["<v>を<B>から<D>まで<歩>ずつ増やしながら、次を繰り返す",
    "<v>を<B>から<D>まで<歩>ずつ増や[しながら|して|し][次を|]繰り返す"],
    code: "for <v> in @steps(<B>, <D>, <歩>)", open: true},
  {say: ["<v>を<B>から<D>まで1ずつ減らしながら、次を繰り返す",
    "<v>を<B>から<D>まで[1ずつ|]減ら[しながら|して|し][次を|]繰り返す"],
    code: "for <v> in @steps(<B>, <D>, -1)", open: true},
  {say: ["<v>を<B>から<D>まで<歩>ずつ減らしながら、次を繰り返す",
    "<v>を<B>から<D>まで<歩>ずつ減ら[しながら|して|し][次を|]繰り返す"],
    code: "for <v> in @steps(<B>, <D>, -<歩>)", open: true},
  {say: ["<K>間、次を繰り返す", "<K>[の間|である間|である限り|間|限り][は|][次を|]繰り返す"], code: "while <K>",
    open: true, keep: true},
  {say: ["<K>になるまで、次を繰り返す", "<K>[になる|]まで[は|][次を|][繰り返す|続ける]"], code: "while not <K>",
    open: true, keep: true},
  {say: ["次を<n>回繰り返す", "=<n>回繰り返す"], code: "repeat <n>", open: true},
  {say: ["次をずっと繰り返す", "[ずっと|いつまでも|次をいつまでも]繰り返す"], code: "while true", open: true},
  {say: ["繰り返しを終える", "繰り返しを[終わる|やめる|抜ける]"], code: "break"},
  {say: ["次の回に進む", "残りを飛ばして次の回に進む"], code: "continue"},

  {say: ["=<A>を返す", "<A>を答えとして返す"], code: "return <A>"},
  {say: ["<A>というエラーを出す", "<A>というエラー[を出して|で]止める", "<A>というエラーにする"],
    code: "throw <A>"},
  {say: ["次を試す"], code: "try", open: true},
  {say: ["失敗したら、<v>を受け取る", "[失敗したら|エラーが出たら|エラーになったら]<v>を受け取[る|って]"],
    code: "catch <v>", open: true},
  {say: ["[エラーが出たら|エラーになったら]"], code: "catch", open: true},
  {say: ["<T>のテスト", "<T>を確かめるテスト"], code: "test <T>", open: true},
  {say: ["<A>が<B>になることを確かめる", "<A>が<B>であることを確かめる", "<A>が<B>かどうか[を|]確かめる"],
    code: "expect <A> == <B>"},
  {say: ["<K>ことを確かめる", "<K>[になる|である]ことを確かめる", "<K>[か|]どうか[を|]確かめる"], code: "expect <K>", keep: true},
  {say: ["<T>を<T2>という名前で使う", "<T>を<T2>として使う"], code: "import <T> as <T2>"},
  {say: ["<T>を使う"], code: "import <T>", file: "import"},

  {say: ["=<A>に<B>を追加する", "=<A>に<B>を加える", "<B>を<A>に[追加する|加える]",
    "<A>の最後に<B>を[追加する|加える]"], code: "@push(<A>, <B>)"},
  {say: ["<A>の<n>番目を消す", "<A>[から|の]<n>[番目|つ目]を[消す|削除する|取り除く]"], code: "@remove(<A>, <n>)"},
  {say: ["<A>の順番をランダムに入れ替える", "<A>をシャッフルする", "<A>の順番をばらばらにする"], code: "@shuffle(<A>)"},
  {say: ["<A>を表で表示する", "<A>を表にして表示する", "=<A>を表にする"], code: "@table(<A>)"},
  {say: ["<A>を、<c>が<順>に表で表示する", "<A>を<c>[が|の]<順>に[並べて|]表[で|にして]表示する"],
    code: "@table(@sorted(<A>, $行 => $行.<c>, <順>))", labelled: "@table(@sorted(<A>, $値 => $値, <順>))"},
  {say: ["<A>を、<順>に表で表示する", "<A>を<順>に[並べて|]表[で|にして]表示する"],
    code: "@table(@sorted(<A>, $値 => $値, <順>))"},
  {say: ["<A>を逆の順番に並べる", "=<A>を逆順に並べる", "<A>を逆の順番に並べ替える"], code: "<A> = @reverse(<A>)",
    place: "A"},
  {say: ["<A>を、<c>が<順>に並べる", "<A>を<c>[が|の]<順>に[並べる|並べ替える]"],
    code: "<A> = @sorted(<A>, $行 => $行.<c>, <順>)", labelled: "<A> = @sorted(<A>, $値 => $値, <順>)", place: "A"},
  {say: ["<A>に<T>を<D>で追加する"], code: "<A>[<T>] = <D>"},

  {say: ["<A>を<B>に保存する", "<A>を<B>に書き込む", "<A>を<B>という名前で保存する"], code: "<A> <B>",
    file: "write"},
  {say: ["<A>を<B>の最後に書き足す", "<A>を<B>に[書き足す|追記する]"], code: "@append_text(<B>, <A>)"},

  {say: ["<A>の画面を作る", "<A>という画面を作る", "<A>の画面"], code: "@window(<A>)", open: true},
  {say: ["<T>ボタンが押されたら", "<T>ボタンを[押したら|クリックしたら]", "<T>が押されたら"], code: "@button(<T>)",
    open: true},
  {say: ["<A>ごとに、次を繰り返す", "<A>ごとに[繰り返す|]"], code: "@timer(<A>)", open: true},
  {say: ["<A>の入力欄を空にする", "<A>の欄を空にする"], code: "@reset(<A>)"},
  {say: ["<A>をチェック欄で表示し、結果を<B>に入れる",
    "<A>[をチェック欄で|のチェック欄を]表示し[て|]結果を<B>に入れる"], code: "<B> = @checkbox(<A>, <B>)"},
  {say: ["<B>待つ", "<B>[間|だけ]待つ"], code: "@sleep(<B>)"}
]

# The cases of 場合分け.
let CASES = [
  {say: ["<A>以上なら<R>", "<A>以上[は|のとき|の場合]<R>"], code: "<A>.. => <R>"},
  {say: ["<A>以下なら<R>", "<A>以下[は|のとき|の場合]<R>"], code: "..<A> => <R>"},
  {say: ["<A>未満なら<R>", "<A>未満[は|のとき|の場合]<R>"], code: "..<<A> => <R>"},
  {say: ["<A>以上<B>未満なら<R>", "<A>以上[で|]<B>未満[なら|は|のとき|の場合]<R>"], code: "<A>..<<B> => <R>"},
  {say: ["<A>以上<B>以下なら<R>", "<A>[以上|から]<B>[以下|まで][なら|は|のとき|の場合]<R>"],
    code: "<A>..<B> => <R>"},
  {say: ["<A>なら<R>", "[ちょうど|]<A>[なら|は|のとき|の場合]<R>"], code: "<A> => <R>"},
  {say: ["<A>か<B>なら<R>", "<A>[か|または|と]<B>[なら|は|のとき|の場合]<R>"], code: "<A>, <B> => <R>"},
  {say: ["<A>か<B>か<D>なら<R>", "<A>[か|と]<B>[か|と]<D>[なら|は|のとき|の場合]<R>"],
    code: "<A>, <B>, <D> => <R>"},
  {say: ["それ以外なら<R>", "[それ以外|そのほか][なら|は|のとき|の場合]<R>", "どれにも当てはまらなければ<R>"],
    code: "else => <R>"}
]
# What stands before => there.
let PATTERNS = [
  {say: ["<A>以上"], code: "<A>.."},
  {say: ["<A>以下"], code: "..<A>"},
  {say: ["<A>未満"], code: "..<<A>"},
  {say: ["<A>以上[で|]<B>未満", "<A>＜<B>"], code: "<A>..<<B>"},
  {say: ["<A>[以上|から]<B>[以下|まで]"], code: "<A>..<B>"},
  {say: ["<A>[か|または]<B>"], code: "<A>, <B>"},
  {say: ["そのほか"], code: "else"}
]

# ------------------------------------------------------------ for the help

# How functions and keywords are said, by their English names: `osumium help`
# shows these sentences. tests/calls/sentences.os reads them.
let SHOWN = {
  print: ["「こんにちは」と表示する", "点数を表示する"],
  input: ["名前 = 「お名前は？」と聞く"],
  len: ["明細の件数", "文章の文字数", "一覧が空なら \{ … \}"],
  sum: ["点数を合計する", "明細すべての金額を合計する"],
  avg: ["点数の平均を求める"],
  sorted: ["点数を大きい順に並べる", "明細を、金額が大きい順に並べる"],
  filter: ["明細から、費目が「食費」の行だけを取り出す", "点数から、60以上のものだけを取り出す"],
  map: ["点数のそれぞれに5を足す"],
  group: ["明細を費目ごとに分け、金額を合計する", "明細を費目ごとに分け、件数を数える"],
  table: ["明細を表で表示する", "支出を、金額が大きい順に表で表示する"],
  push: ["一覧に「もも」を追加する"],
  remove: ["一覧の2番目を消す"],
  contains: ["一覧に「もも」があれば \{ … \}", "一覧に「もも」がなければ \{ … \}"],
  any: ["点数に90以上のものがあれば \{ … \}"],
  all: ["点数がすべて40以上なら \{ … \}"],
  first: ["一覧から最初の3つを取り出す"],
  last: ["一覧から最後の3つを取り出す"],
  reverse: ["一覧を逆の順番に並べる"],
  unique: ["一覧から、重複を取り除く"],
  choice: ["一覧から、ランダムに1つ選ぶ"],
  shuffle: ["一覧の順番をランダムに入れ替える"],
  random_int: ["1から6までの整数から、ランダムに1つ選ぶ"],
  index_of: ["「みかん」が一覧の何番目かを調べる"],
  split: ["文章を「、」で区切る"],
  join: ["一覧を、間に「、」を入れてつなぐ"],
  replace: ["文章の「雨」を「晴れ」に置き換える"],
  trim: ["文章の前後の空白を取り除く"],
  normalize: ["文章の全角と半角をそろえる"],
  split_lines: ["文章を1行ずつに分ける"],
  chars: ["文章を1文字ずつに分ける"],
  starts_with: ["番号が「A」で始まるなら \{ … \}"],
  ends_with: ["番号が「29」で終わるなら \{ … \}"],
  num: ["「12」を数に直す"],
  str: ["点数を文字に直す"],
  round: ["長さを小数第2位まで四捨五入する"],
  ceil: ["代金を100円単位で切り上げる"],
  floor: ["代金を100円単位で切り捨てる"],
  approx: ["長さの近似値を求める"],
  get: ["値段の「もも」、なければ0円"],
  keys: ["値段から、名前をすべて取り出す"],
  read_csv: ["「data/家計簿.csv」から読み込む"],
  read_text: ["「日記.txt」から読み込む"],
  read_json: ["「設定.json」から読み込む"],
  write_csv: ["明細を「out/食費.csv」に保存する"],
  write_text: ["文章を「日記.txt」に保存する"],
  write_json: ["設定を「設定.json」に保存する"],
  append_text: ["文章を「日記.txt」の最後に書き足す"],
  file_exists: ["「日記.txt」というファイルがあれば \{ … \}"],
  sleep: ["1秒待つ"],
  window: ["「やること」の画面を作る \{ … \}"],
  button: ["「追加」ボタンが押されたら \{ … \}"],
  let: ["税率はいつも10%"],
  if: ["点数が60以上なら \{ … \} そうでなければ \{ … \}"],
  then: ["料金 = 年齢が12未満なら500円、そうでなければ1000円"],
  match: ["点数で場合分けする \{ … \}"],
  while: ["残りが0より大きい間、次を繰り返す \{ … \}"],
  repeat: ["次を3回繰り返す \{ … \}"],
  for: ["一覧から果物を1つずつ取り出して、次を繰り返す \{ … \}",
    "番号を1から5まで1ずつ増やしながら、次を繰り返す \{ … \}"],
  break: ["繰り返しを終える"],
  continue: ["次の回に進む"],
  return: ["金額を返す"],
  throw: ["「残高が足りません」というエラーを出す"],
  try: ["次を試す \{ … \} 失敗したら、理由を受け取る \{ … \}"],
  test: ["「足し算」のテスト \{ … \}"],
  expect: ["合計が267になることを確かめる"],
  import: ["「道具.os」を使う"],
  mod: ["点数を7で割った余り"],
  not: ["会員でなければ \{ … \}"],
  and: ["年齢が18以上で、しかも会員なら \{ … \}"],
  or: ["年齢が60以上か、会員なら \{ … \}"]
}
