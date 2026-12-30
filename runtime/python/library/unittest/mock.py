"""Things that stand for others while something is tested: they take every
call, give what they are told to give, and remember how they were used."""

import asyncio
import builtins
import inspect
import sys
from asyncio import iscoroutinefunction
from functools import partial
from unittest.util import safe_repr

__all__ = (
    "Mock", "MagicMock", "patch", "sentinel", "DEFAULT", "ANY", "call",
    "create_autospec", "AsyncMock", "ThreadingMock", "FILTER_DIR",
    "NonCallableMock", "NonCallableMagicMock", "mock_open", "PropertyMock",
    "seal")

FILTER_DIR = True


# ------------------------------------------------------------ single values

class _SentinelObject:
    """A thing that is only itself."""

    def __init__(self, name):
        self.name = name

    def __repr__(self):
        return "sentinel." + self.name

    def __reduce__(self):
        return "sentinel." + self.name


class _Sentinel:
    def __init__(self):
        self._sentinels = {}

    def __getattr__(self, name):
        if name == "__bases__":
            raise AttributeError
        return self._sentinels.setdefault(name, _SentinelObject(name))


sentinel = _Sentinel()
DEFAULT = sentinel.DEFAULT
_missing = sentinel.MISSING
_deleted = sentinel.DELETED


class _ANY:
    """Equal to everything."""

    def __eq__(self, other):
        return True

    def __ne__(self, other):
        return False

    def __repr__(self):
        return "<ANY>"


ANY = _ANY()


class InvalidSpecError(Exception):
    pass


# ------------------------------------------------------------ calls

def _shown_call(name, args, kwargs):
    parts = [repr(x) for x in args]
    parts += [f"{k}={v!r}" for k, v in kwargs.items()]
    return f"{name}({', '.join(parts)})"


class _Call(tuple):
    """A call: (name, args, kwargs), and equal to tuples that leave out what
    is empty."""

    def __new__(cls, value=(), name="", parent=None, two=False, from_kall=True):
        args = ()
        kwargs = {}
        size = len(value)
        if size == 3:
            name, args, kwargs = value
        elif size == 2:
            first, second = value
            if isinstance(first, str):
                name = first
                if isinstance(second, tuple):
                    args = second
                else:
                    kwargs = second
            else:
                args, kwargs = first, second
        elif size == 1:
            value, = value
            if isinstance(value, str):
                name = value
            elif isinstance(value, tuple):
                args = value
            else:
                kwargs = value
        if two:
            return tuple.__new__(cls, (args, kwargs))
        return tuple.__new__(cls, (name, args, kwargs))

    def __init__(self, value=(), name=None, parent=None, two=False,
                 from_kall=True):
        self._mock_name = name
        self._mock_parent = parent
        self._mock_from_kall = from_kall

    def __eq__(self, other):
        try:
            size = len(other)
        except TypeError:
            return NotImplemented
        if len(self) == 2:
            name, (args, kwargs) = "", self
        else:
            name, args, kwargs = self
        if getattr(self, "_mock_parent", None) and \
                getattr(other, "_mock_parent", None) and \
                self._mock_parent != other._mock_parent:
            return False
        other_name = ""
        if size == 0:
            other_args, other_kwargs = (), {}
        elif size == 3:
            other_name, other_args, other_kwargs = other
        elif size == 1:
            value, = other
            other_args, other_kwargs = (), {}
            if isinstance(value, tuple):
                other_args = value
            elif isinstance(value, str):
                other_name = value
            else:
                other_kwargs = value
        elif size == 2:
            first, second = other
            if isinstance(first, str):
                other_name = first
                if isinstance(second, tuple):
                    other_args, other_kwargs = second, {}
                else:
                    other_args, other_kwargs = (), second
            else:
                other_args, other_kwargs = first, second
        else:
            return False
        if name and other_name != name:
            return False
        # The other way round, so that ANY counts for more than a mistake.
        return (other_args, other_kwargs) == (args, kwargs)

    __ne__ = object.__ne__

    def __hash__(self):
        return tuple.__hash__(self)

    def __call__(self, /, *args, **kwargs):
        if self._mock_name is None:
            return _Call(("", args, kwargs), name="()")
        name = self._mock_name + "()"
        return _Call((self._mock_name, args, kwargs), name=name, parent=self)

    def __getattr__(self, attr):
        if self._mock_name is None:
            return _Call(name=attr, from_kall=False)
        return _Call(name=f"{self._mock_name}.{attr}", parent=self,
                     from_kall=False)

    def __getattribute__(self, attr):
        if attr in ("count", "index"):
            raise AttributeError
        return tuple.__getattribute__(self, attr)

    def _both(self):
        if len(self) == 2:
            return self
        _, args, kwargs = self
        return args, kwargs

    @property
    def args(self):
        return self._both()[0]

    @property
    def kwargs(self):
        return self._both()[1]

    def __repr__(self):
        if not self._mock_from_kall:
            name = self._mock_name or "call"
            return "call" + name if name.startswith("()") else name
        name = "call"
        if len(self) == 2:
            args, kwargs = self
        else:
            name, args, kwargs = self
            if not name:
                name = "call"
            elif name.startswith("()"):
                name = "call" + name
            else:
                name = "call." + name
        return _shown_call(name, args, kwargs)

    def call_list(self):
        """All calls that a chain such as call(1).foo(2) has."""
        found = []
        one = self
        while one is not None:
            if one._mock_from_kall:
                found.append(one)
            one = one._mock_parent
        return _CallList(reversed(found))


call = _Call(from_kall=False)


class _CallList(list):
    def __contains__(self, value):
        if not isinstance(value, list):
            return list.__contains__(self, value)
        size = len(value)
        return any(self[i:i + size] == value
                   for i in range(len(self) - size + 1))

    def __repr__(self):
        import pprint
        return pprint.pformat(list(self))


# ------------------------------------------------------------ what a spec says

def _is_exception(x):
    return isinstance(x, BaseException) or \
        isinstance(x, type) and issubclass(x, BaseException)


def _is_mock(x):
    return issubclass(type(x), NonCallableMock)


def _is_async(x):
    if _is_mock(x) and not isinstance(x, AsyncMock):
        return False
    if hasattr(x, "__func__"):
        x = x.__func__
    return iscoroutinefunction(x) or inspect.isawaitable(x)


def _callable(x):
    if isinstance(x, type):
        return True
    if isinstance(x, (staticmethod, classmethod)):
        return _callable(x.__func__)
    return getattr(x, "__call__", None) is not None


def _signature_of(spec, as_instance, skip_first):
    """How it can be called, or None when nobody knows."""
    if isinstance(spec, type) and not as_instance:
        spec = spec.__init__
        skip_first = True
    elif isinstance(spec, (classmethod, staticmethod)):
        if isinstance(spec, classmethod):
            skip_first = True
        spec = spec.__func__
    elif not isinstance(spec, (type(_is_mock), type(ANY.__eq__))):
        try:
            spec = spec.__call__
        except AttributeError:
            return None
    try:
        found = inspect.signature(spec)
    except (ValueError, TypeError):
        return None
    if skip_first and not hasattr(spec, "__self__"):
        found = found.replace(parameters=list(found.parameters.values())[1:])
    return found


# ------------------------------------------------------------ mocks

def _delegating(name):
    """What a mock may keep itself or in the mock that stands for a
    function."""
    kept = "_mock_" + name

    def get(self):
        other = self._mock_delegate
        return getattr(self, kept) if other is None else getattr(other, name)

    def put(self, value):
        other = self._mock_delegate
        if other is None:
            self.__dict__[kept] = value
        else:
            setattr(other, name, value)

    return property(get, put)


