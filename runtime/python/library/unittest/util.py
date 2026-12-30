"""What the messages of failed tests are made of."""

_MAX_LENGTH = 80


def safe_repr(obj, short=False):
    try:
        text = repr(obj)
    except Exception:
        text = object.__repr__(obj)
    if short and len(text) >= _MAX_LENGTH:
        return text[:_MAX_LENGTH] + " [truncated]..."
    return text


def strclass(cls):
    return f"{cls.__module__}.{cls.__qualname__}"


def _without_middle(text, first, last):
    """Only so many characters at the start and at the end, if it is worth
    it."""
    left_out = len(text) - first - last
    if left_out <= 12:
        return text
    return f"{text[:first]}[{left_out} chars]{text[len(text) - last:]}"


def _short(*values):
    """How these values are shown: what is the same in all of them at the start
    is shortened first."""
    texts = [safe_repr(x) for x in values]
    longest = max(len(x) for x in texts)
    if longest <= _MAX_LENGTH:
        return tuple(texts)
    same = 0
    shortest = min(len(x) for x in texts)
    while same < shortest and all(x[same] == texts[0][same] for x in texts):
        same += 1
    start = texts[0][:same]
    room = _MAX_LENGTH - (longest - same + 5 + 12)
    if room > 5:
        start = _without_middle(start, 5, room)
        return tuple(start + x[same:] for x in texts)
    start = _without_middle(start, 5, 5)
    return tuple(start + _without_middle(x[same:], 41, 5) for x in texts)


def _not_in_the_other(first, second):
    """What two lists that cannot be sorted or hashed have more often than the
    other one: (how often here, how often there, value)."""
    first, second = list(first), list(second)
    found = []
    while first:
        x = first[0]
        here = there = 0
        for i in range(len(first) - 1, -1, -1):
            if first[i] == x:
                here += 1
                del first[i]
        for i in range(len(second) - 1, -1, -1):
            if second[i] == x:
                there += 1
                del second[i]
        if here != there:
            found.append((here, there, x))
    while second:
        x = second[0]
        there = 0
        for i in range(len(second) - 1, -1, -1):
            if second[i] == x:
                there += 1
                del second[i]
        found.append((0, there, x))
    return found
