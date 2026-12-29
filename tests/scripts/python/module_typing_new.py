"""typing as newer programs use it: def f[T], class Box[T], type X = ..., and\nannotations that are only texts."""
from __future__ import annotations
import typing as tp
from dataclasses import dataclass, field
from typing import Optional, List, get_type_hints, Any, TypeAlias, Required, NotRequired, TypedDict, Concatenate, ParamSpec, TypeVarTuple, Unpack, Callable, TypeVar, assert_never, reveal_type, IO, TextIO, AnyStr, Generic, Protocol
import typing
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__name__, "|", e)
@dataclass
class Node:
    value: int
    next: Optional[Node] = None
    kids: list[Node] = field(default_factory=list)
    names: dict[str, Any] | None = None
print(Node.__annotations__); print(get_type_hints(Node)); print(Node(1, Node(2)))
def f(x: undefined_name, y: 'Node') -> List[Node]: ...
print(f.__annotations__); t(lambda: get_type_hints(f))
Vector: TypeAlias = List[float]
print(Vector, tp.List[int], tp.Optional[str])
def first[T](xs: list[T], default: T | None = None) -> T | None:
    return xs[0] if xs else default
print(first([3, 4]), first([]), first.__type_params__, first.__annotations__)
class Box[T, U: int = bool]:
    "A box."
    def __init__(self, x: T): self.x = x
    def get(self) -> T: return self.x
    def __repr__(self): return f"Box({self.x!r})"
print(Box(3), Box[str]("a"), Box[str, int], Box.__type_params__, Box.__doc__, Box.__mro__, Box.__orig_bases__, Box.__parameters__)
A, B = Box.__type_params__; print(B.__bound__, B.__default__, A.has_default(), B.has_default(), A.__default__)
type Pair[T] = tuple[T, T]
type Json = dict[str, Json] | list[Json] | str | int | None
print(Pair, Pair[int], Pair.__value__, Pair.__type_params__, Json, type(Json), Json.__name__)
P = ParamSpec("P"); R = TypeVar("R"); Ts = TypeVarTuple("Ts")
def logged(fn: Callable[P, R]) -> Callable[P, R]:
    def inner(*args: P.args, **kwargs: P.kwargs) -> R:
        print("call", fn.__name__); return fn(*args, **kwargs)
    return inner
@logged
def add(a, b): return a + b
print(add(1, 2), Callable[P, R], Callable[P, R][[int, str], bool], Callable[Concatenate[int, P], R], P.args, Ts, Unpack[Ts], P, tuple[Unpack[Ts]])
class Ar(Generic[Unpack[Ts]]): pass
print(Ar[int, str, float], Ar[()], Ar.__parameters__)
class Cfg(TypedDict, total=False):
    name: Required[str]
    port: int
class Cfg2(TypedDict):
    name: str
    port: NotRequired[int]
print(sorted(Cfg.__required_keys__), sorted(Cfg.__optional_keys__), sorted(Cfg2.__required_keys__), sorted(Cfg2.__optional_keys__), Cfg.__annotations__)
t(lambda: assert_never(5)); print(IO, TextIO, IO[str], AnyStr, AnyStr.__constraints__)
class HasLen(Protocol):
    def __len__(self) -> int: ...
def size(x: HasLen) -> int: return len(x)
print(size([1, 2]), typing.is_protocol(HasLen), typing.get_protocol_members(HasLen), typing.is_typeddict(Cfg))
t(lambda: typing.nothing)
class G1(Generic[R]): pass
class G2(G1[R], Generic[R]): pass
print(G2.__mro__, G2[int], G2[int]())if False else print(G2.__mro__, G2[int])
def bad():
    class X(Generic): pass
t(bad)
def bad2():
    class X(Generic[int]): pass
t(bad2)
def bad3():
    class X(Generic[R], Protocol[R]): pass
t(bad3)
def outer():
    def inner[Q](q: Q) -> list[Q]: return [q]
    class In[W]:
        def m(self, w: W) -> W: return w
    return inner(1), In[int]().m(5), In
print(outer()[:2], outer()[2])
x: int = 1
print(__annotations__)
t(lambda: typing.Optional); t(lambda: typing.Union[int, "str"]); t(lambda: typing.Literal["a"] | None); t(lambda: List[int] | None); t(lambda: int | List[int])
print(typing.Text, typing.Hashable, isinstance(3, typing.Hashable), typing.ContextManager[int], typing.Pattern, typing.SupportsInt, isinstance(3, typing.SupportsInt), isinstance("a", typing.SupportsInt), typing.SupportsAbs[int])
