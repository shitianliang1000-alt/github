# Functions with async, run by a small loop of the program's own.
import types
async def f(x):
    return x * 2
async def g(n):
    t = 0
    for i in range(n):
        t += await f(i)
    return t
class Wait:
    def __init__(self, v): self.v = v
    def __await__(self):
        got = yield self.v
        return (self.v, got)
async def h():
    a = await Wait(1)
    print("got", a)
    b = await Wait(2)
    return [a, b, await g(4)]
def run(c):
    out = []
    v = None
    while True:
        try: x = c.send(v)
        except StopIteration as e: return out, e.value
        out.append(x); v = x * 10
print(run(g(5)))
print(run(h()))
async def agen(n):
    for i in range(n):
        got = yield i
        if got: print("sent", got)
        await Wait(i)
async def main():
    async for x in agen(3):
        print("x", x)
    else:
        print("no more")
    r = [x async for x in agen(4) if x % 2]
    s = {x: await f(x) for x in range(3)}
    t = {await f(x) for x in range(3)}
    u = [(x, y) async for x in agen(2) for y in range(2)]
    v = [await f(x) + await f(y) for x in range(2) for y in [x, 5] if await f(x) >= 0]
    print(r, s, t, u, v)
    w = (await f(x) for x in range(3))
    print([z async for z in w])
    return "done"
print(run(main()))
c = f(1); print(type(c), type(agen(1)), c.__name__, f.__code__.co_flags & 0x280, agen.__code__.co_flags & 0x280); c.close()
class CM:
    def __init__(self, n, eat=False): self.n = n; self.eat = eat
    async def __aenter__(self):
        print("enter", self.n); await Wait(7); return self.n
    async def __aexit__(self, *a):
        print("exit", self.n, a[0], a[1]); await Wait(8); return self.eat
async def w1():
    async with CM("a") as a, CM("b", True) as b:
        print(a, b)
        raise ValueError("x")
    print("after")
    async with CM("c") as c:
        return c
async def w2():
    for i in range(3):
        async with CM(i):
            if i == 0: continue
            if i == 1: break
    try:
        async with CM("z"):
            1 / 0
    except ZeroDivisionError as e:
        print("caught", e)
    return 5
print(run(w1())); print(run(w2()))