_no_assertions = {
    name[len("assert_"):] for name in (
        "assert_called", "assert_called_with", "assert_called_once",
        "assert_called_once_with", "assert_any_call", "assert_has_calls",
        "assert_not_called")}
_like_assertions = "assert", "assret", "asert", "aseert", "assrt"


class NonCallableMock:
    """A mock that cannot be called itself."""

    def __new__(cls, /, *args, **kw):
        # Each one has a class of its own, for its methods such as __len__.
        kinds = (cls,)
        if not issubclass(cls, AsyncMockMixin):
            spec = kw.get("spec_set") or kw.get("spec") or (args[0] if args else None)
            if spec is not None and not isinstance(spec, list) and \
                    not isinstance(spec, type) and _is_async(spec):
                kinds = (AsyncMockMixin, cls)
        new = type(cls.__name__, kinds, {"__doc__": cls.__doc__})
        return object.__new__(new)

    def __init__(self, spec=None, wraps=None, name=None, spec_set=None,
                 parent=None, _spec_state=None, _new_name="", _new_parent=None,
                 _spec_as_instance=False, _eat_self=None, unsafe=False,
                 **kwargs):
        if _new_parent is None:
            _new_parent = parent
        kept = self.__dict__
        kept["_mock_parent"] = parent
        kept["_mock_name"] = name
        kept["_mock_new_name"] = _new_name
        kept["_mock_new_parent"] = _new_parent
        kept["_mock_sealed"] = False
        if spec_set is not None:
            spec = spec_set
            spec_set = True
        if _eat_self is None:
            _eat_self = parent is not None
        self._mock_add_spec(spec, spec_set, _spec_as_instance, _eat_self)
        kept["_mock_children"] = {}
        kept["_mock_wraps"] = wraps
        kept["_mock_delegate"] = None
        kept["_mock_called"] = False
        kept["_mock_call_args"] = None
        kept["_mock_call_count"] = 0
        kept["_mock_call_args_list"] = _CallList()
        kept["_mock_mock_calls"] = _CallList()
        kept["method_calls"] = _CallList()
        kept["_mock_unsafe"] = unsafe
        kept.setdefault("_mock_return_value", DEFAULT)
        kept.setdefault("_mock_side_effect", None)
        self._mock_begin()
        if kwargs:
            self.configure_mock(**kwargs)

    def _mock_begin(self):
        pass

    def attach_mock(self, mock, attribute):
        inner = _inner(mock)
        inner._mock_parent = None
        inner._mock_new_parent = None
        inner._mock_name = ""
        inner._mock_new_name = None
        setattr(self, attribute, mock)

    def mock_add_spec(self, spec, spec_set=False):
        self._mock_add_spec(spec, spec_set)

    def _mock_add_spec(self, spec, spec_set, _spec_as_instance=False,
                       _eat_self=False):
        if _is_mock(spec):
            raise InvalidSpecError(
                f"Cannot spec a Mock object. [object={spec!r}]")
        kind = signature = None
        asyncs = []
        if spec is not None and not isinstance(spec, (list, tuple)):
            kind = spec if isinstance(spec, type) else type(spec)
            signature = _signature_of(spec, _spec_as_instance, _eat_self)
            names = dir(spec)
            for name in names:
                known = getattr(spec, name, None)
                if known is not None and _is_async(known):
                    asyncs.append(name)
            spec = names
        kept = self.__dict__
        kept["_spec_class"] = kind
        kept["_spec_set"] = spec_set
        kept["_spec_signature"] = signature
        kept["_mock_methods"] = spec
        kept["_spec_asyncs"] = asyncs

    called = _delegating("called")
    call_count = _delegating("call_count")
    call_args = _delegating("call_args")
    call_args_list = _delegating("call_args_list")
    mock_calls = _delegating("mock_calls")

    @property
    def return_value(self):
        """What a call gives."""
        value = self._mock_return_value
        if self._mock_delegate is not None:
            value = self._mock_delegate.return_value
        if value is DEFAULT and self._mock_wraps is None:
            value = self._get_child_mock(_new_parent=self, _new_name="()")
            self.return_value = value
        return value

    @return_value.setter
    def return_value(self, value):
        if self._mock_delegate is not None:
            self._mock_delegate.return_value = value
        else:
            self.__dict__["_mock_return_value"] = value
            _take_in(self, value, None, "()")

    @property
    def __class__(self):
        if self._spec_class is None:
            return type(self)
        return self._spec_class

    @property
    def side_effect(self):
        """An exception, a function that is called instead, or a list of what
        the calls give one after the other."""
        other = self._mock_delegate
        if other is None:
            return self._mock_side_effect
        value = other.side_effect
        if (value is not None and not callable(value) and
                not isinstance(value, _MockIter) and not _is_exception(value)):
            value = _MockIter(value)
            other.side_effect = value
        return value

    @side_effect.setter
    def side_effect(self, value):
        value = _as_iterator(value)
        other = self._mock_delegate
        if other is None:
            self.__dict__["_mock_side_effect"] = value
        else:
            other.side_effect = value

    def reset_mock(self, visited=None, *, return_value=False,
                   side_effect=False):
        if visited is None:
            visited = []
        if id(self) in visited:
            return
        visited.append(id(self))
        self.called = False
        self.call_args = None
        self.call_count = 0
        self.mock_calls = _CallList()
        self.call_args_list = _CallList()
        self.method_calls = _CallList()
        if return_value:
            self.__dict__["_mock_return_value"] = DEFAULT
        if side_effect:
            self.__dict__["_mock_side_effect"] = None
        for child in self._mock_children.values():
            if isinstance(child, _SpecState) or child is _deleted:
                continue
            child.reset_mock(visited, return_value=return_value,
                             side_effect=side_effect)
        value = self._mock_return_value
        if _is_mock(value) and value is not self:
            value.reset_mock(visited)

    def configure_mock(self, /, **kwargs):
        # First what is nearer, so that a return_value is there when it gets
        # attributes.
        for name, value in sorted(kwargs.items(), key=lambda x: x[0].count(".")):
            *way, last = name.split(".")
            x = self
            for part in way:
                x = getattr(x, part)
            setattr(x, last, value)

    def __getattr__(self, name):
        if name in ("_mock_methods", "_mock_unsafe"):
            raise AttributeError(name)
        methods = self._mock_methods
        if methods is not None:
            if name not in methods or name in _ALL_MAGICS:
                raise AttributeError(f"Mock object has no attribute {name!r}")
        elif _is_magic(name):
            raise AttributeError(name)
        if not self._mock_unsafe and (not methods or name not in methods):
            if name.startswith(_like_assertions) or name in _no_assertions:
                raise AttributeError(
                    f"{name!r} is not a valid assertion. Use a spec "
                    f"for the mock if {name!r} is meant to be an attribute.")
        found = self._mock_children.get(name)
        if found is _deleted:
            raise AttributeError(name)
        if found is None:
            wraps = None
            if self._mock_wraps is not None:
                wraps = getattr(self._mock_wraps, name)
            found = self._get_child_mock(parent=self, name=name, wraps=wraps,
                                         _new_name=name, _new_parent=self)
            self._mock_children[name] = found
        elif isinstance(found, _SpecState):
            found = create_autospec(
                found.spec, found.spec_set, found.instance, found.parent,
                found.name)
            self._mock_children[name] = found
        return found

    def _extract_mock_name(self):
        parts = [self._mock_new_name]
        parent = self._mock_new_parent
        last = self
        dot = "." if parts != ["()"] else ""
        seen = set()
        while parent is not None:
            last = parent
            parts.append(parent._mock_new_name + dot)
            dot = "." if parent._mock_new_name != "()" else ""
            parent = parent._mock_new_parent
            if id(parent) in seen:
                break
            seen.add(id(parent))
        parts = parts[::-1]
        first = last._mock_name or "mock"
        if len(parts) > 1 and parts[1] not in ("()", "()."):
            first += "."
        parts[0] = first
        return "".join(parts)

    def __repr__(self):
        name = self._extract_mock_name()
        shown = "" if name in ("mock", "mock.") else f" name={name!r}"
        spec = ""
        if self._spec_class is not None:
            word = "spec_set" if self._spec_set else "spec"
            spec = f" {word}={self._spec_class.__name__!r}"
        return f"<{type(self).__name__}{shown}{spec} id='{id(self)}'>"

    def __dir__(self):
        if not FILTER_DIR:
            return object.__dir__(self)
        extras = self._mock_methods or []
        names = dir(type(self))
        own = [x for x in self.__dict__ if not x.startswith("_mock_") and
               not x.startswith("_spec_")]
        children = [k for k, v in self._mock_children.items() if v is not _deleted]
        names = [x for x in names if not x.startswith("_")]
        own = [x for x in own if not x.startswith("_") or _is_magic(x)]
        return sorted(set(extras + names + own + children))

    def __setattr__(self, name, value):
        if name in _OWN:
            # What the properties of the class keep.
            object.__setattr__(self, name, value)
            return
        methods = self._mock_methods
        if self._spec_set and methods is not None and name not in methods and \
                name not in self.__dict__:
            raise AttributeError(f"Mock object has no attribute '{name}'")
        if name in _UNSUPPORTED:
            raise AttributeError(f"Attempting to set unsupported magic method "
                                 f"{name!r}.")
        if name in _ALL_MAGICS:
            if methods is not None and name not in methods:
                raise AttributeError(f"Mock object has no attribute '{name}'")
            if not _is_mock(value):
                setattr(type(self), name, _as_method(value))
                original = value
                value = lambda *args, **kw: original(self, *args, **kw)
            else:
                _take_in(self, value, None, name)
                setattr(type(self), name, value)
                self._mock_children[name] = value
        elif name == "__class__":
            self.__dict__["_spec_class"] = value
            return
        elif _take_in(self, value, name, name):
            self._mock_children[name] = value
        if self._mock_sealed and not hasattr(self, name):
            raise AttributeError(f"Cannot set {self._extract_mock_name()}.{name}")
        if isinstance(value, PropertyMock):
            self.__dict__[name] = value
            return
        object.__setattr__(self, name, value)

    def __delattr__(self, name):
        if name in _ALL_MAGICS and name in type(self).__dict__:
            delattr(type(self), name)
            if name not in self.__dict__:
                return
        found = self._mock_children.get(name, _missing)
        if name in self.__dict__:
            object.__delattr__(self, name)
        elif found is _deleted:
            raise AttributeError(name)
        if found is not _missing:
            del self._mock_children[name]
        self._mock_children[name] = _deleted

    def _format_mock_call_signature(self, args, kwargs):
        return _shown_call(self._mock_name or "mock", args, kwargs)

    def _format_mock_failure_message(self, args, kwargs, action="call"):
        expected = self._format_mock_call_signature(args, kwargs)
        actual = self._format_mock_call_signature(*self.call_args)
        return f"expected {action} not found.\nExpected: {expected}\n  Actual: {actual}"

    def _signature_from_name(self, name):
        """How the method can be called that a call in mock_calls names."""
        if not name:
            return self._spec_signature
        children = self._mock_children
        found = None
        for part in name.replace("()", "").split("."):
            child = children.get(part)
            if child is None or isinstance(child, _SpecState) or child is _deleted:
                break
            child = _inner(child)
            children = child._mock_children
            found = child._spec_signature
        return found

    def _call_matcher(self, one):
        """What a call is compared by: with a known signature it does not
        matter whether an argument is given by its name."""
        signature = self._spec_signature
        if isinstance(one, tuple) and len(one) > 2:
            signature = self._signature_from_name(one[0])
        if signature is None:
            return one
        name = ""
        if len(one) == 2:
            args, kwargs = one
        else:
            name, args, kwargs = one
        try:
            bound = signature.bind(*args, **kwargs)
        except TypeError as error:
            return error.with_traceback(None)
        return call(name, bound.args, bound.kwargs)

    def _calls_repr(self):
        if not self.mock_calls:
            return ""
        return f"\nCalls: {safe_repr(self.mock_calls)}."

    def assert_not_called(self):
        if self.call_count:
            raise AssertionError(
                f"Expected '{self._mock_name or 'mock'}' to not have been "
                f"called. Called {self.call_count} times.{self._calls_repr()}")

    def assert_called(self):
        if not self.call_count:
            raise AssertionError(
                f"Expected '{self._mock_name or 'mock'}' to have been called.")

    def assert_called_once(self):
        if self.call_count != 1:
            raise AssertionError(
                f"Expected '{self._mock_name or 'mock'}' to have been called "
                f"once. Called {self.call_count} times.{self._calls_repr()}")

    def assert_called_with(self, /, *args, **kwargs):
        if self.call_args is None:
            expected = self._format_mock_call_signature(args, kwargs)
            raise AssertionError("expected call not found.\nExpected: "
                                 f"{expected}\n  Actual: not called.")
        expected = self._call_matcher(_Call((args, kwargs), two=True))
        if self._call_matcher(self.call_args) != expected:
            cause = expected if isinstance(expected, Exception) else None
            raise AssertionError(
                self._format_mock_failure_message(args, kwargs)) from cause

    def assert_called_once_with(self, /, *args, **kwargs):
        if self.call_count != 1:
            raise AssertionError(
                f"Expected '{self._mock_name or 'mock'}' to be called once. "
                f"Called {self.call_count} times.{self._calls_repr()}")
        return self.assert_called_with(*args, **kwargs)

    def assert_has_calls(self, calls, any_order=False):
        expected = [self._call_matcher(x) for x in calls]
        cause = next((x for x in expected if isinstance(x, Exception)), None)
        all_calls = _CallList(self._call_matcher(x) for x in self.mock_calls)
        if not any_order:
            if expected not in all_calls:
                problem = "Calls not found."
                if cause is not None:
                    problem = ("Error processing expected calls.\nErrors: "
                               f"{[x if isinstance(x, Exception) else None for x in expected]}")
                raise AssertionError(
                    f"{problem}\nExpected: {_CallList(calls)}\n"
                    f"  Actual: {safe_repr(self.mock_calls)}") from cause
            return
        left = list(all_calls)
        not_found = []
        for one in expected:
            try:
                left.remove(one)
            except ValueError:
                not_found.append(one)
        if not_found:
            raise AssertionError(
                f"{self._mock_name or 'mock'!r} does not contain all of "
                f"{tuple(not_found)!r} in its call list, found {left!r} "
                "instead") from cause

    def assert_any_call(self, /, *args, **kwargs):
        expected = self._call_matcher(_Call((args, kwargs), two=True))
        cause = expected if isinstance(expected, Exception) else None
        actual = [self._call_matcher(x) for x in self.call_args_list]
        if cause or not any(expected == x for x in actual):
            shown = self._format_mock_call_signature(args, kwargs)
            raise AssertionError(f"{shown} call not found") from cause

    def _get_child_mock(self, /, **kw):
        """The mock for an attribute or for what a call gives."""
        name = kw.get("_new_name")
        if self._mock_sealed:
            where = f".{kw['name']}" if "name" in kw else "()"
            raise AttributeError(self._extract_mock_name() + where)
        if name in self.__dict__["_spec_asyncs"]:
            return AsyncMock(**kw)
        kind = type(self)
        if issubclass(kind, MagicMock) and name in _ASYNC_METHOD_MAGICS:
            return AsyncMock(**kw)
        if issubclass(kind, AsyncMockMixin):
            if name in _ALL_SYNC_MAGICS or (
                    self._mock_methods and name in self._mock_methods):
                return MagicMock(**kw)
            return AsyncMock(**kw)
        if not issubclass(kind, CallableMixin):
            if issubclass(kind, NonCallableMagicMock):
                return MagicMock(**kw)
            return Mock(**kw)
        for x in kind.__mro__[1:]:
            if x is not AsyncMockMixin:
                return x(**kw)


