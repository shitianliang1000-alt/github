"""The module glob: the files whose names fit a pattern."""

import _os
from fnmatch import _fits, _parts
from os.path import (isdir as _isdir, islink as _islink, join as _join,
                     lexists as _lexists, sep as _sep, altsep as _altsep,
                     splitdrive as _splitdrive)

__all__ = ["escape", "glob", "iglob"]


def has_magic(s):
    if isinstance(s, bytes):
        s = s.decode("latin-1")
    return "*" in s or "?" in s or "[" in s


def escape(pathname):
    """The pattern that only this name fits."""
    if isinstance(pathname, bytes):
        return escape(pathname.decode("latin-1")).encode("latin-1")
    drive, pathname = _splitdrive(pathname)
    out = ""
    for c in pathname:
        out += "[" + c + "]" if c in "*?[" else c
    return drive + out


def _names(folder, only_folders, hidden):
    """The names in a folder; none if it cannot be read."""
    try:
        found = _os.names_in("scandir", folder or ".", True)
    except (OSError, ValueError):
        return
    for name, kind, _ in found:
        if not hidden and name[0] == ".":
            continue
        # A link (10) or something unknown (0) can be a folder.
        if not only_folders or kind == 4 or (
                kind in (0, 10) and _isdir(_join(folder, name))):
            yield name


def _all_below(folder, only_folders, hidden):
    """The names of everything in a folder and in the folders in it."""
    for name in _names(folder, only_folders, hidden):
        yield name
        for below in _all_below(_join(folder, name) if folder else name,
                                only_folders, hidden):
            yield _join(name, below)


def _find(root, base, parts, recursive, hidden):
    """What fits the parts of a pattern in the folder `base`."""
    part = parts[0]
    rest = parts[1:]
    folder = _join(root, base) if root else base
    if not part:
        # A / at the end: only folders.
        if _isdir(folder):
            yield _join(base, "")
        return
    if recursive and part == "**":
        if _isdir(folder or "."):
            if rest:
                yield from _find(root, _join(base, "") if base else base, rest,
                                 recursive, hidden)
            else:
                yield _join(base, "") if base else base
        found = _all_below(folder, bool(rest), hidden)
    elif has_magic(part):
        fitting = _parts(_case(part))
        found = [name for name in _names(folder, bool(rest),
                                         hidden or part[0] == ".")
                 if _fits(_case(name), fitting)]
    elif _lexists(_join(folder, part)):
        found = [part]
    else:
        return
    for name in found:
        name = _join(base, name)
        if rest:
            yield from _find(root, name, rest, recursive, hidden)
        else:
            yield name


from os.path import normcase as _case


def _slashes(text):
    return text.replace(_altsep, _sep) if _altsep else text


def iglob(pathname, *, root_dir=None, dir_fd=None, recursive=False,
          include_hidden=False):
    if dir_fd is not None:
        raise NotImplementedError("dir_fd unavailable on this platform")
    if isinstance(pathname, bytes):
        from os import fsdecode, fsencode
        return map(fsencode, iglob(fsdecode(pathname),
                                   root_dir=root_dir and fsdecode(root_dir),
                                   recursive=recursive,
                                   include_hidden=include_hidden))
    if root_dir is not None:
        from os import fspath
        root_dir = fspath(root_dir)
    return _all(pathname, root_dir or "", recursive, include_hidden)


def _all(pathname, root, recursive, hidden):
    if not has_magic(pathname):
        whole = _join(root, pathname)
        if pathname and (_isdir(whole) if _slashes(pathname).endswith(_sep)
                         else _lexists(whole)):
            yield pathname
        return
    # What stands before the first part with a sign stays as it is.
    drive, path = _splitdrive(pathname)
    parts = _slashes(path).split(_sep)
    i = 0
    while not has_magic(parts[i]):
        i += 1
    before = path[:len(_sep.join(parts[:i]))]
    if i and not before.strip("/\\"):
        before = path[:len(before) + 1]
    # Several slashes are one, but one at the end has a meaning.
    rest = [part for part in parts[i:-1] if part] + parts[-1:]
    if i == len(parts) - 1:
        rest = parts[-1:]
    for name in _find(root, drive + before, rest, recursive, hidden):
        if name:
            yield name


def glob(pathname, *, root_dir=None, dir_fd=None, recursive=False,
         include_hidden=False):
    return list(iglob(pathname, root_dir=root_dir, dir_fd=dir_fd,
                      recursive=recursive, include_hidden=include_hidden))
