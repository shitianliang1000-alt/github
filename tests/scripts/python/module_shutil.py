# Whole files and folders: shutil.
import shutil, os, sys, errno, stat
from pathlib import Path
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__module__ + "." + type(e).__name__, str(e), getattr(e, "errno", None)
def tree(top):
    r = []
    for d, ds, fs in os.walk(top):
        ds.sort()
        r.append((d, sorted(ds), [(f, os.path.getsize(os.path.join(d, f)), os.path.islink(os.path.join(d, f)), oct(os.stat(os.path.join(d, f), follow_symlinks=False).st_mode)) for f in sorted(fs)]))
    return r
os.mkdir("work"); os.chdir("work")
os.makedirs("a/b/c"); os.mkdir("empty")
Path("a/one.txt").write_text("one"); Path("a/b/two.py").write_text("two two"); Path("a/b/c/three.txt").write_bytes(bytes(range(256)) * 1000)
for p in ("a/one.txt", "a/b/two.py"): os.chmod(p, 0o644)
os.chmod("a/b/c/three.txt", 0o600); os.utime("a/one.txt", (1000000000, 1000000000.5)); os.utime("a/b/c/three.txt", (5, 5)); os.symlink("one.txt", "a/link"); os.symlink("b", "a/dirlink")
print(t(shutil.copyfile, "a/one.txt", "f1"), Path("f1").read_text(), t(shutil.copyfile, "a/one.txt", "a/one.txt"), t(shutil.copyfile, "no", "x"), t(shutil.copyfile, "a/one.txt", "empty"), t(shutil.copyfile, "a/one.txt", "no/x"), t(shutil.copyfile, "a", "x"))
print(t(shutil.copyfile, "a/link", "l1"), os.path.islink("l1"), t(shutil.copyfile, "a/link", "l2", follow_symlinks=False), os.path.islink("l2"), os.readlink("l2"), t(shutil.copyfile, Path("a/one.txt"), Path("f2")))
print(t(shutil.copy, "a/one.txt", "empty"), t(shutil.copy, "a/b/c/three.txt", "f3"), oct(os.stat("f3").st_mode), os.path.getmtime("f3") == os.path.getmtime("a/b/c/three.txt"), t(shutil.copy2, "a/one.txt", "f4"), os.path.getmtime("f4"), t(shutil.copy, Path("a/one.txt"), Path("empty")), t(shutil.copy, "a/link", "empty", follow_symlinks=False), os.path.islink("empty/link"))
shutil.copymode("a/b/c/three.txt", "f1"); print(oct(os.stat("f1").st_mode)); shutil.copystat("a/one.txt", "f1"); print(oct(os.stat("f1").st_mode), os.path.getmtime("f1"))
print(t(shutil.copytree, "a", "t1"), tree("t1"))
print(t(shutil.copytree, "a", "t1"), t(shutil.copytree, "a", "t1", dirs_exist_ok=True))
print(t(shutil.copytree, "a", "t2", symlinks=True), tree("t2"))
print(t(shutil.copytree, "a", "t3", ignore=shutil.ignore_patterns("*.py", "c*")), tree("t3"))
print(t(shutil.copytree, "a", "t4", ignore=lambda d, names: (print(d, sorted(names)) if d == "a" else 0, ["b"])[1], copy_function=shutil.copy), tree("t4"))
os.symlink("nowhere", "a/broken")
print(t(shutil.copytree, "a", "t5"), t(shutil.copytree, "a", "t6", ignore_dangling_symlinks=True), t(shutil.copytree, "no", "t7"), t(shutil.copytree, "a/one.txt", "t8"))
try: shutil.copytree("a", "t9")
except shutil.Error as e: print(e.args, type(e).__mro__)
def odd(s, d):
    if s.endswith("py"): raise OSError(5, "bad")
    return shutil.copy2(s, d)
print(t(shutil.copytree, "a", "t10", symlinks=True, copy_function=odd))
print(t(shutil.rmtree, "t1"), os.path.exists("t1"), t(shutil.rmtree, "t1"), t(shutil.rmtree, "t1", ignore_errors=True), t(shutil.rmtree, "f1"), os.path.exists("a/b"))
def seen(f, path, e): print(f.__name__, path, type(e).__name__, e)
shutil.rmtree("no", onexc=seen); shutil.rmtree("f1", onexc=seen); shutil.rmtree(Path("t2")); print(os.path.exists("t2"), os.path.exists("a/one.txt"))
print(t(shutil.move, "f1", "g1"), os.path.exists("f1"), t(shutil.move, "g1", "empty"), sorted(os.listdir("empty")), t(shutil.move, "f2", "empty/g1"), t(shutil.move, "f4", "empty"), t(shutil.move, "f4", "empty"), t(shutil.move, "no", "x"), t(shutil.move, "t3", "empty"), sorted(os.listdir("empty")), t(shutil.move, "empty", "empty/inner"), t(shutil.move, "t4", "t4"), t(shutil.move, Path("t4"), Path("t40")), sorted(os.listdir(".")))
Path("f5").write_text("x"); Path("empty/f5").write_text("y")
print(t(shutil.move, "f5", "empty"), t(shutil.move, "f5", "empty/f5"), Path("empty/f5").read_text())
u = shutil.disk_usage("."); print(type(u).__name__, u.total >= u.used, u._fields, len(u), t(shutil.disk_usage, "no"))
print(shutil.which("sh")[-3:], shutil.which("nonono"), shutil.which("sh", path="/nowhere"), shutil.which("/bin/sh"), shutil.which("sh", path="/nowhere:/bin"), shutil.which("./a/one.txt"), shutil.which("three.txt", path="a/b/c"), shutil.which("a"))
Path("tool").write_text("#!/bin/sh\necho hi\n"); os.chmod("tool", 0o755); print(shutil.which("./tool"), shutil.which("tool", path="."), shutil.which("tool", path=os.getcwd()) == os.path.join(os.getcwd(), "tool"))
print(shutil.get_terminal_size(), shutil.get_terminal_size((100, 50)), shutil.get_terminal_size().columns)
os.environ["COLUMNS"] = "77"; os.environ["LINES"] = "5"; print(shutil.get_terminal_size())
import io
o = io.StringIO(); shutil.copyfileobj(io.StringIO("abc" * 5), o, 4); print(o.getvalue())
with open("a/b/c/three.txt", "rb") as i, open("big", "wb") as o: shutil.copyfileobj(i, o)
print(os.path.getsize("big"), issubclass(shutil.Error, OSError), issubclass(shutil.SameFileError, shutil.Error), sorted(shutil.ignore_patterns("*.a", "b*")("x", ["b1", "c.a", "c"])))
os.system("mkfifo pipe")
print(t(shutil.copyfile, "pipe", "x"), t(shutil.copyfile, "a/one.txt", "pipe"))
os.chdir(".."); shutil.rmtree("work"); print(os.path.exists("work"))
