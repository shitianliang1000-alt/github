//! Keywords and built-in names in many human languages.
//!
//! English keywords are always available. Japanese, Chinese and Korean
//! keywords switch on automatically when the source contains those
//! scripts; Spanish, French and Portuguese need a pragma such as
//! `# lang: es` (their keywords are ordinary words that could otherwise
//! clash with variable names).

use std::collections::HashMap;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Kw {
    Let,
    Var,
    Fn,
    Return,
    If,
    /// Optional filler after an `if` condition: `もし x > 0 なら { … }`.
    Then,
    Else,
    While,
    /// Optional filler after a loop condition: `x < 10 の間 { … }`.
    During,
    Repeat,
    For,
    In,
    /// Optional particle: `それぞれ x を リスト から { … }`.
    Wo,
    True,
    False,
    Nil,
    And,
    Or,
    Not,
    Break,
    Continue,
    Test,
    Expect,
    Needs,
    Try,
    Catch,
    Throw,
    Import,
    As,
    To,
    Mod,
    /// `class Account { … }`
    Class,
    /// `self` in a method: the object it was called on.
    SelfRef,
    /// `match x { 1 => …, else => … }`
    Match,
    /// `try { } catch e { } finally { }`
    Finally,
}

/// Every keyword, in a sensible order for tables.
pub const ALL_KWS: &[Kw] = &[
    Kw::Let,
    Kw::Var,
    Kw::Fn,
    Kw::Return,
    Kw::If,
    Kw::Then,
    Kw::Else,
    Kw::While,
    Kw::During,
    Kw::Repeat,
    Kw::For,
    Kw::In,
    Kw::Wo,
    Kw::True,
    Kw::False,
    Kw::Nil,
    Kw::And,
    Kw::Or,
    Kw::Not,
    Kw::Break,
    Kw::Continue,
    Kw::Test,
    Kw::Expect,
    Kw::Needs,
    Kw::Try,
    Kw::Catch,
    Kw::Throw,
    Kw::Import,
    Kw::As,
    Kw::To,
    Kw::Mod,
    Kw::Class,
    Kw::SelfRef,
    Kw::Match,
    Kw::Finally,
];

impl Kw {
    pub fn is_filler(self) -> bool {
        matches!(self, Kw::Then | Kw::During | Kw::Wo)
    }
}

pub const LANGS: &[&str] = &["en", "ja", "zh", "ko", "es", "fr", "pt"];

/// The method that runs when an object has just been made, in each
/// language (same order as `LANGS`).
pub const INIT_NAMES: [&str; 7] = [
    "init",
    "初期化",
    "初始化",
    "초기화",
    "iniciar",
    "initialiser",
    "inicializar",
];

pub fn is_init_name(name: &str) -> bool {
    INIT_NAMES.contains(&name)
}

pub fn lang_name(code: &str) -> &'static str {
    match code {
        "en" => "English",
        "ja" => "日本語",
        "zh" => "中文",
        "ko" => "한국어",
        "es" => "Español",
        "fr" => "Français",
        "pt" => "Português",
        _ => "?",
    }
}

