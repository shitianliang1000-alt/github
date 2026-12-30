# Patterns like *.txt: fnmatch.
import fnmatch, random, sys
r = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 1)
def t(f, *a):
    try: return f(*a)
    except Exception as e: return type(e).__name__ + " " + str(e)
for p in ["*", "", "a", "*.txt", "a*b*c", "*a*b*", "[a-c]x", "[!a]", "[^a]", "[]]", "[!]]", "[]", "[!]", "[", "[a", "[z-a]", "[!z-a]", "[a-c-e]", "[--a]", "[a-]", "[-a]", "[a\\]", "[&&]", "[||a]", "a?b", "***", "**a", "a.b+c", "[[]", "[*]x", "x[?]", "[a-a]", "[\\-x]", "é*", "[é-ü]", "a\nb", "[a-cz-x]", "#x y"]:
    print(repr(p), t(fnmatch.translate, p))
A = "ab-!]["
for i in range(400):
    p = "".join(r.choice("ab*?[]!-^c") for _ in range(r.randrange(9)))
    names = ["".join(r.choice("abc-]!") for _ in range(r.randrange(6))) for _ in range(8)]
    print(repr(p), fnmatch.translate(p), fnmatch.filter(names, p), [fnmatch.fnmatchcase(n, p) for n in names])
print(fnmatch.fnmatch("A.TXT", "*.txt"), fnmatch.fnmatch(b"a.txt", b"*.txt"), t(fnmatch.fnmatch, b"a", "a"), t(fnmatch.fnmatch, "a", b"a"), t(fnmatch.fnmatch, 5, "a"), t(fnmatch.fnmatch, "a", 5), fnmatch.filter([b"a", b"b"], b"a"), fnmatch.fnmatch("a\n", "a?"), fnmatch.fnmatch("a\n", "a"))
