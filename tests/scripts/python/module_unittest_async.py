# Tests with async and await.
import io
import re
import sys
import asyncio, unittest
log = []
class T(unittest.IsolatedAsyncioTestCase):
    def setUp(self): log.append("setUp"); self.assertRaises(RuntimeError, asyncio.get_running_loop)
    async def asyncSetUp(self): log.append("asyncSetUp"); self.loop = asyncio.get_running_loop()
    async def test_a(self): log.append("a"); await asyncio.sleep(0); self.assertIs(self.loop, asyncio.get_running_loop()); self.addAsyncCleanup(self.clean, 1)
    async def clean(self, x): log.append(f"clean {x}")
    async def test_b(self): await asyncio.sleep(0); self.assertEqual(1, 2)
    async def test_c(self): raise KeyError("c")
    def test_d(self): log.append("plain")
    async def test_e(self):
        with self.assertRaises(asyncio.TimeoutError): await asyncio.wait_for(asyncio.sleep(1), 0.001)
        with self.subTest(i=1): self.fail("sub")
    async def asyncTearDown(self): log.append("asyncTearDown")
    def tearDown(self): log.append("tearDown")
    @classmethod
    def tearDownClass(cls): print(log); log.clear()

def run(*options):
    """The tests of this file, as `python3 FILE options…` runs them, without the time that they took."""
    old, sys.stderr = sys.stderr, io.StringIO()
    try:
        unittest.main(argv=["tests.py", *options], exit=False)
    except SystemExit as e:
        print("exit", e.code)
    finally:
        text, sys.stderr = sys.stderr.getvalue(), old
    # Python also shows its own files that run the tests.
    text = re.sub(r'  File "[^"]*asyncio[^"]*", .*\n(    .*\n)*', "", text)
    print("----", *options)
    print(re.sub(r"(Ran \d+ tests?) in [\d.]+s", r"\1", text))

run()
run('-v')
