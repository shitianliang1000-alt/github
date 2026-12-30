# How people write who know another programming language, Python, JavaScript or
# C say, and what they write in Osumium. When a program has a mistake, this looks
# whether it is such a habit, so that the hint can show the right way, and
# `osumium fix` can mend it. An AI that has never seen Osumium writes like that too.

import "languages"
import "lexer"
import "messages"
import "names"
import "natural"
import "rewrite"

# Words that start a statement elsewhere, with the keyword for them. Two
# keywords stand one after the other: elif is else if.
let STATEMENTS = [
  ["fn", "def func fun sub defun procedure"],
  ["else if", "elif elsif elseif elseIf elsIf"],
  ["throw", "raise"], ["expect", "assert"], ["catch", "except rescue"],
  ["match", "switch"], ["for", "foreach"], ["repeat", "loop"],
  ["else", "otherwise 違えば そうでなければ さもなければ それ以外なら 他 その他"]
]
# Words before a function elsewhere, which Osumium does not have.
let BEFORE_FUNCTIONS = [
  "async", "export", "public", "private", "protected", "static", "pub", "override", "inline"
]
# Words that stand for a value elsewhere.
let VALUES = [
  ["nil", "None none Null NULL Nil NIL undefined nullptr 無し 無い ない"],
  ["true", "True TRUE"], ["false", "False FALSE"]
]
# Words before the name of a new variable. In Osumium x = 1 is enough.
let DECLARES = split(
  "const val auto int integer Integer float double number string String str char bool boolean long " +
  "final local my dim Dim set Set mut declare static", " "
)
# Functions that belong to something else elsewhere.
let PATHS = [
  ["print", "console.log console.info console.warn console.error System.out.println " +
    "System.out.print Console.WriteLine Console.Write fmt.Println fmt.Print"],
  ["json_parse", "JSON.parse json.loads"], ["json_text", "JSON.stringify json.dumps"],
  ["table", "console.table tabulate.tabulate"], ["keys", "Object.keys"], ["values", "Object.values"],
  ["random", "Math.random random.random"], ["random_int", "random.randint"],
  ["choice", "random.choice"], ["shuffle", "random.shuffle"],
  ["today", "date.today datetime.date.today datetime.today"],
  ["date", "datetime.strptime datetime.datetime.strptime date.fromisoformat datetime.fromisoformat " +
    "datetime.date.fromisoformat datetime.date pd.to_datetime Date.parse LocalDate.of LocalDate.parse"],
  ["now", "datetime.now datetime.datetime.now Date.now"],
  ["sleep", "time.sleep"], ["exit", "sys.exit process.exit"],
  ["avg", "statistics.mean np.mean"], ["read_csv", "pandas.read_csv pd.read_csv"],
  ["file_exists", "os.path.exists fs.existsSync"], ["read_text", "fs.readFileSync"],
  ["write_text", "fs.writeFileSync"], ["append_text", "fs.appendFileSync"],
  ["list_files", "os.listdir fs.readdirSync"]
]
# Names of range(1, 11), which leaves out its end in Python.
let RANGES = ["range", "xrange", "arange", "範囲", "范围", "범위", "rango", "intervalle", "intervalo"]
# What makes whole numbers, of texts and of other numbers.
let WHOLE = ["int", "Integer", "parseInt", "to_i"]
# What would need the network.
let NETWORK = split(
  "fetch requests urllib urlopen axios http https XMLHttpRequest curl wget download WEBSERVICE IMPORTDATA IMPORTXML", " "
)
# What has the functions for numbers elsewhere. In Osumium they stand alone.
let NUMBERS = ["math", "Math"]
# Modules that programs import elsewhere for what is always there in Osumium.
let MODULES = split(
  "math random sys os re csv json time datetime decimal fractions statistics string collections " +
  "itertools functools typing pathlib numpy pandas fs path Math java std tabulate", " "
)
# Functions and methods that Osumium has not, with a program that does the same.
let EXAMPLES = [
  ["for i, x in xs \{ print(i, x) \}", "enumerate each_with_index"],
  ["for key, value in m \{ print(key, value) \}", "items entries iteritems"],
  ["for x in xs \{ print(x) \}", "forEach each"],
  ["read_text(\"notes.txt\")", "open fopen"],
  ["format(x, 2)", "toFixed toLocaleString sprintf"],
  ["table(rows)", "PrettyTable DataFrame"],
  ["sum(filter(rows, row => row.shop == \"A\").price)", "SUMIF SUMIFS SOMASE SOMASES"],
  ["count(rows, row => row.shop == \"A\")", "COUNTIF COUNTIFS"],
  ["avg(filter(rows, row => row.shop == \"A\").price)", "AVERAGEIF AVERAGEIFS"],
  ["sum(rows, row => row.price * row.count)", "SUMPRODUCT SOMMEPROD SUMAPRODUCTO SOMARPRODUTO"],
  ["first(filter(rows, row => row.item == \"tea\")).price", "VLOOKUP HLOOKUP XLOOKUP LOOKUP BUSCARV BUSCARX RECHERCHEV RECHERCHEX PROCV PROCX"],
  ["group(rows, row => row.shop, rows => sum(rows.price))", "PIVOTTABLE PivotTable pivot_table pivot GROUPBY PIVOTBY defaultdict 集計 クロス集計 ピボットテーブル 汇总 집계"],
  ["group(xs, x => x, len)", "value_counts"], ["for key, value in m \{ print(key, value) \}", "items iteritems entries"],
  ["if x > 3 then \"big\" else \"small\"", "IF SI SE"],
  ["match x \{ 1 => \"one\"; else => \"more\" \}", "IFS SWITCH CHOOSE"],
  ["try \{ print(1 / x) \} catch e \{ print(e) \}", "IFERROR SIERREUR SI.ERROR SEERRO"],
  ["index_of(xs, x)", "MATCH EQUIV COINCIDIR CORRESP"],
  ["ceil(x, -1)", "CEILING MROUND"], ["ceil(x)", "ROUNDUP roundUp round_up"], ["floor(x)", "ROUNDDOWN TRUNC trunc INT INTEGER"],
  ["sorted(xs, \"desc\")[1]", "LARGE"], ["sorted(xs)[1]", "SMALL"],
  ["index_of(sorted(xs, \"desc\"), x)", "RANK rank 順位 名次 순위"],
  ["sorted(rows, row => row.price)", "SORTBY"], ["sorted(xs, \"desc\")", "降順 大きい順 多い順 高い順 新しい順 降序 내림차순"],
  ["sorted(xs)", "昇順 小さい順 少ない順 安い順 古い順 升序 오름차순"],
  ["first(keys(sorted(group(xs, x => x, len), n => n, \"desc\")))", "mode MODE 最頻値 众数 최빈값 moda"],
  ["reduce(xs, (a, b) => a * b)", "product PRODUCT prod 総乗"],
  ["date(day.year, day.month, 1) + 1 month - 1 day", "EOMONTH 月末 月末日 月の最終日 月底 월말 end_of_month"],
  ["day + 1 month", "翌月 来月 次の月 下个月 다음달 next_month"], ["day - 1 month", "前月 先月 上个月 지난달 last_month"],
  ["end - start", "日数 期間 天数 日数の差 일수"],
  ["join([\"a\", \"b\"], \", \")", "TEXTJOIN"], ["\"\{a\}\{b\}\"", "CONCATENATE CONCAT"],
  ["\"abc\"[1..2]", "LEFT RIGHT MID"], ["index_of(text, \"a\")", "FIND SEARCH"],
  ["x > 0 and x < 10", "AND"], ["x < 0 or x > 10", "OR"], ["not (x > 3)", "NOT"], ["7 mod 3", "MOD"],
  ["log(x)", "ln LN"], ["log(x, 10)", "log10 LOG10 LOG"], ["log(x, 2)", "log2 LOG2"],
  ["atan2(y, x)", "ATAN2"],
  ["x / total -> %", "割合 比率 構成比 百分率 占比 비율 porcentaje pourcentage percentage"],
  ["for x in xs \{ total += x; print(total) \}", "cumsum accumulate 累計 累積 累计 누계"],
  ["filter(rows, row => contains(row.item, \"tea\"))", "検索 検索する 查找 搜索 검색 search lookup"],
  ["write_text(\"notes.txt\", \"hello\")", "保存 保存する 書き込み 書き込む ファイル保存 写入 저장 save"],
  ["read_text(\"notes.txt\")", "読み込み 読み込む 読込 读取 읽기 load"],
  ["random_int(1, 6)", "randint randrange RANDBETWEEN randInt"], ["random() * 10", "uniform"],
  ["first(shuffle(xs), 3)", "sample"], ["flatten(xs)", "chain"],
  ["num(\"0.1\") + num(\"0.2\")", "Decimal Fraction BigDecimal Rational"],
  ["get(m, \"name\", 0)", "getattr"], ["has(m, \"name\")", "hasattr hasOwnProperty"], ["x != 0", "bool Boolean"],
  ["floor(7 / 2)", "divmod"], ["input(\"OK? \") == \"y\"", "confirm"], ["print(\"hello\")", "alert"],
  ["sleep(1 s)", "setTimeout setInterval"],
  ["normalize(text)", "半角 全角 半角変換 全角変換 半角化 全角化 zen_to_han zenkaku_to_hankaku to_half_width NFKC nfkc"],
  ["json_parse(read_text(\"data.json\"))", "read_json load_json readJSON loadJSON json.load"],
  ["write_text(\"data.json\", json_text(x))", "write_json save_json writeJSON saveJSON json.dump"],
  ["xs[2..3]", "slice substring substr"],
  ["xs + ys", "concat extend addAll"],
  ["len(xs) == 0", "isEmpty is_empty isempty"],
  ["first(filter(xs, x => x > 3))", "find findIndex"],
  ["pop(xs, 1)", "shift popleft"], ["insert(xs, 1, x)", "unshift appendleft"],
  ["type(x) == \"number\"", "isinstance instanceof isNumber is_numeric isnumeric isdigit"],
  ["print(\"x = \{x\}\")", "printf fprintf"], ["remove(m, \"name\")", "del"],
  ["x ^ 2", "pow"], ["\{\}", "dict"], ["type(x)", "typeof typeOf getClass"],
  ["a == b", "equals equalsIgnoreCase isEqual"],
  ["format(day, \"yyyy/mm/dd\")", "toLocaleDateString formatDate format_date"],
  ["day + 30 days", "timedelta addDays plusDays add_days"],
  ["day + 1 month", "relativedelta addMonths plusMonths add_months edate EDATE"],
  ["end - start", "days_between daysBetween datediff datedif DATEDIF diff_days dateDiff"],
  ["day.year", "year getFullYear YEAR 年"], ["day.month", "month getMonth MONTH 月"],
  ["day.day", "getDate"], ["day.weekday", "weekday getDay isoweekday WEEKDAY day_of_week 曜日"],
  ["str(day)", "toDateString"], ["value(end - start)", "days total_seconds getTime"]
]
# d.getFullYear() is d.year. The months of getMonth() and the days of the week
# are counted in another way elsewhere, so those are only explained.
let AS_FIELD = {getFullYear: "year", getDate: "day"}
# Words before a condition, or a value, that Osumium has not.
let BEFORE = [
  ["if not (x > 3) \{ print(x) \}", "unless"], ["while not (x > 3) \{ x += 1 \}", "until"]
]
# The names of arguments elsewhere that stand alone in Osumium: sorted(xs, x => x.age).
let UNNAMED = ["key", "by", "default", "ndigits", "digits", "initial", "initializer", "indent"]
# What sorted(xs, reverse=True) is called in other languages.
let REVERSE = [
  "reverse", "reversed", "descending", "desc", "逆順", "降順", "逆", "倒序", "降序", "逆序", "내림차순", "역순",
  "거꾸로", "descendente", "inverso", "invertido", "décroissant", "inverse", "decrescente"
]
# The words for the smallest first, and those for the largest first that are
# not in REVERSE.
let ORDERS = [
  "asc", "ascending", "昇順", "小さい順", "升序", "오름차순", "ascendente", "croissant", "crescente",
  "大きい順", "decroissant"
]
# What read_csv and write_csv need not be told: Osumium finds the encoding, the
# sign between the cells and dates by itself, and writes no numbers of rows.
let KNOWN_OF_CSV = {
  read_csv: split(
    "sep delimiter separator thousands encoding encoding_errors engine parse_dates quotechar low_memory " +
    "skipinitialspace newline infer_datetime_format 区切り 区切り文字 文字コード", " "
  ),
  write_csv: split("index index_label encoding quoting newline lineterminator line_terminator 文字コード", " ")
}
# The largest first, for sorted.
let DOWN = {ja: "降順", zh: "降序", ko: "내림차순", es: "descendente", fr: "décroissant", pt: "decrescente"}

