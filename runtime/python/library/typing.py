"""Types as they are written in annotations. Nothing here checks a program:
the names can be used, shown and asked."""

import collections
import collections.abc
import functools
import sys
from types import GenericAlias, UnionType, get_original_bases

__all__ = [
    "Annotated", "Any", "Callable", "ClassVar", "Concatenate", "Final",
    "ForwardRef", "Generic", "Literal", "Optional", "ParamSpec", "Protocol",
    "Tuple", "Type", "TypeVar", "TypeVarTuple", "Union",
    "AbstractSet", "ByteString", "Container", "ContextManager", "Hashable",
    "ItemsView", "Iterable", "Iterator", "KeysView", "Mapping", "MappingView",
    "MutableMapping", "MutableSequence", "MutableSet", "Sequence", "Sized",
    "ValuesView", "Awaitable", "AsyncIterator", "AsyncIterable", "Coroutine",
    "Collection", "AsyncGenerator", "AsyncContextManager",
    "Reversible", "SupportsAbs", "SupportsBytes", "SupportsComplex",
    "SupportsFloat", "SupportsIndex", "SupportsInt", "SupportsRound",
    "ChainMap", "Counter", "Deque", "Dict", "DefaultDict", "List",
    "OrderedDict", "Set", "FrozenSet", "NamedTuple", "TypedDict", "Generator",
    "BinaryIO", "IO", "Match", "Pattern", "TextIO",
    "AnyStr", "assert_type", "assert_never", "cast", "clear_overloads",
    "dataclass_transform", "final", "get_args", "get_origin", "get_overloads",
    "get_protocol_members", "get_type_hints", "is_protocol", "is_typeddict",
    "LiteralString", "Never", "NewType", "no_type_check",
    "no_type_check_decorator", "NoDefault", "NoReturn", "NotRequired",
    "overload", "override", "ParamSpecArgs", "ParamSpecKwargs", "ReadOnly",
    "Required", "reveal_type", "runtime_checkable", "Self", "Text",
    "TYPE_CHECKING", "TypeAlias", "TypeGuard", "TypeIs", "TypeAliasType",
    "Unpack",
]

TYPE_CHECKING = False
Text = str


# ---------------------------------------------------------------- showing and checking

def _type_repr(obj):
    if isinstance(obj, tuple):
        return "[" + ", ".join([_type_repr(x) for x in obj]) + "]"
    if isinstance(obj, type) and not isinstance(obj, GenericAlias):
        if obj.__module__ == "builtins":
            return obj.__qualname__
        return f"{obj.__module__}.{obj.__qualname__}"
    if obj is ...:
        return "..."
    if type(obj) is type(_type_repr):
        return obj.__name__
    return repr(obj)


# What stands for a type in the brackets of another: None is its type, and a
# text is a name that comes later.
def _type_check(arg, msg, allow_special_forms=False, module=None):
    if arg is None:
        return type(None)
    if isinstance(arg, str):
        return ForwardRef(arg, module=module)
    if isinstance(arg, (_GenericAlias, _SpecialForm)) or arg is Generic:
        _check_form(arg, msg, allow_special_forms)
    if type(arg) is tuple:
        raise TypeError(f"{msg} Got {arg!r:.100}.")
    return arg


def _check_form(arg, msg, allow_special_forms):
    if isinstance(arg, _GenericAlias):
        origin = arg.__origin__
        if origin is Generic or not allow_special_forms and isinstance(
                origin, _SpecialForm) and origin._name in ("ClassVar",
                                                           "Final"):
            raise TypeError(f"{arg} is not valid as type argument")
    elif arg is Generic or not arg._alone and not (
            allow_special_forms and arg._name in ("ClassVar", "Final")):
        raise TypeError(f"Plain {arg} is not valid as type argument")


def _is_open(x):
    return hasattr(type(x), "__typing_subst__")


# The type variables in some types, each once.
def _collect(args):
    found = []
    for x in args:
        if isinstance(x, type) and not isinstance(x, GenericAlias):
            continue
        if isinstance(x, (tuple, list)):
            more = _collect(x)
        elif _is_open(x):
            more = (x,)
        else:
            more = getattr(x, "__parameters__", ())
        for t in more:
            if t not in found:
                found.append(t)
    return tuple(found)


def _check_count(alias, given, params):
    if any([type(x) is TypeVarTuple for x in params]):
        return
    if given > len(params):
        raise TypeError(f"Too many arguments for {alias}; actual {given}, "
                        f"expected {len(params)}")
    if given < len(params) and not params[given].has_default():
        least = len([x for x in params if not x.has_default()])
        if isinstance(alias, type):
            least = f"at least {least}"
        raise TypeError(f"Too few arguments for {alias}; actual {given}, "
                        f"expected {least}")


# What the type variables stand for: a TypeVarTuple takes what is left over.
def _assigned(params, args):
    given = {}
    for i, x in enumerate(params):
        if type(x) is TypeVarTuple:
            after = len(params) - i - 1
            given[x] = args[i:len(args) - after]
            for y, a in zip(params[i + 1:], args[len(args) - after:]):
                given[y] = a
            return given
        given[x] = args[i] if i < len(args) else x.__default__
    return given


def _filled(args, given):
    result = []
    for x in args:
        if isinstance(x, tuple):
            result.append(_filled(x, given))
        elif _is_open(x):
            new = given[x]
            if type(x) is TypeVarTuple:
                result.extend(new)
            else:
                result.append(x.__typing_subst__(new))
        elif isinstance(x, _GenericAlias) and x._name == "Unpack" \
                and type(x.__args__[0]) is TypeVarTuple:
            result.extend(given[x.__args__[0]])
        elif not isinstance(x, type) and getattr(x, "__parameters__", ()):
            result.append(x[tuple([given[p] for p in x.__parameters__])])
        elif isinstance(x, GenericAlias) and x.__parameters__:
            result.append(x[tuple([given[p] for p in x.__parameters__])])
        else:
            result.append(x)
    return tuple(result)


# ---------------------------------------------------------------- special forms

class _SpecialForm:
    __slots__ = ("_name", "_getitem", "_alone")

    def __init__(self, name, getitem=None, alone=False):
        self._name = name
        self._getitem = getitem
        # Whether it is a type without anything in brackets.
        self._alone = alone

    def __repr__(self):
        return "typing." + self._name

    def __mro_entries__(self, bases):
        raise TypeError(f"Cannot subclass {self!r}")

    def __call__(self, *args, **kwds):
        raise TypeError(f"Cannot instantiate {self!r}")

    def __or__(self, other):
        return Union[self, other]

    def __ror__(self, other):
        return Union[other, self]

    def __instancecheck__(self, obj):
        raise TypeError(f"{self} cannot be used with isinstance()")

    def __subclasscheck__(self, cls):
        raise TypeError(f"{self} cannot be used with issubclass()")

    def __getitem__(self, parameters):
        if self._getitem is None:
            raise TypeError(f"{self} is not subscriptable")
        return self._getitem(self, parameters)

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self


