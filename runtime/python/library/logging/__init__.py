"""Notes about what a program does, with their importance and time."""

import _osumium
import os
import sys
import time
import _traces

__all__ = ["BASIC_FORMAT", "BufferingFormatter", "CRITICAL", "DEBUG", "ERROR",
           "FATAL", "FileHandler", "Filter", "Formatter", "Handler", "INFO",
           "LogRecord", "Logger", "LoggerAdapter", "NOTSET", "NullHandler",
           "StreamHandler", "WARN", "WARNING", "addLevelName", "basicConfig",
           "captureWarnings", "critical", "debug", "disable", "error",
           "exception", "fatal", "getLevelName", "getLogger",
           "getLoggerClass", "info", "log", "makeLogRecord",
           "setLoggerClass", "shutdown", "warn", "warning",
           "getLogRecordFactory", "setLogRecordFactory", "lastResort",
           "raiseExceptions", "getLevelNamesMapping", "getHandlerByName",
           "getHandlerNames"]

CRITICAL = 50
FATAL = 50
ERROR = 40
WARNING = 30
WARN = 30
INFO = 20
DEBUG = 10
NOTSET = 0

# Whether errors while something is written down are shown.
raiseExceptions = True
logThreads = True
logMultiprocessing = True
logProcesses = True
logAsyncioTasks = True

_startTime = time.time_ns()
_name_of = {50: "CRITICAL", 40: "ERROR", 30: "WARNING", 20: "INFO",
            10: "DEBUG", 0: "NOTSET"}
_level_of = {"CRITICAL": 50, "FATAL": 50, "ERROR": 40, "WARN": 30,
             "WARNING": 30, "INFO": 20, "DEBUG": 10, "NOTSET": 0}


def getLevelNamesMapping():
    return _level_of.copy()


def getLevelName(level):
    found = _name_of.get(level)
    if found is None:
        found = _level_of.get(level)
    return "Level " + str(level) if found is None else found


def addLevelName(level, levelName):
    _name_of[level] = levelName
    _level_of[levelName] = level


def _checkLevel(level):
    if isinstance(level, int):
        return level
    if not isinstance(level, str):
        raise TypeError("Level not an integer or a valid string: " +
                        repr(level))
    if level not in _level_of:
        raise ValueError("Unknown level: " + repr(level))
    return _level_of[level]


# ---------------------------------------------------------------- one note

class LogRecord:
    def __init__(self, name, level, pathname, lineno, msg, args, exc_info,
                 func=None, sinfo=None, **kwargs):
        now = time.time_ns()
        self.name = name
        self.msg = msg
        if args and len(args) == 1 and isinstance(args[0], dict) and args[0]:
            args = args[0]
        self.args = args
        self.levelname = getLevelName(level)
        self.levelno = level
        self.pathname = pathname
        self.filename = pathname
        self.module = "Unknown module"
        if isinstance(pathname, str):
            self.filename = pathname[max(pathname.rfind("/"),
                                         pathname.rfind(os.sep)) + 1:]
            self.module = self.filename
            if self.filename.rfind(".") > 0:
                self.module = self.filename[:self.filename.rfind(".")]
        self.exc_info = exc_info
        self.exc_text = None
        self.stack_info = sinfo
        self.lineno = lineno
        self.funcName = func
        self.created = now / 1000000000
        self.msecs = now % 1000000000 // 1000000 + 0.0
        self.relativeCreated = (now - _startTime) / 1000000
        self.thread, self.threadName = _osumium.thread() if logThreads else (None, None)
        self.processName = "MainProcess" if logMultiprocessing else None
        self.process = os.getpid() if logProcesses else None
        self.taskName = None

    def __repr__(self):
        return (f"<LogRecord: {self.name}, {self.levelno}, {self.pathname}, "
                f'{self.lineno}, "{self.msg}">')

    def getMessage(self):
        text = str(self.msg)
        if self.args:
            text = text % self.args
        return text


_factory = LogRecord


