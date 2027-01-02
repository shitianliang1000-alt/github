"""Styles of formatters: what is refused, and what comes out."""
import logging, itertools, random
r = logging.LogRecord("a.b", 30, "/x/y.py", 12, "m %s", (1,), None, "f"); r.thing = {"k": [1, 2]}; r.n = 3.14159; r.w = 9; r.created = 1790000000.0
def t(fmt, style, **k):
    try: f = logging.Formatter(fmt, style=style, **k)
    except Exception as e: return "new", type(e).__name__, str(e)
    try: return f.format(r), f.usesTime(), f._fmt
    except Exception as e: return "format", type(e).__name__, str(e)
for s in ["{message}", "{message:>10}|{levelno:05d}", "{n:.2f}", "{n:8.3f}|", "{thing[k]}", "{thing[k][0]}", "{message!r:^12}", "{message!x}", "{message:zz}", "{a b}", "{}", "{0}", "{message", "message}", "{{message}}", "{{{message}}}", "{message:{w}}", "{message:<{w}}|", "{n:.{w}f}", "{n:+.1e}", "{levelno:#x}", "{levelno:,}", "{levelno:_d}", "{name.real}", "{name.}", "{thing[}", "{thing[]}", "{thing[k]x}", "{nope}", "", None, "{asctime:.4s}", "{message:*^12}", "{message:=5}", "{levelno:=+8}", "{n:010.2f}", "{message:s}{levelname:<10}|"]: print(repr(s), t(s, "{"))
for s in ["$message", "${message}", "$message$name", "$$message", "$$$message", "$", "a $ b $message", "$message$", "${message", "${mess age}", "$1", "${}", "$Message", "$nope", "$levelno5", "${levelno}5", "$asctime"[:4] + " $name", "", None, "$é $name", "$nameé", "no", "$$", "$_x $name"]: print(repr(s), t(s, "$"))
for s in ["%(message)s", "%(message)-10s|", "%(levelno)05d", "%(n).2f", "%(message)", "%(message)y", "%s", "%", "%%(message)s", "%(a b)s", "%(nope)s", "", None, "%(message)s %d", "%(levelno)x", "%(n)8.3f|", "%(message)*d", "%(thing)r", "%(message) 5s", "%()s %(name)s", "100%", "%(message)s 100%", "%(name).3s"]: print(repr(s), t(s, "%"))
print(t("%(x)s %(message)s", "%", defaults={"x": 5}), t("{x} {message}", "{", defaults={"x": 5}), t("$x $message", "$", defaults={"x": 5, "message": "no"}), t("%(message)s", "%", validate=False), t("nothing", "{", validate=False), t("a $ b", "$", validate=False))
random.seed(4); bits = ["{", "}", "message", ":", ">5", "!r", "[", "]", ".", "name", "0", "$", "d", "%", "(", ")", "s", " "]
for i in range(150):
    s = "".join(random.choice(bits) for _ in range(random.randint(1, 7)))
    print(repr(s), [t(s, x) for x in "{$%"])
