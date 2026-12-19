//! The one-line installers: install.sh (macOS, Linux) and install.ps1
//! (Windows).
//!
//! install.sh holds the messages, in every language; install.ps1 has a
//! copy written in plain ASCII, made by `UPDATE_INSTALLER=1 cargo test
//! --test install`. On macOS and Linux, install.sh is also run against a
//! stand-in for a GitHub release: a small web server on this computer.

use std::path::{Path, PathBuf};

const LANGS: [&str; 7] = ["en", "ja", "zh", "ko", "es", "fr", "pt"];

fn root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).to_path_buf()
}

fn read(name: &str) -> String {
    std::fs::read_to_string(root().join(name))
        .unwrap()
        .replace("\r\n", "\n")
}

/// The messages of install.sh, as (key, language, text), in order.
fn sh_messages() -> Vec<(String, String, String)> {
    let mut v = Vec::new();
    for line in read("install.sh").lines() {
        // downloading.en) t='Downloading Kotoba for %s…' ;;
        let Some((head, rest)) = line.trim().split_once(") t='") else {
            continue;
        };
        let text = rest.strip_suffix("' ;;").expect(line);
        let (key, lang) = head.split_once('.').expect(line);
        v.push((key.to_string(), lang.to_string(), text.to_string()));
    }
    v
}

/// A message as a PowerShell string: `{0}` … for each `%s`, and anything
/// outside ASCII as `\u` escapes, which `[regex]::Unescape` reads back.
fn powershell_text(text: &str) -> String {
    let mut out = String::new();
    for (n, part) in text.split("%s").enumerate() {
        if n > 0 {
            out += &format!("{{{}}}", n - 1);
        }
        for c in part.chars() {
            match c {
                '\'' => out.push_str("''"),
                c if c.is_ascii() => out.push(c),
                c => {
                    let mut units = [0u16; 2];
                    for u in c.encode_utf16(&mut units) {
                        out += &format!("\\u{:04x}", u);
                    }
                }
            }
        }
    }
    out
}

fn powershell_block(messages: &[(String, String, String)]) -> String {
    let mut s = String::from("    $text = @{\n");
    for (key, lang, text) in messages {
        s += &format!("        '{key}.{lang}' = '{}'\n", powershell_text(text));
    }
    s + "    }\n"
}

#[test]
fn both_installers_have_every_message_in_every_language() {
    let messages = sh_messages();
    assert!(messages.len() >= 7 * 10, "install.sh: messages not found");
    let mut keys: Vec<&str> = messages.iter().map(|(k, _, _)| k.as_str()).collect();
    keys.dedup();
    for key in &keys {
        let of_key: Vec<_> = messages.iter().filter(|(k, _, _)| k == key).collect();
        let langs: Vec<&str> = of_key.iter().map(|(_, l, _)| l.as_str()).collect();
        assert_eq!(langs, LANGS, "install.sh: the languages of '{key}'");
        let holes = of_key[0].2.matches("%s").count();
        for (_, lang, text) in &of_key {
            assert_eq!(
                text.matches("%s").count(),
                holes,
                "install.sh: '{key}' in {lang} has another number of values"
            );
            assert!(
                !text.replace("%s", "").contains(['{', '}', '\\', '%', '\'']),
                "install.sh: '{key}' in {lang} has a character the scripts would read as code"
            );
        }
    }

    // Every message a script uses is there, and every message is used.
    let sh = read("install.sh");
    let ps = read("install.ps1");
    let mut used = Vec::new();
    for word in ["say ", "fail "] {
        for (i, _) in sh.match_indices(word) {
            let key: String = sh[i + word.len()..]
                .chars()
                .take_while(|c| c.is_ascii_lowercase() || *c == '_')
                .collect();
            if !key.is_empty() {
                used.push(key);
            }
        }
    }
    for (i, _) in ps.match_indices("Say '") {
        let key: String = ps[i + 5..].chars().take_while(|c| *c != '\'').collect();
        used.push(key);
    }
    for key in &used {
        assert!(keys.contains(&key.as_str()), "no message '{key}'");
    }
    for key in &keys {
        assert!(
            used.iter().any(|u| u == key),
            "the message '{key}' is not used"
        );
    }

    // install.ps1 has the same messages, in plain ASCII.
    let begin = ps
        .find("    # BEGIN MESSAGES")
        .expect("install.ps1: BEGIN MESSAGES");
    let begin = begin + ps[begin..].find('\n').unwrap() + 1;
    let end = ps
        .find("    # END MESSAGES")
        .expect("install.ps1: END MESSAGES");
    let want = powershell_block(&messages);
    if ps[begin..end] != want {
        if std::env::var_os("UPDATE_INSTALLER").is_some() {
            let new = format!("{}{}{}", &ps[..begin], want, &ps[end..]);
            std::fs::write(root().join("install.ps1"), new).unwrap();
        } else {
            panic!(
                "install.ps1 does not have the messages of install.sh; \
                 run: UPDATE_INSTALLER=1 cargo test --test install"
            );
        }
    }
    let ps = read("install.ps1");
    if let Some((n, line)) = ps.lines().enumerate().find(|(_, l)| !l.is_ascii()) {
        panic!("install.ps1:{}: not plain ASCII: {line}", n + 1);
    }
}

