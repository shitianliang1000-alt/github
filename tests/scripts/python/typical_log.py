import re
import statistics
from collections import Counter, defaultdict, namedtuple
from datetime import datetime

LOG = '''192.168.1.10 - - [10/Oct/2023:13:55:36 +0000] "GET /index.html HTTP/1.1" 200 2326 0.012
10.0.0.5 - alice [10/Oct/2023:13:55:40 +0000] "POST /login HTTP/1.1" 302 512 0.210
192.168.1.10 - - [10/Oct/2023:14:01:02 +0000] "GET /missing.png HTTP/1.1" 404 128 0.003
this line is broken
172.16.0.9 - bob [10/Oct/2023:14:12:45 +0000] "GET /api/items?page=2 HTTP/1.1" 200 10240 0.087
10.0.0.5 - alice [10/Oct/2023:14:15:01 +0000] "DELETE /api/items/7 HTTP/1.1" 500 64 1.532
192.168.1.10 - - [10/Oct/2023:15:30:00 +0000] "GET /index.html HTTP/2.0" 304 - 0.001'''

PATTERN = re.compile(
    r'(?P<ip>\d{1,3}(?:\.\d{1,3}){3}) - (?P<user>\S+) \[(?P<time>[^\]]+)\] '
    r'"(?P<method>[A-Z]+) (?P<path>\S+) HTTP/(?P<version>[\d.]+)" '
    r'(?P<status>\d{3}) (?P<size>\d+|-) (?P<duration>[\d.]+)'
)
Entry = namedtuple("Entry", "ip user time method path status size duration")


def parse(line):
    m = PATTERN.match(line)
    if not m:
        return None
    d = m.groupdict()
    return Entry(d["ip"], None if d["user"] == "-" else d["user"], datetime.strptime(d["time"], "%d/%b/%Y:%H:%M:%S %z"),
                 d["method"], d["path"], int(d["status"]), 0 if d["size"] == "-" else int(d["size"]), float(d["duration"]))


entries, errors = [], 0
for number, line in enumerate(LOG.splitlines(), 1):
    entry = parse(line)
    if entry is None:
        errors += 1
        print(f"line {number}: cannot parse {line!r}")
    else:
        entries.append(entry)
print(entries[1])
print(entries[0]._replace(path="/x")._asdict())
by_status = Counter(e.status // 100 for e in entries)
print({f"{k}xx": v for k, v in sorted(by_status.items())})
by_hour = defaultdict(int)
for e in entries:
    by_hour[e.time.hour] += 1
for hour in range(13, 17):
    print(f"{hour:02d}:00 {'#' * by_hour[hour]}")
traffic = Counter()
for e in entries:
    traffic[e.ip] += e.size
for ip, size in traffic.most_common():
    print(f"{ip:>15} {size:>8,} bytes")
durations = [e.duration for e in entries]
print(f"mean={statistics.mean(durations):.4f} median={statistics.median(durations)} max={max(durations)} stdev={statistics.stdev(durations):.4f}")
print(statistics.quantiles(durations, n=4))
print([e.path.split("?")[0] for e in sorted(entries, key=lambda e: e.duration, reverse=True)[:3]])
print(entries[-1].time - entries[0].time, (entries[-1].time - entries[0].time).total_seconds())
print(re.sub(r"\d+", lambda m: str(int(m.group()) * 2), "3 apples and 10 pears"), re.sub(r"(\w+)@(\w+)\.com", r"\1 at \2", "me@site.com"))