let ENDS = ["\}", ")", "]"]
let STARTS = ["\{", "(", "["]

tables = nil

# {word: what stands for it} for a list like STATEMENTS.
fn by_word(entries) {
  found = {}
  for entry in entries {
    for word in split(entry[2], " ") {
      found[word] = entry[1]
    }
  }
  return found
}

fn known() {
  if tables == nil {
    tables = {
      statements: by_word(STATEMENTS), values: by_word(VALUES), paths: by_word(PATHS),
      examples: by_word(EXAMPLES), before: by_word(BEFORE)
    }
  }
  return tables
}

# A keyword, or two, in the words of the program.
fn spelled(words) {
  return join(map(split(words, " "), languages.spelled), " ")
}

# The keyword that a word stands for which starts a statement, or nil.
fn statement_for(word) {
  if has(known().statements, word) {
    return known().statements[word]
  }
  # If, on a phone that starts each line with a capital.
  small = lower(word)
  if small != word and languages.keyword_in(small, languages.NOW.writer) in
      ["if", "else", "for", "while", "repeat", "return", "fn", "match", "test", "try", "needs"] {
    return languages.keyword_in(small, languages.NOW.writer)
  }
  return nil
}

# A short program in the words of the program at hand.
fn example(code) {
  found = rewrite.translate(code, languages.NOW.writer, file => nil, "")
  if found.text == nil {
    return code
  }
  return trim(split(found.text, "\n")[-1])
}

fn written_so(text) {
  return messages.say("in Osumium this is written: \{\}", [text])
}

fn meant(text) {
  return messages.say("did you mean '\{\}'?", [text])
}

# ------------------------------------------------------ names nobody defined

# What to write for a name that the program never defines, or nil:
# {hint, text}, where `text` can take the place of the name, or is nil.
# `is_called` tells whether something follows that the name is called with.
fn for_name(word, is_called) {
  text = nil
  if has(known().values, word) {
    text = spelled(known().values[word])
  } else if is_called and statement_for(word) != nil {
    text = spelled(statement_for(word))
  }
  if text != nil {
    return {hint: meant(text), text: text}
  }
  if word == "pass" and not is_called or word == "new" {
    return {hint: messages.say("leave '\{\}' out", [word]), text: ""}
  }
  if has(known().before, word) {
    return {hint: written_so(example(known().before[word])), text: nil}
  }
  if word in WHOLE and not is_called {
    # map(xs, int)
    return {hint: written_so(languages.named("num")), text: languages.named("num")}
  }
  if word in NETWORK {
    return {
      hint: messages.say("a program in Osumium cannot reach the network: save the data in a file, and read that"), text: nil
    }
  }
  if not is_called {
    # Not "did you mean cos?" for os.
    if word in MODULES {
      return {hint: nil, text: nil}
    }
    return nil
  }
  if word in WHOLE {
    return {
      hint: messages.say(
        "\{\} makes a number of a text; \{\} leaves out what comes after the point",
        [languages.named("num") + "(\"3.7\")", languages.named("floor") + "(3.7)"]),
      text: nil
    }
  }
  if has(known().examples, word) {
    return {hint: written_so(example(known().examples[word])), text: nil}
  }
  return nil
}

# Where a word is that can be left out: with its line, if it stands alone there.
fn whole_line(src, start, end) {
  first = start
  while first > 0 and src[first] == " " {
    first -= 1
  }
  last = end
  while last < len(src) and src[last + 1] == " " {
    last += 1
  }
  if (first == 0 or src[first] == "\n") and last < len(src) and src[last + 1] == "\n" {
    return change(first, last + 1, "")
  }
  if start == first {
    return change(start, last, "")
  }
  return change(start, end, "")
}

# What to write for console.log and Math.max, or nil: {text, hint}, where
# `text` is the name of a function.
fn for_path(path) {
  english = get(known().paths, path)
  if english == nil {
    parts = split(path, ".")
    if len(parts) == 2 and parts[1] in NUMBERS {
      if languages.is_constant(lower(parts[2])) {
        return {text: lower(parts[2]), hint: meant(lower(parts[2]))}
      }
      english = languages.canonical(parts[2])
    }
  }
  if english == nil {
    return nil
  }
  text = languages.named(english)
  return {text: text, hint: meant(text)}
}

# ----------------------------------------------------------------- mistakes

# What the mistake `m` of a program comes from, if it is a habit, or nil:
# {hint, fixes}. `toks` are the tokens of the program, or those before the
# mistake if there was one in reading them.
fn in_mistake(src, toks, m) {
  h = at_mistake(src, toks, m)
  if h.i == nil {
    found = in_letters(h)
    if found == nil {
      found = in_text(h)
    }
    return found
  }
  for look in [
    opened, main_block, blocks_with_colons, first_word, comment, long_text, module_named, declared, before_function,
    prefix, type_of, power, remainder, same, ternary_after, comprehension, unnamed, part_of_list, spread,
    loop_with_parts, tuple,
    time_span, by_name, types, maker, itself, method, base_class, step, loop_of_c, do_while, caught, several,
    pairs_taken, taken_apart, short_field, case_arm, block_after_then
  ] {
    found = look(h)
    if found != nil {
      return found
    }
  }
  return nil
}

# A mistake among the tokens: h.i is the one at which reading stopped, h.first
# the one that starts its statement.
fn at_mistake(src, toks, m) {
  h = {src: src, toks: toks, start: m.start, i: index_of(toks.starts, m.start), first: 1}
  if h.i != nil {
    h.first = line_start(h, h.i)
  }
  return h
}

fn found_so(text, fixes) {
  return {hint: written_so(text), fixes: fixes}
}

fn change(start, end, text) {
  return {start: start, end: end, text: text}
}

fn sign(h, k, what) {
  return k != nil and k >= 1 and k <= len(h.toks.kinds) and h.toks.kinds[k] == "op" and h.toks.vals[k] == what
}

fn name(h, k) {
  if k >= 1 and k <= len(h.toks.kinds) and h.toks.kinds[k] == "name" {
    return h.toks.vals[k]
  }
  return nil
}

fn keyword(h, k) {
  if k >= 1 and k <= len(h.toks.kinds) and h.toks.kinds[k] == "kw" {
    return h.toks.vals[k]
  }
  return nil
}

# Whether no space is between a token and the one before it.
fn joined(h, k) {
  return k > 1 and h.toks.starts[k] == h.toks.ends[k - 1]
}

# The program from token a to token b.
fn between(h, a, b) {
  if b < a {
    return ""
  }
  return h.src[h.toks.starts[a] + 1..h.toks.ends[b]]
}

fn is_line_end(h, k) {
  return k > len(h.toks.kinds) or h.toks.kinds[k] in ["nl", "eof"]
}

# The first token of the statement that token i is in.
fn line_start(h, i) {
  k = i
  while k > 1 and h.toks.kinds[k - 1] != "nl" and not sign(h, k - 1, "\{") and
      not sign(h, k - 1, "\}") {
    k -= 1
    if sign(h, k, ")") or sign(h, k, "]") {
      # What is in brackets is no statement of its own: [\{shop: "A"\}]
      open = opener(h, k)
      if open == nil {
        return k
      }
      k = open
    }
  }
  return k
}

# The last token of the line that token i is in.
fn line_end(h, i) {
  k = i
  while not is_line_end(h, k + 1) {
    k += 1
  }
  return k
}

# The ( [ or { that token i is in, or nil.
fn opener(h, i) {
  depth = 0
  k = i - 1
  while k >= 1 {
    if h.toks.kinds[k] == "op" {
      if h.toks.vals[k] in ENDS {
        depth += 1
      } else if h.toks.vals[k] in STARTS {
        if depth == 0 {
          return k
        }
        depth -= 1
      }
    }
    k -= 1
  }
  return nil
}

# The first token from k on that is one of these signs, a keyword `word`, or
# the end of the line, but for what is in brackets.
# Where the bracket at `open` is closed, or nil.
fn closer(h, open) {
  depth = 0
  for k in open..len(h.toks.kinds) {
    if h.toks.kinds[k] == "op" {
      if h.toks.vals[k] in STARTS {
        depth += 1
      } else if h.toks.vals[k] in ENDS {
        depth -= 1
        if depth == 0 {
          return k
        }
      }
    }
  }
  return nil
}

fn next_of(h, k, signs, word) {
  depth = 0
  while not is_line_end(h, k) or depth > 0 {
    if k > len(h.toks.kinds) {
      return k
    }
    if h.toks.kinds[k] == "op" {
      v = h.toks.vals[k]
      if depth == 0 and (v in signs or v in ENDS) {
        return k
      }
      if v in STARTS {
        depth += 1
      } else if v in ENDS {
        depth -= 1
      }
    } else if depth == 0 and word != nil and keyword(h, k) == word {
      return k
    }
    k += 1
  }
  return k
}

# The first token of the value that ends before token i.
fn value_start(h, i) {
  depth = 0
  k = i - 1
  while k >= 1 {
    kind = h.toks.kinds[k]
    v = h.toks.vals[k]
    if kind == "nl" and depth == 0 or depth == 0 and keyword(h, k) == "return" {
      return k + 1
    }
    if kind == "op" {
      if v in ENDS {
        depth += 1
      } else if v in STARTS {
        if depth == 0 {
          return k + 1
        }
        depth -= 1
      } else if depth == 0 and v == "=" and joined(h, k) and
          (sign(h, k - 1, "==") or sign(h, k - 1, "!=")) {
        # x === 5 ? …
        k -= 1
      } else if depth == 0 and v in [",", "=", "=>", "+=", "-=", ":"] {
        return k + 1
      }
    }
    k -= 1
  }
  return 1
}

# ------------------------------------------- blocks that a colon starts

# if x > 3: with the lines of the block further in. Mends all of them.
fn blocks_with_colons(h) {
  if colon_of(h, h.first) == nil {
    return nil
  }
  p = lines_of(h)
  fixes = []
  # What each line gets after it: the ends of the blocks, the inner ones first.
  after = {}
  k = 1
  row = 1
  while k <= len(h.toks.kinds) {
    if is_line_end(h, k) or k > 1 and not is_line_end(h, k - 1) {
      k += 1
      continue
    }
    colon = colon_of(h, k)
    if colon != nil {
      while p.starts[row + 1] <= h.toks.starts[k] {
        row += 1
      }
      note_block(h, k, colon, p.lines, row, fixes, after)
    }
    k += 1
  }
  for row, text in after {
    end = p.starts[num(row) + 1] - 1
    push(fixes, change(end, end, text))
  }
  if len(fixes) == 0 {
    return nil
  }
  head = header(h, h.first, colon_of(h, h.first))
  return found_so(head + " \{ … \}", fixes)
}

# The colon after what starts a block at token k, or nil.
fn colon_of(h, k) {
  word = keyword(h, k)
  if name(h, k + 1) == "__name__" {
    return nil
  }
  if word == nil {
    if is_case(h, k) {
      if any(1..len(h.toks.kinds), j => keyword(h, j) == "break") {
        return nil
      }
    } else if name(h, k) == nil or statement_for(name(h, k)) == nil {
      return nil
    }
  } else if not (word in [
    "if", "else", "while", "for", "repeat", "fn", "try", "catch", "finally", "class", "match", "test"
  ]) {
    return nil
  }
  colon = next_of(h, k + 1, [":"], nil)
  if sign(h, colon, ":") {
    return colon
  }
  return nil
}

# The start of a block without its colon: def f(x) → fn f(x).
fn header(h, k, colon) {
  word = name(h, k)
  if word == nil {
    return between(h, k, colon - 1)
  }
  if is_case(h, k) {
    value = between(h, k + 1, colon - 1)
    if value == "" or value == "_" {
      value = spelled("else")
    }
    return value + " =>"
  }
  if statement_for(word) == "catch" {
    return without_class(h, k, colon - 1)
  }
  return trim(spelled(statement_for(word)) + " " + between(h, k + 1, colon - 1))
}

# except ValueError as e → catch e
fn without_class(h, k, end) {
  text = languages.spelled("catch")
  if k < end and keyword(h, end - 1) == "as" {
    return text + " " + between(h, end, end)
  }
  return text
}

# case 1: and default:, as Python's match and JavaScript's switch have them.
fn is_case(h, k) {
  return name(h, k) == "case" or name(h, k) == "default" and sign(h, k + 1, ":")
}

# The lines of the program, and where each starts.
fn lines_of(h) {
  lines = split(h.src, "\n")
  starts = [0]
  for line in lines {
    push(starts, starts[-1] + len(line) + 1)
  }
  return {lines: lines, starts: starts}
}

fn row_of(p, at) {
  row = 1
  while row < len(p.lines) and p.starts[row + 1] <= at {
    row += 1
  }
  return row
}

