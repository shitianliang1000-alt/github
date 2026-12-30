"""The module os: files, folders, the environment and other programs."""

import _os
import errno as _errno

if _os.WINDOWS:
    import ntpath as path
    name = "nt"
    linesep = "\r\n"
    sep = "\\"
    altsep = "/"
    pathsep = ";"
    defpath = ".;C:\\bin"
    devnull = "nul"
    O_BINARY = 32768
    O_TEXT = 16384

    def getcwd():
        return _os.getcwd().replace("/", "\\")

    def _key(name):
        # A, a: names of variables are the same there.
        return _text(name).upper()

    def system(command):
        return _shell(command) >> 8

    def startfile(filepath, operation="open"):
        """Opens a file with the program that is meant for it."""
        _shell('start "" "' + fspath(filepath) + '"')
else:
    import posixpath as path
    name = "posix"
    linesep = "\n"
    sep = "/"
    altsep = None
    pathsep = ":"
    defpath = "/bin:/usr/bin"
    devnull = "/dev/null"

    def getcwd():
        return _os.getcwd()

    def _key(name):
        return _text(name)

    def system(command):
        return _shell(command)

curdir = "."
pardir = ".."
extsep = "."
error = OSError

F_OK = 0
X_OK = 1
W_OK = 2
R_OK = 4
SEEK_SET = 0
SEEK_CUR = 1
SEEK_END = 2
O_RDONLY = 0
O_WRONLY = 1
O_RDWR = 2
O_ACCMODE = 3
O_CREAT = 64
O_EXCL = 128
O_NOCTTY = 256
O_TRUNC = 512
O_APPEND = 1024
O_NONBLOCK = 2048
O_NDELAY = 2048
O_DSYNC = 4096
O_DIRECTORY = 65536
O_NOFOLLOW = 131072
O_CLOEXEC = 524288
O_SYNC = 1052672
EX_OK = 0
EX_USAGE = 64
EX_DATAERR = 65
EX_NOINPUT = 66
EX_NOUSER = 67
EX_NOHOST = 68
EX_UNAVAILABLE = 69
EX_SOFTWARE = 70
EX_OSERR = 71
EX_OSFILE = 72
EX_CANTCREAT = 73
EX_IOERR = 74
EX_TEMPFAIL = 75
EX_PROTOCOL = 76
EX_NOPERM = 77
EX_CONFIG = 78


# ------------------------------------------------------- names of files

fspath = _os.fspath


def fsencode(filename):
    filename = fspath(filename)
    if isinstance(filename, str):
        return filename.encode("utf-8", "surrogateescape")
    return filename


def fsdecode(filename):
    filename = fspath(filename)
    if isinstance(filename, bytes):
        return filename.decode("utf-8", "surrogateescape")
    return filename


from abc import ABC as _ABC, abstractmethod as _abstractmethod
from types import GenericAlias as _GenericAlias


class PathLike(_ABC):
    """What stands for the name of a file."""

    __slots__ = ()

    @_abstractmethod
    def __fspath__(self):
        raise NotImplementedError

    @classmethod
    def __subclasshook__(cls, subclass):
        if cls is PathLike:
            for base in subclass.__mro__:
                if "__fspath__" in base.__dict__:
                    if base.__dict__["__fspath__"] is None:
                        return NotImplemented
                    return True
        return NotImplemented

    __class_getitem__ = classmethod(_GenericAlias)


def _no_dir(dir_fd):
    if dir_fd is not None:
        raise NotImplementedError("dir_fd unavailable on this platform")


# ------------------------------------------------------- what is known about a file

class _Record(tuple):
    """A tuple whose items have names."""

    __slots__ = ()
    _fields = ()

    def __new__(cls, sequence):
        items = tuple(sequence)
        n = len(cls._fields)
        if len(items) != n:
            raise TypeError(f"{cls.__module__}.{cls.__name__}() takes a "
                            f"{n}-sequence ({len(items)}-sequence given)")
        return tuple.__new__(cls, items)

    def __repr__(self):
        return "%s.%s(%s)" % (
            self.__class__.__module__, self.__class__.__name__,
            ", ".join([f"{k}={v!r}" for k, v in zip(self._fields, self)]))


