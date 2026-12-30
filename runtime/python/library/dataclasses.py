"""Classes that mostly hold data: their methods are made from the names and
types that they list."""

import copy as _copy
import sys
from _osumium import data_init, values_of
from types import GenericAlias, MappingProxyType

__all__ = ["dataclass", "field", "Field", "FrozenInstanceError", "InitVar",
           "KW_ONLY", "MISSING", "fields", "asdict", "astuple",
           "make_dataclass", "replace", "is_dataclass"]


class FrozenInstanceError(AttributeError):
    pass


class _MISSING_TYPE:
    pass


MISSING = _MISSING_TYPE()


class _HAS_DEFAULT_FACTORY_CLASS:
    def __repr__(self):
        return "<factory>"


_MADE = _HAS_DEFAULT_FACTORY_CLASS()


class _KW_ONLY_TYPE:
    pass


KW_ONLY = _KW_ONLY_TYPE()


class _Kind:
    def __init__(self, name):
        self.name = name

    def __repr__(self):
        return self.name


_FIELD = _Kind("_FIELD")
_CLASSVAR = _Kind("_FIELD_CLASSVAR")
_INITVAR = _Kind("_FIELD_INITVAR")


class InitVar:
    """A parameter of __init__ that only __post_init__ gets."""

    __slots__ = ("type",)

    def __init__(self, type):
        self.type = type

    def __repr__(self):
        name = self.type.__name__ if isinstance(self.type, type) \
            else repr(self.type)
        return f"dataclasses.InitVar[{name}]"

    def __class_getitem__(cls, type):
        return InitVar(type)


class Field:
    __slots__ = ("name", "type", "default", "default_factory", "repr", "hash",
                 "init", "compare", "metadata", "kw_only", "_field_type")

    def __init__(self, default, default_factory, init, repr, hash, compare,
                 metadata, kw_only):
        self.name = None
        self.type = None
        self.default = default
        self.default_factory = default_factory
        self.init = init
        self.repr = repr
        self.hash = hash
        self.compare = compare
        self.metadata = MappingProxyType({} if metadata is None else metadata)
        self.kw_only = kw_only
        self._field_type = None

    def __repr__(self):
        return (f"Field(name={self.name!r},type={self.type!r},"
                f"default={self.default!r},"
                f"default_factory={self.default_factory!r},"
                f"init={self.init!r},repr={self.repr!r},hash={self.hash!r},"
                f"compare={self.compare!r},metadata={self.metadata!r},"
                f"kw_only={self.kw_only!r},_field_type={self._field_type!r})")

    def __set_name__(self, owner, name):
        tell = getattr(type(self.default), "__set_name__", None)
        if tell:
            tell(self.default, owner, name)

    __class_getitem__ = classmethod(GenericAlias)


class _DataclassParams:
    __slots__ = ("init", "repr", "eq", "order", "unsafe_hash", "frozen",
                 "match_args", "kw_only", "slots", "weakref_slot")

    def __init__(self, init, repr, eq, order, unsafe_hash, frozen, match_args,
                 kw_only, slots, weakref_slot):
        self.init = init
        self.repr = repr
        self.eq = eq
        self.order = order
        self.unsafe_hash = unsafe_hash
        self.frozen = frozen
        self.match_args = match_args
        self.kw_only = kw_only
        self.slots = slots
        self.weakref_slot = weakref_slot

    def __repr__(self):
        values = values_of(self, self.__slots__)
        return "_DataclassParams(" + ",".join(
            [f"{name}={x!r}" for name, x in zip(self.__slots__, values)]) + ")"


def field(*, default=MISSING, default_factory=MISSING, init=True, repr=True,
          hash=None, compare=True, metadata=None, kw_only=MISSING):
    if default is not MISSING and default_factory is not MISSING:
        raise ValueError("cannot specify both default and default_factory")
    return Field(default, default_factory, init, repr, hash, compare, metadata,
                 kw_only)


# ---------------------------------------------------------------- the fields of a class

