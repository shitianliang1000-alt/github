"""A test: a method of a class, with what comes before and after it."""

import sys
import time
from unittest.result import TestResult
from unittest.util import _not_in_the_other, _short, safe_repr, strclass

_TOO_LONG = "\nDiff is %s characters long. Set self.maxDiff to None to see it."


class SkipTest(Exception):
    """The test cannot be made here."""


class _ShouldStop(Exception):
    """Something has failed in a subtest, and nothing more is wanted."""


_module_cleanups = []


def addModuleCleanup(function, /, *args, **kwargs):
    _module_cleanups.append((function, args, kwargs))


def doModuleCleanups():
    problems = []
    while _module_cleanups:
        function, args, kwargs = _module_cleanups.pop()
        try:
            function(*args, **kwargs)
        except Exception as error:
            problems.append(error)
    if problems:
        raise problems[0]


def _enter(context, later):
    kind = type(context)
    try:
        enter = kind.__enter__
        leave = kind.__exit__
    except AttributeError:
        raise TypeError(
            f"'{kind.__module__}.{kind.__qualname__}' object does not support "
            "the context manager protocol") from None
    value = enter(context)
    later(leave, context, None, None, None)
    return value


def enterModuleContext(context):
    return _enter(context, addModuleCleanup)


def _skipping(test, reason):
    test.__unittest_skip__ = True
    test.__unittest_skip_why__ = reason
    return test


def skip(reason):
    """Before a test or a class of tests: it is not made."""
    if not isinstance(reason, str) and callable(reason):
        return _skipped(reason, "")

    def mark(test):
        return _skipped(test, reason)
    return mark


def _skipped(test, reason):
    if not isinstance(test, type):
        name = getattr(test, "__name__", None)

        def instead(*args, **kwargs):
            raise SkipTest(reason)
        if name is not None:
            instead.__name__ = name
            instead.__qualname__ = getattr(test, "__qualname__", name)
            instead.__doc__ = getattr(test, "__doc__", None)
            instead.__module__ = getattr(test, "__module__", None)
        test = instead
    return _skipping(test, reason)


def _as_it_is(test):
    return test


def skipIf(condition, reason):
    return skip(reason) if condition else _as_it_is


def skipUnless(condition, reason):
    return _as_it_is if condition else skip(reason)


def expectedFailure(test_item):
    test_item.__unittest_expecting_failure__ = True
    return test_item


def _is_kind_of(expected, base):
    if isinstance(expected, tuple):
        return all(_is_kind_of(x, base) for x in expected)
    return isinstance(expected, type) and issubclass(expected, base)


class _Expected:
    """`with self.assertRaises(…)` and others like it."""

    msg = None

    def __init__(self, test, regex=None):
        self._test = test
        if regex is not None:
            import re
            if isinstance(regex, (str, bytes)):
                regex = re.compile(regex)
        self.expected_regex = regex

    def _fails(self, text):
        raise self._test.failureException(self._test._formatMessage(self.msg, text))

    def _handle(self, name, args, kwargs):
        if not _is_kind_of(self.expected, self._base):
            raise TypeError(f"{name}() arg 1 must be {self._kinds}")
        if not args:
            self.msg = kwargs.pop("msg", None)
            if kwargs:
                raise TypeError(f"{next(iter(kwargs))!r} is an invalid keyword "
                                "argument for this function")
            return self
        f, *args = args
        self._called = getattr(f, "__name__", None) or str(f)
        with self:
            f(*args, **kwargs)
        return None

    _called = None

    def _name(self):
        try:
            return self.expected.__name__
        except AttributeError:
            return str(self.expected)


class _AssertRaisesContext(_Expected):
    _base = BaseException
    _kinds = "an exception type or tuple of exception types"

    def __init__(self, expected, test, regex=None):
        _Expected.__init__(self, test, regex)
        self.expected = expected

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_value, tb):
        if exc_type is None:
            if self._called:
                self._fails(f"{self._name()} not raised by {self._called}")
            self._fails(f"{self._name()} not raised")
        if not issubclass(exc_type, self.expected):
            return False
        self.exception = exc_value.with_traceback(None)
        regex = self.expected_regex
        if regex is not None and not regex.search(str(exc_value)):
            self._fails(f'"{regex.pattern}" does not match "{exc_value}"')
        return True


