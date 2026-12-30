"""A calculator: tokenizer, recursive descent parser and evaluator."""
import math
import operator
import re
import readline  # noqa: F401  (history in the prompt)

TOKEN = re.compile(r"\s*(?:(\d+\.?\d*(?:[eE][+-]?\d+)?)|([A-Za-z_]\w*)|(.))")
OPS = {"+": operator.add, "-": operator.sub, "*": operator.mul, "/": operator.truediv, "%": operator.mod, "^": operator.pow}


class ParseError(ValueError):
    pass


class Calculator:
    functions = {"sqrt": math.sqrt, "sin": math.sin, "max": max, "abs": abs, "round": round}

    def __init__(self):
        self.variables = {"pi": math.pi, "ans": 0}

    def tokenize(self, text):
        for number, name, op in TOKEN.findall(text):
            if number:
                yield "num", float(number) if "." in number or "e" in number.lower() else int(number)
            elif name:
                yield "name", name
            elif op.strip():
                yield "op", op
        yield "end", None

    def evaluate(self, text):
        self.tokens = list(self.tokenize(text))
        self.pos = 0
        if len(self.tokens) > 2 and self.tokens[0][0] == "name" and self.tokens[1] == ("op", "="):
            name = self.tokens[0][1]
            self.pos = 2
            self.variables[name] = value = self.expr()
        else:
            value = self.expr()
        if self.peek()[0] != "end":
            raise ParseError(f"unexpected {self.peek()[1]!r}")
        self.variables["ans"] = value
        return value

    def peek(self):
        return self.tokens[self.pos]

    def next(self):
        self.pos += 1
        return self.tokens[self.pos - 1]

    def expr(self):
        value = self.term()
        while self.peek() in (("op", "+"), ("op", "-")):
            value = OPS[self.next()[1]](value, self.term())
        return value

    def term(self):
        value = self.factor()
        while self.peek()[0] == "op" and self.peek()[1] in "*/%":
            value = OPS[self.next()[1]](value, self.factor())
        return value

    def factor(self):
        if self.peek() == ("op", "-"):
            self.next()
            return -self.factor()
        value = self.atom()
        if self.peek() == ("op", "^"):
            self.next()
            value = value ** self.factor()
        return value

    def atom(self):
        kind, value = self.next()
        if kind == "num":
            return value
        if kind == "name":
            if self.peek() == ("op", "("):
                if value not in self.functions:
                    raise ParseError(f"unknown function {value}")
                return self.functions[value](*self.args())
            try:
                return self.variables[value]
            except KeyError:
                raise ParseError(f"unknown variable {value}") from None
        if value == "(":
            result = self.expr()
            if self.next() != ("op", ")"):
                raise ParseError("missing )")
            return result
        raise ParseError(f"unexpected {'end' if kind == 'end' else repr(value)}")

    def args(self):
        self.next()
        args = []
        while self.peek() != ("op", ")"):
            args.append(self.expr())
            if self.peek() == ("op", ","):
                self.next()
        self.next()
        return args


calc = Calculator()
while True:
    try:
        line = input("calc> ")
    except EOFError:
        print()
        break
    if not line:
        continue
    if line in ("quit", "exit"):
        print("Bye!")
        break
    try:
        result = calc.evaluate(line)
    except ZeroDivisionError:
        print("Error: division by zero")
    except (ParseError, TypeError, ValueError, OverflowError) as e:
        print(f"Error ({type(e).__name__}): {e}")
    else:
        print(f"= {result:g}" if isinstance(result, float) else f"= {result}")
