from contextlib import *
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__name__, e)
@contextmanager
def tag(name):
    print("<" + name + ">")
    try: yield name.upper()
    except ValueError as e: print("caught", e)
    finally: print("</" + name + ">")
with tag("b") as x: print("in", x)
with tag("i"): raise ValueError("oops")
def bad():
    with tag("u"): raise KeyError("k")
t(bad)
@tag("deco")
def f(x): "doc"; return x + 1
print(f(1), f.__name__, f.__doc__)
@contextmanager
def none():
    if False: yield
t(lambda: none().__enter__())
@contextmanager
def twice(): yield 1; yield 2
def g():
    with twice(): pass
t(g)
import io, sys
out = io.StringIO()
with redirect_stdout(out): print("hidden")
print(repr(out.getvalue()))
with suppress(ZeroDivisionError, KeyError): 1 / 0
def h2():
    with suppress(KeyError): 1 / 0
t(h2)
class C:
    def close(self): print("closed")
with closing(C()) as c: print(type(c).__name__)
with nullcontext(5) as n: print(n)
with ExitStack() as st:
    st.callback(print, "last"); st.enter_context(tag("p")); st.push(C.close.__get__(C())) if 0 else None; print("stack")
print(isinstance(suppress(), AbstractContextManager), isinstance(5, AbstractContextManager))
class T(ContextDecorator):
    def __enter__(self): print("on"); return self
    def __exit__(self, *e): print("off")
@T()
def k(): print("k")
k()
