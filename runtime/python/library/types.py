"""Names of the types that Python has no other name for."""

__all__ = ["AsyncGeneratorType", "BuiltinFunctionType", "BuiltinMethodType",
           "CellType", "ClassMethodDescriptorType", "CodeType",
           "CoroutineType", "DynamicClassAttribute", "EllipsisType",
           "FrameType", "FunctionType", "GeneratorType", "GenericAlias",
           "GetSetDescriptorType", "LambdaType", "MappingProxyType",
           "MemberDescriptorType", "MethodDescriptorType", "MethodType",
           "MethodWrapperType", "ModuleType", "NoneType",
           "NotImplementedType", "SimpleNamespace", "TracebackType",
           "UnionType", "WrapperDescriptorType", "get_original_bases",
           "new_class", "prepare_class", "resolve_bases"]

from _lang import (BuiltinFunctionType, CellType, CodeType, EllipsisType,
                   FrameType, FunctionType, GeneratorType, GenericAlias,
                   MethodDescriptorType, MethodType, ModuleType, NoneType,
                   NotImplementedType, PropertyType, TracebackType, UnionType)

BuiltinMethodType = BuiltinFunctionType
LambdaType = FunctionType
ClassMethodDescriptorType = MethodDescriptorType
WrapperDescriptorType = MethodDescriptorType
MethodWrapperType = MethodDescriptorType
MemberDescriptorType = PropertyType
GetSetDescriptorType = PropertyType


class CoroutineType:
    """Lang has no async def yet."""

    def __init__(self):
        raise TypeError("cannot create 'coroutine' instances")


class AsyncGeneratorType:
    """Lang has no async def yet."""

    def __init__(self):
        raise TypeError("cannot create 'async_generator' instances")


class MappingProxyType:
    """What a dict has, but nobody can change it this way."""

    __c_name__ = __qualname__ = "mappingproxy"
    __slots__ = ("_map",)

    def __init__(self, mapping):
        if not hasattr(mapping, "keys"):
            raise TypeError("mappingproxy() argument must be a mapping, not "
                            f"{type(mapping).__name__}")
        self._map = mapping

    def __getitem__(self, key):
        return self._map[key]

    def __len__(self):
        return len(self._map)

    def __iter__(self):
        return iter(self._map)

    def __reversed__(self):
        return reversed(self._map)

    def __contains__(self, key):
        return key in self._map

    def __eq__(self, other):
        if isinstance(other, MappingProxyType):
            other = other._map
        return self._map == other

    def __or__(self, other):
        if isinstance(other, MappingProxyType):
            other = other._map
        return self._map | other

    def __ror__(self, other):
        return other | self._map

    def get(self, key, default=None, /):
        return self._map.get(key, default)

    def keys(self):
        return self._map.keys()

    def values(self):
        return self._map.values()

    def items(self):
        return self._map.items()

    def copy(self):
        return self._map.copy()

    def __repr__(self):
        return f"mappingproxy({self._map!r})"

    def __str__(self):
        return str(self._map)


MappingProxyType.__module__ = "builtins"
MappingProxyType.__name__ = "mappingproxy"


class SimpleNamespace:
    """An object with the attributes that it is given."""

    __c_name__ = "types.SimpleNamespace"

    def __init__(self, mapping_or_iterable=(), /, **kwargs):
        for key, value in dict(mapping_or_iterable).items():
            if not isinstance(key, str):
                raise TypeError("keywords must be strings")
            self.__dict__[key] = value
        self.__dict__.update(kwargs)

    def __eq__(self, other):
        if (isinstance(self, SimpleNamespace)
                and isinstance(other, SimpleNamespace)):
            return self.__dict__ == other.__dict__
        return NotImplemented

    def __repr__(self):
        name = type(self).__name__
        if name == "SimpleNamespace":
            name = "namespace"
        parts = [f"{key}={value!r}" for key, value in self.__dict__.items()]
        return f"{name}({', '.join(parts)})"

    def __replace__(self, /, **kwargs):
        result = type(self)(**self.__dict__)
        result.__dict__.update(kwargs)
        return result


class DynamicClassAttribute:
    """A property that only instances have: the class is asked otherwise."""

    def __init__(self, fget=None, fset=None, fdel=None, doc=None):
        self.fget = fget
        self.fset = fset
        self.fdel = fdel
        self.__doc__ = doc or getattr(fget, "__doc__", None)

    def __get__(self, instance, ownerclass=None):
        if instance is None or self.fget is None:
            raise AttributeError()
        return self.fget(instance)

    def __set__(self, instance, value):
        if self.fset is None:
            raise AttributeError("can't set attribute")
        self.fset(instance, value)

    def __delete__(self, instance):
        if self.fdel is None:
            raise AttributeError("can't delete attribute")
        self.fdel(instance)

    def getter(self, fget):
        return type(self)(fget, self.fset, self.fdel)

    def setter(self, fset):
        return type(self)(self.fget, fset, self.fdel)

    def deleter(self, fdel):
        return type(self)(self.fget, self.fset, fdel)


def resolve_bases(bases):
    found = []
    for base in bases:
        if not isinstance(base, type) and hasattr(base, "__mro_entries__"):
            found.extend(base.__mro_entries__(bases))
        elif isinstance(base, GenericAlias):
            found.append(base.__origin__)
        else:
            found.append(base)
    return tuple(found)


def prepare_class(name, bases=(), kwds=None):
    kwds = dict(kwds or {})
    if "metaclass" in kwds:
        meta = kwds.pop("metaclass")
    else:
        meta = type(bases[0]) if bases else type
    if isinstance(meta, type):
        for base in bases:
            if issubclass(type(base), meta):
                meta = type(base)
    if hasattr(meta, "__prepare__"):
        return meta, meta.__prepare__(name, bases, **kwds), kwds
    return meta, {}, kwds


def new_class(name, bases=(), kwds=None, exec_body=None):
    resolved = resolve_bases(bases)
    meta, ns, kwds = prepare_class(name, resolved, kwds)
    if exec_body is not None:
        exec_body(ns)
    ns.setdefault("__module__", "types")
    if resolved != tuple(bases):
        ns["__orig_bases__"] = bases
    return meta(name, resolved, ns, **kwds)


def get_original_bases(cls, /):
    if not isinstance(cls, type):
        raise TypeError("Expected an instance of type, not "
                        f"{type(cls).__name__!r}")
    return cls.__dict__.get("__orig_bases__", cls.__bases__)
