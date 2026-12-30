"""Threads: functions that run beside each other. One goes on while another
one waits, and each has its turn. ../modules/threads.os does that."""

import _osumium
import _threads
from _threads import me as get_ident
from time import monotonic_ns as _now

__all__ = [
    "get_ident", "active_count", "Condition", "current_thread", "enumerate",
    "main_thread", "TIMEOUT_MAX", "Event", "Lock", "RLock", "Semaphore",
    "BoundedSemaphore", "Thread", "Barrier", "BrokenBarrierError", "Timer",
    "ThreadError", "ExceptHookArgs", "setprofile", "settrace", "local",
    "stack_size", "excepthook", "get_native_id", "getprofile", "gettrace",
    "setprofile_all_threads", "settrace_all_threads"]

TIMEOUT_MAX = 9223372036.0
ThreadError = RuntimeError


# ------------------------------------------------------------ waiting
#
# Threads change only where a function of a program begins, where a loop goes
# round, and where one waits. So what stands between two such places here is
# done at once.

def _billionths(timeout):
    """For _threads.pause: how long to wait at most."""
    if timeout is None:
        return -1
    return int(max(timeout, 0) * 1000000000)


def _wait_in(waiting, time, first=False):
    """Waits until somebody takes this thread out of the list and wakes it.
    Whether that has happened in time."""
    me = _threads.me()
    if first:
        waiting.insert(0, me)
    else:
        waiting.append(me)
    end = _now() + time
    try:
        while me in waiting:
            if time >= 0:
                time = end - _now()
                if time <= 0:
                    waiting.remove(me)
                    return False
            _threads.pause(time)
    except BaseException:
        if me in waiting:
            waiting.remove(me)
        elif waiting:
            _threads.wake(waiting.pop(0))
        raise
    return True


# ------------------------------------------------------------ locks

def _checked(blocking, timeout):
    """The timeout of acquire() in billionths of a second."""
    if not blocking:
        if timeout != -1:
            raise ValueError("can't specify a timeout for a non-blocking call")
        return 0
    if timeout == -1:
        return -1
    if timeout < 0:
        raise ValueError("timeout value must be a non-negative number")
    if timeout > TIMEOUT_MAX:
        if timeout < TIMEOUT_MAX + 0.8:
            raise OverflowError("timeout value is too large")
        raise OverflowError("timestamp out of range for C PyTime_t")
    return int(timeout * 1000000000)


class lock:
    __module__ = "_thread"
    __slots__ = ("_is_held", "_waiting", "__weakref__")

    def __init__(self):
        self._is_held = False
        self._waiting = []

    def acquire(self, blocking=True, timeout=-1):
        if self._is_held or timeout != -1:
            time = _checked(blocking, timeout)
            if self._is_held and not self._wait(time):
                return False
        self._is_held = True
        return True

    def _wait(self, time):
        end = _now() + time
        first = False
        while self._is_held:
            if first and time >= 0:
                time = max(end - _now(), 0)
            if not _wait_in(self._waiting, time, first):
                return False
            first = True
        return True

    def release(self):
        if not self._is_held:
            raise RuntimeError("release unlocked lock")
        self._is_held = False
        if self._waiting:
            _threads.wake(self._waiting.pop(0))

    def locked(self):
        return self._is_held

    acquire_lock = acquire
    release_lock = release
    locked_lock = locked

    def __enter__(self):
        if self._is_held:
            self._wait(-1)
        self._is_held = True
        return True

    def __exit__(self, kind, error, trace):
        self.release()

    def __repr__(self):
        how = "locked" if self._is_held else "unlocked"
        return f"<{how} _thread.lock object at {id(self):#x}>"


Lock = lock


