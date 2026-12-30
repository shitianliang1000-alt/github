# exceptions
def f(n):
    try:
        if n == 0:
            return "ret"
        if n == 1:
            raise ValueError("one")
        if n == 2:
            raise KeyError("two")
        if n == 3:
            1 / 0
        return "end"
    except ValueError as e:
        return "value " + str(e)
    except (KeyError, IndexError) as e:
        return "key " + repr(e)
    finally:
        print("finally", n)
for i in range(3):
    print(f(i))
try:
    f(3)
except ZeroDivisionError as e:
    print("outer", e)
print(f(4))

def loop():
    out = []
    for i in range(6):
        try:
            if i == 1:
                continue
            if i == 4:
                break
            out.append(i)
        finally:
            out.append("f%d" % i)
    else:
        out.append("else")
    return out
print(loop())

class MyError(Exception):
    def __init__(self, code, text="default"):
        super().__init__(code, text)
        self.code = code
    def __str__(self):
        return f"MyError {self.code}"
try:
    raise MyError(5)
except MyError as e:
    print(e, e.code, e.args, repr(e))
try:
    try:
        raise ValueError("a")
    except ValueError as e:
        raise TypeError("b") from e
except TypeError as e:
    print(e, "from", repr(e.__cause__), e.__context__ is e.__cause__, e.__suppress_context__)
try:
    try:
        {}["x"]
    except KeyError:
        int("q")
except ValueError as e:
    print(e, repr(e.__context__))
try:
    try:
        raise ValueError("again")
    except ValueError:
        raise
except ValueError as e:
    print("re-raised", e)
def outer():
    try:
        return inner()
    except IndexError:
        return "index"
def inner():
    return [1, 2][5]
print(outer())
try:
    assert 1 == 2, "no"
except AssertionError as e:
    print("assert", e)
try:
    raise
except RuntimeError as e:
    print(e)
try:
    raise 5
except TypeError as e:
    print(e)
try:
    x = undefined_name
except NameError as e:
    print(e, e.name)
def u():
    print(late)
    late = 1
try:
    u()
except UnboundLocalError as e:
    print(e)
e = None
try:
    raise ValueError
except ValueError as e:
    pass
try:
    print(e)
except NameError as x:
    print(x)
for exc in [ValueError, KeyError("k"), OSError(2, "No such file"), StopIteration(3)]:
    try:
        raise exc
    except Exception as z:
        print(type(z).__name__, z, z.args)
def nested():
    try:
        try:
            raise KeyError(1)
        finally:
            print("inner finally")
    except KeyError as k:
        print("caught", k)
        try:
            raise ValueError(2)
        except ValueError:
            print("second")
        return "out"
    finally:
        print("outer finally")
print(nested())
class Suppress:
    def __init__(self, *t): self.t = t
    def __enter__(self): return self
    def __exit__(self, a, b, c): return a is not None and issubclass(a, self.t)
def w():
    with Suppress(ValueError) as s, Suppress(KeyError):
        raise KeyError("x")
    with Suppress(ZeroDivisionError):
        for i in range(3):
            with Suppress():
                if i == 1:
                    break
        print("i", i)
        return "from with"
print(w())
def ff():
    for i in range(3):
        try:
            return i
        finally:
            if i < 2:
                continue
    return "after"
print(ff())
try:
    [].pop()
except IndexError as q:
    print(q.with_traceback(None) is q, q)
print(isinstance(KeyError(), LookupError), issubclass(FileNotFoundError, OSError))
e = ValueError("n")
e.add_note("a note")
print(e.__notes__)