class _AssertWarnsContext(_Expected):
    _base = Warning
    _kinds = "a warning type or tuple of warning types"

    def __init__(self, expected, test, regex=None):
        _Expected.__init__(self, test, regex)
        self.expected = expected

    def __enter__(self):
        import warnings
        self._manager = warnings.catch_warnings(record=True)
        self.warnings = self._manager.__enter__()
        warnings.simplefilter("always", self.expected)
        return self

    def __exit__(self, exc_type, exc_value, tb):
        self._manager.__exit__(exc_type, exc_value, tb)
        if exc_type is not None:
            return
        first = None
        for x in self.warnings:
            if not isinstance(x.message, self.expected):
                continue
            if first is None:
                first = x.message
            if self.expected_regex is not None and \
                    not self.expected_regex.search(str(x.message)):
                continue
            self.warning = x.message
            self.filename = x.filename
            self.lineno = x.lineno
            return
        if first is not None:
            self._fails(f'"{self.expected_regex.pattern}" does not match "{first}"')
        if self._called:
            self._fails(f"{self._name()} not triggered by {self._called}")
        self._fails(f"{self._name()} not triggered")


class _Outcome:
    """What has come of a test so far."""

    def __init__(self, result):
        self.result = result
        self.takes_subtests = hasattr(result, "addSubTest")
        self.success = True
        # An error where one is expected.
        self.expects = False
        self.expected = None

    def attempt(self, test, function, *args):
        """A part of the test. Whether it went well."""
        before = self.success
        self.success = True
        try:
            function(*args)
        except KeyboardInterrupt:
            raise
        except SkipTest as error:
            self.success = False
            _add_skip(self.result, test, str(error))
        except _ShouldStop:
            pass
        except BaseException as error:
            info = type(error), error, error.__traceback__
            if self.expects:
                self.expected = info
            else:
                self.success = False
                _add_error(self.result, test, info)
        fine = self.success
        self.success = fine and before
        return fine


def _add_skip(result, test, reason):
    add = getattr(result, "addSkip", None)
    if add is not None:
        add(test, reason)
    else:
        import warnings
        warnings.warn("TestResult has no addSkip method, skips not reported",
                      RuntimeWarning, 2)
        result.addSuccess(test)


def _add_error(result, test, info):
    if result is not None and info is not None:
        if issubclass(info[0], test.failureException):
            result.addFailure(test, info)
        else:
            result.addError(test, info)


class _SubTest:
    """`with self.subTest(…)`"""

    def __init__(self, test, message, params):
        self._test = test
        self._sub = _SubTestCase(test, message, params)

    def __enter__(self):
        test = self._test
        self._before = test._subtest
        test._subtest = self._sub
        outcome = test._outcome
        self._fine = outcome.success
        outcome.success = True

    def __exit__(self, kind, error, trace):
        test = self._test
        outcome = test._outcome
        sub = self._sub
        test._subtest = self._before
        if kind is None:
            if outcome.success:
                outcome.result.addSubTest(test, sub, None)
            outcome.success = outcome.success and self._fine
            return False
        if issubclass(kind, KeyboardInterrupt):
            return False
        if issubclass(kind, SkipTest):
            outcome.success = False
            _add_skip(outcome.result, sub, str(error))
        elif issubclass(kind, _ShouldStop):
            pass
        elif outcome.expects:
            outcome.expected = kind, error, trace
        else:
            outcome.success = False
            outcome.result.addSubTest(test, sub, (kind, error, trace))
        fine = outcome.success
        outcome.success = fine and self._fine
        if not fine:
            if outcome.result is not None and outcome.result.failfast:
                raise _ShouldStop
        elif outcome.expected:
            # Nothing more is needed: the test fails as it should.
            raise _ShouldStop
        return True


