# argparse: typical programs.
import argparse, sys, os
sys.stderr = sys.stdout
def t(f, *a, **k):
    try: return f(*a, **k)
    except SystemExit as e: return "exit", e.code
    except Exception as e: return type(e).__name__, str(e)

def positive(text):
    n = int(text)
    if n <= 0: raise argparse.ArgumentTypeError(f"{text} is not above 0")
    return n

def build():
    p = argparse.ArgumentParser(prog="report", description="Makes a report from a CSV file.", epilog="Example: report sales.csv -o out.csv",
                                formatter_class=argparse.ArgumentDefaultsHelpFormatter)
    p.add_argument("input", help="the CSV file")
    p.add_argument("-o", "--output", default="report.csv", help="where the report goes")
    p.add_argument("--delimiter", "-d", default=",", choices=[",", ";", "\t"], help="what stands between the columns")
    p.add_argument("-n", "--top", type=positive, default=10, metavar="N", help="how many rows are shown")
    p.add_argument("--columns", nargs="+", help="only these columns")
    p.add_argument("-v", "--verbose", action="store_true", help="say more")
    p.add_argument("--version", action="version", version="%(prog)s 1.0")
    return p
p = build()
p.print_help()
for a in (["a.csv"], ["a.csv", "-n", "3", "-v"], ["a.csv", "-n", "0"], ["a.csv", "-n", "x"], ["a.csv", "--columns", "a", "b", "-o", "x"], ["a.csv", "-d", ":"], ["--version"], []):
    print(a, t(p.parse_args, a))
args = p.parse_args(["a.csv", "--top", "5"])
print(args.input, args.output, args.top, args.columns, args.verbose, vars(args), "top" in args, args == argparse.Namespace(**vars(args)))

# commands, as in git
main = argparse.ArgumentParser(prog="todo")
sub = main.add_subparsers(dest="command", required=True, help="what to do")
add = sub.add_parser("add", help="adds something")
add.add_argument("text"); add.add_argument("--priority", type=int, choices=range(1, 4), default=2)
add.set_defaults(func=lambda a: f"added {a.text} ({a.priority})")
ls = sub.add_parser("list", aliases=["ls"], help="shows everything"); ls.add_argument("--all", action=argparse.BooleanOptionalAction, default=False)
ls.set_defaults(func=lambda a: f"list {a.all}")
for a in (["add", "milk"], ["add", "milk", "--priority", "3"], ["ls", "--all"], ["list", "--no-all"], ["add"], [], ["zzz"], ["add", "-h"], ["add", "x", "--priority", "9"]):
    r = t(main.parse_args, a); print(a, r.func(r) if hasattr(r, "func") else r)
main.print_help()

# other ways
parent = argparse.ArgumentParser(add_help=False); parent.add_argument("--debug", action="store_true"); g = parent.add_argument_group("files"); g.add_argument("--log", type=argparse.FileType("w"), help="log file")
child = argparse.ArgumentParser(prog="child", parents=[parent], description="with\nparents", formatter_class=argparse.RawDescriptionHelpFormatter); child.print_help(); print(child.parse_args(["--debug"]))
class Pairs(argparse.Action):
    def __call__(self, parser, namespace, values, option_string=None):
        d = getattr(namespace, self.dest) or {}
        for v in values:
            if "=" not in v: parser.error(f"{option_string}: {v!r} has no =")
            k, x = v.split("=", 1); d[k] = x
        setattr(namespace, self.dest, d)
q = argparse.ArgumentParser(prog="q", fromfile_prefix_chars="@", allow_abbrev=False, formatter_class=lambda prog: argparse.HelpFormatter(prog, max_help_position=40, width=100))
q.add_argument("--set", nargs="*", action=Pairs, metavar="NAME=VALUE", help="values"); q.add_argument("--with-a-very-long-name", help="something"); q.add_argument("rest", nargs=argparse.REMAINDER)
with open("args.txt", "w") as f: f.write("--set\na=1\nb=2\n--with-a-very-long-name\nx y\n")
for a in (["--set", "a=1", "b"], ["@args.txt"], ["@none.txt"], ["--set", "c=3", "--", "x", "-y"], ["--se", "x=1"]): print(a, t(q.parse_args, a))
q.print_help(); print(q.format_usage())
q.register("type", "flag", lambda s: s.lower() in ("yes", "1")); q.add_argument("--ok", type="flag"); print(q.parse_args(["--ok", "Yes"]))
f = argparse.ArgumentParser(prog="f"); f.add_argument("file", nargs="?", type=argparse.FileType("r"), default="-"); print(f.parse_args([]).file is sys.stdin, t(f.parse_args, ["none.txt"]), argparse.FileType("w", encoding="utf-8"))
f._optionals.title = "choices"; f.print_help()
x = argparse.ArgumentParser(exit_on_error=False, prog="x"); x.add_argument("--n", type=int); print(t(x.parse_args, ["--n", "a"]), t(x.parse_known_args, ["--m"]))
os.remove("args.txt")
if __name__ == "__main__":
    sys.argv = ["x.py", "in.csv"]; print(build().parse_args(), argparse.ArgumentParser().prog)
