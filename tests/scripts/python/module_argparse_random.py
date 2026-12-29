# argparse: parsers and arguments made at random.
import argparse, random, sys, io, os
R = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 1)
NARGS = [None, None, None, None, "?", "*", "+", 1, 2, 3, argparse.REMAINDER]
HELP = [None, "short help", "a help text that is much longer than one line so that it has to go on in the next one, or even in a third one", "%(default)s is the default of %(dest)s", argparse.SUPPRESS, "", "percent %% %(prog)s", "type %(type)s choices %(choices)s"]
def spec(depth=0):
    c = []
    kw = {}
    if R.random() < .3: kw["description"] = R.choice(["d", "A longer description of the program with %(prog)s in it, which goes on for more than one line of text.", "two\n\nparts  of   text"])
    if R.random() < .2: kw["epilog"] = "the end\nof %(prog)s"
    if R.random() < .1: kw["usage"] = "%(prog)s my usage"
    if R.random() < .1: kw["prefix_chars"] = "-+"
    if R.random() < .1: kw["allow_abbrev"] = False
    if R.random() < .1: kw["argument_default"] = argparse.SUPPRESS
    if R.random() < .1: kw["add_help"] = False
    if R.random() < .15: kw["conflict_handler"] = "resolve"
    kw["formatter_class"] = R.choice(["HelpFormatter"] * 5 + ["RawTextHelpFormatter", "RawDescriptionHelpFormatter", "ArgumentDefaultsHelpFormatter"])
    if R.random() < .3: kw["prog"] = R.choice(["prog", "a_very_long_name_of_a_program_that_needs_a_whole_line_for_itself", "p q"])
    n = R.randrange(1, 9)
    where = "p"
    for i in range(n):
        r = R.random()
        if r < .12: c.append(("group", R.choice([("g", None), ("other options", "what they do"), (None, None)]))); where = "g"; continue
        if r < .27: c.append(("xor", R.random() < .4, where)); where = "x"; continue
        if r < .4: where = "p"
        a = {}
        opt = R.random() < .6
        if opt:
            names = R.choice([["-a"], ["-b", "--bee"], ["--foo"], ["--foo-bar", "-f"], ["--foobar"], ["-x", "--ex"], ["--verbose", "-v"], ["-1"], ["--no-color"], ["-long"], ["+p"] if "+" in kw.get("prefix_chars", "") else ["-p"], ["--q"], ["-n"], ["--output", "-o"], ["-c"], ["-d", "--dry-run"]])
        else: names = [R.choice(["file", "x", "y", "names", "out-file", "src", "dst"])]
        act = R.random()
        if act < (.55 if opt else .93):
            g = R.choice(NARGS)
            if g is not None: a["nargs"] = g
            if R.random() < .25: a["type"] = R.choice([int, float])
            elif R.random() < .2: a["choices"] = R.choice([["a", "b", "x"], "abc", ("one", "two")])
            if R.random() < .2: a["metavar"] = R.choice(["M", "FILE", ("A", "B"), ("A",), "[X]"])
            if g == "?" and R.random() < .5: a["const"] = "7"
            if R.random() < .2: a["action"] = R.choice(["append", "extend"] if g not in (None, "?") else ["append"])
        elif act < .97 and opt: a["action"] = R.choice(["store_true", "store_false", "count", "store_true", "append_const", "store_const", "bool", "version"])
        elif opt: a["action"] = "help"
        if a.get("action") in ("append_const", "store_const"): a["const"] = 5
        if a.get("action") == "version": a["version"] = "%(prog)s 1.0"
        if R.random() < .3 and a.get("action") not in ("version", "help"): a["default"] = R.choice(["3", 3, None, [1, 2], argparse.SUPPRESS, "x y", True])
        if R.random() < .15 and opt and a.get("action") not in ("version", "help"): a["required"] = True
        if R.random() < .6: a["help"] = R.choice(HELP)
        if R.random() < .1 and opt: a["dest"] = R.choice(["d1", "x"])
        if R.random() < .05 and a.get("action") != "bool": a["deprecated"] = True
        c.append(("arg", where, names, a))
    if depth == 0 and R.random() < .25:
        s = {}
        if R.random() < .5: s["dest"] = "cmd"
        if R.random() < .4: s["required"] = True
        if R.random() < .3: s["title"] = "commands"
        if R.random() < .3: s["help"] = "what to do"
        if R.random() < .2: s["metavar"] = "COMMAND"
        subs = []
        for name in R.sample(["add", "remove", "list", "show-all"], R.randrange(1, 4)):
            k = {}
            if R.random() < .7: k["help"] = R.choice(["adds one", "a text about this command that is so long that it has to be wrapped into several lines of the help"])
            if R.random() < .3: k["aliases"] = [name[:2]]
            k2, c2 = spec(1)
            k2.pop("prog", None)
            subs.append((name, {**k, **k2}, c2))
        c.insert(R.randrange(len(c) + 1), ("subs", s, subs))
    if R.random() < .1: c.append(("defaults", {"x": "9", "extra": 1}))
    return kw, c