class _AnyMeta(type):
    def __instancecheck__(self, obj):
        if self is Any:
            raise TypeError("typing.Any cannot be used with isinstance()")
        return super().__instancecheck__(obj)

    def __repr__(self):
        if self is Any:
            return "typing.Any"
        return super().__repr__()


class Any(metaclass=_AnyMeta):
    """A type that fits everything."""

    def __new__(cls, *args, **kwargs):
        if cls is Any:
            raise TypeError("Any cannot be instantiated")
        return super().__new__(cls)


NoReturn = _SpecialForm("NoReturn", alone=True)
Never = _SpecialForm("Never", alone=True)
Self = _SpecialForm("Self", alone=True)
LiteralString = _SpecialForm("LiteralString", alone=True)
TypeAlias = _SpecialForm("TypeAlias", alone=True)


def _one_type(form, parameters):
    item = _type_check(parameters, f"{form} accepts only single type.",
                       allow_special_forms=True)
    return _GenericAlias(form, (item,), name=form._name)


ClassVar = _SpecialForm("ClassVar", _one_type)
Final = _SpecialForm("Final", _one_type)
Required = _SpecialForm("Required", _one_type)
NotRequired = _SpecialForm("NotRequired", _one_type)
ReadOnly = _SpecialForm("ReadOnly", _one_type)
TypeGuard = _SpecialForm("TypeGuard", _one_type)
TypeIs = _SpecialForm("TypeIs", _one_type)
Unpack = _SpecialForm("Unpack", _one_type)


def _union(form, parameters):
    if parameters == ():
        raise TypeError("Cannot take a Union of no types.")
    if not isinstance(parameters, tuple):
        parameters = (parameters,)
    msg = "Union[arg, ...]: each arg must be a type."
    found = []
    for x in parameters:
        x = _type_check(x, msg)
        inner = x.__args__ if isinstance(x, (_UnionAlias, UnionType)) else (x,)
        for y in inner:
            if y not in found:
                found.append(y)
    if len(found) == 1:
        return found[0]
    return _UnionAlias(form, tuple(found), name="Union")


Union = _SpecialForm("Union", _union)


def _optional(form, parameters):
    arg = _type_check(parameters, f"{form} requires a single type.")
    return Union[arg, type(None)]


Optional = _SpecialForm("Optional", _optional)


def _literal(form, parameters):
    if not isinstance(parameters, tuple):
        parameters = (parameters,)
    found = []
    for x in parameters:
        inner = x.__args__ if isinstance(x, _LiteralAlias) else (x,)
        for y in inner:
            if not any([y == z and type(y) is type(z) for z in found]):
                found.append(y)
    return _LiteralAlias(form, tuple(found), name="Literal")


Literal = _SpecialForm("Literal", _literal)


def _concatenate(form, parameters):
    if parameters == ():
        raise TypeError("Cannot take a Concatenate of no types.")
    if not isinstance(parameters, tuple):
        parameters = (parameters,)
    if not (parameters[-1] is ... or isinstance(parameters[-1], ParamSpec)):
        raise TypeError("The last parameter to Concatenate should be a "
                        "ParamSpec variable or ellipsis.")
    msg = "Concatenate[arg, ...]: each arg must be a type."
    items = [_type_check(x, msg) for x in parameters[:-1]]
    return _GenericAlias(form, (*items, parameters[-1]), name="Concatenate")


Concatenate = _SpecialForm("Concatenate", _concatenate)


def _annotated(form, parameters):
    if not isinstance(parameters, tuple) or len(parameters) < 2:
        raise TypeError("Annotated[...] should be used with at least two "
                        "arguments (a type and an annotation).")
    origin = _type_check(parameters[0], "Annotated[t, ...]: t must be a type.",
                         allow_special_forms=True)
    return _AnnotatedAlias(origin, parameters[1:])


Annotated = _SpecialForm("Annotated", _annotated)


# ---------------------------------------------------------------- types with others in brackets

class _BaseAlias:
    def __init__(self, origin, name=None, inst=True):
        self.__dict__["__origin__"] = origin
        self.__dict__["_name"] = name
        self.__dict__["_inst"] = inst

    def __call__(self, *args, **kwargs):
        if not self._inst:
            raise TypeError(f"Type {self._name} cannot be instantiated; use "
                            f"{self.__origin__.__name__}() instead")
        result = self.__origin__(*args, **kwargs)
        try:
            result.__orig_class__ = self
        except Exception:
            pass
        return result

    def __mro_entries__(self, bases):
        result = []
        if self.__origin__ not in bases:
            result.append(self.__origin__)
        i = bases.index(self)
        for b in bases[i + 1:]:
            if isinstance(b, _BaseAlias) or isinstance(b, type) \
                    and issubclass(b, Generic):
                break
        else:
            result.append(Generic)
        return tuple(result)

    def __getattr__(self, name):
        if name in ("__origin__", "__args__"):
            return super().__getattr__(name)
        if "__origin__" in self.__dict__ and not (
                name.startswith("__") and name.endswith("__")):
            return getattr(self.__origin__, name)
        raise AttributeError(name)

    def __setattr__(self, name, value):
        if name.startswith("__") or name in ("_name", "_inst"):
            self.__dict__[name] = value
        else:
            setattr(self.__origin__, name, value)

    def __instancecheck__(self, obj):
        return self.__subclasscheck__(type(obj))

    def __subclasscheck__(self, cls):
        raise TypeError("Subscripted generics cannot be used with"
                        " class and instance checks")

    def __or__(self, other):
        return Union[self, other]

    def __ror__(self, other):
        return Union[other, self]


