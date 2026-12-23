//! What every built-in function does, in Japanese and English.
//!
//! This one table feeds `lang help NAME`, the REPL's `:help NAME` and
//! docs/reference.md (regenerated with `UPDATE_DOCS=1 cargo test --test docs`).
//! Every example is run by the tests and must give the result shown.

use crate::caps;
use crate::keywords::{self, BUILTIN_NAMES, LANGS};

pub struct Entry {
    /// The canonical (English) name.
    pub name: &'static str,
    pub sig: &'static str,
    pub ja: &'static str,
    pub en: &'static str,
    /// Code using the function ("" if it has none).
    pub example: &'static str,
    /// What the example gives: the value as the REPL shows it, or the
    /// printed line when the example calls `print`. "" when it varies
    /// (time, randomness, files), so the tests only check that it parses.
    pub result: &'static str,
}

pub struct Group {
    pub ja: &'static str,
    pub en: &'static str,
    pub entries: &'static [Entry],
}

macro_rules! e {
    ($name:expr, $sig:expr, $ja:expr, $en:expr, $ex:expr, $res:expr) => {
        Entry {
            name: $name,
            sig: $sig,
            ja: $ja,
            en: $en,
            example: $ex,
            result: $res,
        }
    };
}

pub const GROUPS: &[Group] = &[
    Group {
        ja: "表示と入力",
        en: "Output and input",
        entries: &[
            e!("print", "print(a, b, …)", "値を空白で区切って表示し、改行します", "shows values separated by spaces, then starts a new line", r#"print("total:", 3 kg)"#, "total: 3 kg"),
            e!("input", "input(prompt?)", "キーボードから1行読みます（入力が終わっていれば nil）", "reads one line from the keyboard (nil when the input has ended)", r#"name = input("Name? ")"#, ""),
            e!("exit", "exit(code?)", "プログラムを終えます（終了コードは省略すると 0）", "stops the program (exit code 0 unless given)", "exit(1)", ""),
            e!("sleep", "sleep(time)", "指定した時間だけ待ちます（単位のない数は秒）", "waits for a while (a plain number means seconds)", "sleep(500 ms)", ""),
            e!("args", "args()", "コマンドラインでファイル名のあとに書いた言葉（lang run 合計.lang 3 4 なら [\"3\", \"4\"]）", "the words written after the file name on the command line (lang run sum.lang 3 4 gives [\"3\", \"4\"])", "args()", ""),
            e!("error", "error(value)", "エラーを起こします。try … catch で受け取れます", "raises an error, which try … catch can handle", r#"error("the file is empty")"#, ""),
        ],
    },
    Group {
        ja: "種類と変換",
        en: "Kinds and conversion",
        entries: &[
            e!("len", "len(x)", "文字数・要素の数", "the number of characters or items", r#"len("こんにちは")"#, "5"),
            e!("type", "type(x)", "値の種類: number, quantity, percent, string, list, map, bool, nil, function", "the kind of value: number, quantity, percent, string, list, map, bool, nil, function", "type(3 kg)", r#""quantity""#),
            e!("str", "str(x)", "文字列にします", "turns a value into text", "str(0.1 + 0.2)", r#""0.3""#),
            e!("num", "num(text)", "文字列を数にします（\"1,500円\" \"$12.50\" \"25%\" \"1時間30分\" も読めます。数でなければエラーです）", "reads a number from text (\"1,500\", \"$12.50\", \"25%\" and \"1 h 30 min\" work; anything that is no number is an error)", r#"num("1,500円")"#, "1500円"),
            e!("unit", "unit(x)", "単位を文字列で返します", "the unit, as text", "unit(31円/kWh)", r#""円/kWh""#),
            e!("value", "value(x, unit?)", "単位を外した数（unit を渡すと、その単位に換算してから）", "the number without its unit (converted to unit first, if given)", r#"value(1.5 km, "m")"#, "1500"),
            e!("approx", "approx(x)", "近似値（浮動小数点数）にします。速くなりますが誤差が出ます", "makes a number approximate (floating point): faster, but it can be slightly off", "approx(1 / 3)", "0.333333333333"),
            e!("exact", "exact(x)", "正確な数に戻します", "makes a number exact again", "exact(approx(0.1)) == 0.1", "true"),
        ],
    },
    Group {
        ja: "数",
        en: "Numbers",
        entries: &[
            e!("abs", "abs(x)", "絶対値", "the absolute value", "abs(-3 kg)", "3 kg"),
            e!("round", "round(x, digits?)", "四捨五入します（ちょうど半分は 0 から遠い方へ）。digits は小数点以下の桁数", "rounds to the nearest (halves away from zero); digits counts places after the point", "round(3.14159, 2)", "3.14"),
            e!("floor", "floor(x, digits?)", "切り捨てます（digits を負にすると十の位・百の位で）", "rounds down (negative digits round to tens, hundreds, …)", "floor(1234円, -2)", "1200円"),
            e!("ceil", "ceil(x, digits?)", "切り上げます", "rounds up", "ceil(7 / 2)", "4"),
            e!("sqrt", "sqrt(x)", "平方根（m² なら m になります）", "the square root (m² gives m)", "sqrt(16 m^2)", "4 m"),
            e!("sin", "sin(x)", "サイン。x は角度（30°）か、ラジアンの数", "the sine of an angle (30°) or of a number of radians", "sin(30°)", "0.5"),
            e!("cos", "cos(x)", "コサイン", "the cosine", "cos(60°)", "0.5"),
            e!("tan", "tan(x)", "タンジェント", "the tangent", "tan(45°)", "1"),
            e!("asin", "asin(x)", "アークサイン（答えはラジアン。degrees で角度にできます）", "the arcsine, in radians (degrees turns it into an angle)", "degrees(asin(0.5))", "30°"),
            e!("acos", "acos(x)", "アークコサイン（ラジアン）", "the arccosine, in radians", "degrees(acos(0))", "90°"),
            e!("atan", "atan(x)", "アークタンジェント（ラジアン）", "the arctangent, in radians", "degrees(atan(1))", "45°"),
            e!("atan2", "atan2(y, x)", "点 (x, y) の向き（ラジアン）", "the direction of the point (x, y), in radians", "degrees(atan2(1, -1))", "135°"),
            e!("degrees", "degrees(x)", "ラジアンの数を角度（°）にします", "turns a number of radians into an angle (°)", "degrees(pi)", "180°"),
            e!("radians", "radians(angle)", "角度をラジアンの数にします（単位のない数は度とみなします）", "turns an angle into a number of radians (a plain number counts as degrees)", "radians(180°)", "3.14159265359"),
            e!("log", "log(x, base?)", "対数（base を省くと自然対数）。x が base のちょうど何乗かなら正確に", "the logarithm (natural unless base is given); exact when x is a whole power of base", "log(1024, 2)", "10"),
            e!("exp", "exp(x)", "e の x 乗", "e to the power x", "exp(1)", "2.71828182846"),
            e!("gcd", "gcd(a, b, …)", "最大公約数", "the greatest common divisor", "gcd(12, 18)", "6"),
            e!("lcm", "lcm(a, b, …)", "最小公倍数", "the least common multiple", "lcm(4, 6)", "12"),
            e!("factorial", "factorial(n)", "階乗（n × (n−1) × … × 1。大きくても正確です）", "n × (n−1) × … × 1, exactly, however large", "factorial(20)", "2432902008176640000"),
            e!("hex", "hex(n)", "16 進数で書いた文字列", "the number written in hexadecimal, as text", "hex(255)", r#""0xff""#),
            e!("bin", "bin(n)", "2 進数で書いた文字列", "the number written in binary, as text", "bin(10)", r#""0b1010""#),
            e!("oct", "oct(n)", "8 進数で書いた文字列", "the number written in octal, as text", "oct(8)", r#""0o10""#),
            e!("bit_and", "bit_and(a, b)", "ビットごとの AND", "bitwise AND", "bit_and(0b1100, 0b1010)", "8"),
            e!("bit_or", "bit_or(a, b)", "ビットごとの OR", "bitwise OR", "bit_or(0b1100, 0b1010)", "14"),
            e!("bit_xor", "bit_xor(a, b)", "ビットごとの XOR", "bitwise XOR (exclusive or)", "bit_xor(0b1100, 0b1010)", "6"),
            e!("bit_not", "bit_not(a)", "すべてのビットを反転します（-a - 1 になります）", "flips every bit (gives -a - 1)", "bit_not(5)", "-6"),
            e!("shift_left", "shift_left(a, n)", "左に n ビットずらします（a × 2ⁿ）", "shifts left by n bits (a × 2ⁿ)", "shift_left(1, 10)", "1024"),
            e!("shift_right", "shift_right(a, n)", "右に n ビットずらします（2ⁿ で割って切り捨て）", "shifts right by n bits (divides by 2ⁿ, rounding down)", "shift_right(1024, 3)", "128"),
            e!("format", "format(x, digits?)", "3桁ごとに区切った文字列にします（digits は小数点以下の桁数）", "text with thousands separators (digits: places after the point)", "format(1234567.891, 2)", r#""1,234,567.89""#),
            e!("random", "random()", "0 以上 1 未満の乱数", "a random number from 0 up to (not including) 1", "random()", ""),
            e!("random_int", "random_int(a, b)", "a 以上 b 以下の整数の乱数", "a random whole number from a to b", "random_int(1, 6)", ""),
            e!("choice", "choice(list)", "ランダムに1つ選びます", "picks one item at random", r#"choice(["rock", "paper", "scissors"])"#, ""),
            e!("shuffle", "shuffle(list)", "リストをその場でランダムに並べ替えます", "shuffles a list in place", "cards = [1, 2, 3]; shuffle(cards)", ""),
        ],
    },
    Group {
        ja: "リスト",
        en: "Lists",
        entries: &[
            e!("push", "push(list, x, …)", "末尾に追加します", "adds items to the end", "xs = [1, 2]; push(xs, 3); xs", "[1, 2, 3]"),
            e!("pop", "pop(list, i?)", "最後（または i 番目）を取り除いて返します", "removes and returns the last item (or the i-th)", "pop([1, 2, 3])", "3"),
            e!("insert", "insert(list, i, x)", "i 番目に x を入れます", "puts x at position i", r#"xs = ["a", "c"]; insert(xs, 2, "b"); xs"#, r#"["a", "b", "c"]"#),
            e!("remove", "remove(list, i) / remove(map, key)", "i 番目（辞書ならそのキー）を取り除いて返します", "removes and returns the i-th item (or a map's key)", r#"remove(["a", "b", "c"], 1)"#, r#""a""#),
            e!("sort", "sort(list, f?, order?)", "その場で並べ替えます。f は比べる値、\"降順\" で大きい順（\"desc\"、\"descendente\" など、どの言葉でも書けます）", "sorts in place; f gives the value to compare, and \"desc\" puts the largest first (in any language: \"降順\", \"descendente\", \"décroissant\", …)", "xs = [3, 1, 2]; sort(xs); xs", "[1, 2, 3]"),
            e!("sorted", "sorted(list, f?, order?)", "並べ替えた新しいリスト（辞書ならキーを並べたもの）", "a sorted copy (for a map, its keys in order)", r#"sorted(["bb", "a", "ccc"], s => len(s))"#, r#"["a", "bb", "ccc"]"#),
            e!("reverse", "reverse(x)", "逆順にしたもの（文字列にも使えます）", "a reversed copy (works on text too)", "reverse([1, 2, 3])", "[3, 2, 1]"),
            e!("map", "map(list, f)", "各要素に f を使った結果のリスト", "applies f to every item", "map([1, 2, 3], x => x * 2)", "[2, 4, 6]"),
            e!("filter", "filter(list, f)", "f が真になる要素だけを残します", "keeps the items for which f is true", "filter([1, 2, 3, 4], x => x mod 2 == 0)", "[2, 4]"),
            e!("reduce", "reduce(list, f, start?)", "f(それまでの結果, 要素) で1つにまとめます", "combines the items with f(result so far, item)", "reduce([1, 2, 3, 4], (a, b) => a * b)", "24"),
            e!("sum", "sum(list, f?)", "合計（単位つきの値も足せます。文字列や無が混じっているとエラーです）", "the total (quantities with units work; a text or nil among the values is an error)", "sum([1200円, 800円, 1500円])", "3500円"),
            e!("avg", "avg(list, f?)", "平均（合計と同じく、数だけを計算します）", "the average (of numbers only, like sum)", "avg([80, 90, 100])", "90"),
            e!("min", "min(list, f?) / min(a, b, …)", "いちばん小さいもの（f を渡すとその値で比べます）", "the smallest (compared by f, if given)", "min(3 m, 250 cm)", "250 cm"),
            e!("max", "max(list, f?) / max(a, b, …)", "いちばん大きいもの", "the largest", r#"max(["apple", "fig"], s => len(s))"#, r#""apple""#),
            e!("count", "count(list, x?) / count(text, part)", "数えます（x に等しいもの、または条件 f に合うもの）", "counts the items (equal to x, or for which f is true)", r#"count("banana", "a")"#, "3"),
            e!("any", "any(list, f?)", "どれか1つでも真か", "whether any item (or f(item)) is true", "any([1, 2, 3], x => x > 2)", "true"),
            e!("all", "all(list, f?)", "すべて真か", "whether every item (or f(item)) is true", "all([1, 2, 3], x => x > 0)", "true"),
            e!("first", "first(list, n?)", "最初の要素（n を渡すと最初の n 個）", "the first item (or the first n)", "first([5, 6, 7])", "5"),
            e!("last", "last(list, n?)", "最後の要素（n を渡すと最後の n 個）", "the last item (or the last n)", "last([5, 6, 7], 2)", "[6, 7]"),
            e!("contains", "contains(x, value)", "含んでいるか（リスト・文字列・辞書のキー）", "whether x contains value (lists, text, map keys)", r#"contains("Lang", "an")"#, "true"),
            e!("index_of", "index_of(x, value)", "何番目にあるか（1 から数えます。なければ nil）", "the position of value, counting from 1 (nil if absent)", r#"index_of(["a", "b", "c"], "b")"#, "2"),
            e!("unique", "unique(list)", "重複を取り除きます（順番はそのまま）", "drops repeated items, keeping the order", "unique([1, 2, 2, 3, 1])", "[1, 2, 3]"),
            e!("union", "union(a, b)", "どちらかにある要素（重複なし、順番はそのまま）", "the items in either list (no repeats, order kept)", "union([1, 2], [2, 3])", "[1, 2, 3]"),
            e!("intersection", "intersection(a, b)", "両方にある要素", "the items that are in both lists", "intersection([1, 2, 3], [2, 3, 4])", "[2, 3]"),
            e!("difference", "difference(a, b)", "a にあって b にない要素", "the items of a that are not in b", "difference([1, 2, 3], [2])", "[1, 3]"),
            e!("zip", "zip(a, b, …)", "同じ位置の要素を組にします", "pairs up the items at the same position", r#"zip([1, 2], ["a", "b"])"#, r#"[[1, "a"], [2, "b"]]"#),
            e!("range", "range(n) / range(a, b, step?)", "1〜n、または a〜b の数（両端を含みます）", "the numbers 1 to n, or a to b (both ends included)", "range(0, 1, 0.25)", "[0, 0.25, 0.5, 0.75, 1]"),
        ],
    },
    Group {
        ja: "辞書",
        en: "Maps",
        entries: &[
            e!("keys", "keys(map)", "キーのリスト", "the list of keys", "keys({a: 1, b: 2})", r#"["a", "b"]"#),
            e!("values", "values(map)", "値のリスト", "the list of values", "values({a: 1, b: 2})", "[1, 2]"),
            e!("has", "has(map, key)", "キーがあるか", "whether the key is there", r#"has({a: 1}, "a")"#, "true"),
            e!("get", "get(map, key, default?)", "キーの値（なければ default か nil）", "the value for key (default, or nil, if it is missing)", r#"get({a: 1}, "b", 0)"#, "0"),
        ],
    },
    Group {
        ja: "文字列",
        en: "Text",
        entries: &[
            e!("upper", "upper(text)", "大文字にします", "to capital letters", r#"upper("abc")"#, r#""ABC""#),
            e!("lower", "lower(text)", "小文字にします", "to small letters", r#"lower("ABC")"#, r#""abc""#),
            e!("trim", "trim(text)", "前後の空白を取り除きます", "removes spaces at both ends", r#"trim("  hi  ")"#, r#""hi""#),
            e!("split", "split(text, sep?)", "sep で区切って分けます（省略すると空白で）", "splits at sep (at spaces if omitted)", r#"split("a,b,c", ",")"#, r#"["a", "b", "c"]"#),
            e!("split_lines", "split_lines(text)", "行ごとに分けます", "splits into lines", r#"split_lines("a\nb")"#, r#"["a", "b"]"#),
            e!("join", "join(list, sep?)", "つなげて1つの文字列にします", "joins the items into one text", r#"join(["a", "b", "c"], "-")"#, r#""a-b-c""#),
            e!("replace", "replace(text, old, new)", "old をすべて new に置き換えます", "replaces every old with new", r#"replace("2026/12/14", "/", "-")"#, r#""2026-12-14""#),
            e!("starts_with", "starts_with(text, start)", "start で始まるか", "whether text starts with start", r#"starts_with("report.lang", "report")"#, "true"),
            e!("ends_with", "ends_with(text, end)", "end で終わるか", "whether text ends with end", r#"ends_with("photo.jpg", ".png")"#, "false"),
            e!("chars", "chars(text)", "1文字ずつのリスト", "the list of characters", r#"chars("あいう")"#, r#"["あ", "い", "う"]"#),
            e!("code_point", "code_point(char)", "文字の番号（Unicode のコードポイント）", "the number of a character (its Unicode code point)", r#"code_point("A")"#, "65"),
            e!("from_code_point", "from_code_point(n)", "その番号の文字", "the character with that number", "from_code_point(12354)", r#""あ""#),
        ],
    },
    Group {
        ja: "日付と時刻",
        en: "Date and time",
        entries: &[
            e!("now", "now()", "いまの日時（year, month, day, hour, minute, second, weekday, text を持つ辞書。年・月・日・時・分・秒・曜日・文字列 など、どの言語の名前でも読めます）", "the current date and time: a map with year, month, day, hour, minute, second, weekday and text, which also answers to their names in the other languages (año, 年)", "now().hour", ""),
            e!("today", "today()", "今日の日付（\"2026-12-14\" の形）", "today's date as text like \"2026-12-14\"", "today()", ""),
        ],
    },
    Group {
        ja: "データ形式",
        en: "Data formats",
        entries: &[
            e!("json_parse", "json_parse(text)", "JSON を読んで値にします", "reads JSON into values", r#"json_parse("[1, 2.5, true, null]")"#, "[1, 2.5, true, nil]"),
            e!("json_text", "json_text(x, indent?)", "値を JSON の文字列にします（indent は true か字下げの幅）", "writes a value as JSON (indent: true or a width)", "print(json_text({a: [1, 2]}))", r#"{"a":[1,2]}"#),
        ],
    },
    Group {
        ja: "ファイルと環境（権限の宣言が必要）",
        en: "Files and environment (need a declared permission)",
        entries: &[
            e!("read_text", "read_text(path)", "ファイルの中身を文字列で読みます（UTF-8・Shift_JIS・UTF-16 のどれでも）", "reads a whole file as text (UTF-8, Shift_JIS or UTF-16)", r#"read_text("./data/memo.txt")"#, ""),
            e!("read_lines", "read_lines(path)", "ファイルを行のリストとして読みます", "reads a file as a list of lines", r#"read_lines("./data/memo.txt")"#, ""),
            e!("read_csv", "read_csv(path)", "CSV を読みます（1行目を見出しにした辞書のリスト）。数や金額は数に、007 のようなコードは文字列に、数の列の空のセルは無になります。Excel や銀行の Shift_JIS の CSV もそのまま読めます", "reads CSV as a list of maps keyed by the header row. Numbers and amounts become numbers, codes such as 007 stay text, and an empty cell among numbers is nil; Shift_JIS files from Excel or a bank work as they are", r#"read_csv("./data/家計簿.csv")"#, ""),
            e!("read_bytes", "read_bytes(path)", "ファイルをバイト（0〜255 の数）のリストとして読みます", "reads a file as a list of bytes (numbers from 0 to 255)", r#"read_bytes("./data/photo.png")"#, ""),
            e!("write_text", "write_text(path, text)", "ファイルに書きます（中身を置き換えます）", "writes text to a file (replacing what was there)", r#"write_text("./out/report.txt", "done")"#, ""),
            e!("append_text", "append_text(path, text)", "ファイルの最後に書き足します", "adds text to the end of a file", r#"append_text("./out/log.txt", "ok\n")"#, ""),
            e!("write_bytes", "write_bytes(path, bytes)", "バイト（0〜255 の数）のリストをファイルに書きます（中身を置き換えます）", "writes a list of bytes (numbers from 0 to 255) to a file, replacing what was there", r#"write_bytes("./out/data.bin", [0, 97, 115, 109])"#, ""),
            e!("write_csv", "write_csv(path, rows)", "辞書（またはリスト）のリストを CSV に書きます（無は空のセルになります）", "writes a list of maps (or lists) as CSV (nil becomes an empty cell)", r#"write_csv("./out/total.csv", [{item: "tea", price: 300}])"#, ""),
            e!("file_exists", "file_exists(path)", "ファイルがあるか", "whether the file exists", r#"file_exists("./data/memo.txt")"#, ""),
            e!("list_files", "list_files(folder?)", "フォルダの中の名前（名前順）", "the names in a folder, in order", r#"list_files("./data")"#, ""),
            e!("env", "env(name)", "環境変数の値（なければ nil）", "an environment variable (nil if it is not set)", r#"env("HOME")"#, ""),
        ],
    },
];

/// Every entry, in table order.
pub fn entries() -> impl Iterator<Item = &'static Entry> {
    GROUPS.iter().flat_map(|g| g.entries.iter())
}

/// The entry for a built-in function, by its name in any language.
pub fn find(name: &str) -> Option<&'static Entry> {
    let canonical = keywords::builtin_canonical(name).or_else(|| {
        // Another word for a function, or a verb form of one: 見せる, show.
        match crate::natural::resolve(name, &|_| false)?.target {
            crate::natural::Target::Builtin(c) => Some(c),
            crate::natural::Target::Own(_) => None,
        }
    })?;
    entries().find(|e| e.name == canonical)
}

/// The function's names in every language that has one.
fn names_of(canonical: &str) -> Vec<(&'static str, &'static str)> {
    match BUILTIN_NAMES.iter().find(|row| row[0] == canonical) {
        Some(row) => LANGS
            .iter()
            .zip(row.iter())
            .filter(|(_, n)| !n.is_empty())
            .map(|(l, n)| (*l, *n))
            .collect(),
        None => Vec::new(),
    }
}

/// A permission line as a program in `lang` writes it.
fn needs_example(cap: caps::CapKind, lang: &str) -> String {
    match cap {
        caps::CapKind::Env => caps::needs_line(cap, lang),
        _ => format!(
            "{} \"{}\"",
            caps::needs_line(cap, lang),
            if lang == "ja" {
                "フォルダ"
            } else {
                "folder"
            }
        ),
    }
}

/// What `lang help NAME` prints.
pub fn describe(e: &Entry, ja: bool) -> String {
    let mut s = format!("{}\n  {}\n", e.sig, if ja { e.ja } else { e.en });
    if let Some(cap) = caps::builtin_cap(e.name) {
        s.push_str(&if ja {
            format!(
                "  使うには、プログラムの先頭に「{}」と書きます\n",
                needs_example(cap, "ja")
            )
        } else {
            format!(
                "  needs a `needs {}` line at the top of the program\n",
                caps::cap_name(cap, "en")
            )
        });
    }
    if !e.example.is_empty() {
        s.push_str(&format!(
            "  {} {}{}\n",
            if ja { "例:" } else { "example:" },
            if ja {
                example_in(e, "ja")
            } else {
                e.example.to_string()
            },
            if e.result.is_empty() {
                String::new()
            } else {
                format!("  → {}", e.result)
            }
        ));
    }
    let names: Vec<String> = names_of(e.name)
        .iter()
        .map(|(l, n)| format!("{} ({})", n, keywords::lang_name(l)))
        .collect();
    s.push_str(&format!(
        "  {} {}\n",
        if ja { "名前:" } else { "names:" },
        names.join(", ")
    ));
    let other = crate::natural::synonyms_of(e.name);
    if !other.is_empty() {
        s.push_str(&format!(
            "  {} {}\n",
            if ja {
                "ほかの言い方:"
            } else {
                "other words:"
            },
            other.join(", ")
        ));
    }
    s
}

/// The example written in another language (the English one if that fails).
pub fn example_in(e: &Entry, lang: &'static str) -> String {
    let file = crate::diag::add_source("<example>", e.example);
    match crate::translate::translate(e.example, file, lang) {
        Ok(text) => text
            .lines()
            .filter(|l| keywords::pragma_langs(l).is_none())
            .collect::<Vec<_>>()
            .join("\n"),
        Err(_) => e.example.to_string(),
    }
}

fn code(s: &str) -> String {
    // A pipe would end the table cell.
    format!("`{}`", s.replace('|', "\\|"))
}

/// The whole of docs/reference.md.
pub fn markdown() -> String {
    let mut out = String::new();
    let mut line = |s: &str| {
        out.push_str(s);
        out.push('\n');
    };
    line("# Lang リファレンス / Reference");
    line("");
    line("<!-- このファイルは src/reference.rs から生成されます。直接編集せず、`UPDATE_DOCS=1 cargo test --test docs` で作り直してください。 -->");
    line("<!-- Generated from src/reference.rs: do not edit by hand; run `UPDATE_DOCS=1 cargo test --test docs`. -->");
    line("");
    line("英語のキーワードと関数名は、どの言語で書いたプログラムでも使えます。日本語・中国語・韓国語の言葉は文字から自動で有効になり、スペイン語・フランス語・ポルトガル語の言葉は1行目に `# lang: es` のように書くと有効になります。");
    line("");
    line("English keywords and function names work in every program. Japanese, Chinese and Korean words switch on by themselves when the program uses those scripts; Spanish, French and Portuguese words need a first line such as `# lang: es`.");
    line("");
    line("- [キーワード / Keywords](#キーワード--keywords)");
    line("- [組み込み関数 / Built-in functions](#組み込み関数--built-in-functions)");
    line("- [各言語での関数名 / Function names in each language](#各言語での関数名--function-names-in-each-language)");
    line("- [ほかの言い方 / Other words](#ほかの言い方--other-words)");
    line("");
    line("## キーワード / Keywords");
    line("");
    let header: Vec<&str> = LANGS.iter().map(|l| keywords::lang_name(l)).collect();
    line(&format!("| {} |", header.join(" | ")));
    line(&format!("|{}", "---|".repeat(LANGS.len())));
    for kw in keywords::ALL_KWS {
        let cells: Vec<String> = LANGS
            .iter()
            .map(|l| {
                let s = keywords::spellings(*kw, l);
                if s.is_empty() {
                    "—".to_string()
                } else {
                    s.iter().map(|w| code(w)).collect::<Vec<_>>().join(" / ")
                }
            })
            .collect();
        line(&format!("| {} |", cells.join(" | ")));
    }
    line("");
    line("日本語は語順に合わせて書けます: `もし 点 >= 60 なら { … }`、`x * 2 を 返す`、`3回 繰り返す { … }`、`それぞれ x を xs から { … }`。`なら` と `を` は省いてもかまいません。while にあたる単語はなく、条件の後ろに `の間` を付けて `点 < 100 の間 { … }` と書きます。1文字の言葉（スペイン語の y・o、ポルトガル語の e）は変数名とぶつかりやすいのでキーワードにしていません。代わりに `and`・`or` を使います。");
    line("");
    line("Japanese follows Japanese word order: `もし 点 >= 60 なら { … }`, `x * 2 を 返す`, `3回 繰り返す { … }`, `それぞれ x を xs から { … }`; `なら` and `を` may be left out. There is no word for *while*: put `の間` after the condition, as in `点 < 100 の間 { … }`. One-letter words (Spanish *y* and *o*, Portuguese *e*) are not keywords, because they clash with variable names; write `and` and `or` instead.");
    line("");
    line("## 組み込み関数 / Built-in functions");
    line("");
    line("🔒 の付いた関数は、プログラムの先頭で権限を宣言したときだけ使えます（例: `必要 ファイル.読む \"./data\"`、英語では `needs files.read \"./data\"`）。宣言のない使い方は、実行する前に `lang check` が見つけます。");
    line("");
    line("Functions marked 🔒 can only be used when the program declares the permission at the top (e.g. `needs files.read \"./data\"`); `lang check` finds any use that lacks one before the program runs.");
    line("");
    line("`lang help 関数名` でも同じ説明を読めます（どの言語の名前でも）。/ `lang help NAME` shows the same text, for a name in any language.");
    line("");
    for g in GROUPS {
        line(&format!("### {} / {}", g.ja, g.en));
        line("");
        line("| 関数 / Function | 説明 | Description | 例 / Example | 結果 / Result |");
        line("|---|---|---|---|---|");
        for e in g.entries {
            let lock = match caps::builtin_cap(e.name) {
                Some(c) => format!(" 🔒`{}`", caps::cap_name(c, "en")),
                None => String::new(),
            };
            line(&format!(
                "| {}{} | {} | {} | {} | {} |",
                code(e.sig),
                lock,
                e.ja.replace('|', "\\|"),
                e.en.replace('|', "\\|"),
                if e.example.is_empty() {
                    String::new()
                } else {
                    code(e.example)
                },
                if e.result.is_empty() {
                    String::new()
                } else {
                    code(e.result)
                }
            ));
        }
        line("");
    }
    line("## 各言語での関数名 / Function names in each language");
    line("");
    line(&format!("| {} |", header.join(" | ")));
    line(&format!("|{}", "---|".repeat(LANGS.len())));
    for e in entries() {
        let row = BUILTIN_NAMES
            .iter()
            .find(|r| r[0] == e.name)
            .expect("every entry has names");
        let cells: Vec<String> = row
            .iter()
            .map(|n| {
                if n.is_empty() {
                    "—".to_string()
                } else {
                    code(n)
                }
            })
            .collect();
        line(&format!("| {} |", cells.join(" | ")));
    }
    line("");
    line("— の欄は英語の名前を使います。/ Where a cell shows —, use the English name.");
    line("");
    line("## ほかの言い方 / Other words");
    line("");
    line("関数を呼ぶときは、上の名前のほかに次の言い方も使えます（自分で同じ名前を定義していなければ）。動詞の形（`表示する`、`表示して`、`見せて`、`출력하세요`、`imprime`）も、`「こんにちは」を表示する` のような助詞を使った文も読めます。いつもの書き方に直した版は `lang fix ファイル --standard` で見られます。");
    line("");
    line("When calling a function, these words work too (unless the program defines the same name). Verb forms (`表示する`, `表示して`, `출력하세요`, `imprime`) and sentences with particles (`「こんにちは」を表示する`) are read as well. `lang fix FILE --standard` shows the program written the usual way.");
    line("");
    line("| 関数 / Function | ほかの言い方 / Other words |");
    line("|---|---|");
    for e in entries() {
        let other = crate::natural::synonyms_of(e.name);
        if !other.is_empty() {
            let words: Vec<String> = other.iter().map(|w| code(w)).collect();
            line(&format!("| {} | {} |", code(e.name), words.join(", ")));
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_builtin_is_documented_once() {
        let documented: Vec<&str> = entries().map(|e| e.name).collect();
        for row in BUILTIN_NAMES {
            let n = documented.iter().filter(|d| **d == row[0]).count();
            assert_eq!(n, 1, "{} is documented {} times", row[0], n);
        }
        assert_eq!(documented.len(), BUILTIN_NAMES.len());
    }

    #[test]
    fn signatures_start_with_the_name() {
        for e in entries() {
            assert!(e.sig.starts_with(&format!("{}(", e.name)), "{}", e.sig);
        }
    }

    #[test]
    fn find_works_in_every_language() {
        assert_eq!(find("表示").map(|e| e.name), Some("print"));
        assert_eq!(find("打印").map(|e| e.name), Some("print"));
        assert_eq!(find("imprimir").map(|e| e.name), Some("print"));
        assert!(find("no_such_function").is_none());
        assert_eq!(find("見せる").map(|e| e.name), Some("print"));
        assert_eq!(find("show").map(|e| e.name), Some("print"));
        assert_eq!(find("表示して").map(|e| e.name), Some("print"));
        assert!(describe(find("print").unwrap(), false).contains("other words: show"));
        assert!(describe(find("read_csv").unwrap(), true).contains("必要 ファイル.読む"));
        assert!(describe(find("read_csv").unwrap(), false).contains("needs files.read"));
    }
}
