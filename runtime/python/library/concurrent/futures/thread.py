"""Threads that take one call after the other."""

import _threads
import threading
from concurrent.futures import _base
from concurrent.futures._base import _complain
from os import process_cpu_count
from queue import Empty, SimpleQueue

_state = {"ends": False, "pools": 0}
# For each thread the queue from which it takes its work.
_queues = {}


def _end():
    """The statements of the program have ended: no thread waits for more."""
    _state["ends"] = True
    items = list(_queues.items())
    for thread, queue in items:
        queue.put(None)
    for thread, queue in items:
        thread.join()


threading._register_atexit(_end)


class BrokenThreadPool(_base.BrokenExecutor):
    pass


class _WorkItem:
    __slots__ = ("future", "fn", "args", "kwargs")

    def __init__(self, future, fn, args, kwargs):
        self.future = future
        self.fn = fn
        self.args = args
        self.kwargs = kwargs

    def run(self):
        if not self.future.set_running_or_notify_cancel():
            return
        try:
            result = self.fn(*self.args, **self.kwargs)
        except BaseException as error:
            self.future.set_exception(error)
        else:
            self.future.set_result(result)


def _work(pool):
    if pool._initializer is not None:
        try:
            pool._initializer(*pool._initargs)
        except BaseException as error:
            _complain("Exception in initializer:", error)
            pool._break()
            return
    queue = pool._work_queue
    while True:
        try:
            item = queue.get_nowait()
        except Empty:
            pool._idle += 1
            item = queue.get()
        if item is not None:
            item.run()
            del item
        elif _state["ends"] or pool._shutdown:
            # The others are to end, too.
            queue.put(None)
            return


class ThreadPoolExecutor(_base.Executor):
    def __init__(self, max_workers=None, thread_name_prefix="",
                 initializer=None, initargs=()):
        if max_workers is None:
            max_workers = min(32, (process_cpu_count() or 1) + 4)
        if max_workers <= 0:
            raise ValueError("max_workers must be greater than 0")
        if initializer is not None and not callable(initializer):
            raise TypeError("initializer must be a callable")
        self._max_workers = max_workers
        self._work_queue = SimpleQueue()
        self._idle = 0
        self._threads = set()
        self._broken = False
        self._shutdown = False
        self._thread_name_prefix = thread_name_prefix
        if not thread_name_prefix:
            self._thread_name_prefix = f"ThreadPoolExecutor-{_state['pools']}"
            _state["pools"] += 1
        self._initializer = initializer
        self._initargs = initargs

    def submit(self, fn, /, *args, **kwargs):
        if self._broken:
            raise BrokenThreadPool(self._broken)
        if self._shutdown:
            raise RuntimeError("cannot schedule new futures after shutdown")
        if _state["ends"]:
            raise RuntimeError(
                "cannot schedule new futures after interpreter shutdown")
        future = _base.Future()
        item = _WorkItem(future, fn, args, kwargs)
        if not _threads.can_start():
            # With an older Node.js, the calls are made one after the other.
            if self._initializer is not None:
                self._initializer(*self._initargs)
                self._initializer = None
            item.run()
            return future
        self._work_queue.put(item)
        if self._idle:
            self._idle -= 1
        elif len(self._threads) < self._max_workers:
            name = f"{self._thread_name_prefix or self}_{len(self._threads)}"
            thread = threading.Thread(name=name, target=_work, args=(self,))
            self._threads.add(thread)
            _queues[thread] = self._work_queue
            thread.start()
        return future

    def _break(self):
        self._broken = ("A thread initializer failed, the thread pool is not "
                        "usable anymore")
        while True:
            try:
                item = self._work_queue.get_nowait()
            except Empty:
                break
            if item is not None:
                item.future.set_exception(BrokenThreadPool(self._broken))

    def shutdown(self, wait=True, *, cancel_futures=False):
        self._shutdown = True
        if cancel_futures:
            while True:
                try:
                    item = self._work_queue.get_nowait()
                except Empty:
                    break
                if item is not None:
                    item.future.cancel()
        self._work_queue.put(None)
        if wait:
            for thread in self._threads:
                thread.join()