# The last of the lines after `row` that are further in than `depth`.
fn last_inside(lines, row, depth) {
  last = row
  for r in row + 1..len(lines) {
    text = trim(lines[r])
    if text != "" and not starts_with(text, "#") {
      if indentation(lines[r]) <= depth {
        break
      }
      last = r
    }
  }
  return last
}

fn note_block(h, k, colon, lines, row, fixes, after) {
  t = h.toks
  if name(h, k) != nil {
    push(fixes, change(t.starts[k], t.ends[colon - 1], header(h, k, colon)))
  }
  push(fixes, change(t.ends[colon - 1], t.ends[colon], " \{"))
  if not is_line_end(h, colon + 1) {
    # if x > 3: print(x), perhaps with else: in the same line
    other = next_of(h, colon + 1, [], "else")
    if keyword(h, other) == "else" and sign(h, other + 1, ":") {
      push(fixes, change(t.ends[other - 1], t.ends[other - 1], " \}"))
      push(fixes, change(t.ends[other], t.ends[other + 1], " \{"))
    }
    push(fixes, change(t.ends[line_end(h, colon)], t.ends[line_end(h, colon)], " \}"))
    return nil
  }
  last = last_inside(lines, row, indentation(lines[row]))
  closing = "\n" + lines[row][1..len(lines[row]) - len(trim_left(lines[row]))] + "\}"
  # The blocks further in come later here, but end before this one.
  after[str(last)] = closing + get(after, str(last), "")
}

fn trim_left(line) {
  k = 1
  while k <= len(line) and line[k] in [" ", "\t", "　"] {
    k += 1
  }
  return line[k..len(line)]
}

fn indentation(line) {
  depth = 0
  for c in line {
    if c == "\t" {
      depth += 8
    } else if c == " " or c == "　" {
      depth += 1
    } else {
      return depth
    }
  }
  return depth
}

# --------------------------------------------------------- words and signs

# def f(x) { and elif x > 3 {, where the rest of the line is as in Osumium.
# if __name__ == "__main__": what is in it stands alone in Osumium.
fn main_block(h) {
  if keyword(h, h.first) != "if" or name(h, h.first + 1) != "__name__" {
    return nil
  }
  colon = next_of(h, h.first, [":"], nil)
  if not sign(h, colon, ":") {
    return nil
  }
  if not is_line_end(h, colon + 1) {
    return found_so(between(h, colon + 1, line_end(h, colon)),
      [change(h.toks.starts[h.first], h.toks.starts[colon + 1], "")])
  }
  p = lines_of(h)
  row = row_of(p, h.toks.starts[h.first])
  last = last_inside(p.lines, row, indentation(p.lines[row]))
  lines = filter(p.lines[row + 1..last], line => trim(line) != "")
  if len(lines) == 0 {
    return nil
  }
  before = blanks(p.lines[row])
  more = blanks(lines[1]) - before
  fixes = [change(p.starts[row], p.starts[row + 1], "")]
  for r in row + 1..last {
    if trim(p.lines[r]) != "" and blanks(p.lines[r]) >= before + more {
      push(fixes, change(p.starts[r] + before, p.starts[r] + before + more, ""))
    }
  }
  return found_so(trim(lines[1]), fixes)
}

# How many blanks a line starts with.
fn blanks(line) {
  return len(line) - len(trim_left(line))
}

# ------------------------------------------- files opened the way of Python

# with open("sales.csv") as f: and the lines in it. In Osumium a file is named by
# its path wherever it is used: f.read() is read_text("sales.csv").
fn opened(h) {
  k = h.first + 1
  if name(h, h.first) != "with" {
    return nil
  }
  if name(h, k) in ["io", "codecs"] and sign(h, k + 1, ".") {
    k += 2
  }
  close = next_of(h, k + 2, [], nil)
  if name(h, k) != "open" or not sign(h, k + 1, "(") or not sign(h, close, ")") or close == k + 2 {
    return nil
  }
  p = lines_of(h)
  file = {
    h: h, name: name(h, close + 2), path: nil, mode: nil, writes: [], rows: nil, reads_rows: false, p: p,
    without: [], fixes: []
  }
  for i, one in arguments_of(h, k + 2) {
    if i == 1 {
      file.path = one.text
    } else if i == 2 and one.name == nil or one.name == "mode" {
      file.mode = replace(one.text[2..len(one.text) - 1], "t", "")
    } else if not (one.name in ["encoding", "newline", "errors"]) {
      return nil
    }
  }
  if file.path == nil or file.name == nil or not (between(h, close + 1, close + 1) == "as") or
      not sign(h, close + 3, ":") or not is_line_end(h, close + 4) or
      not (file.mode in [nil, "r", "w", "x", "a"]) {
    return nil
  }
  row = row_of(p, h.toks.starts[h.first])
  last = last_inside(p.lines, row, indentation(p.lines[row]))
  if last == row {
    return nil
  }
  file.end = end_of_line(p, last)
  for t in close + 4..len(h.toks.kinds) {
    # The f of f"…" is not the file.
    if h.toks.starts[t] < file.end and name(h, t) == file.name and not sign(h, t - 1, ".") and
        not (joined(h, t + 1) and h.toks.kinds[t + 1] == "text") and not note_use(file, t) {
      return found_so(instead_of(file), [])
    }
  }
  before = blanks(p.lines[row])
  margin = p.lines[row][1..before]
  first = first_filled(p, row)
  more = blanks(p.lines[first]) - before
  begin = ""
  if file.mode in ["w", "x", "a"] {
    if file.mode != "a" and (len(file.writes) > 1 or any(file.writes, one =>
        blanks(p.lines[row_of(p, h.toks.starts[one.first])]) != before + more)) {
      # The first one of several begins the file, and the others go on with it.
      begin = margin + languages.named("write_text") + "(" + file.path + ", \"\")\n"
      file.mode = "a"
    }
    called = "write_text"
    if file.mode == "a" {
      called = "append_text"
    }
    for one in file.writes {
      push(file.fixes, change(h.toks.starts[one.first], h.toks.ends[one.last],
        languages.named(called) + "(" + file.path + ", " + one.text + ")"))
    }
  } else if len(file.writes) > 0 or file.rows != nil {
    return nil
  }
  push(file.fixes, change(p.starts[row], p.starts[row + 1], begin))
  for r in row + 1..last {
    if r in file.without {
      push(file.fixes, change(p.starts[r], p.starts[r + 1], ""))
    } else if trim(p.lines[r]) != "" and blanks(p.lines[r]) >= before + more {
      push(file.fixes, change(p.starts[r] + before, p.starts[r] + before + more, ""))
    }
  }
  if file.rows != nil {
    push(file.fixes, change(file.end, file.end,
      "\n" + margin + languages.named("write_csv") + "(" + file.path + ", " + file.rows + ")"))
  }
  if file.reads_rows {
    numbers_of_rows(h, close + 4, file.fixes)
  }
  return found_so(instead_of(file), file.fixes)
}

# What does something like the lines of the file, as an example.
fn instead_of(file) {
  if file.rows != nil {
    return languages.named("write_csv") + "(" + file.path + ", " + file.rows + ")"
  }
  if file.reads_rows {
    return "rows = " + languages.named("read_csv") + "(" + file.path + ")"
  }
  if file.mode in ["w", "x", "a"] {
    return example("write_text(\"notes.txt\", \"hello\")")
  }
  return "text = " + languages.named("read_text") + "(" + file.path + ")"
}

fn end_of_line(p, row) {
  return p.starts[row] + len(p.lines[row])
}

fn first_filled(p, row) {
  first = row + 1
  while trim(p.lines[first]) == "" or starts_with(trim(p.lines[first]), "#") {
    first += 1
  }
  return first
}

# The arguments from token k up to the closing bracket: {name, text, first, last}.
fn arguments_of(h, k) {
  found = []
  while k <= len(h.toks.kinds) and not sign(h, k, ")") {
    end = next_of(h, k, [","], nil)
    one = {name: nil, text: between(h, k, end - 1), first: k, last: end - 1}
    if name(h, k) != nil and (sign(h, k + 1, "=") or sign(h, k + 1, ":")) {
      one.name = name(h, k)
      one.first = k + 2
      one.text = between(h, k + 2, end - 1)
    }
    push(found, one)
    if not sign(h, end, ",") {
      return found
    }
    k = end + 1
  }
  return found
}

# What takes the place of the file at token t, or false where Osumium has nothing
# that does the same.
fn note_use(file, t) {
  h = file.h
  if sign(h, t + 1, ".") {
    if name(h, t + 2) == nil or not sign(h, t + 3, "(") {
      return false
    }
    given = arguments_of(h, t + 4)
    end = next_of(h, t + 4, [], nil)
    if len(given) == 0 and name(h, t + 2) in ["read", "readlines"] {
      called = "read_text"
      if name(h, t + 2) == "readlines" {
        called = "read_lines"
      }
      return note_change(file, t, end, languages.named(called) + "(" + file.path + ")")
    }
    if len(given) == 1 and name(h, t + 2) == "write" {
      push(file.writes, {first: t, last: end, text: given[1].text})
      return true
    }
    if len(given) == 1 and name(h, t + 2) == "writelines" {
      push(file.writes, {first: t, last: end, text: languages.named("join") + "(" + given[1].text + ", \"\")"})
      return true
    }
    return false
  }
  lines = languages.named("read_lines") + "(" + file.path + ")"
  if keyword(h, t - 1) == "in" {
    return note_change(file, t, t, lines)
  }
  open = opener(h, t)
  if open == nil or name(h, open - 1) == nil {
    return false
  }
  called = name(h, open - 1)
  first = open - 1
  end = next_of(h, open + 1, [], nil)
  if sign(h, first - 1, ".") and name(h, first - 2) in ["csv", "json"] {
    first -= 2
  }
  given = arguments_of(h, open + 1)
  others = filter(given, one => one.first != t)
  if called == "list" and len(others) == 0 {
    return note_change(file, first, end, lines)
  }
  if called == "load" and len(others) == 0 {
    return note_change(file, first, end,
      languages.named("json_parse") + "(" + languages.named("read_text") + "(" + file.path + "))")
  }
  if called == "dump" and len(given) > 1 and given[2].first == t {
    text = given[1].text
    for one in given[3..len(given)] {
      if one.name == "indent" {
        text += ", " + one.text
      } else if one.name != "ensure_ascii" {
        return false
      }
    }
    push(file.writes, {first: first, last: end, text: languages.named("json_text") + "(" + text + ")"})
    return true
  }
  if called in ["DictReader", "reader"] {
    file.reads_rows = true
    if called == "reader" or
        any(others, one => not (one.name in KNOWN_OF_CSV["read_csv"])) {
      # The rows of csv.reader are lists, and those of Osumium are maps.
      return false
    }
    if sign(h, first - 1, "(") and name(h, first - 2) == "list" and sign(h, end + 1, ")") {
      first -= 2
      end += 1
    }
    return note_change(file, first, end, languages.named("read_csv") + "(" + file.path + ")")
  }
  if called in ["writer", "DictWriter"] {
    return note_writer(file, first, end, others, called)
  }
  return false
}

fn note_change(file, first, last, text) {
  push(file.fixes, change(file.h.toks.starts[first], file.h.toks.ends[last], text))
  return true
}

# w = csv.writer(f), whose rows become a list that write_csv writes.
fn note_writer(file, first, end, others, called) {
  h = file.h
  for one in others {
    if one.name != nil and not (one.name in KNOWN_OF_CSV["write_csv"] + ["fieldnames"]) or
        one.name in [nil, "fieldnames"] and called == "writer" {
      return false
    }
  }
  if file.rows != nil or not sign(h, first - 1, "=") or name(h, first - 2) == nil or
      line_start(h, first) != first - 2 {
    return false
  }
  file.rows = name(h, first - 2)
  note_change(file, first, end, "[]")
  for t in end + 1..len(h.toks.kinds) {
    if h.toks.starts[t] < file.end and name(h, t) == file.rows {
      if not sign(h, t + 1, ".") or not sign(h, t + 3, "(") {
        return false
      }
      close = next_of(h, t + 4, [], nil)
      row = between(h, t + 4, close - 1)
      if name(h, t + 2) == "writerow" {
        note_change(file, t, close, languages.named("push") + "(" + file.rows + ", " + row + ")")
      } else if name(h, t + 2) == "writerows" {
        note_change(file, t, close, file.rows + " = " + file.rows + " + " + row)
      } else if name(h, t + 2) == "writeheader" and row_of(file.p, file.end) != row_of(file.p, h.toks.starts[t]) {
        # The keys of the first row are the names of the columns.
        push(file.without, row_of(file.p, h.toks.starts[t]))
      } else {
        return false
      }
    }
  }
  return true
}

