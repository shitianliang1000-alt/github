"""Files and folders for a short time, with names that nothing else has."""

import errno as _errno
import io as _io
import os as _os_module
from os import path as _path
import _os

__all__ = [
    "NamedTemporaryFile", "TemporaryFile", "SpooledTemporaryFile",
    "TemporaryDirectory", "mkstemp", "mkdtemp", "mktemp", "TMP_MAX",
    "gettempprefix", "tempdir", "gettempdir", "gettempprefixb",
    "gettempdirb",
]

TMP_MAX = 10000
template = "tmp"
tempdir = None
_LETTERS = "abcdefghijklmnopqrstuvwxyz0123456789_"


def gettempprefix():
    return template


def gettempprefixb():
    return template.encode()


def _usual():
    environ = _os_module.environ
    names = [environ[x] for x in ("TMPDIR", "TEMP", "TMP") if environ.get(x)]
    if _os_module.name == "nt":
        names += [_path.expanduser(r"~\AppData\Local\Temp"),
                  _path.expandvars(r"%SYSTEMROOT%\Temp"), r"c:\temp",
                  r"c:\tmp", r"\temp", r"\tmp"]
    else:
        names += ["/tmp", "/var/tmp", "/usr/tmp"]
    names.append(_os_module.getcwd())
    for name in names:
        name = _path.abspath(name)
        if _path.isdir(name) and _os_module.access(name, _os_module.W_OK |
                                                   _os_module.X_OK):
            return name
    raise FileNotFoundError(_errno.ENOENT, "No usable temporary directory "
                            "found in " + repr(names))


def _folder():
    global tempdir
    if tempdir is None:
        tempdir = _usual()
    return tempdir


def gettempdir():
    """The folder for files that are not kept."""
    return _os_module.fsdecode(_folder())


def gettempdirb():
    return _os_module.fsencode(_folder())


def _names(suffix, prefix, dir):
    """What is around the random letters, and the way to give the name."""
    kind = None
    for x in (suffix, prefix, dir):
        if x is None:
            continue
        if isinstance(x, _os_module.PathLike):
            x = _os_module.fspath(x)
        if isinstance(x, bytes):
            if kind is str:
                raise TypeError("Can't mix bytes and non-bytes in path "
                                "components.")
            kind = bytes
        else:
            if kind is bytes:
                raise TypeError("Can't mix bytes and non-bytes in path "
                                "components.")
            kind = str
    if dir is None:
        dir = gettempdir()
    dir = _os_module.fsdecode(dir)
    suffix = "" if suffix is None else _os_module.fsdecode(suffix)
    prefix = template if prefix is None else _os_module.fsdecode(prefix)
    return suffix, prefix, dir, kind is bytes


def _letters():
    return "".join([_LETTERS[x % 37] for x in _os.urandom(8)])


def _open_new(suffix, prefix, dir):
    flags = (_os_module.O_RDWR | _os_module.O_CREAT | _os_module.O_EXCL |
             _os_module.O_NOFOLLOW | _os_module.O_CLOEXEC)
    dir = _path.abspath(dir)
    for i in range(TMP_MAX):
        name = _path.join(dir, prefix + _letters() + suffix)
        try:
            return _os_module.open(name, flags, 0o600), name
        except FileExistsError:
            continue
    raise FileExistsError(_errno.EEXIST,
                          "No usable temporary file name found")


def mkstemp(suffix=None, prefix=None, dir=None, text=False):
    """Makes and opens a file: its number and its name."""
    suffix, prefix, dir, as_bytes = _names(suffix, prefix, dir)
    fd, name = _open_new(suffix, prefix, dir)
    return fd, _os_module.fsencode(name) if as_bytes else name


def mkdtemp(suffix=None, prefix=None, dir=None):
    """Makes a folder: its name."""
    suffix, prefix, dir, as_bytes = _names(suffix, prefix, dir)
    for i in range(TMP_MAX):
        name = _path.join(dir, prefix + _letters() + suffix)
        try:
            _os_module.mkdir(name, 0o700)
        except FileExistsError:
            continue
        name = _path.abspath(name)
        return _os_module.fsencode(name) if as_bytes else name
    raise FileExistsError(_errno.EEXIST,
                          "No usable temporary directory name found")


def mktemp(suffix="", prefix=template, dir=None):
    """A name that nothing has at the moment."""
    if dir is None:
        dir = gettempdir()
    for i in range(TMP_MAX):
        name = _path.join(dir, prefix + _letters() + suffix)
        if not _path.lexists(name):
            return _path.abspath(name)
    raise FileExistsError(_errno.EEXIST, "No usable temporary filename found")


# What has to be removed when the program ends without having done so.
_left = {}


def _remove_left():
    for name in list(_left):
        if _left[name]:
            _remove_folder(name, True)
        else:
            _remove_file(name)


def _watch(name, is_folder):
    if not _left:
        import atexit
        atexit.register(_remove_left)
    _left[name] = is_folder


def _remove_file(name):
    _left.pop(name, None)
    try:
        _os_module.unlink(name)
    except OSError:
        pass


def _remove_folder(name, ignore_errors):
    import shutil

    def again(function, path, e):
        if isinstance(e, PermissionError):
            try:
                if path != name:
                    _os_module.chmod(_path.dirname(path), 0o700)
                _os_module.chmod(path, 0o700)
                if _path.isdir(path) and not _path.islink(path):
                    shutil.rmtree(path, onexc=again)
                else:
                    _os_module.unlink(path)
                return
            except (IsADirectoryError, PermissionError):
                pass
        if not ignore_errors and not isinstance(e, FileNotFoundError):
            raise e

    _left.pop(name, None)
    shutil.rmtree(name, onexc=again)


