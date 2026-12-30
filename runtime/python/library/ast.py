"""The tree of a program in Python: the classes of its nodes, and what goes
through a tree, shows it or turns it back into text. _parse.py makes the trees
of expressions; statements are not read yet."""

PyCF_ONLY_AST = 0x400
PyCF_TYPE_COMMENTS = 0x1000
PyCF_ALLOW_TOP_LEVEL_AWAIT = 0x2000


class AST:
    # _many: the fields that are lists, which are empty when they are not given.
    _fields = __match_args__ = _attributes = _many = ()

    def __init__(self, *args, **kwargs):
        fields = self._fields
        if len(args) > len(fields):
            raise TypeError(
                type(self).__name__ + " constructor takes at most " + str(len(fields))
                + " positional argument" + "s" * (len(fields) != 1))
        i = 0
        for value in args:
            setattr(self, fields[i], value)
            i += 1
        if kwargs:
            for name in kwargs:
                if name in fields[:i]:
                    raise TypeError(
                        type(self).__name__ + " got multiple values for argument " + repr(name))
                setattr(self, name, kwargs[name])
        elif i == len(fields):
            return
        for name in fields[i:]:
            if name not in kwargs:
                if name in self._many:
                    setattr(self, name, [])
                elif name == "ctx":
                    self.ctx = Load()


_PLACE = ("lineno", "col_offset", "end_lineno", "end_col_offset")


# ---------------------------------------------------------------- expressions

class expr(AST):
    """An expression."""
    _attributes = _PLACE
    end_lineno = end_col_offset = None


class BoolOp(expr):
    """BoolOp(boolop op, expr* values)"""
    _fields = __match_args__ = ("op", "values")
    _many = ("values",)


class NamedExpr(expr):
    """NamedExpr(expr target, expr value)"""
    _fields = __match_args__ = ("target", "value")


class BinOp(expr):
    """BinOp(expr left, operator op, expr right)"""
    _fields = __match_args__ = ("left", "op", "right")


class UnaryOp(expr):
    """UnaryOp(unaryop op, expr operand)"""
    _fields = __match_args__ = ("op", "operand")


class Lambda(expr):
    """Lambda(arguments args, expr body)"""
    _fields = __match_args__ = ("args", "body")


class IfExp(expr):
    """IfExp(expr test, expr body, expr orelse)"""
    _fields = __match_args__ = ("test", "body", "orelse")


class Dict(expr):
    """Dict(expr* keys, expr* values)"""
    _fields = __match_args__ = ("keys", "values")
    _many = ("keys", "values")


class Set(expr):
    """Set(expr* elts)"""
    _fields = __match_args__ = ("elts",)
    _many = ("elts",)


class ListComp(expr):
    """ListComp(expr elt, comprehension* generators)"""
    _fields = __match_args__ = ("elt", "generators")
    _many = ("generators",)


class SetComp(expr):
    """SetComp(expr elt, comprehension* generators)"""
    _fields = __match_args__ = ("elt", "generators")
    _many = ("generators",)


class DictComp(expr):
    """DictComp(expr key, expr value, comprehension* generators)"""
    _fields = __match_args__ = ("key", "value", "generators")
    _many = ("generators",)


class GeneratorExp(expr):
    """GeneratorExp(expr elt, comprehension* generators)"""
    _fields = __match_args__ = ("elt", "generators")
    _many = ("generators",)


class Await(expr):
    """Await(expr value)"""
    _fields = __match_args__ = ("value",)


class Yield(expr):
    """Yield(expr? value)"""
    _fields = __match_args__ = ("value",)
    value = None


class YieldFrom(expr):
    """YieldFrom(expr value)"""
    _fields = __match_args__ = ("value",)


class Compare(expr):
    """Compare(expr left, cmpop* ops, expr* comparators)"""
    _fields = __match_args__ = ("left", "ops", "comparators")
    _many = ("ops", "comparators")


class Call(expr):
    """Call(expr func, expr* args, keyword* keywords)"""
    _fields = __match_args__ = ("func", "args", "keywords")
    _many = ("args", "keywords")


class FormattedValue(expr):
    """FormattedValue(expr value, int conversion, expr? format_spec)"""
    _fields = __match_args__ = ("value", "conversion", "format_spec")
    format_spec = None


class JoinedStr(expr):
    """JoinedStr(expr* values)"""
    _fields = __match_args__ = ("values",)
    _many = ("values",)


