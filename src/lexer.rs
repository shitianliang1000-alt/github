//! Source text → tokens.
//!
//! The lexer is forgiving about how people actually type, especially on
//! Japanese/Chinese keyboards: full-width letters and digits (`ｘ＝１２`),
//! the ideographic space, `、` as a comma, `。` as a statement end,
//! `×` `÷` `−` `≠` `≤` `≥` `→` and `〜` (a range: `1〜10`) all work.
//! Strings may be written with `"…"`, `'…'`, `「…」` or `『…』`
//! (nested 「」 are fine) and may contain `{expressions}`.

use crate::diag::{ErrorKind, KError, KResult, Span};
use crate::keywords::{KeywordSet, Kw};

#[derive(Clone, Debug, PartialEq)]
pub enum StrPiece {
    Lit(String),
    /// Source code of an interpolation and its absolute byte offset.
    Code(String, usize),
}

#[derive(Clone, Debug, PartialEq)]
pub enum Tok {
    Num(String),
    /// Currency-prefixed number: `$5` → ("$", "5").
    CurNum(String, String),
    Str(Vec<StrPiece>),
    Ident(String),
    Kw(Kw),
    LParen,
    RParen,
    LBracket,
    RBracket,
    LBrace,
    RBrace,
    Comma,
    Dot,
    Colon,
    Plus,
    Minus,
    Star,
    Slash,
    Caret,
    Percent,
    Assign,
    PlusAssign,
    MinusAssign,
    StarAssign,
    SlashAssign,
    Eq,
    Ne,
    Lt,
    Le,
    Gt,
    Ge,
    Arrow,
    FatArrow,
    DotDot,
    DotDotLt,
    AndAnd,
    OrOr,
    Bang,
    Newline,
    Eof,
}

impl Tok {
    /// How a token looks in source (for error messages).
    pub fn describe(&self) -> String {
        match self {
            Tok::Num(n) => n.clone(),
            Tok::CurNum(c, n) => format!("{}{}", c, n),
            Tok::Str(_) => "\"…\"".into(),
            Tok::Ident(s) => s.clone(),
            Tok::Kw(k) => format!("{:?}", k).to_lowercase(),
            Tok::LParen => "(".into(),
            Tok::RParen => ")".into(),
            Tok::LBracket => "[".into(),
            Tok::RBracket => "]".into(),
            Tok::LBrace => "{".into(),
            Tok::RBrace => "}".into(),
            Tok::Comma => ",".into(),
            Tok::Dot => ".".into(),
            Tok::Colon => ":".into(),
            Tok::Plus => "+".into(),
            Tok::Minus => "-".into(),
            Tok::Star => "*".into(),
            Tok::Slash => "/".into(),
            Tok::Caret => "^".into(),
            Tok::Percent => "%".into(),
            Tok::Assign => "=".into(),
            Tok::PlusAssign => "+=".into(),
            Tok::MinusAssign => "-=".into(),
            Tok::StarAssign => "*=".into(),
            Tok::SlashAssign => "/=".into(),
            Tok::Eq => "==".into(),
            Tok::Ne => "!=".into(),
            Tok::Lt => "<".into(),
            Tok::Le => "<=".into(),
            Tok::Gt => ">".into(),
            Tok::Ge => ">=".into(),
            Tok::Arrow => "->".into(),
            Tok::FatArrow => "=>".into(),
            Tok::DotDot => "..".into(),
            Tok::DotDotLt => "..<".into(),
            Tok::AndAnd => "&&".into(),
            Tok::OrOr => "||".into(),
            Tok::Bang => "!".into(),
            Tok::Newline => "⏎".into(),
            Tok::Eof => "EOF".into(),
        }
    }
}

#[derive(Clone, Debug)]
pub struct Token {
    pub tok: Tok,
    pub span: Span,
    /// Whitespace (or a line start) comes right before this token.
    pub spaced: bool,
}

/// Map look-alike characters to what the language expects.
pub fn normalize(c: char) -> char {
    match c {
        '\u{FF01}'..='\u{FF5E}' => char::from_u32(c as u32 - 0xFF01 + 0x21).unwrap_or(c),
        '\u{3000}' | '\u{00A0}' => ' ',
        '\u{FFE5}' => '¥',
        '\u{2212}' | '\u{2010}' | '\u{FE63}' => '-',
        '×' => '*',
        '÷' => '/',
        '、' => ',',
        _ => c,
    }
}

