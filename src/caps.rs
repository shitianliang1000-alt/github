//! Capabilities: what a program is allowed to touch.
//!
//! A Kotoba program cannot read files, write files or read environment
//! variables unless it says so at the top:
//!
//! ```text
//! needs files.read "./data"
//! needs files.write "./out"
//! needs env
//! ```
//!
//! Before running, `kotoba` shows these requests and asks for approval.
//! At run time every file path is checked against the approved folders
//! (after resolving `..` and symbolic links), so a program — including
//! one written by an AI — can do exactly what it declared and nothing more.

use crate::ast::{Program, StmtKind};
use crate::diag::{tr, ErrorKind, KError, KResult, Span};
use std::path::{Component, Path, PathBuf};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum CapKind {
    FilesRead,
    FilesWrite,
    Env,
}

impl CapKind {
    pub fn canonical(self) -> &'static str {
        match self {
            CapKind::FilesRead => "files.read",
            CapKind::FilesWrite => "files.write",
            CapKind::Env => "env",
        }
    }

    /// Human description in the current message language.
    pub fn describe(self) -> &'static str {
        match self {
            CapKind::FilesRead => tr("ファイルの読み取り", "read files"),
            CapKind::FilesWrite => tr("ファイルの書き込み", "write files"),
            CapKind::Env => tr("環境変数の読み取り", "read environment variables"),
        }
    }
}

const NAMES: &[(&str, CapKind)] = &[
    ("files.read", CapKind::FilesRead),
    ("file.read", CapKind::FilesRead),
    ("ファイル.読む", CapKind::FilesRead),
    ("ファイル.読み取り", CapKind::FilesRead),
    ("文件.读取", CapKind::FilesRead),
    ("파일.읽기", CapKind::FilesRead),
    ("archivos.leer", CapKind::FilesRead),
    ("fichiers.lire", CapKind::FilesRead),
    ("arquivos.ler", CapKind::FilesRead),
    ("files.write", CapKind::FilesWrite),
    ("file.write", CapKind::FilesWrite),
    ("ファイル.書く", CapKind::FilesWrite),
    ("ファイル.書き込み", CapKind::FilesWrite),
    ("文件.写入", CapKind::FilesWrite),
    ("파일.쓰기", CapKind::FilesWrite),
    ("archivos.escribir", CapKind::FilesWrite),
    ("fichiers.écrire", CapKind::FilesWrite),
    ("arquivos.escrever", CapKind::FilesWrite),
    ("env", CapKind::Env),
    ("環境変数", CapKind::Env),
    ("环境变量", CapKind::Env),
    ("환경변수", CapKind::Env),
];

/// How a permission is spelled in a language (for `kotoba translate`).
pub fn cap_name(kind: CapKind, lang: &str) -> &'static str {
    let names: [&str; 7] = match kind {
        CapKind::FilesRead => [
            "files.read",
            "ファイル.読む",
            "文件.读取",
            "파일.읽기",
            "archivos.leer",
            "fichiers.lire",
            "arquivos.ler",
        ],
        CapKind::FilesWrite => [
            "files.write",
            "ファイル.書く",
            "文件.写入",
            "파일.쓰기",
            "archivos.escribir",
            "fichiers.écrire",
            "arquivos.escrever",
        ],
        CapKind::Env => [
            "env",
            "環境変数",
            "环境变量",
            "환경변수",
            "env",
            "env",
            "env",
        ],
    };
    let i = crate::keywords::LANGS
        .iter()
        .position(|l| *l == lang)
        .unwrap_or(0);
    names[i]
}

pub fn cap_kind(name: &str) -> Option<CapKind> {
    NAMES.iter().find(|(n, _)| *n == name).map(|(_, k)| *k)
}

/// The capability a built-in function requires, if any.
pub fn builtin_cap(canonical: &str) -> Option<CapKind> {
    match canonical {
        "read_text" | "read_lines" | "read_csv" | "file_exists" | "list_files" => {
            Some(CapKind::FilesRead)
        }
        "write_text" | "append_text" | "write_csv" => Some(CapKind::FilesWrite),
        "env" => Some(CapKind::Env),
        _ => None,
    }
}

/// One `needs` line.
#[derive(Clone, Debug)]
pub struct Need {
    pub kind: CapKind,
    /// The folder as written (files only). `None` means the current folder.
    pub path: Option<String>,
    pub span: Span,
}

impl Need {
    pub fn describe(&self) -> String {
        match (self.kind, &self.path) {
            (CapKind::Env, _) => self.kind.describe().to_string(),
            (_, Some(p)) => format!("{}: {}", self.kind.describe(), p),
            (_, None) => format!(
                "{}: {}",
                self.kind.describe(),
                tr("今のフォルダ (.)", "current folder (.)")
            ),
        }
    }
}

