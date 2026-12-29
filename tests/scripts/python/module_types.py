"""The module types."""
import types


def show(f):
    try:
        print(repr(f()))
    except Exception as e:
        print(type(e).__name__, "|", e)


ns = types.SimpleNamespace(a=1, b="x")
ns.c = [1, 2]
print(ns, ns.a, vars(ns), ns == types.SimpleNamespace(a=1, b="x", c=[1, 2]))
del ns.c
print(ns, hasattr(ns, "c"))
show(lambda: ns.missing)
view = types.MappingProxyType({"a": 1, "b": 2})
print(view, view["a"], list(view), len(view), "a" in view, dict(view), view.get("z", 0))
show(lambda: view.update)
show(lambda: view["z"])


def f():
    yield 1


class C:
    def m(self):
        pass


print(isinstance(f, types.FunctionType), isinstance(lambda: 0, types.LambdaType), isinstance(f(), types.GeneratorType))
print(isinstance(len, types.BuiltinFunctionType), isinstance(C().m, types.MethodType), isinstance(types, types.ModuleType))
print(isinstance(None, types.NoneType), isinstance(..., types.EllipsisType), isinstance(NotImplemented, types.NotImplementedType))
print(isinstance(int | str, types.UnionType), isinstance(list[int], types.GenericAlias), types.UnionType)


def add(ns):
    ns["x"] = 5
    ns["double"] = lambda self: self.x * 2


D = types.new_class("D", (C,), {}, add)
print(D.__name__, D.__mro__, D.x, D().double())
print(types.resolve_bases((list[int], C)), types.get_original_bases(D))
bound = types.MethodType(lambda self, x: (self, x), 5)
print(bound(6), bound.__self__)
m = types.ModuleType("made", "A module.")
m.value = 3
print(m, m.__name__, m.__doc__, m.value)
try:
    raise ValueError("x")
except ValueError as e:
    print(isinstance(e.__traceback__, types.TracebackType), type(e.__traceback__.tb_frame) is types.FrameType)