type Table = &'static [(Kw, &'static [&'static str])];

const EN: Table = &[
    (Kw::Let, &["let"]),
    (Kw::Var, &["var"]),
    (Kw::Fn, &["fn", "function"]),
    (Kw::Return, &["return"]),
    (Kw::If, &["if"]),
    (Kw::Then, &["then"]),
    (Kw::Else, &["else"]),
    (Kw::While, &["while"]),
    (Kw::Repeat, &["repeat"]),
    (Kw::For, &["for"]),
    (Kw::In, &["in"]),
    (Kw::True, &["true"]),
    (Kw::False, &["false"]),
    (Kw::Nil, &["nil", "null"]),
    (Kw::And, &["and"]),
    (Kw::Or, &["or"]),
    (Kw::Not, &["not"]),
    (Kw::Break, &["break"]),
    (Kw::Continue, &["continue"]),
    (Kw::Test, &["test"]),
    (Kw::Expect, &["expect"]),
    (Kw::Needs, &["needs"]),
    (Kw::Try, &["try"]),
    (Kw::Catch, &["catch"]),
    (Kw::Throw, &["throw"]),
    (Kw::Import, &["import"]),
    (Kw::As, &["as"]),
    (Kw::To, &["to"]),
    (Kw::Mod, &["mod"]),
    (Kw::Class, &["class"]),
    (Kw::SelfRef, &["self", "this"]),
    (Kw::Match, &["match"]),
    (Kw::Finally, &["finally"]),
];

const JA: Table = &[
    (Kw::Let, &["定数"]),
    (Kw::Var, &["変数"]),
    (Kw::Fn, &["関数"]),
    (Kw::Return, &["返す", "戻す"]),
    (Kw::If, &["もし"]),
    (Kw::Then, &["なら", "ならば"]),
    (Kw::Else, &["でなければ", "それ以外"]),
    (Kw::During, &["の間", "のあいだ"]),
    (Kw::Repeat, &["繰り返す", "繰り返し", "くりかえす"]),
    (Kw::For, &["それぞれ", "各"]),
    (Kw::In, &["から"]),
    (Kw::Wo, &["を"]),
    (Kw::True, &["真", "はい"]),
    (Kw::False, &["偽", "いいえ"]),
    (Kw::Nil, &["無", "なし"]),
    (Kw::And, &["かつ"]),
    (Kw::Or, &["または"]),
    (Kw::Not, &["否"]),
    (Kw::Break, &["抜ける", "中断"]),
    (Kw::Continue, &["次へ"]),
    (Kw::Test, &["テスト"]),
    (Kw::Expect, &["確認", "期待"]),
    (Kw::Needs, &["必要"]),
    (Kw::Try, &["試す"]),
    (Kw::Catch, &["失敗したら", "捕まえる"]),
    (Kw::Throw, &["投げる"]),
    (Kw::Import, &["読み込む"]),
    (Kw::As, &["として"]),
    (Kw::To, &["換算"]),
    (Kw::Mod, &["余り"]),
    (Kw::Class, &["クラス"]),
    (Kw::SelfRef, &["自分"]),
    (Kw::Match, &["場合分け"]),
    (Kw::Finally, &["最後に"]),
];

const ZH: Table = &[
    (Kw::Let, &["常量"]),
    (Kw::Var, &["变量", "變量"]),
    (Kw::Fn, &["函数", "函數"]),
    (Kw::Return, &["返回"]),
    (Kw::If, &["如果"]),
    (Kw::Then, &["那么", "那麼", "则", "則"]),
    (Kw::Else, &["否则", "否則"]),
    (Kw::While, &["当", "當"]),
    (Kw::Repeat, &["重复", "重複"]),
    (Kw::For, &["对于", "對於"]),
    (Kw::In, &["在"]),
    (Kw::True, &["真"]),
    (Kw::False, &["假"]),
    (Kw::Nil, &["空"]),
    (Kw::And, &["并且", "並且", "且"]),
    (Kw::Or, &["或者", "或"]),
    (Kw::Not, &["非", "不是"]),
    (Kw::Break, &["跳出"]),
    (Kw::Continue, &["继续", "繼續"]),
    (Kw::Test, &["测试", "測試"]),
    (Kw::Expect, &["断言", "斷言"]),
    (Kw::Needs, &["需要"]),
    (Kw::Try, &["尝试", "嘗試"]),
    (Kw::Catch, &["捕获", "捕獲"]),
    (Kw::Throw, &["抛出", "拋出"]),
    (Kw::Import, &["导入", "導入"]),
    (Kw::As, &["作为", "作為"]),
    (Kw::To, &["换算", "換算"]),
    (Kw::Mod, &["取余"]),
    (Kw::Class, &["类", "類"]),
    (Kw::SelfRef, &["自己"]),
    (Kw::Match, &["匹配"]),
    (Kw::Finally, &["最终", "最終"]),
];

const KO: Table = &[
    (Kw::Let, &["상수"]),
    (Kw::Var, &["변수"]),
    (Kw::Fn, &["함수"]),
    (Kw::Return, &["반환"]),
    (Kw::If, &["만약"]),
    (Kw::Then, &["이면", "라면"]),
    (Kw::Else, &["아니면"]),
    (Kw::While, &["동안"]),
    (Kw::Repeat, &["반복"]),
    (Kw::For, &["각각"]),
    (Kw::In, &["에서"]),
    (Kw::True, &["참"]),
    (Kw::False, &["거짓"]),
    (Kw::Nil, &["없음"]),
    (Kw::And, &["그리고"]),
    (Kw::Or, &["또는"]),
    (Kw::Not, &["아님"]),
    (Kw::Break, &["중단"]),
    (Kw::Continue, &["계속"]),
    (Kw::Test, &["테스트"]),
    (Kw::Expect, &["확인"]),
    (Kw::Needs, &["필요"]),
    (Kw::Try, &["시도"]),
    (Kw::Catch, &["잡기"]),
    (Kw::Throw, &["던지기"]),
    (Kw::Import, &["가져오기"]),
    (Kw::As, &["별칭"]),
    (Kw::To, &["변환"]),
    (Kw::Mod, &["나머지"]),
    (Kw::Class, &["클래스"]),
    (Kw::SelfRef, &["자신"]),
    (Kw::Match, &["분기"]),
    (Kw::Finally, &["마지막으로"]),
];

const ES: Table = &[
    (Kw::Let, &["constante"]),
    (Kw::Var, &["variable"]),
    (Kw::Fn, &["función", "funcion"]),
    (Kw::Return, &["devolver", "retornar"]),
    (Kw::If, &["si"]),
    (Kw::Then, &["entonces"]),
    (Kw::Else, &["sino"]),
    (Kw::While, &["mientras"]),
    (Kw::Repeat, &["repetir"]),
    (Kw::For, &["para"]),
    (Kw::In, &["en"]),
    (Kw::True, &["verdadero"]),
    (Kw::False, &["falso"]),
    (Kw::Nil, &["nulo"]),
    (Kw::Not, &["no"]),
    (Kw::Break, &["romper"]),
    (Kw::Continue, &["continuar"]),
    (Kw::Test, &["prueba"]),
    (Kw::Expect, &["afirmar"]),
    (Kw::Needs, &["necesita"]),
    (Kw::Try, &["intentar"]),
    (Kw::Catch, &["capturar"]),
    (Kw::Throw, &["lanzar"]),
    (Kw::Import, &["importar"]),
    (Kw::As, &["como"]),
    (Kw::Class, &["clase"]),
    (Kw::SelfRef, &["este"]),
    (Kw::Match, &["según", "segun"]),
    (Kw::Finally, &["finalmente"]),
];

const FR: Table = &[
    (Kw::Let, &["constante"]),
    (Kw::Var, &["variable"]),
    (Kw::Fn, &["fonction"]),
    (Kw::Return, &["retourner", "renvoyer"]),
    (Kw::If, &["si"]),
    (Kw::Then, &["alors"]),
    (Kw::Else, &["sinon"]),
    (Kw::While, &["tantque", "tant_que"]),
    (Kw::Repeat, &["répéter", "repeter"]),
    (Kw::For, &["pour"]),
    (Kw::In, &["dans"]),
    (Kw::True, &["vrai"]),
    (Kw::False, &["faux"]),
    (Kw::Nil, &["nul"]),
    (Kw::And, &["et"]),
    (Kw::Or, &["ou"]),
    (Kw::Not, &["non"]),
    (Kw::Break, &["sortir"]),
    (Kw::Continue, &["continuer"]),
    (Kw::Test, &["test"]),
    (Kw::Expect, &["vérifier", "verifier"]),
    (Kw::Needs, &["nécessite", "necessite"]),
    (Kw::Try, &["essayer"]),
    (Kw::Catch, &["attraper"]),
    (Kw::Throw, &["lancer"]),
    (Kw::Import, &["importer"]),
    (Kw::As, &["comme"]),
    (Kw::To, &["vers"]),
    (Kw::Class, &["classe"]),
    (Kw::SelfRef, &["ceci"]),
    (Kw::Match, &["selon"]),
    (Kw::Finally, &["finalement"]),
];

const PT: Table = &[
    (Kw::Let, &["constante"]),
    (Kw::Var, &["variável", "variavel"]),
    (Kw::Fn, &["função", "funcao"]),
    (Kw::Return, &["retornar", "devolver"]),
    (Kw::If, &["se"]),
    (Kw::Then, &["então", "entao"]),
    (Kw::Else, &["senão", "senao"]),
    (Kw::While, &["enquanto"]),
    (Kw::Repeat, &["repetir"]),
    (Kw::For, &["para"]),
    (Kw::In, &["em"]),
    (Kw::True, &["verdadeiro"]),
    (Kw::False, &["falso"]),
    (Kw::Nil, &["nulo"]),
    (Kw::Or, &["ou"]),
    (Kw::Not, &["não", "nao"]),
    (Kw::Break, &["parar"]),
    (Kw::Continue, &["continuar"]),
    (Kw::Test, &["teste"]),
    (Kw::Expect, &["verificar"]),
    (Kw::Needs, &["precisa"]),
    (Kw::Try, &["tentar"]),
    (Kw::Catch, &["capturar"]),
    (Kw::Throw, &["lançar", "lancar"]),
    (Kw::Import, &["importar"]),
    (Kw::As, &["como"]),
    (Kw::Class, &["classe"]),
    (Kw::SelfRef, &["este"]),
    (Kw::Match, &["escolha"]),
    (Kw::Finally, &["finalmente"]),
];

fn table(lang: &str) -> Table {
    match lang {
        "ja" => JA,
        "zh" => ZH,
        "ko" => KO,
        "es" => ES,
        "fr" => FR,
        "pt" => PT,
        _ => EN,
    }
}

/// The preferred spelling of a keyword in a language (`None` if the language lacks it).
pub fn spelling(kw: Kw, lang: &str) -> Option<&'static str> {
    table(lang)
        .iter()
        .find(|(k, _)| *k == kw)
        .and_then(|(_, s)| s.first().copied())
}