# float(row["price"].replace(",", ".")) for the cells of rows: read_csv has made
# numbers of them, and num gives a number as it is.
fn numbers_of_rows(h, from, fixes) {
  for t in from..len(h.toks.kinds) {
    if name(h, t) in ["float", "Decimal", "num"] and sign(h, t + 1, "(") and name(h, t + 2) != nil and
        sign(h, t + 3, "[") and sign(h, t + 5, "]") {
      end = next_of(h, t + 2, [], nil)
      k = t + 6
      comma = ""
      while sign(h, k, ".") and name(h, k + 1) in ["replace", "strip"] and sign(h, k + 2, "(") {
        close = next_of(h, k + 3, [], nil)
        if between(h, k + 3, close - 1) in ["\",\", \".\"", "',', '.'"] {
          comma = ", \",\""
        }
        k = close + 1
      }
      if k == end and k > t + 6 {
        push(fixes, change(h.toks.starts[t], h.toks.ends[end],
          languages.named("num") + "(" + between(h, t + 2, t + 5) + comma + ")"))
      }
    }
  }
}

fn first_word(h) {
  word = name(h, h.first)
  if word == nil or has(names.defined_in(h.toks), word) {
    return nil
  }
  if word in ["case", "default"] {
    return found_so(example("match x \{ 1 => print(\"one\"); else => print(\"many\") \}"), [])
  }
  if word == "with" {
    return found_so(example("text = read_text(\"notes.txt\")"), [])
  }
  if statement_for(word) == nil {
    return nil
  }
  text = spelled(statement_for(word))
  end = h.first
  if statement_for(word) == "catch" {
    end = next_of(h, h.first + 1, ["\{", ":"], nil) - 1
    text = without_class(h, h.first, end)
  } else if statement_for(word) == "fn" and name(h, h.first + 1) == nil {
    return nil
  }
  return {hint: meant(text), fixes: [change(h.toks.starts[h.first], h.toks.ends[end], text)]}
}

# /* … */
fn comment(h) {
  k = h.i
  if sign(h, k, "*") {
    k -= 1
  }
  if not sign(h, k, "/") or not sign(h, k + 1, "*") or not joined(h, k + 1) {
    return nil
  }
  start = h.toks.starts[k]
  end = start + 3
  while end < len(h.src) and h.src[end..end + 1] != "*/" {
    end += 1
  }
  if end >= len(h.src) {
    return nil
  }
  lines = []
  for line in split(h.src[start + 3..end - 1], "\n") {
    line = trim(line)
    while starts_with(line, "*") {
      line = trim(line[2..len(line)])
    }
    if line != "" {
      push(lines, "# " + line)
    }
  }
  rest = trim(split(h.src[end + 2..len(h.src)] + "\n", "\n")[1])
  if len(lines) == 0 or rest != "" {
    return found_so("# …", [])
  }
  return found_so(lines[1], [change(start, end + 1, join(lines, "\n"))])
}

# Three quotes around a text of several lines, which describes a function if it
# stands alone.
fn long_text(h) {
  k = h.i
  if h.toks.kinds[k] != "text" or k < 2 or not joined(h, k) or h.toks.kinds[k - 1] != "text" or
      h.toks.ends[k - 1] - h.toks.starts[k - 1] != 2 {
    return nil
  }
  start = h.toks.starts[k - 1]
  quote = h.src[start + 1]
  end = start + 4
  while end + 2 <= len(h.src) and h.src[end..end + 2] != quote * 3 {
    end += 1
  }
  if end + 2 > len(h.src) {
    return nil
  }
  inner = trim(h.src[start + 4..end - 1])
  if k - 1 == h.first {
    lines = map(split(inner, "\n"), line => trim("# " + trim(line)))
    return found_so(lines[1], [change(start, end + 2, join(lines, "\n"))])
  }
  if contains(inner, quote) {
    return nil
  }
  return found_so(quote + split(inner, "\n")[1] + " …" + quote, [change(start, end + 2, quote + inner + quote)])
}

# const x = 1, int x = 5, let mut x = 3
fn declared(h) {
  k = h.first
  if keyword(h, k) in ["let", "var"] {
    k += 1
  }
  if name(h, k) == nil or not (name(h, k) in DECLARES) or name(h, k + 1) == nil or
      not sign(h, k + 2, "=") {
    return nil
  }
  text = between(h, h.first, k - 1) + " " + between(h, k + 1, line_end(h, k))
  return found_so(trim(text), [change(h.toks.starts[k], h.toks.starts[k + 1], "")])
}

# async function main() {
fn before_function(h) {
  if not (name(h, h.first) in BEFORE_FUNCTIONS) or keyword(h, h.first + 1) != "fn" {
    return nil
  }
  return {
    hint: messages.say("leave '\{\}' out", [name(h, h.first)]),
    fixes: [change(h.toks.starts[h.first], h.toks.starts[h.first + 1], "")]
  }
}

# f"…"
fn prefix(h) {
  if h.toks.kinds[h.i] != "text" or not joined(h, h.i) or
      not (name(h, h.i - 1) in ["f", "F", "r", "R", "b", "u", "fr", "rf"]) {
    return nil
  }
  return found_so(between(h, h.i, h.i), [change(h.toks.starts[h.i - 1], h.toks.starts[h.i], "")])
}

# 2 ** 3
# typeof x, and new Dog("Pochi")
fn type_of(h) {
  if name(h, h.i - 1) == "new" and name(h, h.i) != nil {
    if name(h, h.i) == "Date" and sign(h, h.i + 1, "(") and sign(h, h.i + 2, ")") {
      # The day it is now.
      text = languages.named("today") + "()"
      return found_so(text, [change(h.toks.starts[h.i - 1], h.toks.ends[h.i + 2], text)])
    }
    return {
      hint: messages.say("leave '\{\}' out", ["new"]),
      fixes: [change(h.toks.starts[h.i - 1], h.toks.starts[h.i], "")]
    }
  }
  if name(h, h.i - 1) != "typeof" or h.toks.kinds[h.i] in ["nl", "eof"] {
    return nil
  }
  end = h.i
  while joined(h, end + 1) and (sign(h, end + 1, "(") or sign(h, end + 1, "[") or sign(h, end + 1, ".") or
      sign(h, end, ".")) {
    if sign(h, end + 1, "(") or sign(h, end + 1, "[") {
      end = next_of(h, end + 2, [], nil)
    } else {
      end += 1
    }
  }
  text = languages.named("type") + "(" + between(h, h.i, end) + ")"
  return found_so(text, [change(h.toks.starts[h.i - 1], h.toks.ends[end], text)])
}

# [...xs, 3] and f(...xs)
fn spread(h) {
  if not sign(h, h.i, "..") or not sign(h, h.i + 1, ".") or not joined(h, h.i + 1) {
    return nil
  }
  open = opener(h, h.i)
  if sign(h, open, "(") {
    return {
      hint: messages.say("leave '\{\}' out", ["..."]),
      fixes: [change(h.toks.starts[h.i], h.toks.ends[h.i + 1], "")]
    }
  }
  return found_so(example("xs + [3]"), [])
}

fn power(h) {
  if not sign(h, h.i, "*") or not sign(h, h.i - 1, "*") or not joined(h, h.i) {
    return nil
  }
  return {hint: meant("^"), fixes: [change(h.toks.starts[h.i - 1], h.toks.ends[h.i], "^")]}
}

# x % 2, where it is sure that no percentage is meant, and "%.2f" % x
fn remainder(h) {
  k = h.i
  if not sign(h, k, "%") or k == 1 or is_line_end(h, k + 1) {
    return nil
  }
  if h.toks.kinds[k - 1] == "text" {
    return found_so(example("format(x, 2)"), [])
  }
  after = k + 2
  compared = after <= len(h.toks.kinds) and h.toks.kinds[after] == "op" and
    h.toks.vals[after] in ["==", "!=", "<", ">", "<=", ">="]
  if h.toks.kinds[k - 1] == "num" and not compared {
    return nil
  }
  text = " " + spelled("mod") + " "
  return found_so(between(h, k - 1, k - 1) + text + between(h, k + 1, k + 1),
    [change(h.toks.ends[k - 1], h.toks.starts[k + 1], text)])
}

# x === 1, x !== 1, x <> 1, x is None, x is not None, x := 1
fn same(h) {
  k = h.i
  start = h.toks.starts[k]
  end = h.toks.ends[k]
  text = nil
  if sign(h, k, "=") and joined(h, k) and (sign(h, k - 1, "==") or sign(h, k - 1, "!=")) {
    start = h.toks.starts[k - 1]
    text = h.toks.vals[k - 1]
  } else if sign(h, k, ">") and joined(h, k) and sign(h, k - 1, "<") {
    start = h.toks.starts[k - 1]
    text = "!="
  } else if sign(h, k, ":") and sign(h, k + 1, "=") and joined(h, k + 1) {
    end = h.toks.ends[k + 1]
    text = "="
  } else if name(h, k) == "is" {
    text = "=="
    if keyword(h, k + 1) == "not" {
      end = h.toks.ends[k + 1]
      text = "!="
    }
  }
  if text == nil {
    return nil
  }
  return {hint: meant(text), fixes: [change(start, end, text)]}
}

# x++ and x--
fn step(h) {
  for one in ["+", "-"] {
    if sign(h, h.i - 1, one) and sign(h, h.i - 2, one) and joined(h, h.i - 1) and
        h.i - 3 >= h.first {
      text = " " + one + "= 1"
      return found_so(between(h, h.first, h.i - 3) + text,
        [change(h.toks.ends[h.i - 3], h.toks.ends[h.i - 1], text)])
    }
  }
  return nil
}

# catch (e) {
fn caught(h) {
  if not sign(h, h.i, "(") or keyword(h, h.i - 1) != "catch" {
    return nil
  }
  close = next_of(h, h.i + 1, [], nil)
  if name(h, close - 1) == nil {
    return nil
  }
  text = between(h, close - 1, close - 1)
  return found_so(languages.spelled("catch") + " " + text + " \{ … \}",
    [change(h.toks.starts[h.i], h.toks.ends[close], text)])
}

# import math, from math import sqrt
fn module_named(h) {
  k = h.first + 1
  if keyword(h, h.first) == "import" or name(h, h.first) == "from" {
    if name(h, k) == nil or not (name(h, k) in MODULES) {
      return nil
    }
  } else if not any(k..line_end(h, h.first), j => name(h, j) == "require" and sign(h, j - 1, "=")) {
    # const fs = require("fs")
    return nil
  }
  end = h.toks.ends[line_end(h, k)]
  while end < len(h.src) and h.src[end + 1] in [" ", ";"] {
    end += 1
  }
  if end < len(h.src) and h.src[end + 1] == "\n" {
    end += 1
  }
  return {
    hint: messages.say("the functions of Osumium are always there, so leave this line out"),
    fixes: [change(h.toks.starts[h.first], end, "")]
  }
}

# ------------------------------------------------------------------- values

# if C then A else B, in the words of the program.
fn choice(condition, first, second) {
  return spelled("if") + " " + condition + " " + spelled("then") + " " + first + " " +
    spelled("else") + " " + second
}

# A if C else B
fn ternary_after(h) {
  if keyword(h, h.i) != "if" {
    return nil
  }
  other = next_of(h, h.i + 1, [], "else")
  begin = value_start(h, h.i)
  if keyword(h, other) != "else" or begin >= h.i or keyword(h, h.i - 1) == "then" {
    return nil
  }
  end = next_of(h, other + 1, [","], "for") - 1
  text = choice(between(h, h.i + 1, other - 1), between(h, begin, h.i - 1), between(h, other + 1, end))
  return found_so(text, [change(h.toks.starts[begin], h.toks.ends[end], text)])
}

# [x * 2 for x in xs if x > 3], and the same in the parentheses of a call
fn comprehension(h) {
  if keyword(h, h.i) != "for" {
    return nil
  }
  open = opener(h, h.i)
  if open == nil {
    return nil
  }
  if sign(h, h.i + 2, ",") and name(h, h.i + 3) != nil and keyword(h, h.i + 4) == "in" {
    return comprehension_of_pairs(h, open)
  }
  if sign(h, open, "\{") {
    return found_so(example("for x in xs \{ m[x] = x * 2 \}"), [])
  }
  x = name(h, h.i + 1)
  from = h.i + 3
  close = next_of(h, from, [], nil)
  condition = next_of(h, from, [], "if")
  if x == nil or keyword(h, h.i + 2) != "in" or keyword(h, next_of(h, from, [], "for")) == "for" {
    return found_so(example("map(filter(xs, x => x > 3), x => x * 2)"), [])
  }
  value = between(h, open + 1, h.i - 1)
  text = between(h, from, min(condition, close) - 1)
  for source in [text, trim(replace(replace(text, "sorted(", ""), ")", ""))] {
    if is_word(source) and contains(value, source + "[" + x + "]") {
      # [m[k] for k in sorted(m)] goes through the keys of a map.
      text = languages.named("keys") + "(" + text + ")"
      break
    }
  }
  if condition < close {
    text = languages.named("filter") + "(" + text + ", " + x + " => " +
      between(h, condition + 1, close - 1) + ")"
  }
  if value != x {
    text = languages.named("map") + "(" + text + ", " + x + " => " + value + ")"
  }
  if sign(h, open, "[") {
    return found_so(text, [change(h.toks.starts[open], h.toks.ends[close], text)])
  }
  return found_so(text, [change(h.toks.ends[open], h.toks.starts[close], text)])
}

