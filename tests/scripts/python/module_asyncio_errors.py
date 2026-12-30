# What goes wrong with async and await, in the words of Python.
import asyncio
class V:
    def __init__(self, x): self.x = x
async def f(): return 1
def report(g):
    try: print("->", g())
    except BaseException as e: print(type(e).__name__ + ":", e)
async def bad1(): await 5
async def bad2():
    async for x in [1]: pass
async def bad3():
    async with open("/dev/null"): pass
async def bad4():
    for x in agen(): pass
async def agen(): yield 1
async def bad5(): await agen()
async def bad6(): return [x async for x in 5]
async def bad7(): await V(1)
class B:
    def __await__(self): return 5
class C:
    def __aiter__(self): return 5
class D:
    def __aiter__(self): return self
    def __anext__(self): return 5
class E:
    async def __aenter__(self): return 1
class F:
    def __aenter__(self): return 5
    def __aexit__(self, *a): return 5
class G:
    async def __aenter__(self): return 1
    def __aexit__(self, *a): return 5
async def bad8(): await B()
async def bad9():
    async for x in C(): pass
async def bad10():
    async for x in D(): pass
async def bad11():
    async with E(): pass
async def bad12():
    async with F(): pass
async def bad13():
    async with G(): pass
async def bad14():
    with G(): pass
async def bad15():
    async with G(): raise ValueError(1)
for b in (bad1, bad2, bad3, bad4, bad5, bad6, bad7, bad8, bad9, bad10, bad11, bad12, bad13, bad14, bad15):
    print(b.__name__, end=" "); report(lambda: asyncio.run(b()))
c = f(); report(lambda: next(c)); report(lambda: c.send(5)); report(lambda: c.send(None)); report(lambda: c.send(None)); report(lambda: asyncio.run(c))
c = f(); report(lambda: list(c)); report(lambda: [x for x in c]); report(lambda: len(c)); report(lambda: c.throw(ValueError("t"))); report(lambda: c.close()); report(lambda: c.throw(ValueError("t")))
g = agen(); report(lambda: next(g)); report(lambda: list(g)); report(lambda: g.asend(5).send(None)); report(lambda: aiter(5)); report(lambda: anext(5)); report(lambda: aiter(g) is g)
a = anext(agen()); report(lambda: a.send(None)); report(lambda: a.send(None))
a = anext(agen()); a.close(); report(lambda: a.send(None))
async def two():
    c = f(); await c; await c
report(lambda: asyncio.run(two()))
async def si(): raise StopIteration(3)
report(lambda: asyncio.run(si()))
async def sai():
    yield 1
    raise StopAsyncIteration(3)
async def usesai():
    async for x in sai(): print(x)
report(lambda: asyncio.run(usesai()))
async def runs():
    c = asyncio.sleep(0); r = c.send(None); print(r)
    try: c.send(None)
    except StopIteration as e: print(repr(e))
report(lambda: asyncio.run(runs()))
print(repr(f)[:15], f.__name__, type(f).__name__)
def gg():
    yield from f()
report(lambda: list(gg()))
c.close(); report(lambda: [*c])
async def reent():
    async def inner(): await t
    t = asyncio.create_task(inner()); await t
try: asyncio.run(reent())
except RuntimeError as e: print(str(e)[:47])
async def badyield():
    class Y:
        def __await__(self): yield 5
    await Y()
report(lambda: asyncio.run(badyield()))
