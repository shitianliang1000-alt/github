# Functions for the end of the program: atexit.
import atexit, sys
def f(a, b=2): print("f", a, b)
@atexit.register
def last(): print("last")
print(atexit.register(f, 1, b=3) is f)
atexit.register(f, 2); atexit.unregister(f); atexit.register(f, 5)
try: atexit.register(5)
except TypeError as e: print(e)
print("end")