# Whether a type stands for this name of a module, also when it is only
# written down: "typing.ClassVar[int]".
def _is_named(kind, module, name):
    if isinstance(kind, str):
        word = kind.partition("[")[0].strip()
        return word == name or word.endswith("." + name)
    kind = getattr(kind, "__origin__", kind)
    return (getattr(kind, "_name", None) == name
            and type(kind).__module__ == module)


def _find_field(cls, name, kind, kw_only):
    default = getattr(cls, name, MISSING)
    if isinstance(default, Field):
        f = default
    else:
        if name in cls.__dict__.get("__slots__", ()):
            # What the class has is only the place for it.
            default = MISSING
        f = field(default=default)
    f.name = name
    f.type = kind
    f._field_type = _FIELD
    if _is_named(kind, "typing", "ClassVar"):
        f._field_type = _CLASSVAR
    elif kind is InitVar or type(kind) is InitVar \
            or isinstance(kind, str) and _is_named(kind, "", "InitVar"):
        f._field_type = _INITVAR
    if f._field_type is not _FIELD and f.default_factory is not MISSING:
        raise TypeError(f"field {name} cannot have a default factory")
    if f._field_type is _CLASSVAR:
        if f.kw_only is not MISSING:
            raise TypeError(f"field {name} is a ClassVar but specifies "
                            "kw_only")
    elif f.kw_only is MISSING:
        f.kw_only = kw_only
    if f._field_type is _FIELD and f.default is not MISSING \
            and f.default.__class__.__hash__ is None:
        raise ValueError(f"mutable default {f.default.__class__} for field "
                         f"{name} is not allowed: use default_factory")
    return f


def _find_fields(cls, kw_only):
    found = {}
    frozen = []
    for base in reversed(cls.__mro__[1:]):
        others = base.__dict__.get("__dataclass_fields__")
        if others is not None:
            for f in others.values():
                found[f.name] = f
            frozen.append(base.__dataclass_params__.frozen)
    own = []
    seen = False
    for name, kind in cls.__dict__.get("__annotations__", {}).items():
        if kind is KW_ONLY or isinstance(kind, str) \
                and _is_named(kind, "", "KW_ONLY"):
            if seen:
                raise TypeError(f"{name!r} is KW_ONLY, but KW_ONLY has "
                                "already been specified")
            seen = kw_only = True
        else:
            own.append(_find_field(cls, name, kind, kw_only))
    for f in own:
        found[f.name] = f
        if isinstance(cls.__dict__.get(f.name), Field):
            if f.default is MISSING:
                delattr(cls, f.name)
            else:
                setattr(cls, f.name, f.default)
    for name, value in cls.__dict__.items():
        if isinstance(value, Field) \
                and name not in cls.__dict__.get("__annotations__", ()):
            raise TypeError(f"{name!r} is a field but has no type annotation")
    return found, frozen


# ---------------------------------------------------------------- the methods

def _make_init(cls, found, frozen):
    taken = [f for f in found if f.init and f._field_type is not _CLASSVAR]
    plain = [f for f in taken if not f.kw_only]
    named = [f for f in taken if f.kw_only]
    given = []
    before = None
    for f in plain:
        if f.default is not MISSING:
            given.append(f.default)
        elif f.default_factory is not MISSING:
            given.append(_MADE)
        elif given:
            raise TypeError(f"non-default argument {f.name!r} follows "
                            f"default argument {before!r}")
        else:
            continue
        before = f.name
    more = tuple([_MADE if f.default_factory is not MISSING else f.default
                  for f in named])
    places = {f.name: i + 1 for i, f in enumerate(plain + named)}
    fields = tuple([
        (f.name, places.get(f.name, -1),
         None if f.default_factory is MISSING else f.default_factory)
        for f in found if f._field_type is _FIELD
        and (f.init or f.default_factory is not MISSING)])
    after = None
    if hasattr(cls, "__post_init__"):
        after = tuple([places[f.name] for f in found
                       if f._field_type is _INITVAR])
    init = data_init(
        ("__init__", cls.__qualname__ + ".__init__", cls.__module__),
        ("self", *places), len(plain) + 1, tuple(given), more, MISSING,
        fields, after, frozen, _MADE)
    init.__annotations__ = types = {f.name: f.type for f in plain + named}
    types["return"] = None
    return init


