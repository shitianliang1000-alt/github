"""References that do not keep an object alive. Osumium gives memory back when
it needs some, so with Osumium these references keep it."""

from types import GenericAlias as _GenericAlias


class ReferenceType:
    __class_getitem__ = classmethod(_GenericAlias)

    def __init__(self, object, callback=None, /):
        if object is None or isinstance(object, (int, str, float, tuple, list,
                                                 dict, bytes)) and \
                type(object).__module__ == "builtins":
            raise TypeError("cannot create weak reference to "
                            f"'{type(object).__name__}' object")
        self._object = object
        self.__callback__ = callback

    def __call__(self):
        return self._object

    def __eq__(self, other):
        if not isinstance(other, ReferenceType):
            return NotImplemented
        return self._object == other._object

    def __hash__(self):
        return hash(self._object)

    def __repr__(self):
        x = self._object
        return f"<weakref at {id(self):#x}; to '{type(x).__name__}' at " \
            f"{id(x):#x}>"


ref = ReferenceType


class WeakMethod(ref):
    pass


def proxy(object, callback=None, /):
    return object


def getweakrefcount(object, /):
    return 0


def getweakrefs(object, /):
    return []


class WeakValueDictionary(dict):
    def __repr__(self):
        return f"<{type(self).__name__} at {id(self):#x}>"

    def valuerefs(self):
        return [ref(x) for x in self.values()]


class WeakKeyDictionary(dict):
    def __repr__(self):
        return f"<{type(self).__name__} at {id(self):#x}>"

    def keyrefs(self):
        return [ref(x) for x in self]


class WeakSet(set):
    pass


class finalize:
    """Calls a function at the end of the program at the latest."""
    atexit = True

    def __init__(self, obj, func, /, *args, **kwargs):
        import atexit
        self._what = obj, func, args, kwargs
        atexit.register(self._at_end)

    def _at_end(self):
        if self.atexit:
            self()

    def __call__(self, _=None):
        if self._what:
            obj, func, args, kwargs = self._what
            self._what = None
            return func(*args, **kwargs)

    def detach(self):
        what, self._what = self._what, None
        return what

    def peek(self):
        return self._what

    @property
    def alive(self):
        return self._what is not None
