"""Utility decorators and generic containers with type hints."""
import functools
import inspect
import time
from collections import deque
from collections.abc import Callable, Iterable, Iterator
from typing import Any, ClassVar, Generic, Literal, Protocol, TypedDict, TypeVar, Union, cast, overload, runtime_checkable

T = TypeVar("T")
K = TypeVar("K")


def timer(func: Callable[..., T]) -> Callable[..., T]:
    """Print how long a function takes."""
    @functools.wraps(func)
    def wrapper(*args: Any, **kwargs: Any) -> T:
        start = time.perf_counter()
        try:
            return func(*args, **kwargs)
        finally:
            elapsed = time.perf_counter() - start
            print(f"{func.__name__} finished" + (" slowly" if elapsed > 5 else ""))
    return wrapper


def retry(times: int = 3, exceptions: tuple = (Exception,), delay: float = 0):
    def decorator(func):
        @functools.wraps(func)
        def wrapper(*args, **kwargs):
            for attempt in range(1, times + 1):
                try:
                    return func(*args, **kwargs)
                except exceptions as e:
                    print(f"Attempt {attempt}/{times} failed: {e}")
                    if attempt == times:
                        raise
                    time.sleep(delay)
        return wrapper
    return decorator


def validate(**types):
    def deco(f):
        @functools.wraps(f)
        def inner(*args, **kwargs):
            names = f.__code__.co_varnames[:f.__code__.co_argcount]
            for name, value in {**dict(zip(names, args)), **kwargs}.items():
                if name in types and not isinstance(value, types[name]):
                    raise TypeError(f"{name} must be {types[name].__name__}, not {type(value).__name__}")
            return f(*args, **kwargs)
        return inner
    return deco


class Stack(Generic[T]):
    limit: ClassVar[int] = 3

    def __init__(self, items: Iterable[T] = ()) -> None:
        self._items: deque[T] = deque(items, maxlen=self.limit)

    def push(self, item: T) -> None:
        self._items.append(item)

    def pop(self) -> T:
        if not self._items:
            raise IndexError("pop from empty stack")
        return self._items.pop()

    def __len__(self) -> int:
        return len(self._items)

    def __iter__(self) -> Iterator[T]:
        return reversed(self._items)

    def __bool__(self):
        return bool(self._items)


@runtime_checkable
class Shape(Protocol):
    def area(self) -> float: ...


class Square:
    def __init__(self, side): self.side = side
    def area(self): return self.side ** 2


class Movie(TypedDict, total=False):
    title: str
    year: int


Mode = Literal["r", "w"]
Number = Union[int, float]
calls = 0


@retry(times=3, exceptions=(ConnectionError,))
def flaky(value):
    """Fails twice."""
    global calls
    calls += 1
    if calls < 3:
        raise ConnectionError(f"no connection ({calls})")
    return value * 2


@timer
@functools.lru_cache(maxsize=128)
def fib(n: int) -> int:
    return n if n < 2 else fib.__wrapped__(n - 1) + fib.__wrapped__(n - 2)


@validate(name=str, age=int)
def register(name, age=18, *, city="?"):
    return f"{name} ({age}) from {city}"


print(flaky(21), flaky.__name__, flaky.__doc__)
print(fib(15), fib.__name__)
print(register("Ann", 30, city="Rome"))
try:
    register("Bob", age="30")
except TypeError as e:
    print("TypeError:", e)
s: Stack[int] = Stack([1, 2])
for i in range(3, 6):
    s.push(i)
print(list(s), len(s), s.pop(), s.pop(), s.pop(), bool(s))
try:
    s.pop()
except IndexError as e:
    print("IndexError:", e)
print(isinstance(Square(2), Shape), isinstance(5, Shape), Square(3).area())
m: Movie = {"title": "Up", "year": 2009}
print(m, Movie.__annotations__, cast(int, "5"), Stack[int], Mode, Number)
compose = lambda *fs: functools.reduce(lambda f, g: lambda x: f(g(x)), fs)
print(compose(str, lambda x: x + 1, abs)(-41), functools.partial(int, base=2)("1011"))


@functools.singledispatch
def describe(x):
    return f"something: {x!r}"


@describe.register
def _(x: int):
    return f"number {x}"


@describe.register(list)
def _(x):
    return f"list of {len(x)}"


print(describe(5), describe([1, 2]), describe("a"), describe(True))
