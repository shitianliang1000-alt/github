//! What Kotoba needs from the system it runs on: the time, the local time
//! zone and a little randomness. Natively the operating system gives
//! them. In a web page (WebAssembly without an operating system) the page
//! gives them, through the three imports below; see web/index.html.

#[cfg(all(target_arch = "wasm32", target_os = "unknown"))]
mod page {
    #[link(wasm_import_module = "kotoba")]
    extern "C" {
        /// Milliseconds since 1970 (`Date.now()`).
        pub fn now_ms() -> f64;
        /// Minutes east of UTC at that moment (`-new Date(ms).getTimezoneOffset()`).
        pub fn utc_offset_minutes(ms: f64) -> f64;
        /// A random number from 0 up to 1 (`Math.random()`).
        pub fn random() -> f64;
    }
}

/// Whether Kotoba is running inside a web page.
pub const IN_WEB_PAGE: bool = cfg!(all(target_arch = "wasm32", target_os = "unknown"));

/// Seconds since 1970-01-01 00:00 UTC.
pub fn now_seconds() -> i64 {
    #[cfg(all(target_arch = "wasm32", target_os = "unknown"))]
    {
        // SAFETY: the page provides this import; it takes and returns plain numbers.
        (unsafe { page::now_ms() } / 1000.0).floor() as i64
    }
    #[cfg(not(all(target_arch = "wasm32", target_os = "unknown")))]
    {
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0)
    }
}

/// Write text to standard output, as soon as it is written.
///
/// When whatever reads the output has gone, such as `head` once it has
/// the lines it wants (`kotoba program.ktb | head -3`), Kotoba stops
/// quietly, as other command-line tools do: there is no one left to tell,
/// and a program printing in a loop would otherwise never end. Any other
/// failure, such as a full disk, is told and stops Kotoba too, rather
/// than losing output without a word.
pub fn write_stdout(text: &str) {
    use std::io::{ErrorKind, Write};
    let written = {
        let mut out = std::io::stdout().lock();
        out.write_all(text.as_bytes()).and_then(|_| out.flush())
    };
    let Err(e) = written else {
        return;
    };
    if e.kind() == ErrorKind::BrokenPipe {
        std::process::exit(0);
    }
    let _ = writeln!(
        std::io::stderr(),
        "kotoba: {}",
        t!("could not write the output: {}", e)
    );
    std::process::exit(1);
}

/// Bits that differ from run to run, to seed random numbers.
pub fn entropy() -> u64 {
    #[cfg(all(target_arch = "wasm32", target_os = "unknown"))]
    {
        // SAFETY: the page provides these imports; they return plain numbers.
        let (r, t) = unsafe { (page::random(), page::now_ms()) };
        ((r * 9_007_199_254_740_992.0) as u64) ^ (t as u64).rotate_left(29)
    }
    #[cfg(not(all(target_arch = "wasm32", target_os = "unknown")))]
    {
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_nanos() as u64)
            .unwrap_or(0x9E37_79B9_7F4A_7C15)
    }
}

/// The page's offset from UTC in seconds at the given moment, in a web
/// page; `None` natively, where the time zone files decide.
pub fn page_utc_offset(t: i64) -> Option<i64> {
    #[cfg(all(target_arch = "wasm32", target_os = "unknown"))]
    {
        // SAFETY: the page provides this import; it takes and returns plain numbers.
        let minutes = unsafe { page::utc_offset_minutes(t as f64 * 1000.0) };
        Some((minutes * 60.0).round() as i64)
    }
    #[cfg(not(all(target_arch = "wasm32", target_os = "unknown")))]
    {
        let _ = t;
        None
    }
}