_OWN = {"return_value", "side_effect", "called", "call_count", "call_args",
        "call_args_list", "mock_calls", "_mock_parent", "_mock_name",
        "_mock_new_name", "_mock_new_parent", "_mock_sealed", "method_calls",
        "_mock_delegate", "_mock_wraps", "_mock_return_value",
        "_mock_side_effect", "_mock_methods", "_mock_unsafe",
        "_mock_children", "_spec_class", "_spec_set", "_spec_signature",
        "await_count", "await_args", "await_args_list", "__name__",
        "__qualname__"}


class _MockIter:
    def __init__(self, values):
        self._values = iter(values)

    def __iter__(self):
        return self

    def __next__(self):
        return next(self._values)


def _as_iterator(value):
    if value is None or _is_exception(value) or _callable(value):
        return value
    try:
        return iter(value)
    except TypeError:
        return value


def _inner(x):
    """The mock of a function that create_autospec has made."""
    if isinstance(x, type(_is_mock)) and hasattr(x, "mock"):
        return x.mock
    return x


def _take_in(parent, value, name, new_name):
    """A mock without a parent becomes a part of this one, when it is not
    this one itself."""
    value = _inner(value)
    if not _is_mock(value):
        return False
    if (value._mock_name or value._mock_new_name or
            value._mock_parent is not None or
            value._mock_new_parent is not None):
        return False
    above = parent
    while above is not None:
        if above is value:
            return False
        above = above._mock_new_parent
    if new_name:
        value._mock_new_parent = parent
        value._mock_new_name = new_name
    if name:
        value._mock_parent = parent
        value._mock_name = name
    return True


