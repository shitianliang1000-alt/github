# The objects of unittest.mock: what they take, give and remember, and what their assertions say.
import re
from unittest.mock import (Mock, MagicMock, NonCallableMock, AsyncMock, PropertyMock, call, ANY, DEFAULT, sentinel,
                           mock_open, create_autospec, seal, patch, NonCallableMagicMock)

def ids(x):
    return re.sub(r"id='\d+'", "id='…'", str(x))

def tell(f):
    try:
        print("→", ids(f()))
    except BaseException as e:
        print("!", type(e).__name__ + ":", ids(e))
        if e.__cause__ is not None:
            print("   from", type(e.__cause__).__name__, ids(e.__cause__))

m = Mock()
tell(lambda: m)
tell(lambda: m.a)
tell(lambda: m.a.b.c)
tell(lambda: m())
tell(lambda: m().x)
tell(lambda: m.a.b(1).c(2))
tell(lambda: Mock(name="nice"))
tell(lambda: Mock(name="nice").x.y)
tell(lambda: Mock(name="nice")())
tell(lambda: MagicMock())
tell(lambda: MagicMock(spec=int))
tell(lambda: Mock(spec_set=dict))
tell(lambda: MagicMock(name="hello", spec=str))

m = Mock(return_value=3)
print(m(1, 2, a=3), m.called, m.call_count, m.call_args, m.call_args_list)
m("x")
print(m.call_args_list, m.mock_calls)
print(m.call_args == call("x"), m.call_args == (("x",),), m.call_args == (("x",), {}), m.call_args[0], m.call_args[1], m.call_args.args, m.call_args.kwargs)
tell(lambda: m.assert_called_with(1))
tell(lambda: m.assert_called_with("x"))
tell(lambda: m.assert_called_once())
tell(lambda: m.assert_called_once_with("x"))
tell(lambda: m.assert_not_called())
tell(lambda: m.assert_any_call(1, 2, a=3))
tell(lambda: m.assert_any_call(1, 2))
tell(lambda: m.assert_has_calls([call(1, 2, a=3), call("x")]))
tell(lambda: m.assert_has_calls([call("x"), call(1, 2, a=3)]))
tell(lambda: m.assert_has_calls([call("x"), call(1, 2, a=3)], any_order=True))
tell(lambda: m.assert_has_calls([call("x"), call(5)], any_order=True))
n = Mock(name="greeting")
tell(lambda: n.assert_called())
tell(lambda: n.assert_called_with(1, b=2))
tell(lambda: n.assert_called_once())
tell(lambda: n.assert_called_once_with())
tell(lambda: n.assert_any_call())
tell(lambda: n.assert_not_called())
tell(lambda: n.assert_foo())
tell(lambda: n.asert_called())
tell(lambda: n.called_with(1))
tell(lambda: n.called_once)

m = Mock()
m.side_effect = [1, 2, KeyError("three")]
tell(m); tell(m); tell(m); tell(m)
m.side_effect = ValueError("no")
tell(m)
m.side_effect = ValueError
tell(m)
m.side_effect = lambda x: x * 2
tell(lambda: m(4))
m.side_effect = lambda x: DEFAULT
m.return_value = "usual"
tell(lambda: m(4))
m.side_effect = None
tell(lambda: m(4))

m = Mock()
m.connect("host", port=5).cursor().execute("select")
m.close()
print(m.mock_calls)
print(m.method_calls)
print(m.connect.mock_calls)
print(m.mock_calls == [call.connect("host", port=5), call.connect().cursor(), call.connect().cursor().execute("select"), call.close()])
print(call.connect("host", port=5).cursor().execute("select").call_list() == m.mock_calls[:3])
print(call.a.b(1).c(x=2), call(1)(2), call.a, call.a.b, call, repr(call.a().b))
print(call(1, a=2), call.foo(1) == ("foo", (1,)), call.foo() == ("foo",), call() == (), call(1) == ((1,),), call(a=1) == ({"a": 1},), call(1) == call(2))

m.configure_mock(**{"a.b.return_value": 7, "c.side_effect": KeyError("k"), "d": 5})
tell(lambda: m.a.b()); tell(lambda: m.c()); tell(lambda: m.d)
m = Mock(**{"method.return_value": 3, "other.side_effect": KeyError})
tell(lambda: m.method()); tell(lambda: m.other())
m.reset_mock()
print(m.mock_calls, m.method.called, m.method())
m = Mock(x=1, y="two")
print(m.x, m.y)
del m.x
tell(lambda: m.x)
print(hasattr(m, "x"), hasattr(m, "z"))

class Thing:
    """A thing."""
    size = 5
    def __init__(self, a, b=2): self.a = a
    def go(self, speed, *, far=False): "Goes."; return speed
    @classmethod
    def make(cls, n): return cls(n)
    @staticmethod
    def help(x): return x
    @property
    def big(self): return self.size > 3
    async def wait(self, n): return n

m = Mock(spec=Thing)
tell(lambda: m); tell(lambda: m.go); tell(lambda: m.nothing); tell(lambda: isinstance(m, Thing)); tell(lambda: m(1)); tell(lambda: m.size)
m.nothing = 5
print(m.nothing)
m = Mock(spec_set=Thing)
def put(): m.nothing = 5
tell(put)
m.go(5)
tell(lambda: m.go.assert_called_with(speed=5))
tell(lambda: m.go.assert_called_with(5))
m = Mock(spec=["a", "b"])
tell(lambda: m.a); tell(lambda: m.c)
m = Mock(spec=Thing(1))
tell(lambda: m.go); tell(lambda: isinstance(m, Thing)); tell(lambda: m.__class__); tell(lambda: type(m).__name__); tell(m)

