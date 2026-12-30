"""eval and compile for texts that a program makes or gets while it runs: the
tree of an expression (_parse.py) becomes functions, one for each node, that
call each other. Statements other than expressions are not there yet.

As in Python, such a text can do all that the program can: give eval only
texts whose maker is trusted, and read data with ast.literal_eval."""

import builtins
import sys
import _evaluated
from _parse import expression, path_of, text_of, tree_of
from ast import (
    AST, Add, And, Attribute, Await, BinOp, BitAnd, BitOr, BitXor, BoolOp,
    Call, Compare, Constant, Dict, DictComp, Div, Eq, Expression, FloorDiv,
    FormattedValue, GeneratorExp, Gt, GtE, IfExp, In, Invert, Is, IsNot,
    JoinedStr, LShift, Lambda, List, ListComp, Lt, LtE, MatMult, Mod, Module,
    Mult, Name, NamedExpr, Not, NotEq, NotIn, Pow, RShift, Set, SetComp,
    Slice, Starred, Sub, Subscript, Tuple, UAdd, USub, UnaryOp, Yield,
    YieldFrom, iter_child_nodes,
)

_LOST = object()


class code:
    """What compile gives. `runs` are the functions for its expressions."""

    __module__ = "builtins"
    co_name = co_qualname = "<module>"
    co_argcount = co_posonlyargcount = co_kwonlyargcount = co_flags = 0
    co_firstlineno = 1
    co_freevars = co_cellvars = ()
    co_code = b""

    def __init__(self, tree, filename):
        self.co_filename = filename
        self._names = []
        self._variables = []
        self._constants = []
        self._shape = ("<module>", "<module>", (), 0, 0, 0, 0, 1, filename)
        if isinstance(tree, Expression):
            self._kind = "eval"
            trees = [tree.body]
        else:
            self._kind = "exec" if isinstance(tree, Module) else "single"
            trees = [x.value for x in tree.body]
        lines = {getattr(x, "end_lineno", 1) for x in trees}
        lines.add(1)
        # With one line, nobody has to find out in which one a mistake is.
        self._has_lines = len(lines) > 1
        scope = _Scope(0, None, self)
        self._runs = [_make(x, scope) for x in trees]

    @property
    def co_names(self):
        return tuple(self._names)

    @property
    def co_varnames(self):
        return tuple(self._variables)

    @property
    def co_nlocals(self):
        return len(self._variables)

    @property
    def co_consts(self):
        return tuple(self._constants)

    def __repr__(self):
        return "<code object <module> at 0x%x, file \"%s\", line 1>" % (id(self), self.co_filename)


class _Scope:
    """What names mean while the functions are made. kind: 0 for the
    expression itself, 1 for a lambda, 2 for a generator, and 3 for the other
    comprehensions, which are a part of what is around them. own: its
    variables, asked: those that := made in it, node: the comprehension."""

    __slots__ = ("kind", "up", "code", "own", "asked", "full", "node")

    def __init__(self, kind, up, code, full="", node=None):
        self.kind = kind
        self.node = node
        self.up = up
        self.code = code
        self.own = {}
        self.asked = {}
        self.full = full


class _Env:
    """The variables of a part that runs. frame: the one of the expression,
    lambda or generator that it is in, with the line of a mistake."""

    __slots__ = ("vars", "up", "names", "here", "known", "frame", "line", "error")

    def __init__(self, up, is_part):
        self.vars = {}
        self.up = up
        self.names = up.names
        self.here = up.here
        self.known = up.known
        self.frame = up.frame if is_part else self
        self.line = 1
        self.error = None


class _Top:
    __slots__ = ("vars", "up", "names", "here", "known", "frame", "line", "error")

    def __init__(self, here, names, known):
        self.vars = None
        self.up = None
        self.names = names
        self.here = here
        self.known = known
        self.frame = self
        self.line = 1
        self.error = None


def _wrong(node, scope, text):
    raise SyntaxError(text, (
        scope.code.co_filename, getattr(node, "lineno", 1), getattr(node, "col_offset", 0) + 1, None,
        getattr(node, "end_lineno", 1), getattr(node, "end_col_offset", 0) + 1))