/// Every spelling of a keyword in a language (empty if the language lacks it).
pub fn spellings(kw: Kw, lang: &str) -> &'static [&'static str] {
    table(lang)
        .iter()
        .find(|(k, _)| *k == kw)
        .map(|(_, s)| *s)
        .unwrap_or(&[])
}

/// A keyword as the program at hand spells it (in English when its
/// language has no word for it).
pub fn kw(k: Kw) -> &'static str {
    spellings(k, crate::diag::code_lang())
        .first()
        .or_else(|| spellings(k, "en").first())
        .copied()
        .unwrap_or("?")
}

/// A loop over a list as the program at hand would write it:
/// `for x in items { … }`, `それぞれ x を items から { … }`.
pub fn for_example(items: &str) -> String {
    match spellings(Kw::Wo, crate::diag::code_lang()).first() {
        Some(wo) => format!("{} x {} {} {} {{ … }}", kw(Kw::For), wo, items, kw(Kw::In)),
        None => format!("{} x {} {} {{ … }}", kw(Kw::For), kw(Kw::In), items),
    }
}

/// A loop that runs while a condition holds, as the program at hand would
/// write it: `while condition { … }`, `条件 の間 { … }`.
pub fn while_example(condition: &str) -> String {
    let lang = crate::diag::code_lang();
    match spellings(Kw::During, lang).first() {
        Some(during) if spellings(Kw::While, lang).is_empty() => {
            format!("{} {} {{ … }}", condition, during)
        }
        _ => format!("{} {} {{ … }}", kw(Kw::While), condition),
    }
}

