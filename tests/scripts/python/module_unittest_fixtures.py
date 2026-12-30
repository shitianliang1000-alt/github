# What unittest does before and after tests, and what it writes about tests that end in unusual ways.
import io
import re
import sys
import unittest

log = []
def setUpModule(): log.append("setUpModule"); unittest.addModuleCleanup(log.append, "module cleanup")
def tearDownModule(): log.append("tearDownModule"); print(log); log.clear()
class A(unittest.TestCase):
    @classmethod
    def setUpClass(cls): log.append("A up"); cls.addClassCleanup(log.append, "A cleanup")
    @classmethod
    def tearDownClass(cls): log.append("A down")
    def setUp(self): log.append("up"); self.addCleanup(log.append, "c1"); self.addCleanup(lambda: log.append("c2"))
    def tearDown(self): log.append("down")
    def test_1(self): log.append("t1")
    def test_2(self): log.append("t2"); self.fail("two")
    def test_3(self):
        """First line.

        More."""
        log.append("t3"); raise KeyError("three")
    def test_4(self): log.append("t4"); self.skipTest("four")
class B(unittest.TestCase):
    @classmethod
    def setUpClass(cls): raise RuntimeError("no class")
    def test_b(self): pass
class C(unittest.TestCase):
    def setUp(self): raise ValueError("no setup")
    def tearDown(self): print("not called")
    def test_c(self): pass
class D(unittest.TestCase):
    def tearDown(self): raise ValueError("no teardown")
    def test_d(self): self.assertTrue(False)
    def test_e(self): self.addCleanup(int, "x"); self.addCleanup(int, "y")
class E(unittest.TestCase):
    @classmethod
    def tearDownClass(cls): raise OSError(2, "gone", "f")
    def test_e(self): pass
@unittest.skip("whole class")
class F(unittest.TestCase):
    @classmethod
    def setUpClass(cls): print("not called")
    def test_f(self): pass
    def test_g(self): pass
class G(unittest.TestCase):
    @unittest.skipIf(sys.version_info > (3,), "py3")
    def test_a(self): pass
    @unittest.skipUnless(sys.version_info > (3,), "py2")
    def test_b(self): pass
    @unittest.skip
    def test_c(self): pass
    @unittest.expectedFailure
    def test_d(self): 1 / 0
    @unittest.expectedFailure
    def test_e(self): pass
    def test_f(self):
        "subtests"
        for i in range(5):
            with self.subTest("part", i=i, name=f"n{i}"):
                if i == 1: self.fail("one")
                if i == 2: raise KeyError(i)
                if i == 3: self.skipTest("three")
                with self.subTest(inner=True): self.assertNotEqual(i, 4)
    def test_g(self):
        with self.subTest(): self.fail("nothing named")
        with self.subTest("only text"): self.fail()
        self.fail("at the end")
    def test_i(self): print("said"); print("to err", file=sys.stderr); self.assertEqual("a", "b")
class H(unittest.TestCase):
    @classmethod
    def setUpClass(cls): raise unittest.SkipTest("class skipped")
    def test_h(self): pass
class I(unittest.TestCase):
    def runTest(self): log.append("runTest")
class J(I):
    def test_chain(self):
        try: int("x")
        except ValueError as e: raise RuntimeError("chained") from e
    def test_ctx(self):
        try: int("x")
        except ValueError: [][1]

def run(*options):
    """The tests of this file, as `python3 FILE options…` runs them, without the time that they took."""
    old, sys.stderr = sys.stderr, io.StringIO()
    try:
        unittest.main(argv=["tests.py", *options], exit=False)
    except SystemExit as e:
        print("exit", e.code)
    finally:
        text, sys.stderr = sys.stderr.getvalue(), old
    print("----", *options)
    print(re.sub(r"(Ran \d+ tests?) in [\d.]+s", r"\1", text))

run()
run('-v')
run('-b', 'G')
run('-f', 'D')
run('-k', 'chain', '-k', 'ctx')
