import configparser, io, os, random
from configparser import *
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
text = """[DEFAULT]
base = /opt
Level = 3

[server]
host = localhost   ; not a comment
port: 8080
path = %(base)s/data
debug = yes
# a comment
; another
long = one
  two

  three
empty =

[Other Section]
x=1
y = 2.5
flag = Off
name = %(host)s
percent = 100%%
"""
c = ConfigParser(); c.read_string(text)
print(c.sections(), c["server"]["host"], c["server"]["path"], c["server"].getint("port"), c.getint("server", "port"), c.getfloat("Other Section", "y"), c.getboolean("server", "debug"), c["Other Section"].getboolean("flag"), repr(c["server"]["long"]), repr(c["server"]["empty"]), c["server"]["LEVEL"], c["Other Section"]["percent"])
print(c.options("server"), c.items("server"), dict(c["server"]), c.has_option("server", "base"), c.has_section("DEFAULT"), "server" in c, "x" in c["server"], c.defaults(), list(c), len(c), c["server"], sep="\n")
print(t(c.get, "Other Section", "name"), t(c.get, "nope", "x"), t(c.get, "server", "nope"), c.get("server", "nope", fallback="F"), c.get("nope", "x", fallback=None), c["server"].get("nope"), c["server"].get("nope", "D"), c.getint("server", "nope", fallback=7), t(c.getint, "server", "host"), t(c.getboolean, "server", "host"), t(lambda: c["zzz"]), t(lambda: c["server"]["zzz"]), c.get("server", "path", raw=True), c.get("server", "path", vars={"base": "/v"}), c.getboolean("server", "nope", fallback=True))
c["new"] = {"a": "1", "B": "two"}; c.set("new", "c", "3"); c["new"]["d"] = "4"; c.add_section("e"); print(t(c.add_section, "e"), t(c.add_section, "DEFAULT"), t(c.set, "new", "x", 5), t(c.set, "zz", "x", "5"), t(c.set, "new", "x", "50%"), t(c.set, "new", "x", "%(a)s%%"), t(c.add_section, 5), c.remove_option("new", "a"), c.remove_option("new", "zz"), c.remove_section("e"), c.remove_section("e"), t(c.remove_option, "zz", "a"))
out = io.StringIO(); c.write(out); print(out.getvalue()); out = io.StringIO(); c.write(out, space_around_delimiters=False); print(out.getvalue()[:60])
with open("t.ini", "w") as f: c.write(f)
d = ConfigParser(); print(d.read("t.ini"), d.read(["no.ini", "t.ini"]), d["new"]["b"]); os.remove("t.ini"); print(d.pop("new"), d.sections()); del d["server"]; print(d.sections(), t(lambda: d.__delitem__("DEFAULT")), d.popitem()[0])
for bad in ["a=1", "[s]\nnovalue\n", "[s]\na=1\na=2", "[s]\n[s]", "[s]\n=5\nx", "  [s]\n  a=1\n    b=2\nc=3", "[s]\na=1\n b=2", "[s\na=1", "[]\na=1", "[s]\na = %(b)s", "[s]\na = %(a)s", "[s]\na = %x", "[s]\na = %(b", "[s]\na:b=c", "[s]\na = b # c", "[s] trailing\na=1", "[a]b]\nx=1", "", "[s]\nk = \\n", "\ufeff[s]\na=1", "[s]\n a=1\nb=2", "[s]\na\n b", "[s]\na =\n b\n c\n\nd=1"]:
    c = ConfigParser(); r = t(c.read_string, bad); print(repr(bad), r, [(s, t(c.items, s)) for s in c.sections()])
    c = RawConfigParser(allow_no_value=True, strict=False, inline_comment_prefixes=("#",), empty_lines_in_values=False); r = t(c.read_string, bad, "src"); print("   ", r, [(s, t(c.items, s)) for s in c.sections()])
c = ConfigParser(interpolation=ExtendedInterpolation()); c.read_string("[a]\nx = 1\ny = ${x}${b:z}$$\nw=${b:q}\nv=${n}\nu=$x\nt=${a:b:c}\ns=${s}\n[b]\nz = ${a:x}2\nq=${z}"); print({k: t(c.get, "a", k) for k in c["a"]}, t(c.set, "a", "p", "$5"), t(c.set, "a", "p", "${x}"))
c = ConfigParser(defaults={"k": 1}, allow_no_value=True, delimiters=("=",), comment_prefixes=("//",), converters={"list": lambda v: v.split(",")}, interpolation=None); c.read_string("[s]\nflag\nurl = a:b\n// no\nl = 1,2,3\np=%z"); print(c["s"].getlist("l"), c.getlist("s", "l"), c["s"]["flag"], dict(c["s"]), c["s"].getlist("no", ["d"]), sorted(c.converters)); out = io.StringIO(); c.write(out); print(out.getvalue())
class P(ConfigParser):
    def optionxform(self, s): return s
c = P(); c.read_dict({"A": {"Key": 1, "Other": "x"}, "B": {}}); print(dict(c["A"]), c.options("A")); c = ConfigParser(); c.optionxform = str; c.read_string("[S]\nKeY=1"); print(list(c["S"]))
print(t(c.read_dict, {"a": {"x": 1, "x": 2}}), t(c.read_dict, {1: {2: 3}}), c["1"]["2"], t(ConfigParser, interpolation=5), t(c.read, "/nonexistent"), t(c.read_file, ["[q]", "a=1"]), c["q"]["a"], t(c.read_file, ["x"]), t(lambda: c["q"].__setitem__("z", 1)))
c = ConfigParser(allow_unnamed_section=True); c.read_string("a = 1\n[s]\nb=2"); print(c.get(configparser.UNNAMED_SECTION, "a"), c.sections()); out = io.StringIO(); c.write(out); print(out.getvalue(), t(ConfigParser().add_section, UNNAMED_SECTION))
for e in [NoSectionError("a"), NoOptionError("o", "s"), DuplicateSectionError("s"), DuplicateSectionError("s", "f", 3), DuplicateOptionError("s", "o"), DuplicateOptionError("s", "o", "f", 12), MissingSectionHeaderError("f", 1, "x"), InterpolationDepthError("o", "s", "v")]: print(e, repr(e), e.args)
random.seed(6)
for i in range(60):
    s = "\n".join(random.choice(["[a]", "[b]", "[DEFAULT]", "x = 1", " x = 1", "y: %(x)s", "z", "  more", "", "# c", "; d", "x=2 ; e", "k = v = w", "\t t", "[a", "q=", "r = 5%%", "[c] d"]) for _ in range(random.randrange(1, 8)))
    for k in ({}, {"strict": False, "allow_no_value": True, "inline_comment_prefixes": ";"}, {"strict": False, "empty_lines_in_values": False}):
        c = ConfigParser(**k); r = t(c.read_string, s); print(repr(s), r, [(n, t(c.items, n)) for n in c.sections()], c.defaults())
class Lists(ConfigParser):
    def getlist(self, section, option, **more):
        return [x.strip() for x in self.get(section, option, **more).split(",")]
c = Lists()
c.read_string("[s]\nl = 1, 2,3")
print(c["s"].getlist("l"), c.getlist("s", "l"), sorted(c.converters))