class _GenericAlias(_BaseAlias):
    def __init__(self, origin, args, *, inst=True, name=None):
        super().__init__(origin, name, inst)
        if not isinstance(args, tuple):
            args = (args,)
        self.__dict__["__args__"] = args
        self.__dict__["__parameters__"] = _collect(args)
        if not name:
            self.__dict__["__module__"] = origin.__module__

    def __eq__(self, other):
        if not isinstance(other, _GenericAlias):
            return NotImplemented
        return (self.__origin__ == other.__origin__
                and self.__args__ == other.__args__)

    def __hash__(self):
        return hash((self.__origin__, self.__args__))

    def __getitem__(self, args):
        if self.__origin__ in (Generic, _protocol()):
            raise TypeError(f"Cannot subscript already-subscripted {self}")
        if not self.__parameters__:
            raise TypeError(f"{self} is not a generic class")
        if not isinstance(args, tuple):
            args = (args,)
        args = tuple([_argument(x) for x in args])
        params = self.__parameters__
        _check_count(self, len(args), params)
        return self._with(_filled(self.__args__, _assigned(params, args)))

    def _with(self, args):
        return self.__class__(self.__origin__, args, name=self._name,
                              inst=self._inst)

    def __repr__(self):
        name = "typing." + self._name if self._name \
            else _type_repr(self.__origin__)
        if self.__args__:
            args = ", ".join([_type_repr(x) for x in self.__args__])
        else:
            args = "()"
        return f"{name}[{args}]"

    def __mro_entries__(self, bases):
        if isinstance(self.__origin__, _SpecialForm):
            raise TypeError(f"Cannot subclass {self!r}")
        if self._name:
            return super().__mro_entries__(bases)
        if self.__origin__ is Generic:
            if _protocol() in bases:
                return ()
            i = bases.index(self)
            for b in bases[i + 1:]:
                if isinstance(b, _BaseAlias) and b is not self:
                    return ()
        return (self.__origin__,)

    def __iter__(self):
        yield _GenericAlias(Unpack, (self,), name="Unpack")


# Protocol, when the program has it.
def _protocol():
    return getattr(Generic, "_protocol", None)


def _argument(x):
    if x is None:
        return type(None)
    if isinstance(x, str):
        return ForwardRef(x)
    if isinstance(x, list):
        return tuple([_argument(y) for y in x])
    return x


class _UnionAlias(_GenericAlias):
    def __eq__(self, other):
        if not isinstance(other, (_UnionAlias, UnionType)):
            return NotImplemented
        return set(self.__args__) == set(other.__args__)

    def __hash__(self):
        return hash(frozenset(self.__args__))

    def _with(self, args):
        return Union[args]

    def __repr__(self):
        args = self.__args__
        if len(args) == 2:
            if args[0] is type(None):
                return f"typing.Optional[{_type_repr(args[1])}]"
            if args[1] is type(None):
                return f"typing.Optional[{_type_repr(args[0])}]"
        return super().__repr__()

    def __instancecheck__(self, obj):
        for x in self.__args__:
            if isinstance(obj, x):
                return True
        return False

    def __subclasscheck__(self, cls):
        for x in self.__args__:
            if issubclass(cls, x):
                return True
        return False


class _LiteralAlias(_GenericAlias):
    def __eq__(self, other):
        if not isinstance(other, _LiteralAlias):
            return NotImplemented
        return (set([(x, type(x)) for x in self.__args__])
                == set([(x, type(x)) for x in other.__args__]))

    def __hash__(self):
        return hash(frozenset([(x, type(x)) for x in self.__args__]))

    def __repr__(self):
        return f"typing.Literal[{', '.join([repr(x) for x in self.__args__])}]"


class _AnnotatedAlias(_GenericAlias):
    def __init__(self, origin, metadata):
        if isinstance(origin, _AnnotatedAlias):
            metadata = origin.__metadata__ + metadata
            origin = origin.__origin__
        super().__init__(origin, (origin,), name="Annotated")
        self.__dict__["__metadata__"] = metadata

    def _with(self, args):
        return _AnnotatedAlias(args[0], self.__metadata__)

    def __repr__(self):
        return (f"typing.Annotated[{_type_repr(self.__origin__)}, "
                f"{', '.join([repr(x) for x in self.__metadata__])}]")

    def __eq__(self, other):
        if not isinstance(other, _AnnotatedAlias):
            return NotImplemented
        return (self.__origin__ == other.__origin__
                and self.__metadata__ == other.__metadata__)

    def __hash__(self):
        return hash((self.__origin__, self.__metadata__))

    def __getattr__(self, name):
        if name in ("__name__", "__qualname__"):
            return "Annotated"
        return super().__getattr__(name)

    def __mro_entries__(self, bases):
        return (self.__origin__,)


# List, Dict and so on: names for types that Python has anyway.
class _SpecialGenericAlias(_BaseAlias):
    def __init__(self, origin, nparams, *, inst=True, name=None, defaults=()):
        if name is None:
            name = origin.__name__
        super().__init__(origin, name, inst)
        self.__dict__["_nparams"] = nparams
        # What stands for the last ones that are not given.
        self.__dict__["_defaults"] = defaults

    def __getitem__(self, params):
        if not isinstance(params, tuple):
            params = (params,)
        msg = "Parameters to generic types must be types."
        params = tuple([_type_check(x, msg) for x in params])
        if len(params) != self._nparams and not any(
                [isinstance(x, _GenericAlias) and x._name == "Unpack"
                 for x in params]):
            least = self._nparams - len(self._defaults)
            if not least <= len(params) <= self._nparams:
                few = "many" if len(params) > self._nparams else "few"
                wanted = self._nparams if least == self._nparams \
                    else f"at least {least}"
                raise TypeError(f"Too {few} arguments for {self}; actual "
                                f"{len(params)}, expected {wanted}")
            params += self._defaults[len(params) - least:]
        return self._with(params)

    def _with(self, params):
        return _GenericAlias(self.__origin__, params, name=self._name,
                             inst=self._inst)

    def __repr__(self):
        return "typing." + self._name

    def __subclasscheck__(self, cls):
        if isinstance(cls, _SpecialGenericAlias):
            return issubclass(cls.__origin__, self.__origin__)
        if not isinstance(cls, _GenericAlias):
            return issubclass(cls, self.__origin__)
        return super().__subclasscheck__(cls)


class _TupleType(_SpecialGenericAlias):
    def __getitem__(self, params):
        if not isinstance(params, tuple):
            params = (params,)
        msg = "Tuple[t0, t1, ...]: each t must be a type."
        if len(params) >= 2 and params[-1] is ...:
            items = [_type_check(x, msg) for x in params[:-1]]
            return self._with((*items, ...))
        return self._with(tuple([_type_check(x, msg) for x in params]))


class _CallableType(_SpecialGenericAlias):
    def __getitem__(self, params):
        if not isinstance(params, tuple) or len(params) != 2:
            raise TypeError("Callable must be used as "
                            "Callable[[arg, ...], result].")
        args, result = params
        msg = "Callable[args, result]: result must be a type."
        result = _type_check(result, msg)
        if isinstance(args, list):
            args = tuple([_argument(x) for x in args])
        else:
            args = (args,)
        return _CallableAlias(self.__origin__, (*args, result),
                              name="Callable")


class _CallableAlias(_GenericAlias):
    def __repr__(self):
        args = self.__args__
        if len(args) == 2 and (args[0] is ... or isinstance(
                args[0], ParamSpec) or isinstance(args[0], _GenericAlias)
                and args[0]._name == "Concatenate"):
            return super().__repr__()
        return (f"typing.Callable[[{', '.join(map(_type_repr, args[:-1]))}], "
                f"{_type_repr(args[-1])}]")

    def _with(self, args):
        flat = []
        for x in args:
            if isinstance(x, tuple):
                flat.extend(x)
            else:
                flat.append(x)
        return _CallableAlias(self.__origin__, tuple(flat), name="Callable")