/// A built-in function's name as the program at hand spells it.
pub fn builtin(canonical: &str) -> &'static str {
    builtin_in(canonical, crate::diag::code_lang())
}

/// The keyword a word means in one language.
pub fn lookup(word: &str, lang: &str) -> Option<Kw> {
    table(lang)
        .iter()
        .find(|(_, s)| s.contains(&word))
        .map(|(k, _)| *k)
}

/// Every keyword spelling of one language.
pub fn words(lang: &str) -> Vec<&'static str> {
    table(lang)
        .iter()
        .flat_map(|(_, s)| s.iter().copied())
        .collect()
}

/// All spellings of all keywords across every language (for hints).
pub fn all_spellings() -> Vec<&'static str> {
    let mut v = Vec::new();
    for l in LANGS {
        for (_, s) in table(l) {
            v.extend_from_slice(s);
        }
    }
    v
}

/// The keywords active for one program.
#[derive(Clone, Debug)]
pub struct KeywordSet {
    map: HashMap<&'static str, Kw>,
    pub langs: Vec<&'static str>,
}

impl KeywordSet {
    pub fn new(langs: &[&'static str]) -> KeywordSet {
        let mut map = HashMap::new();
        let mut all: Vec<&'static str> = vec!["en"];
        for l in langs {
            if !all.contains(l) {
                all.push(l);
            }
        }
        for l in &all {
            for (kw, spellings) in table(l) {
                for s in *spellings {
                    map.entry(*s).or_insert(*kw);
                }
            }
        }
        KeywordSet { map, langs: all }
    }

    /// The keywords of a program, by the languages `detect_langs` finds.
    pub fn for_source(src: &str) -> KeywordSet {
        KeywordSet::new(&detect_langs(src))
    }

    pub fn get(&self, word: &str) -> Option<Kw> {
        self.map.get(word).copied()
    }

    /// The primary non-English language, if any (used to pick message language).
    pub fn primary(&self) -> &'static str {
        self.langs
            .iter()
            .copied()
            .find(|l| *l != "en")
            .unwrap_or("en")
    }
}

fn is_kana(c: char) -> bool {
    ('\u{3040}'..='\u{30FF}').contains(&c)
}

fn is_han(c: char) -> bool {
    ('\u{4E00}'..='\u{9FFF}').contains(&c) || ('\u{3400}'..='\u{4DBF}').contains(&c)
}

fn is_hangul(c: char) -> bool {
    ('\u{AC00}'..='\u{D7AF}').contains(&c) || ('\u{1100}'..='\u{11FF}').contains(&c)
}

/// Languages requested by a `# lang: xx` pragma (if any).
pub fn pragma_langs(src: &str) -> Option<Vec<&'static str>> {
    for line in src.lines().take(30) {
        let t = line.trim_start();
        let body = match t.strip_prefix('#').or_else(|| t.strip_prefix('＃')) {
            Some(b) => b.trim(),
            None => continue,
        };
        let lower = body.to_lowercase();
        let rest = ["lang:", "lang =", "lang=", "language:", "言語:", "言語："]
            .iter()
            .find_map(|p| lower.strip_prefix(p).map(|r| r.to_string()));
        if let Some(rest) = rest {
            let mut v = Vec::new();
            for code in rest.split(|c: char| c == ',' || c.is_whitespace()) {
                if let Some(l) = LANGS.iter().find(|l| **l == code.trim()) {
                    v.push(*l);
                }
            }
            if !v.is_empty() {
                return Some(v);
            }
        }
    }
    None
}

