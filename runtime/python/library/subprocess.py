"""Runs other programs."""

import io
import os
import time

import _processes
from _processes import beside as _beside

PIPE = -1
STDOUT = -2
DEVNULL = -3

__all__ = ["Popen", "PIPE", "STDOUT", "call", "check_call", "getstatusoutput",
           "getoutput", "check_output", "run", "CalledProcessError",
           "DEVNULL", "SubprocessError", "TimeoutExpired", "CompletedProcess"]


if os.name == "nt":
    CREATE_NEW_CONSOLE = 16
    CREATE_NEW_PROCESS_GROUP = 512
    CREATE_NO_WINDOW = 134217728
    DETACHED_PROCESS = 8
    STARTF_USESHOWWINDOW = 1
    STARTF_USESTDHANDLES = 256
    SW_HIDE = 0

    class STARTUPINFO:
        def __init__(self, *, dwFlags=0, hStdInput=None, hStdOutput=None,
                     hStdError=None, wShowWindow=0, lpAttributeList=None):
            self.dwFlags = dwFlags
            self.wShowWindow = wShowWindow


# The names of the signals, as the module signal has them.
_SIGNALS = ("HUP INT QUIT ILL TRAP ABRT BUS FPE KILL USR1 SEGV USR2 PIPE ALRM "
            "TERM STKFLT CHLD CONT STOP TSTP TTIN TTOU URG XCPU XFSZ VTALRM "
            "PROF WINCH IO PWR SYS").split()


class SubprocessError(Exception):
    pass


class CalledProcessError(SubprocessError):
    def __init__(self, returncode, cmd, output=None, stderr=None):
        self.returncode = returncode
        self.cmd = cmd
        self.output = output
        self.stderr = stderr

    def __str__(self):
        if self.returncode and self.returncode < 0:
            number = -self.returncode
            if number <= len(_SIGNALS):
                return (f"Command '{self.cmd}' died with "
                        f"<Signals.SIG{_SIGNALS[number - 1]}: {number}>.")
            return (f"Command '{self.cmd}' died with unknown signal "
                    f"{number}.")
        return (f"Command '{self.cmd}' returned non-zero exit status "
                f"{self.returncode}.")

    @property
    def stdout(self):
        return self.output

    @stdout.setter
    def stdout(self, value):
        self.output = value


class TimeoutExpired(SubprocessError):
    def __init__(self, cmd, timeout, output=None, stderr=None):
        self.cmd = cmd
        self.timeout = timeout
        self.output = output
        self.stderr = stderr

    def __str__(self):
        return f"Command '{self.cmd}' timed out after {self.timeout} seconds"

    @property
    def stdout(self):
        return self.output

    @stdout.setter
    def stdout(self, value):
        self.output = value


class CompletedProcess:
    def __init__(self, args, returncode, stdout=None, stderr=None):
        self.args = args
        self.returncode = returncode
        self.stdout = stdout
        self.stderr = stderr

    def __repr__(self):
        parts = [f"args={self.args!r}", f"returncode={self.returncode!r}"]
        if self.stdout is not None:
            parts.append(f"stdout={self.stdout!r}")
        if self.stderr is not None:
            parts.append(f"stderr={self.stderr!r}")
        return f"{type(self).__name__}({', '.join(parts)})"

    def check_returncode(self):
        if self.returncode:
            raise CalledProcessError(self.returncode, self.args, self.stdout,
                                     self.stderr)

    def __class_getitem__(cls, item):
        from types import GenericAlias
        return GenericAlias(cls, item)


def run(*popenargs, input=None, capture_output=False, timeout=None,
        check=False, **kwargs):
    if input is not None:
        if kwargs.get("stdin") is not None:
            raise ValueError("stdin and input arguments may not both be used.")
        kwargs["stdin"] = PIPE
    if capture_output:
        if kwargs.get("stdout") is not None or \
                kwargs.get("stderr") is not None:
            raise ValueError("stdout and stderr arguments may not be used "
                             "with capture_output.")
        kwargs["stdout"] = kwargs["stderr"] = PIPE
    with Popen(*popenargs, **kwargs) as process:
        try:
            out, errors = process.communicate(input, timeout=timeout)
        except BaseException:
            process.kill()
            raise
    code = process.returncode
    if check and code:
        raise CalledProcessError(code, process.args, output=out,
                                 stderr=errors)
    return CompletedProcess(process.args, code, out, errors)


def call(*popenargs, timeout=None, **kwargs):
    with Popen(*popenargs, **kwargs) as process:
        try:
            return process.wait(timeout=timeout)
        except BaseException:
            process.kill()
            raise


