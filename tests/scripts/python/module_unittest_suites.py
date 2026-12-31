# Suites, loaders, results and runners of unittest, used by themselves.
import io, sys, unittest, re
class T(unittest.TestCase):
    def test_a(self): pass
    def test_b(self): self.fail("b")
    def test_c(self): 1 / 0
class U(unittest.TestCase):
    def test_u(self): pass
def clean(x): return re.sub(r"in [0-9.]+s", "in Ns", re.sub("0x[0-9a-f]{5,}", "0x…", str(x)))
s = unittest.TestLoader().loadTestsFromTestCase(T); print(s, s.countTestCases(), len(list(s)))
r = unittest.TestResult(); s.run(r); print(r, r.wasSuccessful(), r.testsRun, [str(t) for t, e in r.failures + r.errors], s.countTestCases(), list(s))
print(r.failures[0][1]); print(len(r.collectedDurations), r.shouldStop)
out = io.StringIO(); r = unittest.TextTestRunner(stream=out, verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(T)); print(clean(out.getvalue())); print(r)
suite = unittest.TestSuite(); suite.addTest(T("test_a")); suite.addTests([U("test_u"), T("test_b")]); print(suite.countTestCases(), suite)
print(unittest.TextTestRunner(stream=out, verbosity=0).run(suite))
for bad in (5, T, unittest.TestSuite, "ab"):
    try: suite.addTest(bad)
    except TypeError as e: print(e)
try: suite.addTests("ab")
except TypeError as e: print(e)
print(unittest.TestSuite([T("test_a")]) == unittest.TestSuite([T("test_a")]), unittest.TestSuite() == 5)
l = unittest.TestLoader(); print(l.getTestCaseNames(T), l.loadTestsFromName("T.test_a", sys.modules["__main__"]), l.loadTestsFromName("__main__.U"), l.loadTestsFromNames(["__main__.T.test_b", "__main__.U"]))
l.testMethodPrefix = "x"; print(l.getTestCaseNames(T)); l.sortTestMethodsUsing = lambda a, b: (a < b) - (a > b); l.testMethodPrefix = "test"; print(l.getTestCaseNames(T))
print(l.loadTestsFromModule(sys.modules["__main__"]))
def f(): print("function test")
def g(): "Doc of g."; raise ValueError("g")
ft = unittest.FunctionTestCase(f, setUp=lambda: print("before"), tearDown=lambda: print("after")); print(clean(ft), clean(repr(ft)), ft.id(), ft.shortDescription()); ft.run()
ft = unittest.FunctionTestCase(g, description="about g"); print(ft.shortDescription(), unittest.FunctionTestCase(g).shortDescription()); r = ft.run(); print(clean(r), r.errors[0][1])
T("test_a").debug()
try: T("test_c").debug()
except ZeroDivisionError as e: print("through", e)
try: unittest.TestSuite([T("test_a"), T("test_b")]).debug()
except AssertionError as e: print("through", e)
class R(unittest.TestResult):
    def startTest(self, t): super().startTest(t); print("start", t.id())
    def stopTest(self, t): super().stopTest(t); print("stop", t.id())
    def addSuccess(self, t): print("fine", t)
    def addFailure(self, t, e): print("bad", e[0].__name__, e[1], type(e[2]).__name__)
r = R(); unittest.TestSuite([T("test_a"), T("test_b"), U("test_u")]).run(r); print(r)
p = unittest.main(argv=["x", "T.test_a"], exit=False, testRunner=unittest.TextTestRunner(stream=io.StringIO())); print(type(p), p.result)
for args in (["x", "-q", "U"], ["x", "nope"], ["x", "-k", "zzz"], ["x", "T.nope"]):
    old, sys.stderr = sys.stderr, io.StringIO()
    try: unittest.main(argv=args)
    except SystemExit as e: print("exit", e.code)
    text, sys.stderr = sys.stderr.getvalue(), old
    print(clean(text))
print(unittest.SkipTest.__mro__, unittest.TestCase, unittest.TestResult(), unittest.TestLoader, unittest.TestSuite)
print(sorted(unittest.__all__))