def _named(cls, function, name):
    function.__name__ = name
    function.__qualname__ = f"{cls.__qualname__}.{name}"
    return function


def _make_repr(names):
    running = set()

    def method(self):
        key = id(self)
        if key in running:
            return "..."
        running.add(key)
        try:
            parts = [f"{name}={x!r}"
                     for name, x in zip(names, values_of(self, names))]
        finally:
            running.discard(key)
        return f"{self.__class__.__qualname__}({', '.join(parts)})"

    return method


def _make_eq(names):
    def method(self, other):
        if self is other:
            return True
        if other.__class__ is not self.__class__:
            return NotImplemented
        for a, b in zip(values_of(self, names), values_of(other, names)):
            if not a == b:
                return False
        return True

    return method


def _add_order(cls, names):
    def lt(self, other):
        if other.__class__ is self.__class__:
            return values_of(self, names) < values_of(other, names)
        return NotImplemented

    def le(self, other):
        if other.__class__ is self.__class__:
            return values_of(self, names) <= values_of(other, names)
        return NotImplemented

    def gt(self, other):
        if other.__class__ is self.__class__:
            return values_of(self, names) > values_of(other, names)
        return NotImplemented

    def ge(self, other):
        if other.__class__ is self.__class__:
            return values_of(self, names) >= values_of(other, names)
        return NotImplemented

    for name, method in (("__lt__", lt), ("__le__", le), ("__gt__", gt),
                         ("__ge__", ge)):
        if name in cls.__dict__:
            raise TypeError(f"Cannot overwrite attribute {name} in class "
                            f"{cls.__name__} Consider using "
                            "functools.total_ordering")
        setattr(cls, name, _named(cls, method, name))


def _add_frozen(cls, names):
    def set_it(self, name, value):
        if type(self) is cls or name in names:
            raise FrozenInstanceError(f"cannot assign to field {name!r}")
        super(cls, self).__setattr__(name, value)

    def delete_it(self, name):
        if type(self) is cls or name in names:
            raise FrozenInstanceError(f"cannot delete field {name!r}")
        super(cls, self).__delattr__(name)

    for name, method in (("__setattr__", set_it), ("__delattr__", delete_it)):
        if name in cls.__dict__:
            raise TypeError(f"Cannot overwrite attribute {name} in class "
                            f"{cls.__name__}")
        setattr(cls, name, _named(cls, method, name))


def _make_hash(names):
    def method(self):
        return hash(values_of(self, names))

    return method


def _add_hash(cls, params, fields):
    own = cls.__dict__.get("__hash__", MISSING)
    has_own = not (own is MISSING or own is None and "__eq__" in cls.__dict__)
    if params.unsafe_hash:
        if has_own:
            raise TypeError("Cannot overwrite attribute __hash__ in class "
                            f"{cls.__name__}")
    elif not params.eq or has_own:
        return
    elif not params.frozen:
        cls.__hash__ = None
        return
    names = tuple([f.name for f in fields
                   if (f.compare if f.hash is None else f.hash)])
    cls.__hash__ = _named(cls, _make_hash(names), "__hash__")


# The class again, with __slots__ for its fields.
def _with_slots(cls, names, weakref_slot):
    if "__slots__" in cls.__dict__:
        raise TypeError(f"{cls.__name__} already specifies __slots__")
    there = set()
    for base in cls.__mro__[1:]:
        there.update(base.__dict__.get("__slots__", ()))
    ns = dict(cls.__dict__)
    slots = [name for name in names if name not in there]
    if weakref_slot:
        slots.append("__weakref__")
    ns["__slots__"] = tuple(slots)
    for name in names:
        ns.pop(name, None)
    for name in ("__dict__", "__weakref__"):
        ns.pop(name, None)
    made = type(cls)(cls.__name__, cls.__bases__, ns)
    made.__qualname__ = cls.__qualname__
    return made


