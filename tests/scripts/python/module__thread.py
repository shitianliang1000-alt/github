# needs threads: the module _thread
import _thread, time, threading
def attempt(f, *a, **k):
    try: print(f(*a, **k))
    except BaseException as e: print(type(e).__name__ + ":", e)
got = []
lock = _thread.allocate_lock()
print(type(lock), _thread.LockType is type(lock), lock.locked())
lock.acquire()
def work(a, b=1):
    got.append((a, b, _thread.get_ident() != main))
    lock.release()
main = _thread.get_ident()
print(type(_thread.start_new_thread(work, (1,), {"b": 5})))
with lock: print(got)
attempt(_thread.start_new_thread, 5, ())
attempt(_thread.start_new_thread, work, [1])
attempt(_thread.start_new_thread, work, (1,), 5)
def leave(): got.append("leaves"); _thread.exit(); got.append("no")
_thread.start_new_thread(leave, ()); time.sleep(0.01); print(got)
def look(): got.append(type(threading.current_thread()).__name__); threading.current_thread().name = "x"; got.append(threading.current_thread().name)
_thread.start_new_thread(look, ()); time.sleep(0.01); print(got[-2:])
print(_thread.TIMEOUT_MAX, _thread.error, _thread.stack_size(), issubclass(_thread._local, object))
_thread.start_new_thread(lambda: (time.sleep(0.05), print("never")), ())
print("end")
