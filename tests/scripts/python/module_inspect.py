"""The module's own description."""
import functools
import inspect
from dataclasses import dataclass
from typing import Any, Callable, Optional
from inspect import Parameter, Signature


# A comment before it.
# And another one.
def plain(a, b=2, *args, c, d: int = 5, **kw) -> "str":
    """Says something.

        With more
      lines.
    """
    x = 1  # not the end

    # neither is this
    def inner():
        return {
            "a": 1,
        }
    return """text
over lines"""


def only(a, /, b: int, c: Optional[str] = None, *, d=print): return a


class Base:
    """Base does it."""
    limit = 5

    def __init__(self, x: int, y="z"):
        self.x = x

    def method(self, n: float = 1.5) -> bool:
        "Method of Base."
        return True

    @classmethod
    def make(cls, *things):
        pass

    @staticmethod
    def helper(q, r=[]):
        pass

    @property
    def value(self):
        """The value."""
        return 1

    def gen(self):
        yield 1


class Child(Base):
    def method(self, n=2):
        return False


@dataclass
class Point:
    x: int
    y: float = 0.5
    tags: list[str] = None


def deco(f):
    @functools.wraps(f)
    def wrapper(*args, **kwargs):
        return f(*args, **kwargs)
    return wrapper


@deco
def decorated(p, q=1):
    "Decorated."
    return p


square = lambda n, m=2: n ** m

for f in (plain, only, Base, Child, Base.method, Base(1).method, Base.make, Base.helper, Base(1).gen, Point, decorated, deco, square, functools.partial(plain, 1, c=5), functools.partial(only, 1), functools.partial(only, 1, c="a")):
    s = inspect.signature(f)
    print(s, "|", [(p.name, str(p.kind), p.kind.description, p.default is Parameter.empty, p.annotation is Parameter.empty) for p in s.parameters.values()])
print(repr(inspect.signature(plain)), repr(inspect.signature(plain).parameters["d"]), inspect.signature(plain).return_annotation, inspect.signature(only).return_annotation, repr(Parameter.POSITIONAL_ONLY), Parameter.empty)
print(inspect.signature(decorated, follow_wrapped=False))
s = inspect.signature(plain)
for args, kw in (((1,), {"c": 3}), ((1, 2, 3, 4), {"c": 5, "z": 6}), ((), {}), ((1,), {}), ((1, 2), {"a": 3, "c": 1}), ((), {"a": 1, "c": 2, "d": 3}), ((), {"b": 5, "a": 1, "c": 2})):
    for how in (s.bind, s.bind_partial, inspect.signature(only).bind, inspect.signature(square).bind):
        try:
            b = how(*args, **kw)
            print(b, b.args, b.kwargs, b.arguments, end=" -> ")
            b.apply_defaults()
            print(b.arguments, b.args, b.kwargs)
        except TypeError as e:
            print("TypeError:", e)
print(inspect.getfullargspec(plain), inspect.getfullargspec(Base(1).method), inspect.getfullargspec(square), sep="\n")
print(repr(inspect.getdoc(plain)), inspect.getdoc(Base), inspect.getdoc(Child), inspect.getdoc(Child(1).method), inspect.getdoc(Child.method), inspect.getdoc(square), inspect.getdoc(Base.value))
print(inspect.getsource(plain), end="====\n")
print(inspect.getsource(only), end="====\n")
print(inspect.getsource(Base.method), end="====\n")
print(inspect.getsource(Child), end="====\n")
print(inspect.getsource(Point), end="====\n")
print(inspect.getsource(decorated), end="====\n")
print(inspect.getsource(square), end="====\n")
print(inspect.getsource(Base.value.fget), end="====\n")
print(inspect.getsourcelines(Base.make), inspect.getcomments(plain), inspect.getcomments(only))
print([n for n, v in inspect.getmembers(Base) if not n.startswith("__")], [n for n, v in inspect.getmembers(Base, inspect.isfunction)], [n for n, v in inspect.getmembers(Base(1), inspect.ismethod)])
things = [plain, Base, Base(1), Base(1).method, Base.make, len, [].append, str.upper, inspect, Base(1).gen(), square, 5, Base.value, "abc", Base.gen, functools.partial(Base.gen, 1), str]
for t in things:
    print([name for name in ("ismodule", "isclass", "ismethod", "isfunction", "isbuiltin", "isroutine", "isgenerator", "isgeneratorfunction", "iscoroutinefunction", "isabstract", "iscode", "isframe", "istraceback", "isdatadescriptor", "ismethoddescriptor") if getattr(inspect, name)(t)])
