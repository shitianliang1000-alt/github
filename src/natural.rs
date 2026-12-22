//! Natural wording: the many ways people say the same thing.
//!
//! * Other words for a built-in function: `見せる(x)` and `show(x)` print,
//!   `xs.append(4)` adds to a list (the table `SYNONYMS`).
//! * Verb endings, on built-in functions and on your own: `表示する(x)`,
//!   `表示して(x)`, `見せて(x)`, `출력하세요(x)`, `imprime(x)`,
//!   `affichez(x)` (`base_forms`).
//! * Japanese and Korean sentences that name things first and mark them
//!   with particles: `「こんにちは」を表示する`, `リスト に 5 を 追加する`,
//!   `"안녕"을 출력하세요`. The parser reads them (with `particle` and
//!   `arrange`); words written together, like `リストに5`, are taken
//!   apart with `split_glued`, and `人の名前` with `split_no`.
//!
//! A word is read this way only when it is not a name already: your own
//! names and the built-in names always come first.

use crate::keywords;

/// Other words for built-in functions: (canonical name, language, words).
/// None of them is a built-in name or a keyword in any language.
pub const SYNONYMS: &[(&str, &str, &[&str])] = &[
    (
        "print",
        "en",
        &[
            "show",
            "display",
            "say",
            "echo",
            "puts",
            "println",
            "output",
            "writeln",
            "write_line",
        ],
    ),
    (
        "print",
        "ja",
        &["見せる", "出力", "書き出す", "プリント", "言う"],
    ),
    ("print", "zh", &["显示", "顯示", "输出", "輸出", "展示"]),
    (
        "print",
        "ko",
        &["보여주기", "보이기", "표시", "인쇄", "말하기"],
    ),
    (
        "print",
        "es",
        &["muestra", "muestre", "enseñar", "escribir"],
    ),
    ("print", "fr", &["montrer", "imprimer", "écrire", "ecrire"]),
    ("print", "pt", &["exibir", "exiba", "escrever"]),
    (
        "input",
        "en",
        &["ask", "prompt", "read_line", "readline", "gets"],
    ),
    ("input", "ja", &["聞く", "尋ねる", "受け取る"]),
    ("input", "zh", &["询问", "詢問", "读入", "讀入"]),
    ("input", "ko", &["묻기", "질문", "입력받기"]),
    ("input", "es", &["preguntar", "pedir"]),
    ("input", "fr", &["demander"]),
    ("input", "pt", &["perguntar"]),
    ("len", "en", &["length", "size", "strlen"]),
    (
        "len",
        "ja",
        &["個数", "要素数", "文字数", "大きさ", "サイズ"],
    ),
    ("len", "zh", &["長度", "大小", "个数", "個數"]),
    ("len", "ko", &["크기", "개수"]),
    ("len", "es", &["tamaño", "largo"]),
    ("len", "fr", &["taille"]),
    ("len", "pt", &["comprimento"]),
    ("push", "en", &["append", "add", "push_back"]),
    ("push", "ja", &["加える", "付け加える", "付け足す"]),
    ("push", "zh", &["加入", "附加"]),
    ("push", "ko", &["넣기", "붙이기"]),
    ("push", "es", &["añadir", "anadir"]),
    ("push", "fr", &["rajouter"]),
    ("push", "pt", &["acrescentar", "anexar"]),
    ("remove", "en", &["delete", "erase"]),
    ("remove", "ja", &["消す", "取り除く", "除く"]),
    ("remove", "zh", &["移除", "去掉", "刪除"]),
    ("remove", "ko", &["제거", "지우기"]),
    ("remove", "es", &["quitar", "borrar"]),
    ("remove", "fr", &["enlever", "effacer"]),
    ("remove", "pt", &["excluir", "apagar"]),
    ("sort", "ja", &["並び替え", "並べる", "ソート", "整列"]),
    ("sort", "zh", &["排列"]),
    ("sort", "fr", &["ordonner", "classer"]),
    ("sort", "pt", &["classificar"]),
    ("sum", "en", &["total"]),
    ("sum", "ja", &["総和", "総計"]),
    ("sum", "zh", &["总和", "總和", "合计"]),
    ("sum", "ko", &["총합"]),
    ("sum", "es", &["sumar"]),
    ("sum", "fr", &["additionner"]),
    ("sum", "pt", &["somar"]),
    ("avg", "en", &["average", "mean"]),
    ("avg", "ja", &["平均値"]),
    ("avg", "ko", &["평균값"]),
    ("avg", "es", &["media"]),
    ("max", "ja", &["最大値"]),
    ("max", "ko", &["최댓값"]),
    ("min", "ja", &["最小値"]),
    ("min", "ko", &["최솟값"]),
    ("round", "ja", &["丸める"]),
    ("random", "en", &["rand"]),
    ("random", "ja", &["ランダム"]),
    ("random", "ko", &["랜덤"]),
    ("str", "en", &["string", "to_string", "toString"]),
    ("num", "en", &["number", "to_number", "parse_number"]),
    (
        "upper",
        "en",
        &["uppercase", "upcase", "to_upper", "toUpperCase"],
    ),
    (
        "lower",
        "en",
        &["lowercase", "downcase", "to_lower", "toLowerCase"],
    ),
    ("trim", "en", &["strip"]),
    ("contains", "en", &["includes"]),
    ("index_of", "en", &["index", "indexOf"]),
    ("starts_with", "en", &["startswith", "startsWith"]),
    ("ends_with", "en", &["endswith", "endsWith"]),
    ("reverse", "en", &["reversed"]),
    (
        "code_point",
        "en",
        &["ord", "codePointAt", "char_code", "charCodeAt"],
    ),
    (
        "from_code_point",
        "en",
        &["chr", "fromCodePoint", "fromCharCode"],
    ),
    ("read_text", "en", &["read_file", "readFile"]),
    ("read_text", "ja", &["読む"]),
    ("write_text", "en", &["write_file", "writeFile"]),
    ("write_text", "ja", &["書き込む"]),
    ("append_text", "ja", &["追記"]),
    ("sleep", "en", &["wait", "pause"]),
    ("sleep", "ja", &["待機"]),
    ("exit", "en", &["quit"]),
    ("type", "en", &["typeof", "type_of"]),
];

