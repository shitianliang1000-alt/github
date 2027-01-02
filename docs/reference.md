# Osumium リファレンス / Reference

<!-- ここにある言葉は Osumium の言葉そのものです。直したら `osumium --allow language/make_words.os` で language/words.os を作り直してください。 -->
<!-- The words here are the words of Osumium: after changing them, run `osumium --allow language/make_words.os`, which writes language/words.os. -->

英語のキーワードと関数名は、どの言語で書いたプログラムでも使えます。ほかの6つの言語の言葉は、プログラムに出てくる言葉から自動で有効になります。1行目に `# lang: es` のように書いて、言語を決めておくこともできます。

English keywords and function names work in every program. The words of the other six languages switch on by themselves, from the words that a program uses. A first line such as `# lang: es` settles the language.

- [キーワード / Keywords](#キーワード--keywords)
- [組み込み関数 / Built-in functions](#組み込み関数--built-in-functions)
- [各言語での関数名 / Function names in each language](#各言語での関数名--function-names-in-each-language)
- [ほかの言い方 / Other words](#ほかの言い方--other-words)

## キーワード / Keywords

| English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|
| `let` | `定数` | `常量` | `상수` | `constante` | `constante` | `constante` |
| `var` | `変数` | `变量` / `變量` | `변수` | `variable` | `variable` | `variável` / `variavel` |
| `fn` / `function` | `関数` | `函数` / `函數` | `함수` | `función` / `funcion` | `fonction` | `função` / `funcao` |
| `return` | `返す` / `戻す` | `返回` | `반환` | `devolver` / `retornar` | `retourner` / `renvoyer` | `retornar` / `devolver` |
| `if` | `もし` | `如果` | `만약` | `si` | `si` | `se` |
| `then` | `なら` / `ならば` | `那么` / `那麼` / `则` / `則` | `이면` / `라면` | `entonces` | `alors` | `então` / `entao` |
| `else` | `そうでなければ` / `でなければ` / `それ以外` | `否则` / `否則` | `아니면` | `sino` | `sinon` | `senão` / `senao` |
| `while` | — | `当` / `當` | `동안` | `mientras` | `tantque` / `tant_que` | `enquanto` |
| — | `の間` / `のあいだ` | — | — | — | — | — |
| `repeat` | `繰り返す` / `繰り返し` / `くりかえす` | `重复` / `重複` | `반복` | `repetir` | `répéter` / `repeter` | `repetir` |
| `for` | `それぞれ` / `各` | `对于` / `對於` | `각각` | `para` | `pour` | `para` |
| `in` | `から` | `在` | `에서` | `en` | `dans` | `em` |
| — | `を` | — | — | — | — | — |
| `true` | `はい` / `真` | `真` | `참` | `verdadero` | `vrai` | `verdadeiro` |
| `false` | `いいえ` / `偽` | `假` | `거짓` | `falso` | `faux` | `falso` |
| `nil` / `null` | `なし` / `無` / `無し` | `空` | `없음` | `nulo` | `nul` | `nulo` |
| `and` | `かつ` | `并且` / `並且` / `且` | `그리고` | — | `et` | — |
| `or` | `または` | `或者` / `或` | `또는` | — | `ou` | `ou` |
| `not` | `否` | `非` / `不是` | `아님` | `no` | `non` | `não` / `nao` |
| `break` | `抜ける` / `中断` | `跳出` | `중단` | `romper` | `sortir` | `parar` |
| `continue` | `次へ` | `继续` / `繼續` | `계속` | `continuar` | `continuer` | `continuar` |
| `test` | `テスト` | `测试` / `測試` | `테스트` | `prueba` | `test` | `teste` |
| `expect` | `確認` / `期待` | `断言` / `斷言` | `확인` | `afirmar` | `vérifier` / `verifier` | `verificar` |
| `needs` | `必要` | `需要` | `필요` | `necesita` | `nécessite` / `necessite` | `precisa` |
| `try` | `試す` | `尝试` / `嘗試` | `시도` | `intentar` | `essayer` | `tentar` |
| `catch` | `失敗したら` / `捕まえる` | `捕获` / `捕獲` | `잡기` | `capturar` | `attraper` | `capturar` |
| `throw` | `投げる` | `抛出` / `拋出` | `던지기` | `lanzar` | `lancer` | `lançar` / `lancar` |
| `import` | `読み込む` | `导入` / `導入` | `가져오기` | `importar` | `importer` | `importar` |
| `as` | `として` | `作为` / `作為` | `별칭` | `como` | `comme` | `como` |
| `to` | `換算` | `换算` / `換算` | `변환` | — | `vers` | — |
| `mod` | `余り` | `取余` | `나머지` | — | — | — |
| `class` | `クラス` | `类` / `類` | `클래스` | `clase` | `classe` | `classe` |
| `self` / `this` | `自分` | `自己` | `자신` | `este` | `ceci` | `este` |
| `match` | `場合分け` | `匹配` | `분기` | `según` / `segun` | `selon` | `escolha` |
| `finally` | `最後に` | `最终` / `最終` | `마지막으로` | `finalmente` | `finalement` | `finalmente` |

日本語は、`点が60以上なら { … }` や `果物の一覧から果物を1つずつ取り出して、次を繰り返す { … }` のような文で書けます（[文の書き方](guide.ja.md#文の書き方)）。上の言葉を記号と一緒に使って、`もし 点 >= 60 なら { … }`、`x * 2 を 返す`、`3回 繰り返す { … }`、`それぞれ x を xs から { … }` とも書けます。while にあたる単語はなく、条件の後ろに `の間` を付けて `点 < 100 の間 { … }` と書きます。1文字の言葉（スペイン語の y・o、ポルトガル語の e）は変数名とぶつかりやすいのでキーワードにしていません。代わりに `and`・`or` を使います。

Japanese can be written in sentences, such as `点が60以上なら { … }` (if the score is 60 or more) or `1秒待つ` (wait for a second); the guide in Japanese [lists them](guide.ja.md#文の書き方). With signs, the keywords follow Japanese word order: `もし 点 >= 60 なら { … }`, `x * 2 を 返す`, `3回 繰り返す { … }`, `それぞれ x を xs から { … }`; `なら` and `を` may be left out. There is no word for *while*: put `の間` after the condition, as in `点 < 100 の間 { … }`. One-letter words (Spanish *y* and *o*, Portuguese *e*) are not keywords, because they clash with variable names; write `and` and `or` instead.

## 組み込み関数 / Built-in functions

🔒 の付いた関数は、ファイルか環境変数を使います。ファイルは、そのまま読み書きできます。プログラムの先頭に `必要 ファイル.読む "./data"`（英語では `needs files.read "./data"`）のような行を書くと、書いたフォルダの中だけを、書いた使い方だけで使えるようになります。環境変数を読むには、いつも `必要 環境変数`（`needs env`）の行が必要です。

Functions marked 🔒 touch files or environment variables. Files can be read and written as they are. With a line such as `needs files.read "./data"` at the top, a program can use only the folders that such lines name, and only in the way they say. Environment variables always need the line `needs env`.

`osumium help 関数名` でも同じ説明を読めます（どの言語の名前でも）。/ `osumium help NAME` shows the same text, for a name in any language.

### 表示と入力 / Output and input

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `print(a, b, …)` | 値を空白で区切って表示し、改行します | shows values separated by spaces, then starts a new line | `print("total:", 3 kg)` | `total: 3 kg` |
| `table(rows)` | 辞書のリスト（CSV を読んだものなど）を表にします。画面の中ではその部品になり、ほかでは列をそろえた文字で表示します | shows a list of maps, such as a CSV file that was read, as a table: a part of the window in a window, and text with straight columns elsewhere | `table([{name: "tea", price: $3}])` |  |
| `input(prompt?)` | キーボードから1行読みます（入力が終わっていれば「なし」） | reads one line from the keyboard (nil when the input has ended) | `name = input("Name? ")` |  |
| `exit(code?)` | プログラムを終えます（終了コードは省略すると 0） | stops the program (exit code 0 unless given) | `exit(1)` |  |
| `sleep(time)` | 指定した時間だけ待ちます（単位のない数は秒） | waits for a while (a plain number means seconds) | `sleep(500 ms)` |  |
| `args()` | コマンドラインでファイル名のあとに書いた言葉（osumium run 合計.os 3 4 なら ["3", "4"]） | the words written after the file name on the command line (osumium run sum.os 3 4 gives ["3", "4"]) | `args()` |  |
| `error(value)` | エラーを起こします。try … catch で受け取れます | raises an error, which try … catch can handle | `error("the file is empty")` |  |

### 種類と変換 / Kinds and conversion

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `len(x)` | 文字数・リストの件数 | the number of characters or items | `len("こんにちは")` | `5` |
| `type(x)` | 値の種類: number, quantity, percent, date, string, list, map, bool, nil, function | the kind of value: number, quantity, percent, date, string, list, map, bool, nil, function | `type(3 kg)` | `"quantity"` |
| `str(x)` | 文字にします | turns a value into text | `str(0.1 + 0.2)` | `"0.3"` |
| `num(text, decimal?)` | 文字を数にします（"1,500円" "$12.50" "25%" "1時間30分" も読めます。数でなければエラーです）。小数点がカンマの "1.500,50 €" には、"," を渡します | reads a number from text ("1,500", "$12.50", "25%" and "1 h 30 min" work; anything that is no number is an error). For "1.500,50 €", with a comma before the decimals, give it "," | `num("1,500円")` | `1500円` |
| `unit(x)` | 単位を文字で返します | the unit, as text | `unit(31円/kWh)` | `"円/kWh"` |
| `value(x, unit?)` | 単位を外した数（unit を渡すと、その単位に換算してから） | the number without its unit (converted to unit first, if given) | `value(1.5 km, "m")` | `1500` |
| `approx(x)` | 近似値（浮動小数点数）にします。速くなりますが誤差が出ます | makes a number approximate (floating point): faster, but it can be slightly off | `approx(1 / 3)` | `0.333333333333` |
| `exact(x)` | 正確な数に戻します | makes a number exact again | `exact(approx(0.1)) == 0.1` | `true` |

### 数 / Numbers

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `abs(x)` | 絶対値 | the absolute value | `abs(-3 kg)` | `3 kg` |
| `round(x, digits?)` | 四捨五入します（ちょうど半分は 0 から遠い方へ）。digits は小数点以下の桁数 | rounds to the nearest (halves away from zero); digits counts places after the point | `round(3.14159, 2)` | `3.14` |
| `floor(x, digits?)` | 切り捨てます（digits を負にすると十の位・百の位で） | rounds down (negative digits round to tens, hundreds, …) | `floor(1234円, -2)` | `1200円` |
| `ceil(x, digits?)` | 切り上げます | rounds up | `ceil(7 / 2)` | `4` |
| `sqrt(x)` | 平方根（m² なら m になります） | the square root (m² gives m) | `sqrt(16 m^2)` | `4 m` |
| `sin(x)` | サイン。x は角度（30°）か、ラジアンの数 | the sine of an angle (30°) or of a number of radians | `sin(30°)` | `0.5` |
| `cos(x)` | コサイン | the cosine | `cos(60°)` | `0.5` |
| `tan(x)` | タンジェント | the tangent | `tan(45°)` | `1` |
| `asin(x)` | アークサイン（答えはラジアン。degrees で角度にできます） | the arcsine, in radians (degrees turns it into an angle) | `degrees(asin(0.5))` | `30°` |
| `acos(x)` | アークコサイン（ラジアン） | the arccosine, in radians | `degrees(acos(0))` | `90°` |
| `atan(x)` | アークタンジェント（ラジアン） | the arctangent, in radians | `degrees(atan(1))` | `45°` |
| `atan2(y, x)` | 点 (x, y) の向き（ラジアン） | the direction of the point (x, y), in radians | `degrees(atan2(1, -1))` | `135°` |
| `degrees(x)` | ラジアンの数を角度（°）にします | turns a number of radians into an angle (°) | `degrees(pi)` | `180°` |
| `radians(angle)` | 角度をラジアンの数にします（単位のない数は度とみなします） | turns an angle into a number of radians (a plain number counts as degrees) | `radians(180°)` | `3.14159265359` |
| `log(x, base?)` | 対数（base を省くと自然対数）。x が base のちょうど何乗かなら正確に | the logarithm (natural unless base is given); exact when x is a whole power of base | `log(1024, 2)` | `10` |
| `exp(x)` | e の x 乗 | e to the power x | `exp(1)` | `2.71828182846` |
| `gcd(a, b, …)` | 最大公約数 | the greatest common divisor | `gcd(12, 18)` | `6` |
| `lcm(a, b, …)` | 最小公倍数 | the least common multiple | `lcm(4, 6)` | `12` |
| `factorial(n)` | 階乗（n × (n−1) × … × 1。大きくても正確です） | n × (n−1) × … × 1, exactly, however large | `factorial(20)` | `2432902008176640000` |
| `hex(n)` | 16 進数で書いた文字 | the number written in hexadecimal, as text | `hex(255)` | `"0xff"` |
| `bin(n)` | 2 進数で書いた文字 | the number written in binary, as text | `bin(10)` | `"0b1010"` |
| `oct(n)` | 8 進数で書いた文字 | the number written in octal, as text | `oct(8)` | `"0o10"` |
| `bit_and(a, b)` | ビットごとの AND | bitwise AND | `bit_and(0b1100, 0b1010)` | `8` |
| `bit_or(a, b)` | ビットごとの OR | bitwise OR | `bit_or(0b1100, 0b1010)` | `14` |
| `bit_xor(a, b)` | ビットごとの XOR | bitwise XOR (exclusive or) | `bit_xor(0b1100, 0b1010)` | `6` |
| `bit_not(a)` | すべてのビットを反転します（-a - 1 になります） | flips every bit (gives -a - 1) | `bit_not(5)` | `-6` |
| `shift_left(a, n)` | 左に n ビットずらします（a × 2ⁿ） | shifts left by n bits (a × 2ⁿ) | `shift_left(1, 10)` | `1024` |
| `shift_right(a, n)` | 右に n ビットずらします（2ⁿ で割って切り捨て） | shifts right by n bits (divides by 2ⁿ, rounding down) | `shift_right(1024, 3)` | `128` |
| `format(x, digits?, decimal?)` | 3桁ごとに区切った文字にします（digits は小数点以下の桁数）。"," を渡すと "1.234,50" のように、小数点をカンマにします。日付には "yyyy/mm/dd"、時間には "h:mm" のように書き方を渡します。"000" なら 7 は 007 になります | text with thousands separators (digits: places after the point). With "," as the last argument it is "1.234,50", with a comma before the decimals. For a date it takes how to write it, "yyyy/mm/dd", and for hours "h:mm". With "000", 7 is 007 | `format(1234567.891, 2)` | `"1,234,567.89"` |
| `random()` | 0 以上 1 未満の乱数 | a random number from 0 up to (not including) 1 | `random()` |  |
| `random_int(a, b)` | a 以上 b 以下の整数の乱数 | a random whole number from a to b | `random_int(1, 6)` |  |
| `choice(list)` | ランダムに1つ選びます | picks one item at random | `choice(["rock", "paper", "scissors"])` |  |
| `shuffle(list)` | リストをその場でランダムに並べ替えます | shuffles a list in place | `cards = [1, 2, 3]; shuffle(cards)` |  |

### リスト / Lists

`sum`、`avg`、`median`、`min`、`max`、`count`、`any`、`all`、`map`、`filter`、`sorted`、`first`、`last` には、辞書も渡せます。渡した関数は、値と名前を受け取ります（[くわしく](spec.ja.md#関数)）。

`sum`, `avg`, `median`, `min`, `max`, `count`, `any`, `all`, `map`, `filter`, `sorted`, `first` and `last` take a map too, and a function that you give them gets the value and its key ([more](spec.en.md#functions)).

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `push(list, x, …)` | 末尾に追加します | adds items to the end | `xs = [1, 2]; push(xs, 3); xs` | `[1, 2, 3]` |
| `pop(list, i?)` | 最後（または i 番目）を取り除いて返します | removes and returns the last item (or the i-th) | `pop([1, 2, 3])` | `3` |
| `insert(list, i, x)` | i 番目に x を入れます | puts x at position i | `xs = ["a", "c"]; insert(xs, 2, "b"); xs` | `["a", "b", "c"]` |
| `remove(list, i) / remove(map, key)` | i 番目（辞書ならその名前）を取り除いて返します | removes and returns the i-th item (or a map's key) | `remove(["a", "b", "c"], 1)` | `"a"` |
| `sort(list, f?, order?)` | その場で並べ替えます。f は比べる値、"降順" で大きい順（"desc"、"descendente" など、どの言葉でも書けます） | sorts in place; f gives the value to compare, and "desc" puts the largest first (in any language: "降順", "descendente", "décroissant", …) | `xs = [3, 1, 2]; sort(xs); xs` | `[1, 2, 3]` |
| `sorted(list, f?, order?)` | 並べ替えた新しいリスト。辞書なら、名前の順か、f(値, 名前) の順に並べ替えた新しい辞書 | a sorted copy; for a map a new map, in the order of its keys or of f(value, key) | `sorted({tea: 300, rice: 900}, price => price, "desc")` | `{rice: 900, tea: 300}` |
| `reverse(x)` | 逆順にしたもの（文字にも使えます） | a reversed copy (works on text too) | `reverse([1, 2, 3])` | `[3, 2, 1]` |
| `map(list, f)` | 1つずつ f に渡した結果のリスト | applies f to every item | `map([1, 2, 3], x => x * 2)` | `[2, 4, 6]` |
| `filter(list, f)` | f が「はい」を返すものだけを残します | keeps the items for which f is true | `filter([1, 2, 3, 4], x => x mod 2 == 0)` | `[2, 4]` |
| `reduce(list, f, start?)` | f(それまでの結果, 次の1つ) で1つにまとめます | combines the items with f(result so far, item) | `reduce([1, 2, 3, 4], (a, b) => a * b)` | `24` |
| `sum(list, f?)` | 合計（単位つきの値も足せます。文字や「なし」が混じっているとエラーです） | the total (quantities with units work; a text or nil among the values is an error) | `sum([1200円, 800円, 1500円])` | `3500円` |
| `avg(list, f?)` | 平均（合計と同じく、数だけを計算します） | the average (of numbers only, like sum) | `avg([80, 90, 100])` | `90` |
| `median(list, f?)` | 中央値（並べたときに真ん中に来る値。個数が偶数なら、真ん中の 2 つの平均） | the median: what is in the middle when they are in order, or halfway between the two there | `median([3, 1, 9, 5])` | `4` |
| `min(list, f?) / min(a, b, …)` | いちばん小さいもの（f を渡すとその値で比べます） | the smallest (compared by f, if given) | `min(3 m, 250 cm)` | `250 cm` |
| `max(list, f?) / max(a, b, …)` | いちばん大きいもの | the largest | `max(["apple", "fig"], s => len(s))` | `"apple"` |
| `count(list, x?) / count(text, part)` | 数えます（x に等しいもの、または条件 f に合うもの） | counts the items (equal to x, or for which f is true) | `count("banana", "a")` | `3` |
| `any(list, f?)` | 1つでも「はい」になるものがあるか | whether any item (or f(item)) is true | `any([1, 2, 3], x => x > 2)` | `true` |
| `all(list, f?)` | すべてが「はい」になるか | whether every item (or f(item)) is true | `all([1, 2, 3], x => x > 0)` | `true` |
| `first(list, n?)` | 最初の1つ（n を渡すと最初の n 個。辞書なら、最初の n 組の辞書） | the first item (or the first n; of a map, a map with its first n) | `first([5, 6, 7])` | `5` |
| `last(list, n?)` | 最後の1つ（n を渡すと最後の n 個。辞書なら、最後の n 組の辞書） | the last item (or the last n; of a map, a map with its last n) | `last([5, 6, 7], 2)` | `[6, 7]` |
| `contains(x, value)` | 含んでいるか（リスト・文字・辞書の名前） | whether x contains value (lists, text, map keys) | `contains("Osumium", "mi")` | `true` |
| `index_of(x, value)` | 何番目にあるか（1 から数えます。なければ nil） | the position of value, counting from 1 (nil if absent) | `index_of(["a", "b", "c"], "b")` | `2` |
| `unique(list)` | 重複を取り除きます（順番はそのまま） | drops repeated items, keeping the order | `unique([1, 2, 2, 3, 1])` | `[1, 2, 3]` |
| `group(list, f, g?)` | f の値が同じものをまとめて、f の値を名前とする辞書にします。g を渡すと、まとめたリストの代わりに g(リスト) を入れます | puts the items with the same f(item) together: a map from what f gives to the list of these items. With g, it has g(list) in place of each list | `group(["apple", "kiwi", "pear"], s => len(s))` | `{"5": ["apple"], "4": ["kiwi", "pear"]}` |
| `copy(x)` | リスト・辞書・オブジェクトの写しを作ります。写しを変えても、元は変わりません（中に入っているものは同じものです） | a copy of a list, a map or an object: changing it leaves the first one as it is (what is in them is the same) | `xs = [1, 2]; ys = copy(xs); push(ys, 3); xs` | `[1, 2]` |
| `union(a, b)` | どちらかにあるもの（重複なし、順番はそのまま） | the items in either list (no repeats, order kept) | `union([1, 2], [2, 3])` | `[1, 2, 3]` |
| `intersection(a, b)` | 両方にあるもの | the items that are in both lists | `intersection([1, 2, 3], [2, 3, 4])` | `[2, 3]` |
| `difference(a, b)` | a にあって b にないもの | the items of a that are not in b | `difference([1, 2, 3], [2])` | `[1, 3]` |
| `zip(a, b, …)` | 同じ位置のものを組にします | pairs up the items at the same position | `zip([1, 2], ["a", "b"])` | `[[1, "a"], [2, "b"]]` |
| `steps(a, b, step)` | a から b までを step ずつ進む数（1 ずつなら a..b と書けます） | the numbers from a to b in steps (for steps of 1, write a..b) | `steps(0, 1, 0.25)` | `[0, 0.25, 0.5, 0.75, 1]` |

### 辞書 / Maps

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `keys(map)` | 名前のリスト | the list of keys | `keys({a: 1, b: 2})` | `["a", "b"]` |
| `values(map)` | 値のリスト | the list of values | `values({a: 1, b: 2})` | `[1, 2]` |
| `has(map, key)` | その名前があるか | whether the key is there | `has({a: 1}, "a")` | `true` |
| `get(map, key, default?)` | その名前の値（なければ default か「なし」） | the value for key (default, or nil, if it is missing) | `get({a: 1}, "b", 0)` | `0` |

### 文字列 / Text

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `upper(text)` | 大文字にします | to capital letters | `upper("abc")` | `"ABC"` |
| `lower(text)` | 小文字にします | to small letters | `lower("ABC")` | `"abc"` |
| `align(x, width, side?)` | 画面での幅が width になるまで空白を足します。全角の文字は 2 と数えます。side は "左"、"中央"、"右" で、なければ数は右、ほかは左に寄せます | adds spaces until x is that wide on the screen, where 日本 takes 4. The side is "left", "center" or "right"; without it, numbers stand at the right and everything else at the left | `[align("tea", 5), align(5, 3)]` | `["tea  ", "  5"]` |
| `trim(text)` | 前後の空白を取り除きます | removes spaces at both ends | `trim("  hi  ")` | `"hi"` |
| `normalize(text)` | 全角の英数字・記号・空白と半角カナを、ふつうの文字にそろえます | writes full-width letters, digits, signs and spaces, and half-width kana, as the usual ones | `normalize("ＡＢＣ－１２３　ｶﾅ")` | `"ABC-123 カナ"` |
| `split(text, sep?)` | sep で区切って分けます（省略すると空白で） | splits at sep (at spaces if omitted) | `split("a,b,c", ",")` | `["a", "b", "c"]` |
| `split_lines(text)` | 行ごとに分けます | splits into lines | `split_lines("a\nb")` | `["a", "b"]` |
| `join(list, sep?)` | つなげて1つの文字にします | joins the items into one text | `join(["a", "b", "c"], "-")` | `"a-b-c"` |
| `replace(text, old, new)` | old をすべて new に置き換えます | replaces every old with new | `replace("2026/12/14", "/", "-")` | `"2026-12-14"` |
| `starts_with(text, start)` | start で始まるか | whether text starts with start | `starts_with("report.os", "report")` | `true` |
| `ends_with(text, end)` | end で終わるか | whether text ends with end | `ends_with("photo.jpg", ".png")` | `false` |
| `chars(text)` | 1文字ずつのリスト | the list of characters | `chars("あいう")` | `["あ", "い", "う"]` |
| `code_point(char)` | 文字の番号（Unicode のコードポイント） | the number of a character (its Unicode code point) | `code_point("A")` | `65` |
| `from_code_point(n)` | その番号の文字 | the character with that number | `from_code_point(12354)` | `"あ"` |

### 日付と時刻 / Date and time

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `now()` | いまの日時（year, month, day, hour, minute, second, weekday, text を持つ辞書。年・月・日・時・分・秒・曜日・文字列 など、どの言語の名前でも読めます） | the current date and time: a map with year, month, day, hour, minute, second, weekday and text, which also answers to their names in the other languages (año, 年) | `now().hour` |  |
| `today()` | 今日の日付 | today's date | `today()` |  |
| `date(text, order?)` | 文字を日付にします。2026-12-29、2026/12/29、2026年12月29日 が読めます。年から始まらないものは、2つ目に並び順を書きます（"d/m/y"）。`date(2026, 12, 29)` のように数からも作れます | makes a date of a text: 2026-12-29, 2026/12/29 or 2026年12月29日. For one that does not start with the year, the second argument says the order ("d/m/y"). Numbers do as well: `date(2026, 12, 29)` | `date("29/12/2026", "d/m/y")` | `2026-12-29` |
| `years_between(a, b)` | a から b までの満年数（年齢など） | how many whole years lie between two dates, such as an age | `years_between(1985-04-12, 2026-12-29)` | `41` |
| `months_between(a, b)` | a から b までの満月数 | how many whole months lie between two dates | `months_between(2026-01-31, 2026-12-29)` | `10` |
| `time(text)` | 時刻や時間の長さの文字を、時間を単位とする数にします。17:45、午後5時45分 が読めます | makes hours of a time of day or a length of time: 17:45 or 5:45 pm | `time("17:45") - time("9:00") -> min` | `525 min` |

### データ形式 / Data formats

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `json_parse(text)` | JSON を読んで値にします | reads JSON into values | `json_parse("[1, 2.5, true, null]")` | `[1, 2.5, true, nil]` |
| `json_text(x, indent?)` | 値を JSON の文字にします（indent は「はい」か字下げの幅） | writes a value as JSON (indent: true or a width) | `print(json_text({a: [1, 2]}))` | `{"a":[1,2]}` |

### ファイルと環境変数 / Files and environment

| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |
|---|---|---|---|---|
| `read_text(path)` 🔒`files.read` | ファイルの中身を文字で読みます（UTF-8・Shift_JIS・UTF-16 のどれでも） | reads a whole file as text (UTF-8, Shift_JIS or UTF-16) | `read_text("./data/memo.txt")` |  |
| `read_lines(path)` 🔒`files.read` | ファイルを行のリストとして読みます | reads a file as a list of lines | `read_lines("./data/memo.txt")` |  |
| `read_csv(path, decimal?)` 🔒`files.read` | CSV を読みます（1行目を見出しにした辞書のリスト）。数や金額は数に、2026-12-29 や 2026/12/29 は日付に、007 のようなコードは文字に、数の列の空のセルは「なし」になります。Excel や銀行の Shift_JIS の CSV も、小数点がカンマの CSV もそのまま読めます。どちらの書き方か決まらない数があるときは、小数点の "," か "." を渡します | reads CSV as a list of maps keyed by the header row. Numbers and amounts become numbers, 2026-12-29 and 2026/12/29 become dates, codes such as 007 stay text, and an empty cell among numbers is nil; Shift_JIS files from Excel or a bank work as they are, and so do files with a comma before the decimals. Where nobody can tell how a number is meant, give it the sign before the decimals, "," or "." | `read_csv("./data/家計簿.csv")` |  |
| `read_bytes(path)` 🔒`files.read` | ファイルをバイト（0〜255 の数）のリストとして読みます | reads a file as a list of bytes (numbers from 0 to 255) | `read_bytes("./data/photo.png")` |  |
| `write_text(path, text)` 🔒`files.write` | ファイルに書きます（中身を置き換えます） | writes text to a file (replacing what was there) | `write_text("./out/report.txt", "done")` |  |
| `append_text(path, text)` 🔒`files.write` | ファイルの最後に書き足します | adds text to the end of a file | `append_text("./out/log.txt", "ok\n")` |  |
| `write_bytes(path, bytes)` 🔒`files.write` | バイト（0〜255 の数）のリストをファイルに書きます（中身を置き換えます） | writes a list of bytes (numbers from 0 to 255) to a file, replacing what was there | `write_bytes("./out/data.bin", [0, 97, 115, 109])` |  |
| `write_csv(path, rows, decimal?)` 🔒`files.write` | 辞書（またはリスト）のリストを CSV に書きます（「なし」は空のセルになります）。"," を渡すと、小数点をカンマ、セルの区切りをセミコロンにします（ヨーロッパやブラジルなどの Excel 用） | writes a list of maps (or lists) as CSV (nil becomes an empty cell). With "," the decimals have a comma and the cells are separated by semicolons, as Excel wants it in much of Europe and in Brazil | `write_csv("./out/total.csv", [{item: "tea", price: 300}])` |  |
| `file_exists(path)` 🔒`files.read` | ファイルがあるか | whether the file exists | `file_exists("./data/memo.txt")` |  |
| `list_files(folder?)` 🔒`files.read` | フォルダの中の名前（名前順） | the names in a folder, in order | `list_files("./data")` |  |
| `env(name)` 🔒`env` | 環境変数の値（なければ「なし」） | an environment variable (nil if it is not set) | `env("HOME")` |  |

## 各言語での関数名 / Function names in each language

| English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|
| `print` | `表示` | `打印` | `출력` | `imprimir` | `afficher` | `mostrar` |
| `table` | `表` | `表格` | `표` | `tabla` | `tableau` | `tabela` |
| `input` | `入力` | `输入` | `입력` | `leer` | `lire` | `ler` |
| `exit` | `終了` | `退出` | `종료` | `salir` | `quitter` | `sair` |
| `sleep` | `待つ` | `等待` | `기다리기` | `esperar` | `attendre` | `aguardar` |
| `args` | `コマンド引数` | `命令行参数` | `명령인수` | `argumentos` | `arguments` | `argumentos` |
| `error` | `エラー` | `错误` | `오류` | — | `erreur` | `erro` |
| `len` | `長さ` | `长度` | `길이` | `longitud` | `longueur` | `tamanho` |
| `type` | `型` | `类型` | `타입` | `tipo` | — | — |
| `str` | `文字列` | `字符串` | `문자열` | `texto` | `texte` | `texto` |
| `num` | `数値` | `数字` | `숫자` | `número` | `nombre` | `número` |
| `unit` | `単位` | `单位` | `단위` | `unidad` | `unité` | `unidade` |
| `value` | `値` | `数值` | `값` | `valor` | `valeur` | `valor` |
| `approx` | `近似` | `近似` | `근사` | `aproximado` | `approché` | `aproximado` |
| `exact` | `正確` | `精确` | `정확` | `exacto` | `exact` | `exato` |
| `abs` | `絶対値` | `绝对值` | `절댓값` | `absoluto` | `absolu` | `absoluto` |
| `round` | `四捨五入` | `四舍五入` | `반올림` | `redondear` | `arrondir` | `arredondar` |
| `floor` | `切り捨て` | `向下取整` | `내림` | `piso` | `plancher` | `piso` |
| `ceil` | `切り上げ` | `向上取整` | `올림` | `techo` | `plafond` | `teto` |
| `sqrt` | `平方根` | `平方根` | `제곱근` | `raiz` | `racine` | `raiz` |
| `sin` | — | — | — | `sen` | — | `sen` |
| `cos` | — | — | — | — | — | — |
| `tan` | — | — | — | — | — | — |
| `asin` | — | — | — | — | — | — |
| `acos` | — | — | — | — | — | — |
| `atan` | — | — | — | — | — | — |
| `atan2` | — | — | — | — | — | — |
| `degrees` | `角度` | `角度` | `각도` | `grados` | `degrés` | `graus` |
| `radians` | `ラジアン` | `弧度` | `라디안` | `radianes` | — | `radianos` |
| `log` | `対数` | `对数` | `로그` | — | — | — |
| `exp` | — | — | — | — | — | — |
| `gcd` | `最大公約数` | `最大公约数` | `최대공약수` | `mcd` | `pgcd` | `mdc` |
| `lcm` | `最小公倍数` | `最小公倍数` | `최소공배수` | `mcm` | `ppcm` | `mmc` |
| `factorial` | `階乗` | `阶乘` | `계승` | — | `factorielle` | `fatorial` |
| `hex` | — | — | — | — | — | — |
| `bin` | — | — | — | — | — | — |
| `oct` | — | — | — | — | — | — |
| `bit_and` | — | — | — | — | — | — |
| `bit_or` | — | — | — | — | — | — |
| `bit_xor` | — | — | — | — | — | — |
| `bit_not` | — | — | — | — | — | — |
| `shift_left` | — | — | — | — | — | — |
| `shift_right` | — | — | — | — | — | — |
| `format` | `書式` | `格式化` | `서식` | `formato` | `formater` | `formatar` |
| `random` | `乱数` | `随机` | `난수` | `aleatorio` | `aléatoire` | `aleatório` |
| `random_int` | `整数乱数` | `随机整数` | `정수난수` | `entero_aleatorio` | `entier_aléatoire` | `inteiro_aleatório` |
| `choice` | `選ぶ` | `选择` | `고르기` | `elegir` | `choisir` | `escolher` |
| `shuffle` | `混ぜる` | `打乱` | `섞기` | `barajar` | `mélanger` | `embaralhar` |
| `push` | `追加` | `添加` | `추가` | `agregar` | `ajouter` | `adicionar` |
| `pop` | `取り出す` | `弹出` | `꺼내기` | `sacar` | `retirer` | `retirar` |
| `insert` | `挿入` | `插入` | `삽입` | `insertar` | `insérer` | `inserir` |
| `remove` | `削除` | `删除` | `삭제` | `eliminar` | `supprimer` | `remover` |
| `sort` | `並べ替え` | `排序` | `정렬` | `ordenar` | `trier` | `ordenar` |
| `sorted` | `並べ替えた` | `已排序` | `정렬된` | `ordenado` | `trié` | `ordenado` |
| `reverse` | `逆順` | `反转` | `뒤집기` | `invertir` | `inverser` | `inverter` |
| `map` | `変換` | `映射` | `변환하기` | `mapear` | `transformer` | `mapear` |
| `filter` | `絞り込み` | `过滤` | `거르기` | `filtrar` | `filtrer` | `filtrar` |
| `reduce` | `畳み込み` | `归约` | `줄이기` | `reducir` | `réduire` | `reduzir` |
| `sum` | `合計` | `求和` | `합계` | `suma` | `somme` | `soma` |
| `avg` | `平均` | `平均值` | `평균` | `promedio` | `moyenne` | `média` |
| `median` | `中央値` | `中位数` | `중앙값` | `mediana` | `médiane` | `mediana` |
| `min` | `最小` | `最小值` | `최소` | `mínimo` | `minimum` | `mínimo` |
| `max` | `最大` | `最大值` | `최대` | `máximo` | `maximum` | `máximo` |
| `count` | `数える` | `计数` | `세기` | `contar` | `compter` | `contar` |
| `any` | `どれか` | `任一` | `하나라도` | `alguno` | — | `algum` |
| `all` | `すべて` | `全部` | `모두` | `todos` | `tous` | `todos` |
| `first` | `最初` | `第一个` | `첫째` | `primero` | `premier` | `primeiro` |
| `last` | `最後` | `最后一个` | `마지막` | `último` | `dernier` | `último` |
| `contains` | `含む` | `包含` | `포함` | `contiene` | `contient` | `contém` |
| `index_of` | `位置` | `位置` | `위치` | `posición` | `position` | `posição` |
| `unique` | `重複なし` | `去重` | `중복제거` | `únicos` | `uniques` | `únicos` |
| `group` | `グループ分け` | `分组` | `묶기` | `agrupar` | `grouper` | `agrupar` |
| `copy` | `複製` | `复制` | `복사` | `copiar` | `copier` | `copiar` |
| `union` | `和集合` | `并集` | `합집합` | `unión` | — | `união` |
| `intersection` | `共通部分` | `交集` | `교집합` | `intersección` | — | `interseção` |
| `difference` | `差集合` | `差集` | `차집합` | `diferencia` | `différence` | `diferença` |
| `zip` | `組にする` | `配对` | `짝짓기` | `emparejar` | `apparier` | `emparelhar` |
| `steps` | `刻み` | `步进` | `간격` | `pasos` | `pas` | `passos` |
| `keys` | `キー一覧` | `键` | `키목록` | `claves` | `clés` | `chaves` |
| `values` | `値一覧` | `值列表` | `값목록` | `valores` | `valeurs` | `valores` |
| `has` | `持つ` | `拥有` | `가짐` | `tiene` | `possède` | `possui` |
| `get` | `取得` | `获取` | `가져오기값` | `obtener` | `obtenir` | `obter` |
| `upper` | `大文字` | `大写` | `대문자` | `mayúsculas` | `majuscules` | `maiúsculas` |
| `lower` | `小文字` | `小写` | `소문자` | `minúsculas` | `minuscules` | `minúsculas` |
| `align` | `そろえる` | `对齐` | `줄맞춤` | `alinear` | `aligner` | `alinhar` |
| `trim` | `空白除去` | `去空白` | `공백제거` | `recortar` | `rogner` | `aparar` |
| `normalize` | `正規化` | `规范化` | `정규화` | `normalizar` | `normaliser` | `normalizar` |
| `split` | `分割` | `分割` | `나누기` | `dividir` | `découper` | `dividir` |
| `split_lines` | `行分割` | `分行` | `줄나누기` | — | — | — |
| `join` | `結合` | `连接` | `합치기` | `unir` | `joindre` | `juntar` |
| `replace` | `置換` | `替换` | `바꾸기` | `reemplazar` | `remplacer` | `substituir` |
| `starts_with` | `で始まる` | `开头是` | `시작` | `empieza` | `commence` | `começa` |
| `ends_with` | `で終わる` | `结尾是` | `끝남` | `termina` | `finit` | `termina_com` |
| `chars` | `文字一覧` | `字符列表` | `글자목록` | `caracteres` | `caractères` | `caracteres` |
| `code_point` | `文字コード` | `码点` | `코드값` | `código_de` | `code_de` | `código_de` |
| `from_code_point` | `コードの文字` | `码点字符` | `코드문자` | `carácter_de` | `caractère_de` | `caractere_de` |
| `now` | `現在時刻` | `现在` | `지금` | `ahora` | `maintenant` | `agora` |
| `today` | `今日` | `今天` | `오늘` | `hoy` | `aujourdhui` | `hoje` |
| `date` | `日付` | `日期` | `날짜` | `fecha` | — | `data` |
| `years_between` | `経過年数` | `相隔年数` | `경과연수` | `años_entre` | `années_entre` | `anos_entre` |
| `months_between` | `経過月数` | `相隔月数` | `경과월수` | `meses_entre` | `mois_entre` | — |
| `time` | `時刻` | `时刻` | `시각` | `hora` | `heure` | — |
| `json_parse` | `JSON読込` | `解析JSON` | `JSON읽기` | — | — | — |
| `json_text` | `JSON文字列` | `JSON文本` | `JSON문자열` | — | — | — |
| `read_text` | `ファイル読込` | `读取文件` | `파일읽기` | `leer_archivo` | `lire_fichier` | `ler_arquivo` |
| `read_lines` | `行読込` | `读取行` | `줄읽기` | `leer_lineas` | `lire_lignes` | `ler_linhas` |
| `read_csv` | `CSV読込` | `读取CSV` | `CSV읽기` | `leer_csv` | `lire_csv` | `ler_csv` |
| `read_bytes` | `バイト読込` | `读取字节` | `바이트읽기` | `leer_bytes` | `lire_octets` | `ler_bytes` |
| `write_text` | `ファイル書込` | `写入文件` | `파일쓰기` | `escribir_archivo` | `écrire_fichier` | `escrever_arquivo` |
| `append_text` | `ファイル追記` | `追加文件` | `파일추가` | `añadir_archivo` | `ajouter_fichier` | `anexar_arquivo` |
| `write_bytes` | `バイト書込` | `写入字节` | `바이트쓰기` | `escribir_bytes` | `écrire_octets` | `escrever_bytes` |
| `write_csv` | `CSV書込` | `写入CSV` | `CSV쓰기` | `escribir_csv` | `écrire_csv` | `escrever_csv` |
| `file_exists` | `ファイルがある` | `文件存在` | `파일있음` | `existe_archivo` | `fichier_existe` | `arquivo_existe` |
| `list_files` | `ファイル一覧` | `文件列表` | `파일목록` | `listar_archivos` | `lister_fichiers` | `listar_arquivos` |
| `env` | `環境変数` | `环境变量` | `환경변수` | — | — | — |

— の欄は英語の名前を使います。/ Where a cell shows —, use the English name.

## ほかの言い方 / Other words

関数を呼ぶときは、上の名前のほかに次の言い方も使えます（自分で同じ名前を定義していなければ）。動詞の形（`表示する`、`表示して`、`見せて`、`출력하세요`、`imprime`）も、`「こんにちは」を表示する` のような助詞を使った文も読めます。いつもの書き方に直した版は `osumium fix ファイル --standard` で見られます。

When calling a function, these words work too (unless the program defines the same name). Verb forms (`表示する`, `表示して`, `출력하세요`, `imprime`) and sentences with particles (`「こんにちは」を表示する`) are read as well. `osumium fix FILE --standard` shows the program written the usual way.

| 関数 / Function | ほかの言い方 / Other words |
|---|---|
| `print` | `show`, `display`, `say`, `echo`, `puts`, `println`, `output`, `writeln`, `write_line`, `見せる`, `出力`, `書き出す`, `プリント`, `言う`, `显示`, `顯示`, `输出`, `輸出`, `展示`, `보여주기`, `보이기`, `표시`, `인쇄`, `말하기`, `muestra`, `muestre`, `enseñar`, `escribir`, `montrer`, `imprimer`, `écrire`, `ecrire`, `exibir`, `exiba`, `escrever` |
| `table` | `一覧`, `一覧表`, `tabulate`, `print_table`, `show_table` |
| `input` | `ask`, `prompt`, `read_line`, `readline`, `gets`, `聞く`, `尋ねる`, `受け取る`, `询问`, `詢問`, `读入`, `讀入`, `묻기`, `질문`, `입력받기`, `preguntar`, `pedir`, `demander`, `perguntar` |
| `exit` | `quit` |
| `sleep` | `wait`, `pause`, `待機` |
| `len` | `length`, `size`, `strlen`, `COUNTA`, `件数`, `個数`, `人数`, `要素数`, `文字数`, `大きさ`, `サイズ`, `長度`, `大小`, `个数`, `個數`, `크기`, `개수`, `tamaño`, `largo`, `taille`, `comprimento` |
| `type` | `typeof`, `type_of` |
| `str` | `string`, `to_string`, `toString`, `isoformat`, `toISOString` |
| `num` | `number`, `to_number`, `parse_number`, `float`, `parse_float`, `parseFloat`, `Number` |
| `approx` | `近似値`, `およその値` |
| `round` | `丸める` |
| `format` | `strftime` |
| `random` | `rand`, `ランダム`, `랜덤` |
| `push` | `append`, `add`, `push_back`, `加える`, `付け加える`, `付け足す`, `加入`, `附加`, `넣기`, `붙이기`, `añadir`, `anadir`, `rajouter`, `acrescentar`, `anexar` |
| `remove` | `delete`, `erase`, `消す`, `取り除く`, `除く`, `移除`, `去掉`, `刪除`, `제거`, `지우기`, `quitar`, `borrar`, `enlever`, `effacer`, `excluir`, `apagar` |
| `sort` | `並び替え`, `並べる`, `ソート`, `整列`, `排列`, `ordonner`, `classer`, `classificar` |
| `filter` | `抽出`, `抽出する`, `筛选出` |
| `sorted` | `sort_by`, `sort_values`, `order_by`, `sortBy`, `orderBy` |
| `reverse` | `reversed` |
| `sum` | `total`, `総和`, `総計`, `総額`, `小計`, `合算`, `总和`, `總和`, `合计`, `총합`, `sumar`, `additionner`, `somar` |
| `avg` | `average`, `mean`, `平均値`, `평균값`, `media` |
| `median` | `中位數`, `mediane` |
| `min` | `最小値`, `최솟값` |
| `max` | `最大値`, `최댓값` |
| `any` | `some` |
| `all` | `every` |
| `json_parse` | `from_json`, `parse_json`, `fromJSON` |
| `json_text` | `to_json`, `toJSON` |
| `unique` | `distinct`, `重複削除`, `重複を除く`, `ユニーク` |
| `group` | `group_by`, `groupBy`, `groupby`, `グループ化`, `分類`, `分組`, `그룹화` |
| `copy` | `clone`, `duplicate`, `コピー`, `複写`, `複制` |
| `steps` | `步進` |
| `contains` | `includes` |
| `index_of` | `index`, `indexOf` |
| `has` | `has_key`, `hasKey`, `contains_key`, `containsKey` |
| `upper` | `uppercase`, `upcase`, `to_upper`, `toUpperCase` |
| `lower` | `lowercase`, `downcase`, `to_lower`, `toLowerCase` |
| `align` | `ljust`, `pad_right`, `padEnd`, `揃える`, `桁揃え`, `對齊` |
| `trim` | `strip` |
| `split_lines` | `splitlines` |
| `replace` | `replace_all`, `replaceAll`, `substitute`, `置き換え`, `置き換える` |
| `starts_with` | `startswith`, `startsWith`, `始まる`, `から始まる` |
| `ends_with` | `endswith`, `endsWith`, `終わる` |
| `code_point` | `ord`, `codePointAt`, `char_code`, `charCodeAt` |
| `from_code_point` | `chr`, `fromCodePoint`, `fromCharCode` |
| `now` | `current_time`, `今`, `現在`, `现在时间`, `当前时间`, `현재` |
| `today` | `current_date`, `本日`, `当日`, `當日` |
| `date` | `to_date`, `parse_date`, `日付にする`, `转为日期`, `a_fecha`, `en_date`, `para_data` |
| `years_between` | `age`, `年齢`, `満年齢`, `满年`, `年龄`, `나이`, `edad`, `âge`, `idade` |
| `months_between` | `月数` |
| `time` | `to_time`, `parse_time`, `時分`, `时间`, `horário`, `horario` |
| `read_text` | `read_file`, `readFile`, `読む` |
| `write_text` | `write_file`, `writeFile`, `書き込む` |
| `append_text` | `追記` |
