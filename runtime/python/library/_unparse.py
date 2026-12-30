"""ast.unparse for expressions: the text of a tree, with as few brackets as
Python itself writes."""

from ast import (
    Add, And, Attribute, Await, BinOp, BitAnd, BitOr, BitXor, BoolOp, Call,
    Compare, Constant, Dict, DictComp, Div, Eq, Expr, Expression, FloorDiv,
    FormattedValue, GeneratorExp, Gt, GtE, IfExp, In, Interactive, Invert,
    Is, IsNot, JoinedStr, LShift, Lambda, List, ListComp, Lt, LtE, MatMult,
    Mod, Module, Mult, Name, NamedExpr, Not, NotEq, NotIn, Pow, RShift, Set,
    SetComp, Slice, Starred, Sub, Subscript, Tuple, UAdd, USub, UnaryOp,
    Yield, YieldFrom,
)

# How strongly the parts of an expression hold together. A part that holds
# less than its place asks for stands in brackets.
_ASSIGNED, _ITEMS, _YIELD, _CHOICE, _OR, _AND, _NOT, _COMPARED, _BIT_OR, _BIT_XOR = range(10)
_BIT_AND, _SHIFT, _SUM, _PRODUCT, _SIGN, _POWER, _AWAIT, _WHOLE = range(10, 18)

_BINARY = {
    Add: ("+", _SUM), Sub: ("-", _SUM), Mult: ("*", _PRODUCT), MatMult: ("@", _PRODUCT),
    Div: ("/", _PRODUCT), Mod: ("%", _PRODUCT), FloorDiv: ("//", _PRODUCT), LShift: ("<<", _SHIFT),
    RShift: (">>", _SHIFT), BitOr: ("|", _BIT_OR), BitXor: ("^", _BIT_XOR), BitAnd: ("&", _BIT_AND),
    Pow: ("**", _POWER),
}
_UNARY = {Invert: ("~", _SIGN), Not: ("not ", _NOT), UAdd: ("+", _SIGN), USub: ("-", _SIGN)}
_COMPARE = {
    Eq: "==", NotEq: "!=", Lt: "<", LtE: "<=", Gt: ">", GtE: ">=", Is: "is", IsNot: "is not",
    In: "in", NotIn: "not in",
}
_QUOTES = ("'", '"', '"""', "'''")


def text_of(node):
    if isinstance(node, (Module, Interactive)):
        return "\n".join([text_of(x) for x in node.body])
    if isinstance(node, Expr):
        return _text(node.value, _YIELD)
    return _text(node.body if isinstance(node, Expression) else node, _CHOICE)


def _text(node, place):
    write = _WRITERS.get(type(node))
    if write is None:
        raise NotImplementedError(
            "Osumium writes only expressions as text, not statements yet: " + type(node).__name__)
    text, strength = write(node)
    if strength < place:
        return "(" + text + ")"
    return text


def _list(nodes):
    return ", ".join([_text(x, _CHOICE) for x in nodes])


def _constant(node):
    value = node.value
    if value is ...:
        return "...", _WHOLE
    if isinstance(value, tuple):
        inside = ", ".join([_constant(Constant(x))[0] for x in value])
        return "(" + inside + ("," if len(value) == 1 else "") + ")", _WHOLE
    text = repr(value)
    if isinstance(value, (float, complex)):
        # There is no way to write what is too large.
        text = text.replace("inf", "1e309").replace("nan", "(1e309-1e309)")
    if getattr(node, "kind", None) == "u":
        text = "u" + text
    return text, _WHOLE


def _name(node):
    return node.id, _WHOLE


def _named(node):
    return _text(node.target, _WHOLE) + " := " + _text(node.value, _WHOLE), _ASSIGNED


def _binary(node):
    sign, strength = _BINARY[type(node.op)]
    left, right = strength, strength + 1
    if strength == _POWER:
        left, right = right, left
    return _text(node.left, left) + " " + sign + " " + _text(node.right, right), strength


def _unary(node):
    sign, strength = _UNARY[type(node.op)]
    return sign + _text(node.operand, strength), strength


def _logic(node):
    word, strength = (" and ", _AND) if isinstance(node.op, And) else (" or ", _OR)
    parts = []
    # Python asks for more with every part.
    for i, x in enumerate(node.values, strength + 1):
        parts.append(_text(x, i))
    return word.join(parts), strength


def _compare(node):
    text = _text(node.left, _BIT_OR)
    for op, x in zip(node.ops, node.comparators):
        text += " " + _COMPARE[type(op)] + " " + _text(x, _BIT_OR)
    return text, _COMPARED


def _choice(node):
    return (
        _text(node.body, _OR) + " if " + _text(node.test, _OR) + " else " + _text(node.orelse, _CHOICE),
        _CHOICE)


def _parameters(args):
    found = []
    plain = args.posonlyargs + args.args
    first = len(plain) - len(args.defaults)
    for i, x in enumerate(plain):
        text = x.arg
        if i >= first:
            text += "=" + _text(args.defaults[i - first], _CHOICE)
        found.append(text)
        if i + 1 == len(args.posonlyargs):
            found.append("/")
    if args.vararg is not None:
        found.append("*" + args.vararg.arg)
    elif args.kwonlyargs:
        found.append("*")
    for x, value in zip(args.kwonlyargs, args.kw_defaults):
        found.append(x.arg if value is None else x.arg + "=" + _text(value, _CHOICE))
    if args.kwarg is not None:
        found.append("**" + args.kwarg.arg)
    return ", ".join(found)


def _lambda(node):
    given = _parameters(node.args)
    return "lambda" + (" " + given if given else "") + ": " + _text(node.body, _CHOICE), _CHOICE


