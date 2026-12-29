"""Time zones by their names, such as Asia/Tokyo, from the files that the
system has about them (https://www.rfc-editor.org/rfc/rfc9636)."""

import os
from bisect import bisect_right as _place
from datetime import datetime, timedelta, timezone, tzinfo

__all__ = ["ZoneInfo", "reset_tzpath", "available_timezones", "TZPATH",
           "ZoneInfoNotFoundError", "InvalidTZPathWarning"]

_DAY = timedelta(1)
_FIRST = datetime(1970, 1, 1).toordinal()


class ZoneInfoNotFoundError(KeyError):
    pass


class InvalidTZPathWarning(RuntimeWarning):
    pass


def _usual_path():
    given = os.environ.get("PYTHONTZPATH")
    if given is not None:
        return tuple(x for x in given.split(os.pathsep) if os.path.isabs(x))
    if os.name == "nt":
        return ()
    return ("/usr/share/zoneinfo", "/usr/lib/zoneinfo",
            "/usr/share/lib/zoneinfo", "/etc/zoneinfo")


TZPATH = _usual_path()


def reset_tzpath(to=None):
    global TZPATH
    if to is None:
        TZPATH = _usual_path()
        return
    if isinstance(to, (str, bytes)):
        raise TypeError("tzpath must be a list or tuple, not " +
                        f"{type(to)}: {to!r}")
    for x in to:
        if not os.path.isabs(x):
            raise ValueError("tzpaths should be absolute, found the "
                             f"following relative paths:\n    {x}")
    TZPATH = tuple(to)


def _check_key(key):
    if os.path.isabs(key):
        raise ValueError("ZoneInfo keys may not be absolute paths, got: " +
                         key)
    new = os.path.normpath(key)
    if len(new) != len(key):
        raise ValueError("ZoneInfo keys must be normalized relative paths, "
                         "got: " + key)
    if os.path.normpath(os.path.join("_", new)) == new or \
            new.startswith(".."):
        raise ValueError("ZoneInfo keys must refer to subdirectories of "
                         "TZPATH, got: " + key)


def _read(key):
    _check_key(key)
    for folder in TZPATH:
        try:
            with open(os.path.join(folder, key), "rb") as f:
                return f.read()
        except (OSError, ValueError):
            pass
    raise ZoneInfoNotFoundError(f"No time zone found with key {key}")


def available_timezones():
    found = set()
    for folder in TZPATH:
        for place, folders, files in os.walk(folder):
            if place == folder:
                for x in ("right", "posix"):
                    if x in folders:
                        folders.remove(x)
            for name in files:
                path = os.path.join(place, name)
                try:
                    with open(path, "rb") as f:
                        if f.read(4) != b"TZif":
                            continue
                except OSError:
                    continue
                key = path[len(folder):].strip("/")
                if key != "posixrules":
                    found.add(key)
    return found


class _Kind:
    """One of the times that a zone has had."""

    __slots__ = ("offset", "dst", "name")

    def __init__(self, seconds, dst, name):
        self.offset = timedelta(seconds=seconds)
        self.dst = timedelta(seconds=dst)
        self.name = name


# ---------------------------------------------------------------- the rule for later years