class CallableMixin(NonCallableMock):
    def __init__(self, spec=None, side_effect=None, return_value=DEFAULT,
                 wraps=None, name=None, spec_set=None, parent=None,
                 _spec_state=None, _new_name="", _new_parent=None, **kwargs):
        self.__dict__["_mock_return_value"] = return_value
        NonCallableMock.__init__(self, spec, wraps, name, spec_set, parent,
                                 _spec_state, _new_name, _new_parent, **kwargs)
        self.side_effect = side_effect

    def _mock_check_sig(self, /, *args, **kwargs):
        pass

    def __call__(self, /, *args, **kwargs):
        self._mock_check_sig(*args, **kwargs)
        self._increment_mock_call(*args, **kwargs)
        return self._mock_call(*args, **kwargs)

    def _mock_call(self, /, *args, **kwargs):
        return self._execute_mock_call(*args, **kwargs)

    def _increment_mock_call(self, /, *args, **kwargs):
        self.called = True
        self.call_count += 1
        this = _Call((args, kwargs), two=True)
        self.call_args = this
        self.call_args_list.append(this)
        # All above this one hear of the call, too.
        named = self._mock_parent is not None
        method_name = self._mock_name
        name = self._mock_new_name
        is_call = name == "()"
        self.mock_calls.append(_Call(("", args, kwargs)))
        above = self._mock_new_parent
        while above is not None:
            if named:
                above.method_calls.append(_Call((method_name, args, kwargs)))
                named = above._mock_parent is not None
                if named:
                    method_name = f"{above._mock_name}.{method_name}"
            above.mock_calls.append(_Call((name, args, kwargs)))
            if above._mock_new_name:
                dot = "" if is_call else "."
                is_call = above._mock_new_name == "()"
                name = above._mock_new_name + dot + name
            above = above._mock_new_parent

    def _execute_mock_call(self, /, *args, **kwargs):
        effect = self.side_effect
        if effect is not None:
            if _is_exception(effect):
                raise effect
            if not _callable(effect):
                result = next(effect)
                if _is_exception(result):
                    raise result
            else:
                result = effect(*args, **kwargs)
            if result is not DEFAULT:
                return result
        if self._mock_return_value is not DEFAULT:
            return self.return_value
        if self._mock_delegate and self._mock_delegate.return_value is not DEFAULT:
            return self._mock_delegate.return_value
        if self._mock_wraps is not None:
            return self._mock_wraps(*args, **kwargs)
        return self.return_value


class Mock(CallableMixin):
    """Takes every call and has every attribute."""


# ------------------------------------------------------------ methods such as __len__

_NUMERIC = ("add sub mul matmul truediv floordiv mod lshift rshift and xor or "
            "pow").split()
_PLAIN = ("lt gt le ge eq ne getitem setitem delitem len contains str sizeof "
          "enter exit divmod rdivmod neg pos abs invert complex int float "
          "index round trunc floor ceil bool next fspath aiter").split()
_MORE = ("hash str sizeof repr dir format subclasses reversed missing "
         "getformat reduce reduce_ex getinitargs getnewargs getstate "
         "setstate get set delete").split()


def _around(names):
    return {f"__{x}__" for x in names}


_ASYNC_METHOD_MAGICS = {"__aenter__", "__aexit__", "__anext__"}
_ALL_SYNC_MAGICS = (_around(_PLAIN) | _around(_NUMERIC) |
                    _around(["r" + x for x in _NUMERIC]) |
                    _around(["i" + x for x in _NUMERIC]) |
                    _around(["hash", "str", "sizeof", "iter"]))
_MAGICS = _ALL_SYNC_MAGICS | _ASYNC_METHOD_MAGICS
_ALL_MAGICS = _MAGICS | _around(_MORE) | {"__call__"} - {"__call__"}
_UNSUPPORTED = {"__getattr__", "__setattr__", "__init__", "__new__",
                "__prepare__", "__instancecheck__", "__subclasscheck__",
                "__del__"}

_RETURNS = {
    "__hash__": lambda self: object.__hash__(self),
    "__str__": lambda self: object.__str__(self),
    "__sizeof__": lambda self: object.__sizeof__(self),
    "__fspath__": lambda self: (f"{type(self).__name__}/"
                                f"{self._extract_mock_name()}/{id(self)}"),
}
_GIVES = {
    "__lt__": NotImplemented, "__gt__": NotImplemented,
    "__le__": NotImplemented, "__ge__": NotImplemented, "__int__": 1,
    "__contains__": False, "__len__": 0, "__exit__": False, "__complex__": 1j,
    "__float__": 1.0, "__bool__": True, "__index__": 1,
    "__aexit__": False}


def _is_magic(name):
    return f"__{name[2:-2]}__" == name


def _as_method(function):
    if isinstance(function, type(_is_mock)):
        return function

    def method(self, /, *args, **kw):
        return function(self, *args, **kw)
    return method


def _equal_to(self):
    def compare(other):
        value = self.__eq__._mock_return_value
        if value is not DEFAULT:
            return value
        return True if self is other else NotImplemented
    return compare