def setLogRecordFactory(factory):
    global _factory
    _factory = factory


def getLogRecordFactory():
    return _factory


def makeLogRecord(dict):
    record = _factory(None, None, "", 0, "", (), None, None)
    record.__dict__.update(dict)
    return record


# ---------------------------------------------------------------- how it looks

BASIC_FORMAT = "%(levelname)s:%(name)s:%(message)s"


class PercentStyle:
    default_format = "%(message)s"
    asctime_format = "%(asctime)s"
    asctime_search = "%(asctime)"

    def __init__(self, fmt, *, defaults=None):
        self._fmt = fmt or self.default_format
        self._defaults = defaults

    def usesTime(self):
        return self._fmt.find(self.asctime_search) >= 0

    def validate(self):
        if not _has_field(self._fmt):
            raise ValueError(f"Invalid format '{self._fmt}' for "
                             f"'{self.default_format[0]}' style")

    def _values(self, record):
        if self._defaults:
            return self._defaults | record.__dict__
        return record.__dict__

    def _format(self, record):
        return self._fmt % self._values(record)

    def format(self, record):
        try:
            return self._format(record)
        except KeyError as e:
            raise ValueError(f"Formatting field not found in record: {e}")


def _has_field(text):
    """Whether there is something like %(name)-8s."""
    at = text.find("%(")
    while at >= 0:
        i = at + 2
        while text[i:i + 1].isalnum() or text[i:i + 1] == "_":
            i += 1
        if i > at + 2 and text[i:i + 1] == ")":
            i += 1
            while text[i:i + 1] and text[i] in "#0+ -":
                i += 1
            while text[i:i + 1].isdigit() or text[i:i + 1] == "*":
                i += 1
            if text[i:i + 1] == ".":
                i += 1
                while text[i:i + 1].isdigit() or text[i:i + 1] == "*":
                    i += 1
            if text[i:i + 1] and text[i].lower() in "diouxefgcrsa%":
                return True
        at = text.find("%(", at + 2)
    return False


class StrFormatStyle(PercentStyle):
    default_format = "{message}"
    asctime_format = "{asctime}"
    asctime_search = "{asctime"

    def _format(self, record):
        return self._fmt.format(**self._values(record))

    def validate(self):
        from string import _parse
        fields = 0
        try:
            for text, name, spec, change in _parse(self._fmt):
                if name:
                    if not _is_path(name):
                        raise ValueError("invalid field name/expression: " +
                                         repr(name))
                    fields += 1
                if change and change not in "rsa":
                    raise ValueError("invalid conversion: " + repr(change))
                if spec and not _is_spec(spec):
                    raise ValueError("bad specifier: " + repr(spec))
        except ValueError as e:
            raise ValueError("invalid format: " + str(e))
        if not fields:
            raise ValueError("invalid format: no fields")


def _word(text, i):
    """Where the letters, digits and _ from i on end."""
    while i < len(text) and (text[i].isalnum() or text[i] == "_"):
        i += 1
    return i


def _is_path(name):
    """Whether it looks like name, name.part or name[key]."""
    i = _word(name, 0)
    if i == 0:
        return False
    while i < len(name):
        if name[i] == ".":
            j = _word(name, i + 1)
        elif name[i] == "[":
            j = name.find("]", i + 2)
            if j >= 0:
                j += 1
        else:
            return False
        if j <= i + 1:
            return False
        i = j
    return True


def _size(spec, i):
    """Where a number or {name} ends that begins at i."""
    if spec[i:i + 1] == "{":
        j = _word(spec, i + 1)
        return j + 1 if j > i + 1 and spec[j:j + 1] == "}" else i
    while spec[i:i + 1].isdecimal():
        i += 1
    return i


