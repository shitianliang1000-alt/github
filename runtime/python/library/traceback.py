"""The steps that led to an exception, as texts or one by one."""

import sys
import _traces

__all__ = ["extract_stack", "extract_tb", "format_exception",
           "format_exception_only", "format_list", "format_stack",
           "format_tb", "print_exc", "format_exc", "print_exception",
           "print_last", "print_stack", "print_tb", "clear_frames",
           "FrameSummary", "StackSummary", "TracebackException",
           "walk_stack", "walk_tb", "print_list"]

_NOTHING = object()


class FrameSummary:
    """One step."""

    def __init__(self, filename, lineno, name, *, lookup_line=True,
                 locals=None, line=None, end_lineno=None, colno=None,
                 end_colno=None, **kwargs):
        self.filename = filename
        self.lineno = lineno
        self.name = name
        self.locals = locals
        self.end_lineno = lineno if end_lineno is None else end_lineno
        self.colno = colno
        self.end_colno = end_colno
        self._line = line
        self._shown = None

    @property
    def line(self):
        if self._line is None:
            if self.lineno is None:
                return None
            import linecache
            self._line = linecache.getline(self.filename, self.lineno)
        return self._line.strip()

    def __repr__(self):
        return (f"<FrameSummary file {self.filename}, line {self.lineno} in "
                f"{self.name}>")

    def __eq__(self, other):
        if isinstance(other, FrameSummary):
            return tuple(self) == tuple(other)
        if isinstance(other, tuple):
            return tuple(self) == other
        return NotImplemented

    def __getitem__(self, i):
        return (self.filename, self.lineno, self.name, self.line)[i]

    def __iter__(self):
        return iter((self.filename, self.lineno, self.name, self.line))

    def __len__(self):
        return 4

    def _text(self):
        if self._shown is not None:
            return self._shown
        text = f'  File "{self.filename}", line {self.lineno}, in {self.name}\n'
        if self.line:
            text += f"    {self.line}\n"
        if self.locals:
            for name in sorted(self.locals):
                text += f"    {name} = {self.locals[name]}\n"
        return text


def _step(step):
    path, line, name, space, last, column, end, text = step
    made = FrameSummary(path, line, name, end_lineno=last, colno=column,
                        end_colno=end)
    made._shown = text
    return made


def _limited(steps, limit):
    if limit is None:
        limit = getattr(sys, "tracebacklimit", None)
        if limit is None:
            return steps
        limit = max(limit, 0)
    return steps[:limit] if limit >= 0 else steps[limit:]


class StackSummary(list):
    """A list of steps."""

    @classmethod
    def extract(cls, frame_gen, *, limit=None, lookup_lines=True,
                capture_locals=False):
        made = [FrameSummary(frame.f_code.co_filename, line,
                             frame.f_code.co_name)
                for frame, line in frame_gen]
        return cls(_limited(made, limit))

    @classmethod
    def from_list(cls, a_list):
        found = cls()
        for x in a_list:
            if not isinstance(x, FrameSummary):
                path, line, name, text = x
                x = FrameSummary(path, line, name, line=text)
            found.append(x)
        return found

    def format_frame_summary(self, frame_summary):
        return frame_summary._text()

    def format(self):
        found = []
        last = None
        count = 0
        for step in self:
            here = step.filename, step.lineno, step.name
            if here != last:
                _add_repeated(found, count)
                last = here
                count = 0
            count += 1
            if count <= 3:
                found.append(self.format_frame_summary(step))
        _add_repeated(found, count)
        return found


def _add_repeated(found, count):
    if count > 3:
        count -= 3
        found.append(f"  [Previous line repeated {count} more "
                     f"time{'s' if count > 1 else ''}]\n")


def walk_tb(tb):
    while tb is not None:
        yield tb.tb_frame, tb.tb_lineno
        tb = tb.tb_next


def walk_stack(f):
    if f is None:
        f = sys._getframe(1)
    while f is not None:
        yield f, f.f_lineno
        f = f.f_back


def extract_tb(tb, limit=None):
    steps = [_step(x) for x in _traces.steps(tb)]
    return StackSummary(_limited(steps, limit))


def extract_stack(f=None, limit=None):
    if f is None:
        steps = [FrameSummary(path, line, name)
                 for path, line, name, space in _traces.stack()]
    else:
        steps = [FrameSummary(x.f_code.co_filename, line, x.f_code.co_name)
                 for x, line in walk_stack(f)]
        steps.reverse()
    if limit is None:
        limit = getattr(sys, "tracebacklimit", None)
    if limit is not None:
        steps = steps[-limit:] if limit > 0 else [] if limit == 0 else \
            steps[:-limit]
    return StackSummary(steps)


def format_list(extracted_list):
    return StackSummary.from_list(extracted_list).format()


def format_tb(tb, limit=None):
    return extract_tb(tb, limit).format()


def format_stack(f=None, limit=None):
    return extract_stack(f, limit).format()


def _write(texts, file):
    if file is None:
        file = sys.stderr
    for text in texts:
        print(text, file=file, end="")


def print_list(extracted_list, file=None):
    _write(format_list(extracted_list), file)


def print_tb(tb, limit=None, file=None):
    _write(format_tb(tb, limit), file)


def print_stack(f=None, limit=None, file=None):
    _write(format_stack(f, limit), file)