class _Nothing:
    def __enter__(self):
        pass

    def __exit__(self, *args):
        pass


class TestCase:
    """Its methods that begin with `test` are tests."""

    failureException = AssertionError
    longMessage = True
    maxDiff = 640
    _diffThreshold = 65536
    _classSetupFailed = False
    _class_cleanups = []

    def __init_subclass__(cls, *args, **kwargs):
        cls._classSetupFailed = False
        cls._class_cleanups = []
        super().__init_subclass__(*args, **kwargs)

    def __init__(self, methodName="runTest"):
        self._testMethodName = methodName
        self._outcome = None
        self._testMethodDoc = "No test"
        method = getattr(self, methodName, None)
        if method is not None:
            self._testMethodDoc = method.__doc__
        elif methodName != "runTest":
            raise ValueError(f"no such test method in {self.__class__}: "
                             f"{methodName}")
        self._cleanups = []
        self._subtest = None
        # For assertEqual: how values of the same type are compared.
        self._type_equality_funcs = {
            dict: "assertDictEqual", list: "assertListEqual",
            tuple: "assertTupleEqual", set: "assertSetEqual",
            frozenset: "assertSetEqual", str: "assertMultiLineEqual"}

    def addTypeEqualityFunc(self, typeobj, function):
        self._type_equality_funcs[typeobj] = function

    # ---------------------------------------------------- before and after

    def setUp(self):
        pass

    def tearDown(self):
        pass

    @classmethod
    def setUpClass(cls):
        pass

    @classmethod
    def tearDownClass(cls):
        pass

    def addCleanup(self, function, /, *args, **kwargs):
        self._cleanups.append((function, args, kwargs))

    def enterContext(self, cm):
        return _enter(cm, self.addCleanup)

    @classmethod
    def addClassCleanup(cls, function, /, *args, **kwargs):
        cls._class_cleanups.append((function, args, kwargs))

    @classmethod
    def enterClassContext(cls, cm):
        return _enter(cm, cls.addClassCleanup)

    @classmethod
    def doClassCleanups(cls):
        cls.tearDown_exceptions = []
        while cls._class_cleanups:
            function, args, kwargs = cls._class_cleanups.pop()
            try:
                function(*args, **kwargs)
            except Exception as error:
                cls.tearDown_exceptions.append(
                    (type(error), error, error.__traceback__))

    def doCleanups(self):
        outcome = self._outcome or _Outcome(None)
        while self._cleanups:
            function, args, kwargs = self._cleanups.pop()
            outcome.attempt(self, self._callCleanup, function, args, kwargs)
        return outcome.success

    # ---------------------------------------------------- what it is

    def countTestCases(self):
        return 1

    def defaultTestResult(self):
        return TestResult()

    def shortDescription(self):
        doc = self._testMethodDoc
        return doc.strip().split("\n")[0].strip() if doc else None

    def id(self):
        return f"{strclass(self.__class__)}.{self._testMethodName}"

    def __eq__(self, other):
        if type(self) is not type(other):
            return NotImplemented
        return self._testMethodName == other._testMethodName

    def __hash__(self):
        return hash((type(self), self._testMethodName))

    def __str__(self):
        return (f"{self._testMethodName} ({strclass(self.__class__)}."
                f"{self._testMethodName})")

    def __repr__(self):
        return (f"<{strclass(self.__class__)} "
                f"testMethod={self._testMethodName}>")

    # ---------------------------------------------------- making it

    def _callSetUp(self):
        self.setUp()

    def _callTestMethod(self, method):
        if method() is not None:
            import warnings
            warnings.warn("It is deprecated to return a value that is not None "
                          f"from a test case ({method})", DeprecationWarning,
                          stacklevel=3)

    def _callTearDown(self):
        self.tearDown()

    def _callCleanup(self, function, args, kwargs):
        function(*args, **kwargs)

    def run(self, result=None):
        ends = None
        if result is None:
            result = self.defaultTestResult()
            starts = getattr(result, "startTestRun", None)
            ends = getattr(result, "stopTestRun", None)
            if starts is not None:
                starts()
        result.startTest(self)
        try:
            self._run(result)
        finally:
            result.stopTest(self)
            if ends is not None:
                ends()
        return result

    def _run(self, result):
        method = getattr(self, self._testMethodName)
        kind = self.__class__
        if (getattr(kind, "__unittest_skip__", False) or
                getattr(method, "__unittest_skip__", False)):
            _add_skip(result, self, getattr(kind, "__unittest_skip_why__", "")
                      or getattr(method, "__unittest_skip_why__", ""))
            return
        fails = (getattr(self, "__unittest_expecting_failure__", False) or
                 getattr(method, "__unittest_expecting_failure__", False))
        outcome = self._outcome = _Outcome(result)
        begin = time.perf_counter()
        try:
            if outcome.attempt(self, self._callSetUp):
                outcome.expects = fails
                outcome.attempt(self, self._callTestMethod, method)
                outcome.expects = False
                outcome.attempt(self, self._callTearDown)
            self.doCleanups()
            add = getattr(result, "addDuration", None)
            if add is not None:
                add(self, time.perf_counter() - begin)
            if outcome.success:
                if not fails:
                    result.addSuccess(self)
                elif outcome.expected:
                    result.addExpectedFailure(self, outcome.expected)
                else:
                    result.addUnexpectedSuccess(self)
        finally:
            self._outcome = None

    def __call__(self, *args, **kwds):
        return self.run(*args, **kwds)

    def debug(self):
        """Makes the test and lets its errors through."""
        method = getattr(self, self._testMethodName)
        kind = self.__class__
        if (getattr(kind, "__unittest_skip__", False) or
                getattr(method, "__unittest_skip__", False)):
            raise SkipTest(getattr(kind, "__unittest_skip_why__", "")
                           or getattr(method, "__unittest_skip_why__", ""))
        self._callSetUp()
        self._callTestMethod(method)
        self._callTearDown()
        while self._cleanups:
            self._callCleanup(*self._cleanups.pop())

    def skipTest(self, reason):
        raise SkipTest(reason)

    def subTest(self, msg=None, **params):
        """A part of a test: when it fails, the others are made all the same."""
        if self._outcome is None or not self._outcome.takes_subtests:
            return _Nothing()
        if self._subtest is not None:
            params = {**params, **{k: v for k, v in self._subtest.params.items()
                                   if k not in params}}
        return _SubTest(self, msg, params)

    # ---------------------------------------------------- what it says

    def fail(self, msg=None):
        raise self.failureException(msg)

    def _formatMessage(self, msg, standardMsg):
        if not self.longMessage:
            return msg or standardMsg
        if msg is None:
            return standardMsg
        return f"{standardMsg} : {msg}"

    def _fails(self, msg, text):
        raise self.failureException(self._formatMessage(msg, text))

    def _truncateMessage(self, message, diff):
        most = self.maxDiff
        if most is None or len(diff) <= most:
            return message + diff
        return message + _TOO_LONG % len(diff)

    def _with_diff(self, text, first, second):
        import difflib
        import pprint
        return self._truncateMessage(text, "\n" + "\n".join(difflib.ndiff(
            pprint.pformat(first).splitlines(),
            pprint.pformat(second).splitlines())))

    def assertTrue(self, expr, msg=None):
        if not expr:
            self._fails(msg, f"{safe_repr(expr)} is not true")

    def assertFalse(self, expr, msg=None):
        if expr:
            self._fails(msg, f"{safe_repr(expr)} is not false")

    def _baseAssertEqual(self, first, second, msg=None):
        if not first == second:
            one, other = _short(first, second)
            self._fails(msg, f"{one} != {other}")

    def assertEqual(self, first, second, msg=None):
        if type(first) is type(second):
            compare = self._type_equality_funcs.get(type(first))
            if compare is not None:
                if isinstance(compare, str):
                    compare = getattr(self, compare)
                compare(first, second, msg=msg)
                return
        self._baseAssertEqual(first, second, msg)

    def assertNotEqual(self, first, second, msg=None):
        if not first != second:
            self._fails(msg, f"{safe_repr(first)} == {safe_repr(second)}")

    def assertIs(self, expr1, expr2, msg=None):
        if expr1 is not expr2:
            self._fails(msg, f"{safe_repr(expr1)} is not {safe_repr(expr2)}")

    def assertIsNot(self, expr1, expr2, msg=None):
        if expr1 is expr2:
            self._fails(msg, f"unexpectedly identical: {safe_repr(expr1)}")

    def assertIsNone(self, obj, msg=None):
        if obj is not None:
            self._fails(msg, f"{safe_repr(obj)} is not None")

    def assertIsNotNone(self, obj, msg=None):
        if obj is None:
            self._fails(msg, "unexpectedly None")

    def assertIn(self, member, container, msg=None):
        if member not in container:
            self._fails(msg, f"{safe_repr(member)} not found in "
                             f"{safe_repr(container)}")

    def assertNotIn(self, member, container, msg=None):
        if member in container:
            self._fails(msg, f"{safe_repr(member)} unexpectedly found in "
                             f"{safe_repr(container)}")

    def assertIsInstance(self, obj, cls, msg=None):
        if not isinstance(obj, cls):
            self._fails(msg, f"{safe_repr(obj)} is not an instance of {cls!r}")

    def assertNotIsInstance(self, obj, cls, msg=None):
        if isinstance(obj, cls):
            self._fails(msg, f"{safe_repr(obj)} is an instance of {cls!r}")

    def assertGreater(self, a, b, msg=None):
        if not a > b:
            self._fails(msg, f"{safe_repr(a)} not greater than {safe_repr(b)}")

    def assertGreaterEqual(self, a, b, msg=None):
        if not a >= b:
            self._fails(msg, f"{safe_repr(a)} not greater than or equal to "
                             f"{safe_repr(b)}")

    def assertLess(self, a, b, msg=None):
        if not a < b:
            self._fails(msg, f"{safe_repr(a)} not less than {safe_repr(b)}")

    def assertLessEqual(self, a, b, msg=None):
        if not a <= b:
            self._fails(msg, f"{safe_repr(a)} not less than or equal to "
                             f"{safe_repr(b)}")

    def assertAlmostEqual(self, first, second, places=None, msg=None,
                          delta=None):
        if first == second:
            return
        if delta is not None and places is not None:
            raise TypeError("specify delta or places not both")
        difference = abs(first - second)
        if delta is not None:
            if difference <= delta:
                return
            how = f"{safe_repr(delta)} delta"
        else:
            if places is None:
                places = 7
            if round(difference, places) == 0:
                return
            how = f"{places!r} places"
        self._fails(msg, f"{safe_repr(first)} != {safe_repr(second)} within "
                         f"{how} ({safe_repr(difference)} difference)")

    def assertNotAlmostEqual(self, first, second, places=None, msg=None,
                             delta=None):
        if delta is not None and places is not None:
            raise TypeError("specify delta or places not both")
        difference = abs(first - second)
        if delta is not None:
            if not first == second and difference > delta:
                return
            how = (f"{safe_repr(delta)} delta ({safe_repr(difference)} "
                   "difference)")
        else:
            if places is None:
                places = 7
            if not first == second and round(difference, places) != 0:
                return
            how = f"{places!r} places"
        self._fails(msg, f"{safe_repr(first)} == {safe_repr(second)} within "
                         f"{how}")

    def assertSequenceEqual(self, seq1, seq2, msg=None, seq_type=None):
        kind = "sequence"
        if seq_type is not None:
            kind = seq_type.__name__
            if not isinstance(seq1, seq_type):
                raise self.failureException(
                    f"First sequence is not a {kind}: {safe_repr(seq1)}")
            if not isinstance(seq2, seq_type):
                raise self.failureException(
                    f"Second sequence is not a {kind}: {safe_repr(seq2)}")
        for name, x in ("First", seq1), ("Second", seq2):
            try:
                len(x)
            except (TypeError, NotImplementedError):
                self._fails(msg, self._with_diff(
                    f"{name} {kind} has no length.    Non-sequence?", seq1, seq2))
        if seq1 == seq2:
            return
        size1, size2 = len(seq1), len(seq2)
        one, other = _short(seq1, seq2)
        text = f"{kind.capitalize()}s differ: {one} != {other}\n"
        both = min(size1, size2)
        for i in range(both):
            try:
                x = seq1[i]
            except (TypeError, IndexError, NotImplementedError):
                text += f"\nUnable to index element {i} of first {kind}\n"
                break
            try:
                y = seq2[i]
            except (TypeError, IndexError, NotImplementedError):
                text += f"\nUnable to index element {i} of second {kind}\n"
                break
            if x != y:
                one, other = _short(x, y)
                text += f"\nFirst differing element {i}:\n{one}\n{other}\n"
                break
        else:
            if size1 == size2 and seq_type is None and type(seq1) != type(seq2):
                return
        for name, longer, size in (("First", seq1, size1),
                                   ("Second", seq2, size2)):
            if size > both:
                text += f"\n{name} {kind} contains {size - both} additional elements.\n"
                try:
                    text += (f"First extra element {both}:\n"
                             f"{safe_repr(longer[both])}\n")
                except (TypeError, IndexError, NotImplementedError):
                    text += (f"Unable to index element {both} of "
                             f"{name.lower()} {kind}\n")
        self._fails(msg, self._with_diff(text, seq1, seq2))

    def assertListEqual(self, list1, list2, msg=None):
        self.assertSequenceEqual(list1, list2, msg, seq_type=list)

    def assertTupleEqual(self, tuple1, tuple2, msg=None):
        self.assertSequenceEqual(tuple1, tuple2, msg, seq_type=tuple)

    def assertSetEqual(self, set1, set2, msg=None):
        parts = []
        for one, other, name, second in ((set1, set2, "first", "second"),
                                         (set2, set1, "second", "first")):
            try:
                rest = one.difference(other)
            except TypeError as error:
                self.fail(f"invalid type when attempting set difference: {error}")
            except AttributeError as error:
                self.fail(f"{name} argument does not support set difference: "
                          f"{error}")
            if rest:
                parts.append(f"Items in the {name} set but not the {second}:")
                parts += [repr(x) for x in rest]
        if parts:
            self._fails(msg, "\n".join(parts))

    def assertDictEqual(self, d1, d2, msg=None):
        self.assertIsInstance(d1, dict, "First argument is not a dictionary")
        self.assertIsInstance(d2, dict, "Second argument is not a dictionary")
        if d1 != d2:
            one, other = _short(d1, d2)
            self._fails(msg, self._with_diff(f"{one} != {other}", d1, d2))

    def assertCountEqual(self, first, second, msg=None):
        first, second = list(first), list(second)
        try:
            from collections import Counter
            here, there = Counter(first), Counter(second)
            if here == there:
                return
            found = [(n, there[x], x) for x, n in here.items() if there[x] != n]
            found += [(0, n, x) for x, n in there.items() if x not in here]
        except TypeError:
            found = _not_in_the_other(first, second)
        if found:
            lines = [f"First has {a}, Second has {b}:  {x!r}" for a, b, x in found]
            self._fails(msg, self._truncateMessage(
                "Element counts were not equal:\n", "\n".join(lines)))

    def assertMultiLineEqual(self, first, second, msg=None):
        self.assertIsInstance(first, str, "First argument is not a string")
        self.assertIsInstance(second, str, "Second argument is not a string")
        if first == second:
            return
        if max(len(first), len(second)) > self._diffThreshold:
            self._baseAssertEqual(first, second, msg)
        import difflib
        one, other = _short(first, second)
        if (first and first[-1] != "\n") or (second and second[-1] != "\n"):
            # So that the end of a line that only one of them has is seen.
            first = first and first + "\n"
            second = second and second + "\n"
        diff = "\n" + "".join(difflib.ndiff(first.splitlines(keepends=True),
                                            second.splitlines(keepends=True)))
        self._fails(msg, self._truncateMessage(f"{one} != {other}", diff))

    def assertRegex(self, text, expected_regex, msg=None):
        if isinstance(expected_regex, (str, bytes)):
            import re
            assert expected_regex, "expected_regex must not be empty."
            expected_regex = re.compile(expected_regex)
        if not expected_regex.search(text):
            self._fails(msg, f"Regex didn't match: {expected_regex.pattern!r} "
                             f"not found in {text!r}")

    def assertNotRegex(self, text, unexpected_regex, msg=None):
        if isinstance(unexpected_regex, (str, bytes)):
            import re
            unexpected_regex = re.compile(unexpected_regex)
        found = unexpected_regex.search(text)
        if found:
            self._fails(msg, f"Regex matched: {found.group()!r} matches "
                             f"{unexpected_regex.pattern!r} in {text!r}")

    def assertRaises(self, expected_exception, *args, **kwargs):
        return _AssertRaisesContext(expected_exception, self)._handle(
            "assertRaises", args, kwargs)

    def assertRaisesRegex(self, expected_exception, expected_regex, *args,
                          **kwargs):
        return _AssertRaisesContext(expected_exception, self, expected_regex
                                    )._handle("assertRaisesRegex", args, kwargs)

    def assertWarns(self, expected_warning, *args, **kwargs):
        return _AssertWarnsContext(expected_warning, self)._handle(
            "assertWarns", args, kwargs)

    def assertWarnsRegex(self, expected_warning, expected_regex, *args,
                         **kwargs):
        return _AssertWarnsContext(expected_warning, self, expected_regex
                                   )._handle("assertWarnsRegex", args, kwargs)

    def assertLogs(self, logger=None, level=None):
        from unittest._log import _AssertLogsContext
        return _AssertLogsContext(self, logger, level, False)

    def assertNoLogs(self, logger=None, level=None):
        from unittest._log import _AssertLogsContext
        return _AssertLogsContext(self, logger, level, True)


