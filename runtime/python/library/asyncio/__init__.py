"""Many things at a time in one thread: functions with `async`, which let the
others go on while they wait.

A loop has a queue of calls that are due now, and a heap of those that are due
at a time. A task lets its coroutine go on until it waits for a future, and
asks that future to queue it again. The calls are made in the order in which
they were queued, as in Python: programs show the same lines in the same
order."""

import _osumium
import _threads
import heapq
import time as _time
from asyncio.exceptions import (
    BrokenBarrierError, CancelledError, IncompleteReadError, InvalidStateError,
    LimitOverrunError, SendfileNotAvailableError, TimeoutError,
)
from collections import deque
from contextvars import copy_context
from inspect import iscoroutinefunction

FIRST_COMPLETED = "FIRST_COMPLETED"
FIRST_EXCEPTION = "FIRST_EXCEPTION"
ALL_COMPLETED = "ALL_COMPLETED"

_PENDING = "PENDING"
_CANCELLED = "CANCELLED"
_FINISHED = "FINISHED"


def iscoroutine(obj):
    from collections.abc import Coroutine
    return isinstance(obj, Coroutine)


# ------------------------------------------------------------ calls

class Handle:
    """A call that the loop will make."""

    _kind = "Handle"

    def __init__(self, callback, args, loop, context=None):
        self._callback = callback
        self._args = args
        self._loop = loop
        self._cancelled = False
        self._context = copy_context() if context is None else context

    def cancel(self):
        self._cancelled = True
        self._callback = None
        self._args = None

    def cancelled(self):
        return self._cancelled

    def get_context(self):
        return self._context

    def _run(self):
        try:
            self._context.run(self._callback, *self._args)
        except (SystemExit, KeyboardInterrupt):
            raise
        except BaseException as error:
            name = _name_of_callback(self._callback, self._args)
            self._loop.call_exception_handler({
                "message": f"Exception in callback {name}",
                "exception": error,
                "handle": self,
            })

    def _when_shown(self):
        return ""

    def __repr__(self):
        if self._cancelled:
            return f"<{self._kind} cancelled{self._when_shown()}>"
        return f"<{self._kind}{self._when_shown()} {_name_of_callback(self._callback, self._args)}>"


class TimerHandle(Handle):
    """A call that the loop will make at a time."""

    _kind = "TimerHandle"

    def __init__(self, when, callback, args, loop, context=None):
        super().__init__(callback, args, loop, context)
        self._when = when

    def when(self):
        return self._when

    def __lt__(self, other):
        return self._when < other._when

    def __le__(self, other):
        return self._when <= other._when

    def __gt__(self, other):
        return self._when > other._when

    def __ge__(self, other):
        return self._when >= other._when

    def _when_shown(self):
        return f" when={self._when}"


def _name_of_callback(f, args=()):
    name = getattr(f, "__qualname__", None) or getattr(f, "__name__", None) or repr(f)
    code = getattr(f, "__code__", None)
    if code is None or getattr(f, "__module__", None) == __name__:
        return f"{name}()"
    return f"{name}() at {code.co_filename}:{code.co_firstlineno}"


# ------------------------------------------------------------ the loop

# The loop that runs now, and the one of get_event_loop.
_running = None
_usual = None
# Whether set_event_loop has been called, or it is not the first thread.
_is_set = False


def _swap(values):
    """Each thread has its own ones."""
    global _running, _usual, _is_set, _current
    old = _running, _usual, _is_set, _current
    _running, _usual, _is_set, _current = values
    return old


_osumium.each_thread(_swap, lambda: (None, None, True, None))


class AbstractEventLoop:
    """What all loops are."""


