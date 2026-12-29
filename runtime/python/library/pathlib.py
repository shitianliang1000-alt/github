"""The module pathlib: the names of files as objects."""

import _os
import os
import io as _io
from posixpath import join as _posix_join, splitroot as _posix_root
from fnmatch import _fits, _parts

__all__ = ["UnsupportedOperation", "PurePath", "PurePosixPath",
           "PureWindowsPath", "Path", "PosixPath", "WindowsPath"]


class UnsupportedOperation(NotImplementedError):
    """Something that this system cannot do."""


# ------------------------------------------------------- only the names

class _Parents:
    """The folders above, the nearest first."""

    def __init__(self, path):
        self._path = path
        self._many = len(path._tail)

    def __len__(self):
        return self._many

    def __getitem__(self, i):
        if isinstance(i, slice):
            return tuple([self[k] for k in range(*i.indices(self._many))])
        if i >= self._many or i < -self._many:
            raise IndexError(i)
        if i < 0:
            i += self._many
        return self._path._with(self._path._tail[:self._many - i - 1])

    def __iter__(self):
        for i in range(self._many):
            yield self[i]

    def __reversed__(self):
        for i in range(self._many - 1, -1, -1):
            yield self[i]

    def __contains__(self, path):
        return any(path == one for one in self)

    def __repr__(self):
        return "<{}.parents>".format(type(self._path).__name__)


