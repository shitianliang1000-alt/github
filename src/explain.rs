//! `kotoba explain`: what a program would do, read from its code before
//! it runs. The `kotoba` command prints this report for a file; the web
//! page (see `playground`) shows it for the program in its editor.

use crate::ast::Program;
use crate::caps::{self, CapKind, Need};
use crate::check;
use crate::diag;
use crate::keywords;
use crate::messages::{list, singular};
use std::collections::HashSet;
use std::path::Path;

/// Where the program is. It decides how the report names the program,
/// shows the folders it asks for, and says how to run its tests.
pub enum Place<'a> {
    /// A file, and the folder its permissions are counted from.
    File { path: &'a str, base: &'a Path },
    /// The web page, which has no files.
    Page,
}

/// "no errors", "1 error", "2 errors".
pub fn errors(n: usize) -> String {
    match n {
        0 => t!("no errors"),
        1 => t!("1 error"),
        _ => t!("{} errors", n),
    }
}

/// "no warnings", "1 warning", "2 warnings".
pub fn warnings(n: usize) -> String {
    match n {
        0 => t!("no warnings"),
        1 => t!("1 warning"),
        _ => t!("{} warnings", n),
    }
}

/// "no problems", "1 problem", "2 problems".
pub fn problems(n: usize) -> String {
    match n {
        0 => t!("no problems"),
        1 => t!("1 problem"),
        _ => t!("{} problems", n),
    }
}

/// Describe one permission request with the folder it resolves to.
pub fn describe_need(n: &Need, base: &Path) -> String {
    match n.kind {
        CapKind::Env => n.kind.describe(),
        _ => {
            let p = n.path.as_deref().unwrap_or(".");
            format!(
                "{}: {}  ({})",
                n.kind.describe(),
                p,
                caps::normalize(base, Path::new(p)).display()
            )
        }
    }
}

/// The report. `file` is the source number the program was added under
/// (`diag::add_source`).
pub fn report(prog: &Program, src: &str, file: u32, place: &Place) -> String {
    let a = check::analyze(prog);
    let checked = check::check(prog, &HashSet::new());
    let lines = src.lines().count();
    let mut out = String::new();
    let langs: Vec<String> = check::languages_used(src, file)
        .iter()
        .map(|c| keywords::lang_name(c).to_string())
        .collect();
    let langs = list(&langs);
    let name = match place {
        Place::File { path, .. } => path.to_string(),
        Place::Page => t!("This program"),
    };
    out.push_str(&if singular(lines) {
        t!("{} ({} line, written in {})", name, lines, langs)
    } else {
        t!("{} ({} lines, written in {})", name, lines, langs)
    });
    out.push_str("\n\n");

    let needs_word = keywords::kw(keywords::Kw::Needs);
    out.push_str(&format!("■ {}\n", t!("Permissions ({})", needs_word)));
    if a.needs.is_empty() {
        out.push_str(&format!(
            "  {}\n",
            t!("none — it cannot touch files or environment variables.")
        ));
    } else {
        for n in &a.needs {
            let shown = match place {
                Place::File { base, .. } => describe_need(n, base),
                Place::Page => n.describe(),
            };
            out.push_str(&format!("  • {}\n", shown));
        }
    }

    out.push_str(&format!("\n■ {}\n", t!("When run")));
    let top = a.top.describe();
    if top.is_empty() {
        out.push_str(&format!(
            "  {}\n",
            t!("it only computes; it does nothing outside.")
        ));
    } else {
        for d in top {
            out.push_str(&format!("  • {}\n", d));
        }
    }
    out.push_str(&format!(
        "  {}\n",
        t!("network: never (Kotoba has no network access)")
    ));

    if !a.functions.is_empty() {
        out.push_str(&format!("\n■ {}\n", t!("Functions")));
        for f in &a.functions {
            let mut what: Vec<String> = f.effects.describe();
            if !f.outer_writes.is_empty() {
                let vars = list(&f.outer_writes);
                what.push(if f.outer_writes.len() == 1 {
                    t!("changes the outer variable {}", vars)
                } else {
                    t!("changes the outer variables {}", vars)
                });
            }
            let desc = if what.is_empty() {
                t!("pure: same input, same result")
            } else {
                list(&what)
            };
            out.push_str(&format!(
                "  • {}({}) — {}\n",
                f.name,
                f.params.join(", "),
                desc
            ));
        }
    }
    if !a.units.is_empty() {
        out.push_str(&format!("\n■ {}\n", t!("Units used")));
        out.push_str(&format!("  {}\n", a.units.join("  ")));
    }
    out.push_str(&format!("\n■ {}\n", t!("Tests")));
    out.push_str(&format!(
        "  {}\n",
        match place {
            Place::File { path, .. } => t!("{} (run with: kotoba test {})", a.tests, path),
            Place::Page => t!("{} (run them with the Test button)", a.tests),
        }
    ));
    if !a.imports.is_empty() {
        out.push_str(&format!("\n■ {}\n", t!("Imports")));
        for i in &a.imports {
            out.push_str(&format!("  • {}\n", i));
        }
    }
    if !checked.errors.is_empty() || !checked.warnings.is_empty() {
        let (e, w) = (
            problems(checked.errors.len()),
            warnings(checked.warnings.len()),
        );
        match place {
            Place::File { path, .. } => out.push_str(&format!(
                "\n⚠ {}\n",
                t!("{} and {} (see: kotoba check {})", e, w, path)
            )),
            // A page has no `kotoba check`, so the problems are shown here.
            Place::Page => {
                out.push_str(&format!("\n⚠ {}\n\n", t!("{} and {}", e, w)));
                for p in &checked.errors {
                    out.push_str(&diag::render(p));
                }
                for p in &checked.warnings {
                    out.push_str(&diag::render_warning(p));
                }
            }
        }
    }
    out
}
