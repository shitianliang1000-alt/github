# Files and folders for a short time: tempfile.
import tempfile, os, stat, io
from pathlib import Path
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
d = tempfile.gettempdir(); print(d == tempfile.tempdir, tempfile.gettempdirb() == d.encode(), tempfile.gettempprefix())
fd, name = tempfile.mkstemp(); print(os.path.dirname(name) == d, os.path.basename(name)[:3], len(os.path.basename(name)), oct(os.stat(name).st_mode), os.write(fd, b"abc"), os.path.getsize(name)); os.close(fd); os.remove(name)
fd, name = tempfile.mkstemp(".txt", "pre_", "."); print(os.path.dirname(name) == os.getcwd(), os.path.basename(name)[:4], name[-4:]); os.close(fd); os.remove(name)
x = tempfile.mkdtemp(); print(os.path.isdir(x), oct(os.stat(x).st_mode), os.path.dirname(x) == d); os.rmdir(x)
x = tempfile.mkdtemp("s", "p", Path(d)); print(os.path.basename(x)[0], x[-1], len(os.path.basename(x))); os.rmdir(x)
print(t(tempfile.mkstemp, dir="nowhere"), t(tempfile.mkdtemp, dir="nowhere")) if 0 else None
print(t(tempfile.mkstemp, b".x", "a"))
with tempfile.TemporaryDirectory() as x:
    print(os.path.isdir(x), type(x)); Path(x, "a").mkdir(); Path(x, "a", "b.txt").write_text("hi"); os.chmod(Path(x, "a", "b.txt"), 0o400)
print(os.path.exists(x))
q = tempfile.TemporaryDirectory(prefix="q_", suffix="_z"); print(os.path.basename(q.name)[:2], q.name[-2:], os.path.isdir(q.name), repr(q) == f"<TemporaryDirectory {q.name!r}>"); q.cleanup(); print(os.path.exists(q.name)); q.cleanup()
with tempfile.NamedTemporaryFile() as f:
    print(os.path.exists(f.name), f.write(b"hello"), f.tell(), f.seek(0), f.read(), f.mode, f.closed, os.path.getsize(f.name)); f.flush(); print(os.path.getsize(f.name)); n = f.name
print(os.path.exists(n), f.closed)
with tempfile.NamedTemporaryFile("w+", suffix=".csv", delete=False, encoding="utf-8", newline="") as f:
    f.write("a,b\r\n日本,2\r\n"); print(f.name[-4:], f.encoding, f.mode)
print(os.path.exists(f.name), open(f.name, "rb").read()); os.unlink(f.name)
with tempfile.NamedTemporaryFile("w", delete_on_close=False) as f:
    f.write("abc"); f.close(); print(open(f.name).read(), os.path.exists(f.name))
print(os.path.exists(f.name))
f = tempfile.NamedTemporaryFile("w+t"); print("line 1", file=f); f.writelines(["2\n", "3\n"]); f.seek(0); print(list(f), [x for x in f]); f.seek(0); print(f.readline(), f.readlines(), f.fileno() > 2); f.close(); f.close(); print(os.path.exists(f.name), t(f.write, "x"))
with tempfile.TemporaryFile() as f: f.write(b"xyz"); f.seek(1); print(f.read())
with tempfile.TemporaryFile("w+") as f: f.write("xyz"); f.seek(1); print(f.read())
with tempfile.SpooledTemporaryFile(max_size=10, mode="w+") as f: f.write("abc"); print(f._rolled); f.write("d" * 20); print(f._rolled); f.seek(0); print(f.read())
with tempfile.SpooledTemporaryFile() as f: f.write(b"abc"); f.seek(0); print(f.read(), f.closed, f.tell())
m = tempfile.mktemp(".q"); print(os.path.exists(m), m[-2:], os.path.dirname(m) == d)
