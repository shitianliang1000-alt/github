"""Many tests, one after the other."""

import sys
from unittest import case
from unittest.util import strclass


class BaseTestSuite:
    _cleanup = True

    def __init__(self, tests=()):
        self._tests = []
        self._removed_tests = 0
        self.addTests(tests)

    def __repr__(self):
        return f"<{strclass(self.__class__)} tests={list(self)}>"

    def __eq__(self, other):
        if not isinstance(other, self.__class__):
            return NotImplemented
        return list(self) == list(other)

    def __iter__(self):
        return iter(self._tests)

    def countTestCases(self):
        count = self._removed_tests
        for test in self:
            if test:
                count += test.countTestCases()
        return count

    def addTest(self, test):
        if not callable(test):
            raise TypeError(f"{test!r} is not callable")
        if isinstance(test, type) and issubclass(test, (case.TestCase, TestSuite)):
            raise TypeError("TestCases and TestSuites must be instantiated "
                            "before passing them to addTest()")
        self._tests.append(test)

    def addTests(self, tests):
        if isinstance(tests, str):
            raise TypeError("tests must be an iterable of tests, not a string")
        for test in tests:
            self.addTest(test)

    def run(self, result):
        for i, test in enumerate(self):
            if result.shouldStop:
                break
            test(result)
            if self._cleanup:
                self._done(i)
        return result

    def _done(self, i):
        """Tests that have been made are not kept."""
        test = self._tests[i]
        if hasattr(test, "countTestCases"):
            self._removed_tests += test.countTestCases()
        self._tests[i] = None

    def __call__(self, *args, **kwds):
        return self.run(*args, **kwds)

    def debug(self):
        for test in self:
            test.debug()


def _output(result):
    return getattr(result, "_setupStdout", _nothing), \
        getattr(result, "_restoreStdout", _nothing)


def _nothing():
    pass


def _module_of(name):
    return sys.modules.get(name)


class TestSuite(BaseTestSuite):
    """Before the first test of a class and after its last one, the methods for
    the whole class are called, and in the same way the functions for a whole
    module."""

    def run(self, result, debug=False):
        is_first = False
        if getattr(result, "_testRunEntered", False) is False:
            result._testRunEntered = True
            is_first = True
        for i, test in enumerate(self):
            if result.shouldStop:
                break
            if _is_test(test):
                self._end_class(test, result)
                self._begin_module(test, result)
                self._begin_class(test, result)
                result._previousTestClass = test.__class__
                if (getattr(test.__class__, "_classSetupFailed", False) or
                        getattr(result, "_moduleSetUpFailed", False)):
                    continue
            if debug:
                test.debug()
            else:
                test(result)
            if self._cleanup:
                self._done(i)
        if is_first:
            self._end_class(None, result)
            self._end_module(result)
            result._testRunEntered = False
        return result

    def debug(self):
        self.run(_DebugResult(), True)

    def _begin_class(self, test, result):
        kind = test.__class__
        if kind == getattr(result, "_previousTestClass", None):
            return
        if getattr(result, "_moduleSetUpFailed", False):
            return
        if getattr(kind, "__unittest_skip__", False):
            return
        try:
            kind._classSetupFailed = False
        except TypeError:
            pass
        begin = getattr(kind, "setUpClass", None)
        clean = getattr(kind, "doClassCleanups", None)
        if begin is None:
            return
        on, off = _output(result)
        on()
        failed = False
        try:
            try:
                begin()
            except Exception as error:
                if isinstance(result, _DebugResult):
                    raise
                failed = True
                try:
                    kind._classSetupFailed = True
                except TypeError:
                    pass
                self._add_problem(result, error, "setUpClass", strclass(kind))
            if failed and clean is not None:
                self._clean_class(kind, "setUpClass", result)
        finally:
            off()

    def _clean_class(self, kind, method, result):
        kind.doClassCleanups()
        for info in kind.tearDown_exceptions:
            if isinstance(result, _DebugResult):
                raise info[1]
            self._add_problem(result, info[1], method, strclass(kind))

    def _begin_module(self, test, result):
        before = getattr(result, "_previousTestClass", None)
        name = test.__class__.__module__
        if before is not None and before.__module__ == name:
            return
        self._end_module(result)
        result._moduleSetUpFailed = False
        module = _module_of(name)
        begin = getattr(module, "setUpModule", None)
        if begin is None:
            return
        on, off = _output(result)
        on()
        try:
            try:
                begin()
            except Exception as error:
                if isinstance(result, _DebugResult):
                    raise
                result._moduleSetUpFailed = True
                self._add_problem(result, error, "setUpModule", name)
            if result._moduleSetUpFailed:
                self._clean_module(name, "setUpModule", result)
        finally:
            off()

    def _clean_module(self, name, method, result):
        try:
            case.doModuleCleanups()
        except Exception as error:
            if isinstance(result, _DebugResult):
                raise
            self._add_problem(result, error, method, name)

    def _add_problem(self, result, error, method, about):
        holder = _ErrorHolder(f"{method} ({about})")
        if isinstance(error, case.SkipTest) and \
                getattr(result, "addSkip", None) is not None:
            result.addSkip(holder, str(error))
        else:
            result.addError(holder, (type(error), error, error.__traceback__))

    def _end_module(self, result):
        before = getattr(result, "_previousTestClass", None)
        if before is None or getattr(result, "_moduleSetUpFailed", False):
            return
        name = before.__module__
        module = _module_of(name)
        if module is None:
            return
        on, off = _output(result)
        on()
        try:
            end = getattr(module, "tearDownModule", None)
            if end is not None:
                try:
                    end()
                except Exception as error:
                    if isinstance(result, _DebugResult):
                        raise
                    self._add_problem(result, error, "tearDownModule", name)
            self._clean_module(name, "tearDownModule", result)
        finally:
            off()

    def _end_class(self, test, result):
        before = getattr(result, "_previousTestClass", None)
        if before is None or before == test.__class__:
            return
        if (getattr(before, "_classSetupFailed", False) or
                getattr(result, "_moduleSetUpFailed", False) or
                getattr(before, "__unittest_skip__", False)):
            return
        end = getattr(before, "tearDownClass", None)
        if end is None:
            return
        on, off = _output(result)
        on()
        try:
            try:
                end()
            except Exception as error:
                if isinstance(result, _DebugResult):
                    raise
                self._add_problem(result, error, "tearDownClass", strclass(before))
            if getattr(before, "doClassCleanups", None) is not None:
                self._clean_class(before, "tearDownClass", result)
        finally:
            off()


class _ErrorHolder:
    """Stands for a test when something went wrong before or after the tests
    of a class or a module."""

    failureException = None

    def __init__(self, description):
        self.description = description

    def id(self):
        return self.description

    def shortDescription(self):
        return None

    def __repr__(self):
        return f"<ErrorHolder description={self.description!r}>"

    def __str__(self):
        return self.id()

    def run(self, result):
        pass

    def __call__(self, result):
        return self.run(result)

    def countTestCases(self):
        return 0


def _is_test(x):
    try:
        iter(x)
    except TypeError:
        return True
    return False


class _DebugResult:
    _previousTestClass = None
    _moduleSetUpFailed = False
    shouldStop = False
