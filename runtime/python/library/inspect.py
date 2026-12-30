"""What functions, classes and modules say about themselves."""

import sys as _sys
import types as _types
from collections import OrderedDict as _OrderedDict, namedtuple as _namedtuple
from _names import KindOfNumbers as _KindOfNumbers, Number as _Number

CO_OPTIMIZED = 1
CO_NEWLOCALS = 2
CO_VARARGS = 4
CO_VARKEYWORDS = 8
CO_NESTED = 16
CO_GENERATOR = 32
CO_COROUTINE = 128
CO_ITERABLE_COROUTINE = 256
CO_ASYNC_GENERATOR = 512


# ---------------------------------------------------------------- kinds

def ismodule(object):
    return isinstance(object, _types.ModuleType)


def isclass(object):
    return isinstance(object, type)


def ismethod(object):
    return isinstance(object, _types.MethodType)


def isfunction(object):
    return isinstance(object, _types.FunctionType)


def isbuiltin(object):
    return isinstance(object, _types.BuiltinFunctionType)


def ismethodwrapper(object):
    return False


def isroutine(object):
    return isinstance(object, (_types.BuiltinFunctionType, _types.FunctionType,
                               _types.MethodType, _types.MethodDescriptorType))


def isgenerator(object):
    return isinstance(object, _types.GeneratorType)


def iscoroutine(object):
    return isinstance(object, _types.CoroutineType)


def isawaitable(object):
    return hasattr(type(object), "__await__")


def isasyncgen(object):
    return isinstance(object, _types.AsyncGeneratorType)


def istraceback(object):
    return isinstance(object, _types.TracebackType)


def isframe(object):
    return isinstance(object, _types.FrameType)


def iscode(object):
    return isinstance(object, _types.CodeType)


def ismethoddescriptor(object):
    if isclass(object) or ismethod(object) or isfunction(object):
        return False
    kind = type(object)
    if kind.__name__ == "partial":
        return False
    return hasattr(kind, "__get__") and not hasattr(kind, "__set__") \
        and not hasattr(kind, "__delete__")


def isdatadescriptor(object):
    if isclass(object) or ismethod(object) or isfunction(object):
        return False
    kind = type(object)
    return hasattr(kind, "__set__") or hasattr(kind, "__delete__")


def isgetsetdescriptor(object):
    return False


def ismemberdescriptor(object):
    return False


def _has_flag(f, flag):
    from functools import partial
    while ismethod(f):
        f = f.__func__
    while isinstance(f, partial):
        f = f.func
    return isfunction(f) and bool(f.__code__.co_flags & flag)


def isgeneratorfunction(obj):
    return _has_flag(obj, CO_GENERATOR)


def iscoroutinefunction(obj):
    return _has_flag(obj, CO_COROUTINE) or \
        getattr(getattr(obj, "__func__", obj), "_is_coroutine_mark", None) is _marked


_marked = ["marked"]


def markcoroutinefunction(func):
    getattr(func, "__func__", func)._is_coroutine_mark = _marked
    return func


# The states of coroutines and of asynchronous generators.
CORO_CREATED = "CORO_CREATED"
CORO_RUNNING = "CORO_RUNNING"
CORO_SUSPENDED = "CORO_SUSPENDED"
CORO_CLOSED = "CORO_CLOSED"
AGEN_CREATED = "AGEN_CREATED"
AGEN_RUNNING = "AGEN_RUNNING"
AGEN_SUSPENDED = "AGEN_SUSPENDED"
AGEN_CLOSED = "AGEN_CLOSED"


def getcoroutinestate(coroutine):
    if coroutine.cr_running:
        return CORO_RUNNING
    if coroutine.cr_suspended:
        return CORO_SUSPENDED
    if coroutine.cr_frame is None:
        return CORO_CLOSED
    return CORO_CREATED


def getasyncgenstate(agen):
    if agen.ag_running:
        return AGEN_RUNNING
    if agen.ag_suspended:
        return AGEN_SUSPENDED
    if agen.ag_frame is None:
        return AGEN_CLOSED
    return AGEN_CREATED


def isasyncgenfunction(obj):
    return _has_flag(obj, CO_ASYNC_GENERATOR)


