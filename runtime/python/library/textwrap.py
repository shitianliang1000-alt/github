"""Texts in lines of a certain width."""

__all__ = ["TextWrapper", "wrap", "fill", "dedent", "indent", "shorten"]

_SPACES = "\t\n\x0b\x0c\r "


def _is_letter(c):
    return (c.isalnum() or c == "_") and not c.isdecimal()


def _is_word(c):
    return c.isalnum() or c == "_"


# Characters that can stand before a dash between two words.
def _in_word(c):
    return _is_word(c) or c in "!\"'&.,?"


# Where a run of two or more hyphens ends that stands between two words, or 0.
def _dash_end(text, i):
    n = len(text)
    j = i
    while j < n and text[j] == "-":
        j += 1
    if j - i >= 2 and j < n and _is_word(text[j]) and i > 0 \
            and _in_word(text[i - 1]):
        return j
    return 0


# Whether a word can be parted after the hyphen at j: "well-known", but not
# "-x", "a-b" or "1-2".
def _parts_at(text, j):
    before = (j >= 2 and _is_letter(text[j - 1]) and _is_letter(text[j - 2])
              or j >= 3 and _is_letter(text[j - 3]) and text[j - 2] == "-"
              and _in_word(text[j - 1]))
    if not before:
        return False
    after = text[j + 1:j + 4]
    if len(after) < 2 or not _is_letter(after[0]):
        return False
    return _is_letter(after[1]) or (len(after) == 3 and after[1] == "-"
                                    and _is_letter(after[2]))


# Words, the spaces between them, and dashes: lines can end between any two.
def _chunks(text, hyphens):
    found = []
    i = 0
    n = len(text)
    while i < n:
        j = i
        if text[i] in _SPACES:
            while j < n and text[j] in _SPACES:
                j += 1
        elif not hyphens:
            while j < n and text[j] not in _SPACES:
                j += 1
        else:
            j = text[i] == "-" and _dash_end(text, i)
            if not j:
                j = i + 1
                while j < n and text[j] not in _SPACES:
                    if text[j] == "-":
                        if _parts_at(text, j):
                            j += 1
                            break
                        if _dash_end(text, j):
                            break
                    j += 1
        found.append(text[i:j])
        i = j
    return found


