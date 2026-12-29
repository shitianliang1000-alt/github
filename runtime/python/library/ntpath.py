"""The names of files as Windows has them (os.path there)."""

import _os
from posixpath import (exists, lexists, isfile, isdir, islink, getsize,
                       getatime, getmtime, getctime, samefile, samestat,
                       sameopenfile, commonprefix)

curdir = "."
pardir = ".."
extsep = "."
sep = "\\"
pathsep = ";"
altsep = "/"
defpath = ".;C:\\bin"
devnull = "nul"
supports_unicode_filenames = True

__all__ = ["normcase", "isabs", "join", "splitdrive", "splitroot", "split",
           "splitext", "basename", "dirname", "commonprefix", "getsize",
           "getmtime", "getatime", "getctime", "islink", "exists", "lexists",
           "isdir", "isfile", "ismount", "expanduser", "expandvars",
           "normpath", "abspath", "curdir", "pardir", "sep", "pathsep",
           "defpath", "altsep", "extsep", "devnull", "realpath",
           "supports_unicode_filenames", "relpath", "samefile",
           "sameopenfile", "samestat", "commonpath", "isjunction",
           "isreserved", "isdevdrive"]

_fspath = _os.fspath


# ------------------------------------------------------- parts of a name

def _text(who, *names):
    """The names as texts, and whether they were bytes."""
    names = [_fspath(x) for x in names]
    data = isinstance(names[0], bytes)
    for x in names:
        if isinstance(x, bytes) != data:
            raise TypeError("Can't mix strings and bytes in path components")
    if data:
        names = [x.decode("utf-8", "surrogateescape") for x in names]
    return names, data


def _back(x, data):
    if not data:
        return x
    if isinstance(x, tuple):
        return tuple([y.encode("utf-8", "surrogateescape") for y in x])
    return x.encode("utf-8", "surrogateescape")


def normcase(s):
    s = _fspath(s)
    if isinstance(s, bytes):
        return _back(normcase(_text("normcase", s)[0][0]), True)
    return s.replace("/", "\\").lower()


def _split_root(p):
    same = p.replace("/", "\\")
    if same.startswith("\\\\"):
        # \\server\share\..., \\?\UNC\server\share\..., \\.\device\...
        start = 8 if same[:8].upper() == "\\\\?\\UNC\\" else 2
        end = same.find("\\", start)
        if end >= 0:
            end = same.find("\\", end + 1)
        if end < 0:
            return p, "", ""
        return p[:end], p[end:end + 1], p[end + 1:]
    end = 2 if same[1:2] == ":" else 0
    if same[end:end + 1] == "\\":
        return p[:end], p[end:end + 1], p[end + 1:]
    return p[:end], "", p[end:]


def splitroot(p):
    (p,), data = _text("splitroot", p)
    return _back(_split_root(p), data)


def splitdrive(p):
    (p,), data = _text("splitdrive", p)
    drive, root, rest = _split_root(p)
    return _back((drive, root + rest), data)


def isabs(s):
    s = _text("isabs", s)[0][0][:3].replace("/", "\\")
    return s.startswith(":\\", 1) or s.startswith("\\\\")


def join(path, *paths):
    try:
        (path, *paths), data = _text("join", path, *paths)
    except TypeError:
        for x in (path, *paths):
            _fspath(x) if x is path else None
            if not isinstance(x, (str, bytes)) and not hasattr(x, "__fspath__"):
                raise TypeError("join() argument must be str, bytes, or "
                                "os.PathLike object, not "
                                + repr(type(x).__name__)) from None
        raise
    drive, root, rest = _split_root(path)
    for p in paths:
        d, r, p = _split_root(p)
        if r:
            # From the top of a drive.
            if d or not drive:
                drive = d
            root = r
            rest = p
            continue
        if d and d != drive:
            if d.lower() != drive.lower():
                # Another drive.
                drive = d
                root = r
                rest = p
                continue
            drive = d
        if rest and rest[-1] not in "\\/":
            rest += "\\"
        rest += p
    if rest and not root and drive and drive[-1] not in ":\\/":
        root = "\\"
    return _back(drive + root + rest, data)


def split(p):
    (p,), data = _text("split", p)
    drive, root, p = _split_root(p)
    i = max(p.rfind("\\"), p.rfind("/")) + 1
    head = p[:i]
    return _back((drive + root + (head.rstrip("\\/")), p[i:]), data)


def splitext(p):
    (p,), data = _text("splitext", p)
    start = max(p.rfind("\\"), p.rfind("/")) + 1
    i = p.rfind(".")
    if i > start and p[start:i].strip("."):
        return _back((p[:i], p[i:]), data)
    return _back((p, ""), data)


def basename(p):
    return split(p)[1]


def dirname(p):
    return split(p)[0]


# ------------------------------------------------------- what is there

def isjunction(path):
    _fspath(path)
    return False


def isdevdrive(path):
    _fspath(path)
    return False


def ismount(path):
    drive, root, rest = splitroot(abspath(path))
    if drive and drive[:1] in ("\\", "/", b"\\", b"/"):
        return not rest
    return bool(root) and not rest


# Names that stand for a device.
_reserved = frozenset(
    ["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$"]
    + [name + c for name in ("COM", "LPT") for c in "123456789\xb9\xb2\xb3"])


def isreserved(path):
    path = _split_root(_text("isreserved", path)[0][0])[2]
    for name in path.replace("/", "\\").split("\\"):
        if name[-1:] in (".", " ") and name not in ("", ".", ".."):
            return True
        for c in name:
            if c in "\"*:<>?|" or c < " ":
                return True
        if name.split(".", 1)[0].rstrip(" ").upper() in _reserved:
            return True
    return False


