# SyntaxErrors that a program makes itself: their fields, and the marks in
# their texts.
def t(*a, **k):
    e = SyntaxError(*a)
    for n, v in k.items(): setattr(e, n, v)
    try: print(repr(e), "|", str(e), "|", e.msg, e.filename, e.lineno, e.offset, e.text, e.end_lineno, e.end_offset, e.print_file_and_line, e.args)
    except Exception as x: print(type(x).__name__, x)
def u(*a):
    try: t(*a)
    except Exception as x: print(type(x).__name__, x)
t(); t("a"); t("a", ("f", 1, 2, "text")); t("a", ("/x/f.py", 1, 2, "text", 3, 4)); t("a", (None, 1, 2, "text")); t("a", ("f", None, 2, "text")); t("a", (5, 1, 2, "text")); t("a", ("f", "1", 2, "text")); t("a", ("f", 10**30, 2, "text")); t(None, ("f", 1, 2, "text")); t("a", lineno=5); t("a", filename="d/x"); t("a", msg=7); u("a", 5); u("a", ()); u("a", (1, 2)); u("a", (1, 2, 3, 4, 5)); u("a", (1, 2, 3, 4, 5, 6, 7)); u("a", [1, 2, 3, 4]); u("a", "abcd"); u("a", "b", "c"); t("a", ("f/", 1, 1, 1)); t("a", ("", 1, 1, 1)); t("a", ("f", True, 1, 1)); t("a", ("f", 1.0, 2, "text")); t("a", (None, None, 2, "text"))

import traceback
def f(text, offset, line, last, end):
    s = "".join(traceback.format_exception_only(SyntaxError("m", ("f", line, offset, text, last, end)))).split("\n")
    m = [x for x in s if "^" in x]
    return (m[0].index("^") - 3, m[0].count("^")) if m else None
for text in ["a b", "a b\n", "  a b", "  a b\n", "a b\n\n", "", "\n", "  "]:
    for offset in [-1, 0, 1, 2, 3, 4, 5, 6, 9]:
        print(repr(text), offset, [f(text, offset, 1, 1, end) for end in [None, 0, 1, 2, 3, 4, 5, 6, 7, 20, -1]], f(text, offset, 1, 2, 3))