class TextWrapper:
    """Wraps texts; each argument is an attribute that can be changed."""

    def __init__(self, width=70, initial_indent="", subsequent_indent="",
                 expand_tabs=True, replace_whitespace=True,
                 fix_sentence_endings=False, break_long_words=True,
                 drop_whitespace=True, break_on_hyphens=True, tabsize=8, *,
                 max_lines=None, placeholder=" [...]"):
        self.width = width
        self.initial_indent = initial_indent
        self.subsequent_indent = subsequent_indent
        self.expand_tabs = expand_tabs
        self.replace_whitespace = replace_whitespace
        self.fix_sentence_endings = fix_sentence_endings
        self.break_long_words = break_long_words
        self.drop_whitespace = drop_whitespace
        self.break_on_hyphens = break_on_hyphens
        self.tabsize = tabsize
        self.max_lines = max_lines
        self.placeholder = placeholder

    def _munge_whitespace(self, text):
        if self.expand_tabs:
            text = text.expandtabs(self.tabsize)
        if self.replace_whitespace:
            text = text.translate({ord(c): " " for c in _SPACES})
        return text

    def _split(self, text):
        return _chunks(text, self.break_on_hyphens is True)

    # Two spaces after the end of a sentence: a small letter, one of .!? and
    # perhaps a quotation mark.
    def _fix_sentence_endings(self, chunks):
        for i in range(len(chunks) - 1):
            word = chunks[i]
            if chunks[i + 1] != " ":
                continue
            if word[-1] in "\"'":
                word = word[:-1]
            if word[-1:] in (".", "!", "?") and word[-2:-1] in \
                    "abcdefghijklmnopqrstuvwxyz" and len(word) > 1:
                chunks[i + 1] = "  "

    def _wrap_chunks(self, chunks):
        if self.width <= 0:
            raise ValueError(f"invalid width {self.width!r} (must be > 0)")
        if self.max_lines is not None:
            indent = (self.subsequent_indent if self.max_lines > 1
                      else self.initial_indent)
            if len(indent) + len(self.placeholder.lstrip()) > self.width:
                raise ValueError("placeholder too large for max width")
        lines = []
        at = 0
        chunks = list(chunks)
        n = len(chunks)
        while at < n:
            indent = self.subsequent_indent if lines else self.initial_indent
            room = self.width - len(indent)
            if self.drop_whitespace and lines and chunks[at].strip() == "":
                at += 1
            line = []
            size = 0
            while at < n and size + len(chunks[at]) <= room:
                line.append(chunks[at])
                size += len(chunks[at])
                at += 1
            if at < n and len(chunks[at]) > room:
                # A word that no line has room for.
                end = max(room, 1) - size
                if self.break_long_words and end > 0:
                    word = chunks[at]
                    if self.break_on_hyphens and len(word) > end:
                        hyphen = word.rfind("-", 0, end)
                        if hyphen > 0 and any(c != "-"
                                              for c in word[:hyphen]):
                            end = hyphen + 1
                    line.append(word[:end])
                    chunks[at] = word[end:]
                    if not chunks[at]:
                        at += 1
                elif not line:
                    line.append(chunks[at])
                    at += 1
                size = sum(map(len, line))
            if self.drop_whitespace and line and line[-1].strip() == "":
                size -= len(line.pop())
            if not line:
                continue
            rest = chunks[at:at + 2]
            if (self.max_lines is None or len(lines) + 1 < self.max_lines
                    or (at >= n or self.drop_whitespace and at == n - 1
                        and not rest[0].strip()) and size <= room):
                lines.append(indent + "".join(line))
                continue
            # The last line that there may be, and there is more.
            while line:
                if line[-1].strip() and size + len(self.placeholder) <= room:
                    lines.append(indent + "".join(line) + self.placeholder)
                    break
                size -= len(line.pop())
            else:
                if lines:
                    before = lines[-1].rstrip()
                    if len(before) + len(self.placeholder) <= self.width:
                        lines[-1] = before + self.placeholder
                        break
                lines.append(indent + self.placeholder.lstrip())
            break
        return lines

    def _split_chunks(self, text):
        return self._split(self._munge_whitespace(text))

    def wrap(self, text):
        chunks = self._split_chunks(text)
        if self.fix_sentence_endings:
            self._fix_sentence_endings(chunks)
        return self._wrap_chunks(chunks)

    def fill(self, text):
        return "\n".join(self.wrap(text))


def wrap(text, width=70, **kwargs):
    return TextWrapper(width=width, **kwargs).wrap(text)


def fill(text, width=70, **kwargs):
    return TextWrapper(width=width, **kwargs).fill(text)


def shorten(text, width, **kwargs):
    wrapper = TextWrapper(width=width, max_lines=1, **kwargs)
    return wrapper.fill(" ".join(text.strip().split()))


def dedent(text):
    try:
        lines = text.split("\n")
    except (AttributeError, TypeError):
        raise TypeError("expected string or bytes-like object, got "
                        f"{type(text).__name__!r}") from None
    margin = None
    for i, line in enumerate(lines):
        start = line.lstrip(" \t")
        if not start.strip(" \t\n\r\x0b\x0c") and not line.strip(" \t"):
            lines[i] = ""
            continue
        here = line[:len(line) - len(start)]
        if margin is None:
            margin = here
        else:
            k = 0
            while k < len(margin) and k < len(here) and margin[k] == here[k]:
                k += 1
            margin = margin[:k]
    if margin:
        lines = [line[len(margin):] for line in lines]
    return "\n".join(lines)


def indent(text, prefix, predicate=None):
    lines = []
    for line in text.splitlines(True):
        if line.strip() if predicate is None else predicate(line):
            lines.append(prefix)
        lines.append(line)
    return "".join(lines)
