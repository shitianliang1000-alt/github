# The module ast: trees of expressions, literal_eval, visitors, texts.
import ast, warnings
warnings.simplefilter("ignore")
def t(f):
    try: print("   ", str(f()).split(" object at 0x")[0])
    except BaseException as e: print("   ", type(e).__name__, str(e).split(" object at 0x")[0])
print(ast.BinOp.__doc__, ast.BinOp._fields, ast.BinOp._attributes, ast.BinOp.__match_args__, ast.BinOp.__mro__)
print(ast.AST.__doc__); print(ast.Load.__doc__, ast.arguments.__doc__, ast.comprehension.__doc__)
for f in [lambda: ast.BinOp(1, 2, 3, 4), lambda: ast.BinOp(1, left=2), lambda: ast.BinOp(1).__dict__, lambda: sorted(ast.Dict().__dict__), lambda: ast.Name("a").__dict__, lambda: ast.Constant(1).__dict__, lambda: ast.Constant(1).kind, lambda: ast.Constant(1).lineno, lambda: ast.Constant(1).end_lineno, lambda: ast.Constant(1, lineno=3).lineno, lambda: sorted(ast.arguments().__dict__), lambda: ast.Constant(1, foo=2).foo, lambda: ast.Constant().value, lambda: ast.BinOp().left, lambda: ast.Name().__dict__, lambda: ast.AST(1), lambda: ast.AST(a=1).a, lambda: ast.Load(1), lambda: ast.Num(5), lambda: ast.dump(ast.Num(5)), lambda: ast.Num(n=5).n, lambda: ast.Str("a").s, lambda: isinstance(ast.Constant(5), ast.Num), lambda: isinstance(ast.Constant(True), ast.Num), lambda: isinstance(ast.Constant("a"), ast.Str), lambda: isinstance(ast.Constant(None), ast.NameConstant), lambda: isinstance(ast.Constant(...), ast.Ellipsis), lambda: ast.expr(1), lambda: ast.expr_context()]:
    t(f)
def d(x, **k): return ast.dump(ast.parse(x, mode="eval").body, **k)
for x in ["a+1", "f(a, *b, k=1, **d)", "[x for x in y if x > 1]", "lambda a, /, b=1, *c, d, e=2, **f: 0", "a[1:2]", "a[1:2:3, ::]", "f'{a!r:>{w}} b'", "()", "[]", "{}", "{**a, 1: 2}", "u'a'", "a.b", "-1", "a < b <= c", "a if b else c", "(yield)", "x and y or not z", "f()", "{1}", "...", "None", "b'a'", "1j", "[*a]", "(x := 5)"]:
    t(lambda: d(x)); t(lambda: d(x, annotate_fields=False))
print(d("f(a, [1, 2], k=b.c)", indent=2)); print(d("f(a)", indent="\t", include_attributes=True)); print(d("[]", show_empty=True)); print(d("lambda: 0", show_empty=True))
print(ast.dump(ast.parse("a\n1;b"))); print(ast.dump(ast.parse(""))); t(lambda: ast.dump(5)); t(lambda: ast.dump(ast.BinOp(ast.Name("a")))); t(lambda: ast.dump(ast.Constant(None))); t(lambda: ast.dump(ast.Constant(None, "u")));  t(lambda: ast.dump(ast.Return())); t(lambda: ast.dump(ast.Return(), annotate_fields=False)); t(lambda: ast.dump(ast.arguments(), show_empty=True))

import ast
def t(f, *a):
    try: print("   ", repr(f(*a))[:300].split(" object at 0x")[0])
    except BaseException as e: print("   ", type(e).__name__, str(e)[:300].split(" object at 0x")[0])
