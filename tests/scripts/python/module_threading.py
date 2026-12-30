# needs threads: all of the module threading
import re, sys, threading, time
from threading import *

def shown(x):
    return re.sub(r"(started|stopped|daemon|owner=)( ?)\d+", r"\1\2N", re.sub(r"0x[0-9a-f]{5,}", "0x…", repr(x)))

def attempt(f, *args, **named):
    try:
        print(shown(f(*args, **named)))
    except BaseException as e:
        print(type(e).__name__ + ":", e)

# locks
lock = threading.Lock()
print(shown(lock), type(lock), lock.locked())
attempt(lock.acquire); print(shown(lock), lock.locked())
attempt(lock.acquire, False)
attempt(lock.acquire, timeout=0.01)
attempt(lock.acquire, False, 1)
attempt(lock.acquire, True, -5)
attempt(lock.acquire, timeout=1e30)
attempt(lock.release)
attempt(lock.release)
with lock as got:
    print(got, lock.locked())
print(lock.locked())
r = threading.RLock()
print(shown(r), type(r))
attempt(r.acquire); attempt(r.acquire)
print(shown(r))
r.release(); r.release()
attempt(r.release)
with r:
    with r:
        print("twice")
print(shown(threading.Condition()), shown(threading.Condition(lock)))
c = threading.Condition()
attempt(c.wait); attempt(c.notify)
with c:
    attempt(c.wait, 0.01)
    attempt(c.wait_for, lambda: False, 0.01)
    attempt(c.wait_for, lambda: 5)
    c.notify(); c.notify_all()
s = threading.Semaphore(2)
print(shown(s))
attempt(s.acquire); attempt(s.acquire); attempt(s.acquire, False); attempt(s.acquire, timeout=0.01)
attempt(s.acquire, False, 1)
s.release(2); print(shown(s))
attempt(s.release, 0)
attempt(threading.Semaphore, -1)
b = threading.BoundedSemaphore(1)
print(shown(b))
attempt(b.release)
with b:
    print(shown(b))
e = threading.Event()
print(shown(e), e.is_set(), e.wait(0.01)); e.set(); print(shown(e), e.wait(), e.is_set()); e.clear(); print(e.is_set())
attempt(threading.Barrier, 0)
ba = threading.Barrier(2)
print(shown(ba), ba.parties, ba.n_waiting, ba.broken)
attempt(ba.wait, 0.01)
print(shown(ba), ba.broken); ba.reset(); print(shown(ba))
attempt(threading.Barrier(1).wait)

# threads
def f(): pass
class C:
    def __call__(self): pass
t = threading.Thread(target=f)
print(shown(t), t.name, t.daemon, t.is_alive(), t.ident)
attempt(t.join)
t.start(); t.join(); print(shown(t), t.is_alive(), type(t.ident))
attempt(t.start)
print(threading.Thread(target=C()).name, threading.Thread().name, threading.Thread(name="x").name, threading.Thread(name=5).name)
t = threading.Thread(target=f, daemon=True); print(shown(t), t.daemon)
t.daemon = False; print(t.daemon); t.name = "new"; print(shown(t))
attempt(threading.Thread, "group")
attempt(threading.Thread, None, f, None, (), None, 5)
print(shown(threading.current_thread()), shown(threading.main_thread()), threading.current_thread() is threading.main_thread())
attempt(threading.current_thread().join)
print(threading.active_count(), [x.name for x in threading.enumerate()])
class T(threading.Thread):
    def __init__(self, x):
        super().__init__()
        self.x = x
        self.result = None
    def run(self):
        self.result = self.x * 2
ts = [T(i) for i in range(4)]
for t in ts: t.start()
for t in ts: t.join()
print([t.result for t in ts], shown(ts[0]))
class Bad(threading.Thread):
    def __init__(self): pass
attempt(Bad().start)
attempt(repr, Bad())
tm = threading.Timer(0.01, print, ["timer", 1], {"end": "!\n"})
print(shown(tm)); tm.start(); tm.join(); print(shown(tm))
tm = threading.Timer(5, print, ["never"]); tm.start(); tm.cancel(); tm.join(); print("cancelled", tm.finished.is_set())
# locals
data = threading.local()
data.x = 1
def look():
    print(hasattr(data, "x"), data.__dict__)
    data.x = 2
    print(data.x, data.__dict__)
    attempt(lambda: data.y)
t = threading.Thread(target=look); t.start(); t.join()
print(data.x, data.__dict__, shown(data))
del data.x
attempt(lambda: data.x)
attempt(threading.local, 5)
class L(threading.local):
    kind = "L"
    def __init__(self, n):
        print("init", n, threading.current_thread().name)
        self.n = n
    @property
    def double(self): return self.n * 2
    @double.setter
    def double(self, v): self.n = v // 2
l = L(3); l.n += 1; print(l.n, l.double, l.kind); l.double = 20; print(l.n, l.__dict__)
t = threading.Thread(target=lambda: print(l.n, l.double)); t.start(); t.join()
# errors in threads
def fails(): raise ValueError("no")
seen = []
threading.excepthook = lambda args: seen.append((args.exc_type.__name__, str(args.exc_value), args.thread.name, len(args)))
t = threading.Thread(target=fails, name="F"); t.start(); t.join(); print(seen)
threading.excepthook = threading.__excepthook__
def leaves(): sys.exit(5)
t = threading.Thread(target=leaves); t.start(); t.join(); print("still here")
attempt(threading.ExceptHookArgs, (1, 2))
print(threading.stack_size()); attempt(threading.stack_size, 100); print(threading.stack_size(1 << 20), threading.stack_size()); threading.stack_size(0)
attempt(threading.stack_size, -1)
print(threading.TIMEOUT_MAX, threading.ThreadError, issubclass(threading.BrokenBarrierError, RuntimeError))
print(sorted(threading.__all__))
