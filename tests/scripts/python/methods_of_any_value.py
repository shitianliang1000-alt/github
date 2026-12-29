# The kind of value is only known when the program runs.
def strip(v): return v.strip()
def size(v): return v.bit_length()
def index(v): return v.__index__()
def three(v): return v.to_bytes(3, "big")
def same(v): return v.__eq__(1)

def t(f, v):
    try:
        return f(v)
    except Exception as e:
        return type(e).__name__, str(e)

values = [None, True, False, 5, 2.5, " a ", b" a ", [1], (1,), {"a": 1}, {1}, range(3), 1j, len, ..., 2 ** 70]
for f in (strip, size, index, three, same):
    print(f.__name__, [t(f, v) for v in values], [t(f, v) for v in reversed(values)])
name = None
try:
    name = name.upper()
except AttributeError as e:
    print(e)

class Shown:
    def __repr__(self): return "<shown>"

# Objects that say nothing of their own, in a program that has a __repr__.
for x in (map(str, [1]), zip([1]), iter([1]), enumerate([]), object(), property(), reversed([]), filter(None, [])):
    print(repr(x).split(" at ")[0], str(x).split(" at ")[0], [x][0] is x)
print([Shown()], Shown().__hash__() == hash(Shown), "a".__hash__() == hash("a"), (2.0).__hash__(), True.__hash__(), None.__bool__())

import io, sys
print("now", flush=True)
print("a", "b", sep="-", end="!\n", flush=True)
out = io.StringIO()
print("kept", file=out, flush=True)
print(repr(out.getvalue()))
print("wrong", file=sys.stderr, flush=True)

class Log:
    def __init__(self): self.parts = []
    def write(self, text): self.parts.append(text)
    def flush(self): self.parts.append("flushed")
log = Log()
print("x", 1, file=log, flush=True)
print(log.parts)
