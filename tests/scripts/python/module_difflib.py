from difflib import *
import difflib, random
def t(f, *a, **k):
    try:
        r = f(*a, **k)
        return r if isinstance(r, (int, float, str, list, tuple)) else list(r)
    except Exception as e: return type(e).__name__, str(e)
a = """one
two
three
four
	tabbed  line
""".splitlines(True); b = """ore
tree
emu
four
	tabbed line
""".splitlines(True)
print("".join(ndiff(a, b)), end=""); print("".join(unified_diff(a, b, "a.txt", "b.txt", "2020", "2021")), end=""); print("".join(context_diff(a, b, "a.txt", "b.txt")), end=""); print("".join(Differ().compare(a, b)), end="")
print(get_close_matches("appel", ["ape", "apple", "peach", "puppy"]), get_close_matches("wheel", ["while", "whee", "wheels", "hell"], n=2, cutoff=0.5), t(get_close_matches, "a", [], 0), t(get_close_matches, "a", [], 1, 2), get_close_matches("xyz", ["a"]))
s = SequenceMatcher(None, "abcd", "bcde"); print(s.ratio(), s.quick_ratio(), s.real_quick_ratio(), s.get_matching_blocks(), s.get_opcodes(), s.find_longest_match(0, 4, 0, 4), s.find_longest_match(), s.b2j, s.bjunk, s.bpopular)
s = SequenceMatcher(lambda x: x == " ", "private Thread currentThread;", "private volatile Thread currentThread;"); print(round(s.ratio(), 3), s.get_matching_blocks(), s.bjunk, list(s.get_grouped_opcodes(1)))
print("".join(restore(ndiff(a, b), 1)), "".join(restore(ndiff(a, b), 2)), t(lambda: list(restore([], 3))), t(unified_diff, "ab", "cd"), t(unified_diff, [1], [2]), t(unified_diff, ["a"], ["b"], 5), list(diff_bytes(unified_diff, [b"a\xff"], [b"b"], b"x", b"y", lineterm=b"")), t(diff_bytes, unified_diff, ["a"], [b"b"]), list(unified_diff([], [])), list(unified_diff(["a"], [], lineterm="")), IS_LINE_JUNK("#\n"), IS_LINE_JUNK(" a"), IS_CHARACTER_JUNK("\t"))
random.seed(5)
for i in range(120):
    k = random.randrange(4)
    if k == 0: x = "".join(random.choice("abc ") for _ in range(random.randrange(30))); y = "".join(random.choice("abc ") for _ in range(random.randrange(30)))
    elif k == 1: x = [random.randrange(5) for _ in range(random.randrange(12))]; y = [random.randrange(5) for _ in range(random.randrange(12))]
    else:
        words = ["alpha beta", "alpha bet", "gamma", "gamma delta", "delta x=1", "delta x=2", "", "  indent", "\tindent", "a longer line of text here", "a longer line of test here"]
        x = [random.choice(words) + "\n" for _ in range(random.randrange(14))]; y = list(x)
        for _ in range(random.randrange(6)):
            if y and random.random() < 0.5: del y[random.randrange(len(y))]
            else: y.insert(random.randrange(len(y) + 1), random.choice(words) + "\n")
        n = random.randrange(5)
        print(t(unified_diff, x, y, "f", "g", n=n), t(context_diff, x, y, "f", "g", n=n), t(ndiff, x, y), t(ndiff, x, y, IS_LINE_JUNK), t(Differ().compare, x, y))
        continue
    s = SequenceMatcher(random.choice([None, lambda c: c in (" ", 1)]), x, y, random.random() < 0.8)
    print(x, y, s.ratio(), s.quick_ratio(), s.real_quick_ratio(), s.get_matching_blocks(), s.get_opcodes(), [list(g) for g in s.get_grouped_opcodes(2)])
x = [random.choice("abcdefgh") for _ in range(500)]; y = [random.choice("abcdefgh" * 3 + "xyz") for _ in range(600)]
for j in (True, False): s = SequenceMatcher(None, x, y, j); print(s.ratio(), s.bpopular == set(s.bpopular), sorted(s.bpopular), len(s.get_opcodes()))
x = ["%s\n" % (chr(97 + i) * 9) for i in range(15)] + ["zyxwvuts1\n"]
y = ["zyxwvuts2\n"] + ["%s\n" % (chr(65 + i) * 9) for i in range(15)]
print(list(ndiff(x, y))[:4], len(list(ndiff(x, y))))
x = ["aaaaaaaa1\n", "aaaaaaaa2\n", "aaaaaaaa3\n"]; y = ["aaaaaaaa4\n", "aaaaaaaa5\n", "aaaaaaaa6\n", "aaaaaaaa7\n"]
print(list(ndiff(x, y))); print(list(ndiff(y, x)))
x = ["abcdefghij\n", "abcdefghiX\n"]; y = ["abcdefghiX1\n", "abcdefghij1\n"]
print(list(ndiff(x, y))); print(list(ndiff(y, x)))
random.seed(1)
base = ["the quick brown fox %d\n", "jumps over %d lazy dogs\n", "x%d\n", "value = %d\n", "\n", "# %d\n"]
for k in range(60):
    x = [(s % random.randrange(4) if "%" in s else s) for s in (random.choice(base) for _ in range(random.randrange(1, 9)))]
    y = [(s % random.randrange(4) if "%" in s else s) for s in (random.choice(base) for _ in range(random.randrange(1, 9)))]
    print(list(ndiff(x, y)), list(ndiff(x, y, IS_LINE_JUNK)), list(Differ(lambda s: s.startswith("x")).compare(x, y)))
