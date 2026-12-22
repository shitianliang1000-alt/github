//! Kotoba (言葉) — a programming language anyone can read.

// `KError` carries a message, a hint and a call trace, so it is large;
// the interpreter's hot path already boxes it (`Ctrl::Err`).
#![allow(clippy::result_large_err)]
// `Num::cmp` returns `Option<Ordering>` (approximate NaN-free numbers
// compare partially), so it is deliberately not `Ord::cmp`.
#![allow(clippy::should_implement_trait)]
// Unit terms are small tuples; naming every one would not make them clearer.
#![allow(clippy::type_complexity)]

// First, so that every module can use `t!`.
#[macro_use]
pub mod messages;

pub mod ast;
pub mod builtins;
pub mod caps;
pub mod check;
pub mod csv;
pub mod diag;
pub mod editor;
pub mod encoding;
pub mod explain;
pub mod fix;
pub mod host;
pub mod interp;
pub mod json;
pub mod keywords;
pub mod lexer;
pub mod natural;
pub mod num;
pub mod ops;
pub mod parser;
pub mod playground;
pub mod reference;
pub mod time;
pub mod translate;
pub mod units;
pub mod value;
