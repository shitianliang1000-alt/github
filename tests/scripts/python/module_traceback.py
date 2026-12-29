"""Tracebacks as texts and as lists, in the ways of the module traceback."""
import sys, traceback, os, io
out = sys.stdout
def f(x):
    return 10 / x
def g(x):
    return f(x) + 1
try: g(0)
except ZeroDivisionError as e:
    traceback.print_exc(file=out)
    print(repr(traceback.format_exc()))
    print(traceback.format_exception(e))
    print(traceback.format_exception(type(e), e, e.__traceback__))
    print(traceback.format_exception_only(e), traceback.format_exception_only(type(e), e))
    print(traceback.format_tb(e.__traceback__))
    for x in traceback.extract_tb(e.__traceback__): print(x, x.lineno, x.name, x.line, x.filename == __file__, x[1], tuple(x)[1:], len(x), x.colno, x.end_colno, x.end_lineno)
    traceback.print_tb(e.__traceback__, limit=1, file=out); traceback.print_tb(e.__traceback__, limit=-1, file=out)
    exc_type, exc_obj, exc_tb = sys.exc_info()
    print(exc_type, os.path.split(exc_tb.tb_frame.f_code.co_filename)[1], exc_tb.tb_lineno, exc_tb.tb_frame.f_code.co_name)
    while exc_tb.tb_next: exc_tb = exc_tb.tb_next
    print(exc_tb.tb_frame.f_code.co_name, exc_tb.tb_lineno)
    print([(fr.f_code.co_name, n) for fr, n in traceback.walk_tb(e.__traceback__)])
def deep(n):
    if n == 0:
        raise ValueError("deep")
    deep(n - 1)
try: deep(6)
except ValueError as e:
    traceback.print_exc(file=out)
    s = traceback.extract_tb(e.__traceback__)
    print(len(s), os.path.basename(s[-1].filename), s[-1].lineno, s.format()[-2:], sep="\n")
    traceback.print_exc(limit=2, file=out)
def h():
    try: g(0)
    except Exception as e: raise RuntimeError("second") from e
try: h()
except RuntimeError as e:
    traceback.print_exc(file=out); traceback.print_exc(file=out, chain=False)
    t = traceback.TracebackException.from_exception(e)
    print(str(t), t.exc_type_str, t.__cause__.exc_type_str, len(t.stack), list(t.format_exception_only()), "".join(t.format()) == traceback.format_exc())
try:
    try: {}["a"]
    except KeyError: int("x")
except ValueError as e: traceback.print_exc(file=out)
def where(): return traceback.format_stack()
print("".join(where()), end="")
def who():
    fr = sys._getframe(1); return fr.f_code.co_name, fr.f_lineno, fr.f_back is not None, fr.f_code.co_filename == __file__
def caller(): return who()
print(caller(), who())
traceback.print_stack(file=out)
print(traceback.format_list([("a.py", 3, "f", "x = 1"), ("b.py", 5, "g", None), ("b.py", 6, "g", "")]))
e = ValueError("a"); e.add_note("note 1"); e.add_note("note\n2"); print(traceback.format_exception_only(e), traceback.format_exception(e))
try: compile("a b", "x", "exec") if False else int("3x")
except ValueError: print(traceback.format_exc().splitlines()[-1])
print(traceback.format_exc()); 
eg = ExceptionGroup("many", [ValueError(1), TypeError("t"), ExceptionGroup("in", [KeyError("k")])])
try: raise eg
except ExceptionGroup as x: traceback.print_exc(file=out)
print("".join(traceback.format_exception(eg)))
class MyError(Exception):
    def __str__(self): return "mine\ntwo lines"
try: raise MyError
except MyError as e: print(traceback.format_exception_only(e)); traceback.print_exception(e, file=out)
buf = io.StringIO()
try: [].pop()
except IndexError: traceback.print_exc(file=buf)
print(buf.getvalue().count("\n"), buf.getvalue().splitlines()[-1])
def t(f, *a):
    try: return f(*a)
    except Exception as e: return type(e).__name__, str(e)
print(t(traceback.format_exception, 5), t(traceback.format_exception, ValueError, ValueError(3)), t(traceback.print_exception, None))