/// The languages of the letters in a text, whether they are code or not.
pub fn letter_langs(text: &str) -> Vec<&'static str> {
    if let Some(v) = pragma_langs(text) {
        return v;
    }
    let mut v = Vec::new();
    if text.chars().any(is_kana) {
        v.push("ja");
    } else if text.chars().any(is_han) {
        v.push("zh");
        v.push("ja");
    }
    if text.chars().any(is_hangul) {
        v.push("ko");
    }
    v
}

/// The languages whose keywords a program can use, besides English: those
/// in its `# lang:` line. Without one the words of its code tell, never its
/// texts and comments, so that a word does not turn into a keyword because
/// of them. Kana is Japanese and Hangul Korean. When all words are in Han
/// characters, the keywords and functions among them tell whether they are
/// Chinese or Japanese (打印 or 表示); a name the program defines does not.
pub fn detect_langs(src: &str) -> Vec<&'static str> {
    if pragma_langs(src).is_some() || letter_langs(src).is_empty() {
        return letter_langs(src);
    }
    let ja = CodeWords::read(src, "ja");
    let mut v = if ja.words.iter().any(|w| w.contains(is_kana)) {
        vec!["ja"]
    } else if ja.words.iter().any(|w| w.contains(is_han)) {
        let zh = CodeWords::read(src, "zh");
        match (ja.uses("zh", "ja"), zh.uses("ja", "zh")) {
            (true, false) => vec!["zh"],
            (false, true) => vec!["ja"],
            (false, false) if !ja.words.iter().any(|w| is_word_of(w, "ja")) => vec![],
            _ => vec!["zh", "ja"],
        }
    } else {
        vec![]
    };
    if ja.words.iter().any(|w| w.contains(is_hangul)) {
        v.push("ko");
    }
    v
}

/// Whether a language has a keyword or a built-in function of this name.
fn is_word_of(word: &str, lang: &str) -> bool {
    lookup(word, lang).is_some() || builtin_langs(word).contains(&lang)
}

/// The words in the code of a program, read with the keywords of one
/// language, and the names it defines. Fields and keys are left out.
struct CodeWords {
    words: Vec<String>,
    own: std::collections::HashSet<String>,
}

impl CodeWords {
    fn read(src: &str, lang: &'static str) -> CodeWords {
        let kw = KeywordSet::new(&[lang]);
        let mut found = CodeWords {
            words: Vec::new(),
            own: Default::default(),
        };
        found.add(src, &kw);
        found
    }

    fn add(&mut self, code: &str, kw: &KeywordSet) {
        use crate::lexer::{StrPiece, Tok};
        let toks = crate::lexer::lex_past_errors(code, 0, kw);
        self.own.extend(crate::parser::scan_names(&toks));
        for (i, t) in toks.iter().enumerate() {
            match &t.tok {
                Tok::Ident(_) | Tok::Kw(_) => {
                    let field = i > 0 && toks[i - 1].tok == Tok::Dot;
                    let key = matches!(toks.get(i + 1), Some(next) if next.tok == Tok::Colon);
                    let text = code.get(t.span.start as usize..t.span.end as usize);
                    if let (false, Some(text)) = (field || key, text) {
                        self.words.push(text.to_string());
                    }
                }
                Tok::Str(pieces) => {
                    for p in pieces {
                        if let StrPiece::Code(inner, _) = p {
                            self.add(inner, kw);
                        }
                    }
                }
                _ => {}
            }
        }
    }

    /// Whether there is a word that Lang has in one language and not in the
    /// other, and that is no name of the program.
    fn uses(&self, lang: &str, other: &str) -> bool {
        self.words
            .iter()
            .any(|w| is_word_of(w, lang) && !is_word_of(w, other) && !self.own.contains(w))
    }
}

