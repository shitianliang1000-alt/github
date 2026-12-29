import os
import signal
import time


def show(signum, frame):
    print("signal", signum, signal.Signals(signum).name)


print(signal.getsignal(signal.SIGTERM), signal.getsignal(signal.SIGINT).__name__)
print(signal.signal(signal.SIGTERM, show))
print(signal.signal(signal.SIGTERM, show) is show)
signal.raise_signal(signal.SIGTERM)
print("after")
os.kill(os.getpid(), signal.SIGTERM)
print("after")
signal.signal(signal.SIGTERM, signal.SIG_IGN)
signal.raise_signal(signal.SIGTERM)
print("ignored", repr(signal.getsignal(signal.SIGTERM)))
for i in range(2):
    try:
        signal.raise_signal(signal.SIGINT)
        print("never")
    except KeyboardInterrupt as e:
        print("interrupt", repr(e))
    finally:
        print("finally")
try:
    os.kill(os.getpid(), signal.SIGINT)
except KeyboardInterrupt:
    print("interrupt")
old = signal.signal(signal.SIGINT, show)
signal.raise_signal(signal.SIGINT)
signal.signal(signal.SIGINT, old)
try:
    signal.raise_signal(signal.SIGINT)
except KeyboardInterrupt:
    print("interrupt")


class Late(Exception):
    pass


def late(signum, frame):
    raise Late(signum)


signal.signal(signal.SIGUSR1, late)
try:
    signal.raise_signal(signal.SIGUSR1)
except Late as e:
    print("late", e)
for f, a in ((signal.signal, (99, show)), (signal.signal, (9, show)), (signal.signal, ("a", show)),
             (signal.signal, (2, 5)), (signal.signal, (2, None)), (signal.getsignal, (0,)),
             (signal.strsignal, (2,)), (signal.strsignal, (15,)), (signal.strsignal, (32,)),
             (signal.Signals, (5,)), (signal.Signals, (99,)), (signal.getsignal, (13,)), (signal.getsignal, (12,))):
    try:
        print(f(*a))
    except Exception as e:
        print(type(e).__name__, e)
print(sorted(signal.valid_signals())[:3], len(signal.valid_signals()), signal.SIG_DFL, repr(signal.SIG_IGN), signal.NSIG)
print(signal.SIGCLD, signal.SIGCLD.name, signal.SIGPOLL.name, signal.SIGRTMAX, list(signal.Signals)[:3])
print(signal.Signals["SIGINT"], signal.SIGINT == 2, signal.SIGHUP.value, f"{signal.SIGTERM}", signal.SIGINT | 1)
print(os.kill(os.getpid(), 0))
print("end")