class BaseEventLoop(AbstractEventLoop):
    def __init__(self):
        self._ready = deque()
        self._scheduled = []
        self._stopping = False
        self._closed = False
        self._debug = False
        self._exception_handler = None
        self._task_factory = None
        # The thread that runs it, or 0; and the threads that work for it.
        self._thread = 0
        self._default_executor = None
        self._has_no_executor = False

    def __repr__(self):
        return (f"<{type(self).__name__} running={self.is_running()} "
                f"closed={self._closed} debug={self._debug}>")

    def time(self):
        return _time.monotonic()

    def _check_closed(self):
        if self._closed:
            raise RuntimeError("Event loop is closed")

    def call_soon(self, callback, *args, context=None):
        self._check_closed()
        handle = Handle(callback, args, self, context)
        self._ready.append(handle)
        return handle

    def call_soon_threadsafe(self, callback, *args, context=None):
        handle = self.call_soon(callback, *args, context=context)
        if self._thread:
            _threads.wake(self._thread)
        return handle

    def call_later(self, delay, callback, *args, context=None):
        if delay is None:
            raise TypeError("delay must not be None")
        return self.call_at(self.time() + delay, callback, *args, context=context)

    def call_at(self, when, callback, *args, context=None):
        if when is None:
            raise TypeError("when cannot be None")
        self._check_closed()
        handle = TimerHandle(when, callback, args, self, context)
        heapq.heappush(self._scheduled, handle)
        return handle

    def create_future(self):
        return Future(loop=self)

    def create_task(self, coro, *, name=None, context=None):
        self._check_closed()
        if self._task_factory is not None:
            task = self._task_factory(self, coro) if context is None else \
                self._task_factory(self, coro, context=context)
            if name is not None:
                task.set_name(name)
            return task
        return Task(coro, loop=self, name=name, context=context)

    def set_task_factory(self, factory):
        if factory is not None and not callable(factory):
            raise TypeError("task factory must be a callable or None")
        self._task_factory = factory

    def get_task_factory(self):
        return self._task_factory

    def _turn(self):
        """All calls that are due now, once."""
        timers = self._scheduled
        while timers and timers[0]._cancelled:
            heapq.heappop(timers)
        if not self._ready and not self._stopping:
            if timers:
                wait = timers[0]._when - self.time()
                if wait > 0:
                    _threads.pause(int(wait * 1000000000) + 1)
            else:
                # Until another thread calls call_soon_threadsafe, or for ever.
                _threads.pause(-1)
        end = self.time() + 1e-09
        while timers and timers[0]._when < end:
            self._ready.append(heapq.heappop(timers))
        for i in range(len(self._ready)):
            handle = self._ready.popleft()
            if not handle._cancelled:
                handle._run()

    def run_forever(self):
        global _running
        self._check_closed()
        if _running is self:
            raise RuntimeError("This event loop is already running")
        if _running is not None:
            raise RuntimeError("Cannot run the event loop while another loop is running")
        _running = self
        self._thread = _threads.me()
        try:
            while True:
                self._turn()
                if self._stopping:
                    break
        finally:
            self._stopping = False
            _running = None
            self._thread = 0

    def run_until_complete(self, future):
        self._check_closed()
        if _running is not None:
            if _running is self:
                raise RuntimeError("This event loop is already running")
            raise RuntimeError("Cannot run the event loop while another loop is running")
        is_new = not isfuture(future)
        future = ensure_future(future, loop=self)
        future.add_done_callback(_run_until_complete_cb)
        try:
            self.run_forever()
        except:
            if is_new and future.done() and not future.cancelled():
                # The caller sees another exception.
                future.exception()
            raise
        finally:
            future.remove_done_callback(_run_until_complete_cb)
        if not future.done():
            raise RuntimeError("Event loop stopped before Future completed.")
        return future.result()

    def stop(self):
        self._stopping = True

    def is_running(self):
        return _running is self

    def is_closed(self):
        return self._closed

    def close(self):
        if self.is_running():
            raise RuntimeError("Cannot close a running event loop")
        if self._closed:
            return
        self._closed = True
        self._ready.clear()
        self._scheduled.clear()
        self._has_no_executor = True
        if self._default_executor is not None:
            self._default_executor.shutdown(wait=False)
            self._default_executor = None

    def get_debug(self):
        return self._debug

    def set_debug(self, enabled):
        self._debug = enabled

    async def shutdown_asyncgens(self):
        pass

    async def shutdown_default_executor(self, timeout=None):
        self._has_no_executor = True
        if self._default_executor is not None:
            self._default_executor.shutdown(wait=True)

    def set_default_executor(self, executor):
        from concurrent.futures import ThreadPoolExecutor
        if not isinstance(executor, ThreadPoolExecutor):
            raise TypeError("executor must be ThreadPoolExecutor instance")
        self._default_executor = executor

    def run_in_executor(self, executor, func, *args):
        """Has another thread call the function."""
        self._check_closed()
        if executor is None:
            executor = self._default_executor
            if self._has_no_executor:
                raise RuntimeError("Executor shutdown has been called")
            if executor is None:
                from concurrent.futures import ThreadPoolExecutor
                executor = ThreadPoolExecutor(thread_name_prefix="asyncio")
                self._default_executor = executor
        return wrap_future(executor.submit(func, *args), loop=self)

    def add_signal_handler(self, sig, callback, *args):
        import signal
        if iscoroutine(callback) or iscoroutinefunction(callback):
            raise TypeError("coroutines cannot be used with add_signal_handler()")
        self._check_closed()
        signal.signal(sig, lambda number, frame: self.call_soon(callback, *args))

    def remove_signal_handler(self, sig):
        import signal
        usual = signal.default_int_handler if sig == signal.SIGINT else signal.SIG_DFL
        return signal.signal(sig, usual) not in (signal.SIG_DFL, signal.default_int_handler)

    def get_exception_handler(self):
        return self._exception_handler

    def set_exception_handler(self, handler):
        if handler is not None and not callable(handler):
            raise TypeError(f"A callable object or None is expected, got {handler!r}")
        self._exception_handler = handler

    def default_exception_handler(self, context):
        import sys
        from traceback import format_exception
        text = [context.get("message") or "Unhandled exception in event loop"]
        for key in sorted(context):
            if key not in ("message", "exception"):
                text.append(f"{key}: {context[key]!r}")
        text = "\n".join(text) + "\n"
        error = context.get("exception")
        if error is not None:
            text += "".join(format_exception(error))
        sys.stderr.write(text)

    def call_exception_handler(self, context):
        if self._exception_handler is None:
            self.default_exception_handler(context)
            return
        try:
            self._exception_handler(self, context)
        except (SystemExit, KeyboardInterrupt):
            raise
        except BaseException as error:
            self.default_exception_handler({
                "message": "Unhandled error in exception handler",
                "exception": error,
                "context": context,
            })


class _UnixSelectorEventLoop(BaseEventLoop):
    pass


SelectorEventLoop = EventLoop = _UnixSelectorEventLoop


def _run_until_complete_cb(future):
    if not future.cancelled():
        if isinstance(future.exception(), (SystemExit, KeyboardInterrupt)):
            # The loop has ended already.
            return
    future.get_loop().stop()


def _get_running_loop():
    return _running


def _set_running_loop(loop):
    global _running
    _running = loop


def get_running_loop():
    if _running is None:
        raise RuntimeError("no running event loop")
    return _running


def get_event_loop():
    global _usual
    if _running is not None:
        return _running
    if _usual is None and not _is_set:
        import warnings
        warnings.warn("There is no current event loop", DeprecationWarning, stacklevel=2)
        set_event_loop(EventLoop())
    if _usual is None:
        raise RuntimeError(f"There is no current event loop in thread {_osumium.thread()[1]!r}.")
    return _usual


def set_event_loop(loop):
    global _usual, _is_set
    if loop is not None and not isinstance(loop, AbstractEventLoop):
        raise TypeError(f"loop must be an instance of AbstractEventLoop or None, not '{type(loop).__name__}'")
    _usual = loop
    _is_set = True


def new_event_loop():
    return EventLoop()


class AbstractEventLoopPolicy:
    pass


class DefaultEventLoopPolicy(AbstractEventLoopPolicy):
    def get_event_loop(self):
        return get_event_loop()

    def set_event_loop(self, loop):
        set_event_loop(loop)

    def new_event_loop(self):
        return new_event_loop()


def get_event_loop_policy():
    return DefaultEventLoopPolicy()


def set_event_loop_policy(policy):
    pass


# ------------------------------------------------------------ futures

