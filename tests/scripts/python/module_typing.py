"""The module typing: List, Optional, Generic, NamedTuple, TypedDict, Protocol."""
from typing import (List, Dict, Optional, Union, Any, Tuple, Callable, Iterable, Iterator, Set, Sequence, Mapping,
    TypeVar, Generic, Literal, Final, ClassVar, cast, TYPE_CHECKING, NoReturn, Type, Annotated, get_origin, get_args, get_type_hints,
    NamedTuple, TypedDict, NewType, Protocol, runtime_checkable, overload, Self, FrozenSet, Deque, DefaultDict, Generator)
import typing
def t(f):
    try:
        print(repr(f()))
    except Exception as e:
        print(type(e).__name__, "|", e)
for x in (List[int], Dict[str, int], Optional[int], Union[int, str], Union[int, None, str], Any, Tuple[int, ...], Tuple[int, str], Tuple[()],
          Callable[[int, str], bool], Callable[..., None], Callable, List, Iterable[int], Set[str], Sequence[float], Mapping[str, Any], Type[int],
          Literal["a", 1, True], Final[int], ClassVar[int], Annotated[int, "x", 5], List[List[int]], Dict[str, List[Optional[int]]], NoReturn, Self,
          List["Node"], Optional["Node"], FrozenSet[int], Deque[int], DefaultDict[str, int], Generator[int, None, str], Union[int, int], Optional[None], List[None],
          Union[List[int], Dict[str, int], None], Generator[int]):
    print(x, end="; ")
print()
T = TypeVar("T"); K = TypeVar("K", bound=int); V = TypeVar("V", int, str); C = TypeVar("C", covariant=True)
print(T, K, V, C, K.__bound__, V.__constraints__, C.__covariant__, T.__name__, List[T], Dict[K, V], List[T][int], Dict[str, T][int], Union[T, None][int], Callable[[T], T][str])
class Stack(Generic[T]):
    def __init__(self) -> None:
        self.items: List[T] = []
    def push(self, item: T) -> None: self.items.append(item)
    def pop(self) -> T: return self.items.pop()
s = Stack[int](); s.push(3); print(s.pop(), Stack[int], Stack[int].__origin__, Stack[int].__args__, Stack.__parameters__, s.__orig_class__, Stack.__mro__, Stack.__orig_bases__)
class Sub(Stack[int]): pass
print(Sub.__mro__, Sub.__orig_bases__, Sub.__parameters__, isinstance(Sub(), Stack))
class Two(Generic[K, V]): pass
print(Two[int, str], Two.__parameters__)
class DD(Dict[str, T]): pass
print(DD.__mro__, DD[int], DD({"a": 1}))
t(lambda: Two[int]); t(lambda: Stack[int, str]); t(lambda: List[int, str]); t(lambda: Dict[int]); t(lambda: Sub[int]); t(lambda: List[int][str])
t(lambda: List()); t(lambda: Union()); t(lambda: isinstance([], List[int])); t(lambda: isinstance([], List)); t(lambda: issubclass(list, List)); t(lambda: isinstance({}, Mapping)); t(lambda: isinstance(3, Union[int, str])); t(lambda: isinstance(3, Optional[str]))
t(lambda: isinstance(3, Any)); t(lambda: Any()); t(lambda: Optional[int, str]); t(lambda: Callable[int, str]); t(lambda: TypeVar("Q", int)); t(lambda: isinstance(print, Callable))
print(get_origin(List[int]), get_origin(Union[int, str]), get_origin(int), get_origin(list[int]), get_origin(int | str), get_args(Dict[str, int]), get_args(Callable[[int], str]), get_args(Optional[int]), get_args(int), get_origin(Annotated[int, 1]), get_args(Annotated[int, 1]), get_origin(Literal[1]), get_origin(Optional[int]) is Union)
print(cast(int, "x"), TYPE_CHECKING, List[int] == List[int], List[int] == List[str], Union[int, str] == Union[str, int], hash(List[int]) == hash(List[int]), Optional[int] == (int | None), Literal[1] == Literal[True], {List[int]: 1}[List[int]])
class P(NamedTuple):
    "A point."
    x: int
    y: int = 0
    def norm(self): return self.x + self.y
p = P(1); print(p, p.norm(), p.x, P(3, 4), P._fields, P.__annotations__, P.__doc__, P.__mro__, isinstance(p, tuple), P._field_defaults, p._replace(y=9), P.__orig_bases__ == (NamedTuple,))
Q = NamedTuple("Q", [("a", int), ("b", str)]); print(Q(1, "z"), Q.__module__)
t(lambda: P())
class Movie(TypedDict):
    name: str
    year: int
class More(Movie, total=False):
    stars: float
m: Movie = {"name": "x", "year": 1}; print(m, Movie(name="q", year=2), Movie.__annotations__, More.__required_keys__ == {"name", "year"}, More.__optional_keys__, More.__total__, type(Movie(name="a")))
t(lambda: isinstance({}, Movie))
UserId = NewType("UserId", int); print(UserId(5), UserId, UserId.__name__, UserId.__supertype__, List[UserId])
@runtime_checkable
class Shape(Protocol):
    def area(self) -> float: ...
class Sq:
    def area(self): return 1.0
class No: pass
print(isinstance(Sq(), Shape), isinstance(No(), Shape), issubclass(Sq, Shape), issubclass(No, Shape))
class Plain(Protocol):
    name: str
t(lambda: isinstance(Sq(), Plain)); t(lambda: Shape()); t(lambda: Plain())
class Real(Shape):
    def area(self): return 5
print(Real().area(), isinstance(Real(), Shape), Real.__mro__)
def f(a: int, b: "str" = "x", *c: List["P"]) -> Optional["P"]: ...
print(f.__annotations__); print(get_type_hints(f)); print(get_type_hints(P), get_type_hints(Stack.push))
@overload
def g(x: int) -> int: ...
@overload
def g(x: str) -> str: ...
def g(x): return x
print(g(3), g("a"), len(typing.get_overloads(g)))