class _Rule:
    """EST5EDT,M3.2.0,M11.1.0: summer time from the second Sunday of March
    to the first of November, always at 2 o'clock."""

    def __init__(self, text):
        self.text = text
        self.at = 0
        name = self._name()
        self.standard = _Kind(-self._offset(), 0, name)
        self.summer = None
        if self.at == len(text):
            return
        name = self._name()
        seconds = self.standard.offset // timedelta(seconds=1) + 3600
        if text[self.at:self.at + 1] not in ("", ","):
            seconds = -self._offset()
        self.summer = _Kind(seconds, seconds - self.standard.offset //
                            timedelta(seconds=1), name)
        self.start = self._day()
        self.end = self._day()

    def _wrong(self):
        raise ValueError(f"malformed POSIX TZ string: {self.text!r}")

    def _name(self):
        text = self.text
        i = self.at
        if text[i:i + 1] == "<":
            j = text.find(">", i)
            if j < 0:
                self._wrong()
            self.at = j + 1
            return text[i + 1:j]
        j = i
        while j < len(text) and text[j].isalpha():
            j += 1
        if j - i < 3:
            self._wrong()
        self.at = j
        return text[i:j]

    def _number(self):
        i = self.at
        while self.text[self.at:self.at + 1].isdecimal():
            self.at += 1
        if self.at == i:
            self._wrong()
        return int(self.text[i:self.at])

    def _offset(self):
        """Hours, with minutes and seconds if they are there."""
        sign = 1
        if self.text[self.at:self.at + 1] in ("+", "-"):
            if self.text[self.at] == "-":
                sign = -1
            self.at += 1
        seconds = self._number() * 3600
        for size in (60, 1):
            if self.text[self.at:self.at + 1] == ":":
                self.at += 1
                seconds += self._number() * size
        return sign * seconds

    def _day(self):
        if self.text[self.at:self.at + 1] != ",":
            self._wrong()
        self.at += 1
        kind = self.text[self.at:self.at + 1]
        day = [kind if kind in ("M", "J") else ""]
        if kind in ("M", "J"):
            self.at += 1
        day.append(self._number())
        if kind == "M":
            for i in range(2):
                if self.text[self.at:self.at + 1] != ".":
                    self._wrong()
                self.at += 1
                day.append(self._number())
        seconds = 7200
        if self.text[self.at:self.at + 1] == "/":
            self.at += 1
            seconds = self._offset()
        day.append(seconds)
        return day

    @staticmethod
    def _when(day, year):
        """The seconds since 1970 on the clock there."""
        seconds = day[-1]
        if day[0] == "M":
            month, week, weekday = day[1:4]
            first = datetime(year, month, 1).toordinal()
            n = first + (weekday - first % 7) % 7 + 7 * (week - 1)
            following = datetime(year + month // 12, month % 12 + 1,
                                 1).toordinal() if year < 9999 or \
                month < 12 else first + 31
            while n >= following:
                n -= 7
        else:
            n = datetime(year, 1, 1).toordinal() + day[1]
            if day[0] == "J":
                leap = year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
                if not (leap and day[1] >= 60):
                    n -= 1
        return (n - _FIRST) * 86400 + seconds

    def _change(self):
        return self.summer.offset // timedelta(seconds=1) - \
            self.standard.offset // timedelta(seconds=1)

    def at_clock(self, seconds, year, fold):
        """For seconds since 1970 on the clock there."""
        if self.summer is None:
            return self.standard
        start = self._when(self.start, year)
        end = self._when(self.end, year)
        change = self._change()
        # The clock is put on at the start, and back at the end.
        if (change > 0) == bool(fold):
            end -= change
        else:
            start += change
        if start < end:
            summer = start <= seconds < end
        else:
            summer = not end <= seconds < start
        return self.summer if summer else self.standard

    def at_utc(self, seconds, year):
        """For seconds since 1970; also whether it is the second time that
        clocks there show this."""
        if self.summer is None:
            return self.standard, 0
        standard = self.standard.offset // timedelta(seconds=1)
        change = self._change()
        start = self._when(self.start, year) - standard
        end = self._when(self.end, year) - standard - change
        if start < end:
            summer = start <= seconds < end
        else:
            summer = not end <= seconds < start
        if change > 0:
            fold = end <= seconds < end + change
        else:
            fold = start <= seconds < start - change
        return self.summer if summer else self.standard, int(fold)


# ---------------------------------------------------------------- a zone

class _Zone:
    """What a file says."""

    def __init__(self, data):
        if data[:4] != b"TZif":
            raise ValueError("Invalid TZif file: magic not found")
        at, counts = self._head(data, 0)
        size = 4
        if data[4] >= 50:
            # The second part has times of 8 bytes.
            at += self._length(counts, 4)
            at, counts = self._head(data, at)
            size = 8
        many, kinds, letters = counts[3], counts[4], counts[5]
        self.times = [int.from_bytes(data[i:i + size], "big", signed=True)
                      for i in range(at, at + many * size, size)]
        at += many * size
        which = list(data[at:at + many])
        at += many
        raw = []
        names = data[at + 6 * kinds:at + 6 * kinds + letters]
        for i in range(at, at + 6 * kinds, 6):
            start = data[i + 5]
            raw.append((int.from_bytes(data[i:i + 4], "big", signed=True),
                        data[i + 4],
                        names[start:names.index(b"\0", start)].decode()))
        saved = self._saved(raw, which)
        self.kinds = [_Kind(raw[i][0], saved[i], raw[i][2])
                      for i in range(kinds)]
        at += self._length(counts, size) - many * (size + 1)
        rule = b""
        if size == 8:
            rule = data[at + 1:data.index(b"\n", at + 1)]
        self.which = [self.kinds[i] for i in which]
        self.first = None
        for i in range(kinds):
            if not raw[i][1]:
                self.first = self.kinds[i]
                break
        if self.first is None and kinds:
            self.first = self.kinds[0]
        self.rule = None
        self.last = self.which[-1] if which else self.first
        if rule:
            self.rule = _Rule(rule.decode())
            if self.rule.summer is None:
                self.last = self.rule.standard
                self.rule = None
        self.fixed = not self.times and self.rule is None
        if self.fixed and rule == b"":
            self.last = self.first
        # When the clock shows what: the later one for times that it shows
        # twice or not at all, and the earlier one for the second of them.
        before = self.first.offset // timedelta(seconds=1)
        late = []
        early = []
        for i in range(many):
            after = raw[which[i]][0]
            late.append(self.times[i] + max(before, after))
            early.append(self.times[i] + min(before, after))
            before = after
        self.clock = late, early

    @staticmethod
    def _head(data, at):
        counts = [int.from_bytes(data[i:i + 4], "big")
                  for i in range(at + 20, at + 44, 4)]
        return at + 44, counts

    @staticmethod
    def _length(counts, size):
        utc, standard, leap, many, kinds, letters = counts
        return many * (size + 1) + kinds * 6 + letters + \
            leap * (size + 4) + standard + utc

    @staticmethod
    def _saved(raw, which):
        """By how much summer times differ from the usual time."""
        found = {}
        for i in range(1, len(which)):
            x = which[i]
            if not raw[x][1] or found.get(x):
                continue
            other = which[i - 1]
            saved = 0
            if not raw[other][1]:
                saved = raw[x][0] - raw[other][0]
            if not saved and i + 1 < len(which):
                other = which[i + 1]
                if raw[other][1]:
                    continue
                saved = raw[x][0] - raw[other][0]
            if saved:
                found[x] = saved
        return [found.get(i, 3600) if raw[i][1] else 0
                for i in range(len(raw))]