def isabstract(object):
    if not isinstance(object, type):
        return False
    return bool(getattr(object, "__abstractmethods__", None))


# ---------------------------------------------------------------- members

def getmembers(object, predicate=None):
    """The attributes of an object with their values, sorted by name."""
    names = dir(object)
    if isclass(object):
        for base in object.__bases__:
            for name, value in base.__dict__.items():
                if isinstance(value, _types.DynamicClassAttribute):
                    names.append(name)
    found = []
    for name in names:
        try:
            value = getattr(object, name)
        except AttributeError:
            for base in getmro(object) if isclass(object) else ():
                if name in base.__dict__:
                    value = base.__dict__[name]
                    break
            else:
                continue
        if not predicate or predicate(value):
            found.append((name, value))
    found.sort(key=lambda pair: pair[0])
    return found


def getmembers_static(object, predicate=None):
    found = []
    for name in dir(object):
        try:
            value = getattr_static(object, name)
        except AttributeError:
            continue
        if not predicate or predicate(value):
            found.append((name, value))
    found.sort(key=lambda pair: pair[0])
    return found


_nothing = object()


def getattr_static(obj, attr, default=_nothing):
    """An attribute as it stands in a class or object, without calling
    anything."""
    if isinstance(obj, type):
        places = obj.__mro__
    else:
        places = type(obj).__mro__
        own = getattr(obj, "__dict__", None)
        if type(own) is dict and attr in own:
            return own[attr]
    for place in places:
        if attr in place.__dict__:
            return place.__dict__[attr]
    if default is not _nothing:
        return default
    raise AttributeError(attr)


def getmro(cls):
    return cls.__mro__


Attribute = _namedtuple("Attribute", "name kind defining_class object")


def classify_class_attrs(cls):
    found = []
    for name in dir(cls):
        for base in cls.__mro__:
            if name in base.__dict__:
                value = base.__dict__[name]
                break
        else:
            continue
        if isinstance(value, staticmethod):
            kind, value = "static method", value
        elif isinstance(value, classmethod):
            kind, value = "class method", value
        elif isinstance(value, property):
            kind = "property"
        elif isroutine(value):
            kind = "method"
        else:
            kind = "data"
        found.append(Attribute(name, kind, base, value))
    return found


def unwrap(func, *, stop=None):
    """What a decorated function was before."""
    f = func
    seen = [f]
    while hasattr(func, "__wrapped__") and not (stop and stop(func)):
        func = func.__wrapped__
        if any(func is x for x in seen):
            raise ValueError(f"wrapper loop when unwrapping {f!r}")
        seen.append(func)
    return func


# ---------------------------------------------------------------- texts

def indentsize(line):
    line = line.expandtabs()
    return len(line) - len(line.lstrip())


def cleandoc(doc):
    """A description without the spaces that every line of it has."""
    lines = doc.expandtabs().split("\n")
    margin = min([len(x) - len(x.lstrip(" ")) for x in lines[1:]
                  if x.lstrip(" ")], default=None)
    lines[0] = lines[0].lstrip(" ")
    if margin is not None:
        lines[1:] = [x[margin:] for x in lines[1:]]
    while lines and not lines[-1]:
        lines.pop()
    while lines and not lines[0]:
        lines.pop(0)
    return "\n".join(lines)


def getdoc(object):
    """The description of an object, or None."""
    doc = getattr(object, "__doc__", None)
    if doc is None:
        doc = _inherited_doc(object)
    if not isinstance(doc, str):
        return None
    return cleandoc(doc)


def _inherited_doc(object):
    if isclass(object):
        for base in object.__mro__[1:-1]:
            if base.__doc__ is not None:
                return base.__doc__
        return None
    if ismethod(object):
        name = object.__func__.__name__
        owner = object.__self__
        places = owner.__mro__ if isclass(owner) else type(owner).__mro__
    elif isfunction(object):
        name = object.__name__
        owner = getattr(_sys.modules.get(object.__module__),
                        object.__qualname__.rpartition(".")[0], None) \
            if object.__qualname__.count(".") == 1 else None
        if not isclass(owner):
            return None
        places = owner.__mro__
    else:
        return None
    for place in places:
        doc = getattr(place.__dict__.get(name), "__doc__", None)
        if doc is not None:
            return doc
    return None


