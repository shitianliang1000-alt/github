# eval and compile: expressions that a program gets while it runs.
print(eval("1 + 2 * 3"))
x = 5
print(eval("x * 2"), [eval("i * x") for i in range(3)])
def f(a):
    b = 2
    return eval("a + b + x")
print(f(3))
print(list(map(eval, ["1", "2+3"])))
print(eval("(lambda a, b=2, *c, **d: (a, b, c, d))(1, 2, 3, k=4)"))
print(eval("sum(i for i in range(10) if i % 2)"))
g = lambda x: eval("x ** 2 + 1")
print(g(3), eval("max(1, x)", {"x": 7}), eval("abs(y)", {}, {"y": -4}))
c = compile("x + 1", "q", "eval")
print(eval(c), c.co_names)
try: eval("1/0")
except ZeroDivisionError as e: print(e)
try: eval("1 +")
except SyntaxError as e: print(e)
exec("print('hi', x)")
del c

def show(d): print({k: v for k, v in d.items() if not k.startswith("_") and not callable(v)})
x = 1
show(locals())
for d in [locals() for i in range(1)]: show(d)
print("i" in globals())
def f(a, b=2):
    [q for q in range(3)]
    show(locals())
    for d in [locals() for a in "z"]: show(d)
    c = 5
    show(locals())
    for d in [[locals() for j in range(2)][1] for a in "z"]: show(d)
    g = lambda k: [eval("k + c + m") + c for m in range(2)]
    print(g(1))
    def h():
        show(locals())
        return c
    h()
    return sum(eval("n + 1") for n in range(4))
print(f(1))
class A:
    t = 3
    u = [eval("v + 1") for v in range(2)]
    show(locals())
print(A.u)
def dyn(expr, **names): return eval(expr, {}, names)
print(dyn("a * b", a=2, b=4))
from datetime import date
import math, datetime
print(eval("math.sqrt(16) + math.pi"), eval("datetime.timedelta(days=2)"), eval("date(2024, 1, 2).isoformat()"))
print(eval("[y for y in 'abc' if y > 'a']"), eval("'%s-%s' % (1, 'z')"), eval("'{:>5}'.format(3)"))
print(eval("x if x else 2"), eval("not x or x and 5"), eval("1 < x <= 3"), eval("[1,2,3][::-1]"), eval("{1,2} | {3}"))
print(eval("f'{x:03d} {x!r}'"), eval("(x := 7)"), x)

def t(*a, **k):
    try: print(repr(eval(*a, **k))[:100])
    except BaseException as e: print(type(e).__name__, "|", e)
t(); t(1); t("1", 2); t("1", {}, 3); t("1", None, None); t("1", {}, {}, {}); t("1", foo=1); t(source="1"); t("1", globals={}); t("1", {}, globals={}); t("1", locals={}); t(b"1+1"); t(bytearray(b"2")); t("  1"); t("\t1"); t("\n1"); t("1\n\n"); t(""); t("a = 1"); t("1", [], {}); t("1", {}, []); t("x", {"x": 5}); t("x", {}, {"x": 6}); t("x", {"x": 5}, {"x": 6}); t("print(1)", {"__builtins__": {}}); t("print", {"__builtins__": None}); t("x", {"__builtins__": None, "x": 1})
import collections
class M:
    def __getitem__(self, k): return k * 2
    def __contains__(self, k): return True
class D(dict):
    def __missing__(self, k): return "missing " + k
t("ab + cd", {}, M()); t("ab", D()); t("ab", {}, D()); t("ab", {}, collections.defaultdict(int)); t("ab", M()); t("len('a')", {}, D()); t("len", {}, collections.ChainMap({"len": 5}))
d = {}; t("1", d); print(d.keys(), type(d["__builtins__"])); d = {}; t("(x := 5)", d); print(d["x"]); d = {}; e = {}; t("[y := 3, [z := i for i in range(3)]]", d, e); print(sorted(d), sorted(e)); t("x := 5"); t("1\0")
print(list(map(eval, ["1", "2+3"])))
for a in [(), ("1",), ("1", "x"), ("1", "x", "eval"), ("1", "x", "foo"), (5, "x", "eval"), ("1", 5, "eval"), ("1", "x", "single"), ("1", b"x", "eval"), ("1", "x", "eval", 0), ("1", "x", "eval", 1024)]:
    try: c = compile(*a); print(type(c).__name__ if type(c).__name__ != 'code' else 'code', getattr(c, "co_filename", None), getattr(c, "co_names", None))
    except BaseException as x: print(type(x).__name__, "|", x)
c = compile("a + b.c(d, e=f) + [x.y for x in z if w][0]", "file name", "eval"); print(c.co_names, c.co_name, c.co_filename, c.co_firstlineno, c.co_argcount, c.co_varnames, c.co_flags, c.co_nlocals, c.co_freevars); print(eval(c, {"a": 1, "b": type("B", (), {"c": staticmethod(lambda d, e: d + e)}), "d": 2, "f": 3, "z": [type("Y", (), {"y": 7})], "w": 1}))
t(c); t(c, {}, {}); print(repr(compile("1", "q", "eval"))[:20])

# Braces in the formats of formats: Python's own reader and that of eval.
x = 5; y = ">"; w = 10; z = 3
class F:
    def __format__(self, spec): return "<" + spec + ">"
f = F()
print(f"{f:{y}{{z}}}|")
print(f"{f:a{{z}}}|")
print(f"{f:{y}{w}{z}}|{x:{y}{w}}|{x:{'<'}{w}}|")
print(f"{f:{y!r:>{w}}}|")
print(f"{f:%Y-%m-%d {w}:{z}}|")
print(eval("f'{f:{y}{{z}}}|'"))
print(eval("f'{f:a{{z}}}|'"))
