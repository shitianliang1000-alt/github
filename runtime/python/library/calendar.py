"""Weeks, months and years as lists, as texts and as HTML."""

import datetime

__all__ = ["IllegalMonthError", "IllegalWeekdayError", "setfirstweekday",
           "firstweekday", "isleap", "leapdays", "weekday", "monthrange",
           "monthcalendar", "prmonth", "month", "prcal", "calendar",
           "timegm", "month_name", "month_abbr", "day_name", "day_abbr",
           "Calendar", "TextCalendar", "HTMLCalendar", "LocaleTextCalendar",
           "LocaleHTMLCalendar", "weekheader", "Day", "Month", "JANUARY",
           "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE", "JULY", "AUGUST",
           "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER", "MONDAY",
           "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY",
           "SUNDAY"]


class IllegalMonthError(ValueError, IndexError):
    def __init__(self, month):
        self.month = month

    def __str__(self):
        return "bad month number " + repr(self.month) + "; must be 1-12"


class IllegalWeekdayError(ValueError):
    def __init__(self, weekday):
        self.weekday = weekday

    def __str__(self):
        return ("bad weekday number " + repr(self.weekday) +
                "; must be 0 (Monday) to 6 (Sunday)")


# ---------------------------------------------------------------- names

_MONTHS = ("January February March April May June July August September "
           "October November December").split()
_DAYS = "Monday Tuesday Wednesday Thursday Friday Saturday Sunday".split()


class _KindOfNumbers(type):
    """What Day and Month share with the classes of the module enum."""

    def __init__(cls, name, bases, members):
        cls._all = made = []
        for i, name in enumerate(members.get("_names", ()),
                                 members.get("_first")):
            x = int.__new__(cls, i)
            x.name = x._name_ = name.upper()
            x._value_ = i
            type.__setattr__(cls, x.name, x)
            made.append(x)

    def __call__(cls, value):
        for x in cls._all:
            if x == value:
                return x
        raise ValueError(repr(value) + " is not a valid " + cls.__name__)

    def __iter__(cls):
        return iter(cls._all)

    def __reversed__(cls):
        return reversed(cls._all)

    def __len__(cls):
        return len(cls._all)

    def __contains__(cls, value):
        return value in cls._all

    def __getitem__(cls, name):
        for x in cls._all:
            if x.name == name:
                return x
        raise KeyError(name)

    def __repr__(cls):
        return "<enum " + repr(cls.__name__) + ">"

    @property
    def __members__(cls):
        return {x.name: x for x in cls._all}


class _Number(int):
    """A number that shows its name."""

    _first = 0

    def __repr__(self):
        return "calendar." + self.name

    def __str__(self):
        return str(int(self))

    @property
    def value(self):
        return int(self)

    def __reduce__(self):
        return type(self), (int(self),)

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self


class Month(_Number, metaclass=_KindOfNumbers):
    _names = _MONTHS
    _first = 1


class Day(_Number, metaclass=_KindOfNumbers):
    _names = _DAYS
    _first = 0


(JANUARY, FEBRUARY, MARCH, APRIL, MAY, JUNE, JULY, AUGUST, SEPTEMBER, OCTOBER,
 NOVEMBER, DECEMBER) = Month
(MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY, SUNDAY) = Day


class _Names:
    def __init__(self, names):
        self._names = names

    def __getitem__(self, i):
        return self._names[i]

    def __len__(self):
        return len(self._names)


class _localized_month(_Names):
    pass


class _localized_day(_Names):
    pass


day_name = _localized_day(_DAYS)
day_abbr = _localized_day([x[:3] for x in _DAYS])
month_name = _localized_month([""] + _MONTHS)
month_abbr = _localized_month([""] + [x[:3] for x in _MONTHS])

mdays = [0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]


# ---------------------------------------------------------------- counting

def isleap(year):
    return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)