def _different_from(self):
    def compare(other):
        if self.__ne__._mock_return_value is not DEFAULT:
            return DEFAULT
        return False if self is other else NotImplemented
    return compare


def _iterating(self):
    def begin():
        value = self.__iter__._mock_return_value
        return iter([]) if value is DEFAULT else iter(value)
    return begin


def _async_iterating(self):
    def begin():
        value = self.__aiter__._mock_return_value
        return _AsyncIterator(iter([])) if value is DEFAULT else \
            _AsyncIterator(iter(value))
    return begin


_SIDE_EFFECTS = {"__eq__": _equal_to, "__ne__": _different_from,
                 "__iter__": _iterating, "__aiter__": _async_iterating}


def _set_usual(mock, method, name):
    """What the methods of a MagicMock give before anybody says something
    else."""
    value = _GIVES.get(name, DEFAULT)
    if value is not DEFAULT:
        method.return_value = value
        return
    make = _RETURNS.get(name)
    if make is not None:
        method.return_value = make(mock)
        return
    make = _SIDE_EFFECTS.get(name)
    if make is not None:
        method.side_effect = make(mock)


class _MagicProxy:
    """Makes the mock for a method such as __len__ when somebody asks."""

    def __init__(self, name, parent):
        self.name = name
        self.parent = parent

    def create_mock(self):
        name = self.name
        parent = self.parent
        found = parent._get_child_mock(name=name, _new_name=name,
                                       _new_parent=parent)
        setattr(parent, name, found)
        _set_usual(parent, found, name)
        return found

    def __get__(self, obj, _type=None):
        return self.create_mock()


class MagicMixin(NonCallableMock):
    def _mock_begin(self):
        self._mock_set_magics()

    def _mock_set_magics(self):
        names = _MAGICS
        methods = getattr(self, "_mock_methods", None)
        kind = type(self)
        if methods is not None:
            names = names & set(methods)
            for name in _MAGICS - names:
                if name in kind.__dict__:
                    delattr(self, name)
        for name in names:
            setattr(kind, name, _MagicProxy(name, self))


class NonCallableMagicMock(MagicMixin, NonCallableMock):
    def mock_add_spec(self, spec, spec_set=False):
        self._mock_add_spec(spec, spec_set)
        self._mock_set_magics()


class MagicMock(MagicMixin, Mock):
    """A Mock that also has methods such as __len__ and __iter__."""

    def mock_add_spec(self, spec, spec_set=False):
        self._mock_add_spec(spec, spec_set)
        self._mock_set_magics()

    def reset_mock(self, /, *args, return_value=False, **kwargs):
        super().reset_mock(*args, return_value=return_value, **kwargs)
        if return_value:
            for name in _GIVES:
                found = self._mock_children.get(name)
                if found is not None and found is not _deleted:
                    _set_usual(self, found, name)


# ------------------------------------------------------------ async

class AsyncMockMixin(NonCallableMock):
    await_count = _delegating("await_count")
    await_args = _delegating("await_args")
    await_args_list = _delegating("await_args_list")

    def _mock_begin(self):
        super()._mock_begin()
        kept = self.__dict__
        kept["_is_coroutine"] = True
        kept["_mock_await_count"] = 0
        kept["_mock_await_args"] = None
        kept["_mock_await_args_list"] = _CallList()

    async def _execute_mock_call(self, /, *args, **kwargs):
        this = _Call((args, kwargs), two=True)
        self.await_count += 1
        self.await_args = this
        self.await_args_list.append(this)
        effect = self.side_effect
        if effect is not None:
            if _is_exception(effect):
                raise effect
            if not _callable(effect):
                try:
                    result = next(effect)
                except StopIteration:
                    raise StopAsyncIteration
                if _is_exception(result):
                    raise result
            elif iscoroutinefunction(effect):
                result = await effect(*args, **kwargs)
            else:
                result = effect(*args, **kwargs)
            if result is not DEFAULT:
                return result
        if self._mock_return_value is not DEFAULT:
            return self.return_value
        if self._mock_wraps is not None:
            if iscoroutinefunction(self._mock_wraps):
                return await self._mock_wraps(*args, **kwargs)
            return self._mock_wraps(*args, **kwargs)
        return self.return_value

    def assert_awaited(self):
        if self.await_count == 0:
            raise AssertionError(f"Expected {self._mock_name or 'mock'} to "
                                 "have been awaited.")

    def assert_awaited_once(self):
        if self.await_count != 1:
            raise AssertionError(
                f"Expected {self._mock_name or 'mock'} to have been awaited "
                f"once. Awaited {self.await_count} times.")

    def assert_awaited_with(self, /, *args, **kwargs):
        if self.await_args is None:
            expected = self._format_mock_call_signature(args, kwargs)
            raise AssertionError(f"Expected await: {expected}\nNot awaited")
        expected = self._call_matcher(_Call((args, kwargs), two=True))
        if self._call_matcher(self.await_args) != expected:
            cause = expected if isinstance(expected, Exception) else None
            raise AssertionError(self._format_mock_failure_message(
                args, kwargs, action="await")) from cause

    def assert_awaited_once_with(self, /, *args, **kwargs):
        if self.await_count != 1:
            raise AssertionError(
                f"Expected {self._mock_name or 'mock'} to have been awaited "
                f"once. Awaited {self.await_count} times.")
        return self.assert_awaited_with(*args, **kwargs)

    def assert_any_await(self, /, *args, **kwargs):
        expected = self._call_matcher(_Call((args, kwargs), two=True))
        cause = expected if isinstance(expected, Exception) else None
        actual = [self._call_matcher(x) for x in self.await_args_list]
        if cause or not any(expected == x for x in actual):
            shown = self._format_mock_call_signature(args, kwargs)
            raise AssertionError(f"{shown} await not found") from cause

    def assert_has_awaits(self, calls, any_order=False):
        expected = [self._call_matcher(x) for x in calls]
        all_awaits = _CallList(self._call_matcher(x) for x in self.await_args_list)
        if not any_order:
            if expected not in all_awaits:
                raise AssertionError(
                    f"Awaits not found.\nExpected: {_CallList(calls)}\n"
                    f"Actual: {self.await_args_list}")
            return
        left = list(all_awaits)
        not_found = []
        for one in expected:
            try:
                left.remove(one)
            except ValueError:
                not_found.append(one)
        if not_found:
            raise AssertionError(f"{tuple(not_found)!r} not all found in await list")

    def assert_not_awaited(self):
        if self.await_count != 0:
            raise AssertionError(
                f"Expected {self._mock_name or 'mock'} to not have been "
                f"awaited. Awaited {self.await_count} times.")

    def reset_mock(self, /, *args, **kwargs):
        super().reset_mock(*args, **kwargs)
        self.await_count = 0
        self.await_args = None
        self.await_args_list = _CallList()


class AsyncMock(AsyncMockMixin, MagicMixin, Mock):
    """A mock of a function with `async`."""


class _AsyncIterator:
    def __init__(self, iterator):
        self.iterator = iterator

    async def __anext__(self):
        try:
            return next(self.iterator)
        except StopIteration:
            pass
        raise StopAsyncIteration


# ------------------------------------------------------------ patch

def _find(target):
    """The module, class or object that a name such as `os.path` means."""
    parts = target.split(".")
    n = len(parts)
    while n and ".".join(parts[:n]) not in sys.modules:
        n -= 1
    if n == 0:
        raise ModuleNotFoundError(f"No module named {parts[0]!r}", name=parts[0])
    x = sys.modules[".".join(parts[:n])]
    for part in parts[n:]:
        try:
            x = getattr(x, part)
        except AttributeError:
            if isinstance(x, type(sys)):
                raise ModuleNotFoundError(
                    f"No module named {target!r}; {'.'.join(parts[:n])!r} is "
                    "not a package", name=target) from None
            raise
    return x


