import calendar, shlex, numbers, timeit
from datetime import date

print(calendar.month(2024, 2), end="")
print(calendar.calendar(2025, m=4)[:300])
print(calendar.monthrange(2024, 2), calendar.isleap(1900), calendar.leapdays(2000, 2025),
      calendar.weekday(2026, 1, 1), calendar.monthcalendar(2024, 9))
print(list(calendar.month_name), list(calendar.day_abbr), calendar.JANUARY, repr(calendar.Day.FRIDAY))
c = calendar.Calendar(firstweekday=6)
print([d for d in c.itermonthdays(2024, 6)], list(c.iterweekdays()), list(c.itermonthdates(2024, 6))[0])
print(calendar.HTMLCalendar().formatmonth(2024, 2)[:120])
print(calendar.timegm((2024, 1, 2, 3, 4, 5)))
for bad in (lambda: calendar.monthrange(2024, 13), lambda: calendar.setfirstweekday(9)):
    try:
        bad()
    except ValueError as e:
        print(type(e).__name__, e)

print(shlex.split("cp 'a b.txt' \"c \\\"d\" e\\ f # no comment"), shlex.split("a # b", comments=True),
      shlex.quote("it's"), shlex.quote("plain"), shlex.join(["ls", "a b", ""]))
print(list(shlex.shlex("a=b; c 'd e'", punctuation_chars=True)))
try:
    shlex.split("'open")
except ValueError as e:
    print(e)

print([isinstance(x, numbers.Integral) for x in (1, 1.0, True, "1")],
      [isinstance(x, numbers.Real) for x in (1, 1.5, 1j)], isinstance(1j, numbers.Number))

class Half(numbers.Rational):
    numerator = 1
    denominator = 2
for name in ("__abs__ __add__ __ceil__ __eq__ __floor__ __floordiv__ __le__ __lt__ __mod__ __mul__ __neg__ "
             "__pos__ __pow__ __radd__ __rfloordiv__ __rmod__ __rmul__ __round__ __rpow__ __rtruediv__ "
             "__truediv__ __trunc__").split():
    setattr(Half, name, lambda *a: NotImplemented)
Half.__abstractmethods__ = frozenset()
print(float(Half()), Half().real is not None, Half().imag, Half().conjugate() is not None)
print(timeit.timeit(lambda: None, number=10) >= 0, len(timeit.repeat(lambda: None, number=1, repeat=3)))
