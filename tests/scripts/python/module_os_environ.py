# The environment: os.environ.
import os, sys, collections.abc as abc
def t(f, *a, **k):
    try: print(repr(f(*a, **k)))
    except Exception as e: print(type(e).__name__, e)
e = os.environ
print(isinstance(e, abc.Mapping), isinstance(e, abc.MutableMapping), isinstance(e, dict), issubclass(type(e), abc.MutableMapping), isinstance(e, abc.Sequence), isinstance({}, abc.Mapping), isinstance([], abc.Mapping))
class M(abc.Mapping):
    def __getitem__(self, k): return 1
    def __iter__(self): return iter("ab")
    def __len__(self): return 2
print(isinstance(M(), abc.Mapping), isinstance(M(), abc.MutableMapping), isinstance(e, M), dict(M()))
for k in list(e): del e[k]
print(len(e), e, bool(e))
e["A"] = "1"; e["B"] = "2"
print(e, len(e), list(e), sorted(e.items()), sorted(e.keys()), sorted(e.values()), "A" in e, "C" in e, e.get("C"), e.get("C", 5), e == {"A": "1", "B": "2"}, e == {"A": "1"}, e != {"A": "1"}, e == 5)
t(e.pop, "C"); t(e.pop, "C", 1); t(e.pop, "A"); t(e.popitem); t(e.popitem); t(e.__contains__, 5); t(e.get, 5); t(e.get, 5, 6)
e.update({"X": "1"}, Y="2"); e.update([("Z", "3")]); print(e); t(e.update, {"X": 5}); t(e.update, Q=5); print(e.setdefault("X", "9"), e.setdefault("W", "9"), e | {"X": "7"}, {"X": "7", "K": "1"} | e); e |= {"K": "2"}; print(e, {**e})
t(hash, e); t(e.__delitem__, "NO"); e.clear(); print(e, os.getenv("X"), os.getenv("X", "d"), os.getenv("X", default=1))
os.putenv("P", "5"); print("P" in e); os.system("echo [$P] > said"); print(open("said").read()); os.unsetenv("P"); os.system("echo [$P] > said"); print(open("said").read()); t(os.putenv, "", "a"); t(os.unsetenv, "NOTHING")
t(os.get_exec_path); t(os.getlogin) if 0 else None
print(os.path.join(*["a", "b"]), os.path.join("a", *("b", "c")), list(map(os.path.basename, ["x/y", "z"])), sorted(["b/a", "a/b"], key=os.path.basename))
f = os.path.join; print(f("x", "y")); g = os; print(g.path.join("p", "q"), g.sep)