/// The built-in function another word stands for, and the language the
/// word belongs to: "show" → (print, en), "見せる" → (print, ja).
pub fn synonym(word: &str) -> Option<(&'static str, &'static str)> {
    SYNONYMS
        .iter()
        .find(|(_, _, words)| words.contains(&word))
        .map(|(c, l, _)| (*c, *l))
}

/// The other words for a built-in function, in every language.
pub fn synonyms_of(canonical: &str) -> Vec<&'static str> {
    SYNONYMS
        .iter()
        .filter(|(c, _, _)| *c == canonical)
        .flat_map(|(_, _, words)| words.iter().copied())
        .collect()
}

/// What a word that is not a name stands for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Target {
    /// One of the program's own names.
    Own(String),
    /// A built-in function (its canonical name).
    Builtin(&'static str),
}

/// How a word was read: what it stands for, and the usual way to write it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Reading {
    pub target: Target,
    /// The name to write instead: 表示する → 表示, show → print.
    pub standard: String,
}

/// Read a word that is not a name as a function: an other word for a
/// built-in, or a verb with an ending (表示して, 見せて, 출력하세요,
/// imprime). `own` tells whether the program defines a name.
pub fn resolve(word: &str, own: &dyn Fn(&str) -> bool) -> Option<Reading> {
    if let Some((c, lang)) = synonym(word) {
        return Some(Reading {
            target: Target::Builtin(c),
            standard: keywords::builtin_in(c, lang).to_string(),
        });
    }
    for base in base_forms(word) {
        if base == word {
            continue;
        }
        if own(&base) {
            return Some(Reading {
                target: Target::Own(base.clone()),
                standard: base,
            });
        }
        if let Some(c) = keywords::builtin_canonical(&base) {
            return Some(Reading {
                target: Target::Builtin(c),
                standard: base,
            });
        }
        if let Some((c, lang)) = synonym(&base) {
            return Some(Reading {
                target: Target::Builtin(c),
                standard: keywords::builtin_in(c, lang).to_string(),
            });
        }
    }
    None
}