List = _SpecialGenericAlias(list, 1, inst=False, name="List")
Dict = _SpecialGenericAlias(dict, 2, inst=False, name="Dict")
Set = _SpecialGenericAlias(set, 1, inst=False, name="Set")
FrozenSet = _SpecialGenericAlias(frozenset, 1, inst=False, name="FrozenSet")
Type = _SpecialGenericAlias(type, 1, inst=False, name="Type")
Tuple = _TupleType(tuple, -1, inst=False, name="Tuple")
Callable = _CallableType(collections.abc.Callable, 2, name="Callable")
Deque = _SpecialGenericAlias(collections.deque, 1, name="Deque")
DefaultDict = _SpecialGenericAlias(collections.defaultdict, 2,
                                   name="DefaultDict")
OrderedDict = _SpecialGenericAlias(collections.OrderedDict, 2)
Counter = _SpecialGenericAlias(collections.Counter, 1)
ChainMap = _SpecialGenericAlias(collections.ChainMap, 2)
Hashable = _SpecialGenericAlias(collections.abc.Hashable, 0)
Sized = _SpecialGenericAlias(collections.abc.Sized, 0)
Awaitable = _SpecialGenericAlias(collections.abc.Awaitable, 1)
Coroutine = _SpecialGenericAlias(collections.abc.Coroutine, 3)
AsyncIterable = _SpecialGenericAlias(collections.abc.AsyncIterable, 1)
AsyncIterator = _SpecialGenericAlias(collections.abc.AsyncIterator, 1)
AsyncGenerator = _SpecialGenericAlias(collections.abc.AsyncGenerator, 2,
                                      defaults=(type(None),))
Iterable = _SpecialGenericAlias(collections.abc.Iterable, 1)
Iterator = _SpecialGenericAlias(collections.abc.Iterator, 1)
Generator = _SpecialGenericAlias(collections.abc.Generator, 3,
                                 defaults=(type(None), type(None)))
Reversible = _SpecialGenericAlias(collections.abc.Reversible, 1)
Container = _SpecialGenericAlias(collections.abc.Container, 1)
Collection = _SpecialGenericAlias(collections.abc.Collection, 1)
AbstractSet = _SpecialGenericAlias(collections.abc.Set, 1, name="AbstractSet")
MutableSet = _SpecialGenericAlias(collections.abc.MutableSet, 1)
Mapping = _SpecialGenericAlias(collections.abc.Mapping, 2)
MutableMapping = _SpecialGenericAlias(collections.abc.MutableMapping, 2)
Sequence = _SpecialGenericAlias(collections.abc.Sequence, 1)
MutableSequence = _SpecialGenericAlias(collections.abc.MutableSequence, 1)
ByteString = _SpecialGenericAlias(collections.abc.ByteString, 0)
MappingView = _SpecialGenericAlias(collections.abc.MappingView, 1)
KeysView = _SpecialGenericAlias(collections.abc.KeysView, 1)
ItemsView = _SpecialGenericAlias(collections.abc.ItemsView, 2)
ValuesView = _SpecialGenericAlias(collections.abc.ValuesView, 1)


def _context_manager():
    from contextlib import AbstractContextManager
    return AbstractContextManager


ContextManager = _SpecialGenericAlias(_context_manager(), 2,
                                      name="ContextManager",
                                      defaults=(bool | None,))


class _AsyncContextManager:
    pass


AsyncContextManager = _SpecialGenericAlias(_AsyncContextManager, 2,
                                           name="AsyncContextManager",
                                           defaults=(bool | None,))


# ---------------------------------------------------------------- type variables

class _NoDefaultType:
    __slots__ = ()

    def __repr__(self):
        return "typing.NoDefault"


NoDefault = _NoDefaultType()


class _Variable:
    def __init__(self, name, bound, covariant, contravariant, infer_variance,
                 default):
        if covariant and contravariant:
            raise ValueError("Bivariant types are not supported.")
        if infer_variance and (covariant or contravariant):
            raise ValueError("Variance cannot be specified with "
                             "infer_variance.")
        self.__name__ = name
        self._bound = bound
        self.__covariant__ = bool(covariant)
        self.__contravariant__ = bool(contravariant)
        self.__infer_variance__ = bool(infer_variance)
        self._default = default
        self.__module__ = sys._getframe(2).f_globals.get("__name__")

    @property
    def __bound__(self):
        return self._bound() if type(self._bound) is _Later else self._bound

    @property
    def __default__(self):
        if type(self._default) is _Later:
            return self._default()
        return self._default

    def has_default(self):
        return self._default is not NoDefault

    def __repr__(self):
        if self.__infer_variance__:
            return self.__name__
        if self.__covariant__:
            return "+" + self.__name__
        if self.__contravariant__:
            return "-" + self.__name__
        return "~" + self.__name__

    def __or__(self, other):
        return Union[self, other]

    def __ror__(self, other):
        return Union[other, self]

    def __mro_entries__(self, bases):
        raise TypeError("Cannot subclass an instance of "
                        f"{type(self).__name__}")


# A bound or default in `def f[T: int]`: worked out when somebody asks.
class _Later:
    def __init__(self, make):
        self.make = make

    def __call__(self):
        return self.make()


class TypeVar(_Variable):
    def __init__(self, name, *constraints, bound=None, default=NoDefault,
                 covariant=False, contravariant=False, infer_variance=False):
        if len(constraints) == 1:
            raise TypeError("A single constraint is not allowed")
        if constraints and bound is not None:
            raise TypeError("Constraints cannot be combined with bound=...")
        msg = "TypeVar(name, constraint, ...): constraints must be types."
        self._constraints = tuple([_type_check(x, msg) for x in constraints])
        if bound is not None and type(bound) is not _Later:
            bound = _type_check(bound, "Bound must be a type.")
        super().__init__(name, bound, covariant, contravariant,
                         infer_variance, default)

    @property
    def __constraints__(self):
        return self._constraints

    def __typing_subst__(self, arg):
        return _type_check(arg, "Parameters to generic types must be types.")


class TypeVarTuple(_Variable):
    def __init__(self, name, *, default=NoDefault):
        super().__init__(name, None, False, False, False, default)

    def __repr__(self):
        return self.__name__

    def __iter__(self):
        yield Unpack[self]

    def __typing_subst__(self, arg):
        raise TypeError("Substitution of bare TypeVarTuple is not supported")


