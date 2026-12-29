"""The names of files as Linux and macOS have them (os.path)."""

import _os

curdir = "."
pardir = ".."
extsep = "."
sep = "/"
pathsep = ":"
defpath = "/bin:/usr/bin"
altsep = None
devnull = "/dev/null"
supports_unicode_filenames = False

__all__ = ["normcase", "isabs", "join", "splitdrive", "splitroot", "split",
           "splitext", "basename", "dirname", "commonprefix", "getsize",
           "getmtime", "getatime", "getctime", "islink", "exists", "lexists",
           "isdir", "isfile", "ismount", "expanduser", "expandvars",
           "normpath", "abspath", "samefile", "sameopenfile", "samestat",
           "curdir", "pardir", "sep", "pathsep", "defpath", "altsep",
           "extsep", "devnull", "realpath", "supports_unicode_filenames",
           "relpath", "commonpath", "isjunction", "isdevdrive"]

_fspath = _os.fspath


# ------------------------------------------------------- parts of a name

def _slash(path):
    return b"/" if isinstance(path, bytes) else "/"


def _check(who, *args):
    text = data = False
    for x in args:
        if isinstance(x, str):
            text = True
        elif isinstance(x, bytes):
            data = True
        else:
            raise TypeError(f"{who}() argument must be str, bytes, or "
                            f"os.PathLike object, not "
                            f"{x.__class__.__name__!r}") from None
    if text and data:
        raise TypeError("Can't mix strings and bytes in path components") from None


def normcase(s):
    return _fspath(s)


def isabs(s):
    s = _fspath(s)
    return s.startswith(_slash(s))


def join(a, *p):
    path = _fspath(a)
    slash = _slash(path)
    try:
        for b in p:
            b = _fspath(b)
            if b.startswith(slash) or not path:
                path = b
            elif path.endswith(slash):
                path += b
            else:
                path += slash + b
    except (TypeError, AttributeError):
        _check("join", path, *p)
        raise
    return path


def split(p):
    p = _fspath(p)
    slash = _slash(p)
    i = p.rfind(slash) + 1
    head, tail = p[:i], p[i:]
    return head.rstrip(slash) or head, tail


def splitext(p):
    p = _fspath(p)
    dot = b"." if isinstance(p, bytes) else "."
    start = p.rfind(_slash(p)) + 1
    i = p.rfind(dot)
    if i > start and p[start:i].strip(dot):
        return p[:i], p[i:]
    return p, p[:0]


def splitdrive(p):
    p = _fspath(p)
    return p[:0], p


def splitroot(p):
    p = _fspath(p)
    slash = _slash(p)
    none = p[:0]
    if p[:1] != slash:
        return none, none, p
    if p[1:2] != slash or p[2:3] == slash:
        return none, slash, p[1:]
    # Exactly two at the beginning may have a meaning of their own.
    return none, p[:2], p[2:]


def basename(p):
    p = _fspath(p)
    return p[p.rfind(_slash(p)) + 1:]


def dirname(p):
    return split(p)[0]


def commonprefix(m):
    if not m:
        return ""
    if not isinstance(m[0], (list, tuple)):
        m = tuple(map(_fspath, m))
    first = min(m)
    last = max(m)
    for i, c in enumerate(first):
        if c != last[i]:
            return first[:i]
    return first


# ------------------------------------------------------- what is there

def _about(path, follow=True):
    try:
        if isinstance(path, int):
            return _os.about_or_none(5, path)
        return _os.about_or_none(4 if follow else 6, path)
    except ValueError:
        return None


def exists(path):
    return _about(path) is not None


def lexists(path):
    return _about(path, False) is not None


def isfile(path):
    found = _about(path)
    return found is not None and found[0] & 0o170000 == 0o100000


def isdir(s):
    found = _about(s)
    return found is not None and found[0] & 0o170000 == 0o040000


def islink(path):
    try:
        found = _about(path, False)
    except AttributeError:
        return False
    return found is not None and found[0] & 0o170000 == 0o120000


def isjunction(path):
    _fspath(path)
    return False


def isdevdrive(path):
    _fspath(path)
    return False


def getsize(filename):
    if isinstance(filename, int):
        return _os.about(5, filename)[6]
    return _os.about(4, filename)[6]


def _time(filename, i):
    ns = _os.about(5 if isinstance(filename, int) else 4, filename)[i]
    whole, rest = divmod(ns, 1000000000)
    return whole + 1e-9 * rest


def getatime(filename):
    return _time(filename, 7)


def getmtime(filename):
    return _time(filename, 8)


def getctime(filename):
    return _time(filename, 9)


def samestat(s1, s2):
    return s1.st_ino == s2.st_ino and s1.st_dev == s2.st_dev


def samefile(f1, f2):
    a = _os.about(5 if isinstance(f1, int) else 4, f1)
    b = _os.about(5 if isinstance(f2, int) else 4, f2)
    return a[1:3] == b[1:3]


def sameopenfile(fp1, fp2):
    return _os.about(5, fp1)[1:3] == _os.about(5, fp2)[1:3]


def ismount(path):
    here = _about(path, False)
    if here is None or here[0] & 0o170000 == 0o120000:
        return False
    path = _fspath(path)
    above = _about(realpath(join(path, b".." if isinstance(path, bytes) else "..")), False)
    if above is None:
        return False
    return here[2] != above[2] or here[1] == above[1]


