"""`unittest.main()`: makes the tests of the program that calls it."""

import sys
from unittest import loader, runner


def _pattern(text):
    return text if "*" in text else f"*{text}*"


class TestProgram:
    module = None
    verbosity = 1
    failfast = catchbreak = buffer = progName = warnings = testNamePatterns = None

    def __init__(self, module="__main__", defaultTest=None, argv=None,
                 testRunner=None, testLoader=loader.defaultTestLoader,
                 exit=True, verbosity=1, failfast=None, catchbreak=None,
                 buffer=None, warnings=None, *, tb_locals=False,
                 durations=None):
        if isinstance(module, str):
            self.module = sys.modules[module.split(".")[0]]
            for part in module.split(".")[1:]:
                self.module = getattr(self.module, part)
        else:
            self.module = module
        if argv is None:
            argv = sys.argv
        self.exit = exit
        self.failfast = failfast
        self.catchbreak = catchbreak
        self.verbosity = verbosity
        self.buffer = buffer
        self.tb_locals = tb_locals
        self.durations = durations
        self.warnings = warnings
        self.defaultTest = defaultTest
        self.testRunner = testRunner
        self.testLoader = testLoader
        self.progName = argv[0].replace("\\", "/").rsplit("/", 1)[-1]
        self.parseArgs(argv)
        self.runTests()

    def _usage(self):
        name = self.progName
        begin = f"usage: {name} "
        text = begin
        out = []
        for part in ("[-h]", "[-v]", "[-q]", "[--locals]", "[--durations N]",
                     "[-f]", "[-c]", "[-b]", "[-k TESTNAMEPATTERNS]"):
            if len(text) + len(part) > 78:
                out.append(text.rstrip())
                text = " " * len(begin)
            text += part + " "
        out.append(text.rstrip())
        out.append(" " * len(begin) + "[tests ...]")
        return "\n".join(out) + "\n"

    def _help(self):
        name = self.progName
        print(self._usage() + """
positional arguments:
  tests                a list of any number of test modules, classes and test
                       methods.

options:
  -h, --help           show this help message and exit
  -v, --verbose        Verbose output
  -q, --quiet          Quiet output
  --locals             Show local variables in tracebacks
  --durations N        Show the N slowest test cases (N=0 for all)
  -f, --failfast       Stop on first fail or error
  -c, --catch          Catch Ctrl-C and display results so far
  -b, --buffer         Buffer stdout and stderr during tests
  -k TESTNAMEPATTERNS  Only run tests which match the given substring

Examples:
  {0}                           - run default set of tests
  {0} MyTestSuite               - run suite 'MyTestSuite'
  {0} MyTestCase.testSomething  - run MyTestCase.testSomething
  {0} MyTestCase                - run all 'test*' test methods
                                       in MyTestCase
""".replace("{0}", name))
        sys.exit(0)

    def _wrong(self, text):
        sys.stdout.flush()
        print(f"{self._usage()}{self.progName}: error: {text}", file=sys.stderr)
        sys.exit(2)

    def parseArgs(self, argv):
        names = []
        words = list(argv[1:])
        flags = {"-v": "verbose", "-q": "quiet", "-f": "failfast",
                 "-c": "catch", "-b": "buffer", "-h": "help"}
        while words:
            word = words.pop(0)
            if word == "--":
                names += words
                break
            value = None
            if word.startswith("--"):
                option, equals, more = word[2:].partition("=")
                if equals:
                    value = more
                every = ["verbose", "quiet", "failfast", "catch", "buffer",
                         "help", "locals", "durations"]
                fits = [x for x in every if x.startswith(option)]
                if option not in every:
                    if len(fits) != 1:
                        self._wrong(f"unrecognized arguments: {word}")
                    option = fits[0]
            elif word.startswith("-") and len(word) > 1:
                short = word[:2]
                if short == "-k":
                    option, value = "-k", word[2:].lstrip("=") or None
                elif short in flags:
                    option = flags[short]
                    if len(word) > 2:
                        words.insert(0, "-" + word[2:])
                else:
                    self._wrong(f"unrecognized arguments: {word}")
            else:
                names.append(word)
                continue
            if option in ("-k", "durations"):
                if value is None:
                    if not words:
                        self._wrong(f"argument {'-k' if option == '-k' else '--durations'}"
                                    ": expected one argument")
                    value = words.pop(0)
                if option == "-k":
                    self.testNamePatterns = (self.testNamePatterns or []) + [_pattern(value)]
                else:
                    try:
                        self.durations = int(value)
                    except ValueError:
                        self._wrong("argument --durations: invalid int value: "
                                    f"{value!r}")
            elif option == "verbose":
                self.verbosity = 2
            elif option == "quiet":
                self.verbosity = 0
            elif option == "failfast":
                self.failfast = True
            elif option == "catch":
                self.catchbreak = True
            elif option == "buffer":
                self.buffer = True
            elif option == "locals":
                self.tb_locals = True
            else:
                self._help()
        if names:
            self.testNames = names
        elif self.defaultTest is None:
            self.testNames = None
        elif isinstance(self.defaultTest, str):
            self.testNames = (self.defaultTest,)
        else:
            self.testNames = list(self.defaultTest)
        self.createTests()

    def createTests(self, from_discovery=False, Loader=None):
        if self.testNamePatterns:
            self.testLoader.testNamePatterns = self.testNamePatterns
        if self.testNames is None:
            self.test = self.testLoader.loadTestsFromModule(self.module)
        else:
            self.test = self.testLoader.loadTestsFromNames(self.testNames,
                                                           self.module)

    def runTests(self):
        if self.catchbreak:
            from unittest.signals import installHandler
            installHandler()
        make = runner.TextTestRunner if self.testRunner is None else self.testRunner
        if isinstance(make, type):
            try:
                make = make(verbosity=self.verbosity, failfast=self.failfast,
                            buffer=self.buffer, warnings=self.warnings,
                            tb_locals=self.tb_locals, durations=self.durations)
            except TypeError:
                try:
                    make = make(verbosity=self.verbosity,
                                failfast=self.failfast, buffer=self.buffer,
                                warnings=self.warnings)
                except TypeError:
                    make = make()
        self.result = make.run(self.test)
        if self.exit:
            if not self.result.wasSuccessful():
                sys.exit(1)
            if self.result.testsRun == 0 and len(self.result.skipped) == 0:
                sys.exit(5)
            sys.exit(0)


TestProgram.__module__ = "unittest.main"
main = TestProgram
