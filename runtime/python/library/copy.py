"""Copies of values: copy (what is in them stays the same) and deepcopy."""

__all__ = ["Error", "copy", "deepcopy", "replace"]


class Error(Exception):
    pass


error = Error

_SAME = (int, float, bool, complex, str, bytes, tuple, frozenset, type, range,
         slice, type(None), type(Ellipsis), type(NotImplemented),
         type(lambda: 0), type(len), property)


def _made_from(x):
    for kind in (dict, list, set, bytearray, str, int, float, tuple,
                 frozenset, bytes):
        if isinstance(x, kind):
            return kind
    return None


# A new object of the class of x, without its attributes.
def _empty(x, change):
    cls = type(x)
    kind = _made_from(x)
    if kind is None:
        return object.__new__(cls)
    if kind in (dict, list, set, bytearray):
        return kind.__new__(cls)
    return kind.__new__(cls, change(kind(x)))


def _attributes(x):
    found = dict(getattr(x, "__dict__", {}))
    for cls in type(x).__mro__:
        names = cls.__dict__.get("__slots__", ())
        for name in (names,) if isinstance(names, str) else names:
            if name in ("__dict__", "__weakref__"):
                continue
            if name.startswith("__") and not name.endswith("__"):
                name = "_" + cls.__name__.lstrip("_") + name
            if hasattr(x, name):
                found[name] = getattr(x, name)
    return found


def _with_attributes(y, x, state):
    if hasattr(x, "__getstate__") and "__getstate__" in dir(type(x)) \
            and type(x).__getstate__ is not getattr(object, "__getstate__",
                                                    None):
        state = x.__getstate__()
    if hasattr(y, "__setstate__"):
        y.__setstate__(state)
    else:
        for name, value in state.items():
            object.__setattr__(y, name, value)


def _cannot(x):
    return TypeError(f"cannot pickle '{type(x).__name__}' object")


def copy(x):
    cls = type(x)
    if cls in _SAME:
        return x
    if cls in (list, dict, set, bytearray):
        return x.copy()
    if isinstance(x, type):
        return x
    if hasattr(cls, "__copy__"):
        return x.__copy__()
    if not hasattr(x, "__dict__") and not hasattr(cls, "__slots__"):
        raise _cannot(x)
    y = _empty(x, lambda value: value)
    _with_attributes(y, x, _attributes(x))
    if isinstance(x, dict):
        dict.update(y, x)
    elif isinstance(x, list):
        list.extend(y, x)
    elif isinstance(x, set):
        set.update(y, x)
    return y


def deepcopy(x, memo=None, _nil=[]):
    if memo is None:
        memo = {}
    if id(x) in memo:
        return memo[id(x)]
    cls = type(x)
    if cls in _SAME and cls not in (tuple, frozenset) or isinstance(x, type):
        return x
    if cls is list:
        y = memo[id(x)] = []
        for item in x:
            y.append(deepcopy(item, memo))
    elif cls is dict:
        y = memo[id(x)] = {}
        for key, value in x.items():
            y[deepcopy(key, memo)] = deepcopy(value, memo)
    elif cls is tuple or cls is frozenset:
        items = [deepcopy(item, memo) for item in x]
        if id(x) in memo:
            return memo[id(x)]
        if all(a is b for a, b in zip(items, x)):
            y = x
        else:
            y = cls(items)
    elif cls is set or cls is bytearray:
        y = cls(x)
    elif cls is type(copy.__get__(0)):
        y = x.__func__.__get__(deepcopy(x.__self__, memo))
    elif hasattr(cls, "__deepcopy__"):
        y = x.__deepcopy__(memo)
    elif not hasattr(x, "__dict__") and not hasattr(cls, "__slots__"):
        raise _cannot(x)
    else:
        y = _empty(x, lambda value: deepcopy(value, memo))
        memo[id(x)] = y
        _with_attributes(y, x, deepcopy(_attributes(x), memo))
        if isinstance(x, dict):
            for key, value in dict.items(x):
                dict.__setitem__(y, deepcopy(key, memo), deepcopy(value, memo))
        elif isinstance(x, list):
            for item in list.__iter__(x):
                list.append(y, deepcopy(item, memo))
        elif isinstance(x, set):
            set.update(y, x)
    memo[id(x)] = y
    return y


def replace(obj, /, **changes):
    func = getattr(type(obj), "__replace__", None)
    if func is None:
        raise TypeError("replace() does not support "
                        f"{type(obj).__name__} objects")
    return func(obj, **changes)