def _items(node):
    text = _list(node.elts)
    if len(node.elts) == 1:
        text += ","
    return text


def _tuple(node):
    if not node.elts:
        return "()", _WHOLE
    return _items(node), _ITEMS


def _a_list(node):
    return "[" + _list(node.elts) + "]", _WHOLE


def _set(node):
    return "{" + (_list(node.elts) if node.elts else "*()") + "}", _WHOLE


def _dict(node):
    parts = []
    for key, value in zip(node.keys, node.values):
        if key is None:
            parts.append("**" + _text(value, _BIT_OR))
        else:
            parts.append(_text(key, _CHOICE) + ": " + _text(value, _CHOICE))
    return "{" + ", ".join(parts) + "}", _WHOLE


def _loops(node):
    text = ""
    for x in node.generators:
        text += " async for " if x.is_async else " for "
        text += _text(x.target, _ITEMS) + " in " + _text(x.iter, _OR)
        for y in x.ifs:
            text += " if " + _text(y, _OR)
    return text


def _comprehension(node):
    kind = type(node)
    if kind is DictComp:
        first = _text(node.key, _CHOICE) + ": " + _text(node.value, _CHOICE)
    else:
        first = _text(node.elt, _CHOICE)
    a, b = {ListComp: "[]", GeneratorExp: "()"}.get(kind, "{}")
    return a + first + _loops(node) + b, _WHOLE


def _attribute(node):
    text = _text(node.value, _WHOLE)
    if isinstance(node.value, Constant) and isinstance(node.value.value, int):
        # 1.real would be a number with a point.
        text += " "
    return text + "." + node.attr, _WHOLE


def _subscript(node):
    key = node.slice
    if isinstance(key, Tuple) and key.elts:
        inside = _items(key)
    else:
        inside = _text(key, _CHOICE)
    return _text(node.value, _WHOLE) + "[" + inside + "]", _WHOLE


def _slice(node):
    text = ""
    if node.lower is not None:
        text += _text(node.lower, _CHOICE)
    text += ":"
    if node.upper is not None:
        text += _text(node.upper, _CHOICE)
    if node.step is not None:
        text += ":" + _text(node.step, _CHOICE)
    return text, _WHOLE


def _starred(node):
    return "*" + _text(node.value, _BIT_OR), _WHOLE


def _call(node):
    parts = [_text(x, _CHOICE) for x in node.args]
    for x in node.keywords:
        parts.append(("**" if x.arg is None else x.arg + "=") + _text(x.value, _CHOICE))
    return _text(node.func, _WHOLE) + "(" + ", ".join(parts) + ")", _WHOLE


def _yield(node):
    if type(node) is YieldFrom:
        return "yield from " + _text(node.value, _WHOLE), _YIELD
    if node.value is None:
        return "yield", _YIELD
    return "yield " + _text(node.value, _WHOLE), _YIELD


def _await(node):
    return "await " + _text(node.value, _WHOLE), _AWAIT


# ---------------------------------------------------------------- f-strings

def _escaped(text):
    # As it stands between quotes, but for the quotes in it.
    found = []
    for c in text:
        if c == "\\" or not c.isprintable():
            c = repr(c)[1:-1]
        found.append(c)
    return "".join(found)


def _joined(node):
    parts = []
    quotes = list(_QUOTES)
    for x in node.values:
        if isinstance(x, Constant):
            text = _escaped(x.value.replace("{", "{{").replace("}", "}}"))
            left = [q for q in quotes if q not in text]
            if not left:
                # Every kind of quotes is in it.
                text = repr(x.value)
                if text[0] in quotes:
                    left = [text[0]]
                else:
                    left = quotes[:1]
                    text = left[0] + text[1:-1].replace(left[0], "\\" + left[0]) + left[0]
                text = text[1:-1].replace("{", "{{").replace("}", "}}")
            elif text:
                # The last one must not come too close to those at the end.
                left.sort(key=lambda q: q[0] == text[-1])
                if left[0][0] == text[-1]:
                    text = text[:-1] + "\\" + text[-1]
        else:
            text = _field(x)
            left = [q for q in quotes if q not in text] or quotes
        quotes = left
        parts.append(text)
    return "f" + quotes[0] + "".join(parts) + quotes[0], _WHOLE


def _field(node):
    if not isinstance(node, FormattedValue):
        raise ValueError("Unexpected node inside JoinedStr, " + repr(node))
    text = _text(node.value, _OR)
    if text.startswith("{"):
        text = " " + text
    text = "{" + text
    if node.conversion != -1:
        text += "!" + chr(node.conversion)
    if node.format_spec is not None:
        text += ":"
        for x in node.format_spec.values:
            if isinstance(x, Constant):
                inside = _escaped(x.value.replace("{", "{{").replace("}", "}}"))
                text += inside.replace("'", "\\'").replace('"', '\\"')
            else:
                text += _field(x)
    return text + "}"


def _alone(node):
    return _field(node), _WHOLE


_WRITERS = {
    Constant: _constant, Name: _name, NamedExpr: _named, BinOp: _binary, UnaryOp: _unary,
    BoolOp: _logic, Compare: _compare, IfExp: _choice, Lambda: _lambda, Tuple: _tuple, List: _a_list,
    Set: _set, Dict: _dict, ListComp: _comprehension, SetComp: _comprehension, DictComp: _comprehension,
    GeneratorExp: _comprehension, Attribute: _attribute, Subscript: _subscript, Slice: _slice,
    Starred: _starred, Call: _call, Yield: _yield, YieldFrom: _yield, Await: _await, JoinedStr: _joined,
    FormattedValue: _alone,
}