class Constant(expr):
    """Constant(constant value, string? kind)"""
    _fields = __match_args__ = ("value", "kind")
    kind = None

    @property
    def n(self):
        return self.value

    @n.setter
    def n(self, value):
        self.value = value

    @property
    def s(self):
        return self.value

    @s.setter
    def s(self, value):
        self.value = value


class Attribute(expr):
    """Attribute(expr value, identifier attr, expr_context ctx)"""
    _fields = __match_args__ = ("value", "attr", "ctx")


class Subscript(expr):
    """Subscript(expr value, expr slice, expr_context ctx)"""
    _fields = __match_args__ = ("value", "slice", "ctx")


class Starred(expr):
    """Starred(expr value, expr_context ctx)"""
    _fields = __match_args__ = ("value", "ctx")


class Name(expr):
    """Name(identifier id, expr_context ctx)"""
    _fields = __match_args__ = ("id", "ctx")


class List(expr):
    """List(expr* elts, expr_context ctx)"""
    _fields = __match_args__ = ("elts", "ctx")
    _many = ("elts",)


class Tuple(expr):
    """Tuple(expr* elts, expr_context ctx)"""
    _fields = __match_args__ = ("elts", "ctx")
    _many = ("elts",)


class Slice(expr):
    """Slice(expr? lower, expr? upper, expr? step)"""
    _fields = __match_args__ = ("lower", "upper", "step")
    lower = upper = step = None


# ---------------------------------------------------------------- signs

class expr_context(AST):
    """expr_context = Load | Store | Del"""


class Load(expr_context):
    """Load"""


class Store(expr_context):
    """Store"""


class Del(expr_context):
    """Del"""


class boolop(AST):
    """boolop = And | Or"""


class And(boolop):
    """And"""


class Or(boolop):
    """Or"""


class operator(AST):
    """operator = Add | Sub | Mult | MatMult | Div | Mod | Pow | LShift | RShift | BitOr | BitXor | BitAnd | FloorDiv"""


class Add(operator):
    """Add"""


class Sub(operator):
    """Sub"""


class Mult(operator):
    """Mult"""


class MatMult(operator):
    """MatMult"""


class Div(operator):
    """Div"""


class Mod(operator):
    """Mod"""


class Pow(operator):
    """Pow"""


class LShift(operator):
    """LShift"""


class RShift(operator):
    """RShift"""


class BitOr(operator):
    """BitOr"""


class BitXor(operator):
    """BitXor"""


class BitAnd(operator):
    """BitAnd"""


class FloorDiv(operator):
    """FloorDiv"""


class unaryop(AST):
    """unaryop = Invert | Not | UAdd | USub"""


class Invert(unaryop):
    """Invert"""


class Not(unaryop):
    """Not"""


class UAdd(unaryop):
    """UAdd"""


class USub(unaryop):
    """USub"""


class cmpop(AST):
    """cmpop = Eq | NotEq | Lt | LtE | Gt | GtE | Is | IsNot | In | NotIn"""


class Eq(cmpop):
    """Eq"""


class NotEq(cmpop):
    """NotEq"""


class Lt(cmpop):
    """Lt"""


class LtE(cmpop):
    """LtE"""


class Gt(cmpop):
    """Gt"""


class GtE(cmpop):
    """GtE"""


class Is(cmpop):
    """Is"""


class IsNot(cmpop):
    """IsNot"""


class In(cmpop):
    """In"""


class NotIn(cmpop):
    """NotIn"""


# ---------------------------------------------------------------- parts of others

class comprehension(AST):
    """comprehension(expr target, expr iter, expr* ifs, int is_async)"""
    _fields = __match_args__ = ("target", "iter", "ifs", "is_async")
    _many = ("ifs",)


class arguments(AST):
    """arguments(arg* posonlyargs, arg* args, arg? vararg, arg* kwonlyargs, expr* kw_defaults, arg? kwarg, expr* defaults)"""
    _fields = __match_args__ = (
        "posonlyargs", "args", "vararg", "kwonlyargs", "kw_defaults", "kwarg", "defaults")
    _many = ("posonlyargs", "args", "kwonlyargs", "kw_defaults", "defaults")
    vararg = kwarg = None


class arg(AST):
    """arg(identifier arg, expr? annotation, string? type_comment)"""
    _fields = __match_args__ = ("arg", "annotation", "type_comment")
    _attributes = _PLACE
    annotation = type_comment = end_lineno = end_col_offset = None