def _make(node, scope):
    """The function that gives the value of a node."""
    maker = _MAKERS.get(type(node))
    if maker is None:
        raise TypeError("expected some sort of expr, but got " + repr(node))
    run = maker(node, scope)
    if scope.code._has_lines and maker is not _constant:
        return _with_line(run, node)
    return run


def _with_line(run, node):
    line = getattr(node, "lineno", 1)
    if type(node) is Attribute:
        line = getattr(node, "end_lineno", line)
    elif type(node) is Call and type(node.func) is Attribute:
        line = getattr(node.func, "end_lineno", line)

    def lined(env):
        try:
            return run(env)
        except BaseException as e:
            # The innermost part that has failed says it.
            frame = env.frame
            if frame.error is not e:
                frame.error = e
                frame.line = line
            raise
    return lined


# ---------------------------------------------------------------- names

def _constant(node, scope):
    value = node.value
    known = scope.code._constants
    for x in known:
        if type(x) is type(value) and x == value:
            break
    else:
        known.append(value)
    return lambda env: value


def _find(scope, name):
    """How many scopes away a variable is. Without one: -1 when the
    expression itself looks for the name, -2 when a function does."""
    far = 0
    in_function = False
    while scope.up is not None:
        if name in scope.own:
            return far
        if scope.kind < 3:
            in_function = True
        scope = scope.up
        far += 1
    return -2 if in_function or name in scope.asked else -1


def _is_near(scope, far):
    # Whether a variable belongs to the function that asks for it.
    while far > 0:
        if scope.kind < 3:
            return False
        scope = scope.up
        far -= 1
    return True


def _note_name(name, scope):
    while scope.kind == 3:
        scope = scope.up
    if scope.kind == 0 and name not in scope.code._names:
        scope.code._names.append(name)


def _no_name(name):
    raise NameError("name " + repr(name) + " is not defined", name=name)


def _no_value(name, is_near):
    if is_near:
        raise UnboundLocalError(
            "cannot access local variable " + repr(name) + " where it is not associated with a value")
    raise NameError(
        "cannot access free variable " + repr(name)
        + " where it is not associated with a value in enclosing scope", name=name)


def _known_name(env, name):
    # A name of the file or a built-in one.
    x = dict.get(env.here, name, _LOST)
    if x is not _LOST:
        return x
    known = env.known
    if type(known) is dict:
        x = known.get(name, _LOST)
        if x is not _LOST:
            return x
        _no_name(name)
    try:
        return known[name]
    except KeyError:
        pass
    _no_name(name)


def _name(node, scope):
    name = node.id
    if name == "__debug__":
        return lambda env: True
    far = _find(scope, name)
    if far == -1:
        _note_name(name, scope)

        def run(env):
            names = env.names
            if type(names) is dict:
                x = names.get(name, _LOST)
                if x is not _LOST:
                    return x
            else:
                try:
                    return names[name]
                except KeyError:
                    pass
            return _known_name(env, name)
        return run
    if far == -2:
        _note_name(name, scope)
        return lambda env: _known_name(env, name)
    is_near = _is_near(scope, far)
    if far == 0:
        def run(env):
            x = env.vars.get(name, _LOST)
            if x is _LOST:
                _no_value(name, is_near)
            return x
        return run

    def run_far(env):
        for i in range(far):
            env = env.up
        x = env.vars.get(name, _LOST)
        if x is _LOST:
            _no_value(name, is_near)
        return x
    return run_far


def _named(node, scope):
    name = node.target.id
    # Its variable belongs to the function around all comprehensions.
    owner = scope
    far = 0
    while owner.kind > 1:
        if name in owner.own:
            _wrong(node.target, scope, "assignment expression cannot rebind comprehension iteration variable " + repr(name))
        owner.asked[name] = True
        owner = owner.up
        far += 1
    if name == "__debug__":
        _wrong(node.target, scope, "cannot assign to __debug__")
    value = _make(node.value, scope)
    if owner.kind == 0:
        _note_name(name, scope)
        if far > 0:
            owner.asked[name] = True

            def run(env):
                x = env.here[name] = value(env)
                return x
            return run

        def run_here(env):
            x = env.names[name] = value(env)
            return x
        return run_here

    def run_far(env):
        x = value(env)
        for i in range(far):
            env = env.up
        env.vars[name] = x
        return x
    return run_far


