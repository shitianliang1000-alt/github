"""What has come of the tests."""

import _traces
import sys


class TestResult:
    _previousTestClass = None
    _testRunEntered = False
    _moduleSetUpFailed = False

    def __init__(self, stream=None, descriptions=None, verbosity=None):
        self.failfast = False
        self.failures = []
        self.errors = []
        self.testsRun = 0
        self.skipped = []
        self.expectedFailures = []
        self.unexpectedSuccesses = []
        self.collectedDurations = []
        self.shouldStop = False
        self.buffer = False
        self.tb_locals = False
        self._stdout_buffer = None
        self._stderr_buffer = None
        self._original_stdout = sys.stdout
        self._original_stderr = sys.stderr
        self._mirrorOutput = False

    def printErrors(self):
        pass

    def startTest(self, test):
        self.testsRun += 1
        self._mirrorOutput = False
        self._setupStdout()

    def _setupStdout(self):
        if self.buffer:
            if self._stderr_buffer is None:
                import io
                self._stderr_buffer = io.StringIO()
                self._stdout_buffer = io.StringIO()
            sys.stdout = self._stdout_buffer
            sys.stderr = self._stderr_buffer

    def startTestRun(self):
        pass

    def stopTest(self, test):
        self._restoreStdout()
        self._mirrorOutput = False

    def _restoreStdout(self):
        if self.buffer:
            if self._mirrorOutput:
                for name, kept, real in (
                        ("Stdout", sys.stdout, self._original_stdout),
                        ("Stderr", sys.stderr, self._original_stderr)):
                    text = kept.getvalue()
                    if text:
                        if not text.endswith("\n"):
                            text += "\n"
                        real.write(f"\n{name}:\n{text}")
            sys.stdout = self._original_stdout
            sys.stderr = self._original_stderr
            for kept in self._stdout_buffer, self._stderr_buffer:
                kept.seek(0)
                kept.truncate()

    def stopTestRun(self):
        pass

    def _failed(self):
        if getattr(self, "failfast", False):
            self.stop()
        self._mirrorOutput = True

    def addError(self, test, err):
        self.errors.append((test, self._exc_info_to_string(err, test)))
        self._failed()

    def addFailure(self, test, err):
        self.failures.append((test, self._exc_info_to_string(err, test)))
        self._failed()

    def addSubTest(self, test, subtest, err):
        if err is not None:
            if getattr(self, "failfast", False):
                self.stop()
            kept = self.failures if issubclass(err[0], test.failureException) \
                else self.errors
            kept.append((subtest, self._exc_info_to_string(err, test)))
            self._mirrorOutput = True

    def addSuccess(self, test):
        pass

    def addSkip(self, test, reason):
        self.skipped.append((test, reason))

    def addExpectedFailure(self, test, err):
        self.expectedFailures.append((test, self._exc_info_to_string(err, test)))

    def addUnexpectedSuccess(self, test):
        if getattr(self, "failfast", False):
            self.stop()
        self.unexpectedSuccesses.append(test)

    def addDuration(self, test, elapsed):
        self.collectedDurations.append((str(test), elapsed))

    def wasSuccessful(self):
        return (len(self.failures) == len(self.errors) == 0 and
                (not hasattr(self, "unexpectedSuccesses") or
                 len(self.unexpectedSuccesses) == 0))

    def stop(self):
        self.shouldStop = True

    def _exc_info_to_string(self, err, test):
        text = _traces.text_of(err[1])
        first, _, rest = text.partition("\n")
        if first.startswith("Traceback") and not rest.startswith("  "):
            # Nothing of the program itself was running.
            text = rest
        if self.buffer:
            for name, kept in ("Stdout", sys.stdout), ("Stderr", sys.stderr):
                more = kept.getvalue()
                if more:
                    if not more.endswith("\n"):
                        more += "\n"
                    text += f"\n{name}:\n{more}"
        return text

    def __repr__(self):
        cls = self.__class__
        return (f"<{cls.__module__}.{cls.__qualname__} run={self.testsRun} "
                f"errors={len(self.errors)} failures={len(self.failures)}>")