class keyword(AST):
    """keyword(identifier? arg, expr value)"""
    _fields = __match_args__ = ("arg", "value")
    _attributes = _PLACE
    arg = end_lineno = end_col_offset = None


class alias(AST):
    """alias(identifier name, identifier? asname)"""
    _fields = __match_args__ = ("name", "asname")
    _attributes = _PLACE
    asname = end_lineno = end_col_offset = None


class withitem(AST):
    """withitem(expr context_expr, expr? optional_vars)"""
    _fields = __match_args__ = ("context_expr", "optional_vars")
    optional_vars = None


class excepthandler(AST):
    """excepthandler = ExceptHandler(expr? type, identifier? name, stmt* body)"""
    _attributes = _PLACE
    end_lineno = end_col_offset = None


class ExceptHandler(excepthandler):
    """ExceptHandler(expr? type, identifier? name, stmt* body)"""
    _fields = __match_args__ = ("type", "name", "body")
    _many = ("body",)
    type = name = None


class match_case(AST):
    """match_case(pattern pattern, expr? guard, stmt* body)"""
    _fields = __match_args__ = ("pattern", "guard", "body")
    _many = ("body",)
    guard = None


# ---------------------------------------------------------------- statements

class stmt(AST):
    """A statement."""
    _attributes = _PLACE
    end_lineno = end_col_offset = None


class FunctionDef(stmt):
    """FunctionDef(identifier name, arguments args, stmt* body, expr* decorator_list, expr? returns, string? type_comment, type_param* type_params)"""
    _fields = __match_args__ = (
        "name", "args", "body", "decorator_list", "returns", "type_comment", "type_params")
    _many = ("body", "decorator_list", "type_params")
    returns = type_comment = None


class AsyncFunctionDef(stmt):
    """AsyncFunctionDef(identifier name, arguments args, stmt* body, expr* decorator_list, expr? returns, string? type_comment, type_param* type_params)"""
    _fields = __match_args__ = (
        "name", "args", "body", "decorator_list", "returns", "type_comment", "type_params")
    _many = ("body", "decorator_list", "type_params")
    returns = type_comment = None


class ClassDef(stmt):
    """ClassDef(identifier name, expr* bases, keyword* keywords, stmt* body, expr* decorator_list, type_param* type_params)"""
    _fields = __match_args__ = ("name", "bases", "keywords", "body", "decorator_list", "type_params")
    _many = ("bases", "keywords", "body", "decorator_list", "type_params")


class Return(stmt):
    """Return(expr? value)"""
    _fields = __match_args__ = ("value",)
    value = None


class Delete(stmt):
    """Delete(expr* targets)"""
    _fields = __match_args__ = ("targets",)
    _many = ("targets",)


class Assign(stmt):
    """Assign(expr* targets, expr value, string? type_comment)"""
    _fields = __match_args__ = ("targets", "value", "type_comment")
    _many = ("targets",)
    type_comment = None


class TypeAlias(stmt):
    """TypeAlias(expr name, type_param* type_params, expr value)"""
    _fields = __match_args__ = ("name", "type_params", "value")
    _many = ("type_params",)


class AugAssign(stmt):
    """AugAssign(expr target, operator op, expr value)"""
    _fields = __match_args__ = ("target", "op", "value")


class AnnAssign(stmt):
    """AnnAssign(expr target, expr annotation, expr? value, int simple)"""
    _fields = __match_args__ = ("target", "annotation", "value", "simple")
    value = None


class For(stmt):
    """For(expr target, expr iter, stmt* body, stmt* orelse, string? type_comment)"""
    _fields = __match_args__ = ("target", "iter", "body", "orelse", "type_comment")
    _many = ("body", "orelse")
    type_comment = None


class AsyncFor(stmt):
    """AsyncFor(expr target, expr iter, stmt* body, stmt* orelse, string? type_comment)"""
    _fields = __match_args__ = ("target", "iter", "body", "orelse", "type_comment")
    _many = ("body", "orelse")
    type_comment = None


class While(stmt):
    """While(expr test, stmt* body, stmt* orelse)"""
    _fields = __match_args__ = ("test", "body", "orelse")
    _many = ("body", "orelse")