def _targets_of(node, found):
    # The variables of `for a, (b, *c) in …`.
    kind = type(node)
    if kind is Name:
        found.append(node)
    elif kind is Tuple or kind is List:
        for x in node.elts:
            _targets_of(x, found)
    elif kind is Starred:
        _targets_of(node.value, found)


def _store(node, scope):
    """A function that gives a target a value."""
    kind = type(node)
    if kind is Name:
        name = node.id

        def store(env, x):
            env.vars[name] = x
        return store
    if kind is Attribute:
        if node.attr == "__debug__":
            _wrong(node, scope, "cannot assign to __debug__")
        o = _make(node.value, scope)
        _note_name(node.attr, scope)
        attr = node.attr
        return lambda env, x: setattr(o(env), attr, x)
    if kind is Subscript:
        o = _make(node.value, scope)
        key = _make(node.slice, scope)

        def store_item(env, x):
            o(env)[key(env)] = x
        return store_item
    many = len(node.elts)
    star = -1
    for i in range(many):
        if type(node.elts[i]) is Starred:
            if star >= 0:
                _wrong(node, scope, "multiple starred expressions in assignment")
            star = i
    stores = [_store(x.value if type(x) is Starred else x, scope) for x in node.elts]

    def store_all(env, x):
        items = _unpacked(x, many, star)
        for i in range(many):
            stores[i](env, items[i])
    return store_all


def _unpacked(x, many, star):
    if star < 0:
        if many == 2:
            a, b = x
            return a, b
        if many == 1:
            a, = x
            return a,
        if many == 0:
            [] = x
            return ()
        a, b, *more = _checked(x, many)
        return [a, b] + more
    first, *items = _checked([None, *x], 0)
    if len(items) < many - 1:
        raise ValueError(
            "not enough values to unpack (expected at least " + str(many - 1) + ", got " + str(len(items)) + ")")
    end = len(items) - (many - 1 - star)
    return items[:star] + [items[star:end]] + items[end:]


def _checked(x, many):
    if many == 0:
        return x
    try:
        items = iter(x)
    except TypeError:
        raise TypeError("cannot unpack non-iterable " + type(x).__name__ + " object") from None
    found = []
    for y in items:
        if len(found) == many:
            raise ValueError("too many values to unpack (expected " + str(many) + ")")
        found.append(y)
    if len(found) < many:
        raise ValueError(
            "not enough values to unpack (expected " + str(many) + ", got " + str(len(found)) + ")")
    return found


# ---------------------------------------------------------------- operators

def _binary(node, scope):
    a = _make(node.left, scope)
    b = _make(node.right, scope)
    op = type(node.op)
    if op is Add:
        return lambda env: a(env) + b(env)
    if op is Sub:
        return lambda env: a(env) - b(env)
    if op is Mult:
        return lambda env: a(env) * b(env)
    if op is Div:
        return lambda env: a(env) / b(env)
    do = _BINARY[op]
    return lambda env: do(a(env), b(env))


_BINARY = {
    Mod: lambda a, b: a % b, Pow: lambda a, b: a ** b, FloorDiv: lambda a, b: a // b,
    LShift: lambda a, b: a << b, RShift: lambda a, b: a >> b, BitOr: lambda a, b: a | b,
    BitXor: lambda a, b: a ^ b, BitAnd: lambda a, b: a & b, MatMult: lambda a, b: a @ b,
}


def _unary(node, scope):
    a = _make(node.operand, scope)
    op = type(node.op)
    if op is USub:
        return lambda env: -a(env)
    if op is Not:
        return lambda env: not a(env)
    if op is UAdd:
        return lambda env: +a(env)
    return lambda env: ~a(env)


