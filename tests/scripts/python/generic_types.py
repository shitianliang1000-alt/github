"""list[int], int | None, and classes made from what is no class."""
def t(f):
    try:
        print(f())
    except Exception as e:
        print(type(e).__name__, "|", e)
def f(x: int, *a: str, k: float = 1, **kw: bytes) -> str: pass
print(f.__annotations__)
def g():
    def h(x: nothing): pass
t(g)
print(list[int], dict[str, int], int | None, int | str | None, (int | None).__args__, list[int].__origin__, list[int].__args__)
print(type(list[int]), type(int | str), list[int] == list[int], hash(list[int]) == hash(list[int]))
t(lambda: isinstance(3, int | str)); t(lambda: isinstance(3, list[int]))
class M:
    def __mro_entries__(self, bases):
        print("asked", len(bases))
        return (dict,)
class X(M(), metaclass=type): pass
print(X.__mro__, len(X.__orig_bases__))
class L(list[int]): pass
print(L.__mro__, L.__orig_bases__, L([1]))
class A:
    def __init_subclass__(cls, /, total=True, **kw): print(cls.__name__, total, kw)
    def __class_getitem__(cls, x): return (cls.__name__, x)
class B(A, total=False): pass
print(A[3], B[int])
class Q[T]:
    def f(self, x: T) -> T: return x
print(Q.__type_params__, Q[int])
def z[T](x: T) -> T: return x
print(z.__type_params__, z(3))
type Al = int | None
print(Al, Al.__value__)
print(list[int](), type(list[int]()))
def fu(): pass
fu.__mro_entries__ = lambda bases: (int,)
class Y(fu): pass
print(Y.__mro__)
print((list[int] | None), list[int].__parameters__)
x: int = 3
y: "list[int]"
print(__annotations__)