class RLock:
    """A lock that the thread that has it can take again."""
    __module__ = "_thread"
    __slots__ = ("_owner", "_count", "_waiting", "__weakref__")

    def __init__(self):
        self._owner = 0
        self._count = 0
        self._waiting = []

    def acquire(self, blocking=True, timeout=-1):
        me = _threads.me()
        if self._owner != me:
            time = _checked(blocking, timeout)
            if self._owner and not self._wait(time):
                return False
            self._owner = me
        self._count += 1
        return True

    def _wait(self, time):
        end = _now() + time
        first = False
        while self._owner:
            if first and time >= 0:
                time = max(end - _now(), 0)
            if not _wait_in(self._waiting, time, first):
                return False
            first = True
        return True

    def release(self):
        if self._owner != _threads.me():
            raise RuntimeError("cannot release un-acquired lock")
        self._count -= 1
        if not self._count:
            self._owner = 0
            if self._waiting:
                _threads.wake(self._waiting.pop(0))

    def __enter__(self):
        return self.acquire()

    def __exit__(self, kind, error, trace):
        self.release()

    def _release_save(self):
        if not self._count:
            raise RuntimeError("cannot release un-acquired lock")
        kept = self._count, self._owner
        self._count = 0
        self._owner = 0
        if self._waiting:
            _threads.wake(self._waiting.pop(0))
        return kept

    def _acquire_restore(self, kept):
        if self._owner:
            self._wait(-1)
        self._count, self._owner = kept

    def __repr__(self):
        how = "locked" if self._count else "unlocked"
        return (f"<{how} _thread.RLock object owner={self._owner} "
                f"count={self._count} at {id(self):#x}>")


class Condition:
    """Threads that wait until another one tells them that something has
    changed. The lock is taken by whoever looks or changes something."""

    def __init__(self, lock=None):
        if lock is None:
            lock = RLock()
        self._lock = lock
        self.acquire = lock.acquire
        self.release = lock.release
        self._waiters = []

    def __enter__(self):
        return self._lock.__enter__()

    def __exit__(self, *args):
        return self._lock.__exit__(*args)

    def __repr__(self):
        return f"<Condition({self._lock}, {len(self._waiters)})>"

    def _is_owned(self):
        lock = self._lock
        if isinstance(lock, RLock):
            return lock._owner == _threads.me()
        if isinstance(lock, Lock):
            return lock._is_held
        if lock.acquire(False):
            lock.release()
            return False
        return True

    def wait(self, timeout=None):
        if not self._is_owned():
            raise RuntimeError("cannot wait on un-acquired lock")
        lock = self._lock
        me = _threads.me()
        waiters = self._waiters
        waiters.append(me)
        kept = None
        if isinstance(lock, RLock):
            kept = lock._release_save()
        else:
            lock.release()
        in_time = True
        end = None if timeout is None else _now() + _billionths(timeout)
        try:
            while me in waiters:
                left = -1
                if end is not None:
                    left = end - _now()
                    if left <= 0:
                        waiters.remove(me)
                        in_time = False
                        break
                _threads.pause(left)
        except BaseException:
            if me in waiters:
                waiters.remove(me)
            raise
        finally:
            if kept is not None:
                lock._acquire_restore(kept)
            else:
                lock.acquire()
        return in_time

    def wait_for(self, predicate, timeout=None):
        end = None
        left = timeout
        result = predicate()
        while not result:
            if left is not None:
                if end is None:
                    end = _now() + _billionths(left)
                else:
                    left = (end - _now()) / 1000000000
                    if left <= 0:
                        break
            self.wait(left)
            result = predicate()
        return result

    def notify(self, n=1):
        if not self._is_owned():
            raise RuntimeError("cannot notify on un-acquired lock")
        waiters = self._waiters
        while waiters and n > 0:
            _threads.wake(waiters.pop(0))
            n -= 1

    def notify_all(self):
        self.notify(len(self._waiters))

    notifyAll = notify_all


class Semaphore:
    """How many may still come in."""

    def __init__(self, value=1):
        if value < 0:
            raise ValueError("semaphore initial value must be >= 0")
        self._value = value
        self._waiting = []

    def __repr__(self):
        cls = type(self)
        return (f"<{cls.__module__}.{cls.__qualname__} at {id(self):#x}: "
                f"value={self._value}>")

    def acquire(self, blocking=True, timeout=None):
        if not blocking and timeout is not None:
            raise ValueError("can't specify timeout for non-blocking acquire")
        if self._value == 0:
            if not blocking:
                return False
            time = _billionths(timeout)
            end = _now() + time
            first = False
            while self._value == 0:
                if first and time >= 0:
                    time = max(end - _now(), 0)
                if not _wait_in(self._waiting, time, first):
                    return False
                first = True
        self._value -= 1
        return True

    __enter__ = acquire

    def release(self, n=1):
        if n < 1:
            raise ValueError("n must be one or more")
        self._let_in(n)

    def _let_in(self, n):
        self._value += n
        while n and self._waiting:
            _threads.wake(self._waiting.pop(0))
            n -= 1

    def __exit__(self, kind, error, trace):
        self.release()