_COMPARE = {
    Eq: lambda a, b: a == b, NotEq: lambda a, b: a != b, Lt: lambda a, b: a < b,
    LtE: lambda a, b: a <= b, Gt: lambda a, b: a > b, GtE: lambda a, b: a >= b,
    Is: lambda a, b: a is b, IsNot: lambda a, b: a is not b, In: lambda a, b: a in b,
    NotIn: lambda a, b: a not in b,
}


def _compare(node, scope):
    first = _make(node.left, scope)
    steps = []
    for i in range(len(node.ops)):
        steps.append((_COMPARE[type(node.ops[i])], _make(node.comparators[i], scope)))
    if len(steps) == 1:
        do, second = steps[0]
        return lambda env: do(first(env), second(env))
    last = steps.pop()

    def run(env):
        a = first(env)
        for do, second in steps:
            b = second(env)
            x = do(a, b)
            if not x:
                return x
            a = b
        return last[0](a, last[1](env))
    return run


def _logic(node, scope):
    parts = [_make(x, scope) for x in node.values]
    last = parts.pop()
    if type(node.op) is And:
        def run(env):
            for part in parts:
                x = part(env)
                if not x:
                    return x
            return last(env)
        return run

    def run_or(env):
        for part in parts:
            x = part(env)
            if x:
                return x
        return last(env)
    return run_or


def _choice(node, scope):
    test = _make(node.test, scope)
    a = _make(node.body, scope)
    b = _make(node.orelse, scope)
    return lambda env: a(env) if test(env) else b(env)


# ---------------------------------------------------------------- things with parts

def _items(nodes, scope):
    """A function that gives a list of the values."""
    stars = [type(x) is Starred for x in nodes]
    runs = [_make(x.value if type(x) is Starred else x, scope) for x in nodes]
    if True not in stars:
        return lambda env: [run(env) for run in runs]

    def run(env):
        out = []
        for i in range(len(runs)):
            if stars[i]:
                out += [*runs[i](env)]
            else:
                out.append(runs[i](env))
        return out
    return run


def _list(node, scope):
    return _items(node.elts, scope)


def _tuple(node, scope):
    items = _items(node.elts, scope)
    return lambda env: tuple(items(env))


def _set(node, scope):
    items = _items(node.elts, scope)
    return lambda env: set(items(env))


def _dict(node, scope):
    pairs = []
    for i in range(len(node.keys)):
        key = node.keys[i]
        if key is not None:
            key = _make(key, scope)
        pairs.append((key, _make(node.values[i], scope)))

    def run(env):
        out = {}
        for key, value in pairs:
            if key is None:
                out.update({**value(env)})
            else:
                k = key(env)
                out[k] = value(env)
        return out
    return run


def _slice(node, scope):
    a, b, c = [None if x is None else _make(x, scope) for x in (node.lower, node.upper, node.step)]
    return lambda env: slice(
        None if a is None else a(env), None if b is None else b(env), None if c is None else c(env))


def _item(node, scope):
    o = _make(node.value, scope)
    key = _make(node.slice, scope)
    return lambda env: o(env)[key(env)]


def _attribute(node, scope):
    o = _make(node.value, scope)
    name = node.attr
    _note_name(name, scope)
    return lambda env: getattr(o(env), name)


def _joined(node, scope):
    parts = [_make(x, scope) for x in node.values]
    return lambda env: "".join([part(env) for part in parts])


def _formatted(node, scope):
    value = _make(node.value, scope)
    how = node.conversion
    spec = None if node.format_spec is None else _make(node.format_spec, scope)

    def run(env):
        x = value(env)
        if how == 114:
            x = repr(x)
        elif how == 115:
            x = str(x)
        elif how == 97:
            x = ascii(x)
        return format(x, "" if spec is None else spec(env))
    return run


# ---------------------------------------------------------------- calls

