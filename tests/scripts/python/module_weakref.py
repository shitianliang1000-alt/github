import gc
import weakref

print(gc.isenabled(), gc.disable(), gc.isenabled(), gc.enable(), gc.collect() >= 0, type(gc.get_count()), gc.get_threshold())
class A:
    def __init__(self, v):
        self.v = v

    def m(self):
        return self.v


a = A(5)
w = weakref.ref(a)
print(w() is a, w().v, w == weakref.ref(a), hash(w) == hash(a), type(w).__name__, isinstance(w, weakref.ref))
d = weakref.WeakValueDictionary()
d["x"] = a
print(d["x"].v, len(d), list(d), "x" in d, d.get("y"))
k = weakref.WeakKeyDictionary()
k[a] = 1
print(k[a], len(k), a in k)
s = weakref.WeakSet([a])
print(a in s, len(s), [x.v for x in s])
p = weakref.proxy(a)
print(p.v, p.m())
for x in (5, "a", [], {}, None, (1,)):
    try:
        weakref.ref(x)
    except TypeError as e:
        print("TypeError:", e)
f = weakref.finalize(a, print, "bye", 1)
print(f.alive, f(), f.alive, f())
