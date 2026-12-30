"""Where two texts, or two lists of anything, differ."""

from collections import namedtuple
from heapq import nlargest as _largest

__all__ = ["get_close_matches", "ndiff", "restore", "SequenceMatcher",
           "Differ", "IS_CHARACTER_JUNK", "IS_LINE_JUNK", "context_diff",
           "unified_diff", "diff_bytes", "HtmlDiff", "Match"]

Match = namedtuple("Match", "a b size")


class SequenceMatcher:
    """Finds the longest piece that both have, then the longest ones on both
    sides of it, and so on (the way of Ratcliff and Obershelp)."""

    def __init__(self, isjunk=None, a="", b="", autojunk=True):
        self.isjunk = isjunk
        self.a = self.b = None
        self.autojunk = autojunk
        self.set_seqs(a, b)

    def set_seqs(self, a, b):
        self.set_seq1(a)
        self.set_seq2(b)

    def set_seq1(self, a):
        if a is self.a:
            return
        self.a = a
        self.matching_blocks = self.opcodes = None

    def set_seq2(self, b):
        if b is self.b:
            return
        self.b = b
        self.matching_blocks = self.opcodes = None
        self.fullbcount = None
        # Where each item of b stands.
        places = {}
        for i, item in enumerate(b):
            if item in places:
                places[item].append(i)
            else:
                places[item] = [i]
        self.b2j = places
        self.bjunk = junk = set()
        if self.isjunk:
            for item in places:
                if self.isjunk(item):
                    junk.add(item)
            for item in junk:
                del places[item]
        # What is everywhere says nothing.
        self.bpopular = popular = set()
        n = len(b)
        if self.autojunk and n >= 200:
            for item, where in places.items():
                if len(where) > n // 100 + 1:
                    popular.add(item)
            for item in popular:
                del places[item]

    def find_longest_match(self, alo=0, ahi=None, blo=0, bhi=None):
        a, b, places, junk = self.a, self.b, self.b2j, self.bjunk
        if ahi is None:
            ahi = len(a)
        if bhi is None:
            bhi = len(b)
        i0, j0, size = alo, blo, 0
        # How long the piece is that ends at each place of b.
        ends = {}
        nowhere = []
        for i in range(alo, ahi):
            new = {}
            for j in places.get(a[i], nowhere):
                if j < blo:
                    continue
                if j >= bhi:
                    break
                k = ends.get(j - 1, 0) + 1
                new[j] = k
                if k > size:
                    i0, j0, size = i - k + 1, j - k + 1, k
            ends = new
        # First what is no junk, then junk beside it.
        for with_junk in (False, True):
            while i0 > alo and j0 > blo and a[i0 - 1] == b[j0 - 1] and \
                    (b[j0 - 1] in junk) == with_junk:
                i0, j0, size = i0 - 1, j0 - 1, size + 1
            while i0 + size < ahi and j0 + size < bhi and \
                    a[i0 + size] == b[j0 + size] and \
                    (b[j0 + size] in junk) == with_junk:
                size += 1
        return Match(i0, j0, size)

    def get_matching_blocks(self):
        if self.matching_blocks is not None:
            return self.matching_blocks
        la, lb = len(self.a), len(self.b)
        left = [(0, la, 0, lb)]
        found = []
        while left:
            alo, ahi, blo, bhi = left.pop()
            i, j, size = self.find_longest_match(alo, ahi, blo, bhi)
            if size:
                found.append((i, j, size))
                if alo < i and blo < j:
                    left.append((alo, i, blo, j))
                if i + size < ahi and j + size < bhi:
                    left.append((i + size, ahi, j + size, bhi))
        found.sort()
        # Pieces that touch each other are one.
        blocks = []
        i0 = j0 = size0 = 0
        for i, j, size in found:
            if i0 + size0 == i and j0 + size0 == j:
                size0 += size
            else:
                if size0:
                    blocks.append(Match(i0, j0, size0))
                i0, j0, size0 = i, j, size
        if size0:
            blocks.append(Match(i0, j0, size0))
        blocks.append(Match(la, lb, 0))
        self.matching_blocks = blocks
        return blocks

    def get_opcodes(self):
        if self.opcodes is not None:
            return self.opcodes
        i = j = 0
        self.opcodes = codes = []
        for a, b, size in self.get_matching_blocks():
            if i < a and j < b:
                codes.append(("replace", i, a, j, b))
            elif i < a:
                codes.append(("delete", i, a, j, b))
            elif j < b:
                codes.append(("insert", i, a, j, b))
            i, j = a + size, b + size
            if size:
                codes.append(("equal", a, i, b, j))
        return codes

    def get_grouped_opcodes(self, n=3):
        codes = self.get_opcodes()
        if not codes:
            codes = [("equal", 0, 1, 0, 1)]
        if codes[0][0] == "equal":
            tag, i1, i2, j1, j2 = codes[0]
            codes[0] = tag, max(i1, i2 - n), i2, max(j1, j2 - n), j2
        if codes[-1][0] == "equal":
            tag, i1, i2, j1, j2 = codes[-1]
            codes[-1] = tag, i1, min(i2, i1 + n), j1, min(j2, j1 + n)
        group = []
        for tag, i1, i2, j1, j2 in codes:
            if tag == "equal" and i2 - i1 > 2 * n:
                group.append((tag, i1, min(i2, i1 + n), j1, min(j2, j1 + n)))
                yield group
                group = []
                i1, j1 = max(i1, i2 - n), max(j1, j2 - n)
            group.append((tag, i1, i2, j1, j2))
        if group and not (len(group) == 1 and group[0][0] == "equal"):
            yield group

    def _share(self, same):
        both = len(self.a) + len(self.b)
        return 2.0 * same / both if both else 1.0

    def ratio(self):
        return self._share(sum([x[2] for x in self.get_matching_blocks()]))

    def quick_ratio(self):
        """At least as much as ratio()."""
        if self.fullbcount is None:
            self.fullbcount = {}
            for item in self.b:
                self.fullbcount[item] = self.fullbcount.get(item, 0) + 1
        left = {}
        same = 0
        for item in self.a:
            n = left.get(item)
            if n is None:
                n = self.fullbcount.get(item, 0)
            left[item] = n - 1
            if n > 0:
                same += 1
        return self._share(same)

    def real_quick_ratio(self):
        """At least as much as quick_ratio()."""
        return self._share(min(len(self.a), len(self.b)))

    def __class_getitem__(cls, item):
        from types import GenericAlias
        return GenericAlias(cls, item)