def _is_spec(spec):
    """Whether it looks like >8, 08.3f or <{width}."""
    i = 0
    if spec[1:2] and spec[1:2] in "<=>^":
        i = 2
    elif spec[0] in "<=>^":
        i = 1
    for signs in "+ -", "#", "0":
        if spec[i:i + 1] and spec[i] in signs:
            i += 1
    i = _size(spec, i)
    if spec[i:i + 1] and spec[i] in ",_":
        i += 1
    if spec[i:i + 1] == ".":
        j = _size(spec, i + 1)
        if j == i + 1:
            return False
        i = j
    if spec[i:i + 1] and spec[i].lower() in "bcdefgnosx%":
        i += 1
    return i == len(spec)


class StringTemplateStyle(PercentStyle):
    default_format = "${message}"
    asctime_format = "${asctime}"
    asctime_search = "${asctime}"

    def usesTime(self):
        return "$asctime" in self._fmt or "${asctime}" in self._fmt

    def validate(self):
        fields = 0
        for text, is_name in _dollars(self._fmt):
            if is_name:
                fields += 1
            elif text == "$":
                raise ValueError("invalid format: bare '$' not allowed")
        if not fields:
            raise ValueError("invalid format: no fields")

    def _format(self, record):
        values = self._values(record)
        parts = []
        for text, is_name in _dollars(self._fmt):
            if is_name:
                text = str(values[text])
            elif text == "$$":
                text = "$"
            elif text == "$":
                # Finds the same place and says where it is.
                import string
                string.Template(self._fmt).substitute(values)
            parts.append(text)
        return "".join(parts)


def _dollars(text):
    """The parts of a text with $name and ${name}: (part, whether it is a
    name). A $ that belongs to nothing is a part of its own, $$ too."""
    parts = []
    i = 0
    while i < len(text):
        j = text.find("$", i)
        if j < 0:
            j = len(text)
        if j > i:
            parts.append((text[i:j], False))
        i = j + 1
        if i > len(text):
            break
        if text[i:i + 1] == "$":
            parts.append(("$$", False))
            i += 1
            continue
        braced = text[i:i + 1] == "{"
        start = i + braced
        end = start
        while end < len(text) and text[end].isascii() and (
                text[end].isalpha() or text[end] == "_" or
                end > start and text[end].isdigit()):
            end += 1
        if end == start or braced and text[end:end + 1] != "}":
            parts.append(("$", False))
        else:
            parts.append((text[start:end], True))
            i = end + braced
    return parts


def _style_of(style):
    if style == "%":
        return PercentStyle
    if style == "{":
        return StrFormatStyle
    if style == "$":
        return StringTemplateStyle
    raise ValueError("Style must be one of: %,{,$")


class Formatter:
    converter = time.localtime
    default_time_format = "%Y-%m-%d %H:%M:%S"
    default_msec_format = "%s,%03d"

    def __init__(self, fmt=None, datefmt=None, style="%", validate=True, *,
                 defaults=None):
        self._style = _style_of(style)(fmt, defaults=defaults)
        if validate:
            self._style.validate()
        self._fmt = self._style._fmt
        self.datefmt = datefmt

    def formatTime(self, record, datefmt=None):
        now = self.converter(record.created)
        if datefmt:
            return time.strftime(datefmt, now)
        text = time.strftime(self.default_time_format, now)
        if self.default_msec_format:
            text = self.default_msec_format % (text, record.msecs)
        return text

    def formatException(self, ei):
        text = _traces.text_of(ei[1]) if ei[1] is not None else \
            "NoneType: None"
        return text[:-1] if text[-1:] == "\n" else text

    def usesTime(self):
        return self._style.usesTime()

    def formatMessage(self, record):
        return self._style.format(record)

    def formatStack(self, stack_info):
        return stack_info

    def format(self, record):
        record.message = record.getMessage()
        if self.usesTime():
            record.asctime = self.formatTime(record, self.datefmt)
        text = self.formatMessage(record)
        if record.exc_info and not record.exc_text:
            record.exc_text = self.formatException(record.exc_info)
        if record.exc_text:
            if text[-1:] != "\n":
                text += "\n"
            text += record.exc_text
        if record.stack_info:
            if text[-1:] != "\n":
                text += "\n"
            text += self.formatStack(record.stack_info)
        return text


