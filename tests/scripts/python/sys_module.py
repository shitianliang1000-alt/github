import sys, string
print(string.ascii_letters, string.digits, string.punctuation, repr(string.whitespace))
print(repr(string.printable), string.hexdigits, string.octdigits)
print(string.capwords("hello   big world"), string.capwords("a-b-c", "-"), string.capwords("  x y "))
print(sys.argv, sys.argv[0] == __file__)
print(sys.version_info[:3], sys.version_info.major, sys.version_info >= (3, 8), sys.version_info.releaselevel)
print(sys.version_info)
print(sys.version.split()[0], sys.platform, sys.byteorder, sys.maxsize, sys.maxunicode)
print(sys.float_info)
print(sys.float_info.epsilon, sys.float_info.max, sys.float_info.dig)
print(sys.int_info)
print(sys.getrecursionlimit())
sys.setrecursionlimit(50)
def f(n):
    return 0 if n == 0 else 1 + f(n - 1)
print(f(30))
try:
    f(100)
except RecursionError as e:
    print("deep", e)
sys.setrecursionlimit(1000)
print(f(800))
try:
    sys.setrecursionlimit(-1)
except ValueError as e:
    print(e)
for x in [0, 1, 2**40, 1.5, "", "abc", "日本", [], [1, 2], (), (1,), {}, {1: 2}, set(), b"", b"abc", None, True]:
    print(repr(x), sys.getsizeof(x))
print(sys.getdefaultencoding(), sys.getfilesystemencoding())
print(sys.exc_info())
try:
    1 / 0
except ZeroDivisionError:
    a, b, c = sys.exc_info()
    print(a, b, type(c), sys.exception())
print(sys.intern("abc") is sys.intern("abc"))
print("sys" in sys.modules, "string" in sys.modules, "__main__" in sys.modules)
print(sys.modules["sys"] is sys)
class Out:
    def __init__(self): self.t = []
    def write(self, s): self.t.append(s)
    def flush(self): pass
old = sys.stdout
o = Out()
sys.stdout = o
print("caught", 1, 2)
sys.stdout = old
print(o.t)
sys.stdout.write("direct\n")
print("err", file=sys.stderr)
sys.stderr.write("err2\n")
print(sys.stdin, sys.stdout.name, sys.stderr.name, sys.stdout.encoding)
print(sys.set_int_max_str_digits, sys.get_int_max_str_digits())
try:
    str(10**5000)
except ValueError as e:
    print(e)
sys.set_int_max_str_digits(0)
print(len(str(10**5000)))
try:
    sys.nothing
except AttributeError as e:
    print(e)
print(sys.flags.optimize, sys.hash_info.width, sys.hexversion > 0x03080000)
print(sys.executable == "" or sys.executable[0] == "/", type(sys.path))
sys.exit(3)