def get_close_matches(word, possibilities, n=3, cutoff=0.6):
    if not n > 0:
        raise ValueError(f"n must be > 0: {n!r}")
    if not 0.0 <= cutoff <= 1.0:
        raise ValueError(f"cutoff must be in [0.0, 1.0]: {cutoff!r}")
    found = []
    m = SequenceMatcher()
    m.set_seq2(word)
    for x in possibilities:
        m.set_seq1(x)
        if m.real_quick_ratio() >= cutoff and m.quick_ratio() >= cutoff and \
                m.ratio() >= cutoff:
            found.append((m.ratio(), x))
    return [x for share, x in _largest(n, found)]


# ---------------------------------------------------------------- line by line

def IS_LINE_JUNK(line, pat=None):
    if pat is None:
        return line.strip() in "#"
    return pat(line) is not None


def IS_CHARACTER_JUNK(ch, ws=" \t"):
    return ch in ws


class Differ:
    """Lines with "- " or "+ " before what only one of the two has, and
    lines with "? " that show the places in a line."""

    def __init__(self, linejunk=None, charjunk=None):
        self.linejunk = linejunk
        self.charjunk = charjunk

    def compare(self, a, b):
        m = SequenceMatcher(self.linejunk, a, b)
        for tag, i1, i2, j1, j2 in m.get_opcodes():
            if tag == "replace":
                yield from self._similar(a, i1, i2, b, j1, j2)
            elif tag == "equal":
                for i in range(i1, i2):
                    yield "  " + a[i]
            else:
                yield from self._other(a, i1, i2, b, j1, j2)

    def _other(self, a, i1, i2, b, j1, j2):
        """Lines that have nothing to do with each other, the shorter part
        first."""
        old = ["- " + a[i] for i in range(i1, i2)]
        new = ["+ " + b[j] for j in range(j1, j2)]
        yield from new + old if len(new) < len(old) else old + new

    def _similar(self, a, i1, i2, b, j1, j2):
        """Finds the lines that are most like each other, and goes on with
        what is between them."""
        if i1 == i2 or j1 == j2:
            yield from self._other(a, i1, i2, b, j1, j2)
            return
        m = SequenceMatcher(self.charjunk)
        best = 0.74
        pairs = []
        same = None
        for j in range(j1, j2):
            m.set_seq2(b[j])
            for i in range(i1, i2):
                if a[i] == b[j]:
                    # Such lines are junk.
                    if same is None:
                        same = i, j
                    continue
                m.set_seq1(a[i])
                if m.real_quick_ratio() < best or m.quick_ratio() < best:
                    continue
                share = m.ratio()
                if share > best:
                    best = share
                    pairs = [(i, j)]
                elif share == best and pairs and i > pairs[-1][0] and \
                        j > pairs[-1][1]:
                    pairs.append((i, j))
        if best < 0.75:
            if same is None:
                yield from self._other(a, i1, i2, b, j1, j2)
                return
            pairs = [same]
        for i, j in pairs:
            yield from self._similar(a, i1, i, b, j1, j)
            if a[i] == b[j]:
                yield "  " + a[i]
            else:
                yield from self._places(a[i], b[j])
            i1, j1 = i + 1, j + 1
        yield from self._similar(a, i1, i2, b, j1, j2)

    def _places(self, old, new):
        """Two similar lines, and where they differ."""
        above = below = ""
        for tag, i1, i2, j1, j2 in SequenceMatcher(self.charjunk, old,
                                                   new).get_opcodes():
            sign = {"equal": "  ", "replace": "^^"}.get(tag, "-+")
            above += sign[0] * (i2 - i1)
            below += sign[1] * (j2 - j1)
        yield "- " + old
        yield from self._signs(old, above)
        yield "+ " + new
        yield from self._signs(new, below)

    @staticmethod
    def _signs(line, signs):
        # Tabs stay, so that the signs stand below their letters.
        signs = "".join([c if sign == " " and c.isspace() else sign
                         for c, sign in zip(line, signs)]).rstrip()
        if signs:
            yield "? " + signs + "\n"


