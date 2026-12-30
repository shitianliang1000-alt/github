"""Threads and locks without any help around them: see threading."""

import _threads
from threading import (
    RLock, TIMEOUT_MAX, _active, _ExceptHookArgs, _local,
    excepthook as _excepthook, get_ident, get_native_id, lock, stack_size)

LockType = lock
allocate_lock = allocate = lock
error = RuntimeError


def start_new_thread(function, args, kwargs={}, /):
    if not callable(function):
        raise TypeError("first arg must be callable")
    if not isinstance(args, tuple):
        raise TypeError("2nd arg must be a tuple")
    if not isinstance(kwargs, dict):
        raise TypeError("optional 3rd arg must be a dictionary")

    def work():
        try:
            function(*args, **kwargs)
        except SystemExit:
            pass
        except BaseException as problem:
            import sys
            sys.stdout.flush()
            print(f"Exception ignored in thread started by: {function!r}",
                  file=sys.stderr, flush=True)
            _threads.report(problem)
        finally:
            _active.pop(_threads.me(), None)

    return _threads.start(work, f"Thread ({function.__name__})")


start_new = start_new_thread


def exit():
    raise SystemExit


exit_thread = exit


def interrupt_main(signum=2, /):
    """As if somebody had pressed Ctrl+C."""
    import signal
    signal.raise_signal(signum)


def daemon_threads_allowed():
    return True
