//! CSV reading and writing (RFC 4180; also tab- and semicolon-separated
//! files, a UTF-8 BOM and CRLF line endings).

fn detect_delimiter(text: &str) -> char {
    let first = text.lines().next().unwrap_or("");
    let count = |d: char| {
        let mut n = 0;
        let mut q = false;
        for c in first.chars() {
            if c == '"' {
                q = !q;
            } else if c == d && !q {
                n += 1;
            }
        }
        n
    };
    let (comma, tab, semi) = (count(','), count('\t'), count(';'));
    if tab > comma && tab >= semi {
        '\t'
    } else if semi > comma {
        ';'
    } else {
        ','
    }
}

pub fn parse_rows(text: &str) -> Vec<Vec<String>> {
    let text = text.trim_start_matches('\u{feff}');
    let delim = detect_delimiter(text);
    let mut rows = Vec::new();
    let mut row: Vec<String> = Vec::new();
    let mut field = String::new();
    let mut in_quotes = false;
    let mut content = false;
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        if in_quotes {
            if c == '"' {
                if chars.peek() == Some(&'"') {
                    chars.next();
                    field.push('"');
                } else {
                    in_quotes = false;
                }
            } else {
                field.push(c);
            }
            continue;
        }
        match c {
            '"' => {
                in_quotes = true;
                content = true;
            }
            '\r' => {}
            '\n' => {
                row.push(std::mem::take(&mut field));
                if content || row.len() > 1 {
                    rows.push(std::mem::take(&mut row));
                } else {
                    row.clear();
                }
                content = false;
            }
            c if c == delim => {
                row.push(std::mem::take(&mut field));
                content = true;
            }
            c => {
                field.push(c);
                content = true;
            }
        }
    }
    if content || !row.is_empty() {
        row.push(field);
        rows.push(row);
    }
    rows
}

fn quote_field(f: &str) -> String {
    if f.contains([',', '"', '\n', '\r']) || f.starts_with(' ') || f.ends_with(' ') {
        format!("\"{}\"", f.replace('"', "\"\""))
    } else {
        f.to_string()
    }
}

/// Rows to CSV text. A BOM is added when there is non-ASCII text, so
/// spreadsheet programs open Japanese (and other) text correctly.
pub fn write_rows(rows: &[Vec<String>]) -> String {
    let mut out = String::new();
    for r in rows {
        let line: Vec<String> = r.iter().map(|f| quote_field(f)).collect();
        out.push_str(&line.join(","));
        out.push_str("\r\n");
    }
    if out.is_ascii() {
        out
    } else {
        format!("\u{feff}{}", out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parse_and_write() {
        let rows =
            parse_rows("\u{feff}名前,金額\r\n\"山田, 太郎\",\"1,500円\"\n\n\"say \"\"hi\"\"\",3\n");
        assert_eq!(rows.len(), 3);
        assert_eq!(rows[1], vec!["山田, 太郎", "1,500円"]);
        assert_eq!(rows[2], vec!["say \"hi\"", "3"]);
        let text = write_rows(&rows);
        assert_eq!(parse_rows(&text), rows);
        assert_eq!(
            parse_rows("a\tb\n1\t2"),
            vec![vec!["a", "b"], vec!["1", "2"]]
        );
    }
}