/// Built-in function names and their translations:
/// (canonical, ja, zh, ko, es, fr, pt). Empty string = no translation.
pub const BUILTIN_NAMES: &[[&str; 7]] = &[
    [
        "print", "表示", "打印", "출력", "imprimir", "afficher", "mostrar",
    ],
    ["input", "入力", "输入", "입력", "leer", "lire", "ler"],
    [
        "len", "長さ", "长度", "길이", "longitud", "longueur", "tamanho",
    ],
    ["type", "型", "类型", "타입", "tipo", "", ""],
    [
        "str",
        "文字列",
        "字符串",
        "문자열",
        "texto",
        "texte",
        "texto",
    ],
    ["num", "数値", "数字", "숫자", "número", "nombre", "número"],
    [
        "push",
        "追加",
        "添加",
        "추가",
        "agregar",
        "ajouter",
        "adicionar",
    ],
    [
        "pop",
        "取り出す",
        "弹出",
        "꺼내기",
        "sacar",
        "retirer",
        "retirar",
    ],
    [
        "insert", "挿入", "插入", "삽입", "insertar", "insérer", "inserir",
    ],
    [
        "remove",
        "削除",
        "删除",
        "삭제",
        "eliminar",
        "supprimer",
        "remover",
    ],
    [
        "sort",
        "並べ替え",
        "排序",
        "정렬",
        "ordenar",
        "trier",
        "ordenar",
    ],
    [
        "sorted",
        "並べ替えた",
        "已排序",
        "정렬된",
        "ordenado",
        "trié",
        "ordenado",
    ],
    [
        "reverse",
        "逆順",
        "反转",
        "뒤집기",
        "invertir",
        "inverser",
        "inverter",
    ],
    [
        "map",
        "変換",
        "映射",
        "변환하기",
        "mapear",
        "transformer",
        "mapear",
    ],
    [
        "filter",
        "絞り込み",
        "过滤",
        "거르기",
        "filtrar",
        "filtrer",
        "filtrar",
    ],
    [
        "reduce",
        "畳み込み",
        "归约",
        "줄이기",
        "reducir",
        "réduire",
        "reduzir",
    ],
    ["sum", "合計", "求和", "합계", "suma", "somme", "soma"],
    [
        "min",
        "最小",
        "最小值",
        "최소",
        "mínimo",
        "minimum",
        "mínimo",
    ],
    [
        "max",
        "最大",
        "最大值",
        "최대",
        "máximo",
        "maximum",
        "máximo",
    ],
    [
        "avg",
        "平均",
        "平均值",
        "평균",
        "promedio",
        "moyenne",
        "média",
    ],
    [
        "count",
        "数える",
        "计数",
        "세기",
        "contar",
        "compter",
        "contar",
    ],
    ["any", "どれか", "任一", "하나라도", "alguno", "", "algum"],
    ["all", "すべて", "全部", "모두", "todos", "tous", "todos"],
    [
        "first",
        "最初",
        "第一个",
        "첫째",
        "primero",
        "premier",
        "primeiro",
    ],
    [
        "last",
        "最後",
        "最后一个",
        "마지막",
        "último",
        "dernier",
        "último",
    ],
    [
        "contains", "含む", "包含", "포함", "contiene", "contient", "contém",
    ],
    [
        "index_of",
        "位置",
        "位置",
        "위치",
        "posición",
        "position",
        "posição",
    ],
    [
        "unique",
        "重複なし",
        "去重",
        "중복제거",
        "únicos",
        "uniques",
        "únicos",
    ],
    [
        "zip",
        "組にする",
        "配对",
        "짝짓기",
        "emparejar",
        "apparier",
        "emparelhar",
    ],
    [
        "range",
        "範囲",
        "范围",
        "범위",
        "rango",
        "intervalle",
        "intervalo",
    ],
    [
        "keys",
        "キー一覧",
        "键",
        "키목록",
        "claves",
        "clés",
        "chaves",
    ],
    [
        "values",
        "値一覧",
        "值列表",
        "값목록",
        "valores",
        "valeurs",
        "valores",
    ],
    ["has", "持つ", "拥有", "가짐", "tiene", "possède", "possui"],
    [
        "get",
        "取得",
        "获取",
        "가져오기값",
        "obtener",
        "obtenir",
        "obter",
    ],
    [
        "upper",
        "大文字",
        "大写",
        "대문자",
        "mayúsculas",
        "majuscules",
        "maiúsculas",
    ],
    [
        "lower",
        "小文字",
        "小写",
        "소문자",
        "minúsculas",
        "minuscules",
        "minúsculas",
    ],
    [
        "trim",
        "空白除去",
        "去空白",
        "공백제거",
        "recortar",
        "rogner",
        "aparar",
    ],
    [
        "split",
        "分割",
        "分割",
        "나누기",
        "dividir",
        "découper",
        "dividir",
    ],
    [
        "join",
        "結合",
        "连接",
        "합치기",
        "unir",
        "joindre",
        "juntar",
    ],
    [
        "replace",
        "置換",
        "替换",
        "바꾸기",
        "reemplazar",
        "remplacer",
        "substituir",
    ],
    [
        "starts_with",
        "で始まる",
        "开头是",
        "시작",
        "empieza",
        "commence",
        "começa",
    ],
    [
        "ends_with",
        "で終わる",
        "结尾是",
        "끝남",
        "termina",
        "finit",
        "termina_com",
    ],
    [
        "chars",
        "文字一覧",
        "字符列表",
        "글자목록",
        "caracteres",
        "caractères",
        "caracteres",
    ],
    [
        "code_point",
        "文字コード",
        "码点",
        "코드값",
        "código_de",
        "code_de",
        "código_de",
    ],
    [
        "from_code_point",
        "コードの文字",
        "码点字符",
        "코드문자",
        "carácter_de",
        "caractère_de",
        "caractere_de",
    ],
    [
        "abs",
        "絶対値",
        "绝对值",
        "절댓값",
        "absoluto",
        "absolu",
        "absoluto",
    ],
    [
        "round",
        "四捨五入",
        "四舍五入",
        "반올림",
        "redondear",
        "arrondir",
        "arredondar",
    ],
    [
        "floor",
        "切り捨て",
        "向下取整",
        "내림",
        "piso",
        "plancher",
        "piso",
    ],
    [
        "ceil",
        "切り上げ",
        "向上取整",
        "올림",
        "techo",
        "plafond",
        "teto",
    ],
    [
        "sqrt",
        "平方根",
        "平方根",
        "제곱근",
        "raiz",
        "racine",
        "raiz",
    ],
    [
        "approx",
        "近似",
        "近似",
        "근사",
        "aproximado",
        "approché",
        "aproximado",
    ],
    ["exact", "正確", "精确", "정확", "exacto", "exact", "exato"],
    [
        "random",
        "乱数",
        "随机",
        "난수",
        "aleatorio",
        "aléatoire",
        "aleatório",
    ],
    [
        "random_int",
        "整数乱数",
        "随机整数",
        "정수난수",
        "entero_aleatorio",
        "entier_aléatoire",
        "inteiro_aleatório",
    ],
    [
        "choice",
        "選ぶ",
        "选择",
        "고르기",
        "elegir",
        "choisir",
        "escolher",
    ],
    [
        "shuffle",
        "混ぜる",
        "打乱",
        "섞기",
        "barajar",
        "mélanger",
        "embaralhar",
    ],
    [
        "now",
        "現在時刻",
        "现在",
        "지금",
        "ahora",
        "maintenant",
        "agora",
    ],
    ["today", "今日", "今天", "오늘", "hoy", "aujourdhui", "hoje"],
    [
        "format",
        "書式",
        "格式化",
        "서식",
        "formato",
        "formater",
        "formatar",
    ],
    [
        "read_text",
        "ファイル読込",
        "读取文件",
        "파일읽기",
        "leer_archivo",
        "lire_fichier",
        "ler_arquivo",
    ],
    [
        "write_text",
        "ファイル書込",
        "写入文件",
        "파일쓰기",
        "escribir_archivo",
        "écrire_fichier",
        "escrever_arquivo",
    ],
    [
        "append_text",
        "ファイル追記",
        "追加文件",
        "파일추가",
        "añadir_archivo",
        "ajouter_fichier",
        "anexar_arquivo",
    ],
    [
        "read_lines",
        "行読込",
        "读取行",
        "줄읽기",
        "leer_lineas",
        "lire_lignes",
        "ler_linhas",
    ],
    [
        "read_csv",
        "CSV読込",
        "读取CSV",
        "CSV읽기",
        "leer_csv",
        "lire_csv",
        "ler_csv",
    ],
    [
        "write_csv",
        "CSV書込",
        "写入CSV",
        "CSV쓰기",
        "escribir_csv",
        "écrire_csv",
        "escrever_csv",
    ],
    [
        "read_bytes",
        "バイト読込",
        "读取字节",
        "바이트읽기",
        "leer_bytes",
        "lire_octets",
        "ler_bytes",
    ],
    [
        "write_bytes",
        "バイト書込",
        "写入字节",
        "바이트쓰기",
        "escribir_bytes",
        "écrire_octets",
        "escrever_bytes",
    ],
    [
        "file_exists",
        "ファイルがある",
        "文件存在",
        "파일있음",
        "existe_archivo",
        "fichier_existe",
        "arquivo_existe",
    ],
    [
        "list_files",
        "ファイル一覧",
        "文件列表",
        "파일목록",
        "listar_archivos",
        "lister_fichiers",
        "listar_arquivos",
    ],
    ["env", "環境変数", "环境变量", "환경변수", "", "", ""],
    ["exit", "終了", "退出", "종료", "salir", "quitter", "sair"],
    ["unit", "単位", "单位", "단위", "unidad", "unité", "unidade"],
    ["value", "値", "数值", "값", "valor", "valeur", "valor"],
    [
        "sleep",
        "待つ",
        "等待",
        "기다리기",
        "esperar",
        "attendre",
        "aguardar",
    ],
    ["json_parse", "JSON読込", "解析JSON", "JSON읽기", "", "", ""],
    [
        "json_text",
        "JSON文字列",
        "JSON文本",
        "JSON문자열",
        "",
        "",
        "",
    ],
    ["split_lines", "行分割", "分行", "줄나누기", "", "", ""],
    ["error", "エラー", "错误", "오류", "", "erreur", "erro"],
    ["sin", "", "", "", "sen", "", "sen"],
    ["cos", "", "", "", "", "", ""],
    ["tan", "", "", "", "", "", ""],
    ["asin", "", "", "", "", "", ""],
    ["acos", "", "", "", "", "", ""],
    ["atan", "", "", "", "", "", ""],
    ["atan2", "", "", "", "", "", ""],
    [
        "degrees", "角度", "角度", "각도", "grados", "degrés", "graus",
    ],
    [
        "radians",
        "ラジアン",
        "弧度",
        "라디안",
        "radianes",
        "",
        "radianos",
    ],
    ["log", "対数", "对数", "로그", "", "", ""],
    ["exp", "", "", "", "", "", ""],
    [
        "gcd",
        "最大公約数",
        "最大公约数",
        "최대공약수",
        "mcd",
        "pgcd",
        "mdc",
    ],
    [
        "lcm",
        "最小公倍数",
        "最小公倍数",
        "최소공배수",
        "mcm",
        "ppcm",
        "mmc",
    ],
    [
        "factorial",
        "階乗",
        "阶乘",
        "계승",
        "",
        "factorielle",
        "fatorial",
    ],
    ["hex", "", "", "", "", "", ""],
    ["bin", "", "", "", "", "", ""],
    ["oct", "", "", "", "", "", ""],
    ["bit_and", "", "", "", "", "", ""],
    ["bit_or", "", "", "", "", "", ""],
    ["bit_xor", "", "", "", "", "", ""],
    ["bit_not", "", "", "", "", "", ""],
    ["shift_left", "", "", "", "", "", ""],
    ["shift_right", "", "", "", "", "", ""],
    ["union", "和集合", "并集", "합집합", "unión", "", "união"],
    [
        "intersection",
        "共通部分",
        "交集",
        "교집합",
        "intersección",
        "",
        "interseção",
    ],
    [
        "difference",
        "差集合",
        "差集",
        "차집합",
        "diferencia",
        "différence",
        "diferença",
    ],
    [
        "args",
        "コマンド引数",
        "命令行参数",
        "명령인수",
        "argumentos",
        "arguments",
        "argumentos",
    ],
];