def who():
    f = inspect.currentframe()
    return f.f_code.co_name, f.f_back.f_code.co_name, inspect.stack()[1].function, inspect.stack()[0][3], inspect.stack()[1].lineno, inspect.stack()[1].code_context
def caller():
    return who()
print(caller())
try:
    1 / 0
except ZeroDivisionError:
    t = inspect.trace()
    print(len(t), t[0].lineno, t[0].function, t[0].code_context, t[0].index)
g = Base(1).gen()
print(inspect.getgeneratorstate(g), next(g), inspect.getgeneratorstate(g), list(g), inspect.getgeneratorstate(g))
print(inspect.cleandoc("""  first
        second
          third

        """), inspect.getmro(Child), inspect.unwrap(decorated) is decorated.__wrapped__, inspect.getmodule(plain).__name__, inspect.getmodulename("/a/b.py"), inspect.getcallargs(plain, 1, 2, 3, c=4, e=5))
print(Signature([Parameter("a", Parameter.POSITIONAL_ONLY), Parameter("b", Parameter.KEYWORD_ONLY, default=5, annotation=int)], return_annotation=list[int]), s.replace(return_annotation=int, parameters=[]))
for f in (lambda: Signature([Parameter("a", Parameter.KEYWORD_ONLY), Parameter("b", Parameter.POSITIONAL_ONLY)]), lambda: Parameter("1a", Parameter.KEYWORD_ONLY), lambda: Parameter("a", 9), lambda: Parameter("a", Parameter.VAR_KEYWORD, default=1), lambda: inspect.signature(5), lambda: Signature([Parameter("a", 0), Parameter("a", 1)]), lambda: Signature([Parameter("a", 0, default=1), Parameter("b", 1)]), lambda: inspect.getsource(5)):
    try:
        print(f())
    except (ValueError, TypeError) as e:
        print(type(e).__name__, e)
print(inspect.signature(plain) == inspect.signature(plain), inspect.signature(plain) == inspect.signature(only), hash(inspect.signature(only)) == hash(inspect.signature(only)), inspect.get_annotations(only), inspect.get_annotations(Point))
class Meta(type):
    def __call__(cls, a, b): return 1
class M(metaclass=Meta): pass
class N:
    def __new__(cls, z): return object.__new__(cls)
class C:
    def __call__(self, t, u=1): pass
class E(Exception): pass
class Empty: pass
print(inspect.signature(M), inspect.signature(N), inspect.signature(C()), inspect.signature(Empty), inspect.signature(C))


def t(f, *a, **k):
    for n in ("bind", "bind_partial"):
        try:
            print(n, getattr(inspect.signature(f), n)(*a, **k))
        except TypeError as e:
            print(n, "TypeError:", e)
t(lambda *, c: 0)
t(lambda a, /: 0)
t(lambda a, /: 0, a=1)
t(lambda a, /, b: 0, 1)
t(lambda a, /, b: 0, a=1, b=2)
t(lambda a=1, /: 0, a=1)
t(lambda a=1, /, **k: 0, a=1)
t(lambda a, /, **k: 0, a=1)
t(lambda a: 0, 1, a=1)
t(lambda a: 0, 1, 2)
t(lambda a, *, b: 0, 1, 2)
t(lambda a: 0, 1, b=2, c=3)
t(lambda a, *r, b: 0, 1, 2, 3)
t(lambda a, b=1, *, c, d=2: 0, 1, d=5)
t(lambda a=1, b=2, /: 0, 1, b=1, a=3)