# [f"{k}: {v}" for k, v in m.items() if v > 3], \{k: v * 2 for k, v in m.items()\}
# and [f"{i}. {x}" for i, x in enumerate(xs, 1)]
fn comprehension_of_pairs(h, open) {
  key = name(h, h.i + 1)
  value = name(h, h.i + 3)
  from = h.i + 5
  close = next_of(h, from, [], nil)
  condition = min(next_of(h, from, [], "if"), close)
  items = between(h, from, condition - 1)
  body = between(h, open + 1, h.i - 1)
  arrow = "(" + value + ", " + key + ") => "
  ending = nil
  for e in [".items()", ".entries()", ".iteritems()"] {
    if ends_with(items, e) {
      ending = e
    }
  }
  start = h.toks.starts[open]
  end = h.toks.ends[close]
  if sign(h, open, "(") {
    start = h.toks.ends[open]
    end = h.toks.starts[close]
  }
  if ending == nil {
    given = "enumerate("
    if not starts_with(items, given) or not ends_with(items, ")") or condition < close or sign(h, open, "\{") {
      return found_so(example("map(m, (value, key) => value * 2)"), [])
    }
    given = items[len(given) + 1..-2]
    comma = scan(given, 1, [","])
    if comma > len(given) {
      # Its numbers are counted from 0.
      body = with_less(body, key)
    } else if replace(given[comma + 1..len(given)], " ", "") in ["1", "start=1"] {
      given = trim(given[1..comma - 1])
    } else {
      return found_so(example("map(xs, (x, i) => i * x)"), [])
    }
    text = languages.named("map") + "(" + given + ", " + arrow + body + ")"
    return found_so(text, [change(start, end, text)])
  }
  text = items[1..len(items) - len(ending)]
  if condition < close {
    text = languages.named("filter") + "(" + text + ", " + arrow + between(h, condition + 1, close - 1) + ")"
  }
  if sign(h, open, "\{") {
    if body == key + ": " + value {
      return found_so(text, [change(start, end, text)])
    }
    if not starts_with(body, key + ":") {
      return found_so(example("map(m, (value, key) => value * 2)"), [])
    }
    text = languages.named("map") + "(" + text + ", " + arrow + trim(body[len(key) + 2..len(body)]) + ")"
    return found_so(text, [change(start, end, text)])
  }
  if body == key {
    text = languages.named("keys") + "(" + text + ")"
  } else {
    if body != value {
      text = languages.named("map") + "(" + text + ", " + arrow + body + ")"
    }
    if sign(h, open, "[") or body != value {
      text = languages.named("values") + "(" + text + ")"
    }
  }
  return found_so(text, [change(start, end, text)])
}

# What a text says with a number that is one more than it was: i + 1 is i now.
fn with_less(text, name) {
  parts = split(text, name)
  out = parts[1]
  for i in 2..<len(parts) + 1 {
    before = out
    after = parts[i]
    if before != "" and lexer.is_in_name(before[-1]) or after != "" and lexer.is_in_name(after[1]) {
      out += name + after
    } else if without_one(after) != nil {
      out += name + without_one(after)
    } else if starts_with(after, "}") and ends_with(before, "\{") {
      out += name + " - 1" + after
    } else {
      out += "(" + name + " - 1)" + after
    }
  }
  return out
}

# What follows " + 1" at the start of a text, or nil.
fn without_one(text) {
  for start in [" + 1", "+1"] {
    if starts_with(text, start) {
      rest = text[len(start) + 1..len(text)]
      if rest == "" or not (rest[1] in "0123456789.") {
        return rest
      }
    }
  }
  return nil
}

# lambda x: x * 2
fn unnamed(h) {
  k = h.i
  if name(h, k) != "lambda" {
    k -= 1
  }
  if name(h, k) != "lambda" {
    return nil
  }
  colon = next_of(h, k + 1, [":"], nil)
  if not sign(h, colon, ":") {
    return nil
  }
  given = between(h, k + 1, colon - 1)
  if given == "" or contains(given, ",") {
    given = "(" + given + ")"
  }
  end = next_of(h, colon + 1, [","], nil) - 1
  text = given + " => " + between(h, colon + 1, end)
  return found_so(text, [change(h.toks.starts[k], h.toks.ends[end], text)])
}

fn is_whole(text) {
  return text != "" and all(chars(text), c => c >= "0" and c <= "9")
}

# ("tea", 3), where a list is meant
fn tuple(h) {
  open = opener(h, h.i)
  if not sign(h, h.i, ",") or open == nil or not sign(h, open, "(") or
      open > 1 and joined(h, open) and (h.toks.kinds[open - 1] == "name" or sign(h, open - 1, ")") or
      sign(h, open - 1, "]")) {
    return nil
  }
  close = closer(h, open)
  if close == nil or sign(h, close + 1, "=>") {
    return nil
  }
  inner = trim(between(h, open + 1, close - 1))
  if ends_with(inner, ",") {
    inner = inner[1..len(inner) - 1]
  }
  return found_so("[" + inner + "]", [change(h.toks.starts[open], h.toks.ends[close], "[" + inner + "]")])
}

# Names for an item that is a list, in the words of each language.
let ROWS = {
  en: ["row", "pair", "entry"], ja: ["行", "組", "項目"], zh: ["行", "项", "一组"], ko: ["행", "항목", "묶음"],
  es: ["fila", "par", "dato"], fr: ["ligne", "paire", "donnée"], pt: ["linha", "par", "dado"]
}

# Names for a list of rows.
let MANY = {ja: "行一覧", zh: "各行", ko: "행들", es: "filas", fr: "lignes", pt: "linhas"}
# df.head(3) is first(df, 3).
let FIRST_OR_LAST = {head: "first", take: "first", limit: "first", tail: "last", takeRight: "last", take_last: "last"}
# Functions that can get a second one, which says what to take of each item.
let TAKES_COLUMN = ["group", "sum", "avg", "map", "sorted", "sort"]

fn is_order(word) {
  return word in REVERSE or word in ORDERS
}

# A name for a row that the program does not have yet.
fn free_row(src) {
  for word in get(ROWS, languages.NOW.writer, ROWS.en) {
    if not has_word(src, word) {
      return word
    }
  }
  return "given"
}

fn has_word(src, word) {
  if code_point(word[1]) > 127 {
    # In Japanese and others, words stand together: 行の値段
    return contains(src, word)
  }
  parts = split(src, word)
  for i in 1..<len(parts) {
    if (parts[i] == "" or not lexer.is_in_name(parts[i][-1])) and
        (parts[i + 1] == "" or not lexer.is_in_name(parts[i + 1][1])) {
      return true
    }
  }
  return false
}

# rows.price, or rows["unit price"].
fn column_of(rows, key) {
  if is_word(key) and lexer.end_of_name(key, 0) == len(key) {
    return rows + "." + key
  }
  return rows + "[\"" + replace(key, "\"", "\\\"") + "\"]"
}

# A loop in which each name gets a part of the item, which is a list: `start`
# is where the loop starts in the program, and `brace` where its \{ is.
# `number` is the name for the number of the item, or nil. {text, fixes}
fn loop_over_lists(src, start, brace, words, items, number) {
  row = free_row(src)
  parts = join(map(1..len(words), i => words[i] + " = " + row + "[" + str(i) + "]"), "; ")
  if number != nil {
    row = number + ", " + row
  }
  head = loop_head(row, items) + " \{"
  # What follows the \{ says whether the block has lines of its own.
  lines = split(src[brace + 2..len(src)], "\n")
  if trim(lines[1]) != "" {
    between_them = " " + parts + ";"
  } else {
    between_them = ""
    for line in lines[2..len(lines)] {
      if trim(line) != "" {
        between_them = "\n" + line[1..len(line) - len(trim(line + "."))  + 1] + parts
        break
      }
    }
  }
  return {text: head + " " + parts + "; … \}", fixes: [change(start, brace + 1, head + between_them)]}
}

# for a, b, c in rows, for (name, price) in pairs, for i, (name, price) in …
# and for (const [name, price] of pairs)
fn loop_with_parts(h) {
  k = h.first
  if keyword(h, k) != "for" {
    return nil
  }
  start = h.toks.starts[k]
  k += 1
  in_brackets = false
  if sign(h, k, "(") and (keyword(h, k + 1) in ["let", "var"] or name(h, k + 1) in DECLARES) {
    in_brackets = true
    k += 2
  }
  number = nil
  if name(h, k) != nil and sign(h, k + 1, ",") and (sign(h, k + 2, "(") or sign(h, k + 2, "[")) {
    number = name(h, k)
    k += 2
  }
  together = sign(h, k, "(") or sign(h, k, "[")
  if together {
    k += 1
  }
  words = []
  while name(h, k) != nil {
    push(words, name(h, k))
    k += 1
    if not sign(h, k, ",") {
      break
    }
    k += 1
  }
  if together {
    if not (sign(h, k, ")") or sign(h, k, "]")) {
      return nil
    }
    k += 1
  }
  if len(words) < 2 or not together and len(words) == 2 or
      keyword(h, k) != "in" and name(h, k) != "of" {
    return nil
  }
  close = next_of(h, k + 1, ["\{"], nil)
  items = between(h, k + 1, close - 1)
  if in_brackets {
    if not sign(h, close, ")") {
      return nil
    }
    close += 1
  }
  if number == nil and len(words) == 2 {
    # The names and values of a map, and the numbers of a list
    own = nil
    for ending in [".items()", ".entries()", ".iteritems()"] {
      if ends_with(items, ending) {
        own = items[1..len(items) - len(ending)]
      }
    }
    if starts_with(items, "Object.entries(") and scan(items, 16, []) == len(items) {
      own = items[16..len(items) - 1]
    } else if starts_with(items, "enumerate(") or contains(items, "Object.entries(") {
      own = items
    }
    if own != nil {
      text = loop_head(words[1] + ", " + words[2], own)
      return found_so(text + " \{ … \}", [change(start, h.toks.ends[close - 1], text)])
    }
  }
  if not sign(h, close, "\{") {
    return found_so(loop_head("row", items) + " \{ " + words[1] + " = row[1]; … \}", [])
  }
  found = loop_over_lists(h.src, start, h.toks.starts[close], words, items, number)
  return found_so(found.text, found.fixes)
}

# xs[1:3], which has the second and the third item
fn part_of_list(h) {
  open = opener(h, h.i)
  if not sign(h, h.i, ":") or open == nil or not sign(h, open, "[") or not joined(h, open) {
    return nil
  }
  close = next_of(h, h.i + 1, [":"], nil)
  a = between(h, open + 1, h.i - 1)
  b = between(h, h.i + 1, close - 1)
  if sign(h, close, ":") {
    end = next_of(h, close + 1, [], nil)
    if a == "" and b == "" and between(h, close + 1, end - 1) == "-1" {
      start = value_with(h, open - 1)
      text = languages.named("reverse") + "(" + between(h, start, open - 1) + ")"
      return found_so(text, [change(h.toks.starts[start], h.toks.ends[end], text)])
    }
    return found_so(example("xs[2..5]"), [])
  }
  # Only where these are numbers is it sure what is meant.
  sure = true
  if a == "" {
    a = "1"
  } else if is_whole(a) {
    a = str(num(a) + 1)
  } else if not (starts_with(a, "-") and is_whole(a[2..len(a)])) {
    sure = false
    a = a + " + 1"
  }
  if b == "" {
    b = "-1"
  } else if starts_with(b, "-") and is_whole(b[2..len(b)]) {
    b = str(num(b) - 1)
  } else if not is_whole(b) {
    sure = false
  }
  fixes = []
  if sure {
    fixes = [change(h.toks.ends[open], h.toks.starts[close], a + ".." + b)]
  }
  text = between(h, open - 1, open) + a + ".." + b + "]"
  return {
    hint: messages.say("positions start at 1, and the last one belongs to it: \{\}", [text]),
    fixes: fixes
  }
}