pub fn is_currency_symbol(c: char) -> bool {
    matches!(c, '$' | '¥' | '€' | '£' | '₩' | '₹')
}

pub fn is_ident_start(c: char) -> bool {
    c.is_alphabetic() || c == '_' || matches!(c, '°' | '℃' | '℉')
}

pub fn is_ident_continue(c: char) -> bool {
    c.is_alphanumeric() || c == '_' || matches!(c, '°' | '℃' | '℉')
}

struct Lexer<'a> {
    src: &'a str,
    chars: Vec<(usize, char)>,
    i: usize,
    file: u32,
    base: usize,
    kw: &'a KeywordSet,
    out: Vec<Token>,
    stack: Vec<char>,
    spaced: bool,
    /// Where the token being read starts.
    token_start: usize,
}

/// Tokenize `src`. `base` is added to all offsets (used for `{…}` inside strings).
pub fn lex(src: &str, file: u32, base: usize, kw: &KeywordSet) -> KResult<Vec<Token>> {
    let mut lx = Lexer::new(src, file, base, kw);
    lx.run()?;
    Ok(lx.out)
}

/// The tokens before the first mistake in `src`: enough to tell which
/// language a program is written in, even one that does not lex.
pub fn lex_until_error(src: &str, file: u32, kw: &KeywordSet) -> Vec<Token> {
    lex_partial(src, file, 0, kw).0
}

/// The tokens before the first mistake in `src`, and the mistake with the
/// offset where the token it is in starts (`base` added, as for `lex`).
/// The editor colors a program still being written this way: it starts
/// again after the mistake.
pub fn lex_partial(
    src: &str,
    file: u32,
    base: usize,
    kw: &KeywordSet,
) -> (Vec<Token>, Option<(KError, usize)>) {
    let mut lx = Lexer::new(src, file, base, kw);
    match lx.run() {
        Ok(()) => (lx.out, None),
        Err(e) => {
            let at = lx.token_start;
            (lx.out, Some((e, at)))
        }
    }
}

