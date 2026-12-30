"""Reads what stands after the colon in f"{x:>12,.2f}", for the numbers of
decimal and fractions, and puts the parts of a number together."""


class Spec:
    fill = " "
    align = ""
    sign = "-"
    no_minus_zero = False
    point = False
    zeros = False
    width = 0
    group = ""
    places = None
    kind = ""


def read(spec, kinds):
    """The parts, or None when something does not belong there."""
    found = Spec()
    i = 0
    if spec[1:2] and spec[1:2] in "<>=^":
        found.fill = spec[0]
        found.align = spec[1]
        i = 2
    elif spec and spec[0] in "<>=^":
        found.align = spec[0]
        i = 1
    if spec[i:i + 1] and spec[i:i + 1] in "+- ":
        found.sign = spec[i]
        i += 1
    if spec[i:i + 1] == "z":
        found.no_minus_zero = True
        i += 1
    if spec[i:i + 1] == "#":
        found.point = True
        i += 1
    if spec[i:i + 1] == "0":
        if spec[i + 1:i + 2] == "0":
            return None
        found.zeros = True
        i += 1
    start = i
    while spec[i:i + 1].isdecimal():
        i += 1
    if i > start:
        found.width = int(spec[start:i])
    if spec[i:i + 1] and spec[i:i + 1] in ",_":
        found.group = spec[i]
        i += 1
    if spec[i:i + 1] == ".":
        i += 1
        start = i
        while spec[i:i + 1].isdecimal():
            i += 1
        if i == start:
            return None
        found.places = int(spec[start:i])
    found.kind = spec[i:]
    if found.kind and (len(found.kind) > 1 or found.kind not in kinds):
        return None
    return found


def put_together(how, sign, whole, rest):
    """The sign, the digits before the point, and what comes after them, as
    wide as wanted."""
    if how.zeros:
        room = how.width - len(sign) - len(rest)
        if how.group:
            # 0,001,234
            while len(whole) + (len(whole) - 1) // 3 < room:
                whole = "0" + whole
        else:
            whole = whole.rjust(room, "0")
    if how.group:
        parts = []
        while len(whole) > 3:
            parts.append(whole[-3:])
            whole = whole[:-3]
        parts.append(whole)
        parts.reverse()
        whole = how.group.join(parts)
    text = whole + rest
    missing = how.width - len(sign) - len(text)
    if missing <= 0:
        return sign + text
    if how.align == "=":
        return sign + how.fill * missing + text
    if how.align == "<":
        return sign + text + how.fill * missing
    if how.align == "^":
        half = missing // 2
        return how.fill * half + sign + text + how.fill * (missing - half)
    return how.fill * missing + sign + text
