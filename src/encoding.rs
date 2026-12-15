//! Text files the way people save them.
//!
//! Most files are UTF-8, but not all of them. Excel in Japan saves CSV in
//! Shift_JIS (Windows code page 932) unless told otherwise, and so are the
//! statements many Japanese banks let you download. Excel's "Unicode text"
//! is UTF-16. Kotoba reads all of these, so a household budget can start
//! from the very file the bank gave you. It always writes UTF-8.

mod cp932;

use std::sync::OnceLock;

/// How a file's bytes turned out to be written.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Encoding {
    Utf8,
    Utf16,
    ShiftJis,
}

/// Bytes as text: UTF-8 (with or without a byte order mark), UTF-16 with a
/// byte order mark, or Shift_JIS. `None` when they are none of these.
pub fn decode(bytes: &[u8]) -> Option<(String, Encoding)> {
    if let Some(rest) = bytes.strip_prefix(b"\xEF\xBB\xBF") {
        return std::str::from_utf8(rest)
            .ok()
            .map(|s| (s.to_string(), Encoding::Utf8));
    }
    if let Some(rest) = bytes.strip_prefix(b"\xFF\xFE") {
        return utf16(rest, u16::from_le_bytes).map(|s| (s, Encoding::Utf16));
    }
    if let Some(rest) = bytes.strip_prefix(b"\xFE\xFF") {
        return utf16(rest, u16::from_be_bytes).map(|s| (s, Encoding::Utf16));
    }
    if let Ok(s) = std::str::from_utf8(bytes) {
        return Some((s.to_string(), Encoding::Utf8));
    }
    // Japanese text in Shift_JIS is practically never valid UTF-8, so a
    // file that is not UTF-8 is tried as Shift_JIS.
    shift_jis(bytes).map(|s| (s, Encoding::ShiftJis))
}

fn utf16(bytes: &[u8], unit: fn([u8; 2]) -> u16) -> Option<String> {
    if bytes.len() % 2 != 0 {
        return None;
    }
    let units: Vec<u16> = bytes.chunks_exact(2).map(|c| unit([c[0], c[1]])).collect();
    String::from_utf16(&units).ok()
}

/// Windows code page 932, which is what "Shift_JIS" means in practice.
pub fn shift_jis(bytes: &[u8]) -> Option<String> {
    let table = table();
    let mut out = String::with_capacity(bytes.len() * 3 / 2);
    let mut i = 0;
    while i < bytes.len() {
        let b = bytes[i];
        i += 1;
        match b {
            0x00..=0x7F => out.push(b as char),
            // Half-width katakana.
            0xA1..=0xDF => out.push(char::from_u32(0xFF61 + (b - 0xA1) as u32)?),
            0x81..=0x9F | 0xE0..=0xFC => {
                let t = *bytes.get(i)?;
                i += 1;
                let col = match t {
                    0x40..=0x7E => t - 0x40,
                    0x80..=0xFC => t - 0x41,
                    _ => return None,
                } as usize;
                let c = match b {
                    // Characters people defined themselves (外字).
                    0xF0..=0xF9 => {
                        char::from_u32(0xE000 + ((b - 0xF0) as usize * 188 + col) as u32)?
                    }
                    _ => {
                        let row = match b {
                            0x81..=0x9F => b - 0x81,
                            0xE0..=0xEF => b - 0xE0 + 31,
                            _ => b - 0xFA + 47,
                        } as usize;
                        table[row * 188 + col]
                    }
                };
                if c == '\u{FFFD}' {
                    return None;
                }
                out.push(c);
            }
            _ => return None,
        }
    }
    Some(out)
}

fn table() -> &'static [char] {
    static TABLE: OnceLock<Vec<char>> = OnceLock::new();
    TABLE.get_or_init(|| cp932::ROWS.iter().flat_map(|r| r.chars()).collect())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_row_has_a_character_for_each_trail_byte() {
        for (k, row) in cp932::ROWS.iter().enumerate() {
            assert_eq!(row.chars().count(), 188, "row {}", k);
        }
    }

    #[test]
    fn reads_what_excel_and_banks_write() {
        // 日付,金額 / 2026-12-01,1500円 in Shift_JIS, with Windows line ends.
        let sjis = b"\x93\xfa\x95\x74,\x8b\xe0\x8a\x7a\r\n2026-12-01,1500\x89\x7e\r\n";
        assert_eq!(
            decode(sjis),
            Some((
                "日付,金額\r\n2026-12-01,1500円\r\n".to_string(),
                Encoding::ShiftJis
            ))
        );
        // Half-width katakana, the yen sign and full-width signs.
        assert_eq!(
            shift_jis(b"\xb6\xc3\xde\xa8 \x81\x8f \x81\x60 \x87\x40").as_deref(),
            Some("ｶﾃﾞｨ ￥ ～ ①")
        );
        // A user-defined character.
        assert_eq!(shift_jis(b"\xf0\x40").as_deref(), Some("\u{E000}"));
        // A lead byte without its second half, or a pair with no character.
        assert_eq!(shift_jis(b"\x93"), None);
        assert_eq!(shift_jis(b"\x85\x40"), None);
    }

    #[test]
    fn byte_order_marks_are_not_part_of_the_text() {
        assert_eq!(
            decode(b"\xEF\xBB\xBF\xE6\x97\xA5\xE4\xBB\x98"),
            Some(("日付".to_string(), Encoding::Utf8))
        );
        assert_eq!(
            decode(b"\xFF\xFE\xE5\x65\xD8\x4E"),
            Some(("日付".to_string(), Encoding::Utf16))
        );
        assert_eq!(
            decode(b"\xFE\xFF\x65\xE5\x4E\xD8"),
            Some(("日付".to_string(), Encoding::Utf16))
        );
        assert_eq!(
            decode(b"plain"),
            Some(("plain".to_string(), Encoding::Utf8))
        );
        // Not text in any of these encodings.
        assert_eq!(decode(b"\x00\xff\xfe\x80"), None);
    }
}