class Future:
    """A result that is there later."""

    _asyncio_future_blocking = False
    _state = _PENDING
    _result = None
    _exception = None
    _trace = None
    # Whether somebody has seen the exception.
    _is_seen = True
    _message = None
    _cause_of_cancel = None

    def __init__(self, *, loop=None):
        self._loop = get_event_loop() if loop is None else loop
        self._callbacks = []

    def _shown(self):
        out = [self._state.lower()]
        if self._state == _FINISHED:
            if self._exception is not None:
                out.append(f"exception={self._exception!r}")
            else:
                from reprlib import repr as short
                out.append(f"result={short(self._result)}")
        if self._callbacks:
            names = [_name_of_callback(f) for f, context in self._callbacks]
            if len(names) > 2:
                names = [names[0], f"<{len(names) - 2} more>", names[-1]]
            out.append(f"cb=[{', '.join(names)}]")
        return out

    def __repr__(self):
        return f"<{type(self).__name__} {' '.join(self._shown())}>"

    def get_loop(self):
        return self._loop

    def cancelled(self):
        return self._state == _CANCELLED

    def done(self):
        return self._state != _PENDING

    def _cancelled_error(self):
        if self._cause_of_cancel is not None:
            error = self._cause_of_cancel
            self._cause_of_cancel = None
            return error
        if self._message is None:
            return CancelledError()
        return CancelledError(self._message)

    def result(self):
        if self._state == _CANCELLED:
            raise self._cancelled_error()
        if self._state != _FINISHED:
            raise InvalidStateError("Result is not set.")
        self._is_seen = True
        if self._exception is not None:
            raise self._exception.with_traceback(self._trace)
        return self._result

    def exception(self):
        if self._state == _CANCELLED:
            raise self._cancelled_error()
        if self._state != _FINISHED:
            raise InvalidStateError("Exception is not set.")
        self._is_seen = True
        return self._exception

    def cancel(self, msg=None):
        self._is_seen = True
        if self._state != _PENDING:
            return False
        self._message = msg
        self._end(_CANCELLED)
        return True

    def set_result(self, result):
        if self._state != _PENDING:
            raise InvalidStateError("invalid state")
        self._result = result
        self._end(_FINISHED)

    def set_exception(self, exception):
        if self._state != _PENDING:
            raise InvalidStateError("invalid state")
        if isinstance(exception, type):
            exception = exception()
        if not isinstance(exception, BaseException):
            raise TypeError("invalid exception object")
        if isinstance(exception, StopIteration):
            other = RuntimeError("StopIteration interacts badly with generators "
                                 "and cannot be raised into a Future")
            other.__cause__ = exception
            other.__context__ = exception
            exception = other
        self._exception = exception
        self._trace = exception.__traceback__
        self._is_seen = False
        _failed.append(self)
        self._end(_FINISHED)

    def _end(self, state):
        self._state = state
        callbacks = self._callbacks
        self._callbacks = []
        for f, context in callbacks:
            self._loop.call_soon(f, self, context=context)

    def add_done_callback(self, fn, *, context=None):
        if self._state != _PENDING:
            self._loop.call_soon(fn, self, context=context)
        else:
            if context is None:
                context = copy_context()
            self._callbacks.append((fn, context))

    def remove_done_callback(self, fn):
        kept = [x for x in self._callbacks if x[0] != fn]
        gone = len(self._callbacks) - len(kept)
        self._callbacks = kept
        return gone

    def __await__(self):
        if self._state == _PENDING:
            self._asyncio_future_blocking = True
            yield self
            if self._state == _PENDING:
                raise RuntimeError("await wasn't used with future")
        return self.result()

    __iter__ = __await__

    def __class_getitem__(cls, item):
        from types import GenericAlias
        return GenericAlias(cls, item)


# The futures with exceptions, as long as nobody has asked for them.
_failed = []


def _tell_unseen(loop):
    """Exceptions that nobody has seen are shown when the loop ends."""
    for x in _failed:
        if not x._is_seen and x._loop is loop:
            x._is_seen = True
            loop.call_exception_handler({
                "message": f"{type(x).__name__} exception was never retrieved",
                "exception": x._exception,
                "future": x,
            })
    _failed.clear()


def isfuture(obj):
    return getattr(obj, "_asyncio_future_blocking", None) is not None


# ------------------------------------------------------------ tasks

# The tasks that are not done, in the order in which they were made, the one
# that is on, and how many there have been.
_tasks = {}
_current = None
_count = 0


class Task(Future):
    """A coroutine that the loop lets go on when what it waits for is there."""

    def __init__(self, coro, *, loop=None, name=None, context=None, eager_start=False):
        global _count
        super().__init__(loop=loop)
        if not iscoroutine(coro):
            raise TypeError(f"a coroutine was expected, got {coro!r}")
        if name is None:
            _count += 1
            name = f"Task-{_count}"
        self._name = str(name)
        self._coro = coro
        self._waits_for = None
        self._must_cancel = False
        self._asked = 0
        self._context = copy_context() if context is None else context
        _tasks[self] = True
        self._loop.call_soon(self._go_on, context=self._context)

    def _shown(self):
        out = super()._shown()
        if self._asked and self._state == _PENDING:
            out[0] = "cancelling"
        out.insert(1, f"name={self._name!r}")
        out.insert(2, f"coro=<{_coroutine_shown(self._coro)}>")
        if self._waits_for is not None:
            out.insert(3, f"wait_for={self._waits_for!r}")
        return out

    def get_coro(self):
        return self._coro

    def get_context(self):
        return self._context

    def get_name(self):
        return self._name

    def set_name(self, value):
        self._name = str(value)

    def set_result(self, result):
        raise RuntimeError("Task does not support set_result operation")

    def set_exception(self, exception):
        raise RuntimeError("Task does not support set_exception operation")

    def get_stack(self, *, limit=None):
        frame = self._coro.cr_frame
        return [] if frame is None else [frame]

    def cancel(self, msg=None):
        self._is_seen = True
        if self._state != _PENDING:
            return False
        self._asked += 1
        if self._waits_for is not None:
            if self._waits_for.cancel(msg=msg):
                # That one wakes this task with the exception.
                return True
        self._must_cancel = True
        self._message = msg
        return True

    def cancelling(self):
        return self._asked

    def uncancel(self):
        if self._asked > 0:
            self._asked -= 1
            if self._asked == 0:
                self._must_cancel = False
        return self._asked

    def _end(self, state):
        _tasks.pop(self, None)
        super()._end(state)

    def _go_on(self, error=None):
        """Lets the coroutine go on to the next thing that it waits for."""
        global _current
        if self._state != _PENDING:
            raise InvalidStateError(f"_step(): already done: {self!r}, {error!r}")
        if self._must_cancel:
            if not isinstance(error, CancelledError):
                error = self._cancelled_error()
            self._must_cancel = False
        self._waits_for = None
        _current = self
        try:
            if error is None:
                wanted = self._coro.send(None)
            else:
                wanted = self._coro.throw(error)
        except StopIteration as end:
            if self._must_cancel:
                # It was cancelled just before its end.
                self._must_cancel = False
                Future.cancel(self, self._message)
            else:
                Future.set_result(self, end.value)
        except CancelledError as error:
            self._cause_of_cancel = error
            Future.cancel(self)
        except (KeyboardInterrupt, SystemExit) as error:
            Future.set_exception(self, error)
            raise
        except BaseException as error:
            Future.set_exception(self, error)
        else:
            self._wait_for(wanted)
        finally:
            _current = None

    def _wait_for(self, wanted):
        blocking = getattr(wanted, "_asyncio_future_blocking", None)
        problem = None
        if blocking:
            if wanted._loop is not self._loop:
                problem = f"Task {self!r} got Future {wanted!r} attached to a different loop"
            elif wanted is self:
                problem = f"Task cannot await on itself: {self!r}"
            else:
                wanted._asyncio_future_blocking = False
                wanted.add_done_callback(self._wake, context=self._context)
                self._waits_for = wanted
                if self._must_cancel and wanted.cancel(msg=self._message):
                    self._must_cancel = False
                return
        elif wanted is None:
            # A yield without a value lets the others go on once.
            self._loop.call_soon(self._go_on, context=self._context)
            return
        elif blocking is not None:
            problem = f"yield was used instead of yield from in task {self!r} with {wanted!r}"
        else:
            problem = f"Task got bad yield: {wanted!r}"
        self._loop.call_soon(self._go_on, RuntimeError(problem), context=self._context)

    def _wake(self, future):
        problem = None
        try:
            future.result()
        except BaseException as error:
            problem = error
        # Nothing is being dealt with when the coroutine goes on.
        self._go_on(problem)

    _wake.__qualname__ = "Task.task_wakeup"


