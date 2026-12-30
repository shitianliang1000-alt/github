"""Classes that say what others must have: ABC and abstractmethod."""


def abstractmethod(funcobj):
    funcobj.__isabstractmethod__ = True
    return funcobj


class abstractclassmethod(classmethod):
    __isabstractmethod__ = True


class abstractstaticmethod(staticmethod):
    __isabstractmethod__ = True


class abstractproperty(property):
    __isabstractmethod__ = True


class ABCMeta(type):
    def __new__(mcls, name, bases, namespace, /, **kwargs):
        cls = super().__new__(mcls, name, bases, namespace, **kwargs)
        cls.__abstractmethods__ = _abstract(cls, namespace)
        cls._abc_kinds = []
        return cls

    def register(cls, subclass):
        if not isinstance(subclass, type):
            raise TypeError("Can only register classes")
        cls._abc_kinds.append(subclass)
        return subclass

    def __instancecheck__(cls, instance):
        kind = instance.__class__
        if cls.__subclasscheck__(kind):
            return True
        own = type(instance)
        return own is not kind and cls.__subclasscheck__(own)

    def __subclasscheck__(cls, subclass):
        if not isinstance(subclass, type):
            raise TypeError("issubclass() arg 1 must be a class")
        answer = cls.__subclasshook__(subclass)
        if answer is not NotImplemented:
            return answer
        mro = subclass.__mro__
        if cls in mro:
            return True
        for kind in cls._abc_kinds:
            if kind in mro or issubclass(subclass, kind):
                return True
        for kind in cls.__subclasses__():
            if issubclass(subclass, kind):
                return True
        return False


def _is_abstract(value):
    if getattr(value, "__isabstractmethod__", False):
        return True
    if isinstance(value, property):
        return any(getattr(f, "__isabstractmethod__", False)
                   for f in (value.fget, value.fset, value.fdel))
    return getattr(getattr(value, "__func__", None),
                   "__isabstractmethod__", False)


def _abstract(cls, namespace):
    found = {name for name, value in namespace.items() if _is_abstract(value)}
    for base in cls.__bases__:
        for name in getattr(base, "__abstractmethods__", ()):
            if _is_abstract(getattr(cls, name, None)):
                found.add(name)
    return frozenset(found)


def update_abstractmethods(cls):
    if hasattr(cls, "__abstractmethods__"):
        found = {name for name, value in cls.__dict__.items()
                 if _is_abstract(value)}
        for base in cls.__bases__:
            for name in getattr(base, "__abstractmethods__", ()):
                if _is_abstract(getattr(cls, name, None)):
                    found.add(name)
        cls.__abstractmethods__ = frozenset(found)
    return cls


class ABC(metaclass=ABCMeta):
    __slots__ = ()