print(sentinel.thing, sentinel.thing is sentinel.thing, sentinel.other == sentinel.thing, repr(sentinel.DEFAULT) == repr(DEFAULT))
print(ANY == 5, ANY == None, 5 == ANY, ANY != 5, ANY)
m = Mock(); m(1, object()); m.assert_called_with(1, ANY); print(m.call_args == call(1, ANY), call(ANY) == call(3))
print([1, ANY] == [1, 2], {"a": ANY} == {"a": 3})

m = MagicMock()
print(len(m), bool(m), int(m), float(m), complex(m), list(m), 5 in m, m == m, m == 5, m != 5, hash(m) == hash(m))
tell(lambda: m[1]); tell(lambda: m["a"]["b"]); tell(lambda: m + 1); tell(lambda: 1 + m); tell(lambda: -m); tell(lambda: m < 1); tell(lambda: m // 2); tell(lambda: round(m)); tell(lambda: abs(m)); tell(lambda: divmod(m, 2))
with m as x: tell(lambda: x)
m[1] = 2
del m[1]
print(ids(m.mock_calls))
m.__len__.return_value = 7
m.__getitem__.side_effect = lambda k: k * 2
m.__iter__.return_value = [1, 2, 3]
m.__contains__.return_value = True
m.__str__.return_value = "shown"
m.__enter__.return_value = "inside"
print(len(m), m[4], list(m), list(m), "z" in m, str(m), f"{m}")
with m as x: print(x)
m.__exit__.assert_called_with(None, None, None)
m.__len__ = lambda self: 12
print(len(m))
m.__getitem__ = Mock(return_value="got")
print(m["q"], m.__getitem__.call_args)
tell(lambda: Mock().__len__); tell(lambda: len(Mock())); tell(lambda: MagicMock(spec=int)["x"]); tell(lambda: len(MagicMock(spec=list))); tell(lambda: NonCallableMagicMock()()); tell(lambda: NonCallableMock()())
m = Mock(); m.__str__ = Mock(return_value="S"); print(str(m), m.__str__.called)
def bad(): m.__getattr__ = 5
tell(bad)

class Holder:
    pass
h = Holder()
p = PropertyMock(return_value=8)
type(h).size = p
print(h.size); h.size = 9; print(p.mock_calls)

f = create_autospec(Thing.go)
tell(lambda: f(1, 2)); tell(lambda: f(1)); tell(lambda: f(1, 2, 3))
def plain(a, b, c=3): "Plain."; return a
f = create_autospec(plain, return_value=5)
print(f(1, 2), f(1, b=2), f.__name__, f.__doc__, f.call_count, f.mock_calls)
tell(lambda: f(1)); tell(lambda: f(1, 2, d=4)); tell(lambda: f.assert_called_with(1, 2)); tell(lambda: f.assert_called_with(1, 3)); tell(lambda: f.assert_called_once()); tell(lambda: f.nothing)
T = create_autospec(Thing)
tell(lambda: T(1)); tell(lambda: T()); tell(lambda: T(1).go(3)); tell(lambda: T(1).go()); tell(lambda: T(1).go(3, 4)); tell(lambda: T.make(1)); tell(lambda: T.make()); tell(lambda: T.help(1)); tell(lambda: T(1).none); tell(lambda: T.size); tell(lambda: T(1)()); tell(lambda: isinstance(T(1), Thing))
t = create_autospec(Thing, instance=True)
tell(lambda: t); tell(lambda: t.go(1)); tell(lambda: t.go()); tell(lambda: t())
t.go.assert_called_once_with(1); t.go.assert_called_once_with(speed=1)

m = Mock(); m.a.b = 5; m.c(); seal(m)
tell(lambda: m.a.b); tell(lambda: m.d); tell(lambda: m.a.c); tell(lambda: m.c()); tell(lambda: m.c.x); tell(m)

o = mock_open(read_data="one\ntwo\nthree")
with o("a.txt") as f: print(repr(f.read()))
with o("a.txt") as f: print(list(f))
with o("a.txt") as f: print(repr(f.readline()), f.readlines())
with o("b.txt", "w") as f: f.write("text"); f.write("more")
o.assert_called_with("b.txt", "w"); o().write.assert_any_call("text")
print([str(x) for x in o.mock_calls[-6:]])
w = Mock(wraps=plain); print(w(9, 8), w.call_args); w.return_value = 4; print(w(9, 8))
class Real:
    def add(self, a, b): return a + b
w = Mock(wraps=Real()); print(w.add(1, 2), w.add.call_args)
a = Mock(); b = Mock(return_value=1); a.attach_mock(b, "child"); b(5); a.child(6); print(a.mock_calls)
a = Mock(); a.x = Mock(name="named"); a.x(3); print(a.mock_calls, a.method_calls)
print(sorted(x for x in dir(Mock()) if not x.startswith("_")))
print(sorted(x for x in dir(Mock(spec=["q", "r"])) if not x.startswith("_")))