def _coroutine_shown(coro):
    name = getattr(coro, "__qualname__", None) or type(coro).__name__
    code = getattr(coro, "cr_code", None)
    if code is None:
        return f"{name}()"
    where = f"{code.co_filename}:{code.co_firstlineno}"
    if coro.cr_frame is None:
        return f"{name}() done, defined at {where}"
    return f"{name}() running at {where}"


def current_task(loop=None):
    if loop is None:
        loop = get_running_loop()
    if _current is not None and _current._loop is loop:
        return _current
    return None


def all_tasks(loop=None):
    if loop is None:
        loop = get_running_loop()
    return {x for x in _tasks if x._loop is loop}


def create_task(coro, *, name=None, context=None):
    try:
        loop = get_running_loop()
    except RuntimeError:
        coro.close()
        raise
    return loop.create_task(coro, name=name, context=context)


async def _wait_for_awaitable(x):
    return await x


def ensure_future(coro_or_future, *, loop=None):
    x = coro_or_future
    if isfuture(x):
        if loop is not None and loop is not x._loop:
            raise ValueError("The future belongs to a different loop than the one specified as the loop argument")
        return x
    if not iscoroutine(x):
        if not hasattr(type(x), "__await__"):
            raise TypeError("An asyncio.Future, a coroutine or an awaitable is required")
        x = _wait_for_awaitable(x)
    if loop is None:
        loop = get_event_loop()
    return loop.create_task(x)


def _copy(source, target):
    """What one future has found is what the other one is going to give. One
    of them may be of concurrent.futures."""
    if source.cancelled():
        target.cancel()
        return
    error = source.exception()
    if error is None:
        target.set_result(source.result())
        return
    from concurrent import futures
    if type(error) is futures.CancelledError:
        error = CancelledError(*error.args)
    elif type(error) is futures.InvalidStateError:
        error = InvalidStateError(*error.args)
    target.set_exception(error)


def wrap_future(future, *, loop=None):
    """A future of a loop for one of concurrent.futures."""
    if isfuture(future):
        return future
    from concurrent import futures
    assert isinstance(future, futures.Future), \
        f"concurrent.futures.Future is expected, got {future!r}"
    if loop is None:
        loop = get_event_loop()
    mine = loop.create_future()

    def found():
        if not mine.cancelled():
            _copy(future, mine)

    def is_done(_):
        if not loop.is_closed():
            loop.call_soon_threadsafe(found)

    def is_cancelled(_):
        if mine.cancelled():
            future.cancel()

    mine.add_done_callback(is_cancelled)
    future.add_done_callback(is_done)
    return mine


def run_coroutine_threadsafe(coro, loop):
    """For another thread than that of the loop: a future of
    concurrent.futures."""
    if not iscoroutine(coro):
        raise TypeError("A coroutine object is required")
    from concurrent import futures
    future = futures.Future()

    def begin():
        try:
            task = ensure_future(coro, loop=loop)
        except BaseException as error:
            if future.set_running_or_notify_cancel():
                future.set_exception(error)
            raise

        def is_done(_):
            if task.cancelled():
                future.cancel()
            if future.set_running_or_notify_cancel():
                _copy(task, future)

        def is_cancelled(_):
            if future.cancelled():
                loop.call_soon_threadsafe(task.cancel)

        task.add_done_callback(is_done)
        future.add_done_callback(is_cancelled)

    loop.call_soon_threadsafe(begin)
    return future


# ------------------------------------------------------------ waiting

class _OneTurn:
    """What lets the others go on once."""

    def __await__(self):
        yield


def _set_result_later(future, result):
    if not future.done():
        future.set_result(result)


async def sleep(delay, result=None):
    if delay <= 0:
        await _OneTurn()
        return result
    if delay != delay:
        raise ValueError("Invalid delay: NaN (not a number)")
    loop = get_running_loop()
    future = loop.create_future()
    handle = loop.call_later(delay, _set_result_later, future, result)
    try:
        return await future
    finally:
        handle.cancel()