def getcomments(object):
    """The comments right before an object in its file, or None."""
    try:
        lines, number = findsource(object)
    except (OSError, TypeError):
        return None
    if ismodule(object):
        return None
    found = []
    i = number - 1
    depth = indentsize(lines[number])
    while i >= 0 and lines[i].lstrip().startswith("#") and \
            indentsize(lines[i]) == depth:
        found.insert(0, lines[i].expandtabs().lstrip())
        i -= 1
    return "".join(found) or None


def getfile(object):
    if ismodule(object):
        if getattr(object, "__file__", None):
            return object.__file__
        raise TypeError(f"{object!r} is a built-in module")
    if isclass(object):
        module = _sys.modules.get(object.__module__)
        if getattr(module, "__file__", None):
            return module.__file__
        if object.__module__ == "__main__":
            raise OSError("source code not available")
        raise TypeError(f"{object!r} is a built-in class")
    if ismethod(object):
        object = object.__func__
    if isfunction(object):
        object = object.__code__
    if istraceback(object):
        object = object.tb_frame
    if isframe(object):
        object = object.f_code
    if iscode(object):
        return object.co_filename
    raise TypeError("module, class, method, function, traceback, frame, or "
                    f"code object was expected, got {type(object).__name__}")


getsourcefile = getfile
getabsfile = getfile


def getmodulename(path):
    name = path.replace("\\", "/").rpartition("/")[2]
    return name.removesuffix(".py") if name.endswith(".py") else None


def getmodule(object, _filename=None):
    if ismodule(object):
        return object
    return _sys.modules.get(getattr(object, "__module__", None))


def findsource(object):
    """All lines of an object's file, and which one it begins with."""
    import linecache
    lines = linecache.getlines(getfile(object))
    if not lines:
        raise OSError("could not get source code")
    if ismodule(object):
        return lines, 0
    if isclass(object):
        return lines, _place_of_class(object, lines)
    if ismethod(object):
        object = object.__func__
    if isfunction(object):
        object = object.__code__
    if istraceback(object):
        object = object.tb_frame
    if isframe(object):
        object = object.f_code
    return lines, object.co_firstlineno - 1


def _place_of_class(cls, lines):
    # The first class of that name with as many others around it.
    path = cls.__qualname__.replace("<locals>.", "").split(".")
    around = []
    begun = None
    for i, line in enumerate(lines):
        words = line.split()
        if not words or line.lstrip().startswith("#"):
            continue
        depth = indentsize(line)
        while around and around[-1][0] >= depth:
            around.pop()
        if words[0].startswith("@"):
            if begun is None:
                begun = i
            continue
        if words[0] in ("class", "def") and len(words) > 1:
            name = words[1].partition("(")[0].partition(":")[0]
            around.append((depth, name))
            if words[0] == "class" and [x for _, x in around] == path:
                return i if begun is None else begun
        begun = None
    raise OSError("could not find class definition")


def getblock(lines):
    """The lines of the function or class that the first one begins."""
    end = 0
    depth = indentsize(lines[0])
    open_ones = 0
    quote = ""
    begun = False
    for i, line in enumerate(lines):
        inside = open_ones > 0 or quote != ""
        text = line.strip()
        if begun and not inside and text and not text.startswith("#") and \
                indentsize(line) <= depth:
            break
        if text and not (text.startswith("#") and not inside and
                         indentsize(line) <= depth):
            if not text.startswith("#") or inside:
                end = i + 1
        open_ones, quote, ends = _after(line, open_ones, quote)
        if not begun and open_ones == 0 and not quote and \
                not text.startswith("@") and text and \
                not text.startswith("#"):
            begun = True
            if not ends and "lambda" in line or \
                    not ends and not text.endswith(("\\", ",")):
                break
    return lines[:end]


