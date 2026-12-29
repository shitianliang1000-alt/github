# Files that fit a pattern: glob.
import glob, os, sys, random
r = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 1)
top = os.path.abspath("tree")
def t(f, *a, **k):
    try:
        # The system gives names in any order.
        found = f(*a, **k)
        return sorted(found) if isinstance(found, list) else found
    except Exception as e: return type(e).__name__ + " " + str(e)
if not os.path.exists(top):
    os.makedirs(top)
    for d in ["a", "a/b", "a/b/c", "b", "b/.hid", "b/.hid/x", "ab", "ab/a", ".dot", ".dot/a", "a b"]: os.makedirs(top + "/" + d)
    for f in ["x.txt", "y.txt", "a/x.txt", "a/b/x.txt", "a/b/c/z.txt", "b/.h.txt", "b/.hid/x/q.txt", ".dot/a/w.txt", "ab/a/x.md", "[x]", "a/*", "a b/c d.txt", ".conf", "ab/ab"]: open(top + "/" + f, "w").close()
    os.symlink("a", top + "/link"); os.symlink("nowhere", top + "/broken"); os.symlink("x.txt", top + "/file")
os.chdir(top)
P = ["*", "**", "*.txt", "a/*", "a/**", "**/*.txt", "**/", "*/", "a*/", "*/*", "./*", "./**", ".*", ".*/*", "**/.*", "b/**", "b/**/*.txt", "/etc/host[n]*", "a//*", "a*//b", "a*//", "", "x.txt", "x.txt/", "a/", "a", "nothing", "broken", "broken*", "link/*", "l*/*", "**/c", "**/c/**", "**/**", "a/../*", "*/../*.txt", "[[]x]", "[]x[]*", "a/[*]", "?", "??", "[ab]", "[!ab]*", "a b/*", "a*/a", "*/a/*", "a/**/x.txt", "**/b/**/*.txt", "**.txt", "a**", "/", "~", "**/link/*", "***", "a/***"]
for p in P:
    for k in [{}, {"recursive": True}, {"recursive": True, "include_hidden": True}, {"include_hidden": True}]:
        print(repr(p), k, t(glob.glob, p, **k))
print(t(glob.glob, "*", root_dir="a"), t(glob.glob, "**", root_dir="a", recursive=True), t(glob.glob, "b/*", root_dir=top + "/a"), t(glob.glob, b"*.txt"), t(glob.glob, b"*.txt", root_dir=b"a"), glob.escape("a[b]*?/c"), glob.escape(b"a*"), glob.has_magic("a"), glob.has_magic("a["), t(next, glob.iglob("x.txt")))
C = ["*", "**", "a", "b", "a*", "?", ".*", "[ab]*", "*.txt", "", ".", "..", "link", "x.txt"]
for i in range(300):
    p = "/".join(r.choice(C) for _ in range(r.randrange(1, 4))); k = r.choice([{}, {"recursive": True}, {"recursive": True, "include_hidden": True}])
    if p.startswith("/") or ".." in p: continue
    if p.count("**") > 1 and ".." in p: continue
    x = t(glob.glob, p, **k)
    print(repr(p), k, len(x), x if len(x) < 9 else sum(map(len, x)))