/// Kana rows of the Japanese verb endings: the u, i, e and o forms of
/// each consonant (書く, 書き, 書け, 書こ).
const ROWS: &[[char; 4]] = &[
    ['く', 'き', 'け', 'こ'],
    ['ぐ', 'ぎ', 'げ', 'ご'],
    ['す', 'し', 'せ', 'そ'],
    ['つ', 'ち', 'て', 'と'],
    ['ぬ', 'に', 'ね', 'の'],
    ['ふ', 'ひ', 'へ', 'ほ'],
    ['ぶ', 'び', 'べ', 'ぼ'],
    ['む', 'み', 'め', 'も'],
    ['る', 'り', 'れ', 'ろ'],
    ['う', 'い', 'え', 'お'],
];

/// The u form of a kana in row form `from` (1 = i, 2 = e, 3 = o).
fn to_u(c: char, from: usize) -> Option<char> {
    ROWS.iter().find(|r| r[from] == c).map(|r| r[0])
}

/// The i form of a kana in the u row (書く → 書き).
fn to_i(c: char) -> Option<char> {
    ROWS.iter().find(|r| r[0] == c).map(|r| r[1])
}

/// `word` without its last `n` characters.
fn drop_chars(word: &str, n: usize) -> &str {
    match word.char_indices().rev().nth(n.saturating_sub(1)) {
        Some((i, _)) if n > 0 => &word[..i],
        _ if n == 0 => word,
        _ => "",
    }
}

fn last_char(word: &str) -> Option<char> {
    word.chars().last()
}

/// Endings that make a verb of a noun: 表示する, 表示して, 表示します.
const SURU: &[&str] = &[
    "してください",
    "してくれ",
    "しなさい",
    "しましょう",
    "すること",
    "させる",
    "します",
    "しよう",
    "しろ",
    "せよ",
    "して",
    "する",
];

/// Endings that turn a Korean noun into a verb: 출력하세요, 출력해.
const HA: &[&str] = &[
    "해주십시오",
    "해주세요",
    "하십시오",
    "해줘요",
    "하세요",
    "합니다",
    "하시오",
    "해줘",
    "해요",
    "해라",
    "하기",
    "하다",
    "하라",
    "하자",
    "한다",
    "하고",
    "해",
];

/// Korean endings of 주다 (to give, as in "show me"): 보여주세요 → 보여주기.
const JU: &[&str] = &[
    "주십시오",
    "주세요",
    "줍니다",
    "줘요",
    "주다",
    "주라",
    "주자",
    "줘",
];

/// The plain forms a word may be a conjugation of, most likely first:
/// 表示して → 表示; 見せて → 見せる; 取り出して → 取り出す;
/// 출력하세요 → 출력; imprime → imprimir; affichez → afficher.
pub fn base_forms(word: &str) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    let push = |s: String, out: &mut Vec<String>| {
        if !s.is_empty() && s != word && !out.contains(&s) {
            out.push(s);
        }
    };
    if word.chars().any(|c| ('\u{3040}'..='\u{30FF}').contains(&c)) {
        for f in japanese_forms(word) {
            push(f, &mut out);
        }
    }
    if word.chars().any(|c| ('\u{AC00}'..='\u{D7AF}').contains(&c)) {
        for f in korean_forms(word) {
            push(f, &mut out);
        }
    }
    if word.chars().all(|c| c.is_alphabetic() || c == '_') && word.chars().any(|c| c.is_ascii()) {
        for f in latin_forms(word) {
            push(f, &mut out);
        }
    }
    out
}

