from zoneinfo import ZoneInfo, ZoneInfoNotFoundError, available_timezones
from datetime import datetime, timedelta, timezone, time

tokyo = ZoneInfo("Asia/Tokyo")
ny = ZoneInfo("America/New_York")
d = datetime(2024, 5, 6, 7, 8, tzinfo=tokyo)
print(d, d.tzname(), d.dst(), repr(d), tokyo, repr(tokyo), tokyo.key, tokyo is ZoneInfo("Asia/Tokyo"))
print(d.astimezone(ny), d.astimezone(timezone.utc), d.astimezone(ZoneInfo("Europe/London")), d == d.astimezone(ny),
      d - datetime(2024, 5, 6, tzinfo=ny), d.strftime("%Y-%m-%d %H:%M %Z %z"))
print(datetime(2024, 11, 3, 1, 30, tzinfo=ny), datetime(2024, 11, 3, 1, 30, fold=1, tzinfo=ny),
      datetime(2024, 3, 10, 2, 30, tzinfo=ny), datetime(2050, 7, 1, tzinfo=ny), datetime(1950, 7, 1, tzinfo=tokyo))
start = datetime(2024, 3, 10, 5, tzinfo=timezone.utc)
print([(start + timedelta(hours=h)).astimezone(ny).isoformat() for h in range(4)])
for name in ("Europe/Paris", "Australia/Sydney", "Asia/Kolkata", "America/Sao_Paulo", "UTC", "Etc/GMT+5", "Pacific/Auckland"):
    z = ZoneInfo(name)
    print(name, [(x.isoformat(), x.tzname(), str(x.dst())) for x in
                 (datetime(y, m, 15, 12, tzinfo=z) for y in (1985, 2010, 2040) for m in (1, 7))])
for name in ("Asia/Toky", "/etc/passwd", "../x"):
    try:
        ZoneInfo(name)
    except (ZoneInfoNotFoundError, ValueError) as e:
        print(type(e).__name__, e)
print(ny.utcoffset(None), tokyo.utcoffset(None), time(1, 2, tzinfo=ny).utcoffset(), "Asia/Tokyo" in available_timezones())