def _after(line, open_ones, quote):
    """How many brackets are open after this line, the quotes of a text that
    goes on, and whether the line ends with a colon."""
    i = 0
    last = ""
    n = len(line)
    while i < n:
        c = line[i]
        if quote:
            if c == "\\":
                i += 2
                continue
            if line.startswith(quote, i):
                i += len(quote)
                quote = ""
                last = "'"
                continue
        elif c == "#":
            break
        elif c in "'\"":
            quote = c * 3 if line.startswith(c * 3, i) else c
            i += len(quote)
            continue
        elif c in "([{":
            open_ones += 1
        elif c in ")]}":
            open_ones -= 1
        if not c.isspace():
            last = c
        i += 1
    if len(quote) == 1:
        quote = ""
    return open_ones, quote, last == ":" or open_ones > 0


def getsourcelines(object):
    """The lines of an object's source and the number of the first one."""
    object = unwrap(object)
    lines, number = findsource(object)
    if ismodule(object):
        return lines, 0
    return getblock(lines[number:]), number + 1


def getsource(object):
    return "".join(getsourcelines(object)[0])


# ---------------------------------------------------------------- frames

Traceback = _namedtuple("Traceback", "filename lineno function code_context "
                        "index")
FrameInfo = _namedtuple("FrameInfo", "frame filename lineno function "
                        "code_context index")


def currentframe():
    return _sys._getframe(1)


def getlineno(frame):
    return frame.f_lineno


def getframeinfo(frame, context=1):
    """Where a frame is: with that many lines around it."""
    if istraceback(frame):
        number = frame.tb_lineno
        frame = frame.tb_frame
    else:
        number = frame.f_lineno
    path = frame.f_code.co_filename
    lines = index = None
    if context > 0:
        import linecache
        all_lines = linecache.getlines(path)
        if all_lines:
            start = number - 1 - context // 2
            start = max(0, min(start, len(all_lines) - context))
            lines = all_lines[start:start + context]
            index = number - 1 - start
    return Traceback(path, number, frame.f_code.co_name, lines, index)


def getouterframes(frame, context=1):
    found = []
    while frame:
        found.append(FrameInfo(*((frame,) + getframeinfo(frame, context))))
        frame = frame.f_back
    return found


def getinnerframes(tb, context=1):
    found = []
    while tb:
        found.append(FrameInfo(*((tb.tb_frame,) + getframeinfo(tb, context))))
        tb = tb.tb_next
    return found


def stack(context=1):
    return getouterframes(_sys._getframe(1), context)


def trace(context=1):
    e = _sys.exc_info()[1]
    return getinnerframes(e.__traceback__ if e else None, context)


# ---------------------------------------------------------------- generators

GEN_CREATED = "GEN_CREATED"
GEN_RUNNING = "GEN_RUNNING"
GEN_SUSPENDED = "GEN_SUSPENDED"
GEN_CLOSED = "GEN_CLOSED"


def getgeneratorstate(generator):
    if generator.gi_running:
        return GEN_RUNNING
    if generator.gi_frame is None:
        return GEN_CLOSED
    if generator.gi_suspended:
        return GEN_SUSPENDED
    return GEN_CREATED


# ---------------------------------------------------------------- annotations

def formatannotation(annotation, base_module=None, *, quote=True):
    if getattr(annotation, "__module__", None) == "typing":
        return repr(annotation).replace("typing.", "")
    if isinstance(annotation, _types.GenericAlias):
        return str(annotation)
    if isinstance(annotation, type):
        if annotation.__module__ in ("builtins", base_module):
            return annotation.__qualname__
        return annotation.__module__ + "." + annotation.__qualname__
    return repr(annotation)


def get_annotations(obj, *, globals=None, locals=None, eval_str=False):
    if isclass(obj):
        found = obj.__dict__.get("__annotations__")
    elif callable(obj) or ismodule(obj):
        found = getattr(obj, "__annotations__", None)
    else:
        raise TypeError(f"{obj!r} is not a module, class, or callable.")
    if eval_str and any(isinstance(x, str) for x in (found or {}).values()):
        raise NotImplementedError(
            "eval_str=True is not supported by Osumium yet")
    return dict(found or {})


# ---------------------------------------------------------------- signatures

class _empty:
    pass


_empty.__module__ = "inspect"
_empty.__qualname__ = "_empty"


