# The names of files: os.path.
import os.path as p
import os
def t(f, *a, **k):
    try: print(repr(f(*a, **k)))
    except Exception as e: print(type(e).__name__, e)
names = ["", "/", "//", "///", "a", "a/", "a/b", "a/b/", "/a", "//a", "///a", "/a/b.c", "a.b/c", ".a", "..a", "...", "a.", ".a.b", "a/.b", "a/..b.c", "a//b//c", "./a", "../a", "a/../b", "a/./b/", "/..", "/../a", "a/b/../../..", "a/b/../../../..", "//a/../b", "~", "~/x", "a/~", "x.tar.gz", "日本/語.txt", " ", "a b/c d"]
for n in names:
    print("==", repr(n))
    for f in (p.split, p.splitext, p.basename, p.dirname, p.isabs, p.normpath, p.splitdrive, p.splitroot): t(f, n)
    t(p.basename, n.encode()); t(p.normpath, n.encode()); t(p.splitext, n.encode())
for a in [("a",), ("a", "b"), ("a/", "b"), ("a", "/b"), ("a", ""), ("", "a"), ("", ""), ("a", "b", "c/", "d"), ("/", "a"), ("a", "b", "/c", "d"), (b"a", b"b"), ("a", b"b"), ("a", 5), (5, "a"), ()]: t(p.join, *a)
for a in [("a/b", "a"), ("a", "a/b"), ("/a/b/c", "/a/x"), ("a", "a"), ("", "a"), ("/a", "/"), ("a/b", "."), ("../x", "."), ("a", b"b"), ("/x/y", "/x/y/z/")]: t(p.relpath, *a)
for a in [["/a/b", "/a/c"], ["a/b", "a/b/c"], ["/a", "b"], [], ["a"], ["/a/b/", "/a/b"], ["a/./b", "a/b"], [b"a/b", b"a/c"], ["a", b"b"], ["ab", "ac"]]: t(p.commonpath, a); 
for a in [["abc", "abd"], ["/usr/lib", "/usr/local"], [], ["a"], [[1, 2], [1, 3]], ["", "a"]]: t(p.commonprefix, a)
os.environ["AB"] = "x y"; os.environ["HOME"] = "/h/me"; os.environ.pop("NOPE", None)
for a in ["$AB/c", "${AB}c", "$ABc", "$NOPE", "a$", "$$AB", "${", "${AB", "${}", "$AB$AB", "%AB%", "a\\$AB", "$1", "é$ABé"]: t(p.expandvars, a)
for a in ["~", "~/a", "~nobodyhere/a", "a~", "~/", b"~/x", "~root", "~root/x"]: t(p.expanduser, a)
print(p.sep, p.curdir, p.pardir, p.extsep, p.altsep, p.pathsep, p.defpath, p.devnull, p.supports_unicode_filenames, p.__name__, os.path is p)
t(p.exists, "/"); t(p.exists, "a\0b"); t(p.isfile, "a\0b"); t(p.isdir, "/"); t(p.isfile, "/"); t(p.islink, "/"); t(p.ismount, "/"); t(p.exists, 0); t(p.exists, 99); t(p.lexists, "/nofile"); t(p.isabs, 5); t(p.abspath, "/a/../b"); t(p.realpath, "/usr/../usr/bin/."); t(p.abspath, "a") if 0 else None
print(p.abspath("a") == os.getcwd() + "/a", p.realpath(".") == p.realpath(os.getcwd()), p.normcase("A/b"))
from os.path import join, exists as there, splitext
print(join("a", "b"), there("/"), splitext("a.b"))
