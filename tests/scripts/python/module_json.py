import json, math
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__module__, type(e).__qualname__, e, getattr(e, "__notes__", ""))
d = json.dumps
for x in (None, True, False, 1, -5, 10**30, 1.5, 1e100, 1e16, -0.0, "a", 'a"b\\c/\n\r\t\b\f\x01\x7f', "東京🎉é", [], {}, [1, [2, []]], {"a": 1, "b": [True, None]}, (1, 2), {1: 2, None: 3, True: 4, 1.5: 5, False: 6}, float("inf"), float("nan"), -math.inf):
    t(lambda: d(x)); t(lambda: d(x, ensure_ascii=False, indent=2))
class Z: pass
class L(list): pass
class I(int): pass
class F(float): pass
class S(str): pass
class D(dict): pass
t(lambda: d(Z())); t(lambda: d({1, 2})); t(lambda: d({"a": [1, {"b": Z}]})); t(lambda: d(b"a")); t(lambda: d(1j)); t(lambda: d({(1, 2): 3})); t(lambda: d({(1, 2): 3, "a": 1}, skipkeys=True)); t(lambda: d([L([1]), I(5), F(2.5), S("x"), D(a=1)]))
t(lambda: d(math.nan, allow_nan=False)); t(lambda: d([math.inf], allow_nan=False)); a = []; a.append(a); t(lambda: d(a)); b = {}; b["x"] = [b]; t(lambda: d(b))
t(lambda: d({"b": 1, "a": {"d": 1, "c": 2}}, sort_keys=True)); t(lambda: d({"b": 1, 5: 2}, sort_keys=True)); t(lambda: d([1, 2, {"a": 3}], separators=(",", ":"))); t(lambda: d([1, 2, {"a": [], "b": {}}], indent=4)); t(lambda: d([1, {"a": 3}], indent="\t")); t(lambda: d([1, {"a": 3}], indent=0)); t(lambda: d([1, 2], indent=1, separators=(", ", "= ")))
t(lambda: d({"z": Z(), "s": {3}}, default=lambda o: sorted(o) if isinstance(o, set) else o.__class__.__name__)); t(lambda: d(Z(), default=lambda o: o)); t(lambda: d(Z(), default=str)[:9])
class E(json.JSONEncoder):
    def default(self, o):
        if isinstance(o, complex): return [o.real, o.imag]
        return super().default(o)
t(lambda: d(1j, cls=E)); t(lambda: d(Z(), cls=E)); t(lambda: E().encode({"a": 1j})); t(lambda: list(json.JSONEncoder().iterencode([1, 2]))); t(lambda: "".join(E(indent=2).iterencode({"a": [1j]})))
l = json.loads
for s in ('null', 'true', ' [1, 2.5, -3e2, "a"] ', '{"a": {"b": []}}', '"\\u6771\\ud83c\\udf89\\n\\/"', '1E5', '-0', '-0.0', 'NaN', 'Infinity', '-Infinity', '12345678901234567890', '{}', '[]', '{"a":1,"a":2}', b'[1]', bytearray(b'"\xc3\xa9"'), '"\\ud83c"', '[ ]', '{ }', '\t\n1\r '):
    t(lambda: l(s))
for s in ('', ' ', '[', '[1', '[1,', '[1,]', '[1 2]', '{', '{"a"', '{"a":', '{"a":1', '{"a":1,', '{"a":1,}', '{a:1}', "{'a':1}", '{"a" 1}', '"abc', '"a\nb"', '"\\x"', '"\\u12"', '"\\', 'tru', 'nul', '1 2', '[1]x', '01', '1.', '-', '.5', '+1', '\ufeff[]', '{"a":1 "b":2}', '{1:2}', '[1,\n2,\n x]', '"\\ud83c\\u12"', 'nan', 'True', '[1,,2]'):
    print(repr(s), end=" "); t(lambda: l(s))
t(lambda: l(5)); t(lambda: l(None)); t(lambda: l('"a\nb"', strict=False)); t(lambda: l('{"a": 1.5, "b": [1]}', parse_float=str, parse_int=lambda s: s + "!")); t(lambda: l('[NaN, 1]', parse_constant=lambda s: "<" + s + ">")); t(lambda: l('{"a": {"b": 1}}', object_hook=lambda o: list(o.items()))); t(lambda: l('{"a": {"b": 1}, "a": 2}', object_pairs_hook=lambda o: o))
try: l('[1,\n2,\n x]')
except json.JSONDecodeError as e: print(e.msg, e.pos, e.lineno, e.colno, e.doc == '[1,\n2,\n x]', isinstance(e, ValueError))
D = json.JSONDecoder(); t(lambda: D.raw_decode('[1] rest')); t(lambda: D.decode(' {"a": 1} ')); t(lambda: D.raw_decode(' 1'))
import io
f = io.StringIO(); json.dump({"名前": [1, 2.5]}, f, ensure_ascii=False, indent=2); print(f.getvalue()); f.seek(0); print(json.load(f), json.__all__)
print(json.dumps({"a": "x" * 3, "b": 1e-7, "c": 123456789.123456789, "d": 5e-324, "e": 1.0}))
