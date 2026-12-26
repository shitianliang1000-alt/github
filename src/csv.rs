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

/// The rows, each with the number of the line it starts on, and whether
/// commas separate the cells.
pub fn parse_rows(text: &str) -> (Vec<(usize, Vec<String>)>, bool) {
    let text = text.trim_start_matches('\u{feff}');
    let delim = detect_delimiter(text);
    let mut rows = Vec::new();
    let mut line = 1;
    let mut first_line = 1;
    let mut row: Vec<String> = Vec::new();
    let mut field = String::new();
    let mut in_quotes = false;
    let mut content = false;
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\n' {
            line += 1;
        }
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
                    rows.push((first_line, std::mem::take(&mut row)));
                } else {
                    row.clear();
                }
                first_line = line;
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
        rows.push((first_line, row));
    }
    (rows, delim == ',')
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
        let cells = |text: &str| -> Vec<Vec<String>> {
            let (rows, _) = parse_rows(text);
            rows.into_iter().map(|(_, cells)| cells).collect()
        };
        let text = "\u{feff}名前,金額\r\n\"山田, 太郎\",\"1,500円\"\n\n\"say \"\"hi\"\"\",3\n";
        let rows = cells(text);
        assert_eq!(rows.len(), 3);
        assert_eq!(rows[1], vec!["山田, 太郎", "1,500円"]);
        assert_eq!(rows[2], vec!["say \"hi\"", "3"]);
        assert_eq!(cells(&write_rows(&rows)), rows);
        assert_eq!(cells("a\tb\n1\t2"), vec![vec!["a", "b"], vec!["1", "2"]]);
        let (rows, comma) = parse_rows("a;b\n\"1\n2\";3\n\n4;5");
        let lines: Vec<usize> = rows.iter().map(|(line, _)| *line).collect();
        assert_eq!((lines, comma), (vec![1, 2, 5], false));
    }
}