# ------------------------------------------------------- other forms of a name

def normpath(path):
    path = _fspath(path)
    data = isinstance(path, bytes)
    slash, dot, dots = (b"/", b".", b"..") if data else ("/", ".", "..")
    if not path:
        return dot
    _, root, rest = splitroot(path)
    parts = []
    for part in rest.split(slash):
        if not part or part == dot:
            continue
        if part != dots or not root and not parts or parts and parts[-1] == dots:
            parts.append(part)
        elif parts:
            parts.pop()
    return root + slash.join(parts) or dot


def abspath(path):
    path = _fspath(path)
    if isinstance(path, bytes):
        if not path.startswith(b"/"):
            path = join(_os.getcwd().encode("utf-8", "surrogateescape"), path)
    elif not path.startswith("/"):
        path = join(_os.getcwd(), path)
    return normpath(path)


def realpath(filename, *, strict=False):
    filename = _fspath(filename)
    data = isinstance(filename, bytes)
    slash, dot, dots = (b"/", b".", b"..") if data else ("/", ".", "..")
    if filename.startswith(slash):
        path = slash
    else:
        path = _os.getcwd()
        if data:
            path = path.encode("utf-8", "surrogateescape")
    # What is still to come, the next part last; and where links lead.
    rest = filename.split(slash)[::-1]
    seen = {}
    count = 0
    while rest:
        part = rest.pop()
        if part is None:
            # The end of what a link led to.
            seen[rest.pop()] = path
            continue
        if not part or part == dot:
            continue
        if part == dots:
            path = path[:path.rfind(slash)] or slash
            continue
        new = path + part if path == slash else path + slash + part
        found = _os.about(6, new) if strict else _about(new, False)
        if found is None or found[0] & 0o170000 != 0o120000:
            path = new
            continue
        if new in seen:
            path = seen[new]
            if path is not None:
                continue
            # A link that leads to itself.
            if strict:
                _os.about(4, new)
            path = new
            continue
        seen[new] = None
        target = _os.readlink(new)
        if target.startswith(slash):
            path = slash
        rest.append(new)
        rest.append(None)
        rest.extend(target.split(slash)[::-1])
    return path


def relpath(path, start=None):
    path = _fspath(path)
    if not path:
        raise ValueError("no path specified")
    data = isinstance(path, bytes)
    slash, dot, dots = (b"/", b".", b"..") if data else ("/", ".", "..")
    start = dot if start is None else _fspath(start)
    try:
        a = [x for x in abspath(start).split(slash) if x]
        b = [x for x in abspath(path).split(slash) if x]
    except (TypeError, AttributeError):
        _check("relpath", path, start)
        raise
    i = len(commonprefix([a, b]))
    return slash.join([dots] * (len(a) - i) + b[i:]) or dot


def commonpath(paths):
    paths = tuple(map(_fspath, paths))
    if not paths:
        raise ValueError("commonpath() arg is an empty sequence")
    slash, dot = (b"/", b".") if isinstance(paths[0], bytes) else ("/", ".")
    try:
        whole = {p.startswith(slash) for p in paths}
        if len(whole) > 1:
            raise ValueError("Can't mix absolute and relative paths")
        parts = [[x for x in p.split(slash) if x and x != dot] for p in paths]
        same = commonprefix(parts)
        return (slash if paths[0].startswith(slash) else slash[:0]) + slash.join(same)
    except (TypeError, AttributeError):
        _check("commonpath", *paths)
        raise


# ------------------------------------------------------- what people write short

def _home(name):
    # The home of somebody else.
    try:
        with open("/etc/passwd", encoding="utf-8", errors="replace") as f:
            for line in f:
                parts = line.split(":")
                if parts[0] == name:
                    return parts[5]
    except OSError:
        pass
    return None


def expanduser(path):
    path = _fspath(path)
    data = isinstance(path, bytes)
    if data:
        path = path.decode("utf-8", "surrogateescape")
    if path.startswith("~"):
        from os import environ
        i = path.find("/", 1)
        if i < 0:
            i = len(path)
        if i == 1:
            home = environ.get("HOME") or environ.get("USERPROFILE")
        else:
            home = _home(path[1:i])
        if home is not None:
            path = home.rstrip("/") + path[i:] or "/"
    return path.encode("utf-8", "surrogateescape") if data else path


def expandvars(path):
    path = _fspath(path)
    data = isinstance(path, bytes)
    if data:
        path = path.decode("utf-8", "surrogateescape")
    from os import environ
    out = ""
    i = 0
    while True:
        j = path.find("$", i)
        if j < 0:
            break
        out += path[i:j]
        i = j + 1
        if path[i:i + 1] == "{":
            end = path.find("}", i)
            name = path[i + 1:end] if end > 0 else ""
            i = end + 1
        else:
            end = i
            while end < len(path) and (path[end] == "_" or path[end].isascii()
                                       and path[end].isalnum()):
                end += 1
            name = path[i:end]
            i = end
        if name and name in environ:
            out += environ[name]
        else:
            i = max(i, j + 1)
            out += path[j:i]
    path = out + path[i:]
    return path.encode("utf-8", "surrogateescape") if data else path