impl<'a> Lexer<'a> {
    fn new(src: &'a str, file: u32, base: usize, kw: &'a KeywordSet) -> Lexer<'a> {
        Lexer {
            src,
            chars: src.char_indices().collect(),
            i: 0,
            file,
            base,
            kw,
            out: Vec::new(),
            stack: Vec::new(),
            spaced: true,
            token_start: base,
        }
    }

    fn raw_at(&self, k: usize) -> Option<char> {
        self.chars.get(self.i + k).map(|&(_, c)| c)
    }

    fn peek(&self) -> Option<char> {
        self.raw_at(0).map(normalize)
    }

    fn peek_at(&self, k: usize) -> Option<char> {
        self.raw_at(k).map(normalize)
    }

    fn off(&self) -> usize {
        self.off_of(self.i)
    }

    /// Where the k-th character starts, counted in bytes.
    fn off_of(&self, k: usize) -> usize {
        self.chars.get(k).map_or(self.src.len(), |x| x.0) + self.base
    }

    fn bump(&mut self) {
        self.i += 1;
    }

    fn span_from(&self, start: usize) -> Span {
        Span::new(self.file, start, self.off())
    }

    fn push(&mut self, tok: Tok, start: usize) {
        let span = self.span_from(start);
        self.out.push(Token {
            tok,
            span,
            spaced: self.spaced,
        });
        self.spaced = false;
    }

    /// A mistake at the character that starts at `start`.
    fn err(&self, start: usize, message: String) -> KError {
        let next = self.chars.partition_point(|x| x.0 + self.base <= start);
        KError::new(
            ErrorKind::Syntax,
            Some(Span::new(self.file, start, self.off_of(next))),
            message,
        )
    }

    fn newline(&mut self, start: usize) {
        let suppressed = matches!(self.stack.last(), Some('(') | Some('['));
        if !suppressed
            && !matches!(
                self.out.last(),
                Some(Token {
                    tok: Tok::Newline,
                    ..
                }) | None
            )
        {
            self.push(Tok::Newline, start);
        }
        self.spaced = true;
    }

    fn run(&mut self) -> KResult<()> {
        if self.raw_at(0) == Some('\u{FEFF}') {
            self.bump();
        }
        while let Some(c) = self.peek() {
            let start = self.off();
            self.token_start = start;
            match c {
                '\n' | '。' => {
                    self.bump();
                    self.newline(start);
                }
                ';' => {
                    self.bump();
                    self.push(Tok::Newline, start);
                    self.spaced = true;
                }
                c if c.is_whitespace() => {
                    self.bump();
                    self.spaced = true;
                }
                '#' => self.skip_comment(),
                '/' if self.peek_at(1) == Some('/') => {
                    // Not a comment: `7 // 2` must not quietly become 7.
                    return Err(KError::new(
                        ErrorKind::Syntax,
                        Some(Span::new(self.file, start, self.off_of(self.i + 2))),
                        t!("// is not used in Lang"),
                    )
                    .hint(t!(
                        "comments start with #; for whole-number division write {}(a / b)",
                        crate::keywords::builtin("floor")
                    )));
                }
                c if c.is_ascii_digit() => {
                    let n = self.number();
                    self.push(Tok::Num(n), start);
                }
                '"' | '\'' | '「' | '『' | '“' | '‘' => {
                    let pieces = self.string(self.raw_at(0).unwrap())?;
                    self.push(Tok::Str(pieces), start);
                }
                c if is_currency_symbol(c) => {
                    self.bump();
                    if self.peek().is_some_and(|d| d.is_ascii_digit()) {
                        let n = self.number();
                        self.push(Tok::CurNum(c.to_string(), n), start);
                    } else {
                        self.push(Tok::Ident(c.to_string()), start);
                    }
                }
                c if is_ident_start(c) => {
                    let mut s = String::new();
                    while let Some(d) = self.peek() {
                        if is_ident_continue(d) {
                            s.push(d);
                            self.bump();
                        } else {
                            break;
                        }
                    }
                    let tok = match self.kw.get(&s) {
                        Some(k) => Tok::Kw(k),
                        None => Tok::Ident(s),
                    };
                    self.push(tok, start);
                }
                _ => self.punct(c, start)?,
            }
        }
        let end = self.off();
        self.out.push(Token {
            tok: Tok::Eof,
            span: Span::new(self.file, end, end),
            spaced: true,
        });
        Ok(())
    }

    fn skip_comment(&mut self) {
        while let Some(c) = self.raw_at(0) {
            if c == '\n' {
                break;
            }
            self.bump();
        }
    }

    fn number(&mut self) -> String {
        let mut s = String::new();
        if self.peek() == Some('0') {
            if let Some(p) = self.peek_at(1) {
                let radix = match p {
                    'x' | 'X' => 16,
                    'o' | 'O' => 8,
                    'b' | 'B' => 2,
                    _ => 0,
                };
                if radix > 0 && self.peek_at(2).is_some_and(|d| d.is_digit(radix)) {
                    s.push('0');
                    s.push(p);
                    self.bump();
                    self.bump();
                    while let Some(d) = self.peek() {
                        if d.is_digit(radix) || d == '_' {
                            s.push(d);
                            self.bump();
                        } else {
                            break;
                        }
                    }
                    return s;
                }
            }
        }
        while let Some(d) = self.peek() {
            if d.is_ascii_digit() || d == '_' {
                s.push(d);
                self.bump();
            } else {
                break;
            }
        }
        if self.peek() == Some('.') && self.peek_at(1).is_some_and(|d| d.is_ascii_digit()) {
            s.push('.');
            self.bump();
            while let Some(d) = self.peek() {
                if d.is_ascii_digit() || d == '_' {
                    s.push(d);
                    self.bump();
                } else {
                    break;
                }
            }
        }
        if matches!(self.peek(), Some('e') | Some('E')) {
            let k = if matches!(self.peek_at(1), Some('+') | Some('-')) {
                2
            } else {
                1
            };
            if self.peek_at(k).is_some_and(|d| d.is_ascii_digit()) {
                for _ in 0..k {
                    s.push(self.peek().unwrap());
                    self.bump();
                }
                while let Some(d) = self.peek() {
                    if d.is_ascii_digit() {
                        s.push(d);
                        self.bump();
                    } else {
                        break;
                    }
                }
            }
        }
        s
    }

    fn string(&mut self, open: char) -> KResult<Vec<StrPiece>> {
        let start = self.off();
        let close = match open {
            '「' => '」',
            '『' => '』',
            '“' => '”',
            '‘' => '’',
            c => c,
        };
        let nestable = open != close;
        let mut depth = 0usize;
        let mut pieces = Vec::new();
        let mut lit = String::new();
        self.bump();
        loop {
            let c = match self.raw_at(0) {
                Some(c) => c,
                None => {
                    return Err(self
                        .err(start, t!("unterminated string (missing {})", close))
                        .hint(t!("add {} at the end of the string", close)));
                }
            };
            if c == '\\' {
                self.bump();
                let e = self.raw_at(0);
                self.bump();
                match e {
                    Some('n') => lit.push('\n'),
                    Some('t') => lit.push('\t'),
                    Some('r') => lit.push('\r'),
                    Some('0') => lit.push('\0'),
                    Some('u') if self.raw_at(0) == Some('{') => {
                        self.bump();
                        let mut hex = String::new();
                        while let Some(h) = self.raw_at(0) {
                            self.bump();
                            if h == '}' {
                                break;
                            }
                            hex.push(h);
                        }
                        match u32::from_str_radix(&hex, 16).ok().and_then(char::from_u32) {
                            Some(ch) => lit.push(ch),
                            None => {
                                return Err(self.err(
                                    start,
                                    t!("\\u{{{}}} is not a valid character code", hex),
                                ))
                            }
                        }
                    }
                    Some(ch @ ('\\' | '"' | '\'' | '{' | '}' | '」' | '』' | '”' | '’')) => {
                        lit.push(ch)
                    }
                    Some(ch) => {
                        lit.push('\\');
                        lit.push(ch);
                    }
                    None => {}
                }
                continue;
            }
            if nestable && c == open {
                depth += 1;
                lit.push(c);
                self.bump();
                continue;
            }
            if c == close {
                self.bump();
                if depth == 0 {
                    break;
                }
                depth -= 1;
                lit.push(c);
                continue;
            }
            if c == '{' {
                if self.raw_at(1) == Some('{') {
                    lit.push('{');
                    self.bump();
                    self.bump();
                    continue;
                }
                self.bump();
                let code_start = self.off();
                let code_from = self.i;
                let mut d = 0usize;
                loop {
                    match self.raw_at(0) {
                        None => {
                            return Err(self
                                .err(
                                    code_start - 1,
                                    t!("a {{ inside a string is never closed with }}"),
                                )
                                .hint(t!("to write a literal {{, use \\{{ or {{{{")))
                        }
                        Some('{') => d += 1,
                        Some('}') => {
                            if d == 0 {
                                break;
                            }
                            d -= 1;
                        }
                        Some(q @ ('"' | '\'' | '「' | '『')) => {
                            let qc = match q {
                                '「' => '」',
                                '『' => '』',
                                x => x,
                            };
                            self.bump();
                            while let Some(x) = self.raw_at(0) {
                                if x == '\\' {
                                    self.bump();
                                } else if x == qc {
                                    break;
                                }
                                self.bump();
                            }
                        }
                        _ => {}
                    }
                    self.bump();
                }
                let code: String = self.chars[code_from..self.i]
                    .iter()
                    .map(|&(_, c)| c)
                    .collect();
                self.bump(); // the closing }
                if !lit.is_empty() {
                    pieces.push(StrPiece::Lit(std::mem::take(&mut lit)));
                }
                pieces.push(StrPiece::Code(code, code_start));
                continue;
            }
            if c == '}' && self.raw_at(1) == Some('}') {
                lit.push('}');
                self.bump();
                self.bump();
                continue;
            }
            lit.push(c);
            self.bump();
        }
        if !lit.is_empty() || pieces.is_empty() {
            pieces.push(StrPiece::Lit(lit));
        }
        Ok(pieces)
    }

    fn punct(&mut self, c: char, start: usize) -> KResult<()> {
        let next = self.peek_at(1);
        let (tok, len) = match (c, next) {
            ('(', _) => (Tok::LParen, 1),
            (')', _) => (Tok::RParen, 1),
            ('[', _) => (Tok::LBracket, 1),
            (']', _) => (Tok::RBracket, 1),
            ('{', _) => (Tok::LBrace, 1),
            ('}', _) => (Tok::RBrace, 1),
            (',', _) => (Tok::Comma, 1),
            (':', _) => (Tok::Colon, 1),
            ('.', Some('.')) => {
                if self.peek_at(2) == Some('<') {
                    (Tok::DotDotLt, 3)
                } else {
                    (Tok::DotDot, 2)
                }
            }
            ('.', _) => (Tok::Dot, 1),
            ('+', Some('=')) => (Tok::PlusAssign, 2),
            ('+', _) => (Tok::Plus, 1),
            ('-', Some('>')) => (Tok::Arrow, 2),
            ('-', Some('=')) => (Tok::MinusAssign, 2),
            ('-', _) => (Tok::Minus, 1),
            ('*', Some('*')) => (Tok::Caret, 2),
            ('*', Some('=')) => (Tok::StarAssign, 2),
            ('*', _) | ('・', _) | ('·', _) => (Tok::Star, 1),
            ('/', Some('=')) => (Tok::SlashAssign, 2),
            ('/', _) => (Tok::Slash, 1),
            ('^', _) => (Tok::Caret, 1),
            ('%', _) => (Tok::Percent, 1),
            ('=', Some('=')) => (Tok::Eq, 2),
            ('=', Some('>')) => (Tok::FatArrow, 2),
            ('=', _) => (Tok::Assign, 1),
            ('!', Some('=')) => (Tok::Ne, 2),
            ('!', _) => (Tok::Bang, 1),
            ('<', Some('=')) => (Tok::Le, 2),
            ('<', _) => (Tok::Lt, 1),
            ('>', Some('=')) => (Tok::Ge, 2),
            ('>', _) => (Tok::Gt, 1),
            ('&', Some('&')) => (Tok::AndAnd, 2),
            ('|', Some('|')) => (Tok::OrOr, 2),
            ('≠', _) => (Tok::Ne, 1),
            ('≤', _) | ('≦', _) => (Tok::Le, 1),
            ('≥', _) | ('≧', _) => (Tok::Ge, 1),
            ('→', _) => (Tok::Arrow, 1),
            ('⇒', _) => (Tok::FatArrow, 1),
            ('〜', _) | ('~', _) => (Tok::DotDot, 1),
            _ => {
                let shown = self.raw_at(0).unwrap_or(c);
                let mut e = self.err(start, t!("unexpected character '{}'", shown));
                if c == '&' || c == '|' {
                    e = e.hint(t!(
                        "for 'and' write {} or &&; for 'or' write {} or ||",
                        crate::keywords::kw(Kw::And),
                        crate::keywords::kw(Kw::Or)
                    ));
                }
                return Err(e);
            }
        };
        match tok {
            Tok::LParen | Tok::LBracket | Tok::LBrace => self.stack.push(c),
            Tok::RParen | Tok::RBracket | Tok::RBrace => {
                self.stack.pop();
            }
            _ => {}
        }
        for _ in 0..len {
            self.bump();
        }
        self.push(tok, start);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn toks(src: &str) -> Vec<Tok> {
        let ks = KeywordSet::for_source(src);
        lex(src, 0, 0, &ks)
            .unwrap()
            .into_iter()
            .map(|t| t.tok)
            .collect()
    }

    #[test]
    fn full_width_and_japanese_punctuation() {
        assert_eq!(
            toks("ｘ＝１２×３、"),
            vec![
                Tok::Ident("x".into()),
                Tok::Assign,
                Tok::Num("12".into()),
                Tok::Star,
                Tok::Num("3".into()),
                Tok::Comma,
                Tok::Eof
            ]
        );
        assert_eq!(toks("1〜10")[1], Tok::DotDot);
    }

    #[test]
    fn keywords_units_and_strings() {
        let t = toks("もし 値段 >= 3万円 なら { 表示(「高い「とても」」) }");
        assert_eq!(t[0], Tok::Kw(Kw::If));
        assert_eq!(t[3], Tok::Num("3".into()));
        assert_eq!(t[4], Tok::Ident("万円".into()));
        assert_eq!(t[5], Tok::Kw(Kw::Then));
        assert_eq!(t[9], Tok::Str(vec![StrPiece::Lit("高い「とても」".into())]));
        let t = toks("\"合計 {a + b} 円\"");
        assert_eq!(
            t[0],
            Tok::Str(vec![
                StrPiece::Lit("合計 ".into()),
                StrPiece::Code("a + b".into(), 9),
                StrPiece::Lit(" 円".into())
            ])
        );
        assert_eq!(toks("$5")[0], Tok::CurNum("$".into(), "5".into()));
        assert_eq!(toks("25°C")[1], Tok::Ident("°C".into()));
    }

    #[test]
    fn newlines_inside_parens_are_ignored() {
        let t = toks("f(1,\n2)\nx");
        assert_eq!(t.iter().filter(|t| **t == Tok::Newline).count(), 1);
    }
}