class ParamSpec(_Variable):
    def __init__(self, name, *, bound=None, covariant=False,
                 contravariant=False, infer_variance=False,
                 default=NoDefault):
        super().__init__(name, bound, covariant, contravariant,
                         infer_variance, default)

    @property
    def args(self):
        return ParamSpecArgs(self)

    @property
    def kwargs(self):
        return ParamSpecKwargs(self)

    def __typing_subst__(self, arg):
        if isinstance(arg, (list, tuple)):
            return tuple([_argument(x) for x in arg])
        return arg


class ParamSpecArgs:
    def __init__(self, origin):
        self.__origin__ = origin

    def __repr__(self):
        return f"{self.__origin__.__name__}.args"

    def __eq__(self, other):
        if not isinstance(other, ParamSpecArgs):
            return NotImplemented
        return self.__origin__ == other.__origin__


class ParamSpecKwargs:
    def __init__(self, origin):
        self.__origin__ = origin

    def __repr__(self):
        return f"{self.__origin__.__name__}.kwargs"

    def __eq__(self, other):
        if not isinstance(other, ParamSpecKwargs):
            return NotImplemented
        return self.__origin__ == other.__origin__


# What T, *Ts and **P in `def f[T, *Ts, **P]` stand for.
def _type_parameter(name, stars, bound=None, default=None):
    default = NoDefault if default is None else _Later(default)
    if stars == 1:
        result = _made_tuple(name, default)
    elif stars == 2:
        result = _made_spec(name, default)
    else:
        result = TypeVar(name, infer_variance=True, default=default)
        if bound is not None:
            result._bound = _Later(bound)
            if type(bound.__code__) and _is_tuple(bound):
                result._bound = None
                result._constraints = bound()
    result.__module__ = sys._getframe(1).f_globals.get("__name__")
    return result


def _is_tuple(bound):
    try:
        return isinstance(bound(), tuple)
    except NameError:
        return False


def _made_tuple(name, default):
    return TypeVarTuple(name, default=default)


def _made_spec(name, default):
    return ParamSpec(name, infer_variance=True, default=default)


class TypeAliasType:
    def __init__(self, name, value, *, type_params=()):
        self.__name__ = name
        self._value = value
        self.__type_params__ = type_params
        self.__parameters__ = type_params
        self.__module__ = sys._getframe(1).f_globals.get("__name__")

    @property
    def __value__(self):
        if type(self._value) is _Later:
            self._value = self._value()
        return self._value

    def __repr__(self):
        return self.__name__

    def __or__(self, other):
        return Union[self, other]

    def __ror__(self, other):
        return Union[other, self]

    def __getitem__(self, args):
        if not self.__type_params__:
            raise TypeError("Only generic type aliases are subscriptable")
        return GenericAlias(self, args)

    def __call__(self, *args, **kwargs):
        raise TypeError("'typing.TypeAliasType' object is not callable")


# type Pair[T] = tuple[T, T]
def _type_alias(name, make, *params):
    result = TypeAliasType(name, _Later(lambda: make(*params)),
                           type_params=params)
    result.__module__ = sys._getframe(1).f_globals.get("__name__")
    return result


# ---------------------------------------------------------------- classes with type variables

class Generic:
    """The class of all classes with type variables."""

    __slots__ = ()

    def __class_getitem__(cls, args):
        if not isinstance(args, tuple):
            args = (args,)
        args = tuple([_argument(x) for x in args])
        if cls is Generic or cls is _protocol():
            if not args:
                raise TypeError(f"Parameter list to {cls.__qualname__}[...] "
                                "cannot be empty")
            for x in args:
                if not (_is_open(x) or isinstance(x, _GenericAlias)
                        and x._name == "Unpack"):
                    raise TypeError(f"Parameters to {cls.__name__}[...] must "
                                    "all be type variables or parameter "
                                    "specification variables.")
            if len(set(args)) != len(args):
                raise TypeError(f"Parameters to {cls.__name__}[...] must all "
                                "be unique")
        else:
            params = cls.__parameters__
            if not params:
                raise TypeError(f"{cls} is not a generic class")
            if len(params) == 1 and type(params[0]) is ParamSpec \
                    and not (len(args) == 1 and isinstance(
                        args[0], (tuple, ParamSpec)) or args == (...,)):
                args = (args,)
            _check_count(cls, len(args), params)
            if len(args) < len(params) and not any(
                    [type(x) is TypeVarTuple for x in params]):
                args += tuple([x.__default__ for x in params[len(args):]])
        return _GenericAlias(cls, args)

    def __init_subclass__(cls, *args, **kwargs):
        super().__init_subclass__(*args, **kwargs)
        found = []
        if "__orig_bases__" in cls.__dict__:
            error = Generic in cls.__orig_bases__
        else:
            error = (Generic in cls.__bases__
                     and cls.__name__ != "Protocol")
        if error:
            raise TypeError("Cannot inherit from plain Generic")
        if "__orig_bases__" in cls.__dict__:
            found = _collect(cls.__orig_bases__)
            generic = None
            for base in cls.__orig_bases__:
                if isinstance(base, _GenericAlias) \
                        and base.__origin__ is Generic:
                    if generic is not None:
                        raise TypeError("Cannot inherit from Generic[...] "
                                        "multiple times.")
                    generic = base.__parameters__
            if generic is not None:
                lost = [x for x in found if x not in generic]
                if lost:
                    raise TypeError("Some type variables ("
                                    f"{', '.join(map(str, lost))}) are not "
                                    "listed in Generic["
                                    f"{', '.join(map(str, generic))}]")
                found = generic
        cls.__parameters__ = tuple(found)


# ---------------------------------------------------------------- names that come later

class ForwardRef:
    __slots__ = ("__forward_arg__", "__forward_evaluated__",
                 "__forward_value__", "__forward_is_argument__",
                 "__forward_is_class__", "__forward_module__")

    def __init__(self, arg, is_argument=True, module=None, *, is_class=False):
        if not isinstance(arg, str):
            raise TypeError(f"Forward reference must be a string -- got "
                            f"{arg!r}")
        self.__forward_arg__ = arg
        self.__forward_evaluated__ = False
        self.__forward_value__ = None
        self.__forward_is_argument__ = is_argument
        self.__forward_is_class__ = is_class
        self.__forward_module__ = module

    def __eq__(self, other):
        if not isinstance(other, ForwardRef):
            return NotImplemented
        return self.__forward_arg__ == other.__forward_arg__

    def __hash__(self):
        return hash(self.__forward_arg__)

    def __or__(self, other):
        return Union[self, other]

    def __ror__(self, other):
        return Union[other, self]

    def __repr__(self):
        module = self.__forward_module__
        module = "" if module is None else f", module={module!r}"
        return f"ForwardRef({self.__forward_arg__!r}{module})"