class _TemporaryFileWrapper:
    """An open file that is removed when it is closed."""

    __c_name__ = "tempfile._TemporaryFileWrapper"

    def __init__(self, file, name, delete=True, delete_on_close=True):
        self.file = file
        self.name = name
        self._delete = delete
        self._on_close = delete_on_close
        if delete:
            _watch(name, False)

    def __repr__(self):
        return ("<tempfile._TemporaryFileWrapper object at " +
                hex(id(self)) + ">")

    def __getattr__(self, name):
        if name == "file":
            raise AttributeError(name)
        return getattr(self.file, name)

    def __enter__(self):
        self.file.__enter__()
        return self

    def __exit__(self, exc, value, tb):
        self.file.close()
        if self._delete:
            _remove_file(self.name)

    def close(self):
        self.file.close()
        if self._delete and self._on_close:
            _remove_file(self.name)

    def __iter__(self):
        for line in self.file:
            yield line


def NamedTemporaryFile(mode="w+b", buffering=-1, encoding=None, newline=None,
                       suffix=None, prefix=None, dir=None, delete=True, *,
                       errors=None, delete_on_close=True):
    """An open file with a name; it is removed when it is closed."""
    suffix, prefix, dir, as_bytes = _names(suffix, prefix, dir)
    fd, name = _open_new(suffix, prefix, dir)
    if as_bytes:
        name = _os_module.fsencode(name)
    try:
        file = open(fd, mode, buffering, encoding, errors, newline)
    except:
        _os_module.close(fd)
        _os_module.unlink(name)
        raise
    return _TemporaryFileWrapper(file, name, delete, delete_on_close)


def TemporaryFile(mode="w+b", buffering=-1, encoding=None, newline=None,
                  suffix=None, prefix=None, dir=None, *, errors=None):
    """An open file without a name."""
    if _os_module.name == "nt":
        return NamedTemporaryFile(mode, buffering, encoding, newline, suffix,
                                  prefix, dir, errors=errors)
    suffix, prefix, dir, as_bytes = _names(suffix, prefix, dir)
    fd, name = _open_new(suffix, prefix, dir)
    _os_module.unlink(name)
    return open(fd, mode, buffering, encoding, errors, newline)


class SpooledTemporaryFile:
    """A file in memory, which goes to the disk when it becomes large."""

    _rolled = False

    def __init__(self, max_size=0, mode="w+b", buffering=-1, encoding=None,
                 newline=None, suffix=None, prefix=None, dir=None, *,
                 errors=None):
        if "b" in mode:
            self._file = _io.BytesIO()
        else:
            self._file = _io.StringIO(newline="\n" if newline is None else
                                      newline)
        self._max_size = max_size
        self._how = (mode, buffering, encoding, newline, suffix, prefix, dir,
                     errors)

    def __enter__(self):
        return self

    def __exit__(self, exc, value, tb):
        self._file.close()

    def __iter__(self):
        return self._file.__iter__()

    def _check(self):
        if (not self._rolled and self._max_size and
                self._file.tell() > self._max_size):
            self.rollover()

    def rollover(self):
        if self._rolled:
            return
        old = self._file
        mode, buffering, encoding, newline, suffix, prefix, dir, errors = (
            self._how)
        self._file = new = TemporaryFile(mode, buffering, encoding, newline,
                                         suffix, prefix, dir, errors=errors)
        place = old.tell()
        new.write(old.getvalue())
        new.seek(place, 0)
        self._rolled = True

    @property
    def closed(self):
        return self._file.closed

    @property
    def name(self):
        return self._file.name if self._rolled else None

    @property
    def mode(self):
        return self._file.mode if self._rolled else self._how[0]

    def close(self):
        self._file.close()

    def fileno(self):
        self.rollover()
        return self._file.fileno()

    def flush(self):
        self._file.flush()

    def isatty(self):
        return self._file.isatty()

    def read(self, *args):
        return self._file.read(*args)

    def readline(self, *args):
        return self._file.readline(*args)

    def readlines(self, *args):
        return self._file.readlines(*args)

    def readable(self):
        return self._file.readable()

    def seekable(self):
        return self._file.seekable()

    def writable(self):
        return self._file.writable()

    def seek(self, *args):
        return self._file.seek(*args)

    def tell(self):
        return self._file.tell()

    def truncate(self, size=None):
        if size is None:
            return self._file.truncate()
        if self._max_size and size > self._max_size:
            self.rollover()
        return self._file.truncate(size)

    def write(self, s):
        found = self._file.write(s)
        self._check()
        return found

    def writelines(self, lines):
        self._file.writelines(lines)
        self._check()


class TemporaryDirectory:
    """A folder that is removed with everything in it when the block after
    `with` ends."""

    def __init__(self, suffix=None, prefix=None, dir=None,
                 ignore_cleanup_errors=False, *, delete=True):
        self.name = mkdtemp(suffix, prefix, dir)
        self._ignore = ignore_cleanup_errors
        self._delete = delete
        if delete:
            _watch(self.name, True)

    def __repr__(self):
        return "<TemporaryDirectory " + repr(self.name) + ">"

    def __enter__(self):
        return self.name

    def __exit__(self, exc, value, tb):
        if self._delete:
            self.cleanup()

    def cleanup(self):
        if _left.pop(self.name, None) or _path.exists(self.name):
            _remove_folder(self.name, self._ignore)
