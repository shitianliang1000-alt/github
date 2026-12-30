"""Pieces to build loops from: chain, groupby, product …"""

__all__ = [
    "accumulate", "batched", "chain", "combinations",
    "combinations_with_replacement", "compress", "count", "cycle",
    "dropwhile", "filterfalse", "groupby", "islice", "pairwise",
    "permutations", "product", "repeat", "starmap", "takewhile", "tee",
    "zip_longest",
]


# Each of these is a class, as in Python, that goes through a generator.
class _Steps:
    def __iter__(self):
        return self

    def __next__(self):
        return next(self._steps)


class count(_Steps):
    def __init__(self, start=0, step=1):
        if not (hasattr(start, "__add__") and hasattr(step, "__add__")) or \
                isinstance(start, (str, list, tuple)):
            raise TypeError("a number is required")
        self._now = start
        self._step = step

    def __next__(self):
        now = self._now
        self._now = now + self._step
        return now

    def __repr__(self):
        if self._step == 1 and isinstance(self._step, int):
            return f"count({self._now!r})"
        return f"count({self._now!r}, {self._step!r})"


class cycle(_Steps):
    def __init__(self, iterable, /):
        self._steps = self._go(iter(iterable))

    def _go(self, items):
        saved = []
        for x in items:
            yield x
            saved.append(x)
        while saved:
            yield from saved


class repeat(_Steps):
    def __init__(self, object, times=None):
        self._object = object
        self._times = None if times is None else max(times.__index__(), 0)

    def __next__(self):
        if self._times is not None:
            if self._times == 0:
                raise StopIteration
            self._times -= 1
        return self._object

    def __length_hint__(self):
        if self._times is None:
            raise TypeError("len() of unsized object")
        return self._times

    def __repr__(self):
        if self._times is None:
            return f"repeat({self._object!r})"
        return f"repeat({self._object!r}, {self._times})"


class accumulate(_Steps):
    def __init__(self, iterable, func=None, *, initial=None):
        self._steps = self._go(iter(iterable), func, initial)

    def _go(self, items, func, total):
        if total is None:
            for total in items:
                break
            else:
                return
        yield total
        if func is None:
            for x in items:
                total = total + x
                yield total
        else:
            for x in items:
                total = func(total, x)
                yield total


class batched(_Steps):
    def __init__(self, iterable, n, *, strict=False):
        if n < 1:
            raise ValueError("n must be at least one")
        self._steps = self._go(iter(iterable), n, strict)

    def _go(self, items, n, strict):
        while batch := tuple(islice(items, n)):
            if strict and len(batch) != n:
                raise ValueError("batched(): incomplete batch")
            yield batch


class chain(_Steps):
    def __init__(self, *iterables):
        self._steps = self._go(iterables)

    def _go(self, iterables):
        for one in iterables:
            yield from one

    @classmethod
    def from_iterable(cls, iterable, /):
        new = cls()
        new._steps = new._go(iter(iterable))
        return new


class compress(_Steps):
    def __init__(self, data, selectors):
        self._steps = self._go(zip(data, selectors))

    def _go(self, pairs):
        for x, wanted in pairs:
            if wanted:
                yield x


class dropwhile(_Steps):
    def __init__(self, predicate, iterable, /):
        self._steps = self._go(predicate, iter(iterable))

    def _go(self, predicate, items):
        for x in items:
            if not predicate(x):
                yield x
                break
        yield from items


class takewhile(_Steps):
    def __init__(self, predicate, iterable, /):
        self._steps = self._go(predicate, iter(iterable))

    def _go(self, predicate, items):
        for x in items:
            if not predicate(x):
                return
            yield x


class filterfalse(_Steps):
    def __init__(self, function, iterable, /):
        self._steps = self._go(function, iter(iterable))

    def _go(self, function, items):
        for x in items:
            if not (x if function is None else function(x)):
                yield x


class starmap(_Steps):
    def __init__(self, function, iterable, /):
        self._steps = self._go(function, iter(iterable))

    def _go(self, function, items):
        for args in items:
            yield function(*args)


class pairwise(_Steps):
    def __init__(self, iterable, /):
        self._steps = self._go(iter(iterable))

    def _go(self, items):
        for a in items:
            break
        else:
            return
        for b in items:
            yield a, b
            a = b


class islice(_Steps):
    def __init__(self, iterable, /, *args):
        if not args or len(args) > 3:
            most = "expected at least 2" if not args else "expected at most 4"
            raise TypeError(f"islice {most} arguments, got {len(args) + 1}")
        if len(args) == 1:
            start, stop, step = 0, args[0], 1
            self._check(stop, "Stop argument for islice() must be None or an "
                        "integer: 0 <= x <= sys.maxsize.")
        else:
            start, stop, step = (args + (None,))[:3]
            text = ("Indices for islice() must be None or an integer: "
                    "0 <= x <= sys.maxsize.")
            self._check(start, text)
            self._check(stop, text)
            start = 0 if start is None else start
            step = 1 if step is None else step
            if not isinstance(step, int) or step < 1:
                raise ValueError(
                    "Step for islice() must be a positive integer or None.")
        self._steps = self._go(iter(iterable), start, stop, step)

    def _check(self, n, text):
        if n is not None and (not hasattr(n, "__index__") or n < 0):
            raise ValueError(text)

    def _go(self, items, start, stop, step):
        at = 0
        while stop is None or at < stop:
            if stop is not None and start >= stop:
                # What is before the end is taken all the same.
                while at < stop:
                    for x in items:
                        break
                    else:
                        return
                    at += 1
                return
            for x in items:
                break
            else:
                return
            if at == start:
                yield x
                start += step
            at += 1


