"""What a class has inside: classmethod, staticmethod, property, a name in
__slots__ and functions, asked for an object by hand."""
class C:
    @classmethod
    def c(cls, x=1): "doc c"; return (cls, x)
    @staticmethod
    def s(x=1): return x
    @property
    def p(self): "doc p"; return 5
    __slots__ = ("m",)
    def f(self): return self
d = C.__dict__
for n in "cspf":
    x = d[n]
    print(n, type(x).__name__, hasattr(x, "__get__"), hasattr(x, "__set__"), hasattr(x, "__delete__"), hasattr(x, "__func__"), hasattr(x, "__wrapped__"), getattr(x, "__name__", None), getattr(x, "__doc__", None))
o = C(); o.m = 3
print(d["c"].__get__(None, C)(2), d["c"].__get__(o)(3), d["s"].__get__(None, C)(4), d["p"].__get__(o, C), d["p"].__get__(None, C) is d["p"], d["m"].__get__(o), d["f"].__get__(o)() is o, d["f"].__get__(None, C) is d["f"])
d["m"].__set__(o, 8); print(o.m); d["m"].__delete__(o); print(hasattr(o, "m"))
try: d["p"].__set__(o, 5)
except AttributeError as e: print(e)
print(hasattr(len, "__get__"), hasattr(str.upper, "__get__"), hasattr(5, "__get__"), hasattr(C, "__get__"), str.upper.__get__("a")())