def _call(node, scope):
    f = _make(node.func, scope)
    args = node.args
    if not node.keywords and not any([type(x) is Starred for x in args]):
        runs = [_make(x, scope) for x in args]
        if type(node.func) is Name and node.func.id in _ASK_HERE:
            return lambda env: _call_here(env, f(env), [run(env) for run in runs], {})
        if len(runs) == 0:
            return lambda env: f(env)()
        if len(runs) == 1:
            a = runs[0]
            return lambda env: f(env)(a(env))
        if len(runs) == 2:
            a, b = runs
            return lambda env: f(env)(a(env), b(env))
        return lambda env: f(env)(*[run(env) for run in runs])
    values = None
    if len(args) == 1 and type(args[0]) is Starred:
        values = _make(args[0].value, scope)
    else:
        items = _items(args, scope)
    seen = {}
    named = []
    for x in node.keywords:
        if x.arg is not None:
            if x.arg == "__debug__":
                _wrong(x, scope, "cannot assign to __debug__")
            if x.arg in seen:
                _wrong(x, scope, "keyword argument repeated: " + x.arg)
            seen[x.arg] = True
        named.append((x.arg, _make(x.value, scope)))

    def run(env):
        function = f(env)
        if values is None:
            given = items(env)
        else:
            given = values(env)
            if not hasattr(type(given), "__iter__") and not hasattr(type(given), "__getitem__"):
                raise TypeError(
                    _shown(function) + " argument after * must be an iterable, not " + type(given).__name__)
        more = {}
        for name, value in named:
            x = value(env)
            if name is not None:
                if name in more:
                    _twice(function, name)
                more[name] = x
                continue
            if not hasattr(x, "keys"):
                raise TypeError(
                    _shown(function) + " argument after ** must be a mapping, not " + type(x).__name__)
            for key in x.keys():
                if key in more:
                    _twice(function, key)
                more[key] = x[key]
        if type(node.func) is Name and node.func.id in _ASK_HERE:
            return _call_here(env, function, [*given], more)
        return function(*given, **more)
    return run


def _shown(f):
    name = getattr(f, "__qualname__", None)
    if name is None:
        return str(f)
    module = getattr(f, "__module__", None)
    if module is not None and module != "builtins":
        return str(module) + "." + name + "()"
    return name + "()"


def _twice(f, name):
    raise TypeError(_shown(f) + " got multiple values for keyword argument '" + str(name) + "'")


# ---------------------------------------------------------------- functions

def _assigned(node, found):
    # The variables that := makes in a lambda.
    if type(node) is NamedExpr:
        found[node.target.id] = True
    if type(node) is not Lambda:
        for x in iter_child_nodes(node):
            _assigned(x, found)


def _lambda(node, scope):
    args = node.args
    plain = args.posonlyargs + args.args
    all = plain + args.kwonlyargs
    flags = 0
    if args.vararg is not None:
        flags += 1
        all = all + [args.vararg]
    if args.kwarg is not None:
        flags += 2
        all = all + [args.kwarg]
    values = [_make(x, scope) for x in args.defaults]
    named = []
    for i in range(len(args.kwonlyargs)):
        if args.kw_defaults[i] is not None:
            named.append((args.kwonlyargs[i].arg, _make(args.kw_defaults[i], scope)))
    around = scope
    while around.kind == 3:
        around = around.up
    full = around.full + "<lambda>"
    inner = _Scope(1, scope, scope.code, full + ".<locals>.")
    for x in all:
        if x.arg == "__debug__":
            _wrong(x, scope, "cannot assign to __debug__")
        if x.arg in inner.own:
            _wrong(x, scope, "duplicate argument " + repr(x.arg) + " in function definition")
        inner.own[x.arg] = True
    _assigned(node.body, inner.own)
    if type(node.body) in (Yield, YieldFrom):
        raise NotImplementedError("Osumium has no yield in expressions for eval yet")
    body = _make(node.body, inner)
    names = tuple([x.arg for x in all])
    shape = (
        "<lambda>", full, names, len(args.posonlyargs), len(plain), len(args.kwonlyargs), flags,
        getattr(node, "lineno", 1), scope.code.co_filename)

    def run(env):
        def call(given):
            inside = _Env(env, False)
            inside.vars = dict(zip(names, given))
            try:
                return body(inside)
            except BaseException as e:
                _note(e, inside, shape, names)
                raise
        return _evaluated.function(
            call, shape, tuple([x(env) for x in values]), {name: x(env) for name, x in named}, env.here)
    return run


