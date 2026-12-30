class Animal:
    kind = "animal"
    def __init__(self, name):
        self.name = name
    def speak(self):
        return self.name + " makes a sound"
    def __repr__(self):
        return f"Animal({self.name!r})"

class Dog(Animal):
    def __init__(self, name, age):
        super().__init__(name)
        self.age = age
    def speak(self):
        return super().speak() + ": woof"
    @property
    def old(self):
        return self.age > 10
    @staticmethod
    def make():
        return Dog("new", 0)
    @classmethod
    def named(cls, name):
        return cls(name, 1)

d = Dog("Rex", 12)
print(d, d.speak(), d.old, d.kind, Dog.kind, isinstance(d, Animal))
print(Dog.make().name, Dog.named("Bo").age)
try:
    d.nothing
except AttributeError as e:
    print("AttributeError:", e)
try:
    1 / 0
except ZeroDivisionError as e:
    print("caught", e)
except Exception:
    print("no")
else:
    print("else")
finally:
    print("finally")

def g():
    try:
        return "a"
    finally:
        print("fin")
print(g())

class Ctx:
    def __enter__(self):
        print("enter")
        return self
    def __exit__(self, t, v, tb):
        print("exit", t, v)
        return True
with Ctx() as c:
    print("in")
    raise ValueError("oops")
print("after")
class V:
    def __init__(self, x): self.x = x
    def __add__(self, o): return V(self.x + o.x)
    def __eq__(self, o): return self.x == o.x
    def __lt__(self, o): return self.x < o.x
    def __str__(self): return f"<{self.x}>"
    def __len__(self): return self.x
    def __getitem__(self, i): return i * 2
    def __call__(self, *a): return a
print(V(1) + V(2), V(1) == V(1), V(1) != V(2), V(1) < V(2), len(V(5)), V(1)[4], V(0)(1, 2), bool(V(0)))


# Classes made from built-in types.
class Whole(int): pass
class Point(float):
    def twice(self): return Point(self * 2)
class Text(str): pass
class Pair(tuple): pass
print(Whole(10**15), Whole(2**62), Whole(-5), Point(2.5), repr(Point(1e300)), [Point(0.5)], Point(2.5).twice())
print(f"{Point(2.5):.2f}", "%s %r" % (Point(1), Whole(2)), {Whole(3): Point(4)}, Text("a"), Pair((1, 2)), max(Whole(3), Whole(9)), sum([Point(1.5), Point(2)]), -Whole(10**12), bool(Whole(0)), type(Whole(3) + Whole(4)))
print(sorted({"a": 1, "b": 2}.keys() - ["a"]), sorted(["a", "c"] | {"b": 1}.keys()), {"a": 1}.items() & [("a", 1)])
