# Files through pathlib.
import os, sys, time, pathlib, stat, random
from pathlib import Path
def t(f, *a, **k):
    try: return repr(f(*a, **k))
    except Exception as e: return type(e).__name__ + " " + str(e)
top = Path("trial_paths")
top.mkdir(); os.chdir(top); here = Path.cwd(); print(here.name, here.is_absolute(), Path(".").resolve() == here, Path().absolute() == here, Path("a").absolute() == here / "a", Path("a/../b").absolute().relative_to(here), Path("a/../b").resolve().relative_to(here))
p = Path("notes.txt"); print(p.write_text("héllo\nworld\n", encoding="utf-8"), p.read_text(encoding="utf-8"), p.read_bytes(), p.exists(), p.is_file(), p.is_dir(), p.stat().st_size, p.write_bytes(b"ab\ncd"), p.read_text(), t(p.write_text, 5), t(p.write_bytes, "a"), t(Path("no").read_text), t(Path("no").stat), t(Path("no").open), t(Path(".").read_text), Path("no").exists())
with p.open() as f: print([x for x in f], f.name, type(f.name).__name__)
with p.open("a") as f: f.write("X")
with open(p) as f: print(f.read(), repr(f)[:60])
Path("d/e/f").mkdir(parents=True); print(t(Path("d").mkdir), t(Path("d").mkdir, exist_ok=True), t(Path("q/r").mkdir), t(Path("notes.txt").mkdir, exist_ok=True), t(Path("notes.txt/x").mkdir, parents=True)); 
for n in ["d/one.py", "d/two.txt", "d/e/three.py", "d/e/f/four.py", "d/.hid", "d/e/.git", "five.PY"]: Path(n).touch()
print(sorted(Path("d").iterdir()), sorted(x.name for x in Path().iterdir()), t(Path("no").iterdir), type(Path().iterdir()).__name__, sorted(map(str, Path(".").iterdir()))[:2])
os.symlink("d", "ld"); Path("lf").symlink_to("notes.txt"); Path("lb").symlink_to("none"); Path("hard").hardlink_to("notes.txt")
G = ["*", "**", "*.py", "**/*.py", "**/", "*/", "d/*", "d/**", "d/**/*.py", "**/e", "**/e/*", "*/*", "d/e/../*.py", "../trial_paths/*.txt", "notes.txt", "nothing", "**/f/**", "**/*", "**/**", "d", "d/", "l*", "l*/*", "lb", "lf/", "ld/*", "ld/", "./d/./*", "**/../*.txt", "?*.txt", "[dn]*", "**/three.py", "D/*", "*.Py", "**/.*", ".*", "**/ld/*", "d/*/f"]
for g in G:
    for m in ("glob", "rglob"):
        for k in [{}, {"case_sensitive": False}]: 
            print(m, repr(g), k, t(lambda: sorted(str(x) for x in getattr(Path(), m)(g, **k))))
    print(t(lambda: sorted(str(x) for x in Path("d").glob(g))), t(lambda: len(list(here.glob(g)))))
print(t(lambda: list(Path().glob(""))), t(lambda: list(Path().glob("/a"))), t(lambda: sorted(Path().rglob(""))), t(lambda: list(Path("no").glob("*"))), t(lambda: list(Path().glob("."))), t(lambda: list(Path("notes.txt").glob("*"))), t(lambda: list(Path().glob(Path("d/*.py")))), type(Path().glob("*")).__name__)
for a, b, c in Path().walk(): b.sort(); print(a, b, sorted(c))
for a, b, c in Path("d").walk(top_down=False): print(a, sorted(b), sorted(c))
for a, b, c in Path().walk(follow_symlinks=True): b.sort(); print(a, b, sorted(c))
print(Path("lf").is_symlink(), Path("lf").readlink(), Path("lf").resolve().name, Path("lb").exists(), Path("lb").exists(follow_symlinks=False), Path("ld").is_dir(), Path("ld").is_dir(follow_symlinks=False), Path("hard").samefile("notes.txt"), Path("lb").resolve().name, t(Path("lb").resolve, strict=True), Path("lf").lstat().st_size, stat.S_ISLNK(Path("lf").lstat().st_mode))
q = p.rename("n2.txt"); print(q, repr(q), p.exists(), q.replace(Path("d") / "n3.txt"), t(Path("no").rename, "x"), Path("d/n3.txt").exists())
print(t(Path("no").unlink), t(Path("no").unlink, missing_ok=True), t(Path("d").unlink), t(Path("d").rmdir), t(Path("d/one.py").unlink), Path("d/one.py").exists()); Path("d/e/f/four.py").unlink(); Path("d/e/f").rmdir(); print(Path("d/e/f").exists())
x = Path("t.sh"); x.touch(); x.chmod(0o755); print(oct(x.stat().st_mode), t(x.touch, exist_ok=False), t(x.touch)); y = Path("new"); y.touch(0o600); print(oct(y.stat().st_mode)); os.utime(y, (1, 2)); y.touch(); print(time.time() - y.stat().st_mtime < 5)
os.environ["HOME"] = "/h/me"; print(Path.home(), Path("~/a").expanduser(), Path("a/~").expanduser(), Path("~").expanduser(), t(Path("~nobody9/a").expanduser), Path("~root").expanduser() if 0 else "", Path("/a b/é#?").as_uri(), Path.from_uri("file:///a%20b/c"), t(Path.from_uri, "http://x"), t(Path.from_uri, "file:a"), [t(Path.from_uri, x) for x in ("file:///a%2", "file:///a%E3%81%82", "FILE:///a")])
print(Path("/").is_mount(), Path("d").is_mount(), Path("d").is_socket(), Path("/dev/null").is_char_device(), Path("a\0b").exists(), Path("a\0b").is_file(), t(Path("a\0b").open), os.path.exists(Path("d")), os.path.join(Path("a"), "b"), sorted(os.listdir(Path("d/e"))), sorted(e.name for e in os.scandir(Path("d"))))
print(sorted(Path("d").rglob("*"), key=lambda p: (len(p.parts), p.name)), max(Path("d").iterdir(), key=lambda p: p.name), sorted({x.suffix for x in Path("d").iterdir()}))
os.chdir(".."); print(top.exists())