/// Collect and validate the `needs` lines of a program.
pub fn collect_needs(prog: &Program) -> KResult<Vec<Need>> {
    let mut out = Vec::new();
    for s in &prog.stmts {
        if let StmtKind::Needs { cap, arg } = &s.kind {
            let kind = cap_kind(cap).ok_or_else(|| {
                KError::new(
                    ErrorKind::Capability,
                    Some(s.span),
                    format!("「{}」という権限はありません", cap),
                    format!("unknown permission '{}'", cap),
                )
                .hint(
                    "使える権限: files.read \"フォルダ\"、files.write \"フォルダ\"、env（日本語: ファイル.読む / ファイル.書く / 環境変数）",
                    "available: files.read \"folder\", files.write \"folder\", env",
                )
            })?;
            if kind == CapKind::Env && arg.is_some() {
                let line = needs_line(CapKind::Env, crate::diag::code_lang());
                return Err(KError::new(
                    ErrorKind::Capability,
                    Some(s.span),
                    format!("{} にはフォルダを書きません", line),
                    format!("{} does not take a folder", line),
                ));
            }
            out.push(Need {
                kind,
                path: arg.as_ref().map(|a| a.to_string()),
                span: s.span,
            });
        }
    }
    Ok(out)
}

/// Approved capabilities, with folders resolved to absolute paths.
#[derive(Clone, Debug, Default)]
pub struct Caps {
    pub read: Vec<PathBuf>,
    pub write: Vec<PathBuf>,
    pub env: bool,
    /// The language the program is written in, so that hints show the
    /// permission line as the program would spell it ("" for English).
    pub lang: &'static str,
}

/// How a program written in `lang` declares a permission, without the
/// folder: `needs files.read`, `必要 ファイル.読む`, ...
pub fn needs_line(kind: CapKind, lang: &str) -> String {
    let lang = if lang.is_empty() { "en" } else { lang };
    let word = crate::keywords::spellings(crate::keywords::Kw::Needs, lang)
        .first()
        .copied()
        .unwrap_or("needs");
    format!("{} {}", word, cap_name(kind, lang))
}

/// Make a path absolute and remove `.` / `..` without touching the disk.
pub fn normalize(base: &Path, p: &Path) -> PathBuf {
    let joined = if p.is_absolute() {
        p.to_path_buf()
    } else {
        base.join(p)
    };
    let mut out = PathBuf::new();
    for c in joined.components() {
        match c {
            Component::ParentDir => {
                out.pop();
            }
            Component::CurDir => {}
            other => out.push(other.as_os_str()),
        }
    }
    out
}

/// A path as people write it: without the `\\?\` that Windows puts in
/// front of resolved paths.
pub fn show_path(p: &Path) -> String {
    let s = p.display().to_string();
    if let Some(rest) = s.strip_prefix(r"\\?\UNC\") {
        format!(r"\\{}", rest)
    } else if let Some(rest) = s.strip_prefix(r"\\?\") {
        rest.to_string()
    } else {
        s
    }
}

/// Resolve symbolic links as far as the path exists.
fn resolve(base: &Path, p: &Path) -> PathBuf {
    let abs = normalize(base, p);
    if let Ok(c) = abs.canonicalize() {
        return c;
    }
    // The file does not exist (yet): resolve the deepest existing ancestor.
    let mut existing = abs.clone();
    let mut rest = Vec::new();
    while !existing.exists() {
        match existing.file_name() {
            Some(name) => rest.push(name.to_os_string()),
            None => return abs,
        }
        if !existing.pop() {
            return abs;
        }
    }
    let mut out = existing.canonicalize().unwrap_or(existing);
    for name in rest.into_iter().rev() {
        out.push(name);
    }
    out
}

impl Caps {
    pub fn none() -> Caps {
        Caps::default()
    }

    /// Grant everything a program asked for (after the user approved).
    pub fn grant(needs: &[Need], base: &Path) -> Caps {
        let mut caps = Caps::none();
        for n in needs {
            let folder = || resolve(base, Path::new(n.path.as_deref().unwrap_or(".")));
            match n.kind {
                CapKind::FilesRead => caps.read.push(folder()),
                CapKind::FilesWrite => caps.write.push(folder()),
                CapKind::Env => caps.env = true,
            }
        }
        caps
    }

    /// The same permissions, for a program written in `lang`.
    pub fn for_lang(mut self, lang: &'static str) -> Caps {
        self.lang = lang;
        self
    }