class If(stmt):
    """If(expr test, stmt* body, stmt* orelse)"""
    _fields = __match_args__ = ("test", "body", "orelse")
    _many = ("body", "orelse")


class With(stmt):
    """With(withitem* items, stmt* body, string? type_comment)"""
    _fields = __match_args__ = ("items", "body", "type_comment")
    _many = ("items", "body")
    type_comment = None


class AsyncWith(stmt):
    """AsyncWith(withitem* items, stmt* body, string? type_comment)"""
    _fields = __match_args__ = ("items", "body", "type_comment")
    _many = ("items", "body")
    type_comment = None


class Match(stmt):
    """Match(expr subject, match_case* cases)"""
    _fields = __match_args__ = ("subject", "cases")
    _many = ("cases",)


class Raise(stmt):
    """Raise(expr? exc, expr? cause)"""
    _fields = __match_args__ = ("exc", "cause")
    exc = cause = None


class Try(stmt):
    """Try(stmt* body, excepthandler* handlers, stmt* orelse, stmt* finalbody)"""
    _fields = __match_args__ = ("body", "handlers", "orelse", "finalbody")
    _many = ("body", "handlers", "orelse", "finalbody")


class TryStar(stmt):
    """TryStar(stmt* body, excepthandler* handlers, stmt* orelse, stmt* finalbody)"""
    _fields = __match_args__ = ("body", "handlers", "orelse", "finalbody")
    _many = ("body", "handlers", "orelse", "finalbody")


class Assert(stmt):
    """Assert(expr test, expr? msg)"""
    _fields = __match_args__ = ("test", "msg")
    msg = None


class Import(stmt):
    """Import(alias* names)"""
    _fields = __match_args__ = ("names",)
    _many = ("names",)


class ImportFrom(stmt):
    """ImportFrom(identifier? module, alias* names, int? level)"""
    _fields = __match_args__ = ("module", "names", "level")
    _many = ("names",)
    module = level = None


class Global(stmt):
    """Global(identifier* names)"""
    _fields = __match_args__ = ("names",)
    _many = ("names",)


class Nonlocal(stmt):
    """Nonlocal(identifier* names)"""
    _fields = __match_args__ = ("names",)
    _many = ("names",)


class Expr(stmt):
    """Expr(expr value)"""
    _fields = __match_args__ = ("value",)


class Pass(stmt):
    """Pass"""


class Break(stmt):
    """Break"""


class Continue(stmt):
    """Continue"""


# ---------------------------------------------------------------- patterns of match

class pattern(AST):
    """A pattern of a case."""
    _attributes = _PLACE


class MatchValue(pattern):
    """MatchValue(expr value)"""
    _fields = __match_args__ = ("value",)


class MatchSingleton(pattern):
    """MatchSingleton(constant value)"""
    _fields = __match_args__ = ("value",)


class MatchSequence(pattern):
    """MatchSequence(pattern* patterns)"""
    _fields = __match_args__ = ("patterns",)
    _many = ("patterns",)


class MatchMapping(pattern):
    """MatchMapping(expr* keys, pattern* patterns, identifier? rest)"""
    _fields = __match_args__ = ("keys", "patterns", "rest")
    _many = ("keys", "patterns")
    rest = None


class MatchClass(pattern):
    """MatchClass(expr cls, pattern* patterns, identifier* kwd_attrs, pattern* kwd_patterns)"""
    _fields = __match_args__ = ("cls", "patterns", "kwd_attrs", "kwd_patterns")
    _many = ("patterns", "kwd_attrs", "kwd_patterns")


class MatchStar(pattern):
    """MatchStar(identifier? name)"""
    _fields = __match_args__ = ("name",)
    name = None


class MatchAs(pattern):
    """MatchAs(pattern? pattern, identifier? name)"""
    _fields = __match_args__ = ("pattern", "name")
    pattern = name = None


class MatchOr(pattern):
    """MatchOr(pattern* patterns)"""
    _fields = __match_args__ = ("patterns",)
    _many = ("patterns",)


# ---------------------------------------------------------------- whole programs

class mod(AST):
    """mod = Module(stmt* body, type_ignore* type_ignores)
    | Interactive(stmt* body)
    | Expression(expr body)
    | FunctionType(expr* argtypes, expr returns)"""


class Module(mod):
    """Module(stmt* body, type_ignore* type_ignores)"""
    _fields = __match_args__ = ("body", "type_ignores")
    _many = ("body", "type_ignores")


