//! JSON reading and writing. Numbers are read exactly (`0.1` stays 0.1).

use crate::diag::{ErrorKind, KError};
use crate::num::{Num, Ratio};
use crate::value::{MapData, Value};
use std::rc::Rc;

const MAX_DEPTH: usize = 512;

fn bad(pos: usize, ja: &str, en: &str) -> KError {
    KError::new(
        ErrorKind::Type,
        None,
        format!("JSON を読めません（{} 文字目付近）: {}", pos + 1, ja),
        format!("invalid JSON (near character {}): {}", pos + 1, en),
    )
}

struct P<'a> {
    s: &'a [u8],
    i: usize,
    depth: usize,
}

impl<'a> P<'a> {
    fn ws(&mut self) {
        while self.i < self.s.len() && matches!(self.s[self.i], b' ' | b'\t' | b'\n' | b'\r') {
            self.i += 1;
        }
    }

    fn lit(&mut self, word: &str, v: Value) -> Result<Value, KError> {
        if self.s[self.i..].starts_with(word.as_bytes()) {
            self.i += word.len();
            Ok(v)
        } else {
            Err(bad(self.i, "知らない単語です", "unexpected word"))
        }
    }

    fn value(&mut self) -> Result<Value, KError> {
        self.ws();
        if self.depth > MAX_DEPTH {
            return Err(bad(self.i, "入れ子が深すぎます", "nesting too deep"));
        }
        let c = *self
            .s
            .get(self.i)
            .ok_or_else(|| bad(self.i, "途中で終わっています", "unexpected end"))?;
        match c {
            b'{' => {
                self.i += 1;
                self.depth += 1;
                let mut m = MapData::new();
                self.ws();
                if self.s.get(self.i) == Some(&b'}') {
                    self.i += 1;
                    self.depth -= 1;
                    return Ok(Value::map(m));
                }
                loop {
                    self.ws();
                    if self.s.get(self.i) != Some(&b'"') {
                        return Err(bad(
                            self.i,
                            "キーは \"…\" で書きます",
                            "expected a string key",
                        ));
                    }
                    let k = self.string()?;
                    self.ws();
                    if self.s.get(self.i) != Some(&b':') {
                        return Err(bad(self.i, ": が必要です", "expected ':'"));
                    }
                    self.i += 1;
                    let v = self.value()?;
                    m.set(Rc::from(k), v);
                    self.ws();
                    match self.s.get(self.i) {
                        Some(b',') => self.i += 1,
                        Some(b'}') => {
                            self.i += 1;
                            break;
                        }
                        _ => return Err(bad(self.i, ", か } が必要です", "expected ',' or '}'")),
                    }
                }
                self.depth -= 1;
                Ok(Value::map(m))
            }
            b'[' => {
                self.i += 1;
                self.depth += 1;
                let mut v = Vec::new();
                self.ws();
                if self.s.get(self.i) == Some(&b']') {
                    self.i += 1;
                    self.depth -= 1;
                    return Ok(Value::list(v));
                }
                loop {
                    v.push(self.value()?);
                    self.ws();
                    match self.s.get(self.i) {
                        Some(b',') => self.i += 1,
                        Some(b']') => {
                            self.i += 1;
                            break;
                        }
                        _ => return Err(bad(self.i, ", か ] が必要です", "expected ',' or ']'")),
                    }
                }
                self.depth -= 1;
                Ok(Value::list(v))
            }
            b'"' => Ok(Value::Str(Rc::from(self.string()?))),
            b't' => self.lit("true", Value::Bool(true)),
            b'f' => self.lit("false", Value::Bool(false)),
            b'n' => self.lit("null", Value::Nil),
            b'-' | b'0'..=b'9' => {
                let start = self.i;
                self.i += 1;
                while self.i < self.s.len()
                    && matches!(
                        self.s[self.i],
                        b'0'..=b'9' | b'.' | b'e' | b'E' | b'+' | b'-'
                    )
                {
                    self.i += 1;
                }
                let text = std::str::from_utf8(&self.s[start..self.i]).unwrap();
                Ratio::parse_decimal(text)
                    .map(|r| Value::Num(Num::E(r)))
                    .ok_or_else(|| bad(start, "数として読めません", "invalid number"))
            }
            _ => Err(bad(self.i, "予期しない文字です", "unexpected character")),
        }
    }

    fn hex4(&mut self) -> Result<u32, KError> {
        let h = self
            .s
            .get(self.i..self.i + 4)
            .ok_or_else(|| bad(self.i, "\\u の後に4桁が必要です", "expected 4 hex digits"))?;
        let v = u32::from_str_radix(std::str::from_utf8(h).unwrap_or("x"), 16)
            .map_err(|_| bad(self.i, "\\u の後に4桁が必要です", "expected 4 hex digits"))?;
        self.i += 4;
        Ok(v)
    }

