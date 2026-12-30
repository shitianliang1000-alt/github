# Many things at a time: tasks, waiting, queues, locks, cancelling.
import asyncio
import time

async def work(name, delay):
    print(name, "starts")
    await asyncio.sleep(delay)
    print(name, "ends")
    return name.upper()

async def fail(delay):
    await asyncio.sleep(delay)
    raise ValueError("bad " + str(delay))

async def main():
    t = time.perf_counter()
    print(await asyncio.gather(work("a", .03), work("b", .01), work("c", .02)))
    print(time.perf_counter() - t >= 0.03)
    t1 = asyncio.create_task(work("d", .01), name="first")
    t2 = asyncio.create_task(work("e", .03))
    print(t1.get_name(), t2.get_name(), t1.done())
    print(await t1, await t2, t1.done(), t1.result())
    try:
        await asyncio.gather(work("f", .03), fail(.01))
    except ValueError as e:
        print("caught", e)
    print(await asyncio.gather(fail(.01), work("g", .03), return_exceptions=True))
    try:
        await asyncio.wait_for(work("h", 1), timeout=.01)
    except asyncio.TimeoutError as e:
        print("timeout", repr(e))
    done, pending = await asyncio.wait([asyncio.create_task(work("i", .01)), asyncio.create_task(work("j", .5))], timeout=.05)
    print(len(done), len(pending))
    for p in pending:
        p.cancel()
        try: await p
        except asyncio.CancelledError: print("cancelled")
    # as_completed starts them in no order.
    for c in asyncio.as_completed([asyncio.sleep(.03, "k"), asyncio.sleep(.01, "l")]):
        print(await c)
    async for c in asyncio.as_completed([asyncio.sleep(.03, "m"), asyncio.sleep(.01, "n")]):
        print(c.result())
    async with asyncio.TaskGroup() as g:
        x = g.create_task(work("o", .03)); y = g.create_task(work("p", .01))
    print(x.result(), y.result())
    try:
        async with asyncio.TaskGroup() as g:
            g.create_task(work("q", .5)); g.create_task(fail(.01))
    except ExceptionGroup as e:
        print("group", e.exceptions)
    try:
        async with asyncio.timeout(.01) as cm:
            await work("r", 1)
    except TimeoutError:
        print("timeout", cm.expired())
    print(await asyncio.to_thread(sum, [1, 2, 3]))
    print(await asyncio.shield(work("s", .001)))
    print(await asyncio.sleep(0, "x"))
    print(len(asyncio.all_tasks()), asyncio.current_task().get_name())

asyncio.run(main())


async def producer(q, n, name):
    for i in range(n):
        await asyncio.sleep(0)
        await q.put((name, i))
        print("put", name, i, q.qsize())
    await q.put(None)

async def consumer(q, name):
    while True:
        item = await q.get()
        if item is None:
            q.task_done(); break
        print(name, "got", item)
        await asyncio.sleep(0)
        q.task_done()

async def main2():
    q = asyncio.Queue(maxsize=2)
    await asyncio.gather(producer(q, 4, "p"), consumer(q, "c"))
    await q.join()
    lock = asyncio.Lock()
    async def critical(n):
        async with lock:
            print("in", n, lock.locked())
            await asyncio.sleep(0)
            print("out", n)
    await asyncio.gather(*(critical(i) for i in range(3)))
    sem = asyncio.Semaphore(2)
    now = 0
    async def limited(n):
        nonlocal now
        async with sem:
            now += 1
            print("now", now, n)
            await asyncio.sleep(0)
            now -= 1
    await asyncio.gather(*(limited(i) for i in range(5)))
    ev = asyncio.Event()
    async def waiter(n):
        print("waits", n); await ev.wait(); print("goes", n)
    ts = [asyncio.create_task(waiter(i)) for i in range(3)]
    await asyncio.sleep(0); print("set"); ev.set(); await asyncio.gather(*ts)
    cond = asyncio.Condition()
    items = []
    async def take(n):
        async with cond:
            await cond.wait_for(lambda: items)
            print("took", n, items.pop())
    ts = [asyncio.create_task(take(i)) for i in range(3)]
    for i in range(3):
        await asyncio.sleep(0)
        async with cond:
            items.append(i); cond.notify()
    await asyncio.gather(*ts)
    b = asyncio.Barrier(3)
    async def meet(n):
        
        for _ in range(3 * n): await asyncio.sleep(0)
        print("before", n); p = await b.wait(); print("after", n, p)
    async def nothing(n): pass
    await asyncio.gather(*(meet(i) for i in range(3)))
    pq = asyncio.PriorityQueue()
    for x in [3, 1, 2]: pq.put_nowait(x)
    print([pq.get_nowait() for _ in range(3)])
    lq = asyncio.LifoQueue()
    for x in [3, 1, 2]: await lq.put(x)
    print([await lq.get() for _ in range(3)])
    try: lq.get_nowait()
    except asyncio.QueueEmpty as e: print("empty", repr(e))
    try: q.put_nowait(1); q.put_nowait(2); q.put_nowait(3)
    except asyncio.QueueFull as e: print("full", repr(e))
    print(q)
    q.shutdown()
    try: await q.put(3)
    except asyncio.QueueShutDown as e: print(repr(e))
    print(await q.get(), await q.get())
    try: await q.get()
    except asyncio.QueueShutDown as e: print(repr(e))
