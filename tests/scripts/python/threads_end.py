# needs threads: what is still at work when the program's own lines have ended
import atexit, threading, time
from concurrent.futures import ThreadPoolExecutor

atexit.register(print, "at exit")

def late():
    time.sleep(0.04)
    print("late, but there")
    raise SystemExit(7)

def never():
    time.sleep(5)
    print("never shown")

def last(x):
    return [1, 2][x]

threading.Thread(target=late).start()
threading.Thread(target=never, daemon=True).start()
pool = ThreadPoolExecutor(2)
for i in range(5):
    pool.submit(time.sleep, 0.002)
pool.submit(print, "from the pool")
print("the end of the file")
last(2)