fn japanese_forms(word: &str) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    // Polite requests and suggestions become the plain te or masu form.
    let mut words = vec![word.to_string()];
    for (from, to) in [
        ("てください", "て"),
        ("でください", "で"),
        ("てくれ", "て"),
        ("でくれ", "で"),
        ("なさい", "ます"),
        ("ましょう", "ます"),
    ] {
        if let Some(stem) = word.strip_suffix(from) {
            if !stem.is_empty() {
                words.push(format!("{}{}", stem, to));
            }
        }
    }
    for w in &words {
        // 表示する, 表示して, 表示しなさい → 表示
        for end in SURU {
            if let Some(stem) = w.strip_suffix(end) {
                if !stem.is_empty() {
                    out.push(stem.to_string());
                }
            }
        }
        let mut dict: Vec<String> = Vec::new();
        // The te form: 書いて, 泳いで, 出して, 待って, 読んで, 見せて.
        let te: &[(&str, &[&str])] = &[
            ("いて", &["く"]),
            ("いで", &["ぐ"]),
            ("して", &["す"]),
            ("って", &["う", "つ", "る"]),
            ("んで", &["む", "ぶ", "ぬ"]),
            ("て", &["る"]),
        ];
        for (end, bases) in te {
            if let Some(stem) = w.strip_suffix(end) {
                if !stem.is_empty() {
                    for b in *bases {
                        dict.push(format!("{}{}", stem, b));
                    }
                    break;
                }
            }
        }
        // The masu form: 見せます → 見せる, 書きます → 書く.
        if let Some(stem) = w.strip_suffix("ます") {
            if !stem.is_empty() {
                dict.push(format!("{}る", stem));
                if let Some(u) = last_char(stem).and_then(|c| to_u(c, 1)) {
                    dict.push(format!("{}{}", drop_chars(stem, 1), u));
                }
            }
        }
        // Commands and suggestions: 見せろ, 書け, 見せよう, 書こう.
        if let Some(stem) = w.strip_suffix("よう") {
            if !stem.is_empty() {
                dict.push(format!("{}る", stem));
            }
        } else if let Some(stem) = w.strip_suffix('う') {
            if let Some(u) = last_char(stem).and_then(|c| to_u(c, 3)) {
                dict.push(format!("{}{}", drop_chars(stem, 1), u));
            }
        }
        if let Some(stem) = w.strip_suffix('ろ').or_else(|| w.strip_suffix('よ')) {
            if !stem.is_empty() {
                dict.push(format!("{}る", stem));
            }
        }
        if let Some(u) = last_char(w).and_then(|c| to_u(c, 2)) {
            if w.chars().count() > 1 {
                dict.push(format!("{}{}", drop_chars(w, 1), u));
            }
        }
        // A word already in its plain form names its noun too:
        // 並べ替える → 並べ替え, 取り出す → 取り出し.
        dict.push(w.clone());
        for d in dict {
            if &d != w {
                out.push(d.clone());
            }
            if let Some(stem) = d.strip_suffix('る') {
                if !stem.is_empty() {
                    out.push(stem.to_string());
                }
            }
            if let Some(i) = last_char(&d).and_then(to_i) {
                if d.chars().count() > 1 {
                    out.push(format!("{}{}", drop_chars(&d, 1), i));
                }
            }
        }
    }
    // Making something into something: 数値にする → 数値, 文字列に変換 → 文字列.
    let mut more = Vec::new();
    for w in words.iter().chain(out.iter()) {
        for end in ["に変換", "に変える", "に変えて", "に"] {
            if let Some(stem) = w.strip_suffix(end) {
                if !stem.is_empty() {
                    more.push(stem.to_string());
                }
            }
        }
    }
    out.extend(more);
    out
}

fn korean_forms(word: &str) -> Vec<String> {
    let mut out = Vec::new();
    for end in HA {
        if let Some(stem) = word.strip_suffix(end) {
            if !stem.is_empty() {
                out.push(stem.to_string());
                break;
            }
        }
    }
    for end in JU {
        if let Some(stem) = word.strip_suffix(end) {
            if !stem.is_empty() {
                out.push(format!("{}주기", stem));
                break;
            }
        }
    }
    for end in ["으세요", "세요", "어요", "아요", "다"] {
        if let Some(stem) = word.strip_suffix(end) {
            if !stem.is_empty() {
                out.push(format!("{}기", stem));
                break;
            }
        }
    }
    out
}

fn latin_forms(word: &str) -> Vec<String> {
    let mut out = Vec::new();
    let lower = word.to_lowercase();
    if lower != word {
        out.push(lower.clone());
    }
    let w = lower.as_str();
    let mut ends = |end: &str, adds: &[&str]| {
        if let Some(stem) = w.strip_suffix(end) {
            if stem.chars().count() >= 2 {
                for a in adds {
                    out.push(format!("{}{}", stem, a));
                }
            }
        }
    };
    // Spanish and Portuguese: imprime → imprimir, ordena → ordenar,
    // mostre → mostrar; French: affiche → afficher, choisis → choisir.
    ends("iendo", &["er", "ir"]);
    ends("ando", &["ar"]);
    ends("issez", &["ir"]);
    ends("issons", &["ir"]);
    ends("ez", &["er"]);
    ends("ons", &["er"]);
    ends("ad", &["ar"]);
    ends("ed", &["er"]);
    ends("id", &["ir"]);
    ends("is", &["ir"]);
    ends("a", &["ar", "ir", "er"]);
    ends("e", &["ir", "er", "ar"]);
    ends("an", &["ar"]);
    ends("en", &["er", "ir"]);
    // écris → écrire, lis → lire; English: prints → print.
    ends("s", &["re", ""]);
    out
}

