"""In Python, programs that take one call after the other. In Osumium these are
threads of the same program: they get copies of the arguments, as another
program would, but see the same variables."""

from concurrent.futures import _base
from concurrent.futures.thread import ThreadPoolExecutor
from copy import deepcopy
from os import process_cpu_count


class BrokenProcessPool(_base.BrokenExecutor):
    pass


def _call(fn, args, kwargs):
    return deepcopy(fn(*args, **kwargs))


class ProcessPoolExecutor(_base.Executor):
    def __init__(self, max_workers=None, mp_context=None, initializer=None,
                 initargs=(), *, max_tasks_per_child=None):
        if max_workers is None:
            max_workers = process_cpu_count() or 1
        elif max_workers <= 0:
            raise ValueError("max_workers must be greater than 0")
        if initializer is not None and not callable(initializer):
            raise TypeError("initializer must be a callable")
        if max_tasks_per_child is not None:
            if not isinstance(max_tasks_per_child, int):
                raise TypeError("max_tasks_per_child must be an integer")
            if max_tasks_per_child <= 0:
                raise ValueError("max_tasks_per_child must be >= 1")
        self._max_workers = max_workers
        self._pool = ThreadPoolExecutor(max_workers, "Process", initializer, initargs)

    def submit(self, fn, /, *args, **kwargs):
        return self._pool.submit(_call, fn, deepcopy(args), deepcopy(kwargs))

    def map(self, fn, *iterables, timeout=None, chunksize=1):
        if chunksize < 1:
            raise ValueError("chunksize must be >= 1.")
        return super().map(fn, *iterables, timeout=timeout)

    def shutdown(self, wait=True, *, cancel_futures=False):
        self._pool.shutdown(wait, cancel_futures=cancel_futures)
