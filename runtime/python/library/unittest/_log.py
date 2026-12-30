"""What assertLogs needs."""

import logging
from collections import namedtuple

_LoggingWatcher = namedtuple("_LoggingWatcher", ["records", "output"])


class _Collecting(logging.Handler):
    def __init__(self):
        logging.Handler.__init__(self)
        self.watcher = _LoggingWatcher([], [])

    def emit(self, record):
        self.watcher.records.append(record)
        self.watcher.output.append(self.format(record))


class _AssertLogsContext:
    def __init__(self, test, name, level, none):
        self._test = test
        self.logger_name = name
        self.level = logging.INFO
        if level:
            self.level = logging.getLevelNamesMapping().get(level, level)
        self._none = none

    def __enter__(self):
        logger = self.logger_name
        if not isinstance(logger, logging.Logger):
            logger = logging.getLogger(logger)
        self.logger = logger
        handler = _Collecting()
        handler.setLevel(self.level)
        handler.setFormatter(logging.Formatter("%(levelname)s:%(name)s:%(message)s"))
        self.watcher = handler.watcher
        self._before = logger.handlers[:], logger.level, logger.propagate
        logger.handlers = [handler]
        logger.setLevel(self.level)
        logger.propagate = False
        return None if self._none else handler.watcher

    def __exit__(self, exc_type, exc_value, tb):
        self.logger.handlers, level, self.logger.propagate = self._before
        self.logger.setLevel(level)
        if exc_type is not None:
            return False
        if self._none:
            if self.watcher.records:
                self._test._fails(None, f"Unexpected logs found: {self.watcher.output!r}")
        elif not self.watcher.records:
            self._test._fails(None, "no logs of level "
                              f"{logging.getLevelName(self.level)} or higher "
                              f"triggered on {self.logger.name}")
