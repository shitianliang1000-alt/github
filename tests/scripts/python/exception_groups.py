"""Several exceptions in one, and types with two parents."""
eg = ExceptionGroup("many", [ValueError(1), TypeError("t")])
print(str(eg), eg.args, isinstance(eg, BaseExceptionGroup), eg.exceptions, eg.message, type(eg), type(eg).__mro__)
print(eg.subgroup(ValueError), eg.split(TypeError), eg.derive([KeyError(1)]))
b = BaseExceptionGroup("b", [KeyboardInterrupt()]); print(type(b), b, repr(b)); print(type(BaseExceptionGroup("b", [ValueError()])))
try: ExceptionGroup("x", [])
except ValueError as e: print(e)
def t(f, *a):
    try: return f(*a)
    except BaseException as e: return type(e).__name__, str(e)
print(t(ExceptionGroup, "a"), t(ExceptionGroup, 1, [ValueError()]), t(ExceptionGroup, "a", 5), t(ExceptionGroup, "a", [1]), t(ExceptionGroup, "a", [KeyboardInterrupt()]))
g = ExceptionGroup("top", [ValueError(1), ExceptionGroup("in", [KeyError(2), ValueError(3)]), OSError(4)]); g.add_note("n")
a, b = g.split(ValueError); print(repr(a), repr(b), a.__notes__, g.subgroup(lambda e: isinstance(e, OSError)), g.subgroup(TypeError), g.split((KeyError, OSError)), g.subgroup(ExceptionGroup) is g)
class My(ExceptionGroup):
    def derive(self, excs): return My(self.message, excs)
m = My("mine", [ValueError(1), TypeError(2)]); print(type(m.subgroup(ValueError)), m, repr(m), m.exceptions)
import io
try: open("exception_groups.py").write("x")
except io.UnsupportedOperation as e: print(e, isinstance(e, ValueError), isinstance(e, OSError), type(e).__mro__, type(e).__bases__)
try:
    try: raise ValueError("a")
    except ValueError as e: raise g
except ExceptionGroup as e:
    import traceback, sys; traceback.print_exc(file=sys.stdout); print(e.subgroup(KeyError).__traceback__ is e.__traceback__)
raise g
