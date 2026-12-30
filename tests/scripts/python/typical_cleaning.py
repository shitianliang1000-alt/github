"""Clean a messy CSV file: normalize dates, fix names, remove duplicates."""
import csv
import io
import re
from collections import Counter, OrderedDict
from datetime import date, datetime

RAW = """Name , Email,Signup Date,Age,Country
 john DOE,John.Doe@Example.com ,2023/01/15,34,us
Jane Smith,jane@example.com,15.02.2023,,UK
john doe,john.doe@example.com,2023-01-15,34,US
ANNA MÜLLER,anna@example.de,03/20/2023,n/a,de
Bob,bob(at)example.com,2023-13-45,27,Fr
,empty@example.com,2023-04-01,41,es
"""

DATE_FORMATS = ["%Y-%m-%d", "%Y/%m/%d", "%d.%m.%Y", "%m/%d/%Y"]
EMAIL_RE = re.compile(r"^[\w.+-]+@[\w-]+\.[\w.-]+$")


def parse_date(text):
    for fmt in DATE_FORMATS:
        try:
            return datetime.strptime(text.strip(), fmt).date()
        except ValueError:
            continue
    return None


def clean_row(row):
    row = {k.strip().lower().replace(" ", "_"): (v or "").strip() for k, v in row.items()}
    problems = []
    row["name"] = " ".join(w.capitalize() for w in row["name"].split())
    if not row["name"]:
        problems.append("missing name")
    row["email"] = row["email"].lower()
    if not EMAIL_RE.match(row["email"]):
        problems.append(f"invalid email {row['email']!r}")
    d = parse_date(row["signup_date"])
    if d is None:
        problems.append(f"invalid date {row['signup_date']!r}")
    row["signup_date"] = d.isoformat() if d else ""
    row["age"] = int(row["age"]) if row["age"].isdigit() else None
    row["country"] = row["country"].upper()
    return row, problems


def main():
    reader = csv.DictReader(io.StringIO(RAW), skipinitialspace=True)
    print("Columns:", reader.fieldnames)
    seen = set()
    cleaned = []
    stats = Counter()
    for i, row in enumerate(reader, 1):
        stats["total"] += 1
        row, problems = clean_row(row)
        if problems:
            stats["invalid"] += 1
            print(f"Row {i}: {'; '.join(problems)}")
            continue
        key = (row["name"], row["email"])
        if key in seen:
            stats["duplicates"] += 1
            print(f"Row {i}: duplicate of {key}")
            continue
        seen.add(key)
        cleaned.append(row)
    out = io.StringIO()
    writer = csv.DictWriter(out, fieldnames=list(cleaned[0].keys()), lineterminator="\n", extrasaction="ignore")
    writer.writeheader()
    writer.writerows(cleaned)
    print(out.getvalue())
    for k, v in stats.most_common():
        print(f"{k:.<20}{v:>3}")
    print(OrderedDict(sorted(stats.items())))
    print({k: v for k, v in cleaned[-1].items() if v is None})
    ages = [r["age"] for r in cleaned if r["age"] is not None]
    print(f"Average age: {sum(ages) / len(ages):.1f}" if ages else "No ages")
    print((date(2023, 12, 31) - parse_date("2023-01-15")).days, "days")


main()
