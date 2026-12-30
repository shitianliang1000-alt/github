# What unittest writes: failures, errors, subtests, skipped tests, and the options of the command.
import io
import re
import sys
import unittest

def add(a, b):
    return a + b

class TestAdd(unittest.TestCase):
    def setUp(self):
        self.x = 5

    def test_ok(self):
        self.assertEqual(add(1, 2), 3)

    def test_wrong(self):
        """Adds two numbers."""
        self.assertEqual(add(1, 2), 4)

    def test_message(self):
        self.assertEqual(add(1, 2), 4, "the sum")

    def test_error(self):
        add(1, "2")

    def test_raises(self):
        with self.assertRaises(TypeError):
            add(1, "2")
        with self.assertRaises(ValueError) as cm:
            int("x")
        self.assertIn("invalid literal", str(cm.exception))

    def test_list(self):
        self.assertEqual([1, 2, 3], [1, 2, 4])

    def test_sub(self):
        for i in range(4):
            with self.subTest(i=i):
                self.assertNotEqual(i % 2, 1)

    @unittest.skip("not now")
    def test_skipped(self):
        self.fail()

    @unittest.expectedFailure
    def test_expected(self):
        self.assertEqual(1, 2)

class TestB(unittest.TestCase):
    def test_x(self):
        self.assertAlmostEqual(0.1 + 0.2, 0.3)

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
run('-q')
run('-f')
run('-k', 'ok', '-k', 'list', '-v')
run('TestAdd.test_wrong', 'TestB')
run('TestAdd.nothing', 'Nowhere')
run('--help')
run('-z')
run('-b', 'TestAdd.test_ok')