# timedelta(days=30) is 30 days.
fn time_span(h) {
  open = opener(h, h.i)
  if not sign(h, h.i, "=") or open == nil or not sign(h, open, "(") or
      not (name(h, open - 1) in ["timedelta", "relativedelta"]) {
    return nil
  }
  close = closer(h, open)
  if close == nil {
    return nil
  }
  start = open - 1
  while sign(h, start - 1, ".") and name(h, start - 2) != nil {
    start -= 2
  }
  parts = []
  k = open + 1
  while k < close {
    unit = name(h, k)
    end = next_of(h, k, [","], nil) - 1
    if not (unit in SPANS) or not sign(h, k + 1, "=") or end < k + 2 {
      return nil
    }
    amount = between(h, k + 2, end)
    if end == k + 2 and h.toks.kinds[end] == "num" {
      push(parts, amount + " " + unit)
    } else {
      push(parts, amount + " * 1 " + unit[1..len(unit) - 1])
    }
    k = end + 2
  }
  text = join(parts, " + ")
  if len(parts) > 1 {
    text = "(" + text + ")"
  }
  return found_so(text, [change(h.toks.starts[start], h.toks.ends[close], text)])
}

let SPANS = ["years", "months", "weeks", "days", "hours", "minutes", "seconds"]

# f(x, key=3)
fn by_name(h) {
  k = h.i
  if name(h, k) != nil and sign(h, k + 1, "=") and not sign(h, k + 2, "=") {
    # The second one of f(x, a=1, b=2), once the first is mended
    k += 1
  }
  open = opener(h, k)
  if not sign(h, k, "=") or name(h, k - 1) == nil or open == nil or not sign(h, open, "(") or
      not joined(h, open) or name(h, open - 1) == nil or
      not (open == k - 2 or sign(h, k - 2, ",")) {
    return nil
  }
  end = next_of(h, k + 1, [","], nil) - 1
  value = between(h, k + 1, end)
  sorted_pairs = order_of_pairs(h, open, k, end)
  if sorted_pairs != nil {
    return sorted_pairs
  }
  # Whether the function is one of Osumium's own.
  called = name(h, open - 1)
  own = names.defined_in(h.toks)
  english = languages.canonical(called)
  if english == nil {
    reading = natural.resolve(called, own)
    if reading != nil and not reading.own {
      english = reading.name
    }
  }
  if english != nil and not has(own, called) {
    found = without_name(english, name(h, k - 1), value, between(h, open, line_end(h, h.i)))
    if found != nil {
      start = h.toks.starts[k - 1]
      if found.text == "" and sign(h, k - 2, ",") {
        start = h.toks.starts[k - 2]
      }
      text = between(h, open - 1, open) + trim(h.src[h.toks.ends[open] + 1..start]) + " " + found.text + ")"
      return found_so(get(found, "example", replace(text, "( ", "(")),
        map(found.fixes, one => change(start, h.toks.ends[end], one)))
    }
  }
  return found_so(between(h, k - 1, k - 1) + ": " + value,
    [change(h.toks.ends[k - 1], h.toks.starts[k + 1], ": ")])
}

# sorted(m.items(), key=lambda p: p[1]) is sorted(m, value => value), and so is
# sorted(m, key=m.get). max(m, key=m.get) is the key with the largest value.
fn order_of_pairs(h, open, k, end) {
  called = name(h, open - 1)
  comma = next_of(h, open + 1, [","], nil)
  if not (called in ["sorted", "max", "min"]) or name(h, k - 1) != "key" or comma != k - 2 {
    return nil
  }
  given = between(h, open + 1, comma - 1)
  value = replace(replace(between(h, k + 1, end), " ", ""), "operator.", "")
  place = nil
  down = ""
  if ends_with(given, ".items()") {
    given = given[1..len(given) - 8]
    if value in ["itemgetter(1)", "itemgetter(0)"] {
      place = value[12]
    } else if name(h, k + 1) == "lambda" and name(h, k + 2) != nil and sign(h, k + 3, ":") {
      item = name(h, k + 2)
      body = replace(between(h, k + 4, end), " ", "")
      if starts_with(body, "-") {
        down = ", \"" + get(DOWN, languages.NOW.writer, "desc") + "\""
        body = body[2..len(body)]
      }
      if body in [item + "[1]", item + "[0]"] {
        place = body[-2]
      }
    }
    if called != "sorted" {
      place = nil
    }
  } else if value == given + ".get" or name(h, k + 1) == "lambda" and
      value == "lambda" + str(name(h, k + 2)) + ":" + given + "[" + str(name(h, k + 2)) + "]" {
    place = "1"
  }
  if place == nil {
    return nil
  }
  if called == "sorted" {
    text = given
    if place == "1" {
      text += ", " + pair_function(1)
    }
    text += down
  } else {
    key = pair_name(2)
    text = languages.named("keys") + "(" + given + "), " + key + " => " + given + "[" + key + "]"
  }
  return found_so(languages.named(called) + "(" + text + ")",
    [change(h.toks.ends[open], h.toks.ends[end], text)])
}

# The names of what a function gets of a map: the value (1) and its key (2).
fn pair_name(place) {
  both = {
    en: ["value", "key"], ja: ["値", "キー"], zh: ["值", "键"], ko: ["값", "키"], es: ["valor", "clave"],
    fr: ["valeur", "clé"], pt: ["valor", "chave"]
  }
  return get(both, languages.NOW.writer, both.en)[place]
}

fn pair_function(place) {
  return pair_name(place) + " => " + pair_name(place)
}

# What an argument of one of Osumium's own functions is without its name, or nil:
# {text, fixes, example}, where `fixes` are the texts that can take its place.
# `beside` is the text of the call.
fn without_name(english, word, value, beside) {
  if english == "print" {
    return {text: "", fixes: [], example: example("print(join(xs, \" \"))")}
  }
  if english == "table" and word in ["headers", "tablefmt", "floatfmt", "showindex"] {
    if starts_with(value, "[") {
      return {text: "", fixes: [], example: example("table([[\"name\", \"price\"]] + rows)")}
    }
    return {text: "", fixes: [""]}
  }
  if has(KNOWN_OF_CSV, english) {
    return for_csv(english, word, value, beside)
  }
  if (word in REVERSE or word in ["ascending", "昇順"]) and english in ["sort", "sorted"] {
    text = ""
    if (value in ["True", "true"] or value == languages.spelled("true")) == (word in REVERSE) {
      text = "\"" + get(DOWN, languages.NOW.writer, "desc") + "\""
    }
    return {text: text, fixes: [text]}
  }
  if word in UNNAMED {
    return {text: value, fixes: [value]}
  }
  return nil
}

# The same for read_csv(path, sep=";", decimal=",") and write_csv. What would
# read or write something else than Osumium does has no fix. With a comma before
# the decimals, Osumium puts semicolons between the cells.
fn for_csv(english, word, value, beside) {
  letter = nil
  if len(value) == 3 {
    letter = value[2]
  }
  if word == "decimal" and letter in [",", "."] {
    return {text: value, fixes: [value]}
  }
  beside = replace(replace(replace(beside, " ", ""), "'", "\""), ":", "=")
  if word in KNOWN_OF_CSV[english] or
      word == "sep" and (letter == "," or contains(beside, "decimal=\",\"")) {
    return {text: "", fixes: [""]}
  }
  return {text: value, fixes: []}
}

# df.to_csv("out.csv", index=False) is write_csv("out.csv", df): `value` is what
# stands before the point, and `given` are the arguments, as {name, text} with
# the name nil where there is none, and `beside` is their text. nil for what
# Osumium has not.
fn to_csv(value, given, beside) {
  if len(given) == 0 or given[1].name != nil {
    return nil
  }
  text = languages.named("write_csv") + "(" + given[1].text + ", " + value
  for one in given[2..len(given)] {
    if one.name == nil {
      return nil
    }
    found = for_csv("write_csv", one.name, one.text, beside)
    if len(found.fixes) == 0 {
      return nil
    }
    if found.text != "" {
      text += ", " + found.text
    }
  }
  return text + ")"
}

# fn add(a: number, b: number) -> number { and total: int = 5
fn types(h) {
  k = h.i
  if not sign(h, k, ":") and not sign(h, k, "->") {
    return nil
  }
  end = next_of(h, k + 1, [",", "=", "=>", ":", "\{"], nil) - 1
  open = opener(h, k)
  if sign(h, k, "->") {
    if keyword(h, h.first) != "fn" or not sign(h, k - 1, ")") {
      return nil
    }
  } else if name(h, k - 1) == nil or end <= k {
    return nil
  } else if open != nil and sign(h, open, "(") {
    if keyword(h, open - 1) != "fn" and keyword(h, open - 2) != "fn" {
      return nil
    }
  } else if not sign(h, end + 1, "=") or
      k - 1 != h.first and not (k - 2 == h.first and keyword(h, h.first) in ["let", "var"]) {
    return nil
  }
  text = trim(between(h, k, end))
  return {
    hint: messages.say("Osumium needs no types: leave '\{\}' out", [text]),
    fixes: [change(h.toks.ends[k - 1], h.toks.ends[end], "")]
  }
}

# def name(self) {: an object knows itself.
fn itself(h) {
  k = h.i
  if keyword(h, k) != "self" or not sign(h, k - 1, "(") or keyword(h, k - 3) != "fn" {
    return nil
  }
  end = h.toks.ends[k]
  if sign(h, k + 1, ",") {
    end = h.toks.starts[k + 2]
  }
  return {
    hint: messages.say("leave '\{\}' out", [between(h, k, k)]),
    fixes: [change(h.toks.starts[k], end, "")]
  }
}

# if x > 3 then, and the block in the next lines; if a then if b then x else y
# def __init__(self, name): self.name = name, and constructor(name) \{ … \}:
# the names in a class are its fields, and need no function that sets them.
fn maker(h) {
  k = h.i
  while k > h.first and not (name(h, k) in ["__init__", "constructor"]) {
    k -= 1
  }
  example_class = found_so(example("class Dog \{ name; fn greet() \{ print(\"\{self.name\}: Woof!\") \} \}"), [])
  if not (name(h, k) in ["__init__", "constructor"]) or not sign(h, k + 1, "(") {
    return nil
  }
  close = closer(h, k + 1)
  if close == nil or not sign(h, close + 1, "\{") {
    return example_class
  }
  end = closer(h, close + 1)
  if end == nil {
    return example_class
  }
  # The values it is given, and what each is when it is left out.
  given = []
  defaults = {}
  j = k + 2
  while j < close {
    next = next_of(h, j, [","], nil)
    if name(h, j) != nil {
      push(given, name(h, j))
      if sign(h, j + 1, "=") {
        defaults[name(h, j)] = between(h, j + 2, next - 1)
      }
    }
    j = next + 1
  }
  # self.name = name, and self.items = []
  fields = {}
  others = []
  j = close + 2
  while j < end {
    if h.toks.kinds[j] == "nl" {
      j += 1
      continue
    }
    last = j
    while last + 1 < end and h.toks.kinds[last + 1] != "nl" {
      last += 1
    }
    # super().__init__(name), and super(name): what the class above it has already
    above = nil
    if name(h, j) == "super" and sign(h, last, ")") {
      above = filter(opener(h, last)..last, i => name(h, i) != nil)
      if not all(above, i => name(h, i) in given and name(h, i) != "super") {
        return example_class
      }
      for i in above {
        fields[name(h, i)] = ""
      }
      j = last + 1
      continue
    }
    if keyword(h, j) != "self" or not sign(h, j + 1, ".") or name(h, j + 2) == nil or not sign(h, j + 3, "=") {
      return example_class
    }
    if last == j + 4 and name(h, last) in given {
      fields[name(h, last)] = name(h, j + 2)
    } else if any(j + 4..last, i => name(h, i) in given or keyword(h, i) == "self") {
      return example_class
    } else {
      push(others, name(h, j + 2) + " = " + between(h, j + 4, last))
    }
    j = last + 1
  }
  lines = []
  for word in given {
    if not has(fields, word) {
      return example_class
    }
    if has(defaults, word) and fields[word] != "" {
      push(lines, fields[word] + " = " + defaults[word])
    } else if fields[word] != "" {
      push(lines, fields[word])
    }
  }
  lines += others
  start = h.toks.starts[h.first]
  p = lines_of(h)
  line = p.lines[row_of(p, start)]
  text = join(lines, "\n" + line[1..blanks(line)])
  shown = join(lines, "; ")
  open = opener(h, h.first)
  if open != nil {
    shown = between(h, line_start(h, open), open) + " " + shown + " … \}"
  }
  return found_so(shown, [change(start, h.toks.ends[end], text)])
}

# What the `\{` at `open` belongs to: the keyword that its line starts with.
fn block_of(h, open) {
  if not sign(h, open, "\{") {
    return nil
  }
  return keyword(h, line_start(h, open))
}

# class Dog \{ bark() \{ … \} \}
fn method(h) {
  open = opener(h, h.first)
  if not sign(h, h.i, "(") or h.i != h.first + 1 or name(h, h.first) == nil or open == nil or
      block_of(h, open) != "class" {
    return nil
  }
  close = next_of(h, h.i + 1, [], nil)
  if not sign(h, close + 1, "\{") {
    return nil
  }
  start = h.toks.starts[h.first]
  return found_so(spelled("fn") + " " + between(h, h.first, close) + " \{ … \}",
    [change(start, start, spelled("fn") + " ")])
}