class Interactive(mod):
    """Interactive(stmt* body)"""
    _fields = __match_args__ = ("body",)
    _many = ("body",)


class Expression(mod):
    """Expression(expr body)"""
    _fields = __match_args__ = ("body",)


class FunctionType(mod):
    """FunctionType(expr* argtypes, expr returns)"""
    _fields = __match_args__ = ("argtypes", "returns")
    _many = ("argtypes",)


class type_ignore(AST):
    """type_ignore = TypeIgnore(int lineno, string tag)"""


class TypeIgnore(type_ignore):
    """TypeIgnore(int lineno, string tag)"""
    _fields = __match_args__ = ("lineno", "tag")


class type_param(AST):
    """type_param = TypeVar(identifier name, expr? bound, expr? default_value)
           | ParamSpec(identifier name, expr? default_value)
           | TypeVarTuple(identifier name, expr? default_value)"""
    _attributes = _PLACE


class TypeVar(type_param):
    """TypeVar(identifier name, expr? bound, expr? default_value)"""
    _fields = __match_args__ = ("name", "bound", "default_value")
    bound = default_value = None


class ParamSpec(type_param):
    """ParamSpec(identifier name, expr? default_value)"""
    _fields = __match_args__ = ("name", "default_value")
    default_value = None


class TypeVarTuple(type_param):
    """TypeVarTuple(identifier name, expr? default_value)"""
    _fields = __match_args__ = ("name", "default_value")
    default_value = None


# ---------------------------------------------------------------- old names

class _Old(type):
    """The classes for constants before Python 3.8 are only names for some of
    the values of Constant."""

    def __instancecheck__(cls, x):
        return isinstance(x, Constant) and cls._takes(x.value)


def _make_constant(cls, *args, **kwargs):
    for name in ("n", "s"):
        if name in kwargs:
            kwargs["value"] = kwargs.pop(name)
    return Constant(*args, **kwargs)


class Num(Constant, metaclass=_Old):
    _fields = ("n",)
    __new__ = _make_constant
    _takes = staticmethod(lambda x: type(x) in (int, float, complex))


class Str(Constant, metaclass=_Old):
    _fields = ("s",)
    __new__ = _make_constant
    _takes = staticmethod(lambda x: isinstance(x, str))


class Bytes(Constant, metaclass=_Old):
    _fields = ("s",)
    __new__ = _make_constant
    _takes = staticmethod(lambda x: isinstance(x, bytes))


class NameConstant(Constant, metaclass=_Old):
    __new__ = _make_constant
    _takes = staticmethod(lambda x: x is None or isinstance(x, bool))


def _make_dots(cls, *args, **kwargs):
    return Constant(..., *args, **kwargs)


class Ellipsis(Constant, metaclass=_Old):
    _fields = ()
    __new__ = _make_dots
    _takes = staticmethod(lambda x: x is ...)


class slice(AST):
    """Deprecated AST node class."""


def _make_index(cls, value, **kwargs):
    return value


class Index(slice):
    """Deprecated AST node class. Use the index value directly instead."""
    __new__ = _make_index


# ---------------------------------------------------------------- reading

def parse(source, filename="<unknown>", mode="exec", *, type_comments=False,
          feature_version=None, optimize=-1):
    """The tree of a program or of an expression (mode "eval")."""
    from _parse import tree_of
    if mode not in ("exec", "eval", "single", "func_type"):
        raise ValueError("compile() mode must be 'exec', 'eval', 'single' or 'func_type'")
    if isinstance(source, AST):
        return source
    return tree_of(source, filename, mode, "compile() arg 1 must be a string, bytes or AST object")


def _malformed(node):
    text = "malformed node or string"
    line = getattr(node, "lineno", None)
    if line:
        text += " on line " + str(line)
    raise ValueError(text + ": " + repr(node))


def _number(node):
    if type(node) is not Constant or type(node.value) not in (int, float, complex):
        _malformed(node)
    return node.value


def _signed(node):
    if type(node) is UnaryOp:
        if type(node.op) is USub:
            return -_number(node.operand)
        if type(node.op) is UAdd:
            return +_number(node.operand)
    return _number(node)