def _note(e, env, shape, names):
    """Gives the traceback a step for the expression."""
    line = env.line if env.error is e else shape[7]
    is_usual = type(env.known) is dict and "print" in env.known
    _evaluated.add(e, shape, line, env.here, names, 1 if is_usual else 0)


def _comprehension(node, scope):
    kind = type(node)
    is_generator = kind is GeneratorExp
    first = _make_iter(node.generators[0], scope)
    inner = _Scope(2 if is_generator else 3, scope, scope.code, "", node)
    if is_generator:
        around = scope
        while around.kind == 3:
            around = around.up
        inner.full = around.full + "<genexpr>.<locals>."
    clauses = []
    for i in range(len(node.generators)):
        x = node.generators[i]
        if x.is_async:
            if is_generator:
                raise NotImplementedError("async for is not supported by Osumium yet")
            _wrong(node, scope, "asynchronous comprehension outside of an asynchronous function")
        items = None if i == 0 else _make_iter(x, inner)
        targets = []
        _targets_of(x.target, targets)
        for y in targets:
            if y.id == "__debug__":
                _wrong(y, scope, "cannot assign to __debug__")
            if y.id in inner.asked:
                _wrong(y, scope, "comprehension inner loop cannot rebind assignment expression target " + repr(y.id))
            inner.own[y.id] = True
            if inner.kind == 3 and scope.kind == 0 and y.id not in scope.code._variables:
                scope.code._variables.append(y.id)
        store = _store(x.target, inner)
        clauses.append((store, items, [_make(y, inner) for y in x.ifs]))
    if kind is DictComp:
        key = _make(node.key, inner)
        value = _make(node.value, inner)

        def run_dict(env):
            out = {}

            def give(env):
                k = key(env)
                out[k] = value(env)
            _each(_Env(env, True), clauses, 0, first(env), give)
            return out
        return run_dict
    item = _make(node.elt, inner)
    if is_generator:
        shape = (
            "<genexpr>", inner.full[:-10], (".0",), 0, 1, 0, 0, getattr(node, "lineno", 1),
            scope.code.co_filename)

        def run(env):
            x = _generated(_Env(env, False), clauses, iter(first(env)), item, shape)
            return _evaluated.generator(x, shape, env.here)
        return run

    def run_list(env):
        out = []
        _each(_Env(env, True), clauses, 0, first(env), lambda env: out.append(item(env)))
        return out
    if kind is SetComp:
        return lambda env: set(run_list(env))
    return run_list


def _make_iter(x, scope):
    _no_assignment(x.iter, scope)
    return _make(x.iter, scope)


def _no_assignment(node, scope):
    # Not in the part of a comprehension that says what it goes through.
    if type(node) is NamedExpr:
        _wrong(node, scope, "assignment expression cannot be used in a comprehension iterable expression")
    if type(node) is not Lambda:
        for x in iter_child_nodes(node):
            _no_assignment(x, scope)


def _each(env, clauses, i, items, give):
    store, _, tests = clauses[i]
    i += 1
    for x in items:
        store(env, x)
        for test in tests:
            if not test(env):
                break
        else:
            if i == len(clauses):
                give(env)
            else:
                _each(env, clauses, i, clauses[i][1](env), give)


def _generated(env, clauses, items, item, shape):
    try:
        yield from _each_later(env, clauses, 0, items, item)
    except BaseException as e:
        _note(e, env, shape, None)
        raise


def _each_later(env, clauses, i, items, item):
    store, _, tests = clauses[i]
    i += 1
    for x in items:
        store(env, x)
        for test in tests:
            if not test(env):
                break
        else:
            if i == len(clauses):
                yield item(env)
            else:
                yield from _each_later(env, clauses, i, clauses[i][1](env), item)


def _yield(node, scope):
    what = "'yield from'" if type(node) is YieldFrom else "'yield'"
    if scope.kind > 1:
        kinds = {
            GeneratorExp: "generator expression", ListComp: "list comprehension",
            SetComp: "set comprehension", DictComp: "dict comprehension"}
        _wrong(node, scope, "'yield' inside " + kinds[type(scope.node)])
    if scope.kind == 0:
        _wrong(node, scope, what + " outside function")
    raise NotImplementedError("Osumium has no yield in expressions for eval yet")


