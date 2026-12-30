"""Handlers that change their files."""
import logging, logging.handlers, os, time, datetime, sys, shutil
import logging.handlers as H
os.makedirs("box", exist_ok=True)
for x in os.listdir("box"): os.remove("box/" + x)
log = logging.getLogger("r"); log.setLevel(10)
h = H.RotatingFileHandler("box/a.log", maxBytes=60, backupCount=3, encoding="utf-8"); h.setFormatter(logging.Formatter("%(levelname)s %(message)s")); log.addHandler(h)
for i in range(17): log.info("line %d é", i)
h.close(); log.removeHandler(h); print(repr(h).replace(os.getcwd(), ""), h.mode, h.maxBytes)
for x in sorted(os.listdir("box")): print(x, open("box/" + x, encoding="utf-8").read().split("\n"))
h = H.RotatingFileHandler("box/b.log", "w", maxBytes=30); log.addHandler(h); [log.info("x" * n) for n in (5, 40, 3, 30)]; h.close(); log.removeHandler(h); print(open("box/b.log").read())
h = H.RotatingFileHandler("box/n.log", maxBytes=20, backupCount=2); h.namer = lambda n: n + ".old"; h.rotator = lambda a, b: (print("rotate", os.path.basename(a), os.path.basename(b)), os.rename(a, b)); log.addHandler(h); [log.info("0123456789" ) for n in range(4)]; h.close(); log.removeHandler(h); print(sorted(x for x in os.listdir("box") if x[0] == "n"))
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
for w in ["S", "m", "H", "D", "midnight", "W0", "w6", "W3", "x", "W", "W9", "WX"]:
    for iv in (1, 3):
        for at in (None, datetime.time(3, 30, 5)):
            for utc in (True,):
                x = t(H.TimedRotatingFileHandler, "box/t.log", when=w, interval=iv, atTime=at, utc=utc, delay=True)
                if isinstance(x, tuple): print(w, x); continue
                print(w, iv, at, utc, x.interval, x.suffix, x.when, [x.computeRollover(n) for n in (0, 86399, 86400, 1000000000, 1711843199, 1711850000, 1729990000, 1735516800, 12605, 12604)])
h = H.TimedRotatingFileHandler("box/t.log", when="S", backupCount=2, utc=True)
for n in ["t.log.2024-01-01_00-00-00", "t.log.2024-01-02_00-00-00", "t.log.2023-01-01_00-00-00", "t.log.x", "t.log.2024-01-02_00-00-00.gz", "other"]: open("box/" + n, "w").close()
print([os.path.basename(x) for x in h.getFilesToDelete()]); h.close()
h.namer = lambda n: n.replace(".log.", "-") + "-old.txt"
for n in ["t-2024-01-01_00-00-00-old.txt", "t-2024-01-02_00-00-00-old.txt", "t-2023-01-01_00-00-00-old.txt", "t-2023-01-01_00-00-00.txt"]: open("box/" + n, "w").close()
print([os.path.basename(x) for x in h.getFilesToDelete()])
out = logging.StreamHandler(sys.stdout); m = H.MemoryHandler(3, target=out); log.addHandler(m)
log.info("1"); print("a"); log.info("2"); print("b"); log.info("3"); print("c"); log.error("4"); print("d"); log.info("5"); print("e", len(m.buffer)); m.close(); print(m.target, m)
log.removeHandler(m); b = H.BufferingHandler(2); log.addHandler(b); log.info("x"); print(len(b.buffer)); log.info("y"); print(len(b.buffer)); log.removeHandler(b)
class Q(list):
    def put_nowait(self, x): self.append(x)
q = Q(); qh = H.QueueHandler(q); log.addHandler(qh)
try: 1 / 0
except ZeroDivisionError: log.exception("in %s", "queue")
print(len(q), q[0].msg.split("\n")[0], q[0].args, q[0].exc_info, q[0].message.split("\n")[-1]); log.removeHandler(qh)
w = H.WatchedFileHandler("box/w.log"); log.addHandler(w); log.info("one"); os.rename("box/w.log", "box/w2.log"); log.info("two"); w.close(); print(open("box/w.log").read(), open("box/w2.log").read())
shutil.rmtree("box"); print(H.SYSLOG_UDP_PORT)
