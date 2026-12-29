# The module string: Template, Formatter, capwords and its constants.
import string
from string import Template, Formatter
def t(f, *a, **k):
    try: print(repr(f(*a, **k)))
    except Exception as e: print(type(e).__name__, e)
x = Template("$who owes ${what}s $$5 to $whom.")
t(x.substitute, who="Ann", what="coin", whom="Bob")
t(x.substitute, {"who": "Ann", "what": "coin"}, whom="Bob")
t(x.substitute, who="Ann"); t(x.safe_substitute, who="Ann"); t(x.is_valid); t(x.get_identifiers); print(x.template)
for s in ["a $", "a\nb $ c", "$1", "${", "${a", "${a b}", "$é", "$_x1 $Ab", "\n\n $"]:
    y = Template(s); t(y.substitute, _x1=1, Ab=2, a=3); t(y.safe_substitute, _x1=1, Ab=2); t(y.is_valid); t(y.get_identifiers)
class P(Template):
    delimiter = "%"
    idpattern = r"[a-z]+_[a-z]+"
t(P("%a_b %% %c $x").safe_substitute, a_b=5); t(P("%a_b %{a_b}").substitute, {"a_b": 5}); print(P.pattern.flags)
class B(Template):
    braceidpattern = r"\d+"
t(B("${12} $a").substitute, {"12": "x", "a": "y"})
f = Formatter()
t(f.format, "{0} {1!r:>8} {x[a]} {y.real:.2f} {{}} {0:{1}}", "ab", "10", x={"a": 5}, y=2.5)
t(f.format, "{} {}", 1, 2); t(f.format, "{} {0}", 1); t(f.format, "{0} {}", 1); t(f.format, "{a}"); t(f.format, "{5}", 1)
t(f.format, "{0!x}", 1); t(f.format, "{0!s:^7}|{1!a}", "é", "é"); t(f.format, "}"); t(f.format, "{"); t(f.format, "{a", a=1); t(f.format, "{0[}", [1]); t(f.format, "{0.}", 1); t(f.format, "{0[a]b}", {"a": 1})
t(list, f.parse("a {b!r:c{d}} {{ }} {e[}]} {} {:x}")); t(list, f.parse("")); t(list, f.parse("{!}")); t(list, f.parse("{a!rx}")); t(list, f.parse("{a!}"))
class D(Formatter):
    def get_value(self, key, args, kwargs):
        return "<%s>" % key if isinstance(key, str) and key not in kwargs else super().get_value(key, args, kwargs)
    def check_unused_args(self, used, args, kwargs): print(sorted(map(str, used)), len(args), sorted(kwargs))
t(D().format, "{a} {b} {0}", 1, 2, b=3); t(D().vformat, "{x}", (), {})
print(string.capwords("hello  world foo"), string.capwords("a-b c", "-"), string.digits, string.punctuation, string.ascii_uppercase, len(string.printable))