class PurePath:
    """The name of a file or a folder; nothing is looked up."""

    __slots__ = ("_given", "_found", "_string", "_key")
    # What is different on Windows.
    _windows = False
    _sep = "/"
    _join = staticmethod(_posix_join)
    _root = staticmethod(_posix_root)

    def __new__(cls, *args, **kwargs):
        if cls is PurePath:
            cls = _usual_pure()
        return object.__new__(cls)

    @property
    def parser(self):
        if self._windows:
            import ntpath
            return ntpath
        import posixpath
        return posixpath

    def __init__(self, *args):
        names = []
        for arg in args:
            if isinstance(arg, PurePath):
                if arg._windows and not self._windows:
                    names.append(arg.as_posix())
                else:
                    names.append(str(arg))
                continue
            name = os.fspath(arg) if hasattr(arg, "__fspath__") else arg
            if not isinstance(name, str):
                raise TypeError(
                    "argument should be a str or an os.PathLike object where "
                    "__fspath__ returns a str, not "
                    + repr(type(name).__name__))
            names.append(name)
        self._given = names
        self._found = self._string = self._key = None

    def with_segments(self, *pathsegments):
        return type(self)(*pathsegments)

    def _split(self):
        """The drive, the root and the parts, found when first needed."""
        if self._found is None:
            names = self._given
            if not names:
                name = ""
            elif len(names) == 1:
                name = names[0]
            else:
                name = self._join(*names)
            sep = self._sep
            if self._windows:
                name = name.replace("/", sep)
            drive, root, rest = self._root(name)
            if not root and drive.startswith(sep) and not drive.endswith(sep):
                words = drive.split(sep)
                if len(words) == 4 and words[2] not in "?." or len(words) == 6:
                    # \\server\share is the top of something.
                    root = sep
            self._found = (drive, root, [x for x in rest.split(sep)
                                         if x and x != "."])
        return self._found

    def _with(self, tail):
        """The same place, with other parts."""
        drive, root, _ = self._split()
        return self._made(drive, root, tail)

    def _made(self, drive, root, tail):
        path = self.with_segments(self._text_of(drive, root, tail))
        path._found = (drive, root, tail)
        return path

    drive = property(lambda self: self._split()[0])
    root = property(lambda self: self._split()[1])
    _tail = property(lambda self: self._split()[2])

    @property
    def anchor(self):
        drive, root, _ = self._split()
        return drive + root

    def __str__(self):
        if self._string is None:
            self._string = self._text_of(*self._split()) or "."
        return self._string

    def _text_of(self, drive, root, tail):
        if self._windows and not drive and not root and tail and \
                self._root(tail[0])[0]:
            # A name like c:x that is no drive.
            tail = ["."] + tail
        return drive + root + self._sep.join(tail)

    def __fspath__(self):
        return str(self)

    def __bytes__(self):
        return os.fsencode(str(self))

    def __repr__(self):
        return "{}({!r})".format(type(self).__name__, self.as_posix())

    def as_posix(self):
        return str(self).replace(self._sep, "/")

    def __reduce__(self):
        return type(self), self.parts

    def _same(self):
        """What two names have to have in common to be the same."""
        if self._key is None:
            text = str(self)
            self._key = text.lower() if self._windows else text
        return self._key

    def __eq__(self, other):
        if not isinstance(other, PurePath):
            return NotImplemented
        return self._same() == other._same() and self._windows == other._windows

    def __hash__(self):
        return hash(self._same())

    def _order(self):
        return self._same().split(self._sep)

    def __lt__(self, other):
        if not isinstance(other, PurePath) or self._windows != other._windows:
            return NotImplemented
        return self._order() < other._order()

    def __le__(self, other):
        if not isinstance(other, PurePath) or self._windows != other._windows:
            return NotImplemented
        return self._order() <= other._order()

    def __gt__(self, other):
        if not isinstance(other, PurePath) or self._windows != other._windows:
            return NotImplemented
        return self._order() > other._order()

    def __ge__(self, other):
        if not isinstance(other, PurePath) or self._windows != other._windows:
            return NotImplemented
        return self._order() >= other._order()

    def __truediv__(self, key):
        try:
            return self.with_segments(self, key)
        except TypeError:
            return NotImplemented

    def __rtruediv__(self, key):
        try:
            return self.with_segments(key, self)
        except TypeError:
            return NotImplemented

    def joinpath(self, *pathsegments):
        return self.with_segments(self, *pathsegments)

    @property
    def parts(self):
        drive, root, tail = self._split()
        if drive or root:
            return (drive + root, *tail)
        return tuple(tail)

    @property
    def parent(self):
        tail = self._tail
        return self._with(tail[:-1]) if tail else self

    @property
    def parents(self):
        return _Parents(self)

    @property
    def name(self):
        tail = self._tail
        return tail[-1] if tail else ""

    @property
    def suffix(self):
        name = self.name
        i = name.rfind(".")
        return name[i:] if 0 < i < len(name) - 1 else ""

    @property
    def suffixes(self):
        name = self.name
        if name.endswith("."):
            return []
        return ["." + x for x in name.lstrip(".").split(".")[1:]]

    @property
    def stem(self):
        name = self.name
        i = name.rfind(".")
        return name[:i] if 0 < i < len(name) - 1 else name

    def with_name(self, name):
        if not name or self._sep in name or "/" in name or name == ".":
            raise ValueError(f"Invalid name {name!r}")
        tail = self._tail
        if not tail:
            raise ValueError(f"{self!r} has an empty name")
        return self._with(tail[:-1] + [name])

    def with_stem(self, stem):
        suffix = self.suffix
        if not suffix:
            return self.with_name(stem)
        if not stem:
            raise ValueError(f"{self!r} has a non-empty suffix")
        return self.with_name(stem + suffix)

    def with_suffix(self, suffix):
        stem = self.stem
        if not stem:
            raise ValueError(f"{self!r} has an empty name")
        if suffix and not (suffix.startswith(".") and len(suffix) > 1):
            raise ValueError(f"Invalid suffix {suffix!r}")
        return self.with_name(stem + suffix)

    def is_absolute(self):
        drive, root, _ = self._split()
        if self._windows:
            return bool(drive and root) or drive.startswith("\\\\")
        return bool(root)

    def is_reserved(self):
        if self._windows:
            from ntpath import isreserved
            return isreserved(self)
        return False

    def _above(self, other):
        """Whether `other` is this folder or one above it."""
        return other == self or other in self.parents

    def relative_to(self, other, *_deprecated, walk_up=False):
        other = self.with_segments(other, *_deprecated)
        up = 0
        for path in [other, *other.parents]:
            if self._above(path):
                break
            if not walk_up:
                raise ValueError(f"{str(self)!r} is not in the subpath of "
                                 f"{str(other)!r}")
            if path.name == "..":
                raise ValueError(f"'..' segment in {str(other)!r} cannot be "
                                 f"walked")
            up += 1
        else:
            raise ValueError(f"{str(self)!r} and {str(other)!r} have "
                             f"different anchors")
        return self._made("", "", [".."] * up + self._tail[len(path._tail):])

    def is_relative_to(self, other, *_deprecated):
        return self._above(self.with_segments(other, *_deprecated))

    def as_uri(self):
        if not self.is_absolute():
            raise ValueError("relative path can't be expressed as a file URI")
        drive = self.drive
        path = self.as_posix()
        start = "file://"
        if len(drive) == 2 and drive[1] == ":":
            start = "file:///" + drive
            path = path[2:]
        elif drive:
            start = "file:"
        out = ""
        for b in os.fsencode(path):
            c = chr(b)
            if b < 128 and (c.isalnum() or c in "/_.-~"):
                out += c
            else:
                out += "%%%02X" % b
        return start + out

    def _is_like(self, pattern, case_sensitive, whole):
        if not isinstance(pattern, PurePath):
            pattern = self.with_segments(pattern)
        if case_sensitive is None:
            case_sensitive = not self._windows
        sep = self._sep
        mine = self.parts
        wanted = pattern.parts
        if whole:
            mine = [str(self) if mine else ""]
            wanted = [str(pattern) if wanted else ""]
        elif not wanted:
            raise ValueError("empty pattern")
        elif len(mine) < len(wanted) or \
                len(mine) > len(wanted) and pattern.anchor:
            return False
        for a, b in zip(mine[len(mine) - len(wanted):], wanted):
            if not case_sensitive:
                a = a.lower()
                b = b.lower()
            if not _follows(a.split(sep), b.split(sep), whole):
                return False
        return True

    def match(self, path_pattern, *, case_sensitive=None):
        return self._is_like(path_pattern, case_sensitive, False)

    def full_match(self, pattern, *, case_sensitive=None):
        return self._is_like(pattern, case_sensitive, True)