/// What a particle says about the word before it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Role {
    /// を 을 를: the thing acted on.
    Object,
    /// に へ 에 에게 로 으로: where it goes.
    Goal,
    /// から 에서: where it comes from.
    Source,
    /// と 와 과: together with.
    With,
    /// で: where or by what.
    Place,
    /// まで: up to.
    Until,
}

/// Japanese and Korean particles that mark the parts of a sentence.
pub const PARTICLES: &[(&str, Role)] = &[
    ("を", Role::Object),
    ("に", Role::Goal),
    ("へ", Role::Goal),
    ("から", Role::Source),
    ("と", Role::With),
    ("で", Role::Place),
    ("まで", Role::Until),
    ("을", Role::Object),
    ("를", Role::Object),
    ("에게", Role::Goal),
    ("에", Role::Goal),
    ("으로", Role::Goal),
    ("로", Role::Goal),
    ("에서", Role::Source),
    ("와", Role::With),
    ("과", Role::With),
];

/// The role of a particle.
pub fn particle(word: &str) -> Option<Role> {
    PARTICLES.iter().find(|(p, _)| *p == word).map(|(_, r)| *r)
}

/// A particle that starts a word, and the rest: と表示する → (と, 表示する).
pub fn leading_particle(word: &str) -> Option<(&'static str, Role, &str)> {
    PARTICLES
        .iter()
        .filter(|(p, _)| word.len() > p.len() && word.starts_with(p))
        .max_by_key(|(p, _)| p.len())
        .map(|(p, r)| (*p, *r, &word[p.len()..]))
}

/// A particle that ends a word, and the rest: 変数를 → (변수, 를).
pub fn trailing_particle(word: &str) -> Option<(&str, &'static str, Role)> {
    PARTICLES
        .iter()
        .filter(|(p, _)| word.len() > p.len() && word.ends_with(p))
        .max_by_key(|(p, _)| p.len())
        .map(|(p, r)| (&word[..word.len() - p.len()], *p, *r))
}

/// Words after a verb that only make it polite: 表示 する, 출력 하세요.
pub const HELPERS: &[&str] = &[
    "する",
    "して",
    "します",
    "しなさい",
    "してください",
    "しろ",
    "せよ",
    "しよう",
    "しましょう",
    "하기",
    "하다",
    "해",
    "해요",
    "하세요",
    "해주세요",
    "합니다",
    "하라",
    "해라",
    "하자",
];

/// Which argument each particle marks, for built-ins whose arguments have
/// roles. Others take their arguments in the order they are written.
const FRAMES: &[(&str, &[(Role, usize)])] = &[
    ("push", &[(Role::Goal, 0), (Role::Object, 1)]),
    ("remove", &[(Role::Source, 0), (Role::Object, 1)]),
    ("write_text", &[(Role::Goal, 0), (Role::Object, 1)]),
    ("append_text", &[(Role::Goal, 0), (Role::Object, 1)]),
];

/// The order to pass arguments to a built-in, from the particles that
/// mark them: `arrange("push", [Object, Goal])` (5 を リスト に 追加) →
/// `[1, 0]`: the second one written goes first. `None` keeps the order
/// they are written in.
pub fn arrange(canonical: &str, roles: &[Role]) -> Option<Vec<usize>> {
    let frame = FRAMES.iter().find(|(c, _)| *c == canonical)?.1;
    let mut order = vec![usize::MAX; roles.len()];
    for (i, r) in roles.iter().enumerate() {
        let slot = frame.iter().find(|(fr, _)| fr == r)?.1;
        if slot >= order.len() || order[slot] != usize::MAX {
            return None;
        }
        order[slot] = i;
    }
    Some(order)
}

/// A part of a word that was written without spaces.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Piece {
    /// One of the program's names.
    Name,
    /// Digits.
    Number,
    /// A particle and what it marks.
    Particle(Role),
}