class groupby(_Steps):
    def __init__(self, iterable, key=None):
        self._items = iter(iterable)
        self._key = key
        self._is_open = False
        self._group = None

    # Goes to the next item. Returns whether there is one.
    def _go_on(self):
        for x in self._items:
            self._item = x
            self._now = x if self._key is None else self._key(x)
            self._is_open = True
            return True
        self._is_open = False
        return False

    def __next__(self):
        if self._group is None:
            found = self._go_on()
        else:
            old = self._last
            found = self._is_open
            while found and self._now == old:
                found = self._go_on()
        self._group = group = object()
        if not found:
            raise StopIteration
        self._last = self._now
        return self._now, self._members(group, self._now)

    def _members(self, group, key):
        while self._group is group and self._is_open and self._now == key:
            yield self._item
            if self._group is not group:
                return
            self._go_on()


class zip_longest(_Steps):
    def __init__(self, *iterables, fillvalue=None):
        self._steps = self._go([iter(one) for one in iterables], fillvalue)

    def _go(self, all, fill):
        open = len(all)
        if not open:
            return
        nothing = object()
        while True:
            row = []
            for i, items in enumerate(all):
                x = fill if items is None else next(items, nothing)
                if x is nothing:
                    all[i] = None
                    open -= 1
                    if not open:
                        return
                    x = fill
                row.append(x)
            yield tuple(row)


class product(_Steps):
    def __init__(self, *iterables, repeat=1):
        if repeat < 0:
            raise ValueError("repeat argument cannot be negative")
        self._steps = self._go([tuple(one) for one in iterables] * repeat)

    def _go(self, pools):
        if not all(pools):
            return
        n = len(pools)
        places = [0] * n
        row = [pool[0] for pool in pools]
        while True:
            yield tuple(row)
            i = n - 1
            while i >= 0:
                places[i] += 1
                if places[i] < len(pools[i]):
                    row[i] = pools[i][places[i]]
                    break
                places[i] = 0
                row[i] = pools[i][0]
                i -= 1
            else:
                return


class permutations(_Steps):
    def __init__(self, iterable, r=None):
        pool = tuple(iterable)
        if r is None:
            r = len(pool)
        elif not isinstance(r, int):
            raise TypeError("Expected int as r")
        elif r < 0:
            raise ValueError("r must be non-negative")
        self._steps = self._go(pool, r)

    def _go(self, pool, r):
        n = len(pool)
        if r > n:
            return
        order = list(range(n))
        left = list(range(n, n - r, -1))
        yield tuple([pool[i] for i in order[:r]])
        while n:
            for i in reversed(range(r)):
                left[i] -= 1
                if left[i] == 0:
                    order[i:] = order[i + 1:] + order[i:i + 1]
                    left[i] = n - i
                else:
                    j = n - left[i]
                    order[i], order[j] = order[j], order[i]
                    yield tuple([pool[i] for i in order[:r]])
                    break
            else:
                return


class combinations(_Steps):
    def __init__(self, iterable, r):
        if r < 0:
            raise ValueError("r must be non-negative")
        self._steps = self._go(tuple(iterable), r)

    def _go(self, pool, r):
        n = len(pool)
        if r > n:
            return
        order = list(range(r))
        yield tuple([pool[i] for i in order])
        while True:
            i = r - 1
            while i >= 0 and order[i] == i + n - r:
                i -= 1
            if i < 0:
                return
            order[i] += 1
            for j in range(i + 1, r):
                order[j] = order[j - 1] + 1
            yield tuple([pool[i] for i in order])


class combinations_with_replacement(_Steps):
    def __init__(self, iterable, r):
        if r < 0:
            raise ValueError("r must be non-negative")
        self._steps = self._go(tuple(iterable), r)

    def _go(self, pool, r):
        n = len(pool)
        if not n and r:
            return
        order = [0] * r
        yield tuple([pool[i] for i in order])
        while True:
            i = r - 1
            while i >= 0 and order[i] == n - 1:
                i -= 1
            if i < 0:
                return
            order[i:] = [order[i] + 1] * (r - i)
            yield tuple([pool[i] for i in order])


# The items that one of the copies has seen wait for the others in a chain
# of [item, next].
class _tee(_Steps):
    def __init__(self, items, link):
        self._items = items
        self._link = link

    def __next__(self):
        link = self._link
        if not link:
            link += [next(self._items), []]
        value, self._link = link
        return value

    def __copy__(self):
        return _tee(self._items, self._link)


def tee(iterable, n=2, /):
    if n < 0:
        raise ValueError("n must be >= 0")
    if not isinstance(iterable, _tee):
        iterable = _tee(iter(iterable), [])
    return tuple([iterable.__copy__() for i in range(n)])
