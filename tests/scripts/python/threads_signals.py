# not as a module: Ctrl+C and other signals while several threads run
import signal, threading, time, os
# Ctrl+C while the main thread waits, and while another one works
def busy():
    end = time.monotonic() + 0.3
    n = 0
    while time.monotonic() < end: n += 1
def press(after):
    time.sleep(after); os.kill(os.getpid(), signal.SIGINT)
def handler(s, frame):
    print("signal", s, threading.current_thread().name)
for what in ("join", "event", "lock", "queue", "sleep", "loop"):
    t = threading.Thread(target=busy, daemon=True); t.start()
    threading.Thread(target=press, args=(0.02,), daemon=True).start()
    begin = time.monotonic()
    try:
        if what == "join": t.join()
        elif what == "event": threading.Event().wait()
        elif what == "lock":
            l = threading.Lock(); l.acquire(); l.acquire()
        elif what == "queue":
            import queue; queue.Queue().get()
        elif what == "sleep": time.sleep(5)
        else:
            while True: pass
        print("no")
    except KeyboardInterrupt:
        print(what, "interrupted", time.monotonic() - begin < 0.25)
    t.join()
signal.signal(signal.SIGUSR1, handler)
def send():
    time.sleep(0.01); os.kill(os.getpid(), signal.SIGUSR1)
threading.Thread(target=send).start()
e = threading.Event()
print(e.wait(0.05))
def wrong():
    try: signal.signal(signal.SIGUSR1, handler)
    except ValueError as x: print(x)
t = threading.Thread(target=wrong); t.start(); t.join()
