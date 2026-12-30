"""Variables that have another value in each context. A task of asyncio has a
context of its own, a copy of the one in which it was made."""

import _osumium
from collections.abc import Mapping

__all__ = ("Context", "ContextVar", "Token", "copy_context")


class _Missing:
    def __repr__(self):
        return "<Token.MISSING>"


_NO_VALUE = _Missing()


class Context(Mapping):
    __c_name__ = "Context"

    def __init__(self):
        self._values = {}
        self._is_used = False

    def run(self, callable, /, *args, **kwargs):
        if self._is_used:
            raise RuntimeError(f"cannot enter context: {self!r} is already entered")
        old = _now[0]
        _now[0] = self
        self._is_used = True
        try:
            return callable(*args, **kwargs)
        finally:
            _now[0] = old
            self._is_used = False

    def copy(self):
        new = Context()
        new._values = self._values.copy()
        return new

    def __getitem__(self, var):
        _check_key(var)
        return self._values[var]

    def __contains__(self, var):
        _check_key(var)
        return var in self._values

    def __iter__(self):
        return iter(self._values)

    def __len__(self):
        return len(self._values)

    def __repr__(self):
        return f"<_contextvars.Context object at {id(self):#x}>"


# The context that is used now, in this thread.
_now = [Context()]


def _swap(context):
    old = _now[0]
    _now[0] = context
    return old


_osumium.each_thread(_swap, Context)


def _check_key(var):
    if not isinstance(var, ContextVar):
        raise TypeError(f"a ContextVar key was expected, got {var!r}")


def copy_context():
    return _now[0].copy()


class Token:
    MISSING = _NO_VALUE

    def __init__(self, context, var, old):
        self._context = context
        self.var = var
        self.old_value = old
        self._is_used = False

    def __repr__(self):
        used = " used" if self._is_used else ""
        return f"<Token{used} var={self.var!r} at {id(self):#x}>"


class ContextVar:
    def __init__(self, name, /, *, default=_NO_VALUE):
        if not isinstance(name, str):
            raise TypeError("context variable name must be a str")
        self.name = name
        self._default = default

    def get(self, default=_NO_VALUE, /):
        value = _now[0]._values.get(self, default)
        if value is _NO_VALUE:
            value = self._default
            if value is _NO_VALUE:
                raise LookupError(self)
        return value

    def set(self, value, /):
        context = _now[0]
        token = Token(context, self, context._values.get(self, _NO_VALUE))
        context._values[self] = value
        return token

    def reset(self, token, /):
        if not isinstance(token, Token):
            raise TypeError(f"expected an instance of Token, got {token!r}")
        if token._is_used:
            raise RuntimeError(f"{token!r} has already been used once")
        if token.var is not self:
            raise ValueError(f"{token!r} was created by a different ContextVar")
        if token._context is not _now[0]:
            raise ValueError(f"{token!r} was created in a different Context")
        token._is_used = True
        if token.old_value is _NO_VALUE:
            del _now[0]._values[self]
        else:
            _now[0]._values[self] = token.old_value

    def __repr__(self):
        default = "" if self._default is _NO_VALUE else f" default={self._default!r}"
        return f"<ContextVar name={self.name!r}{default} at {id(self):#x}>"

    def __class_getitem__(cls, item):
        from types import GenericAlias
        return GenericAlias(cls, item)