def ndiff(a, b, linejunk=None, charjunk=IS_CHARACTER_JUNK):
    return Differ(linejunk, charjunk).compare(a, b)


def restore(delta, which):
    try:
        sign = {1: "- ", 2: "+ "}[int(which)]
    except KeyError:
        raise ValueError("unknown delta choice (must be 1 or 2): "
                         f"{which!r}") from None
    for line in delta:
        if line[:2] in ("  ", sign):
            yield line[2:]


# ---------------------------------------------------------------- only what is around the differences

def _check(a, b, *others):
    for x in (a, b):
        if x and not isinstance(x[0], str):
            raise TypeError("lines to compare must be str, not "
                            f"{type(x[0]).__name__} ({x[0]!r})")
    for x in others:
        if not isinstance(x, str):
            raise TypeError(f"all arguments must be str, not: {x!r}")


def _after(name, date):
    return name + "\t" + date if date else name


def unified_diff(a, b, fromfile="", tofile="", fromfiledate="",
                 tofiledate="", n=3, lineterm="\n"):
    _check(a, b, fromfile, tofile, fromfiledate, tofiledate, lineterm)
    started = False
    for group in SequenceMatcher(None, a, b).get_grouped_opcodes(n):
        if not started:
            started = True
            yield "--- " + _after(fromfile, fromfiledate) + lineterm
            yield "+++ " + _after(tofile, tofiledate) + lineterm
        yield "@@ -" + _from_many(group[0][1], group[-1][2]) + " +" + \
            _from_many(group[0][3], group[-1][4]) + " @@" + lineterm
        for tag, i1, i2, j1, j2 in group:
            if tag == "equal":
                for line in a[i1:i2]:
                    yield " " + line
                continue
            if tag != "insert":
                for line in a[i1:i2]:
                    yield "-" + line
            if tag != "delete":
                for line in b[j1:j2]:
                    yield "+" + line


def _from_many(start, end):
    if end - start == 1:
        return str(start + 1)
    return f"{start + (end > start)},{end - start}"


def _from_to(start, end):
    first = start + (end > start)
    if end - start <= 1:
        return str(first)
    return f"{first},{end}"


def context_diff(a, b, fromfile="", tofile="", fromfiledate="",
                 tofiledate="", n=3, lineterm="\n"):
    _check(a, b, fromfile, tofile, fromfiledate, tofiledate, lineterm)
    signs = {"insert": "+ ", "delete": "- ", "replace": "! ", "equal": "  "}
    started = False
    for group in SequenceMatcher(None, a, b).get_grouped_opcodes(n):
        if not started:
            started = True
            yield "*** " + _after(fromfile, fromfiledate) + lineterm
            yield "--- " + _after(tofile, tofiledate) + lineterm
        yield "***************" + lineterm
        tags = [x[0] for x in group]
        yield "*** " + _from_to(group[0][1], group[-1][2]) + " ****" + \
            lineterm
        if "replace" in tags or "delete" in tags:
            for tag, i1, i2, j1, j2 in group:
                if tag != "insert":
                    for line in a[i1:i2]:
                        yield signs[tag] + line
        yield "--- " + _from_to(group[0][3], group[-1][4]) + " ----" + \
            lineterm
        if "replace" in tags or "insert" in tags:
            for tag, i1, i2, j1, j2 in group:
                if tag != "delete":
                    for line in b[j1:j2]:
                        yield signs[tag] + line