def make(m, kw, c, parser=None):
    kw = dict(kw); kw["formatter_class"] = getattr(m, kw["formatter_class"])
    p = m.ArgumentParser(**kw) if parser is None else parser(kw)
    log = []
    fill(m, p, c, log)
    return p, log
def fill(m, p, c, log):
    g = x = p
    for e in c:
        try:
            if e[0] == "group": g = p.add_argument_group(*e[1])
            elif e[0] == "xor": x = (g if e[2] == "g" else p).add_mutually_exclusive_group(required=e[1])
            elif e[0] == "defaults": p.set_defaults(**e[1])
            elif e[0] == "subs":
                s = p.add_subparsers(**e[1])
                for name, k, c2 in e[2]:
                    k = dict(k); k["formatter_class"] = getattr(m, k["formatter_class"])
                    fill(m, s.add_parser(name, **k), c2, log)
            else:
                a = dict(e[3])
                if a.get("action") == "bool": a["action"] = m.BooleanOptionalAction
                {"p": p, "g": g, "x": x}[e[1]].add_argument(*e[2], **a)
            log.append("ok")
        except Exception as err: log.append((type(err).__name__, str(err)))
ARGS = ["a", "b", "1", "-1", "2.5", "-3", "x y", "", "-", "--", "one", "-a", "-b", "--bee", "--foo", "--foo=3", "--foo-bar", "--foob", "--fo", "-f", "-f5", "-fa", "-x", "-x=3", "-ab", "-abx", "--ex", "--ex=", "--verbose", "-v", "-vv", "-vvx3", "--no-color", "--no-no-color", "-long", "-lo", "-p", "+p", "--q", "-n", "-n3", "--output", "-o", "--out=x", "-c", "-d", "--dry", "--dry-run", "--no-dry-run", "-z", "--zzz", "--zzz=1", "add", "remove", "list", "show-all", "ad", "-h", "--help", "-1", "--foobar", "7", "x", "two", "-oX", "- a", "-a b", "-1x"]
def run(m, kw, c, args, how):
    out, err = io.StringIO(), io.StringIO()
    old = sys.stdout, sys.stderr
    try:
        sys.stdout, sys.stderr = out, err
        r = []
        try:
            p, log = make(m, kw, c)
            r.append(log)
            r.append(p.format_usage()); r.append(p.format_help())
        except Exception as e: r.append((type(e).__name__, str(e).replace('myarg', 'argparse').split(' object at')[0]))
        else:
            for a in args:
                p, log = make(m, kw, c)
                try: r.append((a, repr(getattr(p, how)(list(a)))))
                except SystemExit as e: r.append((a, e.code))
                except Exception as e: r.append((a, type(e).__name__, str(e).replace("myarg", "argparse")))
                r.append((out.getvalue(), err.getvalue())); out.truncate(0); err.truncate(0); out.seek(0); err.seek(0)
        return r
    finally: sys.stdout, sys.stderr = old
total = int(sys.argv[1]) if len(sys.argv) > 1 else 30
for i in range(total):
    kw, c = spec()
    os.environ["COLUMNS"] = str(R.choice([80, 80, 80, 40, 60, 120, 20]))
    args = [[R.choice(ARGS) for _ in range(R.randrange(0, 6))] for _ in range(6)]
    how = R.choice(["parse_args", "parse_args", "parse_known_args", "parse_intermixed_args"])
    for x in run(argparse, kw, c, args, how): print(i, x if not isinstance(x, str) or "empty group" in x else x) if "object at" not in str(x) else 0
