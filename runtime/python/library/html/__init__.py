"""Texts for pages of the web."""

__all__ = ["escape", "unescape"]


def escape(s, quote=True):
    s = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    if quote:
        s = s.replace('"', "&quot;").replace("'", "&#x27;")
    return s


# What browsers make of numbers that mean something else in Windows.
_WINDOWS = ("\u20ac\x81\u201a\u0192\u201e\u2026\u2020\u2021\u02c6\u2030\u0160"
            "\u2039\u0152\x8d\u017d\x8f\x90\u2018\u2019\u201c\u201d\u2022"
            "\u2013\u2014\u02dc\u2122\u0161\u203a\u0153\x9d\u017e\u0178")


def _of_number(n):
    if n == 0 or 0xd800 <= n <= 0xdfff or n > 0x10ffff:
        return "\ufffd"
    if n == 13:
        return "\r"
    if 0x80 <= n <= 0x9f:
        return _WINDOWS[n - 0x80]
    if n < 32 and n not in (9, 10, 12) or n == 127 or \
            0xfdd0 <= n <= 0xfdef or n % 65536 >= 65534:
        return ""
    return chr(n)


def _of_name(name):
    from html.entities import html5
    if name in html5:
        return html5[name]
    for i in range(len(name) - 1, 1, -1):
        if name[:i] in html5:
            return html5[name[:i]] + name[i:]
    return "&" + name


def unescape(s):
    parts = s.split("&")
    if len(parts) == 1:
        return s
    result = [parts[0]]
    for x in parts[1:]:
        result.append(_one(x))
    return "".join(result)


def _one(x):
    """What stands behind an &, with its first letters replaced."""
    if x[:1] == "#":
        i = 1
        base = 10
        digits = "0123456789"
        if x[1:2] and x[1] in "xX":
            i = 2
            base = 16
            digits = "0123456789abcdefABCDEF"
        start = i
        while x[i:i + 1] and (x[i] in digits or
                              base == 10 and x[i].isdecimal()):
            i += 1
        if i == start:
            return "&" + x
        number = int(x[start:i], base)
        if x[i:i + 1] == ";":
            i += 1
        return _of_number(number) + x[i:]
    i = 0
    while i < 32 and x[i:i + 1] and x[i] not in "\t\n\f <&#;":
        i += 1
    if i == 0:
        return "&" + x
    if x[i:i + 1] == ";":
        i += 1
    return _of_name(x[:i]) + x[i:]
