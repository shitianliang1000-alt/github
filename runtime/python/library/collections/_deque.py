"""deque."""

import sys


# Two lists hold the items: those of `_front` backwards, so that both ends are
# quick.
class deque:
    __module__ = "collections"

    def __init__(self, iterable=(), maxlen=None):
        if maxlen is not None:
            if not isinstance(maxlen, int):
                raise TypeError("an integer is required")
            if maxlen < 0:
                raise ValueError("maxlen must be non-negative")
        self._maxlen = maxlen
        self._front = []
        self._back = []
        self._changes = 0
        self.extend(iterable)

    @property
    def maxlen(self):
        return self._maxlen

    @maxlen.setter
    def maxlen(self, value):
        raise AttributeError(
            "attribute 'maxlen' of 'collections.deque' objects is not writable")

    def append(self, x, /):
        self._changes += 1
        self._back.append(x)
        if self._maxlen is not None and len(self) > self._maxlen:
            self.popleft()

    def appendleft(self, x, /):
        self._changes += 1
        self._front.append(x)
        if self._maxlen is not None and len(self) > self._maxlen:
            self.pop()

    def extend(self, iterable, /):
        if iterable is self:
            iterable = list(iterable)
        if self._maxlen is None:
            self._changes += 1
            self._back.extend(iterable)
        else:
            for x in iterable:
                self.append(x)

    def extendleft(self, iterable, /):
        if iterable is self:
            iterable = list(iterable)
        for x in iterable:
            self.appendleft(x)

    def pop(self):
        self._changes += 1
        if not self._back:
            if not self._front:
                raise IndexError("pop from an empty deque")
            half = (len(self._front) + 1) // 2
            self._back = self._front[:half][::-1]
            del self._front[:half]
        return self._back.pop()

    def popleft(self):
        self._changes += 1
        if not self._front:
            if not self._back:
                raise IndexError("pop from an empty deque")
            half = (len(self._back) + 1) // 2
            self._front = self._back[:half][::-1]
            del self._back[:half]
        return self._front.pop()

    def clear(self):
        self._changes += 1
        self._front = []
        self._back = []

    def copy(self):
        return self.__class__(self, self._maxlen)

    __copy__ = copy

    def _all(self):
        return self._front[::-1] + self._back

    def _become(self, items):
        self._changes += 1
        self._front = []
        self._back = items

    def count(self, x, /):
        return self._all().count(x)

    def index(self, x, start=0, stop=sys.maxsize, /):
        try:
            return self._all().index(x, start, stop)
        except ValueError:
            pass
        raise ValueError(f"{x!r} is not in deque")

    def insert(self, i, x, /):
        if self._maxlen is not None and len(self) >= self._maxlen:
            raise IndexError("deque already at its maximum size")
        items = self._all()
        items.insert(i, x)
        self._become(items)

    def remove(self, value, /):
        items = self._all()
        try:
            items.remove(value)
        except ValueError:
            items = None
        if items is None:
            raise ValueError(f"{value!r} is not in deque")
        self._become(items)

    def reverse(self):
        self._become(self._all()[::-1])

    def rotate(self, n=1, /):
        size = len(self)
        if size > 1:
            n %= size
            if n:
                items = self._all()
                self._become(items[-n:] + items[:-n])

    def __len__(self):
        return len(self._front) + len(self._back)

    def _place(self, i):
        size = len(self)
        if i < 0:
            i += size
        if not 0 <= i < size:
            raise IndexError("deque index out of range")
        return i - len(self._front)

    def __getitem__(self, i):
        if not hasattr(i, "__index__"):
            raise TypeError(
                f"sequence index must be integer, not '{type(i).__name__}'")
        i = self._place(i.__index__())
        return self._back[i] if i >= 0 else self._front[~(i + len(self._front))]

    def __setitem__(self, i, value):
        i = self._place(i.__index__())
        if i >= 0:
            self._back[i] = value
        else:
            self._front[~(i + len(self._front))] = value

    def __delitem__(self, i):
        i = self._place(i.__index__()) + len(self._front)
        items = self._all()
        del items[i]
        self._become(items)

    def __iter__(self):
        changes = self._changes
        for items in (self._front[::-1], self._back):
            for x in items:
                yield x
                if self._changes != changes:
                    raise RuntimeError("deque mutated during iteration")

    def __reversed__(self):
        return iter(self._all()[::-1])

    def __contains__(self, x):
        return x in self._front or x in self._back

    def __repr__(self):
        shown = f"{self.__class__.__name__}({self._all()!r}"
        if self._maxlen is not None:
            shown += f", maxlen={self._maxlen}"
        return shown + ")"

    def __eq__(self, other):
        if not isinstance(other, deque):
            return NotImplemented
        return self._all() == other._all()

    def __lt__(self, other):
        if not isinstance(other, deque):
            return NotImplemented
        return self._all() < other._all()

    def __le__(self, other):
        if not isinstance(other, deque):
            return NotImplemented
        return self._all() <= other._all()

    def __gt__(self, other):
        if not isinstance(other, deque):
            return NotImplemented
        return self._all() > other._all()

    def __ge__(self, other):
        if not isinstance(other, deque):
            return NotImplemented
        return self._all() >= other._all()

    __hash__ = None

    def __add__(self, other):
        if not isinstance(other, deque):
            raise TypeError("can only concatenate deque (not "
                            f"\"{type(other).__name__}\") to deque")
        new = self.copy()
        new.extend(other)
        return new

    def __iadd__(self, other):
        self.extend(other)
        return self

    def __mul__(self, n):
        return self.__class__(self._all() * n, self._maxlen)

    __rmul__ = __mul__

    def __imul__(self, n):
        self._become((self * n)._all())
        return self