_known = {}


class ZoneInfo(tzinfo):
    def __new__(cls, key):
        found = _known.get((cls, key))
        if found is None:
            found = cls._made(key, _read(key))
            _known[cls, key] = found
        return found

    @classmethod
    def _made(cls, key, data):
        new = tzinfo.__new__(cls)
        new._zone = _Zone(data)
        new._key = key
        new._from_file = False
        return new

    @classmethod
    def no_cache(cls, key):
        return cls._made(key, _read(key))

    @classmethod
    def from_file(cls, file_obj, /, key=None):
        new = cls._made(key, file_obj.read())
        new._from_file = True
        return new

    @classmethod
    def clear_cache(cls, *, only_keys=None):
        for x in list(_known):
            if x[0] is cls and (only_keys is None or x[1] in only_keys):
                del _known[x]

    @property
    def key(self):
        return self._key

    def _find(self, dt):
        zone = self._zone
        if dt is None:
            return zone.last if zone.fixed else None
        seconds = (dt.toordinal() - _FIRST) * 86400 + dt.hour * 3600 + \
            dt.minute * 60 + dt.second
        times = zone.clock[dt.fold]
        i = _place(times, seconds)
        if i >= len(times):
            if zone.rule is not None:
                return zone.rule.at_clock(seconds, dt.year, dt.fold)
            return zone.last
        if i == 0:
            return zone.first
        return zone.which[i - 1]

    def utcoffset(self, dt, /):
        found = self._find(dt)
        return found and found.offset

    def dst(self, dt, /):
        found = self._find(dt)
        return found and found.dst

    def tzname(self, dt, /):
        found = self._find(dt)
        return found and found.name

    def fromutc(self, dt, /):
        if not isinstance(dt, datetime):
            raise TypeError("fromutc: argument must be a datetime")
        if dt.tzinfo is not self:
            raise ValueError("fromutc: dt.tzinfo is not self")
        zone = self._zone
        seconds = (dt.toordinal() - _FIRST) * 86400 + dt.hour * 3600 + \
            dt.minute * 60 + dt.second
        times = zone.times
        i = _place(times, seconds)
        fold = 0
        if times and i >= len(times) and zone.rule is not None or \
                not times and zone.rule is not None:
            kind, fold = zone.rule.at_utc(seconds, dt.year)
        elif not times:
            kind = zone.last
        elif i == 0:
            kind = zone.first
        else:
            kind = zone.which[i - 1]
            before = zone.which[i - 2] if i > 1 else zone.first
            if i == len(times):
                kind = zone.last if zone.rule is None else kind
            back = (before.offset - kind.offset) // timedelta(seconds=1)
            fold = int(back > seconds - times[i - 1])
        result = dt + kind.offset
        return result.replace(fold=1) if fold else result

    def __str__(self):
        if self._key is not None:
            return str(self._key)
        return repr(self)

    def __repr__(self):
        name = f"{type(self).__module__}.{type(self).__qualname__}"
        if self._key is not None:
            return f"{name}(key={self._key!r})"
        return f"{name}.from_file({self._zone!r})"