class FunctionTestCase(TestCase):
    """A test that is a function."""

    def __init__(self, testFunc, setUp=None, tearDown=None, description=None):
        super().__init__()
        self._setUpFunc = setUp
        self._tearDownFunc = tearDown
        self._testFunc = testFunc
        self._description = description

    def setUp(self):
        if self._setUpFunc is not None:
            self._setUpFunc()

    def tearDown(self):
        if self._tearDownFunc is not None:
            self._tearDownFunc()

    def runTest(self):
        self._testFunc()

    def id(self):
        return self._testFunc.__name__

    def __eq__(self, other):
        if not isinstance(other, self.__class__):
            return NotImplemented
        return (self._setUpFunc == other._setUpFunc and
                self._tearDownFunc == other._tearDownFunc and
                self._testFunc == other._testFunc and
                self._description == other._description)

    def __hash__(self):
        return hash((type(self), self._setUpFunc, self._tearDownFunc,
                     self._testFunc, self._description))

    def __str__(self):
        return f"{strclass(self.__class__)} ({self._testFunc.__name__})"

    def __repr__(self):
        return f"<{strclass(self.__class__)} tec={self._testFunc}>"

    def shortDescription(self):
        if self._description is not None:
            return self._description
        doc = self._testFunc.__doc__
        return doc and doc.split("\n")[0].strip() or None


class _SubTestCase(TestCase):
    """What the result is told about a subtest."""

    def __init__(self, test_case, message, params):
        super().__init__()
        self.test_case = test_case
        self._message = message
        self.params = params
        self.failureException = test_case.failureException

    def runTest(self):
        raise NotImplementedError("subtests cannot be run directly")

    def _subDescription(self):
        parts = []
        if self._message is not None:
            parts.append(f"[{self._message}]")
        if self.params:
            named = ", ".join(f"{k}={v!r}" for k, v in self.params.items())
            parts.append(f"({named})")
        return " ".join(parts) or "(<subtest>)"

    def id(self):
        return f"{self.test_case.id()} {self._subDescription()}"

    def shortDescription(self):
        return self.test_case.shortDescription()

    def __str__(self):
        return f"{self.test_case} {self._subDescription()}"