def _literal(node):
    kind = type(node)
    if kind is Constant:
        return node.value
    if kind is List:
        return [_literal(x) for x in node.elts]
    if kind is Tuple:
        return tuple([_literal(x) for x in node.elts])
    if kind is Dict:
        if len(node.keys) != len(node.values):
            _malformed(node)
        return dict(zip([_literal(x) for x in node.keys], [_literal(x) for x in node.values]))
    if kind is Set:
        return set([_literal(x) for x in node.elts])
    if (kind is Call and type(node.func) is Name and node.func.id == "set"
            and node.args == node.keywords == []):
        return set()
    if kind is BinOp and type(node.op) in (Add, Sub):
        left = _signed(node.left)
        right = _number(node.right)
        if type(left) is not complex and type(right) is complex:
            return left + right if type(node.op) is Add else left - right
    return _signed(node)


def literal_eval(node_or_string):
    """The value of an expression made only of texts, bytes, numbers, tuples,
    lists, dicts, sets, True, False, None and ..."""
    node = node_or_string
    if isinstance(node, str):
        node = parse(node.lstrip(" \t"), mode="eval")
    if isinstance(node, Expression):
        node = node.body
    return _literal(node)


# ---------------------------------------------------------------- showing

def dump(node, annotate_fields=True, include_attributes=False, *, indent=None, show_empty=False):
    """A text with the nodes, to look at a tree."""
    if not isinstance(node, AST):
        raise TypeError("expected AST, got " + repr(type(node).__name__))
    if indent is not None and not isinstance(indent, str):
        indent = " " * indent
    return _dumped(node, annotate_fields, include_attributes, indent, show_empty, "\n")[0]


# Gives the text, and whether it is so simple that a node stays on one line.
def _dumped(x, names, places, indent, empty, line):
    inner = line
    if indent is not None:
        inner += indent
    if isinstance(x, list):
        if not x:
            return "[]", True
        parts = [_dumped(y, names, places, indent, empty, inner)[0] for y in x]
        if indent is None:
            return "[" + ", ".join(parts) + "]", False
        return "[" + inner + ("," + inner).join(parts) + "]", False
    if not isinstance(x, AST):
        return repr(x), True
    cls = type(x)
    parts = []
    waiting = []
    simple = True
    named = names
    for name in x._fields:
        try:
            value = getattr(x, name)
        except AttributeError:
            named = True
            continue
        if value is None and getattr(cls, name, ...) is None:
            named = True
            continue
        if not empty and value == [] and name in cls._many:
            if not named:
                waiting.append("[]")
            continue
        if not named:
            parts += waiting
            waiting = []
        text, is_simple = _dumped(value, names, places, indent, empty, inner)
        simple = simple and is_simple
        parts.append(name + "=" + text if named else text)
    if places:
        for name in x._attributes:
            try:
                value = getattr(x, name)
            except AttributeError:
                continue
            if value is None and getattr(cls, name, ...) is None:
                continue
            text, is_simple = _dumped(value, names, places, indent, empty, inner)
            simple = simple and is_simple
            parts.append(name + "=" + text)
    if simple and len(parts) <= 3 or indent is None:
        return cls.__name__ + "(" + ", ".join(parts) + ")", not parts
    return cls.__name__ + "(" + inner + ("," + inner).join(parts) + ")", False


# ---------------------------------------------------------------- going through a tree

def iter_fields(node):
    """Pairs with the name and the value of each field that is there."""
    for name in node._fields:
        try:
            yield name, getattr(node, name)
        except AttributeError:
            pass


def iter_child_nodes(node):
    """The nodes right below this one."""
    for name, value in iter_fields(node):
        if isinstance(value, AST):
            yield value
        elif isinstance(value, list):
            for x in value:
                if isinstance(x, AST):
                    yield x


def walk(node):
    """This node and all below it, those of one level after the other."""
    turn = [node]
    for x in turn:
        turn += iter_child_nodes(x)
        yield x


class NodeVisitor:
    """Goes through a tree: visit_BinOp and so on get the nodes of a kind,
    generic_visit all others."""

    def visit(self, node):
        return getattr(self, "visit_" + type(node).__name__, self.generic_visit)(node)

    def generic_visit(self, node):
        for name, value in iter_fields(node):
            if isinstance(value, list):
                for x in value:
                    if isinstance(x, AST):
                        self.visit(x)
            elif isinstance(value, AST):
                self.visit(value)

    def visit_Constant(self, node):
        value = node.value
        if value is None or isinstance(value, bool):
            name = "visit_NameConstant"
        elif isinstance(value, (int, float, complex)):
            name = "visit_Num"
        elif isinstance(value, str):
            name = "visit_Str"
        elif isinstance(value, bytes):
            name = "visit_Bytes"
        else:
            name = "visit_Ellipsis"
        return getattr(self, name, self.generic_visit)(node)


