"""Lines of files, which are read once."""

__all__ = ["getline", "clearcache", "checkcache", "lazycache"]

# All lines of a file by its name.
cache = {}


def clearcache():
    cache.clear()


def getlines(filename, module_globals=None):
    if filename not in cache:
        return updatecache(filename, module_globals)
    return cache[filename]


def getline(filename, lineno, module_globals=None):
    """A line with its end, or "" when there is no such file or line."""
    lines = getlines(filename, module_globals)
    if 1 <= lineno <= len(lines):
        return lines[lineno - 1]
    return ""


def updatecache(filename, module_globals=None):
    cache.pop(filename, None)
    if not filename or filename.startswith("<") and filename.endswith(">"):
        return []
    try:
        with open(filename, encoding="utf-8") as file:
            lines = file.readlines()
    except (OSError, UnicodeDecodeError, SyntaxError):
        return []
    if lines and not lines[-1].endswith("\n"):
        lines[-1] += "\n"
    cache[filename] = lines
    return lines


def checkcache(filename=None):
    """Forgets files, so that they are read again."""
    if filename is None:
        cache.clear()
    else:
        cache.pop(filename, None)


def lazycache(filename, module_globals):
    return False