_defaultFormatter = Formatter()


class BufferingFormatter:
    def __init__(self, linefmt=None):
        self.linefmt = linefmt or _defaultFormatter

    def formatHeader(self, records):
        return ""

    def formatFooter(self, records):
        return ""

    def format(self, records):
        if not records:
            return ""
        return (self.formatHeader(records) +
                "".join([self.linefmt.format(x) for x in records]) +
                self.formatFooter(records))


# ---------------------------------------------------------------- which are taken

class Filter:
    def __init__(self, name=""):
        self.name = name
        self.nlen = len(name)

    def filter(self, record):
        return (self.nlen == 0 or self.name == record.name or
                record.name.startswith(self.name + "."))


class Filterer:
    def __init__(self):
        self.filters = []

    def addFilter(self, filter):
        if filter not in self.filters:
            self.filters.append(filter)

    def removeFilter(self, filter):
        if filter in self.filters:
            self.filters.remove(filter)

    def filter(self, record):
        for x in self.filters:
            found = x.filter(record) if hasattr(x, "filter") else x(record)
            if not found:
                return False
            if isinstance(found, LogRecord):
                record = found
        return record


# ---------------------------------------------------------------- where they go

# The handlers by name, and all that there are.
_named = {}
_all = []


def getHandlerByName(name):
    return _named.get(name)


def getHandlerNames():
    return frozenset(_named)


class _Lock:
    """While a handler writes, no other thread goes on."""

    def acquire(self, *args):
        _osumium.hold()
        return True

    def release(self):
        _osumium.let_go()

    def __enter__(self):
        _osumium.hold()
        return True

    def __exit__(self, *args):
        _osumium.let_go()


class Handler(Filterer):
    def __init__(self, level=NOTSET):
        Filterer.__init__(self)
        self._name = None
        self.level = _checkLevel(level)
        self.formatter = None
        self._closed = False
        _all.append(self)
        self.createLock()

    @property
    def name(self):
        return self._name

    @name.setter
    def name(self, name):
        _named.pop(self._name, None)
        self._name = name
        if name:
            _named[name] = self

    def get_name(self):
        return self._name

    def set_name(self, name):
        self.name = name

    def createLock(self):
        self.lock = _Lock()

    def acquire(self):
        if self.lock:
            self.lock.acquire()

    def release(self):
        if self.lock:
            self.lock.release()

    def setLevel(self, level):
        self.level = _checkLevel(level)

    def format(self, record):
        return (self.formatter or _defaultFormatter).format(record)

    def emit(self, record):
        raise NotImplementedError("emit must be implemented by Handler "
                                  "subclasses")

    def handle(self, record):
        found = self.filter(record)
        if isinstance(found, LogRecord):
            record = found
        if found:
            self.acquire()
            try:
                self.emit(record)
            finally:
                self.release()
        return found

    def setFormatter(self, fmt):
        self.formatter = fmt

    def flush(self):
        pass

    def close(self):
        self._closed = True
        _named.pop(self._name, None)

    def handleError(self, record):
        """Shows what went wrong while a note was written."""
        if not raiseExceptions or not sys.stderr:
            return
        try:
            write = sys.stderr.write
            write("--- Logging error ---\n")
            write(_traces.text_of(sys.exception()))
            write("Call stack:\n")
            write(_traces.stack_text())
            try:
                write(f"Message: {record.msg!r}\n"
                      f"Arguments: {record.args}\n")
            except RecursionError:
                raise
            except Exception:
                write("Unable to print the message and arguments - possible "
                      "formatting error.\nUse the traceback above to help "
                      "find the error.\n")
        except OSError:
            pass

    def __repr__(self):
        return f"<{type(self).__name__} ({getLevelName(self.level)})>"