for x in ["1", " 1", "\t[1]", "-1", "+1", "--1", "1+2", "1+2j", "-1-2j", "1j+2", "2j+1j", "True", "-True", "None", "...", "'a' 'b'", "b'a'", "f'a'", "f'{1}'", "[1, 'a', (2, 3), {4: 5}, {6}]", "set()", "set([])", "{**{}}", "{1: 2, 1: 3}", "a", "a.b", "(1, 2,)", "[x for x in y]", "1 if 2 else 3", "{'a': [1, -2.5e3]}", "\n1", "1\n", "", "1 2", "[1, *[2]]", "1_000", "0x1f", "'\\n'", "{[]: 1}", "{[]}", "lambda: 0", "1 < 2", "not True", "~1", "'%s' % 1", "\0", "'''a\nb'''", "  # c", "1 # c", "1e400", "-0.0", "1+True", "(1)+(2j)", "((1))", "()", "[", "1;2"]:
    print(repr(x)); t(ast.literal_eval, x)
t(ast.literal_eval, 5); t(ast.literal_eval, ast.Constant(5)); t(ast.literal_eval, b"5"); t(ast.literal_eval, None); t(ast.literal_eval, ast.parse("5")); t(ast.literal_eval, ast.List([ast.Constant(1), ast.Name("a")]))
t(ast.parse, 5); t(ast.parse, "1", "x", "foo"); t(ast.parse, "a = 1", "x", "eval"); t(ast.parse, "a\0b"); t(ast.parse, b"a+1"); t(ast.parse, b"\xff"); t(ast.parse, "a+1", 5); t(ast.parse, b"# coding: latin-1\n'\xe9'"); t(ast.parse, bytearray(b"1")); t(ast.parse, memoryview(b"1"))
n = ast.parse("f(a, b=[1, 2])\nc", mode="exec")
print([type(x).__name__ for x in ast.walk(n)]); print([(a, type(b).__name__) for a, b in ast.iter_fields(n.body[0].value)]); print([type(x).__name__ for x in ast.iter_child_nodes(n.body[0].value)])
class V(ast.NodeVisitor):
    def visit_Name(self, node): print("name", node.id); return 1
    def visit_Num(self, node): print("num", node.n)
    def visit_Str(self, node): print("str", node.s)
    def visit_NameConstant(self, node): print("const", node.value)
    def visit_Ellipsis(self, node): print("dots")
    def visit_Bytes(self, node): print("bytes", node.s)
V().visit(ast.parse("a + 1 - 'x' * (None, True, ..., b'y', 2.5, 1j) + b"))
class W(ast.NodeVisitor):
    def visit_Constant(self, node): print("C", node.value)
    def generic_visit(self, node): print("g", type(node).__name__); super().generic_visit(node)
W().visit(ast.parse("a + 1", mode="eval")); print(V().visit(ast.Name("q")))
class T(ast.NodeTransformer):
    def visit_Name(self, node): return ast.copy_location(ast.Subscript(value=ast.Name("data"), slice=ast.Constant(node.id)), node)
    def visit_Constant(self, node): return None if node.value == 9 else node
print(ast.dump(T().visit(ast.parse("a + f(b, 9, 1)", mode="eval")), include_attributes=True)); print(ast.dump(T().visit(ast.parse("[9, 9, 1]", mode="eval"))))
print(ast.dump(ast.fix_missing_locations(ast.Expression(ast.BinOp(ast.Name("a"), ast.Add(), ast.Constant(1, lineno=5, col_offset=7)))), include_attributes=True))
print(ast.dump(ast.increment_lineno(ast.parse("a\nb"), 3), include_attributes=True))
s = "x = é + (a +\n   b * c) + d\n"
e = ast.parse("(é + (a +\n   b * c) + d)", mode="eval").body
t(ast.get_source_segment, "(é + (a +\n   b * c) + d)", e); t(ast.get_source_segment, "(é + (a +\n   b * c) + d)", e.left.right); t(lambda: ast.get_source_segment("(é + (a +\n   b * c) + d)", e.left.right, padded=True)); t(ast.get_source_segment, "a", ast.Name("a"))
t(ast.get_docstring, ast.parse("'''a\n   b\n   c'''")); t(ast.get_docstring, ast.parse("a")); t(ast.get_docstring, ast.parse("")); t(ast.get_docstring, ast.Name("a")); t(ast.get_docstring, ast.parse("'''a\n   b\n   c'''"), False)

def u(t):
    try: print(repr(t), "->", ast.unparse(ast.parse(t, mode="eval")))
    except Exception as e: print(repr(t), "!!", type(e).__name__, e)