def _process(cls, params):
    cls.__dataclass_params__ = params
    found, frozen = _find_fields(cls, params.kw_only)
    if frozen:
        if any(frozen) and not params.frozen:
            raise TypeError("cannot inherit non-frozen dataclass from a "
                            "frozen one")
        if not all(frozen) and params.frozen:
            raise TypeError("cannot inherit frozen dataclass from a "
                            "non-frozen one")
    cls.__dataclass_fields__ = found
    if params.order and not params.eq:
        raise ValueError("eq must be true if order is true")
    every = list(found.values())
    fields = [f for f in every if f._field_type is _FIELD]
    own = cls.__dict__
    has_eq = "__eq__" in own
    if params.init:
        cls.__init__ = _make_init(cls, every, params.frozen)
    if params.repr and "__repr__" not in own:
        names = tuple([f.name for f in fields if f.repr])
        cls.__repr__ = _named(cls, _make_repr(names), "__repr__")
    compared = tuple([f.name for f in fields if f.compare])
    if params.eq and not has_eq:
        cls.__eq__ = _named(cls, _make_eq(compared), "__eq__")
    if params.order:
        _add_order(cls, compared)
    if params.frozen:
        _add_frozen(cls, tuple([f.name for f in fields]))
    _add_hash(cls, params, fields)
    if cls.__doc__ is None:
        cls.__doc__ = cls.__name__ + _signature(every)
    if params.match_args and "__match_args__" not in own:
        cls.__match_args__ = tuple([f.name for f in every if f.init
                                    and not f.kw_only
                                    and f._field_type is not _CLASSVAR])
    if params.weakref_slot and not params.slots:
        raise TypeError("weakref_slot is True but slots is False")
    if params.slots:
        cls = _with_slots(cls, [f.name for f in fields], params.weakref_slot)
    return cls


# (x: int, y: int = 0) -> None
def _signature(every):
    parts = []
    star = False
    for only_named in (False, True):
        for f in every:
            if not f.init or f._field_type is _CLASSVAR \
                    or bool(f.kw_only) != only_named:
                continue
            if only_named and not star:
                star = True
                parts.append("*")
            kind = f.type
            if isinstance(kind, type) and not isinstance(kind, GenericAlias):
                kind = (kind.__qualname__ if kind.__module__ == "builtins"
                        else f"{kind.__module__}.{kind.__qualname__}")
            elif getattr(kind, "__module__", None) == "typing":
                kind = repr(kind).replace("typing.", "")
            else:
                kind = repr(kind)
            text = f"{f.name}: {kind}"
            if f.default is not MISSING:
                text += f" = {f.default!r}"
            elif f.default_factory is not MISSING:
                text += " = <factory>"
            parts.append(text)
    return f"({', '.join(parts)})"


def dataclass(cls=None, /, *, init=True, repr=True, eq=True, order=False,
              unsafe_hash=False, frozen=False, match_args=True, kw_only=False,
              slots=False, weakref_slot=False):
    def wrap(cls):
        return _process(cls, _DataclassParams(
            init, repr, eq, order, unsafe_hash, frozen, match_args, kw_only,
            slots, weakref_slot))

    return wrap if cls is None else wrap(cls)


# ---------------------------------------------------------------- functions for them

def fields(class_or_instance):
    try:
        found = class_or_instance.__dataclass_fields__
    except AttributeError:
        raise TypeError("must be called with a dataclass type or "
                        "instance") from None
    return tuple([f for f in found.values() if f._field_type is _FIELD])


def _is_instance(obj):
    return hasattr(type(obj), "__dataclass_fields__")


def is_dataclass(obj):
    cls = obj if isinstance(obj, type) else type(obj)
    return hasattr(cls, "__dataclass_fields__")


def _is_plain(x):
    return type(x) in (int, str, float, bool, type(None), bytes, complex)


def asdict(obj, *, dict_factory=dict):
    if not _is_instance(obj):
        raise TypeError("asdict() should be called on dataclass instances")
    return _as_dict(obj, dict_factory)