def leapdays(y1, y2):
    """The leap years from y1 on, before y2."""
    y1 -= 1
    y2 -= 1
    return (y2 // 4 - y1 // 4) - (y2 // 100 - y1 // 100) + \
        (y2 // 400 - y1 // 400)


def _weekday(year, month, day):
    if not datetime.MINYEAR <= year <= datetime.MAXYEAR:
        # The calendar repeats itself every 400 years.
        year = 2000 + year % 400
    return datetime.date(year, month, day).weekday()


def weekday(year, month, day):
    return Day(_weekday(year, month, day))


def _length(year, month):
    if not 1 <= month <= 12:
        raise IllegalMonthError(month)
    return 29 if month == 2 and isleap(year) else mdays[month]


def monthrange(year, month):
    """The weekday of the first day, and how many days there are."""
    many = _length(year, month)
    return weekday(year, month, 1), many


def _next(year, month):
    return (year + 1, 1) if month == 12 else (year, month + 1)


class Calendar:
    def __init__(self, firstweekday=0):
        self.firstweekday = firstweekday

    @property
    def firstweekday(self):
        return self._firstweekday % 7

    @firstweekday.setter
    def firstweekday(self, firstweekday):
        self._firstweekday = firstweekday

    def getfirstweekday(self):
        return self._firstweekday % 7

    def setfirstweekday(self, firstweekday):
        self._firstweekday = firstweekday

    def iterweekdays(self):
        for i in range(self.firstweekday, self.firstweekday + 7):
            yield i % 7

    def _around(self, year, month):
        """The days of the month, and how many come before and after it in
        whole weeks."""
        many = _length(year, month)
        before = (_weekday(year, month, 1) - self.firstweekday) % 7
        return many, before, -(before + many) % 7

    def itermonthdays(self, year, month):
        many, before, after = self._around(year, month)
        for i in range(before):
            yield 0
        for i in range(1, many + 1):
            yield i
        for i in range(after):
            yield 0

    def itermonthdays2(self, year, month):
        for i, day in enumerate(self.itermonthdays(year, month),
                                self.firstweekday):
            yield day, i % 7

    def itermonthdays3(self, year, month):
        many, before, after = self._around(year, month)
        y, m = (year - 1, 12) if month == 1 else (year, month - 1)
        end = _length(y, m) + 1
        for d in range(end - before, end):
            yield y, m, d
        for d in range(1, many + 1):
            yield year, month, d
        y, m = _next(year, month)
        for d in range(1, after + 1):
            yield y, m, d

    def itermonthdays4(self, year, month):
        for i, (y, m, d) in enumerate(self.itermonthdays3(year, month)):
            yield y, m, d, (self.firstweekday + i) % 7

    def itermonthdates(self, year, month):
        for y, m, d in self.itermonthdays3(year, month):
            yield datetime.date(y, m, d)

    def monthdatescalendar(self, year, month):
        return _weeks(self.itermonthdates(year, month))

    def monthdays2calendar(self, year, month):
        return _weeks(self.itermonthdays2(year, month))

    def monthdayscalendar(self, year, month):
        return _weeks(self.itermonthdays(year, month))

    def yeardatescalendar(self, year, width=3):
        return _rows([self.monthdatescalendar(year, m)
                      for m in range(1, 13)], width)

    def yeardays2calendar(self, year, width=3):
        return _rows([self.monthdays2calendar(year, m)
                      for m in range(1, 13)], width)

    def yeardayscalendar(self, year, width=3):
        return _rows([self.monthdayscalendar(year, m)
                      for m in range(1, 13)], width)


def _weeks(days):
    return _rows(list(days), 7)


def _rows(items, width):
    return [items[i:i + width] for i in range(0, len(items), width)]


# ---------------------------------------------------------------- as text

class TextCalendar(Calendar):
    def prweek(self, theweek, width):
        print(self.formatweek(theweek, width), end="")

    def formatday(self, day, weekday, width):
        text = "" if day == 0 else str(day).rjust(2)
        return text.center(width)

    def formatweek(self, theweek, width):
        return " ".join([self.formatday(d, wd, width) for d, wd in theweek])

    def formatweekday(self, day, width):
        names = day_name if width >= 9 else day_abbr
        return names[day][:width].center(width)

    def formatweekheader(self, width):
        return " ".join([self.formatweekday(i, width)
                         for i in self.iterweekdays()])

    def formatmonthname(self, theyear, themonth, width, withyear=True):
        _length(theyear, themonth)
        text = month_name[themonth]
        if withyear:
            text += " " + repr(theyear)
        return text.center(width)

    def prmonth(self, theyear, themonth, w=0, l=0):
        print(self.formatmonth(theyear, themonth, w, l), end="")

    def formatmonth(self, theyear, themonth, w=0, l=0):
        w = max(2, w)
        end = "\n" * max(1, l)
        lines = [self.formatmonthname(theyear, themonth, 7 * (w + 1) - 1),
                 self.formatweekheader(w)]
        for week in self.monthdays2calendar(theyear, themonth):
            lines.append(self.formatweek(week, w))
        return "".join([x.rstrip() + end for x in lines])

    def formatyear(self, theyear, w=2, l=1, c=6, m=3):
        w = max(2, w)
        end = "\n" * max(1, l)
        c = max(2, c)
        width = (w + 1) * 7 - 1
        lines = [repr(theyear).center(width * m + c * (m - 1))]
        header = self.formatweekheader(w)
        for i, row in enumerate(self.yeardays2calendar(theyear, m)):
            months = range(m * i + 1, min(m * (i + 1) + 1, 13))
            lines.append("")
            lines.append(_beside([self.formatmonthname(theyear, k, width,
                                                       False)
                                  for k in months], width, c))
            lines.append(_beside([header for k in months], width, c))
            for j in range(max([len(x) for x in row])):
                lines.append(_beside([self.formatweek(x[j], w)
                                      if j < len(x) else "" for x in row],
                                     width, c))
        return "".join([x.rstrip() + end for x in lines])

    def pryear(self, theyear, w=0, l=0, c=6, m=3):
        print(self.formatyear(theyear, w, l, c, m), end="")


def _beside(texts, width, space):
    return (" " * space).join([x.center(width) for x in texts])


def formatstring(cols, colwidth=20, spacing=6):
    return _beside(cols, colwidth, spacing)


def format(cols, colwidth=20, spacing=6):
    print(formatstring(cols, colwidth, spacing))


class HTMLCalendar(Calendar):
    cssclasses = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
    cssclasses_weekday_head = cssclasses
    cssclass_noday = "noday"
    cssclass_month_head = "month"
    cssclass_month = "month"
    cssclass_year_head = "year"
    cssclass_year = "year"

    def formatday(self, day, weekday):
        if day == 0:
            return f'<td class="{self.cssclass_noday}">&nbsp;</td>'
        return f'<td class="{self.cssclasses[weekday]}">{day}</td>'

    def formatweek(self, theweek):
        days = "".join([self.formatday(d, wd) for d, wd in theweek])
        return f"<tr>{days}</tr>"

    def formatweekday(self, day):
        return (f'<th class="{self.cssclasses_weekday_head[day]}">'
                f"{day_abbr[day]}</th>")

    def formatweekheader(self):
        days = "".join([self.formatweekday(i) for i in self.iterweekdays()])
        return f"<tr>{days}</tr>"

    def formatmonthname(self, theyear, themonth, withyear=True):
        _length(theyear, themonth)
        text = month_name[themonth]
        if withyear:
            text += f" {theyear}"
        return (f'<tr><th colspan="7" class="{self.cssclass_month_head}">'
                f"{text}</th></tr>")

    def formatmonth(self, theyear, themonth, withyear=True):
        lines = [_table(self.cssclass_month),
                 self.formatmonthname(theyear, themonth, withyear=withyear),
                 self.formatweekheader()]
        for week in self.monthdays2calendar(theyear, themonth):
            lines.append(self.formatweek(week))
        lines.append("</table>\n")
        return "\n".join(lines)

    def formatyear(self, theyear, width=3):
        width = max(width, 1)
        parts = [_table(self.cssclass_year), "\n",
                 f'<tr><th colspan="{width}" '
                 f'class="{self.cssclass_year_head}">{theyear}</th></tr>']
        for i in range(1, 13, width):
            parts.append("<tr>")
            for m in range(i, min(i + width, 13)):
                parts.append("<td>" + self.formatmonth(
                    theyear, m, withyear=False) + "</td>")
            parts.append("</tr>")
        return "".join(parts) + "</table>"

    def formatyearpage(self, theyear, width=3, css="calendar.css",
                       encoding=None):
        encoding = encoding or "utf-8"
        style = "" if css is None else \
            f'<link rel="stylesheet" type="text/css" href="{css}" />\n'
        return (f'<?xml version="1.0" encoding="{encoding}"?>\n'
                '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" '
                '"http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">\n'
                "<html>\n<head>\n"
                '<meta http-equiv="Content-Type" content="text/html; '
                f'charset={encoding}" />\n{style}'
                f"<title>Calendar for {theyear}</title>\n</head>\n<body>\n" +
                self.formatyear(theyear, width) + "</body>\n</html>\n"
                ).encode(encoding, "xmlcharrefreplace")


def _only_english(locale):
    if locale is not None and str(locale) not in ("", "C", "POSIX") and \
            not str(locale).startswith("en"):
        raise NotImplementedError("Lang has the names of months and days "
                                  "only in English")


class LocaleTextCalendar(TextCalendar):
    def __init__(self, firstweekday=0, locale=None):
        _only_english(locale)
        TextCalendar.__init__(self, firstweekday)


class LocaleHTMLCalendar(HTMLCalendar):
    def __init__(self, firstweekday=0, locale=None):
        _only_english(locale)
        HTMLCalendar.__init__(self, firstweekday)


def _table(name):
    return f'<table border="0" cellpadding="0" cellspacing="0" class="{name}">'


# ---------------------------------------------------------------- without an object

c = TextCalendar()


def firstweekday():
    return c.getfirstweekday()


def setfirstweekday(firstweekday):
    if not 0 <= firstweekday <= 6:
        raise IllegalWeekdayError(firstweekday)
    c.firstweekday = firstweekday


def monthcalendar(year, month):
    return c.monthdayscalendar(year, month)


def prweek(theweek, width):
    c.prweek(theweek, width)


def week(theweek, width):
    return c.formatweek(theweek, width)


def weekheader(width):
    return c.formatweekheader(width)


def prmonth(theyear, themonth, w=0, l=0):
    c.prmonth(theyear, themonth, w, l)


def month(theyear, themonth, w=0, l=0):
    return c.formatmonth(theyear, themonth, w, l)


def calendar(theyear, w=2, l=1, c=6, m=3):
    return _text_calendar().formatyear(theyear, w, l, c, m)


def _text_calendar():
    return c


def prcal(theyear, w=0, l=0, c=6, m=3):
    _text_calendar().pryear(theyear, w, l, c, m)


EPOCH = 1970


def timegm(tuple):
    """The seconds since 1970 of a time in UTC."""
    year, month, day, hour, minute, second = tuple[:6]
    days = datetime.date(year, month, 1).toordinal() - 719163 + day - 1
    return ((days * 24 + hour) * 60 + minute) * 60 + second