def _await(node, scope):
    if scope.kind == 3:
        _wrong(scope.node, scope, "asynchronous comprehension outside of an asynchronous function")
    if scope.kind == 2:
        raise NotImplementedError("await is not supported by Osumium yet")
    if scope.kind == 0:
        _wrong(node, scope, "'await' outside function")
    _wrong(node, scope, "'await' outside async function")


def _starred(node, scope):
    _wrong(node, scope, "can't use starred expression here")


_MAKERS = {
    Constant: _constant, Name: _name, NamedExpr: _named, BinOp: _binary, UnaryOp: _unary,
    Compare: _compare, BoolOp: _logic, IfExp: _choice, List: _list, Tuple: _tuple, Set: _set,
    Dict: _dict, Slice: _slice, Subscript: _item, Attribute: _attribute, JoinedStr: _joined,
    FormattedValue: _formatted, Call: _call, Lambda: _lambda, ListComp: _comprehension,
    SetComp: _comprehension, DictComp: _comprehension, GeneratorExp: _comprehension,
    Yield: _yield, YieldFrom: _yield, Await: _await, Starred: _starred,
}


# ---------------------------------------------------------------- built-in names

# These need to know where they are called.
_ASK_HERE = ("globals", "locals", "vars", "dir", "eval", "exec")


def _only_called(name):
    def f(*args, **kwargs):
        raise NotImplementedError(name + "() has to be called by its name in Osumium")
    f.__name__ = f.__qualname__ = name
    return f


def _import(name, globals=None, locals=None, fromlist=(), level=0):
    # A program is read before it runs, with all that it imports.
    if name not in sys.modules:
        raise NotImplementedError("Osumium takes in only the modules that the program itself imports, not " + repr(name))
    return sys.modules[name if fromlist else name.split(".")[0]]


_globals = _only_called("globals")
_locals = _only_called("locals")
_KNOWN = {}


def _all_known():
    if not _KNOWN:
        _KNOWN.update(vars(builtins))
        _KNOWN["globals"] = _globals
        _KNOWN["locals"] = _locals
        _KNOWN["eval"] = eval_here
        _KNOWN["exec"] = exec_here
        _KNOWN["compile"] = compile
        _KNOWN["__import__"] = _import
    return _KNOWN


def _variables(env):
    if env.up is None:
        return env.names
    found = {}
    while True:
        for name in env.vars:
            found.setdefault(name, env.vars[name])
        if env.frame is env:
            return found
        env = env.up
        if env.up is None:
            return {**env.names, **found}


def _call_here(env, f, args, named):
    if f is eval_here:
        return eval_in(env.here, _variables(env), *args, **named)
    if f is exec_here:
        return exec_in(env.here, _variables(env), *args, **named)
    if not args and not named:
        if f is _globals:
            return env.here
        if f is _locals or f is vars:
            return _variables(env)
        if f is dir:
            return sorted(_variables(env))
    return f(*args, **named)


# ---------------------------------------------------------------- running

_KEPT = {}


def _code_of(text, mode):
    """The code for a text, from memory if it was there before."""
    key = (mode, text)
    made = _KEPT.get(key)
    if made is None:
        if mode == "eval":
            tree = expression(text, "<string>")
        else:
            tree = tree_of(text, "<string>", mode, "")
        made = code(tree, "<string>")
        if len(_KEPT) >= 500:
            _KEPT.clear()
        _KEPT[key] = made
    return made


def _is_mapping(x):
    return hasattr(type(x), "__getitem__")


def _run(program, here, names):
    known = dict.get(here, "__builtins__", _LOST)
    if known is _LOST:
        known = _all_known()
        # The variables of a file of the program are left as they are.
        if "__spec__" not in here:
            here["__builtins__"] = known
    elif type(known) is type(builtins):
        known = vars(known)
    env = _Top(here, names, known)
    try:
        if program._kind == "eval":
            return program._runs[0](env)
        for run in program._runs:
            x = run(env)
            if program._kind == "single" and x is not None:
                print(repr(x))
        return None
    except BaseException as e:
        shown = None
        if isinstance(e, NameError) and names is not here and isinstance(names, dict):
            shown = tuple([x for x in names if isinstance(x, str)])
        _note(e, env, program._shape, shown)
        raise