def _as_dict(obj, factory):
    if _is_plain(obj):
        return obj
    if _is_instance(obj):
        names = tuple([f.name for f in fields(obj)])
        return factory([(name, _as_dict(x, factory))
                        for name, x in zip(names, values_of(obj, names))])
    if isinstance(obj, tuple) and hasattr(obj, "_fields"):
        return type(obj)(*[_as_dict(x, factory) for x in obj])
    if isinstance(obj, (list, tuple)):
        return type(obj)([_as_dict(x, factory) for x in obj])
    if isinstance(obj, dict):
        items = [(_as_dict(k, factory), _as_dict(v, factory))
                 for k, v in obj.items()]
        if hasattr(obj, "default_factory"):
            result = type(obj)(obj.default_factory)
            for k, v in items:
                result[k] = v
            return result
        return type(obj)(items)
    return _copy.deepcopy(obj)


def astuple(obj, *, tuple_factory=tuple):
    if not _is_instance(obj):
        raise TypeError("astuple() should be called on dataclass instances")
    return _as_tuple(obj, tuple_factory)


def _as_tuple(obj, factory):
    if _is_plain(obj):
        return obj
    if _is_instance(obj):
        names = tuple([f.name for f in fields(obj)])
        return factory([_as_tuple(x, factory) for x in values_of(obj, names)])
    if isinstance(obj, tuple) and hasattr(obj, "_fields"):
        return type(obj)(*[_as_tuple(x, factory) for x in obj])
    if isinstance(obj, (list, tuple)):
        return type(obj)([_as_tuple(x, factory) for x in obj])
    if isinstance(obj, dict):
        items = [(_as_tuple(k, factory), _as_tuple(v, factory))
                 for k, v in obj.items()]
        if hasattr(obj, "default_factory"):
            result = type(obj)(obj.default_factory)
            for k, v in items:
                result[k] = v
            return result
        return type(obj)(items)
    return _copy.deepcopy(obj)


def replace(obj, /, **changes):
    if not _is_instance(obj):
        raise TypeError("replace() should be called on dataclass instances")
    return _replace(obj, **changes)


def _replace(self, /, **changes):
    for f in self.__dataclass_fields__.values():
        if f._field_type is _CLASSVAR:
            continue
        if not f.init:
            if f.name in changes:
                raise TypeError(f"field {f.name} is declared with init=False, "
                                "it cannot be specified with replace()")
        elif f.name not in changes:
            if f._field_type is _INITVAR and f.default is MISSING:
                raise TypeError(f"InitVar {f.name!r} must be specified with "
                                "replace()")
            if f._field_type is _FIELD:
                changes[f.name] = values_of(self, (f.name,))[0]
    return self.__class__(**changes)


def make_dataclass(cls_name, fields, *, bases=(), namespace=None, init=True,
                   repr=True, eq=True, order=False, unsafe_hash=False,
                   frozen=False, match_args=True, kw_only=False, slots=False,
                   weakref_slot=False, module=None):
    ns = {} if namespace is None else dict(namespace)
    kinds = {}
    for item in fields:
        if isinstance(item, str):
            name = item
            kind = "typing.Any"
        elif len(item) == 2:
            name, kind = item
        elif len(item) == 3:
            name, kind, ns[item[0]] = item
        else:
            raise TypeError(f"Invalid field: {item!r}")
        if not isinstance(name, str) or not name.isidentifier():
            raise TypeError(f"Field names must be valid identifiers: {name!r}")
        if name in kinds:
            raise TypeError(f"Field name duplicated: {name!r}")
        kinds[name] = kind
    ns["__annotations__"] = kinds
    ns["__module__"] = module or sys._getframe(1).f_globals["__name__"]
    cls = type(cls_name, bases, ns)
    return dataclass(cls, init=init, repr=repr, eq=eq, order=order,
                     unsafe_hash=unsafe_hash, frozen=frozen,
                     match_args=match_args, kw_only=kw_only, slots=slots,
                     weakref_slot=weakref_slot)
