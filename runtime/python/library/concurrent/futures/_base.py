"""What a call is going to give, and what works out many of them."""

import _threads
from collections import namedtuple
from threading import Event, _billionths, _wait_in
from time import monotonic as _time

FIRST_COMPLETED = "FIRST_COMPLETED"
FIRST_EXCEPTION = "FIRST_EXCEPTION"
ALL_COMPLETED = "ALL_COMPLETED"

_PENDING = "PENDING"
_RUNNING = "RUNNING"
_CANCELLED = "CANCELLED"                        # nobody has been told yet
_CANCELLED_AND_NOTIFIED = "CANCELLED_AND_NOTIFIED"
_FINISHED = "FINISHED"
_SHOWN = {
    _PENDING: "pending", _RUNNING: "running", _CANCELLED: "cancelled",
    _CANCELLED_AND_NOTIFIED: "cancelled", _FINISHED: "finished"}


class Error(Exception):
    pass


class CancelledError(Error):
    pass


TimeoutError = TimeoutError


class InvalidStateError(Error):
    pass


class BrokenExecutor(RuntimeError):
    pass


def _complain(text, error):
    import sys
    sys.stdout.flush()
    print(text, file=sys.stderr, flush=True)
    _threads.report(error)


class Future:
    def __init__(self):
        self._state = _PENDING
        self._result = None
        self._exception = None
        self._done_callbacks = []
        # Threads that wait for it, and what wait() and as_completed() want
        # to be called.
        self._waiting = []
        self._waiters = []

    def __repr__(self):
        name = type(self).__name__
        text = f"<{name} at {id(self):#x} state={_SHOWN[self._state]}"
        if self._state == _FINISHED:
            if self._exception:
                text += f" raised {type(self._exception).__name__}"
            else:
                text += f" returned {type(self._result).__name__}"
        return text + ">"

    def cancel(self):
        if self._state in (_RUNNING, _FINISHED):
            return False
        if self._state == _PENDING:
            self._state = _CANCELLED
            self._go_on()
            self._call_back()
        return True

    def cancelled(self):
        return self._state in (_CANCELLED, _CANCELLED_AND_NOTIFIED)

    def running(self):
        return self._state == _RUNNING

    def done(self):
        return self._state not in (_PENDING, _RUNNING)

    def _go_on(self):
        while self._waiting:
            _threads.wake(self._waiting.pop(0))

    def _tell(self):
        for waiter in list(self._waiters):
            waiter(self)

    def _call(self, fn):
        try:
            fn(self)
        except Exception as error:
            _complain(f"exception calling callback for {self!r}", error)

    def _call_back(self):
        for fn in self._done_callbacks:
            self._call(fn)

    def add_done_callback(self, fn):
        if self.done():
            self._call(fn)
        else:
            self._done_callbacks.append(fn)

    def _wait(self, timeout):
        if self._state in (_PENDING, _RUNNING):
            if not _wait_in(self._waiting, _billionths(timeout)):
                raise TimeoutError()
        if self._state != _FINISHED:
            raise CancelledError()

    def result(self, timeout=None):
        self._wait(timeout)
        if self._exception:
            raise self._exception
        return self._result

    def exception(self, timeout=None):
        self._wait(timeout)
        return self._exception

    # For what works it out.

    def set_running_or_notify_cancel(self):
        if self._state == _CANCELLED:
            self._state = _CANCELLED_AND_NOTIFIED
            self._tell()
            return False
        if self._state == _PENDING:
            self._state = _RUNNING
            return True
        import sys
        print(f"Future {id(self)} in unexpected state: {self._state}",
              file=sys.stderr)
        raise RuntimeError("Future in unexpected state")

    def _end(self):
        self._state = _FINISHED
        self._tell()
        self._go_on()
        self._call_back()

    def set_result(self, result):
        if self.done():
            raise InvalidStateError(f"{self._state}: {self!r}")
        self._result = result
        self._end()

    def set_exception(self, exception):
        if self.done():
            raise InvalidStateError(f"{self._state}: {self!r}")
        self._exception = exception
        self._end()


def _is_over(future):
    return future._state in (_CANCELLED_AND_NOTIFIED, _FINISHED)


DoneAndNotDoneFutures = namedtuple("DoneAndNotDoneFutures", "done not_done")
DoneAndNotDoneFutures.__module__ = "concurrent.futures._base"


def _has_failed(future):
    return not future.cancelled() and future.exception() is not None


def wait(fs, timeout=None, return_when=ALL_COMPLETED):
    """The futures that are done and those that are not, when all are done,
    or the first one, or the first one has failed."""
    fs = set(fs)
    done = {f for f in fs if _is_over(f)}
    if return_when == FIRST_COMPLETED:
        enough = bool(done)
    elif return_when == FIRST_EXCEPTION:
        enough = any(_has_failed(f) for f in done)
    elif return_when == ALL_COMPLETED:
        enough = False
    else:
        raise ValueError(f"Invalid return condition: {return_when!r}")
    left = fs - done
    if enough or not left:
        return DoneAndNotDoneFutures(done, left)
    came = []
    enough = Event()
    count = len(left)

    def note(future):
        came.append(future)
        if (len(came) == count or return_when == FIRST_COMPLETED
                or return_when == FIRST_EXCEPTION and _has_failed(future)):
            enough.set()

    for f in left:
        f._waiters.append(note)
    try:
        enough.wait(timeout)
    finally:
        for f in left:
            f._waiters.remove(note)
    done.update(came)
    return DoneAndNotDoneFutures(done, fs - done)


def as_completed(fs, timeout=None):
    """The futures, each as soon as it is done."""
    if timeout is not None:
        end = timeout + _time()
    fs = set(fs)
    total = len(fs)
    came = [f for f in fs if _is_over(f)]
    pending = fs.difference(came)
    waiting = []

    def note(future):
        came.append(future)
        while waiting:
            _threads.wake(waiting.pop(0))

    for f in pending:
        f._waiters.append(note)
    left = total
    try:
        while left:
            while not came:
                time = -1
                if timeout is not None:
                    time = int((end - _time()) * 1000000000)
                    if time < 0:
                        raise TimeoutError(
                            f"{left} (of {total}) futures unfinished")
                _wait_in(waiting, time)
            left -= 1
            yield came.pop(0)
    finally:
        for f in pending:
            if note in f._waiters:
                f._waiters.remove(note)


class Executor:
    """What works out calls: another class says how."""

    def submit(self, fn, /, *args, **kwargs):
        raise NotImplementedError()

    def map(self, fn, *iterables, timeout=None, chunksize=1):
        end = None if timeout is None else timeout + _time()
        fs = [self.submit(fn, *args) for args in zip(*iterables)]
        return _results(fs, end)

    def shutdown(self, wait=True, *, cancel_futures=False):
        pass

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_val, exc_tb):
        self.shutdown(wait=True)
        return False


def _results(fs, end):
    fs.reverse()
    try:
        while fs:
            future = fs.pop()
            try:
                result = future.result(None if end is None else end - _time())
            finally:
                future.cancel()
            yield result
    finally:
        for future in fs:
            future.cancel()