def diff_bytes(dfunc, a, b, fromfile=b"", tofile=b"", fromfiledate=b"",
               tofiledate=b"", n=3, lineterm=b"\n"):
    def text(x):
        try:
            return x.decode("ascii", "surrogateescape")
        except AttributeError as e:
            raise TypeError("all arguments must be bytes, not "
                            f"{type(x).__name__} ({x!r})") from e
    for line in dfunc(list(map(text, a)), list(map(text, b)), text(fromfile),
                      text(tofile), text(fromfiledate), text(tofiledate), n,
                      text(lineterm)):
        yield line.encode("ascii", "surrogateescape")


# ---------------------------------------------------------------- as a page

class HtmlDiff:
    """The two beside each other, as a table of HTML."""

    def __init__(self, tabsize=8, wrapcolumn=None, linejunk=None,
                 charjunk=IS_CHARACTER_JUNK):
        self._tabs = tabsize
        self._wrap = wrapcolumn
        self._linejunk = linejunk
        self._charjunk = charjunk

    def make_file(self, fromlines, tolines, fromdesc="", todesc="",
                  context=False, numlines=5, *, charset="utf-8"):
        page = "\n".join([
            "<!DOCTYPE html>", "<html>", "<head>",
            f'<meta charset="{charset}">', "<title></title>",
            "<style>", ":root {color-scheme: light dark}",
            "table.diff {font-family: monospace; border-collapse: collapse;"
            " border: medium}",
            "table.diff td {padding: 0 0.4em; vertical-align: top;"
            " white-space: pre-wrap}",
            "table.diff th {text-align: left; padding: 0.4em}",
            ".diff_header {text-align: right; color: gray}",
            ".diff_add {background: light-dark(#aaffaa, #1c5a1c)}",
            ".diff_chg {background: light-dark(#ffff77, #665c00)}",
            ".diff_sub {background: light-dark(#ffaaaa, #7a2323)}",
            "</style>", "</head>", "<body>",
            self.make_table(fromlines, tolines, fromdesc, todesc, context,
                            numlines), "</body>", "</html>", ""])
        return page.encode(charset, "xmlcharrefreplace").decode(charset)

    def make_table(self, fromlines, tolines, fromdesc="", todesc="",
                   context=False, numlines=5):
        old = [self._line(x) for x in fromlines]
        new = [self._line(x) for x in tolines]
        m = SequenceMatcher(self._linejunk, old, new)
        groups = m.get_grouped_opcodes(numlines) if context else \
            [m.get_opcodes()]
        rows = []
        for group in groups:
            body = []
            for tag, i1, i2, j1, j2 in group:
                for k in range(max(i2 - i1, j2 - j1)):
                    i = i1 + k if i1 + k < i2 else None
                    j = j1 + k if j1 + k < j2 else None
                    left = "" if i is None else old[i]
                    right = "" if j is None else new[j]
                    if tag == "equal":
                        left, right = self._safe(left), self._safe(right)
                    else:
                        left, right = self._marked(left, right, i, j)
                    body.append(self._cells(i, left) + self._cells(j, right))
            rows.append("<tbody>\n" + "\n".join(
                [f"<tr>{x}</tr>" for x in body]) + "\n</tbody>")
        head = ""
        if fromdesc or todesc:
            head = "<thead><tr>" + "".join(
                [f'<th colspan="2" class="diff_header">{x}</th>'
                 for x in (fromdesc, todesc)]) + "</tr></thead>\n"
        return '<table class="diff">\n' + head + "\n".join(rows) + \
            "\n</table>"

    def _line(self, line):
        return line.rstrip("\n").expandtabs(self._tabs)

    @staticmethod
    def _safe(text):
        return text.replace("&", "&amp;").replace(">", "&gt;") \
            .replace("<", "&lt;")

    @staticmethod
    def _cells(i, text):
        number = "" if i is None else i + 1
        return f'<td class="diff_header">{number}</td><td>{text}</td>'

    def _marked(self, old, new, i, j):
        def mark(kind, text):
            text = self._safe(text)
            return f'<span class="diff_{kind}">{text}</span>' if text else ""
        if i is None or j is None:
            return mark("sub", old), mark("add", new)
        m = SequenceMatcher(self._charjunk, old, new)
        if m.ratio() < 0.5:
            return mark("sub", old), mark("add", new)
        left = right = ""
        for tag, i1, i2, j1, j2 in m.get_opcodes():
            if tag == "equal":
                left += self._safe(old[i1:i2])
                right += self._safe(new[j1:j2])
            elif tag == "replace":
                left += mark("chg", old[i1:i2])
                right += mark("chg", new[j1:j2])
            else:
                left += mark("sub", old[i1:i2])
                right += mark("add", new[j1:j2])
        return left, right