#[cfg(unix)]
mod sh {
    use super::root;
    use std::io::{BufRead, BufReader, Write};
    use std::net::TcpListener;
    use std::os::unix::fs::PermissionsExt;
    use std::path::{Path, PathBuf};
    use std::process::{Command, Output, Stdio};
    use std::sync::OnceLock;

    /// The name of the build for this computer, as install.sh picks it.
    fn target() -> &'static str {
        match (std::env::consts::OS, std::env::consts::ARCH) {
            ("linux", "x86_64") => "x86_64-unknown-linux-musl",
            ("linux", "aarch64") => "aarch64-unknown-linux-musl",
            ("macos", "x86_64") => "x86_64-apple-darwin",
            ("macos", "aarch64") => "aarch64-apple-darwin",
            // Any build will do when uname is a stand-in.
            _ => "x86_64-unknown-linux-musl",
        }
    }

    fn scratch(name: &str) -> PathBuf {
        let d =
            std::env::temp_dir().join(format!("kotoba-install-{}-{}", std::process::id(), name));
        let _ = std::fs::remove_dir_all(&d);
        std::fs::create_dir_all(&d).unwrap();
        d
    }

    fn sha256(file: &Path) -> String {
        let out = Command::new("sha256sum")
            .arg(file)
            .output()
            .or_else(|_| {
                Command::new("shasum")
                    .args(["-a", "256"])
                    .arg(file)
                    .output()
            })
            .expect("sha256sum or shasum");
        assert!(out.status.success());
        let text = String::from_utf8(out.stdout).unwrap();
        text.split_whitespace().next().unwrap().to_string()
    }

    /// A folder like a GitHub release: archives of this kotoba with their
    /// checksums, named for this computer and for a Mac with Apple silicon,
    /// for the tests that pretend to be one.
    fn release() -> &'static Path {
        static RELEASE: OnceLock<PathBuf> = OnceLock::new();
        RELEASE.get_or_init(|| {
            let d = scratch("release");
            for target in [target(), "aarch64-apple-darwin"] {
                let name = format!("kotoba-{target}");
                let archive = d.join(format!("{name}.tar.gz"));
                if archive.exists() {
                    continue;
                }
                let staging = d.join("staging");
                std::fs::create_dir_all(staging.join(&name)).unwrap();
                std::fs::copy(
                    env!("CARGO_BIN_EXE_kotoba"),
                    staging.join(&name).join("kotoba"),
                )
                .unwrap();
                let ok = Command::new("tar")
                    .arg("-czf")
                    .arg(&archive)
                    .arg("-C")
                    .arg(&staging)
                    .arg(&name)
                    .status()
                    .unwrap()
                    .success();
                assert!(ok, "tar");
                std::fs::remove_dir_all(&staging).unwrap();
                let sum = format!("{}  {name}.tar.gz\n", sha256(&archive));
                std::fs::write(d.join(format!("{name}.tar.gz.sha256")), sum).unwrap();
            }
            d
        })
    }

    /// Serve the files of a folder on 127.0.0.1; gives the address.
    fn serve(dir: &Path) -> String {
        let dir = dir.to_path_buf();
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let address = listener.local_addr().unwrap();
        std::thread::spawn(move || {
            for stream in listener.incoming() {
                let Ok(mut stream) = stream else { continue };
                let mut reader = BufReader::new(stream.try_clone().unwrap());
                let mut request = String::new();
                if reader.read_line(&mut request).is_err() {
                    continue;
                }
                loop {
                    let mut header = String::new();
                    if reader.read_line(&mut header).unwrap_or(0) <= 2 {
                        break;
                    }
                }
                let path = request.split_whitespace().nth(1).unwrap_or("/");
                let file = dir.join(path.trim_start_matches('/'));
                let _ = match std::fs::read(file) {
                    Ok(body) => write!(
                        stream,
                        "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                        body.len()
                    )
                    .and_then(|_| stream.write_all(&body)),
                    Err(_) => write!(
                        stream,
                        "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                    ),
                };
            }
        });
        format!("http://{address}")
    }

    /// Run install.sh with only the settings given, as a new user would.
    fn install(home: &Path, base: &str, settings: &[(&str, &str)]) -> Output {
        let mut c = Command::new("sh");
        c.arg(root().join("install.sh"))
            .env_clear()
            .env("PATH", std::env::var_os("PATH").unwrap_or_default())
            .env("HOME", home)
            .env("SHELL", "/bin/zsh")
            .env("KOTOBA_DOWNLOAD_BASE", base)
            .stdin(Stdio::null());
        if let Some(tmp) = std::env::var_os("TMPDIR") {
            c.env("TMPDIR", tmp);
        }
        for (k, v) in settings {
            c.env(k, v);
        }
        c.output().expect("sh runs")
    }

    fn text(b: &[u8]) -> String {
        String::from_utf8_lossy(b).to_string()
    }

    /// A folder with a stand-in `uname`, which says what it is told to.
    fn fake_uname(os: &str, machine: &str) -> String {
        let bin = scratch(&format!("uname-{}", machine));
        let script = bin.join("uname");
        std::fs::write(
            &script,
            format!("#!/bin/sh\ncase \"$1\" in -m) echo '{machine}' ;; *) echo '{os}' ;; esac\n"),
        )
        .unwrap();
        std::fs::set_permissions(&script, std::fs::Permissions::from_mode(0o755)).unwrap();
        format!(
            "{}:{}",
            bin.display(),
            std::env::var("PATH").unwrap_or_default()
        )
    }

    #[test]
    fn installs_the_build_for_this_computer_and_puts_it_on_path() {
        let home = scratch("home");
        let base = serve(release());
        let out = install(&home, &base, &[("LANG", "C")]);
        let said = text(&out.stdout);
        assert!(out.status.success(), "{said}{}", text(&out.stderr));
        assert!(
            said.contains(&format!("Downloading Kotoba for {}…", target())),
            "{said}"
        );
        assert!(said.contains("Installed kotoba "), "{said}");
        assert!(said.contains("Try it:"), "{said}");

        let kotoba = home.join(".kotoba/bin/kotoba");
        let version = Command::new(&kotoba).arg("--version").output().unwrap();
        assert!(text(&version.stdout).starts_with("kotoba "));
        let line = "export PATH=\"$HOME/.kotoba/bin:$PATH\"";
        let rc = std::fs::read_to_string(home.join(".zshrc")).unwrap();
        assert_eq!(rc.matches(line).count(), 1, "{rc}");

        // Again, in Japanese: it replaces kotoba, and adds no second line.
        let out = install(&home, &base, &[("LANG", "ja_JP.UTF-8")]);
        let said = text(&out.stdout);
        assert!(out.status.success(), "{said}{}", text(&out.stderr));
        assert!(said.contains("にインストールしました"), "{said}");
        assert!(said.contains("試してみましょう:"), "{said}");
        let rc = std::fs::read_to_string(home.join(".zshrc")).unwrap();
        assert_eq!(rc.matches(line).count(), 1, "{rc}");
        let _ = std::fs::remove_dir_all(home);
    }

    #[test]
    fn can_leave_the_shell_alone_and_install_elsewhere() {
        let home = scratch("home-own");
        let dir = home.join("tools");
        let base = serve(release());
        let out = install(
            &home,
            &base,
            &[
                ("KOTOBA_NO_MODIFY_PATH", "1"),
                ("KOTOBA_INSTALL_DIR", dir.to_str().unwrap()),
            ],
        );
        let said = text(&out.stdout);
        assert!(out.status.success(), "{said}{}", text(&out.stderr));
        assert!(dir.join("kotoba").is_file());
        assert!(!home.join(".zshrc").exists());
        assert!(said.contains("export PATH=\"$HOME/tools:$PATH\""), "{said}");
        let _ = std::fs::remove_dir_all(home);
    }

    #[test]
    fn on_a_mac_bash_gets_the_path_without_hiding_the_profile() {
        let base = serve(release());
        let path = fake_uname("Darwin", "arm64");
        let line = "export PATH=\"$HOME/.kotoba/bin:$PATH\"";
        let settings = [("PATH", path.as_str()), ("SHELL", "/bin/bash")];

        // With only a .profile, a new .bash_profile would stop bash from
        // reading it: the line goes in the .profile.
        let home = scratch("home-mac-profile");
        std::fs::write(home.join(".profile"), "export EDITOR=vi\n").unwrap();
        let out = install(&home, &base, &settings);
        assert!(out.status.success(), "{}", text(&out.stderr));
        let profile = std::fs::read_to_string(home.join(".profile")).unwrap();
        assert!(profile.starts_with("export EDITOR=vi\n"), "{profile}");
        assert!(profile.contains(line), "{profile}");
        assert!(!home.join(".bash_profile").exists());
        let _ = std::fs::remove_dir_all(home);

        // A .bash_profile that is there is the one bash reads.
        let home = scratch("home-mac-bash-profile");
        std::fs::write(home.join(".bash_profile"), "").unwrap();
        let out = install(&home, &base, &settings);
        assert!(out.status.success(), "{}", text(&out.stderr));
        let rc = std::fs::read_to_string(home.join(".bash_profile")).unwrap();
        assert!(rc.contains(line), "{rc}");
        assert!(!home.join(".profile").exists());
        let _ = std::fs::remove_dir_all(home);
    }

    #[test]
    fn refuses_a_download_that_does_not_match_its_checksum() {
        let home = scratch("home-bad");
        let bad = scratch("release-bad");
        let name = format!("kotoba-{}.tar.gz", target());
        std::fs::copy(release().join(&name), bad.join(&name)).unwrap();
        std::fs::write(
            bad.join(format!("{name}.sha256")),
            format!("{}  {name}\n", "0".repeat(64)),
        )
        .unwrap();
        let out = install(&home, &serve(&bad), &[("KOTOBA_LANG", "en")]);
        assert_eq!(out.status.code(), Some(1));
        assert!(text(&out.stderr).contains("does not match its checksum"));
        assert!(!home.join(".kotoba").exists());
        let _ = std::fs::remove_dir_all(home);
    }

    #[test]
    fn says_what_to_do_when_the_download_fails() {
        let home = scratch("home-404");
        let empty = scratch("release-empty");
        let out = install(&home, &serve(&empty), &[("KOTOBA_LANG", "en")]);
        assert_eq!(out.status.code(), Some(1));
        let said = text(&out.stderr);
        assert!(said.contains("Could not download http://"), "{said}");
        assert!(said.contains("cargo install --git"), "{said}");
    }

    #[test]
    fn explains_when_there_is_no_build_for_this_computer() {
        let home = scratch("home-arm");
        let base = serve(release());
        let path = fake_uname("Linux", "armv7l");
        let out = install(&home, &base, &[("PATH", &path), ("KOTOBA_LANG", "en")]);
        assert_eq!(out.status.code(), Some(1));
        let said = text(&out.stderr);
        assert!(
            said.contains("no ready-made Kotoba for this computer (Linux armv7l)"),
            "{said}"
        );
        assert!(said.contains("cargo install --git"), "{said}");

        let path = fake_uname("MINGW64_NT-10.0-19045", "x86_64");
        let out = install(&home, &base, &[("PATH", &path), ("KOTOBA_LANG", "ja")]);
        assert_eq!(out.status.code(), Some(1));
        let said = text(&out.stderr);
        assert!(said.contains("PowerShell"), "{said}");
        assert!(said.contains("install.ps1 | iex"), "{said}");
    }
}
