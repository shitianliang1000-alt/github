# The names of files on Windows: ntpath.
import ntpath as p, random, os
r = random.Random(3)
def t(f, *a, **k):
    try: return repr(f(*a, **k))
    except Exception as e: return type(e).__name__ + " " + str(e)
os.environ.clear(); os.environ.update({"USERPROFILE": "C:\\Users\\me", "USERNAME": "me", "AB": "x y", "HOME": "/h"})
names = ["", "C:", "C:\\", "C:/a/b", "c:a", "\\a", "a\\b.txt", "\\\\s\\share\\a", "\\\\s\\share", "\\\\s", "//s/sh/", "\\\\?\\C:\\a", "\\\\?\\UNC\\s\\sh\\a", "\\\\.\\COM1", "C:\\a\\..\\..\\b", "a/../..", ".", "..", "C:..", "~", "~/a", "~me\\b", "~you/c", "%AB%", "$AB", "${AB}c", "'$AB'", "%%", "$$", "%NO%", "$NO", "%AB", "${AB", "C:\\con", "nul.txt", "a.", "a ", "com1", "COM\u00b9", "x:y", "a?b", "日本\\語.txt", "C:\\A\\B.TXT", ".a", "a\\", "a//", "C:a\\b", "conin$", "aux .txt"]
F = [p.split, p.splitext, p.splitdrive, p.splitroot, p.basename, p.dirname, p.isabs, p.normpath, p.normcase, p.expanduser, p.expandvars, p.isreserved]
for n in names:
    print(repr(n), *[t(f, n) for f in F]); print(t(p.normpath, n.encode()), t(p.split, n.encode()))
A = ["C:", "c:", "D:", "\\", "/", "a", "b", "..", ".", "\\\\s\\h", "B"]
def rnd(): return "".join(r.choice(A) + r.choice(["", "\\", "/"]) for _ in range(r.randrange(5)))
for i in range(400):
    a, b, c = rnd(), rnd(), rnd()
    print(repr((a, b, c)), t(p.join, a, b), t(p.join, a, b, c), t(p.normpath, a + b), t(p.splitroot, a + b), t(p.commonpath, [a, b]), t(p.split, a + b), t(p.isabs, a))
    if p.isabs(a) and p.isabs(b): print(t(p.relpath, a, b))
print(t(p.join, "a", 5), t(p.join, 5, "a"), t(p.join, "a", b"b"), t(p.relpath, ""), t(p.commonpath, []), p.sep, p.altsep, p.pathsep, p.devnull, p.__name__)
