"""Ctrl+C while tests are made: with `installHandler` it lets the running test
end."""

_results = []
_kept = [None]


def registerResult(result):
    if _kept[0] is not None:
        _results.append(result)


def removeResult(result):
    if result in _results:
        _results.remove(result)
        return True
    return False


def installHandler():
    import signal
    if _kept[0] is None:
        before = _kept[0] = signal.getsignal(signal.SIGINT)
        called = [False]

        def handler(number, frame):
            if called[0]:
                before(number, frame)
            called[0] = True
            for result in _results:
                result.stop()

        signal.signal(signal.SIGINT, handler)


def removeHandler(method=None):
    import signal
    if method is not None:
        def inner(*args, **kwargs):
            before = signal.getsignal(signal.SIGINT)
            removeHandler()
            try:
                return method(*args, **kwargs)
            finally:
                signal.signal(signal.SIGINT, before)
        return inner
    if _kept[0] is not None:
        signal.signal(signal.SIGINT, _kept[0])
        _kept[0] = None
