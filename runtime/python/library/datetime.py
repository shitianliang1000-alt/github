"""Dates, times of day, and the time between them."""

import time as _time

__all__ = ("date", "datetime", "time", "timedelta", "timezone", "tzinfo",
           "MINYEAR", "MAXYEAR", "UTC")

MINYEAR = 1
MAXYEAR = 9999

_SECOND = 1000000
_DAY = 86400 * _SECOND
_LONGEST = 999999999
_BEFORE = (0, 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334)
_DAYS = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
_MONTHS = ("", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep",
           "Oct", "Nov", "Dec")


# ---------------------------------------------------------------- days

def _is_leap(year):
    return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)


def _days_in_month(year, month):
    if month == 2:
        return 29 if _is_leap(year) else 28
    return 30 if month in (4, 6, 9, 11) else 31


# The number of a day, counted from 1 January of the year 1, which is 1.
def _number(year, month, day):
    y = year - 1
    n = y * 365 + y // 4 - y // 100 + y // 400 + _BEFORE[month] + day
    return n + 1 if month > 2 and _is_leap(year) else n


def _from_number(n):
    # From 1 March of the year 0 on, the leap day is the last one of a year.
    n += 305
    era, n = divmod(n, 146097)
    y = (n - n // 1460 + n // 36524 - n // 146096) // 365
    n -= 365 * y + y // 4 - y // 100
    m = (5 * n + 2) // 153
    day = n - (153 * m + 2) // 5 + 1
    month = m + 3 if m < 10 else m - 9
    return y + 400 * era + (month <= 2), month, day


def _first_monday(year):
    n = _number(year, 1, 1)
    weekday = (n + 6) % 7
    return n - weekday + (7 if weekday > 3 else 0)


def _from_week(year, week, day):
    if not MINYEAR <= year <= MAXYEAR:
        raise ValueError(f"year must be in {MINYEAR}..{MAXYEAR}, not {year}")
    if not 0 < week < 53:
        last = (_first_monday(year + 1) - _first_monday(year)) // 7
        if not 0 < week <= last:
            raise ValueError(f"Invalid week: {week}")
    if not 0 < day < 8:
        raise ValueError(f"Invalid weekday: {day} (range is [1, 7])")
    return _from_number(_first_monday(year) + (week - 1) * 7 + day - 1)


def _whole(x):
    if type(x) is not int:
        # The error of every function that needs a whole number.
        range(x)
        x = x.__index__()
    return x


def _check_date(year, month, day):
    if not MINYEAR <= year <= MAXYEAR:
        raise ValueError(f"year {year} is out of range")
    if not 1 <= month <= 12:
        raise ValueError("month must be in 1..12")
    if not 1 <= day <= _days_in_month(year, month):
        raise ValueError("day is out of range for month")


def _check_time(hour, minute, second, microsecond, fold):
    if not 0 <= hour <= 23:
        raise ValueError("hour must be in 0..23")
    if not 0 <= minute <= 59:
        raise ValueError("minute must be in 0..59")
    if not 0 <= second <= 59:
        raise ValueError("second must be in 0..59")
    if not 0 <= microsecond <= 999999:
        raise ValueError("microsecond must be in 0..999999")
    if fold not in (0, 1):
        raise ValueError("fold must be either 0 or 1")


def _check_zone(tz):
    if tz is not None and not isinstance(tz, tzinfo):
        raise TypeError("tzinfo argument must be None or of a tzinfo "
                        f"subclass, not type '{type(tz).__name__}'")


# ---------------------------------------------------------------- texts

# +09:00, with seconds only when there are any.
def _offset_text(offset, colon=":"):
    if offset is None:
        return ""
    us = offset._us
    sign = "+"
    if us < 0:
        sign = "-"
        us = -us
    seconds, us = divmod(us, _SECOND)
    minutes, seconds = divmod(seconds, 60)
    text = f"{sign}{minutes // 60:02d}{colon}{minutes % 60:02d}"
    if seconds or us:
        text += f"{colon}{seconds:02d}"
        if us:
            text += f".{us:06d}"
    return text


def _time_text(hour, minute, second, us, timespec):
    if timespec == "auto":
        timespec = "microseconds" if us else "seconds"
    if timespec == "hours":
        return f"{hour:02d}"
    if timespec == "minutes":
        return f"{hour:02d}:{minute:02d}"
    text = f"{hour:02d}:{minute:02d}:{second:02d}"
    if timespec == "seconds":
        return text
    if timespec == "milliseconds":
        return f"{text}.{us // 1000:03d}"
    if timespec == "microseconds":
        return f"{text}.{us:06d}"
    raise ValueError("Unknown timespec value")


# strftime: what the module time does not know is put in here.
def _formatted(x, format, parts, us):
    done = []
    i = 0
    n = len(format)
    while i < n:
        j = format.find("%", i)
        if j < 0 or j + 1 == n:
            done.append(format[i:])
            break
        done.append(format[i:j])
        c = format[j + 1]
        i = j + 2
        if c == "f":
            done.append(f"{us:06d}")
        elif c == "z":
            done.append(_offset_text(x.utcoffset(), "")
                        if hasattr(x, "utcoffset") else "")
        elif c == ":" and format[i:i + 1] == "z":
            i += 1
            done.append(_offset_text(x.utcoffset())
                        if hasattr(x, "utcoffset") else "")
        elif c == "Z":
            name = x.tzname() if hasattr(x, "tzname") else None
            done.append((name or "").replace("%", "%%"))
        else:
            done.append("%" + c)
    return _time.strftime("".join(done), parts)


def _digits(text):
    if not text.isdigit() or not text.isascii():
        raise ValueError("not a number")
    return int(text)


# How many characters of an ISO text belong to the date.
def _date_length(s):
    if s[4:5] == "-":
        if s[5:6] == "W":
            if s[8:9] == "-" and not s[10:11].isdigit():
                return 10
            return 8
        return 10
    if s[4:5] == "W":
        i = 7
        while s[i:i + 1].isdigit():
            i += 1
        if i < 9:
            return i
        return 7 if i % 2 == 0 else 8
    return 8


# 2024-02-29, 20240229, 2024-W09-4, 2024W094, 2024-W09
def _read_date(s):
    year = _digits(s[:4])
    dash = s[4:5] == "-"
    i = 5 if dash else 4
    if s[i:i + 1] == "W":
        week = _digits(s[i + 1:i + 3])
        rest = s[i + 3:]
        if dash and rest:
            if rest[0] != "-" or len(rest) != 2:
                raise ValueError("not a day")
            rest = rest[1:]
        if len(rest) > 1:
            raise ValueError("not a day")
        return _from_week(year, week, _digits(rest) if rest else 1)
    if len(s) != (10 if dash else 8) or dash and s[7] != "-":
        raise ValueError("not a date")
    return year, _digits(s[i:i + 2]), _digits(s[-2:])


# 13, 13:05, 1305, 13:05:09, 13:05:09.123456: four numbers.
def _read_clock(s):
    found = [0, 0, 0, 0]
    colon = s[2:3] == ":"
    i = 0
    for n in range(3):
        if len(s) - i < 2:
            raise ValueError("not a time")
        found[n] = _digits(s[i:i + 2])
        i += 2
        if i == len(s) or n == 2 or s[i] in ".,":
            break
        if colon:
            if s[i] != ":":
                raise ValueError("not a time")
            i += 1
    if i < len(s):
        if s[i] not in ".,":
            raise ValueError("not a time")
        found[3] = _digits(s[i + 1:i + 7].ljust(6, "0"))
        if len(s) > i + 7:
            _digits(s[i + 7:])
        if len(s) == i + 1:
            raise ValueError("no digits")
    return found


# Such a time, perhaps with a zone after it.
def _read_time(s):
    at = len(s)
    for sign in "-+Z":
        i = s.find(sign)
        if 0 <= i < at:
            at = i
    parts = _read_clock(s[:at].removesuffix(" ") if at < len(s) else s)
    zone = s[at:]
    tz = None
    if zone == "Z":
        tz = timezone.utc
    elif zone:
        if len(zone) in (2, 4) or zone[0] == "Z":
            raise ValueError("not a zone")
        hour, minute, second, us = _read_clock(zone[1:])
        us += (hour * 3600 + minute * 60 + second) * _SECOND
        tz = timezone(_delta(-us if zone[0] == "-" else us))
    return parts, tz


def _wrong_text(s):
    return ValueError(f"Invalid isoformat string: {s!r}")


# ---------------------------------------------------------------- timedelta

# a / b, rounded to the nearest whole number, a half to the even one.
def _divided(a, b):
    q, r = divmod(a, b)
    r *= 2
    if (r > b if b > 0 else r < b) or r == b and q % 2 == 1:
        q += 1
    return q


def _delta(us):
    return _set_delta(object.__new__(timedelta), us)


def _set_delta(x, us):
    days = us // _DAY
    if not -_LONGEST <= days <= _LONGEST:
        raise OverflowError(f"days={days}; must have magnitude <= "
                            f"{_LONGEST}")
    x._us = us
    return x


class timedelta:
    __c_name__ = "datetime.timedelta"
    __slots__ = ("_us",)

    def __new__(cls, days=0, seconds=0, microseconds=0, milliseconds=0,
                minutes=0, hours=0, weeks=0):
        us = 0
        more = 0.0
        for name, x, factor in (
                ("microseconds", microseconds, 1),
                ("milliseconds", milliseconds, 1000),
                ("seconds", seconds, _SECOND),
                ("minutes", minutes, 60 * _SECOND),
                ("hours", hours, 3600 * _SECOND),
                ("days", days, _DAY), ("weeks", weeks, 7 * _DAY)):
            if isinstance(x, int):
                us += int(x) * factor
            elif isinstance(x, float):
                whole = int(x)
                us += whole * factor
                rest = (x - whole) * factor
                whole = int(rest)
                us += whole
                more += rest - whole
            else:
                raise TypeError(f"unsupported type for timedelta {name} "
                                f"component: {type(x).__name__}")
        if more:
            low = int(more // 1)
            rest = more - low
            us += low
            if rest > 0.5 or rest == 0.5 and us % 2 == 1:
                us += 1
        return _set_delta(object.__new__(cls), us)

    days = property(lambda self: self._us // _DAY)
    seconds = property(lambda self: self._us % _DAY // _SECOND)
    microseconds = property(lambda self: self._us % _SECOND)

    def total_seconds(self):
        return self._us / _SECOND

    def __repr__(self):
        parts = [f"{name}={x}" for name, x in (
            ("days", self.days), ("seconds", self.seconds),
            ("microseconds", self.microseconds)) if x]
        kind = type(self)
        return (f"{kind.__module__}.{kind.__qualname__}"
                f"({', '.join(parts) or '0'})")

    def __str__(self):
        minutes, seconds = divmod(self.seconds, 60)
        text = f"{minutes // 60}:{minutes % 60:02d}:{seconds:02d}"
        days = self.days
        if days:
            text = f"{days} day{'' if abs(days) == 1 else 's'}, {text}"
        if self.microseconds:
            text += f".{self.microseconds:06d}"
        return text

    def __add__(self, other):
        if isinstance(other, timedelta):
            return _delta(self._us + other._us)
        return NotImplemented

    __radd__ = __add__

    def __sub__(self, other):
        if isinstance(other, timedelta):
            return _delta(self._us - other._us)
        return NotImplemented

    def __rsub__(self, other):
        if isinstance(other, timedelta):
            return _delta(other._us - self._us)
        return NotImplemented

    def __neg__(self):
        return _delta(-self._us)

    def __pos__(self):
        return _delta(self._us)

    def __abs__(self):
        return _delta(abs(self._us))

    def __mul__(self, other):
        if isinstance(other, int):
            return _delta(self._us * other)
        if isinstance(other, float):
            a, b = other.as_integer_ratio()
            return _delta(_divided(self._us * a, b))
        return NotImplemented

    __rmul__ = __mul__

    def __truediv__(self, other):
        if isinstance(other, timedelta):
            other = other._us
            if other:
                return self._us / other
        elif isinstance(other, float):
            a, b = other.as_integer_ratio()
            if a:
                return _delta(_divided(self._us * b, a))
        elif not isinstance(other, int):
            return NotImplemented
        if other == 0:
            raise ZeroDivisionError("integer division or modulo by zero")
        return _delta(_divided(self._us, other))

    def __floordiv__(self, other):
        delta = isinstance(other, timedelta)
        if delta:
            other = other._us
        elif not isinstance(other, int):
            return NotImplemented
        if other == 0:
            raise ZeroDivisionError("integer division or modulo by zero")
        return self._us // other if delta else _delta(self._us // other)

    def __mod__(self, other):
        if isinstance(other, timedelta):
            return self.__divmod__(other)[1]
        return NotImplemented

    def __divmod__(self, other):
        if isinstance(other, timedelta):
            if not other._us:
                raise ZeroDivisionError("integer division or modulo by zero")
            q, r = divmod(self._us, other._us)
            return q, _delta(r)
        return NotImplemented

    def __eq__(self, other):
        if isinstance(other, timedelta):
            return self._us == other._us
        return NotImplemented

    def __lt__(self, other):
        if isinstance(other, timedelta):
            return self._us < other._us
        return NotImplemented

    def __le__(self, other):
        if isinstance(other, timedelta):
            return self._us <= other._us
        return NotImplemented

    def __gt__(self, other):
        if isinstance(other, timedelta):
            return self._us > other._us
        return NotImplemented

    def __ge__(self, other):
        if isinstance(other, timedelta):
            return self._us >= other._us
        return NotImplemented

    def __hash__(self):
        return hash((self.days, self.seconds, self.microseconds))

    def __bool__(self):
        return self._us != 0

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

    def __reduce__(self):
        return self.__class__, (self.days, self.seconds, self.microseconds)


timedelta.min = timedelta(-_LONGEST)
timedelta.max = _delta(_LONGEST * _DAY + _DAY - 1)
timedelta.resolution = _delta(1)


# ---------------------------------------------------------------- date

class IsoCalendarDate(tuple):
    __c_name__ = "datetime.IsoCalendarDate"
    __slots__ = ()

    year = property(lambda self: self[0])
    week = property(lambda self: self[1])
    weekday = property(lambda self: self[2])

    def __repr__(self):
        return (f"datetime.IsoCalendarDate(year={self[0]}, week={self[1]}, "
                f"weekday={self[2]})")


def _is_date(x):
    return isinstance(x, date) and not isinstance(x, datetime)


class date:
    __c_name__ = "datetime.date"
    __slots__ = ("_y", "_m", "_d")

    def __new__(cls, year, month=None, day=None):
        if day is None:
            missing = "month" if month is None else "day"
            raise TypeError(f"function missing required argument '{missing}' "
                            f"(pos {2 if month is None else 3})")
        self = object.__new__(cls)
        self._y = year = _whole(year)
        self._m = month = _whole(month)
        self._d = day = _whole(day)
        _check_date(year, month, day)
        return self

    year = property(lambda self: self._y)
    month = property(lambda self: self._m)
    day = property(lambda self: self._d)

    @classmethod
    def today(cls):
        return cls(*_time.localtime()[:3])

    @classmethod
    def fromtimestamp(cls, timestamp):
        return cls(*_time.localtime(timestamp)[:3])

    @classmethod
    def fromordinal(cls, n):
        n = _whole(n)
        if n < 1:
            raise ValueError("ordinal must be >= 1")
        return cls(*_from_number(n))

    @classmethod
    def fromisoformat(cls, date_string):
        if not isinstance(date_string, str):
            raise TypeError("fromisoformat: argument must be str")
        try:
            parts = _read_date(date_string)
        except ValueError:
            raise _wrong_text(date_string) from None
        return cls(*parts)

    @classmethod
    def fromisocalendar(cls, year, week, day):
        return cls(*_from_week(year, week, day))

    @classmethod
    def strptime(cls, date_string, format):
        return cls(*_time._parts_of(date_string, format)[:3])

    def replace(self, year=None, month=None, day=None):
        return type(self)(self._y if year is None else year,
                          self._m if month is None else month,
                          self._d if day is None else day)

    __replace__ = replace

    def toordinal(self):
        return _number(self._y, self._m, self._d)

    def weekday(self):
        return (_number(self._y, self._m, self._d) + 6) % 7

    def isoweekday(self):
        return self.weekday() + 1

    def isocalendar(self):
        n = _number(self._y, self._m, self._d)
        year = self._y
        first = _first_monday(year)
        if n < first:
            year -= 1
            first = _first_monday(year)
        elif n >= _first_monday(year + 1):
            year += 1
            first = _first_monday(year)
        week, day = divmod(n - first, 7)
        return IsoCalendarDate((year, week + 1, day + 1))

    def timetuple(self):
        n = _number(self._y, self._m, self._d)
        return _time.struct_time((
            self._y, self._m, self._d, 0, 0, 0, (n + 6) % 7,
            n - _number(self._y, 1, 1) + 1, -1))

    def isoformat(self):
        return f"{self._y:04d}-{self._m:02d}-{self._d:02d}"

    __str__ = isoformat

    def ctime(self):
        return (f"{_DAYS[self.weekday()]} {_MONTHS[self._m]} {self._d:2d} "
                f"00:00:00 {self._y:04d}")

    def strftime(self, format):
        return _formatted(self, format, self.timetuple(), 0)

    def __format__(self, format):
        if not isinstance(format, str):
            raise TypeError(f"must be str, not {type(format).__name__}")
        return self.strftime(format) if format else str(self)

    def __repr__(self):
        kind = type(self)
        return (f"{kind.__module__}.{kind.__qualname__}"
                f"({self._y}, {self._m}, {self._d})")

    def __eq__(self, other):
        if _is_date(other):
            return (self._d == other._d and self._m == other._m
                    and self._y == other._y)
        return NotImplemented

    def __lt__(self, other):
        if _is_date(other):
            return (self._y, self._m, self._d) < (other._y, other._m, other._d)
        return NotImplemented

    def __le__(self, other):
        if _is_date(other):
            return (self._y, self._m, self._d) <= (other._y, other._m,
                                                   other._d)
        return NotImplemented

    def __gt__(self, other):
        if _is_date(other):
            return (self._y, self._m, self._d) > (other._y, other._m, other._d)
        return NotImplemented

    def __ge__(self, other):
        if _is_date(other):
            return (self._y, self._m, self._d) >= (other._y, other._m,
                                                   other._d)
        return NotImplemented

    def __hash__(self):
        return hash((self._y, self._m, self._d))

    def _moved(self, days):
        n = self.toordinal() + days
        if not 0 < n <= 3652059:
            raise OverflowError("date value out of range")
        return type(self)(*_from_number(n))

    def __add__(self, other):
        if isinstance(other, timedelta):
            return self._moved(other.days)
        return NotImplemented

    __radd__ = __add__

    def __sub__(self, other):
        if isinstance(other, timedelta):
            return self._moved(-other.days)
        if isinstance(other, date):
            return _delta((self.toordinal() - other.toordinal()) * _DAY)
        return NotImplemented

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

    def __reduce__(self):
        return self.__class__, (self._y, self._m, self._d)


date.min = date(MINYEAR, 1, 1)
date.max = date(MAXYEAR, 12, 31)
date.resolution = timedelta(1)


# ---------------------------------------------------------------- zones

class tzinfo:
    __c_name__ = "datetime.tzinfo"

    def tzname(self, dt):
        raise NotImplementedError(
            "a tzinfo subclass must implement tzname()")

    def utcoffset(self, dt):
        raise NotImplementedError(
            "a tzinfo subclass must implement utcoffset()")

    def dst(self, dt):
        raise NotImplementedError("a tzinfo subclass must implement dst()")

    def fromutc(self, dt):
        if not isinstance(dt, datetime):
            raise TypeError("fromutc: argument must be a datetime")
        if dt.tzinfo is not self:
            raise ValueError("fromutc: dt.tzinfo is not self")
        offset = dt.utcoffset()
        if offset is None:
            raise ValueError("fromutc: non-None utcoffset() result required")
        summer = dt.dst()
        if summer is None:
            raise ValueError("fromutc: non-None dst() result required")
        usual = offset - summer
        if usual:
            dt += usual
            summer = dt.dst()
            if summer is None:
                raise ValueError("fromutc: tz.dst() gave inconsistent "
                                 "results; cannot convert")
        return dt + summer


class timezone(tzinfo):
    __c_name__ = "datetime.timezone"
    __slots__ = ("_offset", "_name")

    def __new__(cls, offset, name=None, /, *more):
        if not isinstance(offset, timedelta):
            raise TypeError("timezone() argument 1 must be "
                            "datetime.timedelta, not "
                            f"{type(offset).__name__}")
        if name is None:
            if not offset._us and hasattr(cls, "utc"):
                return cls.utc
        elif not isinstance(name, str):
            raise TypeError("timezone() argument 2 must be str, not "
                            f"{type(name).__name__}")
        if not -_DAY < offset._us < _DAY:
            raise ValueError(
                "offset must be a timedelta strictly between "
                "-timedelta(hours=24) and timedelta(hours=24), "
                f"not {offset!r}.")
        self = tzinfo.__new__(cls)
        self._offset = offset
        self._name = name
        return self

    def _check(self, name, dt):
        if dt is not None and not isinstance(dt, datetime):
            raise TypeError(f"{name}(dt) argument must be a datetime instance "
                            f"or None, not {type(dt).__name__}")

    def utcoffset(self, dt):
        self._check("utcoffset", dt)
        return self._offset

    def dst(self, dt):
        self._check("dst", dt)
        return None

    def tzname(self, dt):
        self._check("tzname", dt)
        if self._name is not None:
            return self._name
        return "UTC" + _offset_text(self._offset or None)

    def fromutc(self, dt):
        if not isinstance(dt, datetime):
            raise TypeError("fromutc: argument must be a datetime instance, "
                            f"not {type(dt).__name__}")
        if dt.tzinfo is not self:
            raise ValueError("fromutc: dt.tzinfo is not self")
        return dt + self._offset

    def __repr__(self):
        if self is timezone.utc:
            return "datetime.timezone.utc"
        name = "" if self._name is None else f", {self._name!r}"
        return f"datetime.timezone({self._offset!r}{name})"

    def __str__(self):
        return self.tzname(None)

    def __eq__(self, other):
        if isinstance(other, timezone):
            return self._offset == other._offset
        return NotImplemented

    def __hash__(self):
        return hash(self._offset)

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self


timezone.utc = timezone(timedelta(0))
timezone.min = timezone(-timedelta(hours=23, minutes=59))
timezone.max = timezone(timedelta(hours=23, minutes=59))
UTC = timezone.utc


# What time and datetime share: the clock, and the zone.
def _same_zone(one, other):
    a = one.utcoffset()
    b = other.utcoffset()
    return a == b, a is None or b is None


# ---------------------------------------------------------------- time

class time:
    __c_name__ = "datetime.time"
    __slots__ = ("_clock", "_zone", "_fold")

    def __new__(cls, hour=0, minute=0, second=0, microsecond=0, tzinfo=None,
                *, fold=0):
        self = object.__new__(cls)
        self._clock = parts = (_whole(hour), _whole(minute), _whole(second),
                               _whole(microsecond))
        _check_time(*parts, fold)
        _check_zone(tzinfo)
        self._zone = tzinfo
        self._fold = fold
        return self

    hour = property(lambda self: self._clock[0])
    minute = property(lambda self: self._clock[1])
    second = property(lambda self: self._clock[2])
    microsecond = property(lambda self: self._clock[3])
    tzinfo = property(lambda self: self._zone)
    fold = property(lambda self: self._fold)

    @classmethod
    def fromisoformat(cls, time_string):
        if not isinstance(time_string, str):
            raise TypeError("fromisoformat: argument must be str")
        try:
            parts, tz = _read_time(time_string.removeprefix("T"))
        except ValueError:
            raise _wrong_text(time_string) from None
        return cls(*parts, tz)

    @classmethod
    def strptime(cls, date_string, format):
        return cls(*_time._parts_of(date_string, format)[3:7])

    def replace(self, hour=None, minute=None, second=None, microsecond=None,
                tzinfo=True, *, fold=None):
        old = self._clock
        return type(self)(old[0] if hour is None else hour,
                          old[1] if minute is None else minute,
                          old[2] if second is None else second,
                          old[3] if microsecond is None else microsecond,
                          self._zone if tzinfo is True else tzinfo,
                          fold=self._fold if fold is None else fold)

    __replace__ = replace

    def isoformat(self, timespec="auto"):
        return _time_text(*self._clock, timespec) + _offset_text(
            self.utcoffset())

    def __str__(self):
        return self.isoformat()

    def strftime(self, format):
        hour, minute, second, us = self._clock
        return _formatted(self, format,
                          (1900, 1, 1, hour, minute, second, 0, 1, -1), us)

    def __format__(self, format):
        if not isinstance(format, str):
            raise TypeError(f"must be str, not {type(format).__name__}")
        return self.strftime(format) if format else str(self)

    def __repr__(self):
        kind = type(self)
        return (f"{kind.__module__}.{kind.__qualname__}("
                + _parts_text(self._clock, self) + ")")

    def utcoffset(self):
        return None if self._zone is None else self._zone.utcoffset(None)

    def dst(self):
        return None if self._zone is None else self._zone.dst(None)

    def tzname(self):
        return None if self._zone is None else self._zone.tzname(None)

    def _key(self):
        hour, minute, second, us = self._clock
        us += (hour * 3600 + minute * 60 + second) * _SECOND
        offset = self.utcoffset()
        return us if offset is None else us - offset._us

    def _less(self, other):
        same, unknown = _same_zone(self, other)
        if not same and unknown:
            raise TypeError("can't compare offset-naive and offset-aware "
                            "times")
        return self._key() - other._key()

    def __eq__(self, other):
        if isinstance(other, time):
            same, unknown = _same_zone(self, other)
            return (same or not unknown) and self._key() == other._key()
        return NotImplemented

    def __lt__(self, other):
        if isinstance(other, time):
            return self._less(other) < 0
        return NotImplemented

    def __le__(self, other):
        if isinstance(other, time):
            return self._less(other) <= 0
        return NotImplemented

    def __gt__(self, other):
        if isinstance(other, time):
            return self._less(other) > 0
        return NotImplemented

    def __ge__(self, other):
        if isinstance(other, time):
            return self._less(other) >= 0
        return NotImplemented

    def __hash__(self):
        return hash(self._key())

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self


time.min = time(0, 0, 0)
time.max = time(23, 59, 59, 999999)
time.resolution = timedelta(microseconds=1)


# 13, 5, 9, 123456, fold=1, tzinfo=…, without zeros at the end.
def _parts_text(parts, x):
    hour, minute, second, us = parts
    text = f"{hour}, {minute}"
    if second or us:
        text += f", {second}"
    if us:
        text += f", {us}"
    if x._zone is not None:
        text += f", tzinfo={x._zone!r}"
    if x._fold:
        text += ", fold=1"
    return text


# ---------------------------------------------------------------- datetime

# How many seconds the clocks here are ahead of UTC at a moment.
def _ahead(u):
    return _time.localtime(u).tm_gmtoff


def _local_zone(u):
    here = _time.localtime(u)
    return timezone(timedelta(seconds=here.tm_gmtoff), here.tm_zone)


_EPOCH = _number(1970, 1, 1)


class datetime(date):
    __c_name__ = "datetime.datetime"
    __slots__ = ("_clock", "_zone", "_fold")

    def __new__(cls, year, month=None, day=None, hour=0, minute=0, second=0,
                microsecond=0, tzinfo=None, *, fold=0):
        self = date.__new__(cls, year, month, day)
        self._clock = parts = (_whole(hour), _whole(minute), _whole(second),
                               _whole(microsecond))
        _check_time(*parts, fold)
        _check_zone(tzinfo)
        self._zone = tzinfo
        self._fold = fold
        return self

    hour = property(lambda self: self._clock[0])
    minute = property(lambda self: self._clock[1])
    second = property(lambda self: self._clock[2])
    microsecond = property(lambda self: self._clock[3])
    tzinfo = property(lambda self: self._zone)
    fold = property(lambda self: self._fold)

    # From millionths of a second since the beginning of the year 1, less a
    # day.
    @classmethod
    def _from_total(cls, us, tz=None, fold=0):
        n, us = divmod(us, _DAY)
        if not 0 < n <= 3652059:
            raise OverflowError("date value out of range")
        seconds, us = divmod(us, _SECOND)
        return cls(*_from_number(n), seconds // 3600, seconds // 60 % 60,
                   seconds % 60, us, tz, fold=fold)

    def _total(self):
        hour, minute, second, us = self._clock
        return (_number(self._y, self._m, self._d) * _DAY + us
                + (hour * 3600 + minute * 60 + second) * _SECOND)

    @classmethod
    def _at(cls, us, tz):
        _check_zone(tz)
        total = us + _EPOCH * _DAY
        if tz is not None:
            return tz.fromutc(cls._from_total(total, tz))
        u = us // _SECOND
        ahead = _ahead(u)
        # The second time that the clocks here show the same?
        before = _ahead(u - 86400)
        fold = before > ahead and _ahead(u - (before - ahead)) == before
        return cls._from_total(total + ahead * _SECOND, None, int(fold))

    @classmethod
    def now(cls, tz=None):
        return cls._at(_time.time_ns() // 1000, tz)

    @classmethod
    def today(cls):
        return cls.now()

    @classmethod
    def utcnow(cls):
        return cls.now(timezone.utc).replace(tzinfo=None)

    @classmethod
    def fromtimestamp(cls, timestamp, tz=None):
        if isinstance(timestamp, float):
            whole = timestamp // 1
            if whole != whole:
                raise ValueError("cannot convert float NaN to integer")
            if not -1e18 < whole < 1e18:
                raise OverflowError("timestamp out of range for platform "
                                    "time_t")
            us = int(whole) * _SECOND + round((timestamp - whole) * 1e6)
        else:
            us = _whole(timestamp) * _SECOND
        if not 0 < us // _DAY + _EPOCH <= 3652059:
            raise ValueError(
                f"year {1970 + us // (_DAY * 365)} is out of range")
        return cls._at(us, tz)

    @classmethod
    def utcfromtimestamp(cls, t):
        return cls.fromtimestamp(t, timezone.utc).replace(tzinfo=None)

    @classmethod
    def combine(cls, date, time, tzinfo=True):
        if not isinstance(date, _date_class):
            raise TypeError("combine() argument 1 must be datetime.date, not "
                            f"{type(date).__name__}")
        if not isinstance(time, _time_class):
            raise TypeError("combine() argument 2 must be datetime.time, not "
                            f"{type(time).__name__}")
        return cls(date.year, date.month, date.day, *time._clock,
                   time._zone if tzinfo is True else tzinfo, fold=time._fold)

    @classmethod
    def fromisoformat(cls, date_string):
        if not isinstance(date_string, str):
            raise TypeError("fromisoformat: argument must be str")
        try:
            if len(date_string) < 7:
                raise ValueError("too short")
            n = _date_length(date_string)
            day = _read_date(date_string[:n])
            rest = date_string[n + 1:]
            if len(date_string) > n and not rest:
                raise ValueError("no time")
            parts, tz = _read_time(rest) if rest else ((), None)
        except ValueError:
            raise _wrong_text(date_string) from None
        return cls(*day, *parts, tzinfo=tz)

    @classmethod
    def strptime(cls, date_string, format):
        parts = _time._parts_of(date_string, format)
        ahead, more, name = parts[7:]
        tz = None
        if ahead is not None:
            offset = timedelta(seconds=ahead, microseconds=more)
            tz = timezone(offset, name) if name else timezone(offset)
        return cls(*parts[:7], tz)

    def replace(self, year=None, month=None, day=None, hour=None, minute=None,
                second=None, microsecond=None, tzinfo=True, *, fold=None):
        old = self._clock
        return type(self)(self._y if year is None else year,
                          self._m if month is None else month,
                          self._d if day is None else day,
                          old[0] if hour is None else hour,
                          old[1] if minute is None else minute,
                          old[2] if second is None else second,
                          old[3] if microsecond is None else microsecond,
                          self._zone if tzinfo is True else tzinfo,
                          fold=self._fold if fold is None else fold)

    __replace__ = replace

    def date(self):
        return _date_class(self._y, self._m, self._d)

    def time(self):
        return _time_class(*self._clock, fold=self._fold)

    def timetz(self):
        return _time_class(*self._clock, self._zone, fold=self._fold)

    # Seconds since 1970 by a clock here that shows this.
    def _seconds(self):
        t = self._total() // _SECOND - _EPOCH * 86400
        before = _ahead(t - 86400)
        after = _ahead(t + 86400)
        if before != after:
            fits = [_ahead(t - x) == x for x in (before, after)]
            if fits[0] == fits[1]:
                return t - (after if self._fold else before)
            if fits[1]:
                return t - after
        return t - before

    def timestamp(self):
        if self._zone is None:
            return self._seconds() + self._clock[3] / 1e6
        return (self - _BEGIN).total_seconds()

    def astimezone(self, tz=None):
        if tz is not None and not isinstance(tz, _zone_class):
            raise TypeError("tzinfo argument must be None or of a tzinfo "
                            f"subclass, not type '{type(tz).__name__}'")
        offset = self.utcoffset()
        if offset is None:
            u = self._seconds()
            us = u * _SECOND + self._clock[3]
        else:
            if tz is self._zone:
                return self
            us = self._total() - _EPOCH * _DAY - offset._us
            u = us // _SECOND
        if tz is None:
            tz = _local_zone(u)
        return tz.fromutc(type(self)._from_total(us + _EPOCH * _DAY, tz))

    def timetuple(self):
        hour, minute, second, us = self._clock
        summer = self.dst()
        n = _number(self._y, self._m, self._d)
        return _time.struct_time((
            self._y, self._m, self._d, hour, minute, second, (n + 6) % 7,
            n - _number(self._y, 1, 1) + 1,
            -1 if summer is None else int(bool(summer))))

    def utctimetuple(self):
        offset = self.utcoffset()
        x = self.replace(tzinfo=None)
        if offset:
            x -= offset
        return _time.struct_time((*x.timetuple()[:8], 0))

    def isoformat(self, sep="T", timespec="auto"):
        if not isinstance(sep, str) or len(sep) != 1:
            raise TypeError("isoformat() argument 1 must be a unicode "
                            f"character, not {type(sep).__name__}")
        return (f"{self._y:04d}-{self._m:02d}-{self._d:02d}{sep}"
                + _time_text(*self._clock, timespec)
                + _offset_text(self.utcoffset()))

    def __str__(self):
        return self.isoformat(" ")

    def ctime(self):
        hour, minute, second, us = self._clock
        return (f"{_DAYS[self.weekday()]} {_MONTHS[self._m]} {self._d:2d} "
                f"{hour:02d}:{minute:02d}:{second:02d} {self._y:04d}")

    def strftime(self, format):
        return _formatted(self, format, self.timetuple(), self._clock[3])

    def __repr__(self):
        kind = type(self)
        return (f"{kind.__module__}.{kind.__qualname__}"
                f"({self._y}, {self._m}, {self._d}, "
                + _parts_text(self._clock, self) + ")")

    def utcoffset(self):
        return None if self._zone is None else self._zone.utcoffset(self)

    def dst(self):
        return None if self._zone is None else self._zone.dst(self)

    def tzname(self):
        return None if self._zone is None else self._zone.tzname(self)

    # How far apart two are: millionths of a second.
    def _apart(self, other, doing):
        us = self._total() - other._total()
        if self._zone is other._zone:
            return us
        a = self.utcoffset()
        b = other.utcoffset()
        if a is None and b is None:
            return us
        if a is None or b is None:
            raise TypeError(f"can't {doing} offset-naive and offset-aware "
                            "datetimes")
        return us - a._us + b._us

    def __eq__(self, other):
        if not isinstance(other, datetime):
            return NotImplemented
        if (self.utcoffset() is None) != (other.utcoffset() is None):
            return False
        return self._apart(other, "compare") == 0

    def __lt__(self, other):
        if isinstance(other, datetime):
            return self._apart(other, "compare") < 0
        return NotImplemented

    def __le__(self, other):
        if isinstance(other, datetime):
            return self._apart(other, "compare") <= 0
        return NotImplemented

    def __gt__(self, other):
        if isinstance(other, datetime):
            return self._apart(other, "compare") > 0
        return NotImplemented

    def __ge__(self, other):
        if isinstance(other, datetime):
            return self._apart(other, "compare") >= 0
        return NotImplemented

    def __hash__(self):
        offset = self.utcoffset()
        us = self._total()
        return hash(us if offset is None else us - offset._us)

    def __add__(self, other):
        if isinstance(other, timedelta):
            return type(self)._from_total(self._total() + other._us,
                                          self._zone)
        return NotImplemented

    __radd__ = __add__

    def __sub__(self, other):
        if isinstance(other, timedelta):
            return type(self)._from_total(self._total() - other._us,
                                          self._zone)
        if isinstance(other, datetime):
            return _delta(self._apart(other, "subtract"))
        return NotImplemented

    def __reduce__(self):
        return self.__class__, (self._y, self._m, self._d, *self._clock,
                                self._zone)


# Inside the class these names mean its own methods.
_date_class = date
_time_class = time
_zone_class = tzinfo

datetime.min = datetime(1, 1, 1)
datetime.max = datetime(9999, 12, 31, 23, 59, 59, 999999)
datetime.resolution = timedelta(microseconds=1)
_BEGIN = datetime(1970, 1, 1, tzinfo=timezone.utc)