class _ParameterKind(_Number, metaclass=_KindOfNumbers):
    _names = ["POSITIONAL_ONLY", "POSITIONAL_OR_KEYWORD", "VAR_POSITIONAL",
              "KEYWORD_ONLY", "VAR_KEYWORD"]
    _first = 0

    def __str__(self):
        return self.name

    @property
    def description(self):
        return ("positional-only", "positional or keyword",
                "variadic positional", "keyword-only",
                "variadic keyword")[self]


_ONLY = _ParameterKind.POSITIONAL_ONLY
_PLAIN = _ParameterKind.POSITIONAL_OR_KEYWORD
_REST = _ParameterKind.VAR_POSITIONAL
_NAMED = _ParameterKind.KEYWORD_ONLY
_OTHERS = _ParameterKind.VAR_KEYWORD


class Parameter:
    """One parameter of a function."""

    POSITIONAL_ONLY = _ONLY
    POSITIONAL_OR_KEYWORD = _PLAIN
    VAR_POSITIONAL = _REST
    KEYWORD_ONLY = _NAMED
    VAR_KEYWORD = _OTHERS
    empty = _empty

    def __init__(self, name, kind, *, default=_empty, annotation=_empty):
        try:
            self._kind = _ParameterKind(kind)
        except ValueError:
            raise ValueError(
                f"value {kind!r} is not a valid Parameter.kind") from None
        if default is not _empty and self._kind in (_REST, _OTHERS):
            raise ValueError(f"{self._kind.description} parameters cannot "
                             "have default values")
        if name is _empty:
            raise ValueError("name is a required attribute for Parameter")
        if not isinstance(name, str):
            raise TypeError("name must be a str, not a "
                            + type(name).__name__)
        if not name.isidentifier():
            raise ValueError(f"{name!r} is not a valid parameter name")
        self._name = name
        self._default = default
        self._annotation = annotation

    @property
    def name(self):
        return self._name

    @property
    def default(self):
        return self._default

    @property
    def annotation(self):
        return self._annotation

    @property
    def kind(self):
        return self._kind

    def replace(self, *, name=_empty, kind=_empty, annotation=_empty,
                default=_empty):
        # _empty can be meant, too; then nothing changes.
        return Parameter(self._name if name is _empty else name,
                         self._kind if kind is _empty else kind,
                         default=self._default if default is _empty
                         else default,
                         annotation=self._annotation if annotation is _empty
                         else annotation)

    __replace__ = replace

    def _text(self):
        text = self._name
        if self._annotation is not _empty:
            text += ": " + formatannotation(self._annotation)
        if self._default is not _empty:
            text += (" = " if self._annotation is not _empty else "=") + \
                repr(self._default)
        if self._kind == _REST:
            text = "*" + text
        elif self._kind == _OTHERS:
            text = "**" + text
        return text

    def __str__(self):
        return self._text()

    def __repr__(self):
        return f'<Parameter "{self}">'

    def __hash__(self):
        return hash((self._name, self._kind, self._annotation, self._default))

    def __eq__(self, other):
        if self is other:
            return True
        if not isinstance(other, Parameter):
            return NotImplemented
        return self._name == other._name and self._kind == other._kind and \
            self._default == other._default and \
            self._annotation == other._annotation


class BoundArguments:
    """The arguments of a call by the names of the parameters."""

    def __init__(self, signature, arguments):
        self.arguments = arguments
        self._signature = signature

    @property
    def signature(self):
        return self._signature

    @property
    def args(self):
        found = []
        for name, p in self._signature.parameters.items():
            if p.kind in (_OTHERS, _NAMED) or name not in self.arguments:
                break
            if p.kind == _REST:
                found.extend(self.arguments[name])
            else:
                found.append(self.arguments[name])
        return tuple(found)

    @property
    def kwargs(self):
        found = {}
        begun = False
        for name, p in self._signature.parameters.items():
            if not begun:
                if p.kind in (_OTHERS, _NAMED):
                    begun = True
                elif name not in self.arguments:
                    begun = True
                    continue
            if not begun or name not in self.arguments:
                continue
            if p.kind == _OTHERS:
                found.update(self.arguments[name])
            else:
                found[name] = self.arguments[name]
        return found

    def apply_defaults(self):
        """Puts in what was not given."""
        found = {}
        for name, p in self._signature.parameters.items():
            if name in self.arguments:
                found[name] = self.arguments[name]
            elif p.default is not _empty:
                found[name] = p.default
            elif p.kind == _REST:
                found[name] = ()
            elif p.kind == _OTHERS:
                found[name] = {}
        self.arguments = found

    def __eq__(self, other):
        if not isinstance(other, BoundArguments):
            return NotImplemented
        return self.signature == other.signature and \
            self.arguments == other.arguments

    def __repr__(self):
        return "<BoundArguments (" + ", ".join(
            [f"{k}={v!r}" for k, v in self.arguments.items()]) + ")>"


