"""Files that start anew when they are full or a day is over, and others."""

import logging
import os
import time

DEFAULT_TCP_LOGGING_PORT = 9020
DEFAULT_UDP_LOGGING_PORT = 9021
DEFAULT_HTTP_LOGGING_PORT = 9022
DEFAULT_SOAP_LOGGING_PORT = 9023
SYSLOG_UDP_PORT = 514
SYSLOG_TCP_PORT = 514


class BaseRotatingHandler(logging.FileHandler):
    namer = None
    rotator = None

    def __init__(self, filename, mode, encoding=None, delay=False,
                 errors=None):
        logging.FileHandler.__init__(self, filename, mode=mode,
                                     encoding=encoding, delay=delay,
                                     errors=errors)

    def emit(self, record):
        try:
            if self.shouldRollover(record):
                self.doRollover()
            logging.FileHandler.emit(self, record)
        except Exception:
            self.handleError(record)

    def rotation_filename(self, default_name):
        if callable(self.namer):
            return self.namer(default_name)
        return default_name

    def rotate(self, source, dest):
        if callable(self.rotator):
            self.rotator(source, dest)
        elif os.path.exists(source):
            os.rename(source, dest)

    def _close_stream(self):
        if self.stream:
            self.stream.close()
            self.stream = None

    def _is_no_file(self):
        """Something like /dev/null, which cannot be renamed."""
        return os.path.exists(self.baseFilename) and \
            not os.path.isfile(self.baseFilename)


class RotatingFileHandler(BaseRotatingHandler):
    def __init__(self, filename, mode="a", maxBytes=0, backupCount=0,
                 encoding=None, delay=False, errors=None):
        if maxBytes > 0:
            mode = "a"
        BaseRotatingHandler.__init__(self, filename, mode, encoding=encoding,
                                     delay=delay, errors=errors)
        self.maxBytes = maxBytes
        self.backupCount = backupCount

    def doRollover(self):
        self._close_stream()
        for i in range(self.backupCount - 1, -1, -1):
            source = self.baseFilename
            if i > 0:
                source = self.rotation_filename(f"{source}.{i}")
                if not os.path.exists(source):
                    continue
            dest = self.rotation_filename(f"{self.baseFilename}.{i + 1}")
            if os.path.exists(dest):
                os.remove(dest)
            if i > 0:
                os.rename(source, dest)
            else:
                self.rotate(source, dest)
        if not self.delay:
            self.stream = self._open()

    def shouldRollover(self, record):
        if self.stream is None:
            self.stream = self._open()
        if self.maxBytes > 0:
            size = self.stream.tell()
            if size == 0:
                return False
            if size + len(self.format(record) + "\n") >= self.maxBytes:
                return not self._is_no_file()
        return False


_DAY = 24 * 60 * 60


class TimedRotatingFileHandler(BaseRotatingHandler):
    def __init__(self, filename, when="h", interval=1, backupCount=0,
                 encoding=None, delay=False, utc=False, atTime=None,
                 errors=None):
        self.when = when.upper()
        self.backupCount = backupCount
        self.utc = utc
        self.atTime = atTime
        if self.when == "S":
            self.interval = 1
            self.suffix = "%Y-%m-%d_%H-%M-%S"
        elif self.when == "M":
            self.interval = 60
            self.suffix = "%Y-%m-%d_%H-%M"
        elif self.when == "H":
            self.interval = 60 * 60
            self.suffix = "%Y-%m-%d_%H"
        elif self.when == "D" or self.when == "MIDNIGHT":
            self.interval = _DAY
            self.suffix = "%Y-%m-%d"
        elif self.when.startswith("W"):
            self.interval = _DAY * 7
            if len(self.when) != 2:
                raise ValueError("You must specify a day for weekly rollover "
                                 f"from 0 to 6 (0 is Monday): {self.when}")
            if self.when[1] < "0" or self.when[1] > "6":
                raise ValueError("Invalid day specified for weekly rollover: "
                                 + self.when)
            self.dayOfWeek = int(self.when[1])
            self.suffix = "%Y-%m-%d"
        else:
            raise ValueError("Invalid rollover interval specified: " +
                             self.when)
        self.interval *= interval
        filename = os.fspath(filename)
        BaseRotatingHandler.__init__(self, filename, "a", encoding=encoding,
                                     delay=delay, errors=errors)
        # A file that is there already goes on from its last change.
        if os.path.exists(filename):
            now = int(os.stat(filename).st_mtime)
        else:
            now = int(time.time())
        self.rolloverAt = self.computeRollover(now)

    def _parts(self, seconds):
        return time.gmtime(seconds) if self.utc else time.localtime(seconds)

    def computeRollover(self, currentTime):
        """The time of the next change after this one."""
        result = currentTime + self.interval
        if self.when != "MIDNIGHT" and not self.when.startswith("W"):
            return result
        t = self._parts(currentTime)
        day = t[6]
        at = _DAY
        if self.atTime is not None:
            at = (self.atTime.hour * 60 + self.atTime.minute) * 60 + \
                self.atTime.second
        left = at - ((t[3] * 60 + t[4]) * 60 + t[5])
        if left <= 0:
            # It is over for today.
            left += _DAY
            day = (day + 1) % 7
        result = currentTime + left
        if self.when.startswith("W"):
            if day != self.dayOfWeek:
                result += (self.dayOfWeek - day) % 7 * _DAY
            result += self.interval - _DAY * 7
        else:
            result += self.interval - _DAY
        if not self.utc:
            # Where the clocks change in between.
            was = t[-1]
            then = time.localtime(result)[-1]
            if was != then:
                if not was:
                    if not time.localtime(result - 3600)[-1]:
                        return result
                    result -= 3600
                else:
                    result += 3600
        return result

    def shouldRollover(self, record):
        if int(time.time()) >= self.rolloverAt:
            if self._is_no_file():
                self.rolloverAt = self.computeRollover(int(time.time()))
                return False
            return True
        return False

    def getFilesToDelete(self):
        folder, base = os.path.split(self.baseFilename)
        shape = time.strftime(self.suffix, time.gmtime(0))
        found = []
        for name in os.listdir(folder):
            # With a namer the time can stand anywhere in the name.
            for i in range(len(name) - len(shape) + 1):
                end = name[i:i + len(shape)]
                if _is_like(end, shape) and os.path.basename(
                        self.rotation_filename(self.baseFilename + "." +
                                               end)) == name:
                    found.append(os.path.join(folder, name))
                    break
        if len(found) < self.backupCount:
            return []
        found.sort()
        return found[:len(found) - self.backupCount]

    def doRollover(self):
        now = int(time.time())
        begun = self.rolloverAt - self.interval
        t = self._parts(begun)
        if not self.utc:
            is_summer = time.localtime(now)[-1]
            if is_summer != t[-1]:
                t = time.localtime(begun + (3600 if is_summer else -3600))
        dest = self.rotation_filename(self.baseFilename + "." +
                                      time.strftime(self.suffix, t))
        if os.path.exists(dest):
            # It has been done already.
            return
        self._close_stream()
        self.rotate(self.baseFilename, dest)
        if self.backupCount > 0:
            for path in self.getFilesToDelete():
                os.remove(path)
        if not self.delay:
            self.stream = self._open()
        self.rolloverAt = self.computeRollover(now)