class BoundedSemaphore(Semaphore):
    def __init__(self, value=1):
        super().__init__(value)
        self._initial_value = value

    def __repr__(self):
        cls = type(self)
        return (f"<{cls.__module__}.{cls.__qualname__} at {id(self):#x}: "
                f"value={self._value}/{self._initial_value}>")

    def release(self, n=1):
        if n < 1:
            raise ValueError("n must be one or more")
        if self._value + n > self._initial_value:
            raise ValueError("Semaphore released too many times")
        self._let_in(n)


class Event:
    """Something that happens once; threads can wait for it."""

    def __init__(self):
        self._flag = False
        self._waiting = []

    def __repr__(self):
        cls = type(self)
        how = "set" if self._flag else "unset"
        return f"<{cls.__module__}.{cls.__qualname__} at {id(self):#x}: {how}>"

    def is_set(self):
        return self._flag

    isSet = is_set

    def set(self):
        self._flag = True
        while self._waiting:
            _threads.wake(self._waiting.pop(0))

    def clear(self):
        self._flag = False

    def wait(self, timeout=None):
        if self._flag:
            return True
        return _wait_in(self._waiting, _billionths(timeout)) or self._flag


class BrokenBarrierError(RuntimeError):
    pass


class Barrier:
    """Threads wait here until so many of them have come."""

    def __init__(self, parties, action=None, timeout=None):
        if parties < 1:
            raise ValueError("parties must be >= 1")
        self._cond = Condition(Lock())
        self._action = action
        self._timeout = timeout
        self._parties = parties
        self._state = 0             # 1: they leave, -1: reset, -2: broken
        self._count = 0

    def __repr__(self):
        cls = type(self)
        where = f"{cls.__module__}.{cls.__qualname__}"
        if self.broken:
            return f"<{where} at {id(self):#x}: broken>"
        return (f"<{where} at {id(self):#x}: "
                f"waiters={self.n_waiting}/{self.parties}>")

    def wait(self, timeout=None):
        if timeout is None:
            timeout = self._timeout
        with self._cond:
            while self._state in (-1, 1):
                self._cond.wait()
            if self._state < 0:
                raise BrokenBarrierError
            index = self._count
            self._count += 1
            try:
                if index + 1 == self._parties:
                    try:
                        if self._action:
                            self._action()
                        self._state = 1
                        self._cond.notify_all()
                    except:
                        self._break()
                        raise
                else:
                    if not self._cond.wait_for(self._has_changed, timeout):
                        self._break()
                        raise BrokenBarrierError
                    if self._state < 0:
                        raise BrokenBarrierError
                return index
            finally:
                self._count -= 1
                if self._count == 0 and self._state in (-1, 1):
                    self._state = 0
                    self._cond.notify_all()

    def _has_changed(self):
        return self._state != 0

    def _break(self):
        self._state = -2
        self._cond.notify_all()

    def reset(self):
        with self._cond:
            if self._count > 0:
                if self._state in (0, -2):
                    self._state = -1
            else:
                self._state = 0
            self._cond.notify_all()

    def abort(self):
        with self._cond:
            self._break()

    @property
    def parties(self):
        return self._parties

    @property
    def n_waiting(self):
        return self._count if self._state == 0 else 0

    @property
    def broken(self):
        return self._state == -2


# ------------------------------------------------------------ threads

# The last number of a thread without a name, and of a local.
_numbers = [0, 0]
_active = {}
_at_exit = []


def _new_name(kind="Thread"):
    _numbers[0] += 1
    return f"{kind}-{_numbers[0]}"