def _given(what, args, named, most):
    # The arguments of eval and exec: the text, the globals and the locals.
    if not args:
        raise TypeError(what + "() takes at least 1 positional argument (0 given)")
    count = len(args) + len(named)
    if count > most:
        raise TypeError(what + "() takes at most " + str(most) + " arguments (" + str(count) + " given)")
    found = [*args, None, None][:3]
    for name in named:
        if name not in ("globals", "locals"):
            raise TypeError(what + "() got an unexpected keyword argument " + repr(name))
        i = 1 if name == "globals" else 2
        if len(args) > i:
            raise TypeError(
                "argument for " + what + "() given by name (" + repr(name) + ") and position (" + str(i + 1) + ")")
        found[i] = named[name]
    return found


def _places(what, here, names, given_here, given_names):
    if given_names is not None and not _is_mapping(given_names):
        raise TypeError(
            "locals must be a mapping" if what == "eval"
            else "locals must be a mapping or None, not " + type(given_names).__name__)
    if given_here is None:
        return here, names if given_names is None else given_names
    if not isinstance(given_here, dict):
        if what == "exec":
            raise TypeError("exec() globals must be a dict, not " + type(given_here).__name__)
        if _is_mapping(given_here):
            raise TypeError("globals must be a real dict; try eval(expr, {}, mapping)")
        raise TypeError("globals must be a dict")
    return given_here, given_here if given_names is None else given_names


def eval_in(here, names, /, *args, **named):
    """eval, called where `here` are the variables of the file and `names`
    those of the function."""
    source, given_here, given_names = _given("eval", args, named, 3)
    here, names = _places("eval", here, names, given_here, given_names)
    if isinstance(source, code):
        return _run(source, here, names)
    text = text_of(source, "<string>", "eval() arg 1 must be a string, bytes or code object")
    return _run(_code_of(text.lstrip(" \t"), "eval"), here, names)


def exec_in(here, names, /, *args, **named):
    """The same for exec, as far as it is there."""
    source, given_here, given_names = _given("exec", args, named, 3)
    here, names = _places("exec", here, names, given_here, given_names)
    if not isinstance(source, code):
        source = _code_of(
            text_of(source, "<string>", "exec() arg 1 must be a string, bytes or code object"), "exec")
    _run(source, here, names)


def eval_here(*args, **named):
    raise NotImplementedError("eval() has to be called by its name in Osumium")


def exec_here(*args, **named):
    raise NotImplementedError("exec() has to be called by its name in Osumium")


def eval_for(here):
    """eval as a value: it takes the variables of the file."""
    def eval(*args, **named):
        return eval_in(here, here, *args, **named)
    return eval


def exec_for(here):
    def exec(*args, **named):
        return exec_in(here, here, *args, **named)
    return exec


def compile(source=_LOST, filename=_LOST, mode=_LOST, flags=0, dont_inherit=False, optimize=-1, *,
            _feature_version=-1):
    i = 1
    for name, x in (("source", source), ("filename", filename), ("mode", mode)):
        if x is _LOST:
            raise TypeError("compile() missing required argument " + repr(name) + " (pos " + str(i) + ")")
        i += 1
    filename = path_of(filename)
    if mode not in ("exec", "eval", "single"):
        raise ValueError("compile() mode must be 'exec', 'eval' or 'single'")
    problem = "compile() arg 1 must be a string, bytes or AST object"
    if isinstance(source, AST):
        tree = source
        if flags & 1024:
            return tree
        wanted = {"eval": "Expression", "exec": "Module", "single": "Interactive"}[mode]
        if type(tree).__name__ != wanted:
            raise TypeError("expected " + wanted + " node, got " + type(tree).__name__)
    else:
        text = text_of(source, filename, problem)
        if mode == "eval":
            text = text.lstrip(" \t")
        tree = tree_of(text, filename, mode, problem)
        if flags & 1024:
            return tree
    return code(tree, filename)