class Signature:
    """The parameters of a function and what it gives back."""

    empty = _empty

    def __init__(self, parameters=None, *, return_annotation=_empty,
                 __validate_parameters__=True):
        found = _OrderedDict()
        top = _ONLY
        with_value = False
        for p in parameters or ():
            if not isinstance(p, Parameter):
                raise TypeError(f"{p} is not a valid Parameter")
            if p.kind < top:
                raise ValueError(
                    "wrong parameter order: "
                    f"{top.description} parameter before "
                    f"{p.kind.description} parameter")
            top = p.kind
            if p.kind in (_ONLY, _PLAIN):
                if p.default is not _empty:
                    with_value = True
                elif with_value:
                    raise ValueError("non-default argument follows default "
                                     "argument")
            if p.name in found:
                raise ValueError(f"duplicate parameter name: {p.name!r}")
            found[p.name] = p
        self._parameters = _types.MappingProxyType(found)
        self._return_annotation = return_annotation

    @classmethod
    def from_callable(cls, obj, *, follow_wrapped=True, globals=None,
                      locals=None, eval_str=False):
        return _signature_of(obj, follow_wrapped)

    @property
    def parameters(self):
        return self._parameters

    @property
    def return_annotation(self):
        return self._return_annotation

    def replace(self, *, parameters=None, return_annotation=None):
        return Signature(self._parameters.values() if parameters is None
                         else parameters,
                         return_annotation=self._return_annotation
                         if return_annotation is None else return_annotation)

    __replace__ = replace

    def __hash__(self):
        return hash((tuple(self._parameters.values()),
                     self._return_annotation))

    def __eq__(self, other):
        if self is other:
            return True
        if not isinstance(other, Signature):
            return NotImplemented
        named = [{k: v for k, v in x._parameters.items() if v.kind == _NAMED}
                 for x in (self, other)]
        plain = [[v for v in x._parameters.values() if v.kind != _NAMED]
                 for x in (self, other)]
        return named[0] == named[1] and plain[0] == plain[1] and \
            self._return_annotation == other._return_annotation

    def bind(self, /, *args, **kwargs):
        return self._bind(args, kwargs, False)

    def bind_partial(self, /, *args, **kwargs):
        return self._bind(args, kwargs, True)

    def _bind(self, args, kwargs, partial):
        found = {}
        params = list(self._parameters.values())
        left = list(args)
        i = 0
        others = None
        only_given = []
        while i < len(params):
            p = params[i]
            if p.kind == _REST:
                found[p.name] = tuple(left)
                left = []
                i += 1
                break
            if p.kind in (_OTHERS, _NAMED):
                if left:
                    raise TypeError("too many positional arguments")
                if p.kind == _NAMED and p.default is _empty and \
                        p.name not in kwargs and not partial:
                    raise TypeError("missing a required keyword-only "
                                    f"argument: {p.name!r}")
                break
            if left:
                if p.name in kwargs and p.kind != _ONLY:
                    raise TypeError(f"multiple values for argument "
                                    f"{p.name!r}")
                found[p.name] = left.pop(0)
                i += 1
                continue
            if p.name in kwargs:
                if p.kind == _ONLY:
                    if p.default is _empty:
                        raise TypeError(f"missing a required positional-only "
                                        f"argument: {p.name!r}")
                    only_given.append(p)
                    i += 1
                    continue
                break
            if p.default is not _empty or partial:
                if p.default is not _empty and p.kind == _ONLY:
                    i += 1
                    continue
                break
            raise TypeError(f"missing a required argument: {p.name!r}")
        else:
            if left:
                raise TypeError("too many positional arguments")
        kwargs = dict(kwargs)
        for p in params[i:]:
            if p.kind == _OTHERS:
                others = p
                continue
            if p.kind == _REST:
                continue
            if p.name in kwargs and p.kind != _ONLY:
                found[p.name] = kwargs.pop(p.name)
            elif p.default is _empty and not partial:
                raise TypeError(f"missing a required argument: {p.name!r}")
        for p in params[:i]:
            if p.kind == _OTHERS:
                others = p
        if kwargs:
            if others is not None:
                found[others.name] = kwargs
            elif only_given:
                raise TypeError("got some positional-only arguments passed "
                                "as keyword arguments: "
                                + repr(", ".join(
                                    [p.name for p in only_given])))
            else:
                raise TypeError("got an unexpected keyword argument "
                                f"{next(iter(kwargs))!r}")
        return BoundArguments(self, found)

    def __repr__(self):
        return f"<Signature {self}>"

    def __str__(self):
        return self.format()

    def format(self, *, max_width=None, quote_annotation_strings=True):
        parts = []
        only = False
        star = True
        for p in self._parameters.values():
            if p.kind == _ONLY:
                only = True
            elif only:
                parts.append("/")
                only = False
            if p.kind == _REST:
                star = False
            elif p.kind == _NAMED and star:
                parts.append("*")
                star = False
            parts.append(str(p))
        if only:
            parts.append("/")
        text = "(" + ", ".join(parts) + ")"
        if max_width is not None and len(text) > max_width:
            text = "(\n    " + ",\n    ".join(parts) + "\n)"
        if self._return_annotation is not _empty:
            text += " -> " + formatannotation(self._return_annotation)
        return text


