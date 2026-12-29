"""Warnings: which are shown, how often and where."""
import warnings, sys
def old():
    warnings.warn("old() is old", DeprecationWarning, stacklevel=2)
sys.stderr = sys.stdout
warnings.warn("plain"); warnings.warn("plain")
for i in range(3): warnings.warn("in a loop"); warnings.warn(f"number {i}")
old(); old()
warnings.warn("gone", DeprecationWarning); warnings.warn("pending", PendingDeprecationWarning); warnings.warn(RuntimeWarning("an object")); warnings.warn("two\nlines", FutureWarning)
def f(): warnings.warn("caller", stacklevel=2)
f(); f()
with warnings.catch_warnings(record=True) as w:
    warnings.simplefilter("always")
    f(); old(); warnings.warn("x", UserWarning)
    print(len(w), [(str(x.message), x.category.__name__, x.lineno, x.filename.endswith("module_warnings.py")) for x in w], w[0].message, type(w[0].message))
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
with warnings.catch_warnings():
    warnings.simplefilter("error"); print(t(f), t(warnings.warn, "now", DeprecationWarning))
with warnings.catch_warnings():
    warnings.simplefilter("ignore"); f()
    warnings.filterwarnings("error", message=".*bad.*"); print(t(warnings.warn, "very BAD thing"), t(warnings.warn, "good"))
with warnings.catch_warnings():
    warnings.filterwarnings("once"); [warnings.warn("once") for _ in range(3)]; warnings.warn("once")
with warnings.catch_warnings(action="ignore"): warnings.warn("not shown")
print(t(warnings.warn, "x", 5), t(warnings.warn, "x", int), t(warnings.simplefilter, "abc"), t(warnings.filterwarnings, "ignore", 5), t(warnings.simplefilter, "error", int), t(warnings.simplefilter, "error", lineno=-1))
print(repr(warnings.formatwarning("m", UserWarning, "f.py", 3)), repr(warnings.formatwarning("m", UserWarning, "f.py", 3, "  code  ")))
def short(message, category, filename, lineno, line=None): return f"{category.__name__}: {message}\n"
old = warnings.formatwarning; warnings.formatwarning = short; warnings.warn("short form"); warnings.formatwarning = old
def shown(message, category, filename, lineno, file=None, line=None): print("SHOWN", message, category, lineno)
oldshow = warnings.showwarning; warnings.showwarning = shown; warnings.warn("by a function"); warnings.showwarning = oldshow
warnings.warn_explicit("explicit", UserWarning, "none.py", 7); warnings.showwarning("direct", UserWarning, "none.py", 7)
@warnings.deprecated("use g()")
def g(x): return x * 2
print(g(4), g.__deprecated__, g.__name__)
@warnings.deprecated("old class")
class C:
    def __init__(self, x): self.x = x
print(C(3).x)
warnings.resetwarnings(); warnings.warn("deprecated is shown now", DeprecationWarning)
print(issubclass(ResourceWarning, Warning), warnings.filters)
