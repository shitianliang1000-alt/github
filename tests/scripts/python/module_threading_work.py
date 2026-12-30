# needs threads: who goes on when, with queues, locks, conditions …
import threading, time, queue, random
from collections import deque

def producer(q, n):
    for i in range(n):
        q.put(i)
        time.sleep(0.01)
        print("put", i)
    q.put(None)

def consumer(q):
    while True:
        x = q.get()
        if x is None:
            print("consumer ends")
            break
        time.sleep(0.004)
        print("got", x)

q = queue.Queue()
a = threading.Thread(target=producer, args=(q, 3)); b = threading.Thread(target=consumer, args=(q,))
b.start(); a.start(); a.join(); b.join()

# a pool by hand
jobs = queue.Queue(); done = []
lock = threading.Lock()
def work():
    while True:
        try:
            job = jobs.get(timeout=0.05)
        except queue.Empty:
            return
        with lock:
            done.append(job * job)
        jobs.task_done()
ts = [threading.Thread(target=work, daemon=True) for _ in range(4)]
for t in ts: t.start()
for i in range(100): jobs.put(i)
jobs.join()
print(sorted(done) == [i * i for i in range(100)], jobs.unfinished_tasks, jobs.qsize())
for t in ts: t.join()

# bounded
q = queue.Queue(2)
log = []
def fill():
    for i in range(5):
        q.put(i); log.append("p%d" % i)
t = threading.Thread(target=fill); t.start()
time.sleep(0.01); print(log, q.full())
got = []
for _ in range(5): got.append(q.get()); time.sleep(0.002)
t.join(); print(got, len(log))
try: q.get(timeout=0.01)
except queue.Empty as e: print("Empty", repr(e))
q.put(1); q.put(2)
try: q.put(3, timeout=0.01)
except queue.Full as e: print("Full", repr(e))
try: q.put_nowait(3)
except queue.Full as e: print("Full", repr(e))

# condition
items = deque(); cond = threading.Condition()
def take(name):
    with cond:
        while not items: cond.wait()
        print(name, items.popleft())
ts = [threading.Thread(target=take, args=(f"c{i}",)) for i in range(3)]
for t in ts: t.start()
for x in "xyz":
    with cond: items.append(x); cond.notify()
    time.sleep(0.005)
for t in ts: t.join()

# barrier
bar = threading.Barrier(3, action=lambda: print("all here"))
order = []
def meet(n):
    time.sleep(0.005 * n)
    i = bar.wait()
    order.append(i)
ts = [threading.Thread(target=meet, args=(i,)) for i in range(3)]
for t in ts: t.start()
for t in ts: t.join()
print(sorted(order))

# semaphore: never more than two
now = 0; most = 0
sem = threading.Semaphore(2)
def visit():
    global now, most
    with sem:
        now += 1; most = max(most, now); time.sleep(0.003); now -= 1
ts = [threading.Thread(target=visit) for _ in range(7)]
for t in ts: t.start()
for t in ts: t.join()
print("most", most, now)

# philosophers
forks = [threading.Lock() for _ in range(5)]; meals = [0] * 5
def dine(i):
    first, second = sorted((i, (i + 1) % 5))
    for _ in range(20):
        with forks[first]:
            with forks[second]:
                meals[i] += 1
ts = [threading.Thread(target=dine, args=(i,)) for i in range(5)]
for t in ts: t.start()
for t in ts: t.join()
print(meals)

# time goes by together
start = time.monotonic()
ts = [threading.Thread(target=time.sleep, args=(0.1,)) for _ in range(20)]
for t in ts: t.start()
for t in ts: t.join()
print("about 0.1 s:", 0.09 < time.monotonic() - start < 0.2)
# recursion in a thread
def deep(n): return 0 if n == 0 else 1 + deep(n - 1)
def tries():
    print(deep(900))
    try: deep(5000)
    except RecursionError as e: print(e)
t = threading.Thread(target=tries); t.start(); t.join()
print(deep(900))
# many
res = []
ts = [threading.Thread(target=res.append, args=(i,)) for i in range(500)]
for t in ts: t.start()
for t in ts: t.join()
print(len(res), sum(res))
# a generator used by two threads one after the other
g = (i * i for i in range(10))
t = threading.Thread(target=lambda: print(next(g), next(g))); t.start(); t.join(); print(next(g))