    fn string(&mut self) -> Result<String, KError> {
        self.i += 1; // opening quote
        let mut out = String::new();
        loop {
            let start = self.i;
            while self.i < self.s.len() && self.s[self.i] != b'"' && self.s[self.i] != b'\\' {
                self.i += 1;
            }
            out.push_str(
                std::str::from_utf8(&self.s[start..self.i])
                    .map_err(|_| bad(start, "文字コードが不正です", "invalid UTF-8"))?,
            );
            match self.s.get(self.i) {
                Some(b'"') => {
                    self.i += 1;
                    return Ok(out);
                }
                Some(b'\\') => {
                    self.i += 1;
                    let e = *self
                        .s
                        .get(self.i)
                        .ok_or_else(|| bad(self.i, "途中で終わっています", "unexpected end"))?;
                    self.i += 1;
                    match e {
                        b'"' => out.push('"'),
                        b'\\' => out.push('\\'),
                        b'/' => out.push('/'),
                        b'b' => out.push('\u{8}'),
                        b'f' => out.push('\u{c}'),
                        b'n' => out.push('\n'),
                        b'r' => out.push('\r'),
                        b't' => out.push('\t'),
                        b'u' => {
                            let mut cp = self.hex4()?;
                            if (0xD800..0xDC00).contains(&cp)
                                && self.s.get(self.i..self.i + 2) == Some(b"\\u")
                            {
                                self.i += 2;
                                let lo = self.hex4()?;
                                cp = 0x10000
                                    + ((cp - 0xD800) << 10)
                                    + (lo.wrapping_sub(0xDC00) & 0x3FF);
                            }
                            out.push(char::from_u32(cp).unwrap_or('\u{FFFD}'));
                        }
                        _ => return Err(bad(self.i, "不正なエスケープです", "invalid escape")),
                    }
                }
                _ => return Err(bad(self.i, "文字列が閉じていません", "unterminated string")),
            }
        }
    }
}

pub fn parse(text: &str) -> Result<Value, KError> {
    let text = text.trim_start_matches('\u{feff}');
    let mut p = P {
        s: text.as_bytes(),
        i: 0,
        depth: 0,
    };
    let v = p.value()?;
    p.ws();
    if p.i != p.s.len() {
        return Err(bad(
            p.i,
            "余分な文字があります",
            "extra characters after the value",
        ));
    }
    Ok(v)
}

fn escape(s: &str, out: &mut String) {
    out.push('"');
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
}

fn number(n: &Num) -> String {
    match n {
        Num::E(r) if r.terminating_digits().is_some_and(|k| k <= 30) => r.to_decimal_string(),
        _ => {
            let f = n.to_f64();
            if f.is_finite() {
                format!("{}", f)
            } else {
                "null".into()
            }
        }
    }
}

fn write(v: &Value, indent: Option<usize>, level: usize, out: &mut String) -> Result<(), KError> {
    if level > MAX_DEPTH {
        return Err(KError::new(
            ErrorKind::Limit,
            None,
            "入れ子が深すぎて JSON にできません",
            "too deeply nested for JSON",
        ));
    }
    let nl = |out: &mut String, lvl: usize| {
        if let Some(n) = indent {
            out.push('\n');
            out.push_str(&" ".repeat(n * lvl));
        }
    };
    match v {
        Value::Nil => out.push_str("null"),
        Value::Bool(b) => out.push_str(if *b { "true" } else { "false" }),
        Value::Num(n) => out.push_str(&number(n)),
        Value::Qty(..) => escape(&v.display(), out),
        Value::Str(s) => escape(s, out),
        Value::List(_) | Value::Range(..) => {
            let items = v.as_list().unwrap_or_default();
            if items.is_empty() {
                out.push_str("[]");
                return Ok(());
            }
            out.push('[');
            for (i, it) in items.iter().enumerate() {
                if i > 0 {
                    out.push(',');
                }
                nl(out, level + 1);
                write(it, indent, level + 1, out)?;
            }
            nl(out, level);
            out.push(']');
        }
        Value::Map(m) => {
            let m = m.borrow();
            if m.is_empty() {
                out.push_str("{}");
                return Ok(());
            }
            out.push('{');
            for (i, (k, x)) in m.iter().enumerate() {
                if i > 0 {
                    out.push(',');
                }
                nl(out, level + 1);
                escape(k, out);
                out.push(':');
                if indent.is_some() {
                    out.push(' ');
                }
                write(x, indent, level + 1, out)?;
            }
            nl(out, level);
            out.push('}');
        }
        Value::Func(_) | Value::Builtin(_) => {
            return Err(KError::new(
                ErrorKind::Type,
                None,
                "関数は JSON にできません",
                "functions cannot be turned into JSON",
            ))
        }
    }
    Ok(())
}

pub fn to_text(v: &Value, indent: Option<usize>) -> Result<String, KError> {
    let mut out = String::new();
    write(v, indent, 0, &mut out)?;
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip() {
        let v = parse(
            r#"{"名前": "太郎", "点数": [90, 85.5, -1e2], "ok": true, "x": null, "s": "a\"bé"}"#,
        )
        .unwrap();
        assert_eq!(
            to_text(&v, None).unwrap(),
            r#"{"名前":"太郎","点数":[90,85.5,-100],"ok":true,"x":null,"s":"a\"bé"}"#
        );
        assert!(parse("[1, 2,]").is_err());
        assert!(parse("{\"a\": 1} x").is_err());
        let p = parse("0.1").unwrap();
        assert_eq!(p.display(), "0.1");
    }
}
