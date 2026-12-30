import configparser
import os
import string
import textwrap
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

INI = """
[DEFAULT]
debug = no
timeout = 30

[database]
host = localhost
port = 5432
name = app_%(environment)s
environment = test

[mail]
from = shop@example.com
debug = yes
recipients = ann@example.com, bob@example.com
"""
config = configparser.ConfigParser()
config.read_string(INI)
for section in config.sections():
    print(f"[{section}]", dict(config[section]))
db = config["database"]
print(db.getint("port") + 1, db.get("user", "nobody"), config.getboolean("mail", "debug"), db.getfloat("timeout"), db["name"])
port = int(os.environ.get("APP_PORT_T23", db["port"]))
print("port:", port, os.getenv("APP_NOT_THERE"))
template = string.Template("Dear $name,\n\nyour order #$order of $date has been shipped.\nTotal: $$${total}\n")
for i, (name, total) in enumerate([("Ann", 12.5), ("Bob", 1999)], start=1):
    print(template.substitute(name=name, order=f"{i:04}", date=date(2024, 3, i).strftime("%d %b %Y"), total=f"{total:,.2f}"))
print(template.safe_substitute(name="X"))
start = datetime(2024, 3, 9, 22, 0, tzinfo=ZoneInfo("America/New_York"))
for hours in (0, 4, 6):
    t = start + timedelta(hours=hours)
    print(t.isoformat(), t.astimezone(ZoneInfo("Asia/Tokyo")).strftime("%Y-%m-%d %H:%M %Z"), t.astimezone(timezone.utc).timestamp())
today = date(2024, 12, 29)
print((date(today.year + 1, 1, 1) - today).days, "days until new year;", today.strftime("%A is day %j, week %V"), today.isocalendar())
birthday = date(1990, 2, 28)
age = today.year - birthday.year - ((today.month, today.day) < (birthday.month, birthday.day))
print("Age:", age, "| next monday:", today + timedelta(days=(7 - today.weekday()) % 7 or 7))
print(textwrap.dedent("""\
    Indented
      text
    here""").replace("\n", "|"))
print(textwrap.fill("The quick brown fox jumps over the lazy dog and runs away from the angry bear.", width=30, initial_indent="* ", subsequent_indent="  "))
td = timedelta(days=1, hours=2, minutes=3, seconds=4.5)
print(td, td.total_seconds(), td // timedelta(minutes=1), str(timedelta(seconds=59)), -timedelta(hours=1), datetime.fromisoformat("2024-01-01T10:00:00+02:00"))
print(datetime(2024, 1, 31).replace(month=3).ctime(), datetime.min, date.max, datetime.strptime("29 Feb 2024 7:05 PM", "%d %b %Y %I:%M %p"))
try:
    date(2023, 2, 29)
except ValueError as e:
    print("ValueError:", e)