def check_call(*popenargs, **kwargs):
    code = call(*popenargs, **kwargs)
    if code:
        command = kwargs.get("args")
        raise CalledProcessError(code, popenargs[0] if command is None
                                 else command)
    return 0


def check_output(*popenargs, timeout=None, **kwargs):
    for x in ("stdout", "check"):
        if x in kwargs:
            raise ValueError(f"{x} argument not allowed, it will be "
                             "overridden.")
    if "input" in kwargs and kwargs["input"] is None:
        text = kwargs.get("text") or kwargs.get("universal_newlines") or \
            kwargs.get("encoding") or kwargs.get("errors")
        kwargs["input"] = "" if text else b""
    return run(*popenargs, stdout=PIPE, timeout=timeout, check=True,
               **kwargs).stdout


def getstatusoutput(cmd, *, encoding=None, errors=None):
    done = run(cmd, shell=True, text=True, stdout=PIPE, stderr=STDOUT,
               encoding=encoding, errors=errors)
    text = done.stdout
    if text[-1:] == "\n":
        text = text[:-1]
    return done.returncode, text


def getoutput(cmd, *, encoding=None, errors=None):
    return getstatusoutput(cmd, encoding=encoding, errors=errors)[1]


def list2cmdline(seq):
    """The words as one line, as programs on Windows read it."""
    line = []
    for word in map(os.fsdecode, seq):
        parts = []
        slashes = 0
        for c in word:
            if c == "\\":
                slashes += 1
                continue
            # Before a quote each \ is written twice.
            parts.append("\\" * (slashes * 2 + 1 if c == '"' else slashes))
            slashes = 0
            parts.append(c)
        quoted = " " in word or "\t" in word or not word
        parts.append("\\" * (slashes * 2 if quoted else slashes))
        word = "".join(parts)
        line.append(f'"{word}"' if quoted else word)
    return " ".join(line)