class Thread:
    _ident = None
    _is_ready = False
    _has_started = False
    _is_over = False

    def __init__(self, group=None, target=None, name=None, args=(),
                 kwargs=None, *, daemon=None):
        assert group is None, "group argument must be None for now"
        if kwargs is None:
            kwargs = {}
        if name:
            name = str(name)
        else:
            name = _new_name()
            if target is not None:
                try:
                    name = f"{name} ({target.__name__})"
                except AttributeError:
                    pass
        self._target = target
        self._name = name
        self._args = args
        self._kwargs = kwargs
        self._daemonic = current_thread().daemon if daemon is None else daemon
        self._joining = []
        self._locals = {}
        self._is_ready = True

    def _check(self):
        if not self._is_ready:
            raise RuntimeError("thread.__init__() not called")

    def __repr__(self):
        assert self._is_ready, "Thread.__init__() was not called"
        how = "initial"
        if self._is_over:
            how = "stopped"
        elif self._has_started:
            how = "started"
        if self._daemonic:
            how += " daemon"
        if self._ident is not None:
            how += f" {self._ident}"
        return f"<{type(self).__name__}({self._name}, {how})>"

    def start(self):
        self._check()
        if self._has_started:
            raise RuntimeError("threads can only be started once")
        _threads.at_end(_shutdown)
        self._has_started = True
        try:
            _threads.start(self._bootstrap, self._name)
        except BaseException:
            self._has_started = self._ident is not None
            raise

    def _bootstrap(self):
        self._ident = _threads.me()
        _active[self._ident] = self
        try:
            self.run()
        except BaseException as error:
            _tell(error, self)
        finally:
            del _active[self._ident]
            self._is_over = True
            while self._joining:
                _threads.wake(self._joining.pop(0))

    def run(self):
        try:
            if self._target is not None:
                self._target(*self._args, **self._kwargs)
        finally:
            del self._target, self._args, self._kwargs

    def join(self, timeout=None):
        self._check()
        if not self._has_started:
            raise RuntimeError("cannot join thread before it is started")
        if self is current_thread():
            raise RuntimeError("cannot join current thread")
        if not self._is_over:
            _wait_in(self._joining, _billionths(timeout))

    def is_alive(self):
        self._check()
        return self._has_started and not self._is_over

    @property
    def name(self):
        assert self._is_ready, "Thread.__init__() not called"
        return self._name

    @name.setter
    def name(self, name):
        assert self._is_ready, "Thread.__init__() not called"
        self._name = str(name)
        if self._ident is not None and not self._is_over:
            _threads.set_name(self._ident, self._name)

    @property
    def ident(self):
        assert self._is_ready, "Thread.__init__() not called"
        return self._ident

    @property
    def native_id(self):
        assert self._is_ready, "Thread.__init__() not called"
        return self._ident

    @property
    def daemon(self):
        assert self._is_ready, "Thread.__init__() not called"
        return self._daemonic

    @daemon.setter
    def daemon(self, daemonic):
        self._check()
        if self._has_started and not self._is_over:
            raise RuntimeError("cannot set daemon status of active thread")
        self._daemonic = daemonic

    def isDaemon(self):
        return self.daemon

    def setDaemon(self, daemonic):
        self.daemon = daemonic

    def getName(self):
        return self.name

    def setName(self, name):
        self.name = name


class _MainThread(Thread):
    def __init__(self):
        self._name = "MainThread"
        self._daemonic = False
        self._joining = []
        self._locals = {}
        self._ident = _threads.me()
        self._is_ready = True
        self._has_started = True


_main = _MainThread()
_active[_main._ident] = _main


class _DummyThread(Thread):
    """One that _thread.start_new_thread has started."""

    def __init__(self):
        Thread.__init__(self, name=_new_name("Dummy"), daemon=True)
        self._ident = _threads.me()
        self._has_started = True
        _active[self._ident] = self

    def join(self, timeout=None):
        raise RuntimeError("cannot join a dummy thread")


class Timer(Thread):
    """Calls a function after so many seconds."""

    def __init__(self, interval, function, args=None, kwargs=None):
        Thread.__init__(self)
        self.interval = interval
        self.function = function
        self.args = args if args is not None else []
        self.kwargs = kwargs if kwargs is not None else {}
        self.finished = Event()

    def cancel(self):
        self.finished.set()

    def run(self):
        self.finished.wait(self.interval)
        if not self.finished.is_set():
            self.function(*self.args, **self.kwargs)
        self.finished.set()


def current_thread():
    me = _threads.me()
    return _active[me] if me in _active else _DummyThread()


def main_thread():
    return _main


def active_count():
    return len(_active)


def enumerate():
    return list(_active.values())


currentThread = current_thread
activeCount = active_count