def _follows(names, wanted, many):
    """Whether names fit patterns; with `many`, ** is any number of names."""
    if not wanted or not names:
        return not wanted and not names
    first = wanted[0]
    if many and first == "**":
        if len(wanted) == 1:
            return True
        for i in range(len(names)):
            if (i != 1 or names[0]) and _follows(names[i:], wanted[1:], many):
                return True
        return False
    if first == "*" and not names[0]:
        return False
    return _fits(names[0], _parts(first)) and \
        _follows(names[1:], wanted[1:], many)


class PurePosixPath(PurePath):
    """A name as Linux and macOS have it."""

    __slots__ = ()


from ntpath import join as _windows_join, splitroot as _windows_root


class PureWindowsPath(PurePath):
    """A name as Windows has it."""

    __slots__ = ()
    _windows = True
    _sep = "\\"
    _join = staticmethod(_windows_join)
    _root = staticmethod(_windows_root)


if _os.WINDOWS:
    def _usual_pure():
        return PureWindowsPath

    def _usual():
        return WindowsPath
else:
    def _usual_pure():
        return PurePosixPath

    def _usual():
        return PosixPath


# ------------------------------------------------------- files

class Path(PurePath):
    """The name of a file or a folder, and what can be done with it."""

    __slots__ = ()

    def __new__(cls, *args, **kwargs):
        if cls is Path:
            cls = _usual()
        return object.__new__(cls)

    def __init__(self, *args, **kwargs):
        if kwargs:
            pass
        PurePath.__init__(self, *args)

    @classmethod
    def cwd(cls):
        return cls(os.getcwd())

    @classmethod
    def home(cls):
        home = cls("~").expanduser()
        return home

    @classmethod
    def from_uri(cls, uri):
        if not uri.startswith("file:"):
            raise ValueError(f"URI does not start with 'file:': {uri!r}")
        name = uri[5:]
        if name.startswith("///"):
            name = name[2:]
        elif name.startswith("//"):
            # A file of another computer.
            raise ValueError(f"URI is not absolute: {uri!r}")
        if os.name == "nt":
            if name[2:3] in (":", "|"):
                name = name[1:]
            if name[1:2] == "|":
                name = name[:1] + ":" + name[2:]
        data = bytearray()
        i = 0
        raw = os.fsencode(name)
        while i < len(raw):
            if raw[i] == 37 and len(raw[i + 1:i + 3]) == 2 and raw[i + 1:i + 3].isalnum():
                try:
                    data.append(int(raw[i + 1:i + 3], 16))
                    i += 3
                    continue
                except ValueError:
                    pass
            data.append(raw[i])
            i += 1
        path = cls(os.fsdecode(bytes(data)))
        if not path.is_absolute():
            raise ValueError(f"URI is not absolute: {uri!r}")
        return path

    def stat(self, *, follow_symlinks=True):
        return os.stat(self, follow_symlinks=follow_symlinks)

    def lstat(self):
        return os.lstat(self)

    def _is(self, kind, follow_symlinks=True):
        try:
            found = _os.about_or_none(4 if follow_symlinks else 6, str(self))
        except ValueError:
            return False
        return found is not None and found[0] & 0o170000 == kind

    def exists(self, *, follow_symlinks=True):
        if follow_symlinks:
            return os.path.exists(self)
        return os.path.lexists(self)

    def is_dir(self, *, follow_symlinks=True):
        return self._is(0o040000, follow_symlinks)

    def is_file(self, *, follow_symlinks=True):
        return self._is(0o100000, follow_symlinks)

    def is_symlink(self):
        return self._is(0o120000, False)

    def is_block_device(self):
        return self._is(0o060000)

    def is_char_device(self):
        return self._is(0o020000)

    def is_fifo(self):
        return self._is(0o010000)

    def is_socket(self):
        return self._is(0o140000)

    def is_junction(self):
        return False

    def is_mount(self):
        return os.path.ismount(self)

    def samefile(self, other_path):
        return os.path.samefile(self, other_path)

    def open(self, mode="r", buffering=-1, encoding=None, errors=None,
             newline=None):
        return _io.open(self, mode, buffering, encoding, errors, newline)

    def read_text(self, encoding=None, errors=None, newline=None):
        with _io.open(self, "r", -1, encoding, errors, newline) as f:
            return f.read()

    def read_bytes(self):
        with _io.open(self, "rb") as f:
            return f.read()

    def write_text(self, data, encoding=None, errors=None, newline=None):
        if not isinstance(data, str):
            raise TypeError("data must be str, not %s" % type(data).__name__)
        with _io.open(self, "w", -1, encoding, errors, newline) as f:
            return f.write(data)

    def write_bytes(self, data):
        view = memoryview(data)
        with _io.open(self, "wb") as f:
            return f.write(view)

    def iterdir(self):
        names = _os.names_in("scandir", str(self), False)
        return map(lambda name: self._with(self._tail + [name]), names)

    def walk(self, top_down=True, on_error=None, follow_symlinks=False):
        try:
            found = _os.names_in("scandir", str(self), True)
        except OSError as e:
            if on_error is not None:
                on_error(e)
            return
        folders = []
        files = []
        for name, kind, _ in found:
            if kind == 4 or kind in (0, 10) and \
                    (self / name).is_dir(follow_symlinks=follow_symlinks):
                folders.append(name)
            else:
                files.append(name)
        if top_down:
            yield self, folders, files
        for name in folders:
            yield from (self / name).walk(top_down, on_error, follow_symlinks)
        if not top_down:
            yield self, folders, files

    def glob(self, pattern, *, case_sensitive=None, recurse_symlinks=False):
        parts, folders = _pattern(self, pattern)
        return _found(self, parts, folders, case_sensitive, recurse_symlinks)

    def rglob(self, pattern, *, case_sensitive=None, recurse_symlinks=False):
        parts, folders = _pattern(self, pattern, True)
        return _found(self, ["**"] + parts, folders, case_sensitive,
                      recurse_symlinks)

    def absolute(self):
        if self.is_absolute():
            return self
        if self._windows:
            return self.with_segments(os.path.join(os.getcwd(), self))
        drive, root, tail = PurePosixPath(os.getcwd())._split()
        return self._made(drive, root, tail + self._tail)

    def resolve(self, strict=False):
        return self.with_segments(os.path.realpath(self, strict=strict))

    def expanduser(self):
        tail = self._tail
        if not self.anchor and tail and tail[0][:1] == "~":
            home = os.path.expanduser(tail[0])
            if home[:1] == "~":
                raise RuntimeError("Could not determine home directory.")
            drive, root, first = self.with_segments(home)._split()
            return self.with_segments(home)._with(first + tail[1:])
        return self

    def readlink(self):
        return self.with_segments(os.readlink(self))

    def touch(self, mode=0o666, exist_ok=True):
        if exist_ok:
            try:
                os.utime(self, None)
                return
            except OSError:
                # Then it is made.
                pass
        flags = os.O_CREAT | os.O_WRONLY
        if not exist_ok:
            flags |= os.O_EXCL
        os.close(os.open(self, flags, mode))

    def mkdir(self, mode=0o777, parents=False, exist_ok=False):
        try:
            os.mkdir(self, mode)
        except FileNotFoundError:
            if not parents or self.parent == self:
                raise
            self.parent.mkdir(parents=True, exist_ok=True)
            self.mkdir(mode, parents=False, exist_ok=exist_ok)
        except OSError:
            if not exist_ok or not self.is_dir():
                raise

    def chmod(self, mode, *, follow_symlinks=True):
        os.chmod(self, mode, follow_symlinks=follow_symlinks)

    def lchmod(self, mode):
        self.chmod(mode, follow_symlinks=False)

    def unlink(self, missing_ok=False):
        try:
            os.unlink(self)
        except FileNotFoundError:
            if not missing_ok:
                raise

    def rmdir(self):
        os.rmdir(self)

    def rename(self, target):
        os.rename(self, target)
        return self.with_segments(target)

    def replace(self, target):
        os.replace(self, target)
        return self.with_segments(target)

    def symlink_to(self, target, target_is_directory=False):
        os.symlink(target, self, target_is_directory)

    def hardlink_to(self, target):
        os.link(target, self)

    def owner(self, *, follow_symlinks=True):
        uid = self.stat(follow_symlinks=follow_symlinks).st_uid
        return _name_of("/etc/passwd", uid, "getpwuid(): uid not found: ")

    def group(self, *, follow_symlinks=True):
        gid = self.stat(follow_symlinks=follow_symlinks).st_gid
        return _name_of("/etc/group", gid, "getgrgid(): gid not found: ")