/// Take apart a word that is not a name but runs names, numbers and
/// particles together: リストに5 → リスト, に, 5; 변수를 → 변수, 를.
/// Each piece is (start, end, kind), in bytes from the word's start.
/// `own` tells whether the program defines a name.
pub fn split_glued(word: &str, own: &dyn Fn(&str) -> bool) -> Option<Vec<(usize, usize, Piece)>> {
    fn operand(word: &str, at: usize, own: &dyn Fn(&str) -> bool) -> Vec<(usize, Piece)> {
        let rest = &word[at..];
        let mut found = Vec::new();
        let digits: usize = rest
            .char_indices()
            .take_while(|(_, c)| c.is_ascii_digit())
            .map(|(i, c)| i + c.len_utf8())
            .last()
            .unwrap_or(0);
        if digits > 0 {
            found.push((at + digits, Piece::Number));
        }
        // Longest names first.
        let ends: Vec<usize> = rest.char_indices().map(|(i, c)| i + c.len_utf8()).collect();
        for end in ends.into_iter().rev() {
            if own(&rest[..end]) {
                found.push((at + end, Piece::Name));
            }
        }
        found
    }
    fn go(
        word: &str,
        at: usize,
        own: &dyn Fn(&str) -> bool,
        out: &mut Vec<(usize, usize, Piece)>,
    ) -> bool {
        for (end, kind) in operand(word, at, own) {
            out.push((at, end, kind));
            if end == word.len() {
                if out.iter().any(|p| matches!(p.2, Piece::Particle(_))) {
                    return true;
                }
            } else {
                let rest = &word[end..];
                let mut ps: Vec<&(&str, Role)> = PARTICLES
                    .iter()
                    .filter(|(p, _)| rest.starts_with(p))
                    .collect();
                ps.sort_by_key(|(p, _)| std::cmp::Reverse(p.len()));
                for (p, r) in ps {
                    out.push((end, end + p.len(), Piece::Particle(*r)));
                    if end + p.len() == word.len() || go(word, end + p.len(), own, out) {
                        return true;
                    }
                    out.pop();
                }
            }
            out.pop();
        }
        false
    }
    let mut out = Vec::new();
    if go(word, 0, own, &mut out) {
        Some(out)
    } else {
        None
    }
}

/// `人の名前`, `リストの長さ`: one of the program's names, の, and the
/// field or function to take of it, maybe again (会社の社長の名前).
/// Gives the byte offsets of the の that join the parts.
pub fn split_no(
    word: &str,
    own: &dyn Fn(&str) -> bool,
    member: &dyn Fn(&str) -> bool,
) -> Option<Vec<usize>> {
    const NO: &str = "の";
    let joints: Vec<usize> = word.match_indices(NO).map(|(i, _)| i).collect();
    // The longest name of the program's own that the word starts with.
    for (k, &first) in joints.iter().enumerate().rev() {
        if !own(&word[..first]) {
            continue;
        }
        let mut cuts = vec![first];
        let mut ok = true;
        let mut from = first + NO.len();
        for &next in &joints[k + 1..] {
            let part = &word[from..next];
            if part.is_empty() {
                ok = false;
                break;
            }
            if member(part) {
                cuts.push(next);
                from = next + NO.len();
            }
        }
        let last = &word[from..];
        if ok && !last.is_empty() && member(last) {
            return Some(cuts);
        }
    }
    None
}

