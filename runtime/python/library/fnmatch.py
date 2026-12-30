"""The module fnmatch: names that fit a pattern such as *.txt."""

from os.path import normcase as _normcase

__all__ = ["filter", "fnmatch", "fnmatchcase", "translate"]


# ------------------------------------------------------- patterns

# A pattern as a tuple of parts: a character is itself, True is "*", None is
# "?", and a set is a tuple of whether it is turned around and its ranges.
_known = {}


def _set_in(text):
    """The ranges in the inside of [...]."""
    ranges = []
    i = 0
    while i < len(text):
        low = high = text[i]
        if text[i + 1:i + 2] == "-" and i + 2 < len(text):
            high = text[i + 2]
            i += 2
        i += 1
        if low <= high:
            ranges.append((low, high))
    return ranges


def _parts(pattern):
    parts = _known.get(pattern)
    if parts is not None:
        return parts
    parts = []
    i = 0
    while i < len(pattern):
        c = pattern[i]
        i += 1
        if c == "*":
            if not parts or parts[-1] is not True:
                parts.append(True)
        elif c == "?":
            parts.append(None)
        elif c == "[":
            other = pattern[i:i + 1] == "!"
            end = pattern.find("]", i + other + 1)
            if end < 0:
                parts.append(c)
            else:
                parts.append((other, _set_in(pattern[i + other:end])))
                i = end + 1
        else:
            parts.append(c)
    if len(_known) > 500:
        _known.clear()
    _known[pattern] = parts
    return parts


def _is_one(part, c):
    if part is None or part == c:
        return True
    if type(part) is not tuple:
        return False
    other, ranges = part
    for low, high in ranges:
        if low <= c <= high:
            return not other
    return other


def _fits(name, parts):
    i = k = 0
    # Where the last * was: what follows it, and how far it reaches.
    back = -1
    reach = 0
    while i < len(name):
        if k < len(parts):
            part = parts[k]
            if part is True:
                k += 1
                if k == len(parts):
                    return True
                back = k
                reach = i
                continue
            if part == name[i] or _is_one(part, name[i]):
                i += 1
                k += 1
                continue
        if back < 0:
            return False
        reach += 1
        i = reach
        k = back
    while k < len(parts) and parts[k] is True:
        k += 1
    return k == len(parts)


# ------------------------------------------------------- the functions

def fnmatchcase(name, pat):
    if isinstance(name, bytes) and isinstance(pat, bytes):
        name = name.decode("latin-1")
        pat = pat.decode("latin-1")
    elif isinstance(name, bytes) or isinstance(pat, bytes):
        kind = "string" if isinstance(pat, str) else "bytes"
        other = "bytes-like" if kind == "string" else "string-like"
        raise TypeError(f"cannot use a {kind} pattern on a {other} object")
    return _fits(name, _parts(pat))


def fnmatch(name, pat):
    return fnmatchcase(_normcase(name), _normcase(pat))


def filter(names, pat):
    pat = _normcase(pat)
    return [name for name in names if fnmatchcase(_normcase(name), pat)]


def _set_text(text):
    """[...] for the module re."""
    other = text[:1] == "!"
    if other:
        text = text[1:]
    out = ""
    i = 0
    while i < len(text):
        low = text[i]
        i += 1
        if text[i:i + 1] == "-" and i + 1 < len(text):
            high = text[i + 1]
            i += 2
            if low <= high:
                out += _in_set(low) + "-" + _in_set(high)
        else:
            out += _in_set(low)
    if not out:
        return "." if other else "(?!)"
    if out[0] in "^[":
        out = "\\" + out if not other else out
    return "[" + "^" * other + out + "]"


def _in_set(c):
    return "\\" + c if c in "\\-&~|" else c


def translate(pat):
    """The pattern for the module re."""
    from re import escape
    fixed = [""]
    i = 0
    while i < len(pat):
        c = pat[i]
        i += 1
        if c == "*":
            if len(fixed) == 1 or fixed[-1]:
                fixed.append("")
            continue
        if c == "?":
            c = "."
        elif c == "[":
            end = pat.find("]", i + (pat[i:i + 1] == "!") + 1)
            if end < 0:
                c = "\\["
            else:
                c = _set_text(pat[i:end])
                i = end + 1
        else:
            c = escape(c)
        fixed[-1] += c
    out = fixed[0]
    for one in fixed[1:-1]:
        out += "(?>.*?" + one + ")"
    if len(fixed) > 1:
        out += ".*" + fixed[-1]
    return "(?s:" + out + ")\\Z"