class StreamHandler(Handler):
    terminator = "\n"

    def __init__(self, stream=None):
        Handler.__init__(self)
        self.stream = sys.stderr if stream is None else stream

    def flush(self):
        if self.stream and hasattr(self.stream, "flush"):
            self.stream.flush()

    def emit(self, record):
        try:
            self.stream.write(self.format(record) + self.terminator)
            self.flush()
        except RecursionError:
            raise
        except Exception:
            self.handleError(record)

    def setStream(self, stream):
        if stream is self.stream:
            return None
        old = self.stream
        self.flush()
        self.stream = stream
        return old

    def __repr__(self):
        name = str(getattr(self.stream, "name", ""))
        if name:
            name += " "
        return (f"<{type(self).__name__} {name}"
                f"({getLevelName(self.level)})>")


class FileHandler(StreamHandler):
    def __init__(self, filename, mode="a", encoding=None, delay=False,
                 errors=None):
        import os.path
        filename = os.fspath(filename)
        self.baseFilename = os.path.abspath(filename)
        self.mode = mode
        self.encoding = encoding
        if encoding is None and "b" not in mode:
            self.encoding = "locale"
        self.errors = errors
        self.delay = delay
        self._builtin_open = open
        if delay:
            Handler.__init__(self)
            self.stream = None
        else:
            StreamHandler.__init__(self, self._open())

    def close(self):
        if self.stream:
            try:
                self.flush()
            finally:
                stream = self.stream
                self.stream = None
                stream.close()
        StreamHandler.close(self)

    def _open(self):
        return open(self.baseFilename, self.mode, encoding=self.encoding,
                    errors=self.errors)

    def emit(self, record):
        if self.stream is None:
            if self.mode != "w" or not self._closed:
                self.stream = self._open()
        if self.stream:
            StreamHandler.emit(self, record)

    def __repr__(self):
        return (f"<{type(self).__name__} {self.baseFilename} "
                f"({getLevelName(self.level)})>")


class NullHandler(Handler):
    def handle(self, record):
        pass

    def emit(self, record):
        pass

    def createLock(self):
        self.lock = None

    def __repr__(self):
        return f"<{type(self).__name__} ({getLevelName(self.level)})>"


class _StderrHandler(StreamHandler):
    """Writes to what sys.stderr is at the moment."""

    def __init__(self, level=NOTSET):
        Handler.__init__(self, level)

    @property
    def stream(self):
        return sys.stderr


lastResort = _StderrHandler(WARNING)


# ---------------------------------------------------------------- the loggers

class PlaceHolder:
    """Something between two loggers that nobody has asked for yet."""

    def __init__(self, alogger):
        self.loggerMap = {alogger: None}

    def append(self, alogger):
        self.loggerMap[alogger] = None


_loggerClass = None


def setLoggerClass(klass):
    global _loggerClass
    if klass is not Logger and not issubclass(klass, Logger):
        raise TypeError("logger not derived from logging.Logger: " +
                        klass.__name__)
    _loggerClass = klass


def getLoggerClass():
    return _loggerClass


class Manager:
    def __init__(self, rootnode):
        self.root = rootnode
        self._disable = 0
        self.emittedNoHandlerWarning = False
        self.loggerDict = {}
        self.loggerClass = None
        self.logRecordFactory = None

    @property
    def disable(self):
        return self._disable

    @disable.setter
    def disable(self, value):
        self._disable = _checkLevel(value)

    def setLoggerClass(self, klass):
        self.loggerClass = klass

    def setLogRecordFactory(self, factory):
        self.logRecordFactory = factory

    def getLogger(self, name):
        if not isinstance(name, str):
            raise TypeError("A logger name must be a string")
        found = self.loggerDict.get(name)
        if isinstance(found, Logger):
            return found
        made = (self.loggerClass or _loggerClass)(name)
        made.manager = self
        self.loggerDict[name] = made
        if found is not None:
            # Those below it: now it is between them and their parents.
            for x in found.loggerMap:
                if x.parent.name[:len(name)] != name:
                    made.parent = x.parent
                    x.parent = made
        parent = None
        at = name.rfind(".")
        while at > 0 and parent is None:
            above = name[:at]
            x = self.loggerDict.get(above)
            if x is None:
                self.loggerDict[above] = PlaceHolder(made)
            elif isinstance(x, Logger):
                parent = x
            else:
                x.append(made)
            at = name.rfind(".", 0, at)
        made.parent = parent or self.root
        return made