for t in """a ** -b|(-a) ** b|-a ** b|- -a|not not a|not (a and b)|~a ** b|a ** b ** c|(a ** b) ** c|a - (b - c)|a - b - c|(a, b)|()|(a,)|a[1, 2]|a[(1,)]|a[()]|a[1:2, ::3]|a[*b]|a[*b, c]|a[(yield)]|1 .real|1.0.real|1j.real|(1).x|(-1).x|f(x for x in y)|f((x for x in y), z)|f(*a, b, *c, d=1, **e)|{**a, 'b': 1}|{1, 2}|{*()}|{*a, 1}|{}|[x for x in y if z if w for a, b in c]|[(x, y) for (x, y) in z]|{a: b for a in c}|{a for a in b}|(x for x in y)|[x async for x in y]|(x := 5)|f(x := 5)|[x := 5, 6]|x[y := 5]|{(x := 5): 6}|(yield)|(yield 1)|(yield 1, 2)|(yield from x)|await x|await x ** 2|(await x).y|-await x|lambda: 0|lambda x: x|lambda x, /, y=1, *, z, w=2, **k: x|lambda *a, b: a|(lambda: 0)()|lambda: (yield)|lambda: (x, y)|a if b else c|a if b else c if d else e|(a if b else c) if d else e|a if (b if c else d) else e|(lambda: 0) if a else b|a or b and c|(a or b) and c|a and (b and c)|a < b < c|(a < b) < c|a < (b < c)|a not in b|a is not b|not a in b|(not a) in b|a | b ^ c & d << e + f * g|((a | b) ^ c) & d|a @ b // c % d|'a' 'b'|u'a'|b'a'|'a\\nb'|"it's"|'''a"b'c'''|1e400|-1e400|1e400j|1.5|1e100|0x10|...|None|True|(1, 2).x|[1].x|'a'.x|f'a'.x|x.y.z|x().y|x[1].y|(a + b).c|(a + b)[c]|(a + b)()|*a, b|[*a, b]|f(*a or b)|f(*(a if b else c))|[*a | b]|(*a, b)|a[b:c, d]|a[b, c:d]|a[lambda: 0]|a[lambda x: x: 5]|{a: lambda: 0}|[a for a in b if (lambda: 0)]|[a for a in (b if c else d)]|[a for a in (lambda: 0)]|a == (b := 5)|not (yield)|(not a) + b|-(a + b)|(-a) + b|-a * b|(a * b) ** c|a ** (b * c)|2 ** -1|(2 ** -1) ** 3|+a|+-a|- (1)|-1 ** 2|(1).real|1_000|0b11|'\\x00\\u3042é😀'|'\\\\'""".split("|"): u(t)
print("=====")
for t in ["f'{x}'", "f'a{x}b'", "f'{x!r:>5}'", "f'{x:{y}}'", "f'{x:{y}.{z}f}'", "f'{{a}}'", "f'{x[\"a\"]}'", "f\"{x['a']}\"", "f'{\"a\"}'", "f'it''s {x}'", "f\"it's {x}\"", "f'''it's \"{x}\"'''", "f'{x=}'", "f'a\\nb{x}'", "f'a\\\\b{x}'", "f'{(lambda: 0)}'", "f'{(x, y)}'", "f'{x, y}'", "f'{ {1: 2} }'", "f'{ {1} }'", "f'{x!s}{y!a}'", "f'{f\"{x}\"}'", "f'{f\"{f\\\"{x}\\\"}\"}'", "f'{a if b else c}'", "f'{(a := 5)}'", "f'{a:=5}'", "f''", "f'a' 'b'", "'a' f'{b}' 'c'", "f'{x:\\n}'", "f'{x:{{}}}'", "f'{x!r:^{w}}'", "f'\\''", "f'\\'\"'", "f'\\'\"{x}'", "f'\\'\"{x}\\n'", "f'{chr(10)}\\t'", "f'{\"\\n\"}'", "f'{1 .real}'", "f'{-1:5}'", "f'{yield}'", "f'{x:a{y!r}b}'", "f'é\\x00{x}'", "f'{\"é\"}'", "f'{\"it\\'s\"}'", "f'{x}' f\"{y}'s\""]: u(t)