/// Is this word a field or a function of something: one of the program's
/// names, a built-in, or another word for one?
pub fn is_member_word(word: &str, own: &dyn Fn(&str) -> bool) -> bool {
    own(word) || keywords::builtin_canonical(word).is_some() || resolve(word, own).is_some()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn none(_: &str) -> bool {
        false
    }

    fn std(word: &str) -> Option<String> {
        resolve(word, &none).map(|r| r.standard)
    }

    #[test]
    fn other_words() {
        assert_eq!(std("見せる").as_deref(), Some("表示"));
        assert_eq!(std("show").as_deref(), Some("print"));
        assert_eq!(std("append").as_deref(), Some("push"));
        assert_eq!(std("muestra").as_deref(), Some("imprimir"));
        assert_eq!(std("exibir").as_deref(), Some("mostrar"));
        assert_eq!(std("nothing_like_it"), None);
    }

    #[test]
    fn verb_endings() {
        for (word, standard) in [
            ("表示する", "表示"),
            ("表示して", "表示"),
            ("表示しなさい", "表示"),
            ("表示してください", "表示"),
            ("表示します", "表示"),
            ("見せて", "表示"),
            ("見せます", "表示"),
            ("見せろ", "表示"),
            ("取り出して", "取り出す"),
            ("並べ替えて", "並べ替え"),
            ("並べ替える", "並べ替え"),
            ("数えて", "数える"),
            ("選んで", "選ぶ"),
            ("待って", "待つ"),
            ("数値にする", "数値"),
            ("文字列に変換", "文字列"),
            ("출력하세요", "출력"),
            ("출력해", "출력"),
            ("정렬하기", "정렬"),
            ("보여주세요", "출력"),
            ("imprime", "imprimir"),
            ("imprima", "imprimir"),
            ("ordena", "ordenar"),
            ("mostra", "mostrar"),
            ("affiche", "afficher"),
            ("affichez", "afficher"),
            ("trie", "trier"),
            ("écris", "afficher"),
            ("Print", "print"),
        ] {
            assert_eq!(std(word).as_deref(), Some(standard), "{}", word);
        }
    }

    #[test]
    fn own_names_come_first() {
        let own = |n: &str| n == "挨拶";
        let r = resolve("挨拶する", &own).unwrap();
        assert_eq!(r.target, Target::Own("挨拶".into()));
        assert_eq!(r.standard, "挨拶");
    }

    #[test]
    fn particles_and_frames() {
        assert_eq!(particle("を"), Some(Role::Object));
        assert_eq!(particle("에서"), Some(Role::Source));
        assert_eq!(
            leading_particle("と表示する"),
            Some(("と", Role::With, "表示する"))
        );
        assert_eq!(
            trailing_particle("변수를"),
            Some(("변수", "를", Role::Object))
        );
        assert_eq!(
            arrange("push", &[Role::Goal, Role::Object]),
            Some(vec![0, 1])
        );
        assert_eq!(
            arrange("push", &[Role::Object, Role::Goal]),
            Some(vec![1, 0])
        );
        assert_eq!(arrange("push", &[Role::Object]), None);
        assert_eq!(arrange("print", &[Role::Object]), None);
    }

    #[test]
    fn glued_words() {
        let own = |n: &str| matches!(n, "リスト" | "変数" | "변수");
        let p = split_glued("リストに5", &own).unwrap();
        assert_eq!(
            p,
            vec![
                (0, 9, Piece::Name),
                (9, 12, Piece::Particle(Role::Goal)),
                (12, 13, Piece::Number),
            ]
        );
        let p = split_glued("변수를", &own).unwrap();
        assert_eq!(p.len(), 2);
        assert!(split_glued("リスト", &own).is_none());
        assert!(split_glued("おにぎり", &own).is_none());
    }

    #[test]
    fn possessive_no() {
        let own = |n: &str| matches!(n, "人" | "会社" | "今日の天気");
        let member = |n: &str| is_member_word(n, &own) || matches!(n, "名前" | "社長");
        assert_eq!(split_no("人の名前", &own, &member), Some(vec![3]));
        assert_eq!(
            split_no("会社の社長の名前", &own, &member),
            Some(vec![6, 15])
        );
        assert_eq!(split_no("今日の天気の長さ", &own, &member), Some(vec![15]));
        assert_eq!(split_no("犬の名前", &own, &member), None);
    }

    #[test]
    fn other_words_are_free() {
        let all = keywords::all_spellings();
        let mut seen: std::collections::HashMap<&str, &str> = Default::default();
        for (c, lang, words) in SYNONYMS {
            assert!(keywords::LANGS.contains(lang), "{}", lang);
            assert!(keywords::builtin_canonical(c) == Some(*c), "{}", c);
            for w in *words {
                assert!(
                    keywords::builtin_canonical(w).is_none(),
                    "{} is a built-in",
                    w
                );
                assert!(!all.contains(w), "{} is a keyword", w);
                if let Some(prev) = seen.insert(w, c) {
                    assert_eq!(prev, *c, "{} means two things", w);
                }
            }
        }
    }
}