class stat_result(tuple):
    n_fields = 19
    n_sequence_fields = 10
    n_unnamed_fields = 3
    __module__ = "os"

    def __new__(cls, sequence, dict={}):
        items = tuple(sequence)
        if len(items) < 10:
            raise TypeError("os.stat_result() takes an at least 10-sequence "
                            f"({len(items)}-sequence given)")
        if len(items) > 19:
            raise TypeError("os.stat_result() takes an at most 19-sequence "
                            f"({len(items)}-sequence given)")
        self = tuple.__new__(cls, items[:10])
        rest = items[10:]
        names = ("st_atime", "st_mtime", "st_ctime", "st_atime_ns",
                 "st_mtime_ns", "st_ctime_ns", "st_blksize", "st_blocks",
                 "st_rdev")
        for i, name in enumerate(names):
            if i < len(rest):
                value = rest[i]
            elif i < 3:
                value = items[7 + i]
            else:
                value = dict.get(name)
            setattr(self, name, value)
        return self

    st_mode = property(lambda self: self[0])
    st_ino = property(lambda self: self[1])
    st_dev = property(lambda self: self[2])
    st_nlink = property(lambda self: self[3])
    st_uid = property(lambda self: self[4])
    st_gid = property(lambda self: self[5])
    st_size = property(lambda self: self[6])

    def __repr__(self):
        names = ("st_mode", "st_ino", "st_dev", "st_nlink", "st_uid",
                 "st_gid", "st_size", "st_atime", "st_mtime", "st_ctime")
        return "os.stat_result(%s)" % ", ".join(
            [f"{k}={v!r}" for k, v in zip(names, self)])


def _seconds(ns):
    whole, rest = divmod(ns, 1000000000)
    return whole + 1e-9 * rest


def _stat_result(t):
    mode, ino, dev, links, uid, gid, size, a, m, c, blksize, blocks, rdev = t
    return stat_result((
        mode, ino, dev, links, uid, gid, size, a // 1000000000,
        m // 1000000000, c // 1000000000, _seconds(a), _seconds(m),
        _seconds(c), a, m, c, blksize, blocks, rdev))


def stat(path, *, dir_fd=None, follow_symlinks=True):
    _no_dir(dir_fd)
    if isinstance(path, int):
        try:
            return _stat_result(_os.about(5, path))
        except OSError as e:
            raise OSError(e.errno, e.strerror, path) from None
    return _stat_result(_os.about(4 if follow_symlinks else 6, path))


def lstat(path, *, dir_fd=None):
    _no_dir(dir_fd)
    return _stat_result(_os.about(6, path))


def fstat(fd):
    return _stat_result(_os.about(5, fd))


class statvfs_result(_Record):
    __module__ = "os"
    _fields = ("f_bsize", "f_frsize", "f_blocks", "f_bfree", "f_bavail",
               "f_files", "f_ffree", "f_favail", "f_flag", "f_namemax")
    f_bsize = property(lambda self: self[0])
    f_frsize = property(lambda self: self[1])
    f_blocks = property(lambda self: self[2])
    f_bfree = property(lambda self: self[3])
    f_bavail = property(lambda self: self[4])
    f_files = property(lambda self: self[5])
    f_ffree = property(lambda self: self[6])
    f_favail = property(lambda self: self[7])
    f_flag = property(lambda self: self[8])
    f_namemax = property(lambda self: self[9])


def statvfs(path):
    size, part, blocks, free, all_have, files, left, most = _os.about_disk(path)
    return statvfs_result((size, part or size, blocks, free, all_have, files,
                           left, left, 0, most))


def access(path, mode, *, dir_fd=None, effective_ids=False,
           follow_symlinks=True):
    _no_dir(dir_fd)
    return _os.works("access", 21, path, mode)


def chmod(path, mode, *, dir_fd=None, follow_symlinks=True):
    _no_dir(dir_fd)
    _os.act("chmod", 90, path, mode, 0)


