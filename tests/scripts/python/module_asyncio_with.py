# async with, async for, and what contextlib and inspect have for them.
import asyncio, contextlib, inspect, types, os, tempfile
from contextlib import asynccontextmanager, aclosing, AsyncExitStack

@asynccontextmanager
async def res(name):
    print("open", name)
    await asyncio.sleep(0)
    try:
        yield name.upper()
    except KeyError as e:
        print("handled", repr(e))
    finally:
        print("close", name)

@asynccontextmanager
async def twice():
    yield 1
    yield 2

@asynccontextmanager
async def never():
    if False: yield

@res("deco")
async def deco(a): print("inside", a); return a + 1

@types.coroutine
def old():
    x = yield from asyncio.sleep(0, "slept").__await__()
    return x

async def numbers():
    try:
        for i in range(10):
            yield i
            await asyncio.sleep(0)
    finally:
        print("numbers closed")

class Countdown:
    def __init__(self, n): self.n = n
    def __aiter__(self): return self
    async def __anext__(self):
        if self.n <= 0: raise StopAsyncIteration
        self.n -= 1
        await asyncio.sleep(0)
        return self.n

async def main():
    async with res("a") as a, res("b") as b:
        print(a, b)
    async with res("c"):
        raise KeyError(5)
    try:
        async with res("d"): raise ValueError("v")
    except ValueError as e: print("out", e)
    print(await deco(3), await deco(4))
    for f in (twice, never):
        try:
            async with f() as x: print(x)
        except RuntimeError as e: print(e)
    async with aclosing(numbers()) as g:
        async for x in g:
            if x == 2: break
    print(await old())
    print([x async for x in Countdown(4)], await anext(Countdown(1)), await anext(Countdown(0), "none"))
    async with AsyncExitStack() as st:
        print(await st.enter_async_context(res("x")), st.enter_context(contextlib.nullcontext(4)))
        st.callback(print, "called"); 
        async def later(n): print("later", n)
        st.push_async_callback(later, 3)
    async with contextlib.nullcontext(3) as n: print(n)
    c = main2(); print(inspect.iscoroutine(c), inspect.isawaitable(c), inspect.getcoroutinestate(c)); await c; print(inspect.getcoroutinestate(c))
    print(inspect.iscoroutinefunction(main), asyncio.iscoroutinefunction(main), inspect.isasyncgenfunction(numbers), inspect.isasyncgen(numbers()), asyncio.iscoroutinefunction(print))
    g = numbers(); print(inspect.getasyncgenstate(g)); await anext(g); print(inspect.getasyncgenstate(g)); await g.aclose(); print(inspect.getasyncgenstate(g))
    old_dir = os.getcwd()
    with tempfile.TemporaryDirectory() as t:
        with contextlib.chdir(t): print(os.path.samefile(os.getcwd(), t))
    print(os.getcwd() == old_dir)
    print(isinstance(res("q"), contextlib.AbstractAsyncContextManager))
async def main2(): await asyncio.sleep(0)
asyncio.run(main())