# Works out a type that is written in a text. This reads types only: names
# with points, brackets, |, lists, None, ... and what stands in Literal.
class _Reader:
    def __init__(self, text, names):
        self.text = text
        self.at = 0
        self.names = names

    def next(self):
        while self.text[self.at:self.at + 1].isspace():
            self.at += 1
        return self.text[self.at:self.at + 1]

    def fail(self):
        raise SyntaxError("Forward reference must be an expression -- got "
                          f"{self.text!r}")

    def whole(self):
        value = self.either()
        if self.next():
            self.fail()
        return value

    def either(self):
        value = self.one()
        while self.next() == "|":
            self.at += 1
            value = value | self.one()
        return value

    def items(self, close):
        found = []
        comma = False
        while self.next() != close:
            found.append(self.either())
            comma = self.next() == ","
            if comma:
                self.at += 1
            elif self.next() != close:
                self.fail()
        self.at += 1
        return found, comma

    def one(self):
        c = self.next()
        start = self.at
        if c == "[":
            self.at += 1
            return self.items("]")[0]
        if c == "(":
            self.at += 1
            found, comma = self.items(")")
            return found[0] if len(found) == 1 and not comma else tuple(found)
        if c == "." and self.text[start:start + 3] == "...":
            self.at += 3
            return ...
        if c in "'\"" and c:
            end = self.text.find(c, start + 1)
            if end < 0:
                self.fail()
            self.at = end + 1
            return self.text[start + 1:end]
        if c.isdigit() or c == "-":
            self.at += 1
            while self.text[self.at:self.at + 1].isdigit():
                self.at += 1
            return int(self.text[start:self.at])
        if not (c.isidentifier()):
            self.fail()
        value = self.name()
        while True:
            c = self.next()
            if c == ".":
                self.at += 1
                self.next()
                value = getattr(value, self.word())
            elif c == "[":
                self.at += 1
                found, comma = self.items("]")
                value = value[found[0] if len(found) == 1 and not comma
                              else tuple(found)]
            else:
                return value

    def word(self):
        start = self.at
        while self.text[start:self.at + 1].isidentifier() \
                and self.at < len(self.text):
            self.at += 1
        if start == self.at:
            self.fail()
        return self.text[start:self.at]

    def name(self):
        word = self.word()
        if word in ("None", "True", "False"):
            return {"None": None, "True": True, "False": False}[word]
        for names in self.names:
            if word in names:
                return names[word]
        raise NameError(f"name {word!r} is not defined", name=word)


def _evaluated(x, names):
    if isinstance(x, str):
        x = ForwardRef(x)
    if isinstance(x, ForwardRef):
        value = _Reader(x.__forward_arg__, names).whole()
        if value is None:
            return type(None)
        return _evaluated(value, names)
    if isinstance(x, (_GenericAlias, GenericAlias, UnionType)):
        args = tuple([_evaluated(y, names) if not isinstance(x, _LiteralAlias)
                      else y for y in x.__args__])
        if args == x.__args__:
            return x
        if isinstance(x, GenericAlias):
            return GenericAlias(x.__origin__, args)
        if isinstance(x, UnionType):
            return functools.reduce(lambda a, b: a | b, args)
        return x._with(args)
    return x


def _strip(x):
    if isinstance(x, _AnnotatedAlias):
        return _strip(x.__origin__)
    if isinstance(x, _GenericAlias) and x._name in ("Required", "NotRequired",
                                                    "ReadOnly"):
        return _strip(x.__args__[0])
    if isinstance(x, (_GenericAlias, GenericAlias)):
        args = tuple([_strip(y) for y in x.__args__])
        if args == x.__args__:
            return x
        if isinstance(x, GenericAlias):
            return GenericAlias(x.__origin__, args)
        return x._with(args)
    return x


def get_type_hints(obj, globalns=None, localns=None, include_extras=False):
    if getattr(obj, "__no_type_check__", None):
        return {}
    hints = {}
    if isinstance(obj, type):
        places = [(base.__dict__.get("__annotations__", {}),
                   _names_of(base.__module__), dict(vars(base)))
                  for base in reversed(obj.__mro__)]
    else:
        found = getattr(obj, "__annotations__", None)
        if found is None:
            if isinstance(obj, (type(sys), type(_strip), type(len))):
                return {}
            raise TypeError(f"{obj!r} is not a module, class, method, "
                            "or function.")
        inner = obj
        while hasattr(inner, "__wrapped__"):
            inner = inner.__wrapped__
        name = getattr(inner, "__module__", None) or getattr(
            inner, "__name__", None)
        places = [(found, _names_of(name), {})]
    for found, names, own in places:
        if globalns is not None:
            names = globalns
        if localns is not None:
            own = localns
        for name, value in found.items():
            if value is None:
                value = type(None)
            hints[name] = _evaluated(value, (own, names, _built_in()))
    if include_extras:
        return hints
    return {name: _strip(x) for name, x in hints.items()}


def _names_of(name):
    module = sys.modules.get(name)
    return getattr(module, "__dict__", {})


def _built_in():
    return {"int": int, "str": str, "float": float, "bool": bool,
            "bytes": bytes, "complex": complex, "list": list, "dict": dict,
            "set": set, "frozenset": frozenset, "tuple": tuple, "type": type,
            "object": object, "range": range, "bytearray": bytearray,
            "memoryview": memoryview, "slice": slice, "property": property,
            "Exception": Exception, "BaseException": BaseException,
            "ValueError": ValueError, "TypeError": TypeError,
            "OSError": OSError}


# ---------------------------------------------------------------- questions about types

def get_origin(tp):
    if isinstance(tp, _AnnotatedAlias):
        return Annotated
    if isinstance(tp, (_BaseAlias, GenericAlias, ParamSpecArgs,
                       ParamSpecKwargs)):
        return tp.__origin__
    if tp is Generic:
        return Generic
    if isinstance(tp, UnionType):
        return UnionType
    return None


def get_args(tp):
    if isinstance(tp, _AnnotatedAlias):
        return (tp.__origin__,) + tp.__metadata__
    if isinstance(tp, (_GenericAlias, GenericAlias)):
        args = tp.__args__
        if tp.__origin__ is collections.abc.Callable and not (
                len(args) == 2 and (args[0] is ... or _is_open(args[0]))):
            args = (list(args[:-1]), args[-1])
        return args
    if isinstance(tp, UnionType):
        return tp.__args__
    return ()


def is_typeddict(tp):
    return isinstance(tp, _TypedDictMeta)


def is_protocol(tp, /):
    return (isinstance(tp, type) and getattr(tp, "_is_protocol", False)
            and tp is not Protocol)


def get_protocol_members(tp, /):
    if not is_protocol(tp):
        raise TypeError(f"{tp!r} is not a Protocol")
    return frozenset(tp.__protocol_attrs__)


# ---------------------------------------------------------------- functions that do nothing

def cast(typ, val):
    return val


def assert_type(val, typ, /):
    return val


