# All assert methods of unittest, with what they say when something is wrong.
import collections
import io
import re
import sys
import unittest
from decimal import Decimal

class P:
    def __init__(self, x): self.x = x
    def __repr__(self): return f"P({self.x})"
    def __eq__(self, o): return isinstance(o, P) and self.x == o.x
    def __hash__(self): return hash(self.x)
class Broken:
    def __repr__(self): raise ValueError("no repr")
class NoLen:
    def __getitem__(self, i): return 1
class Seq:
    def __repr__(self): return "Seq"
    def __init__(self, *a): self.a = a
    def __len__(self): return len(self.a)
    def __getitem__(self, i): return self.a[i]

long1 = "The quick brown fox jumps over the lazy dog and then it goes home to sleep for a while."
class T(unittest.TestCase):
    def all(self, *calls):
        for name, *args in calls:
            named = args.pop() if args and isinstance(args[-1], dict) and args[-1].get("K") else {}
            named.pop("K", None)
            try:
                getattr(self, name)(*args, **named)
                print(name, "ok")
            except self.failureException as e:
                print(name, "|", re.sub("0x[0-9a-f]{5,}", "0x…", str(e)))
            except Exception as e:
                print(name, "!", type(e).__name__, re.sub("0x[0-9a-f]{5,}", "0x…", str(e)))
    def test_all(self):
        K = {"K": 1}
        a = self.all
        a(("assertEqual", 1, 2), ("assertEqual", 1, 1.0), ("assertEqual", "a", "b"), ("assertEqual", "a\nb\nc", "a\nx\nc"),
          ("assertEqual", "abc", "abd", "why"), ("assertEqual", long1, long1.replace("dog", "cat")), ("assertEqual", long1, long1 + "!"),
          ("assertEqual", "a\n", "a"), ("assertEqual", "", "a"), ("assertEqual", "", "a\n"), ("assertEqual", "a\n", ""), ("assertEqual", "a\n\n", "a\nb\n"), ("assertEqual", "a\nb", "a\nb\n"), ("assertEqual", "x" * 200, "x" * 100 + "y" * 100), ("assertEqual", "x" * 700, "y" * 700))
        a(("assertEqual", [1, 2, 3], [1, 2, 3, 4]), ("assertEqual", [1, 2, 3, 4], [1, 2]), ("assertEqual", [], [1]), ("assertEqual", [1, [2, 3]], [1, [2, 4]], "m"),
          ("assertEqual", (1, 2), (1, 3)), ("assertEqual", (1,), [1]), ("assertEqual", {1, 2}, {2, 3}), ("assertEqual", frozenset([1]), frozenset([2])), ("assertEqual", {1}, frozenset([2])),
          ("assertEqual", {"a": 1}, {"a": 2}), ("assertEqual", {"a": 1, "b": [1, 2, 3]}, {"a": 1, "b": [1, 2, 4], "c": 5}), ("assertEqual", {"a": 1}, {"b": 1}, "msg"),
          ("assertEqual", list(range(50)), list(range(51))), ("assertEqual", list(range(300)), list(range(301))), ("assertEqual", P(1), P(2)), ("assertEqual", P(1), P(1)),
          ("assertEqual", None, 0), ("assertEqual", Decimal("1.10"), Decimal("1.2")), ("assertEqual", b"ab", b"ac"), ("assertEqual", 1.5, 2.5), ("assertEqual", True, 2), ("assertEqual", {}, []))
        a(("assertNotEqual", 1, 1), ("assertNotEqual", "a", "a", "msg"), ("assertNotEqual", 1, 2), ("assertTrue", 0), ("assertTrue", ""), ("assertTrue", [], "empty"), ("assertTrue", "x"), ("assertFalse", 1), ("assertFalse", [1]), ("assertFalse", None),
          ("assertIs", 1, 2), ("assertIs", [], []), ("assertIsNot", None, None), ("assertIsNot", 1, 2), ("assertIsNone", 5), ("assertIsNone", None), ("assertIsNotNone", None), ("assertIsNotNone", 0),
          ("assertIn", 1, [2, 3]), ("assertIn", "a", "xyz"), ("assertIn", 1, {1: 2}), ("assertNotIn", 1, [1]), ("assertNotIn", 1, []), ("assertIn", 1, 5),
          ("assertIsInstance", 1, str), ("assertIsInstance", 1, (str, list)), ("assertIsInstance", 1, int), ("assertNotIsInstance", 1, int), ("assertNotIsInstance", 1, (int, str)), ("assertNotIsInstance", 1, str))
        a(("assertAlmostEqual", 1.0, 1.1), ("assertAlmostEqual", 1.0, 1.00000001), ("assertAlmostEqual", 1.0, 1.1, 0), ("assertAlmostEqual", 1, 2, {**K, "delta": 0.5}), ("assertAlmostEqual", 1, 2, {**K, "delta": 1}), ("assertAlmostEqual", 1, 2, 3, "m", 4), ("assertAlmostEqual", 0.1 + 0.2, 0.3), ("assertAlmostEqual", 1, 1.01, {**K, "places": 2, "msg": "hm"}), ("assertAlmostEqual", "a", "b"),
          ("assertNotAlmostEqual", 1.0, 1.0), ("assertNotAlmostEqual", 1.0, 1.1), ("assertNotAlmostEqual", 1.0, 1.1, 0), ("assertNotAlmostEqual", 1, 1.5, {**K, "delta": 1}), ("assertNotAlmostEqual", 1, 3, {**K, "delta": 1}),
          ("assertGreater", 1, 2), ("assertGreater", 2, 1), ("assertGreaterEqual", 1, 2), ("assertLess", 2, 1), ("assertLessEqual", 2, 1), ("assertLess", 1, 1, "same"), ("assertGreater", 1, "a"))
        a(("assertRegex", "abc", "x+"), ("assertRegex", "abc", re.compile("b")), ("assertRegex", "abc", r"^\d", "digits"), ("assertRegex", "abc", ""), ("assertNotRegex", "abc", "b"), ("assertNotRegex", "abc", "x"), ("assertNotRegex", "a1b22", r"\d\d", "n"),
          ("assertCountEqual", [1, 2, 3], [3, 2, 1]), ("assertCountEqual", [1, 2, 2], [1, 1, 2]), ("assertCountEqual", [[1], [2]], [[2], [3], [3]]), ("assertCountEqual", "abc", "abcd", "m"), ("assertCountEqual", [1, "a", None], [None, "a"]), ("assertCountEqual", [{}, 1], [1, {}]),
          ("assertSequenceEqual", [1, 2], (1, 2)), ("assertSequenceEqual", [1, 2], (1, 3)), ("assertSequenceEqual", "ab", "ac"), ("assertSequenceEqual", [1], 5), ("assertSequenceEqual", 5, [1]), ("assertSequenceEqual", NoLen(), []), ("assertSequenceEqual", Seq(1, 2), Seq(1, 2)), ("assertSequenceEqual", Seq(1), [1]),
          ("assertListEqual", [1], (1,)), ("assertListEqual", (1,), [1]), ("assertTupleEqual", (1,), (2,)), ("assertSetEqual", {1}, {1, 2}), ("assertSetEqual", [1], {1}), ("assertSetEqual", {1}, 5), ("assertSetEqual", {1, 2}, {1}, "m"), ("assertDictEqual", {}, 5), ("assertDictEqual", {1: 2}, {1: 3}), ("assertMultiLineEqual", "a", 5), ("assertMultiLineEqual", "a b\nc", "a c\nc"),
          ("assertDictEqual", collections.OrderedDict(a=1), {"a": 1}), ("fail",), ("fail", "text"), ("skipTest", "x"))
        a(("assertRaises", ValueError, int, "5"), ("assertRaises", ValueError, int, "x"), ("assertRaises", (KeyError, IndexError), int, "5"), ("assertRaises", KeyError, int, "x"), ("assertRaises", 5, int, "5"), ("assertRaises", int, int, "5"), ("assertRaises", ValueError, lambda: 5), ("assertRaisesRegex", ValueError, "inv", int, "x"), ("assertRaisesRegex", ValueError, "^x", int, "x"), ("assertRaisesRegex", ValueError, re.compile("^x"), int, "5"), ("assertEqual", Broken(), 1))
    def test_cm(self):
        for exc, kw in ((ValueError, {}), (ValueError, {"msg": "why"}), ((ValueError, KeyError), {}), (ValueError, {"foo": 1})):
            try:
                with self.assertRaises(exc, **kw) as cm: pass
            except Exception as e: print(type(e).__name__, e)
        with self.assertRaises(ValueError) as cm: int("x")
        print(repr(cm.exception), cm.exception.__traceback__, type(cm).__name__)
        with self.assertRaisesRegex(ValueError, "x'$"): int("x")
        try:
            with self.assertRaisesRegex(ValueError, "nope", msg="m"): int("x")
        except AssertionError as e: print(e)
        import warnings
        with self.assertWarns(DeprecationWarning) as cm: warnings.warn("old", DeprecationWarning)
        print(repr(cm.warning), cm.lineno, cm.filename == __file__, len(cm.warnings))
        for f in (lambda: self.assertWarns(UserWarning, int, "5"), lambda: self.assertWarnsRegex(UserWarning, "x", warnings.warn, "y"), lambda: self.assertWarnsRegex(UserWarning, "y", warnings.warn, "y"), lambda: self.assertWarns(5, int)):
            try: print(f())
            except Exception as e: print(type(e).__name__, e)
        import logging
        with self.assertLogs() as cm: logging.info("hello"); logging.getLogger("a.b").error("bad %s", 5)
        print(cm.output, [r.levelname for r in cm.records], cm)
        with self.assertLogs("foo", level="WARNING") as cm: logging.getLogger("foo.bar").warning("w"); logging.getLogger("foo").info("i")
        print(cm.output)
        for f, what in ((lambda: self.assertLogs("foo"), 0), (lambda: self.assertLogs("foo", "ERROR"), 1), (lambda: self.assertNoLogs(), 1), (lambda: self.assertNoLogs("x"), 0)):
            try:
                with f() as c:
                    if what: logging.warning("root"); logging.getLogger("foo").warning("w")
                print("fine", c)
            except AssertionError as e: print(e)
    def test_types(self):
        self.addTypeEqualityFunc(P, lambda a, b, msg=None: self.fail(f"custom {a} {b} {msg}"))
        try: self.assertEqual(P(1), P(1), "m")
        except AssertionError as e: print(e)
        self.maxDiff = None
        try: self.assertEqual("x" * 700, "y" * 700)
        except AssertionError as e: print(len(str(e)))
        self.maxDiff = 10
        try: self.assertEqual([1], [2])
        except AssertionError as e: print(e)
        self.longMessage = False
        for args in ((1, 2, "only this"), (1, 2)):
            try: self.assertEqual(*args)
            except AssertionError as e: print(e)
        print(self, repr(self), self.id(), self.shortDescription(), self.countTestCases(), self == T("test_types"), self == T("test_cm"), hash(self) == hash(T("test_types")))
        for f in (lambda: T("nope"), lambda: T(), lambda: unittest.TestCase(), lambda: unittest.TestCase().run()):
            try: print(repr(f()))
            except Exception as e: print(type(e).__name__, e)
unittest.main(verbosity=0, testRunner=unittest.TextTestRunner(stream=io.StringIO()))