class Logger(Filterer):
    def __init__(self, name, level=NOTSET):
        Filterer.__init__(self)
        self.name = name
        self.level = _checkLevel(level)
        self.parent = None
        self.propagate = True
        self.handlers = []
        self.disabled = False

    def setLevel(self, level):
        self.level = _checkLevel(level)

    def debug(self, msg, *args, **kwargs):
        if self.isEnabledFor(DEBUG):
            self._log(DEBUG, msg, args, **kwargs)

    def info(self, msg, *args, **kwargs):
        if self.isEnabledFor(INFO):
            self._log(INFO, msg, args, **kwargs)

    def warning(self, msg, *args, **kwargs):
        if self.isEnabledFor(WARNING):
            self._log(WARNING, msg, args, **kwargs)

    def warn(self, msg, *args, **kwargs):
        import warnings
        warnings.warn("The 'warn' method is deprecated, use 'warning' "
                      "instead", DeprecationWarning, 2)
        self.warning(msg, *args, **kwargs)

    def error(self, msg, *args, **kwargs):
        if self.isEnabledFor(ERROR):
            self._log(ERROR, msg, args, **kwargs)

    def exception(self, msg, *args, exc_info=True, **kwargs):
        self.error(msg, *args, exc_info=exc_info, **kwargs)

    def critical(self, msg, *args, **kwargs):
        if self.isEnabledFor(CRITICAL):
            self._log(CRITICAL, msg, args, **kwargs)

    def fatal(self, msg, *args, **kwargs):
        self.critical(msg, *args, **kwargs)

    def log(self, level, msg, *args, **kwargs):
        if not isinstance(level, int):
            if raiseExceptions:
                raise TypeError("level must be an integer")
            return
        if self.isEnabledFor(level):
            self._log(level, msg, args, **kwargs)

    def findCaller(self, stack_info=False, stacklevel=1):
        found = _traces.caller(stacklevel) or _traces.caller(1)
        sinfo = None
        if stack_info:
            sinfo = "Stack (most recent call last):\n" + \
                _traces.stack_text()[:-1]
        if found is None:
            return "(unknown file)", 0, "(unknown function)", sinfo
        return found[0], found[1], found[2], sinfo

    def makeRecord(self, name, level, fn, lno, msg, args, exc_info, func=None,
                   extra=None, sinfo=None):
        record = _factory(name, level, fn, lno, msg, args, exc_info, func,
                          sinfo)
        if extra is not None:
            for key in extra:
                if key in ("message", "asctime") or key in record.__dict__:
                    raise KeyError("Attempt to overwrite " + repr(key) +
                                   " in LogRecord")
                record.__dict__[key] = extra[key]
        return record

    def _log(self, level, msg, args, exc_info=None, extra=None,
             stack_info=False, stacklevel=1):
        path, line, func, sinfo = self.findCaller(stack_info, stacklevel)
        if exc_info:
            if isinstance(exc_info, BaseException):
                exc_info = type(exc_info), exc_info, exc_info.__traceback__
            elif not isinstance(exc_info, tuple):
                exc_info = sys.exc_info()
        self.handle(self.makeRecord(self.name, level, path, line, msg, args,
                                    exc_info, func, extra, sinfo))

    def handle(self, record):
        if self.disabled:
            return
        found = self.filter(record)
        if not found:
            return
        if isinstance(found, LogRecord):
            record = found
        self.callHandlers(record)

    def addHandler(self, hdlr):
        if hdlr not in self.handlers:
            self.handlers.append(hdlr)

    def removeHandler(self, hdlr):
        if hdlr in self.handlers:
            self.handlers.remove(hdlr)

    def hasHandlers(self):
        x = self
        while x:
            if x.handlers:
                return True
            x = x.parent if x.propagate else None
        return False

    def callHandlers(self, record):
        x = self
        found = 0
        while x:
            for hdlr in x.handlers:
                found += 1
                if record.levelno >= hdlr.level:
                    hdlr.handle(record)
            x = x.parent if x.propagate else None
        if found == 0:
            if lastResort:
                if record.levelno >= lastResort.level:
                    lastResort.handle(record)
            elif raiseExceptions and \
                    not self.manager.emittedNoHandlerWarning:
                sys.stderr.write("No handlers could be found for logger "
                                 f'"{self.name}"\n')
                self.manager.emittedNoHandlerWarning = True

    def getEffectiveLevel(self):
        x = self
        while x:
            if x.level:
                return x.level
            x = x.parent
        return NOTSET

    def isEnabledFor(self, level):
        return (not self.disabled and self.manager._disable < level and
                level >= self.getEffectiveLevel())

    def getChild(self, suffix):
        if self.root is not self:
            suffix = self.name + "." + suffix
        return self.manager.getLogger(suffix)

    def getChildren(self):
        found = set()
        for x in self.manager.loggerDict.values():
            if isinstance(x, Logger) and x.parent is self:
                found.add(x)
        return found

    def __repr__(self):
        return (f"<{type(self).__name__} {self.name} "
                f"({getLevelName(self.getEffectiveLevel())})>")


