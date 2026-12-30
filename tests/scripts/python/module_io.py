import io, builtins
from builtins import abs, len as length
from io import StringIO
print(abs(-3), length("abc"), builtins.sum([1, 2]), builtins.str(5), builtins.Ellipsis, builtins.NotImplemented, builtins.int is int, builtins.ValueError)
f = StringIO("a\nb\n"); print(f.read(), f.getvalue(), isinstance(f, io.StringIO), type(f))
b = io.BytesIO(b"abc"); print(b.read(2), b.getvalue(), io.SEEK_END, io.DEFAULT_BUFFER_SIZE)
with io.open("x.txt", "w") as g: g.write("hello")
print(io.open("x.txt").read())
try: io.StringIO().fileno()
except io.UnsupportedOperation as e: print(type(e), e)
try: g.read()
except ValueError as e: print(e)
out = StringIO(); print("x", 1, file=out); print(repr(out.getvalue())); out.close()