def _target_of(name):
    try:
        target, attribute = name.rsplit(".", 1)
    except (TypeError, ValueError, AttributeError):
        raise TypeError("Need a valid target to patch. You supplied: "
                        f"{name!r}")
    return partial(_find, target), attribute


class _patch:
    attribute_name = None
    _active_patches = []

    def __init__(self, getter, attribute, new, spec, create, spec_set, autospec,
                 new_callable, kwargs, *, unsafe=False):
        if new_callable is not None:
            if new is not DEFAULT:
                raise ValueError("Cannot use 'new' and 'new_callable' together")
            if autospec is not None:
                raise ValueError(
                    "Cannot use 'autospec' and 'new_callable' together")
        self.getter = getter
        self.attribute = attribute
        self.new = new
        self.new_callable = new_callable
        self.spec = spec
        self.create = create
        self.has_local = False
        self.spec_set = spec_set
        self.autospec = autospec
        self.kwargs = kwargs
        self.additional_patchers = []
        self.is_started = False

    def copy(self):
        other = _patch(self.getter, self.attribute, self.new, self.spec,
                       self.create, self.spec_set, self.autospec,
                       self.new_callable, self.kwargs)
        other.attribute_name = self.attribute_name
        other.additional_patchers = [x.copy() for x in self.additional_patchers]
        return other

    def __call__(self, func):
        if isinstance(func, type):
            return self.decorate_class(func)
        if iscoroutinefunction(func):
            return self.decorate_async_callable(func)
        return self.decorate_callable(func)

    def decorate_class(self, klass):
        for name in dir(klass):
            if not name.startswith(patch.TEST_PREFIX):
                continue
            value = getattr(klass, name)
            if not hasattr(value, "__call__"):
                continue
            setattr(klass, name, self.copy()(value))
        return klass

    def decorate_callable(self, func):
        if hasattr(func, "patchings"):
            func.patchings.append(self)
            return func

        def patched(*args, **keywargs):
            with _Entered(patched.patchings, args, keywargs) as (more, named):
                return func(*more, **named)

        return _like(patched, func, self)

    def decorate_async_callable(self, func):
        if hasattr(func, "patchings"):
            func.patchings.append(self)
            return func

        async def patched(*args, **keywargs):
            with _Entered(patched.patchings, args, keywargs) as (more, named):
                return await func(*more, **named)

        return _like(patched, func, self)

    def get_original(self):
        target = self.target = self.getter()
        name = self.attribute
        original = DEFAULT
        local = False
        try:
            original = target.__dict__[name]
        except (AttributeError, KeyError):
            original = getattr(target, name, DEFAULT)
        else:
            local = True
        if name in dir(builtins) and isinstance(target, type(sys)):
            self.create = True
        if not self.create and original is DEFAULT:
            raise AttributeError(
                f"{target} does not have the attribute {name!r}")
        return original, local

    def __enter__(self):
        if self.is_started:
            raise RuntimeError("Patch is already started")
        new, spec, spec_set = self.new, self.spec, self.spec_set
        autospec, kwargs = self.autospec, self.kwargs
        make = self.new_callable
        if spec is False:
            spec = None
        if spec_set is False:
            spec_set = None
        if autospec is False:
            autospec = None
        if spec is not None and autospec is not None:
            raise TypeError("Can't specify spec and autospec")
        if ((spec is not None or autospec is not None) and
                spec_set not in (True, None)):
            raise TypeError("Can't provide explicit spec_set *and* spec or autospec")
        original, local = self.get_original()
        if new is DEFAULT and autospec is None:
            as_original = False
            if spec is True:
                spec = original
                if spec_set is True:
                    spec_set = original
                    spec = None
            elif spec is not None:
                if spec_set is True:
                    spec_set = spec
                    spec = None
            elif spec_set is True:
                spec_set = original
            if (spec is not None or spec_set is not None) and original is DEFAULT:
                raise TypeError("Can't use 'spec' with create=True")
            if isinstance(original, type):
                as_original = True
            kind = AsyncMock if spec is None and _is_async(original) else MagicMock
            named = {}
            if make is not None:
                kind = make
            elif spec is not None or spec_set is not None:
                this = spec if spec is not None else spec_set
                if isinstance(this, (list, tuple)):
                    not_callable = "__call__" not in this
                else:
                    not_callable = not callable(this)
                if _is_async(this):
                    kind = AsyncMock
                elif not_callable:
                    kind = NonCallableMagicMock
            if spec is not None:
                named["spec"] = spec
            if spec_set is not None:
                named["spec_set"] = spec_set
            if isinstance(kind, type) and issubclass(kind, NonCallableMock) \
                    and self.attribute:
                named["name"] = self.attribute
            named.update(kwargs)
            new = kind(**named)
            if as_original and _is_mock(new):
                this = spec if spec is not None else spec_set
                if this is not None and not isinstance(this, (list, tuple)) and \
                        callable(this):
                    # What the class gives is like its instances.
                    new.return_value = kind(spec=this, _new_name="()",
                                            _new_parent=new)
        elif autospec is not None:
            if new is not DEFAULT:
                raise TypeError(
                    "autospec creates the mock for you. Can't specify autospec and new.")
            if original is DEFAULT:
                raise TypeError("Can't use 'autospec' with create=True")
            spec_set = bool(spec_set)
            if autospec is True:
                autospec = original
            if _is_mock(self.target):
                raise InvalidSpecError(
                    f"Cannot autospec attr {self.attribute!r} as the patch "
                    f"target has already been mocked out. [target={self.target!r}, attr={autospec!r}]")
            if _is_mock(autospec):
                name = getattr(self.target, "__name__", self.target)
                raise InvalidSpecError(
                    f"Cannot autospec attr {self.attribute!r} from target "
                    f"{name!r} as it has already been mocked out. "
                    f"[target={self.target!r}, attr={autospec!r}]")
            new = create_autospec(autospec, spec_set=spec_set,
                                  _name=self.attribute, **kwargs)
        elif kwargs:
            raise TypeError("Can't pass kwargs to a mock we aren't creating")
        self.temp_original = original
        self.is_local = local
        self.is_started = True
        self._others = []
        try:
            setattr(self.target, self.attribute, new)
            if self.attribute_name is not None:
                given = {}
                if self.new is DEFAULT:
                    given[self.attribute_name] = new
                for other in self.additional_patchers:
                    value = other.__enter__()
                    self._others.append(other)
                    if other.new is DEFAULT:
                        given.update(value)
                return given
            return new
        except BaseException:
            self.__exit__(*sys.exc_info())
            raise

    def __exit__(self, *exc_info):
        if not self.is_started:
            return
        if self.is_local and self.temp_original is not DEFAULT:
            setattr(self.target, self.attribute, self.temp_original)
        else:
            delattr(self.target, self.attribute)
            if not self.create and (
                    not hasattr(self.target, self.attribute) or
                    self.attribute in ("__doc__", "__module__", "__defaults__",
                                       "__annotations__", "__kwdefaults__")):
                setattr(self.target, self.attribute, self.temp_original)
        del self.temp_original
        del self.is_local
        self.is_started = False
        while self._others:
            self._others.pop().__exit__(*exc_info)
        return False

    def start(self):
        """Until `stop` is called."""
        result = self.__enter__()
        self._active_patches.append(self)
        return result

    def stop(self):
        try:
            self._active_patches.remove(self)
        except ValueError:
            return None
        return self.__exit__(None, None, None)


