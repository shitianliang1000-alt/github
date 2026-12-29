"""Typical ways of using logging."""
import logging, sys, io, os, re
sys.stderr = sys.stdout
log = logging.getLogger("helper")
def work(n):
    log.debug("working on %d", n); log.info("done %s", {"n": n})
    try: return 10 // n
    except ZeroDivisionError: log.exception("cannot divide"); return None
logging.warning("before any %s", "setting"); logging.info("not shown")
logging.basicConfig(level=logging.DEBUG, format="%(asctime)s nothing")  # does nothing any more
print(logging.root, logging.root.handlers, logging.getLogger().level)
logging.basicConfig(force=True, stream=sys.stdout, level=logging.DEBUG, format="%(levelname)-8s|%(name)s|%(filename)s:%(lineno)d|%(funcName)s|%(module)s| %(message)s")
logging.debug("a"); logging.info("b %d %s", 1, "x"); logging.error("c %(k)s", {"k": 5}); logging.critical("d"); logging.log(25, "e"); logging.log(logging.INFO, "f"); logging.warning("100%")
work(5); work(0)
def f():
    logging.info("in f"); logger.warning("level up", stacklevel=2)
logger = logging.getLogger("app.db"); f()
print(logger, logger.name, logger.parent, logger.getEffectiveLevel(), logger.isEnabledFor(10), logger.level, logging.getLogger("app"), logger.parent, logging.getLogger("app") is logging.getLogger("app"), logger.getChild("x").name, logger.hasHandlers())
logger.setLevel("ERROR"); logger.warning("hidden"); logger.error("seen"); logger.setLevel(logging.NOTSET)
# own handlers, formatters, filters
buf = io.StringIO(); h = logging.StreamHandler(buf); h.setLevel(logging.WARNING); h.setFormatter(logging.Formatter("{levelname:>9} {message} {process:d}"[:-12], style="{")); app = logging.getLogger("app"); app.addHandler(h); app.propagate = False
logger.info("low"); logger.warning("high %s", [1]); app.error("own"); print(repr(buf.getvalue()), h.level, logging.getLevelName(h.level))
class Only(logging.Filter):
    def filter(self, record): record.user = "me"; return "secret" not in record.getMessage()
h2 = logging.StreamHandler(sys.stdout); h2.addFilter(Only()); h2.setFormatter(logging.Formatter("[$user] $message", style="$")); app.addHandler(h2)
app.info("shown"); app.info("a secret thing"); app.addFilter(lambda r: r.levelno > 20); app.info("gone"); app.warning("stays"); app.filters.clear()
fmt = logging.Formatter("%(asctime)s %(message)s", "%Y-%m-%d"); h2.setFormatter(fmt); app.warning("with a date")  if False else None
r = logging.LogRecord("n", 20, "/a/b/c.py", 7, "hello %s", ("you",), None, "fn"); print(r, r.getMessage(), r.filename, r.module, r.funcName, r.levelname, logging.Formatter().format(r), logging.Formatter("%(name)s %(pathname)s %(message)r %(levelno)03d").format(r))
r.created = 0.5; r.msecs = 500.0; g = logging.Formatter("%(asctime)s %(message)s"); import time; g.converter = time.gmtime; print(g.format(r)); g2 = logging.Formatter("%(asctime)s", datefmt="%H:%M"); g2.converter = time.gmtime; print(g2.format(r))
app.removeHandler(h2)
# files
fh = logging.FileHandler("log.txt", mode="w", encoding="utf-8"); fh.setFormatter(logging.Formatter("%(levelname)s: %(message)s")); app.addHandler(fh); app.info("to a file é"); app.debug("two\nlines"); fh.close(); print(open("log.txt", encoding="utf-8").read(), repr(fh).split("/")[-1]); app.removeHandler(fh); os.remove("log.txt")
# extra, adapter, levels
logging.basicConfig(force=True, stream=sys.stdout, level=5, format="%(levelname)s %(user)s %(message)s"); app.propagate = True; app.handlers.clear()
app.info("x", extra={"user": "ann"}); a = logging.LoggerAdapter(app, {"user": "bob"}); a.warning("y %s", 1); a.debug("z"); print(a)
logging.addLevelName(5, "TRACE"); app.log(5, "fine", extra={"user": "-"}); print(logging.getLevelName(5), logging.getLevelName("TRACE"), logging.getLevelName(17), logging.getLevelName("X"), sorted(logging.getLevelNamesMapping().items()))
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
print(t(app.setLevel, "loud"), t(app.setLevel, 1.5), t(logging.Formatter, "no fields"), t(logging.Formatter, "x", style="?"), t(logging.Formatter, "{", style="{"), t(logging.Formatter, "x", style="{"), t(logging.Formatter, "x", style="$"), t(logging.getLogger, 5), t(app.info, "a", extra={"message": 1}), t(app.info, "a", extra={"name": 1}), t(logging.basicConfig, force=True, filename="a", stream=1), t(logging.basicConfig, force=True, foo=1), t(logging.basicConfig, force=True, handlers=[], stream=1), t(app.log, "x", "y"))
logging.disable(logging.ERROR); logging.warning("off"); logging.critical("on"); logging.disable(logging.NOTSET)
logging.basicConfig(force=True, stream=sys.stdout, format="%(levelname)s:%(message)s"); print(logging.root.level, logging.root.handlers[0].formatter._fmt)
try: {}["k"]
except KeyError as e: logging.error("with trace", exc_info=True); logging.error("with e", exc_info=e); logging.exception("exc %s", 1)
logging.exception("nothing"); logging.error("stack", stack_info=True)
logging.captureWarnings(True); import warnings; warnings.warn("careful"); logging.captureWarnings(False)
class Mine(logging.Handler):
    def __init__(self): super().__init__(); self.all = []
    def emit(self, record): self.all.append((record.levelname, self.format(record)))
m = Mine(); logging.getLogger("m").addHandler(m); logging.getLogger("m").error("to mine"); print(m.all, m)
logging.getLogger("lib").addHandler(logging.NullHandler()); print(logging.getLogger("lib").handlers, logging.getHandlerNames(), logging.lastResort, sorted(x.name for x in logging.getLogger("app").getChildren()))
logging.shutdown()