/// Canonical builtin name for a canonical name or any translation.
pub fn builtin_canonical(name: &str) -> Option<&'static str> {
    BUILTIN_NAMES
        .iter()
        .find(|row| row.iter().any(|n| !n.is_empty() && *n == name))
        .map(|row| row[0])
}

/// The languages whose own name for a built-in function is `name`:
/// "imprimir" → es; "ordenar" → es and pt; "print" → en.
pub fn builtin_langs(name: &str) -> Vec<&'static str> {
    let mut langs = Vec::new();
    for row in BUILTIN_NAMES {
        for (n, l) in row.iter().zip(LANGS) {
            if !n.is_empty() && *n == name && !langs.contains(l) {
                langs.push(*l);
            }
        }
    }
    langs
}

/// The translation of a builtin into `lang` (falls back to the canonical name).
pub fn builtin_in(canonical: &str, lang: &str) -> &'static str {
    let idx = LANGS.iter().position(|l| *l == lang).unwrap_or(0);
    match BUILTIN_NAMES.iter().find(|row| row[0] == canonical) {
        Some(row) if !row[idx].is_empty() => row[idx],
        Some(row) => row[0],
        None => "",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn detection() {
        assert_eq!(detect_langs("もし x > 1 { 表示(x) }"), vec!["ja"]);
        assert_eq!(detect_langs("如果 x > 1 { 打印(x) }"), vec!["zh"]);
        assert_eq!(detect_langs("合計 = 1\n表示(合計)"), vec!["ja"]);
        assert_eq!(detect_langs("打印(1)\n表示(2)"), vec!["zh", "ja"]);
        assert_eq!(detect_langs("출력(1)\n打印(2)"), vec!["zh", "ko"]);
        assert_eq!(detect_langs("# lang: es\nsi x > 1 { }"), vec!["es"]);
        assert!(detect_langs("if x > 1 {}").is_empty());
        // Names of the program, texts and comments say nothing about it.
        assert!(detect_langs("# 合計を出す\nprint(\"こんにちは\")").is_empty());
        assert!(detect_langs("価格 = 1\nprint(価格, x.表示, {表示: 1})").is_empty());
        assert_eq!(letter_langs("# 合計を出す\nprint(1)"), vec!["ja"]);
    }

    #[test]
    fn keyword_lookup() {
        let ks = KeywordSet::new(&["ja"]);
        assert_eq!(ks.get("もし"), Some(Kw::If));
        assert_eq!(ks.get("if"), Some(Kw::If));
        assert_eq!(ks.get("si"), None);
        assert_eq!(spelling(Kw::If, "fr"), Some("si"));
        assert_eq!(builtin_canonical("表示"), Some("print"));
        assert_eq!(builtin_in("print", "ko"), "출력");
    }
}