def signature(obj, *, follow_wrapped=True, globals=None, locals=None,
              eval_str=False):
    """The Signature of something that can be called."""
    return _signature_of(obj, follow_wrapped)


def _signature_of(obj, follow):
    if not callable(obj):
        raise TypeError(f"{obj!r} is not a callable object")
    if ismethod(obj):
        return _without_first(_signature_of(obj.__func__, follow))
    if follow:
        obj = unwrap(obj, stop=lambda f: hasattr(f, "__signature__") or
                     ismethod(f))
        if ismethod(obj):
            return _signature_of(obj, follow)
    given = getattr(obj, "__signature__", None)
    if given is not None:
        if not isinstance(given, Signature):
            raise TypeError(f"unexpected object {given!r} in __signature__ "
                            "attribute")
        return given
    if isfunction(obj):
        return _of_function(obj)
    from functools import partial
    if isinstance(obj, partial):
        return _of_partial(_signature_of(obj.func, follow), obj)
    if isbuiltin(obj) or isinstance(obj, _types.MethodDescriptorType):
        raise ValueError(f"no signature found for builtin {obj!r}")
    if isinstance(obj, type):
        return _of_class(obj, follow)
    call = type(obj).__call__
    return _without_first(_signature_of(call, follow))


def _of_class(cls, follow):
    call = _defined(type(cls), "__call__")
    if call is not None:
        return _without_first(_signature_of(call, follow))
    new = _defined(cls, "__new__")
    init = _defined(cls, "__init__")
    if new is not None and init is not None:
        # The one that stands nearer to the class.
        for base in cls.__mro__:
            if "__new__" in base.__dict__:
                init = None
                break
            if "__init__" in base.__dict__:
                break
    chosen = init if init is not None else new
    if chosen is not None:
        if isinstance(chosen, staticmethod):
            chosen = chosen.__func__
        return _without_first(_signature_of(chosen, follow))
    if cls.__init__ is object.__init__ and cls.__new__ is object.__new__:
        return Signature()
    raise ValueError(f"no signature found for builtin type {cls!r}")


def _defined(cls, name):
    """What the program itself has under this name in a class or in those
    that it comes from."""
    for base in cls.__mro__:
        if name in base.__dict__:
            value = base.__dict__[name]
            inner = value.__func__ if isinstance(value, staticmethod) \
                else value
            if isfunction(inner) or hasattr(inner, "__wrapped__"):
                return value
            return None
    return None


