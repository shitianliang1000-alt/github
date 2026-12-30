# Programs made at random: tasks that wait, cancel each other, fail and clean
# up. Every line that they write has to come in the order of Python.
# With arguments: the first program, the one behind the last, and `v` for all
# lines.
import asyncio, random, sys, io, os
from contextlib import asynccontextmanager, aclosing

class Oops(Exception): pass

class Ordered(dict):
    def add(self, x): self[x] = True
    def discard(self, x): self.pop(x, None)

def group():
    g = asyncio.TaskGroup()
    # In Python the tasks of a group are in a set, in no order.
    if isinstance(g._tasks, set): g._tasks = Ordered()
    return g

out = []
def log(*a): out.append(" ".join(str(x) for x in a))

class World:
    def __init__(self, seed):
        self.r = random.Random(seed)
        self.count = 0
        self.left = 160
    def start(self):
        r = self.r
        self.locks = [asyncio.Lock() for _ in range(2)]
        self.sems = [asyncio.Semaphore(r.randint(0, 2)), asyncio.BoundedSemaphore(2)]
        self.events = [asyncio.Event() for _ in range(2)]
        self.conds = [asyncio.Condition() for _ in range(2)]
        self.queues = [asyncio.Queue(r.randint(0, 2)), asyncio.LifoQueue(2), asyncio.PriorityQueue(1)]
        self.bars = [asyncio.Barrier(2)]
        self.tasks = []

def name():
    return asyncio.current_task().get_name()

def show(x):
    if isinstance(x, BaseException):
        if isinstance(x, BaseExceptionGroup):
            return f"{type(x).__name__}({x.message!r}, [{', '.join(show(y) for y in x.exceptions)}])"
        return repr(x)
    if isinstance(x, (list, tuple)): return "[" + ", ".join(show(y) for y in x) + "]"
    return repr(x)

async def agen(w, n, me):
    try:
        for i in range(n):
            if w.r.random() < .3: await asyncio.sleep(0)
            got = yield i
            if got is not None: log(me, "sent", got)
            if w.r.random() < .1: raise Oops("agen")
    except GeneratorExit:
        log(me, "gen exit"); raise
    except asyncio.CancelledError:
        log(me, "gen cancelled"); raise
    finally:
        log(me, "gen end")
        if w.r.random() < .3: await asyncio.sleep(0); log(me, "gen end 2")

@asynccontextmanager
async def ctx(w, me, eat):
    log(me, "enter"); await asyncio.sleep(0)
    try:
        yield w.r.randint(0, 9)
    except Oops as e:
        log(me, "ctx caught", show(e))
        if not eat: raise
    finally:
        log(me, "leave")
        if w.r.random() < .5: await asyncio.sleep(0)

