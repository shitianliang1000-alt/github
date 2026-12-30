"""How long something takes."""

import time

__all__ = ["Timer", "timeit", "repeat", "default_timer"]

default_timer = time.perf_counter
default_number = 1000000
default_repeat = 5


class Timer:
    def __init__(self, stmt="pass", setup="pass", timer=default_timer,
                 globals=None):
        self.timer = timer
        self._setup = _function(setup, "setup")
        self._stmt = _function(stmt, "stmt")

    def timeit(self, number=default_number):
        stmt = self._stmt
        if self._setup is not None:
            self._setup()
        timer = self.timer
        if stmt is None:
            start = timer()
            for i in range(number):
                pass
            return timer() - start
        start = timer()
        for i in range(number):
            stmt()
        return timer() - start

    def repeat(self, repeat=default_repeat, number=default_number):
        return [self.timeit(number) for i in range(repeat)]

    def autorange(self, callback=None):
        """How many rounds take at least 0.2 seconds."""
        i = 1
        while True:
            for j in 1, 2, 5:
                number = i * j
                taken = self.timeit(number)
                if callback:
                    callback(number, taken)
                if taken >= 0.2:
                    return number, taken
            i *= 10

    def print_exc(self, file=None):
        import traceback
        traceback.print_exc(file=file)


def _function(code, name):
    if callable(code):
        return code
    if not isinstance(code, str):
        raise ValueError(name + " is neither a string nor callable")
    if code.strip() in ("", "pass"):
        return None
    raise NotImplementedError(
        "Osumium compiles a program before it runs, so timeit takes functions "
        "and no code in texts: timeit.timeit(lambda: f(x))")


def timeit(stmt="pass", setup="pass", timer=default_timer,
           number=default_number, globals=None):
    return Timer(stmt, setup, timer, globals).timeit(number)


def repeat(stmt="pass", setup="pass", timer=default_timer,
           repeat=default_repeat, number=default_number, globals=None):
    return Timer(stmt, setup, timer, globals).repeat(repeat, number)