class _GatheringFuture(Future):
    """The results of several, in their order."""

    def __init__(self, loop, with_errors):
        super().__init__(loop=loop)
        self._children = []
        self._with_errors = with_errors
        self._left = 0
        self._is_asked = False

    def cancel(self, msg=None):
        if self.done():
            return False
        done = False
        for x in self._children:
            if x.cancel(msg=msg):
                done = True
        if done:
            self._is_asked = True
        return done

    def _one_is_done(self, future):
        self._left -= 1
        if self.done():
            if not future.cancelled():
                # Nobody will look at it: that is no mistake.
                future.exception()
            return
        if not self._with_errors:
            if future.cancelled():
                self.set_exception(future._cancelled_error())
                return
            error = future.exception()
            if error is not None:
                self.set_exception(error)
                return
        if self._left > 0:
            return
        results = []
        for x in self._children:
            if x.cancelled():
                results.append(CancelledError("" if x._message is None else x._message))
            else:
                error = x.exception()
                results.append(x.result() if error is None else error)
        if self._is_asked:
            self.set_exception(self._children[-1]._cancelled_error())
        else:
            self.set_result(results)


def gather(*coros_or_futures, return_exceptions=False):
    if not coros_or_futures:
        outer = get_event_loop().create_future()
        outer.set_result([])
        return outer
    known = {}
    children = []
    loop = None
    for x in coros_or_futures:
        if x not in known:
            future = known[x] = ensure_future(x, loop=loop)
            if loop is None:
                loop = future._loop
        children.append(known[x])
    outer = _GatheringFuture(loop, return_exceptions)
    outer._children = children
    outer._left = len(known)
    done = [x for x in known.values() if x.done()]
    for x in known.values():
        if not x.done():
            x.add_done_callback(outer._one_is_done)
    for x in done:
        outer._one_is_done(x)
    return outer


class _Waiter:
    """Wakes somebody when enough of the futures are done."""

    def __init__(self, loop, futures, when):
        self.future = loop.create_future()
        self.futures = futures
        self.left = len(futures)
        self.when = when
        for x in futures:
            x.add_done_callback(self.one_is_done)

    def one_is_done(self, future):
        self.left -= 1
        if (self.left <= 0 or self.when == FIRST_COMPLETED
                or self.when == FIRST_EXCEPTION and not future.cancelled()
                and future.exception() is not None):
            _set_result_later(self.future, None)

    async def wait(self, timeout):
        handle = None
        if timeout is not None:
            handle = self.future._loop.call_later(timeout, _set_result_later, self.future, None)
        try:
            await self.future
        finally:
            if handle is not None:
                handle.cancel()
            for x in self.futures:
                x.remove_done_callback(self.one_is_done)


async def wait(fs, *, timeout=None, return_when=ALL_COMPLETED):
    if isfuture(fs) or iscoroutine(fs):
        raise TypeError(f"expect a list of futures, not {type(fs).__name__}")
    if not fs:
        raise ValueError("Set of Tasks/Futures is empty.")
    if return_when not in (FIRST_COMPLETED, FIRST_EXCEPTION, ALL_COMPLETED):
        raise ValueError(f"Invalid return_when value: {return_when}")
    fs = set(fs)
    if any([iscoroutine(x) for x in fs]):
        raise TypeError("Passing coroutines is forbidden, use tasks explicitly.")
    # Those that are done already say so in the next turn.
    await _Waiter(get_running_loop(), fs, return_when).wait(timeout)
    return {x for x in fs if x.done()}, {x for x in fs if not x.done()}


async def _cancel_and_wait(future):
    waiter = future._loop.create_future()

    def wake(x):
        _set_result_later(waiter, None)

    future.add_done_callback(wake)
    try:
        future.cancel()
        await waiter
    finally:
        future.remove_done_callback(wake)


async def wait_for(fut, timeout):
    if timeout is not None and timeout <= 0:
        fut = ensure_future(fut)
        if fut.done():
            return fut.result()
        await _cancel_and_wait(fut)
        try:
            return fut.result()
        except CancelledError as error:
            raise TimeoutError from error
    async with Timeout(None if timeout is None else get_running_loop().time() + timeout):
        return await fut


class Timeout:
    """`async with timeout(5)`: what takes longer is cancelled."""

    def __init__(self, when):
        self._state = "created"
        self._when = when
        self._handle = None
        self._task = None

    def when(self):
        return self._when

    def reschedule(self, when):
        if self._state != "active":
            if self._state == "created":
                raise RuntimeError("Timeout has not been entered")
            raise RuntimeError(f"Cannot change state of {self._state} Timeout")
        self._when = when
        if self._handle is not None:
            self._handle.cancel()
        self._handle = None
        if when is not None:
            loop = get_running_loop()
            if when <= loop.time():
                self._handle = loop.call_soon(self._is_over)
            else:
                self._handle = loop.call_at(when, self._is_over)

    def expired(self):
        return self._state in ("expiring", "expired")

    def __repr__(self):
        when = ""
        if self._state == "active":
            when = f" when={None if self._when is None else round(self._when, 3)}"
        return f"<Timeout [{self._state}]{when}>"

    async def __aenter__(self):
        if self._state != "created":
            raise RuntimeError("Timeout has already been entered")
        task = current_task()
        if task is None:
            raise RuntimeError("Timeout should be used inside a task")
        self._state = "active"
        self._task = task
        self._asked = task.cancelling()
        self.reschedule(self._when)
        return self

    async def __aexit__(self, exc_type, exc_val, exc_tb):
        if self._handle is not None:
            self._handle.cancel()
            self._handle = None
        if self._state == "expiring":
            self._state = "expired"
            if self._task.uncancel() <= self._asked and exc_type is not None:
                if issubclass(exc_type, CancelledError):
                    raise TimeoutError from exc_val
        elif self._state == "active":
            self._state = "finished"

    def _is_over(self):
        self._task.cancel()
        self._state = "expiring"
        self._handle = None


def timeout(delay):
    return Timeout(None if delay is None else get_running_loop().time() + delay)


def timeout_at(when):
    return Timeout(when)