    fn check(
        &self,
        kind: CapKind,
        roots: &[PathBuf],
        path: &str,
        base: &Path,
    ) -> Result<PathBuf, KError> {
        let full = resolve(base, Path::new(path));
        if roots.iter().any(|r| full.starts_with(r)) {
            return Ok(full);
        }
        if roots.is_empty() {
            return Err(KError::new(
                ErrorKind::Capability,
                None,
                format!(
                    "このプログラムには「{}」の権限がありません（{}）",
                    kind.describe(),
                    path
                ),
                format!(
                    "this program has no permission to {} ({})",
                    kind.describe(),
                    path
                ),
            )
            .hint(
                format!(
                    "ファイルの先頭に {} \"フォルダ\" と書き、実行時に許可します",
                    needs_line(kind, self.lang)
                ),
                format!(
                    "declare it at the top of the file: {} \"folder\"",
                    needs_line(kind, self.lang)
                ),
            ));
        }
        // The folders were resolved (on Windows, to long `\\?\` names), so
        // compare them with the resolved working folder too.
        let real_base = resolve(base, Path::new("."));
        let allowed: Vec<String> = roots
            .iter()
            .map(
                |r| match r.strip_prefix(&real_base).or_else(|_| r.strip_prefix(base)) {
                    Ok(rel) if rel.as_os_str().is_empty() => ".".to_string(),
                    Ok(rel) => {
                        let parts: Vec<String> = rel
                            .components()
                            .map(|c| c.as_os_str().to_string_lossy().to_string())
                            .collect();
                        format!("./{}", parts.join("/"))
                    }
                    Err(_) => show_path(r),
                },
            )
            .collect();
        Err(KError::new(
            ErrorKind::Capability,
            None,
            format!(
                "「{}」は、{}を許可されたフォルダの外です",
                path,
                kind.describe()
            ),
            format!(
                "'{}' is outside the folders where this program may {}",
                path,
                kind.describe()
            ),
        )
        .hint(
            format!(
                "許可されているのは {} の中だけです。別のフォルダを使うなら {} \"フォルダ\" を書き足します",
                allowed.join("、"),
                needs_line(kind, self.lang)
            ),
            format!(
                "only {} {} allowed; to use another folder, add {} \"folder\"",
                allowed.join(", "),
                if allowed.len() == 1 { "is" } else { "are" },
                needs_line(kind, self.lang)
            ),
        ))
    }

    pub fn check_read(&self, path: &str, base: &Path) -> Result<PathBuf, KError> {
        self.check(CapKind::FilesRead, &self.read, path, base)
    }

    pub fn check_write(&self, path: &str, base: &Path) -> Result<PathBuf, KError> {
        self.check(CapKind::FilesWrite, &self.write, path, base)
    }

    pub fn check_env(&self) -> Result<(), KError> {
        if self.env {
            Ok(())
        } else {
            Err(KError::new(
                ErrorKind::Capability,
                None,
                "このプログラムには環境変数を読む権限がありません",
                "this program has no permission to read environment variables",
            )
            .hint(
                format!(
                    "ファイルの先頭に {} と書きます",
                    needs_line(CapKind::Env, self.lang)
                ),
                format!(
                    "declare it at the top of the file: {}",
                    needs_line(CapKind::Env, self.lang)
                ),
            ))
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn paths_stay_inside_roots() {
        let base = std::env::temp_dir().join("kotoba_caps_test");
        std::fs::create_dir_all(base.join("data")).unwrap();
        let needs = vec![Need {
            kind: CapKind::FilesRead,
            path: Some("./data".into()),
            span: Span::new(0, 0, 0),
        }];
        let caps = Caps::grant(&needs, &base);
        assert!(caps.check_read("data/a.csv", &base).is_ok());
        assert!(caps.check_read("./data/../data/b.txt", &base).is_ok());
        assert!(caps.check_read("data/../secret.txt", &base).is_err());
        assert!(caps.check_read("/etc/passwd", &base).is_err());
        assert!(caps.check_write("data/a.csv", &base).is_err());
        assert!(caps.check_env().is_err());
        assert_eq!(cap_kind("ファイル.読む"), Some(CapKind::FilesRead));
    }

    /// The working folder may be spelled differently from the resolved
    /// folders (a symbolic link here; a short 8.3 name or a `\\?\` prefix on
    /// Windows): hints still show the folder the way the program wrote it.
    #[cfg(unix)]
    #[test]
    fn hints_show_folders_as_written() {
        let real = std::env::temp_dir().join(format!("kotoba_caps_real_{}", std::process::id()));
        let link = std::env::temp_dir().join(format!("kotoba_caps_link_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&real);
        let _ = std::fs::remove_file(&link);
        std::fs::create_dir_all(real.join("data")).unwrap();
        std::os::unix::fs::symlink(&real, &link).unwrap();
        let needs = vec![
            Need {
                kind: CapKind::FilesRead,
                path: Some("./data".into()),
                span: Span::new(0, 0, 0),
            },
            Need {
                kind: CapKind::FilesRead,
                path: Some("./out/sub".into()),
                span: Span::new(0, 0, 0),
            },
        ];
        let caps = Caps::grant(&needs, &link);
        let err = caps.check_read("../x.txt", &link).unwrap_err();
        let hint = crate::diag::render(&err);
        assert!(hint.contains("./data, ./out/sub"), "{}", hint);
        let _ = std::fs::remove_file(&link);
        let _ = std::fs::remove_dir_all(&real);
    }

    #[test]
    fn windows_prefixes_are_not_shown() {
        assert_eq!(
            show_path(Path::new(r"\\?\C:\Users\a\data")),
            r"C:\Users\a\data"
        );
        assert_eq!(
            show_path(Path::new(r"\\?\UNC\server\share")),
            r"\\server\share"
        );
        assert_eq!(show_path(Path::new("/home/a/data")), "/home/a/data");
    }
}