asyncio.run(main2())

async def bad(): raise ValueError("oops")
async def slow():
    try: await asyncio.sleep(10)
    except asyncio.CancelledError: print("slow cancelled"); raise
    finally: print("slow cleanup")
async def main4():
    t = asyncio.create_task(slow())
    await asyncio.sleep(0)
    t.cancel("stop it")
    try: await t
    except asyncio.CancelledError as e: print(repr(e), t.cancelled(), t)
    loop = asyncio.get_running_loop()
    f = loop.create_future(); loop.call_later(0.001, f.set_result, 7); print(await f, f)
    h = loop.call_later(5, print, "never"); h.cancel(); print(h.cancelled())
    loop.call_soon(print, "soon"); print("before"); await asyncio.sleep(0)
    try: f.set_result(3)
    except asyncio.InvalidStateError as e: print(repr(e))
    g = loop.create_future()
    try: g.result()
    except asyncio.InvalidStateError as e: print(repr(e))
    try: g.exception()
    except asyncio.InvalidStateError as e: print(repr(e))
    g.cancel()
    try: g.result()
    except asyncio.CancelledError as e: print(repr(e))
    t = asyncio.create_task(bad())
    await asyncio.sleep(0)
    print(t.done(), repr(t.exception()))
    try: t.result()
    except ValueError as e: print(e)
    print(loop.time() > 0, loop.is_running(), loop.is_closed())
    asyncio.create_task(slow())
    await asyncio.sleep(0)
    return "end"
print(asyncio.run(main4()))
try: asyncio.run(bad())
except ValueError as e: print("run raised", e)
loop = asyncio.new_event_loop()
print(loop.run_until_complete(asyncio.sleep(0, 3)))
asyncio.set_event_loop(loop)
print(loop.run_until_complete(asyncio.gather(asyncio.sleep(0, 1), asyncio.sleep(0, 2))))
async def st(): loop.stop(); await asyncio.sleep(1)
try: loop.run_until_complete(st())
except RuntimeError as e: print(e)
loop.call_soon(loop.stop); loop.run_forever(); loop.close()
c = asyncio.sleep(0)
try: loop.run_until_complete(c)
except RuntimeError as e: print(e)
c.close()
with asyncio.Runner() as r:
    print(r.run(asyncio.sleep(0, "r1")), r.run(asyncio.sleep(0, "r2")))
async def inner():
    c = main4()
    try: asyncio.run(c)
    except RuntimeError as e: print(e)
    c.close()
asyncio.run(inner())
for x in (5, main4):
    try: asyncio.run(x)
    except (ValueError, TypeError) as e: print(type(e).__name__, str(e)[:30])

async def a(m):
    f = asyncio.get_running_loop().create_future()
    asyncio.get_running_loop().call_soon(f.cancel, m)
    await f
async def b(): await asyncio.sleep(10)
async def main5():
    ta, tb = asyncio.create_task(a("c")), asyncio.create_task(b())
    async def outer():
        try: await asyncio.gather(ta, tb, return_exceptions=True)
        except asyncio.CancelledError as e: print("outer", repr(e)); raise
    t = asyncio.create_task(outer())
    for _ in range(5): await asyncio.sleep(0)
    print(ta.cancelled(), tb.done())
    t.cancel()
    try: await t
    except asyncio.CancelledError as e: print("main", repr(e), repr(e.__context__))
    for x in (ta, tb, t):
        try: x.result()
        except asyncio.CancelledError as e: print(repr(e))
        try: x.result()
        except asyncio.CancelledError as e: print(repr(e))
        try: await x
        except asyncio.CancelledError as e: print(repr(e))
    tb = asyncio.create_task(b()); await asyncio.sleep(0); tb.cancel("m1"); tb.cancel("m2")
    try: await tb
    except asyncio.CancelledError as e: print(repr(e))
    tb = asyncio.create_task(b()); await asyncio.sleep(0); tb.cancel("m1"); tb.cancel()
    try: await tb
    except asyncio.CancelledError as e: print(repr(e))
    try: await tb
    except asyncio.CancelledError as e: print(repr(e))
asyncio.run(main5())

async def a(m):
    f = asyncio.get_running_loop().create_future()
    asyncio.get_running_loop().call_soon(f.cancel, m)
    await f
async def b(how):
    if how: await asyncio.Queue().get()
    else: await asyncio.sleep(10)
async def main6():
  for how in range(8):
    ta, tb, tc = asyncio.create_task(a("c")), asyncio.create_task(b(how & 1)), asyncio.create_task(asyncio.sleep(0, 1))
    async def outer():
        try: await asyncio.gather(*((tb, tc, ta) if how & 2 else (ta, tb, tc)), return_exceptions=True)
        except asyncio.CancelledError as e: print("outer", repr(e)); raise
    t = asyncio.create_task(outer())
    for _ in range(5): await asyncio.sleep(0)
    t.cancel()
    if how & 4: tb.cancel()
    try: await t
    except asyncio.CancelledError as e: print(how, "main", repr(e), repr(e.__context__))
asyncio.run(main6())
