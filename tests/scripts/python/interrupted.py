# not as a module: somebody presses Ctrl+C while a program does something
import itertools
import signal
import subprocess
import time


def after(seconds, name="INT", times=1):
    line = "sleep %s; kill -%s $PPID" % (seconds, name)
    return subprocess.Popen(["sh", "-c", "; ".join([line] * times)])


def fib(n):
    return n if n < 2 else fib(n - 1) + fib(n - 2)


def endless():
    n = 0
    while True:
        n += 1


def numbers():
    for i in range(10**12):
        pass


def items():
    for x in itertools.count():
        if x < 0:
            print(x)


def generator():
    def forever():
        while True:
            yield 1
    for x in forever():
        pass


def waits():
    with open("numbers.txt", "w") as f:
        f.write("written\n")
        time.sleep(20)


def other_program():
    subprocess.run(["sleep", "20"])


for f in (lambda: fib(80), endless, numbers, items, generator, waits, other_program):
    p = after(0.1)
    try:
        f()
    except KeyboardInterrupt as e:
        print("stopped", repr(e), e.args)
    finally:
        p.wait()
print(open("numbers.txt").read(), end="")

came = []
signal.signal(signal.SIGUSR1, lambda n, frame: came.append(n))
p = after(0.05, "USR1", 3)
end = time.monotonic() + 0.5
time.sleep(0.5)
print(came, time.monotonic() >= end, p.wait())


class Late(Exception):
    pass


def ring(n, frame):
    raise Late("too late")


signal.signal(signal.SIGALRM, ring)
signal.setitimer(signal.ITIMER_REAL, 0.05)
try:
    endless()
except Late as e:
    print(e)
print(signal.alarm(5), signal.alarm(0), signal.getitimer(signal.ITIMER_REAL))

p = after(0.1)


def work():
    time.sleep(20)


work()