class PosixPath(Path, PurePosixPath):
    """A Path on Linux and macOS."""

    __slots__ = ()

    def __new__(cls, *args, **kwargs):
        if os.name == "nt":
            raise UnsupportedOperation("cannot instantiate " +
                                       repr(cls.__name__) + " on your system")
        return object.__new__(cls)


class WindowsPath(Path, PureWindowsPath):
    """A Path on Windows."""

    __slots__ = ()

    def __new__(cls, *args, **kwargs):
        if os.name != "nt":
            raise UnsupportedOperation("cannot instantiate " +
                                       repr(cls.__name__) + " on your system")
        return object.__new__(cls)


def _name_of(file, number, missing):
    try:
        with _io.open(file, encoding="utf-8", errors="replace") as f:
            for line in f:
                parts = line.split(":")
                if len(parts) > 2 and parts[2] == str(number):
                    return parts[0]
    except OSError:
        raise UnsupportedOperation("no names of users on this system") from None
    raise KeyError(missing + str(number))


# ------------------------------------------------------- patterns of names

def _pattern(path, pattern, below=False):
    """The parts of a pattern, and whether only folders are wanted."""
    text = os.fspath(pattern) if hasattr(pattern, "__fspath__") else pattern
    wanted = path.with_segments(pattern)
    if wanted.anchor:
        raise NotImplementedError("Non-relative patterns are unsupported")
    parts = list(wanted._tail)
    if not parts and not below:
        raise ValueError(f"Unacceptable pattern: {wanted!r}")
    last = text[-1:]
    if not last:
        return parts, True
    return parts, last in ("/", path._sep)


