"""A list whose first item is always the smallest."""

__all__ = ["heappush", "heappop", "heapify", "heapreplace", "merge",
           "nlargest", "nsmallest", "heappushpop"]


# Moves the item at i towards the front until the one before it is not larger.
def _rise(heap, first, i):
    x = heap[i]
    while i > first:
        above = (i - 1) >> 1
        y = heap[above]
        if not x < y:
            break
        heap[i] = y
        i = above
    heap[i] = x


# Moves the item at i down to where it belongs: first all the way along the
# smaller ones, and then back.
def _sink(heap, i):
    n = len(heap)
    first = i
    x = heap[i]
    below = 2 * i + 1
    while below < n:
        if below + 1 < n and not heap[below] < heap[below + 1]:
            below += 1
        heap[i] = heap[below]
        i = below
        below = 2 * i + 1
    heap[i] = x
    _rise(heap, first, i)


def _check(name, heap):
    if not isinstance(heap, list):
        raise TypeError(f"{name}() argument{'' if name[4:] == 'ify' else ' 1'}"
                        f" must be list, not {type(heap).__name__}")


def heappush(heap, item, /):
    _check("heappush", heap)
    heap.append(item)
    _rise(heap, 0, len(heap) - 1)


def heappop(heap, /):
    _check("heappop", heap)
    if not heap:
        raise IndexError("index out of range")
    last = heap.pop()
    if not heap:
        return last
    x = heap[0]
    heap[0] = last
    _sink(heap, 0)
    return x


def heapreplace(heap, item, /):
    _check("heapreplace", heap)
    if not heap:
        raise IndexError("index out of range")
    x = heap[0]
    heap[0] = item
    _sink(heap, 0)
    return x


def heappushpop(heap, item, /):
    _check("heappushpop", heap)
    if heap and heap[0] < item:
        item, heap[0] = heap[0], item
        _sink(heap, 0)
    return item


def heapify(heap, /):
    _check("heapify", heap)
    for i in reversed(range(len(heap) // 2)):
        _sink(heap, i)


def merge(*iterables, key=None, reverse=False):
    def rank(x):
        return x if key is None else key(x)

    rows = []
    for it in map(iter, iterables):
        for x in it:
            rows.append([rank(x), x, it])
            break
    while rows:
        best = 0
        for i in range(1, len(rows)):
            if (rows[best][0] < rows[i][0] if reverse
                    else rows[i][0] < rows[best][0]):
                best = i
        row = rows[best]
        yield row[1]
        for x in row[2]:
            row[:2] = rank(x), x
            break
        else:
            del rows[best]


def nsmallest(n, iterable, key=None):
    return sorted(iterable, key=key)[:max(n, 0)]


def nlargest(n, iterable, key=None):
    return sorted(iterable, key=key, reverse=True)[:max(n, 0)]