def utime(path, times=None, *, ns=None, dir_fd=None, follow_symlinks=True):
    _no_dir(dir_fd)
    if times is not None and ns is not None:
        raise ValueError("utime: you may specify either 'times' or 'ns' but "
                         "not both")
    if times is not None:
        if not isinstance(times, tuple) or len(times) != 2:
            raise TypeError("utime: 'times' must be either a tuple of two "
                            "ints or None")
        a, m = [t * 1000000000 if isinstance(t, int)
                else int(t // 1) * 1000000000 + int(t % 1 * 1000000000)
                for t in times]
    elif ns is not None:
        if not isinstance(ns, tuple) or len(ns) != 2:
            raise TypeError("utime: 'ns' must be a tuple of two ints")
        a, m = ns
    else:
        from time import time_ns
        a = m = time_ns()
    _os.utime(path, a, m, follow_symlinks)


# ------------------------------------------------------- folders

def getcwdb():
    return fsencode(getcwd())


def chdir(path):
    _os.act("chdir", 80, path, 0, 0)


def listdir(path=None):
    return _os.names_in("listdir", "." if path is None else path, False)


class DirEntry:
    """What scandir() gives for each name in a folder."""

    __slots__ = ("name", "path", "_kind", "_inode", "_stat", "_lstat")
    __module__ = "posix"

    def __init__(self, name, path, kind, inode):
        self.name = name
        self.path = path
        self._kind = kind
        self._inode = inode
        self._stat = self._lstat = None

    def _is(self, kind, mode, follow_symlinks):
        if self._kind == 10 and follow_symlinks or self._kind == 0:
            try:
                found = _os.about(4 if follow_symlinks else 6, self.path)
            except FileNotFoundError:
                return False
            return found[0] & 0o170000 == mode
        return self._kind == kind

    def is_dir(self, *, follow_symlinks=True):
        return self._is(4, 0o040000, follow_symlinks)

    def is_file(self, *, follow_symlinks=True):
        return self._is(8, 0o100000, follow_symlinks)

    def is_symlink(self):
        return self._is(10, 0o120000, False)

    def is_junction(self):
        return False

    def inode(self):
        return self._inode

    def stat(self, *, follow_symlinks=True):
        if not follow_symlinks or not self.is_symlink():
            if self._lstat is None:
                self._lstat = lstat(self.path)
            return self._lstat
        if self._stat is None:
            self._stat = stat(self.path)
        return self._stat

    def __fspath__(self):
        return self.path

    def __repr__(self):
        return f"<DirEntry {self.name!r}>"


class _Scan:
    def __init__(self, entries):
        self._entries = entries

    def __iter__(self):
        return self

    def __next__(self):
        return next(self._entries)

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()

    def close(self):
        self._entries = iter(())


_Scan.__name__ = _Scan.__qualname__ = "ScandirIterator"


def scandir(path=None):
    folder = fspath("." if path is None else path)
    found = _os.names_in("scandir", folder, True)
    slash = "/" if isinstance(folder, str) else b"/"
    front = folder if folder.endswith(slash) else folder + slash
    return _Scan(iter([DirEntry(name, front + name, kind, inode)
                       for name, kind, inode in found]))


def walk(top, topdown=True, onerror=None, followlinks=False):
    top = fspath(top)
    try:
        entries = _os.names_in("scandir", top, True)
    except OSError as e:
        if onerror is not None:
            onerror(e)
        return
    folders = []
    files = []
    below = []
    for name, kind, _ in entries:
        # 4 is a folder; a link (10) or something unknown (0) can be one.
        if kind == 4 or kind in (0, 10) and path.isdir(path.join(top, name)):
            folders.append(name)
            if not topdown:
                one = path.join(top, name)
                if followlinks or kind == 4 or not path.islink(one):
                    below.append(one)
        else:
            files.append(name)
    if topdown:
        yield top, folders, files
        for one in folders:
            one = path.join(top, one)
            if followlinks or not path.islink(one):
                yield from walk(one, topdown, onerror, followlinks)
    else:
        for one in below:
            yield from walk(one, topdown, onerror, followlinks)
        yield top, folders, files


def mkdir(path, mode=0o777, *, dir_fd=None):
    _no_dir(dir_fd)
    _os.act("mkdir", 83, path, mode, 0)


def makedirs(name, mode=0o777, exist_ok=False):
    head, tail = path.split(name)
    if not tail:
        head, tail = path.split(head)
    if head and tail and not path.exists(head):
        try:
            makedirs(head, exist_ok=exist_ok)
        except FileExistsError:
            # Another program was faster.
            pass
        if tail in (".", b"."):
            return
    try:
        mkdir(name, mode)
    except OSError:
        if not exist_ok or not path.isdir(name):
            raise


def rmdir(path, *, dir_fd=None):
    _no_dir(dir_fd)
    _os.act("rmdir", 84, path, 0, 0)


def removedirs(name):
    rmdir(name)
    head, tail = path.split(name)
    if not tail:
        head, tail = path.split(head)
    while head and tail:
        try:
            rmdir(head)
        except OSError:
            break
        head, tail = path.split(head)


# ------------------------------------------------------- changing files

def remove(path, *, dir_fd=None):
    _no_dir(dir_fd)
    _os.act("remove", 87, path, 0, 0)


def unlink(path, *, dir_fd=None):
    _no_dir(dir_fd)
    _os.act("unlink", 87, path, 0, 0)


def rename(src, dst, *, src_dir_fd=None, dst_dir_fd=None):
    _os.act_two("rename", 82, src, dst)


def replace(src, dst, *, src_dir_fd=None, dst_dir_fd=None):
    _os.act_two("replace", 82, src, dst)


def renames(old, new):
    head, tail = path.split(new)
    if head and tail and not path.exists(head):
        makedirs(head)
    rename(old, new)
    head, tail = path.split(old)
    if head and tail:
        try:
            removedirs(head)
        except OSError:
            pass


def link(src, dst, *, src_dir_fd=None, dst_dir_fd=None, follow_symlinks=True):
    _os.act_two("link", 86, src, dst)


def symlink(src, dst, target_is_directory=False, *, dir_fd=None):
    _no_dir(dir_fd)
    _os.act_two("symlink", 88, src, dst)


def readlink(path, *, dir_fd=None):
    _no_dir(dir_fd)
    return _os.readlink(path)


# ------------------------------------------------------- files by their numbers

def open(path, flags, mode=0o777, *, dir_fd=None):
    _no_dir(dir_fd)
    return _os.act("open", 2, path, flags | O_CLOEXEC, mode)


def close(fd):
    _os.act_number(3, fd, 0, 0)


def read(fd, length, /):
    return _os.read(fd, length)


def write(fd, data, /):
    return _os.write(fd, data)


def lseek(fd, position, whence, /):
    return _os.act_number(8, fd, position, whence)


def fsync(fd):
    _os.act_number(74, fd if isinstance(fd, int) else fd.fileno(), 0, 0)


fdatasync = fsync


def ftruncate(fd, length, /):
    _os.act_number(77, fd, length, 0)


def truncate(path, length):
    if isinstance(path, int):
        ftruncate(path, length)
        return
    fd = _os.act("truncate", 2, path, 1 | O_CLOEXEC, 0)
    try:
        ftruncate(fd, length)
    finally:
        close(fd)


def isatty(fd, /):
    return _os.isatty(fd)


import io as _io


def fdopen(fd, mode="r", buffering=-1, encoding=None, *args, **kwargs):
    if not isinstance(fd, int):
        raise TypeError("invalid fd type (%s, expected integer)" % type(fd))
    return _io.open(fd, mode, buffering, encoding, *args, **kwargs)


# ------------------------------------------------------- the environment

def _text(value):
    if not isinstance(value, str):
        raise TypeError("str expected, not %s" % type(value).__name__)
    return value


def _check_name(key):
    key = _key(key)
    if "=" in key:
        raise ValueError("illegal environment variable name")
    if not key:
        raise OSError(_errno.EINVAL, "Invalid argument")
    return key


# What programs that this one starts get.
_variables = {}
_variables.update([(_key(x[:x.index("=", 1)]), x[x.index("=", 1) + 1:])
                   for x in _os.variables() if "=" in x[1:]])


def putenv(name, value, /):
    _variables[_check_name(name)] = _text(value)


def unsetenv(name, /):
    _variables.pop(_check_name(name), None)


class _Environ:
    # A MutableMapping, as collections.abc knows; written without that, so
    # that a script that wants one variable starts fast.
    __hash__ = None

    def __init__(self, data):
        self._data = data

    def __getitem__(self, key):
        try:
            return self._data[_key(key)]
        except KeyError:
            raise KeyError(key) from None

    def __setitem__(self, key, value):
        value = _text(value)
        putenv(key, value)
        self._data[_key(key)] = value

    def __delitem__(self, key):
        unsetenv(key)
        try:
            del self._data[_key(key)]
        except KeyError:
            raise KeyError(key) from None

    def __iter__(self):
        return iter(list(self._data))

    def __len__(self):
        return len(self._data)

    def __repr__(self):
        return "environ(" + repr(self._data) + ")"

    def __contains__(self, key):
        return _key(key) in self._data

    def __eq__(self, other):
        if not hasattr(other, "items"):
            return NotImplemented
        return self._data == dict(other.items())

    def get(self, key, default=None):
        return self._data.get(_key(key), default)

    def keys(self):
        return self._data.keys()

    def values(self):
        return self._data.values()

    def items(self):
        return self._data.items()

    def copy(self):
        return dict(self._data)

    def pop(self, key, *default):
        if len(default) > 1:
            raise TypeError("pop expected at most 2 arguments, got "
                            + str(1 + len(default)))
        try:
            value = self[key]
        except KeyError:
            if default:
                return default[0]
            raise
        del self[key]
        return value

    def popitem(self):
        for key in self:
            value = self[key]
            del self[key]
            return key, value
        raise KeyError

    def clear(self):
        for key in self:
            del self[key]

    def update(self, other=(), /, **more):
        if hasattr(other, "keys"):
            for key in other.keys():
                self[key] = other[key]
        else:
            for key, value in other:
                self[key] = value
        for key, value in more.items():
            self[key] = value

    def setdefault(self, key, value):
        if key not in self:
            self[key] = value
        return self[key]

    def __or__(self, other):
        if not hasattr(other, "keys"):
            return NotImplemented
        return self._data | dict(other)

    def __ror__(self, other):
        if not hasattr(other, "keys"):
            return NotImplemented
        return dict(other) | self._data

    def __ior__(self, other):
        self.update(other)
        return self


environ = _Environ(dict(_variables))


def getenv(key, default=None):
    return environ.get(key, default)


def get_exec_path(env=None):
    if env is None:
        env = environ
    return env.get("PATH", defpath).split(pathsep)


# ------------------------------------------------------- the system and other programs

def _shell(command):
    return _os.shell(command, [k + "=" + v for k, v in _variables.items()])


class _wrap_close:
    # What popen gives: the output or the input of another program.
    def __init__(self, stream, process):
        self._stream = stream
        self._process = process

    def close(self):
        self._stream.close()
        code = self._process.wait()
        if code == 0:
            return None
        return code if name == "nt" else code << 8

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()

    def __getattr__(self, name):
        return getattr(self._stream, name)

    def __iter__(self):
        return iter(self._stream)


def popen(cmd, mode="r", buffering=-1):
    if not isinstance(cmd, str):
        raise TypeError("invalid cmd type (%s, expected string)" % type(cmd))
    if mode not in ("r", "w"):
        raise ValueError("invalid mode %r" % mode)
    if buffering == 0 or buffering is None:
        raise ValueError("popen() does not support unbuffered streams")
    from subprocess import PIPE, Popen
    if mode == "r":
        process = Popen(cmd, shell=True, text=True, stdout=PIPE,
                        bufsize=buffering)
        return _wrap_close(process.stdout, process)
    process = Popen(cmd, shell=True, text=True, stdin=PIPE, bufsize=buffering)
    return _wrap_close(process.stdin, process)


def waitstatus_to_exitcode(status):
    if status & 127:
        return -(status & 127)
    return status >> 8


def WIFEXITED(status):
    return status & 127 == 0


def WEXITSTATUS(status):
    return status >> 8 & 255


def WIFSIGNALED(status):
    return status & 127 not in (0, 127)


def WTERMSIG(status):
    return status & 127


def _exit(status):
    _os.leave(status)


def abort():
    _os.leave(134)


def kill(pid, signal, /):
    _os.act_number(62, pid, signal, 0)


def getpid():
    return _os.act_number(39, 0, 0, 0)


def getppid():
    return _os.act_number(110, 0, 0, 0)


def getuid():
    return _os.act_number(102, 0, 0, 0)


def geteuid():
    return _os.act_number(107, 0, 0, 0)


def getgid():
    return _os.act_number(104, 0, 0, 0)


def getegid():
    return _os.act_number(108, 0, 0, 0)


def umask(mask, /):
    return _os.act_number(95, mask, 0, 0)


def getlogin():
    for name in ("LOGNAME", "USER", "USERNAME"):
        if _variables.get(name):
            return _variables[name]
    raise OSError(_errno.ENXIO, "No such device or address")


def cpu_count():
    return _os.processors()


process_cpu_count = cpu_count


def sched_getaffinity(pid, /):
    return set(range(_os.processors()))


def urandom(size, /):
    return _os.urandom(size)


def getrandom(size, flags=0):
    return _os.urandom(size)


def strerror(code, /):
    return _os.strerror(code)


class terminal_size(_Record):
    __module__ = "os"
    _fields = ("columns", "lines")
    columns = property(lambda self: self[0])
    lines = property(lambda self: self[1])


def get_terminal_size(fd=1, /):
    return terminal_size(_os.terminal_size(fd))


class uname_result(_Record):
    __module__ = "posix"
    _fields = ("sysname", "nodename", "release", "version", "machine")
    sysname = property(lambda self: self[0])
    nodename = property(lambda self: self[1])
    release = property(lambda self: self[2])
    version = property(lambda self: self[3])
    machine = property(lambda self: self[4])


def uname():
    return uname_result(_os.uname())


class times_result(_Record):
    __module__ = "posix"
    _fields = ("user", "system", "children_user", "children_system", "elapsed")
    user = property(lambda self: self[0])
    system = property(lambda self: self[1])
    children_user = property(lambda self: self[2])
    children_system = property(lambda self: self[3])
    elapsed = property(lambda self: self[4])


def times():
    from time import monotonic, process_time
    return times_result((process_time(), 0.0, 0.0, 0.0, monotonic()))


supports_bytes_environ = True
supports_dir_fd = set()
supports_effective_ids = set()
supports_fd = {stat, truncate}
supports_follow_symlinks = {stat, utime}