class NodeTransformer(NodeVisitor):
    """A NodeVisitor whose methods give the node that takes the place of the
    one they got, or None to take it out."""

    def generic_visit(self, node):
        for name, value in iter_fields(node):
            if isinstance(value, list):
                new = []
                for x in value:
                    if isinstance(x, AST):
                        x = self.visit(x)
                        if x is None:
                            continue
                        if not isinstance(x, AST):
                            new.extend(x)
                            continue
                    new.append(x)
                value[:] = new
            elif isinstance(value, AST):
                new = self.visit(value)
                if new is None:
                    delattr(node, name)
                else:
                    setattr(node, name, new)
        return node


# ---------------------------------------------------------------- places

def copy_location(new_node, old_node):
    """Gives a node the place of another one."""
    for name in _PLACE:
        if name in old_node._attributes and name in new_node._attributes:
            value = getattr(old_node, name, None)
            if value is not None or hasattr(old_node, name) and name.startswith("end_"):
                setattr(new_node, name, value)
    return new_node


def fix_missing_locations(node):
    """Gives all nodes that have no place the one of the node around them."""
    _fix(node, 1, 0, 1, 0)
    return node


def _fix(node, line, col, end_line, end_col):
    if "lineno" in node._attributes:
        if hasattr(node, "lineno"):
            line = node.lineno
        else:
            node.lineno = line
    if "end_lineno" in node._attributes:
        if getattr(node, "end_lineno", None) is None:
            node.end_lineno = end_line
        else:
            end_line = node.end_lineno
    if "col_offset" in node._attributes:
        if hasattr(node, "col_offset"):
            col = node.col_offset
        else:
            node.col_offset = col
    if "end_col_offset" in node._attributes:
        if getattr(node, "end_col_offset", None) is None:
            node.end_col_offset = end_col
        else:
            end_col = node.end_col_offset
    for x in iter_child_nodes(node):
        _fix(x, line, col, end_line, end_col)


def increment_lineno(node, n=1):
    """Moves a tree by n lines."""
    for x in walk(node):
        if isinstance(x, TypeIgnore):
            x.lineno = getattr(x, "lineno", 0) + n
            continue
        if "lineno" in x._attributes:
            x.lineno = getattr(x, "lineno", 0) + n
        if "end_lineno" in x._attributes and getattr(x, "end_lineno", 0) is not None:
            x.end_lineno = getattr(x, "end_lineno", 0) + n
    return node


def get_docstring(node, clean=True):
    """The text at the start of a function, a class or a module, or None."""
    if not isinstance(node, (AsyncFunctionDef, FunctionDef, ClassDef, Module)):
        raise TypeError(repr(type(node).__name__) + " can't have docstrings")
    if not (node.body and isinstance(node.body[0], Expr)):
        return None
    x = node.body[0].value
    if not (isinstance(x, Constant) and isinstance(x.value, str)):
        return None
    if clean:
        from inspect import cleandoc
        return cleandoc(x.value)
    return x.value


def _lines_of(source):
    lines = []
    line = ""
    for part in source.splitlines(True):
        line += part
        # Only these end a line for Python, not \\f and the others.
        if part.endswith(("\n", "\r")):
            lines.append(line)
            line = ""
    if line:
        lines.append(line)
    return lines


def get_source_segment(source, node, *, padded=False):
    """The part of the text that a node was made from, or None."""
    try:
        if node.end_lineno is None or node.end_col_offset is None:
            return None
        first = node.lineno - 1
        last = node.end_lineno - 1
        col = node.col_offset
        end = node.end_col_offset
    except AttributeError:
        return None
    lines = _lines_of(source)[first:last + 1]
    if first == last:
        return lines[0].encode()[col:end].decode()
    before = ""
    if padded:
        for c in lines[0].encode()[:col].decode():
            before += c if c in "\f\t" else " "
    lines[0] = before + lines[0].encode()[col:].decode()
    lines[-1] = lines[-1].encode()[:end].decode()
    return "".join(lines)


def unparse(ast_obj):
    """A text that gives the same tree."""
    from _unparse import text_of
    return text_of(ast_obj)
