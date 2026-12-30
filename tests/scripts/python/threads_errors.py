# needs threads, only osumium: an error in a thread, without the lines of the
# modules that Python shows between
import threading
from concurrent.futures import ThreadPoolExecutor

def inner(x):
    return 10 / x

def outer(x):
    return inner(x) + 1

t = threading.Thread(target=outer, args=(0,), name="first one")
t.start()
t.join()
with ThreadPoolExecutor() as pool:
    future = pool.submit(outer, 0)
    print(repr(future.exception()))
    pool.submit(print, "goes on").result()
    future.result()