def _is_like(text, shape):
    """Whether it has the same signs, and digits where there are some."""
    for a, b in zip(shape, text):
        if (not b.isdecimal()) if a.isdecimal() else a != b:
            return False
    return True


class WatchedFileHandler(logging.FileHandler):
    """Opens its file again when another program has moved it away."""

    def __init__(self, filename, mode="a", encoding=None, delay=False,
                 errors=None):
        logging.FileHandler.__init__(self, filename, mode=mode,
                                     encoding=encoding, delay=delay,
                                     errors=errors)
        self.dev = self.ino = -1
        self._statstream()

    def _statstream(self):
        if self.stream:
            found = os.stat(self.baseFilename)
            self.dev = found.st_dev
            self.ino = found.st_ino

    def reopenIfNeeded(self):
        try:
            found = os.stat(self.baseFilename)
        except FileNotFoundError:
            found = None
        if found is None or found.st_dev != self.dev or \
                found.st_ino != self.ino:
            if self.stream is not None:
                self.stream.flush()
                self.stream.close()
                self.stream = None
                self.stream = self._open()
                self._statstream()

    def emit(self, record):
        self.reopenIfNeeded()
        logging.FileHandler.emit(self, record)


class BufferingHandler(logging.Handler):
    """Keeps the notes until there are many."""

    def __init__(self, capacity):
        logging.Handler.__init__(self)
        self.capacity = capacity
        self.buffer = []

    def shouldFlush(self, record):
        return len(self.buffer) >= self.capacity

    def emit(self, record):
        self.buffer.append(record)
        if self.shouldFlush(record):
            self.flush()

    def flush(self):
        self.buffer.clear()

    def close(self):
        try:
            self.flush()
        finally:
            logging.Handler.close(self)


class MemoryHandler(BufferingHandler):
    """Hands them on when there are many or one is important."""

    def __init__(self, capacity, flushLevel=logging.ERROR, target=None,
                 flushOnClose=True):
        BufferingHandler.__init__(self, capacity)
        self.flushLevel = flushLevel
        self.target = target
        self.flushOnClose = flushOnClose

    def shouldFlush(self, record):
        return len(self.buffer) >= self.capacity or \
            record.levelno >= self.flushLevel

    def setTarget(self, target):
        self.target = target

    def flush(self):
        if self.target:
            for record in self.buffer:
                self.target.handle(record)
            self.buffer.clear()

    def close(self):
        try:
            if self.flushOnClose:
                self.flush()
        finally:
            self.target = None
            BufferingHandler.close(self)


class QueueHandler(logging.Handler):
    """Puts the notes into a queue, for somebody else to write them."""

    def __init__(self, queue):
        logging.Handler.__init__(self)
        self.queue = queue
        self.listener = None

    def enqueue(self, record):
        self.queue.put_nowait(record)

    def prepare(self, record):
        import copy
        text = self.format(record)
        record = copy.copy(record)
        record.message = text
        record.msg = text
        record.args = None
        record.exc_info = None
        record.exc_text = None
        record.stack_info = None
        return record

    def emit(self, record):
        try:
            self.enqueue(self.prepare(record))
        except Exception:
            self.handleError(record)


class _NeedsNetwork(logging.Handler):
    def __init__(self, *args, **kwargs):
        raise NotImplementedError(f"{type(self).__name__} needs the network, "
                                  "which programs in Osumium do not have")


class SocketHandler(_NeedsNetwork):
    pass


class DatagramHandler(SocketHandler):
    pass


class SysLogHandler(_NeedsNetwork):
    pass


class SMTPHandler(_NeedsNetwork):
    pass


class HTTPHandler(_NeedsNetwork):
    pass
