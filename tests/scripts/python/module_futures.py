# needs threads: concurrent.futures
import concurrent.futures, io, re, sys, time, threading, os
from concurrent.futures import *
from concurrent import futures

def shown(x): return re.sub(r"0x[0-9a-f]{5,}", "0x…", repr(x))
def attempt(f, *a, **k):
    try: print(shown(f(*a, **k)))
    except BaseException as e: print(type(e).__name__ + ":", re.sub(r"0x[0-9a-f]{5,}", "0x…", str(e)))
def square(x): time.sleep(0.002); return x * x
def fails(x): raise ValueError(f"no {x}")

with ThreadPoolExecutor(max_workers=3) as ex:
    print(list(ex.map(square, range(10))))
    f = ex.submit(square, 7); print(f.result(), f.done(), f.running(), f.cancelled(), shown(f))
    f = ex.submit(fails, 1); attempt(f.result); print(repr(f.exception()), shown(f))
    fs = {ex.submit(square, i): i for i in range(5)}
    got = {}
    for f in as_completed(fs): got[fs[f]] = f.result()
    print(sorted(got.items()))
    print(ex._max_workers)
    done, not_done = wait([ex.submit(square, i) for i in range(4)])
    print(sorted(f.result() for f in done), not_done)
attempt(ex.submit, square, 1)
print(ex.submit.__qualname__, type(ex))
print(min(32, os.process_cpu_count() + 4) == ThreadPoolExecutor()._max_workers)
attempt(ThreadPoolExecutor, 0); attempt(ThreadPoolExecutor, 1, "x", 5)

# cancel
ex = ThreadPoolExecutor(1)
gate = threading.Event()
a = ex.submit(gate.wait); b = ex.submit(square, 2); c = ex.submit(square, 3)
print(shown(a), shown(b), a.cancel(), b.cancel(), b.cancel(), shown(b), b.cancelled(), b.done(), b.running())
attempt(b.result); attempt(b.exception); attempt(c.result, 0.001); attempt(c.result, timeout=0)
c.add_done_callback(lambda f: print("done", f.result(), threading.current_thread().name))
gate.set(); print(c.result(), a.result())
ex.shutdown()
c.add_done_callback(lambda f: print("at once", f.result()))
print(wait([b, c]).done == {b, c})

# wait
ex = ThreadPoolExecutor(4)
def nap(t, bad=False):
    time.sleep(t)
    if bad: raise KeyError(t)
    return t
fs = [ex.submit(nap, t) for t in (0.01, 0.05, 0.09)]
d, n = wait(fs, return_when=FIRST_COMPLETED); print([f.result() for f in d], len(n))
d, n = wait(fs, timeout=0.06); print(sorted(f.result() for f in d), len(n))
d, n = wait(fs); print(sorted(f.result() for f in d), len(n))
fs = [ex.submit(nap, 0.01, True), ex.submit(nap, 0.05)]
r = wait(fs, return_when=FIRST_EXCEPTION); print(len(r.done), len(r.not_done), type(r).__name__)
attempt(wait, fs + [ex.submit(nap, 0.01)], None, "x")
attempt(lambda: list(as_completed([ex.submit(nap, 0.05), ex.submit(nap, 0.001)], timeout=0.02)))
attempt(lambda: list(ex.map(nap, [0.001, 0.05], timeout=0.01)))
attempt(lambda: list(ex.map(fails, [1, 2])))
it = ex.map(lambda a, b: a + b, [1, 2, 3], [10, 20]); print(next(it), next(it)); attempt(next, it)
with ThreadPoolExecutor(3) as other: print([f.result() for f in as_completed([other.submit(nap, t) for t in (0.09, 0.03, 0.06)])])
ex.shutdown(wait=False); print("not waited")
ex = ThreadPoolExecutor(1); ex.submit(nap, 0.01); x = ex.submit(nap, 1); ex.shutdown(cancel_futures=True); print(shown(x))

# names, start values
def who(): return threading.current_thread().name
ex = ThreadPoolExecutor(2, thread_name_prefix="W"); print(ex.submit(who).result()); ex.shutdown()
ex = ThreadPoolExecutor(2); print(re.sub(r"\d+_", "N_", ex.submit(who).result())); ex.shutdown()
loc = threading.local()
def begin(n): loc.n = n
def look(): return loc.n
with ThreadPoolExecutor(2, initializer=begin, initargs=(5,)) as ex: print([ex.submit(look).result() for _ in range(3)])

# by hand
f = Future(); print(shown(f)); f.set_result(5); attempt(f.set_result, 6); attempt(f.set_exception, ValueError())
f = Future(); print(f.set_running_or_notify_cancel(), shown(f)); f.set_exception(ZeroDivisionError("z")); attempt(f.result); print(shown(f))
f = Future(); f.cancel(); print(f.set_running_or_notify_cancel(), shown(f)); sys.stderr = io.StringIO(); attempt(f.set_running_or_notify_cancel); sys.stderr = sys.__stderr__
f = Future(); attempt(f.result, 0.001)
print(FIRST_COMPLETED, ALL_COMPLETED, FIRST_EXCEPTION, CancelledError, InvalidStateError.__mro__, BrokenExecutor.__mro__, futures.TimeoutError)
print(sorted(concurrent.futures.__all__))

if __name__ == "__main__":
    with ProcessPoolExecutor(2) as ex:
        print(list(ex.map(square, range(5), chunksize=2)), ex.submit(square, 9).result())
        attempt(ex.submit(fails, 3).result)
    attempt(ProcessPoolExecutor, 0)
print("end")