def _without_first(signature):
    params = list(signature.parameters.values())
    if not params or params[0].kind in (_OTHERS, _NAMED):
        raise ValueError("invalid method signature")
    if params[0].kind in (_ONLY, _PLAIN):
        params = params[1:]
    return signature.replace(parameters=params)


def _of_function(f):
    code = f.__code__
    names = code.co_varnames
    plain = code.co_argcount
    only = code.co_posonlyargcount
    named = code.co_kwonlyargcount
    types = getattr(f, "__annotations__", {})
    values = f.__defaults__ or ()
    others = f.__kwdefaults__ or {}
    params = []
    first = plain - len(values)
    for i in range(plain):
        params.append(Parameter(names[i], _ONLY if i < only else _PLAIN,
                                default=values[i - first] if i >= first
                                else _empty,
                                annotation=types.get(names[i], _empty)))
    k = plain + named
    if code.co_flags & CO_VARARGS:
        params.append(Parameter(names[k], _REST,
                                annotation=types.get(names[k], _empty)))
        k += 1
    for name in names[plain:plain + named]:
        params.append(Parameter(name, _NAMED,
                                default=others.get(name, _empty),
                                annotation=types.get(name, _empty)))
    if code.co_flags & CO_VARKEYWORDS:
        params.append(Parameter(names[k], _OTHERS,
                                annotation=types.get(names[k], _empty)))
    return Signature(params, return_annotation=types.get("return", _empty))


def _of_partial(signature, made):
    params = list(signature.parameters.values())
    try:
        bound = signature.bind_partial(*made.args, **made.keywords)
    except TypeError as e:
        raise ValueError(f"partial object {made!r} has incorrect "
                         "arguments") from e
    found = []
    named = False
    for p in params:
        name = p.name
        if name in bound.arguments:
            if p.kind == _ONLY:
                continue
            if p.kind == _PLAIN:
                if name in made.keywords:
                    named = True
                    found.append(p.replace(kind=_NAMED,
                                           default=made.keywords[name]))
                continue
            if p.kind == _NAMED:
                found.append(p.replace(default=made.keywords[name]))
                continue
        if named and p.kind == _PLAIN:
            p = p.replace(kind=_NAMED)
        elif named and p.kind == _REST:
            continue
        found.append(p)
    found.sort(key=lambda p: p.kind)
    return signature.replace(parameters=found)


FullArgSpec = _namedtuple("FullArgSpec", "args varargs varkw defaults "
                          "kwonlyargs kwonlydefaults annotations")


def getfullargspec(func):
    """The names of the parameters, their usual values and so on."""
    try:
        s = _signature_of(func.__func__ if ismethod(func) else func, False)
    except Exception as e:
        raise TypeError("unsupported callable") from e
    args = []
    named = []
    varargs = varkw = None
    values = []
    others = {}
    types = {}
    if s.return_annotation is not _empty:
        types["return"] = s.return_annotation
    for p in s.parameters.values():
        if p.kind in (_ONLY, _PLAIN):
            args.append(p.name)
            if p.default is not _empty:
                values.append(p.default)
        elif p.kind == _REST:
            varargs = p.name
        elif p.kind == _NAMED:
            named.append(p.name)
            if p.default is not _empty:
                others[p.name] = p.default
        else:
            varkw = p.name
        if p.annotation is not _empty:
            types[p.name] = p.annotation
    return FullArgSpec(args, varargs, varkw, tuple(values) or None, named,
                       others or None, types)


ArgInfo = _namedtuple("ArgInfo", "args varargs keywords locals")


def getcallargs(func, /, *positional, **named):
    if ismethod(func) and func.__self__ is not None:
        positional = (func.__self__,) + positional
        func = func.__func__
    bound = _of_function(func).bind(*positional, **named)
    bound.apply_defaults()
    # Those with a star come before the ones that need their names.
    found = bound.arguments
    kinds = {p.name: p.kind for p in bound.signature.parameters.values()}
    return {name: found[name] for name in
            sorted(found, key=lambda x: kinds[x] == _NAMED)}
