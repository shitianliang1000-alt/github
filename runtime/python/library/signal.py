"""What a program does when somebody presses Ctrl+C, when a clock rings, or
when another program sends a signal."""

import os as _os
import _signals
from _names import KindOfNumbers as _KindOfNumbers, Number as _Number


class Signals(_Number, metaclass=_KindOfNumbers):
    _names = {
        "SIGINT": 2, "SIGILL": 4, "SIGFPE": 8, "SIGSEGV": 11, "SIGTERM": 15,
        "SIGBREAK": 21, "SIGABRT": 22
    } if _os.name == "nt" else {
        "SIGHUP": 1, "SIGINT": 2, "SIGQUIT": 3, "SIGILL": 4, "SIGTRAP": 5,
        "SIGABRT": 6, "SIGBUS": 7, "SIGFPE": 8, "SIGKILL": 9, "SIGUSR1": 10,
        "SIGSEGV": 11, "SIGUSR2": 12, "SIGPIPE": 13, "SIGALRM": 14,
        "SIGTERM": 15, "SIGSTKFLT": 16, "SIGCHLD": 17, "SIGCONT": 18,
        "SIGSTOP": 19, "SIGTSTP": 20, "SIGTTIN": 21, "SIGTTOU": 22,
        "SIGURG": 23, "SIGXCPU": 24, "SIGXFSZ": 25, "SIGVTALRM": 26,
        "SIGPROF": 27, "SIGWINCH": 28, "SIGIO": 29, "SIGPWR": 30,
        "SIGSYS": 31, "SIGRTMIN": 34, "SIGRTMAX": 64
    }


class Handlers(_Number, metaclass=_KindOfNumbers):
    _names = {"SIG_DFL": 0, "SIG_IGN": 1}


SIG_DFL = Handlers.SIG_DFL
SIG_IGN = Handlers.SIG_IGN
SIGINT = Signals.SIGINT
SIGILL = Signals.SIGILL
SIGABRT = Signals.SIGABRT
SIGFPE = Signals.SIGFPE
SIGSEGV = Signals.SIGSEGV
SIGTERM = Signals.SIGTERM

if _os.name == "nt":
    SIGBREAK = Signals.SIGBREAK
    CTRL_C_EVENT = 0
    CTRL_BREAK_EVENT = 1
    NSIG = 23
else:
    SIGHUP = Signals.SIGHUP
    SIGQUIT = Signals.SIGQUIT
    SIGTRAP = Signals.SIGTRAP
    SIGIOT = Signals.SIGABRT
    SIGBUS = Signals.SIGBUS
    SIGKILL = Signals.SIGKILL
    SIGUSR1 = Signals.SIGUSR1
    SIGUSR2 = Signals.SIGUSR2
    SIGPIPE = Signals.SIGPIPE
    SIGALRM = Signals.SIGALRM
    SIGSTKFLT = Signals.SIGSTKFLT
    SIGCHLD = SIGCLD = Signals.SIGCHLD
    SIGCONT = Signals.SIGCONT
    SIGSTOP = Signals.SIGSTOP
    SIGTSTP = Signals.SIGTSTP
    SIGTTIN = Signals.SIGTTIN
    SIGTTOU = Signals.SIGTTOU
    SIGURG = Signals.SIGURG
    SIGXCPU = Signals.SIGXCPU
    SIGXFSZ = Signals.SIGXFSZ
    SIGVTALRM = Signals.SIGVTALRM
    SIGPROF = Signals.SIGPROF
    SIGWINCH = Signals.SIGWINCH
    SIGIO = SIGPOLL = Signals.SIGIO
    SIGPWR = Signals.SIGPWR
    SIGSYS = Signals.SIGSYS
    SIGRTMIN = Signals.SIGRTMIN
    SIGRTMAX = Signals.SIGRTMAX
    NSIG = 65
    ITIMER_REAL = 0
    ITIMER_VIRTUAL = 1
    ITIMER_PROF = 2


ItimerError = OSError


def default_int_handler(signalnum, frame, /):
    raise KeyboardInterrupt


# What the program has asked for.
_answers = {}


def _number(signalnum):
    if not isinstance(signalnum, int):
        raise TypeError(f"'{type(signalnum).__name__}' object cannot be "
                        "interpreted as an integer")
    if not 1 <= signalnum < NSIG:
        raise ValueError("signal number out of range")
    if _os.name == "nt" and signalnum not in Signals:
        raise ValueError("invalid signal value")
    return int(signalnum)


def _kind(n):
    for x in Signals:
        if x == n:
            return x
    return n


def getsignal(signalnum, /):
    n = _number(signalnum)
    if n in _answers:
        return _answers[n]
    if n == 2:
        return default_int_handler
    return SIG_IGN if n in (13, 25) and _os.name != "nt" else SIG_DFL


def signal(signalnum, handler, /):
    n = _number(signalnum)
    if not callable(handler) and handler not in (0, 1):
        raise TypeError("signal handler must be signal.SIG_IGN, "
                        "signal.SIG_DFL, or a callable object")
    old = getsignal(n)
    if callable(handler):
        _signals.set(n, handler)
    else:
        handler = SIG_IGN if handler else SIG_DFL
        _signals.set(n, int(handler))
    _answers[n] = handler
    return old


def raise_signal(signalnum, /):
    _os.kill(_os.getpid(), _number(signalnum))


def strsignal(signalnum, /):
    n = _number(signalnum)
    names = ("Hangup", "Interrupt", "Quit", "Illegal instruction",
             "Trace/breakpoint trap", "Aborted", "Bus error",
             "Floating point exception", "Killed", "User defined signal 1",
             "Segmentation fault", "User defined signal 2", "Broken pipe",
             "Alarm clock", "Terminated", "Stack fault", "Child exited",
             "Continued", "Stopped (signal)", "Stopped", "Stopped (tty input)",
             "Stopped (tty output)", "Urgent I/O condition",
             "CPU time limit exceeded", "File size limit exceeded",
             "Virtual timer expired", "Profiling timer expired",
             "Window changed", "I/O possible", "Power failure",
             "Bad system call")
    if n <= len(names):
        return names[n - 1]
    return f"Real-time signal {n - 34}" if n >= 34 else None


def valid_signals():
    return {_kind(n) for n in range(1, NSIG) if n not in (32, 33)}


def siginterrupt(signalnum, flag, /):
    _number(signalnum)


def _in_seconds(pair):
    return tuple([x / 1000000 for x in pair])


def _no_clocks():
    raise NotImplementedError("Osumium does not have clocks that send signals on "
                              "this system yet")


def setitimer(which, seconds, interval=0.0, /):
    if not _signals.beside():
        _no_clocks()
    return _in_seconds(_signals.timer(which, round(seconds * 1000000),
                                      round(interval * 1000000)))


def getitimer(which, /):
    if not _signals.beside():
        _no_clocks()
    return _in_seconds(_signals.time_left(which))


def alarm(seconds, /):
    if not _signals.beside():
        _no_clocks()
    left = _signals.timer(0, seconds * 1000000, 0)[0]
    return -(-left // 1000000)


def pause():
    if not _signals.beside():
        raise NotImplementedError("Osumium cannot wait for signals on this "
                                  "system yet")
    _signals.pause()