def get_native_id():
    return _threads.me()


def stack_size(size=None):
    old = _threads.stack_size()
    if size is not None:
        if size < 0:
            raise ValueError("size must be 0 or a positive value")
        if 0 < size < 32768:
            raise ValueError(f"size not valid: {size} bytes")
        _threads.set_stack_size(size)
    return old


# ------------------------------------------------------------ errors and the end

class ExceptHookArgs(tuple):
    __module__ = "_thread"
    __qualname__ = "_ExceptHookArgs"

    def __new__(cls, values):
        if len(values) != 4:
            raise TypeError("_thread._ExceptHookArgs() takes a 4-sequence "
                            f"({len(values)}-sequence given)")
        return tuple.__new__(cls, values)

    exc_type = property(lambda self: self[0])
    exc_value = property(lambda self: self[1])
    exc_traceback = property(lambda self: self[2])
    thread = property(lambda self: self[3])

    def __repr__(self):
        return (f"_thread._ExceptHookArgs(exc_type={self[0]!r}, "
                f"exc_value={self[1]!r}, exc_traceback={self[2]!r}, "
                f"thread={self[3]!r})")


def excepthook(args, /):
    if args.exc_type is SystemExit:
        return
    import sys
    name = args.thread.name if args.thread is not None else get_ident()
    sys.stdout.flush()
    print(f"Exception in thread {name}:", file=sys.stderr, flush=True)
    _threads.report(args.exc_value)


__excepthook__ = excepthook


def _tell(error, thread):
    excepthook(ExceptHookArgs((type(error), error, error.__traceback__, thread)))


def _register_atexit(function, *args, **kwargs):
    _at_exit.append((function, args, kwargs))


def _shutdown():
    """When the statements of the program have ended: waits for all threads
    but the daemons."""
    while _at_exit:
        function, args, kwargs = _at_exit.pop()
        function(*args, **kwargs)
    while True:
        for thread in list(_active.values()):
            if thread is not _main and not thread._daemonic:
                thread.join()
                break
        else:
            break
    _main._is_over = True


# ------------------------------------------------------------ values of one thread

def _own(self):
    """The attributes that a local has in this thread."""
    number, args, kwargs = object.__getattribute__(self, "_made")
    mine = _active[_threads.me()]._locals
    own = mine.get(number)
    if own is None:
        own = mine[number] = {}
        cls = type(self)
        if cls.__init__ is not object.__init__:
            cls.__init__(self, *args, **kwargs)
    return own


def _has_setter(self, name):
    for cls in type(self).__mro__:
        if name in cls.__dict__:
            return hasattr(type(cls.__dict__[name]), "__set__")
    return False


class _local:
    """An object whose attributes are others in each thread."""
    __module__ = "_thread"
    __c_name__ = "_thread._local"

    def __new__(cls, /, *args, **kwargs):
        if (args or kwargs) and cls.__init__ is object.__init__:
            raise TypeError("Initialization arguments are not supported")
        self = object.__new__(cls)
        _numbers[1] += 1
        object.__setattr__(self, "_made", (_numbers[1], args, kwargs))
        _active[_threads.me()]._locals[_numbers[1]] = {}
        return self

    def __getattribute__(self, name):
        own = _own(self)
        if name in own:
            return own[name]
        if name == "__dict__":
            return own
        return object.__getattribute__(self, name)

    def __setattr__(self, name, value):
        if name == "__dict__":
            raise AttributeError(
                f"'{type(self).__name__}' object attribute '__dict__' is read-only")
        own = _own(self)
        if _has_setter(self, name):
            object.__setattr__(self, name, value)
        else:
            own[name] = value

    def __delattr__(self, name):
        if name == "__dict__":
            raise AttributeError(
                f"'{type(self).__name__}' object attribute '__dict__' is read-only")
        own = _own(self)
        if name in own and not _has_setter(self, name):
            del own[name]
        else:
            object.__delattr__(self, name)


local = _local


# ------------------------------------------------------------ what Osumium has no use for

_trace = [None, None]


def settrace(function):
    _trace[0] = function


def gettrace():
    return _trace[0]


def setprofile(function):
    _trace[1] = function


def getprofile():
    return _trace[1]


settrace_all_threads = settrace
setprofile_all_threads = setprofile
