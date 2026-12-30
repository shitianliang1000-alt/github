# What tracebacks show of async statements.
import traceback
async def bad(x):
    raise ValueError(x)
async def nums():
    yield 1
    raise ValueError("no more")
class R:
    def __init__(self, a, b): self.a, self.b = a, b
    async def __aenter__(self):
        if self.a: raise ValueError("enter")
        return self
    async def __aexit__(self, *args):
        if self.b: raise ValueError("exit")
async def f1():
    async for x in nums():
        y = x
        print(y)
async def f2():
    async for x in nums(): print(x)
async def f3():
    return [x async for x in nums()]
async def f4():
    return [(x,
             5) for y in range(3) async for x in nums()
            if x > 0]
async def f5():
    async for x in 5: pass
async def f6():
    async with R(1, 0) as r: print(r)
async def f7():
    async with R(0, 0) as q, R(0, 1) as r:
        print("in")
async def f8():
    async with R(0, 1) as r:
        1 / 0
async def f9():
    async with R(0, 0) as r:
        1 / 0
async def f10():
    async with R(0, 1) as r:
        return 5
async def f11():
    async with 5 as r:
        return 5
async def f12():
    x = (1 +
         await bad(3))
async def f13():
    await 5
async def f14():
    g = (await bad(x) for x in range(3))
    async for z in g: pass
async def f15():
    for i in range(2):
        async with R(0, i) as r:
            if i == 0: continue
            break
async def f16():
    return {x: await bad(x) for x in range(3)}
async def f17():
    async with R(0, 0):
        raise KeyError("a") from ValueError("b")
async def f18():
    try:
        await bad(1)
    finally:
        await bad(2)
async def f19():
    async for (a, b) in nums(): pass
async def f20():
    async for x in nums(): break
    else: print("no")
    await anext(nums()); g = nums(); await anext(g); await anext(g)
for f in (f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20):
    print("==", f.__name__)
    try:
        f().send(None)
    except StopIteration as e: print("->", e.value)
    except Exception: print(traceback.format_exc())