def _split_line(line):
    """The words of a line, as programs on Windows read it."""
    words = []
    word = None
    quoted = False
    i = 0
    while i < len(line):
        c = line[i]
        if c == "\\":
            n = 0
            while i < len(line) and line[i] == "\\":
                n += 1
                i += 1
            if line[i:i + 1] == '"':
                word = (word or "") + "\\" * (n // 2)
                if n % 2:
                    word += '"'
                    i += 1
            else:
                word = (word or "") + "\\" * n
            continue
        if c == '"':
            quoted = not quoted
            word = word or ""
        elif c in " \t" and not quoted:
            if word is not None:
                words.append(word)
            word = None
        else:
            word = (word or "") + c
        i += 1
    if word is not None:
        words.append(word)
    return words


def _words_of(args, shell, executable):
    """What the new program gets, and the name of the program itself."""
    if isinstance(args, (str, bytes)):
        words = [args]
    elif isinstance(args, os.PathLike):
        if shell:
            raise TypeError("path-like args is not allowed when shell is true")
        words = [args]
    else:
        words = list(args)
    if os.name == "nt":
        if shell:
            return [args if isinstance(args, str) else list2cmdline(args)], None
        if isinstance(args, str):
            words = _split_line(args)
    elif shell:
        words = [executable or "/bin/sh", "-c"] + words
    return words, words[0] if executable is None else executable


class Popen:
    returncode = None

    def __init__(self, args, bufsize=-1, executable=None, stdin=None,
                 stdout=None, stderr=None, preexec_fn=None, close_fds=True,
                 shell=False, cwd=None, env=None, universal_newlines=None,
                 startupinfo=None, creationflags=0, restore_signals=True,
                 start_new_session=False, pass_fds=(), *, user=None,
                 group=None, extra_groups=None, encoding=None, errors=None,
                 text=None, umask=-1, pipesize=-1, process_group=None):
        if bufsize is None:
            bufsize = -1
        if not isinstance(bufsize, int):
            raise TypeError("bufsize must be an integer")
        if text is not None and universal_newlines is not None and \
                bool(universal_newlines) != bool(text):
            raise SubprocessError("Cannot disambiguate when both text and "
                                  "universal_newlines are supplied but "
                                  "different. Pass one or the other.")
        for x, name in ((preexec_fn, "preexec_fn"), (user, "user"),
                        (group, "group"), (extra_groups, "extra_groups"),
                        (pass_fds or None, "pass_fds")):
            if x is not None:
                raise NotImplementedError(f"Osumium does not have {name} of "
                                          "Popen yet")
        self.args = args
        self.stdin = self.stdout = self.stderr = None
        self.pid = None
        self.encoding = encoding
        self.errors = errors
        self.text_mode = encoding or errors or text or universal_newlines
        self._told = self._source = None
        self._words, self._program = _words_of(args, shell, executable)
        self._names = [k + "=" + v for k, v in
                       (os.environ if env is None else _checked(env)).items()]
        self._env = env
        self._cwd = None if cwd is None else os.fspath(cwd)
        self._shell = shell
        self._session = start_new_session or process_group == 0
        self._began = self._asked = False
        self._sent = 0
        self._parts = {}
        self._input = None
        if stderr == STDOUT and stdout is None:
            stderr = 1 if _beside() else STDOUT
        ends = _Ends()
        try:
            if _beside():
                self._start(ends, stdin, stdout, stderr, bufsize)
            else:
                self._prepare(stdin, stdout, stderr)
        except BaseException:
            ends.close_all()
            raise

    def __repr__(self):
        text = f"<{type(self).__name__}: returncode: {self.returncode} " \
            f"args: {self.args!r}>"
        return text if len(text) <= 80 else text[:76] + "...>"

    def __enter__(self):
        return self

    def __exit__(self, kind, value, traceback):
        for f in (self.stdout, self.stderr):
            if f:
                f.close()
        try:
            if self.stdin:
                self.stdin.close()
        except BrokenPipeError:
            pass
        finally:
            self.wait()

    def __class_getitem__(cls, item):
        from types import GenericAlias
        return GenericAlias(cls, item)

    @property
    def universal_newlines(self):
        return self.text_mode

    @universal_newlines.setter
    def universal_newlines(self, value):
        self.text_mode = bool(value)

    # ------------------------------------------------ beside this program

    def _start(self, ends, stdin, stdout, stderr, bufsize):
        given = [-1, -1, -1]
        mine = [None, None, None]
        for i, x in enumerate((stdin, stdout, stderr)):
            if x is None:
                continue
            if x == PIPE:
                reads, writes = ends.pipe()
                given[i] = writes if i else reads
                mine[i] = reads if i else writes
            elif x == DEVNULL:
                given[i] = ends.open(os.devnull)
            elif i == 2 and x == STDOUT:
                given[i] = given[1] if given[1] >= 0 else 1
            else:
                given[i] = _number(x)
        path = os.fsdecode(self._program)
        paths = [path]
        if "/" not in path:
            paths = [os.path.join(x, path)
                     for x in os.get_exec_path(self._env)]
        told = _processes.start(paths, self._words, self._names, self._cwd,
                                tuple(given), bool(self._session))
        if isinstance(told, tuple):
            number, where = told
            raise OSError(number, os.strerror(number),
                          self._cwd if where == 1 else self._program)
        self.pid = told
        kept = [x for x in mine if x is not None]
        ends.close_all(kept)
        for i, x in enumerate(mine):
            if x is not None:
                f = self._file(x, "wb" if i == 0 else "rb", bufsize)
                if i == 0:
                    self.stdin = f
                elif i == 1:
                    self.stdout = f
                else:
                    self.stderr = f

    def _file(self, number, mode, bufsize):
        if self.text_mode:
            return io.open(number, mode[0], 1 if bufsize == 1 and mode == "wb"
                           else -1, encoding=self.encoding,
                           errors=self.errors)
        return io.open(number, mode, bufsize if bufsize != 1 else -1)

    def poll(self):
        if self.returncode is None:
            if _beside():
                self._ended(_processes.wait(self.pid, False))
            elif self._asked:
                self._run(None)
            self._asked = True
        return self.returncode

    def _ended(self, status):
        if status != -1:
            self.returncode = os.waitstatus_to_exitcode(status)

    def wait(self, timeout=None):
        if self.returncode is not None:
            return self.returncode
        if not _beside():
            self._run(timeout)
        elif timeout is None:
            self._ended(_processes.wait(self.pid, True))
        else:
            end = time.monotonic() + timeout
            pause = 0.0005
            while self.poll() is None:
                left = end - time.monotonic()
                if left <= 0:
                    raise TimeoutExpired(self.args, timeout)
                pause = min(pause * 2, left, 0.05)
                time.sleep(pause)
        return self.returncode

    def send_signal(self, sig):
        if _beside():
            self.poll()
            if self.returncode is None:
                try:
                    os.kill(self.pid, sig)
                except ProcessLookupError:
                    pass
        elif self.returncode is None:
            # It has not begun, and never will.
            self._told = b"", b""
            self.returncode = -int(sig) if os.name != "nt" else 1
            _waiting.discard(self)

    def terminate(self):
        self.send_signal(15)

    def kill(self):
        self.send_signal(9)

    def communicate(self, input=None, timeout=None):
        if self._began and input:
            raise ValueError("Cannot send input after starting communication")
        if self.stdin is not None and input is not None and not self._began:
            alone = timeout is None and self.stdout is None \
                and self.stderr is None
            if self.text_mode:
                if alone and not isinstance(input, str):
                    raise TypeError("write() argument must be str, not "
                                    + type(input).__name__)
                input = input.encode(self.encoding or "utf-8",
                                     self.errors or "strict")
                if os.linesep != "\n":
                    input = input.replace(b"\n", os.linesep.encode())
            elif isinstance(input, str):
                raise TypeError(("" if alone else "memoryview: ") +
                                "a bytes-like object is required, not 'str'")
            self._input = bytes(input)
        self._began = True
        if not _beside():
            if self._input and self.stdin is not None:
                self.stdin.buffer_of_bytes.append(self._input)
                self._input = None
            self._run(timeout)
            return self._rest(self.stdout), self._rest(self.stderr)
        return self._talk(timeout)

    @staticmethod
    def _rest(f):
        if f is None:
            return None
        text = f.read()
        f.close()
        return text

    def _talk(self, timeout):
        """Writes the input and reads what comes, whatever comes first."""
        end = None if timeout is None else time.monotonic() + timeout
        writes = []
        data = self._input or b""
        if self.stdin is not None and not self.stdin.closed:
            try:
                self.stdin.flush()
            except BrokenPipeError:
                pass
            if self._sent < len(data):
                writes.append(self.stdin.fileno())
            else:
                self._close(self.stdin)
        reads = {}
        for f in (self.stdout, self.stderr):
            if f is not None:
                if f not in self._parts:
                    self._parts[f] = []
                if not f.closed:
                    reads[f.fileno()] = f
        while reads or writes:
            left = -1
            if end is not None:
                left = end - time.monotonic()
                if left < 0:
                    self._late(timeout)
                left = int(left * 1000) + 1
            for x in _processes.ready(list(reads), writes, left):
                if x in reads:
                    part = os.read(x, 65536)
                    if part:
                        self._parts[reads[x]].append(part)
                    else:
                        reads.pop(x).close()
                else:
                    try:
                        self._sent += os.write(
                            x, data[self._sent:self._sent + 4096])
                    except BrokenPipeError:
                        self._sent = len(data)
                    if self._sent >= len(data):
                        writes = []
                        self._close(self.stdin)
        try:
            self.wait(None if end is None else
                      max(end - time.monotonic(), 0))
        except TimeoutExpired:
            self._late(timeout)
        return self._text(self.stdout), self._text(self.stderr)

    @staticmethod
    def _close(f):
        try:
            f.close()
        except BrokenPipeError:
            pass

    def _late(self, timeout):
        out, errors = [b"".join(self._parts[f]) if f is not None and
                       self._parts[f] else None
                       for f in (self.stdout, self.stderr)]
        raise TimeoutExpired(self.args, timeout, output=out, stderr=errors)

    def _text(self, f):
        if f is None:
            return None
        return self._decoded(b"".join(self._parts[f]))

    def _decoded(self, data):
        if not self.text_mode:
            return data
        text = data.decode(self.encoding or "utf-8", self.errors or "strict")
        if "\r" in text:
            text = text.replace("\r\n", "\n").replace("\r", "\n")
        return text

    # ------------------------------------------------ one after the other

    # Where only one program can run at a time, the other one runs from its
    # start to its end as soon as somebody wants to know something of it, or
    # else at the end of this program.

    def _prepare(self, stdin, stdout, stderr):
        ways = []
        for i, x in enumerate((stdin, stdout, stderr)):
            if x is None:
                ways.append(0)
            elif x == PIPE:
                ways.append(1)
            elif x == DEVNULL:
                ways.append(2)
            elif x == STDOUT and i == 2:
                ways.append(-1)
            elif isinstance(x, _Output) and i == 0:
                # What the other one has written, once this one runs.
                self._source = x
                ways.append(1)
            else:
                ways.append(3 + _number(x))
        self._ways = tuple(ways)
        if self._cwd is not None and not os.path.isdir(self._cwd):
            number = 20 if os.path.exists(self._cwd) else 2
            raise OSError(number, os.strerror(number), self._cwd)
        if self._program is not None:
            self._words[0] = self._find(os.fsdecode(self._program))
        self.pid = os.getpid()
        if stdin == PIPE:
            self.stdin = _Input(self)
        if stdout == PIPE:
            self.stdout = _Output(self, 0)
        if stderr == PIPE:
            self.stderr = _Output(self, 1)
        _waiting.add(self)

    def _find(self, name):
        """Where the program is that would run."""
        from shutil import which
        if name == "":
            raise OSError(13, os.strerror(13), name)
        if os.path.dirname(name):
            found = os.path.join(self._cwd or "", name)
            if os.name != "nt":
                number = 0
                if not os.path.exists(found):
                    number = 2
                elif os.path.isdir(found) or not os.access(found, os.X_OK):
                    number = 13
                if number:
                    raise OSError(number, os.strerror(number), self._program)
                return found
        else:
            found = which(name, path=os.pathsep.join(
                os.get_exec_path(self._env)))
        if found is None:
            raise OSError(2, os.strerror(2), self._program)
        return found

    def _run(self, timeout):
        if self._told is not None:
            return
        _waiting.discard(self)
        data = b""
        if self.stdin is not None:
            data = b"".join(self.stdin.buffer_of_bytes)
        elif self._source is not None:
            data = self._source.all_bytes()
        limit = 0 if timeout is None else max(int(timeout * 1000), 1)
        status, late, out, errors = _processes.run(
            self._words, self._names, self._cwd, data, self._ways,
            self._shell and os.name == "nt", limit)
        self._told = out, errors
        if status < 0:
            raise OSError(-status, os.strerror(-status), self._words[0])
        if late:
            self.returncode = -9 if os.name != "nt" else 1
            raise TimeoutExpired(self.args, timeout, output=out or None,
                                 stderr=errors or None)
        self.returncode = os.waitstatus_to_exitcode(status)


class _Input:
    """What another program will read once it runs."""

    def __init__(self, process):
        self.buffer_of_bytes = []
        self._process = process
        self.closed = False

    def write(self, data):
        if self.closed:
            raise ValueError("write to closed file")
        p = self._process
        if p._told is not None:
            raise NotImplementedError(
                "Here a program runs from its start to its end at once, so it "
                "cannot be given more after something of it has been read")
        if p.text_mode:
            data = data.replace("\n", os.linesep).encode(
                p.encoding or "utf-8", p.errors or "strict")
        elif isinstance(data, str):
            raise TypeError("a bytes-like object is required, not 'str'")
        self.buffer_of_bytes.append(bytes(data))
        return len(data)

    def writelines(self, lines):
        for x in lines:
            self.write(x)

    def flush(self):
        pass

    def writable(self):
        return True

    def close(self):
        self.closed = True

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()


class _Output:
    """What another program has written; to read from it runs that."""

    def __init__(self, process, which):
        self._process = process
        self._which = which
        self._made = None
        self.closed = False

    def _file(self):
        if self._made is None:
            p = self._process
            data = p._decoded(self.all_bytes())
            self._made = io.StringIO(data) if p.text_mode else \
                io.BytesIO(data)
        return self._made

    def all_bytes(self):
        self._process._run(None)
        return self._process._told[self._which]

    def read(self, size=-1):
        return self._file().read(size)

    def readline(self, size=-1):
        return self._file().readline(size)

    def readlines(self):
        return self._file().readlines()

    def __iter__(self):
        return iter(self._file())

    def __next__(self):
        return next(self._file())

    def readable(self):
        return True

    def close(self):
        self.closed = True

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()


class _Waiting(set):
    """Those that have not run yet."""

    def add(self, process):
        if not self:
            import atexit
            atexit.register(self.run_all)
        set.add(self, process)

    def run_all(self):
        for p in list(self):
            p._run(None)


_waiting = _Waiting()


class _Ends:
    """The files that are open for a new program."""

    def __init__(self):
        self._open = []

    def pipe(self):
        both = _processes.pipe()
        self._open += both
        return both

    def open(self, name):
        number = os.open(name, os.O_RDWR)
        self._open.append(number)
        return number

    def close_all(self, but=()):
        for x in self._open:
            if x not in but:
                os.close(x)
        self._open = []


def _number(f):
    return f if isinstance(f, int) else f.fileno()


def _checked(env):
    names = {}
    for name, value in env.items():
        if isinstance(name, bytes):
            name = os.fsdecode(name)
        if isinstance(value, bytes):
            value = os.fsdecode(value)
        if not isinstance(name, str) or not isinstance(value, str):
            x = value if isinstance(name, str) else name
            raise TypeError("expected str, bytes or os.PathLike object, not "
                            + type(x).__name__)
        if "=" in name:
            raise ValueError("illegal environment variable name")
        names[name] = value
    return names