_loggerClass = Logger


class RootLogger(Logger):
    def __init__(self, level):
        Logger.__init__(self, "root", level)


root = RootLogger(WARNING)
Logger.root = root
Logger.manager = Manager(root)


class LoggerAdapter:
    """A logger that adds something to each note."""

    def __init__(self, logger, extra=None, merge_extra=False):
        self.logger = logger
        self.extra = extra
        self.merge_extra = merge_extra

    def process(self, msg, kwargs):
        if self.merge_extra and "extra" in kwargs:
            kwargs["extra"] = {**self.extra, **kwargs["extra"]}
        else:
            kwargs["extra"] = self.extra
        return msg, kwargs

    def debug(self, msg, *args, **kwargs):
        self.log(DEBUG, msg, *args, **kwargs)

    def info(self, msg, *args, **kwargs):
        self.log(INFO, msg, *args, **kwargs)

    def warning(self, msg, *args, **kwargs):
        self.log(WARNING, msg, *args, **kwargs)

    def error(self, msg, *args, **kwargs):
        self.log(ERROR, msg, *args, **kwargs)

    def exception(self, msg, *args, exc_info=True, **kwargs):
        self.log(ERROR, msg, *args, exc_info=exc_info, **kwargs)

    def critical(self, msg, *args, **kwargs):
        self.log(CRITICAL, msg, *args, **kwargs)

    def log(self, level, msg, *args, **kwargs):
        if self.isEnabledFor(level):
            msg, kwargs = self.process(msg, kwargs)
            self.logger.log(level, msg, *args, **kwargs)

    def isEnabledFor(self, level):
        return self.logger.isEnabledFor(level)

    def setLevel(self, level):
        self.logger.setLevel(level)

    def getEffectiveLevel(self):
        return self.logger.getEffectiveLevel()

    def hasHandlers(self):
        return self.logger.hasHandlers()

    @property
    def manager(self):
        return self.logger.manager

    @manager.setter
    def manager(self, value):
        self.logger.manager = value

    @property
    def name(self):
        return self.logger.name

    def __repr__(self):
        return (f"<{type(self).__name__} {self.logger.name} "
                f"({getLevelName(self.logger.getEffectiveLevel())})>")


# ---------------------------------------------------------------- for the whole program