def assert_never(arg, /):
    text = repr(arg)
    if len(text) > 100:
        text = text[:100] + "..."
    raise AssertionError(f"Expected code to be unreachable, but got: {text}")


def reveal_type(obj, /):
    print(f"Runtime type is {type(obj).__name__!r}", file=sys.stderr)
    return obj


def _mark(obj, name):
    try:
        setattr(obj, name, True)
    except (AttributeError, TypeError):
        pass
    return obj


def final(f):
    return _mark(f, "__final__")


def override(method, /):
    return _mark(method, "__override__")


def no_type_check(arg):
    return _mark(arg, "__no_type_check__")


def no_type_check_decorator(decorator):
    @functools.wraps(decorator)
    def wrapped(*args, **kwds):
        return no_type_check(decorator(*args, **kwds))
    return wrapped


def dataclass_transform(*, eq_default=True, order_default=False,
                        kw_only_default=False, frozen_default=False,
                        field_specifiers=(), **kwargs):
    def decorator(cls_or_fn):
        cls_or_fn.__dataclass_transform__ = {
            "eq_default": eq_default, "order_default": order_default,
            "kw_only_default": kw_only_default,
            "frozen_default": frozen_default,
            "field_specifiers": field_specifiers, "kwargs": kwargs}
        return cls_or_fn
    return decorator


_overloads = {}


def _overload_dummy(*args, **kwds):
    raise NotImplementedError(
        "You should not call an overloaded function. "
        "A series of @overload-decorated functions "
        "outside a stub module should always be followed "
        "by an implementation that is not @overload-ed.")


def overload(func):
    f = getattr(func, "__func__", func)
    key = (getattr(f, "__module__", None), getattr(f, "__qualname__", None))
    _overloads.setdefault(key, []).append(func)
    return _overload_dummy


def get_overloads(func):
    f = getattr(func, "__func__", func)
    key = (f.__module__, f.__qualname__)
    return list(_overloads.get(key, []))


def clear_overloads():
    _overloads.clear()


class NewType:
    """NewType("UserId", int): a name of its own for a type."""

    def __init__(self, name, tp):
        self.__qualname__ = name
        self.__name__ = name.rpartition(".")[2]
        self.__supertype__ = tp
        module = sys._getframe(1).f_globals.get("__name__")
        if module != "typing":
            self.__module__ = module

    def __call__(self, x):
        return x

    def __repr__(self):
        return f"{self.__module__}.{self.__qualname__}"

    def __mro_entries__(self, bases):
        name = self.__name__
        raise TypeError("Cannot subclass an instance of NewType. Perhaps you "
                        "were looking for: "
                        f"`{name} = NewType({name!r}, {name})`")

    def __or__(self, other):
        return Union[self, other]

    def __ror__(self, other):
        return Union[other, self]


# ---------------------------------------------------------------- classes that list what they need

_NOT_ATTRIBUTES = frozenset([
    "__abstractmethods__", "__annotations__", "__dict__", "__doc__",
    "__init__", "__module__", "__new__", "__slots__", "__subclasshook__",
    "__weakref__", "__class_getitem__", "__match_args__",
    "__static_attributes__", "__firstlineno__", "__orig_bases__",
    "__parameters__", "__type_params__", "_is_protocol",
    "_is_runtime_protocol", "__protocol_attrs__", "__qualname__",
    "__non_callable_proto_members__", "__classcell__", "_abc_impl",
    "__init_subclass__", "_protocol", "__orig_class__", "__final__",
    "__callable_proto_members_only__",
])


def _attributes_of(cls):
    found = set()
    for base in cls.__mro__[:-1]:
        if base.__name__ in ("Protocol", "Generic"):
            continue
        for name in [*base.__dict__,
                     *base.__dict__.get("__annotations__", {})]:
            if name not in _NOT_ATTRIBUTES:
                found.add(name)
    return found


def _no_init(self, *args, **kwargs):
    if type(self)._is_protocol:
        raise TypeError("Protocols cannot be instantiated")


class _ProtocolMeta(type(collections.abc.Sized)):
    def __subclasscheck__(cls, other):
        if cls is Protocol or not cls.__dict__.get("_is_protocol", False):
            return super().__subclasscheck__(other)
        if not isinstance(other, type):
            raise TypeError("issubclass() arg 1 must be a class")
        if not cls._is_runtime_protocol:
            raise TypeError("Instance and class checks can only be used with "
                            "@runtime_checkable protocols")
        values = sorted([name for name in cls.__protocol_attrs__
                         if not callable(getattr(cls, name, None))])
        if values:
            raise TypeError("Protocols with non-method members don't support "
                            "issubclass(). Non-method members: "
                            f"{str(values)[1:-1]}.")
        if super().__subclasscheck__(other):
            return True
        for name in cls.__protocol_attrs__:
            for base in other.__mro__:
                if name in base.__dict__:
                    if base.__dict__[name] is None:
                        return False
                    break
                if name in base.__dict__.get("__annotations__", {}):
                    break
            else:
                return False
        return True

    def __instancecheck__(cls, obj):
        if cls is Protocol or not cls.__dict__.get("_is_protocol", False):
            return super().__instancecheck__(obj)
        if not cls._is_runtime_protocol:
            raise TypeError("Instance and class checks can only be used with "
                            "@runtime_checkable protocols")
        if super().__instancecheck__(obj):
            return True
        for name in cls.__protocol_attrs__:
            try:
                value = getattr(obj, name)
            except AttributeError:
                return False
            if value is None and callable(getattr(cls, name, None)):
                return False
        return True


class Protocol(Generic, metaclass=_ProtocolMeta):
    """The class of classes that say what others must have."""

    __slots__ = ()
    _is_protocol = True
    _is_runtime_protocol = False

    def __init_subclass__(cls, *args, **kwargs):
        super().__init_subclass__(*args, **kwargs)
        if not cls.__dict__.get("_is_protocol", False):
            cls._is_protocol = Protocol in cls.__bases__
        if not cls._is_protocol:
            if cls.__init__ is _no_init:
                for base in cls.__mro__:
                    init = base.__dict__.get("__init__", _no_init)
                    if init is not _no_init:
                        cls.__init__ = init
                        break
                else:
                    cls.__init__ = object.__init__
            return
        for base in cls.__bases__:
            if not (base is object or base is Generic
                    or getattr(base, "_is_protocol", False)
                    or base.__module__ in ("collections.abc", "contextlib",
                                           "_collections_abc")):
                raise TypeError("Protocols can only inherit from other "
                                f"protocols, got {base!r}")
        cls._is_runtime_protocol = False
        cls.__protocol_attrs__ = _attributes_of(cls)
        if "__init__" not in cls.__dict__:
            cls.__init__ = _no_init


Generic._protocol = Protocol