# class Dog extends Animal
fn base_class(h) {
  if not (name(h, h.i) in ["extends", "inherits"]) or keyword(h, h.first) != "class" or
      name(h, h.i + 1) == nil {
    return nil
  }
  text = "(" + name(h, h.i + 1) + ")"
  return found_so(between(h, h.first, h.i - 1) + text + " \{ … \}",
    [change(h.toks.ends[h.i - 1], h.toks.ends[h.i + 1], text)])
}

# do \{ … \} while (x < 3)
fn do_while(h) {
  if keyword(h, h.i) != "while" or not sign(h, h.i - 1, "\}") {
    return nil
  }
  open = opener(h, h.i - 1)
  if open == nil or name(h, open - 1) != "do" {
    return nil
  }
  return found_so(example("while true \{ x += 1; if x > 3 \{ break \} \}"), [])
}

# let [a, b] = xs and const \{a, b\} = person
fn taken_apart(h) {
  k = h.first
  if keyword(h, k) in ["let", "var"] or name(h, k) in DECLARES {
    k += 1
  }
  if not (sign(h, k, "[") or sign(h, k, "\{")) {
    # The \{ is where line_start stops.
    k = h.i - 2
    if not sign(h, k, "\{") or not (keyword(h, k - 1) in ["let", "var"] or name(h, k - 1) in DECLARES) {
      return nil
    }
  }
  close = next_of(h, k + 1, [], nil)
  end = line_end(h, close)
  if not sign(h, close + 1, "=") or end < close + 2 {
    return nil
  }
  parts = []
  source = between(h, close + 2, end)
  if end > close + 2 {
    push(parts, "given = " + source)
    source = "given"
  }
  for i, word in split(between(h, k + 1, close - 1), ",") {
    word = trim(word)
    if not is_word(word) or lexer.end_of_name(word, 0) != len(word) {
      return nil
    }
    if sign(h, k, "[") {
      push(parts, word + " = " + source + "[" + str(i) + "]")
    } else {
      push(parts, word + " = " + source + "." + word)
    }
  }
  start = h.toks.starts[k]
  if keyword(h, k - 1) in ["let", "var"] or name(h, k - 1) in DECLARES {
    start = h.toks.starts[k - 1]
  }
  text = join(parts, "; ")
  return found_so(text, [change(start, h.toks.ends[end], text)])
}

# \{a, b\} for \{a: a, b: b\}
fn short_field(h) {
  if name(h, h.i - 1) == nil or not (sign(h, h.i - 2, "\{") or sign(h, h.i - 2, ",")) or
      not (sign(h, h.i, ",") or sign(h, h.i, "\}")) {
    return nil
  }
  open = opener(h, h.i)
  if not sign(h, open, "\{") {
    return nil
  }
  word = name(h, h.i - 1)
  end = h.toks.ends[h.i - 1]
  return found_so(word + ": " + word, [change(end, end, ": " + word)])
}

# match x \{ 1: print("one") \}, with : or -> for =>
fn case_arm(h) {
  open = opener(h, h.i)
  if open == nil or not sign(h, open, "\{") {
    return nil
  }
  k = open - 1
  while k >= 1 and h.toks.kinds[k] != "nl" and keyword(h, k) != "match" {
    k -= 1
  }
  at = next_of(h, h.first, [":", "->", "=>"], nil)
  if keyword(h, k) != "match" or not (sign(h, at, ":") or sign(h, at, "->")) {
    return nil
  }
  return found_so(between(h, h.first, at - 1) + " => …",
    [change(h.toks.ends[at - 1], h.toks.starts[at + 1], " => ")])
}

fn block_after_then(h) {
  if keyword(h, h.i) != "if" or keyword(h, h.i - 1) != "then" or h.i - 2 < h.first {
    return nil
  }
  return found_so(between(h, h.first, h.i - 1) + " \{ … \}", [])
}

# a, b = 1, 2
fn several(h) {
  k = h.first
  if name(h, k) == nil or not sign(h, h.i, ",") or h.i != k + 1 {
    return nil
  }
  targets = []
  while name(h, k) != nil {
    push(targets, h.toks.vals[k])
    if not sign(h, k + 1, ",") {
      break
    }
    k += 2
  }
  if not sign(h, k + 1, "=") {
    return nil
  }
  values = []
  # Whether a value needs a name that has got a new one before.
  mixed = false
  at = k + 2
  while true {
    end = next_of(h, at, [","], nil)
    push(values, between(h, at, end - 1))
    if len(values) <= len(targets) and
        any(at..end - 1, j => name(h, j) != nil and name(h, j) in targets[1..len(values) - 1]) {
      mixed = true
    }
    if not sign(h, end, ",") {
      break
    }
    at = end + 1
  }
  start = h.toks.starts[h.first]
  end = h.toks.ends[line_end(h, h.first)]
  if len(values) == len(targets) and not mixed {
    parts = map(1..len(targets), j => targets[j] + " = " + values[j])
  } else if len(values) == len(targets) {
    parts = ["given = [" + join(values, ", ") + "]"]
  } else if len(values) == 1 {
    parts = ["given = " + values[1]]
  } else {
    return nil
  }
  if len(parts) == 1 {
    for j, target in targets {
      push(parts, target + " = given[" + str(j) + "]")
    }
  }
  text = join(parts, "; ")
  return found_so(text, [change(start, end, text)])
}

# -------------------------------------------------------------------- loops

# The numbers from `first` up to `end`, but without it: 1..10 for 1 and 11. In
# a list, where 0 is the first position elsewhere, that is 1..len(xs).
fn up_to(first, end) {
  if first == "0" and is_length(end) {
    return "1.." + end
  }
  if is_whole(end) and is_whole(first) and num(end) > 0 {
    return first + ".." + str(num(end) - 1)
  }
  if ends_with(end, "1") and ends_with(trim(end[1..-2]), "+") {
    # range(1, n + 1)
    return first + ".." + trim(trim(end[1..-2])[1..-2])
  }
  return first + "..<" + end
}

# What to write for range(…) with these arguments: {hint, text}, where `text` is
# nil when it is not sure where the numbers end.
fn for_range(given) {
  text = nil
  if len(given) == 1 {
    text = up_to("0", given[1])
  } else if len(given) == 2 {
    text = up_to(given[1], given[2])
  } else if len(given) == 3 {
    by = whole(given[3])
    if by != nil and by != 0 {
      numbers = in_steps(given[1], given[2], by)
      if numbers != nil {
        text = languages.named("steps") + "(" + join(map(numbers + [by], str), ", ") + ")"
      }
    }
  }
  shown = text
  if shown == nil {
    shown = languages.named("steps") + "(0, 10, 2)"
  }
  return {
    hint: messages.say("a row of numbers is written like this, and both ends belong to it: \{\}", [shown]),
    text: text
  }
}

# The same for a loop whose numbers are positions, which are one more here:
# range(1, len(xs)) is 2..len(xs). Nil when the step is not written.
fn for_positions(given) {
  first = "0"
  end = given[1]
  by = 1
  if len(given) > 1 {
    first = given[1]
    end = given[2]
  }
  if len(given) == 3 {
    by = whole(given[3])
  }
  if by == nil or by == 0 {
    return nil
  }
  first = plus(first, 1)
  if by == 1 {
    return first + ".." + end
  }
  if by < 0 {
    end = plus(end, 2)
  }
  return languages.named("steps") + "(" + first + ", " + end + ", " + str(by) + ")"
}

# n more than what a text says: len(xs) for len(xs) - 1
fn plus(text, n) {
  if whole(text) != nil {
    return str(whole(text) + n)
  }
  if n == 1 and ends_with(replace(text, " ", ""), "-1") {
    return trim(trim(text[1..-2])[1..-2])
  }
  return text + " + " + str(n)
}

# The first and the last number of range(first, end, by), or nil for none.
fn in_steps(first, end, by) {
  a = whole(first)
  b = whole(end)
  if a != nil and b != nil {
    rounds = ceil((b - a) / by) - 1
    if rounds < 0 {
      return nil
    }
    return [a, a + rounds * by]
  }
  if by > 0 {
    if is_length(end) and first == "0" {
      return [1, end]
    }
    if b != nil {
      return [first, b - 1]
    }
    return [first, end + " - 1"]
  }
  if is_length(first) and end == "-1" and ends_with(first, "1") {
    # range(len(xs) - 1, -1, -1): all positions, from the last one.
    return [trim(replace(first[1..-2], "-", " ")), 1]
  }
  if b != nil {
    return [first, b + 1]
  }
  return [first, end + " + 1"]
}

# len(xs), xs.length: the number of the last position in Osumium.
fn is_length(text) {
  return contains(text, "len") or contains(text, "size") or contains(text, languages.named("len"))
}

# The whole number that a text shows, or nil.
fn whole(text) {
  if is_whole(text) or starts_with(text, "-") and is_whole(text[2..len(text)]) {
    return num(text)
  }
  return nil
}

# for x in items, in the words and the order of the program.
fn loop_head(x, items) {
  wo = languages.spellings("を", languages.NOW.writer)
  if len(wo) > 0 {
    return join([spelled("for"), x, wo[1], items, spelled("in")], " ")
  }
  return join([spelled("for"), x, spelled("in"), items], " ")
}

# for (let i = 0; i < 3; i++) and for (const x of xs)
fn loop_of_c(h) {
  k = h.first
  if keyword(h, k) != "for" or not sign(h, k + 1, "(") {
    return nil
  }
  start = h.toks.starts[k]
  k += 2
  if keyword(h, k) in ["let", "var"] or name(h, k) != nil and name(h, k + 1) != nil and
      name(h, k + 1) != "of" {
    k += 1
  }
  x = name(h, k)
  if x == nil {
    return nil
  }
  if name(h, k + 1) == "of" or keyword(h, k + 1) == "in" or sign(h, k + 1, ":") {
    close = next_of(h, k + 2, [], nil)
    text = loop_head(x, between(h, k + 2, close - 1))
    return found_so(text + " \{ … \}", [change(start, h.toks.ends[close], text)])
  }
  # The parts are separated as lines are.
  end = line_end(h, k)
  check = end + 2
  if not sign(h, k + 1, "=") or name(h, check) != x or
      not (sign(h, check + 1, "<") or sign(h, check + 1, "<=")) {
    return found_so(loop_head("i", "1..10") + " \{ … \}", [])
  }
  last = line_end(h, check)
  from = between(h, k + 2, end)
  to_here = between(h, check + 2, last)
  if sign(h, check + 1, "<=") {
    items = from + ".." + to_here
  } else {
    items = up_to(from, to_here)
  }
  text = loop_head(x, items)
  mended = text
  if sign(h, check + 1, "<") and has_word(h.src[h.toks.ends[last] + 1..len(h.src)], x) {
    # What the numbers are used for says whether they are positions.
    mended = loop_head(x, "range(" + from + ", " + to_here + ")")
  }
  close = next_of(h, last + 2, [], nil)
  by = between(h, last + 2, close - 1)
  if not sign(h, close, ")") or not (replace(by, " ", "") in [x + "++", "++" + x, x + "+=1"]) {
    return found_so(loop_head("i", "1..10") + " \{ … \}", [])
  }
  return found_so(text + " \{ … \}", [change(start, h.toks.ends[close], mended)])
}