async def body(w, depth, me):
    r = w.r
    for step in range(r.randint(1, 5)):
        w.left -= 1
        if w.left < 0: return "tired"
        op = r.randrange(27)
        log(me, "op", op)
        if op <= 2:
            for _ in range(r.randint(1, 3)): await asyncio.sleep(0)
        elif op == 3:
            l = r.choice(w.locks)
            async with l:
                log(me, "locked", l.locked())
                if depth < 3: log(me, show(await body(w, depth + 1, me + ".")))
        elif op == 4:
            s = r.choice(w.sems)
            async with s:
                log(me, "sem", s.locked(), s._value)
                await asyncio.sleep(0)
        elif op == 5:
            w.sems[0].release(); log(me, "released", w.sems[0]._value)
        elif op == 6:
            e = r.choice(w.events); e.set(); log(me, "set")
        elif op == 7:
            e = r.choice(w.events); e.clear(); log(me, "clear")
        elif op == 8:
            e = r.choice(w.events); log(me, "wait", e.is_set()); log(me, await e.wait())
        elif op == 9:
            q = r.choice(w.queues); x = r.randint(0, 9); log(me, "put", x, q); await q.put(x); log(me, "has put", q)
        elif op == 10:
            q = r.choice(w.queues); log(me, "get", q); x = await q.get(); log(me, "got", x, q)
            if r.random() < .6:
                try: q.task_done()
                except ValueError as e: log(me, show(e))
        elif op == 11:
            q = r.choice(w.queues)
            try:
                if r.random() < .5: q.put_nowait(5)
                else: log(me, q.get_nowait())
            except (asyncio.QueueFull, asyncio.QueueEmpty) as e: log(me, show(e))
        elif op == 12:
            c = r.choice(w.conds)
            async with c:
                if r.random() < .5:
                    log(me, "notify"); c.notify(r.randint(1, 2))
                else:
                    log(me, "cwait"); log(me, await c.wait())
        elif op in (13, 14, 15) and depth < 3:
            ts = [spawn(w, depth + 1) for _ in range(r.randint(1, 3))]
            if r.random() < .5: await asyncio.sleep(0)
            how = r.randrange(6)
            log(me, "children", [t.get_name() for t in ts], how)
            if how == 0:
                for t in ts: log(me, "child", show(await t))
            elif how == 1:
                log(me, show(await asyncio.gather(*ts, return_exceptions=r.random() < .5)))
            elif how == 2:
                done, pend = await asyncio.wait(ts, return_when=r.choice([asyncio.FIRST_COMPLETED, asyncio.FIRST_EXCEPTION, asyncio.ALL_COMPLETED]))
                log(me, sorted(t.get_name() for t in done), sorted(t.get_name() for t in pend))
                for t in ts:
                    if t in done and not t.cancelled(): log(me, show(t.exception()))
                    if t in pend: log(me, "cancels", t.cancel("m"))
            elif how == 3:
                t = r.choice(ts); log(me, "cancel", t.get_name(), t.cancel(*r.choice([(), ("why",)])), t.cancelling())
                try: await t
                except asyncio.CancelledError as e: log(me, "was cancelled", show(e), t.cancelled())
            elif how == 4:
                try: log(me, show(await asyncio.shield(ts[0])))
                except asyncio.CancelledError as e: log(me, "shield", show(e)); raise
            else:
                t = r.choice(ts); log(me, show(await asyncio.wait_for(t, r.choice([None, 0]))))
        elif op == 16 and depth < 3:
            async with group() as g:
                for _ in range(r.randint(1, 3)):
                    w.count += 1
                    g.create_task(run(w, depth + 1), name=f"g{w.count}")
                if r.random() < .5: log(me, show(await body(w, depth + 1, me + "+")))
            log(me, "group done")
        elif op == 17:
            async with aclosing(agen(w, r.randint(0, 3), me)) as g:
                async for x in g:
                    log(me, "x", x)
                    if r.random() < .2: break
        elif op == 18:
            async with aclosing(agen(w, 3, me)) as g:
                log(me, await anext(g, "none")); log(me, await g.asend(r.randint(1, 9)))
                if r.random() < .5:
                    try: log(me, await g.athrow(Oops("thrown")))
                    except Oops as e: log(me, show(e))
        elif op == 19:
            async with ctx(w, me, r.random() < .5) as v:
                log(me, "in ctx", v)
                if r.random() < .5: raise Oops(f"in ctx {v}")
                if r.random() < .3: continue
        elif op == 20:
            raise Oops(f"from {me}")
        elif op == 21:
            f = asyncio.get_running_loop().create_future()
            def cb(f): log(me, "callback", show(f.exception() or f.result()) if not f.cancelled() else "cancelled")
            f.add_done_callback(cb)
            k = r.randrange(3)
            asyncio.get_running_loop().call_soon(*[(f.set_result, 5), (f.set_exception, Oops("fut")), (f.cancel, "c")][k])
            log(me, await f)
        elif op == 22:
            try: await asyncio.wait_for(w.bars[0].wait(), None)
            except asyncio.BrokenBarrierError as e: log(me, show(e)); await w.bars[0].reset()
        elif op == 23:
            async with asyncio.timeout(None) as t:
                if r.random() < .5: t.reschedule(asyncio.get_running_loop().time() - 1)
                await asyncio.sleep(0); await asyncio.sleep(0); await asyncio.sleep(0)
            log(me, t.expired())
        elif op == 24:
            c = asyncio.current_task(); 
            if r.random() < .3: log(me, "self cancel", c.cancel(), c.cancelling())
            if r.random() < .5: log(me, "uncancel", c.uncancel())
        elif op == 25 and w.tasks:
            t = r.choice(w.tasks); log(me, "cancels", t.get_name(), t.cancel(), t.done())
        elif op == 26:
            ts = [asyncio.sleep(0, i) for i in range(2)]
            log(me, sorted([await c for c in asyncio.as_completed(ts)]))
    return r.randint(0, 9)

async def run(w, depth):
    me = name()
    log(me, "starts")
    how = w.r.randrange(4)
    try:
        if how == 0:
            return await body(w, depth, me)
        try:
            x = await body(w, depth, me)
            log(me, "result", show(x))
            return x
        except Oops as e:
            log(me, "caught", show(e))
            if how == 1: raise
        except asyncio.CancelledError as e:
            log(me, "cancelled", show(e), asyncio.current_task().cancelling())
            if how != 3: raise
        except TimeoutError as e:
            log(me, "timeout", show(e))
        except BaseExceptionGroup as e:
            log(me, "group", show(e)); 
    finally:
        log(me, "ends")

def spawn(w, depth):
    w.count += 1
    t = asyncio.create_task(run(w, depth), name=f"t{w.count}")
    w.tasks.append(t)
    return t

async def main(w):
    w.start()
    for _ in range(w.r.randint(1, 4)): spawn(w, 0)
    for _ in range(150): await asyncio.sleep(0)
    for t in w.tasks:
        if not t.done(): log("main cancels", t.get_name(), t.cancel())
    for _ in range(60): await asyncio.sleep(0)
    for t in w.tasks:
        if not t.done(): log("still on", t.get_name(), t.cancel())
        elif t.cancelled(): log(t.get_name(), "cancelled")
        else: log(t.get_name(), show(t.exception()) if t.exception() else show(t.result()))
    for _ in range(20): await asyncio.sleep(0)
    keep.append((w, asyncio.all_tasks()))

keep = []
def handler(loop, context):
    log("handler", context["message"], show(context.get("exception")))

first, last = (int(sys.argv[1]), int(sys.argv[2])) if len(sys.argv) > 2 else (0, 80)
for seed in range(first, last):
    out.clear()
    w = World(seed)
    loop = asyncio.new_event_loop()
    loop.set_exception_handler(handler)
    try: loop.run_until_complete(main(w))
    except BaseException as e: log("END", show(e))
    if len(sys.argv) > 3: print("\n".join(out))
    h = 0
    for line in out:
        for c in line: h = (h * 31 + ord(c)) % 1000000007
    print(seed, len(out), h)