class _AsCompletedIterator:
    """The futures in the order in which they are done."""

    def __init__(self, futures, timeout):
        self._loop = get_event_loop()
        self._left = len(futures)
        self._waiting = set()
        self._done = deque()
        self._readers = deque()
        self._is_late = False
        self._handle = None
        self._timeout = timeout
        for x in futures:
            x = ensure_future(x, loop=self._loop)
            self._waiting.add(x)
            x.add_done_callback(self._one_is_done)
        if timeout is not None and self._waiting:
            self._handle = self._loop.call_later(timeout, self._end)

    def _one_is_done(self, future):
        if future not in self._waiting:
            return
        self._waiting.remove(future)
        self._done.append(future)
        self._wake()
        if not self._waiting and self._handle is not None:
            self._handle.cancel()

    def _end(self):
        self._is_late = True
        self._waiting.clear()
        while self._readers:
            self._wake()

    def _wake(self):
        while self._readers:
            x = self._readers.popleft()
            if not x.done():
                x.set_result(None)
                break

    async def _next(self, with_result=True):
        while not self._done:
            if self._is_late:
                raise TimeoutError
            waiter = self._loop.create_future()
            self._readers.append(waiter)
            await waiter
        future = self._done.popleft()
        return future.result() if with_result else future

    def __iter__(self):
        return self

    def __next__(self):
        if not self._left:
            raise StopIteration
        self._left -= 1
        return self._next()

    def __aiter__(self):
        return self

    async def __anext__(self):
        if not self._left:
            raise StopAsyncIteration
        self._left -= 1
        return await self._next(False)


def as_completed(fs, *, timeout=None):
    if isfuture(fs) or iscoroutine(fs):
        raise TypeError(f"expect an iterable of futures, not {type(fs).__name__}")
    return _AsCompletedIterator(set(fs), timeout)


def shield(arg):
    inner = ensure_future(arg)
    if inner.done():
        return inner
    outer = inner._loop.create_future()

    def inner_is_done(inner):
        if outer.cancelled():
            if not inner.cancelled():
                inner.exception()
        elif inner.cancelled():
            outer.cancel()
        else:
            error = inner.exception()
            if error is None:
                outer.set_result(inner.result())
            else:
                outer.set_exception(error)

    def outer_is_done(outer):
        if not inner.done():
            inner.remove_done_callback(inner_is_done)

    inner.add_done_callback(inner_is_done)
    outer.add_done_callback(outer_is_done)
    return outer


async def to_thread(func, /, *args, **kwargs):
    context = copy_context()
    return await get_running_loop().run_in_executor(
        None, lambda: context.run(func, *args, **kwargs))


class TaskGroup:
    """`async with TaskGroup() as group`: goes on when all its tasks are done.
    When one fails, the others are cancelled."""

    def __init__(self):
        self._is_entered = False
        self._is_left = False
        self._is_ending = False
        self._parent = None
        self._must_cancel_parent = False
        self._tasks = {}
        self._errors = []
        self._base_error = None
        self._waiter = None

    def __repr__(self):
        info = [""]
        if self._tasks:
            info.append(f"tasks={len(self._tasks)}")
        if self._errors:
            info.append(f"errors={len(self._errors)}")
        if self._is_ending:
            info.append("cancelling")
        elif self._is_entered:
            info.append("entered")
        return f"<TaskGroup{' '.join(info)}>"

    async def __aenter__(self):
        if self._is_entered:
            raise RuntimeError(f"TaskGroup {self!r} has already been entered")
        self._is_entered = True
        self._parent = current_task()
        if self._parent is None:
            raise RuntimeError(f"TaskGroup {self!r} cannot determine the parent task")
        return self

    async def __aexit__(self, kind, error, trace):
        self._is_left = True
        if isinstance(error, (SystemExit, KeyboardInterrupt)) and self._base_error is None:
            self._base_error = error
        cancelled = error if isinstance(error, CancelledError) else None
        if error is not None and not self._is_ending:
            self._end_all()
        while self._tasks:
            if self._waiter is None:
                self._waiter = get_running_loop().create_future()
            try:
                await self._waiter
            except CancelledError as x:
                if not self._is_ending:
                    cancelled = x
                    self._end_all()
            self._waiter = None
        if self._base_error is not None:
            raise self._base_error
        if self._must_cancel_parent:
            # The group has cancelled its own task, and that is over now.
            if self._parent.uncancel() == 0:
                cancelled = None
        if cancelled is not None and not self._errors:
            raise cancelled
        if error is not None and not isinstance(error, CancelledError):
            self._errors.append(error)
        if self._errors:
            if self._parent.cancelling():
                self._parent.uncancel()
                self._parent.cancel()
            raise BaseExceptionGroup("unhandled errors in a TaskGroup", self._errors) from None

    def create_task(self, coro, *, name=None, context=None):
        problem = None
        if not self._is_entered:
            problem = f"TaskGroup {self!r} has not been entered"
        elif self._is_left and not self._tasks:
            problem = f"TaskGroup {self!r} is finished"
        elif self._is_ending:
            problem = f"TaskGroup {self!r} is shutting down"
        if problem is not None:
            coro.close()
            raise RuntimeError(problem)
        task = get_running_loop().create_task(coro, name=name, context=context)
        self._tasks[task] = True
        task.add_done_callback(self._one_is_done)
        return task

    def _end_all(self):
        self._is_ending = True
        for x in list(self._tasks):
            if not x.done():
                x.cancel()

    def _one_is_done(self, task):
        del self._tasks[task]
        if self._waiter is not None and not self._tasks:
            _set_result_later(self._waiter, True)
        if task.cancelled():
            return
        error = task.exception()
        if error is None:
            return
        self._errors.append(error)
        if isinstance(error, (SystemExit, KeyboardInterrupt)) and self._base_error is None:
            self._base_error = error
        if self._parent.done():
            task._loop.call_exception_handler({
                "message": f"Task {task!r} has errored out but its parent "
                           f"task {self._parent} is already completed",
                "exception": error,
                "task": task,
            })
            return
        if not self._is_ending and not self._must_cancel_parent:
            self._end_all()
            self._must_cancel_parent = True
            self._parent.cancel()


# ------------------------------------------------------------ running

