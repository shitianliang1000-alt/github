import csv, io
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__module__, type(e).__name__, e)
R = lambda s, **k: list(csv.reader(s if isinstance(s, list) else [s], **k))
for k in ({"foo": 1}, {"delimiter": "ab"}, {"delimiter": 5}, {"delimiter": None}, {"quotechar": "ab"}, {"quotechar": 5}, {"quotechar": None}, {"quoting": 9}, {"quoting": "a"}, {"escapechar": "ab"}, {"lineterminator": 5}, {"delimiter": "\n"}, {"delimiter": '"'}, {"dialect": "nope"}, {"doublequote": 0}, {"delimiter": " ", "skipinitialspace": True}, {"escapechar": '"'}, {"quotechar": None, "quoting": 3}, {"lineterminator": ""}, {"lineterminator": None}):
    print(k, end=" "); t(lambda: R("a", **k))
t(lambda: csv.reader(5)); t(lambda: list(csv.reader([5]))); t(lambda: list(csv.reader([b"a"]))); t(lambda: csv.writer(5)); t(lambda: csv.writer(io.StringIO()).writerow(5)); t(lambda: csv.writer(io.StringIO()).writerows(5))
for s, k in [("a,b", {}), ('"a,b",c', {}), ('"a""b",c', {}), ('"a"b,c', {}), ('a"b,c', {}), ('a,"b', {}), (['a,"b\n', 'c",d'], {}), ("", {}), ("\n", {}), ("a\r\n", {}), ("a\rb", {}), ("a\r", {}), ("a\nb", {}), ("a, b", {"skipinitialspace": True}), ("a,  \"b\"", {"skipinitialspace": True}), ('a, "b,c"', {}), ("1,a", {"quoting": 2}), ('1,"a",2.5', {"quoting": 2}), ('1,"a",', {"quoting": 2}), ("a\\,b,c", {"escapechar": "\\"}), ('"a\\"b",c', {"escapechar": "\\", "doublequote": False}), ("a\\", {"escapechar": "\\"}), ('"a"b', {"strict": True}), ('"a', {"strict": True}), ('a"b"', {"quoting": 3}), ("a;b", {"delimiter": ";"}), ("a\0b", {}), ('1,,"",x', {"quoting": 4}), ('1,,"",x', {"quoting": 5}), (["a\\\n", "b"], {"escapechar": "\\"}), (['"x\n', '\n', 'y"'], {}), ("a,b\n\n", {}), ("'a,b',c", {"quotechar": "'"}), (",", {}), (",,\n", {}), ('""', {}), ('"",""', {}), ('" a " ,b', {})]:
    print(repr(s), k, end=" "); t(lambda: R(s, **k))
def W(row, **k):
    f = io.StringIO(); n = csv.writer(f, **k).writerow(row); return f.getvalue(), n
class N:
    def __float__(self): return 1.0
    def __str__(self): return "N"
for row, k in [([1, 2.5, None, "a", True], {}), (["a,b", 'a"b', "a\nb", "a\rb", " a", ""], {}), ([""], {}), ([None], {}), ([], {}), ([1, "a", None, 2.5, True, N()], {"quoting": 2}), ([1, "a", None, ""], {"quoting": 1}), (["a,b"], {"quoting": 3}), (["a,b"], {"quoting": 3, "escapechar": "\\"}), (['a"b'], {"doublequote": False}), (['a"b'], {"doublequote": False, "escapechar": "\\"}), ([1, "a", None, ""], {"quoting": 4}), ([1, "a", None, ""], {"quoting": 5}), ([""], {"quoting": 3}), ("ab", {}), (["a;b", "c"], {"delimiter": ";", "lineterminator": "\n"}), (["a\\b"], {"escapechar": "\\"}), ([" a"], {"skipinitialspace": True}), ([" "], {"delimiter": " "}), (["", ""], {"delimiter": " "}), (["", ""], {"delimiter": " ", "skipinitialspace": True}), (["東京", 5], {}), ([1e20, 1e16, 0.1, float("nan"), 10**20], {}), ({"b": 1, "a": 2}, {}), (["a|b"], {"lineterminator": "|"}), ([None], {"quoting": 5}), ([None], {"quoting": 3})]:
    print(row if not isinstance(row, list) or "N" not in str([type(x) for x in row][-1:]) else "N", k, end=" "); t(lambda: W(row, **k))
t(lambda: csv.field_size_limit()); t(lambda: csv.field_size_limit(5)); t(lambda: R("abcdefgh")); csv.field_size_limit(131072)
t(lambda: csv.list_dialects()); t(lambda: csv.get_dialect("excel").delimiter); t(lambda: csv.get_dialect("x")); t(lambda: csv.unregister_dialect("x")); csv.register_dialect("semi", delimiter=";"); t(lambda: R("a;b", dialect="semi")); t(lambda: csv.list_dialects()); csv.unregister_dialect("semi")
class D(csv.Dialect):
    delimiter = "|"; quotechar = "'"; lineterminator = "\n"; quoting = csv.QUOTE_ALL
t(lambda: W(["a", 1], dialect=D)); t(lambda: W(["a", 1], dialect=D())); t(lambda: csv.register_dialect("d", D)); t(lambda: R("'a'|b", dialect="d"))
class D2(csv.Dialect): pass
t(lambda: W(["a", 1], dialect=D2)); t(lambda: D2())
r = csv.reader(["a,b", "", '"x\n', 'y"']); print([(x, r.line_num) for x in r], r.dialect.delimiter, r.dialect.quoting, r.dialect.lineterminator == "\r\n", type(r), type(r.dialect), iter(r) is r)
d = csv.DictReader(io.StringIO("name,age\nAnn,30\n\nBob\nCy,1,2,3\n")); print(d.fieldnames, list(d), d.line_num)
d = csv.DictReader(io.StringIO("Ann,30\nBob\n"), fieldnames=["n", "a"], restval="-"); print(list(d), d.fieldnames, d.restval, d.dialect)
d = csv.DictReader(io.StringIO("")); print(d.fieldnames, list(d))
d = csv.DictReader(io.StringIO("a;b\n1;2"), delimiter=";", restkey="more"); print(next(d), d.reader)if 0 else print(next(d))
f = io.StringIO(); w = csv.DictWriter(f, ["a", "b"]); print(w.writeheader(), w.writerow({"a": 1, "b": 2}), w.writerows([{"a": 1}, {"b": 5}]), repr(f.getvalue())); t(lambda: w.writerow({"a": 1, "c": 2})); t(lambda: w.writerow(5)); t(lambda: csv.DictWriter(f, ["a"], extrasaction="ignore").writerow({"a": 1, "z": 1})); t(lambda: csv.DictWriter(f, ["a"], extrasaction="x"))
print(csv.QUOTE_MINIMAL, csv.QUOTE_ALL, csv.QUOTE_NONNUMERIC, csv.QUOTE_NONE, csv.QUOTE_STRINGS, csv.QUOTE_NOTNULL, csv.__all__)
f = io.StringIO(); csv.writer(f, delimiter="\t").writerows([[1, 2], [3, "x\ty"]]); print(repr(f.getvalue()))
print(list(csv.reader(io.StringIO("a\tb\n"), "excel-tab")), W(["a", 1], dialect="unix"))
