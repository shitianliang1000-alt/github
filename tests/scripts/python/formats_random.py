"""Random formats: string.Formatter().parse, str.format and %."""
import random, string
random.seed(12)
bits = ["{", "}", "{", "}", "a", ":", ">5", "!r", "!", "[", "]", ".", "0", "{a}", "{0}", "{a:", "{b}", "}}", "{{", " ", "x", "{0[k]}", "{c.real}", "s", "d", "é"]
def t(f):
    try: return f()
    except Exception as e: return type(e).__name__, str(e)
for i in range(300):
    s = "".join(random.choice(bits) for _ in range(random.randint(1, 8)))
    print(repr(s), t(lambda: list(string.Formatter().parse(s))), t(lambda: s.format({"k": 7}, 5, a="A", b=9, c=2.5)), t(lambda: string.Formatter().format(s, {"k": 7}, 5, a="A", b=9, c=2.5)))
bits = ["%", "%", "(a)", "(b)", "(", ")", "*", ".", "5", "0", "-", "+", "#", " ", "s", "d", "r", "f", "x", "l", "c", "%%", "é"]
for i in range(300):
    s = "".join(random.choice(bits) for _ in range(random.randint(1, 8)))
    print(repr(s), *[t(lambda: s % v) for v in ({"a": 5, "b": "B"}, 5, (3, 4), "x", (), [1], (1, 2, 3))])