class Runner:
    """A loop for several calls of run()."""

    def __init__(self, *, debug=None, loop_factory=None):
        self._debug = debug
        self._factory = loop_factory
        self._loop = None
        self._is_closed = False
        self._context = None

    def __enter__(self):
        self.get_loop()
        return self

    def __exit__(self, exc_type, exc_val, exc_tb):
        self.close()

    def get_loop(self):
        if self._is_closed:
            raise RuntimeError("Runner is closed")
        if self._loop is None:
            self._loop = (self._factory or new_event_loop)()
            set_event_loop(self._loop)
            if self._debug is not None:
                self._loop.set_debug(self._debug)
            self._context = copy_context()
        return self._loop

    def run(self, coro, *, context=None):
        if not iscoroutine(coro):
            raise ValueError(f"a coroutine was expected, got {coro!r}")
        if _running is not None:
            raise RuntimeError("Runner.run() cannot be called from a running event loop")
        loop = self.get_loop()
        task = loop.create_task(coro, context=self._context if context is None else context)
        try:
            return loop.run_until_complete(task)
        except KeyboardInterrupt:
            # As in Python, the task is cancelled, and may clean up.
            if not task.done():
                task.cancel()
                try:
                    loop.run_until_complete(task)
                except CancelledError:
                    pass
            raise

    def close(self):
        if self._loop is None or self._is_closed:
            self._is_closed = True
            return
        loop = self._loop
        try:
            _cancel_all(loop)
        finally:
            _tell_unseen(loop)
            # Python has two more tasks here, which close generators and
            # threads: the names of later tasks count them.
            global _count
            _count += 2
            set_event_loop(None)
            loop.close()
            self._loop = None
            self._is_closed = True


def _cancel_all(loop):
    left = [x for x in _tasks if x._loop is loop]
    if not left:
        return
    for x in left:
        x.cancel()
    loop.run_until_complete(gather(*left, return_exceptions=True))
    for x in left:
        if not x.cancelled() and x.exception() is not None:
            loop.call_exception_handler({
                "message": "unhandled exception during asyncio.run() shutdown",
                "exception": x.exception(),
                "task": x,
            })


def run(main, *, debug=None, loop_factory=None):
    if _running is not None:
        raise RuntimeError("asyncio.run() cannot be called from a running event loop")
    with Runner(debug=debug, loop_factory=loop_factory) as runner:
        return runner.run(main)


# ------------------------------------------------------------ locks

class _WithLock:
    """`async with lock`."""

    async def __aenter__(self):
        await self.acquire()
        return None

    async def __aexit__(self, exc_type, exc, tb):
        self.release()


def _shown_with(x, extra, waiters):
    if waiters:
        extra = f"{extra}, waiters:{len(waiters)}"
    return f"<asyncio.locks.{type(x).__name__} object at {id(x):#x} [{extra}]>"


def _wake_one(waiters):
    for x in waiters:
        if not x.done():
            x.set_result(True)
            break


class Lock(_WithLock):
    def __init__(self):
        self._waiters = deque()
        self._locked = False

    def __repr__(self):
        return _shown_with(self, "locked" if self._locked else "unlocked", self._waiters)

    def locked(self):
        return self._locked

    async def acquire(self):
        if not self._locked and all([x.cancelled() for x in self._waiters]):
            self._locked = True
            return True
        future = get_running_loop().create_future()
        self._waiters.append(future)
        try:
            try:
                await future
            finally:
                self._waiters.remove(future)
        except CancelledError:
            if not self._locked:
                _wake_one(self._waiters)
            raise
        self._locked = True
        return True

    def release(self):
        if not self._locked:
            raise RuntimeError("Lock is not acquired.")
        self._locked = False
        if self._waiters and not self._waiters[0].done():
            self._waiters[0].set_result(True)


class Event:
    def __init__(self):
        self._waiters = deque()
        self._value = False

    def __repr__(self):
        return _shown_with(self, "set" if self._value else "unset", self._waiters)

    def is_set(self):
        return self._value

    def set(self):
        if not self._value:
            self._value = True
            for x in self._waiters:
                if not x.done():
                    x.set_result(True)

    def clear(self):
        self._value = False

    async def wait(self):
        if self._value:
            return True
        future = get_running_loop().create_future()
        self._waiters.append(future)
        try:
            await future
            return True
        finally:
            self._waiters.remove(future)


class Condition(_WithLock):
    def __init__(self, lock=None):
        self._lock = Lock() if lock is None else lock
        self._waiters = deque()
        self.locked = self._lock.locked
        self.acquire = self._lock.acquire
        self.release = self._lock.release

    def __repr__(self):
        return _shown_with(self, "locked" if self.locked() else "unlocked", self._waiters)

    async def wait(self):
        if not self.locked():
            raise RuntimeError("cannot wait on un-acquired lock")
        future = get_running_loop().create_future()
        self.release()
        try:
            try:
                self._waiters.append(future)
                try:
                    await future
                    return True
                finally:
                    self._waiters.remove(future)
            finally:
                error = None
                while True:
                    try:
                        await self.acquire()
                        break
                    except CancelledError as x:
                        error = x
                if error is not None:
                    raise error
        except BaseException:
            # This one may have been woken for something: another gets it.
            self._wake(1)
            raise

    async def wait_for(self, predicate):
        result = predicate()
        while not result:
            await self.wait()
            result = predicate()
        return result

    def notify(self, n=1):
        if not self.locked():
            raise RuntimeError("cannot notify on un-acquired lock")
        self._wake(n)

    def _wake(self, n):
        for x in self._waiters:
            if n <= 0:
                break
            if not x.done():
                n -= 1
                x.set_result(False)

    def notify_all(self):
        self.notify(len(self._waiters))


class Semaphore(_WithLock):
    def __init__(self, value=1):
        if value < 0:
            raise ValueError("Semaphore initial value must be >= 0")
        self._waiters = deque()
        self._value = value

    def __repr__(self):
        extra = "locked" if self.locked() else f"unlocked, value:{self._value}"
        return _shown_with(self, extra, self._waiters)

    def locked(self):
        return self._value == 0 or any([not x.cancelled() for x in self._waiters])

    async def acquire(self):
        if not self.locked():
            self._value -= 1
            return True
        future = get_running_loop().create_future()
        self._waiters.append(future)
        try:
            try:
                await future
            finally:
                self._waiters.remove(future)
        except CancelledError:
            if future.done() and not future.cancelled():
                # It has got one and does not want it any more.
                self._value += 1
            raise
        finally:
            while self._value > 0 and self._next():
                pass
        return True

    def release(self):
        self._value += 1
        self._next()

    def _next(self):
        for x in self._waiters:
            if not x.done():
                self._value -= 1
                x.set_result(True)
                return True
        return False


class BoundedSemaphore(Semaphore):
    def __init__(self, value=1):
        self._most = value
        super().__init__(value)

    def release(self):
        if self._value >= self._most:
            raise ValueError("BoundedSemaphore released too many times")
        super().release()