class _Entered:
    """All patches of a function, while it runs."""

    def __init__(self, patchings, args, named):
        self.patchings = patchings
        self.args = args
        self.named = named

    def __enter__(self):
        self.inside = []
        more = []
        try:
            for one in self.patchings:
                value = one.__enter__()
                self.inside.append(one)
                if one.attribute_name is not None:
                    self.named.update(value)
                elif one.new is DEFAULT:
                    more.append(value)
        except BaseException:
            self.__exit__(*sys.exc_info())
            raise
        return self.args + tuple(more), self.named

    def __exit__(self, *info):
        while self.inside:
            self.inside.pop().__exit__(*info)


def _like(patched, func, first):
    for name in ("__module__", "__name__", "__qualname__", "__doc__"):
        try:
            setattr(patched, name, getattr(func, name))
        except AttributeError:
            pass
    patched.__dict__.update(getattr(func, "__dict__", {}))
    patched.__wrapped__ = func
    patched.patchings = [first]
    return patched


def _patch_object(target, attribute, new=DEFAULT, spec=None, create=False,
                  spec_set=None, autospec=None, new_callable=None, *,
                  unsafe=False, **kwargs):
    if type(target) is str:
        raise TypeError(f"{target!r} must be the actual object to be patched, "
                        "not a str")
    return _patch(lambda: target, attribute, new, spec, create, spec_set,
                  autospec, new_callable, kwargs, unsafe=unsafe)


def _patch_multiple(target, spec=None, create=False, spec_set=None,
                    autospec=None, new_callable=None, **kwargs):
    if type(target) is str:
        getter = partial(_find, target)
    else:
        def getter():
            return target
    if not kwargs:
        raise ValueError("Must supply at least one keyword argument with patch.multiple")
    first = None
    for attribute, new in kwargs.items():
        one = _patch(getter, attribute, new, spec, create, spec_set, autospec,
                     new_callable, {})
        one.attribute_name = attribute
        if first is None:
            first = one
        else:
            first.additional_patchers.append(one)
    return first


def patch(target, new=DEFAULT, spec=None, create=False, spec_set=None,
          autospec=None, new_callable=None, *, unsafe=False, **kwargs):
    """Something else in the place of `module.name`, for a `with`, for a
    function or for a class of tests."""
    getter, attribute = _target_of(target)
    return _patch(getter, attribute, new, spec, create, spec_set, autospec,
                  new_callable, kwargs, unsafe=unsafe)


class _patch_dict:
    """Other entries in a dict for a while."""

    def __init__(self, in_dict, values=(), clear=False, **kwargs):
        self.in_dict = in_dict
        self.values = dict(values)
        self.values.update(kwargs)
        self.clear = clear
        self._original = None

    def __call__(self, f):
        if isinstance(f, type):
            for name in dir(f):
                value = getattr(f, name)
                if name.startswith(patch.TEST_PREFIX) and hasattr(value, "__call__"):
                    setattr(f, name, _patch_dict(self.in_dict, self.values,
                                                 self.clear)(value))
            return f
        if iscoroutinefunction(f):
            async def inside(*args, **kw):
                with self:
                    return await f(*args, **kw)
        else:
            def inside(*args, **kw):
                with self:
                    return f(*args, **kw)
        for name in ("__module__", "__name__", "__qualname__", "__doc__"):
            setattr(inside, name, getattr(f, name, None))
        inside.__dict__.update(getattr(f, "__dict__", {}))
        inside.__wrapped__ = f
        return inside

    def __enter__(self):
        if isinstance(self.in_dict, str):
            self.in_dict = _find(self.in_dict)
        d = self.in_dict
        try:
            self._original = d.copy()
        except AttributeError:
            self._original = {k: d[k] for k in d}
        if self.clear:
            _clear(d)
        try:
            d.update(self.values)
        except AttributeError:
            for k in self.values:
                d[k] = self.values[k]
        return d

    def __exit__(self, *args):
        if self._original is not None:
            d = self.in_dict
            _clear(d)
            try:
                d.update(self._original)
            except AttributeError:
                for k in self._original:
                    d[k] = self._original[k]
            self._original = None
        return False

    def start(self):
        result = self.__enter__()
        _patch._active_patches.append(self)
        return result

    def stop(self):
        try:
            _patch._active_patches.remove(self)
        except ValueError:
            return None
        return self.__exit__(None, None, None)


def _clear(d):
    try:
        d.clear()
    except AttributeError:
        for k in list(d):
            del d[k]


def _stop_all():
    for one in reversed(_patch._active_patches[:]):
        one.stop()


patch.object = _patch_object
patch.dict = _patch_dict
patch.multiple = _patch_multiple
patch.stopall = _stop_all
patch.TEST_PREFIX = "test"


# ------------------------------------------------------------ autospec

class _SpecState:
    """An attribute of an autospec that nobody has asked for yet."""

    def __init__(self, spec, spec_set=False, parent=None, name=None, ids=None,
                 instance=False):
        self.spec = spec
        self.spec_set = spec_set
        self.parent = parent
        self.name = name
        self.instance = instance


def _must_skip(spec, name, is_type):
    """Whether the first parameter is the object itself, which nobody
    gives."""
    if not isinstance(spec, type):
        if name in getattr(spec, "__dict__", {}):
            return False
        spec = spec.__class__
    for klass in spec.__mro__:
        found = klass.__dict__.get(name, DEFAULT)
        if found is DEFAULT:
            continue
        if isinstance(found, (staticmethod, classmethod)):
            return False
        if isinstance(found, type(_is_mock)):
            return is_type
        return False
    return is_type


def _checked(mock, signature):
    def check(self, /, *args, **kwargs):
        signature.bind(*args, **kwargs)
    type(mock)._mock_check_sig = check


def _as_function(mock, original, signature):
    """A function that passes its calls on to the mock."""
    is_async = iscoroutinefunction(original)
    if is_async:
        async def stand_in(*args, **kwargs):
            signature.bind(*args, **kwargs)
            return await mock(*args, **kwargs)
    else:
        def stand_in(*args, **kwargs):
            signature.bind(*args, **kwargs)
            return mock(*args, **kwargs)
    name = getattr(original, "__name__", "funcopy")
    stand_in.__name__ = name
    stand_in.__qualname__ = getattr(original, "__qualname__", name)
    stand_in.__module__ = getattr(original, "__module__", None)
    stand_in.mock = mock
    stand_in.called = False
    stand_in.call_count = 0
    stand_in.call_args = None
    stand_in.call_args_list = _CallList()
    stand_in.method_calls = _CallList()
    stand_in.mock_calls = _CallList()
    stand_in.return_value = mock.return_value
    stand_in.side_effect = mock.side_effect
    stand_in._mock_children = mock._mock_children
    names = ["assert_called_with", "assert_called_once_with",
             "assert_has_calls", "assert_any_call", "assert_called",
             "assert_not_called", "assert_called_once"]
    if is_async:
        stand_in.await_count = 0
        stand_in.await_args = None
        stand_in.await_args_list = _CallList()
        names += ["assert_awaited", "assert_awaited_once",
                  "assert_awaited_with", "assert_awaited_once_with",
                  "assert_any_await", "assert_has_awaits",
                  "assert_not_awaited"]
    for one in names:
        setattr(stand_in, one, getattr(mock, one))

    def reset_mock():
        stand_in.method_calls = _CallList()
        stand_in.mock_calls = _CallList()
        mock.reset_mock()
        value = stand_in.return_value
        if _is_mock(value) and value is not mock:
            value.reset_mock()

    stand_in.reset_mock = reset_mock
    mock._mock_delegate = stand_in
    return stand_in