# Object.entries(m).forEach(([name, price]) => { … }), and the same with map,
# filter and sort: functions that take the pairs of a map apart.
fn pairs_taken(h) {
  open = h.i - 2
  called = name(h, h.i - 3)
  if not sign(h, h.i, "[") or not sign(h, h.i - 1, "(") or not sign(h, open, "(") or called == nil or
      not sign(h, h.i - 4, ".") {
    return nil
  }
  begin = value_start(h, h.i - 4)
  given = between(h, begin, h.i - 5)
  if starts_with(given, "Object.entries(") and ends_with(given, ")") and closer(h, begin + 3) == h.i - 5 {
    given = given[16..-2]
  } else if ends_with(given, ".items()") or ends_with(given, ".entries()") {
    given = given[1..-1 - index_of(reverse(given), ".")]
  } else if not contains(given, "entries(") and
      not any(["sorted", "filter"], f => starts_with(given, languages.named(f) + "(")) {
    return nil
  }
  close = closer(h, open)
  if close == nil {
    return nil
  }
  start = h.toks.starts[begin]
  end = h.toks.ends[close]
  if called == "sort" {
    # .sort(([, a], [, b]) => b - a)
    a = name(h, h.i + 2)
    b = name(h, h.i + 7)
    if a == nil or b == nil {
      return nil
    }
    order = replace(between(h, h.i, close - 1), " ", "")
    if order == "[," + a + "],[," + b + "])=>" + b + "-" + a {
      text = languages.named("sorted") + "(" + given + ", " + pair_function(1) + ", \"" +
        get(DOWN, languages.NOW.writer, "desc") + "\")"
    } else if order == "[," + a + "],[," + b + "])=>" + a + "-" + b {
      text = languages.named("sorted") + "(" + given + ", " + pair_function(1) + ")"
    } else {
      return nil
    }
    return found_so(text, [change(start, end, text)])
  }
  key = name(h, h.i + 1)
  value = name(h, h.i + 3)
  if key == nil or value == nil or not sign(h, h.i + 2, ",") or not sign(h, h.i + 4, "]") or
      not sign(h, h.i + 5, ")") or not sign(h, h.i + 6, "=>") {
    return nil
  }
  body = between(h, h.i + 7, close - 1)
  if called == "forEach" {
    if not sign(h, h.i + 7, "\{") {
      body = "\{ " + body + " \}"
    }
    text = loop_head(key + ", " + value, given)
    return found_so(text + " \{ … \}", [change(start, end, text + " " + body)])
  }
  if not (called in ["map", "filter"]) {
    return nil
  }
  text = languages.named(called) + "(" + given + ", (" + value + ", " + key + ") => " + body + ")"
  if called == "map" {
    # The pairs become a list.
    text = languages.named("values") + "(" + text + ")"
  }
  return found_so(text, [change(start, end, text)])
}

# ------------------------------------------- what is no token of the program

# From `at` in the program to the first of these characters, or to the end of
# the line, but for what is in brackets and in texts.
fn scan(src, at, stops) {
  depth = 0
  quote = nil
  while at <= len(src) and src[at] != "\n" {
    c = src[at]
    if quote != nil {
      if c == quote {
        quote = nil
      }
    } else if c == "\"" or c == "'" {
      quote = c
    } else if depth == 0 and (c in stops or c in ENDS) {
      return at
    } else if c in STARTS {
      depth += 1
    } else if c in ENDS {
      depth -= 1
    }
    at += 1
  }
  return at
}

# C ? A : B, `…${x}…`, and // at the start of a line
fn in_letters(h) {
  at = h.start + 1
  if at > len(h.src) {
    return nil
  }
  c = h.src[at]
  if c == "?" and at < len(h.src) and h.src[at + 1] == "." {
    return found_so(example("get(x, \"name\")"), [])
  }
  if c == "?" and at < len(h.src) and h.src[at + 1] == "?" {
    # x ?? 5
    begin = value_start(h, len(h.toks.kinds) + 1)
    end = scan(h.src, at + 2, [",", ";"])
    if begin > len(h.toks.kinds) {
      return nil
    }
    start = h.toks.starts[begin]
    given = trim(h.src[start + 1..h.start])
    text = choice(given + " == " + spelled("nil"), trim(h.src[at + 2..end - 1]), given)
    return found_so(text, [change(start, end - 1, text)])
  }
  if c == "?" {
    begin = value_start(h, len(h.toks.kinds) + 1)
    colon = scan(h.src, at + 1, [":"])
    end = scan(h.src, colon + 1, [",", ";"])
    if begin > len(h.toks.kinds) or colon >= len(h.src) or h.src[colon] != ":" {
      return nil
    }
    start = h.toks.starts[begin]
    text = choice(trim(h.src[start + 1..h.start]), trim(h.src[at + 1..colon - 1]),
      trim(h.src[colon + 1..end - 1]))
    return found_so(text, [change(start, end - 1, text)])
  }
  if c == "`" {
    end = at + 1
    while end <= len(h.src) and h.src[end] != "`" {
      end += 1
    }
    if end > len(h.src) {
      return nil
    }
    inner = h.src[at + 1..end - 1]
    if contains(inner, "\n") {
      return nil
    }
    text = "\"" + replace(replace(inner, "\"", "\\\""), "$\{", "\{") + "\""
    return found_so(text, [change(h.start, end, text)])
  }
  if c == "/" and h.src[at..min(at + 1, len(h.src))] == "//" {
    before = split(h.src[1..h.start], "\n")
    if len(before) > 0 and trim(before[-1]) != "" {
      return whole_division(h, at + 2)
    }
    rest = split(h.src[at + 2..len(h.src)] + "\n", "\n")[1]
    return found_so("#" + rest, [change(h.start, h.start + 2, "#")])
  }
  return nil
}

# 7 // 2, if it is sure that no comment is meant: a number follows.
fn is_word(text) {
  return text != "" and not is_whole(text[1]) and lexer.end_of_name(text, 0) > 0
}

# The first token of the value that ends with token k: f(x)[1].y is one value.
fn value_with(h, k) {
  while true {
    if sign(h, k, ")") or sign(h, k, "]") {
      k = opener(h, k)
    } else if joined(h, k) and (sign(h, k - 1, ")") or sign(h, k - 1, "]")) or
        joined(h, k) and h.toks.kinds[k - 1] == "name" and not is_line_end(h, k) {
      k -= 1
    } else if sign(h, k, ".") {
      k -= 1
    } else if joined(h, k) and sign(h, k - 1, ".") {
      k -= 2
    } else {
      return k
    }
  }
}

fn whole_division(h, at) {
  while at <= len(h.src) and h.src[at] == " " {
    at += 1
  }
  end = at
  while end <= len(h.src) and (is_whole(h.src[end]) or h.src[end] == ".") {
    end += 1
  }
  k = len(h.toks.kinds)
  if end == at or k == 0 or not (h.toks.kinds[k] in ["num", "name"] or sign(h, k, ")") or sign(h, k, "]")) {
    return nil
  }
  # x = 10 // 5 items
  rest = split(split(h.src[end..len(h.src)] + "\n", "\n")[1] + " ", " ")
  if rest[1] == "" and len(rest) > 1 and is_word(rest[2]) and
      not (languages.keyword_in(rest[2], languages.NOW.writer) in ["and", "or", "if", "else", "then", "in", "mod"]) {
    text = "#" + split(h.src[h.start + 3..len(h.src)] + "\n", "\n")[1]
    return found_so(text, [change(h.start, h.start + 2, "#")])
  }
  start = h.toks.starts[value_with(h, k)]
  text = languages.named("floor") + "(" + trim(h.src[start + 1..h.start]) + " / " + h.src[at..end - 1] + ")"
  return found_so(text, [change(start, end - 1, text)])
}

# "{x:.2f}": the token is inside a text.
fn in_text(h) {
  at = colon_of_format(h)
  if at == nil {
    return nil
  }
  start = at - 1
  while start >= 1 and not (h.src[start] in ["\{", "\n"]) {
    start -= 1
  }
  end = scan(h.src, at + 1, [])
  if start < 1 or h.src[start] != "\{" or end > len(h.src) or h.src[end] != "\}" {
    return nil
  }
  value = trim(h.src[start + 1..at - 1])
  if value == "" {
    # "{:.2f}".format(x)
    return found_so(example("format(x, 2)"), [])
  }
  text = formatted_as(value, h.src[at + 1..end - 1])
  if text == nil {
    return nil
  }
  text = "\{" + text + "\}"
  return found_so(text, [change(start - 1, end, text)])
}

# Where the : in the \{ \} of a text is that the mistake is about, or nil.
fn colon_of_format(h) {
  at = h.start + 1
  if at > len(h.src) {
    return nil
  }
  if h.src[at] == ":" {
    return at
  }
  if not any(1..len(h.toks.kinds), k => h.toks.kinds[k] == "text" and h.toks.starts[k] < h.start and
      h.toks.ends[k] > h.start) {
    return nil
  }
  if h.src[at] == "\{" {
    # \{'Report':^30\}
    at = scan(h.src, at + 1, [":"])
    if at <= len(h.src) and h.src[at] == ":" {
      return at
    }
    return nil
  }
  # \{7:03\}, where 03 is no number
  while at > 1 and not (h.src[at] in ["\{", "\n"]) {
    at -= 1
  }
  at = scan(h.src, at + 1, [":"])
  if at <= len(h.src) and h.src[at] == ":" {
    return at
  }
  return nil
}

# What f"{value:>10.2f}" asks for as calls: `how` is what stands after the
# colon. nil for what Osumium has not, such as another letter than a space in the
# gaps.
fn formatted_as(value, how) {
  side = nil
  if len(how) > 1 and has(SIDES, how[2]) {
    if how[1] != " " {
      return nil
    }
    side = how[2]
    how = how[3..len(how)]
  } else if how != "" and has(SIDES, how[1]) {
    side = how[1]
    how = how[2..len(how)]
  }
  zeros = len(how) > 1 and how[1] == "0" and is_whole(how[2])
  width = ""
  while how != "" and is_whole(how[1]) {
    width += how[1]
    how = how[2..len(how)]
  }
  grouped = how != "" and how[1] in [",", "_"]
  if grouped {
    how = how[2..len(how)]
  }
  places = nil
  if starts_with(how, ".") {
    places = ""
    how = how[2..len(how)]
    while how != "" and is_whole(how[1]) {
      places += how[1]
      how = how[2..len(how)]
    }
  }
  text = value
  called = languages.named("format") + "("
  if places != nil and how in ["f", "F"] and places != "" {
    text = called + value + ", " + places + ")"
  } else if places != nil and how == "%" and places != "" {
    text = called + value + " -> %, " + places + ")"
  } else if places != nil or not (how in ["", "d", "s", "n"]) {
    return nil
  } else if zeros {
    if side != nil or grouped or num(width) > 20 {
      return nil
    }
    return called + value + ", \"" + "0" * num(width) + "\")"
  } else if grouped {
    text = called + value + ")"
  }
  if width == "" {
    return text
  }
  if side == nil and text != value {
    # A number stands at the right, also when it has become a text.
    side = ">"
  }
  text = languages.named("align") + "(" + text + ", " + width
  if side != nil {
    text += ", \"" + side_word(side) + "\""
  }
  return text + ")"
}

# format(x, ".2f"), and the "#,##0.00" of tables: a call that does the same, or
# nil where nothing has to change.
fn format_with(value, how) {
  if how != "" and all(chars(how), c => c in ["#", ",", "0", "."]) and
      (contains(how, "#") or contains(how, "0.0")) and len(split(how, ".")) < 3 {
    places = ""
    if contains(how, ".") {
      places = split(how, ".")[2]
    }
    if places == "" {
      return languages.named("format") + "(" + value + ", 0)"
    }
    return languages.named("format") + "(" + value + ", " + str(len(places)) + ")"
  }
  if not any(chars(how), c => c in [",", ".", "%", "<", ">", "^"] or is_whole(c)) or
      all(chars(how), c => c == "0") {
    return nil
  }
  if starts_with(how, ":") {
    how = how[2..len(how)]
  }
  return formatted_as(value, how)
}

# The sides of f"{x:<10}", in the words of each language.
let SIDES = {
  "<": ["left", "左", "左", "왼쪽", "izquierda", "gauche", "esquerda"],
  "^": ["center", "中央", "居中", "가운데", "centro", "centre", "centro"],
  ">": ["right", "右", "右", "오른쪽", "derecha", "droite", "direita"]
}

fn side_word(side) {
  return SIDES[side][languages.place(languages.NOW.writer)]
}

# The number that a text shows: n for str(n) and n.toString(), and num(code) for
# another text.
fn shown_number(value) {
  for opening in ["str(", "String("] {
    if starts_with(value, opening) and ends_with(value, ")") {
      return value[len(opening) + 1..len(value) - 1]
    }
  }
  if ends_with(value, ".toString()") {
    return value[1..len(value) - len(".toString()")]
  }
  if is_whole(value) {
    return value
  }
  return languages.named("num") + "(" + value + ")"
}

# What "7".zfill(3), name.rjust(10) and padStart ask for, as a call that takes
# the place of the whole: `value` is what stands before the point, and `args`
# are the arguments, all as they are written. nil for other functions.
fn with_width(word, value, args) {
  if len(args) == 0 or not (word in ["zfill", "rjust", "padStart", "center", "ljust", "padEnd"]) {
    return nil
  }
  fill = "\" \""
  if len(args) > 1 {
    fill = args[2]
  }
  if word == "zfill" or fill == "\"0\"" and word in ["rjust", "padStart"] {
    if not is_whole(args[1]) or num(args[1]) > 20 {
      return nil
    }
    return languages.named("format") + "(" + shown_number(value) + ", \"" + "0" * num(args[1]) + "\")"
  }
  if fill != "\" \"" {
    return nil
  }
  text = languages.named("align") + "(" + value + ", " + args[1]
  if word == "center" {
    text += ", \"" + side_word("^") + "\""
  } else if word in ["rjust", "padStart"] {
    text += ", \"" + side_word(">") + "\""
  }
  return text + ")"
}
