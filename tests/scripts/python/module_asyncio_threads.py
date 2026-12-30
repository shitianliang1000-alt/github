# needs threads: asyncio, contexts and logging with several threads
import asyncio, contextvars, decimal, logging, sys, threading, time
from concurrent.futures import ThreadPoolExecutor

def work(n):
    time.sleep(0.2)
    return n * n, threading.current_thread().name.split("_")[0]
def bad(): raise ValueError("bad")

async def main():
    loop = asyncio.get_running_loop()
    begin = time.monotonic()
    print(await asyncio.gather(*(asyncio.to_thread(work, i) for i in range(4))))
    print(time.monotonic() - begin < 0.6)
    print(await loop.run_in_executor(None, work, 5))
    with ThreadPoolExecutor(2, "mine") as ex:
        print(await loop.run_in_executor(ex, work, 6))
        f = ex.submit(work, 7)
        print(await asyncio.wrap_future(f))
    try: await asyncio.to_thread(bad)
    except ValueError as e: print("caught", e)
    ticks = []
    async def tick():
        while len(ticks) < 3: ticks.append(1); await asyncio.sleep(0.003)
    t = asyncio.create_task(tick()); await asyncio.to_thread(time.sleep, 0.03); print(len(ticks))
    ev = asyncio.Event()
    threading.Timer(0.01, lambda: loop.call_soon_threadsafe(ev.set)).start()
    await ev.wait(); print("event")
    try: await asyncio.wait_for(asyncio.to_thread(time.sleep, 0.05), 0.01)
    except TimeoutError: print("too late")
    var.set("main"); print(await asyncio.to_thread(var.get))
var = contextvars.ContextVar("var", default="none")
asyncio.run(main())

# a loop in another thread
loop = asyncio.new_event_loop()
t = threading.Thread(target=loop.run_forever, daemon=True); t.start()
async def add(a, b): await asyncio.sleep(0.01); return a + b
f = asyncio.run_coroutine_threadsafe(add(1, 2), loop); print(f.result(1), type(f).__module__)
async def fails(): raise KeyError("k")
try: asyncio.run_coroutine_threadsafe(fails(), loop).result()
except KeyError as e: print("KeyError", e)
f = asyncio.run_coroutine_threadsafe(asyncio.sleep(5), loop); time.sleep(0.005); print(f.cancel(), f.cancelled())
loop.call_soon_threadsafe(loop.stop); t.join(); print(loop.is_running(), t.is_alive()); loop.close()

# contexts
var.set("first")
def look(): print(var.get(), decimal.getcontext().prec); decimal.getcontext().prec = 5; var.set("other")
t = threading.Thread(target=look); t.start(); t.join(); print(var.get(), decimal.getcontext().prec)
def third():
    r = []
    for _ in range(3):
        with decimal.localcontext() as c:
            c.prec = 3; time.sleep(0.001); r.append(decimal.Decimal(1) / 3)
    res.append(r)
res = []
ts = [threading.Thread(target=third) for _ in range(3)]
for t in ts: t.start()
print([decimal.Decimal(1) / 3 for _ in range(2)]); [t.join() for t in ts]; print(res)

# logging
logging.basicConfig(stream=sys.stdout, format="%(threadName)s %(levelname)s %(message)s", level=logging.INFO)
logging.info("here")
t = threading.Thread(target=lambda: logging.warning("there"), name="T1"); t.start(); t.join()
class H(logging.Handler):
    def emit(self, r): seen.append((r.thread == threading.get_ident(), r.threadName))
seen = []; logging.getLogger().addHandler(H()); logging.error("x")
def rename(): threading.current_thread().name = "R"; logging.error("y")
t = threading.Thread(target=rename); t.start(); t.join(); print(seen)
