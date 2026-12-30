"""Finds tests."""

import functools
from unittest import case, suite


class _FailedTest(case.TestCase):
    _testMethodName = None

    def __init__(self, name, problem):
        self._problem = problem
        setattr(self, name, self._raise)
        super().__init__(name)

    def _raise(self):
        raise self._problem


def _three_way_cmp(x, y):
    return (x > y) - (x < y)


def _fits(name, pattern):
    from fnmatch import fnmatchcase
    return fnmatchcase(name, pattern)


class TestLoader:
    testMethodPrefix = "test"
    sortTestMethodsUsing = staticmethod(_three_way_cmp)
    testNamePatterns = None
    suiteClass = suite.TestSuite
    _top_level_dir = None

    def __init__(self):
        self.errors = []

    def loadTestsFromTestCase(self, testCaseClass):
        if issubclass(testCaseClass, suite.TestSuite):
            raise TypeError("Test cases should not be derived from TestSuite. "
                            "Maybe you meant to derive from TestCase?")
        if testCaseClass in (case.TestCase, case.FunctionTestCase):
            names = []
        else:
            names = self.getTestCaseNames(testCaseClass)
            if not names and hasattr(testCaseClass, "runTest"):
                names = ["runTest"]
        return self.suiteClass(map(testCaseClass, names))

    def loadTestsFromModule(self, module, *, pattern=None):
        tests = []
        for name in dir(module):
            x = getattr(module, name)
            if (isinstance(x, type) and issubclass(x, case.TestCase) and
                    x not in (case.TestCase, case.FunctionTestCase)):
                tests.append(self.loadTestsFromTestCase(x))
        load = getattr(module, "load_tests", None)
        tests = self.suiteClass(tests)
        if load is not None:
            try:
                return load(self, tests, pattern)
            except Exception as error:
                import _traces
                text = (f"Failed to call load_tests:\n{_traces.text_of(error)}")
                self.errors.append(text)
                return self.suiteClass((_FailedTest(module.__name__, error),))
        return tests

    def loadTestsFromName(self, name, module=None):
        parts = name.split(".")
        error = None
        if module is None:
            import sys
            left = parts[:]
            while left:
                module = sys.modules.get(".".join(left))
                if module is not None:
                    break
                left.pop()
            if module is None:
                error = ModuleNotFoundError(f"No module named {parts[0]!r}")
                return self._failed(parts[0], error)
            parts = parts[len(left):]
        x = module
        parent = None
        for part in parts:
            try:
                parent, x = x, getattr(x, part)
            except AttributeError as problem:
                return self._failed(part, problem)
        if type(x) is type(suite):
            return self.loadTestsFromModule(x)
        if (isinstance(x, type) and issubclass(x, case.TestCase) and
                x not in (case.TestCase, case.FunctionTestCase)):
            return self.loadTestsFromTestCase(x)
        if (callable(x) and not isinstance(x, type) and isinstance(parent, type)
                and issubclass(parent, case.TestCase)):
            test = parent(parts[-1])
            # Not a method, but a function of the class.
            if not isinstance(getattr(test, parts[-1]), type(_nothing)):
                return self.suiteClass([test])
        elif isinstance(x, suite.TestSuite):
            return x
        if callable(x):
            test = x()
            if isinstance(test, suite.TestSuite):
                return test
            if isinstance(test, case.TestCase):
                return self.suiteClass([test])
            raise TypeError(f"calling {x} returned {test}, not a test")
        raise TypeError(f"don't know how to make test from: {x}")

    def _failed(self, name, error):
        import _traces
        self.errors.append(_traces.text_of(error))
        return self.suiteClass((_FailedTest(name, error),))

    def loadTestsFromNames(self, names, module=None):
        return self.suiteClass([self.loadTestsFromName(name, module)
                                for name in names])

    def getTestCaseNames(self, testCaseClass):
        found = []
        for name in dir(testCaseClass):
            if not name.startswith(self.testMethodPrefix):
                continue
            if not callable(getattr(testCaseClass, name)):
                continue
            if self.testNamePatterns is not None:
                full = f"{testCaseClass.__module__}.{testCaseClass.__qualname__}.{name}"
                if not any(_fits(full, x) for x in self.testNamePatterns):
                    continue
            found.append(name)
        if self.sortTestMethodsUsing:
            found.sort(key=functools.cmp_to_key(self.sortTestMethodsUsing))
        return found

    def discover(self, start_dir, pattern="test*.py", top_level_dir=None):
        raise NotImplementedError(
            "Osumium takes in only the modules that the program itself imports, "
            "so it cannot look for files with tests")


def _nothing():
    pass


defaultTestLoader = TestLoader()