def runtime_checkable(cls):
    if not is_protocol(cls):
        raise TypeError("@runtime_checkable can be only applied to protocol "
                        f"classes, got {cls!r}")
    cls._is_runtime_protocol = True
    return cls


@runtime_checkable
class SupportsInt(Protocol):
    __slots__ = ()

    def __int__(self) -> int:
        pass


@runtime_checkable
class SupportsFloat(Protocol):
    __slots__ = ()

    def __float__(self) -> float:
        pass


@runtime_checkable
class SupportsComplex(Protocol):
    __slots__ = ()

    def __complex__(self) -> complex:
        pass


@runtime_checkable
class SupportsBytes(Protocol):
    __slots__ = ()

    def __bytes__(self) -> bytes:
        pass


@runtime_checkable
class SupportsIndex(Protocol):
    __slots__ = ()

    def __index__(self) -> int:
        pass


@runtime_checkable
class SupportsAbs(Protocol[TypeVar("T_co", covariant=True)]):
    __slots__ = ()

    def __abs__(self):
        pass


@runtime_checkable
class SupportsRound(Protocol[TypeVar("T_co", covariant=True)]):
    __slots__ = ()

    def __round__(self, ndigits: int = 0):
        pass


# ---------------------------------------------------------------- tuples and dicts with names

def _named_tuple(name, types, defaults, module):
    types = {n: _type_check(t, f"field {n} annotation must be a type")
             for n, t in types}
    nt = collections.namedtuple(name, list(types), defaults=defaults,
                                module=module)
    nt.__annotations__ = types
    nt.__new__.__annotations__ = types
    return nt


class _NamedTupleMeta(type):
    def __new__(cls, typename, bases, ns):
        for base in bases:
            if base is not _NamedTuple and base is not Generic:
                raise TypeError("can only inherit from a NamedTuple type and "
                                "Generic")
        bases = tuple([tuple if x is _NamedTuple else x for x in bases])
        types = ns.get("__annotations__", {})
        given = []
        for name in types:
            if name in ns:
                given.append(name)
            elif given:
                raise TypeError(f"Non-default namedtuple field {name} cannot "
                                "follow default field"
                                f"{'s' if len(given) > 1 else ''} "
                                f"{', '.join(given)}")
        nt = _named_tuple(typename, types.items(), [ns[n] for n in given],
                          ns["__module__"])
        nt.__bases__ = bases
        if Generic in bases:
            nt.__class_getitem__ = classmethod(
                Generic.__class_getitem__.__func__)
        for key, value in ns.items():
            if key in ("__new__", "__init__", "__slots__", "__getnewargs__",
                       "_fields", "_field_defaults", "_field_types", "_make",
                       "_replace", "_asdict", "_source"):
                raise AttributeError("Cannot overwrite NamedTuple attribute "
                                     + key)
            if key not in ("__name__", "__module__", "__qualname__",
                           "__annotations__") and key not in nt._fields:
                setattr(nt, key, value)
                tell = getattr(type(value), "__set_name__", None)
                if tell:
                    tell(value, nt, key)
        nt.__qualname__ = ns.get("__qualname__", typename)
        if Generic in bases:
            nt.__init_subclass__()
        return nt


_NamedTuple = type.__new__(_NamedTupleMeta, "NamedTuple", (), {})


def NamedTuple(typename, fields=None, /, **kwargs):
    if fields is None:
        fields = kwargs.items()
    nt = _named_tuple(typename, fields, (),
                      sys._getframe(1).f_globals["__name__"])
    nt.__orig_bases__ = (NamedTuple,)
    return nt


NamedTuple.__mro_entries__ = lambda bases: (_NamedTuple,)


class _TypedDictMeta(type):
    def __new__(cls, name, bases, ns, total=True):
        for base in bases:
            if type(base) is not _TypedDictMeta and base is not Generic:
                raise TypeError("cannot inherit from both a TypedDict type "
                                "and a non-TypedDict base class")
        generic = (Generic,) if any([issubclass(b, Generic) for b in bases]) \
            else ()
        made = type.__new__(_TypedDictMeta, name, (*generic, dict), ns)
        made.__annotations__ = found = {}
        required = set()
        optional = set()
        frozen = set()
        mutable = set()
        for base in bases:
            found.update(base.__dict__.get("__annotations__", {}))
            required |= base.__dict__.get("__required_keys__", set())
            optional |= base.__dict__.get("__optional_keys__", set())
            frozen |= base.__dict__.get("__readonly_keys__", set())
            mutable |= base.__dict__.get("__mutable_keys__", set())
        msg = "TypedDict('Name', {f0: t0, f1: t1, ...}); each t must be a type"
        for key, value in ns.get("__annotations__", {}).items():
            value = _type_check(value, msg, True, ns["__module__"])
            found[key] = value
            marks = _marks_of(value)
            if "Required" in marks or total and "NotRequired" not in marks:
                required.add(key)
                optional.discard(key)
            else:
                optional.add(key)
                required.discard(key)
            (frozen if "ReadOnly" in marks else mutable).add(key)
        made.__required_keys__ = frozenset(required)
        made.__optional_keys__ = frozenset(optional)
        made.__readonly_keys__ = frozenset(frozen)
        made.__mutable_keys__ = frozenset(mutable)
        made.__total__ = total
        return made

    def __call__(cls, /, *args, **kwargs):
        return dict(*args, **kwargs)

    def __subclasscheck__(cls, other):
        raise TypeError("TypedDict does not support instance and class checks")

    __instancecheck__ = __subclasscheck__


def _marks_of(value):
    marks = []
    while True:
        if isinstance(value, _AnnotatedAlias):
            value = value.__origin__
        elif isinstance(value, _GenericAlias) \
                and value._name in ("Required", "NotRequired", "ReadOnly"):
            marks.append(value._name)
            value = value.__args__[0]
        else:
            return marks


def TypedDict(typename, fields=None, /, *, total=True):
    ns = {"__annotations__": dict({} if fields is None else fields),
          "__module__": sys._getframe(1).f_globals["__name__"]}
    made = _TypedDictMeta(typename, (), ns, total=total)
    made.__orig_bases__ = (TypedDict,)
    return made


_TypedDict = type.__new__(_TypedDictMeta, "TypedDict", (), {})
TypedDict.__mro_entries__ = lambda bases: (_TypedDict,)


# ---------------------------------------------------------------- files

AnyStr = TypeVar("AnyStr", bytes, str)
AnyStr.__module__ = "typing"


class IO(Generic[AnyStr]):
    """The type of files, for annotations."""

    __slots__ = ()


class BinaryIO(IO[bytes]):
    __slots__ = ()


class TextIO(IO[str]):
    __slots__ = ()


from re import Match as _Match, Pattern as _Pattern

Pattern = _SpecialGenericAlias(_Pattern, 1, name="Pattern")
Match = _SpecialGenericAlias(_Match, 1, name="Match")
