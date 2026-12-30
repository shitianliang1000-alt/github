"""Options on the command line, the way of C."""

__all__ = ["GetoptError", "error", "getopt", "gnu_getopt"]


class GetoptError(Exception):
    def __init__(self, msg, opt=""):
        self.msg = msg
        self.opt = opt
        Exception.__init__(self, msg, opt)

    def __str__(self):
        return self.msg


error = GetoptError


def getopt(args, shortopts, longopts=[]):
    longs = [longopts] if isinstance(longopts, str) else list(longopts)
    opts = []
    while args and args[0].startswith("-") and args[0] != "-":
        if args[0] == "--":
            args = args[1:]
            break
        args = _one(opts, args[0], args[1:], shortopts, longs)
    return opts, args


def gnu_getopt(args, shortopts, longopts=[]):
    longs = [longopts] if isinstance(longopts, str) else list(longopts)
    import os
    first_only = shortopts.startswith("+") or \
        bool(os.environ.get("POSIXLY_CORRECT"))
    shortopts = shortopts.removeprefix("+")
    opts = []
    others = []
    while args:
        if args[0] == "--":
            others += args[1:]
            break
        if args[0].startswith("-") and args[0] != "-":
            args = _one(opts, args[0], args[1:], shortopts, longs)
        elif first_only:
            others += args
            break
        else:
            others.append(args[0])
            args = args[1:]
    return opts, others


def _one(opts, word, args, shorts, longs):
    if word.startswith("--"):
        return _long(opts, word[2:], args, longs)
    rest = word[1:]
    while rest:
        c, rest = rest[0], rest[1:]
        i = -1 if c == ":" else shorts.find(c)
        if i < 0:
            raise GetoptError(f"option -{c} not recognized", c)
        if shorts[i + 1:i + 2] == ":":
            if not rest:
                if not args:
                    raise GetoptError(f"option -{c} requires argument", c)
                rest, args = args[0], args[1:]
            opts.append(("-" + c, rest))
            break
        opts.append(("-" + c, ""))
    return args


def _long(opts, word, args, longs):
    word, sign, value = word.partition("=")
    found = [x for x in longs if x.startswith(word)]
    if not found:
        raise GetoptError(f"option --{word} not recognized", word)
    if word in found:
        name = word
    elif word + "=" in found:
        name = word + "="
    elif len(found) > 1:
        raise GetoptError(f"option --{word} not a unique prefix", word)
    else:
        name = found[0]
    if name.endswith("="):
        name = name[:-1]
        if not sign:
            if not args:
                raise GetoptError(f"option --{name} requires argument", name)
            value, args = args[0], args[1:]
    elif sign:
        raise GetoptError(f"option --{name} must not have an argument", name)
    opts.append(("--" + name, value))
    return args