# ------------------------------------------------------- other forms of a name

def normpath(path):
    (path,), data = _text("normpath", path)
    drive, root, rest = _split_root(path.replace("/", "\\"))
    parts = []
    for part in rest.split("\\"):
        if not part or part == ".":
            continue
        if part != ".." or parts and parts[-1] == ".." or not parts and not root:
            parts.append(part)
        elif parts:
            parts.pop()
    if not drive and not root and not parts:
        parts.append(".")
    return _back(drive + root + "\\".join(parts), data)


def _here():
    here = _os.getcwd().replace("/", "\\")
    return here if here[1:2] == ":" else "C:" + here


def abspath(path):
    (path,), data = _text("abspath", path)
    if not isabs(path):
        here = _here()
        drive, root, rest = _split_root(path)
        if drive and drive.upper() != here[:2].upper():
            path = drive + "\\" + rest
        else:
            path = join(here, root + rest)
    return _back(normpath(path), data)


def realpath(path, *, strict=False):
    (path,), data = _text("realpath", path)
    drive, root, rest = _split_root(abspath(path))
    here = drive + root
    parts = [x for x in rest.split("\\") if x][::-1]
    seen = 0
    while parts:
        part = parts.pop()
        if part == "..":
            here = dirname(here)
            continue
        new = join(here, part)
        found = _os.about(6, new) if strict else _os.about_or_none(6, new)
        if found is None or found[0] & 0o170000 != 0o120000 or seen > 40:
            here = new
            continue
        seen += 1
        d, r, rest = _split_root(_os.readlink(new).replace("/", "\\"))
        if d or r:
            here = (d or drive) + "\\"
        parts.extend([x for x in rest.split("\\") if x and x != "."][::-1])
    return _back(here, data)


def _absolute(path):
    return path if isabs(path) else abspath(path)


def relpath(path, start=None):
    if not path:
        raise ValueError("no path specified")
    (path, start), data = _text("relpath", path, start if start is not None
                                else b"." if isinstance(path, bytes) else ".")
    a_drive, a_root, a = _split_root(_absolute(normpath(start)))
    b_drive, b_root, b = _split_root(_absolute(normpath(path)))
    if normcase(a_drive) != normcase(b_drive):
        raise ValueError(f"path is on mount {b_drive!r}, start on mount "
                         f"{a_drive!r}")
    a = [x for x in a.split("\\") if x]
    b = [x for x in b.split("\\") if x]
    i = 0
    while i < len(a) and i < len(b) and normcase(a[i]) == normcase(b[i]):
        i += 1
    return _back("\\".join([".."] * (len(a) - i) + b[i:]) or ".", data)


def commonpath(paths):
    paths = tuple(map(_fspath, paths))
    if not paths:
        raise ValueError("commonpath() arg is an empty iterable")
    paths, data = _text("commonpath", *paths)
    split = [_split_root(p.replace("/", "\\")) for p in paths]
    if len({d.lower() for d, r, p in split}) != 1:
        raise ValueError("Paths don't have the same drive")
    if len({r for d, r, p in split}) != 1:
        if split[0][0]:
            raise ValueError("Can't mix absolute and relative paths")
        raise ValueError("Can't mix rooted and not-rooted paths")
    drive, root, first = _split_root(paths[0].replace("/", "\\"))
    parts = [[x for x in p.lower().split("\\") if x and x != "."]
             for d, r, p in split]
    same = [x for x in first.split("\\") if x and x != "."]
    low = min(parts)
    high = max(parts)
    n = 0
    while n < len(low) and low[n] == high[n]:
        n += 1
    return _back(drive + root + "\\".join(same[:n]), data)


# ------------------------------------------------------- what people write short

def expanduser(path):
    (path,), data = _text("expanduser", path)
    if path.startswith("~"):
        from os import environ
        i = 1
        while i < len(path) and path[i] not in "\\/":
            i += 1
        if "USERPROFILE" in environ:
            home = environ["USERPROFILE"]
        elif "HOMEPATH" in environ:
            home = join(environ.get("HOMEDRIVE", ""), environ["HOMEPATH"])
        else:
            return _back(path, data)
        if i > 1:
            user = path[1:i]
            name = environ.get("USERNAME")
            if user != name:
                # The homes of others are beside that of this one.
                if name != basename(home):
                    return _back(path, data)
                home = join(dirname(home), user)
        path = home + path[i:]
    return _back(path, data)


def expandvars(path):
    (path,), data = _text("expandvars", path)
    from os import environ
    out = ""
    i = 0
    n = len(path)
    while i < n:
        c = path[i]
        i += 1
        end = name = None
        if c == "'":
            # Nothing is changed between these.
            end = path.find("'", i)
            end = n if end < 0 else end + 1
            out += c + path[i:end]
            i = end
            continue
        if c in "%$" and path[i:i + 1] == c:
            out += c
            i += 1
            continue
        if c == "%":
            end = path.find("%", i)
            if end < 0:
                out += path[i - 1:]
                break
            name = path[i:end]
            end += 1
        elif c == "$" and path[i:i + 1] == "{":
            end = path.find("}", i)
            if end < 0:
                out += path[i - 1:]
                break
            name = path[i + 1:end]
            end += 1
        elif c == "$":
            end = i
            while end < n and (path[end] in "_-" or path[end].isascii()
                               and path[end].isalnum()):
                end += 1
            name = path[i:end]
        if name is None:
            out += c
        else:
            out += environ.get(name, path[i - 1:end])
            i = end
    return _back(out, data)
