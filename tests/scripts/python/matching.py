# match
def m(x):
    match x:
        case 0:
            return "zero"
        case 1 | 2 | 3:
            return "small"
        case int(n) if n > 100:
            return f"big {n}"
        case int():
            return "int"
        case "hello":
            return "greeting"
        case str() as s:
            return "str " + s
        case []:
            return "empty"
        case [a]:
            return f"one {a}"
        case [a, b]:
            return f"two {a} {b}"
        case [a, *rest]:
            return f"many {a} {rest}"
        case {"type": "point", "x": x, "y": y}:
            return f"point {x} {y}"
        case {"k": v, **rest}:
            return f"dict {v} {rest}"
        case None:
            return "none"
        case True | False:
            return "bool"
        case float(f):
            return f"float {f}"
        case _:
            return "other"
for v in [0, 2, 500, 50, "hello", "x", [], [1], [1, 2], [1, 2, 3], {"type": "point", "x": 1, "y": 2}, {"k": 1, "l": 2}, None, 2.5, {1}, (1, 2), True]:
    print(v, "->", m(v))

class Point:
    __match_args__ = ("x", "y")
    def __init__(self, x, y):
        self.x = x
        self.y = y
def where(p):
    match p:
        case Point(0, 0):
            return "origin"
        case Point(x, 0):
            return f"x axis {x}"
        case Point(x=0, y=y):
            return f"y axis {y}"
        case Point(x, y) if x == y:
            return "diagonal"
        case Point():
            return "somewhere"
        case _:
            return "no point"
for p in [Point(0, 0), Point(3, 0), Point(0, 4), Point(5, 5), Point(1, 2), 7]:
    print(where(p))

class Color:
    RED = 1
    BLUE = 2
def c(x):
    match x:
        case Color.RED: return "red"
        case Color.BLUE: return "blue"
        case (Color.RED, y) | (y, Color.RED): return f"pair {y}"
        case {"a": [1, {"b": z}]}: return z
        case "a" "b": return "ab"
        case -1: return "minus"
        case -1.5: return "minus point"
        case 1+2j: return "complex"
        case b"x": return "bytes"
        case [[x, y], z]: return (x, y, z)
print([c(v) for v in [1, 2, (1, 5), (6, 1), {"a": [1, {"b": "deep"}]}, "ab", -1, -1.5, 1+2j, b"x", [[1, 2], 3], 99]])
def f(command):
    match command.split():
        case ["go", ("north" | "south") as d]:
            return "going " + d
        case ["get", obj, *others] if others:
            return obj, others
        case ["quit"]:
            return "bye"
        case [first, *_, last]:
            return first + ".." + last
        case _:
            return None
print(f("go north"), f("go west"), f("get a b c"), f("quit"), f("a b c d"), f("x"), f(""))
