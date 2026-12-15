//! The page's side of Kotoba: the functions web/page.html calls.
//!
//! Text goes in and out as UTF-8 bytes in the module's memory. The page
//! asks `alloc` for room, writes the bytes there, calls `run`, `test`,
//! `explain` or `translate`, reads the answer through `text_ptr` and
//! `text_len` (and `notes_ptr`, `notes_len`), then gives the room back
//! with `dealloc`. `page` is the page's language, as its place in
//! `Lang::ALL`: 0 English, 1 Japanese, 2 Chinese, 3 Korean, 4 Spanish,
//! 5 French, 6 Portuguese. The functions return 1 when all went well.
//!
//! The page provides the clock, the time zone and random numbers; see
//! `kotoba::host`.

#![allow(clippy::missing_safety_doc)]

use kotoba::diag::Lang;
use kotoba::playground::{self, Outcome};
use std::cell::RefCell;

thread_local! {
    static LAST: RefCell<Outcome> = RefCell::new(Outcome::default());
}

#[no_mangle]
pub extern "C" fn alloc(len: usize) -> *mut u8 {
    let mut room = Vec::<u8>::with_capacity(len.max(1));
    let p = room.as_mut_ptr();
    std::mem::forget(room);
    p
}

#[no_mangle]
pub unsafe extern "C" fn dealloc(ptr: *mut u8, len: usize) {
    drop(Vec::from_raw_parts(ptr, 0, len.max(1)));
}

unsafe fn text(ptr: *const u8, len: usize) -> String {
    String::from_utf8_lossy(std::slice::from_raw_parts(ptr, len)).into_owned()
}

fn lang(page: u32) -> Lang {
    Lang::ALL.get(page as usize).copied().unwrap_or(Lang::En)
}

fn keep(o: Outcome) -> u32 {
    let ok = o.ok as u32;
    LAST.with(|last| *last.borrow_mut() = o);
    ok
}

#[no_mangle]
pub unsafe extern "C" fn run(
    src: *const u8,
    src_len: usize,
    input: *const u8,
    input_len: usize,
    page: u32,
) -> u32 {
    keep(playground::run(
        &text(src, src_len),
        lang(page),
        &text(input, input_len),
    ))
}

#[no_mangle]
pub unsafe extern "C" fn test(src: *const u8, src_len: usize, page: u32) -> u32 {
    keep(playground::test(&text(src, src_len), lang(page)))
}

#[no_mangle]
pub unsafe extern "C" fn explain(src: *const u8, src_len: usize, page: u32) -> u32 {
    keep(playground::explain(&text(src, src_len), lang(page)))
}

#[no_mangle]
pub unsafe extern "C" fn translate(
    src: *const u8,
    src_len: usize,
    to: *const u8,
    to_len: usize,
    page: u32,
) -> u32 {
    keep(playground::translate(
        &text(src, src_len),
        &text(to, to_len),
        lang(page),
    ))
}

#[no_mangle]
pub extern "C" fn text_ptr() -> *const u8 {
    LAST.with(|last| last.borrow().text.as_ptr())
}

#[no_mangle]
pub extern "C" fn text_len() -> usize {
    LAST.with(|last| last.borrow().text.len())
}

#[no_mangle]
pub extern "C" fn notes_ptr() -> *const u8 {
    LAST.with(|last| last.borrow().notes.as_ptr())
}

#[no_mangle]
pub extern "C" fn notes_len() -> usize {
    LAST.with(|last| last.borrow().notes.len())
}