def basicConfig(**kwargs):
    """The usual settings; nothing happens when there are some already."""
    force = kwargs.pop("force", False)
    encoding = kwargs.pop("encoding", None)
    errors = kwargs.pop("errors", "backslashreplace")
    if force:
        for h in root.handlers[:]:
            root.removeHandler(h)
            h.close()
    if root.handlers:
        return
    handlers = kwargs.pop("handlers", None)
    if handlers is None:
        if "stream" in kwargs and "filename" in kwargs:
            raise ValueError("'stream' and 'filename' should not be "
                             "specified together")
    elif "stream" in kwargs or "filename" in kwargs:
        raise ValueError("'stream' or 'filename' should not be specified "
                         "together with 'handlers'")
    if handlers is None:
        filename = kwargs.pop("filename", None)
        mode = kwargs.pop("filemode", "a")
        if filename:
            if "b" in mode:
                errors = None
            elif encoding is None:
                encoding = "locale"
            h = FileHandler(filename, mode, encoding=encoding, errors=errors)
        else:
            h = StreamHandler(kwargs.pop("stream", None))
        handlers = [h]
    dfs = kwargs.pop("datefmt", None)
    style = kwargs.pop("style", "%")
    usual = _style_of(style)
    fs = kwargs.pop("format", None)
    if fs is None:
        fs = {"%": BASIC_FORMAT, "{": "{levelname}:{name}:{message}",
              "$": "${levelname}:${name}:${message}"}[style]
    fmt = Formatter(fs, dfs, style)
    for h in handlers:
        if h.formatter is None:
            h.setFormatter(fmt)
        root.addHandler(h)
    level = kwargs.pop("level", None)
    if level is not None:
        root.setLevel(level)
    if kwargs:
        raise ValueError("Unrecognised argument(s): " + ", ".join(kwargs))


def getLogger(name=None):
    if not name or isinstance(name, str) and name == root.name:
        return root
    return Logger.manager.getLogger(name)


def critical(msg, *args, **kwargs):
    if not root.handlers:
        basicConfig()
    root.critical(msg, *args, **kwargs)


def fatal(msg, *args, **kwargs):
    critical(msg, *args, **kwargs)


def error(msg, *args, **kwargs):
    if not root.handlers:
        basicConfig()
    root.error(msg, *args, **kwargs)


def exception(msg, *args, exc_info=True, **kwargs):
    error(msg, *args, exc_info=exc_info, **kwargs)


def warning(msg, *args, **kwargs):
    if not root.handlers:
        basicConfig()
    root.warning(msg, *args, **kwargs)


def warn(msg, *args, **kwargs):
    import warnings
    warnings.warn("The 'warn' function is deprecated, use 'warning' instead",
                  DeprecationWarning, 2)
    warning(msg, *args, **kwargs)


def info(msg, *args, **kwargs):
    if not root.handlers:
        basicConfig()
    root.info(msg, *args, **kwargs)


def debug(msg, *args, **kwargs):
    if not root.handlers:
        basicConfig()
    root.debug(msg, *args, **kwargs)


def log(level, msg, *args, **kwargs):
    if not root.handlers:
        basicConfig()
    root.log(level, msg, *args, **kwargs)


def disable(level=CRITICAL):
    root.manager.disable = level


def shutdown(handlerList=_all):
    for h in reversed(handlerList[:]):
        h.acquire()
        try:
            h.flush()
            h.close()
        except (OSError, ValueError):
            pass
        except Exception:
            if raiseExceptions:
                raise
        finally:
            h.release()


_warnings_showwarning = None


def _showwarning(message, category, filename, lineno, file=None, line=None):
    import warnings
    if file is not None:
        _warnings_showwarning(message, category, filename, lineno, file, line)
        return
    text = warnings.formatwarning(message, category, filename, lineno, line)
    logger = getLogger("py.warnings")
    if not logger.handlers:
        logger.addHandler(NullHandler())
    logger.warning("%s", text)


def captureWarnings(capture):
    """Warnings become notes of the logger py.warnings, or not any more."""
    global _warnings_showwarning
    import warnings
    if capture:
        if _warnings_showwarning is None:
            _warnings_showwarning = warnings.showwarning
            warnings.showwarning = _showwarning
    elif _warnings_showwarning is not None:
        warnings.showwarning = _warnings_showwarning
        _warnings_showwarning = None