def create_autospec(spec, spec_set=False, instance=False, _parent=None,
                    _name=None, *, unsafe=False, **kwargs):
    """A mock that has only what `spec` has, all the way down, and whose
    functions can only be called as the real ones."""
    if isinstance(spec, (list, tuple)):
        spec = type(spec)
    is_type = isinstance(spec, type)
    if _is_mock(spec):
        raise InvalidSpecError("Cannot autospec a Mock object. "
                               f"[object={spec!r}]")
    is_async = _is_async(spec)
    named = {"spec": spec}
    if spec_set:
        named = {"spec_set": spec}
    elif spec is None:
        named = {}
    if named and instance:
        named["_spec_as_instance"] = True
    named["_name"] = None
    del named["_name"]
    named.update(kwargs)
    kind = MagicMock
    if isinstance(spec, property):
        named = {}
    elif is_type and instance and not hasattr(spec, "__call__") is False and \
            not any("__call__" in x.__dict__ for x in spec.__mro__):
        kind = NonCallableMagicMock
    elif is_async and not is_type:
        kind = AsyncMock
    elif not _callable(spec):
        kind = NonCallableMagicMock
    name = named.pop("name", _name)
    new_name = name
    if _parent is None:
        new_name = ""
    mock = kind(parent=_parent, _new_parent=_parent, _new_name=new_name,
                name=name, **named)
    signature = mock._spec_signature
    if isinstance(spec, type(_is_mock)):
        if signature is not None:
            mock = _as_function(mock, spec, signature)
    elif signature is not None and kind is not NonCallableMagicMock:
        _checked(mock, signature)
    if _parent is not None and not instance:
        _parent._mock_children[_name] = mock
    if is_type and not instance and "return_value" not in kwargs:
        mock.return_value = create_autospec(spec, spec_set, instance=True,
                                            _name="()", _parent=mock)
    holder = _inner(mock)
    for entry in dir(spec):
        if _is_magic(entry):
            continue
        try:
            original = getattr(spec, entry)
        except AttributeError:
            continue
        if entry in kwargs:
            continue
        if not isinstance(original, (type(_is_mock), type(holder.reset_mock),
                                     type(len), type)):
            holder._mock_children[entry] = _SpecState(
                original, spec_set, holder, entry, None, instance)
            continue
        skip = _must_skip(spec, entry, is_type)
        inner = {"spec_set": original} if spec_set else {"spec": original}
        child_kind = AsyncMock if _is_async(original) else MagicMock
        child = child_kind(parent=holder, name=entry, _new_name=entry,
                           _new_parent=holder, _eat_self=skip, **inner)
        holder._mock_children[entry] = child
        if child._spec_signature is not None:
            _checked(child, child._spec_signature)
    return mock


# ------------------------------------------------------------ files, properties

def _lines_of(data):
    kept = data if isinstance(data, (str, bytes)) else data
    import io
    if isinstance(kept, bytes):
        return io.BytesIO(kept)
    return io.StringIO(kept)


def mock_open(mock=None, read_data=""):
    """Stands for `open`: what is read is `read_data`."""
    state = [_lines_of(read_data), None]

    def read(*args, **kwargs):
        if handle.read.return_value is not None:
            return handle.read.return_value
        return state[0].read(*args, **kwargs)

    def readline(*args, **kwargs):
        if handle.readline.return_value is not None:
            return handle.readline.return_value
        return state[0].readline(*args, **kwargs)

    def readlines(*args, **kwargs):
        if handle.readlines.return_value is not None:
            return handle.readlines.return_value
        return state[0].readlines(*args, **kwargs)

    def lines():
        while True:
            if handle.readline.return_value is not None:
                yield handle.readline.return_value
            else:
                line = state[0].readline()
                if not line:
                    return
                yield line

    def next_line():
        if handle.readline.return_value is not None:
            return handle.readline.return_value
        return next(state[0])

    def leave(exc_type, exc_val, exc_tb):
        handle.close()

    if mock is None:
        mock = MagicMock(name="open", spec=open)
    import io
    names = list(set(dir(io.TextIOWrapper)) | set(dir(io.BytesIO)))
    handle = MagicMock(spec=names)
    handle.__enter__.return_value = handle
    handle.write.return_value = None
    handle.read.return_value = None
    handle.readline.return_value = None
    handle.readlines.return_value = None
    handle.read.side_effect = read
    handle.readline.side_effect = readline
    handle.readlines.side_effect = readlines
    handle.__iter__.side_effect = lines
    handle.__next__.side_effect = next_line
    handle.__exit__.side_effect = leave

    def begin_again(*args, **kwargs):
        state[0] = _lines_of(read_data)
        return DEFAULT

    mock.side_effect = begin_again
    mock.return_value = handle
    return mock


class PropertyMock(Mock):
    """A mock for a property: it is called when the attribute is read."""

    def _get_child_mock(self, /, **kwargs):
        return MagicMock(**kwargs)

    def __get__(self, obj, obj_type=None):
        return self()

    def __set__(self, obj, val):
        self(val)


class ThreadingMixin(NonCallableMock):
    DEFAULT_TIMEOUT = None

    def _get_child_mock(self, /, **kw):
        if isinstance(kw.get("parent"), ThreadingMixin):
            kw["timeout"] = kw["parent"]._mock_wait_timeout
        elif isinstance(kw.get("_new_parent"), ThreadingMixin):
            kw["timeout"] = kw["_new_parent"]._mock_wait_timeout
        return super()._get_child_mock(**kw)

    def __init__(self, *args, timeout=_missing, **kw):
        import threading
        super().__init__(*args, **kw)
        if timeout is _missing:
            timeout = self.DEFAULT_TIMEOUT
        self.__dict__["_mock_event"] = threading.Event()
        self.__dict__["_mock_calls_events"] = []
        self.__dict__["_mock_wait_timeout"] = timeout

    def _mock_call(self, *args, **kwargs):
        result = super()._mock_call(*args, **kwargs)
        for wanted_args, wanted_kwargs, event in self._mock_calls_events:
            if (wanted_args, wanted_kwargs) == (args, kwargs):
                event.set()
        self._mock_event.set()
        return result

    def wait_until_called(self, *, timeout=_missing):
        if timeout is _missing:
            timeout = self._mock_wait_timeout
        if not self._mock_event.wait(timeout=timeout):
            raise AssertionError(
                f"{self._mock_name or 'mock'} was not called before timeout({timeout}).")

    def wait_until_any_call_with(self, *args, **kwargs):
        import threading
        event = threading.Event()
        self._mock_calls_events.append((args, kwargs, event))
        if any(x == call(*args, **kwargs) for x in self.call_args_list):
            event.set()
        if not event.wait(timeout=self._mock_wait_timeout):
            shown = self._format_mock_call_signature(args, kwargs)
            raise AssertionError(f"{shown} call not found")


class ThreadingMock(ThreadingMixin, MagicMixin, Mock):
    """A mock that threads can wait for."""


def seal(mock):
    """No attributes are made any more."""
    mock._mock_sealed = True
    for name in dir(mock):
        try:
            found = getattr(mock, name)
        except AttributeError:
            continue
        if not isinstance(found, NonCallableMock):
            continue
        if isinstance(found._mock_children.get(name), _SpecState):
            continue
        if found._mock_new_parent is mock:
            seal(found)