def _found(top, parts, folders, case_sensitive, follow):
    if case_sensitive is None:
        case_sensitive = not top._windows
    if not case_sensitive:
        parts = [x if x == "**" else x.lower() for x in parts]
    # Several ** one after the other are one.
    parts = [x for i, x in enumerate(parts) if x != "**" or parts[i + 1:i + 2] != ["**"]]
    drive, root, tail = top._split()
    base = top._text_of(drive, root, tail)
    sep = top._sep
    front = base if not base or base.endswith(sep) else base + sep

    def made(name):
        if name[-1:] == sep:
            name = name[:-1]
        return top._with(tail + name.split(sep) if name else tail)

    return map(made, _select(front, parts, folders, case_sensitive, follow, sep))


def _entries(folder):
    try:
        return _os.names_in("scandir", folder or ".", True)
    except OSError:
        return []


def _is_folder(name, kind, follow=True):
    if kind == 4:
        return True
    if kind == 8 or kind == 10 and not follow:
        return False
    found = _os.about_or_none(4 if follow else 6, name)
    return found is not None and found[0] & 0o170000 == 0o040000


def _select(front, parts, folders, case, follow, sep):
    """The names below `front` that fit, without `front`."""
    if not parts:
        yield ""
        return
    part = parts[0]
    rest = parts[1:]
    only = bool(rest) or folders
    if part == "**":
        # The folder itself, then what is in it, folder by folder.
        fitting = None
        if rest and rest[0] != ".." and not _is_plain(rest[0]):
            # The next part is looked at together with **.
            fitting = _parts(rest[0])
            rest = rest[1:]
            only = bool(rest) or folders
        elif not rest:
            if _os.about_or_none(4, front or ".") is not None:
                yield ""
        else:
            for name in _select(front, rest, folders, case, follow, sep):
                yield name
        waiting = [""]
        while waiting:
            here = waiting.pop()
            for name, kind, _ in _entries(front + here):
                whole = here + name
                is_folder = _is_folder(front + whole, kind, follow)
                if is_folder:
                    waiting.append(whole + sep)
                if fitting is None:
                    if not rest:
                        if not only or is_folder:
                            yield whole
                        continue
                    if not is_folder:
                        continue
                else:
                    if not _fits(name if case else name.lower(), fitting):
                        continue
                    if only and not _is_folder(front + whole, kind):
                        continue
                    if not rest:
                        yield whole
                        continue
                for more in _select(front + whole + sep, rest, folders, case,
                                    follow, sep):
                    yield whole + sep + more if more else whole
        return
    if part == ".." or case and _is_plain(part):
        # This name and no other.
        whole = front + part
        if not rest:
            found = _os.about_or_none(4 if folders else 6, whole)
            if found is not None and (not folders or
                                      found[0] & 0o170000 == 0o040000):
                yield part
            return
        for more in _select(whole + sep, rest, folders, case, follow, sep):
            yield part + sep + more if more else part
        return
    fitting = _parts(part)
    for name, kind, _ in _entries(front):
        if _fits(name if case else name.lower(), fitting) and (
                not only or _is_folder(front + name, kind)):
            if not rest:
                yield name
                continue
            for more in _select(front + name + sep, rest, folders, case,
                                follow, sep):
                yield name + sep + more if more else name


def _is_plain(part):
    return not ("*" in part or "?" in part or "[" in part)