class TracebackException:
    """An exception with all that is shown for it."""

    def __init__(self, exc_type, exc_value, exc_traceback, *, limit=None,
                 lookup_lines=True, capture_locals=False, compact=False,
                 max_group_width=15, max_group_depth=10, save_exc_type=True,
                 _seen=None):
        seen = [] if _seen is None else _seen
        seen.append(exc_value)
        self.exc_type = exc_type
        self.exc_type_str = "NoneType"
        if exc_type is not None:
            self.exc_type_str = exc_type.__qualname__
            if exc_type.__module__ not in ("__main__", "builtins"):
                self.exc_type_str = (exc_type.__module__ + "." +
                                     self.exc_type_str)
        self._value = exc_value
        self._str = "None" if exc_value is None else str(exc_value)
        self.stack = extract_tb(exc_traceback, limit)
        self._has_steps = exc_traceback is not None
        self.exceptions = None
        self.__cause__ = self.__context__ = None
        self.__suppress_context__ = False
        self.__notes__ = getattr(exc_value, "__notes__", None)
        if exc_value is None:
            return
        self.__suppress_context__ = exc_value.__suppress_context__
        more = {"limit": limit, "_seen": seen}
        x = exc_value.__cause__
        if x is not None and not _is_in(x, seen):
            self.__cause__ = TracebackException(type(x), x, x.__traceback__,
                                                **more)
        x = exc_value.__context__
        if x is not None and not _is_in(x, seen):
            self.__context__ = TracebackException(type(x), x, x.__traceback__,
                                                  **more)
        if isinstance(exc_value, BaseExceptionGroup):
            self.exceptions = [
                TracebackException(type(x), x, x.__traceback__, **more)
                for x in exc_value.exceptions]
        if isinstance(exc_value, SyntaxError):
            self.filename = exc_value.filename
            self.lineno = exc_value.lineno
            self.text = exc_value.text
            self.offset = exc_value.offset
            self.msg = exc_value.msg

    @classmethod
    def from_exception(cls, exc, *args, **kwargs):
        return cls(type(exc), exc, exc.__traceback__, *args, **kwargs)

    @property
    def exc_type_name(self):
        return self.exc_type_str

    def __str__(self):
        return self._str

    def format_exception_only(self, *, show_group=False, **kwargs):
        if self._value is None:
            yield f"{self.exc_type_str}: None\n"
            return
        text = _traces.last_lines(self._value)
        if isinstance(self._value, SyntaxError) or self.__notes__:
            yield from text.splitlines(keepends=True)
        else:
            yield text

    def format(self, *, chain=True, **kwargs):
        if chain:
            if self.__cause__ is not None:
                yield from self.__cause__.format()
                yield ("\nThe above exception was the direct cause of the "
                       "following exception:\n\n")
            elif self.__context__ is not None and \
                    not self.__suppress_context__:
                yield from self.__context__.format()
                yield ("\nDuring handling of the above exception, another "
                       "exception occurred:\n\n")
        if self.exceptions is not None:
            yield from _group(self, self._has_steps, "Exception Group ")
            return
        if self._has_steps:
            yield "Traceback (most recent call last):\n"
            yield from self.stack.format()
        yield from self.format_exception_only()

    def print(self, *, file=None, chain=True, **kwargs):
        _write(self.format(chain=chain), file)


def _group(e, has_steps, title):
    """Lines of a group of exceptions, with those in it to the right."""
    lines = []
    if has_steps:
        lines.append(f"{title}Traceback (most recent call last):\n")
        lines += e.stack.format()
    lines += e.format_exception_only()
    for i, text in enumerate(lines):
        for line in text.splitlines(keepends=True):
            yield ("  + " if i == 0 and has_steps else "  | ") + line
    many = len(e.exceptions)
    for i, x in enumerate(e.exceptions[:15], 1):
        yield f"{'  +-' if i == 1 else '    '}+---------------- {i} " \
            "----------------\n"
        if x.exceptions is not None:
            inside = _group(x, x._has_steps, "Exception Group ")
            for line in inside:
                yield "  " + line
        else:
            for text in x.format():
                for line in text.splitlines(keepends=True):
                    yield "    | " + line
    if many <= 15 and e.exceptions[-1].exceptions is not None:
        return
    if many > 15:
        yield "    +---------------- ... ----------------\n"
        more = many - 15
        yield f"    | and {more} more exception{'s' if more > 1 else ''}\n"
    yield "    +------------------------------------\n"


def _is_in(x, seen):
    for y in seen:
        if x is y:
            return True
    return False


def _three(exc, value, tb):
    """An exception given as one value or as three."""
    if value is _NOTHING and tb is _NOTHING:
        if exc is None:
            return None, None, None
        if isinstance(exc, BaseException):
            return type(exc), exc, exc.__traceback__
        raise TypeError("Exception expected for value, "
                        f"{type(exc).__name__} found")
    if value is _NOTHING or tb is _NOTHING:
        raise ValueError("Both or neither of value and tb must be given")
    return type(value) if value is not None else None, value, tb


def format_exception(exc, /, value=_NOTHING, tb=_NOTHING, limit=None,
                     chain=True, **kwargs):
    t, value, tb = _three(exc, value, tb)
    return list(TracebackException(t, value, tb, limit=limit).format(
        chain=chain))


def print_exception(exc, /, value=_NOTHING, tb=_NOTHING, limit=None,
                    file=None, chain=True, **kwargs):
    _write(format_exception(exc, value, tb, limit, chain), file)


def format_exception_only(exc, /, value=_NOTHING, *, show_group=False,
                          **kwargs):
    if value is _NOTHING:
        value = exc
    return list(TracebackException(type(value) if value is not None else None,
                                   value, None).format_exception_only())


def format_exc(limit=None, chain=True):
    return "".join(format_exception(sys.exception(), limit=limit,
                                    chain=chain))


def print_exc(limit=None, file=None, chain=True):
    print_exception(sys.exception(), limit=limit, file=file, chain=chain)


def print_last(limit=None, file=None, chain=True):
    raise ValueError("no last exception")


def clear_frames(tb):
    pass