class Barrier:
    def __init__(self, parties):
        if parties < 1:
            raise ValueError("parties must be >= 1")
        self._cond = Condition()
        self._parties = parties
        self._state = "filling"
        self._count = 0

    def __repr__(self):
        extra = self._state
        if self._state != "broken":
            extra += f", waiters:{self.n_waiting}/{self._parties}"
        return f"<asyncio.locks.Barrier object at {id(self):#x} [{extra}]>"

    async def __aenter__(self):
        return await self.wait()

    async def __aexit__(self, *args):
        pass

    @property
    def parties(self):
        return self._parties

    @property
    def n_waiting(self):
        return self._count if self._state == "filling" else 0

    @property
    def broken(self):
        return self._state == "broken"

    async def wait(self):
        async with self._cond:
            await self._cond.wait_for(lambda: self._state not in ("draining", "resetting"))
            if self._state == "broken":
                raise BrokenBarrierError("Barrier aborted")
            index = self._count
            self._count += 1
            try:
                if index + 1 == self._parties:
                    self._state = "draining"
                    self._cond.notify_all()
                else:
                    await self._cond.wait_for(lambda: self._state != "filling")
                    if self._state in ("broken", "resetting"):
                        raise BrokenBarrierError("Abort or reset of barrier")
                return index
            finally:
                self._count -= 1
                if self._count == 0:
                    if self._state in ("resetting", "draining"):
                        self._state = "filling"
                    self._cond.notify_all()

    async def reset(self):
        async with self._cond:
            if self._count > 0:
                if self._state != "resetting":
                    self._state = "resetting"
            else:
                self._state = "filling"
            self._cond.notify_all()

    async def abort(self):
        async with self._cond:
            self._state = "broken"
            self._cond.notify_all()


# ------------------------------------------------------------ queues

class QueueEmpty(Exception):
    """Raised when Queue.get_nowait() is called on an empty Queue."""


class QueueFull(Exception):
    """Raised when the Queue.put_nowait() method is called on a full Queue."""


class QueueShutDown(Exception):
    """Raised when putting on to or getting from a shut-down Queue."""


class Queue:
    def __init__(self, maxsize=0):
        self._maxsize = maxsize
        self._getters = deque()
        self._putters = deque()
        self._unfinished_tasks = 0
        self._finished = Event()
        self._finished.set()
        self._is_shutdown = False
        self._init(maxsize)

    def _init(self, maxsize):
        self._queue = deque()

    def _get(self):
        return self._queue.popleft()

    def _put(self, item):
        self._queue.append(item)

    def _wake(self, waiters):
        while waiters:
            x = waiters.popleft()
            if not x.done():
                x.set_result(None)
                break

    def _shown(self):
        out = f"maxsize={self._maxsize!r}"
        if getattr(self, "_queue", None):
            out += f" _queue={list(self._queue)!r}"
        if self._getters:
            out += f" _getters[{len(self._getters)}]"
        if self._putters:
            out += f" _putters[{len(self._putters)}]"
        if self._unfinished_tasks:
            out += f" tasks={self._unfinished_tasks}"
        if self._is_shutdown:
            out += " shutdown"
        return out

    def __repr__(self):
        return f"<{type(self).__name__} at {id(self):#x} {self._shown()}>"

    def __str__(self):
        return f"<{type(self).__name__} {self._shown()}>"

    def qsize(self):
        return len(self._queue)

    @property
    def maxsize(self):
        return self._maxsize

    def empty(self):
        return not self._queue

    def full(self):
        return 0 < self._maxsize <= self.qsize()

    async def put(self, item):
        while self.full():
            if self._is_shutdown:
                raise QueueShutDown
            waiter = get_running_loop().create_future()
            self._putters.append(waiter)
            try:
                await waiter
            except:
                waiter.cancel()
                try:
                    self._putters.remove(waiter)
                except ValueError:
                    pass
                if not self.full() and not waiter.cancelled():
                    self._wake(self._putters)
                raise
        return self.put_nowait(item)

    def put_nowait(self, item):
        if self._is_shutdown:
            raise QueueShutDown
        if self.full():
            raise QueueFull
        self._put(item)
        self._unfinished_tasks += 1
        self._finished.clear()
        self._wake(self._getters)

    async def get(self):
        while self.empty():
            if self._is_shutdown:
                raise QueueShutDown
            waiter = get_running_loop().create_future()
            self._getters.append(waiter)
            try:
                await waiter
            except:
                waiter.cancel()
                try:
                    self._getters.remove(waiter)
                except ValueError:
                    pass
                if not self.empty() and not waiter.cancelled():
                    self._wake(self._getters)
                raise
        return self.get_nowait()

    def get_nowait(self):
        if self.empty():
            if self._is_shutdown:
                raise QueueShutDown
            raise QueueEmpty
        item = self._get()
        self._wake(self._putters)
        return item

    def task_done(self):
        if self._unfinished_tasks <= 0:
            raise ValueError("task_done() called too many times")
        self._unfinished_tasks -= 1
        if self._unfinished_tasks == 0:
            self._finished.set()

    async def join(self):
        if self._unfinished_tasks > 0:
            await self._finished.wait()

    def shutdown(self, immediate=False):
        self._is_shutdown = True
        if immediate:
            while not self.empty():
                self._get()
                if self._unfinished_tasks > 0:
                    self._unfinished_tasks -= 1
            if self._unfinished_tasks == 0:
                self._finished.set()
        for waiters in (self._getters, self._putters):
            while waiters:
                x = waiters.popleft()
                if not x.done():
                    x.set_result(None)

    def __class_getitem__(cls, item):
        from types import GenericAlias
        return GenericAlias(cls, item)


class PriorityQueue(Queue):
    def _init(self, maxsize):
        self._queue = []

    def _put(self, item):
        heapq.heappush(self._queue, item)

    def _get(self):
        return heapq.heappop(self._queue)


class LifoQueue(Queue):
    def _init(self, maxsize):
        self._queue = []

    def _put(self, item):
        self._queue.append(item)

    def _get(self):
        return self._queue.pop()


# ------------------------------------------------------------ what Osumium lacks

async def open_connection(host=None, port=None, **kwds):
    raise NotImplementedError("Osumium has no network yet")


async def start_server(client_connected_cb, host=None, port=None, **kwds):
    raise NotImplementedError("Osumium has no network yet")
